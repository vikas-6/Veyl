import AppKit
import LocalAuthentication
import ServiceManagement
import UniformTypeIdentifiers

/// Coordinates app switches, unlock prompts and session expiry. Keep the time rules in Policy so tests can advance the clock without waiting.
final class Guardian: NSObject, ObservableObject {
  @Published var apps: [Entry] = [] {
    didSet {
      rebuildIndex()
      if let data = try? JSONEncoder().encode(apps) { defaults.set(data, forKey: "items") }
    }
  }
  @Published var grace = 0 { didSet { defaults.set(grace, forKey: "delay") } }
  @Published var login = false
  @Published private(set) var loginNeedsApproval = false
  @Published var watch = false { didSet { defaults.set(watch, forKey: "watch") } }
  @Published var message = ""
  @Published var idle = 0 { didSet { defaults.set(idle, forKey: "idle") } }
  @Published private(set) var hasPassword = false
  @Published private(set) var saving = false
  @Published private(set) var passwordOnly = false

  func setPasswordOnly(_ enabled: Bool) {
    guard request == nil, !saving, hasPassword, enabled != passwordOnly else { return }
    let reason = enabled ? "enable Veyl password only" : "allow Mac authentication"
    password(reason, pid: nil, requireVeyl: true) { [weak self] in
      guard let self else { return }
      self.passwordOnly = enabled
      self.defaults.set(enabled, forKey: "passwordOnly")
      self.seal()
    }
  }

  private var failures: Int {
    get { defaults.integer(forKey: "pinFailures") }
    set { defaults.set(newValue, forKey: "pinFailures") }
  }
  private var retryAfter: TimeInterval {
    get { defaults.double(forKey: "pinRetry") }
    set { defaults.set(newValue, forKey: "pinRetry") }
  }

  func changePassword(_ value: String?) {
    guard !saving, value.map(AppPassword.valid) ?? true else { return }
    guard request == nil, value != nil || !passwordOnly else { return }
    authorize("change the Veyl password", pid: nil) { [weak self] in
      guard let self else { return }
      self.saving = true
      DispatchQueue.global(qos: .userInitiated).async {
        let status = AppPassword.save(value)
        DispatchQueue.main.async {
          self.saving = false
          guard status == errSecSuccess else {
            self.message = "Keychain could not update the password (\(status))."
            return
          }
          self.hasPassword = value != nil
          self.defaults.set(self.hasPassword, forKey: "hasPassword")
          self.failures = 0
          self.retryAfter = 0
          self.resetSessions()
          self.message = value == nil ? "Veyl password removed." : "Veyl password saved."
        }
      }
    }
  }

  private var idleLocked = false
  // Apps whose prompt the user closed. They are not prompted again
  // automatically until another app comes forward.
  private var dismissed: Set<pid_t> = []
  var closePanel: () -> Void = {}
  private let defaults: UserDefaults
  private let workspace = NSWorkspace.shared
  private var access = Access()
  private var prompt: UnlockPanel?
  private var request: LAContext?
  private var target: pid_t?
  private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

  // Keep login, recovery and macOS authentication available even when every app is locked.
  private let excluded = Set([
    "com.apple.finder", "com.apple.dock", "com.apple.loginwindow", "com.apple.systempreferences",
    "com.apple.ActivityMonitor", "com.apple.SecurityAgent", "com.apple.LocalAuthentication.UIAgent",
    "com.apple.systemuiserver", "com.apple.controlcenter", Bundle.main.bundleIdentifier ?? "",
  ])

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    super.init()
    if let data = defaults.data(forKey: "items"),
      let list = try? JSONDecoder().decode([Entry].self, from: data)
    {
      apps = list
    }
    rebuildIndex()
    passwordOnly = defaults.bool(forKey: "passwordOnly")
    hasPassword = passwordOnly || defaults.bool(forKey: "hasPassword")
    idle = defaults.integer(forKey: "idle")
    grace = defaults.integer(forKey: "delay")
    watch = defaults.bool(forKey: "watch")
    refreshLogin()
    let hub = workspace.notificationCenter
    hub.addObserver(
      self, selector: #selector(terminated), name: NSWorkspace.didTerminateApplicationNotification,
      object: nil)
    hub.addObserver(
      self, selector: #selector(changed), name: NSWorkspace.didActivateApplicationNotification,
      object: nil)
    hub.addObserver(
      self, selector: #selector(revealed), name: NSWorkspace.didUnhideApplicationNotification,
      object: nil)
    hub.addObserver(
      self, selector: #selector(revealed), name: NSWorkspace.didLaunchApplicationNotification,
      object: nil)
    for name in [
      NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
      NSWorkspace.sessionDidResignActiveNotification,
    ] {
      hub.addObserver(self, selector: #selector(seal), name: name, object: nil)
    }
    for name in [
      NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
      NSWorkspace.sessionDidBecomeActiveNotification,
    ] {
      hub.addObserver(self, selector: #selector(resumeCheck), name: name, object: nil)
    }
    // Locking the screen does not sleep the display or switch sessions.
    DistributedNotificationCenter.default().addObserver(
      self, selector: #selector(seal),
      name: Notification.Name("com.apple.screenIsLocked"), object: nil)
  }

  @Published private(set) var paused = false
  var pauseChanged: (Bool) -> Void = { _ in }

  func setProtection(_ enabled: Bool) {
    guard enabled == paused else { return }
    if enabled {
      seal()
      return
    }
    guard count > 0 else { return }
    confirm("pause app protection") { [weak self] in
      guard let self else { return }
      self.access.revoke()
      self.paused = true
      self.rebuildIndex()
      self.pendingHides.removeAll()
      self.covers.values.forEach { $0.stop() }
      self.covers.removeAll()
      self.closePanel()
      self.pauseChanged(true)
    }
  }

  private var protected = [String: Entry]()
  private func rebuildIndex() {
    if paused {
      protected.removeAll()
      return
    }
    protected = Dictionary(
      apps.filter(\.enabled).map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
  }
  var count: Int { protected.count }

  // MARK: - Session monitoring
  func start() {
    Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
      guard let self, self.idle > 0 else { return }
      let quiet =
        ([
          CGEventType.keyDown, .mouseMoved, .leftMouseDown, .scrollWheel, .rightMouseDown,
          .leftMouseDragged, .rightMouseDragged, .otherMouseDown, .otherMouseDragged, .flagsChanged,
        ].map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }
          .min() ?? 0) >= Double(self.idle)
      if quiet && !self.idleLocked { self.seal() }
      self.idleLocked = quiet
    }
    // Electron apps can create or re-show windows after activation.
    let pulse = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
      guard let self, self.count > 0, let front = self.workspace.frontmostApplication,
        let id = front.bundleIdentifier
      else { return }
      if id != Bundle.main.bundleIdentifier {
        self.dismissed = self.dismissed.filter { $0 == front.processIdentifier }
      }
      if let old = self.access.active, old != id, front.activationPolicy == .regular {
        self.leaveActive()
      }
      if self.protected[id] != nil && self.access.active != id
        && self.target != front.processIdentifier
        && !self.dismissed.contains(front.processIdentifier)
      {
        self.inspect()
      }
    }
    RunLoop.main.add(pulse, forMode: .common)
    if count > 0 {
      seal()
      inspect()
    }
  }
  // Grace controls reauthentication only. Conceal the app on every switch.
  private func leaveActive() {
    if let id = access.leave(at: now, grace: grace) {
      hideExisting(id)
    }
  }

  // MARK: - Authentication
  func confirm(_ reason: String, then action: @escaping () -> Void) {
    if apps.isEmpty && !hasPassword { action() } else { authorize(reason, done: action) }
  }

  // Invalidate the request first. A delayed callback must never unlock the next app.
  private func cancel() {
    let old = request
    request = nil
    target = nil
    prompt?.dismissPrompt()
    prompt = nil
    old?.invalidate()
  }
  private func dismiss(_ pid: pid_t?) {
    if let pid { dismissed.insert(pid) }
    cancel()
  }
  private func authorize(_ reason: String, pid: pid_t? = nil, done: @escaping () -> Void) {
    guard request == nil else {
      if target == nil {
        NSApp.activate(ignoringOtherApps: true)
        prompt?.makeKeyAndOrderFront(nil)
      }
      return
    }
    if passwordOnly {
      password(reason, pid: pid, requireVeyl: true, done: done)
      return
    }
    let context = LAContext()
    var error: NSError?
    let companion: LAPolicy
    if #available(macOS 15, *) {
      companion = .deviceOwnerAuthenticationWithBiometricsOrCompanion
    } else {
      companion = .deviceOwnerAuthenticationWithBiometricsOrWatch
    }
    let useWatch = watch && context.canEvaluatePolicy(companion, error: nil)
    let policy: LAPolicy = useWatch ? companion : .deviceOwnerAuthenticationWithBiometrics
    guard context.canEvaluatePolicy(policy, error: &error) else {
      password(reason, pid: pid, done: done)
      return
    }
    request = context
    target = pid
    let icon =
      pid.flatMap { NSRunningApplication(processIdentifier: $0)?.icon } ?? NSApp
      .applicationIconImage!
    let panel = UnlockPanel(
      view: Unlock(
        title: reason.prefix(1).uppercased() + reason.dropFirst(), icon: icon, context: context,
        companion: useWatch,
        custom: hasPassword && pid != nil,
        cancel: { [weak self, weak context] in
          guard let self, let context, self.request === context else { return }
          self.dismiss(pid)
        },
        fallback: { [weak self, weak context] in
          guard let self, let context, self.request === context else { return }
          self.cancel()
          self.password(reason, pid: pid, done: done)
        }))
    prompt = panel
    if pid != nil { panel.shieldDisplays() }
    NSApp.activate(ignoringOtherApps: true)
    panel.makeKeyAndOrderFront(nil)
    panel.contentView?.layoutSubtreeIfNeeded()
    DispatchQueue.main.async { [weak self] in
      guard self?.request === context else { return }
      context.evaluatePolicy(policy, localizedReason: reason) { [weak self] passed, failure in
        DispatchQueue.main.async {
          guard let self, self.request === context else { return }
          self.cancel()
          if passed {
            done()
            return
          }
          switch (failure as? LAError)?.code {
          case .userCancel, .systemCancel, .appCancel: self.dismiss(pid)
          default: self.password(reason, pid: pid, done: done)
          }
        }
      }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 45) { [weak self, weak context] in
      if let context, self?.request === context { self?.dismiss(pid) }
    }
  }
  private func password(
    _ reason: String, pid: pid_t?, requireVeyl: Bool = false, done: @escaping () -> Void
  ) {
    let strict = requireVeyl || passwordOnly
    guard hasPassword && (strict || pid != nil) else {
      if !strict { owner(reason, pid: pid, done: done) }
      return
    }
    let token = LAContext()
    request = token
    target = pid
    let view = Unlock(
      title: reason.prefix(1).uppercased() + reason.dropFirst(),
      icon: pid.flatMap { NSRunningApplication(processIdentifier: $0)?.icon } ?? NSApp
        .applicationIconImage!,
      context: nil, companion: false, custom: true, passwordOnly: strict,
      check: { [weak self, weak token] input, reply in
        guard let self, let token, self.request === token else { return }
        guard Date().timeIntervalSince1970 >= self.retryAfter else {
          reply("Try again in \(Int(ceil(self.retryAfter-Date().timeIntervalSince1970))) seconds.")
          return
        }
        DispatchQueue.global(qos: .userInitiated).async {
          let result = AppPassword.verify(input)
          DispatchQueue.main.async {
            guard self.request === token else { return }
            guard let result else {
              reply("Keychain unavailable. Try again.")
              return
            }
            if result {
              self.failures = 0
              self.cancel()
              done()
            } else {
              self.failures += 1
              if self.failures >= 5 {
                self.retryAfter =
                  Date().timeIntervalSince1970 + min(900, 30 * pow(2, Double(self.failures - 5)))
              }
              reply(self.failures >= 5 ? "Too many attempts. Please wait." : "Incorrect password.")
            }
          }
        }
      },
      cancel: { [weak self, weak token] in
        if let token, self?.request === token { self?.dismiss(pid) }
      },
      fallback: { [weak self, weak token] in
        guard let self, let token, self.request === token else { return }
        self.cancel()
        if !strict { self.owner(reason, pid: pid, done: done) }
      })
    prompt = UnlockPanel(view: view)
    if pid != nil { prompt?.shieldDisplays() }
    NSApp.activate(ignoringOtherApps: true)
    prompt?.makeKeyAndOrderFront(nil)
    DispatchQueue.main.asyncAfter(deadline: .now() + 60) { [weak self, weak token] in
      if let token, self?.request === token { self?.dismiss(pid) }
    }
  }

  private func owner(_ reason: String, pid: pid_t?, done: @escaping () -> Void) {
    guard !passwordOnly, request == nil else { return }
    let context = LAContext()
    request = context
    target = pid
    var error: NSError?
    guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
      dismiss(pid)
      warn(error?.localizedDescription ?? "Authentication is unavailable.")
      return
    }
    if let pid {
      let view = Unlock(
        title: reason.prefix(1).uppercased() + reason.dropFirst(),
        icon: NSRunningApplication(processIdentifier: pid)?.icon ?? NSApp.applicationIconImage!,
        context: nil, companion: false, waitingForMac: true,
        cancel: { [weak self, weak context] in
          guard let self, let context, self.request === context else { return }
          self.dismiss(pid)
        }, fallback: {})
      let panel = UnlockPanel(view: view)
      prompt = panel
      panel.shieldDisplays()
      panel.orderFrontRegardless()
      DispatchQueue.main.asyncAfter(deadline: .now() + 60) { [weak self, weak context] in
        if let context, self?.request === context { self?.dismiss(pid) }
      }
    }
    context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) {
      [weak self] passed, _ in
      DispatchQueue.main.async {
        guard let self, self.request === context else { return }
        self.cancel()
        if passed { done() } else if let pid { self.dismissed.insert(pid) }
      }
    }
  }

  // MARK: - Window protection
  private func warn(_ text: String) {
    let alert = NSAlert()
    alert.messageText = "Veyl"
    alert.informativeText = text
    alert.runModal()
  }
  private var covers: [pid_t: WindowGuard] = [:]
  private func protectWindows(_ app: NSRunningApplication) {
    let pid = app.processIdentifier
    guard let id = app.bundleIdentifier, covers[pid] == nil else { return }
    let cover = WindowGuard()
    covers[pid] = cover
    let update = { [weak self, weak cover] in
      guard let self, let cover else { return }
      guard !app.isTerminated, self.protected[id] != nil, self.access.active != id else {
        self.finishHide(app)
        return
      }
      if app.isHidden && !app.isActive && self.target != pid && self.pendingHides[pid] == nil {
        self.finishHide(app)
        return
      }
      cover.cover(app) { [weak self] in self?.challenge(app, manual: true) }
      if app.isActive && self.workspace.frontmostApplication?.processIdentifier == pid {
        if self.access.permitted(id, at: self.now) { self.inspect() } else { self.challenge(app) }
      }
    }
    cover.monitor(update)
    cover.cover(app) { [weak self] in self?.challenge(app, manual: true) }
  }

  // A retry belongs to one hide attempt. Ignore it if the app has since reopened.
  private var pendingHides: [pid_t: UUID] = [:]

  private func finishHide(_ app: NSRunningApplication) {
    covers.removeValue(forKey: app.processIdentifier)?.stop()
    pendingHides[app.processIdentifier] = nil
    if message == hideWarning(app) { message = "" }
  }

  private func hideWarning(_ app: NSRunningApplication) -> String {
    "macOS couldn’t hide " + (app.localizedName ?? "an app") + ". Check its windows."
  }

  private func conceal(_ app: NSRunningApplication) {
    let pid = app.processIdentifier
    protectWindows(app)
    let token = UUID()
    pendingHides[pid] = token
    attemptHide(app, token: token, attempt: 0)
  }

  private func attemptHide(_ app: NSRunningApplication, token: UUID, attempt: Int) {
    guard pendingHides[app.processIdentifier] == token else { return }
    guard let id = app.bundleIdentifier else {
      finishHide(app)
      return
    }
    switch HideDecision.next(
      attempt: attempt, hidden: app.isHidden, terminated: app.isTerminated,
      protected: protected[id] != nil, active: access.active == id)
    {
    case .stop:
      pendingHides[app.processIdentifier] = nil
      if target != app.processIdentifier { finishHide(app) }
    case .warn:
      pendingHides[app.processIdentifier] = nil
      message = hideWarning(app)
    case .retry(let delay):
      // Activation and hiding can both finish on a later workspace notification.
      if !app.hide() && app.isActive && attempt == 0 {
        NSApp.activate(ignoringOtherApps: true)
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
        self?.attemptHide(app, token: token, attempt: attempt + 1)
      }
    }
  }

  // MARK: - Workspace events
  @objc func seal() {
    if paused {
      paused = false
      rebuildIndex()
      pauseChanged(false)
    }
    cancel()
    access.revoke()
    dismissed.removeAll()
    closePanel()
    for app in workspace.runningApplications where protected[app.bundleIdentifier ?? ""] != nil {
      conceal(app)
    }
  }
  @objc private func resumeCheck() {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.inspect() }
  }
  @objc private func terminated(_ notification: Notification) {
    guard
      let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
      let id = app.bundleIdentifier, protected[id] != nil
    else { return }
    if target == app.processIdentifier { cancel() }
    finishHide(app)
    dismissed.remove(app.processIdentifier)
    access.revoke(id)
  }
  @objc private func revealed(_ note: Notification) {
    guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
      let id = app.bundleIdentifier, protected[id] != nil,
      !access.permitted(id, at: now)
    else { return }
    if note.name == NSWorkspace.didUnhideApplicationNotification {
      dismissed.remove(app.processIdentifier)
    }
    protectWindows(app)
    if app.isActive { inspect() }
  }
  @objc private func changed(_ note: Notification) {
    guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
      app.activationPolicy == .regular
    else { return }
    guard workspace.frontmostApplication?.processIdentifier == app.processIdentifier else { return }
    if let target, target != app.processIdentifier, prompt != nil,
      protected[app.bundleIdentifier ?? ""] == nil,
      let locked = NSRunningApplication(processIdentifier: target), locked.isHidden
    {
      // Hiding the target may briefly activate another app. Only dismiss
      // on a sustained switch away from the prompt.
      let current = request
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
        guard let self, self.request === current, !NSApp.isActive,
          self.workspace.frontmostApplication?.processIdentifier == app.processIdentifier
        else { return }
        self.cancel()
      }
    }
    if let old = access.active, old != app.bundleIdentifier { leaveActive() }
    // Settings stay open on app switches while there is nothing to guard.
    if app.bundleIdentifier != Bundle.main.bundleIdentifier && (!apps.isEmpty || hasPassword) {
      closePanel()
    }
    inspect()
  }
  private func inspect() {
    guard let app = workspace.frontmostApplication, let id = app.bundleIdentifier,
      protected[id] != nil
    else { return }
    if access.permitted(id, at: now) {
      finishHide(app)
      access.allow(id)
      return
    }
    challenge(app)
    conceal(app)
  }

  /// Several workspace events can describe the same launch. Reuse the pending prompt for that process instead of starting another authentication.
  private func challenge(_ app: NSRunningApplication, manual: Bool = false) {
    guard !app.isTerminated, let id = app.bundleIdentifier, let entry = protected[id],
      access.active != id
    else { return }
    protectWindows(app)
    if target == app.processIdentifier {
      if app.isActive {
        _ = app.hide()
        NSApp.activate(ignoringOtherApps: true)
        prompt?.makeKeyAndOrderFront(nil)
      }
      return
    }
    if manual {
      dismissed.remove(app.processIdentifier)
    } else if dismissed.contains(app.processIdentifier) {
      if app.isActive { _ = app.hide() }
      return
    }
    cancel()
    authorize("unlock " + entry.name, pid: app.processIdentifier) { [weak self] in
      guard let self, !app.isTerminated, self.protected[id] != nil else { return }
      self.finishHide(app)
      self.access.allow(id)
      app.unhide()
      let activated: Bool
      if #available(macOS 14, *) {
        // Cooperative activation: Veyl must yield before the app can come forward.
        NSApp.yieldActivation(to: app)
        activated = app.activate(options: [])
      } else {
        activated = app.activate(options: [.activateIgnoringOtherApps])
      }
      if !activated {
        self.access.revoke()
        self.conceal(app)
      }
    }
  }

  // MARK: - App selection
  func add() {
    message = ""
    let picker = NSOpenPanel()
    picker.allowedContentTypes = [.applicationBundle]
    picker.directoryURL = URL(fileURLWithPath: "/Applications")
    picker.allowsMultipleSelection = true
    picker.prompt = "Protect"
    guard picker.runModal() == .OK else { return }
    include(picker.urls)
  }
  func include(_ urls: [URL]) {
    message = ""
    var added = Set<String>()
    var updated = apps
    for url in urls {
      guard let id = Bundle(url: url)?.bundleIdentifier, !excluded.contains(id),
        !id.hasPrefix("com.apple.systempreferences.")
      else {
        message = "Skipped an unsupported or essential system app."
        continue
      }
      let entry = Entry(id: id, name: url.deletingPathExtension().lastPathComponent, path: url.path)
      if let i = updated.firstIndex(where: { $0.id == id }) {
        updated[i] = entry
      } else {
        updated.append(entry)
      }
      added.insert(id)
    }
    apps = updated
    resetSessions()
    added.forEach(hideExisting)
  }
  func hideExisting(_ id: String) {
    guard !paused else { return }
    for app in NSRunningApplication.runningApplications(withBundleIdentifier: id) { conceal(app) }
  }
  func resetSessions() { access.revoke() }
  // Login Items can be approved or removed in System Settings while Veyl runs.
  func refreshLogin() {
    let status = SMAppService.mainApp.status
    login = status == .enabled
    loginNeedsApproval = status == .requiresApproval
  }
  func openLoginItems() { SMAppService.openSystemSettingsLoginItems() }
  func setLogin(_ value: Bool) {
    do {
      if value {
        try SMAppService.mainApp.register()
      } else {
        try SMAppService.mainApp.unregister()
      }
      message =
        SMAppService.mainApp.status == .requiresApproval
        ? "Approve Veyl in System Settings → Login Items." : ""
    } catch { message = error.localizedDescription }
    refreshLogin()
  }
}

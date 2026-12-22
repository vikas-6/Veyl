import Combine
import SwiftUI

final class Coordinator: NSObject, NSApplicationDelegate, NSMenuDelegate {
  let guardian: Guardian
  init(guardian: Guardian = Guardian()) {
    self.guardian = guardian
    super.init()
  }
  var item: NSStatusItem!
  var window: NSWindow?
  private let navigation = PassthroughSubject<Dashboard.Page, Never>()
  private let quickMenu = NSPopover()

  @objc private func toggleMenu() {
    if quickMenu.isShown {
      quickMenu.performClose(nil)
      return
    }
    guard let button = item.button else { return }
    let menu = makeMenu()
    menuNeedsUpdate(menu)
    let view = MenuPopover(guardian: guardian, menu: menu) { [weak self] in
      self?.quickMenu.performClose(nil)
    }
    quickMenu.behavior = .transient
    quickMenu.appearance = NSAppearance(named: .darkAqua)
    let controller = NSHostingController(rootView: view)
    quickMenu.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    quickMenu.contentViewController = controller
    quickMenu.contentSize = controller.view.fittingSize
    quickMenu.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let button = item.button
    button?.image = NSImage(systemSymbolName: "lock.fill", accessibilityDescription: "Veyl")
    button?.toolTip = "Veyl"
    button?.image?.isTemplate = true
    button?.target = self
    button?.action = #selector(toggleMenu)
    guardian.pauseChanged = { [weak self] paused in
      self?.quickMenu.performClose(nil)
      self?.item.button?.image = NSImage(
        systemSymbolName: paused ? "lock.open" : "lock.fill",
        accessibilityDescription: paused ? "Veyl paused" : "Veyl")
      self?.item.button?.image?.isTemplate = true
    }
    NSApp.mainMenu = makeMainMenu()
    guardian.closePanel = { [weak self] in
      guard let window = self?.window else { return }
      if let sheet = window.attachedSheet { window.endSheet(sheet) }
      window.orderOut(nil)
      self?.window = nil
    }
    guardian.start()
    // A menu bar app shows nothing on launch, so introduce it once.
    if guardian.apps.isEmpty && !UserDefaults.standard.bool(forKey: "welcomed") {
      UserDefaults.standard.set(true, forKey: "welcomed")
      openVeyl()
    }
  }
  // Never visible for an accessory app, but it provides ⌘C, ⌘V, ⌘A, ⌘W and ⌘Q.
  private func makeMainMenu() -> NSMenu {
    let main = NSMenu()
    func submenu(_ title: String) -> NSMenu {
      let holder = NSMenuItem()
      let menu = NSMenu(title: title)
      holder.submenu = menu
      main.addItem(holder)
      return menu
    }
    let application = submenu("Veyl")
    application.addItem(withTitle: "Settings…", action: #selector(settings), keyEquivalent: ",")
      .target = self
    application.addItem(withTitle: "Quit Veyl", action: #selector(quit), keyEquivalent: "q")
      .target = self
    let edit = submenu("Edit")
    edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    edit.addItem(
      withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    submenu("Window").addItem(
      withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    return main
  }
  func makeMenu() -> NSMenu {
    let menu = NSMenu()
    menu.delegate = self
    menu.autoenablesItems = false
    let status = NSMenuItem(title: "Veyl", action: nil, keyEquivalent: "")
    status.isEnabled = false
    menu.addItem(status)
    func command(_ title: String, _ symbol: String, _ action: Selector, _ key: String = "") {
      let row = NSMenuItem(title: title, action: action, keyEquivalent: key)
      row.target = self
      row.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
      menu.addItem(row)
    }
    menu.addItem(.separator())
    command("Open Veyl", "shield", #selector(openVeyl))
    command("Add Apps…", "plus.circle", #selector(addApps), "n")
    command("Lock All Now", "lock.fill", #selector(lockAll), "l")
    menu.addItem(.separator())
    command("Settings…", "gearshape", #selector(settings), ",")
    command("About Veyl", "info.circle", #selector(about))
    menu.addItem(.separator())
    command("Quit Veyl", "power", #selector(quit), "q")
    return menu
  }
  func menuNeedsUpdate(_ menu: NSMenu) {
    let n = guardian.count
    menu.items.first?.title =
      n == 0 ? "Veyl  ·  No apps protected" : "Veyl  ·  \(n) protected app" + (n == 1 ? "" : "s")
    menu.items.first { $0.action == #selector(lockAll) }?.isEnabled = n > 0 || guardian.paused
  }
  @objc func lockAll() { guardian.seal() }
  @objc func addApps() {
    guardian.confirm("add apps to Veyl") { [weak self] in
      guard let self else { return }
      NSApp.activate(ignoringOtherApps: true)
      self.guardian.add()
      if !self.guardian.message.isEmpty {
        let alert = NSAlert()
        alert.messageText = "Add Apps"
        alert.informativeText = self.guardian.message
        alert.runModal()
        self.guardian.message = ""
      }
    }
  }
  @objc func openVeyl() { show(.overview) }
  @objc func settings() { show(.settings) }
  private func show(_ page: Dashboard.Page) {
    if window?.isVisible == true {
      if window?.attachedSheet == nil {
        navigation.send(page)
      }
      window?.makeKeyAndOrderFront(nil)
      return
    }
    guardian.confirm("open Veyl") { [weak self] in self?.display(page) }
  }
  private var aboutWindow: NSWindow?
  @objc func about() {
    NSApp.activate(ignoringOtherApps: true)
    if aboutWindow == nil {
      let content = NSHostingView(rootView: AboutVeyl())
      let panel = NSWindow(
        contentRect: NSRect(origin: .zero, size: content.fittingSize),
        styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
      panel.title = "About Veyl"
      panel.titleVisibility = .hidden
      panel.titlebarAppearsTransparent = true
      panel.isMovableByWindowBackground = true
      panel.isReleasedWhenClosed = false
      panel.isOpaque = false
      panel.backgroundColor = .clear
      panel.appearance = NSAppearance(named: .darkAqua)
      panel.contentView = content
      panel.center()
      aboutWindow = panel
    }
    aboutWindow?.makeKeyAndOrderFront(nil)
  }
  @objc func quit() {
    guardian.confirm("quit and stop protecting apps") { NSApp.terminate(nil) }
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    if !flag { openVeyl() }
    return true
  }
  func display(_ page: Dashboard.Page) {
    if window?.isVisible != true {
      let panel = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 960, height: 640),
        styleMask: [.titled, .closable, .resizable, .fullSizeContentView], backing: .buffered,
        defer: false)
      panel.isOpaque = false
      panel.backgroundColor = .clear
      panel.appearance = NSAppearance(named: .darkAqua)
      panel.title = "Veyl Settings"
      panel.titleVisibility = .hidden
      panel.titlebarAppearsTransparent = true
      panel.isReleasedWhenClosed = false
      panel.contentView = NSHostingView(
        rootView: Dashboard(guardian: guardian, page: page, navigation: navigation))
      panel.setContentSize(NSSize(width: 960, height: 640))
      panel.contentMinSize = NSSize(width: 860, height: 580)
      panel.center()
      window = panel
    }
    NSApp.activate(ignoringOtherApps: true)
    window?.makeKeyAndOrderFront(nil)
  }
}

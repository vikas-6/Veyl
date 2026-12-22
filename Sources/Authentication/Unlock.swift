import LocalAuthentication
import LocalAuthenticationEmbeddedUI
import SwiftUI

/// Keep the embedded Touch ID view on the same authentication context as the pending unlock request.
struct Sensor: NSViewRepresentable {
  let context: LAContext
  func makeNSView(context: Context) -> LAAuthenticationView {
    LAAuthenticationView(context: self.context, controlSize: .regular)
  }
  func updateNSView(_ view: LAAuthenticationView, context: Context) {}
}

struct Unlock: View {
  let title: String
  let icon: NSImage
  let context: LAContext?
  let companion: Bool
  var waitingForMac = false
  var custom = false
  var passwordOnly = false
  var check: ((String, @escaping (String) -> Void) -> Void)? = nil
  @State var input = ""
  @State var error = ""
  @State var busy = false
  @State var attempts: CGFloat = 0
  @Environment(\.accessibilityReduceMotion) var reduceMotion
  @FocusState var focused: Bool
  let cancel: () -> Void
  let fallback: () -> Void
  var body: some View {
    VStack(spacing: 0) {
      DialogIcon(image: icon)
      Text(title.hasPrefix("Unlock ") ? String(title.dropFirst(7)) + " is Locked" : title)
        .font(VeylLayout.dialogTitle)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 12)
      if waitingForMac {
        ProgressView().controlSize(.regular).padding(.vertical, 20)
        Text("Authenticating…").font(.callout).foregroundStyle(.secondary)
      } else if let check {
        Text("Enter your Veyl PIN or password")
          .font(.callout).foregroundStyle(.secondary).padding(.top, 4)
        SecureField("PIN or password", text: $input)
          .focused($focused).onAppear { focused = true }
          .passwordField().padding(.top, 14)
          .modifier(Shake(animatableData: attempts))
        Text(error).font(.caption).foregroundStyle(.red).lineLimit(2).frame(height: 32)
        Button {
          busy = true
          check(input) { message in
            input = ""
            let caps = NSEvent.modifierFlags.contains(.capsLock)
            error = caps ? message + " Caps Lock is on." : message
            if !reduceMotion { withAnimation(.linear(duration: 0.4)) { attempts += 1 } }
            busy = false
            focused = true
          }
        } label: {
          HStack {
            if busy { ProgressView().controlSize(.small) }
            Text(busy ? "Authenticating…" : (title.hasPrefix("Unlock ") ? "Unlock" : "Continue"))
          }.frame(maxWidth: .infinity)
        }
        .keyboardShortcut(.defaultAction).disabled(input.isEmpty || busy)
        .veylButton(primary: true).padding(.bottom, passwordOnly ? 0 : 10)
      } else {
        Text(companion ? "Use Touch ID or your Apple Watch" : "Use Touch ID to continue")
          .font(.body)
          .foregroundStyle(.secondary)
          .padding(.top, 4)

        Group {
          if let context {
            Sensor(context: context).fixedSize()
          } else {
            Image(systemName: "touchid")
              .font(.system(size: 48, weight: .light))
              .foregroundStyle(.secondary)
              .frame(width: 64, height: 64)
          }
        }
        .padding(.vertical, 18)

      }
      if !passwordOnly && !waitingForMac {
        Button(action: fallback) {
          Text(custom && check == nil ? "Use Veyl Password…" : "Use Mac Password…")
            .frame(maxWidth: .infinity)
        }
        .veylButton()
      }
    }
    .padding(.horizontal, 22).padding(.top, 28).padding(.bottom, 24)
    .overlay(alignment: .topLeading) {
      Button(action: cancel) {
        Image(systemName: "xmark.circle.fill")
          .font(.system(size: 16))
          .foregroundStyle(.secondary)
          .frame(width: 28, height: 28)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .keyboardShortcut(.cancelAction)
      .accessibilityLabel("Cancel")
      .padding(8)
    }
    .dialogSurface()
  }
}

final class UnlockPanel: NSPanel {
  private let systemPrompt: Bool
  override var canBecomeKey: Bool { !systemPrompt }
  private var shields: [NSPanel] = []

  // Cover every display while a protected app is requesting authentication,
  // including the period before Electron reports any window geometry.
  func shieldDisplays() {
    level = .modalPanel
    NotificationCenter.default.addObserver(
      self, selector: #selector(refreshDisplays),
      name: NSApplication.didChangeScreenParametersNotification, object: nil)
    refreshDisplays()
  }

  @objc private func refreshDisplays() {
    let old = shields
    shields = NSScreen.screens.map { screen in
      let panel = NSPanel(
        contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered, defer: false)
      let opaque = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
      panel.backgroundColor = opaque ? NSColor(white: 0.065, alpha: 1) : .clear
      panel.isOpaque = opaque
      if !opaque {
        let blur = NSVisualEffectView(frame: NSRect(origin: .zero, size: screen.frame.size))
        blur.material = .hudWindow
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.appearance = NSAppearance(named: .darkAqua)
        let shade = NSView(frame: blur.bounds)
        shade.autoresizingMask = [.width, .height]
        shade.wantsLayer = true
        shade.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.32).cgColor
        blur.addSubview(shade)
        panel.contentView = blur
      }
      panel.animationBehavior = .none
      panel.hasShadow = false
      panel.hidesOnDeactivate = false
      panel.isReleasedWhenClosed = false
      panel.level = .floating
      panel.collectionBehavior = [
        .canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle,
      ]
      panel.ignoresMouseEvents = false
      panel.orderFrontRegardless()
      return panel
    }
    old.forEach { $0.orderOut(nil) }
    if let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
      ?? NSScreen.main
    {
      setFrameOrigin(
        NSPoint(x: screen.frame.midX - frame.width / 2, y: screen.frame.midY - frame.height / 2))
    }
  }

  // Animate only the card. All display shields are already in place.
  override func orderFrontRegardless() {
    let entering = !isVisible
    super.orderFrontRegardless()
    if entering { animateCard() }
  }

  override func makeKeyAndOrderFront(_ sender: Any?) {
    let entering = !isVisible
    super.makeKeyAndOrderFront(sender)
    if entering { animateCard() }
  }

  private func animateCard() {
    guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, let contentView else {
      return
    }
    contentView.wantsLayer = true
    guard let layer = contentView.layer else { return }
    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = 0.45
    fade.toValue = 1
    let rise = CABasicAnimation(keyPath: "transform.translation.y")
    rise.fromValue = layer.isGeometryFlipped ? 6 : -6
    rise.toValue = 0
    let group = CAAnimationGroup()
    group.duration = 0.17
    fade.duration = group.duration
    rise.duration = group.duration
    group.animations = [fade, rise]
    group.timingFunction = CAMediaTimingFunction(name: .easeOut)
    layer.add(group, forKey: "veyl.entry")
  }

  func dismissPrompt() {
    NotificationCenter.default.removeObserver(
      self, name: NSApplication.didChangeScreenParametersNotification, object: nil)
    shields.forEach { $0.orderOut(nil) }
    shields.removeAll()
    orderOut(nil)
  }

  var dismiss: (() -> Void)?
  override func cancelOperation(_ sender: Any?) { dismiss?() }
  init(view: Unlock) {
    systemPrompt = view.waitingForMac
    let hosting = NSHostingView(rootView: view)
    super.init(
      contentRect: NSRect(origin: .zero, size: hosting.fittingSize), styleMask: [.borderless],
      backing: .buffered, defer: false)
    dismiss = view.cancel
    isReleasedWhenClosed = false
    hidesOnDeactivate = false
    appearance = NSAppearance(named: .darkAqua)
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    level = .floating
    isMovableByWindowBackground = true
    collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
    animationBehavior = .none
    contentView = hosting
    center()
  }
}

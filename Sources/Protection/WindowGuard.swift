import SwiftUI

// Keep covers immediately above the corresponding window, below other apps.
// Only window geometry and process IDs are used. No screen pixels are read.
final class WindowGuard {
  private(set) var panels: [Int: NSPanel] = [:]
  private var timer: Timer?
  private var refresh: (() -> Void)?

  func monitor(_ update: @escaping () -> Void) {
    refresh = update
    if timer == nil {
      let pulse = Timer(timeInterval: 0.15, repeats: true) { [weak self] _ in self?.refresh?() }
      RunLoop.main.add(pulse, forMode: .common)
      timer = pulse
    }
  }

  func stop() {
    timer?.invalidate()
    timer = nil
    refresh = nil
    for panel in panels.values { panel.orderOut(nil) }
    panels.removeAll()
  }
  deinit { stop() }

  func cover(_ app: NSRunningApplication, unlock: @escaping () -> Void) {
    guard
      let windows = CGWindowListCopyWindowInfo(
        [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        as? [[String: Any]], let screen = NSScreen.screens.first
    else { return }
    update(
      windows, pid: app.processIdentifier, name: app.localizedName ?? "app",
      top: screen.frame.maxY, unlock: unlock)
  }

  func update(
    _ windows: [[String: Any]], pid: pid_t, name: String, top: CGFloat, unlock: @escaping () -> Void
  ) {
    var current = Set<Int>()
    for w in windows {
      guard (w[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid,
        w[kCGWindowLayer as String] as? Int == 0,
        let number = w[kCGWindowNumber as String] as? Int,
        let bounds = w[kCGWindowBounds as String] as? NSDictionary,
        var rect = CGRect(dictionaryRepresentation: bounds),
        rect.width > 1, rect.height > 1
      else { continue }
      rect.origin.y = top - rect.maxY
      current.insert(number)
      let panel: NSPanel
      if let existing = panels[number] {
        panel = existing
      } else {
        panel = NSPanel(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = false
        panel.level = .normal
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.backgroundColor = NSColor(white: 0.075, alpha: 1)
        panel.isOpaque = true
        panel.hasShadow = false
        panel.contentView = NSHostingView(rootView: CoverView(name: name, unlock: unlock))
        panels[number] = panel
      }
      if panel.frame != rect { panel.setFrame(rect, display: true) }
      #if !VEYL_STATIC_RENDER
        panel.order(.above, relativeTo: number)
      #endif
    }
    for key in Array(panels.keys) where !current.contains(key) {
      panels.removeValue(forKey: key)?.orderOut(nil)
    }
  }
}

// Shown over a locked window. Falls back to just the button in small windows.
struct CoverView: View {
  let name: String
  let unlock: () -> Void
  var body: some View {
    GeometryReader { proxy in
      VStack(spacing: 14) {
        if proxy.size.height > 220 && proxy.size.width > 260 {
          Image(systemName: "lock.fill").font(.system(size: 26, weight: .medium))
            .frame(width: 64, height: 64).surface(radius: 32)
            .accessibilityHidden(true)
          VStack(spacing: 5) {
            Text(name + " is locked").font(VeylLayout.dialogTitle).lineLimit(1)
            Text("Protected by Veyl").font(.callout).foregroundStyle(.secondary)
          }
        }
        Button(action: unlock) { Label("Unlock " + name, systemImage: "lock.open.fill") }
          .veylButton(primary: true)
      }.padding(12).frame(width: proxy.size.width, height: proxy.size.height)
    }.environment(\.colorScheme, .dark)
  }
}

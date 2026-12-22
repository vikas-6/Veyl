import LocalAuthentication
import SwiftUI

let app = NSApplication.shared
let root = "build/Build/Products/Release/Veyl.app/Contents/Resources/"
app.applicationIconImage = NSImage(contentsOfFile: root + "VeylMark.icns")
let suite = "VeylTests." + UUID().uuidString
let store = UserDefaults(suiteName: suite)!
defer { store.removePersistentDomain(forName: suite) }
let g = Guardian(defaults: store)
let controller = Coordinator(guardian: g)
g.start()
let menu = controller.makeMenu()
controller.menuNeedsUpdate(menu)
let actions = menu.items.filter { $0.action != nil }
precondition(
  actions.map(\.title) == [
    "Open Veyl", "Add Apps…", "Lock All Now", "Settings…", "About Veyl", "Quit Veyl",
  ])
precondition(
  actions.allSatisfy {
    $0.target === controller && controller.responds(to: $0.action!) && $0.image != nil
  })
precondition(!actions[2].isEnabled && controller.window == nil)
func render<V: View>(_ v: V, _ name: String, _ w: Int, _ h: Int) throws {
  let view = NSHostingView(rootView: v)
  view.frame = NSRect(x: 0, y: 0, width: w, height: h)
  view.layoutSubtreeIfNeeded()
  let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
  view.cacheDisplay(in: view.bounds, to: bitmap)
  precondition(bitmap.pixelsWide > 0 && bitmap.pixelsHigh > 0, name)
}
try render(Dashboard(guardian: g), "overview", 940, 610)
try render(Dashboard(guardian: g, page: .apps), "apps", 940, 610)
try render(Dashboard(guardian: g, page: .settings), "settings", 940, 610)
let path = "/System/Applications/Notes.app"
let sample = Entry(id: "test.entry", name: "Notes", path: path)
let disabled = Entry(id: "test.disabled", name: "Mail", path: path, enabled: false)
precondition(NotificationPrivacy.protectedNames([disabled, sample]) == ["Notes"])
precondition(NotificationPrivacy.protectedNames([disabled]).isEmpty)
g.apps = [sample]
try render(Dashboard(guardian: g, page: .settings), "privacy-settings", 860, 580)
controller.menuNeedsUpdate(menu)
precondition(actions[2].isEnabled && menu.items[0].title.contains("1 protected app"))
precondition(Guardian(defaults: store).count == 1)
g.apps[0].enabled = false
precondition(g.count == 0)
g.apps = (1...1000).map { Entry(id: "test.\($0)", name: "Test \($0)", path: path) }
precondition(g.count == 1000)
let prompt = Unlock(
  title: "Add apps to Veyl", icon: app.applicationIconImage,
  context: LAContext(), companion: false, cancel: {}, fallback: {})
let panel = UnlockPanel(view: prompt)
let size = panel.contentView!.fittingSize
precondition(panel.contentView!.bounds.size == size)
try render(prompt, "unlock", Int(size.width), Int(ceil(size.height)))
print("Menu, launch, persistence, bulk count and rendering checks passed")

let salt = Data(repeating: 42, count: 16)
let record = AppPassword.record("test-only-password", salt: salt)!
precondition(AppPassword.matches("test-only-password", stored: record))
precondition(!AppPassword.matches("wrong-password", stored: record))
precondition(!AppPassword.matches("test-only-password", stored: Data()))
precondition(
  AppPassword.record("test-only-password", salt: Data(repeating: 1, count: 16)) != record)
print("Password verification checks passed")
precondition(
  AppPassword.valid("0123") && AppPassword.valid("123456") && AppPassword.valid("password"))
precondition(!AppPassword.valid("123") && !AppPassword.valid("abcd") && !AppPassword.valid("12a3"))
let metadata = Bundle(path: "build/Build/Products/Release/Veyl.app")?.infoDictionary ?? [:]
func renderDialog<V: View>(_ view: V, _ name: String, width: CGFloat = VeylLayout.dialogWidth)
  throws
{
  let size = NSHostingView(rootView: view).fittingSize
  print(name, size)
  precondition(size.width == width && size.height > 208)
  try render(view, name, Int(width), Int(ceil(size.height)))
}
try renderDialog(AboutVeyl(info: metadata), "about")
try renderDialog(PasswordEditor(guardian: g), "editor", width: 352)
try render(
  HStack {
    Button("Cancel") {}.veylButton(dialog: true)
    Button("Continue") {}.veylButton(primary: true, dialog: true).disabled(true)
    Button("Continue") {}.veylButton(primary: true, dialog: true)
  }.padding().background(Color(white: 0.12)), "continue", 390, 70)
func fakeWindow(_ number: Int, _ pid: Int, _ x: CGFloat) -> [String: Any] {
  [
    kCGWindowOwnerPID as String: NSNumber(value: pid), kCGWindowLayer as String: 0,
    kCGWindowNumber as String: number,
    kCGWindowBounds as String: CGRect(x: x, y: 30, width: 480, height: 320)
      .dictionaryRepresentation,
  ]
}
let guardTest = WindowGuard()
func simulate(_ list: [[String: Any]]) {
  guardTest.update(list, pid: 71, name: "Visual Studio Code", top: 900, unlock: {})
}
simulate([fakeWindow(1, 71, 50), fakeWindow(2, 72, 0)])
precondition(guardTest.panels.count == 1 && guardTest.panels[1]?.isOpaque == true)
precondition(guardTest.panels[1]?.ignoresMouseEvents == false)
simulate([fakeWindow(1, 71, -540), fakeWindow(3, 71, 80)])
precondition(guardTest.panels.count == 2 && guardTest.panels[1]?.frame.minX == -540)
simulate([fakeWindow(3, 71, 80)])
precondition(guardTest.panels.count == 1 && guardTest.panels[1] == nil)
guardTest.stop()
precondition(guardTest.panels.isEmpty)
print("Window cover filtering, late windows, movement and cleanup passed")
store.set(true, forKey: "passwordOnly")
let strictGuardian = Guardian(defaults: store)
precondition(strictGuardian.passwordOnly && strictGuardian.hasPassword)
strictGuardian.changePassword(nil)
precondition(!strictGuardian.saving && strictGuardian.hasPassword)
let strictPrompt = Unlock(
  title: "Unlock Visual Studio Code", icon: app.applicationIconImage, context: nil,
  companion: false, custom: true, passwordOnly: true, check: { _, _ in }, cancel: {}, fallback: {})
var mixedPrompt = strictPrompt
mixedPrompt.passwordOnly = false
precondition(
  NSHostingView(rootView: strictPrompt).fittingSize.height
    < NSHostingView(rootView: mixedPrompt).fittingSize.height)
try render(Dashboard(guardian: strictGuardian, page: .settings), "strict-settings", 940, 610)
print("Password-only persistence, removal guard and fallback visibility passed")

try renderDialog(strictPrompt, "strict")
try renderDialog(mixedPrompt, "mixed")
let confirmMode = Unlock(
  title: "Allow Mac authentication", icon: app.applicationIconImage, context: nil,
  companion: false, custom: true, passwordOnly: true, check: { _, _ in }, cancel: {}, fallback: {})
try renderDialog(confirmMode, "mode")
let quick = MenuPopover(guardian: g, menu: menu, close: {})
let popoverSize = NSHostingView(rootView: quick).fittingSize
try render(quick, "quick", 266, Int(ceil(popoverSize.height)))
print("Popover layout", popoverSize)
let waiting = Unlock(
  title: "Unlock Safari", icon: app.applicationIconImage, context: nil,
  companion: false, waitingForMac: true, cancel: {}, fallback: {})
let waitingPanel = UnlockPanel(view: waiting)
precondition(!waitingPanel.canBecomeKey)
precondition(!g.paused)
try renderDialog(waiting, "waiting")
try render(Dashboard(guardian: g, page: .apps), "compact-dashboard", 860, 580)
precondition(waitingPanel.animationBehavior == .none)
print("Compact dashboard and immediate panel presentation configuration passed")

import AppKit

let app = NSApplication.shared
let coordinator = Coordinator()
app.delegate = coordinator
app.setActivationPolicy(.accessory)
app.run()

import AppKit

let app = NSApplication.shared
let controller = CompanionApp()
app.setActivationPolicy(.accessory)
app.delegate = controller
app.run()

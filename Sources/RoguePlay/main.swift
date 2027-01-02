import AppKit
import Engine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var loop: GameLoop?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let loop = GameLoop()
        self.loop = loop
        loop.start()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()

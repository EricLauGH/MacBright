// Entry point for Extra Brightness v2.
//
// Built with `swiftc -parse-as-library`, so the entry point is an
// @main type. With no recognised flag it runs as a menu-bar app
// (LSUIElement); with --status / --on / --off it acts as a CLI and
// exits without showing UI.

import AppKit

@main
struct ExtraBrightnessMain {
    static func main() {
        let arguments = CommandLine.arguments
        if arguments.contains("--status") {
            CLI.printStatus()
            return
        }
        if arguments.contains("--off") {
            CLI.turnOff()
            return
        }
        if arguments.contains("--on") {
            CLI.turnOn()
            return
        }

        let delegate = AppDelegate()
        let app = NSApplication.shared
        app.delegate = delegate
        // Menu-bar only: no Dock icon, no app-switcher entry. (The
        // built app also sets LSUIElement in Info.plist; setting the
        // policy here covers running the bare binary in Terminal.)
        app.setActivationPolicy(.accessory)
        // `delegate` is a local, but main() does not return until the
        // app exits (app.run() blocks), so it stays alive throughout.
        app.run()
    }
}

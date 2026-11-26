// App delegate for Extra Brightness v2 (menu-bar app).
//
// Responsibilities:
//   - Single-instance protection: a second launch activates the
//     running instance and exits, so two instances can never stack
//     gamma multipliers.
//   - Signal safety: SIGTERM / SIGINT / SIGHUP restore the system
//     colour settings before the process exits.
//   - CLI bridge: DistributedNotifications from `--on` / `--off`
//     invocations turn the running instance on or off.
//   - Restore on quit via applicationWillTerminate.

import AppKit
import CoreGraphics
import Foundation

final class AppDelegate: NSObject, NSApplicationDelegate {
    let controller = BrightnessController()
    private var statusController: StatusItemController?
    private var settingsWindowController: SettingsWindowController?
    private var aboutWindowController: AboutWindowController?
    private var signalSources: [DispatchSourceSignal] = []
    private var distributedObservers: [NSObjectProtocol] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Single-instance protection.
        let myPID = ProcessInfo.processInfo.processIdentifier
        let others = NSRunningApplication
            .runningApplications(withBundleIdentifier: EBConstants.bundleID)
            .filter { $0.processIdentifier != myPID }
        if let other = others.first {
            other.activate(options: [])
            NSApp.terminate(nil)
            return
        }

        installSignalHandlers()
        installDistributedObservers()
        statusController = StatusItemController(controller: controller)

        // Resume the saved ON state, if that is how the app was
        // left — unless the "Restore last state on launch" setting
        // (Settings window, v2.4) is off, in which case the app
        // always starts OFF regardless of the persisted flag.
        if controller.persistedEnabledLoaded && controller.restoreLastStateEnabled {
            controller.setEnabled(true)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Synchronous restore: quitting must never leave a scaled gamma
        // table installed. CGDisplayRestoreColorSyncSettings is a plain
        // C call, safe to make directly here.
        controller.shutdown()
        CGDisplayRestoreColorSyncSettings()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Menu-bar app: closing a window (there normally is none) must
        // never quit the app.
        false
    }

    /// Custom About window (v2.4) — replaces the standard About
    /// panel so it can carry the app icon, version, developer credit
    /// and the Ko-fi Support button.
    @objc func showAboutPanel() {
        if aboutWindowController == nil {
            aboutWindowController = AboutWindowController(controller: controller)
        }
        aboutWindowController?.show(controller: controller)
    }

    /// Settings window (v2.4) — opened from the popover's gear
    /// button. Hosts Launch at Login (SMAppService) and the
    /// restore-last-state preference.
    @objc func showSettings() {
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController(controller: controller)
        }
        settingsWindowController?.show(controller: controller)
    }

    // MARK: Signals

    /// Ignores SIGTERM/SIGINT/SIGHUP at the C level and handles them
    /// through dispatch sources on the main queue instead, so the
    /// handler can safely restore colour settings and exit cleanly.
    private func installSignalHandlers() {
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler {
                CGDisplayRestoreColorSyncSettings()
                exit(0)
            }
            source.resume()
            signalSources.append(source)
        }
    }

    // MARK: Distributed notifications (CLI bridge)

    private func installDistributedObservers() {
        let centre = DistributedNotificationCenter.default()
        distributedObservers.append(centre.addObserver(
            forName: NSNotification.Name(EBConstants.turnOffNotification),
            object: nil, queue: .main) { [weak self] _ in
            self?.controller.setEnabled(false)
        })
        distributedObservers.append(centre.addObserver(
            forName: NSNotification.Name(EBConstants.turnOnNotification),
            object: nil, queue: .main) { [weak self] _ in
            self?.controller.setEnabled(true)
        })
    }
}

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
    private var displaysWindowController: DisplaysWindowController?
    private var signalSources: [DispatchSourceSignal] = []
    private var distributedObservers: [NSObjectProtocol] = []
    private var homeEndKeyMonitor: Any?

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
        installHomeEndKeyMonitor()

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

    /// Displays window (v2.6) — the main-display switcher, opened
    /// from the popover's Displays row and from the right-click
    /// menu's "Displays…" item.
    @objc func showDisplays() {
        if displaysWindowController == nil {
            displaysWindowController = DisplaysWindowController(controller: controller)
        }
        displaysWindowController?.show(controller: controller)
    }

    // MARK: Home / End keys (v2.6)

    /// Home/End jump for the brightness slider: Home (keyCode 115)
    /// goes to 1.0x, End (keyCode 119) goes to 2.0x.
    ///
    /// Scope is deliberately narrow. The local monitor only acts
    /// while ALL of these hold:
    ///   - the event is Home or End;
    ///   - the popover is currently shown AND its window is the key
    ///     window — so the keys do nothing while the Settings or
    ///     Displays windows (or any other app window) are key;
    ///   - the key window's first responder is not a text field /
    ///     text view (the app has none, but the guard keeps the
    ///     monitor safe if one is ever added).
    /// A handled event is consumed (nil is returned); anything else
    /// passes through untouched.
    ///
    /// Arrow keys are NOT handled here on purpose: when the SwiftUI
    /// slider is focused, its native arrow handling already steps
    /// by exactly one detent (the slider's step is 0.1). A global
    /// arrow handler would fire in addition and double-step.
    private func installHomeEndKeyMonitor() {
        homeEndKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            guard event.keyCode == 115 || event.keyCode == 119 else { return event }
            guard let statusController = self.statusController,
                  statusController.isPopoverShown,
                  let popoverWindow = statusController.popoverWindow,
                  NSApp.keyWindow === popoverWindow else { return event }
            if let responder = popoverWindow.firstResponder,
               responder is NSText || responder is NSTextView {
                return event
            }
            self.controller.setFactor(event.keyCode == 115
                ? BrightnessController.minFactor
                : BrightnessController.hardCap)
            return nil
        }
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

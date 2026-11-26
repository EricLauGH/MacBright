// Settings and About windows for Extra Brightness v2.4.
//
// Two small separate windows (macOS convention, chosen in the brief):
//   - Settings (~320 pt, grouped Form): Launch at Login backed by
//     SMAppService.mainApp — the toggle always reflects the REAL
//     registration status, read on open and re-read after every
//     register/unregister attempt; failure is surfaced inline with a
//     button that opens the Login Items settings pane. Plus the
//     "Restore last state on launch" preference, version/build,
//     developer credit, and the Ko-fi support link.
//   - About (custom, replaces the standard About panel): app icon,
//     name, version 2.4.0, developer credit, and a Support button
//     opening the same Ko-fi URL. No other donation UI anywhere.
//
// All strings go through the controller's localization table.

import AppKit
import ServiceManagement
import SwiftUI

// MARK: - Window controllers

/// Lazily builds and shows the Settings window; reused across opens
/// so its position and state survive.
final class SettingsWindowController: NSWindowController {
    init(controller: BrightnessController) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 300),
            styleMask: [.titled, .closable],
            backing: .buffered, defer: false)
        window.title = controller.t("settings")
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(
            rootView: SettingsView(controller: controller))
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(controller: BrightnessController) {
        window?.title = controller.t("settings")
        NSApp.activate(ignoringOtherApps: true)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }
}

/// Custom About window (v2.4) replacing the standard About panel.
final class AboutWindowController: NSWindowController {
    init(controller: BrightnessController) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 340),
            styleMask: [.titled, .closable],
            backing: .buffered, defer: false)
        window.title = controller.t("about")
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(
            rootView: AboutView(controller: controller))
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(controller: BrightnessController) {
        window?.title = controller.t("about")
        NSApp.activate(ignoringOtherApps: true)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }
}

// MARK: - Settings view

struct SettingsView: View {
    @ObservedObject var controller: BrightnessController

    /// Launch-at-Login toggle state. This is NEVER a stored
    /// preference: it is read from SMAppService.mainApp.status when
    /// the view appears and re-read after every change attempt, and
    /// the toggle is set from that result — the UI cannot pretend a
    /// registration succeeded when it did not.
    @State private var launchAtLoginOn = false
    @State private var showLoginError = false

    /// "Restore last state on launch" — a real UserDefaults-backed
    /// preference (default true), read by the app delegate at launch
    /// and by BrightnessController.restoreLastStateEnabled.
    @AppStorage("EB.restoreLastState") private var restoreLastState = true

    var body: some View {
        Form {
            Section {
                Toggle(controller.t("launchAtLogin"), isOn: Binding(
                    get: { launchAtLoginOn },
                    set: { attemptLaunchAtLogin($0) }))
                if showLoginError {
                    VStack(alignment: .leading, spacing: Theme.spacingS) {
                        Text(controller.t("loginItemsError"))
                            .font(.caption)
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                        Button(controller.t("openLoginItems")) {
                            if let url = URL(string: EBConstants.loginItemsSettingsURLString) {
                                NSWorkspace.shared.open(url)
                            }
                        }
                        .font(.caption)
                    }
                }
                Toggle(controller.t("restoreLastState"), isOn: $restoreLastState)
            }

            Section {
                LabeledContent(controller.t("version")) {
                    Text(EBConstants.appVersion)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                LabeledContent(controller.t("build")) {
                    Text(EBConstants.appBuild)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Text("\(controller.t("developedBy")) Eric Lau · gogoericlou@gmail.com")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button(action: openSupport) {
                    Label(controller.t("supportButton"), systemImage: "cup.and.saucer.fill")
                }
                .accessibilityLabel(controller.t("supportA11y"))
            }
        }
        .formStyle(.grouped)
        .frame(width: 340)
        .onAppear { refreshLaunchAtLoginStatus() }
    }

    // MARK: Launch at Login (SMAppService)

    /// Reads the real registration status and mirrors it in the UI.
    /// `.enabled` is the only state shown as ON; `.requiresApproval`
    /// counts as not enabled (the user still has to approve it in
    /// System Settings) and surfaces the inline error row.
    private func refreshLaunchAtLoginStatus() {
        let status = SMAppService.mainApp.status
        launchAtLoginOn = (status == .enabled)
        if status == .requiresApproval { showLoginError = true }
    }

    /// Registers or unregisters the main app as a login item, then
    /// RE-READS the status and sets the toggle from the result. Any
    /// thrown error, or a resulting status that is not `.enabled`
    /// when enabling was requested, shows the inline failure row.
    private func attemptLaunchAtLogin(_ desired: Bool) {
        do {
            if desired {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            showLoginError = false
        } catch {
            showLoginError = true
        }
        // Read back the truth, whatever the call claimed.
        let status = SMAppService.mainApp.status
        launchAtLoginOn = (status == .enabled)
        if desired && status != .enabled {
            showLoginError = true
        }
    }

    private func openSupport() {
        if let url = URL(string: EBConstants.supportURLString) {
            NSWorkspace.shared.open(url)
        }
    }
}

// MARK: - About view

struct AboutView: View {
    @ObservedObject var controller: BrightnessController

    var body: some View {
        VStack(spacing: Theme.spacingM) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
                .accessibilityLabel(controller.t("appTitle"))
            Text(controller.t("appTitle"))
                .font(.title2.weight(.bold))
            Text("\(controller.t("version")) \(EBConstants.appVersion) (\(EBConstants.appBuild))")
                .font(.callout)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Text("\(controller.t("developedBy")) Eric Lau · gogoericlou@gmail.com")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button(action: {
                if let url = URL(string: EBConstants.supportURLString) {
                    NSWorkspace.shared.open(url)
                }
            }) {
                Label(controller.t("supportButton"), systemImage: "cup.and.saucer.fill")
                    .font(.callout.weight(.semibold))
                    .padding(.horizontal, Theme.spacingL)
                    .padding(.vertical, Theme.spacingS)
                    .background(Capsule().fill(Theme.amberGradient))
                    .foregroundStyle(Color.white)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(controller.t("supportA11y"))
        }
        .padding(Theme.spacingXL)
        .frame(width: 320)
    }
}

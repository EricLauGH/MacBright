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
        // v2.5: pin the content size explicitly every time the
        // window is shown, so it can never open collapsed/empty.
        window?.setContentSize(NSSize(width: 340, height: 300))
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

    // v2.5 FIX — the Settings window opened EMPTY in v2.4. Cause:
    // the old body was a SwiftUI `Form`, and a Form is a scroll
    // view; scroll views have no intrinsic height, so inside an
    // NSHostingController in a hand-built NSWindow the form
    // collapsed to zero height and the window showed nothing.
    // The body is now a plain fixed-size VStack of two grouped
    // boxes (same look as the grouped Form, same controls, same
    // bindings) with an explicit width AND height, which cannot
    // collapse. Do not turn this back into a Form/List/ScrollView
    // without also giving the hosting controller a fixed size.
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.spacingM) {
            settingsGroup {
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
                Divider()
                Toggle(controller.t("restoreLastState"), isOn: $restoreLastState)
            }

            settingsGroup {
                infoRow(controller.t("version"), EBConstants.appVersion)
                Divider()
                infoRow(controller.t("build"), EBConstants.appBuild)
                Divider()
                Text("\(controller.t("developedBy")) Eric Lau · gogoericlou@gmail.com")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Button(action: openSupport) {
                Label(controller.t("supportButton"), systemImage: "cup.and.saucer.fill")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(Theme.amberDeep)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(controller.t("supportA11y"))

            Spacer(minLength: 0)
        }
        .padding(Theme.spacingL)
        .frame(width: 340, height: 300, alignment: .topLeading)
        .onAppear { refreshLaunchAtLoginStatus() }
    }

    /// One rounded "grouped form" box: rows stacked with padding,
    /// a material fill and a hairline outline.
    private func settingsGroup<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Theme.spacingS) {
            content()
        }
        .padding(Theme.spacingM)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.ultraThinMaterial))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Theme.hairline, lineWidth: 1))
    }

    /// "Version ............ 2.5.0" — label left, value right.
    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .monospacedDigit()
        }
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
        .frame(width: 320, height: 340)
    }
}

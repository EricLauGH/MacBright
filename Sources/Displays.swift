// Main-display switcher for Extra Brightness (v2.6, new).
//
// A one-click way to choose which connected screen is the macOS
// main display, without opening System Settings:
//
//   * The popover carries a compact row (after the Recommended
//     section, before the notes/support cards) with a miniature
//     arrangement preview — rectangles at TRUE relative scale with
//     a "Main" badge on the current main display — and a Manage
//     affordance that opens the dedicated Displays window, so the
//     switcher is never more than one click away from the popover.
//   * The Displays window draws every active display as a
//     rectangle sized by its actual pixel resolution and placed by
//     its real CoreGraphics origin, labels it (name, resolution,
//     Built-in / External), marks exactly one as Main, and puts a
//     "Set as Main" button under each non-main rectangle.
//   * Switching is a CoreGraphics display-configuration
//     transaction: CGBeginDisplayConfiguration, one
//     CGConfigureDisplayOrigin per display (every origin shifted by
//     the target's origin, so the target lands on (0, 0) and the
//     relative arrangement is preserved), then
//     CGCompleteDisplayConfiguration(.permanently). No confirmation
//     dialog, no restart; the panel reloads immediately and the
//     badge/buttons swap.
//   * Brightness survival: after a successful switch the manager
//     asks the BrightnessController to re-establish extra
//     brightness for the new arrangement
//     (reapplyAfterDisplayConfigurationChange). If the controller
//     ends up off, the window says so in one line — the screen is
//     never left boosted and unmanaged.
//   * Hot-plug / sleep / resolution changes: the manager registers
//     a CGDisplay reconfiguration callback plus the
//     didChangeScreenParameters notification and rebuilds the whole
//     list from CGGetActiveDisplayList after every change, so no
//     stale rectangle or dead button can survive.
//   * With only one display connected there is nothing to switch:
//     the window shows a single explanatory sentence and NO
//     Set-as-Main button exists anywhere.
//
// No additional permissions or entitlements are needed (the app is
// not sandboxed); failures surface inline with the real CGError
// code instead of failing silently.

import AppKit
import Combine
import CoreGraphics
import SwiftUI

// MARK: - Display snapshot

/// One active display, snapshotted from CoreGraphics (never from
/// window geometry): identity, name, pixel resolution, current
/// bounds (origin + size in points) and main / built-in flags.
struct DisplayInfo: Identifiable, Equatable {
    let id: CGDirectDisplayID
    let name: String
    let pixelWidth: Int
    let pixelHeight: Int
    /// Current bounds in global display coordinates (points).
    let bounds: CGRect
    let isMain: Bool
    let isBuiltIn: Bool

    var resolutionText: String { "\(pixelWidth) × \(pixelHeight)" }
}

// MARK: - Arrangement layout

/// Turns display snapshots into canvas rectangles.
///
/// Sizing choice (documented per the v2.6 brief): a rectangle's
/// SIZE comes from its pixel resolution, so a 3456×2234 panel and
/// a 2560×1440 monitor appear at their true relative sizes.
/// POSITION comes from the CoreGraphics origins (points), converted
/// into the same pixel space per display by that display's own
/// scale (pixelWidth / bounds.width — 2 on Retina panels, 1 on
/// typical externals), so mixed-DPI arrangements stay consistent.
/// The union of the pixel-space rectangles is then scaled to fit
/// the requested canvas, preserving relative positions.
enum DisplayLayout {
    struct Placed {
        let info: DisplayInfo
        let rect: CGRect
    }

    static func compute(_ displays: [DisplayInfo], maxSize: CGSize)
        -> (placed: [Placed], size: CGSize)
    {
        guard !displays.isEmpty else { return ([], .zero) }

        let pixelRects: [CGRect] = displays.map { d in
            let sx = d.bounds.width > 0
                ? CGFloat(d.pixelWidth) / d.bounds.width : 1
            let sy = d.bounds.height > 0
                ? CGFloat(d.pixelHeight) / d.bounds.height : sx
            return CGRect(x: d.bounds.origin.x * sx,
                          y: d.bounds.origin.y * sy,
                          width: CGFloat(d.pixelWidth),
                          height: CGFloat(d.pixelHeight))
        }
        let union = pixelRects.reduce(CGRect.null) { $0.union($1) }
        guard union.width > 0, union.height > 0 else { return ([], .zero) }

        let scale = min(maxSize.width / union.width,
                        maxSize.height / union.height)
        var placed: [Placed] = []
        for (index, info) in displays.enumerated() {
            let r = pixelRects[index]
            placed.append(Placed(
                info: info,
                rect: CGRect(x: (r.minX - union.minX) * scale,
                             y: (r.minY - union.minY) * scale,
                             width: r.width * scale,
                             height: r.height * scale)))
        }
        return (placed, CGSize(width: union.width * scale,
                               height: union.height * scale))
    }
}

// MARK: - Manager (enumeration, switching, hot-plug reload)

final class DisplayManager: ObservableObject {
    @Published private(set) var displays: [DisplayInfo] = []
    /// One-line success notice (which flavour depends on whether
    /// extra brightness survived the switch).
    @Published var notice: String?
    /// Inline failure line with the real CGError code.
    @Published var errorMessage: String?

    private let controller: BrightnessController
    private var notificationObserver: NSObjectProtocol?
    private var reloadWorkItem: DispatchWorkItem?

    init(controller: BrightnessController) {
        self.controller = controller
        reload()
        // Rebuild on any display reconfiguration (hot-plug,
        // clamshell, resolution change, display sleep/wake, and our
        // own main-display switch). The C callback covers changes
        // the notification misses; both feed the same debounced
        // reload, and every reload re-enumerates from scratch.
        CGDisplayRegisterReconfigurationCallback(
            DisplayManager.reconfigurationCallback,
            Unmanaged.passUnretained(self).toOpaque())
        notificationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main) { [weak self] _ in
            self?.scheduleReload()
        }
    }

    deinit {
        CGDisplayRemoveReconfigurationCallback(
            DisplayManager.reconfigurationCallback,
            Unmanaged.passUnretained(self).toOpaque())
        if let notificationObserver {
            NotificationCenter.default.removeObserver(notificationObserver)
        }
        reloadWorkItem?.cancel()
    }

    private static let reconfigurationCallback: CGDisplayReconfigurationCallBack = {
        _, flags, userInfo in
        // Ignore the "begin" half of a configuration change; reload
        // once the change has been applied.
        guard let userInfo, !flags.contains(.beginConfigurationFlag) else { return }
        let manager = Unmanaged<DisplayManager>.fromOpaque(userInfo)
            .takeUnretainedValue()
        manager.scheduleReload()
    }

    /// Debounced reload (~300 ms), always on the main queue, always
    /// a full rebuild — a disconnected display simply vanishes from
    /// the list, taking its button with it.
    private func scheduleReload() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.reloadWorkItem?.cancel()
            let item = DispatchWorkItem { [weak self] in self?.reload() }
            self.reloadWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: item)
        }
    }

    /// Re-enumerates every active display from CoreGraphics.
    func reload() {
        displays = DisplayManager.enumerateActiveDisplays()
    }

    static func enumerateActiveDisplays() -> [DisplayInfo] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0
        else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success
        else { return [] }
        return ids.map { id in
            let bounds = CGDisplayBounds(id)
            let mode = CGDisplayCopyDisplayMode(id)
            return DisplayInfo(
                id: id,
                name: screenName(for: id) ?? "Display \(id)",
                pixelWidth: mode?.pixelWidth ?? Int(bounds.width),
                pixelHeight: mode?.pixelHeight ?? Int(bounds.height),
                bounds: bounds,
                isMain: CGDisplayIsMain(id) != 0,
                isBuiltIn: CGDisplayIsBuiltin(id) != 0)
        }
    }

    /// Display name via the matching NSScreen (same NSScreenNumber
    /// mapping the engine uses); nil when no screen matches.
    private static func screenName(for displayID: CGDirectDisplayID) -> String? {
        for screen in NSScreen.screens {
            if DisplayLocator.displayID(for: screen) == displayID {
                return screen.localizedName
            }
        }
        return nil
    }

    // MARK: Switching the main display

    /// Makes `target` the macOS main display in one click.
    ///
    /// Transaction: begin a configuration, shift EVERY display's
    /// origin by the target's current origin (so the target lands
    /// exactly on (0, 0) and the side-by-side arrangement is
    /// preserved), then complete permanently. Any CGError aborts
    /// (cancelling the transaction where one is open) and is
    /// surfaced inline with its code.
    func setMainDisplay(_ target: DisplayInfo) {
        guard !target.isMain, displays.count > 1 else { return }
        let wasEnabled = controller.isEnabled

        var config: CGDisplayConfigRef?
        let beginError = CGBeginDisplayConfiguration(&config)
        guard beginError == .success, let config else {
            fail(beginError)
            return
        }
        for display in displays {
            let newX = Int32((display.bounds.origin.x - target.bounds.origin.x).rounded())
            let newY = Int32((display.bounds.origin.y - target.bounds.origin.y).rounded())
            let error = CGConfigureDisplayOrigin(config, display.id, newX, newY)
            guard error == .success else {
                CGCancelDisplayConfiguration(config)
                fail(error)
                return
            }
        }
        let completeError = CGCompleteDisplayConfiguration(config, .permanently)
        guard completeError == .success else {
            fail(completeError)
            return
        }

        errorMessage = nil
        // Re-establish extra brightness for the new arrangement
        // BEFORE reporting, so the notice tells the truth: the
        // controller either re-applied (still on) or turned itself
        // off cleanly inside the reapply pass — never boosted and
        // unmanaged.
        controller.reapplyAfterDisplayConfigurationChange()
        // Re-render immediately: badge and button states swap in
        // the same interaction. (The reconfiguration callback will
        // reload again ~300 ms later once the system settles.)
        reload()

        if wasEnabled && controller.isEnabled {
            notice = controller.t("displaySwitchedBrightnessOn")
        } else if wasEnabled {
            notice = controller.t("displaySwitchedBrightnessOff")
        } else {
            notice = controller.t("displaySwitched")
        }
    }

    private func fail(_ error: CGError) {
        notice = nil
        errorMessage = String(
            format: controller.t("displaySwitchFailedFormat"),
            Int32(error.rawValue))
    }
}

// MARK: - Shared rectangle drawing

/// One display rectangle: name, resolution and Built-in/External
/// label inside; the main display gets the amber accent outline
/// plus the small "Main" badge. Used at full size in the Displays
/// window; the popover preview uses the same styling without text.
private struct DisplayRectView: View {
    let info: DisplayInfo
    let controller: BrightnessController
    var showText: Bool = true

    var body: some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.primary.opacity(0.07))
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(info.isMain ? Theme.amber : Theme.hairline,
                        lineWidth: info.isMain ? 2 : 1)
            if showText {
                VStack(spacing: 2) {
                    Text(info.name)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(info.resolutionText)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    Text(info.isBuiltIn ? controller.t("builtInLabel")
                                        : controller.t("externalLabel"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(Theme.spacingS)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if info.isMain {
                Text(controller.t("mainBadge"))
                    .font(.system(size: showText ? 9 : 8, weight: .bold))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Theme.amber))
                    .foregroundStyle(Color.white)
                    .padding(4)
            }
        }
    }
}

/// The arrangement canvas: rectangles at true relative scale in
/// their real spatial arrangement, optionally with the Set-as-Main
/// button row under each rectangle (window only, and never when a
/// single display is connected).
private struct DisplayArrangementView: View {
    let displays: [DisplayInfo]
    let controller: BrightnessController
    let manager: DisplayManager?
    var showButtons: Bool = false
    var showText: Bool = true
    var maxSize: CGSize = CGSize(width: 448, height: 190)

    var body: some View {
        let layout = DisplayLayout.compute(displays, maxSize: maxSize)
        let buttonAllowance: CGFloat = showButtons ? 30 : 0
        ZStack(alignment: .topLeading) {
            ForEach(layout.placed, id: \.info.id) { placed in
                VStack(spacing: 6) {
                    DisplayRectView(info: placed.info,
                                    controller: controller,
                                    showText: showText)
                        .frame(width: placed.rect.width,
                               height: placed.rect.height)
                    if showButtons, let manager {
                        if placed.info.isMain {
                            Button(action: {}) {
                                Label(controller.t("mainDisplay"),
                                      systemImage: "checkmark")
                                    .font(.caption.weight(.semibold))
                            }
                            .disabled(true)
                            .frame(height: 20)
                        } else {
                            Button(controller.t("setAsMain")) {
                                manager.setMainDisplay(placed.info)
                            }
                            .font(.caption.weight(.semibold))
                            .frame(height: 20)
                        }
                    }
                }
                .frame(width: placed.rect.width)
                .position(x: placed.rect.midX,
                          y: placed.rect.minY
                             + (placed.rect.height + buttonAllowance) / 2)
            }
        }
        .frame(width: layout.size.width,
               height: layout.size.height + buttonAllowance)
        .frame(maxWidth: .infinity)
        .padding(Theme.spacingS)
        .background(
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .fill(Color.primary.opacity(0.04)))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .stroke(Theme.hairline, lineWidth: 1))
    }
}

// MARK: - Popover preview (mini arrangement, no buttons)

/// Miniature arrangement for the popover row: the same proportional
/// rectangles, text-free, with the amber outline + badge on the
/// current main display. The list is refreshed by the popover view
/// whenever the screen configuration changes.
struct DisplaysPreview: View {
    let displays: [DisplayInfo]
    let controller: BrightnessController

    var body: some View {
        DisplayArrangementView(
            displays: displays,
            controller: controller,
            manager: nil,
            showButtons: false,
            showText: false,
            maxSize: CGSize(width: 300, height: 56))
    }
}

// MARK: - Displays window

/// Lazily builds and shows the Displays window; reused across
/// opens so its position survives. Same pattern as the Settings
/// window — fixed explicit content size (the v2.5 lesson: no
/// Form/ScrollView without a fixed size, or the window can open
/// collapsed).
final class DisplaysWindowController: NSWindowController {
    init(controller: BrightnessController) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 360),
            styleMask: [.titled, .closable],
            backing: .buffered, defer: false)
        window.title = controller.t("displaysTitle")
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(
            rootView: DisplaysView(controller: controller))
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(controller: BrightnessController) {
        window?.title = controller.t("displaysTitle")
        window?.setContentSize(NSSize(width: 480, height: 360))
        NSApp.activate(ignoringOtherApps: true)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct DisplaysView: View {
    @ObservedObject var controller: BrightnessController
    @StateObject private var manager: DisplayManager

    init(controller: BrightnessController) {
        self.controller = controller
        _manager = StateObject(wrappedValue: DisplayManager(controller: controller))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.spacingM) {
            HStack(spacing: Theme.spacingS) {
                Image(systemName: "display.2")
                    .foregroundStyle(.secondary)
                Text(controller.t("displaysTitle"))
                    .font(.headline)
                Spacer()
                Text(countText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if manager.displays.count > 1 {
                // The switcher: rectangles + one button each. The
                // current main's button is disabled and reads
                // "Main Display", so the panel explains itself and
                // the switch is reversible right here.
                DisplayArrangementView(
                    displays: manager.displays,
                    controller: controller,
                    manager: manager,
                    showButtons: true,
                    showText: true,
                    maxSize: CGSize(width: 424, height: 176))
            } else {
                // Single display: the arrangement (one rectangle,
                // no buttons) and one explanatory sentence. No
                // Set-as-Main affordance exists in this state.
                DisplayArrangementView(
                    displays: manager.displays,
                    controller: controller,
                    manager: nil,
                    showButtons: false,
                    showText: true,
                    maxSize: CGSize(width: 424, height: 176))
                Text(controller.t("displaysSingleNote"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let errorMessage = manager.errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let notice = manager.notice {
                Text(notice)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(Theme.spacingL)
        .frame(width: 480, height: 360, alignment: .topLeading)
        .onAppear { manager.reload() }
    }

    private var countText: String {
        manager.displays.count == 1
            ? controller.t("oneScreen")
            : String(format: controller.t("displaysCountFormat"),
                     manager.displays.count)
    }
}

// Brightness engine for Extra Brightness v2.
//
// Technique (public APIs only, documented in README.md):
//   1. A tiny, click-through window renders HDR (EDR) content through a
//      CAMetalLayer. Its presence puts the panel into EDR mode, the same
//      mode macOS uses whenever real HDR content is on screen.
//   2. While EDR mode is active, the display's CoreGraphics gamma table
//      is re-applied with every entry multiplied by the selected factor.
//      Values above 1.0 address the brightness range beyond SDR white.
//   3. Turning the feature off (or quitting, sleeping, or unplugging
//      the display) restores the system colour settings in full.
//
// Brightness is a stepped factor (1.0x-2.0x in 0.1x detents,
// v2.6) and 2.0x is a hard cap everywhere — no code path can apply
// the panel's raw potential headroom. A 4-second watchdog re-applies
// the table while ON and notices power-source changes.
//
// Threading: this controller is created once by the app delegate and is
// only ever touched from the main thread (UI actions, timers and the
// notification observers below all deliver on the main queue), so it
// deliberately does not use @MainActor — that keeps the AppKit delegate
// and CLI call sites simple.

import AppKit
import Combine
import CoreGraphics
import Darwin
import IOKit
import IOKit.ps
import Metal
import QuartzCore

// MARK: - Gamma table

/// A captured copy of one display's RGB gamma (transfer) table.
struct GammaTable {
    var red: [CGGammaValue]
    var green: [CGGammaValue]
    var blue: [CGGammaValue]
    var count: UInt32

    /// Returns a copy with every entry multiplied by `factor`.
    /// Entries are deliberately *not* clamped to 1.0: while the panel is
    /// in EDR mode, values above 1.0 are what address the extra headroom.
    func scaled(by factor: Double) -> GammaTable {
        let f = CGGammaValue(factor)
        return GammaTable(
            red: red.map { $0 * f },
            green: green.map { $0 * f },
            blue: blue.map { $0 * f },
            count: count
        )
    }
}

/// Reads the live gamma table of a display (used by `--status`).
enum GammaReader {
    /// Estimated current gamma scale: the largest entry in the live
    /// table. A stock table tops out at 1.0; a boosted table tops out
    /// near the applied step.
    static func currentScale(displayID: CGDirectDisplayID) -> Double? {
        let capacity: UInt32 = 256
        var r = [CGGammaValue](repeating: 0, count: Int(capacity))
        var g = [CGGammaValue](repeating: 0, count: Int(capacity))
        var b = [CGGammaValue](repeating: 0, count: Int(capacity))
        var sampleCount: UInt32 = 0
        let result = CGGetDisplayTransferByTable(displayID, capacity, &r, &g, &b, &sampleCount)
        guard result == .success, sampleCount > 0 else { return nil }
        let n = Int(sampleCount)
        let values = Array(r.prefix(n)) + Array(g.prefix(n)) + Array(b.prefix(n))
        guard let maxValue = values.max() else { return nil }
        return Double(maxValue)
    }
}

// MARK: - Display location

enum DisplayLocator {
    static func displayID(for screen: NSScreen) -> CGDirectDisplayID? {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        else { return nil }
        return CGDirectDisplayID(number.uint32Value)
    }

    /// The built-in screen if there is one, otherwise the main screen
    /// (same selection rule as v1). Only the chosen display is ever
    /// touched; external monitors are left alone.
    static func targetScreen() -> (screen: NSScreen, id: CGDirectDisplayID)? {
        let screens = NSScreen.screens
        let chosen = screens.first(where: { screen in
            guard let id = displayID(for: screen) else { return false }
            return CGDisplayIsBuiltin(id) != 0
        }) ?? NSScreen.main ?? screens.first
        guard let screen = chosen, let id = displayID(for: screen) else { return nil }
        return (screen, id)
    }
}

// MARK: - SDR ceiling estimate

/// Estimates the built-in XDR panel's SDR brightness ceiling in nits.
///
/// There is no public API that reports a panel's SDR nit ceiling, so
/// this is a documented heuristic based on the chip generation, read
/// via sysctl ("machdep.cpu.brand_string", e.g. "Apple M1 Pro"):
///   - M1 / M2 era XDR MacBook Pro: SDR ceiling ~500 nit
///   - M3 / M4 era XDR MacBook Pro: SDR ceiling ~600 nit
///     (the M4 panel can reach ~1000 nit outdoors in bright ambient
///     light; 600 is the normal indoor ceiling, so it is used here)
///   - Anything unknown: 500 (the most common XDR ceiling)
/// Every nit figure in the UI and README is derived from this estimate
/// and labelled with "≈" — it is an estimate, not a measurement.
enum SDREstimator {
    static func ceilingNits() -> Int {
        let brand = cpuBrandString().lowercased()
        if brand.contains("m3") || brand.contains("m4") { return 600 }
        return 500
    }

    /// The machine's chip brand string, e.g. "Apple M1 Pro", shown in
    /// the popover's Display check card (v2.2). Falls back to a generic
    /// label if sysctl returns nothing.
    static var chipBrand: String {
        let brand = cpuBrandString()
        return brand.isEmpty ? "Apple Silicon" : brand
    }

    private static func cpuBrandString() -> String {
        var size = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
        guard size > 0 else { return "" }
        var buffer = [CChar](repeating: 0, count: size)
        sysctlbyname("machdep.cpu.brand_string", &buffer, &size, nil, 0)
        return String(cString: buffer)
    }
}

// MARK: - Power source

/// Minimal IOKit power-source reader, polled by the watchdog so a
/// change between AC and battery re-applies the gamma table.
enum PowerSource {
    /// "AC Power", "Battery Power", or "Unknown".
    static func current() -> String {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return "Unknown" }
        for source in list {
            guard let description = IOPSGetPowerSourceDescription(info, source)?
                .takeUnretainedValue() as? [String: Any],
                  let state = description["Power Source State"] as? String
            else { continue }
            return state
        }
        return "Unknown"
    }
}

// MARK: - EDR trigger view

/// An NSView backed by a CAMetalLayer configured for EDR output.
/// Rendering a single clear colour whose components equal the current
/// brightness step is enough to make macOS treat the window as HDR
/// content and raise the panel into EDR mode. (Unchanged from v1.)
private final class EDRTriggerView: NSView {
    private let metalLayer = CAMetalLayer()
    private let commandQueue: MTLCommandQueue?

    /// The EDR value to render (1.0 = SDR white; higher = brighter).
    var brightnessValue: Double = 1.0 {
        didSet { render() }
    }

    override init(frame frameRect: NSRect) {
        let device = MTLCreateSystemDefaultDevice()
        commandQueue = device?.makeCommandQueue()
        super.init(frame: frameRect)

        metalLayer.device = device
        metalLayer.pixelFormat = .rgba16Float
        metalLayer.wantsExtendedDynamicRangeContent = true
        metalLayer.colorspace = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)
        // Linear EDR content needs no PQ/HLG tone-mapping metadata.
        metalLayer.edrMetadata = nil
        metalLayer.framebufferOnly = true
        metalLayer.contentsScale = NSScreen.main?.backingScaleFactor ?? 2.0

        wantsLayer = true
        layer = metalLayer
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layout() {
        super.layout()
        metalLayer.frame = bounds
        let scale = window?.screen?.backingScaleFactor ?? 2.0
        metalLayer.drawableSize = CGSize(width: bounds.width * scale,
                                         height: bounds.height * scale)
        render()
    }

    /// Draws one frame: a clear colour of (value, value, value, 1).
    func render() {
        guard let drawable = metalLayer.nextDrawable(),
              let buffer = commandQueue?.makeCommandBuffer() else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(
            red: brightnessValue, green: brightnessValue, blue: brightnessValue, alpha: 1.0)
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }
}

// MARK: - Controller

final class BrightnessController: ObservableObject {
    // The brightness model (v2.6): a stepped factor from 1.0 to a
    // hard cap of 2.0, in detents of 0.1 (eleven positions). Every
    // value that enters the model — slider, Recommended button, CLI,
    // stored preference — is snapped to the nearest detent and
    // clamped to [1.0, 2.0] (see snapAndClamp), and the gamma apply
    // path clamps once more as defense in depth, so no code path can
    // ever apply a factor above 2.0 or a non-detent value like 1.53x.
    // (This reverses the v2.4 free-drag decision: the v2.6 brief
    // explicitly ordered detents with the narrower 1.0-2.0 range.)
    static let hardCap: Double = 2.0
    static let minFactor: Double = 1.0
    static let recommendedFactor: Double = 1.3
    /// Distance between detents (v2.6).
    static let detentStep: Double = 0.1

    // User-facing state
    @Published var isEnabled: Bool = false
    @Published var factor: Double = BrightnessController.recommendedFactor
    @Published var statusMessage: String = ""

    /// UI language (v2.2): chosen with the flag row at the top of the
    /// popover, persisted in UserDefaults under "EB.language",
    /// default English. All popover strings go through `t(_:)`.
    @Published var language: AppLanguage = .en

    // Display facts (refreshed on launch and on display changes)
    @Published private(set) var displayName: String = "Built-in display"
    @Published private(set) var potentialHeadroom: Double = 1.0
    @Published private(set) var currentHeadroom: Double = 1.0
    @Published private(set) var sdrCeilingNits: Int = 500
    @Published private(set) var chipName: String = ""

    /// True when the saved preference said the app was ON at last quit;
    /// the app delegate re-enables once launch has finished.
    private(set) var persistedEnabledLoaded: Bool = false

    /// The feature is only meaningful when the panel reports EDR headroom.
    var isSupported: Bool { potentialHeadroom > 1.0 }

    /// The largest factor that may ever be applied: the hard cap, and
    /// never more than the panel's potential headroom. This is the ONLY
    /// place a maximum is computed, and it can never exceed 2.0.
    var maxFactor: Double { min(BrightnessController.hardCap, max(1.0, potentialHeadroom)) }

    /// Estimated peak output in nits for the readout: ceiling x factor
    /// while ON, plain ceiling while OFF.
    var peakNits: Int {
        let f = isEnabled ? factor : 1.0
        return Int((Double(sdrCeilingNits) * f).rounded())
    }

    /// Estimated nit equivalent of a factor: ceiling x factor, rounded.
    func nits(forFactor f: Double) -> Int {
        Int((Double(sdrCeilingNits) * f).rounded())
    }

    private var displayID: CGDirectDisplayID = CGMainDisplayID()
    private var capturedTable: GammaTable?
    private var triggerWindow: NSWindow?
    private var triggerView: EDRTriggerView?
    private var observers: [NSObjectProtocol] = []
    private var watchdog: Timer?
    private var lastPowerSource: String = PowerSource.current()
    private var resumeAfterWake: Bool = false

    // Screen-parameter change coalescing (v2.3, bug fix): turning the
    // feature ON itself allocates EDR headroom, which makes macOS post
    // didChangeScreenParametersNotification — sometimes several times
    // in a burst. Handling each one immediately (the old code disabled
    // the feature outright) made the app switch itself off. Pending
    // notifications are now debounced into a single handling pass.
    private var screenChangeWorkItem: DispatchWorkItem?
    private var lastScreenChangeHandled: Date = .distantPast

    // UserDefaults keys (v2) and the legacy continuous-factor keys that
    // the v2 migration reads once and removes.
    private let stepKey = "EB.factor"
    private let enabledKey = "EB.enabled"
    private let languageKey = "EB.language"
    private let legacyFactorKeys = ["EB.step", "EBFactor", "factor", "brightnessFactor"]

    init() {
        // Crash safety: if a previous run was killed while a scaled
        // gamma table was installed, that table survives the process.
        // Restore the system settings *before* we ever capture an
        // "original" table, so we never capture our own modification
        // as the baseline.
        CGDisplayRestoreColorSyncSettings()
        refreshDisplayInfo()
        loadPreferences()
        installObservers()
        startWatchdog()
        statusMessage = isSupported
            ? "Ready. Extra brightness is off."
            : "This display reports no EDR headroom, so extra brightness is unavailable."
    }

    // Note: observers and the watchdog are intentionally kept for the
    // app's whole lifetime (the controller is created once), so no
    // teardown is needed.

    // MARK: Preferences (model + migration)

    private func loadPreferences() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: stepKey) != nil {
            // Migration (v2.6): a value stored by an older build can
            // be up to 3.0 (the old cap) or a non-detent free-drag
            // value like 1.53. Snap + clamp brings it into the new
            // model on first launch — 2.5 and 3.0 both become 2.0 —
            // and the migrated value is written back below via the
            // normal save path when the state next changes.
            factor = BrightnessController.snapAndClamp(defaults.double(forKey: stepKey))
            defaults.set(factor, forKey: stepKey)
        } else if let legacy = legacyFactorKeys.compactMap({ key -> Double? in
            defaults.object(forKey: key) != nil ? defaults.double(forKey: key) : nil
        }).first {
            // Migration: an old stored value (e.g. 16.0 from v1)
            // snaps + clamps into the [1.0, 2.0] detent model.
            factor = BrightnessController.snapAndClamp(legacy)
            for key in legacyFactorKeys { defaults.removeObject(forKey: key) }
            defaults.set(factor, forKey: stepKey)
        } else {
            factor = BrightnessController.recommendedFactor
        }
        persistedEnabledLoaded = defaults.bool(forKey: enabledKey)
        if let savedLanguage = defaults.string(forKey: languageKey),
           let parsed = AppLanguage(rawValue: savedLanguage) {
            language = parsed
        }
    }

    // MARK: Language (v2.2)

    /// Localized string lookup for the popover: every user-facing
    /// string in the view goes through here.
    func t(_ key: String) -> String {
        Localization.text(language, key)
    }

    /// Switches the UI language immediately and persists the choice.
    func setLanguage(_ newLanguage: AppLanguage) {
        language = newLanguage
        UserDefaults.standard.set(newLanguage.rawValue, forKey: languageKey)
    }

    private func savePreferences() {
        let defaults = UserDefaults.standard
        defaults.set(factor, forKey: stepKey)
        defaults.set(isEnabled, forKey: enabledKey)
    }

    /// Clamps a value into [1.0, 2.0].
    static func clamp(_ value: Double) -> Double {
        min(max(value, minFactor), hardCap)
    }

    /// Snaps a value to the nearest 0.1 detent, then clamps the
    /// result into [1.0, 2.0] (v2.6). This is the single entry-point
    /// normaliser for the brightness model: setFactor and
    /// loadPreferences both route through it, so the stored,
    /// displayed and applied factor is always an exact detent inside
    /// the range — 2.5 and 3.0 become 2.0, 1.53 becomes 1.5 (the
    /// detent, not the old recommended value), 0.94 becomes 1.0.
    static func snapAndClamp(_ value: Double) -> Double {
        let snapped = (value / detentStep).rounded() * detentStep
        return clamp(snapped)
    }

    /// "Restore last state on launch" preference (Settings, v2.4),
    /// UserDefaults "EB.restoreLastState", default true. When false,
    /// the app delegate must start OFF even if the persisted enabled
    /// flag says the app was left on.
    var restoreLastStateEnabled: Bool {
        UserDefaults.standard.object(forKey: "EB.restoreLastState") as? Bool ?? true
    }

    // MARK: Display discovery

    /// Finds the built-in screen (falling back to the main screen) and
    /// re-reads its EDR headroom values and the SDR ceiling estimate.
    func refreshDisplayInfo() {
        guard let target = DisplayLocator.targetScreen() else {
            potentialHeadroom = 1.0
            currentHeadroom = 1.0
            return
        }
        displayID = target.id
        displayName = target.screen.localizedName
        potentialHeadroom = Double(target.screen.maximumPotentialExtendedDynamicRangeColorComponentValue)
        currentHeadroom = Double(target.screen.maximumExtendedDynamicRangeColorComponentValue)
        sdrCeilingNits = SDREstimator.ceilingNits()
        chipName = SDREstimator.chipBrand
    }

    // MARK: Enable / disable

    func setEnabled(_ enabled: Bool) {
        if enabled {
            enable()
        } else {
            disable(restoringGamma: true)
        }
        savePreferences()
    }

    private func enable() {
        refreshDisplayInfo()
        guard isSupported else {
            isEnabled = false
            statusMessage = "Not enabled: this display has no EDR headroom (potential is 1.0x)."
            return
        }
        // Capture the untouched table first; every later apply scales
        // from this baseline, never from an already-scaled table.
        guard let table = captureGammaTable() else {
            isEnabled = false
            statusMessage = "Could not read the display's gamma table, so nothing was changed."
            return
        }
        capturedTable = table
        isEnabled = true
        showTriggerWindow()
        // EDR headroom ramps up shortly after HDR content appears, so
        // apply now and once more after a short delay (EDR first, then
        // gamma — values above 1.0 are clamped until headroom exists).
        applyGamma()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, self.isEnabled else { return }
            self.refreshDisplayInfo()
            self.applyGamma()
        }
        statusMessage = "Extra brightness is on."
    }

    private func disable(restoringGamma: Bool) {
        isEnabled = false
        hideTriggerWindow()
        capturedTable = nil
        if restoringGamma {
            CGDisplayRestoreColorSyncSettings()
        }
        refreshDisplayInfo()
        statusMessage = "Extra brightness is off. Display settings restored."
    }

    /// Called on sleep and quit paths: leave no modified gamma behind.
    /// Does not touch the saved preferences, so a quit-while-on can be
    /// resumed on next launch and a sleep can be resumed on wake.
    func shutdown() {
        hideTriggerWindow()
        capturedTable = nil
        isEnabled = false
        CGDisplayRestoreColorSyncSettings()
    }

    // MARK: Factor selection (detented slider, v2.6)

    /// Sets the brightness factor: snapped to the nearest 0.1 detent
    /// and clamped to [1.0, 2.0], then, while ON, applied live.
    /// Called by the slider (which itself steps in 0.1 increments),
    /// by the Recommended button (1.3), by the Home/End key monitor
    /// in the app delegate, and by the CLI bridge — every path lands
    /// on an exact detent inside the range.
    func setFactor(_ newFactor: Double) {
        factor = BrightnessController.snapAndClamp(newFactor)
        savePreferences()
        if isEnabled { applyGamma() }
    }

    /// The "Recommended" button: back to 1.3x.
    func setRecommended() {
        setFactor(BrightnessController.recommendedFactor)
    }

    // MARK: Gamma handling

    private func captureGammaTable() -> GammaTable? {
        let capacity: UInt32 = 256
        var r = [CGGammaValue](repeating: 0, count: Int(capacity))
        var g = [CGGammaValue](repeating: 0, count: Int(capacity))
        var b = [CGGammaValue](repeating: 0, count: Int(capacity))
        var sampleCount: UInt32 = 0
        let result = CGGetDisplayTransferByTable(displayID, capacity, &r, &g, &b, &sampleCount)
        guard result == .success, sampleCount > 0 else { return nil }
        let n = Int(sampleCount)
        return GammaTable(red: Array(r.prefix(n)),
                          green: Array(g.prefix(n)),
                          blue: Array(b.prefix(n)),
                          count: sampleCount)
    }

    /// Re-applies the captured table multiplied by the current
    /// factor. The applied factor is min(clamp(factor), maxFactor):
    /// the explicit clamp here is defense in depth (v2.6) — even if
    /// some future code path set `factor` directly, the value that
    /// scales the gamma table can never exceed 2.0, and a 1.0 factor
    /// applies a neutral table.
    func applyGamma() {
        guard isEnabled, let table = capturedTable else { return }
        let applied = min(BrightnessController.clamp(factor), maxFactor)
        let scaled = table.scaled(by: applied)
        _ = CGSetDisplayTransferByTable(displayID, scaled.count,
                                        scaled.red, scaled.green, scaled.blue)
        triggerView?.brightnessValue = applied
        currentHeadroom = currentScreenHeadroom()
    }

    private func currentScreenHeadroom() -> Double {
        for screen in NSScreen.screens {
            if DisplayLocator.displayID(for: screen) == displayID {
                return Double(screen.maximumExtendedDynamicRangeColorComponentValue)
            }
        }
        return currentHeadroom
    }

    // MARK: Watchdog

    /// Every 4 seconds while the app runs: re-apply the table if ON
    /// (other gamma tools, the system, or a display reconfiguration may
    /// have overwritten it), and notice AC/battery changes.
    private func startWatchdog() {
        watchdog = Timer.scheduledTimer(withTimeInterval: 4.0, repeats: true) { [weak self] _ in
            self?.watchdogTick()
        }
    }

    private func watchdogTick() {
        let power = PowerSource.current()
        if power != lastPowerSource {
            lastPowerSource = power
            if isEnabled { applyGamma() }
        }
        if isEnabled {
            currentHeadroom = currentScreenHeadroom()
            applyGamma()
        }
    }

    // MARK: Trigger window

    private func showTriggerWindow() {
        hideTriggerWindow()
        guard let screen = NSScreen.screens.first(where: {
            DisplayLocator.displayID(for: $0) == displayID
        }) ?? NSScreen.main else { return }

        // A few pixels tucked into the top-left corner of the display.
        let size: CGFloat = 4
        let frame = screen.frame
        let rect = NSRect(x: frame.minX, y: frame.maxY - size, width: size, height: size)

        let view = EDRTriggerView(frame: NSRect(origin: .zero, size: rect.size))
        view.brightnessValue = min(BrightnessController.clamp(factor), maxFactor)

        let window = NSWindow(contentRect: rect,
                              styleMask: .borderless,
                              backing: .buffered,
                              defer: false)
        window.contentView = view
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true          // click-through
        window.level = .screenSaver               // above normal windows
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.isReleasedWhenClosed = false
        window.orderFrontRegardless()

        triggerView = view
        triggerWindow = window
        view.render()
    }

    private func hideTriggerWindow() {
        triggerWindow?.orderOut(nil)
        triggerWindow = nil
        triggerView = nil
    }

    // MARK: System observers

    private func installObservers() {
        let centre = NotificationCenter.default
        let workspace = NSWorkspace.shared.notificationCenter

        // Display configuration changes (v2.3, bug fix): this
        // notification also fires because of our OWN EDR allocation
        // when the feature turns on, and in bursts during ordinary
        // reconfigurations. It must never blindly turn the feature
        // off — the bursts are debounced and the (single) handling
        // pass in handleScreenParametersChanged() keeps the feature
        // on whenever the built-in panel is still there and usable.
        observers.append(centre.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.screenChangeWorkItem?.cancel()
            let item = DispatchWorkItem { [weak self] in
                self?.handleScreenParametersChanged()
            }
            self.screenChangeWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: item)
        })

        for name in [NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.willSleepNotification] {
            observers.append(workspace.addObserver(
                forName: name, object: nil, queue: .main) { [weak self] _ in
                guard let self else { return }
                if self.isEnabled {
                    self.resumeAfterWake = true
                    self.shutdown()
                }
            })
        }

        // Wake handling (v2.3, bug fix): resume on BOTH system wake
        // (didWakeNotification) and display wake
        // (screensDidWakeNotification). Previously only system wake
        // resumed, so a display-only sleep (system never slept) left
        // the feature off forever even though we shut it down when
        // the screens slept.
        for name in [NSWorkspace.didWakeNotification,
                     NSWorkspace.screensDidWakeNotification] {
            observers.append(workspace.addObserver(
                forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.handleWake()
            })
        }
    }

    // MARK: Display-configuration changes driven by the app itself (v2.6)

    /// Called by the main-display switcher (Displays.swift) right
    /// after a successful CGCompleteDisplayConfiguration, so the
    /// brightness state is re-established deterministically for the
    /// new arrangement instead of waiting for the debounced system
    /// notification (which also fires and runs the same pass again —
    /// harmless). This runs exactly the v2.3 handling pass: display
    /// facts are refreshed; if the feature is ON and the built-in
    /// XDR panel is still present with headroom, the baseline table
    /// is re-captured and the scaled table re-applied; if the panel
    /// is gone or lost headroom, the feature is turned OFF with the
    /// gamma restored — it is never left boosted and unmanaged. The
    /// caller reads `isEnabled` afterwards to decide which notice to
    /// show.
    func reapplyAfterDisplayConfigurationChange() {
        handleScreenParametersChanged()
    }

    // MARK: Screen-parameter changes (v2.3)

    /// Single, debounced handling pass for display reconfigurations.
    ///
    /// If the feature was off, this just refreshes the display facts.
    /// If it was on and the built-in target display is still present
    /// and still reports EDR headroom, the feature STAYS on: colour
    /// settings are restored first (so the fresh baseline is clean),
    /// the baseline gamma table is re-captured, the trigger window is
    /// shown again, and the scaled table is re-applied (plus once
    /// more after ~0.3s while EDR headroom ramps back up).
    /// Only if the built-in display disappeared or no longer reports
    /// headroom does the feature turn off.
    private func handleScreenParametersChanged() {
        // Bursts were already coalesced by the debounce in the
        // observer (a new notification cancels the pending pass and
        // reschedules it ~0.6s out), so by the time we run, this is
        // the single handling pass for the whole burst.
        lastScreenChangeHandled = Date()

        let wasEnabled = isEnabled
        refreshDisplayInfo()
        guard wasEnabled else { return }

        let builtInPresent = NSScreen.screens.contains { screen in
            guard let id = DisplayLocator.displayID(for: screen) else { return false }
            return CGDisplayIsBuiltin(id) != 0
        }

        guard builtInPresent, isSupported else {
            // The target display is really gone (or lost its EDR
            // headroom): only now is turning off the right answer.
            disable(restoringGamma: true)
            savePreferences()
            statusMessage = "The built-in display changed, so extra brightness was turned off and settings restored."
            return
        }

        // Keep it on. Restore first so the table we capture next is
        // the system's untouched baseline, never our own scaled one.
        CGDisplayRestoreColorSyncSettings()
        hideTriggerWindow()
        capturedTable = nil
        guard let table = captureGammaTable() else {
            disable(restoringGamma: true)
            savePreferences()
            statusMessage = "Could not re-read the display's gamma table after a display change, so extra brightness was turned off."
            return
        }
        capturedTable = table
        isEnabled = true
        showTriggerWindow()
        applyGamma()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, self.isEnabled else { return }
            self.refreshDisplayInfo()
            self.applyGamma()
        }
        statusMessage = "Extra brightness is on."
    }

    // MARK: Wake handling (v2.3)

    /// Shared resume logic for system wake and display wake.
    private func handleWake() {
        refreshDisplayInfo()
        if resumeAfterWake {
            resumeAfterWake = false
            enable()
            savePreferences()
        } else if !isEnabled {
            statusMessage = "Woke from sleep with extra brightness off and settings restored."
        }
    }
}

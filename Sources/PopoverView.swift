// Popover content for Extra Brightness (~360 pt wide).
//
// v2.4 (cumulative — engine behaviour unchanged):
//   * Token-driven layout (Theme in Shared.swift): header row with
//     the Language label and a gear button (opens the Settings
//     window) -> language chips -> hero toggle card -> display check
//     card -> brightness card -> Recommended action -> "Good to
//     know" notes card -> support card -> footer.
//   * Language chips carry NO flags (language != country): each chip
//     has a round badge with the language's own symbol (EN, 中, あ,
//     DE, Ру, PT) beside its native name; the selected chip is amber
//     with a checkmark.
//   * The hero control is a real animated switch at owner-demanded
//     huge scale: 104x60 track, 52 pt thumb, spring travel, drag
//     support, press dip, Reduce Motion crossfade fallback.
//   * The factor model is CONTINUOUS free drag (owner decision:
//     free drag wins over the brief's five detents) — the slider is
//     step 0.01 and readouts show values like 1.53x.
//   * Display check shows CURRENT headroom only, labelled as a
//     technical detail; the potential figure stays internal.
//   * Support card replaces the old donation row: coffee glyph,
//     "Support this Project", and an amber pill that opens the
//     owner's Ko-fi page in the browser. No in-app payment UI.
//   * Dark AND light appearance: all surfaces/text use materials
//     and semantic colors; amber is the only fixed accent.

import AppKit
import SwiftUI

// MARK: - Glass card styling (token-driven)

private struct GlassCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(Theme.spacingM)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .fill(.ultraThinMaterial))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .stroke(Theme.hairline, lineWidth: 1))
            .shadow(color: Theme.cardShadow, radius: 8, x: 0, y: 3)
    }
}

private extension View {
    func glassCard() -> some View { modifier(GlassCard()) }
}

// MARK: - Hero button press style

/// Dips the whole hero card to 0.97 scale while pressed.
private struct HeroPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - Popover

struct PopoverView: View {
    @ObservedObject var controller: BrightnessController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Set when a thumb drag ends, so the enclosing Button does not
    /// ALSO fire on the same mouse-up and toggle straight back.
    @State private var heroDragHandled = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.spacingM) {
            headerRow

            languageChips

            heroToggle

            displayCheckCard

            brightnessCard

            if controller.factor > 2.0 {
                Label(controller.t("cautionHigh"),
                      systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            recommendedSection

            noticesCard

            if controller.isSupported && !controller.statusMessage.isEmpty {
                // Status messages from the engine are English (see
                // Localization.swift note); the static UI is localized.
                Text(controller.statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            supportCard

            Divider()

            footerRow
        }
        .padding(Theme.spacingL)
        .frame(width: 360)
        // Translucent backdrop that works in both appearances: the
        // popover itself is vibrant (StatusBar.swift); the root view
        // layers a whisper of amber over ultraThinMaterial so the
        // glass cards float on frosted glass, dark or light.
        .background(
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                LinearGradient(
                    colors: [Theme.amber.opacity(0.09),
                             Color.primary.opacity(0.02),
                             Color.secondary.opacity(0.05)],
                    startPoint: .topLeading, endPoint: .bottomTrailing)
            })
        .onAppear { controller.refreshDisplayInfo() }
    }

    // MARK: Header (Language label + settings gear)

    private var headerRow: some View {
        HStack(spacing: Theme.spacingS) {
            Image(systemName: "globe")
                .foregroundStyle(.secondary)
            Text(controller.t("language"))
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
            Spacer()
            Button(action: {
                (NSApp.delegate as? AppDelegate)?.showSettings()
            }) {
                Image(systemName: "gearshape")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(Theme.spacingXS)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(controller.t("settings"))
        }
    }

    // MARK: Language chips (round symbol badge + native name, no flags)

    private var languageChips: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Theme.spacingS), count: 3),
                  spacing: Theme.spacingS) {
            ForEach(AppLanguage.allCases, id: \.self) { language in
                languageChip(language)
            }
        }
    }

    private func languageChip(_ language: AppLanguage) -> some View {
        let selected = controller.language == language
        return Button(action: { controller.setLanguage(language) }) {
            HStack(spacing: Theme.spacingS) {
                ZStack {
                    Circle()
                        .fill(selected ? Color.white.opacity(0.30)
                                       : Color.primary.opacity(0.10))
                    Text(language.chipSymbol)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(selected ? Color.white : Color.primary)
                }
                .frame(width: 26, height: 26)
                Text(language.nativeName)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                }
            }
            .padding(.vertical, Theme.spacingS)
            .padding(.horizontal, Theme.spacingS)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: Theme.chipRadius, style: .continuous)
                    .fill(selected ? AnyShapeStyle(Theme.amberGradient)
                                   : AnyShapeStyle(.ultraThinMaterial)))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.chipRadius, style: .continuous)
                    .stroke(Theme.hairline, lineWidth: 1))
            .shadow(color: selected ? Theme.amber.opacity(0.35) : Theme.cardShadow,
                    radius: selected ? 6 : 3, x: 0, y: 2)
            .foregroundStyle(selected ? Color.white : Color.primary)
            .contentShape(RoundedRectangle(cornerRadius: Theme.chipRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(language.nativeName)
        .accessibilityValue(selected ? "Selected" : "")
    }

    // MARK: Hero switch (animated, HUGE — the whole card toggles)

    private var heroToggle: some View {
        let on = controller.isEnabled
        return Button(action: {
            if heroDragHandled {
                // This click is the tail of a thumb drag that already
                // set the state — don't toggle a second time.
                heroDragHandled = false
                return
            }
            animateToggle(to: !on)
        }) {
            HStack(spacing: Theme.spacingL) {
                heroSwitchTrack(on: on)
                VStack(alignment: .leading, spacing: Theme.spacingXS) {
                    Text(controller.t("appTitle"))
                        .font(.system(size: 22, weight: .bold))
                    Text(on ? controller.t("toggleOnHint")
                            : controller.t("toggleOffHint"))
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, Theme.spacingL)
            .frame(height: 116)
            .frame(maxWidth: .infinity)
            .background(heroBackground(on: on))
            .contentShape(RoundedRectangle(cornerRadius: Theme.heroRadius, style: .continuous))
        }
        .buttonStyle(HeroPressStyle())
        .disabled(!controller.isSupported)
        // VoiceOver sees a real switch, not a button.
        .accessibilityRepresentation {
            Toggle(isOn: Binding(
                get: { controller.isEnabled },
                set: { controller.setEnabled($0) })) {
                Text(controller.t("appTitle"))
            }
            .accessibilityHint(controller.t("toggleHintA11y"))
        }
    }

    /// Track 104x60, thumb 52 with a 4 pt inset. OFF: neutral glass
    /// track, thumb left, outline sun. ON: amber gradient track with
    /// a soft glow, thumb right, filled sun. The thumb springs across
    /// (spring 0.28 / 0.72); with Reduce Motion it crossfades in
    /// 120 ms and the glow is dropped. Dragging the thumb decides by
    /// release position: past halfway = on.
    private func heroSwitchTrack(on: Bool) -> some View {
        ZStack(alignment: .leading) {
            Capsule()
                .fill(on ? AnyShapeStyle(Theme.amberGradient)
                         : AnyShapeStyle(.ultraThinMaterial))
                .overlay(Capsule().stroke(Theme.hairline, lineWidth: 1))
                .shadow(color: (on && !reduceMotion) ? Theme.amber.opacity(0.55) : .clear,
                        radius: 14, x: 0, y: 0)
            ZStack {
                Circle()
                    .fill(Color.white)
                    .shadow(color: Color.black.opacity(0.20), radius: 3, x: 0, y: 1)
                Image(systemName: on ? "sun.max.fill" : "sun.max")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(on ? Theme.amberDeep : Color.secondary)
            }
            .frame(width: 52, height: 52)
            .offset(x: on ? 48 : 4)
            .animation(reduceMotion ? .easeInOut(duration: 0.12)
                                    : .spring(response: 0.28, dampingFraction: 0.72),
                       value: on)
        }
        .frame(width: 104, height: 60)
        .contentShape(Capsule())
        .gesture(
            DragGesture(minimumDistance: 6)
                .onEnded { value in
                    guard abs(value.translation.width) > 10 else { return }
                    heroDragHandled = true
                    let target = value.location.x > 52
                    if target != on { animateToggle(to: target) }
                })
        .allowsHitTesting(true)
    }

    private func heroBackground(on: Bool) -> some View {
        RoundedRectangle(cornerRadius: Theme.heroRadius, style: .continuous)
            .fill(.ultraThinMaterial)
            .overlay(
                RoundedRectangle(cornerRadius: Theme.heroRadius, style: .continuous)
                    .fill(LinearGradient(
                        colors: [Theme.amber.opacity(on ? 0.22 : 0.03),
                                 Color.primary.opacity(0.02)],
                        startPoint: .leading, endPoint: .trailing)))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.heroRadius, style: .continuous)
                    .stroke(Theme.hairline, lineWidth: 1))
            .shadow(color: Theme.cardShadow, radius: 10, x: 0, y: 4)
    }

    private func animateToggle(to target: Bool) {
        if reduceMotion {
            withAnimation(.easeInOut(duration: 0.12)) { controller.setEnabled(target) }
        } else {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                controller.setEnabled(target)
            }
        }
    }

    // MARK: Display check card (current headroom only, technical)

    private var displayCheckCard: some View {
        VStack(alignment: .leading, spacing: Theme.spacingXS + 1) {
            HStack(spacing: Theme.spacingS) {
                Image(systemName: "display")
                Text(controller.t("displayCheck"))
                    .font(.subheadline.weight(.bold))
            }
            Text(controller.displayName)
                .font(.subheadline.weight(.semibold))
            detailRow(controller.t("chip"), controller.chipName)
            if controller.isSupported {
                Text(String(format: controller.t("builtInXDRFormat"), controller.sdrCeilingNits))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            // v2.4: ONLY the current headroom is shown, labelled as a
            // technical detail. The potential figure stays internal
            // — it only drives isSupported.
            detailRow(controller.t("currentHeadroom"),
                      String(format: "%.2f×", controller.currentHeadroom))
            if controller.isSupported {
                Label(controller.t("supportedYes"), systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.green)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Label(controller.t("supportedNo"), systemImage: "xmark.circle.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .glassCard()
        .accessibilityElement(children: .contain)
    }

    private func detailRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.caption.weight(.medium).monospacedDigit())
        }
    }

    // MARK: Brightness card (continuous free-drag slider, 1.0x - 3.0x)

    private var brightnessCard: some View {
        VStack(alignment: .leading, spacing: Theme.spacingS) {
            HStack {
                Text(controller.t("brightnessLevel"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(String(format: controller.t("brightnessValueFormat"),
                            controller.factor,
                            controller.nits(forFactor: controller.factor)))
                    .font(.callout.weight(.semibold).monospacedDigit())
                    .accessibilityLabel(String(format: controller.t("brightnessA11yFormat"),
                                               controller.factor,
                                               controller.nits(forFactor: controller.factor)))
            }
            Slider(value: Binding(
                get: { controller.factor },
                set: { controller.setFactor($0) }),
                   in: BrightnessController.minFactor...BrightnessController.hardCap,
                   step: 0.01)
            .controlSize(.large)
            .tint(Theme.amber)
            .disabled(!controller.isSupported)
            .accessibilityLabel(controller.t("brightnessLevel"))
            HStack {
                Text("1.0× \(controller.t("normal"))")
                Spacer()
                Text("1.5×")
                Spacer()
                Text("2.0×")
                Spacer()
                Text("2.5×")
                Spacer()
                Text("3.0× \(controller.t("max"))")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            Text(controller.t("dragTip"))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glassCard()
    }

    // MARK: Recommended action (full-width amber pill, 44 pt)

    private var recommendedNits: Int {
        controller.nits(forFactor: BrightnessController.recommendedFactor)
    }

    /// "At" the recommended level when within 0.01 of 1.5x (owner
    /// rule for the continuous model).
    private var atRecommended: Bool {
        abs(controller.factor - BrightnessController.recommendedFactor) <= 0.01 + 1e-9
    }

    private var recommendedSection: some View {
        VStack(alignment: .leading, spacing: Theme.spacingXS) {
            Button(action: {
                withAnimation(.easeInOut(duration: 0.25)) {
                    controller.setFactor(BrightnessController.recommendedFactor)
                }
            }) {
                Group {
                    if atRecommended {
                        HStack(spacing: Theme.spacingS) {
                            Image(systemName: "checkmark.circle.fill")
                            Text(controller.t("recommendedDone"))
                                .font(.callout.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(Capsule().fill(Color.primary.opacity(0.10)))
                        .foregroundStyle(.secondary)
                    } else {
                        VStack(spacing: 1) {
                            Text(String(format: controller.t("recommendedJumpFormat"),
                                        recommendedNits))
                                .font(.callout.weight(.bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            Text(controller.t("recommendedSub"))
                                .font(.system(size: 10))
                                .opacity(0.85)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(Capsule().fill(Theme.amberGradient))
                        .foregroundStyle(Color.white)
                        .shadow(color: Theme.amber.opacity(0.35), radius: 6, x: 0, y: 2)
                    }
                }
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(atRecommended || !controller.isSupported)
            .accessibilityLabel(String(format: controller.t("recommendedA11yFormat"),
                                       recommendedNits))
            HStack {
                Spacer()
                Text(String(format: controller.t("peakFormat"), controller.peakNits))
                    .font(.callout.weight(.medium))
                    .accessibilityLabel(String(format: controller.t("peakA11yFormat"),
                                               controller.peakNits))
            }
        }
    }

    // MARK: Notices card (HDR / heat / white crush)

    private var noticesCard: some View {
        VStack(alignment: .leading, spacing: Theme.spacingS) {
            Text(controller.t("noticesTitle"))
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
            Label(controller.t("noticeHDR"), systemImage: "exclamationmark.triangle")
                .font(.caption)
                .foregroundStyle(controller.isEnabled ? Color.orange : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Label(controller.t("noticeHeat"), systemImage: "thermometer.sun")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Label(controller.t("noticeCrush"), systemImage: "sun.max")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glassCard()
    }

    // MARK: Support card (Ko-fi — the only donation UI)

    private var supportCard: some View {
        HStack(spacing: Theme.spacingM) {
            Image(systemName: "cup.and.saucer.fill")
                .font(.system(size: 24))
                .foregroundStyle(Theme.amberDeep)
            VStack(alignment: .leading, spacing: 2) {
                Text(controller.t("supportTitle"))
                    .font(.subheadline.weight(.semibold))
                Text(controller.t("supportSub"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button(action: {
                if let url = URL(string: EBConstants.supportURLString) {
                    NSWorkspace.shared.open(url)
                }
            }) {
                Text(controller.t("supportButton"))
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, Theme.spacingM)
                    .padding(.vertical, Theme.spacingS)
                    .background(Capsule().fill(Theme.amberGradient))
                    .foregroundStyle(Color.white)
                    .shadow(color: Theme.amber.opacity(0.35), radius: 5, x: 0, y: 2)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(controller.t("supportA11y"))
        }
        .glassCard()
    }

    // MARK: Footer

    private var footerRow: some View {
        HStack {
            Text("\(controller.t("developedBy")) Eric Lau · gogoericlou@gmail.com")
                .font(.caption2)
                .foregroundStyle(.secondary)
            Spacer()
            Button(controller.t("about")) {
                (NSApp.delegate as? AppDelegate)?.showAboutPanel()
            }
            .font(.caption)
            Button(controller.t("quit")) { NSApp.terminate(nil) }
                .font(.caption)
                .accessibilityLabel(controller.t("quitA11y"))
        }
    }
}

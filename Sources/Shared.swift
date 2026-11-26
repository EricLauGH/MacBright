// Shared constants and design tokens for Extra Brightness.
//
// Extra Brightness — a small, clean-room macOS menu-bar utility that
// unlocks the EDR (Extended Dynamic Range) headroom of a built-in
// Liquid Retina XDR display so the desktop can go brighter than the
// normal SDR cap. Public Apple APIs only; no code from any other
// brightness app is reproduced here. Requires macOS 13 or later.

import Foundation
import SwiftUI

enum EBConstants {
    static let bundleID = "local.extrabrightness.app"

    static let appVersion = "2.4.0"
    static let appBuild = "6"

    /// Distributed notifications used by the `--on` / `--off` CLI flags
    /// to talk to an already-running instance.
    static let turnOnNotification = "local.extrabrightness.app.turnOn"
    static let turnOffNotification = "local.extrabrightness.app.turnOff"

    /// Ko-fi support page (v2.4): the ONLY donation UI in the app is
    /// this external link — the popover support card, the settings /
    /// About windows and the right-click menu item open it in the
    /// default browser via NSWorkspace. There is no in-app payment
    /// flow, form, or stored payment data anywhere.
    static let supportURLString = "https://ko-fi.com/laueric"

    /// System Settings pane for the Launch-at-Login failure path.
    static let loginItemsSettingsURLString =
        "x-apple.systempreferences:com.apple.LoginItems-Settings.extension"
}

// MARK: - Design tokens (v2.4)

/// One token set for the whole interface — spacing, radii and the
/// single amber accent — so the popover, settings and About windows
/// share one visual identity in both dark and light appearance.
/// Surfaces and text use semantic/dynamic colors (materials, primary /
/// secondary / tertiary) so nothing is hard-coded for dark mode; the
/// amber accent is reserved for "extra brightness is ON", the
/// Recommended action, and the primary support button.
enum Theme {
    // Spacing scale: 4 / 8 / 12 / 16 / 24 only.
    static let spacingXS: CGFloat = 4
    static let spacingS: CGFloat = 8
    static let spacingM: CGFloat = 12
    static let spacingL: CGFloat = 16
    static let spacingXL: CGFloat = 24

    // Radii: cards 15, hero 26, chips/pills fully rounded or 12.
    static let cardRadius: CGFloat = 15
    static let heroRadius: CGFloat = 26
    static let chipRadius: CGFloat = 12

    // The one warm amber accent.
    static let amber = Color(red: 1.00, green: 0.66, blue: 0.16)
    static let amberDeep = Color(red: 1.00, green: 0.48, blue: 0.06)
    static var amberGradient: LinearGradient {
        LinearGradient(colors: [amber, amberDeep],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    // Hairline that works on both appearances.
    static var hairline: Color { Color.primary.opacity(0.14) }
    // Soft outer shadow color for cards.
    static var cardShadow: Color { Color.black.opacity(0.12) }
}

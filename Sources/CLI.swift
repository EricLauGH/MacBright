// Command-line interface for Extra Brightness v2.
//
// The same binary doubles as a small CLI when launched from Terminal:
//   ExtraBrightness --status   print display/gamma/instance status
//   ExtraBrightness --off      restore normal brightness (also tells a
//                              running instance to turn off)
//   ExtraBrightness --on       tell a running instance to turn on
// These paths print plain text and exit without showing any UI.

import AppKit
import CoreGraphics
import Foundation

enum CLI {
    static func printStatus() {
        if let target = DisplayLocator.targetScreen() {
            let potential = target.screen.maximumPotentialExtendedDynamicRangeColorComponentValue
            let current = target.screen.maximumExtendedDynamicRangeColorComponentValue
            print("Display: \(target.screen.localizedName)")
            print("Supported (built-in panel with EDR headroom): \(potential > 1.0 ? "yes" : "no")")
            print(String(format: "Potential EDR headroom: %.2fx", potential))
            print(String(format: "Current EDR headroom: %.2fx", current))
            if let scale = GammaReader.currentScale(displayID: target.id) {
                print(String(format: "Estimated current gamma scale: %.2fx", scale))
            } else {
                print("Estimated current gamma scale: unknown (could not read the gamma table)")
            }
            print("Estimated SDR ceiling: ~\(SDREstimator.ceilingNits()) nit (heuristic, see README)")
        } else {
            print("Display: none found")
            print("Supported: no")
        }

        if let savedFactor = UserDefaults.standard.object(forKey: "EB.factor") as? Double {
            print(String(format: "Saved factor: %.2fx", savedFactor))
        }
        print("Running instance: \(runningInstanceExists() ? "yes" : "no")")
    }

    static func turnOff() {
        // Restore immediately in this process, and tell a running
        // instance (if any) to switch off properly as well.
        CGDisplayRestoreColorSyncSettings()
        DistributedNotificationCenter.default().postNotificationName(
            NSNotification.Name(EBConstants.turnOffNotification),
            object: nil, userInfo: nil, deliverImmediately: true)
        print("Extra Brightness: colour settings restored; running instance (if any) told to turn off.")
    }

    static func turnOn() {
        guard runningInstanceExists() else {
            print("Extra Brightness is not running. Launch the app normally first: open ExtraBrightness.app")
            return
        }
        DistributedNotificationCenter.default().postNotificationName(
            NSNotification.Name(EBConstants.turnOnNotification),
            object: nil, userInfo: nil, deliverImmediately: true)
        print("Extra Brightness: running instance told to turn on.")
    }

    /// True if another process with this bundle ID is registered as a
    /// running application. This CLI process excludes itself by PID.
    private static func runningInstanceExists() -> Bool {
        let myPID = ProcessInfo.processInfo.processIdentifier
        return NSRunningApplication
            .runningApplications(withBundleIdentifier: EBConstants.bundleID)
            .contains { $0.processIdentifier != myPID }
    }
}

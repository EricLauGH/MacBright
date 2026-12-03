// Menu-bar status item + popover host for Extra Brightness v2.
//
// Left-click toggles the popover (transient: it closes on outside
// click and on Esc). Right-click shows a small menu with About / Quit.
// The icon is an SF Symbol sun rendered as a template image so it
// adapts to light/dark menu bars: filled + semibold when ON, outline
// when OFF.

import AppKit
import Combine
import SwiftUI

final class StatusItemController: NSObject {
    private let controller: BrightnessController
    private let statusItem: NSStatusItem
    private let popover = NSPopover()
    private let hostingController: NSHostingController<PopoverView>
    private var cancellable: AnyCancellable?
    private var sizeCancellable: AnyCancellable?

    /// Popover width is fixed; the HEIGHT always follows the SwiftUI
    /// content (v2.3, bug fix — see below).
    private let popoverWidth: CGFloat = 360

    /// Whether the popover is on screen right now (v2.6: used by
    /// the app delegate's Home/End key monitor, which must only act
    /// while the popover is shown).
    var isPopoverShown: Bool { popover.isShown }

    /// The popover's window, if it currently has one (v2.6: the
    /// Home/End monitor compares it against NSApp.keyWindow so the
    /// keys only act while the popover itself is key).
    var popoverWindow: NSWindow? { popover.contentViewController?.view.window }

    init(controller: BrightnessController) {
        self.controller = controller
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.hostingController = NSHostingController(
            rootView: PopoverView(controller: controller))
        super.init()

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            _ = button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.toolTip = "Extra Brightness"
        }

        popover.behavior = .transient
        // Vibrant appearance so the SwiftUI glass materials in the
        // popover (ultraThinMaterial cards, frosted toggle) blend
        // with the system popover translucency instead of sitting on
        // an opaque slab.
        popover.appearance = NSAppearance(
            named: NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? .vibrantDark : .vibrantLight)

        // Auto-sizing (v2.3, bug fix): the old code pinned the
        // popover to a fixed 800 pt height while the SwiftUI content
        // height changes with state (status text, notice colours,
        // language). The mismatch clipped the TOP of the content —
        // the language row vanished after toggling. Now the hosting
        // controller reports its preferred content size and the
        // popover height is re-fitted whenever the model changes.
        hostingController.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hostingController
        updatePopoverContentSize()

        // Any published change (toggle, slider, language, display
        // facts…) can change the content height; re-fit, debounced
        // so a slider drag doesn't thrash the window size.
        sizeCancellable = controller.objectWillChange
            .debounce(for: .milliseconds(80), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                self?.updatePopoverContentSize()
            }

        cancellable = controller.$isEnabled.sink { [weak self] enabled in
            self?.updateIcon(enabled: enabled)
        }
        updateIcon(enabled: controller.isEnabled)
    }

    /// Sets the popover's content size from the SwiftUI view's
    /// fitting size: fixed 360 pt wide, height = whatever the
    /// content actually needs right now.
    private func updatePopoverContentSize() {
        let view = hostingController.view
        view.layoutSubtreeIfNeeded()
        let fitting = view.fittingSize
        let height = max(fitting.height, 1)
        let size = NSSize(width: popoverWidth, height: height)
        hostingController.preferredContentSize = size
        popover.contentSize = size
    }

    private func updateIcon(enabled: Bool) {
        guard let button = statusItem.button else { return }
        let symbolName = enabled ? "sun.max.fill" : "sun.max"
        let config = NSImage.SymbolConfiguration(
            pointSize: 15, weight: enabled ? .semibold : .regular)
        var image = NSImage(systemSymbolName: symbolName,
                            accessibilityDescription: "Extra Brightness")
        if let configured = image?.withSymbolConfiguration(config) {
            image = configured
        }
        image?.isTemplate = true
        button.image = image
        button.toolTip = enabled ? "Extra Brightness: on" : "Extra Brightness: off"
    }

    @objc private func statusItemClicked(_ sender: Any?) {
        if let event = NSApp.currentEvent, event.type == .rightMouseUp {
            showContextMenu()
        } else {
            togglePopover()
        }
    }

    private func togglePopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            updatePopoverContentSize()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func showContextMenu() {
        let menu = NSMenu()
        let aboutItem = NSMenuItem(title: "About Extra Brightness",
                                   action: #selector(showAbout), keyEquivalent: "")
        aboutItem.target = self
        menu.addItem(aboutItem)
        let settingsItem = NSMenuItem(title: "Settings…",
                                      action: #selector(showSettings), keyEquivalent: "")
        settingsItem.target = self
        menu.addItem(settingsItem)
        let displaysItem = NSMenuItem(title: "Displays…",
                                      action: #selector(showDisplays), keyEquivalent: "")
        displaysItem.target = self
        menu.addItem(displaysItem)
        let donateItem = NSMenuItem(title: "☕ Support on Ko-fi",
                                    action: #selector(openSupport), keyEquivalent: "")
        donateItem.target = self
        menu.addItem(donateItem)
        menu.addItem(NSMenuItem.separator())
        let quitItem = NSMenuItem(title: "Quit Extra Brightness",
                                  action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        // Assigning the menu makes the next click open it; clear it
        // right after so left-click goes back to the popover.
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func showAbout() {
        (NSApp.delegate as? AppDelegate)?.showAboutPanel()
    }

    @objc private func showSettings() {
        (NSApp.delegate as? AppDelegate)?.showSettings()
    }

    @objc private func showDisplays() {
        (NSApp.delegate as? AppDelegate)?.showDisplays()
    }

    @objc private func openSupport() {
        if let url = URL(string: EBConstants.supportURLString) {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

// FineTune/Views/MenuBar/FluidMenuBarExtraStatusItem.swift
// Adapted from FluidMenuBarExtra 1.5.1, © 2022 Lukas Romsicki, MIT License.
// See FluidMenuBarExtra-LICENSE.txt.

import AppKit
import SwiftUI

/// The menu bar item and the popup window it toggles.
///
/// The FluidMenuBarExtra package only exposes these through a SwiftUI `Scene`
/// that returns a placeholder `Settings {}`. On macOS 14 the app crashes while
/// SwiftUI builds that scene ("attempting to create attribute with no subgraph:
/// WindowToolbarStyleEnvironment"), so `AppDelegate` creates them directly.
///
/// Lives for the whole process, so its event monitors are never removed.
@MainActor
final class FluidMenuBarExtraStatusItem: NSObject, NSWindowDelegate {
    private static let windowBorderSize: CGFloat = 2

    private let window: FluidMenuBarExtraWindow
    private let statusItem: NSStatusItem
    private var localEventMonitor: Any?
    private var globalEventMonitor: Any?

    /// - Parameters:
    ///   - title: Accessibility title of the button. `MenuBarPopupController` and
    ///     `MenuBarIconCoordinator` find the button by it.
    ///   - image: Icon shown until `MenuBarIconCoordinator` takes over.
    init<Content: View>(title: String, image: NSImage, @ViewBuilder content: () -> Content) {
        window = FluidMenuBarExtraWindow(title: title, content: content())
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        statusItem.behavior = .removalAllowed
        statusItem.isVisible = true
        statusItem.button?.setAccessibilityTitle(title)
        statusItem.button?.image = image

        window.delegate = self
        window.onContentSizeChange = { [weak self] size in
            self?.setWindowFrame(size: size, animate: true)
        }

        localEventMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] event in
            guard let self,
                  let button = self.statusItem.button,
                  event.window == button.window,
                  // ⌘-drag moves or removes the item.
                  !event.modifierFlags.contains(.command)
            else { return event }
            self.togglePopup()
            return nil
        }
    }

    // MARK: - NSWindowDelegate

    func windowDidBecomeKey(_ notification: Notification) {
        if globalEventMonitor == nil {
            globalEventMonitor = NSEvent.addGlobalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown]
            ) { [weak self] _ in
                // Clicks that don't activate another app, such as other menu bar items.
                guard let window = self?.window, window.isKeyWindow else { return }
                window.resignKey()
            }
        }
        statusItem.button?.highlight(true)
    }

    func windowDidResignKey(_ notification: Notification) {
        if let monitor = globalEventMonitor {
            NSEvent.removeMonitor(monitor)
            globalEventMonitor = nil
        }
        dismissPopup()
    }

    // MARK: - Popup

    private func togglePopup() {
        if window.isVisible {
            dismissPopup()
            return
        }
        setWindowFrame()
        // Keeps the menu bar on screen in full screen mode.
        DistributedNotificationCenter.default().post(name: .beginMenuTracking, object: nil)
        window.makeKeyAndOrderFront(nil)
    }

    private func dismissPopup() {
        DistributedNotificationCenter.default().post(name: .endMenuTracking, object: nil)

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            window.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.window.orderOut(nil)
                self.window.alphaValue = 1
                self.statusItem.button?.highlight(false)
            }
        }
    }

    /// Hangs the popup below the menu bar item, left edges aligned. Switches to
    /// right-edge alignment when it would run off the right of the screen.
    private func setWindowFrame(size: CGSize? = nil, animate: Bool = false) {
        guard let itemWindow = statusItem.button?.window else {
            if let size {
                window.setFrame(NSRect(origin: window.frame.origin, size: size), display: true)
            }
            window.center()
            return
        }

        let itemFrame = itemWindow.frame
        var frame = NSRect(origin: itemFrame.origin, size: size ?? window.frame.size)
        frame.origin.x -= Self.windowBorderSize
        frame.origin.y -= frame.height

        if let visible = itemWindow.screen?.visibleFrame {
            if frame.maxX > visible.maxX {
                frame.origin.x = itemFrame.maxX - frame.width + Self.windowBorderSize
            }
            if frame.minX < visible.minX {
                frame.origin.x = visible.minX + Self.windowBorderSize
            }
        }

        guard frame != window.frame else { return }
        window.setFrame(frame, display: true, animate: animate)
    }
}

private extension Notification.Name {
    static let beginMenuTracking = Notification.Name("com.apple.HIToolbox.beginMenuTrackingNotification")
    static let endMenuTracking = Notification.Name("com.apple.HIToolbox.endMenuTrackingNotification")
}

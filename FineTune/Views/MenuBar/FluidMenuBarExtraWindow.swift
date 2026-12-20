// FineTune/Views/MenuBar/FluidMenuBarExtraWindow.swift
// Adapted from FluidMenuBarExtra 1.5.1, © 2022 Lukas Romsicki, MIT License.
// See FluidMenuBarExtra-LICENSE.txt.

import AppKit
import SwiftUI

/// Popup panel that resizes to fit its SwiftUI content.
///
/// `MenuBarPopupView` recognises the popup by this class name.
final class FluidMenuBarExtraWindow: NSPanel {
    /// Called on the next main-queue pass after the content's size changes.
    var onContentSizeChange: ((CGSize) -> Void)?

    init<Content: View>(title: String, content: Content) {
        super.init(
            contentRect: CGRect(x: 0, y: 0, width: 100, height: 100),
            styleMask: [.titled, .nonactivatingPanel, .utilityWindow, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        self.title = title
        isMovable = false
        isMovableByWindowBackground = false
        isFloatingPanel = true
        level = .statusBar
        isOpaque = false
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        animationBehavior = .none
        collectionBehavior = [.stationary, .moveToActiveSpace, .fullScreenAuxiliary]
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        standardWindowButton(.closeButton)?.isHidden = true
        standardWindowButton(.miniaturizeButton)?.isHidden = true
        standardWindowButton(.zoomButton)?.isHidden = true

        let background = NSVisualEffectView()
        background.blendingMode = .behindWindow
        background.state = .active
        background.material = .popover

        let hosting = NSHostingView(rootView: AnyView(
            content.modifier(PopupRootModifier { [weak self] size in
                self?.contentSizeDidChange(to: size)
            })
        ))
        // `setWindowFrame` sizes the window, so turn off NSHostingView's own sizing.
        hosting.sizingOptions = []
        hosting.isVerticalContentSizeConstraintActive = false
        hosting.isHorizontalContentSizeConstraintActive = false
        hosting.translatesAutoresizingMaskIntoConstraints = false

        contentView = background
        background.addSubview(hosting)
        setContentSize(hosting.intrinsicContentSize)
        NSLayoutConstraint.activate([
            hosting.topAnchor.constraint(equalTo: background.topAnchor),
            hosting.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            hosting.bottomAnchor.constraint(equalTo: background.bottomAnchor),
            hosting.leadingAnchor.constraint(equalTo: background.leadingAnchor),
        ])
    }

    private func contentSizeDidChange(to size: CGSize) {
        guard frame.size != size else { return }
        // Deferred: resizing during a SwiftUI layout pass would re-enter it.
        DispatchQueue.main.async { [weak self] in
            self?.onContentSizeChange?(size)
        }
    }
}

/// Pins the content to the top at its ideal size and reports that size.
private struct PopupRootModifier: ViewModifier {
    let onSizeChange: (CGSize) -> Void

    func body(content: Content) -> some View {
        content
            .edgesIgnoringSafeArea(.all)
            .background(
                GeometryReader { geometry in
                    Color.clear
                        .onAppear { onSizeChange(geometry.size) }
                        .onChange(of: geometry.size) { _, size in onSizeChange(size) }
                }
            )
            .fixedSize()
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
    }
}

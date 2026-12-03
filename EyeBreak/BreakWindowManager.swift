import AppKit
import SwiftUI

/// Owns the single floating break window.
///
/// - One panel is created lazily and reused, so a break can never open two windows.
/// - The panel is non-activating: it appears without stealing focus from the
///   app the user is working in, and never blocks keyboard or mouse input
///   elsewhere.
/// - Hiding it has no effect on the timer.
@MainActor
final class BreakWindowManager {
    private var panel: BreakPanel?
    private var hostingView: NSHostingView<AnyView>?

    /// Whether the panel is shown or fading in. `NSWindow.isVisible` is not
    /// used because it stays `true` during the fade-out.
    private(set) var isPresented = false

    /// Bumped on every show/hide so a stale fade-out completion can't hide a
    /// panel that was shown again in the meantime.
    private var generation = 0

    private static let margin: CGFloat = 16
    private static let fadeDuration: TimeInterval = 0.2

    func show(_ content: some View) {
        guard !isPresented else { return }
        isPresented = true
        generation += 1

        let panel = existingOrNewPanel(content: AnyView(content))
        if let size = hostingView?.fittingSize, size.width > 0, size.height > 0 {
            panel.setContentSize(size)
        }
        position(panel)
        panel.invalidateShadow()

        if reduceMotion {
            panel.alphaValue = 1
            panel.orderFrontRegardless()
        } else {
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = Self.fadeDuration
                panel.animator().alphaValue = 1
            }
        }
    }

    func hide(animated: Bool = true) {
        guard isPresented, let panel else { return }
        isPresented = false
        generation += 1
        let hideGeneration = generation

        guard animated, !reduceMotion else {
            panel.orderOut(nil)
            return
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Self.fadeDuration
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                self?.finishHide(generation: hideGeneration)
            }
        })
    }

    // MARK: - Private

    private var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    private func finishHide(generation hideGeneration: Int) {
        guard hideGeneration == generation, !isPresented else { return }
        panel?.orderOut(nil)
    }

    private func existingOrNewPanel(content: AnyView) -> BreakPanel {
        if let panel, let hostingView {
            hostingView.rootView = content
            return panel
        }

        let hostingView = NSHostingView(rootView: content)
        let size = hostingView.fittingSize
        let panel = BreakPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isMovableByWindowBackground = true
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.animationBehavior = .none // we fade it ourselves
        panel.title = "EyeBreak"
        panel.setAccessibilityLabel("EyeBreak break reminder")
        panel.contentView = hostingView

        self.panel = panel
        self.hostingView = hostingView
        return panel
    }

    /// Top-right corner of the screen the pointer is on, below the menu bar.
    private func position(_ panel: NSPanel) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(
            x: visible.maxX - size.width - Self.margin,
            y: visible.maxY - size.height - Self.margin
        ))
    }
}

/// A borderless panel that can still take key status when the user clicks it,
/// so its buttons and the Esc shortcut work, without activating the app.
final class BreakPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

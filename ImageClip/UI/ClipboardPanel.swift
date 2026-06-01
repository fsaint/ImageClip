// ImageClip/UI/ClipboardPanel.swift
import AppKit
import SwiftUI

class ClipboardPanel: NSPanel {
    private var hostingView: NSHostingView<ClipboardHistoryView>?

    init(store: ClipboardStore, passwordGuard: PasswordGuard) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 400),
            styleMask: [.nonactivatingPanel, .fullSizeContentView, .titled, .closable],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = false
        hidesOnDeactivate = false
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        backgroundColor = .clear
        isMovableByWindowBackground = true
        isReleasedWhenClosed = false
        level = .floating

        let view = ClipboardHistoryView(store: store, passwordGuard: passwordGuard) { [weak self] in
            self?.dismiss()
        }
        let hosting = NSHostingView(rootView: view)
        hosting.layer?.cornerRadius = 12
        hosting.layer?.masksToBounds = true
        contentView = hosting
        hostingView = hosting
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    func toggle() {
        isVisible ? dismiss() : present()
    }

    private func present() {
        if let screen = NSScreen.main {
            let x = (screen.frame.width - frame.width) / 2 + screen.frame.origin.x
            let y = (screen.frame.height - frame.height) / 2 + screen.frame.origin.y
            setFrameOrigin(NSPoint(x: x, y: y))
        }
        makeKeyAndOrderFront(nil)
    }

    private func dismiss() {
        orderOut(nil)
    }
}

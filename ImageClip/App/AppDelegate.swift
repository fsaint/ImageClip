// ImageClip/App/AppDelegate.swift
import AppKit
import SwiftUI
import ServiceManagement

@MainActor
class AppDelegate: NSObject, NSApplicationDelegate, ClipboardMonitorDelegate {

    // MARK: - Core components
    private var store: ClipboardStore!
    private var passwordGuard: PasswordGuard!
    private var monitor: ClipboardMonitor!
    private var hotKeyManager: HotKeyManager!
    private var clipboardPanel: ClipboardPanel!
    private var onboardingManager: OnboardingManager!

    // MARK: - Menu bar
    private var statusItem: NSStatusItem!
    private var onboardingWindow: NSWindow?

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            store = try ClipboardStore()
        } catch {
            fatalError("Failed to open clipboard database: \(error)")
        }

        passwordGuard = PasswordGuard()
        monitor = ClipboardMonitor(passwordGuard: passwordGuard)
        monitor.delegate = self
        monitor.start()

        hotKeyManager = HotKeyManager()
        hotKeyManager.onHotKeyPressed = { [weak self] in self?.handleHotKey() }

        clipboardPanel = ClipboardPanel(store: store, passwordGuard: passwordGuard)
        onboardingManager = OnboardingManager()

        setupStatusItem()

        if onboardingManager.isOnboardingNeeded {
            showOnboarding()
        } else {
            let registered = hotKeyManager.register()
            if !registered {
                showAccessibilityAlert()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        monitor.stop()
        hotKeyManager.unregister()
    }

    // MARK: - ClipboardMonitorDelegate

    func clipboardDidChange(item: ClipboardItem, isEphemeral: Bool) {
        guard !isEphemeral else { return }
        try? store.save(item)
        if clipboardPanel.isVisible {
            NotificationCenter.default.post(name: .clipboardDidChange, object: nil)
        }
    }

    // MARK: - Hot key

    private func handleHotKey() {
        if onboardingManager.isOnboardingNeeded {
            advanceOnboardingOnHotKey()
        } else {
            clipboardPanel.toggle()
        }
    }

    private func advanceOnboardingOnHotKey() {
        switch onboardingManager.currentStep {
        case .pressHotkey1:
            onboardingManager.advance()  // → copyItem
        case .pressHotkey2:
            clipboardPanel.toggle()
            onboardingManager.advance()  // → pressHotkey3
        case .pressHotkey3:
            clipboardPanel.toggle()
            onboardingManager.advance()  // → done
        default:
            break
        }
    }

    // MARK: - Status item

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "ImageClip")
            button.action = #selector(statusItemClicked)
            button.target = self
        }
    }

    @objc private func statusItemClicked() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Open History  ⌘⇧V", action: #selector(openHistory), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Clear History…", action: #selector(clearHistory), keyEquivalent: "")
        menu.addItem(.separator())

        let launchItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        launchItem.state = launchAtLoginEnabled ? .on : .off
        menu.addItem(launchItem)

        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit ImageClip", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func openHistory() { clipboardPanel.toggle() }

    @objc private func clearHistory() {
        let alert = NSAlert()
        alert.messageText = "Clear clipboard history?"
        alert.informativeText = "This will permanently delete all saved items."
        alert.addButton(withTitle: "Clear")
        alert.addButton(withTitle: "Cancel")
        alert.alertStyle = .warning
        if alert.runModal() == .alertFirstButtonReturn {
            try? store.deleteAll()
        }
    }

    @objc private func toggleLaunchAtLogin() {
        if launchAtLoginEnabled {
            try? SMAppService.mainApp.unregister()
        } else {
            try? SMAppService.mainApp.register()
        }
    }

    private var launchAtLoginEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    // MARK: - Onboarding

    private func showOnboarding() {
        let view = OnboardingView(manager: onboardingManager) { [weak self] in
            self?.finishOnboarding()
        }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 480),
            styleMask: [.titled, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        // Float above all apps so it stays visible while user visits System Settings
        window.level = .floating
        window.center()
        window.contentView = NSHostingView(rootView: view)
        // LSUIElement apps don't activate automatically — must do it explicitly
        NSApp.activate(ignoringOtherApps: true)
        window.orderFrontRegardless()
        window.makeKeyAndOrderFront(nil)
        onboardingWindow = window
        hotKeyManager.register()
    }

    private func finishOnboarding() {
        onboardingWindow?.close()
        onboardingWindow = nil
    }

    private func showAccessibilityAlert() {
        let alert = NSAlert()
        alert.messageText = "Accessibility Permission Required"
        alert.informativeText = "ImageClip needs Accessibility access to detect ⌘⇧V globally. Please enable it in System Settings → Privacy & Security → Accessibility."
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Later")
        if alert.runModal() == .alertFirstButtonReturn {
            let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
            NSWorkspace.shared.open(url)
        }
    }
}

extension Notification.Name {
    static let clipboardDidChange = Notification.Name("ImageClipClipboardDidChange")
}

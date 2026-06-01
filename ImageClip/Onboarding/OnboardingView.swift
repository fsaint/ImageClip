// ImageClip/Onboarding/OnboardingView.swift
import SwiftUI
import AppKit
import ApplicationServices

struct OnboardingView: View {
    @ObservedObject var manager: OnboardingManager
    var onComplete: () -> Void

    @State private var pulsing = false
    @State private var accessibilityGranted = AXIsProcessTrusted()

    var body: some View {
        ZStack {
            Color.black.opacity(0.85).ignoresSafeArea()
            VStack(spacing: 32) {
                stepContent
            }
            .frame(maxWidth: 480)
            .padding(48)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { startAccessibilityCheck() }
    }

    @ViewBuilder
    private var stepContent: some View {
        switch manager.currentStep {
        case .welcome:
            stepWelcome
        case .accessibility:
            stepAccessibility
        case .pressHotkey1:
            stepHotkey(title: "Open your clipboard history",
                       subtitle: "Press the hotkey below to open ImageClip for the first time.")
        case .copyItem:
            stepCopyItem
        case .pressHotkey2:
            stepHotkey(title: "Now press it again",
                       subtitle: "You copied something. Open ImageClip to see it in your history.")
        case .pressHotkey3:
            stepHotkey(title: "One more time",
                       subtitle: "Close the panel with Esc, then open it one final time.")
        case .done:
            stepDone
        }
    }

    private var stepWelcome: some View {
        VStack(spacing: 20) {
            Image(systemName: "doc.on.clipboard.fill")
                .font(.system(size: 64))
                .foregroundColor(.accentColor)
            Text("Welcome to ImageClip")
                .font(.system(size: 28, weight: .bold))
                .foregroundColor(.white)
            Text("Your clipboard history, always one shortcut away.\nScreenshots, text, files — ready to drag and paste.")
                .font(.system(size: 14))
                .foregroundColor(.white.opacity(0.75))
                .multilineTextAlignment(.center)
            Button("Get Started →") { manager.advance() }
                .buttonStyle(OnboardingButtonStyle())
        }
    }

    private var stepAccessibility: some View {
        VStack(spacing: 20) {
            Image(systemName: "keyboard.badge.ellipsis")
                .font(.system(size: 64))
                .foregroundColor(.accentColor)
            Text("Allow Keyboard Access")
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(.white)
            Text("ImageClip needs Accessibility access to detect the ⌘⇧V shortcut globally.\nClick the button below, then enable ImageClip in System Settings.")
                .font(.system(size: 13))
                .foregroundColor(.white.opacity(0.75))
                .multilineTextAlignment(.center)

            HStack(spacing: 6) {
                Image(systemName: accessibilityGranted ? "checkmark.circle.fill" : "exclamationmark.circle")
                    .foregroundColor(accessibilityGranted ? .green : .yellow)
                Text(accessibilityGranted
                     ? "Permission detected"
                     : "Not detected yet — if it's already on in Settings, toggle ImageClip off then back on")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
            }

            VStack(spacing: 2) {
                Text("Bundle: \(Bundle.main.bundleIdentifier ?? "unknown")")
                Text("Path: \(Bundle.main.bundlePath)")
            }
            .font(.system(size: 9, design: .monospaced))
            .foregroundColor(.white.opacity(0.35))
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .truncationMode(.middle)

            Button("Open Accessibility Settings") {
                let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
                NSWorkspace.shared.open(url)
            }
            .buttonStyle(OnboardingButtonStyle(style: .secondary))

            Button("Recheck Now") {
                accessibilityGranted = AXIsProcessTrusted()
            }
            .buttonStyle(.link)
            .foregroundColor(.white.opacity(0.6))
            .font(.system(size: 11))

            Button("Reset Permissions & Relaunch") {
                resetAccessibilityAndRelaunch()
            }
            .buttonStyle(.link)
            .foregroundColor(.white.opacity(0.6))
            .font(.system(size: 11))

            Button("Continue →") { manager.advance() }
                .buttonStyle(OnboardingButtonStyle())
                .disabled(!accessibilityGranted)
                .opacity(accessibilityGranted ? 1 : 0.4)
        }
    }

    private func stepHotkey(title: String, subtitle: String) -> some View {
        VStack(spacing: 24) {
            Text(title)
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(.white)
            Text(subtitle)
                .font(.system(size: 13))
                .foregroundColor(.white.opacity(0.75))
                .multilineTextAlignment(.center)

            HStack(spacing: 6) {
                ForEach(["⌘", "⇧", "V"], id: \.self) { key in
                    Text(key)
                        .font(.system(size: 28, weight: .semibold, design: .rounded))
                        .foregroundColor(.white)
                        .frame(width: 52, height: 52)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(Color.accentColor.opacity(0.8))
                                .shadow(color: .accentColor.opacity(pulsing ? 0.8 : 0.2),
                                        radius: pulsing ? 16 : 4)
                        )
                }
            }
            .scaleEffect(pulsing ? 1.06 : 1.0)
            .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: pulsing)
            .onAppear { pulsing = true }
            .onDisappear { pulsing = false }

            Text("Waiting for ⌘⇧V…")
                .font(.system(size: 12))
                .foregroundColor(.white.opacity(0.5))
        }
    }

    private var stepCopyItem: some View {
        VStack(spacing: 20) {
            Image(systemName: "doc.on.doc.fill")
                .font(.system(size: 64))
                .foregroundColor(.accentColor)
            Text("Copy Something")
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(.white)
            Text("Press ⌘C on any text, or take a screenshot with ⌘⇧4.\nThen press ⌘⇧V to see it in your history.")
                .font(.system(size: 13))
                .foregroundColor(.white.opacity(0.75))
                .multilineTextAlignment(.center)
            Text("(ImageClip is already watching your clipboard)")
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.4))
        }
    }

    private var stepDone: some View {
        VStack(spacing: 20) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 64))
                .foregroundColor(.green)
            Text("You're ready!")
                .font(.system(size: 28, weight: .bold))
                .foregroundColor(.white)
            VStack(alignment: .leading, spacing: 8) {
                Label("Copy anything — ImageClip saves it automatically", systemImage: "doc.on.clipboard")
                Label("Press ⌘⇧V to open your history", systemImage: "command")
                Label("Drag images straight into upload fields", systemImage: "arrow.up.doc")
                Label("Press ↑↓ to browse, Enter to paste, Esc to close", systemImage: "keyboard")
            }
            .font(.system(size: 13))
            .foregroundColor(.white.opacity(0.8))

            Button("Start Using ImageClip") {
                manager.complete()
                onComplete()
            }
            .buttonStyle(OnboardingButtonStyle())
        }
    }

    private func resetAccessibilityAndRelaunch() {
        let bundleID = Bundle.main.bundleIdentifier ?? "com.imageclip.app"

        let reset = Process()
        reset.launchPath = "/usr/bin/tccutil"
        reset.arguments = ["reset", "Accessibility", bundleID]
        try? reset.run()
        reset.waitUntilExit()

        let relaunch = Process()
        relaunch.launchPath = "/usr/bin/open"
        relaunch.arguments = ["-n", Bundle.main.bundlePath]
        try? relaunch.run()

        NSApp.terminate(nil)
    }

    private func startAccessibilityCheck() {
        print("[ImageClip] AXIsProcessTrusted at onboarding entry: \(AXIsProcessTrusted())")
        Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { timer in
            let trusted = AXIsProcessTrusted()
            if trusted {
                DispatchQueue.main.async {
                    accessibilityGranted = true
                }
                timer.invalidate()
            }
        }
    }
}

struct OnboardingButtonStyle: ButtonStyle {
    enum Style { case primary, secondary }
    var style: Style = .primary

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundColor(style == .primary ? .white : .accentColor)
            .padding(.horizontal, 24)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(style == .primary ? Color.accentColor : Color.accentColor.opacity(0.12))
            )
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

// ImageClip/Core/PasswordGuard.swift
import Foundation

// File-level constant has no actor isolation — safe to read from any context.
private let passwordManagerBundleIDs: Set<String> = [
    "com.agilebits.onepassword-osx",
    "com.agilebits.onepassword7",
    "com.bitwarden.desktop",
    "com.apple.keychainaccess",
    "com.dashlane.dashlane",
    "com.lastpass.lastpass-mac",
    "com.1password.1password"
]

@MainActor
final class PasswordGuard {

    private var ephemeralItems: [ClipboardItem] = []
    private var expiryTimer: Timer?

    init() {
        expiryTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.purgeExpired() }
        }
    }

    nonisolated func isPasswordManager(bundleID: String?) -> Bool {
        guard let bundleID else { return false }
        return passwordManagerBundleIDs.contains(bundleID)
    }

    func addEphemeral(_ item: ClipboardItem) {
        ephemeralItems.append(item)
    }

    func currentEphemeral() -> ClipboardItem? {
        purgeExpired()
        return ephemeralItems.last
    }

    func purgeExpired() {
        let cutoff = Date(timeIntervalSinceNow: -300)
        ephemeralItems.removeAll { $0.timestamp < cutoff }
    }

    deinit {
        expiryTimer?.invalidate()
    }
}

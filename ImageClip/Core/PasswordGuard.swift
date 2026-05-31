// ImageClip/Core/PasswordGuard.swift
import Foundation

@MainActor
final class PasswordGuard {
    private static let knownBundleIDs: Set<String> = [
        "com.agilebits.onepassword-osx",
        "com.agilebits.onepassword7",
        "com.bitwarden.desktop",
        "com.apple.keychainaccess",
        "com.dashlane.dashlane",
        "com.lastpass.lastpass-mac",
        "com.1password.1password"
    ]

    private var ephemeralItems: [ClipboardItem] = []
    private var expiryTimer: Timer?

    init() {
        expiryTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.purgeExpired() }
        }
    }

    nonisolated func isPasswordManager(bundleID: String?) -> Bool {
        guard let bundleID else { return false }
        return PasswordGuard.knownBundleIDs.contains(bundleID)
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

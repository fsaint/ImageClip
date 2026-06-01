// ImageClipTests/PasswordGuardTests.swift
import XCTest
@testable import ImageClip

@MainActor
final class PasswordGuardTests: XCTestCase {

    func makeGuard() -> PasswordGuard { PasswordGuard() }

    func makeItem(timestamp: Date = Date()) -> ClipboardItem {
        ClipboardItem(timestamp: timestamp, contentType: .text,
                      rawData: Data("secret".utf8), previewText: "secret")
    }

    func testKnownPasswordManagerIsDetected() {
        let guard_ = makeGuard()
        XCTAssertTrue(guard_.isPasswordManager(bundleID: "com.agilebits.onepassword-osx"))
        XCTAssertTrue(guard_.isPasswordManager(bundleID: "com.bitwarden.desktop"))
        XCTAssertTrue(guard_.isPasswordManager(bundleID: "com.apple.keychainaccess"))
        XCTAssertTrue(guard_.isPasswordManager(bundleID: "com.dashlane.dashlane"))
        XCTAssertTrue(guard_.isPasswordManager(bundleID: "com.lastpass.lastpass-mac"))
        XCTAssertTrue(guard_.isPasswordManager(bundleID: "com.1password.1password"))
        XCTAssertTrue(guard_.isPasswordManager(bundleID: "com.agilebits.onepassword7"))
    }

    func testNormalAppIsNotDetected() {
        let guard_ = makeGuard()
        XCTAssertFalse(guard_.isPasswordManager(bundleID: "com.apple.safari"))
        XCTAssertFalse(guard_.isPasswordManager(bundleID: nil))
        XCTAssertFalse(guard_.isPasswordManager(bundleID: "com.microsoft.VSCode"))
    }

    func testAddAndRetrieveEphemeral() {
        let guard_ = makeGuard()
        let item = makeItem()
        guard_.addEphemeral(item)
        XCTAssertEqual(guard_.currentEphemeral()?.id, item.id)
    }

    func testExpiredEphemeralIsPurged() {
        let guard_ = makeGuard()
        let expired = makeItem(timestamp: Date(timeIntervalSinceNow: -301))
        guard_.addEphemeral(expired)
        XCTAssertNil(guard_.currentEphemeral())
    }

    func testFreshEphemeralSurvivesPurge() {
        let guard_ = makeGuard()
        let fresh = makeItem(timestamp: Date(timeIntervalSinceNow: -60))
        guard_.addEphemeral(fresh)
        XCTAssertNotNil(guard_.currentEphemeral())
    }

    func testCurrentEphemeralReturnsNewest() {
        let guard_ = makeGuard()
        let first = makeItem(timestamp: Date(timeIntervalSinceNow: -10))
        let second = makeItem(timestamp: Date())
        guard_.addEphemeral(first)
        guard_.addEphemeral(second)
        XCTAssertEqual(guard_.currentEphemeral()?.id, second.id)
    }
}

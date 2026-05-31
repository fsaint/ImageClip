// ImageClipTests/ClipboardMonitorTests.swift
import XCTest
@testable import ImageClip

@MainActor
final class ClipboardMonitorTests: XCTestCase {

    func testBuildTextItem() {
        let monitor = ClipboardMonitor(passwordGuard: PasswordGuard())
        let item = monitor.buildItem(
            contentType: .text,
            rawData: Data("hello world".utf8),
            previewText: "hello world",
            filename: nil,
            fileSize: nil,
            sourceApp: "com.apple.terminal"
        )
        XCTAssertEqual(item.contentType, .text)
        XCTAssertEqual(item.previewText, "hello world")
        XCTAssertEqual(item.sourceApp, "com.apple.terminal")
    }

    func testBuildImageItem() {
        let monitor = ClipboardMonitor(passwordGuard: PasswordGuard())
        let data = Data([0x89, 0x50])
        let item = monitor.buildItem(
            contentType: .image,
            rawData: data,
            previewText: nil,
            filename: "shot.png",
            fileSize: 2,
            sourceApp: "com.apple.screencaptureui"
        )
        XCTAssertEqual(item.contentType, .image)
        XCTAssertEqual(item.filename, "shot.png")
        XCTAssertEqual(item.fileSize, 2)
    }

    func testURLDetection() {
        let monitor = ClipboardMonitor(passwordGuard: PasswordGuard())
        let urlString = "https://github.com/groue/GRDB.swift"
        let item = monitor.buildItem(
            contentType: monitor.contentType(for: urlString),
            rawData: Data(urlString.utf8),
            previewText: urlString,
            filename: nil,
            fileSize: nil,
            sourceApp: nil
        )
        XCTAssertEqual(item.contentType, .url)
    }

    func testPreviewTextTruncatedAt200Chars() {
        let monitor = ClipboardMonitor(passwordGuard: PasswordGuard())
        let long = String(repeating: "a", count: 300)
        let preview = monitor.makePreview(for: long)
        XCTAssertEqual(preview.count, 200)
    }
}

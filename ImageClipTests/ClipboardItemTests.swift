// ImageClipTests/ClipboardItemTests.swift
import XCTest
import GRDB
@testable import ImageClip

final class ClipboardItemTests: XCTestCase {

    func testCodableRoundTrip() throws {
        let original = ClipboardItem(
            contentType: .image,
            rawData: Data([0x89, 0x50, 0x4E, 0x47]),
            filename: "shot.png",
            fileSize: 4,
            sourceApp: "com.apple.screencaptureui"
        )
        let encoded = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(ClipboardItem.self, from: encoded)
        XCTAssertEqual(decoded.id, original.id)
        XCTAssertEqual(decoded.contentType, original.contentType)
        XCTAssertEqual(decoded.rawData, original.rawData)
        XCTAssertEqual(decoded.filename, original.filename)
    }

    func testAllContentTypes() {
        XCTAssertEqual(ContentType.text.rawValue, "text")
        XCTAssertEqual(ContentType.image.rawValue, "image")
        XCTAssertEqual(ContentType.file.rawValue, "file")
        XCTAssertEqual(ContentType.url.rawValue, "url")
    }

    func testDefaultTimestampIsNow() {
        let before = Date()
        let item = ClipboardItem(contentType: .text, rawData: Data("hi".utf8))
        let after = Date()
        XCTAssertGreaterThanOrEqual(item.timestamp, before)
        XCTAssertLessThanOrEqual(item.timestamp, after)
    }

    func testPreviewTextIsNil_byDefault() {
        let item = ClipboardItem(contentType: .image, rawData: Data([0x00]))
        XCTAssertNil(item.previewText)
    }
}

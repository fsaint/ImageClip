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
        XCTAssertEqual(decoded.timestamp.timeIntervalSince1970,
                       original.timestamp.timeIntervalSince1970,
                       accuracy: 0.001)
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

    func testGRDBRoundTrip() throws {
        let db = try DatabaseQueue()
        try db.write { db in
            try db.execute(sql: """
                CREATE TABLE clipboard_item (
                    id TEXT PRIMARY KEY,
                    timestamp REAL,
                    contentType TEXT,
                    rawData BLOB,
                    previewText TEXT,
                    filename TEXT,
                    fileSize INTEGER,
                    sourceApp TEXT
                )
            """)
            let item = ClipboardItem(contentType: .image, rawData: Data([0x89, 0x50, 0x4E, 0x47]),
                                      filename: "shot.png")
            try item.insert(db)
            let fetched = try ClipboardItem.fetchOne(db, key: item.id)
            XCTAssertNotNil(fetched)
            XCTAssertEqual(fetched?.contentType, .image)
            XCTAssertEqual(fetched?.filename, "shot.png")
            XCTAssertEqual(fetched?.rawData, item.rawData)
        }
    }
}

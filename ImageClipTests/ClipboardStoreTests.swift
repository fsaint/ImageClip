// ImageClipTests/ClipboardStoreTests.swift
import XCTest
import GRDB
@testable import ImageClip

final class ClipboardStoreTests: XCTestCase {

    func makeStore() throws -> ClipboardStore {
        try ClipboardStore(inMemory: true)
    }

    func makeItem(contentType: ContentType = .text, text: String = "hello") -> ClipboardItem {
        ClipboardItem(
            contentType: contentType,
            rawData: Data(text.utf8),
            previewText: text,
            sourceApp: "com.apple.terminal"
        )
    }

    func testSaveAndFetchAll() throws {
        let store = try makeStore()
        let item = makeItem()
        try store.save(item)
        let results = try store.fetchAll()
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results[0].id, item.id)
    }

    func testFetchAllOrderedNewestFirst() throws {
        let store = try makeStore()
        let old = ClipboardItem(
            id: UUID(), timestamp: Date(timeIntervalSinceNow: -100),
            contentType: .text, rawData: Data("old".utf8), previewText: "old"
        )
        let new = ClipboardItem(
            id: UUID(), timestamp: Date(),
            contentType: .text, rawData: Data("new".utf8), previewText: "new"
        )
        try store.save(old)
        try store.save(new)
        let results = try store.fetchAll()
        XCTAssertEqual(results[0].previewText, "new")
        XCTAssertEqual(results[1].previewText, "old")
    }

    func testSearchByPreviewText() throws {
        let store = try makeStore()
        try store.save(makeItem(text: "swift programming"))
        try store.save(makeItem(text: "hello world"))
        let results = try store.search("swift")
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results[0].previewText, "swift programming")
    }

    func testSearchByFilename() throws {
        let store = try makeStore()
        let item = ClipboardItem(
            contentType: .image, rawData: Data([0x00]),
            filename: "screenshot.png", sourceApp: "com.apple.screencaptureui"
        )
        try store.save(item)
        let results = try store.search("screenshot")
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results[0].filename, "screenshot.png")
    }

    func testSearchEmptyQueryReturnsAll() throws {
        let store = try makeStore()
        try store.save(makeItem(text: "one"))
        try store.save(makeItem(text: "two"))
        let results = try store.search("")
        XCTAssertEqual(results.count, 2)
    }

    func testDeleteSingleItem() throws {
        let store = try makeStore()
        let item = makeItem(text: "to-delete")
        let other = makeItem(text: "keep")
        try store.save(item)
        try store.save(other)
        try store.delete(item)
        let results = try store.fetchAll()
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results[0].previewText, "keep")
    }

    func testTrimsToMaxItems() throws {
        let store = try makeStore()
        for i in 0..<1005 {
            let item = ClipboardItem(
                timestamp: Date(timeIntervalSinceNow: Double(i)),
                contentType: .text,
                rawData: Data("item\(i)".utf8),
                previewText: "item\(i)"
            )
            try store.save(item)
        }
        let count = try store.fetchAll().count
        XCTAssertEqual(count, 1000)
        let retained = try store.fetchAll()
        // item0 through item4 have the lowest timestamps — they must be gone
        XCTAssertFalse(retained.contains { $0.previewText == "item0" })
        XCTAssertFalse(retained.contains { $0.previewText == "item4" })
        // item1004 has the highest timestamp — it must be retained
        XCTAssertTrue(retained.contains  { $0.previewText == "item1004" })
    }

    func testDeleteAll() throws {
        let store = try makeStore()
        try store.save(makeItem())
        try store.save(makeItem())
        try store.deleteAll()
        XCTAssertTrue(try store.fetchAll().isEmpty)
    }
}

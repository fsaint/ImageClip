// ImageClipTests/ClipboardHistoryViewModelTests.swift
import XCTest
@testable import ImageClip

@MainActor
final class ClipboardHistoryViewModelTests: XCTestCase {

    func makeStore() throws -> ClipboardStore { try ClipboardStore(inMemory: true) }

    func makeItem(text: String, offset: TimeInterval = 0) -> ClipboardItem {
        ClipboardItem(timestamp: Date(timeIntervalSinceNow: offset),
                      contentType: .text, rawData: Data(text.utf8), previewText: text)
    }

    func testLoadItemsFromStore() async throws {
        let store = try makeStore()
        try store.save(makeItem(text: "alpha"))
        try store.save(makeItem(text: "beta"))
        let vm = ClipboardHistoryViewModel(store: store, passwordGuard: PasswordGuard())
        vm.reload()
        XCTAssertEqual(vm.items.count, 2)
    }

    func testFirstItemIsSelected_afterReload() async throws {
        let store = try makeStore()
        try store.save(makeItem(text: "first", offset: -1))
        try store.save(makeItem(text: "second", offset: 0))
        let vm = ClipboardHistoryViewModel(store: store, passwordGuard: PasswordGuard())
        vm.reload()
        XCTAssertEqual(vm.selectedItem?.previewText, "second")
    }

    func testSelectNext() throws {
        let store = try makeStore()
        try store.save(makeItem(text: "old", offset: -10))
        try store.save(makeItem(text: "new", offset: 0))
        let vm = ClipboardHistoryViewModel(store: store, passwordGuard: PasswordGuard())
        vm.reload()
        XCTAssertEqual(vm.selectedItem?.previewText, "new")
        vm.selectNext()
        XCTAssertEqual(vm.selectedItem?.previewText, "old")
    }

    func testSelectPrevious() throws {
        let store = try makeStore()
        try store.save(makeItem(text: "old", offset: -10))
        try store.save(makeItem(text: "new", offset: 0))
        let vm = ClipboardHistoryViewModel(store: store, passwordGuard: PasswordGuard())
        vm.reload()
        vm.selectNext()
        vm.selectPrevious()
        XCTAssertEqual(vm.selectedItem?.previewText, "new")
    }

    func testSearchFiltersItems() throws {
        let store = try makeStore()
        try store.save(makeItem(text: "swift code"))
        try store.save(makeItem(text: "python code"))
        let vm = ClipboardHistoryViewModel(store: store, passwordGuard: PasswordGuard())
        vm.searchQuery = "swift"
        vm.applySearch()
        XCTAssertEqual(vm.items.count, 1)
        XCTAssertEqual(vm.items[0].previewText, "swift code")
    }

    func testEmptySearchShowsAll() throws {
        let store = try makeStore()
        try store.save(makeItem(text: "one"))
        try store.save(makeItem(text: "two"))
        let vm = ClipboardHistoryViewModel(store: store, passwordGuard: PasswordGuard())
        vm.searchQuery = ""
        vm.applySearch()
        XCTAssertEqual(vm.items.count, 2)
    }
}

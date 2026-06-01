// ImageClip/UI/ClipboardHistoryViewModel.swift
import AppKit
import Combine

@MainActor
class ClipboardHistoryViewModel: ObservableObject {
    @Published var items: [ClipboardItem] = []
    @Published var selectedItem: ClipboardItem?
    @Published var searchQuery: String = ""

    private let store: ClipboardStore
    private let passwordGuard: PasswordGuard
    private var observer: NSObjectProtocol?

    init(store: ClipboardStore, passwordGuard: PasswordGuard) {
        self.store = store
        self.passwordGuard = passwordGuard
        reload()
        observer = NotificationCenter.default.addObserver(
            forName: .clipboardDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in self?.reload() }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    func reload() {
        items = (try? store.fetchAll()) ?? []
        if selectedItem == nil || !items.contains(where: { $0.id == selectedItem?.id }) {
            selectedItem = items.first
        }
    }

    func applySearch() {
        items = (try? store.search(searchQuery)) ?? []
        selectedItem = items.first
    }

    func selectNext() {
        guard let current = selectedItem,
              let idx = items.firstIndex(where: { $0.id == current.id }),
              idx + 1 < items.count else { return }
        selectedItem = items[idx + 1]
    }

    func selectPrevious() {
        guard let current = selectedItem,
              let idx = items.firstIndex(where: { $0.id == current.id }),
              idx > 0 else { return }
        selectedItem = items[idx - 1]
    }

    func pasteSelected() {
        guard let item = selectedItem else { return }
        pasteItem(item)
    }

    func pasteItem(_ item: ClipboardItem) {
        let pb = NSPasteboard.general
        pb.clearContents()
        switch item.contentType {
        case .text, .url:
            if let string = String(data: item.rawData, encoding: .utf8) {
                pb.setString(string, forType: .string)
            }
        case .image:
            pb.setData(item.rawData, forType: .tiff)
        case .file:
            if let urlString = String(data: item.rawData, encoding: .utf8),
               let url = URL(string: urlString) {
                pb.writeObjects([url as NSURL])
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            let src = CGEventSource(stateID: .hidSystemState)
            let down = CGEvent(keyboardEventSource: src, virtualKey: 0x09, keyDown: true)
            let up = CGEvent(keyboardEventSource: src, virtualKey: 0x09, keyDown: false)
            down?.flags = .maskCommand
            up?.flags = .maskCommand
            down?.post(tap: .cgAnnotatedSessionEventTap)
            up?.post(tap: .cgAnnotatedSessionEventTap)
        }
    }
}

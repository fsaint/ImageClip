// ImageClip/UI/ClipboardHistoryView.swift
import SwiftUI

struct ClipboardHistoryView: View {
    @StateObject private var vm: ClipboardHistoryViewModel
    let onDismiss: () -> Void

    init(store: ClipboardStore, passwordGuard: PasswordGuard, onDismiss: @escaping () -> Void) {
        _vm = StateObject(wrappedValue: ClipboardHistoryViewModel(store: store, passwordGuard: passwordGuard))
        self.onDismiss = onDismiss
    }

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            Divider()
            HSplitView {
                list.frame(minWidth: 200, maxWidth: 220)
                previewPanel
            }
        }
        .frame(width: 600, height: 400)
        .background(.regularMaterial)
        .onKeyPress(.escape) { onDismiss(); return .handled }
        .onKeyPress(.upArrow) { vm.selectPrevious(); return .handled }
        .onKeyPress(.downArrow) { vm.selectNext(); return .handled }
        .onKeyPress(.return) {
            vm.pasteSelected()
            onDismiss()
            return .handled
        }
        .onAppear { vm.reload() }
    }

    private var searchBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.secondary)
                .font(.system(size: 13))
            TextField("Search clipboard…", text: $vm.searchQuery)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .onChange(of: vm.searchQuery) { _, _ in vm.applySearch() }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var list: some View {
        ScrollView {
            LazyVStack(spacing: 2) {
                ForEach(vm.items) { item in
                    ClipboardListRow(item: item, isSelected: vm.selectedItem?.id == item.id)
                        .contentShape(Rectangle())
                        .onTapGesture { vm.selectedItem = item }
                        .onTapGesture(count: 2) { vm.pasteItem(item); onDismiss() }
                }
            }
            .padding(4)
        }
    }

    private var previewPanel: some View {
        Group {
            if let item = vm.selectedItem {
                ClipboardPreviewView(item: item) {
                    vm.pasteItem(item)
                    onDismiss()
                }
            } else {
                VStack {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 36))
                        .foregroundColor(.secondary.opacity(0.4))
                    Text("Copy something to get started")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

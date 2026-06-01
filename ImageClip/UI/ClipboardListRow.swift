// ImageClip/UI/ClipboardListRow.swift
import SwiftUI
import AppKit

struct ClipboardListRow: View {
    let item: ClipboardItem
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 8) {
            thumbnail
                .frame(width: 32, height: 32)
                .clipShape(RoundedRectangle(cornerRadius: 5))
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(isSelected ? .white : .primary)
                    .lineLimit(1)
                Text(relativeTime)
                    .font(.system(size: 9))
                    .foregroundColor(isSelected ? .white.opacity(0.7) : .secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(isSelected ? Color.accentColor : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 5))
    }

    @ViewBuilder
    private var thumbnail: some View {
        switch item.contentType {
        case .image:
            if let img = NSImage(data: item.rawData) {
                Image(nsImage: img).resizable().scaledToFill()
            } else {
                iconView("photo")
            }
        case .text:
            iconView("doc.text")
        case .url:
            iconView("link")
        case .file:
            iconView("doc")
        }
    }

    private func iconView(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 14))
            .foregroundColor(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.secondary.opacity(0.1))
    }

    private var label: String {
        switch item.contentType {
        case .image, .file: return item.filename ?? "Untitled"
        case .text, .url: return item.previewText ?? ""
        }
    }

    private var relativeTime: String {
        let diff = Date().timeIntervalSince(item.timestamp)
        switch diff {
        case ..<60: return "\(Int(diff))s ago"
        case ..<3600: return "\(Int(diff / 60))m ago"
        case ..<86400: return "\(Int(diff / 3600))h ago"
        default: return "\(Int(diff / 86400))d ago"
        }
    }
}

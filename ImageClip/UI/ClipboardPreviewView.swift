// ImageClip/UI/ClipboardPreviewView.swift
import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ClipboardPreviewView: View {
    let item: ClipboardItem
    let onPaste: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Spacer()
            preview
            metadata
            actions
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    @ViewBuilder
    private var preview: some View {
        switch item.contentType {
        case .image:
            if let img = NSImage(data: item.rawData) {
                Image(nsImage: img)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 160)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .onDrag { dragProvider(for: item) }
            }
        case .text, .url:
            ScrollView {
                Text(item.previewText ?? "")
                    .font(.system(size: 12, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
            }
            .frame(maxHeight: 160)
            .background(Color.secondary.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 8))
        case .file:
            VStack {
                Image(systemName: "doc.fill")
                    .font(.system(size: 48))
                    .foregroundColor(.secondary)
                Text(item.filename ?? "File")
                    .font(.caption)
            }
        }
    }

    private var metadata: some View {
        VStack(spacing: 3) {
            Text(metaTitle)
                .font(.system(size: 12, weight: .medium))
            Text(metaDetail)
                .font(.system(size: 10))
                .foregroundColor(.secondary)
        }
    }

    private var metaTitle: String {
        switch item.contentType {
        case .image, .file: return item.filename ?? "Untitled"
        case .text: return "Text"
        case .url: return "URL"
        }
    }

    private var metaDetail: String {
        var parts: [String] = []
        if let size = item.fileSize {
            parts.append(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))
        }
        if let app = item.sourceApp?.components(separatedBy: ".").last {
            parts.append("from \(app.capitalized)")
        }
        return parts.joined(separator: " · ")
    }

    private var actions: some View {
        HStack(spacing: 10) {
            Button(action: onPaste) {
                Label("Paste", systemImage: "arrow.down.doc")
                    .font(.system(size: 11, weight: .medium))
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.return, modifiers: [])

            if item.contentType == .image {
                Text("or drag image above")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }
        }
    }

    private func dragProvider(for item: ClipboardItem) -> NSItemProvider {
        let provider = NSItemProvider()
        // Convert to PNG regardless of source format (rawData may be TIFF).
        let pngData: Data? = NSImage(data: item.rawData).flatMap { img in
            img.tiffRepresentation
                .flatMap { NSBitmapImageRep(data: $0) }
                .flatMap { $0.representation(using: .png, properties: [:]) }
        }
        provider.registerDataRepresentation(
            forTypeIdentifier: UTType.png.identifier,
            visibility: .all
        ) { completion in
            completion(pngData ?? item.rawData, nil)
            return nil
        }
        // Also offer TIFF so Finder and other apps that prefer it can use it.
        provider.registerDataRepresentation(
            forTypeIdentifier: UTType.tiff.identifier,
            visibility: .all
        ) { completion in
            completion(NSImage(data: item.rawData)?.tiffRepresentation ?? item.rawData, nil)
            return nil
        }
        return provider
    }
}

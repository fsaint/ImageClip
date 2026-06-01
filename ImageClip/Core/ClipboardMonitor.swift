// ImageClip/Core/ClipboardMonitor.swift
import AppKit

@MainActor
protocol ClipboardMonitorDelegate: AnyObject {
    func clipboardDidChange(item: ClipboardItem, isEphemeral: Bool)
}

@MainActor
final class ClipboardMonitor {
    weak var delegate: ClipboardMonitorDelegate?
    private var timer: Timer?
    private var lastChangeCount: Int
    private let passwordGuard: PasswordGuard

    init(passwordGuard: PasswordGuard) {
        self.passwordGuard = passwordGuard
        self.lastChangeCount = NSPasteboard.general.changeCount
    }

    func start() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func poll() {
        let current = NSPasteboard.general.changeCount
        guard current != lastChangeCount else { return }
        lastChangeCount = current

        let sourceApp = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let isEphemeral = passwordGuard.isPasswordManager(bundleID: sourceApp)

        guard let item = readPasteboard(sourceApp: sourceApp) else { return }

        if isEphemeral {
            passwordGuard.addEphemeral(item)
        }
        delegate?.clipboardDidChange(item: item, isEphemeral: isEphemeral)
    }

    private func readPasteboard(sourceApp: String?) -> ClipboardItem? {
        let pb = NSPasteboard.general

        if let tiffData = pb.data(forType: .tiff) {
            let ts = Int(Date().timeIntervalSince1970)
            return buildItem(contentType: .image, rawData: tiffData,
                             previewText: nil, filename: "screenshot-\(ts).png",
                             fileSize: tiffData.count, sourceApp: sourceApp)
        }

        if let pngData = pb.data(forType: .png) {
            let ts = Int(Date().timeIntervalSince1970)
            return buildItem(contentType: .image, rawData: pngData,
                             previewText: nil, filename: "screenshot-\(ts).png",
                             fileSize: pngData.count, sourceApp: sourceApp)
        }

        if let urls = pb.readObjects(forClasses: [NSURL.self], options: nil) as? [URL],
           let url = urls.first, url.isFileURL {
            guard let data = url.absoluteString.data(using: .utf8) else { return nil }
            return buildItem(contentType: .file, rawData: data,
                             previewText: nil, filename: url.lastPathComponent,
                             fileSize: nil, sourceApp: sourceApp)
        }

        if let string = pb.string(forType: .string) {
            guard let data = string.data(using: .utf8) else { return nil }
            let type = contentType(for: string)
            let preview = makePreview(for: string)
            return buildItem(contentType: type, rawData: data,
                             previewText: preview, filename: nil,
                             fileSize: nil, sourceApp: sourceApp)
        }

        return nil
    }

    // Internal helpers exposed for testing
    func buildItem(contentType: ContentType, rawData: Data, previewText: String?,
                   filename: String?, fileSize: Int?, sourceApp: String?) -> ClipboardItem {
        ClipboardItem(contentType: contentType, rawData: rawData,
                      previewText: previewText, filename: filename,
                      fileSize: fileSize, sourceApp: sourceApp)
    }

    func contentType(for string: String) -> ContentType {
        (string.hasPrefix("http://") || string.hasPrefix("https://")) ? .url : .text
    }

    func makePreview(for string: String) -> String {
        String(string.prefix(200))
    }
}

// ImageClip/Models/ClipboardItem.swift
import Foundation
import GRDB

enum ContentType: String, Codable, Equatable {
    case text, image, file, url
}

extension ContentType: DatabaseValueConvertible {
    var databaseValue: DatabaseValue { rawValue.databaseValue }

    static func fromDatabaseValue(_ dbValue: DatabaseValue) -> ContentType? {
        guard let raw = String.fromDatabaseValue(dbValue) else { return nil }
        return ContentType(rawValue: raw)
    }
}

struct ClipboardItem: Codable, Identifiable {
    let id: UUID
    var timestamp: Date
    let contentType: ContentType
    let rawData: Data
    let previewText: String?
    let filename: String?
    let fileSize: Int?
    let sourceApp: String?

    init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        contentType: ContentType,
        rawData: Data,
        previewText: String? = nil,
        filename: String? = nil,
        fileSize: Int? = nil,
        sourceApp: String? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.contentType = contentType
        self.rawData = rawData
        self.previewText = previewText
        self.filename = filename
        self.fileSize = fileSize
        self.sourceApp = sourceApp
    }
}

extension ClipboardItem: FetchableRecord, PersistableRecord {
    static var databaseTableName: String { "clipboard_item" }
}

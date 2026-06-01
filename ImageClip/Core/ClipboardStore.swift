// ImageClip/Core/ClipboardStore.swift
import Foundation
import GRDB

final class ClipboardStore {
    private static let maxItems = 1000
    private let dbQueue: DatabaseQueue

    init(inMemory: Bool = false) throws {
        if inMemory {
            dbQueue = try DatabaseQueue()
        } else {
            let url = try FileManager.default
                .url(for: .applicationSupportDirectory, in: .userDomainMask,
                     appropriateFor: nil, create: true)
                .appendingPathComponent("ImageClip")
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            dbQueue = try DatabaseQueue(path: url.appendingPathComponent("history.sqlite").path)
        }
        try migrate()
    }

    private func migrate() throws {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1") { db in
            try db.create(table: ClipboardItem.databaseTableName) { t in
                t.column("id", .text).primaryKey()
                t.column("timestamp", .real).notNull().indexed()
                t.column("contentType", .text).notNull()
                t.column("rawData", .blob).notNull()
                t.column("previewText", .text)
                t.column("filename", .text)
                t.column("fileSize", .integer)
                t.column("sourceApp", .text)
            }
        }
        try migrator.migrate(dbQueue)
    }

    func save(_ item: ClipboardItem) throws {
        try dbQueue.write { db in
            try item.insert(db)
            let count = try ClipboardItem.fetchCount(db)
            if count > ClipboardStore.maxItems {
                let excess = count - ClipboardStore.maxItems
                try ClipboardItem
                    .order(Column("timestamp").asc)
                    .limit(excess)
                    .deleteAll(db)
            }
        }
    }

    func fetchAll() throws -> [ClipboardItem] {
        try dbQueue.read { db in
            try ClipboardItem
                .order(Column("timestamp").desc)
                .fetchAll(db)
        }
    }

    func search(_ query: String) throws -> [ClipboardItem] {
        guard !query.isEmpty else { return try fetchAll() }
        return try dbQueue.read { db in
            let escaped = query
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "%",  with: "\\%")
                .replacingOccurrences(of: "_",  with: "\\_")
            let pattern = "%\(escaped)%"
            return try ClipboardItem
                .filter(Column("previewText").like(pattern, escape: "\\") ||
                        Column("filename").like(pattern, escape: "\\"))
                .order(Column("timestamp").desc)
                .fetchAll(db)
        }
    }

    func delete(_ item: ClipboardItem) throws {
        try dbQueue.write { db in
            _ = try item.delete(db)
        }
    }

    func deleteAll() throws {
        try dbQueue.write { db in
            try ClipboardItem.deleteAll(db)
        }
    }

    func findByRawData(_ data: Data) throws -> ClipboardItem? {
        try dbQueue.read { db in
            try ClipboardItem
                .filter(Column("rawData") == data)
                .fetchOne(db)
        }
    }

    func touch(_ item: ClipboardItem) throws {
        var updated = item
        updated.timestamp = Date()
        try dbQueue.write { db in try updated.update(db) }
    }
}

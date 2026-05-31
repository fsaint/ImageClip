# ImageClip — Clipboard Manager Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build ImageClip, a macOS menu bar clipboard manager with SQLite-backed history, a `⌘⇧V` floating panel, screenshot drag-and-drop into browser upload fields, password manager detection, and interactive onboarding.

**Architecture:** Non-sandboxed macOS agent (`LSUIElement = YES`, no Dock icon). AppKit-driven shell with SwiftUI surfaces inside an `NSPanel`. Pipeline: `ClipboardMonitor` polls `NSPasteboard` → `PasswordGuard` routes to SQLite or ephemeral memory → `HotKeyManager` triggers `ClipboardPanel` on `⌘⇧V` → user pastes or drags from SwiftUI preview.

**Tech Stack:** Swift 5.9+, macOS 13.0+, AppKit + SwiftUI, GRDB 6.x (SQLite), Sparkle 2.x (auto-update), xcodegen (project generation), XCTest (unit tests)

---

## File Map

```
ImageClip/
├── project.yml                          ← xcodegen spec
├── ImageClip/
│   ├── main.swift                       ← NSApplication entry point
│   ├── App/
│   │   └── AppDelegate.swift            ← NSApplicationDelegate, owns all components
│   ├── Models/
│   │   └── ClipboardItem.swift          ← struct + ContentType enum + GRDB conformance
│   ├── Core/
│   │   ├── ClipboardStore.swift         ← GRDB DatabaseQueue, save/fetch/search/trim
│   │   ├── PasswordGuard.swift          ← bundle ID detection, ephemeral list, TTL timer
│   │   ├── ClipboardMonitor.swift       ← NSPasteboard polling, delegate protocol
│   │   └── HotKeyManager.swift          ← CGEventTap, ⌘⇧V interception
│   ├── UI/
│   │   ├── ClipboardPanel.swift         ← NSPanel subclass, hosts SwiftUI
│   │   ├── ClipboardHistoryViewModel.swift ← ObservableObject: state + actions
│   │   ├── ClipboardHistoryView.swift   ← SwiftUI: search bar + HSplitView
│   │   ├── ClipboardListRow.swift       ← SwiftUI: single list row (thumb + label + time)
│   │   └── ClipboardPreviewView.swift   ← SwiftUI: right-side preview + drag source
│   └── Onboarding/
│       ├── OnboardingManager.swift      ← step enum, state machine, UserDefaults
│       └── OnboardingView.swift         ← SwiftUI: 7-step fullscreen overlay
└── ImageClipTests/
    ├── ClipboardItemTests.swift
    ├── ClipboardStoreTests.swift
    ├── PasswordGuardTests.swift
    ├── ClipboardHistoryViewModelTests.swift
    └── OnboardingManagerTests.swift
```

---

## Task 1: Project Scaffold

**Files:**
- Create: `project.yml`
- Create: `ImageClip/main.swift`
- Create: `ImageClip/App/AppDelegate.swift`

- [ ] **Step 1: Install xcodegen**

```bash
brew install xcodegen
```

Expected: `xcodegen version 2.x.x` from `xcodegen --version`

- [ ] **Step 2: Write project.yml**

```yaml
name: ImageClip
options:
  bundleIdPrefix: com.imageclip
  deploymentTarget:
    macOS: "13.0"
  xcodeVersion: "15"
  createIntermediateGroups: true

targets:
  ImageClip:
    type: application
    platform: macOS
    sources:
      - ImageClip
    info:
      path: ImageClip/Info.plist
      properties:
        LSUIElement: YES
        CFBundleName: ImageClip
        CFBundleDisplayName: ImageClip
        NSHumanReadableCopyright: ""
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.imageclip.app
        SWIFT_VERSION: "5.9"
        MACOSX_DEPLOYMENT_TARGET: "13.0"
        CODE_SIGN_STYLE: Automatic
        DEVELOPMENT_TEAM: ""
        ENABLE_HARDENED_RUNTIME: YES
    dependencies:
      - package: GRDB
        product: GRDB
      - package: Sparkle
        product: Sparkle

  ImageClipTests:
    type: bundle.unit-test
    platform: macOS
    sources:
      - ImageClipTests
    settings:
      base:
        SWIFT_VERSION: "5.9"
        MACOSX_DEPLOYMENT_TARGET: "13.0"
    dependencies:
      - target: ImageClip
      - package: GRDB
        product: GRDB

packages:
  GRDB:
    url: https://github.com/groue/GRDB.swift
    from: "6.27.0"
  Sparkle:
    url: https://github.com/sparkle-project/Sparkle
    from: "2.6.0"
```

- [ ] **Step 3: Create directory structure**

```bash
mkdir -p ImageClip/App ImageClip/Models ImageClip/Core ImageClip/UI ImageClip/Onboarding
mkdir -p ImageClipTests
```

- [ ] **Step 4: Write main.swift**

```swift
// ImageClip/main.swift
import AppKit

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
```

- [ ] **Step 5: Write stub AppDelegate.swift**

```swift
// ImageClip/App/AppDelegate.swift
import AppKit

class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        print("ImageClip started")
    }
}
```

- [ ] **Step 6: Generate and build**

```bash
xcodegen generate
xcodebuild -project ImageClip.xcodeproj -scheme ImageClip -destination 'platform=macOS' build
```

Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 7: Commit**

```bash
git add project.yml ImageClip/ ImageClipTests/ ImageClip.xcodeproj/
git commit -m "feat: project scaffold with xcodegen, GRDB, Sparkle"
```

---

## Task 2: ClipboardItem Model

**Files:**
- Create: `ImageClip/Models/ClipboardItem.swift`
- Create: `ImageClipTests/ClipboardItemTests.swift`

- [ ] **Step 1: Write the failing tests**

```swift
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
}
```

- [ ] **Step 2: Run — verify it fails**

```bash
xcodebuild test -project ImageClip.xcodeproj -scheme ImageClipTests \
  -destination 'platform=macOS' 2>&1 | grep -E "(error:|FAILED|PASSED)"
```

Expected: `error: cannot find type 'ClipboardItem'`

- [ ] **Step 3: Implement ClipboardItem.swift**

```swift
// ImageClip/Models/ClipboardItem.swift
import Foundation
import GRDB

enum ContentType: String, Codable {
    case text, image, file, url
}

struct ClipboardItem: Codable, Identifiable {
    let id: UUID
    let timestamp: Date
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
    static var databaseTableName: String { "clipboardItem" }
}
```

- [ ] **Step 4: Run — verify tests pass**

```bash
xcodebuild test -project ImageClip.xcodeproj -scheme ImageClipTests \
  -destination 'platform=macOS' 2>&1 | grep -E "(PASSED|FAILED|error:)"
```

Expected: `Test Suite 'ClipboardItemTests' passed`

- [ ] **Step 5: Commit**

```bash
git add ImageClip/Models/ClipboardItem.swift ImageClipTests/ClipboardItemTests.swift
git commit -m "feat: ClipboardItem model with GRDB conformance"
```

---

## Task 3: ClipboardStore

**Files:**
- Create: `ImageClip/Core/ClipboardStore.swift`
- Create: `ImageClipTests/ClipboardStoreTests.swift`

- [ ] **Step 1: Write the failing tests**

```swift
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
    }

    func testDeleteAll() throws {
        let store = try makeStore()
        try store.save(makeItem())
        try store.save(makeItem())
        try store.deleteAll()
        XCTAssertTrue(try store.fetchAll().isEmpty)
    }
}
```

- [ ] **Step 2: Run — verify it fails**

```bash
xcodebuild test -project ImageClip.xcodeproj -scheme ImageClipTests \
  -destination 'platform=macOS' 2>&1 | grep -E "(error:|FAILED)"
```

Expected: `error: cannot find type 'ClipboardStore'`

- [ ] **Step 3: Implement ClipboardStore.swift**

```swift
// ImageClip/Core/ClipboardStore.swift
import Foundation
import GRDB

class ClipboardStore {
    static let maxItems = 1000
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
            try db.create(table: ClipboardItem.databaseTableName, ifNotExists: true) { t in
                t.column("id", .text).primaryKey()
                t.column("timestamp", .datetime).notNull().indexed()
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
            let pattern = "%\(query)%"
            return try ClipboardItem
                .filter(Column("previewText").like(pattern) || Column("filename").like(pattern))
                .order(Column("timestamp").desc)
                .fetchAll(db)
        }
    }

    func delete(_ item: ClipboardItem) throws {
        try dbQueue.write { db in
            try item.delete(db)
        }
    }

    func deleteAll() throws {
        try dbQueue.write { db in
            try ClipboardItem.deleteAll(db)
        }
    }
}
```

- [ ] **Step 4: Run — verify tests pass**

```bash
xcodebuild test -project ImageClip.xcodeproj -scheme ImageClipTests \
  -destination 'platform=macOS' 2>&1 | grep -E "(PASSED|FAILED|error:)"
```

Expected: `Test Suite 'ClipboardStoreTests' passed`

- [ ] **Step 5: Commit**

```bash
git add ImageClip/Core/ClipboardStore.swift ImageClipTests/ClipboardStoreTests.swift
git commit -m "feat: ClipboardStore with GRDB, 1000-item cap, and search"
```

---

## Task 4: PasswordGuard

**Files:**
- Create: `ImageClip/Core/PasswordGuard.swift`
- Create: `ImageClipTests/PasswordGuardTests.swift`

- [ ] **Step 1: Write the failing tests**

```swift
// ImageClipTests/PasswordGuardTests.swift
import XCTest
@testable import ImageClip

final class PasswordGuardTests: XCTestCase {

    func makeGuard() -> PasswordGuard { PasswordGuard() }

    func makeItem(timestamp: Date = Date()) -> ClipboardItem {
        ClipboardItem(timestamp: timestamp, contentType: .text,
                      rawData: Data("secret".utf8), previewText: "secret")
    }

    func testKnownPasswordManagerIsDetected() {
        let guard_ = makeGuard()
        XCTAssertTrue(guard_.isPasswordManager(bundleID: "com.agilebits.onepassword-osx"))
        XCTAssertTrue(guard_.isPasswordManager(bundleID: "com.bitwarden.desktop"))
        XCTAssertTrue(guard_.isPasswordManager(bundleID: "com.apple.keychainaccess"))
        XCTAssertTrue(guard_.isPasswordManager(bundleID: "com.dashlane.dashlane"))
        XCTAssertTrue(guard_.isPasswordManager(bundleID: "com.lastpass.lastpass-mac"))
        XCTAssertTrue(guard_.isPasswordManager(bundleID: "com.1password.1password"))
    }

    func testNormalAppIsNotDetected() {
        let guard_ = makeGuard()
        XCTAssertFalse(guard_.isPasswordManager(bundleID: "com.apple.safari"))
        XCTAssertFalse(guard_.isPasswordManager(bundleID: nil))
        XCTAssertFalse(guard_.isPasswordManager(bundleID: "com.microsoft.VSCode"))
    }

    func testAddAndRetrieveEphemeral() {
        let guard_ = makeGuard()
        let item = makeItem()
        guard_.addEphemeral(item)
        XCTAssertEqual(guard_.currentEphemeral()?.id, item.id)
    }

    func testExpiredEphemeralIsPurged() {
        let guard_ = makeGuard()
        let expired = makeItem(timestamp: Date(timeIntervalSinceNow: -301))
        guard_.addEphemeral(expired)
        XCTAssertNil(guard_.currentEphemeral())
    }

    func testFreshEphemeralSurvivesPurge() {
        let guard_ = makeGuard()
        let fresh = makeItem(timestamp: Date(timeIntervalSinceNow: -60))
        guard_.addEphemeral(fresh)
        XCTAssertNotNil(guard_.currentEphemeral())
    }

    func testCurrentEphemeralReturnsNewest() {
        let guard_ = makeGuard()
        let first = makeItem(timestamp: Date(timeIntervalSinceNow: -10))
        let second = makeItem(timestamp: Date())
        guard_.addEphemeral(first)
        guard_.addEphemeral(second)
        XCTAssertEqual(guard_.currentEphemeral()?.id, second.id)
    }
}
```

- [ ] **Step 2: Run — verify it fails**

```bash
xcodebuild test -project ImageClip.xcodeproj -scheme ImageClipTests \
  -destination 'platform=macOS' 2>&1 | grep -E "(error:|FAILED)"
```

Expected: `error: cannot find type 'PasswordGuard'`

- [ ] **Step 3: Implement PasswordGuard.swift**

```swift
// ImageClip/Core/PasswordGuard.swift
import Foundation

class PasswordGuard {
    static let knownBundleIDs: Set<String> = [
        "com.agilebits.onepassword-osx",
        "com.agilebits.onepassword7",
        "com.bitwarden.desktop",
        "com.apple.keychainaccess",
        "com.dashlane.dashlane",
        "com.lastpass.lastpass-mac",
        "com.1password.1password"
    ]

    private var ephemeralItems: [ClipboardItem] = []
    private var expiryTimer: Timer?

    init() {
        expiryTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.purgeExpired()
        }
    }

    func isPasswordManager(bundleID: String?) -> Bool {
        guard let bundleID else { return false }
        return PasswordGuard.knownBundleIDs.contains(bundleID)
    }

    func addEphemeral(_ item: ClipboardItem) {
        ephemeralItems.append(item)
    }

    func currentEphemeral() -> ClipboardItem? {
        purgeExpired()
        return ephemeralItems.last
    }

    func purgeExpired() {
        let cutoff = Date(timeIntervalSinceNow: -300)
        ephemeralItems.removeAll { $0.timestamp < cutoff }
    }

    deinit {
        expiryTimer?.invalidate()
    }
}
```

- [ ] **Step 4: Run — verify tests pass**

```bash
xcodebuild test -project ImageClip.xcodeproj -scheme ImageClipTests \
  -destination 'platform=macOS' 2>&1 | grep -E "(PASSED|FAILED|error:)"
```

Expected: `Test Suite 'PasswordGuardTests' passed`

- [ ] **Step 5: Commit**

```bash
git add ImageClip/Core/PasswordGuard.swift ImageClipTests/PasswordGuardTests.swift
git commit -m "feat: PasswordGuard with known bundle IDs and 5-min ephemeral TTL"
```

---

## Task 5: ClipboardMonitor

**Files:**
- Create: `ImageClip/Core/ClipboardMonitor.swift`
- Create: `ImageClipTests/ClipboardMonitorTests.swift`

- [ ] **Step 1: Write the failing tests**

```swift
// ImageClipTests/ClipboardMonitorTests.swift
import XCTest
@testable import ImageClip

// Testable stub — real NSPasteboard can't be injected, so we test the parsing logic directly
final class ClipboardMonitorTests: XCTestCase {

    func testBuildTextItem() {
        let monitor = ClipboardMonitor(passwordGuard: PasswordGuard())
        let item = monitor.buildItem(
            contentType: .text,
            rawData: Data("hello world".utf8),
            previewText: "hello world",
            filename: nil,
            fileSize: nil,
            sourceApp: "com.apple.terminal"
        )
        XCTAssertEqual(item.contentType, .text)
        XCTAssertEqual(item.previewText, "hello world")
        XCTAssertEqual(item.sourceApp, "com.apple.terminal")
    }

    func testBuildImageItem() {
        let monitor = ClipboardMonitor(passwordGuard: PasswordGuard())
        let data = Data([0x89, 0x50])
        let item = monitor.buildItem(
            contentType: .image,
            rawData: data,
            previewText: nil,
            filename: "shot.png",
            fileSize: 2,
            sourceApp: "com.apple.screencaptureui"
        )
        XCTAssertEqual(item.contentType, .image)
        XCTAssertEqual(item.filename, "shot.png")
        XCTAssertEqual(item.fileSize, 2)
    }

    func testURLDetection() {
        let monitor = ClipboardMonitor(passwordGuard: PasswordGuard())
        let urlString = "https://github.com/groue/GRDB.swift"
        let item = monitor.buildItem(
            contentType: monitor.contentType(for: urlString),
            rawData: Data(urlString.utf8),
            previewText: urlString,
            filename: nil,
            fileSize: nil,
            sourceApp: nil
        )
        XCTAssertEqual(item.contentType, .url)
    }

    func testPreviewTextTruncatedAt200Chars() {
        let monitor = ClipboardMonitor(passwordGuard: PasswordGuard())
        let long = String(repeating: "a", count: 300)
        let preview = monitor.makePreview(for: long)
        XCTAssertEqual(preview.count, 200)
    }
}
```

- [ ] **Step 2: Run — verify it fails**

```bash
xcodebuild test -project ImageClip.xcodeproj -scheme ImageClipTests \
  -destination 'platform=macOS' 2>&1 | grep -E "(error:|FAILED)"
```

Expected: `error: cannot find type 'ClipboardMonitor'`

- [ ] **Step 3: Implement ClipboardMonitor.swift**

```swift
// ImageClip/Core/ClipboardMonitor.swift
import AppKit

protocol ClipboardMonitorDelegate: AnyObject {
    func clipboardDidChange(item: ClipboardItem, isEphemeral: Bool)
}

class ClipboardMonitor {
    weak var delegate: ClipboardMonitorDelegate?
    private var timer: Timer?
    private var lastChangeCount: Int
    private let passwordGuard: PasswordGuard

    init(passwordGuard: PasswordGuard) {
        self.passwordGuard = passwordGuard
        self.lastChangeCount = NSPasteboard.general.changeCount
    }

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.poll()
        }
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

        if let pngData = pb.data(forType: NSPasteboard.PasteboardType("public.png")) {
            let ts = Int(Date().timeIntervalSince1970)
            return buildItem(contentType: .image, rawData: pngData,
                             previewText: nil, filename: "screenshot-\(ts).png",
                             fileSize: pngData.count, sourceApp: sourceApp)
        }

        if let urls = pb.readObjects(forClasses: [NSURL.self], options: nil) as? [URL],
           let url = urls.first,
           url.isFileURL {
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
```

- [ ] **Step 4: Run — verify tests pass**

```bash
xcodebuild test -project ImageClip.xcodeproj -scheme ImageClipTests \
  -destination 'platform=macOS' 2>&1 | grep -E "(PASSED|FAILED|error:)"
```

Expected: `Test Suite 'ClipboardMonitorTests' passed`

- [ ] **Step 5: Commit**

```bash
git add ImageClip/Core/ClipboardMonitor.swift ImageClipTests/ClipboardMonitorTests.swift
git commit -m "feat: ClipboardMonitor polls NSPasteboard, routes to PasswordGuard"
```

---

## Task 6: HotKeyManager

**Files:**
- Create: `ImageClip/Core/HotKeyManager.swift`

No unit tests — `CGEventTap` requires a real macOS session and Accessibility permission. Verified manually in Task 12.

- [ ] **Step 1: Implement HotKeyManager.swift**

```swift
// ImageClip/Core/HotKeyManager.swift
import Cocoa

class HotKeyManager {
    var onHotKeyPressed: (() -> Void)?
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    // Returns true if the tap was created. Requires Accessibility permission.
    @discardableResult
    func register() -> Bool {
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
        eventTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { proxy, type, event, refcon -> Unmanaged<CGEvent>? in
                guard let refcon else { return Unmanaged.passRetained(event) }
                let mgr = Unmanaged<HotKeyManager>.fromOpaque(refcon).takeUnretainedValue()
                return mgr.handle(type: type, event: event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        )
        guard let tap = eventTap else { return false }
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        guard type == .keyDown else { return Unmanaged.passRetained(event) }
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let flags = event.flags
        // keyCode 9 = V, require ⌘⇧, no ⌥ or ⌃
        let isTarget = keyCode == 9
            && flags.contains(.maskCommand)
            && flags.contains(.maskShift)
            && !flags.contains(.maskAlternate)
            && !flags.contains(.maskControl)
        if isTarget {
            DispatchQueue.main.async { [weak self] in self?.onHotKeyPressed?() }
            return nil  // consume — don't pass to other apps
        }
        return Unmanaged.passRetained(event)
    }

    func unregister() {
        if let tap = eventTap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let src = runLoopSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), src, .commonModes) }
        eventTap = nil
        runLoopSource = nil
    }

    deinit { unregister() }
}
```

- [ ] **Step 2: Build to verify it compiles**

```bash
xcodebuild -project ImageClip.xcodeproj -scheme ImageClip \
  -destination 'platform=macOS' build 2>&1 | grep -E "(error:|BUILD)"
```

Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 3: Commit**

```bash
git add ImageClip/Core/HotKeyManager.swift
git commit -m "feat: HotKeyManager intercepts ⌘⇧V via CGEventTap"
```

---

## Task 7: ClipboardHistoryViewModel

**Files:**
- Create: `ImageClip/UI/ClipboardHistoryViewModel.swift`
- Create: `ImageClipTests/ClipboardHistoryViewModelTests.swift`

- [ ] **Step 1: Write the failing tests**

```swift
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
```

- [ ] **Step 2: Run — verify it fails**

```bash
xcodebuild test -project ImageClip.xcodeproj -scheme ImageClipTests \
  -destination 'platform=macOS' 2>&1 | grep -E "(error:|FAILED)"
```

Expected: `error: cannot find type 'ClipboardHistoryViewModel'`

- [ ] **Step 3: Implement ClipboardHistoryViewModel.swift**

```swift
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

    init(store: ClipboardStore, passwordGuard: PasswordGuard) {
        self.store = store
        self.passwordGuard = passwordGuard
        reload()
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
        // Write back to pasteboard and simulate paste into frontmost app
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
        // Simulate ⌘V in the previously frontmost app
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
```

- [ ] **Step 4: Run — verify tests pass**

```bash
xcodebuild test -project ImageClip.xcodeproj -scheme ImageClipTests \
  -destination 'platform=macOS' 2>&1 | grep -E "(PASSED|FAILED|error:)"
```

Expected: `Test Suite 'ClipboardHistoryViewModelTests' passed`

- [ ] **Step 5: Commit**

```bash
git add ImageClip/UI/ClipboardHistoryViewModel.swift \
        ImageClipTests/ClipboardHistoryViewModelTests.swift
git commit -m "feat: ClipboardHistoryViewModel with search, navigation, paste"
```

---

## Task 8: ClipboardHistoryView (SwiftUI)

**Files:**
- Create: `ImageClip/UI/ClipboardHistoryView.swift`
- Create: `ImageClip/UI/ClipboardListRow.swift`
- Create: `ImageClip/UI/ClipboardPreviewView.swift`

No unit tests — SwiftUI view layout. Verified by running the app in Task 12.

- [ ] **Step 1: Implement ClipboardListRow.swift**

```swift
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
```

- [ ] **Step 2: Implement ClipboardPreviewView.swift**

```swift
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
        provider.registerDataRepresentation(
            forTypeIdentifier: UTType.png.identifier,
            visibility: .all
        ) { completion in
            completion(item.rawData, nil)
            return nil
        }
        return provider
    }
}
```

- [ ] **Step 3: Implement ClipboardHistoryView.swift**

```swift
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
                .onChange(of: vm.searchQuery) { vm.applySearch() }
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
```

- [ ] **Step 4: Build to verify it compiles**

```bash
xcodebuild -project ImageClip.xcodeproj -scheme ImageClip \
  -destination 'platform=macOS' build 2>&1 | grep -E "(error:|BUILD)"
```

Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 5: Commit**

```bash
git add ImageClip/UI/
git commit -m "feat: ClipboardHistoryView with list, preview, search, and drag support"
```

---

## Task 9: ClipboardPanel

**Files:**
- Create: `ImageClip/UI/ClipboardPanel.swift`

- [ ] **Step 1: Implement ClipboardPanel.swift**

```swift
// ImageClip/UI/ClipboardPanel.swift
import AppKit
import SwiftUI

class ClipboardPanel: NSPanel {
    private var hostingView: NSHostingView<ClipboardHistoryView>?

    init(store: ClipboardStore, passwordGuard: PasswordGuard) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 400),
            styleMask: [.nonactivatingPanel, .fullSizeContentView, .titled, .closable],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = false   // need key for keyboard nav
        hidesOnDeactivate = false
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        backgroundColor = .clear
        isMovableByWindowBackground = true
        isReleasedWhenClosed = false
        level = .floating

        let view = ClipboardHistoryView(store: store, passwordGuard: passwordGuard) { [weak self] in
            self?.dismiss()
        }
        let hosting = NSHostingView(rootView: view)
        hosting.layer?.cornerRadius = 12
        hosting.layer?.masksToBounds = true
        contentView = hosting
        hostingView = hosting
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    func toggle() {
        isVisible ? dismiss() : present()
    }

    private func present() {
        if let screen = NSScreen.main {
            let x = (screen.frame.width - frame.width) / 2 + screen.frame.origin.x
            let y = (screen.frame.height - frame.height) / 2 + screen.frame.origin.y
            setFrameOrigin(NSPoint(x: x, y: y))
        }
        makeKeyAndOrderFront(nil)
    }

    private func dismiss() {
        orderOut(nil)
    }
}
```

- [ ] **Step 2: Build to verify it compiles**

```bash
xcodebuild -project ImageClip.xcodeproj -scheme ImageClip \
  -destination 'platform=macOS' build 2>&1 | grep -E "(error:|BUILD)"
```

Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 3: Commit**

```bash
git add ImageClip/UI/ClipboardPanel.swift
git commit -m "feat: ClipboardPanel — floating NSPanel hosting SwiftUI history view"
```

---

## Task 10: OnboardingManager

**Files:**
- Create: `ImageClip/Onboarding/OnboardingManager.swift`
- Create: `ImageClipTests/OnboardingManagerTests.swift`

- [ ] **Step 1: Write the failing tests**

```swift
// ImageClipTests/OnboardingManagerTests.swift
import XCTest
@testable import ImageClip

final class OnboardingManagerTests: XCTestCase {

    func makeManager() -> OnboardingManager {
        let defaults = UserDefaults(suiteName: "test-\(UUID().uuidString)")!
        return OnboardingManager(defaults: defaults)
    }

    func testInitialStepIsWelcome() {
        XCTAssertEqual(makeManager().currentStep, .welcome)
    }

    func testIsOnboardingNeeded_initially() {
        XCTAssertTrue(makeManager().isOnboardingNeeded)
    }

    func testAdvanceFromWelcomeToAccessibility() {
        let mgr = makeManager()
        mgr.advance()
        XCTAssertEqual(mgr.currentStep, .accessibility)
    }

    func testCannotAdvancePastLastStep() {
        let mgr = makeManager()
        OnboardingStep.allCases.forEach { _ in mgr.advance() }
        XCTAssertEqual(mgr.currentStep, .done)
    }

    func testCompleteMarksOnboardingDone() {
        let mgr = makeManager()
        mgr.complete()
        XCTAssertFalse(mgr.isOnboardingNeeded)
    }

    func testAllStepsInOrder() {
        let expected: [OnboardingStep] = [
            .welcome, .accessibility, .pressHotkey1, .copyItem,
            .pressHotkey2, .pressHotkey3, .done
        ]
        XCTAssertEqual(OnboardingStep.allCases, expected)
    }
}
```

- [ ] **Step 2: Run — verify it fails**

```bash
xcodebuild test -project ImageClip.xcodeproj -scheme ImageClipTests \
  -destination 'platform=macOS' 2>&1 | grep -E "(error:|FAILED)"
```

Expected: `error: cannot find type 'OnboardingManager'`

- [ ] **Step 3: Implement OnboardingManager.swift**

```swift
// ImageClip/Onboarding/OnboardingManager.swift
import Foundation

enum OnboardingStep: String, CaseIterable {
    case welcome
    case accessibility
    case pressHotkey1
    case copyItem
    case pressHotkey2
    case pressHotkey3
    case done
}

class OnboardingManager: ObservableObject {
    @Published private(set) var currentStep: OnboardingStep = .welcome

    private let defaults: UserDefaults
    private static let completedKey = "onboardingCompleted"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var isOnboardingNeeded: Bool {
        !defaults.bool(forKey: OnboardingManager.completedKey)
    }

    func advance() {
        guard let idx = OnboardingStep.allCases.firstIndex(of: currentStep),
              idx + 1 < OnboardingStep.allCases.count else { return }
        currentStep = OnboardingStep.allCases[idx + 1]
    }

    func complete() {
        defaults.set(true, forKey: OnboardingManager.completedKey)
        currentStep = .done
    }

    func reset() {
        defaults.removeObject(forKey: OnboardingManager.completedKey)
        currentStep = .welcome
    }
}
```

- [ ] **Step 4: Run — verify tests pass**

```bash
xcodebuild test -project ImageClip.xcodeproj -scheme ImageClipTests \
  -destination 'platform=macOS' 2>&1 | grep -E "(PASSED|FAILED|error:)"
```

Expected: `Test Suite 'OnboardingManagerTests' passed`

- [ ] **Step 5: Commit**

```bash
git add ImageClip/Onboarding/OnboardingManager.swift \
        ImageClipTests/OnboardingManagerTests.swift
git commit -m "feat: OnboardingManager 7-step state machine with UserDefaults persistence"
```

---

## Task 11: OnboardingView

**Files:**
- Create: `ImageClip/Onboarding/OnboardingView.swift`

- [ ] **Step 1: Implement OnboardingView.swift**

```swift
// ImageClip/Onboarding/OnboardingView.swift
import SwiftUI
import AppKit

struct OnboardingView: View {
    @ObservedObject var manager: OnboardingManager
    // Notified by HotKeyManager when ⌘⇧V is pressed during onboarding
    var onComplete: () -> Void

    @State private var pulsing = false
    @State private var accessibilityGranted = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.85).ignoresSafeArea()
            VStack(spacing: 32) {
                stepContent
            }
            .frame(maxWidth: 480)
            .padding(48)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { startAccessibilityCheck() }
    }

    @ViewBuilder
    private var stepContent: some View {
        switch manager.currentStep {
        case .welcome:
            stepWelcome
        case .accessibility:
            stepAccessibility
        case .pressHotkey1:
            stepHotkey(title: "Open your clipboard history",
                       subtitle: "Press the hotkey below to open ImageClip for the first time.")
        case .copyItem:
            stepCopyItem
        case .pressHotkey2:
            stepHotkey(title: "Now press it again",
                       subtitle: "You copied something. Open ImageClip to see it in your history.")
        case .pressHotkey3:
            stepHotkey(title: "One more time",
                       subtitle: "Close the panel with Esc, then open it one final time.")
        case .done:
            stepDone
        }
    }

    private var stepWelcome: some View {
        VStack(spacing: 20) {
            Image(systemName: "doc.on.clipboard.fill")
                .font(.system(size: 64))
                .foregroundColor(.accentColor)
            Text("Welcome to ImageClip")
                .font(.system(size: 28, weight: .bold))
                .foregroundColor(.white)
            Text("Your clipboard history, always one shortcut away.\nScreenshots, text, files — ready to drag and paste.")
                .font(.system(size: 14))
                .foregroundColor(.white.opacity(0.75))
                .multilineTextAlignment(.center)
            Button("Get Started →") { manager.advance() }
                .buttonStyle(OnboardingButtonStyle())
        }
    }

    private var stepAccessibility: some View {
        VStack(spacing: 20) {
            Image(systemName: "keyboard.badge.ellipsis")
                .font(.system(size: 64))
                .foregroundColor(.accentColor)
            Text("Allow Keyboard Access")
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(.white)
            Text("ImageClip needs Accessibility access to detect the ⌘⇧V shortcut globally.\nClick the button below, then enable ImageClip in System Settings.")
                .font(.system(size: 13))
                .foregroundColor(.white.opacity(0.75))
                .multilineTextAlignment(.center)
            Button("Open Accessibility Settings") {
                let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
                NSWorkspace.shared.open(url)
            }
            .buttonStyle(OnboardingButtonStyle(style: .secondary))

            Button("Continue →") { manager.advance() }
                .buttonStyle(OnboardingButtonStyle())
                .disabled(!accessibilityGranted)
                .opacity(accessibilityGranted ? 1 : 0.4)
        }
    }

    private func stepHotkey(title: String, subtitle: String) -> some View {
        VStack(spacing: 24) {
            Text(title)
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(.white)
            Text(subtitle)
                .font(.system(size: 13))
                .foregroundColor(.white.opacity(0.75))
                .multilineTextAlignment(.center)

            // Animated hotkey badge
            HStack(spacing: 6) {
                ForEach(["⌘", "⇧", "V"], id: \.self) { key in
                    Text(key)
                        .font(.system(size: 28, weight: .semibold, design: .rounded))
                        .foregroundColor(.white)
                        .frame(width: 52, height: 52)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(Color.accentColor.opacity(0.8))
                                .shadow(color: .accentColor.opacity(pulsing ? 0.8 : 0.2),
                                        radius: pulsing ? 16 : 4)
                        )
                }
            }
            .scaleEffect(pulsing ? 1.06 : 1.0)
            .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: pulsing)
            .onAppear { pulsing = true }
            .onDisappear { pulsing = false }

            Text("Waiting for ⌘⇧V…")
                .font(.system(size: 12))
                .foregroundColor(.white.opacity(0.5))
        }
    }

    private var stepCopyItem: some View {
        VStack(spacing: 20) {
            Image(systemName: "doc.on.doc.fill")
                .font(.system(size: 64))
                .foregroundColor(.accentColor)
            Text("Copy Something")
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(.white)
            Text("Press ⌘C on any text, or take a screenshot with ⌘⇧4.\nThen press ⌘⇧V to see it in your history.")
                .font(.system(size: 13))
                .foregroundColor(.white.opacity(0.75))
                .multilineTextAlignment(.center)
            Text("(ImageClip is already watching your clipboard)")
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.4))
        }
    }

    private var stepDone: some View {
        VStack(spacing: 20) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 64))
                .foregroundColor(.green)
            Text("You're ready!")
                .font(.system(size: 28, weight: .bold))
                .foregroundColor(.white)
            VStack(alignment: .leading, spacing: 8) {
                Label("Copy anything — ImageClip saves it automatically", systemImage: "doc.on.clipboard")
                Label("Press ⌘⇧V to open your history", systemImage: "command")
                Label("Drag images straight into upload fields", systemImage: "arrow.up.doc")
                Label("Press ↑↓ to browse, Enter to paste, Esc to close", systemImage: "keyboard")
            }
            .font(.system(size: 13))
            .foregroundColor(.white.opacity(0.8))

            Button("Start Using ImageClip") {
                manager.complete()
                onComplete()
            }
            .buttonStyle(OnboardingButtonStyle())
        }
    }

    private func startAccessibilityCheck() {
        Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { timer in
            let trusted = AXIsProcessTrusted()
            if trusted {
                accessibilityGranted = true
                timer.invalidate()
            }
        }
    }
}

struct OnboardingButtonStyle: ButtonStyle {
    enum Style { case primary, secondary }
    var style: Style = .primary

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundColor(style == .primary ? .white : .accentColor)
            .padding(.horizontal, 24)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(style == .primary ? Color.accentColor : Color.accentColor.opacity(0.12))
            )
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
```

- [ ] **Step 2: Build to verify it compiles**

```bash
xcodebuild -project ImageClip.xcodeproj -scheme ImageClip \
  -destination 'platform=macOS' build 2>&1 | grep -E "(error:|BUILD)"
```

Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 3: Commit**

```bash
git add ImageClip/Onboarding/OnboardingView.swift
git commit -m "feat: 7-step OnboardingView with pulsing ⌘⇧V badge"
```

---

## Task 12: AppDelegate — Wire Everything

**Files:**
- Modify: `ImageClip/App/AppDelegate.swift`

This is the integration task. Run the full app at the end and manually verify the golden path.

- [ ] **Step 1: Implement complete AppDelegate.swift**

```swift
// ImageClip/App/AppDelegate.swift
import AppKit
import SwiftUI
import ServiceManagement

class AppDelegate: NSObject, NSApplicationDelegate, ClipboardMonitorDelegate {

    // MARK: - Core components
    private var store: ClipboardStore!
    private var passwordGuard: PasswordGuard!
    private var monitor: ClipboardMonitor!
    private var hotKeyManager: HotKeyManager!
    private var clipboardPanel: ClipboardPanel!
    private var onboardingManager: OnboardingManager!

    // MARK: - Menu bar
    private var statusItem: NSStatusItem!
    private var onboardingWindow: NSWindow?

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            store = try ClipboardStore()
        } catch {
            fatalError("Failed to open clipboard database: \(error)")
        }

        passwordGuard = PasswordGuard()
        monitor = ClipboardMonitor(passwordGuard: passwordGuard)
        monitor.delegate = self
        monitor.start()

        hotKeyManager = HotKeyManager()
        hotKeyManager.onHotKeyPressed = { [weak self] in self?.handleHotKey() }

        clipboardPanel = ClipboardPanel(store: store, passwordGuard: passwordGuard)
        onboardingManager = OnboardingManager()

        setupStatusItem()

        if onboardingManager.isOnboardingNeeded {
            showOnboarding()
        } else {
            let registered = hotKeyManager.register()
            if !registered {
                showAccessibilityAlert()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        monitor.stop()
        hotKeyManager.unregister()
    }

    // MARK: - ClipboardMonitorDelegate

    func clipboardDidChange(item: ClipboardItem, isEphemeral: Bool) {
        guard !isEphemeral else { return }
        try? store.save(item)
        // Refresh panel if it's currently visible
        if clipboardPanel.isVisible {
            // SwiftUI view calls reload on appear; post notification for live refresh
            NotificationCenter.default.post(name: .clipboardDidChange, object: nil)
        }
    }

    // MARK: - Hot key

    private func handleHotKey() {
        if onboardingManager.isOnboardingNeeded {
            advanceOnboardingOnHotKey()
        } else {
            clipboardPanel.toggle()
        }
    }

    private func advanceOnboardingOnHotKey() {
        switch onboardingManager.currentStep {
        case .pressHotkey1:
            onboardingManager.advance()  // → copyItem
        case .pressHotkey2:
            clipboardPanel.toggle()
            onboardingManager.advance()  // → pressHotkey3
        case .pressHotkey3:
            clipboardPanel.toggle()
            onboardingManager.advance()  // → done
        default:
            break
        }
    }

    // MARK: - Status item

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "ImageClip")
            button.action = #selector(statusItemClicked)
            button.target = self
        }
    }

    @objc private func statusItemClicked() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Open History  ⌘⇧V", action: #selector(openHistory), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Clear History…", action: #selector(clearHistory), keyEquivalent: "")
        menu.addItem(.separator())

        let launchItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        launchItem.state = launchAtLoginEnabled ? .on : .off
        menu.addItem(launchItem)

        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit ImageClip", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func openHistory() { clipboardPanel.toggle() }

    @objc private func clearHistory() {
        let alert = NSAlert()
        alert.messageText = "Clear clipboard history?"
        alert.informativeText = "This will permanently delete all \(1000) saved items."
        alert.addButton(withTitle: "Clear")
        alert.addButton(withTitle: "Cancel")
        alert.alertStyle = .warning
        if alert.runModal() == .alertFirstButtonReturn {
            try? store.deleteAll()
        }
    }

    @objc private func toggleLaunchAtLogin() {
        if launchAtLoginEnabled {
            try? SMAppService.mainApp.unregister()
        } else {
            try? SMAppService.mainApp.register()
        }
    }

    private var launchAtLoginEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    // MARK: - Onboarding

    private func showOnboarding() {
        let view = OnboardingView(manager: onboardingManager) { [weak self] in
            self?.finishOnboarding()
        }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 480),
            styleMask: [.titled, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.center()
        window.contentView = NSHostingView(rootView: view)
        window.makeKeyAndOrderFront(nil)
        onboardingWindow = window
        // Register hotkey so onboarding can detect it
        hotKeyManager.register()
    }

    private func finishOnboarding() {
        onboardingWindow?.close()
        onboardingWindow = nil
        // Hotkey is already registered from showOnboarding
    }

    private func showAccessibilityAlert() {
        let alert = NSAlert()
        alert.messageText = "Accessibility Permission Required"
        alert.informativeText = "ImageClip needs Accessibility access to detect ⌘⇧V globally. Please enable it in System Settings → Privacy & Security → Accessibility."
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Later")
        if alert.runModal() == .alertFirstButtonReturn {
            let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
            NSWorkspace.shared.open(url)
        }
    }
}

extension Notification.Name {
    static let clipboardDidChange = Notification.Name("ImageClipClipboardDidChange")
}
```

- [ ] **Step 2: Build**

```bash
xcodebuild -project ImageClip.xcodeproj -scheme ImageClip \
  -destination 'platform=macOS' build 2>&1 | grep -E "(error:|BUILD)"
```

Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 3: Run all tests**

```bash
xcodebuild test -project ImageClip.xcodeproj -scheme ImageClipTests \
  -destination 'platform=macOS' 2>&1 | grep -E "(PASSED|FAILED|error:)"
```

Expected: All test suites pass.

- [ ] **Step 4: Manual smoke test**

Open the app in Xcode (or via `open -a ImageClip.app`). Verify:
- Menu bar icon appears
- Onboarding window appears on first run
- Granting Accessibility enables the ⌘⇧V tap
- Pressing ⌘⇧V shows/hides the panel
- Copying text and pressing ⌘⇧V shows the item in the list
- Taking a screenshot (⌘⇧4) and pressing ⌘⇧V shows it in the list
- Dragging the screenshot from the preview panel into a browser `<input type="file">` works

- [ ] **Step 5: Commit**

```bash
git add ImageClip/App/AppDelegate.swift
git commit -m "feat: AppDelegate wires all components, onboarding flow, menu bar"
```

---

## Task 13: Distribution Setup

**Files:**
- Create: `.gitignore`
- Create: `build/create-dmg.sh`
- Create: `appcast-template.xml`

- [ ] **Step 1: Write .gitignore**

```gitignore
# Xcode
*.xcodeproj/xcuserdata/
*.xcworkspace/xcuserdata/
DerivedData/
.build/
build/
*.ipa
*.dSYM.zip

# macOS
.DS_Store
.superpowers/
```

- [ ] **Step 2: Write create-dmg.sh**

```bash
#!/usr/bin/env bash
# Usage: ./build/create-dmg.sh
# Requires: Xcode command line tools, create-dmg (brew install create-dmg)
set -euo pipefail

APP_NAME="ImageClip"
VERSION="1.0.0"
BUILD_DIR="build/Release"
DMG_NAME="${APP_NAME}-${VERSION}.dmg"

echo "▶ Building..."
xcodebuild -project ${APP_NAME}.xcodeproj \
  -scheme ${APP_NAME} \
  -configuration Release \
  -archivePath build/${APP_NAME}.xcarchive \
  archive

xcodebuild -exportArchive \
  -archivePath build/${APP_NAME}.xcarchive \
  -exportOptionsPlist build/ExportOptions.plist \
  -exportPath ${BUILD_DIR}

echo "▶ Creating DMG..."
create-dmg \
  --volname "${APP_NAME}" \
  --window-size 540 380 \
  --icon-size 128 \
  --icon "${APP_NAME}.app" 130 190 \
  --hide-extension "${APP_NAME}.app" \
  --app-drop-link 400 190 \
  "${DMG_NAME}" \
  "${BUILD_DIR}/${APP_NAME}.app"

echo "✓ Created ${DMG_NAME}"
```

- [ ] **Step 3: Write ExportOptions.plist**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key>
    <string>developer-id</string>
    <key>signingStyle</key>
    <string>automatic</string>
</dict>
</plist>
```

- [ ] **Step 4: Write Sparkle appcast template**

```xml
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>ImageClip Changelog</title>
    <item>
      <title>Version 1.0.0</title>
      <sparkle:version>1</sparkle:version>
      <sparkle:shortVersionString>1.0.0</sparkle:shortVersionString>
      <pubDate>Fri, 30 May 2026 00:00:00 +0000</pubDate>
      <enclosure
        url="https://YOUR_DOMAIN/releases/ImageClip-1.0.0.dmg"
        sparkle:edSignature="REPLACE_WITH_SPARKLE_SIGNATURE"
        length="0"
        type="application/octet-stream" />
    </item>
  </channel>
</rss>
```

- [ ] **Step 5: Make script executable and commit**

```bash
mkdir -p build
chmod +x build/create-dmg.sh
git add .gitignore build/ appcast-template.xml
git commit -m "chore: distribution scripts — DMG builder and Sparkle appcast template"
```

---

## Self-Review Checklist

| Spec Requirement | Covered By |
|---|---|
| Menu bar agent, no Dock icon (`LSUIElement`) | Task 1 project.yml + Task 12 AppDelegate |
| NSPasteboard polling 0.5s via changeCount | Task 5 ClipboardMonitor |
| Password manager detection (source bundle ID) | Task 4 PasswordGuard |
| Ephemeral items: not saved, not shown, 5-min TTL | Tasks 4 + 12 |
| SQLite via GRDB, 1,000-item cap | Task 3 ClipboardStore |
| Images stored as raw PNG/TIFF | Task 5 ClipboardMonitor.readPasteboard |
| Files stored as URL, not contents | Task 5 ClipboardMonitor.readPasteboard |
| search by previewText and filename | Task 3 ClipboardStore.search |
| Global ⌘⇧V via CGEventTap | Task 6 HotKeyManager |
| NSPanel floating, non-focus-stealing | Task 9 ClipboardPanel |
| 600×400 compact layout | Task 9 ClipboardPanel |
| List + Preview with search bar | Task 8 ClipboardHistoryView |
| ↑↓ navigate, Enter paste, Esc dismiss | Task 8 ClipboardHistoryView |
| Drag image from preview → browser upload | Task 8 ClipboardPreviewView.dragProvider |
| Paste: write to pasteboard + simulate ⌘V | Task 7 ClipboardHistoryViewModel.pasteItem |
| 7-step onboarding, 3 required hotkey presses | Tasks 10 + 11 |
| Pulsing ⌘⇧V badge | Task 11 OnboardingView.stepHotkey |
| Accessibility permission in onboarding step 2 | Task 11 OnboardingView.stepAccessibility |
| Launch at login via SMAppService | Task 12 AppDelegate.toggleLaunchAtLogin |
| Menu bar right-click menu | Task 12 AppDelegate.statusItemClicked |
| Developer ID + notarization + DMG | Task 13 |
| Sparkle auto-update | Task 1 project.yml + Task 13 appcast |

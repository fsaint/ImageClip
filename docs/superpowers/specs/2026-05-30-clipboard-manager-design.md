# ImageClip — Clipboard Manager for macOS
**Design Spec · 2026-05-30**

---

## Overview

ImageClip is a macOS clipboard manager distributed as a direct `.dmg` (no App Store). It lives in the menu bar, captures every copy event, and surfaces history through a `⌘⇧V` floating panel. Its primary use case is capturing screenshots and dragging them into browser image upload fields.

---

## 1. Architecture

**App type:** Non-sandboxed macOS agent (`LSUIElement = YES`, no Dock icon)

### Core Components

| Component | Role |
|---|---|
| `AppDelegate` | Bootstraps the app; owns the `NSStatusItem` menu bar icon and right-click menu |
| `ClipboardMonitor` | Polls `NSPasteboard.general` every 0.5s via `changeCount`; detects new copy events |
| `PasswordGuard` | Checks the copying app's bundle ID against a known password manager list; routes to ephemeral memory or SQLite |
| `ClipboardStore` | GRDB-backed SQLite store; enforces 1,000-item cap; exposes search |
| `HotKeyManager` | Registers `⌘⇧V` globally via `CGEventTap`; shows/hides the floating panel |
| `ClipboardPanel` | `NSPanel` subclass hosting SwiftUI views; floats above all windows without stealing focus |

### Data Flow — On Copy

```
User presses ⌘C
  → ClipboardMonitor detects changeCount bump
    → PasswordGuard checks source app bundle ID
      → Password manager? → in-memory ephemeral list (5-min TTL, never persisted, never shown)
      → Normal app?       → ClipboardStore.save() → SQLite (trim to 1,000 items)
```

### Data Flow — On ⌘⇧V

```
HotKeyManager intercepts keypress
  → ClipboardPanel.toggle()
    → SwiftUI ClipboardHistoryView renders from ClipboardStore
      → User clicks item  → paste to frontmost app
      → User drags image  → drops into browser upload field
```

---

## 2. Data Model

### SQLite Table: `clipboard_items` (via GRDB)

```swift
struct ClipboardItem: Codable, FetchableRecord, PersistableRecord {
    let id: UUID
    let timestamp: Date
    let contentType: ContentType   // .text | .image | .file | .url
    let rawData: Data              // raw pasteboard bytes
    let previewText: String?       // first 200 chars for text items (search index)
    let filename: String?          // for file/image items
    let fileSize: Int?             // bytes
    let sourceApp: String?         // bundle ID of copying app
}

enum ContentType: String, Codable {
    case text, image, file, url
}
```

### Ephemeral Items (Password Manager)

- Same shape as `ClipboardItem` but held only in a `[ClipboardItem]` in-memory array
- Never written to SQLite
- Never shown in the floating panel or search results
- Available for paste for 5 minutes; a 60s `Timer` purges expired items
- After expiry, the system pasteboard is cleared if the ephemeral item is still the current contents

### Storage Rules

- On every `save()`, items beyond 1,000 (oldest by timestamp) are deleted
- Images stored as raw PNG/TIFF bytes — no re-encoding
- Files store the file URL as `rawData`, not the file contents
- `previewText` and `filename` are the full-text search targets

---

## 3. Floating Panel

### Window

- `NSPanel` subclass with `styleMask: [.nonactivatingPanel, .titled, .closable, .fullSizeContentView]`
- `isFloatingPanel = true` — stays above other windows
- `becomesKeyOnlyIfNeeded = true` — does not steal focus from the browser or active app
- Size: **600 × 400 pt** (Compact variant)
- Appears centered on the active screen

### Layout: List + Preview (Compact)

```
┌─────────────────────────────────────────────┐
│  [ ⌕  Search clipboard...                 ] │  ← search bar
├───────────────────┬─────────────────────────┤
│ 🖼 screenshot.png │                         │
│    2s ago         │   [large preview]       │
│ Aa Hello world... │                         │
│    1m ago         │   screenshot.png        │
│ 🖼 diagram.png    │   1920×1080 · 1.2 MB    │
│    5m ago         │                         │
│ 📄 report.pdf     │  [⏎ Paste] [Drag to use]│
│    12m ago        │                         │
└───────────────────┴─────────────────────────┘
```

### Interactions

| Action | Result |
|---|---|
| `↑` / `↓` | Navigate list |
| `Enter` | Paste selected item to frontmost app, dismiss panel |
| `Esc` | Dismiss panel |
| Click item | Select + show preview |
| Double-click item | Paste + dismiss |
| Drag from preview | Native drag — works with browser file upload fields |
| Type in search bar | Live-filters list by `previewText` and `filename` |

### Drag & Drop

Images are exposed as `NSPasteboardItem` with `NSPasteboard.PasteboardType.png` (and `.tiff` as fallback). This is what browser `<input type="file">` fields and drag-target zones accept. Files are dragged as file URLs. Text is dragged as plain string.

---

## 4. Onboarding

Shown on first launch (detected via `UserDefaults`). A full-screen SwiftUI overlay that blocks the main app until complete. The user must press `⌘⇧V` three times before finishing — not just read about it.

### Steps

1. **Welcome** — App name, one-sentence description, "Get started" CTA
2. **Accessibility Permission** — Explains why (global hotkey); shows the system prompt; Next is disabled until permission is granted
3. **Press ⌘⇧V (attempt 1)** — Large animated `⌘⇧V` badge pulses until the keypress is detected; success animation auto-advances
4. **Copy something** — "Press ⌘C on any text, or take a screenshot with ⌘⇧4, then press ⌘⇧V"
5. **Press ⌘⇧V (attempt 2)** — Opens the actual panel showing the just-copied item; user sees it working live
6. **Dismiss and try again** — "Press Esc to close, then open it one more time"; detects third `⌘⇧V`, plays celebration
7. **You're ready** — Recap: copy → `⌘⇧V` → drag or paste; "Start using ImageClip" button marks onboarding complete

---

## 5. Permissions & Distribution

### Permissions

| Permission | Why | When |
|---|---|---|
| Accessibility | `CGEventTap` for global `⌘⇧V` | Onboarding step 2 — blocked until granted |

No sandboxing, no network, no camera/microphone. Pasteboard access is unrestricted in non-sandboxed apps.

### Password Manager Bundle IDs (hardcoded, expandable)

```
com.agilebits.onepassword-osx
com.bitwarden.desktop
com.apple.keychainaccess
com.dashlane.dashlane
com.lastpass.lastpass-mac
com.1password.1password
```

### Distribution

- Signed with **Developer ID Application** certificate (Gatekeeper-safe)
- Notarized via `xcrun notarytool submit`
- Released as `.dmg` with drag-to-Applications install
- Auto-update via **Sparkle** framework (`appcast.xml` hosted by developer)
- **Launch at login:** `SMAppService.mainApp.register()` — toggled from menu bar right-click menu

---

## 6. Out of Scope

- App Store distribution (sandboxing breaks `CGEventTap` and pasteboard monitoring)
- Content-based password heuristics (source app detection only)
- Cloud sync
- iOS / iPadOS companion
- Exclusion lists (any app except known password managers is captured)

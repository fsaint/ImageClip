// ImageClip/main.swift
import AppKit

let app = NSApplication.shared
// main.swift always executes on the main thread — safe to assume main actor isolation
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.run()

// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit

extension IDE {
  func configureAutoSave() {
    autoSaveTimer?.invalidate()
    autoSaveTimer = nil
    guard EditorPreferences.bool("autoSaveEnabled", default: false, in: defaults) else { return }
    let minutes = min(
      max(EditorPreferences.integer("autoSaveInterval", default: 1, in: defaults), 1), 60)
    autoSaveTimer = Timer.scheduledTimer(
      withTimeInterval: TimeInterval(minutes * 60), repeats: true
    ) {
      [weak self] _ in
      guard let self else { return }
      do {
        try self.autoSave()
      } catch {
        self.append("Autosave failed: \(error.localizedDescription)\n", "Compiler")
      }
    }
  }

  func autoSave(at date: Date = Date()) throws {
    let filter = EditorPreferences.integer("autoSaveFilter", default: 0, in: defaults)
    let candidates: [Tab]
    switch filter {
    case 1:
      candidates = tabs
    case 2:
      let files = Set(try project?.units.map { $0.file.standardizedFileURL } ?? [])
      candidates = tabs.filter { tab in
        tab.url.map { files.contains($0.standardizedFileURL) } ?? false
      }
    default:
      candidates = selected.map { [$0] } ?? []
    }

    let mode = EditorPreferences.integer("autoSaveMode", default: 0, in: defaults)
    for tab in candidates {
      guard let file = tab.url else { continue }
      if mode == 0 {
        if tab.dirty { _ = try save(tab) }
        continue
      }
      guard let destination = EditorPreferences.autoSaveURL(for: file, mode: mode, at: date) else {
        continue
      }
      tab.doc.value = tab.text.string
      try tab.doc.data().write(to: destination, options: .atomic)
      status.stringValue = "Autosaved copy: \(destination.lastPathComponent)"
    }
  }
}

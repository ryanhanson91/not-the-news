import Foundation
import Observation

/// The app's own memory: every item it has ever seen stays here, searchable, even after it leaves the
/// live feed. Nothing is removed. The website keeps the full shared archive too (api/archive/items.json).
@MainActor @Observable
final class ArchiveStore {
    struct Entry: Codable, Identifiable {
        var item: Item
        var firstSeen: Date
        var lastSeen: Date
        var id: String { item.id }
    }

    private(set) var entries: [String: Entry] = [:]
    private let url: URL

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        url = dir.appendingPathComponent("archive.json")
        if let d = try? Data(contentsOf: url), let e = try? JSONDecoder().decode([String: Entry].self, from: d) { entries = e }
    }

    func record(_ items: [Item], at date: Date) {
        var changed = false
        for it in items {
            if var e = entries[it.id] {
                e.item = it; e.lastSeen = date; entries[it.id] = e
            } else {
                entries[it.id] = Entry(item: it, firstSeen: date, lastSeen: date)
            }
            changed = true
        }
        if changed { save() }
    }

    func item(_ id: String) -> Item? { entries[id]?.item }

    func search(_ q: String, liveIDs: Set<String>) -> [Entry] {
        let t = q.trimmingCharacters(in: .whitespaces).lowercased()
        let all = entries.values.sorted { $0.item.d > $1.item.d }
        guard !t.isEmpty else { return all.filter { !liveIDs.contains($0.id) } }
        return all.filter { ($0.item.h + " " + $0.item.t + " " + $0.item.a + " " + ($0.item.s ?? "")).lowercased().contains(t) }
    }

    var count: Int { entries.count }

    private func save() {
        do {
            let d = try JSONEncoder().encode(entries)
            try d.write(to: url, options: .atomic)
        } catch { /* best effort; the live feed still works */ }
    }
}

import Foundation
import Observation

/// Everything the reader chooses. Kept only on this device (UserDefaults).
@MainActor @Observable
final class UserStore {
    var name: String { didSet { save("name", name) } }
    var state: String { didSet { save("state", state) } }
    var county: String { didSet { save("county", county) } }
    var city: String { didSet { save("city", city) } }
    var tags: [String] { didSet { save("tags", tags) } }
    var levels: [String] { didSet { save("levels", levels) } }
    var goodOnly: Bool { didSet { save("goodOnly", goodOnly) } }
    var startOnBrief: Bool { didSet { save("startOnBrief", startOnBrief) } }
    var welcomed: Bool { didSet { save("welcomed", welcomed) } }
    var saved: [String] { didSet { save("saved", saved) } }
    var seen: [String] { didSet { save("seen", Array(seen.suffix(3000))) } }
    var briefOn: Bool { didSet { save("briefOn", briefOn) } }
    var briefHour: Int { didSet { save("briefHour", briefHour) } }
    var briefMinute: Int { didSet { save("briefMinute", briefMinute) } }
    var taxLines: [String: [Double]] { didSet { save("taxLines", taxLines) } }
    private(set) var visitDays: [String]

    private static let d = UserDefaults.standard
    private func save(_ k: String, _ v: Any) { UserStore.d.set(v, forKey: "ntn." + k) }
    private static func get<T>(_ k: String, _ def: T) -> T { (d.object(forKey: "ntn." + k) as? T) ?? def }

    init() {
        name = Self.get("name", "")
        state = Self.get("state", "")
        county = Self.get("county", "")
        city = Self.get("city", "")
        tags = Self.get("tags", [String]())
        levels = Self.get("levels", [String]())
        goodOnly = Self.get("goodOnly", false)
        startOnBrief = Self.get("startOnBrief", false)
        welcomed = Self.get("welcomed", false)
        saved = Self.get("saved", [String]())
        seen = Self.get("seen", [String]())
        briefOn = Self.get("briefOn", false)
        briefHour = Self.get("briefHour", 6)
        briefMinute = Self.get("briefMinute", 0)
        taxLines = Self.get("taxLines", [String: [Double]]())
        visitDays = Self.get("visitDays", [String]())
    }

    func isSaved(_ id: String) -> Bool { saved.contains(id) }
    func toggleSave(_ id: String) { if let i = saved.firstIndex(of: id) { saved.remove(at: i) } else { saved.append(id) } }
    func toggleTag(_ t: String) { if let i = tags.firstIndex(of: t) { tags.remove(at: i) } else { tags.append(t) } }
    func toggleLevel(_ l: String) { if let i = levels.firstIndex(of: l) { levels.remove(at: i) } else { levels.append(l) } }
    func markSeen(_ ids: [String]) { let s = Set(seen); let add = ids.filter { !s.contains($0) }; if !add.isEmpty { seen.append(contentsOf: add) } }

    /// Days in a row the reader has opened the app (today included).
    func noteVisit(now: Date = Date()) -> Int {
        let key = Day.iso(now)
        if !visitDays.contains(key) { visitDays = Array((visitDays + [key]).suffix(90)); save("visitDays", visitDays) }
        var n = 0, d = Day.today(now)
        while visitDays.contains(Day.iso(d)) { n += 1; d = Day.cal.date(byAdding: .day, value: -1, to: d)! }
        return n
    }
    var streak: Int {
        var n = 0, d = Day.today()
        while visitDays.contains(Day.iso(d)) { n += 1; d = Day.cal.date(byAdding: .day, value: -1, to: d)! }
        return n
    }
}

/// The reader's place, resolved against the feed's home place.
struct Place {
    let state: String, st: String, county: String, city: String
    /// Is the snapshot in the feed for this level the reader's own place?
    let homeState: Bool, homeCounty: Bool, homeCity: Bool

    @MainActor init(user: UserStore, feed: Feed, stateName: (String) -> String) {
        let h = feed.home
        let st = user.state.isEmpty ? (h?.st ?? "") : user.state
        let sameState = user.state.isEmpty || user.state == h?.st
        state = user.state.isEmpty ? (h?.state ?? "") : stateName(user.state)
        self.st = st
        county = !user.county.isEmpty ? user.county : (sameState ? h?.county ?? "" : "")
        city = !user.city.isEmpty ? user.city : (sameState ? h?.city ?? "" : "")
        let norm = { (s: String) in s.lowercased().replacingOccurrences(of: " county", with: "").trimmingCharacters(in: .whitespaces) }
        homeState = sameState
        homeCounty = sameState && (user.county.isEmpty || norm(user.county) == norm(h?.county ?? ""))
        homeCity = sameState && (user.city.isEmpty || norm(user.city) == norm(h?.city ?? ""))
    }

    func isHome(_ l: Level) -> Bool {
        switch l { case .state: homeState; case .county: homeCounty; case .city: homeCity; default: true }
    }
    func name(_ l: Level) -> String {
        switch l { case .state: state; case .county: county.isEmpty ? "Your county" : county; case .city: city.isEmpty ? "Your city" : city; case .fed: "Washington"; case .world: "The world" }
    }
}

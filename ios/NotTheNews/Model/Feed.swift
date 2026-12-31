import Foundation

/// The whole day, as published at /api/feed.json. Field names match the JSON exactly, so the web
/// reader, the pipeline and this app all share one format. Everything that can be missing is optional,
/// so a newer feed with extra fields, or one missing a section, still loads.
struct Feed: Codable, Sendable {
    var tags: [String: String]
    var items: [Item]
    var debt: Debt?
    var last30: [Double]?
    var hist: [[Double]]?
    var int: Interest?
    var states: [JSONValue]?
    var home: Home?
    var stats: [String: [[String]]]?
    var asof: String
    var members: Members?
    var gov: Gov?
    var profiles: [String: Profile]?
    var upcoming: [Upcoming]?
    var now: [NowRef]?
    var pipe: [Pipe]?
    var debunk: [Debunk]?
    var xray: [String: XRay]?
    var meet: [Meeting]?
    var viral: [Viral]?

    var asofDate: Date? { ISO8601DateFormatter.lenient(asof) }

    /// `["MN", "Minnesota", 1234]` rows, largest first.
    var stateRows: [StateRow] {
        (states ?? []).compactMap { v in
            guard let c = v[0].string, let n = v[1].string else { return nil }
            return StateRow(code: c, name: n, amount: v[2].number ?? 0)
        }
    }
}

struct StateRow: Hashable, Identifiable { let code: String; let name: String; let amount: Double; var id: String { code } }

struct Item: Codable, Identifiable, Hashable, Sendable {
    let id: String
    var lvl: String?
    let k: String
    let h: String
    let t: String
    let a: String
    let d: String
    var v: Int?
    let i: Int
    var g: [String]
    var s: String?
    let u: String
    var st: String?
    var o: Origin?
    var pos: Bool?
    var pr: String?

    var level: Level { Level(rawValue: lvl ?? "fed") ?? .fed }
    var kind: Kind { Kind(rawValue: k) ?? .p }
    var url: URL? { URL(string: u).flatMap { $0.scheme == "https" ? $0 : nil } }
    var date: Date { Day.date(d) ?? .distantPast }
    var isGood: Bool { pos == true }

    static func == (a: Item, b: Item) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

enum Level: String, CaseIterable, Identifiable, Codable {
    case city, county, state, fed, world
    var id: String { rawValue }
    var name: String { ["city": "City", "county": "County", "state": "State", "fed": "Federal", "world": "World"][rawValue]! }
    var isLocal: Bool { self == .city || self == .county || self == .state }
}

enum Kind: String, CaseIterable {
    case c, e, l, f, n, p
    var name: String {
        switch self {
        case .c: "Open for public comment"
        case .e: "Final rule taking effect"
        case .l: "New public law"
        case .f: "Floor action"
        case .n: "Coming up"
        case .p: "Recently decided"
        }
    }
    var dateLabel: String {
        switch self { case .c: "Deadline"; case .e: "Effective"; case .l: "Signed"; case .f: "Latest action"; default: "Date" }
    }
}

struct Origin: Codable, Hashable, Sendable {
    var kind: String?
    var su: String?
    var src: String?
    var why: String?
    var admin: String?
    var q: String?
    var sp: String?
    var spp: String?
    var co: [String: Int]?
    var pass: [String: String]?
    var votes: [Vote]?
    var note: String?
}

struct Vote: Codable, Hashable, Sendable {
    var ch: String
    var d: String
    var q: String?
    var r: String?
    var t: [Int]?
    var by: [String: [Int]]?
    var u: String?
}

struct Debt: Codable, Sendable { var date: String; var tot: Double; var pub: Double; var intra: Double; var yrAgo: Double }
struct Interest: Codable, Sendable { var pub: Double; var all: Double; var fy: Int? }
struct NowRef: Codable, Hashable, Sendable { var ref: String }

struct Home: Codable, Sendable {
    var st: String
    var state: String
    var county: String
    var city: String
    var meet: String?
}

struct Members: Codable, Sendable {
    var h: [[JSONValue]]
    var s: [[JSONValue]]
    var src: String?
    var asof: String?
}

/// One member of Congress, from a compact Voteview row: id, "LAST, First", state, district, party, left/right, votes cast.
struct Member: Identifiable, Hashable, Sendable {
    let id: String
    let rawName: String
    let state: String
    let district: Int?
    let party: String
    let x: Double?
    let votes: Int
    let chamber: String

    init?(_ r: [JSONValue], chamber: String) {
        guard r.count >= 7, let id = r[0].string, let n = r[1].string, let st = r[2].string else { return nil }
        self.id = id; rawName = n; state = st; district = r[3].int; party = r[4].string ?? "I"; x = r[5].number; votes = r[6].int ?? 0; self.chamber = chamber
    }

    /// "ROGERS, Mike Dennis" becomes "Mike Rogers"; a nickname in parentheses wins.
    var name: String {
        let parts = rawName.components(separatedBy: ", ")
        guard parts.count >= 2 else { return rawName }
        let last = parts[0].lowercased().split(separator: " ").map { w -> String in
            var s = w.prefix(1).uppercased() + w.dropFirst()
            if s.hasPrefix("Mc"), s.count > 2 { s = "Mc" + s.dropFirst(2).prefix(1).uppercased() + s.dropFirst(3) }
            return s.split(separator: "-").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: "-")
        }.joined(separator: " ")
        let first = parts[1]
        if let open = first.firstIndex(of: "("), let close = first.firstIndex(of: ")"), open < close {
            return String(first[first.index(after: open)..<close]) + " " + last
        }
        return (first.split(separator: " ").first.map(String.init) ?? first) + " " + last
    }

    var seat: String {
        var s = "\(party)-\(state)"
        if chamber == "H", let d = district { s += d == 0 ? " at-large" : "-\(d)" }
        return s
    }
}

struct ChamberStats: Codable, Sendable { var median: Double; var pm: [String: Double]; var gap: Double?; var n: Int? }

struct Gov: Codable, Sendable {
    var H: ChamberStats?
    var S: ChamberStats?
    var pres: [JSONValue]?
    var src: String?
    var asof: String?
    var scotus: Scotus?
    var polar_note: String?
    var presName: String? { pres?.first?.string }
    var presX: Double? { pres.flatMap { $0.count > 1 ? $0[1].number : nil } }
}

struct Scotus: Codable, Sendable {
    var term: String?
    var median: String?
    var mscore: Double?
    var justices: [[JSONValue]]?
    var note: String?
    var u: String?
    var list: [(name: String, x: Double)] {
        var out: [(name: String, x: Double)] = []
        for r in justices ?? [] where r.count > 1 {
            if let n = r[0].string, let x = r[1].number { out.append((name: n, x: x)) }
        }
        return out
    }
}

struct Profile: Codable, Sendable {
    var n: String
    var st: String?
    var role: String?
    var note: String?
    var lugar: Lugar?
    var les: LES?
    var cards: [Scorecard]?
    var att: Attendance?
    var prom: [Promise]?
    var w: Wealth?

    struct Lugar: Codable, Sendable { var score: Double?; var rank: Int?; var of: Int?; var period: String?; var u: String? }
    struct LES: Codable, Sendable { var les: Double?; var bench: Double?; var label: String?; var period: String?; var u: String? }
    struct Scorecard: Codable, Sendable, Hashable { var org: String; var side: String; var score: Double?; var period: String?; var u: String? }
    struct Attendance: Codable, Sendable { var missed: Double?; var period: String?; var scope: String?; var loyal: Double?; var votes: Int?; var u: String? }
    struct Promise: Codable, Sendable, Hashable { var p: String; var pu: String?; var topic: String?; var st: String; var did: String?; var du: String? }
    struct Wealth: Codable, Sendable {
        var since: Int?
        var start: Point?
        var latest: Point?
        var trades: Trades?
        var fd: String?
        var note: String?
        struct Point: Codable, Sendable { var yr: Int; var lo: Double?; var hi: Double?; var est: Double?; var by: String?; var u: String? }
        struct Trades: Codable, Sendable { var n: Int?; var period: String?; var by: String?; var u: String? }
    }
}

struct Upcoming: Codable, Identifiable, Sendable {
    var n: String
    var ch: String
    var st: String
    var dist: Int?
    var p: String
    var repl: String?
    var bg: String?
    var sw: String?
    var status: String?
    var u: String?
    var id: String { "\(n)-\(st)-\(ch)" }
}

struct Pipe: Codable, Identifiable, Sendable {
    var id: String
    var lvl: String?
    var d: String
    var h: String
    var when: String?
    var s: String
    var would: String?
    var odds: [Odds]?
    var pro: [String]?
    var con: [String]?
    var u: String?
    var srcs: [[String]]?
    struct Odds: Codable, Hashable, Sendable { var q: String; var r: Int; var why: String? }
}

struct Debunk: Codable, Identifiable, Sendable {
    var id: String
    var d: String
    var r: String
    var claim: String
    var who: String?
    var truth: String?
    var by: String?
    var u: String
}

struct XRay: Codable, Sendable {
    var chg: [String]?
    var gain: String?
    var pay: String?
    var cost: String?
    var path: String?
    var next: String?
    var srcs: [[String]]?
}

struct Meeting: Codable, Identifiable, Sendable {
    var b: String
    var body: String
    var next: String?
    var nextNote: String?
    var watch: String?
    var agenda: [AgendaItem]?
    var last: String?
    var refs: [String]?
    var u: String?
    var wu: String?
    var files: [File]?
    var id: String { b }
    struct AgendaItem: Codable, Hashable, Sendable { var h: String; var s: String?; var w: Bool? }
    struct File: Codable, Hashable, Sendable { var h: String; var u: String }
}

struct Viral: Codable, Identifiable, Sendable {
    var id: String
    var d: String
    var h: String
    var truth: String
    var deserve: String
    var why: String?
    var known: String?
    var open: String?
    var spin: String?
    var src: [Source]?
    struct Source: Codable, Hashable, Sendable { var n: String; var u: String; var lean: String }
}

extension ISO8601DateFormatter {
    static func lenient(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }
}

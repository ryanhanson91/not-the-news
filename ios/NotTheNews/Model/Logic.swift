import Foundation

/// Calendar days in the reader's own time zone. Feed dates are plain YYYY-MM-DD.
enum Day {
    static let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = .current; return c }()
    static func date(_ s: String) -> Date? {
        let p = s.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }
    static func today(_ now: Date = Date()) -> Date { cal.startOfDay(for: now) }
    /// Whole days from today until the date (negative if past).
    static func until(_ s: String, now: Date = Date()) -> Int {
        guard let d = date(s) else { return -9999 }
        return cal.dateComponents([.day], from: today(now), to: d).day ?? 0
    }
    static func iso(_ d: Date) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    static func short(_ s: String, now: Date = Date()) -> String {
        guard let d = date(s) else { return s }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US")
        f.dateFormat = cal.component(.year, from: d) == cal.component(.year, from: now) ? "MMM d" : "MMM d, yyyy"
        return f.string(from: d)
    }
    static func long(_ s: String) -> String {
        guard let d = date(s) else { return s }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US"); f.dateFormat = "EEEE, MMMM d"
        return f.string(from: d)
    }
}

enum Copy {
    static let reach = ["", "A small group", "Some people", "Many people", "A large share of people", "Almost everyone"]
    static let odds = ["", "Long shot", "Uphill", "Toss-up", "Likely", "Near certain"]
    static let truth = ["real": "Holds up", "mixed": "Partly true", "unsupported": "No evidence", "false": "False"]
    static let deserve = ["yes": "Deserves the attention", "partly": "Some of it does", "no": "Doesn’t deserve it"]
    static let lean = ["L": "Left", "C": "Center", "R": "Right", "G": "Official", "F": "Fact-checker", "O": "Other"]
    static let party = ["D": "Democrats", "R": "Republicans", "I": "Independents"]
    static let originGroup = ["eo": "The White House", "president": "The White House", "statute": "A law requires it", "court": "A court", "petition": "An outside request", "state": "An outside request", "agency": "The agency itself", "indep": "The agency itself"]
    static let pass = ["recorded": "Recorded vote", "voice": "Voice vote, no names recorded", "uc": "Unanimous consent, no vote taken", "none": "Not yet", "unknown": "Unknown"]
}

extension Item {
    /// "12 days left", "Effective in 3 days", "Dec 14"…
    func whenText(now: Date = Date()) -> String {
        let n = Day.until(d, now: now)
        switch kind {
        case .c: return n < 0 ? "Closed" : n == 0 ? "Closes today" : n == 1 ? "Closes tomorrow" : "\(n) days left"
        case .e: return n < 0 ? "In effect" : n == 0 ? "Effective today" : "Effective in \(n) days"
        case .n: return n < 0 ? Day.short(d, now: now) : n == 0 ? "Today" : n == 1 ? "Tomorrow" : "In \(n) days"
        default: return Day.short(d, now: now)
        }
    }
    /// Comment periods disappear once closed; everything else stays readable.
    func isVisible(now: Date = Date()) -> Bool { !(kind == .c && Day.until(d, now: now) < 0) }
    func isUpcoming(now: Date = Date()) -> Bool { [.c, .e, .n].contains(kind) && Day.until(d, now: now) >= 0 }

    /// How many people have opened it online, on a 0–1 scale (log, 30 to 50,000 views).
    var attention: Double? {
        guard let v, v > 0 else { return nil }
        return max(0, min(1, (log10(Double(v)) - 1.5) / (4.7 - 1.5)))
    }
    /// Big impact, few readers: the "hidden" score.
    var hidden: Int? { attention.map { Int((Double(i) * 20 - $0 * 100).rounded()) } }
    var reach: String { Copy.reach[max(0, min(5, i))] }
    var firstSentence: String {
        let t = s ?? self.t
        if let r = t.range(of: #"^[^.!?]+[.!?]"#, options: .regularExpression) { return String(t[r]) }
        return t
    }
    /// One-line description of what a reader can do now.
    var todo: String {
        let n = Day.until(d)
        switch kind {
        case .c: return "Comment by \(Day.short(d)) (\(whenText()))."
        case .e: return n >= 0 ? "Takes effect \(Day.short(d)). Check whether it changes anything for you." : "Now in effect. Check whether it changed anything for you."
        case .n: return n >= 0 ? "Mark \(Day.short(d)) on your calendar." : "Already happened."
        case .l: return "Already law. Read what changed."
        case .p: return "Decided. Read what changed."
        case .f: return "Still moving in Congress. Watch for the next vote."
        }
    }
}

/// Left/right words for a Voteview score (−1 to +1).
enum Lean {
    static func label(_ x: Double?) -> String {
        guard let x else { return "Not measured" }
        if abs(x) < 0.1 { return "Center" }
        if x < 0 { return x <= -0.5 ? "Far left" : x <= -0.3 ? "Left" : "Leans left" }
        return x >= 0.5 ? "Far right" : x >= 0.3 ? "Right" : "Leans right"
    }
    static func fx(_ x: Double) -> String { (x > 0 ? "+" : x < 0 ? "−" : "") + String(format: "%.2f", abs(x)) }
}

/// Who backed a bill, from the latest recorded vote in each chamber, or from its sponsors.
struct Backing {
    enum Category { case bipartisan, republican, democratic, split, noVote }
    let category: Category
    let label: String
    let detail: String
    struct Count: Hashable { let party: String; let n: Int }
    let counts: [Count]

    static func of(_ it: Item) -> Backing? {
        guard let o = it.o, o.kind == "bill" else { return nil }
        var last: [String: Vote] = [:]
        for v in o.votes ?? [] where v.by != nil { if let p = last[v.ch], p.d > v.d { continue }; last[v.ch] = v }
        if !last.isEmpty {
            var yes: [String: Int] = [:], no: [String: Int] = [:]
            for v in last.values { for p in ["D", "R", "I"] { if let x = v.by?[p], x.count >= 2 { yes[p, default: 0] += x[0]; no[p, default: 0] += x[1] } } }
            func rate(_ p: String) -> Double { let t = (yes[p] ?? 0) + (no[p] ?? 0); return t > 0 ? Double(yes[p] ?? 0) / Double(t) : 0 }
            let d = rate("D"), r = rate("R")
            let cat: Category, lab: String
            if d >= 0.5 && r >= 0.5 { cat = .bipartisan; lab = d >= 0.9 && r >= 0.9 ? "Near-unanimous" : "Bipartisan" }
            else if r >= 0.5 { cat = .republican; lab = r >= 0.9 && d <= 0.1 ? "Party-line: Republican" : "Mostly Republican" }
            else if d >= 0.5 { cat = .democratic; lab = d >= 0.9 && r <= 0.1 ? "Party-line: Democratic" : "Mostly Democratic" }
            else { cat = .split; lab = "Most of both parties voted no" }
            let detail = last.values.sorted { $0.ch > $1.ch }.map { v in
                let t = v.t ?? []
                return "\(v.ch == "H" ? "House" : "Senate") \(Day.short(v.d)): \(v.r ?? "") \(t.count > 1 ? "\(t[0])–\(t[1])" : "")"
            }.joined(separator: " · ")
            return Backing(category: cat, label: lab, detail: detail, counts: ["D", "I", "R"].map { Count(party: $0, n: yes[$0] ?? 0) })
        }
        var c: [String: Int] = ["D": 0, "R": 0, "I": 0]
        var known = false
        if let p = o.spp { c[p, default: 0] += 1; known = true }
        if let co = o.co { for (p, n) in co { c[p, default: 0] += n }; known = true }
        let voiced = ["voice", "uc"].contains(o.pass?["H"] ?? "") || ["voice", "uc"].contains(o.pass?["S"] ?? "")
        let lab = it.kind == .l || voiced ? "No recorded vote" : "No floor vote yet"
        guard known else { return Backing(category: .noVote, label: lab, detail: "", counts: []) }
        let both = (c["D"] ?? 0) > 0 && (c["R"] ?? 0) > 0
        let sub = both ? "Sponsors from both parties" : o.co != nil ? "\(Copy.party[o.spp ?? ""] ?? "One party") only" : "Sponsor only"
        return Backing(category: .noVote, label: lab, detail: sub, counts: ["D", "I", "R"].map { Count(party: $0, n: c[$0] ?? 0) })
    }
}

/// The transparent accountability score: up to five measures, each with its weight and source.
struct Score {
    struct Part: Identifiable { let id = UUID(); let name: String; let value: Int; let weight: Int; let detail: String; let url: String? }
    let total: Int?
    let parts: [Part]

    static func of(_ p: Profile) -> Score {
        var c: [Part] = []
        if let a = p.att, let m = a.missed {
            c.append(Part(name: "Shows up to vote", value: max(0, Int((100 - 5 * m).rounded())), weight: 30,
                          detail: "Missed \(m.clean)% of votes (\(a.scope == "119th" ? "this Congress" : "career, \(a.period ?? "")"))", url: a.u))
        }
        if let l = p.lugar, let rank = l.rank, let of = l.of, of > 1 {
            c.append(Part(name: "Works across the aisle", value: Int((100 * Double(of - rank) / Double(of - 1)).rounded()), weight: 25,
                          detail: "Lugar Center Bipartisan Index: #\(rank) of \(of) (\(l.period ?? ""))", url: l.u))
        }
        if let s = p.les, let les = s.les, let bench = s.bench, bench > 0 {
            c.append(Part(name: "Gets bills moving", value: min(100, Int((les / bench * 50).rounded())), weight: 15,
                          detail: "Legislative Effectiveness Score \(les.clean) vs. benchmark \(bench.clean) (\(s.period ?? ""))", url: s.u))
        }
        let pr = p.prom ?? []
        if pr.count >= 2 {
            let acted = pr.filter { $0.st == "acted" }.count
            let v = pr.reduce(0.0) { $0 + ($1.st == "acted" ? 1 : $1.st == "against" ? 0 : 0.5) } / Double(pr.count)
            c.append(Part(name: "Follows through on promises", value: Int((v * 100).rounded()), weight: 15, detail: "Acted on \(acted) of \(pr.count) tracked promises", url: nil))
        }
        let L = (p.cards ?? []).filter { $0.side == "L" && $0.score != nil }, R = (p.cards ?? []).filter { $0.side == "R" && $0.score != nil }
        if !L.isEmpty && !R.isEmpty {
            let lm = L.compactMap(\.score).reduce(0, +) / Double(L.count), rm = R.compactMap(\.score).reduce(0, +) / Double(R.count)
            c.append(Part(name: "Scorecards from left and right", value: Int(((lm + rm) / 2).rounded()), weight: 15,
                          detail: "Average of \(L.map(\.org).joined(separator: " + ")) (left) and \(R.map(\.org).joined(separator: " + ")) (right)", url: nil))
        }
        let w = c.reduce(0) { $0 + $1.weight }
        let t = c.count >= 3 && w > 0 ? Int((Double(c.reduce(0) { $0 + $1.value * $1.weight }) / Double(w)).rounded()) : nil
        return Score(total: t, parts: c)
    }
}

enum Money {
    /// $40.89 trillion, $1.2 billion, $340 million.
    static func big(_ n: Double) -> String {
        let a = abs(n), sign = n < 0 ? "−" : ""
        if a >= 1e12 { return sign + "$" + String(format: "%.2f", a / 1e12) + " trillion" }
        if a >= 1e9 { return sign + "$" + String(format: "%.1f", a / 1e9) + " billion" }
        if a >= 1e6 { return sign + "$" + String(format: "%.1f", a / 1e6) + " million" }
        return sign + whole(a)
    }
    static func whole(_ n: Double) -> String {
        let f = NumberFormatter(); f.numberStyle = .currency; f.currencyCode = "USD"; f.maximumFractionDigits = 0; f.locale = Locale(identifier: "en_US")
        return f.string(from: NSNumber(value: n.rounded())) ?? "$\(Int(n))"
    }
    static func wealth(_ p: Profile.Wealth.Point?) -> String? {
        guard let p else { return nil }
        if let e = p.est { return "about " + big(e) }
        if let lo = p.lo, let hi = p.hi { return big(lo) + " to " + big(hi) }
        return nil
    }
}

extension Double {
    /// 3 → "3", 2.5 → "2.5"
    var clean: String { truncatingRemainder(dividingBy: 1) == 0 ? String(Int(self)) : String(format: "%.1f", self) }
}

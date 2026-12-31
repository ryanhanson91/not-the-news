import XCTest
@testable import NotTheNews

@MainActor
final class FeedTests: XCTestCase {
    func testBundledFeedDecodesCompletely() throws {
        let f = FeedStore.bundled()
        XCTAssertGreaterThan(f.items.count, 50, "the shipped feed should decode in full")
        XCTAssertNotNil(f.debt)
        XCTAssertNotNil(f.gov?.H)
        XCTAssertFalse(f.stateRows.isEmpty)
        XCTAssertFalse((f.viral ?? []).isEmpty)
        XCTAssertFalse((f.debunk ?? []).isEmpty)
        XCTAssertFalse((f.profiles ?? [:]).isEmpty)
        XCTAssertNotNil(f.asofDate)
        for it in f.items {
            XCTAssertNotNil(Day.date(it.d), "bad date on \(it.id)")
            XCTAssertNotNil(it.url, "non-https source on \(it.id)")
            XCTAssertTrue((1...5).contains(it.i), "impact out of range on \(it.id)")
            for g in it.g { XCTAssertNotNil(f.tags[g], "unknown tag \(g) on \(it.id)") }
        }
    }

    func testMembersParse() {
        let store = FeedStore()
        let ms = store.members
        XCTAssertGreaterThan(ms.count, 400)
        XCTAssertTrue(ms.contains { $0.chamber == "S" })
        let m = Member([.string("R000575"), .string("ROGERS, Mike Dennis"), .string("AL"), .number(3), .string("R"), .number(0.379), .number(608)], chamber: "H")
        XCTAssertEqual(m?.name, "Mike Rogers")
        XCTAssertEqual(m?.seat, "R-AL-3")
        let n = Member([.string("T000278"), .string("TUBERVILLE, Thomas Hawley (Tommy)"), .string("AL"), .null, .string("R"), .number(0.9), .number(890)], chamber: "S")
        XCTAssertEqual(n?.name, "Tommy Tuberville")
        XCTAssertEqual(n?.seat, "R-AL")
    }

    func testUnknownFieldsAndMissingSectionsStillDecode() throws {
        let json = #"{"tags":{"home":"Homeowners"},"asof":"2026-12-30T12:00:00Z","brandNew":{"x":1},"items":["#
            + (0..<12).map { #"{"id":"x\#($0)","lvl":"city","k":"p","h":"H","t":"T","a":"A","d":"2026-12-01","i":3,"g":["home"],"u":"https://example.org/\#($0)"}"# }.joined(separator: ",")
            + "]}"
        let f = try FeedStore.decode(Data(json.utf8))
        XCTAssertEqual(f.items.count, 12)
        XCTAssertNil(f.debt)
        XCTAssertThrowsError(try FeedStore.decode(Data(#"{"tags":{},"asof":"x","items":[]}"#.utf8)), "a near-empty feed is refused")
    }
}

final class LogicTests: XCTestCase {
    private func item(_ k: String, _ daysFromNow: Int, v: Int? = nil, i: Int = 3) -> Item {
        let d = Day.iso(Day.cal.date(byAdding: .day, value: daysFromNow, to: Day.today())!)
        return Item(id: "t", lvl: "fed", k: k, h: "H", t: "T", a: "A", d: d, v: v, i: i, g: [], s: nil, u: "https://x.org", st: nil, o: nil, pos: nil, pr: nil)
    }

    func testWhenText() {
        XCTAssertEqual(item("c", 0).whenText(), "Closes today")
        XCTAssertEqual(item("c", 1).whenText(), "Closes tomorrow")
        XCTAssertEqual(item("c", 12).whenText(), "12 days left")
        XCTAssertEqual(item("c", -1).whenText(), "Closed")
        XCTAssertEqual(item("e", 3).whenText(), "Effective in 3 days")
        XCTAssertEqual(item("e", -3).whenText(), "In effect")
        XCTAssertFalse(item("c", -1).isVisible())
        XCTAssertTrue(item("p", -100).isVisible())
    }

    func testHiddenScore() {
        // 5 impact, ~30 views: very hidden. 5 impact, 50,000 views: not hidden.
        XCTAssertEqual(item("c", 5, v: 32, i: 5).hidden, 100)
        XCTAssertLessThanOrEqual(item("c", 5, v: 50_000, i: 5).hidden ?? 99, 0)
        XCTAssertNil(item("c", 5).hidden)
    }

    func testLeanWords() {
        XCTAssertEqual(Lean.label(0.05), "Center")
        XCTAssertEqual(Lean.label(-0.6), "Far left")
        XCTAssertEqual(Lean.label(0.35), "Right")
        XCTAssertEqual(Lean.fx(-0.4), "−0.40")
    }

    func testBacking() {
        var it = item("l", -3)
        it.o = Origin(kind: "bill", votes: [Vote(ch: "H", d: "2026-12-09", q: nil, r: "Passed", t: [344, 74], by: ["R": [183, 24], "D": [160, 50]], u: nil)])
        XCTAssertEqual(Backing.of(it)?.label, "Bipartisan")
        it.o = Origin(kind: "bill", votes: [Vote(ch: "H", d: "2026-12-09", q: nil, r: "Passed", t: [215, 210], by: ["R": [214, 2], "D": [1, 208]], u: nil)])
        XCTAssertEqual(Backing.of(it)?.label, "Party-line: Republican")
        it.o = Origin(kind: "bill", spp: "R", co: ["D": 3, "R": 4], pass: ["H": "voice"])
        XCTAssertEqual(Backing.of(it)?.label, "No recorded vote")
        XCTAssertEqual(Backing.of(it)?.detail, "Sponsors from both parties")
    }

    func testScoreNeedsThreeMeasures() {
        var p = Profile(n: "Test")
        p.att = .init(missed: 2, period: "119th", scope: "119th", loyal: 90, votes: 900, u: nil)
        p.lugar = .init(score: 1, rank: 1, of: 99, period: "2023", u: nil)
        XCTAssertNil(Score.of(p).total)
        p.cards = [.init(org: "L1", side: "L", score: 80, period: nil, u: nil), .init(org: "R1", side: "R", score: 20, period: nil, u: nil)]
        let s = Score.of(p)
        XCTAssertEqual(s.parts.count, 3)
        // (90*30 + 100*25 + 50*15) / 70
        XCTAssertEqual(s.total, 85)
    }
}

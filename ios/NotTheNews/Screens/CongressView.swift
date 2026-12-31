import SwiftUI

/// "Congress, measured": where Washington leans, every member on one line, full profiles.
struct CongressView: View {
    @Environment(FeedStore.self) private var store
    @Environment(UserStore.self) private var user
    @Binding var showMe: Bool
    @State private var query = ""
    @State private var chamber = "all"

    var body: some View {
        let home = user.state.isEmpty ? store.feed.home?.st ?? "" : user.state
        let all = store.members
        let q = query.lowercased()
        let list = all.filter { chamber == "all" || $0.chamber == chamber }
            .filter { q.isEmpty ? $0.state == home : ($0.name.lowercased().contains(q) || $0.state.lowercased() == q || $0.rawName.lowercased().contains(q)) }
            .sorted { ($0.chamber, $0.state, $0.district ?? 0) < ($1.chamber, $1.state, $1.district ?? 0) }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Masthead(title: "Congress, measured")
                Text("Where every member sits left to right, based on their votes, plus a transparent accountability score, promises checked against the record, and reported wealth in office.")
                    .font(.subheadline).foregroundStyle(Theme.mute).padding(.top, 10)
                GovMeter().padding(.top, 14)

                let profiled = (store.feed.profiles ?? [:]).keys.sorted()
                if !profiled.isEmpty && q.isEmpty {
                    SectionTitle(title: "Full profiles", sub: "\(profiled.count)")
                    ForEach(profiled, id: \.self) { id in
                        if let m = all.first(where: { $0.id == id }) { MemberRow(member: m) }
                        else if let p = store.profile(id) { Text(p.n).font(.headline).padding(.vertical, 8) }
                    }
                }
                SectionTitle(title: q.isEmpty ? "Your delegation: \(store.stateName(home))" : "Results", sub: "\(list.count)")
                Picker("Chamber", selection: $chamber) {
                    Text("Both").tag("all"); Text("House").tag("H"); Text("Senate").tag("S")
                }.pickerStyle(.segmented).padding(.vertical, 10)
                if list.isEmpty { EmptyNote(text: "No members match. Try a last name or a two-letter state.") }
                ForEach(list) { MemberRow(member: $0) }
                if let up = store.feed.upcoming, !up.isEmpty {
                    NavigationLink(value: Route.upcomingMembers) {
                        HStack { Text("Coming to Congress: \(up.count) new members").font(.headline); Spacer(); Image(systemName: "chevron.right") }
                            .padding(.vertical, 16).foregroundStyle(Theme.ink)
                    }.buttonStyle(.plain)
                }
                if let n = store.feed.gov?.polar_note { Text(n).font(.caption).foregroundStyle(Theme.dim).padding(.top, 10) }
                SourceLink(title: "Voteview data", url: store.feed.gov?.src ?? "https://voteview.com/data").padding(.top, 6)
            }
            .padding(.horizontal, 18).padding(.bottom, 30)
        }
        .screen()
        .searchable(text: $query, prompt: "Any member, or a state like MN")
        .refreshable { await store.refresh(force: true) }
        .toolbar { ToolbarItem(placement: .topBarTrailing) { MeButton(showMe: $showMe) } }
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// How Washington leans: House and Senate medians and party averages, the President, the Supreme Court.
struct GovMeter: View {
    @Environment(FeedStore.self) private var store
    var body: some View {
        if let g = store.feed.gov {
            VStack(alignment: .leading, spacing: 12) {
                HStack { Text("How Washington leans right now").font(.headline); Spacer(); Text("Voteview\(g.asof.map { ", " + $0 } ?? "")").font(.caption).foregroundStyle(Theme.dim) }
                if let h = g.H { row("House", h) }
                if let s = g.S { row("Senate", s) }
                if let n = g.presName, let x = g.presX {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack { Text("President").font(.subheadline.weight(.semibold)); Spacer(); Text("\(Lean.label(x)) \(Lean.fx(x))").font(.caption.weight(.bold)) }
                        LRMeter(marks: [LRMeter.Mark(x: x, label: n)], showScale: false)
                    }
                }
                if let sc = g.scotus, let m = sc.mscore {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack { Text("Supreme Court").font(.subheadline.weight(.semibold)); Spacer(); Text("Median: \(sc.median ?? "")").font(.caption.weight(.bold)) }
                        LRMeter(marks: sc.list.map { LRMeter.Mark(x: $0.x, label: "Justice \($0.name)", small: true) } + [LRMeter.Mark(x: m, label: "Median justice")], range: 4.5, showScale: false)
                    }
                }
                HStack { Text("Left"); Spacer(); Text("Center"); Spacer(); Text("Right") }.font(.caption2.weight(.semibold)).foregroundStyle(Theme.dim)
                Text("Big dot: the middle member, whose vote decides close calls. Small dots: party averages. Scores come from roll-call votes, not from what members say.")
                    .font(.caption).foregroundStyle(Theme.dim)
            }
            .card()
        }
    }
    func row(_ name: String, _ c: ChamberStats) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack { Text(name).font(.subheadline.weight(.semibold)); Spacer(); Text("\(Lean.label(c.median)) \(Lean.fx(c.median))").font(.caption.weight(.bold)) }
            LRMeter(marks: [
                .init(x: c.pm["D"] ?? -0.4, label: "Democratic average", small: true),
                .init(x: c.pm["R"] ?? 0.5, label: "Republican average", small: true),
                .init(x: c.median, label: "\(name) median member"),
            ], showScale: false)
        }
    }
}

struct MemberRow: View {
    @Environment(FeedStore.self) private var store
    let member: Member
    var body: some View {
        NavigationLink(value: member) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(store.profile(member.id)?.n ?? member.name).font(.headline).foregroundStyle(Theme.ink)
                    Spacer()
                    Text(member.seat + " · " + (member.chamber == "S" ? "Senate" : "House")).font(.caption).foregroundStyle(Theme.dim)
                }
                if let x = member.x {
                    HStack(spacing: 10) {
                        LRMeter(marks: [LRMeter.Mark(x: x, label: member.name, party: member.party)], showScale: false)
                        Text(Lean.label(x)).font(.caption.weight(.bold)).foregroundStyle(Theme.party(member.party)).frame(width: 78, alignment: .trailing)
                    }
                }
                if let p = store.profile(member.id), let t = Score.of(p).total {
                    Text("Not The News score: \(t) / 100").font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                }
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
    }
}

/// A member's full profile: votes, score with every measure shown, scorecards, attendance, promises, wealth.
struct MemberView: View {
    @Environment(FeedStore.self) private var store
    let member: Member
    var body: some View {
        let p = store.profile(member.id)
        let pm = (member.chamber == "S" ? store.feed.gov?.S : store.feed.gov?.H)?.pm[member.party]
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(member.seat + " · " + (member.chamber == "S" ? "Senate" : "House")).font(.caption.weight(.bold)).foregroundStyle(Theme.party(member.party))
                    Text(p?.n ?? member.name).font(.head(32, .bold))
                    if let r = p?.role { Text(r).font(.subheadline).foregroundStyle(Theme.mute) }
                    if let n = p?.note { Text(n).font(.footnote).foregroundStyle(Theme.dim) }
                }
                if let x = member.x {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack { Text("Left/right, from votes").font(.headline); Spacer(); Text("\(Lean.label(x)) \(Lean.fx(x))").font(.subheadline.weight(.bold)).foregroundStyle(Theme.party(member.party)) }
                        LRMeter(marks: (pm.map { [LRMeter.Mark(x: $0, label: "\(Copy.party[member.party] ?? "Party") average", small: true)] } ?? []) + [LRMeter.Mark(x: x, label: p?.n ?? member.name, party: member.party)])
                        Text("Based on \(member.votes) roll-call votes (Voteview DW-NOMINATE).").font(.caption).foregroundStyle(Theme.dim)
                    }.card()
                }
                if let p {
                    let sc = Score.of(p)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline) { Text("Not The News score").font(.headline); Spacer(); Text(sc.total.map { "\($0) / 100" } ?? "Not enough data").font(.head(24)).foregroundStyle(Theme.accent) }
                        Text("Based on \(sc.parts.count) of 5 measures. Every measure, its weight and its source:").font(.caption).foregroundStyle(Theme.dim)
                        ForEach(sc.parts) { part in
                            VStack(alignment: .leading, spacing: 3) {
                                HStack { Text(part.name).font(.subheadline.weight(.semibold)); Spacer(); Text("\(part.value) · weight \(part.weight)%").font(.caption.monospacedDigit()) }
                                GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(Theme.bg2); Capsule().fill(Theme.accent).frame(width: g.size.width * CGFloat(part.value) / 100) } }.frame(height: 6)
                                Text(part.detail).font(.caption).foregroundStyle(Theme.mute)
                                SourceLink(title: "Source", url: part.url)
                            }
                        }
                    }.card()
                    if let cards = p.cards, !cards.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Scorecards from both sides").font(.headline)
                            ForEach(cards, id: \.self) { c in
                                HStack {
                                    Pill(text: c.side == "L" ? "Left" : "Right", color: c.side == "L" ? Theme.dem : Theme.rep)
                                    Text(c.org).font(.subheadline)
                                    Spacer()
                                    Text(c.score.map { "\(Int($0))" } ?? "–").font(.subheadline.weight(.bold).monospacedDigit())
                                }
                                if let per = c.period { Text(per).font(.caption2).foregroundStyle(Theme.dim) }
                            }
                        }.card()
                    }
                    if let a = p.att {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Attendance").font(.headline)
                            Text("Missed \(a.missed.map { $0.clean } ?? "–")% of votes\(a.votes.map { " out of \($0)" } ?? "")\(a.period.map { " (\($0))" } ?? "").").font(.subheadline)
                            if let l = a.loyal { Text("Voted with their party \(l.clean)% of the time.").font(.subheadline).foregroundStyle(Theme.mute) }
                            SourceLink(title: "Source", url: a.u)
                        }.card()
                    }
                    if let pr = p.prom, !pr.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Promises checked against the record").font(.headline)
                            ForEach(pr, id: \.self) { x in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack { Pill(text: x.st == "acted" ? "Acted" : x.st == "against" ? "Acted against" : "Not yet", color: x.st == "acted" ? Theme.ok : x.st == "against" ? Theme.hot : Theme.dim); if let t = x.topic { Text(t).font(.caption).foregroundStyle(Theme.dim) } }
                                    Text("“\(x.p)”").font(.head(16)).foregroundStyle(Theme.ink)
                                    if let d = x.did { Text(d).font(.footnote).foregroundStyle(Theme.mute) }
                                    HStack(spacing: 14) { SourceLink(title: "The promise", url: x.pu); SourceLink(title: "The record", url: x.du) }
                                }
                                Divider()
                            }
                        }.card()
                    }
                    if let w = p.w {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Reported wealth in office").font(.headline)
                            if let s = w.start, let v = Money.wealth(s) { Text("\(s.yr): \(v)").font(.subheadline); if let by = s.by { Text(by).font(.caption2).foregroundStyle(Theme.dim) } }
                            if let l = w.latest, let v = Money.wealth(l) { Text("\(l.yr): \(v)").font(.subheadline.weight(.semibold)); if let by = l.by { Text(by).font(.caption2).foregroundStyle(Theme.dim) } }
                            if let t = w.trades, let n = t.n { Text("\(n) reported stock trades\(t.period.map { " (\($0))" } ?? "")").font(.subheadline) }
                            if let n = w.note { Text(n).font(.caption).foregroundStyle(Theme.mute) }
                            SourceLink(title: "Financial disclosures", url: w.fd)
                        }.card()
                    }
                } else {
                    Text("A full profile with score, promises and wealth isn’t built for this member yet. Profiles start with each state’s delegation as readers follow it.")
                        .font(.footnote).foregroundStyle(Theme.dim)
                }
            }
            .padding(.horizontal, 18).padding(.bottom, 30)
        }
        .screen()
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct UpcomingMembersView: View {
    @Environment(FeedStore.self) private var store
    @State private var query = ""
    var body: some View {
        let q = query.lowercased()
        let xs = (store.feed.upcoming ?? []).filter { q.isEmpty || $0.n.lowercased().contains(q) || $0.st.lowercased() == q }.sorted { ($0.st, $0.ch) < ($1.st, $1.ch) }
        List(xs) { u in
            VStack(alignment: .leading, spacing: 3) {
                HStack { Text(u.n).font(.headline); Spacer(); Text("\(u.p)-\(u.st)\(u.ch == "H" ? (u.dist.map { $0 == 0 ? " at-large" : "-\($0)" } ?? "") : "") · \(u.ch == "S" ? "Senate" : "House")").font(.caption).foregroundStyle(Theme.party(u.p)) }
                if let r = u.repl { Text(r).font(.subheadline).foregroundStyle(Theme.mute) }
                if let b = u.bg { Text(b).font(.caption).foregroundStyle(Theme.dim) }
                if let s = u.sw { Text("Sworn in \(Day.short(s))").font(.caption2).foregroundStyle(Theme.dim) }
            }
        }
        .listStyle(.plain)
        .searchable(text: $query, prompt: "Name or state")
        .navigationTitle("Coming to Congress")
    }
}

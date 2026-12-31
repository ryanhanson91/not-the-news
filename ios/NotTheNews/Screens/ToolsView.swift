import SwiftUI

/// Property tax projector: your bill's lines times each body's final levy change.
struct TaxProjectorView: View {
    @Environment(FeedStore.self) private var store
    @Environment(UserStore.self) private var user
    @Environment(PlusStore.self) private var plus

    struct Line: Identifiable { let id: String; let name: String; let pct: Double; let note: String; let url: String?; let sample: Double }

    var body: some View {
        if !plus.isPlus {
            ScrollView { LockBox(title: "Property tax projector", detail: "Enter each line of your property tax statement and see next year’s bill at each body’s final levy, with every source linked.").padding(18) }
                .screen().navigationTitle("Tax projector")
        } else {
            let ls = lines
            let tot = totals(ls)
            let now = tot.0
            let next = tot.1
            Form {
                Section {
                    ForEach(ls) { l in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(l.name).font(.headline)
                            HStack(spacing: 4) { Text(l.note).font(.caption).foregroundStyle(Theme.dim); SourceLink(title: "source", url: l.url).font(.caption) }
                            HStack {
                                TextField("This year ($)", value: binding(l, 0), format: .number).keyboardType(.decimalPad).textFieldStyle(.roundedBorder)
                                TextField("Change (%)", value: binding(l, 1), format: .number).keyboardType(.decimalPad).textFieldStyle(.roundedBorder).frame(width: 110)
                            }
                        }
                    }
                } footer: {
                    Text(user.taxLines.isEmpty ? "Sample amounts shown. Replace them with your statement." : "Saved on this phone.")
                }
                Section("Next year’s bill") {
                    LabeledContent("This year", value: Money.whole(now))
                    LabeledContent("Next year", value: Money.whole(next))
                    LabeledContent("Change", value: (next >= now ? "+" : "−") + Money.whole(abs(next - now)))
                    Text("Assumes your share of each levy stays the same. If your home’s value rose faster than others’ in your area, your bill rises more. Your statement is final.")
                        .font(.footnote).foregroundStyle(Theme.dim)
                }
            }
            .navigationTitle("Tax projector")
        }
    }

    private var lines: [Line] {
        let p = Place(user: user, feed: store.feed, stateName: store.stateName)
        let f = { (id: String) in store.item(id)?.u }
        if p.homeCity, let h = store.feed.home {
            return [
                Line(id: "city", name: "City of \(h.city)", pct: 5.46, note: "Final, set Dec. 14", url: f("t1"), sample: 820),
                Line(id: "county", name: h.county, pct: 10.79, note: "Final, adopted Dec. 15", url: f("y1"), sample: 1240),
                Line(id: "school", name: "School district", pct: 1.28, note: "Levy certified Dec. 7", url: f("t5"), sample: 610),
                Line(id: "other", name: "Other (state, special districts)", pct: 0, note: "Enter if your notice shows a change", url: nil, sample: 160),
            ]
        }
        return [
            Line(id: "city", name: p.city.isEmpty ? "City" : "City of \(p.city)", pct: 0, note: "Enter from your Truth-in-Taxation notice", url: nil, sample: 0),
            Line(id: "county", name: p.county.isEmpty ? "County" : p.county, pct: 0, note: "Enter from your notice", url: nil, sample: 0),
            Line(id: "school", name: "School district", pct: 0, note: "Enter from your notice", url: nil, sample: 0),
            Line(id: "other", name: "Other", pct: 0, note: "Enter if your notice shows a change", url: nil, sample: 0),
        ]
    }
    private func value(_ l: Line, _ i: Int) -> Double { user.taxLines[l.id].flatMap { $0.count > i ? $0[i] : nil } ?? (i == 0 ? l.sample : l.pct) }
    private func binding(_ l: Line, _ i: Int) -> Binding<Double> {
        Binding(get: { value(l, i) }, set: { v in
            var cur = user.taxLines[l.id] ?? [value(l, 0), value(l, 1)]
            if cur.count < 2 { cur = [value(l, 0), value(l, 1)] }
            cur[i] = v
            user.taxLines[l.id] = cur
        })
    }
    private func totals(_ ls: [Line]) -> (Double, Double) {
        ls.reduce((0, 0)) { t, l in (t.0 + value(l, 0), t.1 + value(l, 0) * (1 + value(l, 1) / 100)) }
    }
}

/// Your impact report: the items that matter most to your life and town, why, and what you can do.
struct ImpactReportView: View {
    @Environment(FeedStore.self) private var store
    @Environment(UserStore.self) private var user
    @Environment(PlusStore.self) private var plus
    var body: some View {
        let p = Place(user: user, feed: store.feed, stateName: store.stateName)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                Text(user.tags.isEmpty ? "Pick the parts of life that matter to you under You for a sharper report." : "Your picks: " + user.tags.compactMap { store.feed.tags[$0] }.joined(separator: ", "))
                    .font(.subheadline).foregroundStyle(Theme.mute)
                if !plus.isPlus {
                    LockBox(title: "Why it touches you, and what you can do", detail: "For the 6 to 10 items that matter most to your life and town, with every date ready for your calendar.")
                } else {
                    ForEach(pick(p)) { it in
                        VStack(alignment: .leading, spacing: 6) {
                            NavigationLink(it.h, value: it).font(.head(18)).foregroundStyle(Theme.ink)
                            Text("Why it touches you: " + why(it, p)).font(.subheadline)
                            Text("What you can do: " + it.todo).font(.subheadline).foregroundStyle(Theme.mute)
                        }.card()
                    }
                }
            }.padding(.horizontal, 18).padding(.bottom, 30)
        }
        .screen()
        .navigationTitle("Your impact report")
    }
    private func pick(_ p: Place) -> [Item] {
        let score = { (it: Item) -> Int in
            let m = it.g.filter { user.tags.contains($0) }.count, n = Day.until(it.d)
            return it.i * 10 + m * 25 + (it.level.isLocal ? 18 : 0) + (n >= 0 && [Kind.c, .e].contains(it.kind) ? 12 : 0)
        }
        return store.feed.items.filter { $0.isVisible() && (!$0.level.isLocal || p.isHome($0.level)) && abs(Day.until($0.d)) <= 45 }
            .sorted { score($0) > score($1) }.prefix(10).map { $0 }
    }
    private func why(_ it: Item, _ p: Place) -> String {
        let m = it.g.filter { user.tags.contains($0) }.compactMap { store.feed.tags[$0] }
        return [m.isEmpty ? nil : "Touches what you picked: \(m.joined(separator: ", ")).",
                it.level.isLocal ? "Happens in \(p.name(it.level))." : nil,
                "\(it.reach) directly affected."].compactMap { $0 }.joined(separator: " ")
    }
}

struct MeetingsView: View {
    @Environment(FeedStore.self) private var store
    @Environment(PlusStore.self) private var plus
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                Text("Your next council, county board and school board meetings, how to watch, and each agenda item explained once it’s posted.").font(.subheadline).foregroundStyle(Theme.mute)
                let ms = store.feed.meet ?? []
                if ms.isEmpty { EmptyNote(text: "No meetings tracked yet.") }
                ForEach(ms) { MeetingCard(m: $0, locked: !plus.isPlus) }
            }.padding(.horizontal, 18).padding(.bottom, 30)
        }
        .screen()
        .navigationTitle("Before the meeting")
    }
}

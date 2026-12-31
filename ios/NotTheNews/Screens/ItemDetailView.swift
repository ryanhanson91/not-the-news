import SwiftUI

/// One item, with its receipt: what it is, the official record, who set it in motion, who backed it,
/// what changes (Bill X-ray), and the sources.
struct ItemDetailView: View {
    @Environment(FeedStore.self) private var store
    @Environment(UserStore.self) private var user
    @Environment(PlusStore.self) private var plus
    let item: Item
    @State private var note: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Kicker(text: "\(item.level.name) · \(item.kind.name)")
                    Text(item.h).font(.head(30, .bold)).foregroundStyle(Theme.ink)
                    Text(item.whenText()).font(.subheadline.weight(.bold)).foregroundStyle(item.kind == .c ? Theme.hot : Theme.accent)
                    if item.isGood, let pr = item.pr { Text("✓ Good news · \(pr)").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ok) }
                }
                actions
                section("What it is") { Text(item.s ?? item.t).font(.body) }
                section("Official record") {
                    VStack(alignment: .leading, spacing: 6) {
                        kv("Title", item.t)
                        kv("From", item.a)
                        kv(item.kind.dateLabel, "\(Day.long(item.d)) · \(item.whenText())")
                        kv("Affects", item.reach)
                        if let v = item.v { kv("Read by", "\(v.formatted()) page views\(item.hidden.map { " · hidden score \($0)" } ?? "")") }
                        let tags = item.g.compactMap { store.feed.tags[$0] }
                        if !tags.isEmpty { kv("Touches", tags.joined(separator: ", ")) }
                    }
                }
                ImpactGauge(item: item)
                if let o = item.o, (o.why != nil || o.src != nil) {
                    section("Set in motion by") {
                        VStack(alignment: .leading, spacing: 4) {
                            if let g = o.src.flatMap({ Copy.originGroup[$0] }) { Pill(text: g) }
                            Text((o.why ?? "") + (o.admin.map { " (\($0) administration)" } ?? "")).font(.subheadline)
                            if let q = o.q { Text("The notice says it “\(q).”").font(.footnote).foregroundStyle(Theme.mute) }
                        }
                    }
                }
                if let b = Backing.of(item) { backing(b) }
                xray
                section("What you can do") { Text(item.todo).font(.subheadline) }
                section("Sources") {
                    VStack(alignment: .leading, spacing: 8) {
                        SourceLink(title: item.kind == .c ? "Read and comment officially" : "Official source", url: item.u)
                        SourceLink(title: "Notice or bill text", url: item.o?.su)
                        ForEach(store.feed.xray?[item.id]?.srcs ?? [], id: \.self) { s in if s.count > 1 { SourceLink(title: s[0], url: s[1]) } }
                        if let v = item.o?.votes { ForEach(v, id: \.self) { vt in SourceLink(title: "\(vt.ch == "H" ? "House" : "Senate") roll call, \(Day.short(vt.d))", url: vt.u) } }
                    }
                }
                Text("Summaries are condensed from the official text. Always check the source before acting.").font(.caption).foregroundStyle(Theme.dim)
            }
            .padding(.horizontal, 18).padding(.bottom, 30)
        }
        .screen()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { user.toggleSave(item.id) } label: { Image(systemName: user.isSaved(item.id) ? "bookmark.fill" : "bookmark") }
                    .accessibilityLabel(user.isSaved(item.id) ? "Remove from watchlist" : "Save to watchlist")
            }
        }
        .alert(note ?? "", isPresented: Binding(get: { note != nil }, set: { if !$0 { note = nil } })) { Button("OK") { note = nil } }
    }

    private var actions: some View {
        HStack(spacing: 10) {
            if let u = item.url {
                ShareLink(item: u, subject: Text(item.h), message: Text("\(item.h) — \(item.whenText())")) { Label("Share", systemImage: "square.and.arrow.up") }
                    .buttonStyle(.bordered)
            }
            if item.isUpcoming() {
                Button { Task { note = await CalendarAdd.add([item]) } } label: { Label("Calendar", systemImage: "calendar.badge.plus") }
                    .buttonStyle(.bordered)
            }
            Button { user.toggleSave(item.id) } label: { Label(user.isSaved(item.id) ? "Saved" : "Save", systemImage: user.isSaved(item.id) ? "bookmark.fill" : "bookmark") }
                .buttonStyle(.bordered)
        }
        .font(.subheadline.weight(.semibold))
        .tint(Theme.ink)
    }

    @ViewBuilder private var xray: some View {
        if let x = store.feed.xray?[item.id] {
            if plus.isPlus {
                section("Bill X-ray") {
                    VStack(alignment: .leading, spacing: 10) {
                        if let c = x.chg, !c.isEmpty {
                            Text("What changes").font(.subheadline.weight(.bold))
                            ForEach(c, id: \.self) { Text("• " + $0).font(.subheadline) }
                        }
                        if let g = x.gain { sub("Who gains", g) }
                        if let p = x.pay { sub("Who pays or bears the costs", p) }
                        if let c = x.cost { sub("Official cost estimate", c) }
                        if let p = x.path { sub("How it got here", p) }
                        if let n = x.next { sub("What happens next", n) }
                    }
                }
            } else {
                LockBox(title: "Bill X-ray: what changes, who gains, who pays", detail: "The full breakdown of this item, from the official text and cost estimates, is part of Plus.")
            }
        }
    }

    private func backing(_ b: Backing) -> some View {
        section("Who backed it") {
            VStack(alignment: .leading, spacing: 6) {
                Pill(text: b.label, color: b.category == .bipartisan ? Theme.bi : b.category == .republican ? Theme.rep : b.category == .democratic ? Theme.dem : Theme.ind)
                let total = max(1, b.counts.reduce(0) { $0 + $1.n })
                if b.counts.contains(where: { $0.n > 0 }) {
                    GeometryReader { g in
                        HStack(spacing: 0) {
                            ForEach(b.counts, id: \.self) { c in Rectangle().fill(Theme.party(c.party)).frame(width: g.size.width * CGFloat(c.n) / CGFloat(total)) }
                        }.clipShape(Capsule())
                    }.frame(height: 12)
                    Text(b.counts.filter { $0.n > 0 }.map { "\($0.n) \(Copy.party[$0.party] ?? $0.party)" }.joined(separator: " · ")).font(.caption).foregroundStyle(Theme.mute)
                }
                if !b.detail.isEmpty { Text(b.detail).font(.caption).foregroundStyle(Theme.dim) }
                if let p = item.o?.pass {
                    Text(["H": "House", "S": "Senate"].compactMap { k, n in p[k].map { "\(n): \(Copy.pass[$0] ?? $0)" } }.sorted().joined(separator: " · ")).font(.caption).foregroundStyle(Theme.dim)
                }
                if let sp = item.o?.sp { Text("Sponsor: \(sp)").font(.caption).foregroundStyle(Theme.mute) }
            }
        }
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.weight(.heavy)).foregroundStyle(Theme.dim)
            c()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func kv(_ k: String, _ v: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(k).font(.caption.weight(.semibold)).foregroundStyle(Theme.dim).frame(width: 76, alignment: .leading)
            Text(v).font(.subheadline).foregroundStyle(Theme.ink).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private func sub(_ t: String, _ b: String) -> some View {
        VStack(alignment: .leading, spacing: 2) { Text(t).font(.subheadline.weight(.bold)); Text(b).font(.subheadline).foregroundStyle(Theme.mute) }
    }
}

import SwiftUI

/// The front page: the week's biggest moves at every level, what's coming, and what's being shared.
struct TodayView: View {
    @Environment(FeedStore.self) private var store
    @Environment(UserStore.self) private var user
    @Binding var showMe: Bool

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Masthead(title: "Not The News")
                Toggle(isOn: Binding(get: { user.goodOnly }, set: { user.goodOnly = $0 })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Good news only").font(.subheadline.weight(.semibold))
                        Text("Actions that deliver a concrete benefit and passed without a party fight.").font(.caption).foregroundStyle(Theme.dim)
                    }
                }
                .tint(Theme.ok).padding(.vertical, 12)

                if user.goodOnly { good } else { front }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 30)
        }
        .screen()
        .refreshable { await store.refresh(force: true) }
        .toolbar { ToolbarItem(placement: .topBarTrailing) { MeButton(showMe: $showMe) } }
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private var front: some View {
        let now = followed(store.nowItems)
        if let lead = now.first {
            NavigationLink(value: lead) {
                VStack(alignment: .leading, spacing: 8) {
                    Kicker(text: "\(lead.level.name) · \(Day.short(lead.d))")
                    Text(lead.h).font(.head(30, .bold)).foregroundStyle(Theme.ink).multilineTextAlignment(.leading)
                    Text(lead.s ?? lead.t).font(.body).foregroundStyle(Theme.mute).multilineTextAlignment(.leading)
                    Text("Read the receipt ›").font(.subheadline.weight(.bold)).foregroundStyle(Theme.accent)
                }
                .padding(.vertical, 14)
            }
            .buttonStyle(.plain)
        }
        if let debt = store.feed.debt {
            NavigationLink(value: Route.money) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("National debt, right now").font(.caption.weight(.bold)).foregroundStyle(Theme.onBand)
                        DebtTicker(debt: debt, size: 24)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(Theme.onBand)
                }
                .padding(14)
                .background(Theme.band, in: RoundedRectangle(cornerRadius: 12))
                .environment(\.colorScheme, .light)
            }
            .buttonStyle(.plain)
        }
        SectionTitle(title: "Happening now", sub: "\(now.count) moves")
        ForEach(now.dropFirst()) { ItemRow(item: $0) }

        if let pipe = store.feed.pipe, !pipe.isEmpty {
            SectionTitle(title: "Coming down the pipeline", sub: "How likely, really?")
            ForEach(pipe) { PipeCard(pipe: $0).padding(.top, 12) }
        }
        let keyDates = store.feed.items.filter { $0.kind == .n && (0...95).contains(Day.until($0.d)) }.sorted { $0.d < $1.d }.prefix(6)
        if !keyDates.isEmpty {
            SectionTitle(title: "Key dates")
            ForEach(Array(keyDates)) { it in
                NavigationLink(value: it) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(Day.short(it.d)).font(.subheadline.weight(.bold)).foregroundStyle(Theme.accent).frame(width: 64, alignment: .leading)
                        Text(it.h).font(.subheadline).foregroundStyle(Theme.ink).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }.padding(.vertical, 8)
                }.buttonStyle(.plain)
                Divider()
            }
        }
        if let v = store.feed.viral, !v.isEmpty {
            SectionTitle(title: "Viral check", sub: "Is it true? Does it deserve it?")
            ForEach(v.prefix(2)) { ViralCard(v: $0, compact: true).padding(.top, 12) }
        }
        if let d = store.feed.debunk, !d.isEmpty {
            SectionTitle(title: "Debunked", sub: "From any direction")
            ForEach(d.prefix(3)) { DebunkRow(d: $0) }
        }
        SectionTitle(title: "Every level")
        ForEach(Level.allCases) { l in
            NavigationLink(value: l == .fed ? Route.federal(.speak) : Route.level(l)) {
                HStack {
                    Text(Place(user: user, feed: store.feed, stateName: store.stateName).name(l)).font(.headline).foregroundStyle(Theme.ink)
                    Spacer()
                    Text("\(store.feed.items.filter { $0.level == l && $0.isVisible() }.count)").foregroundStyle(Theme.dim)
                    Image(systemName: "chevron.right").foregroundStyle(Theme.dim)
                }.padding(.vertical, 12)
            }.buttonStyle(.plain)
            Divider()
        }
    }

    @ViewBuilder private var good: some View {
        let xs = store.feed.items.filter(\.isGood)
        if xs.isEmpty { EmptyNote(text: "No good-news items in today’s feed.") }
        ForEach([Level.world, .fed, .state, .county, .city]) { l in
            let ys = xs.filter { $0.level == l }.sorted { $0.d > $1.d }
            if !ys.isEmpty {
                SectionTitle(title: Place(user: user, feed: store.feed, stateName: store.stateName).name(l))
                ForEach(ys) { ItemCard(item: $0).padding(.top, 12) }
            }
        }
    }

    private func followed(_ xs: [Item]) -> [Item] {
        guard !user.levels.isEmpty else { return xs }
        let f = xs.filter { user.levels.contains($0.level.rawValue) }
        return f.isEmpty ? xs : f
    }
}

/// "Coming down the pipeline": odds on a five-step meter, and the facts pointing each way.
struct PipeCard: View {
    let pipe: Pipe
    @State private var open = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack { Kicker(text: Level(rawValue: pipe.lvl ?? "fed")?.name ?? ""); Spacer(); Text(pipe.when ?? "").font(.caption).foregroundStyle(Theme.dim).multilineTextAlignment(.trailing) }
            Text(pipe.h).font(.head(21)).foregroundStyle(Theme.ink)
            Text(pipe.s).font(.subheadline).foregroundStyle(Theme.mute)
            ForEach(pipe.odds ?? [], id: \.q) { o in
                VStack(alignment: .leading, spacing: 5) {
                    HStack { Text(o.q).font(.subheadline.weight(.semibold)); Spacer(); Text(Copy.odds[max(0, min(5, o.r))]).font(.subheadline.weight(.bold)).foregroundStyle(Theme.accent) }
                    HStack(spacing: 4) { ForEach(1...5, id: \.self) { i in Capsule().fill(i <= o.r ? Theme.accent : Theme.bg2).frame(height: 8) } }
                        .accessibilityLabel("\(Copy.odds[max(0, min(5, o.r))]), \(o.r) of 5")
                    HStack { Text("Long shot"); Spacer(); Text("Near certain") }.font(.caption2).foregroundStyle(Theme.dim)
                    if let w = o.why { Text(w).font(.footnote).foregroundStyle(Theme.mute) }
                }
            }
            DisclosureGroup("What it would do, and what points each way", isExpanded: $open) {
                VStack(alignment: .leading, spacing: 10) {
                    if let w = pipe.would { Text(w).font(.subheadline) }
                    if let p = pipe.pro, !p.isEmpty { bullets("Points toward yes", p) }
                    if let c = pipe.con, !c.isEmpty { bullets("Points toward no", c) }
                    ForEach(pipe.srcs ?? [], id: \.self) { s in if s.count > 1 { SourceLink(title: s[0], url: s[1]) } }
                }.padding(.top, 8)
            }
            .font(.subheadline.weight(.semibold)).tint(Theme.accent)
        }
        .card()
    }
    func bullets(_ t: String, _ xs: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(t).font(.subheadline.weight(.bold))
            ForEach(xs, id: \.self) { Text("• " + $0).font(.subheadline).foregroundStyle(Theme.mute) }
        }
    }
}

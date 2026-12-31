import SwiftUI

/// The morning brief: what's new since your last visit and the five things that matter most today.
struct BriefView: View {
    @Environment(FeedStore.self) private var store
    @Environment(UserStore.self) private var user
    @Environment(PlusStore.self) private var plus
    @Binding var showMe: Bool
    @State private var newIDs: [String]? = nil

    var body: some View {
        let place = Place(user: user, feed: store.feed, stateName: store.stateName)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Masthead(title: "Your brief")
                Text("What changed from \(place.city.isEmpty ? place.state : place.city) to the world.\(user.streak > 1 ? " You’ve checked in \(user.streak) days in a row." : "")")
                    .font(.subheadline).foregroundStyle(Theme.mute).padding(.top, 10)

                let fresh = (newIDs ?? []).compactMap { store.item($0) }.sorted { score($0) > score($1) }
                SectionTitle(title: "New since your last visit", sub: fresh.isEmpty ? nil : "\(fresh.count) new")
                if fresh.isEmpty { EmptyNote(text: "You’re caught up. Anything added after now shows here next time you open Not The News.") }
                ForEach(fresh.prefix(8)) { ItemRow(item: $0) }

                SectionTitle(title: "The five that matter most today", sub: "Free")
                ForEach(top(place).prefix(5)) { ItemRow(item: $0) }

                if plus.isPlus { rest(place) }
                else {
                    SectionTitle(title: "The rest of your brief", sub: "Plus")
                    LockBox(title: "Every level in two lines, this week’s deadlines, and the top Viral check and Debunked stories",
                            detail: "Plus adds the full brief, the property tax projector, Bill X-ray, Before the meeting and your impact report.")
                        .padding(.top, 12)
                }
            }
            .padding(.horizontal, 18).padding(.bottom, 30)
        }
        .screen()
        .refreshable { await store.refresh(force: true) }
        .toolbar { ToolbarItem(placement: .topBarTrailing) { MeButton(showMe: $showMe) } }
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if newIDs == nil {
                let seen = Set(user.seen)
                newIDs = store.feed.items.filter { !seen.contains($0.id) && $0.isVisible() && (!user.goodOnly || $0.isGood) }.map(\.id)
            }
            user.markSeen(store.feed.items.map(\.id))
        }
        .onChange(of: store.feed.asof) { _, _ in
            let seen = Set(user.seen)
            newIDs = (newIDs ?? []) + store.feed.items.filter { !seen.contains($0.id) && $0.isVisible() }.map(\.id)
            user.markSeen(store.feed.items.map(\.id))
        }
    }

    private func score(_ it: Item) -> Double { Double(it.i) * 10 - Double(min(abs(Day.until(it.d)), 60)) / 3 }

    private func top(_ p: Place) -> [Item] {
        store.feed.items.filter { it in
            let n = Day.until(it.d)
            let relevant = it.kind == .c ? n >= 0 : (n >= -14 && n <= 30)
            return it.isVisible() && relevant && p.isHome(it.level) && (!user.goodOnly || it.isGood)
        }
        .sorted { score($0) > score($1) }
    }

    @ViewBuilder private func rest(_ p: Place) -> some View {
        SectionTitle(title: "Every level, in two lines", sub: "Plus")
        ForEach(Level.allCases) { l in
            if let it = store.feed.items.filter({ $0.level == l && $0.isVisible() && p.isHome(l) && abs(Day.until($0.d)) <= 21 }).sorted(by: { $0.i > $1.i || ($0.i == $1.i && abs(Day.until($0.d)) < abs(Day.until($1.d))) }).first {
                VStack(alignment: .leading, spacing: 2) {
                    Kicker(text: p.name(l))
                    ItemRow(item: it, showLevel: false)
                }.padding(.top, 8)
            }
        }
        let deadlines = store.feed.items.filter { $0.kind == .c && (0...7).contains(Day.until($0.d)) }.sorted { $0.d < $1.d }
        if !deadlines.isEmpty {
            SectionTitle(title: "Comment deadlines this week", sub: "\(deadlines.count)")
            ForEach(deadlines) { ItemRow(item: $0) }
        }
        if let v = store.feed.viral?.first {
            SectionTitle(title: "Top Viral check")
            ViralCard(v: v, compact: true).padding(.top, 12)
        }
        if let d = store.feed.debunk?.first {
            SectionTitle(title: "Top Debunked")
            DebunkRow(d: d)
        }
    }
}

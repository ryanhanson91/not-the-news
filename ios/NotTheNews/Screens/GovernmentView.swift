import SwiftUI

/// Five levels, one picker: city, county, state, federal, world.
struct GovernmentView: View {
    @Environment(FeedStore.self) private var store
    @Environment(UserStore.self) private var user
    @Binding var showMe: Bool
    @State private var level: Level = .fed

    var body: some View {
        let place = Place(user: user, feed: store.feed, stateName: store.stateName)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Masthead(title: "Government")
                Picker("Level", selection: $level) {
                    ForEach(Level.allCases) { Text(shortName($0, place)).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.vertical, 12)
                if level == .fed { FederalHub() } else { LevelContent(level: level) }
            }
            .padding(.horizontal, 18).padding(.bottom, 30)
        }
        .screen()
        .refreshable { await store.refresh(force: true) }
        .toolbar { ToolbarItem(placement: .topBarTrailing) { MeButton(showMe: $showMe) } }
        .navigationBarTitleDisplayMode(.inline)
    }

    private func shortName(_ l: Level, _ p: Place) -> String {
        switch l {
        case .city: return p.city.isEmpty ? "City" : String(p.city.prefix(10))
        case .county: return "County"
        case .state: return p.st.isEmpty ? "State" : p.st
        case .fed: return "Federal"
        case .world: return "World"
        }
    }
}

/// Federal: the four lists and the money.
struct FederalHub: View {
    @Environment(FeedStore.self) private var store
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(FederalSection.allCases) { s in
                let xs = store.feed.items.filter { $0.level == .fed && $0.kind == s.kind && $0.isVisible() }
                NavigationLink(value: Route.federal(s)) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack { Text(s.title).font(.head(22)).foregroundStyle(Theme.ink); Spacer(); Text("\(xs.count)").font(.headline).foregroundStyle(Theme.accent); Image(systemName: "chevron.right").foregroundStyle(Theme.dim) }
                        Text(s.lede).font(.subheadline).foregroundStyle(Theme.mute).multilineTextAlignment(.leading)
                    }.padding(.vertical, 14)
                }.buttonStyle(.plain)
                Divider()
            }
            NavigationLink(value: Route.money) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack { Text("Money").font(.head(22)).foregroundStyle(Theme.ink); Spacer(); Image(systemName: "chevron.right").foregroundStyle(Theme.dim) }
                    Text("The national debt, what it costs in interest, who it’s owed to, and federal dollars by state.").font(.subheadline).foregroundStyle(Theme.mute).multilineTextAlignment(.leading)
                }.padding(.vertical, 14)
            }.buttonStyle(.plain)
            let hidden = store.feed.items.filter { $0.level == .fed && $0.hidden != nil && $0.isUpcoming() }.sorted { ($0.hidden ?? 0) > ($1.hidden ?? 0) }.prefix(5)
            if !hidden.isEmpty {
                SectionTitle(title: "Least read, most felt", sub: "Hidden score")
                ForEach(Array(hidden)) { ItemCard(item: $0).padding(.top, 12) }
            }
        }
    }
}

struct LevelView: View {
    let level: Level
    var body: some View {
        ScrollView { LevelContent(level: level).padding(.horizontal, 18).padding(.bottom, 30) }
            .screen()
            .navigationTitle(level.name)
    }
}

/// City, county, state or world: the numbers that matter, what's coming, what was decided.
struct LevelContent: View {
    @Environment(FeedStore.self) private var store
    @Environment(UserStore.self) private var user
    @Environment(PlusStore.self) private var plus
    let level: Level

    var body: some View {
        let place = Place(user: user, feed: store.feed, stateName: store.stateName)
        let home = place.isHome(level)
        VStack(alignment: .leading, spacing: 0) {
            Text(title(place)).font(.head(30, .bold)).padding(.top, 6)
            Text(lede).font(.subheadline).foregroundStyle(Theme.mute).padding(.top, 4)
            if !home {
                Text("Not The News doesn’t cover \(place.name(level)) yet. Coverage grows one place at a time; the snapshot below is \(homeName).")
                    .font(.subheadline).foregroundStyle(Theme.mute).padding(12).background(Theme.bg2, in: RoundedRectangle(cornerRadius: 10)).padding(.top, 12)
                Link("Ask for \(place.name(level))", destination: URL(string: AppConfig.supportURL.absoluteString + "#coverage") ?? AppConfig.supportURL)
                    .font(.subheadline.weight(.bold)).padding(.top, 8)
            }
            if let tiles = store.feed.stats?[level.rawValue], !tiles.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                    ForEach(tiles, id: \.self) { t in
                        if t.count >= 3 { StatTile(label: t[0], value: tileValue(t[1]), note: t[2]) }
                    }
                }.padding(.top, 14)
            }
            if level == .city || level == .county, let m = store.feed.meet?.first(where: { $0.b.lowercased().hasPrefix(level == .city ? "city" : "county") }) {
                MeetingCard(m: m, locked: !plus.isPlus).padding(.top, 14)
            }
            let xs = store.feed.items.filter { $0.level == level && (!user.goodOnly || $0.isGood) }
            let next = xs.filter { $0.isUpcoming() }.sorted { $0.d < $1.d }
            let past = xs.filter { !$0.isUpcoming() && $0.isVisible() }.sorted { $0.d > $1.d }
            SectionTitle(title: "Coming up", sub: "\(next.count)")
            if next.isEmpty { EmptyNote(text: "Nothing scheduled yet.") }
            ForEach(next) { ItemCard(item: $0).padding(.top, 12) }
            SectionTitle(title: "Recently decided", sub: "\(past.count)")
            if past.isEmpty { EmptyNote(text: "Nothing recent.") }
            ForEach(past) { ItemCard(item: $0).padding(.top, 12) }
        }
    }

    private var homeName: String {
        switch level { case .state: store.feed.home?.state ?? ""; case .county: store.feed.home?.county ?? ""; default: store.feed.home?.city ?? "" }
    }
    private func title(_ p: Place) -> String { level == .world ? "The world this month" : p.isHome(level) ? p.name(level) : homeName }
    private var lede: String {
        switch level {
        case .world: "Elections and major votes worldwide."
        case .state: "State budget, legislature and agency rules that touch your wallet before anyone campaigns on them."
        case .county: "County boards set your property taxes, run elections and decide roads, jails and public health, usually with almost nobody watching."
        case .city: "Council votes on taxes, fees, zoning and services. The closest government to you, and the least covered."
        case .fed: ""
        }
    }
    private func tileValue(_ v: String) -> String {
        guard v.hasPrefix("DAYS:") else { return v }
        let n = Day.until(String(v.dropFirst(5)))
        return n == 0 ? "Today" : n == 1 ? "Tomorrow" : n < 0 ? "Past" : "In \(n) days"
    }
}

/// Federal list with search, sort and the "For me" filter.
struct FederalView: View {
    @Environment(FeedStore.self) private var store
    @Environment(UserStore.self) private var user
    let section: FederalSection
    @State private var query = ""
    @State private var sort = 0
    @State private var forMe = false

    var body: some View {
        let base = store.feed.items.filter { $0.level == .fed && $0.kind == section.kind && $0.isVisible() && (!user.goodOnly || $0.isGood) }
        let q = query.lowercased()
        let xs = base
            .filter { q.isEmpty || ($0.h + " " + $0.t + " " + $0.a + " " + ($0.s ?? "")).lowercased().contains(q) }
            .filter { it in !forMe || it.g.contains { user.tags.contains($0) } }
            .sorted(by: order)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                Text(section.lede).font(.subheadline).foregroundStyle(Theme.mute)
                HStack {
                    Picker("Sort", selection: $sort) {
                        Text(section == .laws || section == .floor ? "Newest" : "Soonest").tag(0)
                        Text("Least read").tag(1)
                        Text("Affects most").tag(2)
                    }.pickerStyle(.menu)
                    Spacer()
                    ChipToggle(text: "For me", on: forMe) { forMe.toggle() }
                }
                if forMe && user.tags.isEmpty { EmptyNote(text: "Pick what touches your life under You › Profile to use For me.") }
                if xs.isEmpty { EmptyNote(text: "No matches.") }
                ForEach(xs) { ItemCard(item: $0) }
            }
            .padding(.horizontal, 18).padding(.bottom, 30)
        }
        .screen()
        .searchable(text: $query, prompt: "Search rules, agencies, topics")
        .navigationTitle(section.title)
    }

    private func order(_ a: Item, _ b: Item) -> Bool {
        switch sort {
        case 1: return (a.hidden ?? -99) > (b.hidden ?? -99)
        case 2: return a.i != b.i ? a.i > b.i : a.d < b.d
        default: return section == .laws || section == .floor ? a.d > b.d : a.d < b.d
        }
    }
}

/// "Before the meeting": the next council or board meeting and what's on it. Agendas explained are Plus.
struct MeetingCard: View {
    @Environment(FeedStore.self) private var store
    let m: Meeting
    var locked: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Kicker(text: "Before the meeting")
            Text(m.body).font(.head(20)).foregroundStyle(Theme.ink)
            if let n = m.next { Text("Next meeting: \(Day.long(n))").font(.subheadline.weight(.semibold)) }
            else { Text("Next meeting: not posted yet").font(.subheadline.weight(.semibold)) }
            if let note = m.nextNote { Text(note).font(.footnote).foregroundStyle(Theme.dim) }
            if let w = m.watch { Text("Watch: \(w)").font(.footnote).foregroundStyle(Theme.mute) }
            if locked {
                Text("Plus explains each agenda item once it’s posted, with taxes, fees and votes to watch.").font(.footnote).foregroundStyle(Theme.gold)
            } else {
                ForEach(m.agenda ?? [], id: \.self) { a in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack { if a.w == true { Pill(text: "Watch", color: Theme.hot) }; Text(a.h).font(.subheadline.weight(.semibold)) }
                        if let s = a.s { Text(s).font(.footnote).foregroundStyle(Theme.mute) }
                    }
                }
                if (m.agenda ?? []).isEmpty { Text("The agenda isn’t posted yet. It appears here once the board posts it.").font(.footnote).foregroundStyle(Theme.dim) }
                ForEach(m.files ?? [], id: \.self) { f in SourceLink(title: f.h, url: f.u) }
            }
            let refs = (m.refs ?? []).compactMap { store.item($0) }
            if !refs.isEmpty {
                Text("Last meeting\(m.last.map { ", " + Day.short($0) } ?? "")").font(.subheadline.weight(.bold)).padding(.top, 4)
                ForEach(refs) { it in NavigationLink(it.h, value: it).font(.subheadline) }
            }
            SourceLink(title: "Source", url: m.u)
        }
        .card()
    }
}

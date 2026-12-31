import SwiftUI

// MARK: Navigation

/// Every tab's stack opens items and members the same way.
struct Destinations: ViewModifier {
    func body(content: Content) -> some View {
        content
            .navigationDestination(for: Item.self) { ItemDetailView(item: $0) }
            .navigationDestination(for: Member.self) { MemberView(member: $0) }
            .navigationDestination(for: Route.self) { r in
                switch r {
                case .level(let l): LevelView(level: l)
                case .federal(let s): FederalView(section: s)
                case .money: MoneyView()
                case .plus: PlusView()
                case .archive: ArchiveView()
                case .watchlist: WatchlistView()
                case .tax: TaxProjectorView()
                case .impact: ImpactReportView()
                case .meetings: MeetingsView()
                case .upcomingMembers: UpcomingMembersView()
                }
            }
    }
}
enum Route: Hashable { case level(Level), federal(FederalSection), money, plus, archive, watchlist, tax, impact, meetings, upcomingMembers }
extension View { func destinations() -> some View { modifier(Destinations()) } }

enum FederalSection: String, CaseIterable, Identifiable, Hashable {
    case speak, effect, laws, floor
    var id: String { rawValue }
    var title: String { ["speak": "Speak up", "effect": "Taking effect", "laws": "New laws", "floor": "On the floor"][rawValue]! }
    var kind: Kind { ["speak": Kind.c, "effect": .e, "laws": .l, "floor": .f][rawValue]! }
    var lede: String {
        switch self {
        case .speak: "Proposed rules where anyone can file an official comment. Agencies must read and respond to substantive comments before finalizing."
        case .effect: "Final rules with effective dates still ahead, flagged significant for their economic or policy effects."
        case .laws: "The most recent public laws. Most pass with little debate."
        case .floor: "Procedural moves decide what gets a vote. A failed rule, a closed rule or a voice vote rarely makes the news."
        }
    }
}

// MARK: Small pieces

struct Kicker: View {
    let text: String
    var color: Color = Theme.accent
    var body: some View { Text(text).font(.kicker()).foregroundStyle(color).textCase(nil) }
}

struct SectionTitle: View {
    let title: String
    var sub: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.head(24)).foregroundStyle(Theme.ink)
                Spacer()
                if let sub { Text(sub).font(.caption.weight(.semibold)).foregroundStyle(Theme.dim) }
            }
            Rectangle().fill(Theme.ink).frame(height: 2)
        }
        .padding(.top, 22)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A newspaper line: level and date, headline, first sentence.
struct ItemRow: View {
    let item: Item
    var showLevel = true
    var body: some View {
        NavigationLink(value: item) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    if showLevel { Kicker(text: item.level.name) }
                    Text(item.whenText()).font(.caption.weight(.semibold)).foregroundStyle(item.kind == .c ? Theme.hot : Theme.dim)
                    if item.isGood { Text("✓ Good news").font(.caption.weight(.bold)).foregroundStyle(Theme.ok) }
                }
                Text(item.h).font(.head(19)).foregroundStyle(Theme.ink).multilineTextAlignment(.leading)
                Text(item.firstSentence).font(.subheadline).foregroundStyle(Theme.mute).lineLimit(3).multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
    }
}

/// The fuller card used in lists: who, when, what, how many it affects versus how many read it.
struct ItemCard: View {
    @Environment(UserStore.self) private var user
    @Environment(FeedStore.self) private var store
    let item: Item
    var body: some View {
        NavigationLink(value: item) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(item.a).font(.caption).foregroundStyle(Theme.dim).lineLimit(1)
                    Spacer()
                    Text(item.whenText()).font(.caption.weight(.bold)).foregroundStyle(item.kind == .c ? Theme.hot : Theme.accent)
                }
                Text(item.h).font(.head(19)).foregroundStyle(Theme.ink).multilineTextAlignment(.leading)
                Text(item.s ?? item.t).font(.subheadline).foregroundStyle(Theme.mute).lineLimit(4).multilineTextAlignment(.leading)
                if item.isGood, let pr = item.pr { Text("✓ Good news · \(pr)").font(.caption.weight(.semibold)).foregroundStyle(Theme.ok) }
                ImpactGauge(item: item)
                let tags = item.g.compactMap { store.feed.tags[$0] }
                if !tags.isEmpty {
                    FlowLayout(spacing: 6) { ForEach(tags, id: \.self) { Text($0).font(.caption2.weight(.semibold)).padding(.horizontal, 8).padding(.vertical, 3).background(Theme.bg2, in: Capsule()).foregroundStyle(Theme.mute) } }
                }
            }
            .card()
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(user.isSaved(item.id) ? "Remove from watchlist" : "Save to watchlist", systemImage: user.isSaved(item.id) ? "bookmark.slash" : "bookmark") { user.toggleSave(item.id) }
            if let u = item.url { ShareLink(item: u, subject: Text(item.h), message: Text(item.h + " — " + item.whenText())) }
        }
    }
}

struct ImpactGauge: View {
    let item: Item
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            bar("Affects", Double(item.i) / 5, Theme.accent)
            if let a = item.attention { bar("Read by", a, Theme.gold) }
            Text(item.v.map { "Affects \(item.reach.lowercased()) · opened \($0.formatted()) times online" } ?? "Affects \(item.reach.lowercased())")
                .font(.caption2).foregroundStyle(Theme.dim)
        }
        .accessibilityElement(children: .combine)
    }
    func bar(_ label: String, _ v: Double, _ c: Color) -> some View {
        HStack(spacing: 8) {
            Text(label).font(.caption2.weight(.semibold)).foregroundStyle(Theme.dim).frame(width: 54, alignment: .leading)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.bg2)
                    Capsule().fill(c).frame(width: max(4, g.size.width * v))
                }
            }.frame(height: 6)
        }
    }
}

/// A left-to-right line with marks (members, party averages, the median).
struct LRMeter: View {
    struct Mark: Identifiable { let id = UUID(); let x: Double; let label: String; var small = false; var party: String? = nil }
    let marks: [Mark]
    var range: Double = 1
    var showScale = true
    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    LinearGradient(colors: [Theme.dem, Color(hex: 0xD9D4C6), Theme.rep], startPoint: .leading, endPoint: .trailing)
                        .frame(height: 8).clipShape(Capsule()).frame(maxHeight: .infinity)
                    ForEach(marks) { m in
                        let p = max(0.01, min(0.99, (m.x + range) / (2 * range)))
                        Circle()
                            .fill(m.small ? Theme.ink.opacity(0.6) : Theme.card)
                            .overlay(Circle().stroke(m.party.map(Theme.party) ?? Theme.ink, lineWidth: m.small ? 0 : 3))
                            .frame(width: m.small ? 8 : 18, height: m.small ? 8 : 18)
                            .position(x: g.size.width * p, y: g.size.height / 2)
                    }
                }
            }
            .frame(height: 22)
            if showScale {
                HStack { Text("Left"); Spacer(); Text("Center"); Spacer(); Text("Right") }.font(.caption2.weight(.semibold)).foregroundStyle(Theme.dim)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(marks.filter { !$0.small }.map { "\($0.label): \(Lean.label($0.x / range)) \(Lean.fx($0.x))" }.joined(separator: "; "))
    }
}

struct StatTile: View {
    let label: String, value: String, note: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption).foregroundStyle(Theme.dim)
            Text(value).font(.head(28)).foregroundStyle(Theme.ink).minimumScaleFactor(0.6).lineLimit(1)
            Text(note).font(.caption).foregroundStyle(Theme.mute)
        }
        .card()
    }
}

struct Pill: View {
    let text: String
    var color: Color = Theme.accent
    var body: some View {
        Text(text).font(.caption.weight(.bold)).padding(.horizontal, 10).padding(.vertical, 5)
            .background(color.opacity(0.16), in: Capsule()).foregroundStyle(color)
    }
}

/// Opens a source in Safari. The app never shows web pages itself.
struct SourceLink: View {
    let title: String
    let url: String?
    var body: some View {
        if let s = url, let u = URL(string: s), u.scheme == "https" {
            Link(destination: u) { Label(title, systemImage: "arrow.up.right.square").font(.subheadline.weight(.semibold)) }
                .tint(Theme.accent)
        }
    }
}

/// What a Plus feature would show, with a way in.
struct LockBox: View {
    let title: String
    let detail: String
    var body: some View {
        NavigationLink(value: Route.plus) {
            VStack(alignment: .leading, spacing: 6) {
                Label("Plus", systemImage: "lock.fill").font(.kicker()).foregroundStyle(Theme.gold)
                Text(title).font(.head(18)).foregroundStyle(Theme.ink).multilineTextAlignment(.leading)
                Text(detail).font(.subheadline).foregroundStyle(Theme.mute).multilineTextAlignment(.leading)
                Text("See Plus").font(.subheadline.weight(.bold)).foregroundStyle(Theme.accent)
            }
            .card()
        }
        .buttonStyle(.plain)
    }
}

struct EmptyNote: View {
    let text: String
    var body: some View { Text(text).font(.subheadline).foregroundStyle(Theme.dim).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 18) }
}

struct ChipToggle: View {
    let text: String
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(text).font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14).frame(minHeight: 40)
                .background(on ? Theme.ink : Theme.bg2, in: Capsule())
                .foregroundStyle(on ? Theme.bg : Theme.mute)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Wraps children onto new lines, like text.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, maxX: CGFloat = 0
        for s in subviews {
            let z = s.sizeThatFits(.unspecified)
            if x > 0 && x + z.width > w { x = 0; y += row + spacing; row = 0 }
            x += z.width + spacing; row = max(row, z.height); maxX = max(maxX, x - spacing)
        }
        return CGSize(width: min(maxX, w), height: y + row)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = b.minX, y = b.minY, row: CGFloat = 0
        for s in subviews {
            let z = s.sizeThatFits(.unspecified)
            if x > b.minX && x + z.width > b.maxX { x = b.minX; y += row + spacing; row = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(z))
            x += z.width + spacing; row = max(row, z.height)
        }
    }
}

/// A live estimate between Treasury's daily figures.
struct DebtTicker: View {
    let debt: Debt
    var size: CGFloat = 30
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
            Text(Money.whole(value(at: ctx.date)))
                .font(.system(size: size, weight: .semibold, design: .serif).monospacedDigit())
                .foregroundStyle(Theme.ink)
                .minimumScaleFactor(0.5).lineLimit(1)
        }
        .accessibilityLabel("National debt, estimated now: \(Money.big(value(at: Date())))")
    }
    var rate: Double { (debt.tot - debt.yrAgo) / 365 / 86400 }
    func value(at t: Date) -> Double {
        guard let d = Day.date(debt.date), let start = Day.cal.date(byAdding: .day, value: 1, to: d) else { return debt.tot }
        return debt.tot + rate * max(0, t.timeIntervalSince(start))
    }
}

/// The reader's toolbar: their profile, from every tab.
struct MeButton: View {
    @Binding var showMe: Bool
    var body: some View {
        Button { showMe = true } label: { Image(systemName: "person.crop.circle") }
            .accessibilityLabel("You: profile, watchlist and settings")
    }
}

import SwiftUI

/// First launch: what this is, where you live, what touches your life, and the daily brief.
struct WelcomeView: View {
    @Environment(FeedStore.self) private var store
    @Environment(UserStore.self) private var user
    let done: () -> Void
    @State private var page = 0
    @State private var briefTime = Calendar.current.date(from: DateComponents(hour: 6, minute: 0)) ?? .now

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch page {
                    case 0: intro
                    case 1: placeStep
                    case 2: lifeStep
                    default: briefStep
                    }
                }
                .padding(20)
            }
            .screen()
            .safeAreaInset(edge: .bottom) {
                HStack {
                    if page > 0 { Button("Back") { page -= 1 }.buttonStyle(.bordered) }
                    Spacer()
                    Button(page < 3 ? "Next" : "Start reading") { next() }
                        .buttonStyle(.borderedProminent).tint(Theme.ink).foregroundStyle(Theme.bg)
                }
                .padding(.horizontal, 20).padding(.vertical, 12)
                .background(.bar)
            }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Skip") { finish() } } }
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Not The News").font(.system(size: 34, weight: .black))
            Text("What your government did today, in plain words, with the receipt.").font(.head(26))
            Text("Not The News follows five levels of government, from your city hall to the UN, and tells you what changed: who acted, when, and what it does. No loaded words, no verdicts, and a link to the official record on every line.")
                .foregroundStyle(Theme.mute)
            ForEach(Level.allCases) { l in
                HStack {
                    Text(l.name).font(.headline)
                    Spacer()
                    Text("\(store.feed.items.filter { $0.level == l }.count) items").foregroundStyle(Theme.dim)
                }
                Divider()
            }
            Text("We rate stories, not outlets. Every item says who acted and links to the official source.")
                .font(.footnote).foregroundStyle(Theme.dim)
        }
    }

    private func bind(_ k: ReferenceWritableKeyPath<UserStore, String>) -> Binding<String> {
        Binding(get: { user[keyPath: k] }, set: { user[keyPath: k] = $0 })
    }

    private var placeStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Where do you live?").font(.head(28))
            Text("Your state, county and city shape the State, County and City pages and your brief. Saved only on this phone.").foregroundStyle(Theme.mute)
            Picker("State", selection: bind(\.state)) {
                Text("Choose a state").tag("")
                ForEach(store.feed.stateRows.filter { $0.code.count == 2 }.sorted { $0.name < $1.name }) { s in Text(s.name).tag(s.code) }
            }
            .pickerStyle(.navigationLink)
            TextField("County, e.g. \(store.feed.home?.county ?? "")", text: bind(\.county)).textFieldStyle(.roundedBorder)
            TextField("City or town, e.g. \(store.feed.home?.city ?? "")", text: bind(\.city)).textFieldStyle(.roundedBorder)
        }
    }

    private var lifeStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What touches your life?").font(.head(28))
            Text("Pick anything that applies. Your brief and the “For me” filters use it.").foregroundStyle(Theme.mute)
            FlowLayout(spacing: 8) {
                ForEach(store.feed.tags.keys.sorted { (store.feed.tags[$0] ?? "") < (store.feed.tags[$1] ?? "") }, id: \.self) { k in
                    ChipToggle(text: store.feed.tags[k] ?? k, on: user.tags.contains(k)) { user.toggleTag(k) }
                }
            }
        }
    }

    private var briefStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("A two-minute brief every morning").font(.head(28))
            Text("Get a reminder when your brief is ready, with how much changed since you last looked.").foregroundStyle(Theme.mute)
            DatePicker("Remind me at", selection: $briefTime, displayedComponents: .hourAndMinute)
            Text("You can change or turn this off any time under You › Daily brief.").font(.footnote).foregroundStyle(Theme.dim)
        }
    }

    private func next() {
        if page < 3 { page += 1; return }
        Task {
            if await BriefReminder.requestPermission() {
                let c = Calendar.current.dateComponents([.hour, .minute], from: briefTime)
                user.briefHour = c.hour ?? 6; user.briefMinute = c.minute ?? 0; user.briefOn = true
                let p = Place(user: user, feed: store.feed, stateName: store.stateName)
                await BriefReminder.schedule(hour: user.briefHour, minute: user.briefMinute, newCount: 0, place: p.city.isEmpty ? p.state : p.city)
            }
            finish()
        }
    }

    private func finish() {
        user.markSeen(store.feed.items.map(\.id))
        user.welcomed = true
        done()
    }
}

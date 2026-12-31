import SwiftUI
import StoreKit

/// You: profile, place, interests, the daily brief, watchlist, archive, Plus and its tools.
struct MeView: View {
    @Environment(FeedStore.self) private var store
    @Environment(UserStore.self) private var user
    @Environment(PlusStore.self) private var plus
    @Environment(\.dismiss) private var dismiss
    @State private var briefTime = Date()

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Text(user.name.first.map { String($0).uppercased() } ?? "?")
                        .font(.title.weight(.black)).frame(width: 54, height: 54).background(Theme.band, in: Circle()).foregroundStyle(Theme.onBand)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(user.name.isEmpty ? "Your profile" : "\(user.name)’s profile").font(.headline)
                        Text(user.streak > 1 ? "You’ve checked in \(user.streak) days in a row." : "Check back tomorrow for what changed.").font(.caption).foregroundStyle(Theme.dim)
                    }
                }
                TextField("Your first name (optional)", text: bind(\.name))
            } footer: { Text("Everything here is saved only on this phone.") }

            Section("Where you live") {
                Picker("State", selection: bind(\.state)) {
                    Text(store.feed.home.map { "Not set (\($0.state))" } ?? "Not set").tag("")
                    ForEach(store.feed.stateRows.filter { $0.code.count == 2 }.sorted { $0.name < $1.name }) { Text($0.name).tag($0.code) }
                }
                TextField("County", text: bind(\.county))
                TextField("City or town", text: bind(\.city))
            }

            Section {
                FlowLayout(spacing: 8) {
                    ForEach(tagKeys, id: \.self) { k in
                        ChipToggle(text: store.feed.tags[k] ?? k, on: user.tags.contains(k)) { user.toggleTag(k) }
                    }
                }.padding(.vertical, 6)
            } header: { Text("What touches your life") } footer: { Text("Shapes your brief, your impact report and the “For me” filters.") }

            Section {
                FlowLayout(spacing: 8) {
                    ForEach(Level.allCases) { l in ChipToggle(text: l.name, on: user.levels.contains(l.rawValue)) { user.toggleLevel(l.rawValue) } }
                }.padding(.vertical, 6)
                Toggle("Open on my brief", isOn: Binding(get: { user.startOnBrief }, set: { user.startOnBrief = $0 }))
                Toggle("Good news only", isOn: Binding(get: { user.goodOnly }, set: { user.goodOnly = $0 }))
            } header: { Text("Your front page") } footer: { Text("Pick levels to lead with. None picked means all five.") }

            Section {
                Toggle("Daily brief reminder", isOn: Binding(get: { user.briefOn }, set: { on in Task { await setBrief(on) } }))
                if user.briefOn {
                    DatePicker("Time", selection: $briefTime, displayedComponents: .hourAndMinute)
                        .onChange(of: briefTime) { _, t in
                            let c = Calendar.current.dateComponents([.hour, .minute], from: t)
                            user.briefHour = c.hour ?? 6; user.briefMinute = c.minute ?? 0
                            Task { await setBrief(true) }
                        }
                }
            } header: { Text("Daily brief") } footer: { Text("A notification each morning with how much changed since you last looked.") }

            Section("Saved and past") {
                NavigationLink(value: Route.watchlist) { Label("Watchlist (\(user.saved.count))", systemImage: "bookmark") }
                NavigationLink(value: Route.archive) { Label("Archive (\(store.archive.count) items kept)", systemImage: "archivebox") }
            }

            Section {
                NavigationLink(value: Route.plus) { Label(plus.isPlus ? "Plus is active" : "Not The News Plus", systemImage: "star.circle") }
                NavigationLink(value: Route.tax) { Label("Property tax projector", systemImage: "house") }
                NavigationLink(value: Route.impact) { Label("Your impact report", systemImage: "person.text.rectangle") }
                NavigationLink(value: Route.meetings) { Label("Before the meeting", systemImage: "calendar") }
            } header: { Text("Plus tools") }

            Section("About") {
                Link(destination: AppConfig.webReaderURL) { Label("Read on the web", systemImage: "safari") }
                Link(destination: AppConfig.supportURL) { Label("Support and corrections", systemImage: "questionmark.circle") }
                Link(destination: AppConfig.privacyURL) { Label("Privacy", systemImage: "hand.raised") }
                LabeledContent("Data updated", value: store.feed.asofDate?.formatted(date: .abbreviated, time: .shortened) ?? "–")
                LabeledContent("Version", value: AppConfig.version)
                Text("Not The News describes what governments did, with a link to the official record on every line. It doesn’t endorse parties, candidates or causes. Published by Minimal Style Publishing.")
                    .font(.footnote).foregroundStyle(Theme.dim)
            }
        }
        .navigationTitle("You")
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        .onAppear { briefTime = Calendar.current.date(from: DateComponents(hour: user.briefHour, minute: user.briefMinute)) ?? Date() }
    }

    private var tagKeys: [String] { store.feed.tags.keys.sorted { (store.feed.tags[$0] ?? "") < (store.feed.tags[$1] ?? "") } }

    private func bind(_ k: ReferenceWritableKeyPath<UserStore, String>) -> Binding<String> {
        Binding(get: { user[keyPath: k] }, set: { user[keyPath: k] = $0 })
    }

    private func setBrief(_ on: Bool) async {
        if on {
            guard await BriefReminder.requestPermission() else { user.briefOn = false; return }
            user.briefOn = true
            let p = Place(user: user, feed: store.feed, stateName: store.stateName)
            await BriefReminder.schedule(hour: user.briefHour, minute: user.briefMinute, newCount: 0, place: p.city.isEmpty ? p.state : p.city)
        } else {
            user.briefOn = false
            BriefReminder.cancel()
        }
    }
}

struct WatchlistView: View {
    @Environment(FeedStore.self) private var store
    @Environment(UserStore.self) private var user
    @State private var note: String?
    var body: some View {
        let xs = user.saved.compactMap { store.item($0) }.sorted { $0.d < $1.d }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                Text("Saved on this phone. Add the deadlines and effective dates to your calendar so nothing closes without you knowing.").font(.subheadline).foregroundStyle(Theme.mute)
                if !xs.isEmpty {
                    Button { Task { note = await CalendarAdd.add(xs) } } label: { Label("Add all to calendar", systemImage: "calendar.badge.plus") }
                        .buttonStyle(.borderedProminent).tint(Theme.ink)
                }
                if xs.isEmpty { EmptyNote(text: "Tap the bookmark on any item to track it here.") }
                ForEach(xs) { ItemCard(item: $0) }
            }.padding(.horizontal, 18).padding(.bottom, 30)
        }
        .screen()
        .navigationTitle("Watchlist")
        .alert(note ?? "", isPresented: Binding(get: { note != nil }, set: { if !$0 { note = nil } })) { Button("OK") { note = nil } }
    }
}

/// Every item this phone has ever seen. Nothing is removed.
struct ArchiveView: View {
    @Environment(FeedStore.self) private var store
    @State private var query = ""
    var body: some View {
        let live = Set(store.feed.items.map(\.id))
        let xs = store.archive.search(query, liveIDs: live)
        List {
            Section {
                ForEach(xs.prefix(300)) { e in
                    NavigationLink(value: e.item) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack { Kicker(text: e.item.level.name); Text(Day.short(e.item.d)).font(.caption).foregroundStyle(Theme.dim); if live.contains(e.id) { Pill(text: "Live", color: Theme.ok) } }
                            Text(e.item.h).font(.head(16))
                        }
                    }
                }
            } footer: {
                Text(query.isEmpty ? "Items that have left the live feed. Search to include everything this phone has kept." : "\(xs.count) matches.")
            }
        }
        .listStyle(.plain)
        .searchable(text: $query, prompt: "Search everything kept")
        .navigationTitle("Archive")
    }
}

struct PlusView: View {
    @Environment(PlusStore.self) private var plus
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Go deeper with Plus").font(.head(32, .bold))
                Text("Not The News stays free: every item at every level, each with its source. Plus adds four tools and the full morning brief, and pays for the research. No party money, no investors with an agenda.")
                    .foregroundStyle(Theme.mute)
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(["The full morning brief, every level in two lines", "Property tax projector for your bill", "Bill X-ray: what changes, who gains, who pays", "Before the meeting: local agendas explained", "Your impact report: what matters to your life and town"], id: \.self) {
                        Label($0, systemImage: "checkmark").font(.subheadline)
                    }
                }.card()
                if plus.isPlus {
                    Label("Plus is active on this device. Thank you.", systemImage: "star.fill").font(.headline).foregroundStyle(Theme.ok)
                    Link("Manage subscription", destination: URL(string: "https://apps.apple.com/account/subscriptions")!)
                } else if plus.products.isEmpty {
                    Text("Plus isn’t available right now. Check your connection and try again.").font(.subheadline).foregroundStyle(Theme.dim)
                    Button("Try again") { Task { await plus.load() } }
                } else {
                    ForEach(plus.products, id: \.id) { p in
                        Button { Task { await plus.buy(p) } } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.displayName).font(.headline)
                                    Text(p.description).font(.caption).foregroundStyle(Theme.mute)
                                }
                                Spacer()
                                Text(p.displayPrice + (p.subscription?.subscriptionPeriod.unit == .year ? "/yr" : "/mo")).font(.headline)
                            }
                            .padding(16).frame(maxWidth: .infinity)
                            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.ink, lineWidth: p.id == AppConfig.plusYearly ? 2 : 1))
                        }
                        .buttonStyle(.plain)
                        .disabled(plus.busy)
                    }
                    Text("Subscriptions renew automatically until cancelled. Cancel any time in Settings › your name › Subscriptions. Payment is charged to your Apple ID at confirmation.")
                        .font(.caption).foregroundStyle(Theme.dim)
                }
                Button("Restore purchases") { Task { await plus.restore() } }.disabled(plus.busy)
                if let m = plus.message { Text(m).font(.subheadline).foregroundStyle(Theme.accent) }
                HStack(spacing: 16) {
                    Link("Terms of Use", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                    Link("Privacy", destination: AppConfig.privacyURL)
                }.font(.caption)
            }
            .padding(20)
        }
        .screen()
        .navigationTitle("Plus")
        .navigationBarTitleDisplayMode(.inline)
    }
}

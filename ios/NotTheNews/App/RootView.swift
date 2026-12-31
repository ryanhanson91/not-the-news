import SwiftUI

enum Tab: Hashable { case today, brief, gov, congress, checks }

struct RootView: View {
    @Environment(FeedStore.self) private var store
    @Environment(UserStore.self) private var user
    @State private var tab: Tab = .today
    @State private var showMe = false
    @State private var showWelcome = false

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { TodayView(showMe: $showMe).destinations() }
                .tabItem { Label("Today", systemImage: "newspaper") }.tag(Tab.today)
            NavigationStack { BriefView(showMe: $showMe).destinations() }
                .tabItem { Label("Brief", systemImage: "sun.horizon") }.tag(Tab.brief)
                .badge(newCount)
            NavigationStack { GovernmentView(showMe: $showMe).destinations() }
                .tabItem { Label("Government", systemImage: "building.columns") }.tag(Tab.gov)
            NavigationStack { CongressView(showMe: $showMe).destinations() }
                .tabItem { Label("Congress", systemImage: "person.3") }.tag(Tab.congress)
            NavigationStack { ChecksView(showMe: $showMe).destinations() }
                .tabItem { Label("Checks", systemImage: "checkmark.seal") }.tag(Tab.checks)
        }
        .sheet(isPresented: $showMe) { NavigationStack { MeView().destinations() } }
        .fullScreenCover(isPresented: $showWelcome) { WelcomeView { showWelcome = false } }
        .onAppear {
            if !user.welcomed { showWelcome = true }
            else if user.startOnBrief { tab = .brief }
            _ = user.noteVisit()
        }
    }

    private var newCount: Int {
        let seen = Set(user.seen)
        return user.seen.isEmpty ? 0 : store.feed.items.filter { !seen.contains($0.id) && $0.isVisible() }.count
    }
}

/// Shared bits for the top of each tab: masthead line and the refresh state.
struct Masthead: View {
    @Environment(FeedStore.self) private var store
    let title: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.system(size: 30, weight: .black)).foregroundStyle(Theme.ink)
                Spacer()
            }
            HStack(spacing: 6) {
                Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                Text("·")
                if store.isRefreshing { Text("Refreshing…") }
                else if let d = store.feed.asofDate { Text("Updated \(d.formatted(.relative(presentation: .named)))") }
            }
            .font(.caption.weight(.semibold)).foregroundStyle(Theme.dim)
            if let e = store.lastError { Text(e).font(.caption).foregroundStyle(Theme.hot) }
            Rectangle().fill(Theme.ink).frame(height: 3)
        }
    }
}

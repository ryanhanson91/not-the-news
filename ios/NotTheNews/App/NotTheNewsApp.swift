import SwiftUI
import BackgroundTasks

@main
struct NotTheNewsApp: App {
    @State private var store = FeedStore()
    @State private var user = UserStore()
    @State private var plus = PlusStore()
    @State private var introDone = false
    @Environment(\.scenePhase) private var phase

    init() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: AppConfig.refreshTaskID, using: nil) { task in
            guard let task = task as? BGAppRefreshTask else { return }
            BackgroundRefresh.scheduleNext()
            let work = Task { @MainActor in
                let store = FeedStore(), user = UserStore()
                await store.refresh()
                if user.briefOn {
                    let place = Place(user: user, feed: store.feed, stateName: store.stateName)
                    let fresh = Set(user.seen)
                    let n = store.feed.items.filter { !fresh.contains($0.id) && $0.isVisible() }.count
                    await BriefReminder.schedule(hour: user.briefHour, minute: user.briefMinute, newCount: n, place: place.city.isEmpty ? place.state : place.city)
                }
                task.setTaskCompleted(success: true)
            }
            task.expirationHandler = { work.cancel() }
        }
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                RootView()
                    .environment(store)
                    .environment(user)
                    .environment(plus)
                    .tint(Theme.accent)
                if !introDone {
                    MSPIntro { introDone = true }
                        .transition(.opacity)
                        .zIndex(1)
                }
            }
            .animation(.easeOut(duration: 0.35), value: introDone)
        }
        .onChange(of: phase) { _, p in
            if p == .active { Task { await store.refresh() } }
            if p == .background { BackgroundRefresh.scheduleNext() }
        }
    }
}

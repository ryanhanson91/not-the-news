import Foundation
import UserNotifications
import EventKit
import BackgroundTasks

/// The daily brief reminder: a local notification at the reader's chosen time. Its text is refreshed in
/// the background so it says how much is new ("4 new things in Albert Lea and Washington").
enum BriefReminder {
    static let id = "ntn.daily.brief"

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func schedule(hour: Int, minute: Int, newCount: Int, place: String) async {
        let c = UNUserNotificationCenter.current()
        c.removePendingNotificationRequests(withIdentifiers: [id])
        let content = UNMutableNotificationContent()
        content.title = "Your brief is ready"
        content.body = newCount > 0
            ? "\(newCount) new \(newCount == 1 ? "thing" : "things") from \(place.isEmpty ? "your town" : place) to Washington. Two minutes, with the receipts."
            : "What changed from \(place.isEmpty ? "your town" : place) to the world, in plain words."
        content.sound = .default
        content.threadIdentifier = "brief"
        var dc = DateComponents(); dc.hour = hour; dc.minute = minute
        let req = UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: dc, repeats: true))
        try? await c.add(req)
    }

    static func cancel() { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id]) }
}

/// Background refresh: iOS wakes the app now and then to fetch the feed, so the brief is current at open.
enum BackgroundRefresh {
    static func scheduleNext() {
        let r = BGAppRefreshTaskRequest(identifier: AppConfig.refreshTaskID)
        r.earliestBeginDate = Date(timeIntervalSinceNow: 3 * 3600)
        try? BGTaskScheduler.shared.submit(r)
    }
}

/// Adds a deadline or effective date to the reader's calendar. Asks only for permission to add, never to read.
enum CalendarAdd {
    static func add(_ items: [Item]) async -> String {
        let store = EKEventStore()
        let ok: Bool
        if #available(iOS 17.0, *) { ok = (try? await store.requestWriteOnlyAccessToEvents()) ?? false }
        else { ok = (try? await store.requestAccess(to: .event)) ?? false }
        guard ok else { return "Calendar access is off. Turn it on in Settings › Not The News." }
        var n = 0
        for it in items where it.isUpcoming() {
            guard let start = Day.date(it.d) else { continue }
            let e = EKEvent(eventStore: store)
            e.title = (it.kind == .c ? "Comment deadline: " : it.kind == .e ? "Takes effect: " : "") + it.h
            e.isAllDay = true
            e.startDate = start
            e.endDate = Day.cal.date(byAdding: .day, value: 1, to: start)
            e.url = it.url
            e.notes = "\(it.t)\n\(it.u)\n\nFrom Not The News"
            e.calendar = store.defaultCalendarForNewEvents
            if (try? store.save(e, span: .thisEvent)) != nil { n += 1 }
        }
        return n == 0 ? "Nothing upcoming to add." : "Added \(n) \(n == 1 ? "date" : "dates") to your calendar."
    }
}

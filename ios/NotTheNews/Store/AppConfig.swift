import Foundation

enum AppConfig {
    /// The published feed. Set NTNFeedURL in Info.plist (project.yml) to change it without code.
    static var feedURL: URL {
        if let s = Bundle.main.object(forInfoDictionaryKey: "NTNFeedURL") as? String, let u = URL(string: s), u.scheme == "https" { return u }
        return URL(string: "https://notthenews.minimalstylepublishing.com/api/feed.json")!
    }
    static var siteURL: URL { feedURL.deletingLastPathComponent().deletingLastPathComponent() }
    static var archiveURL: URL { siteURL.appendingPathComponent("api/archive/items.json") }
    static var supportURL: URL { siteURL.appendingPathComponent("support.html") }
    static var privacyURL: URL { siteURL.appendingPathComponent("privacy.html") }
    static var webReaderURL: URL { siteURL.appendingPathComponent("app/") }

    static let bundleID = Bundle.main.bundleIdentifier ?? "com.minimalstylepublishing.notthenews"
    static var refreshTaskID: String { bundleID + ".refresh" }
    static let plusMonthly = "com.minimalstylepublishing.notthenews.plus.monthly"
    static let plusYearly = "com.minimalstylepublishing.notthenews.plus.yearly"
    static var plusProducts: [String] { [plusMonthly, plusYearly] }

    static var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(v) (\(b))"
    }
}

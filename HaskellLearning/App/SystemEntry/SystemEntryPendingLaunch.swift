import Foundation

/// Cross-process-safe pending actions for App Intents on iOS 17 (no `OpenURLIntent`).
enum SystemEntryPendingLaunch {
    private static let pocketKey = "haskell.systemEntry.pendingTodayPocket"
    private static let hackageKey = "haskell.systemEntry.pendingHackageQuery"
    private static let hackageFlagKey = "haskell.systemEntry.pendingHackageSearch"

    static func requestTodayPocket() {
        UserDefaults.standard.set(true, forKey: pocketKey)
        NotificationCenter.default.post(name: .systemEntryPendingLaunchChanged, object: nil)
    }

    static func requestHackageSearch(query: String = "") {
        UserDefaults.standard.set(true, forKey: hackageFlagKey)
        UserDefaults.standard.set(query, forKey: hackageKey)
        NotificationCenter.default.post(name: .systemEntryPendingLaunchChanged, object: nil)
    }

    @MainActor
    static func consumeIfNeeded(into store: AppStateStore) {
        if UserDefaults.standard.bool(forKey: pocketKey) {
            UserDefaults.standard.set(false, forKey: pocketKey)
            store.openTodayPocketUnpack(source: "\(SystemEntryLaunchSource.todayPocket)-intent")
        }
        if UserDefaults.standard.bool(forKey: hackageFlagKey) {
            UserDefaults.standard.set(false, forKey: hackageFlagKey)
            let query = UserDefaults.standard.string(forKey: hackageKey) ?? ""
            UserDefaults.standard.removeObject(forKey: hackageKey)
            store.openHackageFunctionSearch(
                query: query,
                source: "\(SystemEntryLaunchSource.hackageSearch)-intent"
            )
        }
    }
}

extension Notification.Name {
    static let systemEntryPendingLaunchChanged = Notification.Name("haskell.systemEntry.pendingLaunchChanged")
}

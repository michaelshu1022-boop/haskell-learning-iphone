import CoreSpotlight
import Foundation
import UniformTypeIdentifiers

/// Indexes a tiny set of system-entry Spotlight items (pocket + function search).
enum SystemEntrySpotlightIndexer {
    private static let domain = "com.michaelshu.haskelllearning.system-entry"

    static func reindex() {
        let pocket = CSSearchableItem(
            uniqueIdentifier: "system-entry.today-pocket",
            domainIdentifier: domain,
            attributeSet: {
                let set = CSSearchableItemAttributeSet(contentType: .item)
                set.title = "今天拆一个"
                set.contentDescription = "打开今日待算小包，不改动学习章节"
                set.keywords = ["口袋", "拆包", "惰性", "thunk", "今日", "日课"]
                return set
            }()
        )

        let search = CSSearchableItem(
            uniqueIdentifier: "system-entry.hackage-search",
            domainIdentifier: domain,
            attributeSet: {
                let set = CSSearchableItemAttributeSet(contentType: .item)
                set.title = "搜索函数"
                set.contentDescription = "在 Hackage 速查里搜索 Haskell 函数"
                set.keywords = ["Hackage", "函数", "搜索", "签名", "map", "fmap"]
                return set
            }()
        )

        CSSearchableIndex.default().indexSearchableItems([pocket, search]) { _ in }
    }

    @MainActor
    static func handleUserActivity(_ activity: NSUserActivity, store: AppStateStore) -> Bool {
        guard activity.activityType == CSSearchableItemActionType,
              let identifier = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String else {
            return false
        }
        switch identifier {
        case "system-entry.today-pocket":
            store.openTodayPocketUnpack(source: "\(SystemEntryLaunchSource.todayPocket)-spotlight")
            return true
        case "system-entry.hackage-search":
            store.openHackageFunctionSearch(source: "\(SystemEntryLaunchSource.hackageSearch)-spotlight")
            return true
        default:
            return false
        }
    }
}

import AppIntents

/// Shortcuts / Siri entry: jump to Hackage function search.
struct SearchHaskellFunctionIntent: AppIntent {
    static let title: LocalizedStringResource = "搜索函数"
    static let description = IntentDescription("在 λ Haskell 的 Hackage 速查里搜索函数签名。")
    static let openAppWhenRun: Bool = true
    static let isDiscoverable: Bool = true

    @Parameter(title: "函数名", description: "可留空，仅打开搜索页")
    var query: String?

    init() {}

    init(query: String?) {
        self.query = query
    }

    func perform() async throws -> some IntentResult {
        let trimmed = query?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        SystemEntryPendingLaunch.requestHackageSearch(query: trimmed)
        return .result()
    }
}

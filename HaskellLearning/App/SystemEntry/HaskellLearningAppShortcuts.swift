import AppIntents

struct HaskellLearningAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenTodayPocketIntent(),
            phrases: [
                "在\(.applicationName)今天拆一个",
                "\(.applicationName)今天拆一个",
                "打开\(.applicationName)今日口袋"
            ],
            shortTitle: "今天拆一个",
            systemImageName: "shippingbox.fill"
        )
        AppShortcut(
            intent: SearchHaskellFunctionIntent(),
            phrases: [
                "在\(.applicationName)搜索函数",
                "\(.applicationName)搜索函数",
                "用\(.applicationName)查函数"
            ],
            shortTitle: "搜索函数",
            systemImageName: "text.magnifyingglass"
        )
    }
}

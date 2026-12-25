import Foundation

// MARK: - Lively Scarf-Wombat Companion Voice (Deterministic, Flicker-Free)

/// Shared personality copy bank for the iPhone Haskell learning companion.
/// Uses deterministic indexing (never `Int.random` in SwiftUI `body`) so copy feels
/// lively, cheeky, and human without flickering across view recomputations.
public enum CompanionVoice {
    public struct FeedbackCopy: Sendable, Equatable {
        public let title: String
        public let subtitle: String
        public let toast: String
        public let badge: String

        public init(title: String, subtitle: String, toast: String, badge: String = "拿下") {
            self.title = title
            self.subtitle = subtitle
            self.toast = toast
            self.badge = badge
        }
    }

    public struct NudgeCopy: Sendable, Equatable {
        public let headline: String
        public let hint: String

        public init(headline: String, hint: String) {
            self.headline = headline
            self.hint = hint
        }
    }

    // MARK: - Deterministic Picker

    private static func stableIndex(_ seed: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        let positive = seed & 0x7FFF_FFFF
        return positive % count
    }

    private static func stableHash(_ key: String) -> Int {
        var hash: UInt64 = 14695981039346656037
        for byte in key.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1099511628211
        }
        return Int(truncatingIfNeeded: hash & 0x7FFF_FFFF)
    }

    public static func pick(_ options: [String], seed: Int) -> String {
        guard !options.isEmpty else { return "" }
        return options[stableIndex(seed, count: options.count)]
    }

    public static func pick(_ options: [String], key: String) -> String {
        pick(options, seed: stableHash(key))
    }

    // MARK: - Today / Daily Lesson

    public static func dailyGreeting(
        streakDays: Int,
        completedSteps: Int,
        totalSteps: Int,
        chapterId: Int
    ) -> String {
        if completedSteps >= totalSteps && totalSteps > 0 {
            return pick([
                "今日三步全通关！围巾袋熊给你鼓掌，脑子又清亮了一截。",
                "收工大吉！今天的 Haskell 小怪兽全被你顺手化简了。",
                "3/3 稳稳落袋！歇口气，或者顺路去复习几张旧卡？"
            ], seed: chapterId + streakDays)
        }
        if completedSteps > 0 {
            return pick([
                "手感正热！已经啃下 \(completedSteps) 步，顺手把剩下的收尾吧。",
                "进度条在发光啦！离今日满贯只差最后 \(max(1, totalSteps - completedSteps)) 步。",
                "半路不溜号，围巾袋熊帮你盯着下一关呢！"
            ], seed: chapterId + completedSteps)
        }
        if streakDays >= 3 {
            return pick([
                "连学 \(streakDays) 天啦！你这函数式肌肉记忆正在起飞。",
                "第 \(streakDays) 天打卡！今天也花几分钟，让大脑顺一下纯函数。"
            ], seed: chapterId + streakDays)
        }
        return pick([
            "围巾系好，开啃！几分钟就能嚼透一个超实用的 Haskell 招式。",
            "别被术语吓到，今天这节咱们用大白话和顺手小练习直接拿下。",
            "哈喽！今天的任务量刚刚好，喝口水的功夫就能闯关成功。"
        ], seed: chapterId)
    }

    public static func dailyPrimaryCTA(completedSteps: Int, totalSteps: Int) -> String {
        if completedSteps <= 0 {
            return "出发！开始今日日课"
        }
        if completedSteps < totalSteps {
            return "接着冲（\(completedSteps)/\(totalSteps)）"
        }
        return "再刷一遍找手感"
    }

    public static func dailyResultTitle(isFullComplete: Bool, streakDays: Int) -> String {
        if isFullComplete {
            return streakDays >= 2 ? "漂亮！连续 \(streakDays) 天通关" : "漂亮！今日日课全拿下"
        }
        return "先记一功！今天又向前拱了一步"
    }

    public static func dailyResultSubtitle(isFullComplete: Bool, chapterNumber: String) -> String {
        if isFullComplete {
            return "第 \(chapterNumber) 章这片知识已经稳稳装进口袋，围巾袋熊为你点个赞！"
        }
        return "一步一个脚印最踏实，回头顺手把剩下的小关卡也收了吧。"
    }

    // MARK: - Quiz & Checkpoint Feedback

    public static func quizSuccess(key: String, context: String) -> FeedbackCopy {
        let titles = [
            "稳！直接命中",
            "漂亮！一眼看穿",
            "丝滑过关！",
            "太准了，类型直觉在线！"
        ]
        let toasts = [
            "稳！这关直接拿下",
            "漂亮，脑子转得比编译器还快",
            "干净利落！解锁下一关",
            "精准命中，围巾袋熊给你加鸡腿"
        ]
        let badges = ["稳过", "秒懂", "拿下", "在线"]
        let idx = stableIndex(stableHash(key), count: titles.count)
        return FeedbackCopy(
            title: titles[idx],
            subtitle: context,
            toast: toasts[idx],
            badge: badges[idx]
        )
    }

    public static func quizMiss(key: String) -> NudgeCopy {
        let pairs: [(String, String)] = [
            ("差一点点！被烟雾弹晃到了", "别慌，再盯紧题干里的关键词和类型方向，马上就能反杀。"),
            ("哎呀，这个选项有点狡猾", "先别急着猜，回想一下咱们刚打过的日常比喻，再挑一次！"),
            ("差点就对了！", "放慢半拍看看输入和输出分别长什么样，点下方「为什么」也能偷看提示。"),
            ("唔，编译器皱了下眉", "没关系，踩一次坑记得最牢——换个思路再来一发！")
        ]
        let idx = stableIndex(stableHash(key), count: pairs.count)
        return NudgeCopy(headline: pairs[idx].0, hint: pairs[idx].1)
    }

    // MARK: - Exercise & Typed Hole Feedback

    public static func exerciseSuccess(key: String, context: String) -> FeedbackCopy {
        let titles = [
            "跑通啦！写得漂亮",
            "丝滑通过！",
            "手感爆棚，直接过关"
        ]
        let toasts = [
            "代码干净利落，验证通过！",
            "漂亮！这手 Haskell 越来越顺了",
            "稳稳过关，继续保持这股劲头！"
        ]
        let idx = stableIndex(stableHash(key), count: titles.count)
        return FeedbackCopy(title: titles[idx], subtitle: context, toast: toasts[idx], badge: "通过")
    }

    public static func typedHoleSuccess(key: String, typeText: String) -> FeedbackCopy {
        let titles = [
            "严丝合缝！类型检查秒过",
            "卡扣完美咬合！",
            "编译器今天对你笑啦"
        ]
        let toasts = [
            "空洞补齐：\(typeText) 严丝合缝！",
            "漂亮！刚好拼出 \(typeText)",
            "类型拼图成功！GHC 竖起大拇指"
        ]
        let idx = stableIndex(stableHash(key), count: titles.count)
        return FeedbackCopy(
            title: titles[idx],
            subtitle: "你填进去的函数刚好对上 `\(typeText)`",
            toast: toasts[idx],
            badge: "拼合"
        )
    }

    public static func typedHoleMiss(key: String) -> NudgeCopy {
        let pairs: [(String, String)] = [
            ("形状差了一丢丢，塞不进这个槽", "看看提示框里空洞要的「输入 → 输出」长啥样，换块拼图试试！"),
            ("编译器拦住啦：类型对不上号", "别慌，先看右边结果想要什么盒子，再倒推需要什么工具。"),
            ("这块拼图有点拧巴", "展开下方一步步线索，像侦探一样顺藤摸瓜就能找到真凶！")
        ]
        let idx = stableIndex(stableHash(key), count: pairs.count)
        return NudgeCopy(headline: pairs[idx].0, hint: pairs[idx].1)
    }

    // MARK: - Reduction Stepper Feedback

    public static func reductionNormalForm(key: String) -> FeedbackCopy {
        let titles = [
            "啪！化简到底啦",
            "抵达最简结果！",
            "拆包完毕，清清爽爽"
        ]
        let subtitles = [
            "表达式已经缩成最终答案（范式），再也没法继续拆了！",
            "所有能算的部分都算干净了，这就是纯函数的最终形态。",
            "一路顺藤摸瓜到终点，围巾袋熊为你撒花！"
        ]
        let toasts = [
            "化简到底！拿到最终结果",
            "抵达最简范式，漂亮！",
            "整条表达式都算干净啦！"
        ]
        let idx = stableIndex(stableHash(key), count: titles.count)
        return FeedbackCopy(title: titles[idx], subtitle: subtitles[idx], toast: toasts[idx], badge: "完成")
    }

    public static func reductionWrongPredict(key: String) -> NudgeCopy {
        let pairs: [(String, String)] = [
            ("嘿，跳步太快啦！", "Haskell 是懒人求值，只先拆最外面亮着红框的那一小块，再瞄一眼～"),
            ("这步还没轮到它上场", "盯着高亮的那一小段，只做这一次替换，别急着把后面的也算完！"),
            ("差半拍！再看看高亮块", "这一步只改亮着的地方，其余部分原封不动抄下来就行。")
        ]
        let idx = stableIndex(stableHash(key), count: pairs.count)
        return NudgeCopy(headline: pairs[idx].0, hint: pairs[idx].1)
    }

    // MARK: - Daily Review & Spaced Repetition

    public static func reviewRememberedToast(nextIntervalDays: Int, key: String) -> String {
        pick([
            "记牢啦！\(nextIntervalDays) 天后再来抽查你",
            "稳稳记住！给你放假 \(nextIntervalDays) 天",
            "脑子真好使！\(nextIntervalDays) 天后再见这张卡"
        ], key: key)
    }

    public static func reviewReinforceToast(key: String) -> String {
        pick([
            "没关系！我把它塞到队尾，待会儿再陪你过一遍",
            "先标个小星星，一会儿再杀个回马枪！",
            "多见两次就熟啦，本轮稍后再翻一次"
        ], key: key)
    }

    public static func reviewAllClearTitle(rememberedCount: Int) -> String {
        rememberedCount > 0 ? "本轮复习清仓啦！" : "记忆库干干净净！"
    }

    public static func reviewAllClearSubtitle(rememberedCount: Int) -> String {
        if rememberedCount > 0 {
            return "刚刷完 \(rememberedCount) 张概念卡，记忆又加固了一层！"
        }
        return "眼下没有到期要抢救的卡片，去精读新章节或随便逛逛图谱吧。"
    }

    // MARK: - Section / Chapter Progress & Empty States

    public static func sectionCheckedToast(key: String) -> String {
        pick([
            "这节拿下！顺手打个勾",
            "又嚼透一小节，舒服！",
            "进度 +1！离通透又近一步"
        ], key: key)
    }

    public static func chapterCompleteToast(chapterNumber: String) -> String {
        "太棒了！第 \(chapterNumber) 章全部小节都通关啦！"
    }

    public static func emptySearchTitle(domain: String) -> String {
        "翻遍了\(domain)，没逮到匹配的"
    }

    public static func emptySearchSubtitle(hint: String) -> String {
        "换个简短关键词或清空筛选试试，\(hint)"
    }
}

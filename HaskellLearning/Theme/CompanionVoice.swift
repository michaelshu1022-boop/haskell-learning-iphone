import Foundation

// MARK: - Lively Scarf-Wombat Companion Voice (Deterministic, Flicker-Free)

/// Shared personality copy bank for the iPhone Haskell learning companion.
/// Uses deterministic indexing (never `Int.random` in SwiftUI `body`) so copy feels
/// lively, cheeky, and human without flickering across view recomputations.
public enum CompanionVoice {
    public struct FeedbackCopy: Sendable, Equatable {
        public let title: String
        public let subtitle: String
    }

    public struct NudgeCopy: Sendable, Equatable {
        public let headline: String
        public let hint: String
    }

    // MARK: - Deterministic Picker

    private static func stableIndex(_ seed: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        let positive = seed & 0x7FFF_FFFF
        return positive % count
    }

    private static func stableHash(_ key: String) -> Int {
        Int(truncatingIfNeeded: StableHash.fnv1a64(key) & 0x7FFF_FFFF)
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

    public static func dailyResultSubtitle(
        isFullComplete: Bool,
        chapterNumber: String,
        readSections: Int,
        totalSections: Int
    ) -> String {
        let progress = "第 \(chapterNumber) 章已读 \(readSections)/\(totalSections) 节"
        return isFullComplete ? "\(progress)。" : "\(progress)，没做完的步骤今天随时可以补。"
    }

    // MARK: - Quiz & Checkpoint Feedback

    /// Shown after a retry as well, so nothing here may claim a first-try hit.
    public static func quizSuccess(key: String) -> String {
        pick([
            "稳！答对了",
            "漂亮，就是它",
            "丝滑过关！",
            "对！这题拿下"
        ], key: key)
    }

    /// The question's own hint carries the reason, so the headline only states the result.
    public static let quizMissTitle = "还不对"

    // MARK: - Exercise & Typed Hole Feedback

    public static func exerciseSuccess(key: String) -> String {
        pick([
            "跑通啦！写得漂亮",
            "丝滑通过！",
            "手感不错，顺利过关"
        ], key: key)
    }

    public static func typedHoleSuccess(key: String) -> String {
        pick([
            "纹样对上了，类型检查通过",
            "类型吻合，可以继续",
            "签名匹配，这题过了"
        ], key: key)
    }

    public static let typedHoleMissTitle = "类型对不上"

    // MARK: - Reduction Stepper Feedback

    public static func reductionNormalForm(key: String) -> FeedbackCopy {
        let titles = [
            "已经化简到底",
            "抵达最简结果",
            "口袋都打开了，结果已定"
        ]
        let subtitles = [
            "表达式已经缩成最终答案（范式），没有还能再算的部分。",
            "所有能算的部分都算干净了，这就是纯函数的最终形态。",
            "需要打开的口袋都打开了，现在拿到的就是最终值。"
        ]
        let idx = stableIndex(stableHash(key), count: titles.count)
        return FeedbackCopy(title: titles[idx], subtitle: subtitles[idx])
    }

    public static func reductionWrongPredict(key: String) -> NudgeCopy {
        // Wrong-answer coaching stays sober: explain the next step, no jokes.
        let pairs: [(String, String)] = [
            ("这一步跳太快了", "惰性求值只先打开最外面高亮的那一小段；其它口袋先别动。"),
            ("还没轮到这一处", "盯着高亮片段，只做这一次替换，不要把后面也一起算完。"),
            ("再核对高亮块", "这一步只改亮着的地方，其余部分保持原样抄下来。")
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
        rememberedCount > 0 ? "本轮复习清仓啦！" : "今天没有到期的卡"
    }

    public static func reviewAllClearSubtitle(rememberedCount: Int) -> String {
        if rememberedCount > 0 {
            return "刚刷完 \(rememberedCount) 张概念卡，记忆又加固了一层！"
        }
        return "学过的概念会变成闪卡，快忘的时候再回到这里。"
    }

    // MARK: - Section / Chapter Progress & Empty States

    public static func sectionCheckedToast(key: String) -> String {
        pick([
            "这节拿下！顺手打个勾",
            "又嚼透一小节，舒服！",
            "进度 +1！离通透又近一步"
        ], key: key)
    }

    public static func emptySearchTitle(domain: String) -> String {
        "翻遍了\(domain)，没逮到匹配的"
    }

    public static func emptySearchSubtitle(hint: String) -> String {
        "换个简短关键词或清空筛选试试，\(hint)"
    }
}

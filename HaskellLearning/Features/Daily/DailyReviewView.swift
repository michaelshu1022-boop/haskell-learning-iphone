import Foundation
import SwiftUI

// MARK: - Review Mode & Session Models

private enum DailyReviewTab: String, CaseIterable, Identifiable, Hashable, Sendable {
    case flashcards
    case checkpoints

    var id: String { rawValue }

    var title: String {
        switch self {
        case .flashcards: return "到期闪卡"
        case .checkpoints: return "待巩固检查点"
        }
    }

    var systemImage: String {
        switch self {
        case .flashcards: return "rectangle.on.rectangle.angled"
        case .checkpoints: return "checkmark.shield"
        }
    }
}

private struct ReviewFlashcardEntry: Identifiable, Hashable, Sendable {
    let instanceId: UUID
    let card: FlashcardItem
    let isRequeuedPass: Bool

    var id: UUID { instanceId }

    init(
        instanceId: UUID = UUID(),
        card: FlashcardItem,
        isRequeuedPass: Bool = false
    ) {
        self.instanceId = instanceId
        self.card = card
        self.isRequeuedPass = isRequeuedPass
    }
}

// MARK: - Daily Review View (Spaced Flashcards + Unmastered Checkpoints)

public struct DailyReviewView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.dismiss) private var dismiss

    public let preferredChapterId: Int?
    public let preferredCardId: String?
    public let onOpenChapterInReader: ((Int) -> Void)?
    public let onDismiss: (() -> Void)?

    // Active mode & hydration state
    @State private var activeTab: DailyReviewTab = .flashcards
    @State private var didInitializeQueues: Bool = false

    // Flashcard session state
    @State private var flashcardQueue: [ReviewFlashcardEntry] = []
    @State private var flashcardIndex: Int = 0
    @State private var isCardFlipped: Bool = false
    @State private var showPromptReferenceOnBack: Bool = false
    @State private var reviewedCardIds: Set<String> = []
    @State private var rememberedCardIds: Set<String> = []
    @State private var requeuedCardIds: Set<String> = []
    @State private var needsReinforceCardIds: Set<String> = []
    @State private var isFlashcardSessionFinished: Bool = false

    // Checkpoint retry session state
    @State private var checkpointQueue: [DailyReviewCheckpointEntry] = []
    @State private var checkpointIndex: Int = 0
    @State private var selectedOptionIndex: Int? = nil
    @State private var wrongAttemptedIndices: Set<Int> = []
    @State private var isCurrentCheckpointSolved: Bool = false
    @State private var solvedCheckpointIdsInSession: Set<String> = []
    @State private var checkpointWrongShakeCount: CGFloat = 0
    @State private var showCheckpointDockExplanation: Bool = false
    @State private var isCheckpointSessionFinished: Bool = false

    // Celebration overlay state
    @State private var celebrationPresented: Bool = false
    @State private var celebrationKind: StudioCelebrationKind = .verification
    @State private var celebrationTitle: String = ""
    @State private var celebrationSubtitle: String? = nil

    // Live Activity lifecycle state
    @State private var didFinishReviewLiveActivity: Bool = false
    @State private var didFinalizeLiveActivityOnClose: Bool = false

    private static let optionLabels: [String] = ["A", "B", "C", "D", "E", "F"]

    public init(
        preferredChapterId: Int? = nil,
        preferredCardId: String? = nil,
        onOpenChapterInReader: ((Int) -> Void)? = nil,
        onDismiss: (() -> Void)? = nil
    ) {
        self.preferredChapterId = preferredChapterId
        self.preferredCardId = preferredCardId
        self.onOpenChapterInReader = onOpenChapterInReader
        self.onDismiss = onDismiss
    }

    private var dailyPrimaryInk: Color {
        Color(hex: 0x3A2400)
    }

    private var normalizedPreferredCardId: String? {
        guard let raw = preferredCardId?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return nil
        }
        return raw
    }

    private var currentFlashcardEntry: ReviewFlashcardEntry? {
        guard !isFlashcardSessionFinished, flashcardQueue.indices.contains(flashcardIndex) else {
            return nil
        }
        return flashcardQueue[flashcardIndex]
    }

    private var currentCheckpointEntry: DailyReviewCheckpointEntry? {
        guard !isCheckpointSessionFinished, checkpointQueue.indices.contains(checkpointIndex) else {
            return nil
        }
        return checkpointQueue[checkpointIndex]
    }

    private var shouldShowModeStrip: Bool {
        !flashcardQueue.isEmpty && !checkpointQueue.isEmpty
    }

    private var headerProgressText: String {
        switch activeTab {
        case .flashcards:
            guard !flashcardQueue.isEmpty else { return "0 / 0" }
            if isFlashcardSessionFinished {
                return "\(flashcardQueue.count) / \(flashcardQueue.count)"
            }
            return "\(min(flashcardIndex + 1, flashcardQueue.count)) / \(flashcardQueue.count)"
        case .checkpoints:
            guard !checkpointQueue.isEmpty else { return "0 / 0" }
            if isCheckpointSessionFinished {
                return "\(checkpointQueue.count) / \(checkpointQueue.count)"
            }
            return "\(min(checkpointIndex + 1, checkpointQueue.count)) / \(checkpointQueue.count)"
        }
    }

    private var isActiveTabCompleted: Bool {
        switch activeTab {
        case .flashcards:
            return isFlashcardSessionFinished || flashcardQueue.isEmpty
        case .checkpoints:
            return isCheckpointSessionFinished || checkpointQueue.isEmpty
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            topNavigationHeader

            if shouldShowModeStrip {
                modeStripBar
            }

            HairlineDivider()

            Group {
                if !repository.isCoreLoaded && !didInitializeQueues {
                    loadingPlaceholder
                } else {
                    switch activeTab {
                    case .flashcards:
                        flashcardsTabBody
                    case .checkpoints:
                        checkpointsTabBody
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(palette.canvas.ignoresSafeArea())
        .studioCelebrationOverlay(
            isPresented: $celebrationPresented,
            kind: celebrationKind,
            title: celebrationTitle,
            subtitle: celebrationSubtitle
        )
        .task {
            if !repository.isCoreLoaded {
                await repository.loadCoreDatasetsIfNeeded()
            }
            initializeQueuesIfNeeded(force: false)
        }
        .onAppear {
            if repository.isCoreLoaded {
                initializeQueuesIfNeeded(force: false)
            }
        }
        .onChange(of: repository.isCoreLoaded) { _, loaded in
            if loaded {
                initializeQueuesIfNeeded(force: false)
            }
        }
        .onChange(of: preferredCardId) { _, _ in
            if repository.isCoreLoaded {
                initializeQueuesIfNeeded(force: true)
            }
        }
        .onChange(of: activeTab) { _, _ in
            if didInitializeQueues && remainingReviewCount > 0 {
                syncReviewLiveActivity()
            }
        }
        .onChange(of: store.liveActivitiesEnabled) { _, enabled in
            if enabled && didInitializeQueues && remainingReviewCount > 0 {
                syncReviewLiveActivity()
            }
        }
        .onDisappear {
            // Keep active Review Live Activity alive when user locks screen or moves app to background!
            // Only finalize here if the session already reached 0 remaining items.
            if didInitializeQueues, totalReviewCount > 0, remainingReviewCount == 0, !didFinishReviewLiveActivity {
                finishReviewLiveActivity()
            }
        }
    }

    // MARK: - Top Navigation Header & Mode Strip

    private var topNavigationHeader: some View {
        HStack(spacing: 12) {
            HStack(spacing: 10) {
                DuolingoTactileIconView(
                    kind: activeTab == .flashcards ? .daily : .reduction,
                    isActive: true,
                    isDark: palette.isDark,
                    size: 30
                )

                VStack(alignment: .leading, spacing: 1) {
                    Text("概念复习")
                        .font(
                            EditorialFonts.scaled(
                                18,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .heavy),
                                design: .serif,
                                scale: fontScale
                            )
                        )
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)

                    Text(activeTab == .flashcards ? "间隔重复闪卡" : "检查点错题巩固")
                        .font(EditorialFonts.scaled(11.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            Text(headerProgressText)
                .font(EditorialFonts.scaledCode(12.5, weight: .bold, scale: fontScale).monospacedDigit())
                .foregroundStyle(isActiveTabCompleted ? palette.verified : palette.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule(style: .continuous)
                        .fill(isActiveTabCompleted ? palette.verifiedTint : palette.accentTint)
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(
                            (isActiveTabCompleted ? palette.verified : palette.accent).opacity(0.28),
                            lineWidth: 0.75
                        )
                )
                .contentTransition(.numericText())
                .accessibilityLabel("复习进度 \(headerProgressText)")
                .accessibilityIdentifier("dailyReviewProgressPill")

            Button {
                StudioHaptics.selection()
                handleDismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(palette.secondaryInk)
                    .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                    .background(
                        Circle()
                            .fill(palette.folio)
                            .overlay(
                                Circle()
                                    .strokeBorder(palette.hairline, lineWidth: 0.75)
                            )
                    )
                    .contentShape(Circle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.92, pressedOpacity: 0.76))
            .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
            .accessibilityLabel("关闭概念复习")
            .accessibilityIdentifier("dailyReviewCloseButton")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(palette.elevatedSurface)
    }

    private var modeStripBar: some View {
        HStack {
            StudioLiquidSegmentedControl(
                options: DailyReviewTab.allCases,
                selection: activeTab,
                style: .fullWidth,
                accessibilityTitle: "概念复习模式",
                title: { $0.title },
                systemImage: { $0.systemImage },
                badge: { tabBadgeText(for: $0) },
                accessibilityId: { "dailyReviewMode-\($0.rawValue)" }
            ) { nextTab in
                guard activeTab != nextTab else { return }
                var instant = Transaction()
                instant.disablesAnimations = true
                withTransaction(instant) {
                    activeTab = nextTab
                }
            }
            .frame(maxWidth: EditorialMetrics.proseFocusedWidth)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
        .background(palette.elevatedSurface)
    }

    private func tabBadgeText(for tab: DailyReviewTab) -> String? {
        switch tab {
        case .flashcards:
            let remaining = isFlashcardSessionFinished ? 0 : max(flashcardQueue.count - flashcardIndex, 0)
            return remaining > 0 ? "\(remaining)" : "完成"
        case .checkpoints:
            let remaining = isCheckpointSessionFinished ? 0 : max(checkpointQueue.count - checkpointIndex, 0)
            return remaining > 0 ? "\(remaining)" : "完成"
        }
    }

    private var loadingPlaceholder: some View {
        EditorialLottieLoadingView(
            title: "围巾袋熊正在给你洗牌…",
            subtitle: "把快忘掉的闪卡和错题排到最前面",
            glyphSize: 78
        )
    }

    // MARK: - Tab 1: Spaced Flashcard Interactive Flip Flow

    @ViewBuilder
    private var flashcardsTabBody: some View {
        if let entry = currentFlashcardEntry {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        flashcardProgressTrack

                        flashcardFolioCard(entry: entry)
                            .id(entry.instanceId)

                        if isCardFlipped {
                            flashcardReaderLinkRow(chapterId: entry.card.chapterId)
                        }
                    }
                    .frame(maxWidth: EditorialMetrics.proseFocusedWidth, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity)
                }

                flashcardBottomFooter(entry: entry)
            }
        } else {
            completionSummaryView(completedTab: .flashcards)
        }
    }

    private var flashcardProgressTrack: some View {
        let total = max(flashcardQueue.count, 1)
        let ratio = min(max(Double(flashcardIndex) / Double(total), 0.0), 1.0)

        return VStack(alignment: .leading, spacing: 6) {
            reviewTactileProgressBar(
                ratio: ratio,
                fill: LinearGradient(
                    colors: [
                        DuolingoTactileIconKind.daily.faceColor,
                        DuolingoTactileIconKind.reduction.faceColor
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                ),
                animationValue: flashcardIndex
            )

            HStack(spacing: 8) {
                Text("本轮已掌握 \(rememberedCardIds.count) 张")
                    .font(EditorialFonts.scaled(12, weight: .medium, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.secondaryInk)
                    .contentTransition(.numericText())

                Spacer(minLength: 4)

                if !needsReinforceCardIds.isEmpty {
                    Text("待再巩固 \(needsReinforceCardIds.count)")
                        .font(EditorialFonts.scaled(12, weight: .medium, scale: fontScale).monospacedDigit())
                        .foregroundStyle(DuolingoTactileIconKind.workshop.foregroundAccent(isDark: palette.isDark))
                        .contentTransition(.numericText())
                }
            }
        }
    }

    private func reviewTactileProgressBar<S: ShapeStyle>(
        ratio: Double,
        fill: S,
        animationValue: Int
    ) -> some View {
        let clamped = min(max(ratio, 0.0), 1.0)
        let visualScale = clamped > 0 ? max(clamped, 0.05) : 0.001

        return ZStack(alignment: .leading) {
            Capsule(style: .continuous)
                .fill(palette.isDark ? Color.white.opacity(0.10) : palette.hairline.opacity(1.25))

            Capsule(style: .continuous)
                .fill(fill)
                .overlay(alignment: .top) {
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(palette.isDark ? 0.28 : 0.40))
                        .frame(height: 3)
                        .padding(.horizontal, 6)
                        .padding(.top, 2)
                }
                .scaleEffect(x: visualScale, y: 1.0, anchor: .leading)
                .opacity(clamped > 0 ? 1.0 : 0.0)
                .animation(
                    EditorialMotion.resolve(
                        .spring(response: 0.42, dampingFraction: 0.78),
                        reduceMotion: reduceMotion
                    ),
                    value: animationValue
                )
        }
        .clipShape(Capsule(style: .continuous))
        .frame(height: 10)
        .accessibilityHidden(true)
    }

    private func flashcardFolioCard(entry: ReviewFlashcardEntry) -> some View {
        let card = entry.card
        let isFromWidget = normalizedPreferredCardId.map {
            card.id.caseInsensitiveCompare($0) == .orderedSame
        } ?? false
        let existingRecord = store.flashcardReviewRecords[card.id]
        let cardBevel: Color = isCardFlipped
            ? palette.verified.opacity(palette.isDark ? 0.34 : 0.22)
            : DuolingoTactileIconKind.daily.lipColor.opacity(palette.isDark ? 0.34 : 0.24)

        return VStack(alignment: .leading, spacing: 16) {
            // Card top metadata strip
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 8) {
                    Text("第 \(String(format: "%02d", card.chapterId)) 章 · \(card.stageLabel)")
                        .font(EditorialFonts.scaled(11.5, weight: .bold, scale: fontScale))
                        .foregroundStyle(DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            Capsule(style: .continuous)
                                .fill(DuolingoTactileIconKind.reader.tintFill(isDark: palette.isDark))
                        )
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    Text(card.category)
                        .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule(style: .continuous)
                                .fill(palette.linen)
                        )
                        .lineLimit(1)
                }

                if isFromWidget || entry.isRequeuedPass || existingRecord != nil {
                    HStack(spacing: 8) {
                        if isFromWidget {
                            HStack(spacing: 4) {
                                Image(systemName: "square.grid.2x2.fill")
                                    .font(.caption2.weight(.bold))
                                    .accessibilityHidden(true)
                                Text("来自桌面小组件")
                                    .font(EditorialFonts.scaled(11, weight: .bold, scale: fontScale))
                            }
                            .foregroundStyle(DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(DuolingoTactileIconKind.daily.tintFill(isDark: palette.isDark))
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(
                                        DuolingoTactileIconKind.daily.lipColor.opacity(0.32),
                                        lineWidth: 0.75
                                    )
                            )
                            .accessibilityIdentifier("dailyReviewWidgetSourcePill")
                        }

                        if entry.isRequeuedPass {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.caption2.weight(.bold))
                                    .accessibilityHidden(true)
                                Text("本轮再巩固")
                                    .font(EditorialFonts.scaled(11, weight: .semibold, scale: fontScale))
                            }
                            .foregroundStyle(DuolingoTactileIconKind.workshop.foregroundAccent(isDark: palette.isDark))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(DuolingoTactileIconKind.workshop.tintFill(isDark: palette.isDark))
                            )
                        }

                        if let record = existingRecord, record.reviewCount > 0 {
                            Text("已复习 \(record.reviewCount) 次 · 间隔 \(record.intervalDays) 天")
                                .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale).monospacedDigit())
                                .foregroundStyle(palette.mutedInk)
                                .lineLimit(1)
                        }
                    }
                }
            }

            // Card Title
            Text(card.frontTitle)
                .font(
                    EditorialFonts.scaled(
                        21,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .heavy),
                        design: .serif,
                        scale: fontScale
                    )
                )
                .foregroundStyle(palette.ink)
                .fixedSize(horizontal: false, vertical: true)

            if !isCardFlipped {
                flashcardFrontFace(card: card)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .opacity.combined(with: .scale(scale: 0.985))
                    )
            } else {
                flashcardBackFace(card: card)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .opacity.combined(with: .move(edge: .bottom))
                    )
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .craftTactileCard(
            palette: palette,
            cornerRadius: StudioRadius.lg,
            bevelColor: cardBevel
        )
    }

    private func flashcardFrontFace(card: FlashcardItem) -> some View {
        let trimmedFrontCode = card.frontCode?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        return VStack(alignment: .leading, spacing: 14) {
            EditorialInlineText(
                card.frontPrompt,
                font: EditorialFonts.readerBody(scale: fontScale),
                color: palette.ink,
                codePointSize: fontScale.codePointSize,
                lineSpacing: fontScale.lineSpacing * 0.72
            )

            if !trimmedFrontCode.isEmpty {
                CodePlateView(
                    code: trimmedFrontCode,
                    languageLabel: "Haskell",
                    showLineNumbers: false
                )
            }

            HStack(spacing: 6) {
                Image(systemName: "hand.tap")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.mutedInk)
                    .accessibilityHidden(true)
                Text("先在脑子里偷偷演一遍，再点下面翻牌揭晓！")
                    .font(EditorialFonts.scaled(12.5, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
            }
            .padding(.top, 4)
        }
    }

    private func flashcardBackFace(card: FlashcardItem) -> some View {
        let trimmedBackCode = card.backCode?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let trimmedIntuition = card.intuitionNote.trimmingCharacters(in: .whitespacesAndNewlines)

        return VStack(alignment: .leading, spacing: 14) {
            // Compact toggle to glance back at the original prompt if desired
            Button {
                StudioHaptics.selection()
                EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                    showPromptReferenceOnBack.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "text.bubble")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.secondaryInk)
                        .accessibilityHidden(true)
                    Text(showPromptReferenceOnBack ? "收起题面" : "再瞄一眼题面")
                        .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                    EditorialDisclosureChevron(isExpanded: showPromptReferenceOnBack, tint: palette.secondaryInk)
                    Spacer(minLength: 0)
                    Text("答案揭晓")
                        .font(EditorialFonts.scaledCode(11, weight: .bold, scale: fontScale))
                        .foregroundStyle(palette.verified)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Capsule(style: .continuous)
                                .fill(palette.verifiedTint)
                        )
                }
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showPromptReferenceOnBack {
                EditorialInlineText(
                    card.frontPrompt,
                    font: EditorialFonts.scaled(14, scale: fontScale),
                    color: palette.secondaryInk,
                    codePointSize: 13,
                    lineSpacing: 3.5
                )
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .fill(palette.canvas)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: 0.75)
                )
            }

            HairlineDivider()

            EditorialInlineText(
                card.backAnswer,
                font: EditorialFonts.readerBody(scale: fontScale),
                color: palette.ink,
                codePointSize: fontScale.codePointSize,
                lineSpacing: fontScale.lineSpacing * 0.72
            )

            if !trimmedBackCode.isEmpty {
                CodePlateView(
                    title: "Haskell 参考代码",
                    code: trimmedBackCode,
                    languageLabel: "Haskell",
                    showLineNumbers: true,
                    railColor: palette.verified
                )
            }

            if !trimmedIntuition.isEmpty {
                calmIntuitionCallout(note: trimmedIntuition)
            }
        }
    }

    private func calmIntuitionCallout(note: String) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(palette.accent)
                .frame(width: 3.5)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Image(systemName: "lightbulb.min")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.accent)
                        .accessibilityHidden(true)
                    Text("一句话抓直觉")
                        .font(
                            EditorialFonts.scaled(
                                12.5,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            )
                        )
                        .foregroundStyle(palette.accent)
                }

                EditorialInlineText(
                    note,
                    font: EditorialFonts.scaled(14, scale: fontScale),
                    color: palette.ink,
                    codePointSize: 13,
                    lineSpacing: 3.5
                )
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(
            ZStack {
                palette.canvas
                palette.accentTint.opacity(palette.isDark ? 0.45 : 0.65)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.accent.opacity(palette.isHighContrast ? 0.55 : 0.22), lineWidth: 0.75)
        )
    }

    @ViewBuilder
    private func flashcardReaderLinkRow(chapterId: Int) -> some View {
        if let onOpenChapterInReader {
            Button {
                StudioHaptics.selection()
                onOpenChapterInReader(chapterId)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "book.pages")
                        .font(.caption.weight(.semibold))
                        .accessibilityHidden(true)
                    Text("去第 \(String(format: "%02d", chapterId)) 章精读")
                        .font(EditorialFonts.scaled(13.5, weight: .semibold, scale: fontScale))
                    Image(systemName: "arrow.up.right")
                        .font(.caption2.weight(.bold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(palette.accent)
                .padding(.horizontal, 12)
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .background(
                    Capsule(style: .continuous)
                        .fill(palette.accentTint.opacity(0.65))
                )
                .contentShape(Capsule(style: .continuous))
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.97, pressedOpacity: 0.85))
            .accessibilityIdentifier("dailyReviewOpenChapter-\(chapterId)")
        }
    }

    private func flashcardBottomFooter(entry: ReviewFlashcardEntry) -> some View {
        let nextIntervalDays = previewNextIntervalDays(for: entry.card.id)
        let secondaryLip = palette.isDark ? Color(hex: 0x263144) : Color(hex: 0xD6D2C9)
        let secondaryFace = palette.isDark ? Color(hex: 0x1A2232) : palette.folio

        return VStack(spacing: 0) {
            HairlineDivider(structural: true)

            Group {
                if !isCardFlipped {
                    Button {
                        StudioHaptics.tap()
                        EditorialMotion.perform(EditorialMotion.cardFlip, reduceMotion: reduceMotion) {
                            isCardFlipped = true
                            showPromptReferenceOnBack = false
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.subheadline.weight(.bold))
                                .accessibilityHidden(true)
                            Text("翻牌看答案")
                                .font(EditorialFonts.scaled(15.5, weight: .bold, scale: fontScale))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(
                        DuolingoTactileButtonStyle(
                            kind: .daily,
                            foregroundColor: dailyPrimaryInk,
                            cornerRadius: 14,
                            lipHeight: 3.5
                        )
                    )
                    .accessibilityIdentifier("dailyReviewFlipButton")
                } else {
                    HStack(spacing: 12) {
                        Button {
                            handleFlashcardReview(entry: entry, remembered: false)
                        } label: {
                            VStack(spacing: 1) {
                                HStack(spacing: 5) {
                                    Image(systemName: "arrow.counterclockwise")
                                        .font(.caption.weight(.bold))
                                        .accessibilityHidden(true)
                                    Text("还差点火候")
                                        .font(EditorialFonts.scaled(14.5, weight: .bold, scale: fontScale))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.84)
                                }
                                Text("稍后再练")
                                    .font(EditorialFonts.scaled(10.5, weight: .medium, scale: fontScale))
                                    .foregroundStyle(palette.secondaryInk)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(
                            DuolingoTactileButtonStyle(
                                faceColor: secondaryFace,
                                lipColor: secondaryLip,
                                foregroundColor: palette.ink,
                                cornerRadius: 14,
                                lipHeight: 3.5
                            )
                        )
                        .accessibilityLabel("还差点火候，稍后再练这张卡片")
                        .accessibilityIdentifier("dailyReviewNeedsReinforceButton")

                        Button {
                            handleFlashcardReview(entry: entry, remembered: true)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark")
                                    .font(.subheadline.weight(.bold))
                                    .accessibilityHidden(true)
                                Text("牢记于心")
                                    .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.84)
                                Text("+\(nextIntervalDays)天")
                                    .font(EditorialFonts.scaledCode(11.5, weight: .bold, scale: fontScale).monospacedDigit())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(
                                        Capsule(style: .continuous)
                                            .fill(Color.white.opacity(0.22))
                                    )
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(
                            DuolingoTactileButtonStyle(
                                kind: .reduction,
                                foregroundColor: .white,
                                cornerRadius: 14,
                                lipHeight: 3.5
                            )
                        )
                        .accessibilityLabel("牢记于心，\(nextIntervalDays) 天后再次复习")
                        .accessibilityIdentifier("dailyReviewMasteredButton")
                    }
                }
            }
            .frame(maxWidth: EditorialMetrics.proseFocusedWidth)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
        }
        .background(palette.elevatedSurface.ignoresSafeArea(edges: .bottom))
    }

    // MARK: - Tab 2: Unmastered Checkpoints Retry Flow

    @ViewBuilder
    private var checkpointsTabBody: some View {
        if let entry = currentCheckpointEntry {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        checkpointProgressTrack

                        checkpointCard(entry: entry)
                            .id(entry.id)

                        flashcardReaderLinkRow(chapterId: entry.chapterId)
                    }
                    .frame(maxWidth: EditorialMetrics.proseFocusedWidth, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity)
                }

                checkpointBottomFooter(entry: entry)
            }
        } else {
            completionSummaryView(completedTab: .checkpoints)
        }
    }

    private var checkpointProgressTrack: some View {
        let total = max(checkpointQueue.count, 1)
        let completedSteps = checkpointIndex + (isCurrentCheckpointSolved ? 1 : 0)
        let ratio = min(max(Double(completedSteps) / Double(total), 0.0), 1.0)

        return VStack(alignment: .leading, spacing: 6) {
            reviewTactileProgressBar(
                ratio: ratio,
                fill: DuolingoTactileIconKind.reduction.faceColor,
                animationValue: completedSteps
            )

            HStack(spacing: 8) {
                Text("本轮已攻克 \(solvedCheckpointIdsInSession.count) 题")
                    .font(EditorialFonts.scaled(12, weight: .medium, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.secondaryInk)
                    .contentTransition(.numericText())

                Spacer(minLength: 4)

                let remainingMistakes = store.unmasteredCheckpointIds.count
                if remainingMistakes > 0 {
                    Text("错题队列剩余 \(remainingMistakes) 题")
                        .font(EditorialFonts.scaled(12, weight: .medium, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.vermilion)
                        .contentTransition(.numericText())
                }
            }
        }
    }

    private func checkpointCard(entry: DailyReviewCheckpointEntry) -> some View {
        let quiz = entry.quiz
        let trimmedCodeCheck = quiz.codeCheck?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let bevelColor: Color? = isCurrentCheckpointSolved
            ? palette.verified.opacity(palette.isDark ? 0.36 : 0.24)
            : nil

        return VStack(alignment: .leading, spacing: 14) {
            // Chapter context + status pill
            HStack(spacing: 8) {
                Text("第 \(entry.chapterNumber) 章 · \(entry.chapterTitle)")
                    .font(EditorialFonts.scaled(11.5, weight: .bold, scale: fontScale))
                    .foregroundStyle(DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(
                        Capsule(style: .continuous)
                            .fill(DuolingoTactileIconKind.reader.tintFill(isDark: palette.isDark))
                    )
                    .lineLimit(1)

                Spacer(minLength: 4)

                if entry.isUnmasteredMistake {
                    Text("待攻克错题")
                        .font(EditorialFonts.scaled(11, weight: .bold, scale: fontScale))
                        .foregroundStyle(palette.vermilion)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule(style: .continuous)
                                .fill(palette.vermilionTint)
                        )
                        .lineLimit(1)
                } else if entry.isUnsolved {
                    Text("章节检查点")
                        .font(EditorialFonts.scaled(11, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule(style: .continuous)
                                .fill(palette.accentTint)
                        )
                        .lineLimit(1)
                } else {
                    Text("经典巩固")
                        .font(EditorialFonts.scaled(11, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.verified)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule(style: .continuous)
                                .fill(palette.verifiedTint)
                        )
                        .lineLimit(1)
                }
            }

            // Question text
            EditorialInlineText(
                quiz.question,
                font: EditorialFonts.scaled(
                    17,
                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                    scale: fontScale
                ),
                color: palette.ink,
                codePointSize: fontScale.codePointSize,
                lineSpacing: 4
            )

            if !trimmedCodeCheck.isEmpty {
                CodePlateView(
                    code: trimmedCodeCheck,
                    languageLabel: "Haskell",
                    showLineNumbers: false
                )
            }

            // Tappable 44pt+ option cards
            VStack(spacing: 10) {
                ForEach(Array(quiz.options.enumerated()), id: \.offset) { idx, optionText in
                    checkpointOptionRow(
                        entry: entry,
                        optionIndex: idx,
                        optionText: optionText
                    )
                }
            }
            .modifier(EditorialShakeEffect(animatableData: checkpointWrongShakeCount))
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .craftTactileCard(
            palette: palette,
            cornerRadius: StudioRadius.lg,
            bevelColor: bevelColor
        )
    }

    private func checkpointOptionRow(
        entry: DailyReviewCheckpointEntry,
        optionIndex: Int,
        optionText: String
    ) -> some View {
        let quiz = entry.quiz
        let isSelected = selectedOptionIndex == optionIndex
        let isCorrectOption = optionIndex == quiz.correctIndex
        let wasRuledOut = wrongAttemptedIndices.contains(optionIndex)

        let borderColor: Color = {
            if isSelected && isCorrectOption {
                return palette.verified
            }
            if isSelected || wasRuledOut {
                return palette.vermilion.opacity(isSelected ? 1.0 : 0.45)
            }
            return palette.hairline
        }()

        let fillColor: Color = {
            if isSelected && isCorrectOption {
                return palette.verifiedTint
            }
            if isSelected {
                return palette.vermilionTint
            }
            if wasRuledOut {
                return palette.vermilionTint.opacity(0.45)
            }
            return palette.canvas
        }()

        let badgeInk: Color = {
            if isSelected && isCorrectOption { return palette.verified }
            if isSelected || wasRuledOut { return palette.vermilion }
            return palette.secondaryInk
        }()

        let labelChar = optionIndex < Self.optionLabels.count
            ? Self.optionLabels[optionIndex]
            : "\(optionIndex + 1)"

        return Button {
            handleCheckpointSelection(optionIndex, for: entry)
        } label: {
            HStack(alignment: .top, spacing: 11) {
                ZStack {
                    Circle()
                        .fill(palette.folio)
                        .overlay(
                            Circle()
                                .strokeBorder(borderColor, lineWidth: isSelected ? 1.4 : 1.0)
                        )

                    if isSelected && isCorrectOption {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(palette.verified)
                    } else if isSelected || wasRuledOut {
                        Image(systemName: "xmark")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(palette.vermilion)
                    } else {
                        Text(labelChar)
                            .font(EditorialFonts.scaledCode(12, weight: .bold, scale: fontScale))
                            .foregroundStyle(badgeInk)
                    }
                }
                .frame(width: 26, height: 26)
                .padding(.top, 1)

                EditorialInlineText(
                    optionText,
                    font: EditorialFonts.scaled(14.5, scale: fontScale),
                    color: (wasRuledOut && !isSelected) ? palette.secondaryInk : palette.ink,
                    codePointSize: 13.5,
                    lineSpacing: 3
                )
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(fillColor)
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .strokeBorder(borderColor, lineWidth: isSelected ? 1.35 : 0.75)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.92))
        .disabled(isCurrentCheckpointSolved)
        .accessibilityLabel("选项 \(labelChar)：\(optionText)")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityIdentifier("dailyReviewCheckpointOption-\(optionIndex)")
    }

    private func checkpointBottomFooter(entry: DailyReviewCheckpointEntry) -> some View {
        let quiz = entry.quiz
        let isLast = checkpointIndex + 1 >= checkpointQueue.count
        let ctaTitle = isLast ? "收工！完成检查点巩固" : "下一题"
        let hasWrongSelection = selectedOptionIndex != nil && !isCurrentCheckpointSolved
        let dockTint: Color = {
            if isCurrentCheckpointSolved { return palette.verifiedTint }
            if hasWrongSelection { return palette.vermilionTint }
            return Color.clear
        }()
        let topBorderColor: Color = {
            if isCurrentCheckpointSolved { return palette.verified.opacity(0.38) }
            if hasWrongSelection { return palette.vermilion.opacity(0.42) }
            return palette.hairline
        }()
        let trimmedExplanation = quiz.explanation.trimmingCharacters(in: .whitespacesAndNewlines)

        return VStack(spacing: 0) {
            Rectangle()
                .fill(topBorderColor)
                .frame(height: (isCurrentCheckpointSolved || hasWrongSelection) ? 1.5 : 0.75)

            VStack(alignment: .leading, spacing: 10) {
                if isCurrentCheckpointSolved {
                    let feedback = CompanionVoice.quizSuccess(
                        key: quiz.id,
                        context: "这个概念检查点已经稳稳拿下了！"
                    )
                    let needsExpandToggle = trimmedExplanation.count > 36

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .center, spacing: 9) {
                            StudioVerificationLottieBadge(size: 28, isPlaying: !reduceMotion)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(feedback.title)
                                    .font(EditorialFonts.scaled(14.5, weight: .bold, scale: fontScale))
                                    .foregroundStyle(palette.verified)
                                    .lineLimit(1)

                                if !trimmedExplanation.isEmpty {
                                    EditorialInlineText(
                                        trimmedExplanation,
                                        font: EditorialFonts.scaled(12.5, scale: fontScale),
                                        color: palette.ink,
                                        codePointSize: 12,
                                        lineSpacing: 2.5,
                                        lineLimit: showCheckpointDockExplanation ? nil : 1
                                    )
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        if needsExpandToggle {
                            Button {
                                StudioHaptics.selection()
                                EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                                    showCheckpointDockExplanation.toggle()
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Text(showCheckpointDockExplanation ? "收起完整解析" : "展开完整解析")
                                        .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                                        .foregroundStyle(palette.verified)
                                    EditorialDisclosureChevron(isExpanded: showCheckpointDockExplanation, tint: palette.verified)
                                }
                                .frame(minHeight: 30, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("dailyReviewCheckpointDockExplainToggle")
                        }
                    }
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                } else if let chosen = selectedOptionIndex, hasWrongSelection {
                    let nudge = CompanionVoice.quizMiss(key: "\(quiz.id)-\(chosen)")
                    let hintLine = quiz.hint.trimmingCharacters(in: .whitespacesAndNewlines)
                    let shortNudge = hintLine.isEmpty ? nudge.hint : "提示：\(hintLine)"

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .top, spacing: 9) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(palette.vermilion)
                                .padding(.top, 1)
                                .accessibilityHidden(true)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(nudge.headline)
                                    .font(EditorialFonts.scaled(14.5, weight: .bold, scale: fontScale))
                                    .foregroundStyle(palette.vermilion)
                                    .lineLimit(1)

                                EditorialInlineText(
                                    shortNudge,
                                    font: EditorialFonts.scaled(12.5, scale: fontScale),
                                    color: palette.ink,
                                    codePointSize: 12,
                                    lineSpacing: 2.5,
                                    lineLimit: showCheckpointDockExplanation ? nil : 2
                                )
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        if !trimmedExplanation.isEmpty {
                            Button {
                                StudioHaptics.selection()
                                EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                                    showCheckpointDockExplanation.toggle()
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Text(showCheckpointDockExplanation ? "收起解析" : "为什么？")
                                        .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                                        .foregroundStyle(palette.vermilion)
                                    EditorialDisclosureChevron(isExpanded: showCheckpointDockExplanation, tint: palette.vermilion)
                                }
                                .frame(minHeight: 30, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("dailyReviewCheckpointDockWhyToggle")

                            if showCheckpointDockExplanation {
                                EditorialInlineText(
                                    trimmedExplanation,
                                    font: EditorialFonts.scaled(12.5, scale: fontScale),
                                    color: palette.secondaryInk,
                                    codePointSize: 12,
                                    lineSpacing: 3
                                )
                                .padding(.top, 2)
                            }
                        }
                    }
                    .modifier(EditorialShakeEffect(animatableData: checkpointWrongShakeCount))
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }

                Button {
                    advanceToNextCheckpoint()
                } label: {
                    HStack(spacing: 7) {
                        Text(isCurrentCheckpointSolved ? ctaTitle : "先答对这题再放行")
                            .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                        if isCurrentCheckpointSolved {
                            Image(systemName: isLast ? "checkmark.seal.fill" : "arrow.right")
                                .font(.caption.weight(.bold))
                                .accessibilityHidden(true)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(
                    DuolingoTactileButtonStyle(
                        kind: .reduction,
                        foregroundColor: .white,
                        cornerRadius: 14,
                        lipHeight: 3.5
                    )
                )
                .disabled(!isCurrentCheckpointSolved)
                .accessibilityIdentifier("dailyReviewNextCheckpointButton")
            }
            .frame(maxWidth: EditorialMetrics.proseFocusedWidth)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
        }
        .background {
            ZStack {
                palette.elevatedSurface
                dockTint
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .animation(
            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
            value: isCurrentCheckpointSolved
        )
        .animation(
            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
            value: hasWrongSelection
        )
    }

    // MARK: - Completion Summary State

    private func completionSummaryView(completedTab: DailyReviewTab) -> some View {
        let streakDays = store.currentStudyStreakDays
        let hasOtherUnfinishedTab: Bool = {
            switch completedTab {
            case .flashcards:
                return !checkpointQueue.isEmpty && !isCheckpointSessionFinished
            case .checkpoints:
                return !flashcardQueue.isEmpty && !isFlashcardSessionFinished
            }
        }()
        let remainingSnapshot = store.dailyReviewSnapshot(
            chapters: repository.chapters,
            flashcards: repository.flashcards,
            preferredChapterId: preferredChapterId
        )
        let remainingDueCards = remainingSnapshot.totalDueFlashcardsInScope

        return VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 18) {
                    VStack(spacing: 10) {
                        StudioVerificationLottieBadge(size: 44, isPlaying: !reduceMotion)
                            .padding(.top, 8)

                        Text(
                            completedTab == .flashcards
                                ? CompanionVoice.reviewAllClearTitle(rememberedCount: rememberedCardIds.count)
                                : (solvedCheckpointIdsInSession.isEmpty ? "检查点队列干干净净！" : "错题检查点全拿下啦！")
                        )
                            .font(
                                EditorialFonts.scaled(
                                    23,
                                    weight: .bold,
                                    design: .serif,
                                    scale: fontScale
                                )
                            )
                            .foregroundStyle(palette.ink)
                            .multilineTextAlignment(.center)

                        Text(
                            completedTab == .flashcards
                                ? CompanionVoice.reviewAllClearSubtitle(rememberedCount: rememberedCardIds.count)
                                : (
                                    solvedCheckpointIdsInSession.isEmpty
                                        ? "眼下没有卡壳的检查点，去精读新章节或刷几张闪卡吧。"
                                        : "刚攻克 \(solvedCheckpointIdsInSession.count) 道检查点，它们都乖乖同步回精读章节啦！"
                                )
                        )
                        .font(EditorialFonts.scaledFootnote(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)

                        // Calm continuous study continuity pill (Zero XP / Zero Leagues)
                        HStack(spacing: 6) {
                            Image(systemName: "flame.fill")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark))
                                .accessibilityHidden(true)
                            Text(streakDays > 0 ? "连续打卡 \(streakDays) 天" : "今天开启第 1 天")
                                .font(EditorialFonts.scaled(13, weight: .bold, scale: fontScale).monospacedDigit())
                                .foregroundStyle(DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule(style: .continuous)
                                .fill(DuolingoTactileIconKind.daily.tintFill(isDark: palette.isDark))
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(DuolingoTactileIconKind.daily.lipColor.opacity(0.32), lineWidth: 0.75)
                        )
                        .padding(.top, 2)
                        .accessibilityIdentifier("dailyReviewStreakPill")
                    }

                    // Reviewed summary metrics card
                    VStack(alignment: .leading, spacing: 12) {
                        Text("本轮刷卡战果")
                            .font(
                                EditorialFonts.scaled(
                                    13,
                                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                    scale: fontScale
                                )
                            )
                            .foregroundStyle(palette.secondaryInk)

                        HStack(spacing: 12) {
                            summaryMetricTile(
                                value: "\(rememberedCardIds.count)",
                                label: "已掌握闪卡",
                                tint: palette.verified,
                                fill: palette.verifiedTint
                            )

                            summaryMetricTile(
                                value: "\(solvedCheckpointIdsInSession.count)",
                                label: "攻克检查点",
                                tint: palette.accent,
                                fill: palette.accentTint
                            )
                        }

                        if !needsReinforceCardIds.isEmpty {
                            HairlineDivider()

                            HStack(spacing: 8) {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(DuolingoTactileIconKind.workshop.foregroundAccent(isDark: palette.isDark))
                                    .accessibilityHidden(true)
                                Text("另有 \(needsReinforceCardIds.count) 张卡先留在待巩固小本本里，随时点进来再练一遍！")
                                    .font(EditorialFonts.scaled(13, scale: fontScale))
                                    .foregroundStyle(palette.secondaryInk)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .craftTactileCard(
                        palette: palette,
                        cornerRadius: StudioRadius.md,
                        bevelColor: palette.verified.opacity(palette.isDark ? 0.34 : 0.22)
                    )

                    if hasOtherUnfinishedTab {
                        Button {
                            StudioHaptics.selection()
                            var instant = Transaction()
                            instant.disablesAnimations = true
                            withTransaction(instant) {
                                activeTab = completedTab == .flashcards ? .checkpoints : .flashcards
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(
                                    systemName: completedTab == .flashcards
                                        ? DailyReviewTab.checkpoints.systemImage
                                        : DailyReviewTab.flashcards.systemImage
                                )
                                .font(.subheadline.weight(.semibold))
                                .accessibilityHidden(true)
                                Text(
                                    completedTab == .flashcards
                                        ? "顺手把检查点也清了（\(max(checkpointQueue.count - checkpointIndex, 0)) 题）"
                                        : "顺手把到期闪卡也刷了（\(max(flashcardQueue.count - flashcardIndex, 0)) 张）"
                                )
                                .font(EditorialFonts.scaled(14.5, weight: .semibold, scale: fontScale))
                            }
                            .foregroundStyle(palette.accent)
                            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                            .background(
                                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                                    .fill(palette.accentTint.opacity(0.75))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                                            .strokeBorder(palette.accent.opacity(0.28), lineWidth: 0.75)
                                    )
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.98, pressedOpacity: 0.88))
                    }

                    if completedTab == .flashcards && remainingDueCards > 0 {
                        Button {
                            StudioHaptics.selection()
                            reloadFlashcardDeck(voluntaryBonus: false)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "arrow.clockwise")
                                    .font(.caption.weight(.bold))
                                    .accessibilityHidden(true)
                                Text("手感正热，再刷一轮到期卡（剩 \(remainingDueCards) 张）")
                                    .font(EditorialFonts.scaled(13.5, weight: .medium, scale: fontScale))
                            }
                            .foregroundStyle(palette.secondaryInk)
                            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    } else if completedTab == .flashcards && !repository.flashcards.isEmpty {
                        Button {
                            StudioHaptics.selection()
                            reloadFlashcardDeck(voluntaryBonus: true)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "sparkles")
                                    .font(.caption.weight(.bold))
                                    .accessibilityHidden(true)
                                Text("意犹未尽？随便抽几张旧卡热热身")
                                    .font(EditorialFonts.scaled(13.5, weight: .medium, scale: fontScale))
                            }
                            .foregroundStyle(palette.secondaryInk)
                            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: EditorialMetrics.proseFocusedWidth)
                .padding(.horizontal, 16)
                .padding(.vertical, 20)
                .frame(maxWidth: .infinity)
            }

            // Pinned completion CTA
            VStack(spacing: 0) {
                HairlineDivider(structural: true)

                Button {
                    StudioHaptics.impact()
                    handleDismiss()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.subheadline.weight(.bold))
                            .accessibilityHidden(true)
                        Text("收工！返回今日日课")
                            .font(EditorialFonts.scaled(15.5, weight: .bold, scale: fontScale))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(
                    DuolingoTactileButtonStyle(
                        kind: .daily,
                        foregroundColor: dailyPrimaryInk,
                        cornerRadius: 14,
                        lipHeight: 3.5
                    )
                )
                .frame(maxWidth: EditorialMetrics.proseFocusedWidth)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("dailyReviewFinishButton")
            }
            .background(palette.elevatedSurface.ignoresSafeArea(edges: .bottom))
        }
    }

    private func summaryMetricTile(
        value: String,
        label: String,
        tint: Color,
        fill: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(EditorialFonts.scaled(24, weight: .bold, design: .serif, scale: fontScale).monospacedDigit())
                .foregroundStyle(tint)
            Text(label)
                .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.secondaryInk)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(fill.opacity(palette.isDark ? 0.55 : 0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(tint.opacity(0.24), lineWidth: 0.75)
        )
    }

    // MARK: - Queue Construction & Review Actions

    private func initializeQueuesIfNeeded(force: Bool) {
        guard force || !didInitializeQueues else { return }
        guard repository.isCoreLoaded else { return }

        let snapshot = store.dailyReviewSnapshot(
            chapters: repository.chapters,
            flashcards: repository.flashcards,
            preferredChapterId: preferredChapterId,
            preferredCardId: normalizedPreferredCardId,
            flashcardLimit: 8,
            checkpointLimit: 8
        )
        flashcardQueue = snapshot.dueFlashcards.map { ReviewFlashcardEntry(card: $0, isRequeuedPass: false) }
        flashcardIndex = 0
        isCardFlipped = false
        showPromptReferenceOnBack = false
        isFlashcardSessionFinished = snapshot.dueFlashcards.isEmpty

        checkpointQueue = snapshot.dueCheckpoints
        checkpointIndex = 0
        resetCurrentCheckpointInteractionState()
        isCheckpointSessionFinished = snapshot.dueCheckpoints.isEmpty

        if normalizedPreferredCardId != nil {
            activeTab = .flashcards
        } else if !snapshot.dueFlashcards.isEmpty {
            activeTab = .flashcards
        } else if !snapshot.dueCheckpoints.isEmpty {
            activeTab = .checkpoints
        } else {
            activeTab = .flashcards
        }

        didInitializeQueues = true
        didFinishReviewLiveActivity = false
        didFinalizeLiveActivityOnClose = false
        syncReviewLiveActivity()
    }

    private func reloadFlashcardDeck(voluntaryBonus: Bool = false) {
        let nextCards: [FlashcardItem]
        if voluntaryBonus {
            nextCards = store.voluntaryRefresherFlashcards(
                from: repository.flashcards,
                preferredChapterId: preferredChapterId,
                limit: 8
            )
        } else {
            nextCards = store.dailyReviewSnapshot(
                chapters: repository.chapters,
                flashcards: repository.flashcards,
                preferredChapterId: preferredChapterId,
                preferredCardId: nil,
                flashcardLimit: 8,
                checkpointLimit: 8
            ).dueFlashcards
        }
        flashcardQueue = nextCards.map { ReviewFlashcardEntry(card: $0, isRequeuedPass: false) }
        flashcardIndex = 0
        isCardFlipped = false
        showPromptReferenceOnBack = false
        requeuedCardIds.removeAll()
        isFlashcardSessionFinished = nextCards.isEmpty
        didFinishReviewLiveActivity = false
        didFinalizeLiveActivityOnClose = false
        syncReviewLiveActivity()
    }

    private func previewNextIntervalDays(for cardId: String) -> Int {
        guard let existing = store.flashcardReviewRecords[cardId], existing.lastRemembered else {
            return 1
        }
        switch existing.intervalDays {
        case ..<1: return 1
        case 1..<3: return 3
        case 3..<7: return 7
        default: return 14
        }
    }

    private func handleFlashcardReview(entry: ReviewFlashcardEntry, remembered: Bool) {
        let card = entry.card
        let expectedNextInterval = previewNextIntervalDays(for: card.id)

        store.recordFlashcardReview(cardId: card.id, remembered: remembered)
        reviewedCardIds.insert(card.id)

        if remembered {
            StudioHaptics.success()
            rememberedCardIds.insert(card.id)
            needsReinforceCardIds.remove(card.id)
            store.showHud(
                icon: "checkmark.circle.fill",
                message: CompanionVoice.reviewRememberedToast(
                    nextIntervalDays: expectedNextInterval,
                    key: card.id
                ),
                badge: "+\(expectedNextInterval)天",
                tone: .jade
            )
        } else {
            StudioHaptics.selection()
            needsReinforceCardIds.insert(card.id)
            let hasMoreCardsAhead = flashcardIndex + 1 < flashcardQueue.count
            if hasMoreCardsAhead && requeuedCardIds.insert(card.id).inserted {
                flashcardQueue.append(
                    ReviewFlashcardEntry(card: card, isRequeuedPass: true)
                )
                store.showHud(
                    icon: "arrow.triangle.2.circlepath",
                    message: CompanionVoice.reviewReinforceToast(key: card.id),
                    badge: "稍后再练",
                    tone: .accent
                )
            } else {
                store.showHud(
                    icon: "bookmark.fill",
                    message: CompanionVoice.reviewReinforceToast(key: "\(card.id)-tail"),
                    badge: "待巩固",
                    tone: .accent
                )
            }
        }

        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            isCardFlipped = false
            showPromptReferenceOnBack = false
            if flashcardIndex + 1 < flashcardQueue.count {
                flashcardIndex += 1
            } else {
                isFlashcardSessionFinished = true
            }
        }

        if isFlashcardSessionFinished {
            triggerCelebration(
                kind: .verification,
                title: CompanionVoice.reviewAllClearTitle(rememberedCount: rememberedCardIds.count),
                subtitle: CompanionVoice.reviewAllClearSubtitle(rememberedCount: rememberedCardIds.count)
            )
        }

        syncReviewLiveActivity()
    }

    private func handleCheckpointSelection(_ optionIndex: Int, for entry: DailyReviewCheckpointEntry) {
        guard !isCurrentCheckpointSolved else { return }
        let quiz = entry.quiz
        let isCorrect = optionIndex == quiz.correctIndex

        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            selectedOptionIndex = optionIndex
            showCheckpointDockExplanation = false
        }

        if isCorrect {
            store.recordQuizAnswer(optionIndex, for: quiz.id, isCorrect: true)
            store.markCheckpointSolved(quiz.id)
            solvedCheckpointIdsInSession.insert(quiz.id)

            StudioHaptics.success()
            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                isCurrentCheckpointSolved = true
            }

            let feedback = CompanionVoice.quizSuccess(
                key: quiz.id,
                context: "第 \(entry.chapterNumber) 章检查点已拿下"
            )
            triggerCelebration(
                kind: .verification,
                title: feedback.title,
                subtitle: feedback.subtitle
            )
            store.showHud(
                icon: "checkmark.circle.fill",
                message: feedback.toast,
                badge: "第 \(entry.chapterNumber) 章",
                tone: .jade
            )
            syncReviewLiveActivity()
        } else {
            store.recordQuizAnswer(optionIndex, for: quiz.id, isCorrect: false)
            wrongAttemptedIndices.insert(optionIndex)
            StudioHaptics.softError()
            if !reduceMotion {
                withAnimation(EditorialMotion.gentleShake) {
                    checkpointWrongShakeCount += 1
                }
            }
        }
    }

    private func advanceToNextCheckpoint() {
        guard isCurrentCheckpointSolved else { return }
        StudioHaptics.impact()
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            if checkpointIndex + 1 < checkpointQueue.count {
                checkpointIndex += 1
                resetCurrentCheckpointInteractionState()
            } else {
                isCheckpointSessionFinished = true
            }
        }
        syncReviewLiveActivity()
    }

    // MARK: - Review Live Activity Lifecycle (Strict Mutual Exclusion)

    private var totalReviewCount: Int {
        flashcardQueue.count + checkpointQueue.count
    }

    private var remainingFlashcardCount: Int {
        isFlashcardSessionFinished ? 0 : max(flashcardQueue.count - flashcardIndex, 0)
    }

    private var remainingCheckpointCount: Int {
        guard !isCheckpointSessionFinished else { return 0 }
        let solvedCurrentOffset = isCurrentCheckpointSolved ? 1 : 0
        return max(checkpointQueue.count - checkpointIndex - solvedCurrentOffset, 0)
    }

    private var remainingReviewCount: Int {
        remainingFlashcardCount + remainingCheckpointCount
    }

    private var reviewedItemsCount: Int {
        max(totalReviewCount - remainingReviewCount, 0)
    }

    private func reviewLiveActivityContext() -> (chapterId: Int, chapterTitle: String, cardTitle: String) {
        if activeTab == .flashcards, let entry = currentFlashcardEntry {
            let chapterId = entry.card.chapterId
            let chapterTitle = repository.chapter(id: chapterId)?.title
                ?? "第 \(String(format: "%02d", chapterId)) 章"
            let title = conciseSingleLineTitle(from: entry.card.frontTitle, fallback: chapterTitle)
            return (chapterId, chapterTitle, title)
        }

        if activeTab == .checkpoints, let entry = currentCheckpointEntry {
            let targetEntry: DailyReviewCheckpointEntry
            if isCurrentCheckpointSolved && checkpointIndex + 1 < checkpointQueue.count {
                targetEntry = checkpointQueue[checkpointIndex + 1]
            } else {
                targetEntry = entry
            }
            let title = conciseSingleLineTitle(
                from: targetEntry.quiz.question,
                fallback: "第 \(targetEntry.chapterNumber) 章检查点"
            )
            return (targetEntry.chapterId, targetEntry.chapterTitle, title)
        }

        if let entry = currentFlashcardEntry {
            let chapterId = entry.card.chapterId
            let chapterTitle = repository.chapter(id: chapterId)?.title
                ?? "第 \(String(format: "%02d", chapterId)) 章"
            let title = conciseSingleLineTitle(from: entry.card.frontTitle, fallback: chapterTitle)
            return (chapterId, chapterTitle, title)
        }

        if let entry = currentCheckpointEntry {
            let targetEntry: DailyReviewCheckpointEntry
            if isCurrentCheckpointSolved && checkpointIndex + 1 < checkpointQueue.count {
                targetEntry = checkpointQueue[checkpointIndex + 1]
            } else {
                targetEntry = entry
            }
            let title = conciseSingleLineTitle(
                from: targetEntry.quiz.question,
                fallback: "第 \(targetEntry.chapterNumber) 章检查点"
            )
            return (targetEntry.chapterId, targetEntry.chapterTitle, title)
        }

        let fallbackChapterId = preferredChapterId
            ?? flashcardQueue.last?.card.chapterId
            ?? checkpointQueue.last?.chapterId
            ?? store.activeChapterId
        let fallbackChapterTitle = repository.chapter(id: fallbackChapterId)?.title ?? "概念复习"
        return (fallbackChapterId, fallbackChapterTitle, "本轮复习清仓啦！")
    }

    private func conciseSingleLineTitle(from raw: String, fallback: String) -> String {
        let stripped = raw
            .replacingOccurrences(of: "```haskell", with: " ")
            .replacingOccurrences(of: "```", with: " ")
            .replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !stripped.isEmpty else { return fallback }
        if stripped.count > 36 {
            return String(stripped.prefix(35)) + "…"
        }
        return stripped
    }

    private func syncReviewLiveActivity() {
        let total = totalReviewCount
        guard didInitializeQueues, total > 0 else { return }

        let remaining = remainingReviewCount
        let reviewed = reviewedItemsCount
        let context = reviewLiveActivityContext()

        if remaining == 0 {
            finishReviewLiveActivity(
                chapterId: context.chapterId,
                chapterTitle: context.chapterTitle,
                reviewedCount: reviewed,
                totalCount: total
            )
            return
        }

        didFinishReviewLiveActivity = false
        StudySessionActivityController.shared.startOrUpdateReviewSession(
            chapterId: context.chapterId,
            chapterTitle: context.chapterTitle,
            remainingCount: remaining,
            reviewedCount: reviewed,
            totalCount: total,
            currentCardTitle: context.cardTitle,
            streakDays: store.currentStudyStreakDays,
            enabled: store.liveActivitiesEnabled
        )
    }

    private func finishReviewLiveActivity(
        chapterId: Int? = nil,
        chapterTitle: String? = nil,
        reviewedCount: Int? = nil,
        totalCount: Int? = nil
    ) {
        guard !didFinishReviewLiveActivity else { return }
        didFinishReviewLiveActivity = true
        let context = reviewLiveActivityContext()
        let resolvedTotal = totalCount ?? totalReviewCount
        let resolvedReviewed = reviewedCount ?? reviewedItemsCount
        StudySessionActivityController.shared.finishReviewSession(
            chapterId: chapterId ?? context.chapterId,
            chapterTitle: chapterTitle ?? context.chapterTitle,
            reviewedCount: resolvedReviewed,
            totalCount: max(resolvedTotal, 1),
            streakDays: store.currentStudyStreakDays,
            enabled: store.liveActivitiesEnabled
        )
    }

    private func finalizeLiveActivityOnClose() {
        guard !didFinalizeLiveActivityOnClose else { return }
        guard didInitializeQueues, totalReviewCount > 0 else { return }
        didFinalizeLiveActivityOnClose = true

        if remainingReviewCount == 0 {
            if !didFinishReviewLiveActivity {
                finishReviewLiveActivity()
            }
        } else {
            StudySessionActivityController.shared.endAllActivities(immediate: true)
        }
    }

    private func resetCurrentCheckpointInteractionState() {
        selectedOptionIndex = nil
        wrongAttemptedIndices = []
        isCurrentCheckpointSolved = false
        checkpointWrongShakeCount = 0
        showCheckpointDockExplanation = false
    }

    private func triggerCelebration(kind: StudioCelebrationKind, title: String, subtitle: String?) {
        celebrationKind = kind
        celebrationTitle = title
        celebrationSubtitle = subtitle
        if celebrationPresented {
            celebrationPresented = false
            Task { @MainActor in
                celebrationPresented = true
            }
        } else {
            celebrationPresented = true
        }
    }

    private func handleDismiss() {
        finalizeLiveActivityOnClose()
        if let onDismiss {
            onDismiss()
        } else {
            dismiss()
        }
    }
}

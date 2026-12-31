import Foundation
import SwiftUI

// MARK: - Review Mode & Session Models

internal enum DailyReviewTab: String, CaseIterable, Identifiable, Hashable, Sendable {
    case flashcards
    case checkpoints

    var id: String { rawValue }

    var title: String {
        switch self {
        case .flashcards: return "到期闪卡"
        case .checkpoints: return "待巩固检查点"
        }
    }

    var compactTitle: String {
        switch self {
        case .flashcards: return "闪卡"
        case .checkpoints: return "检查点"
        }
    }

    var systemImage: String {
        switch self {
        case .flashcards: return "rectangle.on.rectangle.angled"
        case .checkpoints: return "checkmark.shield"
        }
    }
}

internal struct ReviewFlashcardEntry: Identifiable, Hashable, Sendable {
    let instanceId: UUID
    let card: FlashcardItem
    let isRequeuedPass: Bool

    var id: UUID { instanceId }

    internal init(
        instanceId: UUID = UUID(),
        card: FlashcardItem,
        isRequeuedPass: Bool = false
    ) {
        self.instanceId = instanceId
        self.card = card
        self.isRequeuedPass = isRequeuedPass
    }
}

// MARK: - Daily Review Header & Single Colored Queue Track

/// Unified top navigation bar and single colored queue track for Daily Review.
/// - Compact iPhone: ONE crisp top bar (close + concise mode segmented toggle) +
///   ONE sleek `SegmentedStepTrack` replacing 3 layers of duplicated progress/mode labels.
/// - Regular iPad: preserves the fuller editorial header, progress pill, and full-width mode strip,
///   paired with the colored queue track.
struct DailyReviewHeaderView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let activeTab: DailyReviewTab
    let shouldShowModeStrip: Bool
    let headerProgressText: String
    let isActiveTabCompleted: Bool
    let queueStates: [SegmentedStepTrack.SegmentState]
    let trackAccessibilityLabel: String
    let tabBadgeProvider: (DailyReviewTab) -> String?
    let onSelectTab: (DailyReviewTab) -> Void
    let onClose: () -> Void

    internal init(
        activeTab: DailyReviewTab,
        shouldShowModeStrip: Bool,
        headerProgressText: String,
        isActiveTabCompleted: Bool,
        queueStates: [SegmentedStepTrack.SegmentState],
        trackAccessibilityLabel: String,
        tabBadgeProvider: @escaping (DailyReviewTab) -> String?,
        onSelectTab: @escaping (DailyReviewTab) -> Void,
        onClose: @escaping () -> Void
    ) {
        self.activeTab = activeTab
        self.shouldShowModeStrip = shouldShowModeStrip
        self.headerProgressText = headerProgressText
        self.isActiveTabCompleted = isActiveTabCompleted
        self.queueStates = queueStates
        self.trackAccessibilityLabel = trackAccessibilityLabel
        self.tabBadgeProvider = tabBadgeProvider
        self.onSelectTab = onSelectTab
        self.onClose = onClose
    }

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    var body: some View {
        VStack(spacing: 0) {
            if isRegularWidth {
                regularHeaderContent
            } else {
                compactHeaderContent
            }
            HairlineDivider()
        }
        .background(palette.elevatedSurface)
    }

    // MARK: - Compact iPhone Header (1 Top Bar + 1 Colored Queue Track)

    private var compactHeaderContent: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                closeButton

                if shouldShowModeStrip {
                    StudioLiquidSegmentedControl(
                        options: DailyReviewTab.allCases,
                        selection: activeTab,
                        style: .compact,
                        accessibilityTitle: "概念复习模式",
                        title: { $0.compactTitle },
                        systemImage: { $0.systemImage },
                        badge: nil,
                        accessibilityId: { "dailyReviewMode-\($0.rawValue)" },
                        onSelect: onSelectTab
                    )
                    .frame(maxWidth: .infinity)
                } else {
                    Text(activeTab.compactTitle)
                        .font(
                            EditorialFonts.scaled(
                                17,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .heavy),
                                design: .serif,
                                scale: fontScale
                            )
                        )
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .center)
                }

                Color.clear
                    .frame(width: EditorialMetrics.minTapTarget, height: 1)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)

            if !queueStates.isEmpty {
                DailyReviewQueueTrackView(
                    states: queueStates,
                    accessibilityLabelText: trackAccessibilityLabel,
                    attachProgressIdentifier: true
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
            } else {
                Color.clear
                    .frame(height: 2)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(trackAccessibilityLabel)
                    .accessibilityIdentifier("dailyReviewProgressPill")
                    .padding(.bottom, 6)
            }
        }
    }

    // MARK: - Regular iPad Header (Preserved Full Editorial Density)

    private var regularHeaderContent: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                HStack(spacing: 10) {
                    DuolingoTactileIconView(
                        kind: activeTab == .flashcards ? .daily : .reduction,
                        isActive: true,
                        isDark: palette.isDark,
                        size: 30
                    )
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
                    .accessibilityLabel(trackAccessibilityLabel)
                    .accessibilityIdentifier("dailyReviewProgressPill")

                closeButton
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            if shouldShowModeStrip {
                HStack {
                    StudioLiquidSegmentedControl(
                        options: DailyReviewTab.allCases,
                        selection: activeTab,
                        style: .fullWidth,
                        accessibilityTitle: "概念复习模式",
                        title: { $0.title },
                        systemImage: { $0.systemImage },
                        badge: tabBadgeProvider,
                        accessibilityId: { "dailyReviewMode-\($0.rawValue)" },
                        onSelect: onSelectTab
                    )
                    .frame(maxWidth: EditorialMetrics.proseFocusedWidth)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
            }

            if !queueStates.isEmpty {
                DailyReviewQueueTrackView(
                    states: queueStates,
                    accessibilityLabelText: trackAccessibilityLabel,
                    attachProgressIdentifier: false
                )
                .frame(maxWidth: EditorialMetrics.proseFocusedWidth)
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
            }
        }
    }

    private var closeButton: some View {
        Button {
            StudioHaptics.selection()
            onClose()
        } label: {
            Image(systemName: "xmark")
                .font(.body.weight(.semibold))
                .foregroundStyle(palette.secondaryInk)
                .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                .background(
                    Circle()
                        .fill(palette.folio)
                        .overlay(Circle().strokeBorder(palette.hairline, lineWidth: 0.75))
                )
                .contentShape(Circle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.92, pressedOpacity: 0.76))
        .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
        .accessibilityLabel("关闭概念复习")
        .accessibilityIdentifier("dailyReviewCloseButton")
    }
}

// MARK: - Colored Dot-Queue Track Wrapper

struct DailyReviewQueueTrackView: View {
    let states: [SegmentedStepTrack.SegmentState]
    let accessibilityLabelText: String
    let attachProgressIdentifier: Bool

    internal init(
        states: [SegmentedStepTrack.SegmentState],
        accessibilityLabelText: String,
        attachProgressIdentifier: Bool = false
    ) {
        self.states = states
        self.accessibilityLabelText = accessibilityLabelText
        self.attachProgressIdentifier = attachProgressIdentifier
    }

    private var resolvedSpacing: CGFloat {
        if states.count > 12 { return 2.5 }
        if states.count > 8 { return 3.5 }
        return 5
    }

    var body: some View {
        let track = SegmentedStepTrack(
            states: states,
            barHeight: 6,
            spacing: resolvedSpacing,
            onSelectIndex: nil,
            accessibilityText: accessibilityLabelText
        )
        if attachProgressIdentifier {
            track.accessibilityIdentifier("dailyReviewProgressPill")
        } else {
            track
        }
    }
}

// MARK: - Shared Headerless Code Plate & Reader Link Row (Daily Review Scope)

/// Clean syntax-highlighted Haskell code well with zero `"Haskell"` / `"Haskell 参考代码"`
/// header clutter on Compact, while preserving full `CodePlateView` affordances on Regular.
struct DailyReviewCompactCodeWell: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let code: String
    let railColor: Color
    let showLineNumbers: Bool

    internal init(code: String, railColor: Color, showLineNumbers: Bool = false) {
        self.code = code
        self.railColor = railColor
        self.showLineNumbers = showLineNumbers
    }

    var body: some View {
        if horizontalSizeClass == .regular {
            CodePlateView(
                title: nil,
                code: code,
                languageLabel: "Haskell",
                showLineNumbers: showLineNumbers,
                railColor: railColor
            )
        } else {
            HStack(alignment: .top, spacing: 0) {
                Rectangle()
                    .fill(railColor)
                    .frame(width: 2.5)
                    .accessibilityHidden(true)

                Text(HaskellSyntaxHighlighter.highlight(code))
                    .font(MicroLessonTypography.code(scale: fontScale))
                    .lineSpacing(4.5 * fontScale.codeScaleMultiplier)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous).fill(palette.codeWell))
            .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(palette.hairline.opacity(palette.isHighContrast ? 1.0 : 0.72), lineWidth: 0.75)
            )
            .contextMenu {
                Button {
                    UIPasteboard.general.string = code
                    StudioHaptics.tap()
                } label: {
                    Label("复制这段代码", systemImage: "doc.on.doc")
                }
            }
        }
    }
}

/// Concise chapter deep-link pill shared by Flashcard and Checkpoint stages.
struct DailyReviewChapterReaderLinkRow: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let chapterId: Int
    let onOpenChapterInReader: (Int) -> Void

    internal init(chapterId: Int, onOpenChapterInReader: @escaping (Int) -> Void) {
        self.chapterId = chapterId
        self.onOpenChapterInReader = onOpenChapterInReader
    }

    var body: some View {
        Button {
            StudioHaptics.selection()
            onOpenChapterInReader(chapterId)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "book.pages").font(.caption.weight(.semibold)).accessibilityHidden(true)
                Text("第 \(String(format: "%02d", chapterId)) 章精读")
                    .font(EditorialFonts.scaled(13.5, weight: .semibold, scale: fontScale))
                Image(systemName: "arrow.up.right").font(.caption2.weight(.bold)).accessibilityHidden(true)
            }
            .foregroundStyle(palette.accent)
            .padding(.horizontal, 12)
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .background(Capsule(style: .continuous).fill(palette.accentTint.opacity(0.65)))
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.97, pressedOpacity: 0.85))
        .accessibilityLabel("前往第 \(String(format: "%02d", chapterId)) 章精读")
        .accessibilityIdentifier("dailyReviewOpenChapter-\(chapterId)")
    }
}

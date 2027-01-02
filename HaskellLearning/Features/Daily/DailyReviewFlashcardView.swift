import Foundation
import SwiftUI

// MARK: - 3D Y-Axis Flip Modifier (Unmirrored Cross-Cut at 90 Degrees)

private struct Flashcard3DFaceModifier: ViewModifier, Animatable {
    var degrees: Double
    let isBackFace: Bool

    var animatableData: Double {
        get { degrees }
        set { degrees = newValue }
    }

    func body(content: Content) -> some View {
        let isVisible = isBackFace ? degrees >= 90 : degrees < 90
        let faceAngle = isBackFace ? (degrees - 180) : degrees
        content
            .opacity(isVisible ? 1 : 0)
            .rotation3DEffect(
                .degrees(faceAngle),
                axis: (x: 0, y: 1, z: 0),
                perspective: 0.52
            )
            .allowsHitTesting(isVisible)
    }
}

// MARK: - Daily Review Flashcard Stage View

/// Full flashcard study stage:
/// - Clean single-row card header (`Ch.XX` + subtle status dot + 4-dot `VisualMasteryDots`)
/// - Tappable card body with real 3D Y-axis `rotation3DEffect` flip (graceful crossfade on Reduce Motion)
/// - Headerless syntax-highlighted code surface & `.microLessonAccentRailCallout` intuition note
/// - Compact 2-button tactile rating bar (`[↺ 重练]` / `[✓ 掌握 +Nd]`)
struct DailyReviewFlashcardStageView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let entry: ReviewFlashcardEntry
    let isFlipped: Bool
    let showPromptReferenceOnBack: Bool
    let isFromWidget: Bool
    let existingRecord: FlashcardReviewRecord?
    let nextIntervalDays: Int
    let onToggleFlip: () -> Void
    let onTogglePromptReference: () -> Void
    let onRate: (Bool) -> Void
    let onOpenChapterInReader: ((Int) -> Void)?

    internal init(
        entry: ReviewFlashcardEntry,
        isFlipped: Bool,
        showPromptReferenceOnBack: Bool,
        isFromWidget: Bool,
        existingRecord: FlashcardReviewRecord?,
        nextIntervalDays: Int,
        onToggleFlip: @escaping () -> Void,
        onTogglePromptReference: @escaping () -> Void,
        onRate: @escaping (Bool) -> Void,
        onOpenChapterInReader: ((Int) -> Void)?
    ) {
        self.entry = entry
        self.isFlipped = isFlipped
        self.showPromptReferenceOnBack = showPromptReferenceOnBack
        self.isFromWidget = isFromWidget
        self.existingRecord = existingRecord
        self.nextIntervalDays = nextIntervalDays
        self.onToggleFlip = onToggleFlip
        self.onTogglePromptReference = onTogglePromptReference
        self.onRate = onRate
        self.onOpenChapterInReader = onOpenChapterInReader
    }

    private var isRegularWidth: Bool { horizontalSizeClass == .regular }
    private var dailyPrimaryInk: Color { Color(hex: 0x3A2400) }
    private var card: FlashcardItem { entry.card }

    /// Maps SRS interval (`1d / 3d / 7d / 14d+`) into 0..4 filled mastery dots.
    private var srsMasteryLevel: Int {
        guard let record = existingRecord, record.reviewCount > 0 else { return 0 }
        guard record.lastRemembered else { return 1 }
        switch record.intervalDays {
        case ..<2: return 1
        case 2..<5: return 2
        case 5..<11: return 3
        default: return 4
        }
    }

    private var srsDotTint: Color {
        if let record = existingRecord, record.reviewCount > 0, !record.lastRemembered {
            return palette.warn
        }
        return palette.jade
    }

    private var srsAccessibilitySummary: String {
        let prefix = "第 \(String(format: "%02d", card.chapterId)) 章，\(card.stageLabel)，\(card.category)"
        guard let record = existingRecord, record.reviewCount > 0 else {
            return "\(prefix)，新卡片，尚未复习，熟练度 0 格（共 4 格）"
        }
        return "\(prefix)，已复习 \(record.reviewCount) 次，当前间隔 \(record.intervalDays) 天，熟练度 \(srsMasteryLevel) 格（共 4 格）"
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    flippableCardSurface
                        .id(entry.instanceId)

                    if isFlipped, let onOpenChapterInReader {
                        DailyReviewChapterReaderLinkRow(
                            chapterId: card.chapterId,
                            onOpenChapterInReader: onOpenChapterInReader
                        )
                    }
                }
                .frame(maxWidth: EditorialMetrics.proseFocusedWidth, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity)
            }

            bottomRatingFooter
        }
    }

    // MARK: - 3D Flippable Card Container

    @ViewBuilder
    private var flippableCardSurface: some View {
        let flipDegrees: Double = isFlipped ? 180 : 0

        if reduceMotion {
            ZStack(alignment: .topLeading) {
                if !isFlipped {
                    cardShell(isBack: false) { frontFaceContent }.transition(.opacity)
                } else {
                    cardShell(isBack: true) { backFaceContent }.transition(.opacity)
                }
            }
            .animation(EditorialMotion.quick, value: isFlipped)
        } else {
            ZStack(alignment: .topLeading) {
                cardShell(isBack: false) { frontFaceContent }
                    .modifier(Flashcard3DFaceModifier(degrees: flipDegrees, isBackFace: false))
                    .accessibilityHidden(isFlipped)

                cardShell(isBack: true) { backFaceContent }
                    .modifier(Flashcard3DFaceModifier(degrees: flipDegrees, isBackFace: true))
                    .accessibilityHidden(!isFlipped)
            }
            .animation(EditorialMotion.cardFlip, value: isFlipped)
        }
    }

    @ViewBuilder
    private func cardShell<Content: View>(
        isBack: Bool,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let cardBevel: Color = isBack
            ? palette.verified.opacity(palette.isDark ? 0.34 : 0.22)
            : DuolingoTactileIconKind.daily.lipColor.opacity(palette.isDark ? 0.34 : 0.24)

        VStack(alignment: .leading, spacing: 14) {
            cardHeaderRow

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

            content()

            HStack {
                Spacer(minLength: 0)
                Image(systemName: "arrow.2.squarepath")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.mutedInk.opacity(0.62))
                    .accessibilityHidden(true)
            }
            .padding(.top, 2)
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 224, alignment: .topLeading)
        .craftTactileCard(palette: palette, cornerRadius: StudioRadius.lg, bevelColor: cardBevel)
        .contentShape(RoundedRectangle(cornerRadius: StudioRadius.lg, style: .continuous))
        .onTapGesture { onToggleFlip() }
        .accessibilityAction(named: isBack ? "翻回题面" : "翻面看答案") { onToggleFlip() }
    }

    // MARK: - Clean Card Header (Ch.XX + Status Dot + 4-Dot SRS Mastery)

    private var cardHeaderRow: some View {
        HStack(alignment: .center, spacing: 8) {
            if isRegularWidth {
                Text("第 \(String(format: "%02d", card.chapterId)) 章 · \(card.stageLabel)")
                    .font(EditorialFonts.scaled(11.5, weight: .bold, scale: fontScale))
                    .foregroundStyle(DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule(style: .continuous).fill(DuolingoTactileIconKind.reader.tintFill(isDark: palette.isDark)))
                    .lineLimit(1)

                if isFromWidget {
                    CompactVisualStateChip(
                        icon: "square.grid.2x2.fill",
                        regularLabel: "桌面小组件",
                        tone: .warning,
                        isCompact: false,
                        accessibilityText: "来自桌面小组件"
                    )
                    .accessibilityIdentifier("dailyReviewWidgetSourcePill")
                }
                if entry.isRequeuedPass {
                    CompactVisualStateChip(
                        icon: "arrow.triangle.2.circlepath",
                        regularLabel: "再巩固",
                        tone: .warning,
                        isCompact: false,
                        accessibilityText: "本轮再巩固"
                    )
                }
            } else {
                HStack(spacing: 6) {
                    Text("Ch.\(String(format: "%02d", card.chapterId))")
                        .font(MicroLessonTypography.metaCode(scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(1)

                    if isFromWidget {
                        Circle()
                            .fill(DuolingoTactileIconKind.daily.faceColor)
                            .frame(width: 6.5, height: 6.5)
                            .accessibilityLabel("来自桌面小组件")
                            .accessibilityIdentifier("dailyReviewWidgetSourcePill")
                    }
                    if entry.isRequeuedPass {
                        Circle()
                            .fill(palette.warn)
                            .frame(width: 6.5, height: 6.5)
                            .accessibilityLabel("本轮再巩固")
                    }
                }
            }

            Spacer(minLength: 8)

            VisualMasteryDots(
                filledCount: srsMasteryLevel,
                totalCount: 4,
                dotSize: 6.5,
                tint: srsDotTint,
                accessibilityText: srsAccessibilitySummary
            )
        }
    }

    // MARK: - Front & Back Card Faces

    private var frontFaceContent: some View {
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
                DailyReviewCompactCodeWell(
                    code: trimmedFrontCode,
                    railColor: palette.subtleCodeRail,
                    showLineNumbers: false
                )
            }
        }
    }

    private var backFaceContent: some View {
        let trimmedBackCode = card.backCode?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let trimmedIntuition = card.intuitionNote.trimmingCharacters(in: .whitespacesAndNewlines)

        return VStack(alignment: .leading, spacing: 14) {
            Button {
                StudioHaptics.selection()
                onTogglePromptReference()
            } label: {
                HStack(spacing: 5) {
                    Text("题面")
                        .font(MicroLessonTypography.meta(scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                    EditorialDisclosureChevron(isExpanded: showPromptReferenceOnBack, tint: palette.secondaryInk)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 32)
                .editorialMinTapTarget(alignment: .leading)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(showPromptReferenceOnBack ? "收起题面" : "查看题面")

            if isFlipped && showPromptReferenceOnBack {
                EditorialInlineText(
                    card.frontPrompt,
                    font: EditorialFonts.scaled(14, scale: fontScale),
                    color: palette.secondaryInk,
                    codePointSize: 13,
                    lineSpacing: 3.5
                )
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .microLessonTintedSurface(palette: palette, tint: palette.canvas, cornerRadius: StudioRadius.sm)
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
                DailyReviewCompactCodeWell(
                    code: trimmedBackCode,
                    railColor: palette.verified,
                    showLineNumbers: true
                )
            }

            if !trimmedIntuition.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "lightbulb.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.accent)
                        .padding(.top, 2)
                        .accessibilityHidden(true)

                    EditorialInlineText(
                        trimmedIntuition,
                        font: EditorialFonts.scaled(14, scale: fontScale),
                        color: palette.ink,
                        codePointSize: 13,
                        lineSpacing: 3.5
                    )
                }
                .padding(.leading, 18)
                .padding(.trailing, 13)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .microLessonAccentRailCallout(palette: palette, accent: palette.accent)
                .accessibilityLabel("直觉要点：\(trimmedIntuition)")
            }
        }
    }

    // MARK: - Compact 2-Button Rating Bar

    private var bottomRatingFooter: some View {
        let secondaryLip = palette.isDark ? Color(hex: 0x263144) : Color(hex: 0xD6D2C9)
        let secondaryFace = palette.isDark ? Color(hex: 0x1A2232) : palette.folio

        return VStack(spacing: 0) {
            HairlineDivider(structural: true)

            Group {
                if !isFlipped {
                    Button { onToggleFlip() } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.2.squarepath").font(.subheadline.weight(.bold)).accessibilityHidden(true)
                            Text("翻面看答案").font(EditorialFonts.scaled(15.5, weight: .bold, scale: fontScale))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(DuolingoTactileButtonStyle(kind: .daily, foregroundColor: dailyPrimaryInk, cornerRadius: 14, lipHeight: 3.5))
                    .accessibilityIdentifier("dailyReviewFlipButton")
                } else {
                    HStack(spacing: 12) {
                        Button { onRate(false) } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "arrow.counterclockwise").font(.caption.weight(.bold)).accessibilityHidden(true)
                                Text(isRegularWidth ? "还差点火候" : "重练")
                                    .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(DuolingoTactileButtonStyle(faceColor: secondaryFace, lipColor: secondaryLip, foregroundColor: palette.ink, cornerRadius: 14, lipHeight: 3.5))
                        .accessibilityLabel("重练，稍后再练这张卡片")
                        .accessibilityIdentifier("dailyReviewNeedsReinforceButton")

                        Button { onRate(true) } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark").font(.subheadline.weight(.bold)).accessibilityHidden(true)
                                Text(isRegularWidth ? "牢记于心" : "掌握")
                                    .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                                    .lineLimit(1)
                                Text("+\(nextIntervalDays)d")
                                    .font(EditorialFonts.scaledCode(11.5, weight: .bold, scale: fontScale).monospacedDigit())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule(style: .continuous).fill(Color.white.opacity(0.22)))
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(DuolingoTactileButtonStyle(kind: .reduction, foregroundColor: .white, cornerRadius: 14, lipHeight: 3.5))
                        .accessibilityLabel("掌握，\(nextIntervalDays) 天后再次复习")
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
}

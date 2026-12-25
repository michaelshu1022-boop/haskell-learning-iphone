import Foundation
import SwiftUI

// MARK: - Step 3: Optional Inline Quick Reference Contrast Card

struct DailyReferenceStepView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let task: DailyReferenceTask
    let onOpenFullReference: (AppMode) -> Void
    let onComplete: () -> Void
    let onSkipToResult: () -> Void

    @State private var selectedKind: DailyReferenceKind

    init(
        task: DailyReferenceTask,
        onOpenFullReference: @escaping (AppMode) -> Void,
        onComplete: @escaping () -> Void,
        onSkipToResult: @escaping () -> Void
    ) {
        self.task = task
        self.onOpenFullReference = onOpenFullReference
        self.onComplete = onComplete
        self.onSkipToResult = onSkipToResult
        self._selectedKind = State(initialValue: task.effectiveKind(preferred: nil))
    }

    private var activeKind: DailyReferenceKind {
        task.effectiveKind(preferred: selectedKind)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Header + optional toggle between Hackage signature & FP Pattern
                    HStack(spacing: 8) {
                        Text("步骤 3 · 速查对照卡（可选）")
                            .font(EditorialFonts.scaled(11.5, weight: .bold, scale: fontScale))
                            .foregroundStyle(DuolingoTactileIconKind.reference.foregroundAccent(isDark: palette.isDark))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(DuolingoTactileIconKind.reference.tintFill(isDark: palette.isDark))
                            )

                        Spacer(minLength: 4)

                        if task.canSwitchModality {
                            Button {
                                StudioHaptics.selection()
                                EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                                    selectedKind = (activeKind == .hackage) ? .pattern : .hackage
                                }
                            } label: {
                                Text(activeKind == .hackage ? "切换模式卡" : "切换签名卡")
                                    .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                                    .foregroundStyle(palette.accent)
                                    .frame(minHeight: EditorialMetrics.minTapTarget)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    switch activeKind {
                    case .hackage:
                        if let sig = task.hackageSignature {
                            inlineHackageCard(signature: sig)
                        }
                    case .pattern:
                        if let pattern = task.fpPattern {
                            inlinePatternContrastCard(pattern: pattern)
                        }
                    }

                    Button {
                        StudioHaptics.selection()
                        onOpenFullReference(activeKind == .hackage ? .hackage : .patterns)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: activeKind == .hackage ? "books.vertical" : "square.stack.3d.up")
                                .font(.caption.weight(.semibold))
                            Text(activeKind == .hackage ? "在 Hackage 速查中展开更多" : "在实战模式中阅读全文")
                                .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                            Image(systemName: "arrow.up.right")
                                .font(.caption2.weight(.bold))
                        }
                        .foregroundStyle(palette.secondaryInk)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                    }
                    .buttonStyle(.plain)
                }
                .dailyAdaptiveColumn(isRegular: horizontalSizeClass == .regular)
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }

            // Pinned bottom bar with primary tactile CTA + optional skip
            VStack(spacing: 6) {
                HairlineDivider(structural: true)

                VStack(spacing: 4) {
                    Button {
                        StudioHaptics.success()
                        onComplete()
                    } label: {
                        HStack(spacing: 7) {
                            Text("收进口袋！完成今日日课")
                                .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                            Image(systemName: "checkmark")
                                .font(.caption.weight(.bold))
                                .accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(
                        DuolingoTactileButtonStyle(
                            kind: .reference,
                            foregroundColor: .white,
                            cornerRadius: 14,
                            lipHeight: 3.5
                        )
                    )
                    .accessibilityIdentifier("dailyReferenceCompleteButton")

                    Button {
                        StudioHaptics.selection()
                        onSkipToResult()
                    } label: {
                        Text("先跳过速查，直接看今日战绩")
                            .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .dailyAdaptiveColumn(isRegular: horizontalSizeClass == .regular)
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 6)
            }
            .background(palette.elevatedSurface.ignoresSafeArea(edges: .bottom))
        }
    }

    private func inlineHackageCard(signature: HackageSignature) -> some View {
        let isBookmarked = store.isHackageBookmarked(signature.id)

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(signature.name)
                        .font(EditorialFonts.scaledCode(20, weight: .bold, scale: fontScale))
                        .foregroundStyle(palette.ink)
                    Text("\(signature.module) · \(signature.category)")
                        .font(EditorialFonts.scaledFootnote(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    StudioHaptics.tap()
                    store.toggleHackageBookmark(signature.id)
                    let nowBookmarked = store.isHackageBookmarked(signature.id)
                    StudioBookmarkFeedback.showHud(
                        store: store,
                        isBookmarked: nowBookmarked,
                        addedMessage: "已把 \(signature.name) 装进收藏夹",
                        removedMessage: "已移出收藏：\(signature.name)"
                    )
                } label: {
                    Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(isBookmarked ? palette.vermilion : palette.secondaryInk)
                        .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isBookmarked ? "取消收藏 \(signature.name)" : "收藏 \(signature.name)")
            }

            CodePlateView(
                title: "类型签名",
                code: signature.signature,
                showLineNumbers: false
            )

            EditorialInlineText(
                signature.summary,
                font: EditorialFonts.readerBody(scale: fontScale),
                color: palette.ink,
                codePointSize: fontScale.codePointSize,
                lineSpacing: fontScale.lineSpacing
            )

            if let example = signature.example, !example.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                CodePlateView(
                    title: "简明示例",
                    code: example,
                    showLineNumbers: false
                )
            }

            if let pitfall = signature.pitfall, !pitfall.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                CompactInlineFeedbackCallout(
                    tone: .warning,
                    shortMessage: "实战注意点",
                    whyTitle: "展开说明",
                    detailedExplanation: pitfall,
                    initiallyExpanded: true
                )
            }
        }
        .padding(16)
        .craftTactileCard(
            palette: palette,
            cornerRadius: StudioRadius.lg,
            bevelColor: DuolingoTactileIconKind.reference.lipColor.opacity(palette.isDark ? 0.34 : 0.22)
        )
    }

    private func inlinePatternContrastCard(pattern: FPPatternItem) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("模式 \(pattern.num) · \(pattern.category)")
                    .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(DuolingoTactileIconKind.reference.foregroundAccent(isDark: palette.isDark))

                Text(pattern.title)
                    .font(EditorialFonts.scaled(20, weight: .bold, design: .serif, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }

            EditorialInlineText(
                pattern.summary,
                font: EditorialFonts.scaled(14.5, scale: fontScale),
                color: palette.secondaryInk,
                codePointSize: 13,
                lineSpacing: 3.5
            )

            if !pattern.antiPatternCode.isEmpty {
                CodePlateView(
                    title: "反模式（慎用）",
                    code: pattern.antiPatternCode,
                    showLineNumbers: false,
                    railColor: palette.vermilion
                )
            }

            if !pattern.idiomaticCode.isEmpty {
                CodePlateView(
                    title: "地道纯函数式写法",
                    code: pattern.idiomaticCode,
                    showLineNumbers: false,
                    railColor: palette.jade
                )
            }

            if !pattern.keyTakeaways.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(pattern.keyTakeaways.prefix(2)), id: \.self) { point in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(palette.jade)
                                .padding(.top, 4)
                            EditorialInlineText(
                                point,
                                font: EditorialFonts.scaled(13.5, scale: fontScale),
                                color: palette.ink,
                                codePointSize: 12.5,
                                lineSpacing: 3
                            )
                        }
                    }
                }
            }
        }
        .padding(16)
        .craftTactileCard(
            palette: palette,
            cornerRadius: StudioRadius.lg,
            bevelColor: DuolingoTactileIconKind.reference.lipColor.opacity(palette.isDark ? 0.34 : 0.22)
        )
    }
}

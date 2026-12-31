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

    internal init(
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

    private var isRegularWidth: Bool { horizontalSizeClass == .regular }
    private var activeKind: DailyReferenceKind { task.effectiveKind(preferred: selectedKind) }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: MicroLessonRhythm.stageSpacing) {
                    VStack(alignment: .leading, spacing: MicroLessonRhythm.compactSpacing) {
                        referenceHeader

                        switch activeKind {
                        case .hackage:
                            if let sig = task.hackageSignature { inlineHackageContent(signature: sig) }
                        case .pattern:
                            if let pattern = task.fpPattern { inlinePatternContrastContent(pattern: pattern) }
                        }
                    }

                    Button {
                        StudioHaptics.selection()
                        onOpenFullReference(activeKind == .hackage ? .hackage : .patterns)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: activeKind == .hackage ? "books.vertical" : "square.stack.3d.up")
                                .font(.caption.weight(.semibold))
                                .accessibilityHidden(true)
                            Text(
                                activeKind == .hackage
                                    ? (isRegularWidth ? "在 Hackage 速查中展开更多" : "Hackage 展开更多")
                                    : (isRegularWidth ? "在实战模式中阅读全文" : "实战模式阅读全文")
                            )
                            .font(MicroLessonTypography.meta(scale: fontScale))
                            Image(systemName: "arrow.up.right")
                                .font(.caption2.weight(.bold))
                                .accessibilityHidden(true)
                        }
                        .foregroundStyle(palette.secondaryInk)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(activeKind == .hackage ? "在 Hackage 速查中展开更多" : "在实战模式中阅读全文")
                }
                .dailyAdaptiveColumn(isRegular: isRegularWidth)
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }

            pinnedReferenceBottomBar
        }
    }

    private var referenceHeader: some View {
        HStack(alignment: .center, spacing: MicroLessonRhythm.compactSpacing) {
            Text(activeKind == .hackage ? "随堂速查" : "实战模式")
                .font(MicroLessonTypography.metaCode(scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)

            CompactVisualStateChip(
                icon: "sparkles",
                compactLabel: "可选",
                regularLabel: "可选速查",
                tone: .neutral,
                isCompact: !isRegularWidth,
                dashedBorder: true,
                accessibilityText: "可选步骤，可直接跳过查看战绩"
            )

            Spacer(minLength: 8)

            if task.canSwitchModality {
                Button {
                    StudioHaptics.selection()
                    EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                        selectedKind = (activeKind == .hackage) ? .pattern : .hackage
                    }
                } label: {
                    HStack(spacing: 4) {
                        if isRegularWidth {
                            Text(activeKind == .hackage ? "切换模式卡" : "切换签名卡")
                                .font(MicroLessonTypography.meta(scale: fontScale))
                        }
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(palette.accent)
                    .frame(minWidth: isRegularWidth ? nil : EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget, alignment: .trailing)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(activeKind == .hackage ? "切换模式卡" : "切换签名卡")
            }
        }
    }

    private var pinnedReferenceBottomBar: some View {
        VStack(spacing: 6) {
            HairlineDivider(structural: true)

            VStack(spacing: 4) {
                Button {
                    StudioHaptics.success()
                    onComplete()
                } label: {
                    HStack(spacing: 7) {
                        Text(isRegularWidth ? "收进口袋！完成今日日课" : "完成日课")
                            .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.bold))
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(DuolingoTactileButtonStyle(kind: .reference, foregroundColor: .white, cornerRadius: 14, lipHeight: 3.5))
                .accessibilityLabel("收进口袋，完成今日日课")
                .accessibilityIdentifier("dailyReferenceCompleteButton")

                Button {
                    StudioHaptics.selection()
                    onSkipToResult()
                } label: {
                    Text("跳过")
                        .font(MicroLessonTypography.meta(scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("先跳过速查，直接看今日战绩")
            }
            .dailyAdaptiveColumn(isRegular: isRegularWidth)
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 6)
        }
        .background(palette.elevatedSurface.ignoresSafeArea(edges: .bottom))
    }

    @ViewBuilder
    private func inlineHackageContent(signature: HackageSignature) -> some View {
        let isBookmarked = store.isHackageBookmarked(signature.id)

        VStack(alignment: .leading, spacing: MicroLessonRhythm.stageSpacing) {
            VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(signature.name)
                            .font(EditorialFonts.scaledCode(22.5, weight: .bold, scale: fontScale))
                            .foregroundStyle(palette.ink)
                        Text("\(signature.module) · \(signature.category)")
                            .font(MicroLessonTypography.metaCode(scale: fontScale))
                            .foregroundStyle(palette.mutedInk)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Button {
                        StudioHaptics.tap()
                        store.toggleHackageBookmark(signature.id)
                        StudioBookmarkFeedback.showHud(
                            store: store,
                            isBookmarked: store.isHackageBookmarked(signature.id),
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

                EditorialInlineText(
                    signature.summary,
                    font: MicroLessonTypography.body(scale: fontScale),
                    color: palette.ink,
                    codePointSize: fontScale.codePointSize,
                    lineSpacing: MicroLessonTypography.bodyLineSpacing(for: fontScale),
                    scalesWithEnvironment: false
                )
            }

            VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
                hackageSignaturePlate(code: signature.signature)

                if let example = signature.example, !example.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    hackageExampleBlock(rawExample: example)
                }
            }

            if let pitfall = signature.pitfall, !pitfall.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                VStack(alignment: .leading, spacing: MicroLessonRhythm.compactSpacing) {
                    if isRegularWidth {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.vermilion)
                                .accessibilityHidden(true)
                            Text("实战注意点")
                                .font(MicroLessonTypography.sectionLabel(scale: fontScale))
                                .foregroundStyle(palette.ink)
                        }
                    }

                    HStack(alignment: .top, spacing: 8) {
                        if !isRegularWidth {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.vermilion)
                                .padding(.top, 4)
                                .accessibilityHidden(true)
                        }
                        EditorialInlineText(
                            pitfall,
                            font: MicroLessonTypography.compactBody(scale: fontScale),
                            color: palette.ink,
                            codePointSize: fontScale.scaledCodePoints(13),
                            lineSpacing: MicroLessonTypography.compactBodyLineSpacing(for: fontScale),
                            scalesWithEnvironment: false
                        )
                    }
                }
                .padding(.leading, 20)
                .padding(.trailing, MicroLessonRhythm.surfacePadding)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .microLessonAccentRailCallout(palette: palette, accent: palette.vermilion, background: palette.pitfallBackground)
                .accessibilityLabel("实战注意点：\(pitfall)")
            }
        }
    }

    @ViewBuilder
    private func inlinePatternContrastContent(pattern: FPPatternItem) -> some View {
        VStack(alignment: .leading, spacing: MicroLessonRhythm.stageSpacing) {
            VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(pattern.title)
                        .font(MicroLessonTypography.title(scale: fontScale, serif: true))
                        .lineSpacing(MicroLessonTypography.titleLineSpacing(for: fontScale))
                        .foregroundStyle(palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("模式 \(pattern.num) · \(pattern.category)")
                        .font(MicroLessonTypography.metaCode(scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                }

                EditorialInlineText(
                    pattern.summary,
                    font: MicroLessonTypography.body(scale: fontScale),
                    color: palette.ink,
                    codePointSize: fontScale.codePointSize,
                    lineSpacing: MicroLessonTypography.bodyLineSpacing(for: fontScale),
                    scalesWithEnvironment: false
                )
            }

            VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
                if !pattern.antiPatternCode.isEmpty {
                    patternContrastCodeBlock(isIdiomatic: false, code: pattern.antiPatternCode)
                }
                if !pattern.idiomaticCode.isEmpty {
                    patternContrastCodeBlock(isIdiomatic: true, code: pattern.idiomaticCode)
                }
            }

            if !pattern.keyTakeaways.isEmpty {
                VStack(alignment: .leading, spacing: MicroLessonRhythm.compactSpacing) {
                    if isRegularWidth {
                        Text("核心要点")
                            .font(MicroLessonTypography.sectionLabel(scale: fontScale))
                            .foregroundStyle(palette.ink)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(pattern.keyTakeaways.prefix(2)), id: \.self) { point in
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(palette.jade)
                                    .padding(.top, 4)
                                    .accessibilityHidden(true)
                                EditorialInlineText(
                                    point,
                                    font: MicroLessonTypography.compactBody(scale: fontScale),
                                    color: palette.ink,
                                    codePointSize: fontScale.scaledCodePoints(13),
                                    lineSpacing: MicroLessonTypography.compactBodyLineSpacing(for: fontScale),
                                    scalesWithEnvironment: false
                                )
                            }
                        }
                    }
                }
                .padding(.leading, 20)
                .padding(.trailing, MicroLessonRhythm.surfacePadding)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .microLessonAccentRailCallout(palette: palette, accent: palette.jade)
            }
        }
    }

    private func hackageSignaturePlate(code: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if isRegularWidth {
                HStack(spacing: 6) {
                    Circle().fill(palette.accent).frame(width: 7, height: 7).accessibilityHidden(true)
                    Text("类型签名").font(MicroLessonTypography.metaCode(scale: fontScale)).foregroundStyle(palette.accent)
                }
                HairlineDivider()
            }
            Text(HaskellSyntaxHighlighter.highlight(code))
                .font(MicroLessonTypography.code(scale: fontScale))
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(MicroLessonRhythm.surfacePadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .microLessonTintedSurface(palette: palette, tint: palette.codeWell, border: palette.accent.opacity(palette.isDark ? 0.34 : 0.22), cornerRadius: StudioRadius.md)
        .accessibilityLabel("类型签名：\(code)")
    }

    @ViewBuilder
    private func hackageExampleBlock(rawExample: String) -> some View {
        let parsed = splitExampleAndOutput(rawExample)
        if let output = parsed.output {
            let isWarningOutput = output.contains("爆炸") || output.contains("异常") || output.contains("错误")
            VStack(alignment: .leading, spacing: 8) {
                Text(HaskellSyntaxHighlighter.highlight(parsed.code))
                    .font(MicroLessonTypography.code(scale: fontScale))
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(MicroLessonRhythm.surfacePadding)
                    .microLessonTintedSurface(palette: palette, tint: palette.codeWell, border: palette.jade.opacity(palette.isDark ? 0.30 : 0.20), cornerRadius: StudioRadius.md)

                InlineCodeOutputStrip(
                    output: output,
                    tone: isWarningOutput ? .error : .success,
                    symbol: isWarningOutput ? "✕" : "⇒",
                    compact: !isRegularWidth,
                    accessiblePrefix: "示例求值结果"
                )
            }
        } else {
            InlineCodeOutputStrip(output: parsed.code, tone: .neutral, symbol: "λ", compact: !isRegularWidth, accessiblePrefix: "简明示例")
        }
    }

    private func patternContrastCodeBlock(isIdiomatic: Bool, code: String) -> some View {
        let accent = isIdiomatic ? palette.verified : palette.fault
        let surfaceTint = isIdiomatic
            ? palette.verifiedTint.opacity(palette.isDark ? 0.36 : 0.52)
            : palette.faultTint.opacity(palette.isDark ? 0.36 : 0.52)

        return VStack(alignment: .leading, spacing: 10) {
            CompactVisualStateChip(
                icon: isIdiomatic ? "checkmark" : "xmark",
                compactLabel: nil,
                regularLabel: isIdiomatic ? "纯函数式" : "反模式",
                tone: isIdiomatic ? .verified : .fault,
                isCompact: !isRegularWidth,
                accessibilityText: isIdiomatic ? "地道纯函数式写法" : "反模式，慎用"
            )
            Text(HaskellSyntaxHighlighter.highlight(code))
                .font(MicroLessonTypography.code(scale: fontScale))
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(MicroLessonRhythm.surfacePadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .microLessonTintedSurface(palette: palette, tint: surfaceTint, border: accent.opacity(palette.isDark ? 0.38 : 0.26), cornerRadius: StudioRadius.md)
    }

    private func splitExampleAndOutput(_ raw: String) -> (code: String, output: String?) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let markerRange = trimmed.range(of: "--", options: .backwards), markerRange.lowerBound > trimmed.startIndex else {
            return (trimmed, nil)
        }
        let codePart = String(trimmed[..<markerRange.lowerBound]).trimmingCharacters(in: .whitespaces)
        let outputPart = String(trimmed[markerRange.upperBound...]).trimmingCharacters(in: .whitespaces)
        guard !codePart.isEmpty, !outputPart.isEmpty else { return (trimmed, nil) }
        return (codePart, outputPart)
    }
}

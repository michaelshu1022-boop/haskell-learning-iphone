import SwiftUI

/// Sealed thunk capsule + one compute-count judgment for the daily `let-sharing` prototype.
struct DailyLazySharingPocketView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @Binding var progress: DailyLazySharingPocketProgress
    let expression: String
    let onUnpack: () -> Void
    let onJudgmentResolved: (Bool) -> Void

    @State private var missReason: String?
    @State private var wrongShake: CGFloat = 0
    @State private var capsuleOpenedOpacity: Double = 1

    private var isRegularWidth: Bool { horizontalSizeClass == .regular }
    private var displayedOptions: [DisplayedLazySharingJudgmentOption] {
        DailyLazySharingPocketCatalog.displayJudgmentOptions
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
            sealedOrOpenCapsule
            if progress.phase == .judging || progress.phase == .readyToUnpack || !progress.judgmentPassed {
                judgmentSection
            }
            if progress.hasUnpacked {
                sharedFlowCallout
            }
        }
        .onAppear {
            capsuleOpenedOpacity = progress.hasUnpacked ? 1 : 1
        }
    }

    // MARK: Capsule

    private var sealedOrOpenCapsule: some View {
        let isSealed = !progress.hasUnpacked
        return Button {
            guard progress.canUnpack, !progress.hasUnpacked else { return }
            unpackAnimated()
        } label: {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: isSealed ? "hourglass" : "checkmark.circle.fill")
                    .font(.system(size: fontScale.scaledPoints(14), weight: .semibold))
                    .foregroundStyle(isSealed ? palette.vermilion : palette.jade)
                    .padding(6)
                    .background(
                        Circle().fill(isSealed ? palette.vermilionTint : palette.jadeTint)
                    )
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(isSealed ? "待算小包还封着" : "小包已拆开")
                        .font(MicroLessonTypography.meta(scale: fontScale))
                        .foregroundStyle(isSealed ? palette.vermilion : palette.jade)
                    Text(HaskellSyntaxHighlighter.highlight(isSealed ? "THUNK(1 + 2)" : "x = 3"))
                        .font(EditorialFonts.scaledCode(14.5, weight: .semibold, scale: fontScale))
                        .fixedSize(horizontal: false, vertical: true)
                    if isSealed {
                        Text(progress.judgmentPassed ? "轻点拆开，看答案怎样流进两个 x" : "先猜加法会算几次，才能拆开")
                            .font(MicroLessonTypography.compactBody(scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(isSealed ? palette.vermilionTint.opacity(palette.isDark ? 0.48 : 0.40) : palette.jadeTint.opacity(0.55))
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(
                        isSealed ? palette.vermilion.opacity(0.70) : palette.jade.opacity(0.55),
                        style: StrokeStyle(lineWidth: 1.0, dash: isSealed ? [4.5, 3.0] : [])
                    )
            )
            .opacity(capsuleOpenedOpacity)
        }
        .buttonStyle(.plain)
        .disabled(!progress.canUnpack || progress.hasUnpacked)
        // Signature “hold and pull outward” without replacing the button or VoiceOver「拆开」.
        .simultaneousGesture(pullToUnpackGesture(isSealed: isSealed))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isSealed ? "待算小包 THUNK 1 + 2，已封口" : "小包已拆开，x 等于 3")
        .accessibilityHint(isSealed ? (progress.judgmentPassed ? "拆开后查看共享结果，也可按住向外拉" : "先完成上方判断") : "")
        .accessibilityAddTraits(isSealed ? .isButton : [.isStaticText])
        .accessibilityAction(named: "拆开") {
            guard progress.canUnpack, !progress.hasUnpacked else { return }
            unpackAnimated()
        }
        .accessibilityIdentifier("dailyLazySharingPocketCapsule")
    }

    private func pullToUnpackGesture(isSealed: Bool) -> some Gesture {
        DragGesture(minimumDistance: 28)
            .onEnded { value in
                guard isSealed, progress.canUnpack, !progress.hasUnpacked else { return }
                let pulledOut = abs(value.translation.width) >= 56 || value.translation.height >= 48
                guard pulledOut else { return }
                unpackAnimated()
            }
    }

    private func unpackAnimated() {
        let opened = progress.unpackIfAllowed()
        guard opened else { return }
        StudioHaptics.selection()
        if reduceMotion {
            capsuleOpenedOpacity = 0
            withAnimation(.easeInOut(duration: 0.22)) {
                capsuleOpenedOpacity = 1
            }
        } else {
            withAnimation(EditorialMotion.snappy) {
                capsuleOpenedOpacity = 1
            }
        }
        onUnpack()
    }

    // MARK: Judgment

    private var judgmentSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            EditorialInlineText(
                DailyLazySharingPocketCatalog.judgmentPrompt,
                font: MicroLessonTypography.subheading(scale: fontScale),
                color: palette.ink,
                codePointSize: fontScale.scaledCodePoints(13.5),
                lineSpacing: MicroLessonTypography.compactBodyLineSpacing(for: fontScale),
                scalesWithEnvironment: false
            )

            VStack(alignment: .leading, spacing: 8) {
                ForEach(displayedOptions) { displayed in
                    judgmentRow(option: displayed.option, badge: displayed.label)
                }
            }
            .editorialShake(trigger: Int(wrongShake), amplitude: 6)

            if let missReason, !progress.judgmentPassed {
                CompactInlineFeedbackCallout(
                    tone: .warning,
                    shortMessage: "还不对",
                    whyTitle: "为什么不是这样",
                    detailedExplanation: missReason,
                    initiallyExpanded: true
                )
            } else if progress.judgmentPassed {
                CompactInlineFeedbackCallout(
                    tone: .verified,
                    shortMessage: "对！只算 1 次",
                    whyTitle: "共享在做什么",
                    detailedExplanation: "待算小包只拆一次，答案写进小本本；表达式里两个 `x` 都去抄同一份，所以加法不会跑第二遍。",
                    initiallyExpanded: false
                )
            }

            if progress.phase == .judging {
                Button {
                    resolveJudgment()
                } label: {
                    Text(progress.selectedOptionId == nil ? "先选出判断" : "锁定判断")
                        .font(EditorialFonts.scaled(14.5, weight: .bold, scale: fontScale))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(
                    DuolingoTactileButtonStyle(
                        kind: .reduction,
                        foregroundColor: .white,
                        cornerRadius: 12,
                        lipHeight: 3
                    )
                )
                .disabled(progress.selectedOptionId == nil)
                .accessibilityLabel(progress.selectedOptionId == nil ? "先选出判断" : "锁定这次判断")
                .accessibilityIdentifier("dailyLazySharingJudgmentCommit")
            }
        }
        .padding(MicroLessonRhythm.surfacePadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .microLessonTintedSurface(palette: palette)
    }

    private func judgmentRow(option: DailyLazySharingJudgmentOption, badge: String) -> some View {
        let isSelected = progress.selectedOptionId == option.id
        let isWrong = progress.wrongOptionIds.contains(option.id)
        let isCorrectRevealed = progress.judgmentPassed && option.isCorrect

        return Button {
            guard !progress.judgmentPassed else { return }
            StudioHaptics.selection()
            progress.select(option.id)
            missReason = nil
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Text(isCorrectRevealed ? "✓" : (isWrong ? "✗" : badge))
                    .font(EditorialFonts.scaledCode(12.5, weight: .bold, scale: fontScale))
                    .foregroundStyle((isCorrectRevealed || isWrong) ? palette.accentForeground : palette.secondaryInk)
                    .frame(width: 26, height: 26)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .fill(
                                isCorrectRevealed ? palette.jade
                                    : (isWrong ? palette.vermilion : palette.linen)
                            )
                    )

                VStack(alignment: .leading, spacing: 3) {
                    Text(option.title)
                        .font(EditorialFonts.scaled(14.5, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.ink)
                    EditorialInlineText(
                        option.detail,
                        font: MicroLessonTypography.compactBody(scale: fontScale),
                        color: palette.secondaryInk,
                        codePointSize: fontScale.scaledCodePoints(12.5),
                        lineSpacing: MicroLessonTypography.compactBodyLineSpacing(for: fontScale),
                        scalesWithEnvironment: false
                    )
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(
                        isCorrectRevealed ? palette.jadeTint
                            : (isWrong ? palette.vermilionTint
                                : (isSelected ? palette.accentTint.opacity(0.55) : palette.folio))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(
                        isCorrectRevealed ? palette.jade.opacity(0.65)
                            : (isWrong ? palette.vermilion.opacity(0.55)
                                : (isSelected ? palette.accent.opacity(0.55) : palette.hairline)),
                        lineWidth: isSelected || isCorrectRevealed || isWrong ? 1.2 : 0.7
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(progress.judgmentPassed)
        .accessibilityLabel("\(option.title)。\(option.detail.withoutInlineCodeMarks)")
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier("dailyLazySharingJudgment_\(option.id)")
    }

    private func resolveJudgment() {
        let miss = progress.verifySelection()
        if let miss {
            missReason = miss
            StudioHaptics.softError()
            if !reduceMotion {
                withAnimation(EditorialMotion.gentleShake) { wrongShake += 1 }
            }
            onJudgmentResolved(false)
        } else {
            missReason = nil
            StudioHaptics.success()
            onJudgmentResolved(true)
        }
    }

    // MARK: Shared flow callout

    private var sharedFlowCallout: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("结果同时流向两个 x")
                .font(MicroLessonTypography.meta(scale: fontScale))
                .foregroundStyle(palette.jade)
            HStack(spacing: 8) {
                sharedToken("x₁ → 3")
                Image(systemName: "arrow.left.arrow.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.jade)
                    .accessibilityHidden(true)
                sharedToken("x₂ → 3")
            }
            Text(isRegularWidth
                 ? "小本本上只有一份 3；乘法左右两边都去抄它，加法不会再跑。"
                 : "两边都抄小本本上的 3，加法不再跑。")
                .font(MicroLessonTypography.compactBody(scale: fontScale))
                .foregroundStyle(palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(palette.jadeTint.opacity(palette.isDark ? 0.45 : 0.6))
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("结果同时流向两个 x，两边都读到 3")
        .opacity(reduceMotion ? capsuleOpenedOpacity : 1)
    }

    private func sharedToken(_ text: String) -> some View {
        Text(text)
            .font(EditorialFonts.scaledCode(13, weight: .semibold, scale: fontScale))
            .foregroundStyle(palette.jade)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                Capsule(style: .continuous).fill(palette.elevatedSurface)
            )
    }
}

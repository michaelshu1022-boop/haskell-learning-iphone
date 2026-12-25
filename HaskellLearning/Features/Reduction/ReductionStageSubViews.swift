import SwiftUI

// MARK: - Calibrated Reduction Tactile Choreography Constants (120fps Pure-GPU)

enum ReductionChoreography {
    /// Beat 1: Immediate tactile press-down compression & luminous accent ring pulse.
    static let redexPress: Animation = .spring(response: 0.16, dampingFraction: 0.78)
    /// Beat 3: Fluid expression metamorphosis & synchronized scrubber/rail/ledger glide.
    static let stepMorph: Animation = .spring(response: 0.30, dampingFraction: 0.82)
    /// Soft luminous settle wash dissolve after a newly reduced expression lands.
    static let settleGlowFade: Animation = .easeOut(duration: 0.34)
    /// Coordinate space anchoring the one-shot Lottie β-reduction spark directly over the tapped redex.
    static let stageCoordinateSpace = "reductionHeroStageArea"
}

// MARK: - Tier 1: Hero Equational Stage (Clean Architectural Recessed Tonal Plate + Reduct Fading)

struct ReductionHeroStage: View, Equatable {
    let variantId: String
    let step: PreparedReductionStep
    let previousStep: PreparedReductionStep?
    let stepDirection: Int
    let redexTapSparkNonce: Int
    let compact: Bool
    let hideContractumSpoiler: Bool
    let isPredictMode: Bool
    let fadingLevel: ReductFadingLevel
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let reduceMotion: Bool
    let onSelectFadingLevel: ((ReductFadingLevel) -> Void)?
    let onTapRedex: (() -> Void)?

    // Beat 2 (Lottie β-reduction spark), Normal Form Seal Lottie & Beat 3 (pure-GPU expression settle) local compositor state
    @State private var redexAnchorCenter: CGPoint? = nil
    @State private var stageBoundsSize: CGSize = CGSize(width: 320, height: 120)
    @State private var expressionContentWidth: CGFloat = 0
    @State private var sparkOrigin: CGPoint = CGPoint(x: 128, y: 64)
    @State private var activeSparkId: Int = 0
    @State private var showSparkOverlay: Bool = false
    @State private var sparkDismissTask: Task<Void, Never>? = nil
    @State private var showNormalFormSealLottie: Bool = false
    @State private var normalFormSealId: Int = 0
    @State private var normalFormSealDismissTask: Task<Void, Never>? = nil
    @State private var visualSettleScale: CGFloat = 1.0
    @State private var visualSettleOffsetY: CGFloat = 0.0
    @State private var stageSettleGlow: Double = 0.0

    init(
        variantId: String,
        step: PreparedReductionStep,
        previousStep: PreparedReductionStep?,
        stepDirection: Int,
        redexTapSparkNonce: Int,
        compact: Bool,
        hideContractumSpoiler: Bool,
        isPredictMode: Bool,
        fadingLevel: ReductFadingLevel,
        palette: EditorialPalette,
        fontScale: ReaderFontScale,
        reduceMotion: Bool,
        onSelectFadingLevel: ((ReductFadingLevel) -> Void)?,
        onTapRedex: (() -> Void)?
    ) {
        self.variantId = variantId
        self.step = step
        self.previousStep = previousStep
        self.stepDirection = stepDirection
        self.redexTapSparkNonce = redexTapSparkNonce
        self.compact = compact
        self.hideContractumSpoiler = hideContractumSpoiler
        self.isPredictMode = isPredictMode
        self.fadingLevel = fadingLevel
        self.palette = palette
        self.fontScale = fontScale
        self.reduceMotion = reduceMotion
        self.onSelectFadingLevel = onSelectFadingLevel
        self.onTapRedex = onTapRedex
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.variantId == rhs.variantId
            && lhs.step == rhs.step
            && lhs.previousStep?.index == rhs.previousStep?.index
            && lhs.stepDirection == rhs.stepDirection
            && lhs.redexTapSparkNonce == rhs.redexTapSparkNonce
            && lhs.compact == rhs.compact
            && lhs.hideContractumSpoiler == rhs.hideContractumSpoiler
            && lhs.isPredictMode == rhs.isPredictMode
            && lhs.fadingLevel == rhs.fadingLevel
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.reduceMotion == rhs.reduceMotion
    }

    /// Calibrated 5-step studio monospace progression (`19 -> 21 -> 22.5 -> 24 -> 25.5`, compact: `15 -> 16.5 -> 18 -> 19 -> 20.5`).
    private var expressionPointSize: CGFloat {
        if compact {
            switch fontScale {
            case .compact: return 15.0
            case .standard: return 16.5
            case .comfortable: return 18.0
            case .large: return 19.0
            case .extraLarge: return 20.5
            }
        } else {
            switch fontScale {
            case .compact: return 19.0
            case .standard: return 21.0
            case .comfortable: return 22.5
            case .large: return 24.0
            case .extraLarge: return 25.5
            }
        }
    }

    private var expressionFont: Font {
        .system(size: expressionPointSize, weight: .regular, design: .monospaced)
    }

    private var redexFont: Font {
        .system(size: expressionPointSize, weight: .semibold, design: .monospaced)
    }

    private var showTopBar: Bool {
        previousStep != nil || (!compact && onSelectFadingLevel != nil)
    }

    var body: some View {
        let style = step.presentation
        let redexAccent = style.redexColor(in: palette)
        let ruleAccent = style.accentColor(in: palette)
        let stageRailColor: Color = {
            if step.isFinalStep { return palette.jade }
            if style.badgeTone == .warn { return palette.vermilion }
            return palette.accent.opacity(palette.isDark ? 0.68 : 0.56)
        }()
        let cornerRadius = StudioRadius.lg
        let canTapRedex = onTapRedex != nil && !isPredictMode && !step.isFinalStep && !step.redex.isEmpty

        VStack(alignment: .leading, spacing: 0) {
            if showTopBar {
                stageTopBar(redexAccent: redexAccent, canTapRedex: canTapRedex)
            }

            stageExpressionCanvas(redexAccent: redexAccent, canTapRedex: canTapRedex)

            HairlineDivider()

            stageTransformationBar(
                style: style,
                redexAccent: redexAccent,
                ruleAccent: ruleAccent
            )
        }
        .padding(.leading, 2.5)
        .background(palette.codeWell)
        .overlay(alignment: .leading) {
            stageLeftRailOverlay(stageRailColor: stageRailColor)
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(
                    palette.isHighContrast ? palette.structuralRule : palette.hairline,
                    lineWidth: palette.isHighContrast ? 1.25 : 0.5
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(
                    stageRailColor.opacity(stageSettleGlow * (palette.isDark ? 0.52 : 0.36)),
                    lineWidth: 1.25
                )
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        )
        .studioTopHighlight(cornerRadius: cornerRadius, palette: palette)
        .draggable(step.fullExpression)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .contain)
    }

    // MARK: - Stage Sub-Builders

    /// Top continuity line + whisper-quiet ultra-compact Reduct Fading pill tucked at top-trailing.
    private func stageTopBar(redexAccent: Color, canTapRedex: Bool) -> some View {
        let isNarrowTopBar = stageBoundsSize.width > 0 && stageBoundsSize.width < 430

        return Group {
            if isNarrowTopBar && !compact, let onSelectFadingLevel {
                VStack(alignment: .leading, spacing: 8) {
                    ReductFadingMicroPill(
                        selection: fadingLevel,
                        fontScale: fontScale,
                        fillAvailableWidth: true,
                        onSelect: onSelectFadingLevel
                    )
                    .equatable()

                    if previousStep != nil || (canTapRedex && fadingLevel == .code) {
                        stageLeadingTopSlot(redexAccent: redexAccent, canTapRedex: canTapRedex)
                    }
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    stageLeadingTopSlot(redexAccent: redexAccent, canTapRedex: canTapRedex)

                    Spacer(minLength: 8)

                    if !compact, let onSelectFadingLevel {
                        ReductFadingMicroPill(
                            selection: fadingLevel,
                            fontScale: fontScale,
                            fillAvailableWidth: false,
                            onSelect: onSelectFadingLevel
                        )
                        .equatable()
                    }
                }
            }
        }
        .padding(.horizontal, compact ? 14 : 18)
        .padding(.top, compact ? 12 : 14)
        .padding(.bottom, previousStep == nil && fadingLevel != .code ? 4 : 2)
    }

    @ViewBuilder
    private func stageLeadingTopSlot(redexAccent: Color, canTapRedex: Bool) -> some View {
        if let prev = previousStep {
            HStack(spacing: 8) {
                Text("=")
                    .font(EditorialFonts.scaledCode(13, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.codeMuted)
                    .accessibilityHidden(true)

                Text(prev.fullExpression)
                    .font(EditorialFonts.scaledCodeCaption(fontScale))
                    .foregroundStyle(palette.codeMuted)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .accessibilityLabel("上一步表达式：\(prev.fullExpression)")
        } else if !compact && canTapRedex && fadingLevel == .code {
            HStack(spacing: 3.5) {
                Image(systemName: "hand.tap")
                    .font(.system(size: 9.5, weight: .semibold))
                    .accessibilityHidden(true)
                Text("点它拆开！")
                    .font(EditorialFonts.scaled(10.5, weight: .semibold, scale: fontScale))
                    .lineLimit(1)
            }
            .foregroundStyle(redexAccent)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(redexAccent.opacity(palette.isDark ? 0.16 : 0.09)))
            .fixedSize()
        }
    }

    /// Hero active expression (Reduct Visual Blocks ⇄ Hybrid Hairline Frames ⇄ Authentic Haskell Code).
    /// Zero group `.transition(.opacity)` on the nested Reduct AST tree so A10X never falls back
    /// to software `CGContextBeginTransparencyLayer` / `ripc_EndLayer` compositing during switches.
    private func stageExpressionCanvas(redexAccent: Color, canTapRedex: Bool) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                Group {
                    if !compact && fadingLevel != .code {
                        ReductVisualExpressionView(
                            rootNode: step.reductTree,
                            fadingLevel: fadingLevel,
                            isFinalStep: step.isFinalStep,
                            canTapRedex: canTapRedex,
                            redexText: step.redex,
                            palette: palette,
                            fontScale: fontScale,
                            reduceMotion: reduceMotion,
                            onTapRedex: onTapRedex,
                            onReportRedexCenter: { pt in
                                updateRedexAnchorCenter(pt)
                            }
                        )
                        .equatable()
                        .transaction { $0.animation = nil }
                        .scaleEffect(reduceMotion ? 1.0 : visualSettleScale, anchor: .leading)
                        .offset(y: reduceMotion ? 0 : visualSettleOffsetY)
                    } else {
                        pureCodeExpressionRow(
                            redexAccent: redexAccent,
                            canTapRedex: canTapRedex
                        )
                        .modifier(
                            RedexMetamorphosisModifier(
                                key: "\(variantId)-step-\(step.index)",
                                direction: stepDirection,
                                reduceMotion: reduceMotion
                            )
                        )
                    }
                }
                .padding(.horizontal, compact ? 16 : 20)
                .padding(.top, showTopBar ? (compact ? 14 : 18) : (compact ? 22 : 28))
                .padding(.bottom, compact ? 22 : 26)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.width.isFinite ? floor(proxy.size.width) : 0
                } action: { newW in
                    if abs(expressionContentWidth - newW) >= 2 {
                        expressionContentWidth = newW
                    }
                }
            }
            .coordinateSpace(name: ReductionChoreography.stageCoordinateSpace)
            .frame(maxWidth: .infinity, minHeight: compact ? 76 : 112, alignment: .leading)
            .onGeometryChange(for: CGSize.self) { proxy in
                proxy.size
            } action: { newSize in
                guard newSize.width > 0, newSize.height > 0 else { return }
                stageBoundsSize = newSize
            }
            .overlay(alignment: .trailing) {
                StudioHorizontalOverflowHintView(
                    fadeColor: palette.codeWell,
                    tintColor: palette.accent,
                    isVisible: expressionContentWidth > stageBoundsSize.width + 6,
                    showPill: false,
                    fadeWidth: 28
                )
                .allowsHitTesting(false)
            }
            .overlay {
                // Beat 2: Custom One-Shot Vector Lottie β-Reduction Spark (`redex_tap_spark.json`)
                // Mounted strictly for ~390ms on redex tap -> 0% idle CPU, 0 layout shift, Reduce-Motion aware.
                if showSparkOverlay && !reduceMotion {
                    LottieAnimationView(
                        name: "redex_tap_spark",
                        loopMode: .playOnce,
                        speed: 1.0,
                        isPlaying: true,
                        isDarkTheme: palette.isDark,
                        targetFPS: 60.0
                    )
                    .id(activeSparkId)
                    .frame(width: compact ? 74 : 96, height: compact ? 74 : 96)
                    .position(sparkOrigin)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .onChange(of: step.index) { _, _ in
                triggerExpressionMetamorphosisSettle()
                if step.isFinalStep {
                    triggerNormalFormSealFlourish()
                } else {
                    cancelNormalFormSealFlourish()
                }
                guard !step.redex.isEmpty else { return }
                if reduceMotion {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        proxy.scrollTo("activeRedexAnchor", anchor: .center)
                    }
                } else {
                    withAnimation(ReductionChoreography.stepMorph) {
                        proxy.scrollTo("activeRedexAnchor", anchor: .center)
                    }
                }
            }
            .onChange(of: redexTapSparkNonce) { _, newNonce in
                guard newNonce > 0 else { return }
                triggerRedexTapSpark()
            }
            .onChange(of: variantId) { _, _ in
                sparkDismissTask?.cancel()
                sparkDismissTask = nil
                showSparkOverlay = false
                redexAnchorCenter = nil
                cancelNormalFormSealFlourish()
            }
            .onDisappear {
                sparkDismissTask?.cancel()
                sparkDismissTask = nil
                showSparkOverlay = false
                cancelNormalFormSealFlourish()
            }
        }
    }

    /// Unmistakable single-line transformation bar (`redex  ⟹  contractum` or `redex  ⟹  ?` in Predict mode).
    private func stageTransformationBar(
        style: RuleKindPresentation,
        redexAccent: Color,
        ruleAccent: Color
    ) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Group {
                if hideContractumSpoiler {
                    let redexPreview = step.outgoingDiff?.fromRedex ?? step.redex
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .center, spacing: 9) {
                            Text(redexPreview)
                                .font(EditorialFonts.scaledCode(13.5, weight: .medium, scale: fontScale))
                                .foregroundStyle(redexAccent)
                                .fixedSize(horizontal: true, vertical: false)

                            Text("⟹")
                                .font(EditorialFonts.scaledCode(13.5, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.codeMuted)
                                .accessibilityHidden(true)

                            HStack(spacing: 4) {
                                Text("?")
                                    .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale))
                                Text("猜猜看")
                                    .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                            }
                            .foregroundStyle(palette.accent)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 2.5)
                            .background(palette.accentTint, in: Capsule())
                            .overlay(
                                Capsule()
                                    .strokeBorder(palette.accent.opacity(0.28), lineWidth: 0.6)
                            )
                            .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("预测挑战：\(redexPreview) 将归约为什么？")
                } else if let outgoing = step.outgoingDiff {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .firstTextBaseline, spacing: 9) {
                            Text(outgoing.fromRedex)
                                .font(EditorialFonts.scaledCode(13.5, weight: .medium, scale: fontScale))
                                .foregroundStyle(redexAccent)
                                .fixedSize(horizontal: true, vertical: false)

                            Text("⟹")
                                .font(EditorialFonts.scaledCode(13.5, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.codeMuted)
                                .accessibilityHidden(true)

                            Text(outgoing.toContractum)
                                .font(EditorialFonts.scaledCode(13.5, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.jade)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("归约变换：\(outgoing.fromRedex) 归约为 \(outgoing.toContractum)")
                } else {
                    HStack(spacing: 6) {
                        if showNormalFormSealLottie && !reduceMotion {
                            StudioNormalFormSealLottie(size: 26, isPlaying: true)
                                .id(normalFormSealId)
                        } else {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.caption)
                                .foregroundStyle(palette.jade)
                                .accessibilityHidden(true)
                        }
                        Text("拆到底啦（范式）")
                            .font(EditorialFonts.scaled(13.5, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.jade)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .studioArchitecturalSettle(
                "\(variantId)-diff-\(step.index)-\(hideContractumSpoiler)",
                offsetY: 3.5,
                animation: ReductionChoreography.stepMorph
            )

            // Disciplined 2+1 semantic rule kind indicator (omitted when final or predicting to prevent duplicate badges)
            if !hideContractumSpoiler && !step.isFinalStep {
                stageRuleKindBadge(style: style, ruleAccent: ruleAccent)
            }
        }
        .padding(.horizontal, compact ? 16 : 22)
        .padding(.vertical, compact ? 11 : 13)
        .background(palette.codeHeader.opacity(palette.isDark ? 0.34 : 0.42))
    }

    private func stageRuleKindBadge(style: RuleKindPresentation, ruleAccent: Color) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(ruleAccent)
                .frame(width: 6, height: 6)
                .accessibilityHidden(true)
            Text(style.semanticBadgeTitle)
                .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                .foregroundStyle(ruleAccent)
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 3.5)
        .background(
            Capsule()
                .fill(style.tintColor(in: palette))
        )
        .overlay(
            Capsule()
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
        .animation(
            EditorialMotion.resolve(ReductionChoreography.stepMorph, reduceMotion: reduceMotion),
            value: step.index
        )
        .fixedSize(horizontal: true, vertical: false)
    }

    /// Refined 2.5pt semantic vertical left rail + subtle Beat 3 luminous settle wash.
    private func stageLeftRailOverlay(stageRailColor: Color) -> some View {
        ZStack(alignment: .leading) {
            LinearGradient(
                colors: [
                    stageRailColor.opacity(stageSettleGlow * (palette.isDark ? 0.14 : 0.09)),
                    Color.clear
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: 110)
            .allowsHitTesting(false)

            Rectangle()
                .fill(stageRailColor)
                .frame(width: 2.5)
                .animation(
                    EditorialMotion.resolve(ReductionChoreography.stepMorph, reduceMotion: reduceMotion),
                    value: step.index
                )
        }
        .accessibilityHidden(true)
    }

    private func updateRedexAnchorCenter(_ point: CGPoint) {
        guard point.x.isFinite, point.y.isFinite, point.x > 0, point.y > 0 else { return }
        let rounded = CGPoint(x: point.x.rounded(), y: point.y.rounded())
        if let prev = redexAnchorCenter, abs(prev.x - rounded.x) < 1.5, abs(prev.y - rounded.y) < 1.5 {
            return
        }
        redexAnchorCenter = rounded
    }

    private func triggerRedexTapSpark() {
        guard !reduceMotion else { return }
        let safeW = max(stageBoundsSize.width, 120)
        let safeH = max(stageBoundsSize.height, 76)
        let rawOrigin = redexAnchorCenter ?? CGPoint(x: min(safeW * 0.36, 150), y: safeH * 0.5)
        let clampedX = min(max(rawOrigin.x, 42), max(safeW - 42, 42))
        let clampedY = min(max(rawOrigin.y, 34), max(safeH - 34, 34))

        sparkOrigin = CGPoint(x: clampedX, y: clampedY)
        activeSparkId &+= 1
        showSparkOverlay = true

        sparkDismissTask?.cancel()
        sparkDismissTask = Task { @MainActor in
            // Slightly past the 22-frame (367ms) one-shot animation so final transparent frame settles cleanly
            try? await Task.sleep(nanoseconds: 390_000_000)
            guard !Task.isCancelled else { return }
            showSparkOverlay = false
            sparkDismissTask = nil
        }
    }

    private func triggerNormalFormSealFlourish() {
        guard !reduceMotion else { return }
        normalFormSealId &+= 1
        showNormalFormSealLottie = true
        normalFormSealDismissTask?.cancel()
        normalFormSealDismissTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 580_000_000)
            guard !Task.isCancelled else { return }
            showNormalFormSealLottie = false
            normalFormSealDismissTask = nil
        }
    }

    private func cancelNormalFormSealFlourish() {
        normalFormSealDismissTask?.cancel()
        normalFormSealDismissTask = nil
        showNormalFormSealLottie = false
    }

    private func triggerExpressionMetamorphosisSettle() {
        guard !reduceMotion else {
            visualSettleScale = 1.0
            visualSettleOffsetY = 0.0
            stageSettleGlow = 0.0
            return
        }
        var snapTx = Transaction()
        snapTx.disablesAnimations = true
        withTransaction(snapTx) {
            if !compact && fadingLevel != .code {
                visualSettleScale = 0.97
                visualSettleOffsetY = stepDirection >= 0 ? 5.0 : -5.0
            }
            stageSettleGlow = 1.0
        }
        if !compact && fadingLevel != .code {
            withAnimation(ReductionChoreography.stepMorph) {
                visualSettleScale = 1.0
                visualSettleOffsetY = 0.0
            }
        }
        withAnimation(ReductionChoreography.settleGlowFade) {
            stageSettleGlow = 0.0
        }
    }

    @ViewBuilder
    private func pureCodeExpressionRow(redexAccent: Color, canTapRedex: Bool) -> some View {
        HStack(alignment: .center, spacing: 0) {
            if !step.before.isEmpty {
                Text(step.beforeAttributed())
                    .font(expressionFont)
                    .fixedSize(horizontal: true, vertical: false)
            }

            if !step.redex.isEmpty {
                let redexPill = Text(step.redex)
                    .font(redexFont)
                    .foregroundStyle(palette.isDark ? Color.white : palette.ink)
                    .padding(.horizontal, compact ? 7 : 9)
                    .padding(.vertical, compact ? 3.5 : 5)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .fill(redexAccent.opacity(palette.isDark ? 0.19 : 0.11))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .strokeBorder(
                                redexAccent.opacity(canTapRedex ? (palette.isDark ? 0.38 : 0.26) : 0.0),
                                lineWidth: 0.75
                            )
                    )
                    .overlay(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                            .fill(redexAccent)
                            .frame(height: 2.25)
                            .padding(.horizontal, 4)
                    }
                    .fixedSize(horizontal: true, vertical: false)

                if canTapRedex, let onTapRedex {
                    Button(action: onTapRedex) {
                        redexPill
                    }
                    .buttonStyle(
                        RedexTactileButtonStyle(
                            accentColor: redexAccent,
                            cornerRadius: StudioRadius.xs,
                            pressedScale: 0.96
                        )
                    )
                    .hoverEffect(.highlight)
                    .onGeometryChange(for: CGPoint.self) { proxy in
                        let frame = proxy.frame(in: .named(ReductionChoreography.stageCoordinateSpace))
                        return CGPoint(x: frame.midX, y: frame.midY)
                    } action: { center in
                        updateRedexAnchorCenter(center)
                    }
                    .padding(.horizontal, (step.before.isEmpty && step.after.isEmpty) ? 0 : 2)
                    .id("activeRedexAnchor")
                    .accessibilityLabel("轻点直接归约：\(step.redex)")
                } else {
                    redexPill
                        .padding(.horizontal, (step.before.isEmpty && step.after.isEmpty) ? 0 : 2)
                        .id("activeRedexAnchor")
                }
            }

            if !step.after.isEmpty {
                Text(step.afterAttributed())
                    .font(expressionFont)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .textSelection(.enabled)
        .fixedSize()
    }
}

/// Beat 3 pure-GPU expression metamorphosis transition for `纯代码` mode:
/// Gentle outgoing micro-lift/dissolve paired with a crisp spring-in (`scale 0.97 -> 1.0`, `opacity`, subtle vertical glide).
private struct RedexMetamorphosisTransition: Transition {
    let direction: Int
    let reduceMotion: Bool

    func body(content: Content, phase: TransitionPhase) -> some View {
        let sign: CGFloat = direction < 0 ? -1.0 : 1.0
        let yOffset: CGFloat = {
            guard !reduceMotion else { return 0 }
            switch phase {
            case .willAppear:
                return sign * 5.5
            case .identity:
                return 0
            case .didDisappear:
                return -sign * 4.0
            }
        }()
        let scale: CGFloat = {
            guard !reduceMotion else { return 1.0 }
            switch phase {
            case .willAppear:
                return 0.97
            case .identity:
                return 1.0
            case .didDisappear:
                return 0.985
            }
        }()

        content
            .scaleEffect(scale, anchor: .leading)
            .offset(y: yOffset)
            .opacity(phase.isIdentity ? 1.0 : 0.0)
    }
}

private struct RedexMetamorphosisModifier<Key: Hashable>: ViewModifier {
    let key: Key
    let direction: Int
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        ZStack(alignment: .topLeading) {
            content
                .id(key)
                .transition(
                    RedexMetamorphosisTransition(
                        direction: direction,
                        reduceMotion: reduceMotion
                    )
                )
        }
        .animation(
            EditorialMotion.resolve(ReductionChoreography.stepMorph, reduceMotion: reduceMotion),
            value: key
        )
    }
}

/// Beat 1 tactile button style for tappable redex pills & capsules (`纯代码` / `图形块` / `混合`):
/// Immediate `0.96` spring press compression + expanding soft luminous accent ring pulse (0% idle CPU, zero layout shift).
struct RedexTactileButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let accentColor: Color
    let cornerRadius: CGFloat
    var pressedScale: CGFloat = 0.96

    init(accentColor: Color, cornerRadius: CGFloat, pressedScale: CGFloat = 0.96) {
        self.accentColor = accentColor
        self.cornerRadius = cornerRadius
        self.pressedScale = pressedScale
    }

    func makeBody(configuration: Configuration) -> some View {
        let isPressed = configuration.isPressed
        configuration.label
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(accentColor.opacity(isPressed ? 0.12 : 0.0))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius + 2.5, style: .continuous)
                    .strokeBorder(
                        accentColor.opacity(isPressed ? 0.68 : 0.0),
                        lineWidth: isPressed ? 2.0 : 0.75
                    )
                    .padding(-3.5)
                    .scaleEffect(reduceMotion ? 1.0 : (isPressed ? 1.045 : 0.96))
                    .opacity(isPressed ? 1.0 : 0.0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .scaleEffect(reduceMotion ? 1.0 : (isPressed ? pressedScale : 1.0))
            .opacity(isPressed ? 0.94 : 1.0)
            .animation(
                EditorialMotion.resolve(ReductionChoreography.redexPress, reduceMotion: reduceMotion),
                value: isPressed
            )
    }
}

/// Pure-GPU 120fps liquid Reduct fading selector (`图形块 | 混合 | 纯代码`)
/// tucked cleanly into the top-trailing corner of the Hero Stage, sharing the exact same
/// rubber-band liquid pill physics as every sub-tab across the Reduction workspace.
private struct ReductFadingMicroPill: View, Equatable {
    let selection: ReductFadingLevel
    let fontScale: ReaderFontScale
    var fillAvailableWidth: Bool = false
    let onSelect: (ReductFadingLevel) -> Void

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.selection == rhs.selection
            && lhs.fontScale == rhs.fontScale
            && lhs.fillAvailableWidth == rhs.fillAvailableWidth
    }

    private var controlWidth: CGFloat {
        switch fontScale {
        case .compact: return 188
        case .standard: return 202
        case .comfortable: return 214
        case .large: return 226
        case .extraLarge: return 238
        }
    }

    var body: some View {
        StudioLiquidSegmentedControl(
            options: ReductFadingLevel.allCases,
            selection: selection,
            title: \.title,
            accessibilityId: { level in
                switch level {
                case .visual: return "reduction_fading_visual"
                case .hybrid: return "reduction_fading_hybrid"
                case .code: return "reduction_fading_code"
                }
            },
            onSelect: onSelect
        )
        .frame(width: fillAvailableWidth ? nil : controlWidth)
        .frame(maxWidth: fillAvailableWidth ? .infinity : nil)
        .accessibilityLabel("切换表达式视图")
    }
}


// MARK: - Tier 1.5: Brilliant.org Active Prediction Deck ("Play First, Predict, Then Explain")

struct ReductionPredictionDeck: View, Equatable {
    let variantId: String
    let step: PreparedReductionStep
    let totalPredictableSteps: Int
    let wrongOptionIds: Set<String>
    let shakeTriggerByOptionId: [String: Int]
    let activeMisconceptionHint: String?
    let isSolved: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let reduceMotion: Bool
    let legibilityWeight: LegibilityWeight?
    let isCompactWidth: Bool
    let onPickOption: (PreparedPredictionOption) -> Void
    let onAdvanceNext: () -> Void

    @State private var showVerificationLottie: Bool = false
    @State private var verificationLottieId: Int = 0
    @State private var verificationDismissTask: Task<Void, Never>? = nil

    init(
        variantId: String,
        step: PreparedReductionStep,
        totalPredictableSteps: Int,
        wrongOptionIds: Set<String>,
        shakeTriggerByOptionId: [String: Int],
        activeMisconceptionHint: String?,
        isSolved: Bool,
        palette: EditorialPalette,
        fontScale: ReaderFontScale,
        reduceMotion: Bool,
        legibilityWeight: LegibilityWeight?,
        isCompactWidth: Bool = false,
        onPickOption: @escaping (PreparedPredictionOption) -> Void,
        onAdvanceNext: @escaping () -> Void
    ) {
        self.variantId = variantId
        self.step = step
        self.totalPredictableSteps = totalPredictableSteps
        self.wrongOptionIds = wrongOptionIds
        self.shakeTriggerByOptionId = shakeTriggerByOptionId
        self.activeMisconceptionHint = activeMisconceptionHint
        self.isSolved = isSolved
        self.palette = palette
        self.fontScale = fontScale
        self.reduceMotion = reduceMotion
        self.legibilityWeight = legibilityWeight
        self.isCompactWidth = isCompactWidth
        self.onPickOption = onPickOption
        self.onAdvanceNext = onAdvanceNext
    }

    private static let optionLabels = ["A", "B", "C"]

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.variantId == rhs.variantId
            && lhs.step == rhs.step
            && lhs.totalPredictableSteps == rhs.totalPredictableSteps
            && lhs.wrongOptionIds == rhs.wrongOptionIds
            && lhs.shakeTriggerByOptionId == rhs.shakeTriggerByOptionId
            && lhs.activeMisconceptionHint == rhs.activeMisconceptionHint
            && lhs.isSolved == rhs.isSolved
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.reduceMotion == rhs.reduceMotion
            && lhs.legibilityWeight == rhs.legibilityWeight
            && lhs.isCompactWidth == rhs.isCompactWidth
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Crisp Brilliant prompt header
            HStack(alignment: .center, spacing: 8) {
                Image(systemName: isSolved ? "checkmark.seal.fill" : "sparkles")
                    .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                    .foregroundStyle(isSolved ? palette.jade : palette.accent)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce.byLayer, value: isSolved)
                    .symbolEffectsRemoved(reduceMotion)
                    .accessibilityHidden(true)

                Text("猜猜下一秒会变成啥？")
                    .font(EditorialFonts.scaled(
                        16,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        scale: fontScale
                    ))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.88)

                Spacer(minLength: 0)
            }

            // 3 Deterministic, Tactile Candidate Expression Cards (100% Touch-First — Zero Keycaps)
            VStack(alignment: .leading, spacing: 9) {
                ForEach(Array(step.predictionOptions.enumerated()), id: \.element.id) { idx, option in
                    let isWrong = wrongOptionIds.contains(option.id)
                    let isCorrectRevealed = isSolved && option.isCorrect
                    let shakeTrigger = shakeTriggerByOptionId[option.id] ?? 0
                    let badgeText = Self.optionLabels[safe: idx] ?? "\(idx + 1)"

                    let fillSurface: Color = {
                        if isCorrectRevealed { return palette.jadeTint }
                        if isWrong { return palette.vermilionTint }
                        return palette.folio
                    }()

                    let borderColor: Color = {
                        if isCorrectRevealed { return palette.jade.opacity(0.70) }
                        if isWrong { return palette.vermilion.opacity(0.60) }
                        return palette.isHighContrast ? palette.structuralRule : palette.hairline
                    }()

                    let badgeBg: Color = {
                        if isCorrectRevealed { return palette.jade }
                        if isWrong { return palette.vermilion }
                        return palette.linen
                    }()

                    let badgeFg: Color = (isCorrectRevealed || isWrong) ? palette.accentForeground : palette.secondaryInk

                    Button {
                        onPickOption(option)
                    } label: {
                        HStack(alignment: .center, spacing: 12) {
                            Group {
                                if isCorrectRevealed {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 12, weight: .bold))
                                } else if isWrong {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 11.5, weight: .bold))
                                } else {
                                    Text(badgeText)
                                        .font(EditorialFonts.scaledCode(12.5, weight: .semibold, scale: fontScale))
                                }
                            }
                            .foregroundStyle(badgeFg)
                            .frame(width: max(26, round(26 * fontScale.scaleMultiplier)), height: max(26, round(26 * fontScale.scaleMultiplier)))
                            .background(
                                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                    .fill(badgeBg)
                            )
                            .accessibilityHidden(true)

                            Text(option.attributed())
                                .font(EditorialFonts.scaledCode(14.5, weight: isCorrectRevealed ? .semibold : .regular, scale: fontScale))
                                .lineSpacing(4 * fontScale.codeScaleMultiplier)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)

                            if isCorrectRevealed {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(EditorialFonts.scaled(18, weight: .semibold, scale: fontScale))
                                    .foregroundStyle(palette.jade)
                                    .symbolEffect(.bounce.byLayer, value: isCorrectRevealed)
                                    .symbolEffectsRemoved(reduceMotion)
                                    .transition(.scale(scale: 0.65).combined(with: .opacity))
                                    .accessibilityHidden(true)
                            } else if isWrong {
                                Text("差一点")
                                    .font(EditorialFonts.scaled(12, weight: .medium, scale: fontScale))
                                    .foregroundStyle(palette.vermilion)
                                    .fixedSize(horizontal: true, vertical: false)
                                    .transition(.opacity)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .frame(minHeight: 52, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                                .fill(fillSurface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                                .strokeBorder(
                                    borderColor,
                                    lineWidth: (isCorrectRevealed || isWrong || palette.isHighContrast) ? 1.25 : 0.6
                                )
                        )
                        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
                        .contentShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                            value: isCorrectRevealed
                        )
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                            value: isWrong
                        )
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.978, pressedOpacity: 0.88))
                    .hoverEffect(.highlight)
                    .disabled(isSolved)
                    .opacity(isSolved && !isCorrectRevealed ? 0.52 : 1.0)
                    .editorialShake(trigger: shakeTrigger, amplitude: 7)
                    .accessibilityLabel("候选项 \(badgeText)：\(option.expression)")
                    .accessibilityValue(isCorrectRevealed ? "预测正确" : (isWrong ? "暂不匹配，可重新选择" : "轻点预测"))
                }
            }
            .studioArchitecturalSettle("\(variantId)-predict-\(step.index)", offsetY: 6, animation: EditorialMotion.heroMorph)

            // Socratic Constructive Hint (revealed smoothly on wrong guess — encouraging, non-punitive!)
            EditorialFluidReveal(isExpanded: !wrongOptionIds.isEmpty && !isSolved) {
                let wrongNudge = CompanionVoice.reductionWrongPredict(
                    key: "\(variantId)::\(step.index)::\(wrongOptionIds.count)"
                )
                let detailedHint: String = {
                    if let cue = activeMisconceptionHint?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !cue.isEmpty {
                        return "\(cue)\n\n\(wrongNudge.hint)"
                    }
                    return wrongNudge.hint
                }()

                if isCompactWidth {
                    CompactInlineFeedbackCallout(
                        tone: .error,
                        shortMessage: wrongNudge.headline,
                        whyTitle: "为什么？",
                        detailedExplanation: detailedHint,
                        initiallyExpanded: false
                    )
                    .id("\(variantId)-\(step.index)-\(activeMisconceptionHint ?? "hint")")
                } else {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Image(systemName: "lightbulb.max.fill")
                                .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.accent)
                                .accessibilityHidden(true)
                            Text("\(wrongNudge.headline) · \(step.rule)")
                                .font(EditorialFonts.scaled(13.5, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.accent)
                        }

                        Text(detailedHint)
                            .font(EditorialFonts.scaledFootnote(fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .lineSpacing(4 * fontScale.scaleMultiplier)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.leading, 17)
                    .padding(.trailing, 14)
                    .padding(.vertical, 11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(palette.accent)
                            .frame(width: 3)
                            .accessibilityHidden(true)
                    }
                    .background(palette.accentTint)
                    .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
                }
            }

            // Celebratory Jade Bar on Correct Guess (open left-rail architectural callout)
            EditorialFluidReveal(isExpanded: isSolved) {
                HStack(alignment: .center, spacing: 12) {
                    if showVerificationLottie && !reduceMotion {
                        StudioVerificationLottieBadge(size: 26, isPlaying: true)
                            .id(verificationLottieId)
                    } else {
                        Image(systemName: "checkmark.seal.fill")
                            .font(EditorialFonts.scaled(18, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.jade)
                            .accessibilityHidden(true)
                    }

                    Text("猜对了！· \(step.rule)")
                        .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.jade)
                        .lineLimit(2)

                    Spacer(minLength: 8)

                    if !isCompactWidth {
                        Button {
                            onAdvanceNext()
                        } label: {
                            HStack(spacing: 4) {
                                Text("冲下一步")
                                Image(systemName: "arrow.right")
                                    .accessibilityHidden(true)
                            }
                        }
                        .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                        .fixedSize()
                    }
                }
                .padding(.leading, 17)
                .padding(.trailing, 14)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(palette.jade)
                        .frame(width: 3)
                        .accessibilityHidden(true)
                }
                .background(palette.jadeTint.opacity(0.75))
                .clipShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
            }
        }
        .padding(.top, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: isSolved) { _, solved in
            if solved && !reduceMotion {
                verificationLottieId &+= 1
                showVerificationLottie = true
                verificationDismissTask?.cancel()
                verificationDismissTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 550_000_000)
                    guard !Task.isCancelled else { return }
                    showVerificationLottie = false
                    verificationDismissTask = nil
                }
            } else if !solved {
                verificationDismissTask?.cancel()
                verificationDismissTask = nil
                showVerificationLottie = false
            }
        }
        .onChange(of: step.index) { _, _ in
            verificationDismissTask?.cancel()
            verificationDismissTask = nil
            showVerificationLottie = false
        }
        .onDisappear {
            verificationDismissTask?.cancel()
            verificationDismissTask = nil
            showVerificationLottie = false
        }
    }
}

struct ReductionPredictCompletionBanner: View {
    let variant: PreparedReductionVariant
    let totalVariants: Int
    let currentVariantIndex: Int
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let onReplay: () -> Void
    let onNextVariant: (() -> Void)?

    var body: some View {
        let feedback = CompanionVoice.reductionNormalForm(key: variant.id)

        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: "checkmark.circle.fill")
                    .font(EditorialFonts.scaled(20, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.jade)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(feedback.title)
                        .font(EditorialFonts.scaledCardTitle(fontScale))
                        .foregroundStyle(palette.ink)

                    Text(feedback.subtitle)
                        .font(EditorialFonts.scaledCaption(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)
            }

            HStack(spacing: 10) {
                Button {
                    onReplay()
                } label: {
                    Label("再来一轮", systemImage: "arrow.counterclockwise")
                }
                .buttonStyle(EditorialOutlineButtonStyle(compact: true))

                if let onNextVariant, totalVariants > 1 {
                    Button {
                        onNextVariant()
                    } label: {
                        HStack(spacing: 5) {
                            Text("换个版本对比 (\(currentVariantIndex + 1)/\(totalVariants))")
                            Image(systemName: "arrow.right")
                                .accessibilityHidden(true)
                        }
                    }
                    .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                }

                Spacer(minLength: 0)
            }
        }
        .padding(.leading, 19)
        .padding(.trailing, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(palette.jade)
                .frame(width: 3)
                .accessibilityHidden(true)
        }
        .background(palette.jadeTint.opacity(0.65), in: RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
    }
}

// MARK: - Tier 2A: GPU-Scaled Progress Scrubber (Zero GeometryReader)

struct ReductionProgressScrubber: View, Equatable {
    let variantId: String
    let steps: [PreparedReductionStep]
    let currentIndex: Int
    let hideRuleSpoiler: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let reduceMotion: Bool
    let showStepCounter: Bool
    let compactTrackHeight: CGFloat?
    let onJump: (Int) -> Void
    let onScrub: (Int) -> Void

    @State private var trackWidth: CGFloat = 1
    @State private var lastScrubbedIndex: Int = -1

    init(
        variantId: String,
        steps: [PreparedReductionStep],
        currentIndex: Int,
        hideRuleSpoiler: Bool,
        palette: EditorialPalette,
        fontScale: ReaderFontScale,
        reduceMotion: Bool,
        showStepCounter: Bool = true,
        compactTrackHeight: CGFloat? = nil,
        onJump: @escaping (Int) -> Void,
        onScrub: @escaping (Int) -> Void
    ) {
        self.variantId = variantId
        self.steps = steps
        self.currentIndex = currentIndex
        self.hideRuleSpoiler = hideRuleSpoiler
        self.palette = palette
        self.fontScale = fontScale
        self.reduceMotion = reduceMotion
        self.showStepCounter = showStepCounter
        self.compactTrackHeight = compactTrackHeight
        self.onJump = onJump
        self.onScrub = onScrub
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.variantId == rhs.variantId
            && lhs.currentIndex == rhs.currentIndex
            && lhs.hideRuleSpoiler == rhs.hideRuleSpoiler
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.reduceMotion == rhs.reduceMotion
            && lhs.showStepCounter == rhs.showStepCounter
            && lhs.compactTrackHeight == rhs.compactTrackHeight
            && lhs.steps.count == rhs.steps.count
    }

    private var isAtLastStep: Bool {
        steps.isEmpty || currentIndex >= steps.count - 1
    }

    var body: some View {
        let count = max(steps.count, 1)

        VStack(alignment: .leading, spacing: 2) {
            Group {
                if let compactHeight = compactTrackHeight {
                    // Compact iPhone: Duolingo specular surging progress bar with full tap & drag scrub support
                    let stepProgress = Double(min(currentIndex + 1, count)) / Double(count)
                    let surgeFillColor: Color = isAtLastStep
                        ? palette.jade
                        : DuolingoTactileIconKind.reduction.faceColor

                    ZStack(alignment: .center) {
                        DuolingoSpecularProgressBar(
                            progress: stepProgress,
                            fillColor: surgeFillColor,
                            trackColor: palette.linen,
                            height: 8
                        )

                        if count > 1 && count <= 10 {
                            HStack(spacing: 0) {
                                ForEach(0..<count, id: \.self) { idx in
                                    if idx > 0 {
                                        Spacer(minLength: 0)
                                        Circle()
                                            .fill(
                                                idx <= currentIndex
                                                    ? Color.white.opacity(0.45)
                                                    : palette.canvas.opacity(palette.isDark ? 0.35 : 0.70)
                                            )
                                            .frame(width: 3, height: 3)
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 6)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: compactHeight)
                    .contentShape(Rectangle())
                    .onTapGesture { location in
                        let ratio = min(max(location.x / max(trackWidth, 1), 0), 0.9999)
                        let target = min(max(Int(ratio * CGFloat(count)), 0), count - 1)
                        onJump(target)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("归约进度，第 \(currentIndex + 1) 步，共 \(count) 步")
                    .accessibilityValue("\(Int((stepProgress * 100).rounded()))%")
                } else {
                    HStack(spacing: 5) {
                        ForEach(steps) { step in
                            let isCurrent = step.index == currentIndex
                            let isCompleted = step.index < currentIndex
                            let barColor: Color = {
                                if isCurrent {
                                    return step.isFinalStep ? palette.jade : palette.accent
                                }
                                if isCompleted {
                                    return palette.accent.opacity(0.46)
                                }
                                return palette.linen
                            }()

                            ZStack {
                                Capsule()
                                    .fill(barColor)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 6)
                                    .scaleEffect(x: 1.0, y: isCurrent ? 1.18 : 0.72, anchor: .center)

                                Capsule()
                                    .strokeBorder(barColor.opacity(0.35), lineWidth: 1.5)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 11)
                                    .scaleEffect(
                                        x: (reduceMotion || isCurrent) ? 1.0 : 0.94,
                                        y: (reduceMotion || isCurrent) ? 1.0 : 0.72,
                                        anchor: .center
                                    )
                                    .opacity(isCurrent ? 1.0 : 0.0)
                                    .allowsHitTesting(false)
                                    .accessibilityHidden(true)
                            }
                            .frame(height: EditorialMetrics.minTapTarget)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                onJump(step.index)
                            }
                            .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : [.isButton])
                            .accessibilityLabel(
                                hideRuleSpoiler && step.index >= currentIndex
                                    ? "跳转至第 \(step.index + 1) 步"
                                    : "跳转至第 \(step.index + 1) 步：\(step.rule)"
                            )
                        }
                    }
                    .animation(EditorialMotion.resolve(ReductionChoreography.stepMorph, reduceMotion: reduceMotion), value: currentIndex)
                }
            }
            .onGeometryChange(for: CGFloat.self) { proxy in
                max(proxy.size.width, 1)
            } action: { width in
                trackWidth = width
            }
            .gesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { value in
                        let ratio = min(max(value.location.x / max(trackWidth, 1), 0), 0.9999)
                        let target = min(max(Int(ratio * CGFloat(count)), 0), count - 1)
                        if target != lastScrubbedIndex {
                            lastScrubbedIndex = target
                            onScrub(target)
                        }
                    }
                    .onEnded { _ in
                        lastScrubbedIndex = -1
                    }
            )
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment:
                    if currentIndex < count - 1 { onJump(currentIndex + 1) }
                case .decrement:
                    if currentIndex > 0 { onJump(currentIndex - 1) }
                @unknown default:
                    break
                }
            }

            if showStepCounter {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(currentIndex + 1) / \(count)")
                        .font(EditorialFonts.scaledCode(12.5, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(isAtLastStep ? palette.verified : palette.mutedInk)
                        .contentTransition(.numericText())
                        .animation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion), value: currentIndex)
                        .accessibilityLabel("当前第 \(currentIndex + 1) 步，共 \(count) 步")

                    Spacer(minLength: 8)
                }
            }
        }
    }
}

// MARK: - Tier 2B: Single-Row Native Transport Bar (NEVER Wraps Text!)

struct ReductionTransportBar: View, Equatable {
    let isAtFirstStep: Bool
    let isAtLastStep: Bool
    let isAutoPlaying: Bool
    let isPredictMode: Bool
    let playbackSpeed: PlaybackSpeed
    let compact: Bool
    var isCompactPhoneLayout: Bool = false
    let showButtonTitles: Bool
    let palette: EditorialPalette
    let reduceMotion: Bool
    let onReset: () -> Void
    let onPrevious: () -> Void
    let onTogglePlay: () -> Void
    let onNext: () -> Void
    let onSelectSpeed: (PlaybackSpeed) -> Void

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.isAtFirstStep == rhs.isAtFirstStep
            && lhs.isAtLastStep == rhs.isAtLastStep
            && lhs.isAutoPlaying == rhs.isAutoPlaying
            && lhs.isPredictMode == rhs.isPredictMode
            && lhs.playbackSpeed == rhs.playbackSpeed
            && lhs.compact == rhs.compact
            && lhs.isCompactPhoneLayout == rhs.isCompactPhoneLayout
            && lhs.showButtonTitles == rhs.showButtonTitles
            && lhs.palette == rhs.palette
            && lhs.reduceMotion == rhs.reduceMotion
    }

    var body: some View {
        if isCompactPhoneLayout {
            compactPhoneTransportRow
        } else {
            regularTransportRow
        }
    }

    /// Compact iPhone transport dock: fits cleanly inside <= 350pt with ZERO `.fixedSize()` overflow
    /// and every single control >= 44×44pt (`[↺ 44]` `[‹ 44]` `[▶ 自动演进 flex]` `[› 44]` `[1x 44]`).
    private var compactPhoneTransportRow: some View {
        HStack(spacing: 8) {
            // [↺ 44pt] Reset
            compactSquareIconButton(
                systemName: "arrow.counterclockwise",
                isDisabled: isAtFirstStep && !isAutoPlaying,
                accessibilityLabel: "重置到第 1 步",
                action: onReset
            )

            // [‹ 44pt] Previous
            compactSquareIconButton(
                systemName: "chevron.left",
                isDisabled: isAtFirstStep,
                accessibilityLabel: "上一步",
                action: onPrevious
            )

            if !isPredictMode {
                compactPlayPauseButton
            } else {
                Spacer(minLength: 4)
            }

            // [› 44pt] Next / Skip
            compactSquareIconButton(
                systemName: "chevron.right",
                isDisabled: isAtLastStep,
                accessibilityLabel: isPredictMode ? "跳过本步直接查看下一步" : "下一步",
                action: onNext
            )

            if !isPredictMode {
                compactSpeedMenu
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var compactPlayPauseButton: some View {
        // [▶ 自动演进 / 暂停] Flexible primary Duolingo 2.5D tactile pill
        Button(action: onTogglePlay) {
            HStack(spacing: 6) {
                Image(systemName: isAutoPlaying ? "pause.fill" : "play.fill")
                    .font(.subheadline.weight(.bold))
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: isAutoPlaying)
                    .symbolEffectsRemoved(reduceMotion)
                    .accessibilityHidden(true)
                Text(isAutoPlaying ? "先停一下" : "自动拆解")
                    .font(.subheadline.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(DuolingoTactileButtonStyle(kind: .reduction, cornerRadius: 12, lipHeight: 3, compact: true))
        .frame(maxWidth: .infinity)
        .accessibilityLabel(isAutoPlaying ? "暂停自动演进" : "开始自动演进")
    }

    private var compactSpeedMenu: some View {
        // [1x 44pt] Compact Speed Menu
        Menu {
            speedMenuItems
        } label: {
            Text(playbackSpeed.label)
                .font(EditorialFonts.monoNumeral)
                .fontWeight(.semibold)
                .foregroundStyle(palette.secondaryInk)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
                .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(palette.folio)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            palette.isHighContrast ? palette.structuralRule : palette.hairline,
                            lineWidth: palette.isHighContrast ? 1.25 : 0.75
                        )
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.88))
        .accessibilityLabel("演进倍速：\(playbackSpeed.label)")
    }

    private func compactSquareIconButton(
        systemName: String,
        isDisabled: Bool,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.ink)
                .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(palette.folio)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            palette.isHighContrast ? palette.structuralRule : palette.hairline,
                            lineWidth: palette.isHighContrast ? 1.25 : 0.75
                        )
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.95, pressedOpacity: 0.86))
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.40 : 1.0)
        .accessibilityLabel(accessibilityLabel)
    }

    private var regularTransportRow: some View {
        HStack(spacing: compact ? 8 : 10) {
            // Reset
            StudioResetButton(
                isDisabled: isAtFirstStep && !isAutoPlaying,
                reduceMotion: reduceMotion,
                accessibilityLabel: "重置到第 1 步",
                action: onReset
            )
            .fixedSize()

            regularPreviousButton

            if !isPredictMode {
                regularPlayPauseButton
            }

            regularNextButton

            Spacer(minLength: 8)

            if !isPredictMode {
                regularSpeedMenu
            }
        }
    }

    private var regularPreviousButton: some View {
        Button(action: onPrevious) {
            HStack(spacing: 5) {
                Image(systemName: "chevron.left")
                    .font(.caption.weight(.semibold))
                    .accessibilityHidden(true)
                if showButtonTitles {
                    Text("上一步")
                        .lineLimit(1)
                }
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(EditorialOutlineButtonStyle(compact: compact))
        .fixedSize()
        .disabled(isAtFirstStep)
        .opacity(isAtFirstStep ? 0.42 : 1.0)
        .accessibilityLabel("上一步")
    }

    private var regularPlayPauseButton: some View {
        // Prominent Play / Pause (Observe mode only — never spoils predictions!)
        Button(action: onTogglePlay) {
            HStack(spacing: 6) {
                Image(systemName: isAutoPlaying ? "pause.fill" : "play.fill")
                    .font(.caption.weight(.semibold))
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: isAutoPlaying)
                    .symbolEffectsRemoved(reduceMotion)
                    .accessibilityHidden(true)
                Text(isAutoPlaying ? "先停一下" : "自动拆解")
                    .contentTransition(.opacity)
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
                        value: isAutoPlaying
                    )
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(EditorialPrimaryButtonStyle(compact: compact))
        .fixedSize()
        .accessibilityLabel(isAutoPlaying ? "暂停自动演进" : "开始自动演进")
    }

    private var regularNextButton: some View {
        Button(action: onNext) {
            HStack(spacing: 5) {
                if showButtonTitles {
                    Text(isPredictMode ? "先偷看" : "拆下一步")
                        .lineLimit(1)
                }
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(EditorialOutlineButtonStyle(compact: compact))
        .fixedSize()
        .disabled(isAtLastStep)
        .opacity(isAtLastStep ? 0.42 : 1.0)
        .accessibilityLabel(isPredictMode ? "跳过本步直接查看下一步" : "下一步")
    }

    private var regularSpeedMenu: some View {
        // Compact native Speed Menu (>= 44pt touch target, aligned with transport controls)
        Menu {
            speedMenuItems
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "gauge.with.needle")
                    .font(.caption.weight(.semibold))
                    .symbolEffect(.bounce, value: playbackSpeed)
                    .symbolEffectsRemoved(reduceMotion)
                    .accessibilityHidden(true)
                Text(playbackSpeed.label)
                    .font(EditorialFonts.monoNumeral)
                    .fontWeight(.semibold)
                    .contentTransition(.numericText())
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                        value: playbackSpeed
                    )
                    .lineLimit(1)
            }
            .foregroundStyle(palette.secondaryInk)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: compact ? 36 : EditorialMetrics.minTapTarget)
            .background(palette.folio, in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
            )
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .fixedSize(horizontal: true, vertical: false)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.88))
        .hoverEffect(.highlight)
        .accessibilityLabel("演进倍速：\(playbackSpeed.label)")
    }

    @ViewBuilder
    private var speedMenuItems: some View {
        ForEach(PlaybackSpeed.allCases) { speed in
            Button {
                onSelectSpeed(speed)
            } label: {
                if playbackSpeed == speed {
                    Label(speed.menuTitle, systemImage: "checkmark")
                } else {
                    Text(speed.menuTitle)
                }
            }
        }
    }
}

// MARK: - Tier 3A: Open Hairline-Ruled Step Insight Section (Zero Boxed Carditis)

struct ReductionStepInsightPanel: View, Equatable {
    let step: PreparedReductionStep
    let variantSummary: String
    let compact: Bool
    let hideSpoiler: Bool
    let showTopDivider: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.step == rhs.step
            && lhs.variantSummary == rhs.variantSummary
            && lhs.compact == rhs.compact
            && lhs.hideSpoiler == rhs.hideSpoiler
            && lhs.showTopDivider == rhs.showTopDivider
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.legibilityWeight == rhs.legibilityWeight
    }

    var body: some View {
        let style = step.presentation

        VStack(alignment: .leading, spacing: 14) {
            if showTopDivider {
                HairlineDivider()
            }

            if hideSpoiler {
                // Spoiler-free active learning state directly on open studio canvas
                HStack(spacing: 8) {
                    Image(systemName: "eye.slash")
                        .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.accent)
                        .accessibilityHidden(true)
                    Text("先猜一猜，答完立马揭晓背后原理～")
                        .font(EditorialFonts.scaled(
                            15,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        ))
                        .foregroundStyle(palette.secondaryInk)
                }
                .padding(.vertical, 2)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                // Open architectural Step Insight section directly on canvas (zero boxed card!)
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .center, spacing: 8) {
                        Circle()
                            .fill(style.accentColor(in: palette))
                            .frame(width: 6.5, height: 6.5)
                            .accessibilityHidden(true)

                        EditorialInlineText(
                            step.rule,
                            font: EditorialFonts.scaled(
                                16.5,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            ),
                            color: palette.ink,
                            codePointSize: 14,
                            lineSpacing: 2,
                            lineLimit: 2,
                            showCodeBackground: false
                        )

                        Spacer(minLength: 0)
                    }

                    EditorialInlineText(
                        step.explanation,
                        font: EditorialFonts.bodyProse,
                        color: palette.secondaryInk,
                        codePointSize: 14.5,
                        lineSpacing: 6.5
                    )
                    .fixedSize(horizontal: false, vertical: true)

                    if let heapNote = step.trimmedHeapNote {
                        let accent = style.accentColor(in: palette)
                        let tint = style.tintColor(in: palette)

                        // Quiet open left-rail architectural callout (overlay rail guarantees 0 vertical stretch)
                        HStack(alignment: .firstTextBaseline, spacing: 7) {
                            Image(systemName: "memorychip")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(accent)
                                .accessibilityHidden(true)

                            EditorialInlineText(
                                heapNote,
                                font: EditorialFonts.scaledCode(13, scale: fontScale),
                                color: palette.ink,
                                codePointSize: 13,
                                lineSpacing: 4,
                                showCodeBackground: false
                            )
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.leading, 14.5)
                        .padding(.trailing, 10)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .overlay(alignment: .leading) {
                            Capsule(style: .continuous)
                                .fill(accent)
                                .frame(width: 2.5)
                                .padding(.vertical, 2)
                                .accessibilityHidden(true)
                        }
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                .fill(tint.opacity(palette.isDark ? 0.36 : 0.45))
                        )
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("堆与求值状态：\(heapNote)")
                    }
                }
                .studioArchitecturalSettle("\(step.index)-\(hideSpoiler)", offsetY: 5, animation: ReductionChoreography.stepMorph)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            // Calm variant focus summary below (open hairline-ruled, studio mode only)
            if !compact && !variantSummary.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HairlineDivider()

                    EditorialInlineText(
                        variantSummary,
                        font: EditorialFonts.captionProse,
                        color: palette.secondaryInk,
                        codePointSize: 13.5,
                        lineSpacing: 5
                    )
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Tier 3B: Open Hairline-Ruled Interactive Equational Proof Ledger (Zero Boxed Carditis)

struct ReductionProofLedger: View, Equatable {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let variantId: String
    let steps: [PreparedReductionStep]
    let currentIndex: Int
    let isPredictMode: Bool
    let revealedMaxIndex: Int
    let showTopDivider: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let onSelectStep: (Int) -> Void

    init(
        variantId: String,
        steps: [PreparedReductionStep],
        currentIndex: Int,
        isPredictMode: Bool,
        revealedMaxIndex: Int,
        showTopDivider: Bool,
        palette: EditorialPalette,
        fontScale: ReaderFontScale,
        legibilityWeight: LegibilityWeight?,
        onSelectStep: @escaping (Int) -> Void
    ) {
        self.variantId = variantId
        self.steps = steps
        self.currentIndex = currentIndex
        self.isPredictMode = isPredictMode
        self.revealedMaxIndex = revealedMaxIndex
        self.showTopDivider = showTopDivider
        self.palette = palette
        self.fontScale = fontScale
        self.legibilityWeight = legibilityWeight
        self.onSelectStep = onSelectStep
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.variantId == rhs.variantId
            && lhs.steps.count == rhs.steps.count
            && lhs.currentIndex == rhs.currentIndex
            && lhs.isPredictMode == rhs.isPredictMode
            && lhs.revealedMaxIndex == rhs.revealedMaxIndex
            && lhs.showTopDivider == rhs.showTopDivider
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.legibilityWeight == rhs.legibilityWeight
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if showTopDivider {
                HairlineDivider()
            }

            Text("完整拆解足迹")
                .font(EditorialFonts.scaled(
                    15.5,
                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                    scale: fontScale
                ))
                .foregroundStyle(palette.ink)

            // Small deterministic step list (5–15 rows): plain `VStack` + `.fixedSize(horizontal: false, vertical: true)`
            // avoids iPadOS 17 `LazyVStack`-inside-`HStack`-inside-`ScrollView` repeated size re-probing.
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(steps.enumerated()), id: \.element.id) { idx, step in
                    let isMasked = isPredictMode && step.index > revealedMaxIndex

                    ReductionLedgerRow(
                        step: step,
                        isCurrent: step.index == currentIndex,
                        isVisited: step.index < currentIndex,
                        isMasked: isMasked,
                        palette: palette,
                        fontScale: fontScale,
                        reduceMotion: reduceMotion,
                        onSelect: { onSelectStep(step.index) }
                    )
                    .equatable()

                    if idx < steps.count - 1 {
                        HairlineDivider()
                            .opacity(0.45)
                    }
                }
            }
            .padding(4)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .fill(palette.folio)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.1 : 0.5)
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct ReductionLedgerRow: View, Equatable {
    let step: PreparedReductionStep
    let isCurrent: Bool
    let isVisited: Bool
    let isMasked: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let reduceMotion: Bool
    let onSelect: () -> Void

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.step == rhs.step
            && lhs.isCurrent == rhs.isCurrent
            && lhs.isVisited == rhs.isVisited
            && lhs.isMasked == rhs.isMasked
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.reduceMotion == rhs.reduceMotion
    }

    var body: some View {
        let indicatorColor = step.isFinalStep ? palette.verified : palette.accent

        Button(action: onSelect) {
            HStack(alignment: .top, spacing: 10) {
                // Crisp 3pt pure-GPU active indicator rail synced with step metamorphosis spring
                Capsule()
                    .fill(indicatorColor)
                    .scaleEffect(y: (!reduceMotion && !isCurrent) ? 0.26 : 1.0, anchor: .center)
                    .opacity(isCurrent ? 1.0 : 0.0)
                    .animation(EditorialMotion.resolve(ReductionChoreography.stepMorph, reduceMotion: reduceMotion), value: isCurrent)
                    .frame(width: 3, height: 22)
                    .padding(.top, 1)
                    .accessibilityHidden(true)

                Text(step.stepNumberLabel)
                    .font(EditorialFonts.scaledCode(12.5, weight: isCurrent ? .semibold : .regular, scale: fontScale).monospacedDigit())
                    .foregroundStyle(isCurrent ? indicatorColor : (isVisited ? palette.secondaryInk : palette.mutedInk))
                    .frame(width: max(22, fontScale.scaledCodePoints(22)), alignment: .leading)
                    .padding(.top, 1)

                if isMasked {
                    HStack(spacing: 6) {
                        Image(systemName: "lock.fill")
                            .font(.caption2)
                            .foregroundStyle(palette.mutedInk)
                            .accessibilityHidden(true)
                        Text("猜完解锁")
                            .font(EditorialFonts.scaledFootnote(fontScale))
                            .foregroundStyle(palette.mutedInk)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 2)
                    .transition(.opacity)
                } else {
                    VStack(alignment: .leading, spacing: 3.5) {
                        composedExpressionText
                            .font(EditorialFonts.scaledCode(13, scale: fontScale))
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)

                        Text(step.rule)
                            .font(EditorialFonts.scaled(11.5, scale: fontScale))
                            .foregroundStyle(isCurrent ? palette.secondaryInk : palette.mutedInk)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 4)))
                }
            }
            .animation(
                EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
                value: isMasked
            )
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(palette.tintedSelectionFill)
                    .scaleEffect(x: (!reduceMotion && !isCurrent) ? 0.985 : 1.0, y: 1.0, anchor: .leading)
                    .opacity(isCurrent ? 1.0 : 0.0)
                    .animation(EditorialMotion.resolve(ReductionChoreography.stepMorph, reduceMotion: reduceMotion), value: isCurrent)
            }
            .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        }
        .buttonStyle(StudioSidebarRowButtonStyle(reduceMotion: reduceMotion))
        .hoverEffect(.highlight)
        .disabled(isMasked)
        .opacity(isMasked ? 0.65 : 1.0)
        .accessibilityLabel(
            isMasked
                ? "第 \(step.index + 1) 步，尚未解锁"
                : "第 \(step.index + 1) 步，\(step.rule)，表达式 \(step.fullExpression)"
        )
        .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : [.isButton])
    }

    private var composedExpressionText: Text {
        let baseColor = isCurrent ? palette.ink : palette.secondaryInk
        let highlightColor: Color = {
            if step.isFinalStep { return palette.jade }
            if isCurrent { return palette.vermilion }
            return palette.ink
        }()
        return Text(step.before).foregroundStyle(baseColor)
            + Text(step.redex).foregroundStyle(highlightColor).bold()
            + Text(step.after).foregroundStyle(baseColor)
    }
}

// MARK: - Rule Kind Semantic Presentation (Strict 2+1 Studio Palette)

struct RuleKindPresentation: Equatable, Sendable {
    let semanticBadgeTitle: String
    let badgeTone: EditorialBadgeTone
    let systemImage: String
    private let normalizedKind: String
    private let isFinalStep: Bool

    init(kind: String, isFinalStep: Bool) {
        self.normalizedKind = kind.lowercased()
        self.isFinalStep = isFinalStep

        // Final Normal Form strictly uses Muted Sage (.verified)
        if isFinalStep && (self.normalizedKind == "normal" || self.normalizedKind == "nf" || self.normalizedKind == "share") {
            self.semanticBadgeTitle = "拆到底啦"
            self.badgeTone = .verified
            self.systemImage = "checkmark.seal"
            return
        }

        switch self.normalizedKind {
        // Muted Rose-Terracotta strictly for Thunk / space-leak allocation warnings
        case "thunk":
            self.semanticBadgeTitle = "Thunk 挂起"
            self.badgeTone = .warn
            self.systemImage = "tray.full"

        // Signature Indigo strictly for key algebraic & strictness rules
        case "whnf", "strict":
            self.semanticBadgeTitle = "弱头范式"
            self.badgeTone = .accent
            self.systemImage = "bolt.fill"
        case "shortcircuit":
            self.semanticBadgeTitle = "短路求值"
            self.badgeTone = .accent
            self.systemImage = "scissors"
        case "law":
            self.semanticBadgeTitle = "代数定律"
            self.badgeTone = .accent
            self.systemImage = "equal.circle"

        // Calm Neutral Ink/Slate for standard structural reduction steps
        case "share":
            self.semanticBadgeTitle = "共享覆写"
            self.badgeTone = .neutral
            self.systemImage = "arrow.triangle.merge"
        case "beta":
            self.semanticBadgeTitle = "β-归约"
            self.badgeTone = .neutral
            self.systemImage = "function"
        case "eta":
            self.semanticBadgeTitle = "η-归约"
            self.badgeTone = .neutral
            self.systemImage = "equal"
        case "pattern":
            self.semanticBadgeTitle = "模式匹配"
            self.badgeTone = .neutral
            self.systemImage = "square.grid.2x2"
        case "desugar":
            self.semanticBadgeTitle = "语法去糖"
            self.badgeTone = .neutral
            self.systemImage = "wand.and.stars"
        case "fix", "corecursion":
            self.semanticBadgeTitle = "不动点展开"
            self.badgeTone = .neutral
            self.systemImage = "infinity"

        // Muted Sage strictly for Normal Form
        case "normal", "nf":
            self.semanticBadgeTitle = "拆到底啦"
            self.badgeTone = .verified
            self.systemImage = "checkmark.seal"

        default:
            self.semanticBadgeTitle = isFinalStep ? "拆到底啦" : "等式归约"
            self.badgeTone = isFinalStep ? .verified : .neutral
            self.systemImage = isFinalStep ? "checkmark.seal" : "arrow.right.circle"
        }
    }

    /// Strict 2+1 redex underline color: Muted Rose-Terracotta for active redex, Muted Sage for Normal Form.
    func redexColor(in palette: EditorialPalette) -> Color {
        isFinalStep ? palette.jade : palette.vermilion
    }

    /// Strict 2+1 semantic rule color: Neutral slate for structural rules, Indigo for algebraic focus,
    /// Rose-Terracotta for thunk allocation warnings, and Sage for Normal Form.
    func accentColor(in palette: EditorialPalette) -> Color {
        switch badgeTone {
        case .warn, .fault: return palette.vermilion
        case .verified: return palette.jade
        case .accent: return palette.accent
        case .neutral: return palette.secondaryInk
        }
    }

    func tintColor(in palette: EditorialPalette) -> Color {
        switch badgeTone {
        case .warn, .fault: return palette.vermilionTint
        case .verified: return palette.jadeTint
        case .accent: return palette.accentTint
        case .neutral: return palette.linen
        }
    }
}

// MARK: - Safe Collection Subscript Helper

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

import SwiftUI

// MARK: - Quiet On-Demand Concept Media Disclosure (Collapsed by Default, Zero Idle Overhead, Zero iPadOS 17 Layout Loop)

struct ReductionConceptMediaDrawer: View {
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight

    let scenarioId: String
    let animations: [AnimationManifestItem]
    let containerWidth: CGFloat

    /// Strictly isolated local state so expanding/collapsing triggers ZERO `ReductionDetailView`
    /// or `ReductionStepperView` body re-evaluations and 0.0pt geometry change above the drawer.
    @State private var isExpanded: Bool = false

    init(
        scenarioId: String,
        animations: [AnimationManifestItem],
        containerWidth: CGFloat
    ) {
        self.scenarioId = scenarioId
        self.animations = animations
        self.containerWidth = containerWidth
    }

    private func setExpandedImmediate(_ target: Bool) {
        guard isExpanded != target else { return }
        // Non-animated structural mount/unmount prevents SwiftUI `ScrollView` height-animation
        // relayout and offscreen removal transparency layers on A10X iPadOS 17.7.8; the chevron
        // rotates smoothly on the GPU via its own local `.animation(..., value: isExpanded)`.
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            isExpanded = target
        }
    }

    private func toggleExpanded() {
        StudioHaptics.selection()
        setExpandedImmediate(!isExpanded)
    }

    private func collapseImmediately() {
        setExpandedImmediate(false)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HairlineDivider()

            EditorialFluidDisclosure(
                isExpanded: $isExpanded,
                headerPadding: EdgeInsets(top: 12, leading: 2, bottom: 12, trailing: 2),
                instantBodySwap: true,
                accessibilityExpandLabel: "展开原理动态演示",
                accessibilityCollapseLabel: "收起原理动态演示"
            ) { expanded in
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: expanded ? "play.circle.fill" : "play.circle")
                        .font(EditorialFonts.scaled(16, weight: .semibold, scale: fontScale))
                        .foregroundStyle(expanded ? palette.accent : palette.secondaryInk)
                        .accessibilityHidden(true)

                    Text("原理动态演示")
                        .font(EditorialFonts.scaled(
                            14.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        ))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                }
            } content: {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(animations) { item in
                        ReductionConceptMediaCard(
                            item: item,
                            mediaURL: item.isVideo ? repository.mediaURL(forResource: item.resourceName) : nil,
                            containerWidth: containerWidth
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.top, 8)
                .padding(.bottom, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            // Strictly mounted ONLY while expanded so switching `等式归约 → 交互工坊` OR leaving
            // the Reduction tab immediately collapses the drawer and shuts down all active media.
            if isExpanded {
                ZStack {
                    ReductionSubmodeLeaveEquationalGuard {
                        collapseImmediately()
                    }
                    WorkspaceActiveModeGuard(owningMode: .reduction) {
                        collapseImmediately()
                    }
                }
            }
        }
        .onChange(of: scenarioId) { _, _ in
            collapseImmediately()
        }
        #if DEBUG
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("w24.reduction.debugSetPrincipleExpanded"))) { note in
            if let targetId = note.userInfo?["scenarioId"] as? String, targetId != scenarioId {
                return
            }
            guard let target = note.userInfo?["expanded"] as? Bool else { return }
            setExpandedImmediate(target)
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("W24BenchmarkToggleReductionPrinciple"))) { note in
            if let explicit = note.userInfo?["expanded"] as? Bool {
                setExpandedImmediate(explicit)
            } else {
                toggleExpanded()
            }
        }
        #endif
    }
}

// MARK: - Shallow Editorial Metadata Subviews for `ReductionConceptMediaCard`

struct ReductionConceptHeaderView: View {
    let item: AnimationManifestItem
    let showStopVideoButton: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let onStopVideo: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    EditorialBadge(
                        item.isVideo ? "概念精讲短片" : "交互动态图解",
                        tone: .neutral,
                        systemImage: item.isVideo ? "film" : "waveform.path.ecg"
                    )

                    if !item.durationLabel.isEmpty {
                        Text(item.durationLabel)
                            .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.mutedInk)
                    }
                }

                EditorialInlineText(
                    item.title,
                    font: EditorialFonts.scaled(
                        17,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        design: .serif,
                        scale: fontScale
                    ),
                    color: palette.ink,
                    codePointSize: 15,
                    lineSpacing: 2,
                    showCodeBackground: false
                )

                if !item.subtitle.isEmpty {
                    EditorialInlineText(
                        item.subtitle,
                        font: EditorialFonts.scaledFootnote(fontScale),
                        color: palette.secondaryInk,
                        codePointSize: 12,
                        lineSpacing: 2,
                        showCodeBackground: false
                    )
                }
            }

            Spacer(minLength: 8)

            if showStopVideoButton {
                Button(action: onStopVideo) {
                    Label("暂停收起", systemImage: "stop.circle")
                        .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(palette.linen, in: Capsule())
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.88))
                .hoverEffect(.highlight)
                .accessibilityLabel("停止并释放视频播放器")
            }
        }
    }
}

struct ReductionConceptTakeawayView: View {
    let takeaway: String
    let isVideo: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?

    var body: some View {
        EditorialInlineText(
            takeaway,
            font: EditorialFonts.scaled(13.5, weight: .medium, scale: fontScale),
            color: palette.ink,
            codePointSize: 13,
            lineSpacing: 3.5,
            alignment: .leading,
            showCodeBackground: false
        )
        .fixedSize(horizontal: false, vertical: true)
        .padding(.leading, 11)
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            Capsule()
                .fill(isVideo ? palette.accent : palette.jade)
                .frame(width: 2.5)
                .padding(.vertical, 3)
                .accessibilityHidden(true)
        }
    }
}

struct ReductionConceptStoryBeatsView: View {
    let beats: [ConceptStoryBeat]
    let isVideo: Bool
    let isLottiePlaying: Bool
    let hasActiveVideoPlayer: Bool
    let activeVideoBeatId: String?
    let activeLottieIndex: Int
    let canPlayVideo: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let onSelectBeat: (ConceptStoryBeat) -> Void

    var body: some View {
        let activeVideoIndex = beats.firstIndex { $0.id == activeVideoBeatId }

        VStack(alignment: .leading, spacing: 0) {
            HairlineDivider()
                .padding(.bottom, 10)

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(isVideo ? "分幕讲解" : "分阶段讲解")
                    .font(
                        EditorialFonts.scaled(
                            12,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(palette.secondaryInk)

                Spacer(minLength: 8)

                if isVideo {
                    if let activeVideoIndex, hasActiveVideoPlayer {
                        Text("\(activeVideoIndex + 1) / \(beats.count)")
                            .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.accent)
                            .lineLimit(1)
                    }
                } else if isLottiePlaying {
                    Text("\(activeLottieIndex + 1) / \(beats.count)")
                        .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.accent)
                        .lineLimit(1)
                }
            }
            .padding(.bottom, 8)

            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(beats.enumerated()), id: \.element.id) { idx, beat in
                    if idx > 0 {
                        HairlineDivider()
                    }
                    ReductionConceptStoryBeatRowView(
                        beat: beat,
                        isVideo: isVideo,
                        isActive: isVideo ? (hasActiveVideoPlayer && activeVideoBeatId == beat.id) : (idx == activeLottieIndex),
                        isPlaying: isVideo ? hasActiveVideoPlayer : isLottiePlaying,
                        isDisabled: isVideo && !canPlayVideo,
                        palette: palette,
                        fontScale: fontScale,
                        legibilityWeight: legibilityWeight,
                        onSelect: { onSelectBeat(beat) }
                    )
                }
            }
        }
    }
}

private struct ReductionConceptStoryBeatRowView: View {
    let beat: ConceptStoryBeat
    let isVideo: Bool
    let isActive: Bool
    let isPlaying: Bool
    let isDisabled: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .center, spacing: 6) {
                    Text(beat.timeRange)
                        .font(EditorialFonts.scaledCode(11, weight: isActive ? .semibold : .medium, scale: fontScale).monospacedDigit())
                        .foregroundStyle(isActive ? palette.accent : palette.mutedInk)

                    Spacer(minLength: 6)

                    Image(systemName: isActive ? (isVideo || isPlaying ? "waveform" : "scope") : (isVideo ? "play.circle" : "arrow.right.circle"))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(isActive ? palette.accent : palette.mutedInk.opacity(0.8))
                        .accessibilityHidden(true)
                }

                EditorialInlineText(
                    beat.title,
                    font: EditorialFonts.scaled(
                        13.5,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        scale: fontScale
                    ),
                    color: isActive ? palette.accent : palette.ink,
                    codePointSize: 13,
                    lineSpacing: 2.5,
                    alignment: .leading,
                    showCodeBackground: false
                )
                .fixedSize(horizontal: false, vertical: true)

                if let formula = beat.formula, !formula.isEmpty {
                    Text(formula)
                        .font(EditorialFonts.scaledCode(12, weight: .medium, scale: fontScale))
                        .foregroundStyle(isActive ? palette.accent : palette.codeAccent)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }

                EditorialInlineText(
                    beat.explanation,
                    font: EditorialFonts.scaled(13, scale: fontScale),
                    color: isActive ? palette.ink : palette.secondaryInk,
                    codePointSize: 12.5,
                    lineSpacing: 3.5,
                    alignment: .leading,
                    showCodeBackground: false
                )
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, 13)
            .padding(.trailing, 8)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(isActive ? palette.accentTint : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.99, pressedOpacity: 0.90))
        .disabled(isDisabled)
    }
}

struct ReductionConceptTagsStripView: View {
    let concepts: [String]
    let palette: EditorialPalette
    let fontScale: ReaderFontScale

    var body: some View {
        HStack(spacing: 6) {
            ForEach(concepts, id: \.self) { concept in
                Text(concept)
                    .font(EditorialFonts.scaledCode(11.5, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(palette.canvas, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                    )
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

import SwiftUI

// MARK: - Pitfall Warning Plates & Cross-Module Link Leaves

struct MonographPitfallCodeStripLeaf: View {
    let label: String
    let surface: PreparedCodeSurface
    let isWrong: Bool
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var forceSingleLine: Bool = false

    init(
        label: String,
        surface: PreparedCodeSurface,
        isWrong: Bool,
        fontScale: ReaderFontScale,
        palette: EditorialPalette
    ) {
        self.label = label
        self.surface = surface
        self.isWrong = isWrong
        self.fontScale = fontScale
        self.palette = palette
    }

    var body: some View {
        let tone = isWrong ? palette.vermilion : palette.jade
        let isCompactWidth = horizontalSizeClass == .compact

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: isWrong ? "xmark.circle.fill" : "checkmark.circle.fill")
                    .font(.caption)
                    .accessibilityHidden(true)
                Text(label)
                    .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale))

                Spacer(minLength: 4)

                if isCompactWidth {
                    MonographCompactWrapTogglePill(
                        forceSingleLine: $forceSingleLine,
                        fontScale: fontScale
                    )
                }
            }
            .foregroundStyle(tone)

            MonographAdaptiveCodeSurface(
                surface: surface,
                palette: palette,
                forceSingleLine: forceSingleLine
            )
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(palette.codeWell)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
    }
}

struct MonographPitfallLeaf: View, Equatable {
    let pitfall: PreparedPitfall
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Capsule(style: .continuous)
                .fill(palette.vermilion)
                .frame(width: 3)
                .padding(.leading, 6)
                .padding(.vertical, 12)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption2)
                            .accessibilityHidden(true)
                        Text("易错点")
                            .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    }
                    .foregroundStyle(palette.vermilion)

                    Text(pitfall.title)
                        .font(EditorialFonts.scaledCardTitle(fontScale))
                        .foregroundStyle(palette.ink)
                }

                MonographProseSurfaceRepresentable(surface: pitfall.bodySurface)
                    .equatable()
                    .frame(maxWidth: .infinity, alignment: .leading)

                if pitfall.wrongSurface != nil || pitfall.rightSurface != nil {
                    if isWideDetail, let wrong = pitfall.wrongSurface, let right = pitfall.rightSurface {
                        HStack(alignment: .top, spacing: 12) {
                            MonographPitfallCodeStripLeaf(label: "常见误写", surface: wrong, isWrong: true, fontScale: fontScale, palette: palette)
                            MonographPitfallCodeStripLeaf(label: "地道写法", surface: right, isWrong: false, fontScale: fontScale, palette: palette)
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            if let wrong = pitfall.wrongSurface {
                                MonographPitfallCodeStripLeaf(label: "常见误写", surface: wrong, isWrong: true, fontScale: fontScale, palette: palette)
                            }
                            if let right = pitfall.rightSurface {
                                MonographPitfallCodeStripLeaf(label: "地道写法", surface: right, isWrong: false, fontScale: fontScale, palette: palette)
                            }
                        }
                    }
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 20)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(
            // Adaptive opaque paper-vermilion wash eliminates offscreen alpha compositing & dark-mode body diff on A10X
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.pitfallBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.vermilion.opacity(palette.isHighContrast ? 0.50 : 0.22), lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
    }
}

struct MonographCrossLinksView: View {
    let links: PreparedCrossLinks

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isNextStepSkipped: Bool = false

    init(links: PreparedCrossLinks) {
        self.links = links
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if horizontalSizeClass == .compact && !isNextStepSkipped {
                compactFeaturedNextStepCard
            }

            if !links.reductions.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("归约步进")
                        .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                    EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                        ForEach(links.reductions) { item in
                            StudioCrossLinkPill(
                                destination: .reduction,
                                title: item.label,
                                prominence: .subtle,
                                reduceMotion: reduceMotion,
                                tint: palette.accent
                            ) {
                                ReaderInteractiveTapGate.markHandled()
                                store.jumpToReduction(item.target)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            if !links.playgrounds.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("交互工坊")
                        .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                    EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                        ForEach(links.playgrounds) { item in
                            StudioCrossLinkPill(
                                destination: .playground,
                                title: item.label,
                                prominence: .subtle,
                                reduceMotion: reduceMotion,
                                tint: palette.accent
                            ) {
                                ReaderInteractiveTapGate.markHandled()
                                store.jumpToPlayground(item.kind)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            if !links.typeclasses.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("类型类图谱")
                        .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                    EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                        ForEach(links.typeclasses) { item in
                            StudioCrossLinkPill(
                                destination: .typeclass,
                                title: item.label,
                                prominence: .subtle,
                                reduceMotion: reduceMotion,
                                tint: palette.accent
                            ) {
                                ReaderInteractiveTapGate.markHandled()
                                store.jumpToTypeclass(item.target)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            if !links.hackageRefs.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Hackage 签名")
                        .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(links.hackageRefs) { item in
                                StudioCrossLinkPill(
                                    destination: .hackage,
                                    title: item.label,
                                    prominence: .subtle,
                                    reduceMotion: reduceMotion
                                ) {
                                    ReaderInteractiveTapGate.markHandled()
                                    store.jumpToHackageCurated(id: item.target)
                                }
                                .accessibilityLabel("在 Hackage 中查看 \(item.label) 签名")
                            }
                        }
                    }
                }
            }
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private var compactFeaturedNextStepCard: some View {
        if let firstTypeclass = links.typeclasses.first {
            CompactNextStepTaskCard(
                eyebrow: "延伸精读 · 类型类图谱",
                title: "在图谱中查看 \(firstTypeclass.label)",
                subtitle: "直观对照抽象层级、最小完备定义与代数定律。",
                iconKind: .graph,
                primaryTitle: "进图谱逛逛",
                skipTitle: "先接着往下读",
                onPrimary: {
                    ReaderInteractiveTapGate.markHandled()
                    store.jumpToTypeclass(firstTypeclass.target)
                },
                onSkip: {
                    ReaderInteractiveTapGate.markHandled()
                    EditorialMotion.perform(EditorialMotion.quick, reduceMotion: reduceMotion) {
                        isNextStepSkipped = true
                    }
                }
            )
        } else if let firstPlayground = links.playgrounds.first {
            CompactNextStepTaskCard(
                eyebrow: "延伸精读 · 交互工坊",
                title: firstPlayground.label,
                subtitle: "动手演练本章核心概念，实时观察求值与类型变化。",
                iconKind: .workshop,
                primaryTitle: "进工坊玩玩",
                skipTitle: "先接着往下读",
                onPrimary: {
                    ReaderInteractiveTapGate.markHandled()
                    store.jumpToPlayground(firstPlayground.kind)
                },
                onSkip: {
                    ReaderInteractiveTapGate.markHandled()
                    EditorialMotion.perform(EditorialMotion.quick, reduceMotion: reduceMotion) {
                        isNextStepSkipped = true
                    }
                }
            )
        } else if let firstReduction = links.reductions.first {
            CompactNextStepTaskCard(
                eyebrow: "延伸精读 · 归约推演",
                title: firstReduction.label,
                subtitle: "在归约实验台逐步拆解惰性求值与等式替换过程。",
                iconKind: .reduction,
                primaryTitle: "去归约台拆一拆",
                skipTitle: "先接着往下读",
                onPrimary: {
                    ReaderInteractiveTapGate.markHandled()
                    store.jumpToReduction(firstReduction.target)
                },
                onSkip: {
                    ReaderInteractiveTapGate.markHandled()
                    EditorialMotion.perform(EditorialMotion.quick, reduceMotion: reduceMotion) {
                        isNextStepSkipped = true
                    }
                }
            )
        }
    }
}

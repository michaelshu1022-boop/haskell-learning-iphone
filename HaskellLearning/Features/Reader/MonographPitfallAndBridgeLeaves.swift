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

        if isCompactWidth {
            let showWrapToggle = surface.maxVisualColumns >= 34
            let diffWash = isWrong
                ? palette.vermilionTint.opacity(palette.isDark ? 0.30 : 0.42)
                : palette.jadeTint.opacity(palette.isDark ? 0.30 : 0.42)

            HStack(alignment: .top, spacing: 0) {
                Text(isWrong ? "−" : "+")
                    .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale))
                    .foregroundStyle(tone)
                    .frame(width: 20, alignment: .center)
                    .padding(.leading, 10)
                    .padding(.top, max(8, surface.topPadding))
                    .accessibilityLabel(label)

                MonographAdaptiveCodeSurface(
                    surface: surface,
                    palette: palette,
                    forceSingleLine: forceSingleLine
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(palette.codeWell)
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .fill(diffWash)
                    )
            )
            .overlay(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(tone)
                    .frame(width: 3)
                    .padding(.vertical, 7)
                    .padding(.leading, 4)
                    .accessibilityHidden(true)
            }
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(tone.opacity(palette.isDark ? 0.32 : 0.22), lineWidth: 0.75)
            )
            .overlay(alignment: .topTrailing) {
                if showWrapToggle {
                    MonographCompactWrapTogglePill(
                        forceSingleLine: $forceSingleLine,
                        fontScale: fontScale
                    )
                    .padding(.trailing, 2)
                }
            }
            .accessibilityElement(children: .contain)
        } else {
            VStack(alignment: .leading, spacing: MicroLessonRhythm.compactSpacing) {
                HStack(spacing: 5) {
                    Image(systemName: isWrong ? "xmark.circle.fill" : "checkmark.circle.fill")
                        .font(.caption)
                        .accessibilityHidden(true)
                    Text(label)
                        .font(MicroLessonTypography.metaCode(scale: fontScale))

                    Spacer(minLength: 4)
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
        }
    }
}

struct MonographPitfallLeaf: View, Equatable {
    let pitfall: PreparedPitfall
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(
        pitfall: PreparedPitfall,
        fontScale: ReaderFontScale,
        isWideDetail: Bool,
        palette: EditorialPalette
    ) {
        self.pitfall = pitfall
        self.fontScale = fontScale
        self.isWideDetail = isWideDetail
        self.palette = palette
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.pitfall == rhs.pitfall
            && lhs.fontScale == rhs.fontScale
            && lhs.isWideDetail == rhs.isWideDetail
            && lhs.palette == rhs.palette
    }

    var body: some View {
        let isCompactWidth = horizontalSizeClass == .compact

        VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
            if isCompactWidth {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.vermilion)
                        .accessibilityHidden(true)

                    Text(pitfall.title)
                        .font(MicroLessonTypography.subheading(scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("易错点：\(String(pitfall.title.characters).withoutInlineCodeMarks)")
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption2)
                            .accessibilityHidden(true)
                        Text("易错点")
                            .font(MicroLessonTypography.meta(scale: fontScale))
                    }
                    .foregroundStyle(palette.vermilion)

                    Text(pitfall.title)
                        .font(MicroLessonTypography.subheading(scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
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
        .padding(.leading, 20)
        .padding(.trailing, MicroLessonRhythm.surfacePadding)
        .padding(.vertical, MicroLessonRhythm.surfacePadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .microLessonAccentRailCallout(
            palette: palette,
            accent: palette.vermilion,
            background: palette.pitfallBackground,
            cornerRadius: StudioRadius.md
        )
    }
}

struct MonographCrossLinksView: View {
    let links: PreparedCrossLinks

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(links: PreparedCrossLinks) {
        self.links = links
    }

    var body: some View {
        if horizontalSizeClass == .compact {
            compactUnifiedCrossLinksFlow
                .padding(.vertical, 6)
        } else {
            regularCategorizedCrossLinks
                .padding(.vertical, 6)
        }
    }

    private var compactUnifiedCrossLinksFlow: some View {
        let workshopAccent = DuolingoTactileIconKind.workshop.foregroundAccent(isDark: palette.isDark)

        return EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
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
                .accessibilityLabel("在归约步进中查看 \(item.label)")
            }

            ForEach(links.playgrounds) { item in
                StudioCrossLinkPill(
                    destination: .playground,
                    title: item.label,
                    prominence: .subtle,
                    reduceMotion: reduceMotion,
                    tint: workshopAccent
                ) {
                    ReaderInteractiveTapGate.markHandled()
                    store.jumpToPlayground(item.kind)
                }
                .accessibilityLabel("在交互工坊中打开 \(item.label)")
            }

            ForEach(links.typeclasses) { item in
                StudioCrossLinkPill(
                    destination: .typeclass,
                    title: item.label,
                    prominence: .subtle,
                    reduceMotion: reduceMotion,
                    tint: palette.jade
                ) {
                    ReaderInteractiveTapGate.markHandled()
                    store.jumpToTypeclass(item.target)
                }
                .accessibilityLabel("在类型类图谱中查看 \(item.label)")
            }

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
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var regularCategorizedCrossLinks: some View {
        VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
            if !links.reductions.isEmpty {
                regularFlowSection(title: "归约步进") {
                    ForEach(links.reductions) { item in
                        StudioCrossLinkPill(destination: .reduction, title: item.label, prominence: .subtle, reduceMotion: reduceMotion, tint: palette.accent) {
                            ReaderInteractiveTapGate.markHandled(); store.jumpToReduction(item.target)
                        }
                    }
                }
            }
            if !links.playgrounds.isEmpty {
                regularFlowSection(title: "交互工坊") {
                    ForEach(links.playgrounds) { item in
                        StudioCrossLinkPill(destination: .playground, title: item.label, prominence: .subtle, reduceMotion: reduceMotion, tint: palette.accent) {
                            ReaderInteractiveTapGate.markHandled(); store.jumpToPlayground(item.kind)
                        }
                    }
                }
            }
            if !links.typeclasses.isEmpty {
                regularFlowSection(title: "类型类图谱") {
                    ForEach(links.typeclasses) { item in
                        StudioCrossLinkPill(destination: .typeclass, title: item.label, prominence: .subtle, reduceMotion: reduceMotion, tint: palette.accent) {
                            ReaderInteractiveTapGate.markHandled(); store.jumpToTypeclass(item.target)
                        }
                    }
                }
            }
            if !links.hackageRefs.isEmpty {
                VStack(alignment: .leading, spacing: MicroLessonRhythm.compactSpacing) {
                    Text("Hackage 签名").font(MicroLessonTypography.meta(scale: fontScale)).foregroundStyle(palette.mutedInk)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(links.hackageRefs) { item in
                                StudioCrossLinkPill(destination: .hackage, title: item.label, prominence: .subtle, reduceMotion: reduceMotion) {
                                    ReaderInteractiveTapGate.markHandled(); store.jumpToHackageCurated(id: item.target)
                                }
                                .accessibilityLabel("在 Hackage 中查看 \(item.label) 签名")
                            }
                        }
                    }
                }
            }
        }
    }

    private func regularFlowSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: MicroLessonRhythm.compactSpacing) {
            Text(title).font(MicroLessonTypography.meta(scale: fontScale)).foregroundStyle(palette.mutedInk)
            EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) { content() }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

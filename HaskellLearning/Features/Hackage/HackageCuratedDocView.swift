import Foundation
import SwiftUI

// MARK: - Studio Reference View: Curated Signature

struct CuratedSignatureDocView: View {
    let signature: HackageSignature
    let isBookmarked: Bool
    let relatedChapters: [Chapter]
    let relatedTypeclasses: [TypeclassNode]
    let onToggleBookmark: () -> Void
    let onOpenChapter: (Int) -> Void
    let onOpenTypeclass: (String) -> Void
    let onExploreFullIndex: () -> Void
    private let highlightedLawsById: [String: AttributedString]

    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(
        signature: HackageSignature,
        isBookmarked: Bool,
        relatedChapters: [Chapter],
        relatedTypeclasses: [TypeclassNode],
        onToggleBookmark: @escaping () -> Void,
        onOpenChapter: @escaping (Int) -> Void,
        onOpenTypeclass: @escaping (String) -> Void,
        onExploreFullIndex: @escaping () -> Void
    ) {
        self.signature = signature
        self.isBookmarked = isBookmarked
        self.relatedChapters = relatedChapters
        self.relatedTypeclasses = relatedTypeclasses
        self.onToggleBookmark = onToggleBookmark
        self.onOpenChapter = onOpenChapter
        self.onOpenTypeclass = onOpenTypeclass
        self.onExploreFullIndex = onExploreFullIndex
        if let laws = signature.laws, !laws.isEmpty {
            var map: [String: AttributedString] = [:]
            map.reserveCapacity(laws.count)
            for law in laws {
                map[law.id] = HaskellSyntaxHighlighter.highlight(law.equation)
            }
            self.highlightedLawsById = map
        } else {
            self.highlightedLawsById = [:]
        }
    }

    private var importStatement: String {
        HackageLabels.importStatement(module: signature.module, symbol: signature.name)
    }

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var metadataLine: String {
        var parts: [String] = [
            HackageLabels.curatedCategory(signature.category),
            signature.module
        ]
        if !isRegularWidth, let complexity = signature.complexity, !complexity.isEmpty {
            parts.append(HackageLabels.conciseComplexity(complexity))
        }
        return parts.joined(separator: "  ·  ")
    }

    private var heroTitleSize: CGFloat {
        let count = signature.name.count
        if count <= 14 {
            return isRegularWidth ? 42 : 30
        } else if count <= 26 {
            return isRegularWidth ? 32 : 24
        } else {
            return isRegularWidth ? 24 : 20
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            // Sculpted Architectural Header & Hero Signature Plate
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .firstTextBaseline, spacing: 16) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Capsule()
                                    .fill(palette.accent)
                                    .frame(width: 14, height: 3)
                                    .accessibilityHidden(true)

                                Text(metadataLine)
                                    .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                                    .foregroundStyle(palette.secondaryInk)
                                    .lineLimit(isRegularWidth ? 1 : 2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            Text(signature.name)
                                .font(EditorialFonts.scaledCode(heroTitleSize, weight: .bold, scale: fontScale))
                                .foregroundStyle(palette.ink)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: 12)

                        HStack(alignment: .center, spacing: 10) {
                            if isRegularWidth, let complexity = signature.complexity, !complexity.isEmpty {
                                VStack(alignment: .trailing, spacing: 3) {
                                    Text("复杂度")
                                        .font(EditorialFonts.scaledCode(10.5, weight: .medium, scale: fontScale))
                                        .foregroundStyle(palette.mutedInk)
                                    Text(HackageLabels.conciseComplexity(complexity))
                                        .font(EditorialFonts.scaledCode(13.5, weight: .semibold, scale: fontScale).monospacedDigit())
                                        .foregroundStyle(palette.ink)
                                        .contentTransition(.numericText())
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(palette.folio, in: RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                        .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                                )
                                .studioTopHighlight(cornerRadius: StudioRadius.sm, palette: palette)
                                .fixedSize(horizontal: true, vertical: false)
                            }

                            StudioBookmarkButton(
                                isBookmarked: isBookmarked,
                                style: .circle,
                                accessibilityItemName: signature.name,
                                action: onToggleBookmark
                            )
                        }
                    }

                    HeroDeclarationPlate(
                        declaration: signature.signature,
                        importLine: importStatement
                    )
                }

                // Semantic intuition lead prose directly beneath hero declaration
                EditorialInlineText(
                    signature.summary,
                    font: EditorialFonts.leadProse,
                    color: palette.ink,
                    codePointSize: 16,
                    lineSpacing: 8
                )
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)

                // 范式示例
                if let example = signature.example, !example.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        EditorialSectionHeader(title: "顺手怎么用（示例）")

                        CodePlateView(code: example)
                    }
                }

                // 工程避坑 (Overlay vertical rail — prevents HStack from vertically crushing pitfall prose)
                if let pitfall = signature.pitfall, !pitfall.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        EditorialSectionHeader(title: "小心踩坑")

                        EditorialInlineText(
                            pitfall,
                            font: EditorialFonts.scaledBody(fontScale),
                            color: palette.ink.opacity(palette.isDark ? 0.92 : 0.88),
                            codePointSize: 14.5,
                            lineSpacing: 6
                        )
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .padding(.leading, 20.5)
                        .padding(.trailing, 18)
                        .padding(.vertical, 15)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(palette.antiPatternSurface)
                        .overlay(alignment: .leading) {
                            Rectangle()
                                .fill(palette.vermilion)
                                .frame(width: 2.5)
                                .accessibilityHidden(true)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                                .strokeBorder(palette.antiPatternBorder, lineWidth: palette.isHighContrast ? 1.25 : 0.65)
                        )
                        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
                        .accessibilityElement(children: .combine)
                    }
                }

                // 代数定律 (Clean hairline-ruled Swiss specification table)
                if let laws = signature.laws, !laws.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        EditorialSectionHeader(title: "背后的代数铁律")

                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(laws.enumerated()), id: \.element.id) { index, law in
                                HStack(alignment: .top, spacing: 16) {
                                    Text(String(format: "%02d", index + 1))
                                        .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                                        .foregroundStyle(palette.secondaryInk)
                                        .frame(minWidth: max(26, fontScale.scaledCodePoints(26)), minHeight: 24)
                                        .background(
                                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                                .fill(palette.linen)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 0.9 : 0.5)
                                        )
                                        .padding(.top, 1)

                                    VStack(alignment: .leading, spacing: 10) {
                                        EditorialInlineText(
                                            law.name,
                                            font: EditorialFonts.cardTitle,
                                            color: palette.ink,
                                            codePointSize: 15,
                                            lineSpacing: 2,
                                            showCodeBackground: false
                                        )
                                        .lineLimit(nil)
                                        .fixedSize(horizontal: false, vertical: true)

                                        HackageOverflowingEquationScrollView(
                                            attributedEquation: highlightedLawsById[law.id] ?? AttributedString(law.equation)
                                        )

                                        EditorialInlineText(
                                            law.explanation,
                                            font: EditorialFonts.captionProse,
                                            color: palette.secondaryInk,
                                            codePointSize: 13.5,
                                            lineSpacing: 5.5
                                        )
                                        .lineLimit(nil)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .textSelection(.enabled)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .padding(.horizontal, 18)
                                .padding(.vertical, 16)

                                if index < laws.count - 1 {
                                    HairlineDivider()
                                        .padding(.horizontal, 18)
                                }
                            }
                        }
                        .craftTactileCard(palette: palette, cornerRadius: StudioRadius.md)
                    }
                }

                // Reverse Cross-Links to Reader Chapters & Typeclasses
                HackageReverseLinksSection(
                    chapters: relatedChapters,
                    typeclasses: relatedTypeclasses,
                    onOpenChapter: onOpenChapter,
                    onOpenTypeclass: onOpenTypeclass
                )

                // Quiet Cross-Navigation Footer
                HairlineDivider(structural: true)

                HStack {
                    Spacer(minLength: 0)

                    Button {
                        onExploreFullIndex()
                    } label: {
                        Label("全量索引检索 \(signature.name)", systemImage: "magnifyingglass")
                    }
                    .buttonStyle(EditorialGhostButtonStyle(tint: palette.accent))
                }
            }
            .padding(.horizontal, isRegularWidth ? 40 : 20)
            .padding(.top, isRegularWidth ? 32 : 20)
            .padding(.bottom, isRegularWidth ? 40 : 64)
            .frame(maxWidth: 840, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
    }
}

// MARK: - Overflow-Aware Algebraic Law Equation Strip

private struct HackageOverflowingEquationScrollView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let attributedEquation: AttributedString

    @State private var forceSingleLine: Bool = false
    @State private var scrollSpaceId: UUID = UUID()
    @State private var viewportWidth: CGFloat = 0
    @State private var contentWidth: CGFloat = 0
    @State private var contentMaxX: CGFloat = 0

    private var isCompactWidth: Bool {
        horizontalSizeClass == .compact
    }

    private var usesWrappedLayout: Bool {
        isCompactWidth && !forceSingleLine
    }

    private var showsCompactWrapToggle: Bool {
        isCompactWidth && String(attributedEquation.characters).count >= 28
    }

    private var showsOverflowHint: Bool {
        !usesWrappedLayout &&
        viewportWidth > 1 &&
        contentWidth > viewportWidth + 6 &&
        contentMaxX > viewportWidth + 6
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showsCompactWrapToggle {
                HStack(spacing: 6) {
                    Text("定律等式")
                        .font(EditorialFonts.scaledCode(10.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.codeMuted)

                    Spacer(minLength: 6)

                    Button {
                        StudioHaptics.selection()
                        if reduceMotion {
                            forceSingleLine.toggle()
                        } else {
                            withAnimation(.easeOut(duration: 0.16)) {
                                forceSingleLine.toggle()
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: usesWrappedLayout ? "text.alignleft" : "arrow.left.and.right")
                                .font(.system(size: 10, weight: .semibold))
                                .accessibilityHidden(true)
                            Text(usesWrappedLayout ? "已换行" : "单行")
                                .font(EditorialFonts.scaled(11, weight: .semibold, scale: fontScale))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(usesWrappedLayout ? palette.accent : palette.secondaryInk)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            Capsule(style: .continuous)
                                .fill(usesWrappedLayout ? palette.accentTint : palette.linen)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    usesWrappedLayout ? palette.accent.opacity(0.3) : palette.hairline,
                                    lineWidth: 0.6
                                )
                        )
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(usesWrappedLayout ? "切换代码换行方式，当前已换行" : "切换代码换行方式，当前单行滚动")
                }
                .padding(.horizontal, 12)
                .background(palette.codeHeader.opacity(0.72))

                HairlineDivider()
            }

            if usesWrappedLayout {
                Text(attributedEquation)
                    .font(EditorialFonts.scaledCodeInline(fontScale))
                    .foregroundStyle(palette.codeInk)
                    .lineSpacing(4 * fontScale.codeScaleMultiplier)
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(attributedEquation)
                        .font(EditorialFonts.scaledCodeInline(fontScale))
                        .foregroundStyle(palette.codeInk)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .onGeometryChange(for: CGRect.self) { proxy in
                            proxy.frame(in: .named(scrollSpaceId))
                        } action: { newFrame in
                            if abs(contentWidth - newFrame.width) >= 1 {
                                contentWidth = newFrame.width
                            }
                            if abs(contentMaxX - newFrame.maxX) >= 1 {
                                contentMaxX = newFrame.maxX
                            }
                        }
                }
                .coordinateSpace(name: scrollSpaceId)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.width
                } action: { newWidth in
                    if abs(viewportWidth - newWidth) >= 1 {
                        viewportWidth = newWidth
                    }
                }
                .overlay(alignment: .trailing) {
                    StudioHorizontalOverflowHintView(
                        fadeColor: palette.codeWell,
                        tintColor: palette.codeMuted,
                        isVisible: showsOverflowHint,
                        showPill: true,
                        fadeWidth: 28
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(palette.codeWell)
        )
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
        )
    }
}

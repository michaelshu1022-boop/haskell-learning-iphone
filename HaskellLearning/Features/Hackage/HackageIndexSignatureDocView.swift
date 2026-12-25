import Foundation
import SwiftUI
import UIKit

// MARK: - Studio Reference View: Full Index Signature

struct IndexSignatureDocView: View {
    let item: HackageIndexSignature
    let isBookmarked: Bool
    let relatedChapters: [Chapter]
    let relatedTypeclasses: [TypeclassNode]
    let onToggleBookmark: () -> Void
    let onOpenChapter: (Int) -> Void
    let onOpenTypeclass: (String) -> Void
    let onFilterPackage: (String) -> Void

    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(
        item: HackageIndexSignature,
        isBookmarked: Bool,
        relatedChapters: [Chapter],
        relatedTypeclasses: [TypeclassNode],
        onToggleBookmark: @escaping () -> Void,
        onOpenChapter: @escaping (Int) -> Void,
        onOpenTypeclass: @escaping (String) -> Void,
        onFilterPackage: @escaping (String) -> Void
    ) {
        self.item = item
        self.isBookmarked = isBookmarked
        self.relatedChapters = relatedChapters
        self.relatedTypeclasses = relatedTypeclasses
        self.onToggleBookmark = onToggleBookmark
        self.onOpenChapter = onOpenChapter
        self.onOpenTypeclass = onOpenTypeclass
        self.onFilterPackage = onFilterPackage
    }

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var fullSignature: String {
        item.typeSignature.isEmpty
            ? "\(item.kind) \(item.symbolName)"
            : "\(item.symbolName) :: \(item.typeSignature)"
    }

    private var importStatement: String {
        HackageLabels.importStatement(module: item.moduleName, symbol: item.symbolName)
    }

    private var heroSymbolSize: CGFloat {
        let count = item.symbolName.count
        if count <= 16 {
            return isRegularWidth ? 38 : 28
        } else if count <= 28 {
            return isRegularWidth ? 30 : 23
        } else {
            return isRegularWidth ? 24 : 20
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .firstTextBaseline, spacing: 16) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Capsule()
                                    .fill(palette.accent)
                                    .frame(width: 14, height: 3)
                                    .accessibilityHidden(true)

                                Text("\(item.packageName)  ·  \(item.moduleName)  ·  \(HackageLabels.indexKindChinese(item.kind))")
                                    .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                                    .foregroundStyle(palette.secondaryInk)
                                    .lineLimit(isRegularWidth ? 1 : 2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            Text(item.symbolName)
                                .font(EditorialFonts.scaledCode(heroSymbolSize, weight: .bold, scale: fontScale))
                                .foregroundStyle(palette.ink)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: 12)

                        StudioBookmarkButton(
                            isBookmarked: isBookmarked,
                            style: .circle,
                            accessibilityItemName: item.symbolName,
                            action: onToggleBookmark
                        )
                    }

                    HeroDeclarationPlate(
                        declaration: fullSignature,
                        importLine: importStatement
                    )
                }

                if let doc = item.docSummary, !doc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    EditorialInlineText(
                        doc,
                        font: EditorialFonts.leadProse,
                        color: palette.ink,
                        codePointSize: 15.5,
                        lineSpacing: 8
                    )
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                }

                HackageReverseLinksSection(
                    chapters: relatedChapters,
                    typeclasses: relatedTypeclasses,
                    onOpenChapter: onOpenChapter,
                    onOpenTypeclass: onOpenTypeclass
                )

                HairlineDivider(structural: true)

                HStack {
                    Spacer(minLength: 0)

                    Button {
                        onFilterPackage(item.packageName)
                    } label: {
                        Label("查看 \(item.packageName) 全部签名", systemImage: "line.3.horizontal.decrease.circle")
                    }
                    .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
                }
            }
            .padding(.horizontal, isRegularWidth ? 40 : 20)
            .padding(.top, isRegularWidth ? 32 : 20)
            .padding(.bottom, isRegularWidth ? 40 : 64)
            .frame(maxWidth: 840, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
    }
}

// MARK: - Sculpted Architectural Type Signature Hero Plate (Zero Copy-Button Clutter)

struct HeroDeclarationPlate: View {
    let declaration: String
    let importLine: String
    private let highlighted: AttributedString

    @Environment(AppStateStore.self) private var store: AppStateStore?
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var wrapDeclaration: Bool = true
    @State private var declScrollSpaceId: UUID = UUID()
    @State private var declViewportWidth: CGFloat = 0
    @State private var declContentWidth: CGFloat = 0
    @State private var declContentMaxX: CGFloat = 0
    @State private var importScrollSpaceId: UUID = UUID()
    @State private var importViewportWidth: CGFloat = 0
    @State private var importContentWidth: CGFloat = 0
    @State private var importContentMaxX: CGFloat = 0

    init(declaration: String, importLine: String) {
        self.declaration = declaration
        self.importLine = importLine
        self.highlighted = HaskellSyntaxHighlighter.highlight(declaration)
    }

    private var isCompactWidth: Bool {
        horizontalSizeClass == .compact
    }

    private var usesWrappedLayout: Bool {
        isCompactWidth && wrapDeclaration
    }

    private var showsDeclarationOverflowHint: Bool {
        !usesWrappedLayout &&
        declViewportWidth > 1 &&
        declContentWidth > declViewportWidth + 6 &&
        declContentMaxX > declViewportWidth + 6
    }

    private var showsImportOverflowHint: Bool {
        importViewportWidth > 1 &&
        importContentWidth > importViewportWidth + 6 &&
        importContentMaxX > importViewportWidth + 6
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isCompactWidth {
                HStack(spacing: 8) {
                    Text("类型签名")
                        .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.codeMuted)

                    Spacer(minLength: 8)

                    Button {
                        StudioHaptics.selection()
                        if reduceMotion {
                            wrapDeclaration.toggle()
                        } else {
                            withAnimation(.easeOut(duration: 0.16)) {
                                wrapDeclaration.toggle()
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: wrapDeclaration ? "text.alignleft" : "arrow.left.and.right")
                                .font(.system(size: 10.5, weight: .semibold))
                                .accessibilityHidden(true)
                            Text(wrapDeclaration ? "已换行" : "单行")
                                .font(EditorialFonts.scaled(11.5, weight: .semibold, scale: fontScale))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(palette.accentTint)
                                .overlay(
                                    Capsule(style: .continuous)
                                        .strokeBorder(palette.tintedSelectionBorder.opacity(0.6), lineWidth: 0.6)
                                )
                        )
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(wrapDeclaration ? "切换代码换行方式，当前已换行" : "切换代码换行方式，当前单行滚动")
                }
                .padding(.horizontal, 16)
                .background(palette.codeHeader.opacity(0.72))

                HairlineDivider()
            }

            if usesWrappedLayout {
                Text(highlighted)
                    .font(EditorialFonts.scaledCode(15.5, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.codeInk)
                    .lineSpacing(6 * fontScale.codeScaleMultiplier)
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 18)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(highlighted)
                        .font(EditorialFonts.scaledCode(isCompactWidth ? 16.0 : 17.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.codeInk)
                        .lineSpacing(6 * fontScale.codeScaleMultiplier)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 20)
                        .onGeometryChange(for: CGRect.self) { proxy in
                            proxy.frame(in: .named(declScrollSpaceId))
                        } action: { newFrame in
                            if abs(declContentWidth - newFrame.width) >= 1 {
                                declContentWidth = newFrame.width
                            }
                            if abs(declContentMaxX - newFrame.maxX) >= 1 {
                                declContentMaxX = newFrame.maxX
                            }
                        }
                }
                .coordinateSpace(name: declScrollSpaceId)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.width
                } action: { newWidth in
                    if abs(declViewportWidth - newWidth) >= 1 {
                        declViewportWidth = newWidth
                    }
                }
                .overlay(alignment: .trailing) {
                    StudioHorizontalOverflowHintView(
                        fadeColor: palette.codeWell,
                        tintColor: palette.codeMuted,
                        isVisible: showsDeclarationOverflowHint,
                        showPill: true,
                        fadeWidth: 28
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HairlineDivider()

            if usesWrappedLayout {
                Text(importLine)
                    .font(EditorialFonts.scaledCodeCaption(fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(3 * fontScale.codeScaleMultiplier)
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.codeHeader.opacity(0.60))
                    .accessibilityLabel("导入语句：\(importLine)")
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(importLine)
                        .font(EditorialFonts.scaledCodeCaption(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 11)
                        .accessibilityLabel("导入语句：\(importLine)")
                        .onGeometryChange(for: CGRect.self) { proxy in
                            proxy.frame(in: .named(importScrollSpaceId))
                        } action: { newFrame in
                            if abs(importContentWidth - newFrame.width) >= 1 {
                                importContentWidth = newFrame.width
                            }
                            if abs(importContentMaxX - newFrame.maxX) >= 1 {
                                importContentMaxX = newFrame.maxX
                            }
                        }
                }
                .coordinateSpace(name: importScrollSpaceId)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.width
                } action: { newWidth in
                    if abs(importViewportWidth - newWidth) >= 1 {
                        importViewportWidth = newWidth
                    }
                }
                .overlay(alignment: .trailing) {
                    StudioHorizontalOverflowHintView(
                        fadeColor: palette.codeHeader,
                        tintColor: palette.secondaryInk,
                        isVisible: showsImportOverflowHint,
                        showPill: false,
                        fadeWidth: 24
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.codeHeader.opacity(0.60))
            }
        }
        .padding(.leading, 2.5)
        .background(palette.codeWell)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(palette.accent)
                .frame(width: 2.5)
                .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(
                    palette.hairline,
                    lineWidth: palette.isHighContrast ? 1.25 : 0.75
                )
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        .draggable(declaration)
        .contextMenu {
            Button {
                UIPasteboard.general.string = declaration
                StudioHaptics.tap()
                store?.showHud(
                    icon: "doc.on.doc.fill",
                    message: "签名已复制，拿去用吧",
                    tone: .jade
                )
            } label: {
                Label("复制类型签名", systemImage: "doc.on.doc")
            }

            Button {
                UIPasteboard.general.string = importLine
                StudioHaptics.tap()
                store?.showHud(
                    icon: "doc.on.doc.fill",
                    message: "代码已装进口袋！",
                    badge: "import",
                    tone: .jade
                )
            } label: {
                Label("复制导入语句", systemImage: "square.and.arrow.down.on.square")
            }
        }
    }
}

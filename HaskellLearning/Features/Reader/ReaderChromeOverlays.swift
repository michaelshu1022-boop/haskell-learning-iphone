import QuartzCore
import SwiftUI
import UIKit

// MARK: - Top 2pt Pure-UIKit CALayer Progress Hairline (Zero SwiftUI Diff During 120Hz Scroll!)

private struct ReaderProgressHairlineRepresentable: UIViewRepresentable {
    let controller: ReaderProgressBarController
    let trackUIColor: UIColor
    let fillUIColor: UIColor

    func makeUIView(context: Context) -> ReaderProgressHairlineUIView {
        let view = ReaderProgressHairlineUIView(frame: .zero)
        view.updateColors(track: trackUIColor, fill: fillUIColor)
        controller.barView = view
        view.applyProgress(controller.currentProgress)
        return view
    }

    func updateUIView(_ uiView: ReaderProgressHairlineUIView, context: Context) {
        if controller.barView !== uiView {
            controller.barView = uiView
        }
        uiView.updateColors(track: trackUIColor, fill: fillUIColor)
        uiView.applyProgress(controller.currentProgress)
    }

    static func dismantleUIView(_ uiView: ReaderProgressHairlineUIView, coordinator: ()) {}
}

struct ReaderProgressHairlineView: View {
    let controller: ReaderProgressBarController
    let trackUIColor: UIColor
    let fillUIColor: UIColor
    var barHeight: CGFloat = 2

    var body: some View {
        ReaderProgressHairlineRepresentable(
            controller: controller,
            trackUIColor: trackUIColor,
            fillUIColor: fillUIColor
        )
        .frame(height: barHeight)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Tap-to-Inspect Anchored Symbol Inspector Overlay & Card (0 Extra Scroll Views, 0 Copy Buttons)

private struct ReaderInspectorCaret: Shape {
    let pointingUp: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        if pointingUp {
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.closeSubpath()
        } else {
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.closeSubpath()
        }
        return path
    }
}

private struct ReaderInspectorCaretStroke: Shape {
    let pointingUp: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        if pointingUp {
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        } else {
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        }
        return path
    }
}

struct ReaderAnchoredSymbolInspectorOverlay: View {
    let result: ReaderSymbolInspectionResult
    let anchorWindowRect: CGRect
    let fontScale: ReaderFontScale
    let onDismiss: () -> Void
    let onOpenHackageCurated: (String) -> Void
    let onOpenHackageIndexSignature: (HackageIndexSignature) -> Void
    let onOpenHackageQuery: (String) -> Void
    let onOpenTypeclass: (String) -> Void

    @Environment(\.editorialPalette) private var palette

    init(
        result: ReaderSymbolInspectionResult,
        anchorWindowRect: CGRect,
        fontScale: ReaderFontScale,
        onDismiss: @escaping () -> Void,
        onOpenHackageCurated: @escaping (String) -> Void,
        onOpenHackageIndexSignature: @escaping (HackageIndexSignature) -> Void,
        onOpenHackageQuery: @escaping (String) -> Void,
        onOpenTypeclass: @escaping (String) -> Void
    ) {
        self.result = result
        self.anchorWindowRect = anchorWindowRect
        self.fontScale = fontScale
        self.onDismiss = onDismiss
        self.onOpenHackageCurated = onOpenHackageCurated
        self.onOpenHackageIndexSignature = onOpenHackageIndexSignature
        self.onOpenHackageQuery = onOpenHackageQuery
        self.onOpenTypeclass = onOpenTypeclass
    }

    private static let adaptiveScrimColor = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor.black.withAlphaComponent(0.24)
            : UIColor.black.withAlphaComponent(0.06)
    })

    var body: some View {
        GeometryReader { proxy in
            let viewportSize = proxy.size
            let globalFrame = proxy.frame(in: .global)
            let hasValidAnchor = !anchorWindowRect.isEmpty
                && anchorWindowRect.origin.x.isFinite
                && anchorWindowRect.origin.y.isFinite
                && viewportSize.width > 120
                && viewportSize.height > 120

            let localAnchor = CGRect(
                x: anchorWindowRect.minX - globalFrame.minX,
                y: anchorWindowRect.minY - globalFrame.minY,
                width: anchorWindowRect.width,
                height: anchorWindowRect.height
            )
            let horizontalMargin: CGFloat = 16
            let safeTopInset: CGFloat = 56
            let cardWidth = min(468, max(260, viewportSize.width - horizontalMargin * 2))
            let rawCardX = localAnchor.midX - cardWidth * 0.5
            let cardOriginX = min(
                max(rawCardX, horizontalMargin),
                max(horizontalMargin, viewportSize.width - cardWidth - horizontalMargin)
            )
            let caretWidth: CGFloat = 16
            let caretHeight: CGFloat = 8
            let caretCenterX = min(max(localAnchor.midX - cardOriginX, 24), max(24, cardWidth - 24))
            let tokenGap: CGFloat = 7
            let spaceBelow = viewportSize.height - localAnchor.maxY
            // Place directly below tapped code line unless it sits in the bottom 38% (or lacks room below)
            // AND there is strictly more vertical space above than below, keeping tall A+ cards below the nav bar.
            let placeAbove = (localAnchor.midY > viewportSize.height * 0.62 || (spaceBelow - tokenGap) < 228)
                && (localAnchor.minY > spaceBelow)
            let borderColor = palette.isHighContrast ? palette.structuralRule : palette.hairline
            let borderWidth: CGFloat = palette.isHighContrast ? 1.25 : 0.6

            let cardView = ReaderSymbolInspectorCard(
                result: result,
                fontScale: fontScale,
                onDismiss: onDismiss,
                onOpenHackageCurated: onOpenHackageCurated,
                onOpenHackageIndexSignature: onOpenHackageIndexSignature,
                onOpenHackageQuery: onOpenHackageQuery,
                onOpenTypeclass: onOpenTypeclass
            )

            ZStack(alignment: .topLeading) {
                // Very faint tap-outside backdrop scrim (0.06 Light / 0.24 Dark)
                Self.adaptiveScrimColor
                    .ignoresSafeArea()
                    .onTapGesture {
                        ReaderInteractiveTapGate.markHandled()
                        onDismiss()
                    }
                    .accessibilityHidden(true)

                if hasValidAnchor {
                    // Subtle non-interactive highlight ring around the tapped token so the code stays 100% legible & highlighted
                    let highlightRect = localAnchor.insetBy(dx: -3.5, dy: -2.0)
                    if highlightRect.maxY > 0 && highlightRect.minY < viewportSize.height {
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .fill(palette.tintedSelectionFill.opacity(0.32))
                            .overlay(
                                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                    .strokeBorder(palette.tintedSelectionBorder, lineWidth: 1.0)
                            )
                            .frame(width: max(12, highlightRect.width), height: max(14, highlightRect.height))
                            .offset(x: highlightRect.minX, y: highlightRect.minY)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }

                    if placeAbove {
                        let availableAboveHeight = max(safeTopInset + 140, localAnchor.minY - tokenGap)
                        VStack(spacing: 0) {
                            Spacer(minLength: safeTopInset)
                            VStack(alignment: .leading, spacing: 0) {
                                cardView
                                    .frame(width: cardWidth, alignment: .leading)

                                caret(
                                    pointingUp: false,
                                    width: caretWidth,
                                    height: caretHeight,
                                    borderColor: borderColor,
                                    borderWidth: borderWidth
                                )
                                .padding(.leading, caretCenterX - caretWidth * 0.5)
                                .offset(y: -0.75)
                                .zIndex(1)
                            }
                            .frame(width: cardWidth, alignment: .leading)
                        }
                        .frame(width: cardWidth, height: availableAboveHeight, alignment: .top)
                        .offset(x: cardOriginX, y: 0)
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .bottom)))
                    } else {
                        let topY = min(
                            max(localAnchor.maxY + tokenGap, safeTopInset),
                            max(safeTopInset, viewportSize.height - 228)
                        )
                        VStack(alignment: .leading, spacing: 0) {
                            caret(
                                pointingUp: true,
                                width: caretWidth,
                                height: caretHeight,
                                borderColor: borderColor,
                                borderWidth: borderWidth
                            )
                            .padding(.leading, caretCenterX - caretWidth * 0.5)
                            .offset(y: 0.75)
                            .zIndex(1)

                            cardView
                                .frame(width: cardWidth, alignment: .leading)
                        }
                        .frame(width: cardWidth, alignment: .leading)
                        .offset(x: cardOriginX, y: topY)
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
                    }
                } else {
                    VStack(spacing: 0) {
                        Spacer(minLength: safeTopInset)
                        cardView
                            .padding(.horizontal, 20)
                            .padding(.bottom, 64)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.opacity)
                }
            }
        }
    }

    private func caret(
        pointingUp: Bool,
        width: CGFloat,
        height: CGFloat,
        borderColor: Color,
        borderWidth: CGFloat
    ) -> some View {
        ZStack {
            ReaderInspectorCaret(pointingUp: pointingUp)
                .fill(palette.elevatedSurface)
            ReaderInspectorCaretStroke(pointingUp: pointingUp)
                .stroke(borderColor, lineWidth: borderWidth)
        }
        .frame(width: width, height: height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct ReaderSymbolInspectorCard: View {
    let result: ReaderSymbolInspectionResult
    let fontScale: ReaderFontScale
    let onDismiss: () -> Void
    let onOpenHackageCurated: (String) -> Void
    let onOpenHackageIndexSignature: (HackageIndexSignature) -> Void
    let onOpenHackageQuery: (String) -> Void
    let onOpenTypeclass: (String) -> Void

    @Environment(\.editorialPalette) private var palette
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let adaptiveCardShadow = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor.black.withAlphaComponent(0.42)
            : UIColor.black.withAlphaComponent(0.11)
    })

    var body: some View {
        let cardShape = RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
        let canOpenHackage = result.hackageCuratedId != nil
            || result.hackageIndexSignature != nil
            || result.typeclassId == nil

        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(result.symbol)
                    .font(
                        EditorialFonts.scaledCode(
                            16,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)

                Text(result.moduleName)
                    .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)

                Spacer(minLength: 8)

                Button {
                    ReaderInteractiveTapGate.markHandled()
                    StudioHaptics.tap()
                    onDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.mutedInk)
                        .frame(width: 28, height: 28)
                        .background(palette.linen, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                .hoverEffect(.highlight)
                .accessibilityLabel("关闭符号速查卡")
            }

            // Syntax-highlighted Haskell type signature (wraps cleanly, zero nested ScrollView)
            Text(HaskellSyntaxHighlighter.highlight(result.signature))
                .font(EditorialFonts.scaledCode(13, weight: .regular, scale: fontScale))
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(palette.codeWell, in: RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: 0.5)
                )

            if !result.summary.isEmpty {
                Text(result.summary)
                    .font(EditorialFonts.scaledCaption(fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(4)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 8) {
                if canOpenHackage {
                    StudioCrossLinkPill(
                        destination: .hackage,
                        title: "在 Hackage 查看",
                        prominence: .subtle,
                        reduceMotion: reduceMotion,
                        tint: palette.accent
                    ) {
                        ReaderInteractiveTapGate.markHandled()
                        if let curatedId = result.hackageCuratedId {
                            onOpenHackageCurated(curatedId)
                        } else if let indexSig = result.hackageIndexSignature {
                            onOpenHackageIndexSignature(indexSig)
                        } else {
                            onOpenHackageQuery(result.symbol)
                        }
                    }
                }

                if let typeclassId = result.typeclassId {
                    StudioCrossLinkPill(
                        destination: .typeclass,
                        title: "在图谱中定位",
                        prominence: .subtle,
                        reduceMotion: reduceMotion
                    ) {
                        ReaderInteractiveTapGate.markHandled()
                        onOpenTypeclass(typeclassId)
                    }
                }

                Spacer(minLength: 0)
            }
        }
        .padding(16)
        .frame(maxWidth: 468, alignment: .leading)
        .background(palette.elevatedSurface, in: cardShape)
        .overlay(
            cardShape.strokeBorder(
                palette.isHighContrast ? palette.structuralRule : palette.hairline,
                lineWidth: palette.isHighContrast ? 1.25 : 0.6
            )
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        .shadow(color: Self.adaptiveCardShadow, radius: 16, x: 0, y: 8)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("符号速查：\(result.symbol)，模块 \(result.moduleName)")
    }
}

// MARK: - Compact iPhone Non-Overlapping Craft-Style Top Reading Progress Bar

/// Docked via `.safeAreaInset(edge: .top, spacing: 0)` on compact iPhone so prose & section headings
/// are NEVER occluded by a floating folio pill. Collapses cleanly to a 2pt progress hairline in landscape.
struct CompactReaderTopProgressBar: View {
    let prepared: PreparedChapterContent?
    let scrollState: ReaderScrollState
    let doodleStore: ReaderDoodleStore
    let progressBarController: ReaderProgressBarController
    let fontScale: ReaderFontScale
    let isDoodleMode: Bool
    let isCompactLandscape: Bool
    let onJumpToAnchor: (String, Int?) -> Void
    let onJumpToChapterAnchor: (Int, String?) -> Void
    let onToggleSectionCompleted: ((Int, String) -> Bool)?

    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    @State private var isScrubberPresented: Bool = false

    init(
        prepared: PreparedChapterContent?,
        scrollState: ReaderScrollState,
        doodleStore: ReaderDoodleStore,
        progressBarController: ReaderProgressBarController,
        fontScale: ReaderFontScale,
        isDoodleMode: Bool,
        isCompactLandscape: Bool,
        onJumpToAnchor: @escaping (String, Int?) -> Void,
        onJumpToChapterAnchor: @escaping (Int, String?) -> Void,
        onToggleSectionCompleted: ((Int, String) -> Bool)? = nil
    ) {
        self.prepared = prepared
        self.scrollState = scrollState
        self.doodleStore = doodleStore
        self.progressBarController = progressBarController
        self.fontScale = fontScale
        self.isDoodleMode = isDoodleMode
        self.isCompactLandscape = isCompactLandscape
        self.onJumpToAnchor = onJumpToAnchor
        self.onJumpToChapterAnchor = onJumpToChapterAnchor
        self.onToggleSectionCompleted = onToggleSectionCompleted
    }

    private static let duolingoReaderBlueUI = UIColor(DuolingoTactileIconKind.reader.faceColor)

    var body: some View {
        let effectiveLandscape = isCompactLandscape || verticalSizeClass == .compact

        VStack(spacing: 0) {
            if !effectiveLandscape, !isDoodleMode, let prepared, !prepared.sectionsMeta.isEmpty {
                let totalSections = max(prepared.sectionsMeta.count, 1)
                let clampedProgress = min(max(scrollState.progress, 0.0), 1.0)
                let currentSectionNumber = min(max(scrollState.activeSectionIndex + 1, 1), totalSections)
                let remainingMinutes = max(1, Int(ceil(Double(prepared.readingMinutes) * max(0.05, 1.0 - clampedProgress))))
                let sectionIds = prepared.sectionsMeta.map(\.id)
                let completedSections = store.completedSectionCount(for: prepared.chapterId, sectionIds: sectionIds)

                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Text("第 \(prepared.formattedNumber) 章")
                            .font(
                                EditorialFonts.scaledCode(
                                    11.5,
                                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                    scale: fontScale
                                ).monospacedDigit()
                            )
                            .foregroundStyle(palette.mutedInk)
                            .lineLimit(1)

                        Text("·")
                            .font(EditorialFonts.scaledCode(11, scale: fontScale))
                            .foregroundStyle(palette.hairline)
                            .accessibilityHidden(true)

                        HStack(spacing: 3) {
                            if completedSections > 0 {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(palette.jade)
                                    .accessibilityHidden(true)
                            }
                            Text("已完成 \(completedSections)/\(totalSections) 节")
                                .font(
                                    EditorialFonts.scaledCode(
                                        11,
                                        weight: completedSections > 0 ? .semibold : .medium,
                                        scale: fontScale
                                    ).monospacedDigit()
                                )
                                .foregroundStyle(completedSections > 0 ? palette.jade : palette.mutedInk)
                                .lineLimit(1)
                                .minimumScaleFactor(0.82)
                        }
                    }

                    Spacer(minLength: 6)

                    Button {
                        StudioHaptics.selection()
                        isScrubberPresented = true
                    } label: {
                        HStack(spacing: 5) {
                            Text("第 \(currentSectionNumber)/\(totalSections) 节 · \(remainingMinutes) 分钟")
                                .font(
                                    EditorialFonts.scaled(
                                        11.5,
                                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                        scale: fontScale
                                    ).monospacedDigit()
                                )
                                .foregroundStyle(palette.ink)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)

                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(palette.mutedInk)
                                .accessibilityHidden(true)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(palette.linen)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(StudioLiteTactileButtonStyle())
                    .accessibilityLabel("阅读进度：第 \(currentSectionNumber) 节，共 \(totalSections) 节，已完成 \(completedSections) 节，剩余约 \(remainingMinutes) 分钟")
                    .accessibilityHint("轻点打开章节目录、书摘与笔记")
                }
                .padding(.horizontal, 16)
                .frame(height: 40)
                .background(palette.canvas)
                .sheet(isPresented: $isScrubberPresented) {
                    AppleBooksSectionScrubberPopover(
                        prepared: prepared,
                        activeSectionIndex: scrollState.activeSectionIndex,
                        progress: clampedProgress,
                        doodleStore: doodleStore,
                        fontScale: fontScale,
                        onJumpToAnchor: { anchorId, sectionIdx in
                            isScrubberPresented = false
                            onJumpToAnchor(anchorId, sectionIdx)
                        },
                        onJumpToChapterAnchor: { targetChapterId, anchorId in
                            isScrubberPresented = false
                            onJumpToChapterAnchor(targetChapterId, anchorId)
                        },
                        onDismissPopover: {
                            isScrubberPresented = false
                        },
                        onToggleSectionCompleted: onToggleSectionCompleted
                    )
                    .environment(store)
                    .environment(repository)
                    .environment(\.editorialPalette, palette)
                    .environment(\.studioFontScale, fontScale)
                    .preferredColorScheme(store.readerAppearance.preferredColorScheme)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                }
            }

            // Crisp 3pt Duolingo sky-blue (#1CB0F6) progress strip in portrait, 2pt hairline ONLY in landscape
            ReaderProgressHairlineView(
                controller: progressBarController,
                trackUIColor: UIColor(palette.hairline),
                fillUIColor: Self.duolingoReaderBlueUI,
                barHeight: effectiveLandscape ? 2 : 3
            )
            .frame(height: effectiveLandscape ? 2 : 3)
            .background(palette.canvas)
        }
        .background(palette.canvas)
    }
}

// MARK: - Apple Books Floating Bottom Reading Folio Pill (Zero Work While Hidden During Fast Scroll)

struct AppleBooksReadingFolioPill: View {
    let prepared: PreparedChapterContent
    let scrollState: ReaderScrollState
    let doodleStore: ReaderDoodleStore
    let fontScale: ReaderFontScale
    let onJumpToAnchor: (String, Int?) -> Void
    let onJumpToChapterAnchor: (Int, String?) -> Void
    let onToggleSectionCompleted: ((Int, String) -> Bool)?

    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isScrubberPresented: Bool = false

    init(
        prepared: PreparedChapterContent,
        scrollState: ReaderScrollState,
        doodleStore: ReaderDoodleStore,
        fontScale: ReaderFontScale,
        onJumpToAnchor: @escaping (String, Int?) -> Void,
        onJumpToChapterAnchor: @escaping (Int, String?) -> Void,
        onToggleSectionCompleted: ((Int, String) -> Bool)? = nil
    ) {
        self.prepared = prepared
        self.scrollState = scrollState
        self.doodleStore = doodleStore
        self.fontScale = fontScale
        self.onJumpToAnchor = onJumpToAnchor
        self.onJumpToChapterAnchor = onJumpToChapterAnchor
        self.onToggleSectionCompleted = onToggleSectionCompleted
    }

    var body: some View {
        // Permanently mounted pill animated strictly via GPU opacity + offset (eliminates 39–47ms
        // mount/unmount & popover-recreation hitches on scroll reversal!). Equatable child skips body diff
        // completely when `isChromeVisible` toggles!
        let isChromeVisible = scrollState.isReadingChromeVisible || isScrubberPresented

        AppleBooksReadingFolioLivePill(
            prepared: prepared,
            scrollState: scrollState,
            doodleStore: doodleStore,
            fontScale: fontScale,
            isScrubberPresented: $isScrubberPresented,
            onJumpToAnchor: onJumpToAnchor,
            onJumpToChapterAnchor: onJumpToChapterAnchor,
            onToggleSectionCompleted: onToggleSectionCompleted
        )
        .equatable()
        .opacity(isChromeVisible ? 1 : 0)
        .offset(y: isChromeVisible ? 0 : (reduceMotion ? 0 : 16))
        .allowsHitTesting(isChromeVisible)
        .accessibilityHidden(!isChromeVisible)
        .animation(
            EditorialMotion.resolve(EditorialMotion.smooth, reduceMotion: reduceMotion),
            value: isChromeVisible
        )
    }
}

struct AppleBooksReadingFolioLivePill: View, Equatable {
    let prepared: PreparedChapterContent
    let scrollState: ReaderScrollState
    let doodleStore: ReaderDoodleStore
    let fontScale: ReaderFontScale
    @Binding var isScrubberPresented: Bool
    let onJumpToAnchor: (String, Int?) -> Void
    let onJumpToChapterAnchor: (Int, String?) -> Void
    let onToggleSectionCompleted: ((Int, String) -> Bool)?

    init(
        prepared: PreparedChapterContent,
        scrollState: ReaderScrollState,
        doodleStore: ReaderDoodleStore,
        fontScale: ReaderFontScale,
        isScrubberPresented: Binding<Bool>,
        onJumpToAnchor: @escaping (String, Int?) -> Void,
        onJumpToChapterAnchor: @escaping (Int, String?) -> Void,
        onToggleSectionCompleted: ((Int, String) -> Bool)? = nil
    ) {
        self.prepared = prepared
        self.scrollState = scrollState
        self.doodleStore = doodleStore
        self.fontScale = fontScale
        self._isScrubberPresented = isScrubberPresented
        self.onJumpToAnchor = onJumpToAnchor
        self.onJumpToChapterAnchor = onJumpToChapterAnchor
        self.onToggleSectionCompleted = onToggleSectionCompleted
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.prepared == rhs.prepared
            && lhs.scrollState === rhs.scrollState
            && lhs.doodleStore === rhs.doodleStore
            && lhs.fontScale == rhs.fontScale
            && lhs.isScrubberPresented == rhs.isScrubberPresented
    }

    private static let adaptiveLiquidGlassFill = Color(uiColor: UIColor { traits in
        let isDark = traits.userInterfaceStyle == .dark
        return EditorialRasterColors
            .resolve(isDark: isDark, isHighContrast: false)
            .elevatedSurface
            .withAlphaComponent(isDark ? 0.56 : 0.72)
    })

    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    private var totalSections: Int {
        max(prepared.sectionsMeta.count, 1)
    }

    var body: some View {
        let clampedProgress = min(max(scrollState.progress, 0.0), 1.0)
        let currentSectionNumber = min(max(scrollState.activeSectionIndex + 1, 1), totalSections)
        let remainingMinutes = max(1, Int(ceil(Double(prepared.readingMinutes) * max(0.05, 1.0 - clampedProgress))))

        let pillSurface = HStack(spacing: 10) {
            // Whisper-quiet inline reading progress rail
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(palette.linen)
                Capsule(style: .continuous)
                    .fill(palette.accent)
                    .scaleEffect(x: max(0.08, clampedProgress), y: 1, anchor: .leading)
            }
            .frame(width: 24, height: 3.5)
            .accessibilityHidden(true)

            HStack(spacing: 6) {
                Text("第 \(currentSectionNumber) / \(totalSections) 节")
                    .font(
                        EditorialFonts.scaledCode(
                            12,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        ).monospacedDigit()
                    )
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)

                Text("·")
                    .font(EditorialFonts.scaledCode(11.5, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .accessibilityHidden(true)

                Text("\(remainingMinutes) 分钟")
                    .font(EditorialFonts.scaled(12, weight: .medium, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
            }

            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(palette.mutedInk)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .frame(height: 36)

        // Docked cleanly at .bottomTrailing with zero wide bottom veil so the center reading column stays 100% unobstructed.
        Button {
            StudioHaptics.selection()
            isScrubberPresented.toggle()
        } label: {
            Group {
                if #available(iOS 26.0, *) {
                    // Native Liquid Glass supplies its own optical elevation shadow — avoid double-composited `.shadow`
                    pillSurface
                        .background(
                            Self.adaptiveLiquidGlassFill,
                            in: Capsule()
                        )
                        .glassEffect(.regular.interactive(), in: Capsule())
                        .overlay(
                            Capsule()
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                } else {
                    // Sculpted 100% opaque surface on iPadOS 17–25: zero live CABackdropLayer blur & zero alpha-blend over scrolling prose
                    pillSurface
                        .background(
                            Capsule()
                                .fill(palette.elevatedSurface)
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                        .studioTopHighlight(cornerRadius: StudioRadius.pill, palette: palette)
                }
            }
            .frame(minHeight: EditorialMetrics.minTapTarget, alignment: .bottom)
            .contentShape(Capsule())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.965, pressedOpacity: 0.90))
        .hoverEffect(.highlight)
        .accessibilityLabel("阅读进度：第 \(currentSectionNumber) 节，共 \(totalSections) 节，剩余约 \(remainingMinutes) 分钟")
        .accessibilityHint("轻点打开章节目录、书摘与笔记")
        .popover(isPresented: $isScrubberPresented, arrowEdge: .bottom) {
            AppleBooksSectionScrubberPopover(
                prepared: prepared,
                activeSectionIndex: scrollState.activeSectionIndex,
                progress: clampedProgress,
                doodleStore: doodleStore,
                fontScale: fontScale,
                onJumpToAnchor: { anchorId, sectionIdx in
                    isScrubberPresented = false
                    onJumpToAnchor(anchorId, sectionIdx)
                },
                onJumpToChapterAnchor: { targetChapterId, anchorId in
                    isScrubberPresented = false
                    onJumpToChapterAnchor(targetChapterId, anchorId)
                },
                onDismissPopover: {
                    isScrubberPresented = false
                },
                onToggleSectionCompleted: onToggleSectionCompleted
            )
            .environment(store)
            .environment(repository)
            .environment(\.editorialPalette, palette)
            .environment(\.studioFontScale, fontScale)
            .preferredColorScheme(store.readerAppearance.preferredColorScheme)
            .presentationCompactAdaptation(.popover)
        }
        .padding(.trailing, 20)
        .padding(.bottom, 16)
    }
}

// MARK: - Apple Books Section Scrubber & Saved Annotations Popover

private enum ReaderFolioPopoverTab: String, CaseIterable, Identifiable {
    case outline
    case annotations

    var id: String { rawValue }

    var title: String {
        switch self {
        case .outline: return "目录"
        case .annotations: return "书摘与笔记"
        }
    }
}

private enum ReaderAnnotationScope: String, CaseIterable, Identifiable {
    case currentChapter
    case allChapters

    var id: String { rawValue }

    var title: String {
        switch self {
        case .currentChapter: return "本章"
        case .allChapters: return "全部章节"
        }
    }
}

private enum ReaderSavedAnnotationKind {
    case epigraphHighlight
    case keyPointHighlight(sectionTitle: String)
    case chapterNote
}

private struct ReaderSavedAnnotationEntry: Identifiable {
    let id: String
    let chapterId: Int
    let chapterNumber: String
    let chapterTitle: String
    let kind: ReaderSavedAnnotationKind
    let previewText: String
    let targetAnchorId: String?
    let sectionIndex: Int?
    let sortSectionOrder: Int
    let sortSubOrder: Int
}

private struct AppleBooksSectionScrubberPopover: View {
    let prepared: PreparedChapterContent
    let activeSectionIndex: Int
    let progress: Double
    let doodleStore: ReaderDoodleStore
    let fontScale: ReaderFontScale
    let onJumpToAnchor: (String, Int?) -> Void
    let onJumpToChapterAnchor: (Int, String?) -> Void
    let onDismissPopover: () -> Void
    let onToggleSectionCompleted: ((Int, String) -> Bool)?

    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.openWindow) private var openWindow

    @State private var activeTab: ReaderFolioPopoverTab = .outline
    @State private var annotationScope: ReaderAnnotationScope = .currentChapter

    private var chapterHighlightsCount: Int {
        let prefix = "ch\(prepared.chapterId)::"
        return store.savedHighlightKeys.reduce(0) { $0 + ($1.hasPrefix(prefix) ? 1 : 0) }
    }

    private var chapterHasNote: Bool {
        guard let note = store.chapterNotes[prepared.chapterId] else { return false }
        return !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var totalNotesCount: Int {
        store.chapterNotes.values.reduce(0) { partial, raw in
            partial + (raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0 : 1)
        }
    }

    private var totalAnnotationsCount: Int {
        store.savedHighlightKeys.count + totalNotesCount
    }

    var body: some View {
        let archival = ArchivalHighlightStyle.resolve(for: palette)
        let percent = Int((min(max(progress, 0.0), 1.0) * 100).rounded())
        let isBookmarked = store.isBookmarked(prepared.chapterId)
        let isFocused = store.isFocusReadingMode

        VStack(alignment: .leading, spacing: 12) {
            popoverHeader(percent: percent)

            // 2. Clean Segmented Switch: 目录 | 书摘与笔记 (Zero Extra Top-Bar Buttons)
            StudioSlidingSegmentedControl(
                options: ReaderFolioPopoverTab.allCases,
                selection: $activeTab,
                style: .fullWidth,
                accessibilityTitle: "阅读目录与书摘笔记切换",
                title: \.title,
                badge: { tab in
                    tab == .annotations && totalAnnotationsCount > 0
                        ? "\(totalAnnotationsCount)"
                        : nil
                }
            )

            if activeTab == .outline {
                outlineTabContent(isFocused: isFocused, isBookmarked: isBookmarked)
            } else {
                annotationsTabContent(archival: archival)
            }
        }
        .padding(16)
        .frame(width: 344)
        .background(palette.elevatedSurface)
        .onAppear {
            if chapterHighlightsCount == 0 && !chapterHasNote && totalAnnotationsCount > 0 {
                annotationScope = .allChapters
            }
        }
    }

    private var completedSectionsCount: Int {
        store.completedSectionCount(
            for: prepared.chapterId,
            sectionIds: prepared.sectionsMeta.map(\.id)
        )
    }

    private func popoverHeader(percent: Int) -> some View {
        let totalSections = prepared.sectionsMeta.count
        let completedSections = completedSectionsCount

        // 1. Quiet 1-Line Folio Header (segmented switch below handles 目录 | 书摘与笔记 directly)
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("第 \(prepared.formattedNumber) 章")
                .font(
                    EditorialFonts.scaled(
                        13.5,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        scale: fontScale
                    )
                )
                .foregroundStyle(palette.ink)
                .lineLimit(1)

            Spacer(minLength: 8)

            HStack(spacing: 6) {
                if totalSections > 0 {
                    Text("已完成 \(completedSections)/\(totalSections) 节")
                        .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(completedSections > 0 ? palette.jade : palette.mutedInk)
                        .lineLimit(1)

                    Text("·")
                        .font(EditorialFonts.scaledCode(11, scale: fontScale))
                        .foregroundStyle(palette.hairline)
                        .accessibilityHidden(true)
                }

                Text("\(percent)%")
                    .font(EditorialFonts.scaledCode(11.5, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
                    .contentTransition(.numericText())
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                        value: percent
                    )
            }
        }
    }

    @ViewBuilder
    private func outlineTabContent(isFocused: Bool, isBookmarked: Bool) -> some View {
        sectionDotsScrubberTrack

        HairlineDivider()

        sectionJumpList

        HairlineDivider()

        outlineQuickControls(isFocused: isFocused, isBookmarked: isBookmarked)
    }

    private var sectionDotsScrubberTrack: some View {
        // Interactive Apple Books Section Dots Scrubber Track
        HStack(spacing: 6) {
            ForEach(prepared.sectionsMeta) { section in
                let isCurrent = section.index == activeSectionIndex
                let isPassed = section.index < activeSectionIndex
                let isChecked = store.isSectionCompleted(chapterId: prepared.chapterId, sectionId: section.id)

                Button {
                    StudioHaptics.selection()
                    onJumpToAnchor(section.id, section.index)
                } label: {
                    Capsule(style: .continuous)
                        .fill(
                            isChecked
                                ? palette.jade
                                : (isCurrent
                                    ? palette.accent
                                    : (isPassed ? palette.accent.opacity(0.42) : palette.linen))
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: 6)
                        .scaleEffect(x: 1.0, y: isCurrent ? 1.32 : 1.0, anchor: .center)
                        .frame(minHeight: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.94, pressedOpacity: 0.85))
                .hoverEffect(.highlight)
                .accessibilityLabel("跳转第 \(section.index + 1) 节：\(section.rawHeading)")
                .accessibilityAddTraits(isCurrent ? .isSelected : [])
            }
        }
        .animation(
            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
            value: activeSectionIndex
        )
        .padding(.horizontal, 2)
    }

    private var sectionJumpList: some View {
        // Compact Touch Section Jump List (+ Active Checkpoint Quick Jump)
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(prepared.sectionsMeta) { section in
                    let isCurrent = section.index == activeSectionIndex
                    let isSectionDone = store.isSectionCompleted(chapterId: prepared.chapterId, sectionId: section.id)

                    HStack(spacing: 4) {
                        if horizontalSizeClass == .compact {
                            Button {
                                StudioHaptics.selection()
                                var shouldDismissForPrompt = false
                                EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                                    if let onToggleSectionCompleted {
                                        shouldDismissForPrompt = onToggleSectionCompleted(prepared.chapterId, section.id)
                                    } else {
                                        let outcome = store.toggleSectionCompletedAndSyncDaily(
                                            chapterId: prepared.chapterId,
                                            sectionId: section.id,
                                            allSectionIds: prepared.sectionsMeta.map(\.id)
                                        )
                                        if outcome.isNowCompleted {
                                            store.showHud(
                                                icon: "checkmark.circle.fill",
                                                message: "已完成本节 · 已同步今日进度",
                                                tone: .jade
                                            )
                                        }
                                    }
                                }
                                if shouldDismissForPrompt {
                                    onDismissPopover()
                                }
                            } label: {
                                Image(systemName: isSectionDone ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 18, weight: isSectionDone ? .semibold : .regular))
                                    .foregroundStyle(isSectionDone ? palette.jade : palette.mutedInk.opacity(0.62))
                                    .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                            .accessibilityLabel(isSectionDone ? "取消第 \(section.index + 1) 节已完成标记" : "标记第 \(section.index + 1) 节已完成")
                            .accessibilityAddTraits(isSectionDone ? .isSelected : [])
                        }

                        Button {
                            StudioHaptics.selection()
                            onJumpToAnchor(section.id, section.index)
                        } label: {
                            HStack(spacing: 10) {
                                Text(section.indexLabel)
                                    .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale).monospacedDigit())
                                    .foregroundStyle(isSectionDone ? palette.jade : (isCurrent ? palette.accent : palette.mutedInk))
                                    .frame(minWidth: 20, alignment: .leading)

                                Text(section.heading)
                                    .font(
                                        EditorialFonts.scaled(
                                            13.5,
                                            weight: isCurrent ? .semibold : .regular,
                                            scale: fontScale
                                        )
                                    )
                                    .foregroundStyle(isCurrent ? palette.accent : (isSectionDone ? palette.secondaryInk : palette.ink))
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)

                                Spacer(minLength: 6)

                                if isCurrent {
                                    Image(systemName: "bookmark.fill")
                                        .font(.caption2)
                                        .foregroundStyle(palette.accent)
                                        .accessibilityHidden(true)
                                } else if isSectionDone && horizontalSizeClass != .compact {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.caption2)
                                        .foregroundStyle(palette.jade)
                                        .accessibilityHidden(true)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                    .fill(isCurrent ? palette.accentTint : Color.clear)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                        }
                        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.98, pressedOpacity: 0.86))
                        .hoverEffect(.highlight)
                        .accessibilityLabel("第 \(section.index + 1) 节：\(section.rawHeading)\(isSectionDone ? "，已完成" : "")")
                        .accessibilityAddTraits(isCurrent ? .isSelected : [])
                    }
                }

                if let checkpointAnchor = prepared.checkpointAnchorId {
                    Button {
                        StudioHaptics.selection()
                        onJumpToAnchor(checkpointAnchor, min(1, max(0, prepared.sectionsMeta.count - 1)))
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "bolt.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.accent)
                                .frame(minWidth: 20, alignment: .leading)

                            Text("主动检查点")
                                .font(EditorialFonts.scaled(13.5, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.ink)
                                .lineLimit(1)

                            Spacer(minLength: 6)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                        .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.98, pressedOpacity: 0.86))
                    .hoverEffect(.highlight)
                }
            }
        }
        .frame(maxHeight: 236)
    }

    private func outlineQuickControls(isFocused: Bool, isBookmarked: Bool) -> some View {
        // Quick Touch Controls (Focus Mode + Bookmark + Optional Doodle Visibility)
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                if horizontalSizeClass == .regular {
                    Button {
                        StudioHaptics.impact()
                        EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                            store.toggleFocusReadingMode()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isFocused ? "sidebar.left" : "book.pages")
                                .font(.caption.weight(.semibold))
                                .contentTransition(.symbolEffect(.replace))
                                .symbolEffect(.bounce, value: isFocused)
                                .symbolEffectsRemoved(reduceMotion)
                                .accessibilityHidden(true)
                            Text(isFocused ? "退出专注" : "专注阅读")
                                .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                                .lineLimit(1)
                        }
                        .foregroundStyle(isFocused ? palette.accentForeground : palette.ink)
                        .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .fill(isFocused ? palette.accent : palette.linen)
                        )
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
                            value: isFocused
                        )
                        .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.88))
                    .hoverEffect(.highlight)
                }

                StudioBookmarkButton(
                    isBookmarked: isBookmarked,
                    style: .pill(title: isBookmarked ? "已收藏" : "收藏本章"),
                    accessibilityItemName: "第 \(prepared.formattedNumber) 章",
                    reduceMotion: reduceMotion
                ) {
                    let nowBookmarked = store.toggleChapterBookmarked(prepared.chapterId)
                    StudioBookmarkFeedback.showHud(
                        store: store,
                        isBookmarked: nowBookmarked,
                        addedMessage: "已收藏第 \(prepared.formattedNumber) 章",
                        removedMessage: "已取消收藏第 \(prepared.formattedNumber) 章"
                    )
                }
            }

            if UIDevice.current.userInterfaceIdiom == .pad {
                Button {
                    StudioHaptics.impact()
                    onDismissPopover()
                    openWindow(id: "chapter-window", value: prepared.chapterId)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "rectangle.split.2x1")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                        Text("分屏独立窗口阅读")
                            .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.ink)
                    .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .fill(palette.linen)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                }
                .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                .hoverEffect(.highlight)
                .accessibilityLabel("在独立分屏窗口中打开第 \(prepared.chapterId) 章")
            }

            if doodleStore.hasStrokes {
                Button {
                    StudioHaptics.selection()
                    doodleStore.isInkHidden.toggle()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: doodleStore.isInkHidden ? "eye" : "eye.slash")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                        Text(doodleStore.isInkHidden ? "显示涂鸦" : "隐藏涂鸦")
                            .font(EditorialFonts.scaled(12, weight: .medium, scale: fontScale))
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.secondaryInk)
                    .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .fill(palette.linen)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                }
                .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                .hoverEffect(.highlight)
                .accessibilityLabel(doodleStore.isInkHidden ? "显示本章手写涂鸦" : "暂时隐藏本章手写涂鸦")
            }
        }
    }

    @ViewBuilder
    private func annotationsTabContent(archival: ArchivalHighlightStyle) -> some View {
        let entries = resolveSavedAnnotations(scope: annotationScope)

        annotationScopeBar(entryCount: entries.count)

        HairlineDivider()

        if entries.isEmpty {
            emptyAnnotationsPlaceholder
        } else {
            savedAnnotationsList(entries: entries, archival: archival)
        }
    }

    private func annotationScopeBar(entryCount: Int) -> some View {
        HStack(spacing: 6) {
            ForEach(ReaderAnnotationScope.allCases) { scope in
                let isSelected = annotationScope == scope
                Button {
                    guard annotationScope != scope else { return }
                    StudioHaptics.selection()
                    annotationScope = scope
                } label: {
                    Text(scope.title)
                        .font(EditorialFonts.scaled(11.5, weight: isSelected ? .semibold : .medium, scale: fontScale))
                        .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule()
                                .fill(isSelected ? palette.accentTint : palette.linen)
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                .hoverEffect(.highlight)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }

            Spacer(minLength: 4)

            Text("\(entryCount) 条")
                .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale).monospacedDigit())
                .foregroundStyle(palette.mutedInk)
        }
    }

    private var emptyAnnotationsPlaceholder: some View {
        VStack(spacing: 8) {
            Image(systemName: "highlighter")
                .font(.title3)
                .foregroundStyle(palette.mutedInk.opacity(0.65))
                .accessibilityHidden(true)

            Text(annotationScope == .currentChapter ? "本章暂无书摘或笔记" : "暂无书摘与笔记")
                .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.secondaryInk)

            if annotationScope == .currentChapter && totalAnnotationsCount > 0 {
                Button("查看全部章节（\(totalAnnotationsCount) 条）") {
                    StudioHaptics.selection()
                    annotationScope = .allChapters
                }
                .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.accent)
                .padding(.top, 2)
                .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 10)
        .padding(.vertical, 26)
    }

    private func savedAnnotationsList(
        entries: [ReaderSavedAnnotationEntry],
        archival: ArchivalHighlightStyle
    ) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(entries) { entry in
                    Button {
                        StudioHaptics.selection()
                        jump(to: entry)
                    } label: {
                        HStack(alignment: .top, spacing: 9) {
                            annotationBadgeIcon(for: entry.kind, archival: archival)
                                .padding(.top, 2)

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text("第 \(entry.chapterNumber) 章")
                                        .font(EditorialFonts.scaledCode(10.5, weight: .semibold, scale: fontScale).monospacedDigit())
                                        .foregroundStyle(entry.chapterId == prepared.chapterId ? palette.accent : palette.mutedInk)

                                    Text(annotationSubtitle(for: entry))
                                        .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                                        .foregroundStyle(palette.mutedInk)
                                        .lineLimit(1)

                                    Spacer(minLength: 4)

                                    Image(systemName: "arrow.up.right")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(palette.mutedInk.opacity(0.7))
                                        .accessibilityHidden(true)
                                }

                                Text(entry.previewText)
                                    .font(EditorialFonts.scaled(12.5, weight: .regular, scale: fontScale))
                                    .foregroundStyle(palette.ink)
                                    .lineLimit(2)
                                    .lineSpacing(2.5)
                                    .multilineTextAlignment(.leading)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .fill(annotationRowFill(for: entry.kind, archival: archival))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .strokeBorder(palette.hairline.opacity(0.75), lineWidth: 0.5)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.88))
                    .hoverEffect(.highlight)
                    .accessibilityLabel("跳转至第 \(entry.chapterId) 章，\(annotationSubtitle(for: entry))：\(entry.previewText)")
                }
            }
            .padding(.vertical, 2)
        }
        .frame(maxHeight: 286)
    }

    @ViewBuilder
    private func annotationBadgeIcon(
        for kind: ReaderSavedAnnotationKind,
        archival: ArchivalHighlightStyle
    ) -> some View {
        switch kind {
        case .epigraphHighlight:
            Image(systemName: "quote.opening")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(archival.icon)
                .frame(width: 18)
                .accessibilityHidden(true)
        case .keyPointHighlight:
            Image(systemName: "highlighter")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(archival.icon)
                .frame(width: 18)
                .accessibilityHidden(true)
        case .chapterNote:
            Image(systemName: "note.text")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accent)
                .frame(width: 18)
                .accessibilityHidden(true)
        }
    }

    private func annotationRowFill(
        for kind: ReaderSavedAnnotationKind,
        archival: ArchivalHighlightStyle
    ) -> Color {
        switch kind {
        case .epigraphHighlight, .keyPointHighlight:
            return archival.wash
        case .chapterNote:
            return palette.folio
        }
    }

    private func annotationSubtitle(for entry: ReaderSavedAnnotationEntry) -> String {
        switch entry.kind {
        case .epigraphHighlight:
            return "章节题记"
        case .keyPointHighlight(let sectionTitle):
            return sectionTitle
        case .chapterNote:
            return "批注笔记 · \(entry.chapterTitle)"
        }
    }

    private func jump(to entry: ReaderSavedAnnotationEntry) {
        if entry.chapterId == prepared.chapterId {
            let anchor = entry.targetAnchorId ?? "chapter-top-\(entry.chapterId)"
            onJumpToAnchor(anchor, entry.sectionIndex)
        } else {
            onJumpToChapterAnchor(entry.chapterId, entry.targetAnchorId)
        }
    }

    private func resolveSavedAnnotations(scope: ReaderAnnotationScope) -> [ReaderSavedAnnotationEntry] {
        var entries: [ReaderSavedAnnotationEntry] = []

        for key in store.savedHighlightKeys {
            let parts = key.components(separatedBy: "::")
            guard let first = parts.first,
                  first.hasPrefix("ch"),
                  let chapterId = Int(first.dropFirst(2)) else {
                continue
            }
            if scope == .currentChapter && chapterId != prepared.chapterId {
                continue
            }
            guard let chapter = repository.chapter(id: chapterId) else { continue }

            if parts.count == 2 && parts[1] == "epigraph" {
                let rawQuote = chapter.epigraph?.quote ?? chapter.subtitle
                let cleanQuote = Self.cleanPlainPreview(rawQuote)
                entries.append(
                    ReaderSavedAnnotationEntry(
                        id: "hl-\(key)",
                        chapterId: chapter.id,
                        chapterNumber: chapter.formattedNumber,
                        chapterTitle: chapter.title,
                        kind: .epigraphHighlight,
                        previewText: cleanQuote.isEmpty ? chapter.title : cleanQuote,
                        targetAnchorId: "chapter-top-\(chapter.id)",
                        sectionIndex: 0,
                        sortSectionOrder: -1,
                        sortSubOrder: 0
                    )
                )
            } else if parts.count == 4 && parts[2] == "kp", let kpIndex = Int(parts[3]) {
                let sectionId = parts[1]
                guard let secPos = chapter.sections.firstIndex(where: { $0.id == sectionId }) else { continue }
                let section = chapter.sections[secPos]
                guard let keyPoints = section.keyPoints, keyPoints.indices.contains(kpIndex) else { continue }
                let cleanText = Self.cleanPlainPreview(keyPoints[kpIndex])
                entries.append(
                    ReaderSavedAnnotationEntry(
                        id: "hl-\(key)",
                        chapterId: chapter.id,
                        chapterNumber: chapter.formattedNumber,
                        chapterTitle: chapter.title,
                        kind: .keyPointHighlight(sectionTitle: Self.cleanPlainPreview(section.heading)),
                        previewText: cleanText,
                        targetAnchorId: section.id,
                        sectionIndex: secPos,
                        sortSectionOrder: secPos,
                        sortSubOrder: kpIndex
                    )
                )
            }
        }

        for (chapterId, rawNote) in store.chapterNotes {
            if scope == .currentChapter && chapterId != prepared.chapterId {
                continue
            }
            let trimmed = rawNote.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, let chapter = repository.chapter(id: chapterId) else { continue }
            entries.append(
                ReaderSavedAnnotationEntry(
                    id: "note-\(chapterId)",
                    chapterId: chapter.id,
                    chapterNumber: chapter.formattedNumber,
                    chapterTitle: chapter.title,
                    kind: .chapterNote,
                    previewText: trimmed.replacingOccurrences(of: "\n", with: " "),
                    targetAnchorId: "chapter-\(chapter.id)-notes",
                    sectionIndex: nil,
                    sortSectionOrder: 10_000,
                    sortSubOrder: 0
                )
            )
        }

        entries.sort { lhs, rhs in
            if lhs.chapterId != rhs.chapterId {
                return lhs.chapterId < rhs.chapterId
            }
            if lhs.sortSectionOrder != rhs.sortSectionOrder {
                return lhs.sortSectionOrder < rhs.sortSectionOrder
            }
            return lhs.sortSubOrder < rhs.sortSubOrder
        }

        return entries
    }

    private static func cleanPlainPreview(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "`", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}


// MARK: - Isolated Active-Mode Leaves (Zero Root-Body Re-Evaluation on Tab Switch)

/// Dedicated `ToolbarContent` leaf so `ChapterReaderView.body` never observes `store.activeMode` or `doodleStore.hasStrokes`.
/// `RootShellView` permanently mounts `StudioAppearanceButton()` across all 5 modes; Reader supplies only the `涂鸦` button.
struct ReaderDoodleToolbarContent: ToolbarContent {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let isStandalone: Bool
    let hasActiveChapter: Bool
    let isDoodleMode: Bool
    let doodleStore: ReaderDoodleStore
    let onToggleDoodle: () -> Void

    init(
        isStandalone: Bool,
        hasActiveChapter: Bool,
        isDoodleMode: Bool,
        doodleStore: ReaderDoodleStore,
        onToggleDoodle: @escaping () -> Void
    ) {
        self.isStandalone = isStandalone
        self.hasActiveChapter = hasActiveChapter
        self.isDoodleMode = isDoodleMode
        self.doodleStore = doodleStore
        self.onToggleDoodle = onToggleDoodle
    }

    private var isToolbarActive: Bool {
        (isStandalone || store.activeMode == .reader) && hasActiveChapter
    }

    private var isCompactWidth: Bool {
        horizontalSizeClass == .compact
    }

    private var restingPencilLabel: some View {
        Image(systemName: "pencil.tip")
            .font(.body.weight(.medium))
            .foregroundStyle(palette.ink)
            .overlay(alignment: .topTrailing) {
                if doodleStore.hasStrokes {
                    Circle()
                        .fill(palette.warn)
                        .frame(width: 5, height: 5)
                        .offset(x: 3, y: -2)
                        .accessibilityHidden(true)
                }
            }
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
    }

    var body: some ToolbarContent {
        if isToolbarActive {
            if #available(iOS 26.0, *) {
                if isDoodleMode {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(action: onToggleDoodle) {
                            HStack(spacing: 4) {
                                if !isCompactWidth {
                                    Image(systemName: "pencil.tip")
                                        .font(.caption.weight(.bold))
                                        .accessibilityHidden(true)
                                }
                                Text("完成")
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(palette.accentForeground)
                            .fixedSize(horizontal: true, vertical: false)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(palette.accent)
                        .hoverEffect(.highlight)
                        .accessibilityLabel("退出涂鸦")
                        .accessibilityHint("保存涂鸦并返回正常精读")
                    }
                } else {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(action: onToggleDoodle) {
                            restingPencilLabel
                        }
                        .tint(palette.ink)
                        .hoverEffect(.highlight)
                        .accessibilityLabel("涂鸦")
                        .accessibilityValue(doodleStore.hasStrokes ? "已有 \(doodleStore.strokeCount) 笔涂鸦" : "未涂鸦")
                        .accessibilityHint("直接在精读正文上手写或荧光笔涂鸦")
                    }
                }
            } else {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onToggleDoodle) {
                        if isDoodleMode {
                            HStack(spacing: 4) {
                                if !isCompactWidth {
                                    Image(systemName: "pencil.tip")
                                        .font(.caption.weight(.bold))
                                        .accessibilityHidden(true)
                                }
                                Text("完成")
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(palette.accentForeground)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(palette.accent, in: Capsule())
                            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                            .contentShape(Rectangle())
                            .fixedSize(horizontal: true, vertical: false)
                        } else {
                            restingPencilLabel
                        }
                    }
                    .tint(isDoodleMode ? palette.accent : palette.ink)
                    .hoverEffect(.highlight)
                    .accessibilityLabel(isDoodleMode ? "退出涂鸦" : "涂鸦")
                    .accessibilityValue(doodleStore.hasStrokes ? "已有 \(doodleStore.strokeCount) 笔涂鸦" : "未涂鸦")
                    .accessibilityHint(isDoodleMode ? "保存涂鸦并返回正常精读" : "直接在精读正文上手写或荧光笔涂鸦")
                }
            }
        }
    }
}


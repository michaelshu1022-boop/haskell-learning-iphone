import SwiftUI
import UIKit

// MARK: - Compact iPhone Single-Row Segmented Reading Progress Rail (34pt)

/// Docked via `.safeAreaInset(edge: .top, spacing: 0)` on compact iPhone so prose & section headings
/// are never occluded by a floating folio pill. Collapses cleanly to a 2pt progress hairline in landscape.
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
                let clampedProgress = min(max(scrollState.progress, 0.0), 1.0)

                CompactReaderProgressRailView(
                    prepared: prepared,
                    activeSectionIndex: scrollState.activeSectionIndex,
                    progress: clampedProgress,
                    fontScale: fontScale,
                    onJumpToSection: { anchorId, sectionIdx in
                        onJumpToAnchor(anchorId, sectionIdx)
                    },
                    onOpenScrubber: {
                        isScrubberPresented = true
                    }
                )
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
                    .preferredColorScheme(store.resolvedColorScheme)
                    .cappingNativeTextStyles()
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                }
            }

            // Crisp 3pt sky-blue progress strip in portrait, 2pt hairline in landscape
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

/// 34pt single-row visual segmented chapter rail: interactive section segments
/// (jade = completed, accent = current, muted hairline = unread) + compact `k/N ⌄` capsule.
struct CompactReaderProgressRailView: View {
    let prepared: PreparedChapterContent
    let activeSectionIndex: Int
    let progress: Double
    let fontScale: ReaderFontScale
    let onJumpToSection: (String, Int) -> Void
    let onOpenScrubber: () -> Void

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        prepared: PreparedChapterContent,
        activeSectionIndex: Int,
        progress: Double,
        fontScale: ReaderFontScale,
        onJumpToSection: @escaping (String, Int) -> Void,
        onOpenScrubber: @escaping () -> Void
    ) {
        self.prepared = prepared
        self.activeSectionIndex = activeSectionIndex
        self.progress = progress
        self.fontScale = fontScale
        self.onJumpToSection = onJumpToSection
        self.onOpenScrubber = onOpenScrubber
    }

    var body: some View {
        let totalSections = max(prepared.sectionsMeta.count, 1)
        let currentSectionNumber = min(max(activeSectionIndex + 1, 1), totalSections)
        let remainingMinutes = max(1, Int(ceil(Double(prepared.readingMinutes) * max(0.05, 1.0 - progress))))
        let completedSections = store.completedSectionCount(
            for: prepared.chapterId,
            sectionIds: prepared.sectionsMeta.map(\.id)
        )

        HStack(spacing: 10) {
            sectionSegmentRail
            scrubberCapsuleButton(
                currentSectionNumber: currentSectionNumber,
                totalSections: totalSections,
                completedSections: completedSections,
                remainingMinutes: remainingMinutes
            )
        }
        .padding(.horizontal, 16)
        .frame(minHeight: EditorialMetrics.minTapTarget)
        .background(palette.canvas)
    }

    private var sectionSegmentRail: some View {
        let segmentSpacing: CGFloat = prepared.sectionsMeta.count > 8 ? 3 : 4

        return HStack(spacing: segmentSpacing) {
            ForEach(prepared.sectionsMeta) { section in
                let isCurrent = section.index == activeSectionIndex
                let isCompleted = store.isSectionCompleted(chapterId: prepared.chapterId, sectionId: section.id)
                let fillColor: Color = isCompleted
                    ? palette.jade
                    : (isCurrent ? palette.accent : palette.hairline.opacity(palette.isDark ? 0.85 : 0.72))

                Button {
                    StudioHaptics.selection()
                    onJumpToSection(section.id, section.index)
                } label: {
                    Capsule(style: .continuous)
                        .fill(fillColor)
                        .frame(maxWidth: .infinity)
                        .frame(height: isCurrent ? 6.5 : 4.5)
                        // Height ≥44; width stays a flexible share — never force minWidth 44
                        // (10 sections × 44 overflows iPhone portrait beside the 1/N capsule).
                        .editorialMinTapHeight()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    "第 \(section.index + 1) 节：\(section.rawHeading.withoutInlineCodeMarks)\(isCompleted ? "，已完成" : (isCurrent ? "，当前位置" : ""))"
                )
                .accessibilityHint("轻点跳转到本节")
                .accessibilityAddTraits(isCurrent ? .isSelected : [])
            }
        }
        .animation(
            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
            value: activeSectionIndex
        )
    }

    private func scrubberCapsuleButton(
        currentSectionNumber: Int,
        totalSections: Int,
        completedSections: Int,
        remainingMinutes: Int
    ) -> some View {
        Button {
            StudioHaptics.selection()
            onOpenScrubber()
        } label: {
            HStack(spacing: 4) {
                Text("\(currentSectionNumber)/\(totalSections)")
                    .font(
                        EditorialFonts.scaledCode(
                            11.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        ).monospacedDigit()
                    )
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(palette.mutedInk)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 8.5)
            .padding(.vertical, 4)
            .background(Capsule(style: .continuous).fill(palette.linen))
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 0.5)
            )
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
        .accessibilityLabel(
            "第 \(prepared.formattedNumber) 章阅读进度：第 \(currentSectionNumber) 节，共 \(totalSections) 节，已完成 \(completedSections) 节，剩余约 \(remainingMinutes) 分钟"
        )
        .accessibilityHint("轻点打开章节目录、书摘与笔记")
    }
}

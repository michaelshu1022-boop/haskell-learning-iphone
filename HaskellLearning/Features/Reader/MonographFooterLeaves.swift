import SwiftUI
import UIKit

// MARK: - Expressive Architectural Spread Footer

struct MonographFooterPreviewLeaf: View {
    let preview: PreparedNextPreview
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("下一章等着你")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.accent)
                if let nextNum = preview.nextNumber {
                    Text("第 \(nextNum) 章")
                        .font(EditorialFonts.scaledCode(12, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.mutedInk)
                }
            }

            if let nextTitle = preview.nextTitle {
                Text(nextTitle)
                    .font(EditorialFonts.scaledSubhead(fontScale))
                    .foregroundStyle(palette.ink)
            }

            MonographProseSurfaceRepresentable(surface: preview.previewSurface)
                .equatable()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 16)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(palette.structuralRule)
                .frame(width: 2)
                .accessibilityHidden(true)
        }
    }
}

struct MonographFooterSpreadCell: View {
    let target: PreparedChapterNavTarget?
    let isNext: Bool
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let actionRouter: ReaderBlockActionRouter
    var previewSurface: PreparedProseSurface? = nil

    /// Trait-adaptive archival numeral tone routed through `EditorialRasterColors` (zero hardcoded hex literals).
    private static let footerNumeralInk = Color(uiColor: UIColor { traits in
        let isDark = traits.userInterfaceStyle == .dark
        return EditorialRasterColors
            .resolve(isDark: isDark, isHighContrast: false)
            .mutedInk
            .withAlphaComponent(isDark ? 0.52 : 0.36)
    })

    var body: some View {
        if let target {
            Button {
                StudioHaptics.impact()
                actionRouter.navigateChapter(target.id)
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .center, spacing: 16) {
                        if !isNext {
                            Text(target.formattedNumber)
                                .font(EditorialFonts.scaled(34, weight: .light, design: .serif, scale: fontScale).monospacedDigit())
                                .foregroundStyle(Self.footerNumeralInk)
                                .accessibilityHidden(true)
                        }

                        VStack(alignment: isNext ? .trailing : .leading, spacing: 5) {
                            HStack(spacing: 5) {
                                if !isNext {
                                    Image(systemName: "arrow.left")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(palette.accent)
                                        .accessibilityHidden(true)
                                }
                                Text(isNext ? "下一章" : "上一章")
                                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                                    .foregroundStyle(palette.mutedInk)
                                if isNext {
                                    Image(systemName: "arrow.right")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(palette.accent)
                                        .accessibilityHidden(true)
                                }
                            }

                            Text(target.title)
                                .font(EditorialFonts.scaledCardTitle(fontScale))
                                .foregroundStyle(palette.ink)
                                .lineLimit(2)
                                .multilineTextAlignment(isNext ? .trailing : .leading)
                        }
                        .frame(maxWidth: .infinity, alignment: isNext ? .trailing : .leading)

                        if isNext {
                            Text(target.formattedNumber)
                                .font(EditorialFonts.scaled(34, weight: .light, design: .serif, scale: fontScale).monospacedDigit())
                                .foregroundStyle(Self.footerNumeralInk)
                                .accessibilityHidden(true)
                        }
                    }

                    if isNext, let previewSurface {
                        MonographProseSurfaceRepresentable(surface: previewSurface)
                            .equatable()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, 12)
                            .overlay(alignment: .leading) {
                                Rectangle()
                                    .fill(palette.structuralRule)
                                    .frame(width: 2)
                                    .accessibilityHidden(true)
                            }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 20)
                .frame(maxWidth: .infinity, minHeight: 84)
                .contentShape(Rectangle())
            }
            .buttonStyle(StudioLiteTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.90))
            .accessibilityLabel("\(isNext ? "下一章" : "上一章")：第 \(target.id) 章 \(target.rawTitle)")
        } else {
            Color.clear
                .frame(maxWidth: .infinity, minHeight: 1)
                .accessibilityHidden(true)
        }
    }
}

struct MonographChapterFooterView: View {
    let footer: PreparedChapterFooter
    let isWideDetail: Bool
    let actionRouter: ReaderBlockActionRouter

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showCompleteSeal: Bool = false
    @State private var sealTask: Task<Void, Never>? = nil

    init(
        footer: PreparedChapterFooter,
        isWideDetail: Bool,
        actionRouter: ReaderBlockActionRouter
    ) {
        self.footer = footer
        self.isWideDetail = isWideDetail
        self.actionRouter = actionRouter
    }

    var body: some View {
        let isCompleted = store.completedChapterIds.contains(footer.chapterId)

        VStack(alignment: .leading, spacing: 26) {
            HairlineDivider(structural: true)

            if let preview = footer.preview, isWideDetail || footer.next == nil {
                MonographFooterPreviewLeaf(preview: preview, fontScale: fontScale, palette: palette)
            }

            completionControl(isCompleted: isCompleted)

            spreadNavigationRow
        }
    }

    private func completionControl(isCompleted: Bool) -> some View {
        VStack(spacing: 10) {
            if showCompleteSeal {
                StudioChapterCompleteSealLottie(size: 44)
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
            }

            if horizontalSizeClass == .compact {
                Button {
                    handleToggleChapterCompleted(isCurrentlyCompleted: isCompleted)
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: isCompleted ? "checkmark.seal.fill" : "checkmark.circle.fill")
                            .contentTransition(.symbolEffect(.replace))
                            .symbolEffect(.bounce, value: isCompleted)
                            .symbolEffectsRemoved(reduceMotion)
                            .accessibilityHidden(true)
                        Text(isCompleted ? "已精读" : "标记已精读")
                            .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(
                    DuolingoTactileButtonStyle(
                        kind: isCompleted ? .reduction : .reader
                    )
                )
                .accessibilityLabel(isCompleted ? "取消本章已精读标记" : "标记第 \(footer.chapterId) 章已精读")
            } else {
                HStack {
                    Spacer()
                    let btnTint = isCompleted ? palette.verified : palette.accent
                    Button {
                        handleToggleChapterCompleted(isCurrentlyCompleted: isCompleted)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isCompleted ? "checkmark.circle.fill" : "checkmark.circle")
                                .contentTransition(.symbolEffect(.replace))
                                .symbolEffect(.bounce, value: isCompleted)
                                .symbolEffectsRemoved(reduceMotion)
                                .accessibilityHidden(true)
                            Text(isCompleted ? "已精读" : "标记本章已精读")
                        }
                        .font(EditorialFonts.scaled(15, weight: .medium, scale: fontScale))
                        .foregroundStyle(btnTint)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .background(Capsule().fill(btnTint.opacity(0.11)))
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    palette.isHighContrast ? btnTint : palette.hairline,
                                    lineWidth: palette.isHighContrast ? 1.25 : 0.5
                                )
                        )
                        .contentShape(Capsule())
                    }
                    .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                    .hoverEffect(.highlight)
                    .accessibilityLabel(isCompleted ? "取消本章已精读标记" : "标记第 \(footer.chapterId) 章已精读")
                    Spacer()
                }
            }
        }
        .onDisappear {
            sealTask?.cancel()
            sealTask = nil
            showCompleteSeal = false
        }
    }

    private func handleToggleChapterCompleted(isCurrentlyCompleted: Bool) {
        ReaderInteractiveTapGate.markHandled()
        let willBeCompleted = !isCurrentlyCompleted
        if willBeCompleted {
            StudioHaptics.success()
            sealTask?.cancel()
            showCompleteSeal = true
            let chapterTag = String(format: "%02d", footer.chapterId)
            let completeToast = CompanionVoice.chapterCompleteToast(chapterNumber: chapterTag)
            actionRouter.celebrate(
                kind: .chapterComplete,
                title: "第 \(chapterTag) 章通关！",
                subtitle: footer.chapterTitle
            )
            store.showHud(
                icon: "checkmark.seal.fill",
                message: completeToast,
                badge: "通关",
                tone: .jade
            )
            sealTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_600_000_000)
                guard !Task.isCancelled else { return }
                showCompleteSeal = false
            }
        } else {
            StudioHaptics.tap()
            sealTask?.cancel()
            sealTask = nil
            showCompleteSeal = false
            store.showHud(
                icon: "checkmark.circle",
                message: "已先撤回本章精读章，随时再回来盖！",
                tone: .neutral
            )
        }
        EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
            store.toggleChapterCompleted(footer.chapterId, chapterTitle: footer.chapterTitle)
        }
        if willBeCompleted {
            store.recordStudyActivity()
        }
    }

    private var spreadNavigationRow: some View {
        VStack(spacing: 0) {
            HairlineDivider()

            if isWideDetail {
                HStack(spacing: 0) {
                    MonographFooterSpreadCell(target: footer.previous, isNext: false, fontScale: fontScale, palette: palette, actionRouter: actionRouter)

                    Rectangle()
                        .fill(palette.hairline)
                        .frame(width: 0.5)
                        .padding(.vertical, 12)
                        .accessibilityHidden(true)

                    MonographFooterSpreadCell(target: footer.next, isNext: true, fontScale: fontScale, palette: palette, actionRouter: actionRouter)
                }
            } else {
                VStack(spacing: 0) {
                    if footer.previous != nil {
                        MonographFooterSpreadCell(target: footer.previous, isNext: false, fontScale: fontScale, palette: palette, actionRouter: actionRouter)
                        HairlineDivider()
                    }
                    if footer.next != nil {
                        MonographFooterSpreadCell(
                            target: footer.next,
                            isNext: true,
                            fontScale: fontScale,
                            palette: palette,
                            actionRouter: actionRouter,
                            previewSurface: footer.preview?.previewSurface
                        )
                    }
                }
            }

            HairlineDivider(structural: true)
        }
    }
}

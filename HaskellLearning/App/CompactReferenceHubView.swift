import SwiftUI

// MARK: - Compact Reference Hub (Hackage, Patterns & Workshop Entry)

struct CompactReferenceHubView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let modes: [AppMode]
    let lastVisitedMode: AppMode?
    let onOpenMode: (AppMode) -> Void
    let onOpenWorkshop: () -> Void

    init(
        modes: [AppMode],
        lastVisitedMode: AppMode?,
        onOpenMode: @escaping (AppMode) -> Void,
        onOpenWorkshop: @escaping () -> Void
    ) {
        self.modes = modes
        self.lastVisitedMode = lastVisitedMode
        self.onOpenMode = onOpenMode
        self.onOpenWorkshop = onOpenWorkshop
    }

    private func iconKind(for mode: AppMode) -> DuolingoTactileIconKind {
        switch mode {
        case .hackage:
            return .reference
        case .patterns:
            return .graph
        case .reduction:
            return .reduction
        case .typeclass:
            return .graph
        case .reader:
            return .reader
        }
    }

    private func badgeText(for mode: AppMode) -> String {
        switch mode {
        case .hackage:
            let curatedCount = repository.hackageSignatures.count
            return curatedCount > 0 ? "\(curatedCount) 精选 · 全量 Hoogle" : "Hoogle 签名检索"
        case .patterns:
            let count = repository.fpPatterns.count
            return count > 0 ? "\(count) 篇工程对比" : "反模式 vs 地道写法"
        default:
            return mode.shortTitle
        }
    }

    private func resumePreviewSubtitle(for mode: AppMode) -> String {
        switch mode {
        case .hackage:
            switch store.hackageScope {
            case .curated:
                if let id = store.selectedCuratedSignatureId,
                   let sig = repository.hackageSignature(id: id) {
                    return "当前停留：\(sig.name) · \(sig.module)"
                }
            case .indexSignatures:
                if let sig = store.selectedIndexSignature {
                    return "当前停留：\(sig.symbolName) · \(sig.packageName)"
                }
            case .packages:
                if let pkg = store.selectedIndexPackage {
                    return "当前停留：\(pkg.name) v\(pkg.version)"
                }
            }
            return "接着翻上次查的 Hackage 签名和生态包"
        case .patterns:
            if let id = store.selectedPatternId,
               let item = repository.fpPattern(id: id) {
                return "当前停留：\(item.num) · \(item.title)"
            }
            return "接着对比上次看的函数式惯用写法"
        default:
            return mode.subtitle
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Craft × Duolingo Hub Opener
                HStack(alignment: .center, spacing: 14) {
                    DuolingoTactileIconView(
                        kind: .reference,
                        isActive: true,
                        isDark: palette.isDark,
                        size: 42
                    )

                    VStack(alignment: .leading, spacing: 3) {
                        Text("速查与精进")
                            .font(EditorialFonts.scaled(22, weight: .bold, scale: fontScale))
                            .foregroundStyle(palette.ink)
                            .fixedSize(horizontal: false, vertical: true)

                        Text("查函数签名、避常见坑、顺手去工坊玩两把，都在这儿！")
                            .font(EditorialFonts.scaledFootnote(fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.top, 4)

                // Quick-Resume Card when returning from Hackage or Patterns (#13)
                if let lastMode = lastVisitedMode {
                    let resumeKind = iconKind(for: lastMode)
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            Text("接着上次看")
                                .font(EditorialFonts.scaled(11.5, weight: .bold, scale: fontScale))
                                .foregroundStyle(resumeKind.foregroundAccent(isDark: palette.isDark))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(resumeKind.tintFill(isDark: palette.isDark))
                                )

                            Spacer(minLength: 8)

                            Text("已返回入口")
                                .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.mutedInk)
                        }

                        HStack(alignment: .center, spacing: 12) {
                            DuolingoTactileIconView(
                                kind: resumeKind,
                                isActive: true,
                                isDark: palette.isDark,
                                size: 36
                            )

                            VStack(alignment: .leading, spacing: 3) {
                                Text(lastMode.title)
                                    .font(EditorialFonts.scaledCardTitle(fontScale))
                                    .foregroundStyle(palette.ink)
                                    .fixedSize(horizontal: false, vertical: true)

                                Text(resumePreviewSubtitle(for: lastMode))
                                    .font(EditorialFonts.scaledFootnote(fontScale))
                                    .foregroundStyle(palette.secondaryInk)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Button {
                                onOpenMode(lastMode)
                            } label: {
                                Text("接着看")
                                    .font(EditorialFonts.scaled(13, weight: .bold, scale: fontScale))
                            }
                            .buttonStyle(DuolingoTactileButtonStyle(kind: resumeKind, compact: true))
                            .fixedSize()
                        }
                    }
                    .padding(16)
                    .craftTactileCard(
                        palette: palette,
                        cornerRadius: StudioRadius.lg,
                        bevelColor: resumeKind.lipColor.opacity(palette.isDark ? 0.45 : 0.28)
                    )
                }

                // Core Reference Library Cards
                VStack(alignment: .leading, spacing: 12) {
                    EditorialSectionHeader(title: "随手速查书架")

                    ForEach(modes) { mode in
                        let kind = iconKind(for: mode)
                        Button {
                            onOpenMode(mode)
                        } label: {
                            HStack(alignment: .center, spacing: 14) {
                                DuolingoTactileIconView(
                                    kind: kind,
                                    isActive: true,
                                    isDark: palette.isDark,
                                    size: 40
                                )

                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 8) {
                                        Text(mode.title)
                                            .font(EditorialFonts.scaledCardTitle(fontScale))
                                            .foregroundStyle(palette.ink)
                                            .fixedSize(horizontal: false, vertical: true)

                                        Text(badgeText(for: mode))
                                            .font(EditorialFonts.scaled(10.5, weight: .semibold, scale: fontScale))
                                            .foregroundStyle(kind.foregroundAccent(isDark: palette.isDark))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2.5)
                                            .background(
                                                Capsule(style: .continuous)
                                                    .fill(kind.tintFill(isDark: palette.isDark))
                                            )
                                            .lineLimit(1)
                                    }

                                    Text(mode.subtitle)
                                        .font(EditorialFonts.scaledFootnote(fontScale))
                                        .foregroundStyle(palette.secondaryInk)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)

                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(palette.mutedInk)
                                    .accessibilityHidden(true)
                            }
                            .padding(16)
                            .contentShape(Rectangle())
                            .craftTactileCard(palette: palette, cornerRadius: StudioRadius.lg)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(mode.title)，\(mode.subtitle)")
                    }
                }

                // Interactive Workshop Quick-Jump Card (Showcases Option B `.workshop` Brick Icon)
                VStack(alignment: .leading, spacing: 12) {
                    EditorialSectionHeader(title: "动手小实验室")

                    Button {
                        onOpenWorkshop()
                    } label: {
                        HStack(alignment: .center, spacing: 14) {
                            DuolingoTactileIconView(
                                kind: .workshop,
                                isActive: true,
                                isDark: palette.isDark,
                                size: 40
                            )

                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 8) {
                                    Text("交互工坊")
                                        .font(EditorialFonts.scaledCardTitle(fontScale))
                                        .foregroundStyle(palette.ink)

                                    Text("进来玩玩")
                                        .font(EditorialFonts.scaled(10.5, weight: .semibold, scale: fontScale))
                                        .foregroundStyle(DuolingoTactileIconKind.workshop.foregroundAccent(isDark: palette.isDark))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2.5)
                                        .background(
                                            Capsule(style: .continuous)
                                                .fill(DuolingoTactileIconKind.workshop.tintFill(isDark: palette.isDark))
                                        )
                                }

                                Text("魔方群作用、音乐循环、递归画布——边拨滑块边看纯函数怎么运转！")
                                    .font(EditorialFonts.scaledFootnote(fontScale))
                                    .foregroundStyle(palette.secondaryInk)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Image(systemName: "arrow.up.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(DuolingoTactileIconKind.workshop.foregroundAccent(isDark: palette.isDark))
                                .accessibilityHidden(true)
                        }
                        .padding(16)
                        .contentShape(Rectangle())
                        .craftTactileCard(
                            palette: palette,
                            cornerRadius: StudioRadius.lg,
                            bevelColor: DuolingoTactileIconKind.workshop.lipColor.opacity(palette.isDark ? 0.42 : 0.24)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("打开交互工坊")
                }

                // Desktop Widget Card
                VStack(alignment: .leading, spacing: 12) {
                    EditorialSectionHeader(title: "主屏小搭子")

                    HStack(alignment: .center, spacing: 14) {
                        DuolingoTactileIconView(
                            kind: .reader,
                            isActive: true,
                            isDark: palette.isDark,
                            size: 36
                        )

                        VStack(alignment: .leading, spacing: 3) {
                            Text("每日一张 Haskell 概念卡")
                                .font(EditorialFonts.scaledCardTitle(fontScale))
                                .foregroundStyle(palette.ink)
                                .fixedSize(horizontal: false, vertical: true)

                            Text("把 λ 小组件放到 iPhone 主屏幕，每天亮屏瞄一眼就能顺手多记一个概念。")
                                .font(EditorialFonts.scaledFootnote(fontScale))
                                .foregroundStyle(palette.secondaryInk)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(16)
                    .craftTactileCard(palette: palette, cornerRadius: StudioRadius.lg)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 56)
        }
        .background(palette.canvas.ignoresSafeArea())
    }
}

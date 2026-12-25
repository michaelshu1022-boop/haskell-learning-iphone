import Foundation
import SwiftUI

// MARK: - Hackage Sidebar Contextual Filters, Kind Selector & Search Bar

extension HackageSidebarView {
    func rebuildFilterOptions() {
        let curatedBookmarkCount = HackageBookmarkKey.count(in: store.bookmarkedHackageIds, for: .curated)
        let indexBookmarkCount = HackageBookmarkKey.count(in: store.bookmarkedHackageIds, for: .indexSignatures)
        let pkgBookmarkCount = HackageBookmarkKey.count(in: store.bookmarkedHackageIds, for: .packages)

        var curatedOpts: [StudioSidebarFilterOption] = [
            StudioSidebarFilterOption(id: "ALL", title: "全部"),
            StudioSidebarFilterOption(
                id: HackageBookmarkKey.filterId,
                title: "已收藏",
                count: curatedBookmarkCount > 0 ? curatedBookmarkCount : nil,
                systemImage: "bookmark.fill"
            )
        ]
        for category in repository.hackageCuratedCategories {
            curatedOpts.append(
                StudioSidebarFilterOption(id: category, title: HackageLabels.curatedCategory(category))
            )
        }

        let fromDataset = repository.hackageIndex.corePackages.map(\.name)
        let names = fromDataset.isEmpty
            ? ["base", "containers", "text", "bytestring", "mtl", "transformers", "vector", "aeson"]
            : Array(fromDataset.prefix(12))

        var coreOpts: [StudioSidebarFilterOption] = [
            StudioSidebarFilterOption(id: "ALL", title: "全部包"),
            StudioSidebarFilterOption(
                id: HackageBookmarkKey.filterId,
                title: "已收藏",
                count: indexBookmarkCount > 0 ? indexBookmarkCount : nil,
                systemImage: "bookmark.fill"
            )
        ]
        for name in names {
            coreOpts.append(StudioSidebarFilterOption(id: name, title: name))
        }
        if selectedIndexPackage != "ALL",
           selectedIndexPackage != HackageBookmarkKey.filterId,
           !coreOpts.contains(where: { $0.id == selectedIndexPackage }) {
            coreOpts.insert(
                StudioSidebarFilterOption(id: selectedIndexPackage, title: selectedIndexPackage),
                at: 2
            )
        }

        var pkgCatOpts: [StudioSidebarFilterOption] = [
            StudioSidebarFilterOption(id: "ALL", title: "全部分类"),
            StudioSidebarFilterOption(
                id: HackageBookmarkKey.filterId,
                title: "已收藏",
                count: pkgBookmarkCount > 0 ? pkgBookmarkCount : nil,
                systemImage: "bookmark.fill"
            )
        ]
        for cat in (repository.hackageIndex.categories ?? []).prefix(12) {
            pkgCatOpts.append(
                StudioSidebarFilterOption(id: cat.category, title: cat.category, count: cat.count)
            )
        }

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            if cachedCuratedCategoryOptions != curatedOpts {
                cachedCuratedCategoryOptions = curatedOpts
            }
            if cachedCorePackageOptions != coreOpts {
                cachedCorePackageOptions = coreOpts
            }
            if cachedPackageCategoryOptions != pkgCatOpts {
                cachedPackageCategoryOptions = pkgCatOpts
            }
        }
    }

    private var indexKindFilterMenu: some View {
        Menu {
            ForEach(["ALL", "function", "class", "data"], id: \.self) { kind in
                Button {
                    guard selectedIndexKind != kind else { return }
                    StudioHaptics.selection()
                    jumpCoordinator.clearPinnedIndexSignature()
                    selectedIndexKind = kind
                    indexSignatureFilterSettleToken &+= 1
                } label: {
                    if selectedIndexKind == kind {
                        Label(kindLabel(kind), systemImage: "checkmark")
                    } else {
                        Text(kindLabel(kind))
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(kindLabel(selectedIndexKind))
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(selectedIndexKind == "ALL" ? palette.secondaryInk : palette.tintedSelectionInk)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(selectedIndexKind == "ALL" ? palette.linen : palette.tintedSelectionFill)
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        selectedIndexKind == "ALL" ? palette.hairline : palette.tintedSelectionBorder,
                        lineWidth: palette.isHighContrast ? 1.0 : 0.5
                    )
            )
            .frame(minHeight: 30, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .fixedSize(horizontal: true, vertical: false)
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.88))
        .hoverEffect(.highlight)
        .accessibilityLabel("按符号种类筛选")
        .accessibilityValue(kindLabel(selectedIndexKind))
        .animation(
            EditorialMotion.resolve(.spring(response: 0.24, dampingFraction: 0.86), reduceMotion: reduceMotion),
            value: selectedIndexKind
        )
    }

    var contextualFilterStrip: some View {
        ZStack {
            StudioLiquidFilterChipBar(
                items: cachedCuratedCategoryOptions,
                selection: selectedCuratedCategory,
                title: { $0.title },
                badgeCount: { $0.count },
                icon: { $0.systemImage },
                accessibilityId: { "hackage_curated_filter_\($0.id)" },
                onSelect: { option in
                    guard selectedCuratedCategory != option.id else { return }
                    selectedCuratedCategory = option.id
                    curatedFilterSettleToken &+= 1
                }
            )
            .opacity(store.hackageScope == .curated ? 1 : 0)
            .offset(y: (!reduceMotion && store.hackageScope != .curated) ? 3 : 0)
            .allowsHitTesting(store.hackageScope == .curated)
            .accessibilityHidden(store.hackageScope != .curated)
            .zIndex(store.hackageScope == .curated ? 1 : 0)

            HStack(spacing: 6) {
                StudioLiquidFilterChipBar(
                    items: cachedCorePackageOptions,
                    selection: selectedIndexPackage,
                    title: { $0.title },
                    badgeCount: { $0.count },
                    icon: { $0.systemImage },
                    accessibilityId: { "hackage_index_filter_\($0.id)" },
                    onSelect: { option in
                        guard selectedIndexPackage != option.id else { return }
                        jumpCoordinator.clearPinnedIndexSignature()
                        selectedIndexPackage = option.id
                        indexSignatureFilterSettleToken &+= 1
                    }
                )

                indexKindFilterMenu
            }
            .opacity(store.hackageScope == .indexSignatures ? 1 : 0)
            .offset(y: (!reduceMotion && store.hackageScope != .indexSignatures) ? 3 : 0)
            .allowsHitTesting(store.hackageScope == .indexSignatures)
            .accessibilityHidden(store.hackageScope != .indexSignatures)
            .zIndex(store.hackageScope == .indexSignatures ? 1 : 0)

            StudioLiquidFilterChipBar(
                items: cachedPackageCategoryOptions,
                selection: selectedPackageCategory,
                title: { $0.title },
                badgeCount: { $0.count },
                icon: { $0.systemImage },
                accessibilityId: { "hackage_package_filter_\($0.id)" },
                onSelect: { option in
                    guard selectedPackageCategory != option.id else { return }
                    selectedPackageCategory = option.id
                    indexPackageFilterSettleToken &+= 1
                }
            )
            .opacity(store.hackageScope == .packages ? 1 : 0)
            .offset(y: (!reduceMotion && store.hackageScope != .packages) ? 3 : 0)
            .allowsHitTesting(store.hackageScope == .packages)
            .accessibilityHidden(store.hackageScope != .packages)
            .zIndex(store.hackageScope == .packages ? 1 : 0)
        }
        .transaction(value: store.hackageScope) { tx in
            if reduceMotion {
                tx.animation = nil
            } else {
                tx.disablesAnimations = false
                tx.animation = .spring(response: 0.24, dampingFraction: 0.88)
            }
        }
    }

    private func kindLabel(_ kind: String) -> String {
        switch kind {
        case "ALL": return "全种类"
        case "function": return "function"
        case "class", "typeclass": return "typeclass"
        case "data": return "data"
        default: return kind
        }
    }
}

// MARK: - Isolated Active-Mode Sidebar Search Leaf (Zero Hackage Body Re-Evaluation on Tab Switch)

struct HackageSidebarSearchBar: View {
    @Environment(AppStateStore.self) private var store
    @Binding var text: String
    let prompt: String
    var onFocusTransitionChange: ((Bool) -> Void)? = nil

    init(
        text: Binding<String>,
        prompt: String,
        onFocusTransitionChange: ((Bool) -> Void)? = nil
    ) {
        self._text = text
        self.prompt = prompt
        self.onFocusTransitionChange = onFocusTransitionChange
    }

    var body: some View {
        StudioSidebarSearchField(
            text: $text,
            prompt: prompt,
            accessibilityIdentifier: "hackage_sidebar_search",
            isActiveWorkspace: store.activeMode == .hackage,
            onFocusTransitionChange: onFocusTransitionChange
        )
    }
}

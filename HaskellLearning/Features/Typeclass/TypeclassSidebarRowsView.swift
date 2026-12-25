import SwiftUI

// MARK: - Zero-Truncation Isolated Sidebar Rows (`TypeclassGraphSidebarRow` & `TypedHoleSidebarRow`)

private struct TypeclassGraphSidebarRowContent: View, Equatable {
    let nodeId: String
    let kindShort: String
    let isSelected: Bool
    let relation: TypeclassRowRelation
    let lastRelationLabel: String
    let selectionPulseToken: Int
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let reduceMotion: Bool

    var body: some View {
        let relationLabel = relation.label
        let hasRelation = relationLabel != nil
        let selectionAnimation: Animation? = reduceMotion ? nil : TypeclassSidebarMotion.selectionSpring

        HStack(alignment: .center, spacing: 9) {
            // Fixed-frame architectural node dot + unified pure-GPU dual-ring pulse (0% idle CPU)
            ZStack {
                StudioSidebarSelectPulse(
                    trigger: selectionPulseToken,
                    reduceMotion: reduceMotion,
                    accentColor: palette.accent,
                    baseSize: 11
                )

                Circle()
                    .fill(
                        isSelected
                            ? palette.accent
                            : (hasRelation ? palette.secondaryInk.opacity(0.76) : palette.structuralRule.opacity(0.72))
                    )
                    .frame(width: 6.5, height: 6.5)
                    .scaleEffect(isSelected ? 1.0 : (hasRelation ? 0.84 : 0.68))
                    .animation(selectionAnimation, value: isSelected)
                    .animation(selectionAnimation, value: hasRelation)
            }
            .frame(width: 12, height: max(14, round(14 * fontScale.scaleMultiplier)))
            .accessibilityHidden(true)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(nodeId)
                    .font(EditorialFonts.scaledCode(
                        13.5,
                        weight: EditorialFonts.weight(
                            for: legibilityWeight,
                            regular: isSelected ? .semibold : .medium,
                            bold: .bold
                        ),
                        scale: fontScale
                    ))
                    .foregroundStyle(isSelected ? palette.tintedSelectionInk : palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.80)
                    .allowsTightening(true)
                    .layoutPriority(2)
                    .animation(selectionAnimation, value: isSelected)

                Spacer(minLength: 4)

                // Constant-structure trailing ZStack: zero UICollectionView subview swap or width jitter
                ZStack(alignment: .trailing) {
                    Text(kindShort)
                        .font(EditorialFonts.scaledCode(10.5, weight: .regular, scale: fontScale))
                        .foregroundStyle(isSelected ? palette.secondaryInk : palette.mutedInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                        .allowsTightening(true)
                        .scaleEffect(reduceMotion ? 1.0 : (hasRelation ? 0.92 : 1.0), anchor: .trailing)
                        .opacity(hasRelation ? 0 : 1)
                        .animation(selectionAnimation, value: hasRelation)
                        .animation(selectionAnimation, value: isSelected)
                        .accessibilityHidden(hasRelation)

                    Text(relationLabel ?? lastRelationLabel)
                        .font(EditorialFonts.scaledCode(10.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(palette.linen))
                        .overlay(Capsule().strokeBorder(palette.hairline, lineWidth: 0.5))
                        .scaleEffect(reduceMotion ? 1.0 : (hasRelation ? 1.0 : 0.84), anchor: .trailing)
                        .offset(x: reduceMotion ? 0 : (hasRelation ? 0 : 3))
                        .opacity(hasRelation ? 1 : 0)
                        .animation(selectionAnimation, value: hasRelation)
                        .accessibilityHidden(!hasRelation)
                }
                .layoutPriority(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 12)
        .padding(.trailing, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(isSelected ? palette.tintedSelectionFill : Color.clear)
                .animation(selectionAnimation, value: isSelected)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(
                    isSelected ? palette.tintedSelectionBorder : Color.clear,
                    lineWidth: palette.isHighContrast ? 1.0 : 0.75
                )
                .animation(selectionAnimation, value: isSelected)
        )
        .overlay(alignment: .leading) {
            StudioSidebarSelectionRail(
                isSelected: isSelected,
                reduceMotion: reduceMotion,
                accentColor: palette.accent
            )
            .padding(.leading, 4)
        }
        .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
    }
}

struct TypeclassGraphSidebarRow: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isCompactSidebarSheet) private var isCompactSidebarSheet
    @Environment(\.dismissCompactDirectorySheet) private var dismissCompactDirectorySheet

    let node: TypeclassNode
    let rowState: TypeclassSidebarRowState
    let selectionStore: TypeclassSidebarSelectionStore
    let studio: TypeclassStudioCoordinator

    init(
        node: TypeclassNode,
        rowState: TypeclassSidebarRowState,
        selectionStore: TypeclassSidebarSelectionStore,
        studio: TypeclassStudioCoordinator
    ) {
        self.node = node
        self.rowState = rowState
        self.selectionStore = selectionStore
        self.studio = studio
    }

    var body: some View {
        let isSelected = rowState.isSelected
        let relation = rowState.relation
        let lastRelationLabel = rowState.lastRelationLabel
        let selectionPulseToken = rowState.selectionPulseToken
        let relationLabel = relation.label

        Button {
            StudioHaptics.selection()
            selectionStore.syncGraphSelection(
                to: node.id,
                animated: !reduceMotion,
                pulseIfAlreadySelected: true
            )
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                if isCompactSidebarSheet && store.typeclassSubmode != .graph {
                    store.typeclassSubmode = .graph
                }
                if store.selectedTypeclassId != node.id {
                    store.selectedTypeclassId = node.id
                }
            }
            studio.requestFocus(on: node.id, in: repository, forceCenter: isCompactSidebarSheet)
            if isCompactSidebarSheet {
                dismissCompactDirectorySheet?()
            }
        } label: {
            TypeclassGraphSidebarRowContent(
                nodeId: node.id,
                kindShort: node.kindShort,
                isSelected: isSelected,
                relation: relation,
                lastRelationLabel: lastRelationLabel,
                selectionPulseToken: selectionPulseToken,
                palette: palette,
                fontScale: fontScale,
                legibilityWeight: legibilityWeight,
                reduceMotion: reduceMotion
            )
            .equatable()
        }
        .buttonStyle(StudioSidebarRowButtonStyle(reduceMotion: reduceMotion))
        .hoverEffect(.highlight)
        .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityLabel("\(node.id)，模块 \(node.module)，种类 \(node.kindShort)\(relationLabel.map { "，\($0)" } ?? "")")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct TypedHoleSidebarRowContent: View, Equatable {
    let indexText: String
    let displayTitle: String
    let isSelected: Bool
    let isSolved: Bool
    let selectionPulseToken: Int
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let reduceMotion: Bool

    var body: some View {
        let selectionAnimation: Animation? = reduceMotion ? nil : TypeclassSidebarMotion.selectionSpring

        HStack(alignment: .center, spacing: 8) {
            StudioSidebarIndexBadge(
                indexText,
                isSelected: isSelected,
                isCompleted: isSolved
            )
            .animation(selectionAnimation, value: isSelected)
            .animation(selectionAnimation, value: isSolved)
            .background {
                StudioSidebarSelectPulse(
                    trigger: selectionPulseToken,
                    reduceMotion: reduceMotion,
                    accentColor: palette.accent,
                    baseSize: 16
                )
            }

            Text(displayTitle)
                .font(EditorialFonts.scaled(
                    13.5,
                    weight: EditorialFonts.weight(
                        for: legibilityWeight,
                        regular: isSelected ? .semibold : .medium,
                        bold: .bold
                    ),
                    scale: fontScale
                ))
                .foregroundStyle(isSelected ? palette.tintedSelectionInk : palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.76)
                .allowsTightening(true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(selectionAnimation, value: isSelected)

            // Always mounted constant-slot completion checkmark for smooth pure-GPU pop without row reflow
            Image(systemName: "checkmark")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isSelected ? palette.tintedSelectionInk : palette.verified)
                .frame(width: 14, alignment: .trailing)
                .scaleEffect(reduceMotion ? 1.0 : (isSolved ? 1.0 : 0.45))
                .opacity(isSolved ? 1.0 : 0.0)
                .animation(selectionAnimation, value: isSolved)
                .animation(selectionAnimation, value: isSelected)
                .accessibilityHidden(true)
        }
        .padding(.leading, 12)
        .padding(.trailing, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(isSelected ? palette.tintedSelectionFill : Color.clear)
                .animation(selectionAnimation, value: isSelected)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(
                    isSelected ? palette.tintedSelectionBorder : Color.clear,
                    lineWidth: palette.isHighContrast ? 1.0 : 0.75
                )
                .animation(selectionAnimation, value: isSelected)
        )
        .overlay(alignment: .leading) {
            StudioSidebarSelectionRail(
                isSelected: isSelected,
                reduceMotion: reduceMotion,
                accentColor: palette.accent
            )
            .padding(.leading, 4)
        }
        .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
    }
}

struct TypedHoleSidebarRow: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isCompactSidebarSheet) private var isCompactSidebarSheet
    @Environment(\.dismissCompactDirectorySheet) private var dismissCompactDirectorySheet

    let item: IndexedTypedHoleSidebarItem
    let rowState: TypedHoleSidebarRowState
    let selectionStore: TypeclassSidebarSelectionStore

    init(
        item: IndexedTypedHoleSidebarItem,
        rowState: TypedHoleSidebarRowState,
        selectionStore: TypeclassSidebarSelectionStore
    ) {
        self.item = item
        self.rowState = rowState
        self.selectionStore = selectionStore
    }

    var body: some View {
        let isSelected = rowState.isSelected
        let isSolved = rowState.isSolved
        let selectionPulseToken = rowState.selectionPulseToken

        Button {
            if !isCompactSidebarSheet && isSelected && store.typeclassSubmode == .typedHoles {
                return
            }
            StudioHaptics.selection()
            selectionStore.syncHoleSelection(
                to: item.holeId,
                solvedIds: store.solvedTypedHoleIds,
                animated: !reduceMotion
            )
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                if isCompactSidebarSheet && store.typeclassSubmode != .typedHoles {
                    store.typeclassSubmode = .typedHoles
                }
                if store.selectedTypedHoleId != item.holeId {
                    store.selectedTypedHoleId = item.holeId
                }
            }
            if isCompactSidebarSheet {
                dismissCompactDirectorySheet?()
            }
        } label: {
            TypedHoleSidebarRowContent(
                indexText: item.indexText,
                displayTitle: item.displayTitle,
                isSelected: isSelected,
                isSolved: isSolved,
                selectionPulseToken: selectionPulseToken,
                palette: palette,
                fontScale: fontScale,
                legibilityWeight: legibilityWeight,
                reduceMotion: reduceMotion
            )
            .equatable()
        }
        .buttonStyle(StudioSidebarRowButtonStyle(reduceMotion: reduceMotion))
        .hoverEffect(.highlight)
        .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityLabel("第 \(item.indexText) 题，\(item.fullTitle)\(isSolved ? "，已完成推导" : "")，推断类型 \(item.compactSignature)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

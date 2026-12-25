import SwiftUI

// MARK: - Shared Monograph Leaf Primitives & Objectives Index

/// Isolated silky collapsible index for chapter learning goals (`研读目标`).
/// On compact iPhone, each goal carries an interactive 44×44pt Jade checklist checkbox backed by `AppStateStore`.
struct MonographObjectivesIndexView: View {
    let chapterId: Int
    let goals: [PreparedLearningGoal]
    let fontScale: ReaderFontScale
    let actionRouter: ReaderBlockActionRouter?

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var isExpanded: Bool = false

    init(
        chapterId: Int = 0,
        goals: [PreparedLearningGoal],
        fontScale: ReaderFontScale,
        actionRouter: ReaderBlockActionRouter? = nil
    ) {
        self.chapterId = chapterId
        self.goals = goals
        self.fontScale = fontScale
        self.actionRouter = actionRouter
    }

    private var isCompactWidth: Bool {
        horizontalSizeClass == .compact
    }

    private func goalChecklistId(_ goal: PreparedLearningGoal) -> String {
        "goal::\(goal.id)"
    }

    var body: some View {
        let goalSectionIds = goals.map(goalChecklistId)
        let completedGoalsCount = chapterId > 0
            ? store.completedSectionCount(for: chapterId, sectionIds: goalSectionIds)
            : 0

        VStack(alignment: .leading, spacing: 0) {
            HairlineDivider()

            EditorialFluidDisclosure(
                isExpanded: $isExpanded,
                showChevron: true,
                chevronTint: palette.accent,
                headerPadding: EdgeInsets(top: 12, leading: 4, bottom: 12, trailing: 4),
                contentSpacing: 0,
                showDividerWhenExpanded: false,
                accessibilityExpandLabel: "展开本章 \(goals.count) 项研读目标",
                accessibilityCollapseLabel: "收起本章研读目标"
            ) { _ in
                HStack(spacing: 8) {
                    Text("研读目标")
                        .font(
                            EditorialFonts.scaled(
                                13,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            )
                        )
                        .foregroundStyle(palette.ink)

                    if isCompactWidth && chapterId > 0 && !goals.isEmpty {
                        Text("已完成 \(completedGoalsCount)/\(goals.count)")
                            .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                            .foregroundStyle(completedGoalsCount > 0 ? palette.jade : palette.mutedInk)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(completedGoalsCount > 0 ? palette.jadeTint : palette.linen)
                            )
                    }
                }
            } content: {
                VStack(alignment: .leading, spacing: isCompactWidth ? 6 : 13) {
                    ForEach(goals) { goal in
                        if isCompactWidth && chapterId > 0 {
                            let checklistId = goalChecklistId(goal)
                            let isChecked = store.isSectionCompleted(chapterId: chapterId, sectionId: checklistId)

                            Button {
                                ReaderInteractiveTapGate.markHandled()
                                StudioHaptics.selection()
                                EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                                    if let actionRouter {
                                        actionRouter.toggleSectionCompleted(chapterId: chapterId, sectionId: checklistId)
                                    } else {
                                        let outcome = store.toggleSectionCompletedAndSyncDaily(
                                            chapterId: chapterId,
                                            sectionId: checklistId,
                                            allSectionIds: []
                                        )
                                        if outcome.isNowCompleted {
                                            store.showHud(
                                                icon: "checkmark.circle.fill",
                                                message: CompanionVoice.sectionCheckedToast(key: "\(chapterId)::\(checklistId)"),
                                                badge: "已同步",
                                                tone: .jade
                                            )
                                        }
                                    }
                                }
                            } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 18, weight: isChecked ? .semibold : .regular))
                                        .foregroundStyle(isChecked ? palette.jade : palette.mutedInk.opacity(0.65))
                                        .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                                        .contentShape(Rectangle())
                                        .accessibilityHidden(true)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(goal.text)
                                            .font(EditorialFonts.scaled(15, scale: fontScale))
                                            .foregroundStyle(isChecked ? palette.mutedInk : palette.secondaryInk)
                                            .strikethrough(isChecked, color: palette.mutedInk.opacity(0.65))
                                            .lineSpacing(6 * fontScale.scaleMultiplier)
                                            .fixedSize(horizontal: false, vertical: true)
                                            .multilineTextAlignment(.leading)
                                    }
                                    .padding(.vertical, 10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .frame(minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                            .accessibilityLabel("研读目标 \(goal.indexLabel)：\(String(goal.text.characters))")
                            .accessibilityValue(isChecked ? "已完成" : "未完成")
                            .accessibilityAddTraits(isChecked ? .isSelected : [])
                        } else {
                            HStack(alignment: .firstTextBaseline, spacing: 14) {
                                Text(goal.indexLabel)
                                    .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                                    .foregroundStyle(palette.accent)
                                    .frame(minWidth: 22, alignment: .leading)
                                    .accessibilityHidden(true)

                                Text(goal.text)
                                    .font(EditorialFonts.scaled(15.5, scale: fontScale))
                                    .foregroundStyle(palette.secondaryInk)
                                    .lineSpacing(7 * fontScale.scaleMultiplier)
                            }
                        }
                    }
                }
                .padding(.horizontal, isCompactWidth ? 0 : 4)
                .padding(.top, 4)
                .padding(.bottom, 18)
            }
            .accessibilityValue(isExpanded ? "已展开" : "已收起")
            .onChange(of: isExpanded) { _, _ in
                ReaderInteractiveTapGate.markHandled()
            }

            HairlineDivider(structural: true)
        }
    }
}

/// Isolated GPU-only landing highlight bar leaf: the ONLY observer of `highlightState.highlightedSectionId`
/// so pulsing a landed section NEVER invalidates `ReaderFlatBlockRow` or `Text(heading.heading)`!
struct MonographSectionHighlightBarLeaf: View {
    let sectionId: String
    let accent: Color
    let highlightState: ReaderSectionHighlightState

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        sectionId: String,
        accent: Color,
        highlightState: ReaderSectionHighlightState
    ) {
        self.sectionId = sectionId
        self.accent = accent
        self.highlightState = highlightState
    }

    var body: some View {
        let isHighlighted = highlightState.highlightedSectionId == sectionId
        Capsule(style: .continuous)
            .fill(accent)
            .frame(width: 68, height: 2.5)
            .scaleEffect(x: isHighlighted ? 1.0 : 0.32, y: isHighlighted ? 1.0 : 0.6, anchor: .leading)
            .opacity(isHighlighted ? 1.0 : 0.0)
            .animation(
                EditorialMotion.resolve(.easeOut(duration: 0.32), reduceMotion: reduceMotion),
                value: isHighlighted
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Isolated compact-only interactive section checklist button (`44×44pt` hit target, Jade check).
/// Keeps `AppStateStore` observation strictly out of `MonographSectionHeadingLeaf` / `MonographDivisionHeaderLeaf`.
struct MonographSectionChecklistButton: View {
    let chapterId: Int
    let sectionId: String
    let accessibilityTitle: String
    let actionRouter: ReaderBlockActionRouter?

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        chapterId: Int,
        sectionId: String,
        accessibilityTitle: String,
        actionRouter: ReaderBlockActionRouter?
    ) {
        self.chapterId = chapterId
        self.sectionId = sectionId
        self.accessibilityTitle = accessibilityTitle
        self.actionRouter = actionRouter
    }

    var body: some View {
        if horizontalSizeClass == .compact && chapterId > 0 && !sectionId.isEmpty {
            let isChecked = store.isSectionCompleted(chapterId: chapterId, sectionId: sectionId)

            Button {
                ReaderInteractiveTapGate.markHandled()
                StudioHaptics.selection()
                EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                    if let actionRouter {
                        actionRouter.toggleSectionCompleted(chapterId: chapterId, sectionId: sectionId)
                    } else {
                        let outcome = store.toggleSectionCompletedAndSyncDaily(
                            chapterId: chapterId,
                            sectionId: sectionId,
                            allSectionIds: []
                        )
                        if outcome.isNowCompleted {
                            store.showHud(
                                icon: "checkmark.circle.fill",
                                message: CompanionVoice.sectionCheckedToast(key: "\(chapterId)::\(sectionId)"),
                                badge: "已同步",
                                tone: .jade
                            )
                        }
                    }
                }
            } label: {
                Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 19, weight: isChecked ? .semibold : .regular))
                    .foregroundStyle(isChecked ? palette.jade : palette.mutedInk.opacity(0.65))
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffectsRemoved(reduceMotion)
                    .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
            .accessibilityLabel(isChecked ? "取消\(accessibilityTitle)已完成标记" : "标记\(accessibilityTitle)已完成")
            .accessibilityValue(isChecked ? "已完成" : "未完成")
            .accessibilityAddTraits(isChecked ? .isSelected : [])
        }
    }
}

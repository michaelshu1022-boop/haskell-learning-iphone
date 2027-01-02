import SwiftUI

// MARK: - Compact Tab Identifier

enum CompactRootTab: String, CaseIterable, Identifiable, Hashable {
    case daily
    case reader
    case reduction
    case typeclass
    case reference

    var id: String { rawValue }

    var title: String {
        switch self {
        case .daily: return "今日"
        case .reader: return "精读"
        case .reduction: return "归约"
        case .typeclass: return "图谱"
        case .reference: return "速查"
        }
    }

    var iconKind: DuolingoTactileIconKind {
        switch self {
        case .daily: return .daily
        case .reader: return .reader
        case .reduction: return .reduction
        case .typeclass: return .graph
        case .reference: return .reference
        }
    }

    /// The large content viewer only accepts a plain image, so it can't show the layered tab icon.
    var largeContentSymbol: String {
        switch self {
        case .daily: return "star.fill"
        case .reader: return "book.fill"
        case .reduction: return "arrow.triangle.2.circlepath"
        case .typeclass: return "point.3.connected.trianglepath.dotted"
        case .reference: return "text.magnifyingglass"
        }
    }
}

// MARK: - Compact Root Tab Content & Chrome Builders

extension CompactRootWorkspaceView {
    private var compactReaderTitle: String {
        if let chapter = repository.chapter(id: store.activeChapterId) {
            return "第 \(chapter.formattedNumber) 章"
        }
        return "精读"
    }

    private var compactReductionTitle: String {
        store.reductionSubmode == .playgrounds ? "交互工坊" : AppMode.reduction.title
    }

    private var canReturnToGraphFromReader: Bool {
        (store.compactReturnOrigin?.sourceMode == .typeclass
            && store.compactReturnOrigin?.destinationMode == .reader)
            || TypeclassCompactNavigationMemory.shared.pendingReturnFromExternalModule
    }

    private func canReturnToGraphFromReference(_ mode: AppMode) -> Bool {
        (store.compactReturnOrigin?.sourceMode == .typeclass
            && store.compactReturnOrigin?.destinationMode == mode)
            || TypeclassCompactNavigationMemory.shared.pendingReturnFromExternalModule
    }

    @ViewBuilder
    var activeCompactTabContent: some View {
        switch compactTab {
        case .daily:
            NavigationStack {
                DailyLessonHomeView(
                    launchRequest: store.dailySessionLaunchRequest,
                    onConsumeLaunchRequest: { requestId in
                        store.consumeDailyLessonLaunchRequest(id: requestId)
                    },
                    onOpenChapterInReader: { chapterId, sectionId in
                        openChapterInReader(chapterId: chapterId, sectionId: sectionId)
                    },
                    onOpenStudioTab: { mode in
                        openStudioMode(mode)
                    }
                )
                .background(palette.canvas.ignoresSafeArea())
                .navigationTitle("")
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(palette.canvas, for: .navigationBar)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        StudioAppearanceButton()
                    }
                }
            }

        case .reader:
            NavigationStack {
                ChapterReaderView()
                    .environment(\.owningWorkspaceMode, .reader)
                    .background(palette.canvas.ignoresSafeArea())
                    .navigationTitle(compactReaderTitle)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            HStack(spacing: 2) {
                                if canReturnToGraphFromReader {
                                    compactReturnToGraphButton
                                }
                                compactDirectoryButton(for: .reader, label: "章节目录")
                            }
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            StudioAppearanceButton()
                        }
                    }
            }

        case .reduction:
            NavigationStack {
                ReductionDetailView()
                    .environment(\.owningWorkspaceMode, .reduction)
                    .background(palette.canvas.ignoresSafeArea())
                    .navigationTitle(compactReductionTitle)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            compactDirectoryButton(for: .reduction, label: "归约场景目录")
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            StudioAppearanceButton()
                        }
                    }
            }

        case .typeclass:
            NavigationStack {
                TypeclassDetailView()
                    .environment(\.owningWorkspaceMode, .typeclass)
                    .background(palette.canvas.ignoresSafeArea())
                    .navigationTitle(AppMode.typeclass.title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            compactDirectoryButton(for: .typeclass, label: "类型类与 Typed Holes 目录")
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            StudioAppearanceButton()
                        }
                    }
            }

        case .reference:
            NavigationStack(path: $compactMorePath) {
                CompactReferenceHubView(
                    modes: Self.referenceModes,
                    lastVisitedMode: lastVisitedReferenceMode,
                    onOpenMode: { mode in
                        openReferenceMode(mode)
                    },
                    onOpenWorkshop: {
                        openInteractiveWorkshop()
                    }
                )
                .navigationTitle("速查与精进")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        StudioAppearanceButton()
                    }
                }
                .navigationDestination(for: AppMode.self) { mode in
                    let showGraphBack = canReturnToGraphFromReference(mode)
                    compactDetailView(for: mode)
                        .environment(\.owningWorkspaceMode, mode)
                        .background(palette.canvas.ignoresSafeArea())
                        .navigationTitle(mode.title)
                        .navigationBarTitleDisplayMode(.inline)
                        .navigationBarBackButtonHidden(showGraphBack)
                        .toolbar {
                            if showGraphBack {
                                ToolbarItem(placement: .topBarLeading) {
                                    compactReturnToGraphButton
                                }
                            }
                            ToolbarItem(placement: .topBarTrailing) {
                                compactDirectoryButton(for: mode, label: "\(mode.title)目录")
                            }
                        }
                }
            }
        }
    }

    private var compactReturnToGraphButton: some View {
        let contextLabel = TypeclassCompactNavigationMemory.shared.returnContextTitle
            ?? store.compactReturnOrigin?.label
            ?? "图谱"
        return Button {
            returnToGraphOrigin()
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "chevron.left")
                    .font(.subheadline.weight(.semibold))
                    .accessibilityHidden(true)
                Text("图谱")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(palette.accent)
            .padding(.horizontal, 4)
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityLabel(contextLabel)
        .accessibilityIdentifier("compactReturnToGraphButton")
    }

    private func compactDirectoryButton(for mode: AppMode, label: String) -> some View {
        Button {
            StudioHaptics.selection()
            compactSidebarMode = mode
        } label: {
            Image(systemName: "sidebar.left")
                .font(.body.weight(.medium))
                .foregroundStyle(palette.ink)
                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .tint(palette.ink)
        .hoverEffect(.highlight)
        .accessibilityLabel("打开\(label)")
    }

    @ViewBuilder
    func compactSidebarView(for mode: AppMode) -> some View {
        switch mode {
        case .reader:
            ChapterSidebarView()
        case .reduction:
            ReductionSidebarView()
        case .typeclass:
            TypeclassSidebarView()
        case .hackage:
            HackageSidebarView()
        case .patterns:
            PatternsSidebarView()
        }
    }

    @ViewBuilder
    private func compactDetailView(for mode: AppMode) -> some View {
        switch mode {
        case .reader:
            ChapterReaderView()
        case .reduction:
            ReductionDetailView()
        case .typeclass:
            TypeclassDetailView()
        case .hackage:
            HackageDetailView()
        case .patterns:
            PatternsDetailView()
        }
    }
}

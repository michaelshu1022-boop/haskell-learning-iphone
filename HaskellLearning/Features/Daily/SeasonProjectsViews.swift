import SwiftUI

// MARK: - Four-season strip + end-of-season mini projects (additive)

struct SeasonMasteryStripView: View {
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let compact: Bool
    let onSelectChapter: ((Int) -> Void)?

    internal init(compact: Bool = false, onSelectChapter: ((Int) -> Void)? = nil) {
        self.compact = compact
        self.onSelectChapter = onSelectChapter
    }

    var body: some View {
        let groups = repository.chapterStageGroups
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            Text("四季学习地图")
                .font(EditorialFonts.scaled(compact ? 11.5 : 12.5, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.ink)

            VStack(alignment: .leading, spacing: 6) {
                ForEach(groups) { group in
                    seasonRow(group)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("seasonMasteryStrip")
    }

    @ViewBuilder
    private func seasonRow(_ group: ChapterStageGroup) -> some View {
        let ids = group.chapters.map(\.id)
        let rangeLabel: String = {
            guard let first = ids.first, let last = ids.last else { return "" }
            return "第 \(first)–\(last) 章"
        }()

        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(group.stageLabel)
                .font(EditorialFonts.scaled(compact ? 12 : 13, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.ink)
                .lineLimit(1)

            Text(rangeLabel)
                .font(EditorialFonts.scaledCode(compact ? 10.5 : 11, weight: .medium, scale: fontScale).monospacedDigit())
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)

            Spacer(minLength: 4)

            if let first = ids.first, let onSelectChapter {
                Button("进入") {
                    onSelectChapter(first)
                }
                .font(EditorialFonts.scaled(11, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.accent)
                .buttonStyle(.plain)
                .accessibilityLabel("进入\(group.stageLabel)")
            }
        }
        .accessibilityIdentifier("seasonRow-\(group.stage)")
    }
}

struct SeasonProjectsPanelView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let compact: Bool
    @State private var selectedProjectId: String?

    internal init(compact: Bool = false) {
        self.compact = compact
    }

    private var projects: [SeasonProject] {
        repository.seasonProjects
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 10) {
            Text("季末小作品")
                .font(EditorialFonts.scaled(compact ? 11.5 : 12.5, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.ink)

            Text("加餐练习，不替换日课、测验或小节练习，也不挡住原有入口。")
                .font(EditorialFonts.scaled(compact ? 10.5 : 11, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .fixedSize(horizontal: false, vertical: true)

            ForEach(projects) { project in
                seasonProjectCard(project)
            }
        }
        .accessibilityIdentifier("seasonProjectsPanel")
        .sheet(item: selectedProjectBinding) { project in
            SeasonProjectDetailSheet(
                project: project,
                isSeasonComplete: isSeasonMilestoneReached(project)
            )
        }
    }

    private var selectedProjectBinding: Binding<SeasonProject?> {
        Binding(
            get: {
                guard let id = selectedProjectId else { return nil }
                return projects.first { $0.id == id }
            },
            set: { selectedProjectId = $0?.id }
        )
    }

    private func isSeasonMilestoneReached(_ project: SeasonProject) -> Bool {
        // Soft milestone only — projects stay openable so they never block paths.
        if store.completedChapterIds.contains(project.unlockAfterChapterId) {
            return true
        }
        if store.activeChapterId >= project.unlockAfterChapterId {
            return true
        }
        guard let chapter = repository.chapter(id: project.unlockAfterChapterId) else {
            return false
        }
        return chapter.sections.contains { section in
            store.completedSectionKeys.contains(
                AppStateStore.sectionChecklistKey(chapterId: chapter.id, sectionId: section.id)
            )
        }
    }

    @ViewBuilder
    private func seasonProjectCard(_ project: SeasonProject) -> some View {
        let milestoneReached = isSeasonMilestoneReached(project)
        Button {
            StudioHaptics.selection()
            selectedProjectId = project.id
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(project.seasonLabel)
                        .font(EditorialFonts.scaled(10.5, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.accent)
                    Spacer(minLength: 4)
                    Text(milestoneReached ? "约 \(project.minutes) 分钟" : "可提前浏览 · 建议第 \(project.unlockAfterChapterId) 章后")
                        .font(EditorialFonts.scaled(10.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                Text(project.title)
                    .font(EditorialFonts.scaled(compact ? 13 : 14, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                Text(project.subtitle)
                    .font(EditorialFonts.scaled(compact ? 11 : 11.5, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(palette.isDark ? Color.white.opacity(0.06) : palette.linen.opacity(0.9))
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(project.title)，季末小作品")
        .accessibilityIdentifier("seasonProjectCard-\(project.id)")
    }
}

struct SeasonProjectDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @State private var showAnswer = false

    let project: SeasonProject
    let isSeasonComplete: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(project.seasonLabel)
                        .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.accent)
                    Text(project.title)
                        .font(EditorialFonts.scaled(22, weight: .bold, scale: fontScale))
                        .foregroundStyle(palette.ink)
                    if !isSeasonComplete {
                        Text("这是加餐预览，不替代日课进度；建议读完第 \(project.unlockAfterChapterId) 章后再认真做一遍。")
                            .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.mutedInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(project.goal)
                        .font(EditorialFonts.scaled(14, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)

                    labeledBlock(title: "起步代码", content: project.starterCode, monospaced: true)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("走读步骤")
                            .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.ink)
                        ForEach(Array(project.walkthrough.enumerated()), id: \.offset) { index, step in
                            Text("\(index + 1). \(step)")
                                .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.secondaryInk)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("自检")
                            .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.ink)
                        Text(project.checkpointPrompt)
                            .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                        Button(showAnswer ? "收起参考答案" : "查看参考答案") {
                            showAnswer.toggle()
                        }
                        .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.accent)
                        .buttonStyle(.plain)
                        if showAnswer {
                            Text(project.checkpointAnswer)
                                .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    labeledBlock(title: "收官要点", content: project.takeaway, monospaced: false)
                }
                .padding(16)
            }
            .background(palette.canvas.ignoresSafeArea())
            .navigationTitle("季末小作品")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .accessibilityIdentifier("seasonProjectDetail-\(project.id)")
    }

    @ViewBuilder
    private func labeledBlock(title: String, content: String, monospaced: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.ink)
            Text(content)
                .font(
                    monospaced
                        ? EditorialFonts.scaledCode(12.5, weight: .medium, scale: fontScale)
                        : EditorialFonts.scaled(13, weight: .medium, scale: fontScale)
                )
                .foregroundStyle(palette.secondaryInk)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .fill(palette.isDark ? Color.white.opacity(0.06) : palette.linen.opacity(0.95))
                )
        }
    }
}

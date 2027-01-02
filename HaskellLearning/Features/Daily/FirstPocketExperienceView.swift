import SwiftUI

/// Phase 1.3 first launch: one sentence, the 1.1 sealed pocket, shared `x → 3`, then “写过代码吗”.
struct FirstPocketExperienceView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let onFinished: (FirstPocketExperienceChoice) -> Void

    @State private var pocket = DailyLazySharingPocketProgress()
    @State private var phase: Phase = .pocket
    @State private var selectedCodingAnswer: CodingAnswer?

    private enum Phase: Equatable {
        case pocket
        case codingQuestion
        case skipKnownChoice
    }

    private enum CodingAnswer: Equatable {
        case yes
        case no
    }

    private var isRegularWidth: Bool { horizontalSizeClass == .regular }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: MicroLessonRhythm.stageSpacing) {
                    Text(FirstPocketExperienceGate.introSentence)
                        .font(MicroLessonTypography.subheading(scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("firstPocketIntroSentence")

                    DailyLazySharingPocketView(
                        progress: $pocket,
                        expression: "let x = 1 + 2 in x * x",
                        onUnpack: {
                            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                                phase = .codingQuestion
                            }
                        },
                        onJudgmentResolved: { _ in }
                    )

                    if phase == .codingQuestion || phase == .skipKnownChoice {
                        codingSection
                    }

                    if phase == .skipKnownChoice {
                        skipKnownSection
                    }
                }
                .padding(.horizontal, MicroLessonRhythm.surfacePadding)
                .padding(.top, 12)
                .padding(.bottom, 28)
            }
            .background(palette.canvas.ignoresSafeArea())
            .navigationTitle("第一次动手")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(FirstPocketExperienceGate.skipAllTitle) {
                        finish(.skipped)
                    }
                    .accessibilityIdentifier("firstPocketSkipAll")
                }
            }
        }
    }

    private var codingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(FirstPocketExperienceGate.codingPrompt)
                .font(MicroLessonTypography.subheading(scale: fontScale))
                .foregroundStyle(palette.ink)

            choiceRow(
                title: FirstPocketExperienceGate.codingYesTitle,
                detail: FirstPocketExperienceGate.codingYesDetail,
                selected: selectedCodingAnswer == .yes,
                identifier: "firstPocketCodedYes"
            ) {
                selectedCodingAnswer = .yes
                EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                    phase = .skipKnownChoice
                }
            }

            choiceRow(
                title: FirstPocketExperienceGate.codingNoTitle,
                detail: FirstPocketExperienceGate.codingNoDetail,
                selected: selectedCodingAnswer == .no,
                identifier: "firstPocketCodedNo"
            ) {
                selectedCodingAnswer = .no
                finish(.beginnerStart)
            }
        }
        .padding(MicroLessonRhythm.surfacePadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .microLessonTintedSurface(palette: palette)
        .accessibilityIdentifier("firstPocketCodingPrompt")
    }

    private var skipKnownSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(isRegularWidth ? "接下来从哪里开始？" : "从哪里开始？")
                .font(MicroLessonTypography.meta(scale: fontScale))
                .foregroundStyle(palette.secondaryInk)

            choiceRow(
                title: FirstPocketExperienceGate.skipKnownTitle,
                detail: FirstPocketExperienceGate.skipKnownDetail,
                selected: false,
                identifier: "firstPocketSkipKnown"
            ) {
                finish(.codedSkipKnown)
            }

            choiceRow(
                title: FirstPocketExperienceGate.keepIntroTitle,
                detail: FirstPocketExperienceGate.keepIntroDetail,
                selected: false,
                identifier: "firstPocketKeepIntro"
            ) {
                finish(.codedFromStart)
            }
        }
        .padding(MicroLessonRhythm.surfacePadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .microLessonTintedSurface(palette: palette)
    }

    private func choiceRow(
        title: String,
        detail: String,
        selected: Bool,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(EditorialFonts.scaled(15, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.ink)
                Text(detail)
                    .font(MicroLessonTypography.compactBody(scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(selected ? palette.accentTint.opacity(0.55) : palette.folio)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(
                        selected ? palette.accent.opacity(0.55) : palette.hairline,
                        lineWidth: selected ? 1.2 : 0.7
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title)。\(detail)")
        .accessibilityIdentifier(identifier)
    }

    private func finish(_ choice: FirstPocketExperienceChoice) {
        StudioHaptics.selection()
        onFinished(choice)
    }
}

/// Presents the first-pocket cover once curriculum is loaded and the store says it is still due.
struct FirstPocketExperiencePresenter: ViewModifier {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository

    @State private var isPresented = false

    func body(content: Content) -> some View {
        content
            .onAppear(perform: refreshPresentation)
            .onChange(of: repository.isCoreLoaded) { _, _ in
                refreshPresentation()
            }
            .onChange(of: store.firstPocketExperienceCompleted) { _, _ in
                refreshPresentation()
            }
            .fullScreenCover(isPresented: $isPresented) {
                FirstPocketExperienceView { choice in
                    FirstPocketExperienceActions.apply(choice, to: store)
                    isPresented = false
                }
                .modifier(LiveStudioAppearanceProvider())
            }
    }

    private func refreshPresentation() {
        guard repository.isCoreLoaded else {
            if isPresented { isPresented = false }
            return
        }
        let shouldShow = store.shouldPresentFirstPocketExperience
        if isPresented != shouldShow {
            isPresented = shouldShow
        }
    }
}

extension View {
    func firstPocketExperiencePresenter() -> some View {
        modifier(FirstPocketExperiencePresenter())
    }
}

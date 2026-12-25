import SwiftUI

// MARK: - Isolated Marginalia Notes & Pencil Scratchpad

struct MonographNotesSectionView: View {
    let chapterId: Int
    let fontScale: ReaderFontScale
    let actionRouter: ReaderBlockActionRouter
    let scratchpadRefreshSignal: ReaderScratchpadRefreshSignal

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette

    @State private var hasSavedScratchpad: Bool = false
    @State private var draftNote: String = ""
    @State private var syncTask: Task<Void, Never>? = nil
    @State private var isEditingNote: Bool = false
    @FocusState private var isEditorFocused: Bool

    init(
        chapterId: Int,
        fontScale: ReaderFontScale,
        actionRouter: ReaderBlockActionRouter,
        scratchpadRefreshSignal: ReaderScratchpadRefreshSignal
    ) {
        self.chapterId = chapterId
        self.fontScale = fontScale
        self.actionRouter = actionRouter
        self.scratchpadRefreshSignal = scratchpadRefreshSignal
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HairlineDivider(structural: true)

                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("注")
                        .font(EditorialFonts.scaled(13, weight: .semibold, design: .serif, scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(palette.linen, in: RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                        .accessibilityHidden(true)

                    Text("批注与草稿纸")
                        .font(EditorialFonts.scaledHeading(fontScale))
                        .foregroundStyle(palette.ink)

                    Spacer(minLength: 8)

                    Button {
                        actionRouter.openScratchpad(chapterId: chapterId)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "scribble.variable")
                                .font(.caption)
                                .accessibilityHidden(true)
                            Text(hasSavedScratchpad ? "继续手写草稿" : "打开草稿纸")
                        }
                        .font(EditorialFonts.scaled(13.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .frame(minHeight: 38)
                        .background(Capsule().fill(palette.accent.opacity(0.11)))
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    palette.isHighContrast ? palette.accent : palette.hairline,
                                    lineWidth: palette.isHighContrast ? 1.25 : 0.5
                                )
                        )
                        .contentShape(Capsule())
                    }
                    .buttonStyle(StudioLiteTactileButtonStyle())
                    .hoverEffect(.highlight)
                    .accessibilityLabel("打开第 \(chapterId) 章 Apple Pencil 草稿纸")
                }
            }

            // Defer UIKit `TextEditor` (`UITextView`) instantiation until the user taps to edit,
            // preventing an 8-20ms synchronous UIKit view allocation hitch during fast downward scroll.
            Group {
                if isEditingNote {
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $draftNote)
                            .font(EditorialFonts.readerBody(scale: fontScale))
                            .foregroundStyle(palette.ink)
                            .scrollContentBackground(.hidden)
                            .focused($isEditorFocused)
                            .frame(minHeight: 144)
                            .padding(14)
                            .accessibilityLabel("第 \(chapterId) 章学习笔记输入框")

                        if draftNote.isEmpty {
                            Text("记下灵光一闪的想法、疑问或口诀…")
                                .font(EditorialFonts.scaledCaption(fontScale))
                                .foregroundStyle(palette.mutedInk)
                                .padding(.horizontal, 19)
                                .padding(.vertical, 22)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                } else {
                    Button {
                        ReaderInteractiveTapGate.markHandled()
                        isEditingNote = true
                        isEditorFocused = true
                    } label: {
                        Group {
                            if draftNote.isEmpty {
                                Text("记下灵光一闪的想法、疑问或口诀…")
                                    .font(EditorialFonts.scaledCaption(fontScale))
                                    .foregroundStyle(palette.mutedInk)
                            } else {
                                Text(draftNote)
                                    .font(EditorialFonts.readerBody(scale: fontScale))
                                    .foregroundStyle(palette.ink)
                            }
                        }
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 144, alignment: .topLeading)
                        .padding(.horizontal, 19)
                        .padding(.vertical, 22)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(StudioLiteTactileButtonStyle(pressedScale: 0.995, pressedOpacity: 0.94))
                    .accessibilityLabel("第 \(chapterId) 章学习笔记输入框")
                    .accessibilityHint("轻点开始编辑学习笔记或使用 Apple Pencil 随手写")
                }
            }
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .fill(palette.folio)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(
                        isEditingNote ? palette.accent.opacity(0.45) : palette.hairline,
                        lineWidth: isEditingNote ? 0.9 : 0.5
                    )
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)

            if !draftNote.isEmpty {
                HStack {
                    Spacer(minLength: 4)
                    Text("\(draftNote.count) 字")
                        .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                }
            }
        }
        .task(id: chapterId) {
            await refreshScratchpadStatus(for: chapterId)
        }
        .onChange(of: store.showScratchpad) { _, isPresented in
            if !isPresented {
                let targetId = chapterId
                Task { @MainActor in
                    await refreshScratchpadStatus(for: targetId)
                }
            }
        }
        .onChange(of: scratchpadRefreshSignal.refreshNonce) { _, _ in
            let targetId = chapterId
            Task { @MainActor in
                await refreshScratchpadStatus(for: targetId)
            }
        }
        .onAppear {
            draftNote = store.chapterNotes[chapterId] ?? ""
        }
        .onChange(of: isEditorFocused) { _, focused in
            if !focused && isEditingNote {
                store.saveChapterNote(draftNote, for: chapterId)
                isEditingNote = false
            }
        }
        .onChange(of: chapterId) { oldChapterId, newChapterId in
            syncTask?.cancel()
            store.saveChapterNote(draftNote, for: oldChapterId)
            draftNote = store.chapterNotes[newChapterId] ?? ""
            isEditingNote = false
            isEditorFocused = false
        }
        .onChange(of: draftNote) { _, newValue in
            guard isEditingNote else { return }
            syncTask?.cancel()
            let targetChapter = chapterId
            syncTask = Task {
                try? await Task.sleep(nanoseconds: 300_000_000)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    store.saveChapterNote(newValue, for: targetChapter)
                }
            }
        }
        .onDisappear {
            syncTask?.cancel()
            if isEditingNote {
                store.saveChapterNote(draftNote, for: chapterId)
                isEditingNote = false
            }
        }
    }

    private func refreshScratchpadStatus(for targetId: Int) async {
        let exists = await Task.detached(priority: .utility) {
            ScratchpadStorage.hasSavedDrawing(for: targetId)
        }.value
        guard !Task.isCancelled, chapterId == targetId else { return }
        if hasSavedScratchpad != exists {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                hasSavedScratchpad = exists
            }
        }
    }
}

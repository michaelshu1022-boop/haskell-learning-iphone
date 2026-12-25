import Foundation
import SwiftUI

// MARK: - ====================================================================
// MARK: - INSTRUMENT 4: STRUDEL STUDIO (Multi-Instrument 4-Bar Pure-Functional Song Composer)
// MARK: - ====================================================================

private struct StrudelDestructiveDialogsModifier: ViewModifier {
    @Binding var showClearWholeSong: Bool
    @Binding var pendingClearSlot: StudioDraftSlot?
    let onConfirmClearWholeSong: () -> Void
    let onConfirmClearSlot: (StudioDraftSlot) -> Void

    private var slotDialogPresented: Binding<Bool> {
        Binding(
            get: { pendingClearSlot != nil },
            set: { presented in
                if !presented {
                    pendingClearSlot = nil
                }
            }
        )
    }

    private var slotDialogTitle: String {
        if let slot = pendingClearSlot {
            return "清空\(slot.title)已保存的草稿？"
        }
        return "清空槽位草稿？"
    }

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                "清空整首 4 小节曲目？",
                isPresented: $showClearWholeSong,
                titleVisibility: .visible
            ) {
                Button("清空整曲", role: .destructive) {
                    onConfirmClearWholeSong()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("将清空当前全部 4 小节的音符与鼓点编排，此操作无法撤销。")
            }
            .confirmationDialog(
                slotDialogTitle,
                isPresented: slotDialogPresented,
                titleVisibility: .visible,
                presenting: pendingClearSlot
            ) { slot in
                Button("清空\(slot.title)", role: .destructive) {
                    onConfirmClearSlot(slot)
                    pendingClearSlot = nil
                }
                Button("取消", role: .cancel) {
                    pendingClearSlot = nil
                }
            } message: { slot in
                Text("将永久删除\(slot.title)中保存的编曲草稿。")
            }
    }
}

public struct StrudelSongStudioView: View {
    @Environment(AppStateStore.self) var store
    @Environment(\.editorialPalette) var palette
    @Environment(\.studioFontScale) var fontScale
    @Environment(\.studioPlaygroundWidth) var playgroundWidth
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @Environment(\.scenePhase) var scenePhase
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var bars: [StudioSongBar] = StudioSongTemplates.preludeDMinor
    @State var activeStarter: StudioSongStarter = .preludeDMinor
    @State var isUserEdited: Bool = false
    @State var editingBarIndex: Int = 2 // Open directly on Bar 3 so users immediately see the rich Lead + Chord + Bass groove!
    @State var selectedInstrument: StudioInstrument = .lead
    @State var selectedScale: StudioMusicalScale = .dMinorPentatonic
    @State var bpm: Int = 104
    @State var loopSingleBar: Bool = false
    @State var mutedInstruments: Set<StudioInstrument> = []
    @State var soloedInstruments: Set<StudioInstrument> = []
    @State var activeTransforms: [StudioSongTransform] = []

    /// Strictly isolated 120fps clock: NEVER read in parent `body`!
    @State var playbackClock = SongPlaybackClock()

    // Draft persistence, 3 persistent slots, WAV offline render & debounced syntax highlighting state
    @State var activeSlot: StudioDraftSlot = .slot1
    @State var isRenderingWAV: Bool = false
    @State var exportedWAVItem: StudioExportedWAVItem? = nil
    @State var wavExportTask: Task<Void, Never>? = nil
    @State var didRestoreDraft: Bool = false
    @State var lastPersistedDraftJSON: String? = nil
    @State var draftSaveTask: Task<Void, Never>? = nil
    @State var highlightedStrudelCode: AttributedString = AttributedString("")
    @State var highlightDebounceTask: Task<Void, Never>? = nil
    @State var showClearWholeSongConfirmation: Bool = false
    @State var pendingClearSlot: StudioDraftSlot? = nil

    public init() {}

    var isWideLandscape: Bool {
        playgroundWidth >= 900 && horizontalSizeClass != .compact
    }

    var isCompactNarrow: Bool {
        horizontalSizeClass == .compact || (playgroundWidth > 0 && playgroundWidth < 520)
    }

    var currentBar: StudioSongBar {
        bars[min(max(editingBarIndex, 0), 3)]
    }

    var transposeSemitones: Int {
        activeTransforms.contains(.transposePlus2) ? 2 : 0
    }

    var hasArp: Bool {
        activeTransforms.contains(.arp)
    }

    var hasEvery2Rev: Bool {
        activeTransforms.contains(.every2Rev)
    }

    func isAudibleInMixer(_ instrument: StudioInstrument) -> Bool {
        if !soloedInstruments.isEmpty {
            return soloedInstruments.contains(instrument)
        }
        return !mutedInstruments.contains(instrument)
    }

    public var body: some View {
        let activeBar = currentBar
        let activePattern = activeBar[selectedInstrument]
        let arpEval = StudioPureEvaluator.evaluateArp(
            pattern: activePattern,
            instrument: selectedInstrument,
            arpEnabled: hasArp
        )
        let ghostSteps = StudioPureEvaluator.computeHarmonicGhostSteps(
            in: activeBar,
            excluding: selectedInstrument,
            isAudible: isAudibleInMixer
        )

        VStack(alignment: .leading, spacing: 16) {
            // 1. Song Masthead, Starter Switchers & Transport Strip
            songHeaderAndTransportPlate

            // 2. 4-Bar Arrangement Strip + Scale Picker & Bar Actions
            arrangementAndScaleSection

            // 3. 5-Instrument Track Mixer Bar (主奏 | 电钢 | 贝斯 | 弦乐 | 鼓组)
            trackMixerSection(activeBar: activeBar)

            // 4. 120fps Single-Canvas Interactive Piano Roll / Drum Sequencer
            sequencerStageSection(
                activePattern: activePattern,
                arpPrimarySteps: arpEval.primary,
                arpEchoSteps: arpEval.arpEchoes,
                ghostSteps: ghostSteps
            )

            HairlineDivider()

            // 5. Pure-Function Song Combinators + Live Haskell / Strudel `stack [ ... ]` Code Well
            combinatorsAndCodeWellSection
        }
        .onAppear {
            restoreDraftIfNeeded()
            syncClockSnapshot()
            if highlightedStrudelCode.characters.isEmpty {
                refreshHighlightedCodeImmediately()
            }
        }
        .onChange(of: bars) { _, _ in
            syncClockSnapshot()
            scheduleCodeHighlightUpdate()
            scheduleDraftSave()
        }
        .onChange(of: selectedScale) { _, _ in
            syncClockSnapshot()
            scheduleCodeHighlightUpdate()
            scheduleDraftSave()
        }
        .onChange(of: bpm) { _, _ in
            syncClockSnapshot()
            scheduleCodeHighlightUpdate()
            scheduleDraftSave()
        }
        .onChange(of: loopSingleBar) { _, _ in
            syncClockSnapshot()
            scheduleDraftSave()
        }
        .onChange(of: editingBarIndex) { _, _ in
            syncClockSnapshot()
            scheduleDraftSave()
        }
        .onChange(of: selectedInstrument) { _, _ in
            scheduleDraftSave()
        }
        .onChange(of: mutedInstruments) { _, _ in
            syncClockSnapshot()
            scheduleCodeHighlightUpdate()
            scheduleDraftSave()
        }
        .onChange(of: soloedInstruments) { _, _ in
            syncClockSnapshot()
            scheduleCodeHighlightUpdate()
            scheduleDraftSave()
        }
        .onChange(of: activeTransforms) { _, _ in
            syncClockSnapshot()
            scheduleCodeHighlightUpdate()
            scheduleDraftSave()
        }
        .onChange(of: activeStarter) { _, _ in
            scheduleCodeHighlightUpdate()
            scheduleDraftSave()
        }
        .onDisappear {
            playbackClock.stop()
            wavExportTask?.cancel()
            wavExportTask = nil
            isRenderingWAV = false
            highlightDebounceTask?.cancel()
            highlightDebounceTask = nil
            flushPendingDraftSave()
        }
        .sheet(item: $exportedWAVItem) { item in
            StudioActivityShareSheet(url: item.url)
                .ignoresSafeArea()
        }
        .modifier(
            StrudelDestructiveDialogsModifier(
                showClearWholeSong: $showClearWholeSongConfirmation,
                pendingClearSlot: $pendingClearSlot,
                onConfirmClearWholeSong: clearWholeSong,
                onConfirmClearSlot: clearSlot
            )
        )
        .background(ReductionActiveModeAudioGuard {
            playbackClock.stop()
            flushPendingDraftSave()
        })
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                playbackClock.stop()
                flushPendingDraftSave()
            }
        }
        .onChange(of: store.reductionSubmode) { _, mode in
            if mode != .playgrounds {
                playbackClock.stop()
                flushPendingDraftSave()
            }
        }
        .onChange(of: store.selectedPlayground) { _, kind in
            if kind != .songStudio {
                playbackClock.stop()
                flushPendingDraftSave()
            }
        }
    }

    @ViewBuilder
    private var combinatorsAndCodeWellSection: some View {
        if isWideLandscape {
            HStack(alignment: .top, spacing: 24) {
                combinatorsSection
                    .frame(width: min(max(playgroundWidth * 0.36, 310), 388), alignment: .topLeading)

                strudelCodeWellSection
                    .padding(.leading, 24)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(palette.hairline)
                            .frame(width: 0.5)
                    }
            }
        } else {
            VStack(alignment: .leading, spacing: 18) {
                combinatorsSection
                HairlineDivider()
                strudelCodeWellSection
            }
        }
    }

    // MARK: Section 4 — 120fps Single-Canvas Piano Roll / Drum Sequencer

    private func sequencerStageSection(
        activePattern: StudioTrackPattern,
        arpPrimarySteps: [Set<Int>],
        arpEchoSteps: [Set<Int>],
        ghostSteps: [Set<Int>]
    ) -> some View {
        let isReversedActiveBar = hasEvery2Rev && (editingBarIndex % 2 == 1)

        return VStack(alignment: .leading, spacing: 8) {
            // Crisp sequencer header bar
            HStack(alignment: .center, spacing: 8) {
                Circle()
                    .fill(selectedInstrument.accentColor(in: palette))
                    .frame(width: 8, height: 8)

                Text("Bar \(editingBarIndex + 1) · \(selectedInstrument.fullName)")
                    .font(EditorialFonts.scaled(13.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)

                if isReversedActiveBar {
                    EditorialBadge("every 2 rev 倒序播放", tone: .accent)
                } else if hasArp && selectedInstrument.isMelodic {
                    EditorialBadge("arp 琶音展开中", tone: .verified)
                }

                Spacer(minLength: 6)

                if !activePattern.isEmpty {
                    Button {
                        clearCurrentTrackInBar()
                    } label: {
                        Text("清本轨")
                            .font(EditorialFonts.scaled(11.5, weight: .medium, scale: fontScale))
                    }
                    .buttonStyle(EditorialGhostButtonStyle())
                    .accessibilityLabel("清空当前小节的\(selectedInstrument.shortName)音轨")
                }
            }

            // Unified GPU Piano Roll / Drum Grid Canvas + Isolated 120fps Playhead Overlay
            SongSequencerStage(
                instrument: selectedInstrument,
                scale: selectedScale,
                transposeSemitones: transposeSemitones,
                baseSteps: activePattern.steps,
                arpPrimarySteps: arpPrimarySteps,
                arpEchoSteps: arpEchoSteps,
                ghostSteps: ghostSteps,
                hasArp: hasArp,
                editingBarIndex: editingBarIndex,
                playbackClock: playbackClock,
                onSetCell: { step, rowValue, active in
                    setNote(step: step, rowValue: rowValue, active: active)
                },
                onToggleCell: { step, rowValue in
                    toggleNote(step: step, rowValue: rowValue)
                }
            )
        }
    }
}

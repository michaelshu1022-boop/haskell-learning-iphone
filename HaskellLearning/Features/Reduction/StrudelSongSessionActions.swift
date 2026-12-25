import Foundation
import SwiftUI

// MARK: - Song Editing Actions, WAV Export & Draft Persistence

extension StrudelSongStudioView {
    var generatedStrudelHaskellCode: String {
        StudioPureEvaluator.generateStrudelHaskellCode(
            activeStarter: activeStarter,
            selectedScale: selectedScale,
            bpm: bpm,
            bars: bars,
            mutedInstruments: mutedInstruments,
            soloedInstruments: soloedInstruments,
            activeTransforms: activeTransforms,
            transposeSemitones: transposeSemitones
        )
    }

    func syncClockSnapshot() {
        playbackClock.sync(
            StudioPlaybackSnapshot(
                bars: bars,
                scale: selectedScale,
                bpm: bpm,
                mutedInstruments: mutedInstruments,
                soloedInstruments: soloedInstruments,
                activeTransforms: activeTransforms,
                loopSingleBar: loopSingleBar,
                focusedBarIndex: editingBarIndex
            )
        )
    }

    func toggleNote(step: Int, rowValue: Int) {
        guard bars.indices.contains(editingBarIndex) else { return }
        let inserted = bars[editingBarIndex][selectedInstrument].toggle(step: step, value: rowValue)
        isUserEdited = true
        StudioHaptics.tap()
        if inserted {
            playbackClock.auditionCell(instrument: selectedInstrument, rowValue: rowValue)
        }
    }

    func setNote(step: Int, rowValue: Int, active: Bool) {
        guard bars.indices.contains(editingBarIndex) else { return }
        let changed = bars[editingBarIndex][selectedInstrument].set(step: step, value: rowValue, active: active)
        guard changed else { return }
        isUserEdited = true
        StudioHaptics.selection()
        if active {
            playbackClock.auditionCell(instrument: selectedInstrument, rowValue: rowValue)
        }
    }

    func toggleMute(_ instrument: StudioInstrument) {
        StudioHaptics.selection()
        if mutedInstruments.contains(instrument) {
            mutedInstruments.remove(instrument)
        } else {
            mutedInstruments.insert(instrument)
            soloedInstruments.remove(instrument)
        }
    }

    func toggleSolo(_ instrument: StudioInstrument) {
        StudioHaptics.selection()
        if soloedInstruments.contains(instrument) {
            soloedInstruments.remove(instrument)
        } else {
            soloedInstruments.insert(instrument)
            mutedInstruments.remove(instrument)
        }
    }

    func toggleTransform(_ transform: StudioSongTransform) {
        StudioHaptics.selection()
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            if let idx = activeTransforms.firstIndex(of: transform) {
                activeTransforms.remove(at: idx)
            } else {
                activeTransforms.append(transform)
            }
        }
    }

    func copyCurrentBarToNext() {
        let nextBar = (editingBarIndex + 1) % 4
        StudioHaptics.impact()
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            bars[nextBar] = bars[editingBarIndex]
            editingBarIndex = nextBar
            isUserEdited = true
        }
        store.showHud(
            icon: "arrow.right.doc.on.clipboard",
            message: "已将 Bar \(nextBar == 0 ? 4 : nextBar) 复制到 Bar \(nextBar + 1)",
            tone: .accent
        )
    }

    func clearCurrentBar() {
        StudioHaptics.tap()
        bars[editingBarIndex] = .empty
        isUserEdited = true
        store.showHud(icon: "eraser", message: "已清空 Bar \(editingBarIndex + 1)", tone: .neutral)
    }

    func clearCurrentTrackInBar() {
        StudioHaptics.tap()
        bars[editingBarIndex][selectedInstrument] = .empty
        isUserEdited = true
    }

    func clearWholeSong() {
        StudioHaptics.tap()
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            bars = StudioSongTemplates.blankCanvas
            activeStarter = .blankCanvas
            isUserEdited = false
            mutedInstruments.removeAll()
            soloedInstruments.removeAll()
            activeTransforms.removeAll()
            editingBarIndex = 0
        }
        store.showHud(icon: "sparkles", message: "已清空整曲，自由从零编曲", tone: .neutral)
    }

    func loadStarter(_ starter: StudioSongStarter, fireHaptics: Bool = true) {
        if fireHaptics {
            StudioHaptics.impact()
        }
        if starter == .preludeDMinor {
            // Resetting to the default 《λ 晨光回响》 template immediately clears any saved custom draft
            draftSaveTask?.cancel()
            draftSaveTask = nil
            lastPersistedDraftJSON = nil
            store.saveStrudelStudioDraft(nil)
        }
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            activeStarter = starter
            isUserEdited = false
            mutedInstruments.removeAll()
            soloedInstruments.removeAll()
            bars = StudioSongTemplates.bars(for: starter)
            selectedScale = starter.defaultScale
            bpm = starter.defaultBpm
            activeTransforms = starter.defaultTransforms
            switch starter {
            case .preludeDMinor:
                editingBarIndex = 2
                selectedInstrument = .lead
                loopSingleBar = false
            case .euclideanMinimal:
                editingBarIndex = 0
                selectedInstrument = .drums
            case .ambientPolyphony:
                editingBarIndex = 0
                selectedInstrument = .pad
            case .acidBass:
                editingBarIndex = 0
                selectedInstrument = .bass
            case .chiptuneArp:
                editingBarIndex = 0
                selectedInstrument = .lead
            case .blankCanvas:
                editingBarIndex = 0
                selectedInstrument = .piano
            }
        }
        store.showHud(icon: "music.note.list", message: "已加载 \(starter.songTitle)", tone: .accent)
    }

    func selectOrLoadSlot(_ slot: StudioDraftSlot) {
        StudioHaptics.selection()
        activeSlot = slot
        guard let savedJSON = store.strudelStudioSlotsJSON[slot.rawValue],
              !savedJSON.isEmpty else {
            store.showHud(icon: "tray", message: "\(slot.title) 为空 · 点右侧图标保存", tone: .neutral)
            return
        }
        if applyDraftJSON(savedJSON) {
            store.showHud(icon: "music.note", message: "已载入 \(slot.title)", tone: .accent)
        }
    }

    func saveCurrentToSlot(_ slot: StudioDraftSlot) {
        guard let json = encodeCurrentDraftJSON() else { return }
        StudioHaptics.success()
        activeSlot = slot
        store.saveStrudelStudioSlot(json, forSlot: slot.rawValue)
        store.showHud(icon: "checkmark.circle.fill", message: "已保存至 \(slot.title)", tone: .accent)
    }

    func clearSlot(_ slot: StudioDraftSlot) {
        StudioHaptics.tap()
        store.saveStrudelStudioSlot(nil, forSlot: slot.rawValue)
        store.showHud(icon: "trash", message: "已清空 \(slot.title)", tone: .neutral)
    }

    func exportWAVOffline() {
        guard !isRenderingWAV else { return }
        StudioHaptics.impact()
        isRenderingWAV = true

        let snapshot = StudioPlaybackSnapshot(
            bars: bars,
            scale: selectedScale,
            bpm: bpm,
            mutedInstruments: mutedInstruments,
            soloedInstruments: soloedInstruments,
            activeTransforms: activeTransforms,
            loopSingleBar: false,
            focusedBarIndex: 0
        )
        let slug = activeStarter.rawValue

        wavExportTask?.cancel()
        wavExportTask = Task {
            do {
                let fileURL = try await Task.detached(priority: .userInitiated) {
                    try StrudelOfflineWAVRenderer.render4BarWAV(snapshot: snapshot, titleSlug: slug)
                }.value
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    isRenderingWAV = false
                    exportedWAVItem = StudioExportedWAVItem(url: fileURL)
                }
            } catch {
                await MainActor.run {
                    isRenderingWAV = false
                    store.showHud(icon: "exclamationmark.triangle", message: "WAV 导出失败", tone: .neutral)
                }
            }
        }
    }

    // MARK: Debounced Cache-Safe Syntax Highlighting & Local Draft Persistence

    private var isPristineDefaultTemplate: Bool {
        !isUserEdited
            && activeStarter == .preludeDMinor
            && bars == StudioSongTemplates.preludeDMinor
            && selectedScale == .dMinorPentatonic
            && bpm == 104
            && mutedInstruments.isEmpty
            && soloedInstruments.isEmpty
            && activeTransforms.isEmpty
            && selectedInstrument == .lead
            && !loopSingleBar
    }

    func refreshHighlightedCodeImmediately() {
        highlightDebounceTask?.cancel()
        highlightDebounceTask = nil
        let code = generatedStrudelHaskellCode
        highlightedStrudelCode = HaskellSyntaxHighlighter.highlight(
            code,
            onDarkWell: true,
            bypassCache: true
        )
    }

    func scheduleCodeHighlightUpdate() {
        highlightDebounceTask?.cancel()
        let code = generatedStrudelHaskellCode
        highlightDebounceTask = Task {
            try? await Task.sleep(nanoseconds: 150_000_000)
            guard !Task.isCancelled else { return }
            let rendered = await Task.detached(priority: .userInitiated) {
                HaskellSyntaxHighlighter.highlight(
                    code,
                    onDarkWell: true,
                    bypassCache: true
                )
            }.value
            guard !Task.isCancelled else { return }
            highlightedStrudelCode = rendered
        }
    }

    private func encodeCurrentDraftJSON() -> String? {
        let draft = StrudelSongStudioDraft(
            bpm: bpm,
            bars: bars,
            mutedInstruments: mutedInstruments.map(\.rawValue).sorted(),
            soloedInstruments: soloedInstruments.map(\.rawValue).sorted(),
            selectedInstrument: selectedInstrument.rawValue,
            selectedScale: selectedScale.rawValue,
            activeStarter: activeStarter.rawValue,
            activeTransforms: activeTransforms.map(\.rawValue),
            editingBarIndex: editingBarIndex,
            loopSingleBar: loopSingleBar,
            isUserEdited: isUserEdited
        )
        guard let data = try? JSONEncoder().encode(draft) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func restoreDraftIfNeeded() {
        guard !didRestoreDraft else { return }
        didRestoreDraft = true
        guard let json = store.strudelStudioDraftJSON, !json.isEmpty else { return }
        _ = applyDraftJSON(json)
    }

    @discardableResult
    private func applyDraftJSON(_ json: String) -> Bool {
        guard let data = json.data(using: .utf8),
              let draft = try? JSONDecoder().decode(StrudelSongStudioDraft.self, from: data),
              !draft.bars.isEmpty else {
            return false
        }

        // Defensively normalize bars to 4 sanitized bars so corrupt or partial JSON can never crash
        let normalizedBars: [StudioSongBar] = (0..<4).map { idx in
            guard draft.bars.indices.contains(idx) else { return .empty }
            return StudioPureEvaluator.sanitizedBar(draft.bars[idx])
        }
        let clampedBpm = min(max(draft.bpm, 60), 200)
        let restoredMuted = Set(draft.mutedInstruments.compactMap(StudioInstrument.init(rawValue:)))
        let restoredSoloed = Set(draft.soloedInstruments.compactMap(StudioInstrument.init(rawValue:)))
        let restoredInstrument = StudioInstrument(rawValue: draft.selectedInstrument) ?? .lead
        let restoredScale = StudioMusicalScale(rawValue: draft.selectedScale) ?? .dMinorPentatonic
        let restoredStarter = StudioSongStarter.fromStored(draft.activeStarter)
        let restoredTransforms = draft.activeTransforms.compactMap(StudioSongTransform.init(rawValue:))
        let clampedBarIndex = min(max(draft.editingBarIndex, 0), 3)

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            bars = normalizedBars
            bpm = clampedBpm
            mutedInstruments = restoredMuted
            soloedInstruments = restoredSoloed
            selectedInstrument = restoredInstrument
            selectedScale = restoredScale
            activeStarter = restoredStarter
            activeTransforms = restoredTransforms
            editingBarIndex = clampedBarIndex
            loopSingleBar = draft.loopSingleBar
            isUserEdited = draft.isUserEdited
        }
        lastPersistedDraftJSON = encodeCurrentDraftJSON()
        refreshHighlightedCodeImmediately()
        return true
    }

    func scheduleDraftSave() {
        guard didRestoreDraft else { return }
        if isPristineDefaultTemplate && store.strudelStudioDraftJSON == nil {
            draftSaveTask?.cancel()
            draftSaveTask = nil
            return
        }
        draftSaveTask?.cancel()
        draftSaveTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled else { return }
            draftSaveTask = nil
            persistDraftNow()
        }
    }

    func flushPendingDraftSave() {
        guard draftSaveTask != nil else { return }
        draftSaveTask?.cancel()
        draftSaveTask = nil
        persistDraftNow()
    }

    private func persistDraftNow() {
        if isPristineDefaultTemplate {
            if store.strudelStudioDraftJSON != nil {
                lastPersistedDraftJSON = nil
                store.saveStrudelStudioDraft(nil)
            }
            return
        }
        guard let json = encodeCurrentDraftJSON(), json != lastPersistedDraftJSON else { return }
        lastPersistedDraftJSON = json
        store.saveStrudelStudioDraft(json)
    }
}

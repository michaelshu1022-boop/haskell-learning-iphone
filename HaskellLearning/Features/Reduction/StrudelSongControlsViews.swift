import SwiftUI

// MARK: - Section 1: Song Header, Draft Slots, Template Menu & Hardware Transport

extension StrudelSongStudioView {
    private static let bpmPresets: [Int] = [88, 104, 118, 132]

    var songHeaderAndTransportPlate: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Top row: Active Song Title + Starter Template Switchers
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 12) {
                    songTitleGroup
                    Spacer(minLength: 8)
                    starterSwitcherStrip
                }

                VStack(alignment: .leading, spacing: 10) {
                    songTitleGroup
                    starterSwitcherStrip
                }
            }

            // Bottom row: Primary Play/Stop + Live Position Badge + Loop Mode + BPM + Offline WAV Export
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 10) {
                    SongPlayTransportButton(
                        clock: playbackClock,
                        onStart: {
                            playbackClock.start(fromBar: loopSingleBar ? editingBarIndex : 0)
                        }
                    )
                    SongPlaybackReadoutBadge(
                        clock: playbackClock,
                        loopSingleBar: loopSingleBar
                    )
                    Spacer(minLength: 6)
                    loopModeToggle
                    studioBpmStepper
                    wavExportButton
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        SongPlayTransportButton(
                            clock: playbackClock,
                            onStart: {
                                playbackClock.start(fromBar: loopSingleBar ? editingBarIndex : 0)
                            }
                        )
                        SongPlaybackReadoutBadge(
                            clock: playbackClock,
                            loopSingleBar: loopSingleBar
                        )
                        Spacer(minLength: 0)
                        wavExportButton
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) {
                            loopModeToggle
                            Spacer(minLength: 4)
                            studioBpmStepper
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            loopModeToggle
                            ScrollView(.horizontal, showsIndicators: false) {
                                studioBpmStepper
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.75)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
    }

    private var songTitleGroup: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(activeStarter.songTitle)
                .font(EditorialFonts.scaledCardTitle(fontScale))
                .foregroundStyle(palette.ink)
                .lineLimit(1)

            Text(isUserEdited ? "已编修 · \(selectedScale.displayName)" : activeStarter.songSubtitle)
                .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)
        }
    }

    private var starterSwitcherStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                draftSlotsPillBar
                templatePickerMenu
            }
        }
    }

    /// 3 Persistent Draft Slots (曲目 1 / 曲目 2 / 曲目 3) backed by `store.strudelStudioSlotsJSON`.
    private var draftSlotsPillBar: some View {
        HStack(spacing: 2) {
            ForEach(StudioDraftSlot.allCases) { slot in
                let isSelected = activeSlot == slot
                let hasSaved = store.strudelStudioSlotsJSON[slot.rawValue] != nil
                Button {
                    selectOrLoadSlot(slot)
                } label: {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(hasSaved ? palette.verified : palette.mutedInk.opacity(0.32))
                            .frame(width: 5.5, height: 5.5)
                        Text(slot.title)
                            .font(EditorialFonts.scaled(11.5, weight: isSelected ? .bold : .medium, scale: fontScale))
                            .foregroundStyle(isSelected ? palette.tintedSelectionInk : palette.secondaryInk)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 10)
                    .frame(minHeight: EditorialMetrics.minTapTarget - 4)
                    .background(
                        Capsule(style: .continuous)
                            .fill(isSelected ? palette.tintedSelectionFill : Color.clear)
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(isSelected ? palette.tintedSelectionBorder : Color.clear, lineWidth: 1.0)
                    )
                }
                .buttonStyle(StudioTactileButtonStyle())
                .contextMenu {
                    Button {
                        saveCurrentToSlot(slot)
                    } label: {
                        Label("保存当前编曲至\(slot.title)", systemImage: "square.and.arrow.down")
                    }
                    if hasSaved {
                        Button(role: .destructive) {
                            StudioHaptics.tap()
                            pendingClearSlot = slot
                        } label: {
                            Label("清空\(slot.title)", systemImage: "trash")
                        }
                    }
                }
                .accessibilityLabel("\(slot.title)\(hasSaved ? "，已保存草稿" : "，空槽位")")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }

            Button {
                saveCurrentToSlot(activeSlot)
            } label: {
                Image(systemName: "square.and.arrow.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.accent)
                    .frame(minWidth: EditorialMetrics.minTapTarget - 4, minHeight: EditorialMetrics.minTapTarget - 4)
            }
            .buttonStyle(StudioTactileButtonStyle())
            .accessibilityLabel("保存当前曲目到\(activeSlot.title)")
        }
        .padding(3)
        .background(Capsule(style: .continuous).fill(palette.linen))
        .overlay(Capsule(style: .continuous).strokeBorder(palette.hairline, lineWidth: 0.65))
    }

    /// Compact Musical Template Menu (4 Curated Presets + Default & Blank).
    private var templatePickerMenu: some View {
        Menu {
            Section("精选音乐模板") {
                ForEach(StudioSongStarter.curatedTemplates) { starter in
                    Button {
                        loadStarter(starter)
                    } label: {
                        Label(
                            starter.pickerLabel,
                            systemImage: (activeStarter == starter && !isUserEdited) ? "checkmark" : "music.note"
                        )
                    }
                }
            }
            Divider()
            Button {
                loadStarter(.preludeDMinor)
            } label: {
                Label(StudioSongStarter.preludeDMinor.pickerLabel, systemImage: "sparkles")
            }
            Button {
                loadStarter(.blankCanvas)
            } label: {
                Label(StudioSongStarter.blankCanvas.pickerLabel, systemImage: "square.dashed")
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "music.note.list")
                    .font(.caption.weight(.semibold))
                Text("模板")
                    .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(palette.mutedInk)
            }
            .foregroundStyle(palette.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .background(Capsule(style: .continuous).fill(palette.elevatedSurface))
            .overlay(Capsule(style: .continuous).strokeBorder(palette.hairline, lineWidth: 0.75))
        }
        .accessibilityIdentifier("strudel_template_menu")
        .accessibilityLabel("切换音乐模板")
    }

    private var wavExportButton: some View {
        Button {
            exportWAVOffline()
        } label: {
            HStack(spacing: 5) {
                if isRenderingWAV {
                    ProgressView()
                        .controlSize(.mini)
                } else {
                    Image(systemName: "square.and.arrow.up")
                        .font(.caption.weight(.semibold))
                }
                Text(isRenderingWAV ? "渲染中" : "导出 WAV")
                    .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
            }
        }
        .buttonStyle(EditorialOutlineButtonStyle(compact: true))
        .disabled(isRenderingWAV)
        .accessibilityIdentifier("strudel_export_wav_button")
        .accessibilityLabel("离线渲染并导出 4 小节 WAV 音频")
    }

    private var loopModeToggle: some View {
        StudioLiquidSegmentedControl(
            options: StrudelStudioLoopMode.allCases,
            selection: loopSingleBar ? .singleBar : .fullSong,
            style: .compact,
            accessibilityTitle: "播放循环模式",
            title: \.title,
            accessibilityId: { mode in
                mode == .fullSong ? "strudel_loop_full" : "strudel_loop_single"
            },
            onSelect: { newMode in
                let targetSingleBar = (newMode == .singleBar)
                guard loopSingleBar != targetSingleBar else { return }
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    loopSingleBar = targetSingleBar
                }
            }
        )
    }

    private var studioBpmStepper: some View {
        HStack(spacing: 1) {
            ForEach(Self.bpmPresets, id: \.self) { value in
                let selected = bpm == value
                Button {
                    StudioHaptics.selection()
                    bpm = value
                } label: {
                    Text("\(value)")
                        .font(EditorialFonts.scaledCode(11.5, weight: selected ? .bold : .medium, scale: fontScale).monospacedDigit())
                        .foregroundStyle(selected ? palette.tintedSelectionInk : palette.secondaryInk)
                        .frame(minWidth: EditorialMetrics.minTapTarget - 4, minHeight: EditorialMetrics.minTapTarget - 4)
                        .background(
                            Capsule(style: .continuous)
                                .fill(selected ? palette.tintedSelectionFill : Color.clear)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(selected ? palette.tintedSelectionBorder : Color.clear, lineWidth: 1.0)
                        )
                }
                .buttonStyle(StudioTactileButtonStyle())
                .accessibilityLabel("\(value) BPM")
            }

            Text("BPM")
                .font(EditorialFonts.scaledCode(10, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .padding(.trailing, 8)
        }
        .padding(.vertical, 2)
        .padding(.leading, 2)
        .background(Capsule(style: .continuous).fill(palette.linen))
        .overlay(Capsule(style: .continuous).strokeBorder(palette.hairline, lineWidth: 0.65))
    }
}

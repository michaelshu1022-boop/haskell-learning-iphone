import SwiftUI

// MARK: - Sections 2, 3 & 5: Arrangement Strip, Track Mixer, Combinators & Code Well

extension StrudelSongStudioView {
    // MARK: Section 2 — 4-Bar Arrangement Timeline & Scale / Creative Bar Actions

    var arrangementAndScaleSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 4 Arrangement Bar Cards (2×2 grid on compact iPhone so each card breathes cleanly; 4-across on wide)
            if isCompactNarrow {
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        barArrangementCard(barIndex: 0)
                        barArrangementCard(barIndex: 1)
                    }
                    HStack(spacing: 8) {
                        barArrangementCard(barIndex: 2)
                        barArrangementCard(barIndex: 3)
                    }
                }
            } else {
                HStack(spacing: 8) {
                    ForEach(0..<4, id: \.self) { barIdx in
                        barArrangementCard(barIndex: barIdx)
                    }
                }
            }

            // Scale Picker + Per-Bar Creative Actions
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 10) {
                    scalePickerContent
                    Spacer(minLength: 6)
                    barCreativeActionsContent
                }

                VStack(alignment: .leading, spacing: 8) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        scalePickerContent
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        barCreativeActionsContent
                    }
                }
            }
        }
    }

    private func barArrangementCard(barIndex: Int) -> some View {
        let isEditing = editingBarIndex == barIndex
        let bar = bars[barIndex]
        let sectionTag = StudioSongTemplates.barSectionTags[barIndex]
        let isReversedBar = hasEvery2Rev && (barIndex % 2 == 1)

        return Button {
            guard editingBarIndex != barIndex else { return }
            StudioHaptics.selection()
            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                editingBarIndex = barIndex
            }
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 5) {
                    Text("Bar \(barIndex + 1)")
                        .font(EditorialFonts.scaledCode(12, weight: .bold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(isEditing ? palette.tintedSelectionInk : palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    Text(isReversedBar ? "rev" : sectionTag)
                        .font(EditorialFonts.scaled(10.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(isReversedBar ? palette.tintedSelectionInk : palette.mutedInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    Spacer(minLength: 2)

                    SongBarPlayingBeacon(clock: playbackClock, barIndex: barIndex)
                }

                // Mini 5-instrument activity strip (instant visual song structure map)
                HStack(spacing: 3) {
                    ForEach(StudioInstrument.allCases) { inst in
                        let hasNotes = !bar[inst].isEmpty
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(hasNotes ? inst.accentColor(in: palette) : palette.linen)
                            .frame(height: 4)
                            .opacity(hasNotes ? (isAudibleInMixer(inst) ? 0.92 : 0.25) : 0.7)
                    }
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(isEditing ? palette.tintedSelectionFill : palette.folio)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(
                        isEditing ? palette.tintedSelectionBorder : palette.hairline,
                        lineWidth: isEditing ? 1.0 : 0.7
                    )
            )
            .studioTopHighlight(cornerRadius: StudioRadius.sm, palette: palette)
        }
        .buttonStyle(StudioTactileButtonStyle())
        .accessibilityLabel("小节 Bar \(barIndex + 1) \(sectionTag)，共 \(bar.totalNoteCount) 个音符")
        .accessibilityAddTraits(isEditing ? .isSelected : [])
    }

    private var scalePickerContent: some View {
        HStack(spacing: 6) {
            Image(systemName: "music.quarternote.3")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.mutedInk)
                .padding(.trailing, 2)
                .accessibilityHidden(true)

            ForEach(StudioMusicalScale.allCases) { scale in
                let isSelected = selectedScale == scale
                Button {
                    guard selectedScale != scale else { return }
                    StudioHaptics.selection()
                    selectedScale = scale
                } label: {
                    Text(scale.displayName)
                        .font(EditorialFonts.scaled(11.5, weight: isSelected ? .bold : .medium, scale: fontScale))
                        .foregroundStyle(isSelected ? palette.tintedSelectionInk : palette.ink)
                        .lineLimit(1)
                        .padding(.horizontal, 11)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? palette.tintedSelectionFill : palette.elevatedSurface)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    isSelected ? palette.tintedSelectionBorder : palette.hairline,
                                    lineWidth: isSelected ? 1.0 : 0.7
                                )
                        )
                }
                .buttonStyle(StudioTactileButtonStyle())
                .accessibilityLabel("切换音阶 \(scale.displayName)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private var barCreativeActionsContent: some View {
        HStack(spacing: 6) {
            Button {
                copyCurrentBarToNext()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.right.doc.on.clipboard")
                        .font(.caption2.weight(.semibold))
                    Text("复制到下节")
                        .font(EditorialFonts.scaled(11.5, weight: .medium, scale: fontScale))
                }
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            .accessibilityLabel("复制当前小节到下一节")

            Button {
                clearCurrentBar()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "eraser")
                        .font(.caption2.weight(.semibold))
                    Text("清空本节")
                        .font(EditorialFonts.scaled(11.5, weight: .medium, scale: fontScale))
                }
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            .accessibilityLabel("清空当前小节全部乐器")

            StudioResetButton(
                title: "重置默认模板",
                reduceMotion: reduceMotion,
                accessibilityLabel: "重置默认示范曲模板"
            ) {
                loadStarter(.preludeDMinor, fireHaptics: false)
            }

            Button {
                StudioHaptics.tap()
                showClearWholeSongConfirmation = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "trash")
                        .font(.caption2.weight(.semibold))
                    Text("清空整曲")
                        .font(EditorialFonts.scaled(11.5, weight: .medium, scale: fontScale))
                }
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.vermilion))
            .accessibilityLabel("清空整首 4 小节曲目")
        }
    }

    // MARK: Section 3 — 5-Instrument Track Mixer Bar

    func trackMixerSection(activeBar: StudioSongBar) -> some View {
        let isCompactWidth = playgroundWidth > 0 && playgroundWidth < 720

        return Group {
            if isCompactWidth {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(StudioInstrument.allCases) { inst in
                            mixerChannelCard(instrument: inst, bar: activeBar)
                                .frame(width: 146)
                        }
                    }
                }
            } else {
                HStack(spacing: 8) {
                    ForEach(StudioInstrument.allCases) { inst in
                        mixerChannelCard(instrument: inst, bar: activeBar)
                    }
                }
            }
        }
    }

    private func mixerChannelCard(instrument: StudioInstrument, bar: StudioSongBar) -> some View {
        let isSelected = selectedInstrument == instrument
        let isMuted = mutedInstruments.contains(instrument)
        let isSoloed = soloedInstruments.contains(instrument)
        let isAudible = isAudibleInMixer(instrument)
        let barCount = bar[instrument].noteCount
        let songHasNotes = bars.contains { !$0[instrument].isEmpty }
        let toneColor = instrument.accentColor(in: palette)

        return VStack(alignment: .leading, spacing: 8) {
            // Primary select area
            Button {
                StudioHaptics.selection()
                EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                    selectedInstrument = instrument
                }
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(songHasNotes ? toneColor : palette.hairline)
                        .frame(width: 7, height: 7)
                        .opacity(isAudible ? 1.0 : 0.30)

                    Text(instrument.shortName)
                        .font(EditorialFonts.scaled(13.5, weight: isSelected ? .bold : .semibold, scale: fontScale))
                        .foregroundStyle(isSelected ? toneColor : palette.ink)
                        .lineLimit(1)

                    Spacer(minLength: 2)

                    Text(barCount > 0 ? "\(barCount)" : "·")
                        .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(barCount > 0 ? (isSelected ? toneColor : palette.secondaryInk) : palette.mutedInk)
                        .lineLimit(1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(instrument.fullName)，当前小节 \(barCount) 个音符")
            .accessibilityAddTraits(isSelected ? .isSelected : [])

            mixerMuteSoloControls(instrument: instrument, isMuted: isMuted, isSoloed: isSoloed)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(isSelected ? toneColor.opacity(palette.isDark ? 0.16 : 0.09) : palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(isSelected ? toneColor : palette.hairline, lineWidth: isSelected ? 1.25 : 0.7)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.sm, palette: palette)
        .opacity(isAudible ? 1.0 : 0.56)
    }

    private func mixerMuteSoloControls(
        instrument: StudioInstrument,
        isMuted: Bool,
        isSoloed: Bool
    ) -> some View {
        HStack(spacing: 5) {
            Text(instrument.codeName)
                .font(EditorialFonts.scaledCode(10, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)

            Spacer(minLength: 2)

            Button {
                toggleMute(instrument)
            } label: {
                Text("M")
                    .font(EditorialFonts.scaledCode(10.5, weight: .bold, scale: fontScale))
                    .foregroundStyle(isMuted ? palette.accentForeground : palette.secondaryInk)
                    .frame(width: 28, height: 26)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .fill(isMuted ? palette.vermilion : palette.linen)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle())
            .accessibilityLabel(isMuted ? "取消静音 \(instrument.shortName)" : "静音 \(instrument.shortName)")

            Button {
                toggleSolo(instrument)
            } label: {
                Text("S")
                    .font(EditorialFonts.scaledCode(10.5, weight: .bold, scale: fontScale))
                    .foregroundStyle(isSoloed ? palette.tintedSelectionInk : palette.secondaryInk)
                    .frame(width: 28, height: 26)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .fill(isSoloed ? palette.tintedSelectionFill : palette.linen)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .strokeBorder(isSoloed ? palette.tintedSelectionBorder : Color.clear, lineWidth: 1.0)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle())
            .accessibilityLabel(isSoloed ? "取消独奏 \(instrument.shortName)" : "独奏 \(instrument.shortName)")
        }
    }

    // MARK: Section 5 — Pure-Function Song Combinators & Live Haskell/Strudel Code

    var combinatorsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("纯函数编曲变换器")
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)

                Spacer()

                if !activeTransforms.isEmpty {
                    Button {
                        StudioHaptics.tap()
                        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                            activeTransforms.removeAll()
                        }
                    } label: {
                        Text("清空变换")
                            .font(EditorialFonts.scaled(12, weight: .medium, scale: fontScale))
                    }
                    .buttonStyle(EditorialGhostButtonStyle())
                }
            }

            EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(StudioSongTransform.allCases) { transform in
                    let isActive = activeTransforms.contains(transform)
                    Button {
                        toggleTransform(transform)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isActive ? "checkmark.circle.fill" : "plus.circle")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(isActive ? palette.tintedSelectionInk : palette.accent)

                            Text(transform.haskellCode)
                                .font(EditorialFonts.scaledCode(12, weight: isActive ? .bold : .semibold, scale: fontScale))
                                .foregroundStyle(isActive ? palette.tintedSelectionInk : palette.ink)

                            Text(transform.chineseCaption)
                                .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                                .foregroundStyle(isActive ? palette.tintedSelectionInk.opacity(0.82) : palette.mutedInk)
                        }
                        .padding(.horizontal, 12)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .fill(isActive ? palette.tintedSelectionFill : palette.elevatedSurface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .strokeBorder(
                                    isActive ? palette.tintedSelectionBorder : palette.hairline,
                                    lineWidth: isActive ? 1.0 : 0.75
                                )
                        )
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                    .accessibilityLabel("切换纯函数编曲变换 \(transform.haskellCode) \(transform.chineseCaption)")
                    .accessibilityAddTraits(isActive ? .isSelected : [])
                }
            }
        }
    }

    var strudelCodeWellSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("stack :: [Pattern a] -> Pattern a")
                .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)

            VStack(alignment: .leading, spacing: 6) {
                Text(highlightedStrudelCode)
                    .font(EditorialFonts.scaledCode(12.5, weight: .medium, scale: fontScale))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .fill(palette.codeWell)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 0.75)
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        }
    }
}

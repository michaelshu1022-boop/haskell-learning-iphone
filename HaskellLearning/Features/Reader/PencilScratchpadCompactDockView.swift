import SwiftUI

// MARK: - Compact iPhone 2-Row Bottom Bar (Zero Squished Finish Sliver, >= 44pt Tap Targets)

struct ReaderDoodleCompactDockView: View {
    let doodleStore: ReaderDoodleStore
    @Binding var showClearConfirmation: Bool

    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        doodleStore: ReaderDoodleStore,
        showClearConfirmation: Binding<Bool>
    ) {
        self.doodleStore = doodleStore
        self._showClearConfirmation = showClearConfirmation
    }

    private var customColorBinding: Binding<Color> {
        Binding(
            get: { doodleStore.customColor },
            set: { newColor in
                doodleStore.selectCustomColor(newColor)
            }
        )
    }

    var body: some View {
        let isEraserSelected = doodleStore.selectedTool == .eraser
        let effectiveTool = isEraserSelected ? doodleStore.lastInkingTool : doodleStore.selectedTool
        let isIndigoPresetSelected = !isEraserSelected
            && doodleStore.selectedColor == .custom
            && doodleStore.customColorHex == ReaderDoodleInkColor.defaultCustomHex
        let isCustomNonIndigoSelected = !isEraserSelected
            && doodleStore.selectedColor == .custom
            && doodleStore.customColorHex != ReaderDoodleInkColor.defaultCustomHex

        VStack(spacing: 0) {
            Rectangle()
                .fill(palette.hairline)
                .frame(height: 0.5)
                .accessibilityHidden(true)

            VStack(spacing: 6) {
                // Row 1: Tools ([钢笔] [荧光笔] [橡皮]) + Divider + Ink Swatches ([墨黑] [朱红] [靛蓝] + 自选)
                HStack(spacing: 0) {
                    HStack(spacing: 2) {
                        ForEach(ReaderDoodleTool.allCases) { tool in
                            let isSelected = doodleStore.selectedTool == tool
                            Button {
                                StudioHaptics.selection()
                                doodleStore.selectedTool = tool
                                if !doodleStore.allowsFingerDrawing {
                                    doodleStore.allowsFingerDrawing = true
                                }
                            } label: {
                                Image(systemName: tool.systemImage)
                                    .font(.system(size: 16, weight: isSelected ? .semibold : .regular))
                                    .foregroundStyle(
                                        isSelected
                                            ? (tool == .eraser ? palette.vermilion : palette.accent)
                                            : palette.secondaryInk
                                    )
                                    .frame(width: 36, height: 36)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(
                                                isSelected
                                                    ? (tool == .eraser ? palette.vermilionTint : palette.accentTint)
                                                    : palette.linen.opacity(0.55)
                                            )
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .strokeBorder(
                                                isSelected
                                                    ? (tool == .eraser ? palette.vermilion.opacity(0.45) : palette.accent.opacity(0.45))
                                                    : Color.clear,
                                                lineWidth: 1.0
                                            )
                                    )
                                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                            .accessibilityLabel(tool.label)
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    }

                    Spacer(minLength: 4)

                    Rectangle()
                        .fill(palette.hairline)
                        .frame(width: 0.5, height: 22)
                        .accessibilityHidden(true)

                    Spacer(minLength: 4)

                    HStack(spacing: 2) {
                        // Curated presets: 墨黑 & 朱红
                        ForEach(ReaderDoodleInkColor.defaultPresets) { color in
                            let isSelected = !isEraserSelected && doodleStore.selectedColor == color
                            let dotColor = color.adaptiveSwatchColor(for: effectiveTool)
                            Button {
                                StudioHaptics.selection()
                                doodleStore.selectColor(color)
                            } label: {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(isSelected ? palette.linen : Color.clear)
                                        .frame(width: 36, height: 36)

                                    if isSelected {
                                        Circle()
                                            .strokeBorder(palette.ink.opacity(0.82), lineWidth: 1.75)
                                            .frame(width: 28, height: 28)
                                    }

                                    Circle()
                                        .fill(dotColor)
                                        .frame(width: isSelected ? 19 : 21, height: isSelected ? 19 : 21)
                                        .overlay(
                                            Circle()
                                                .strokeBorder(palette.hairline, lineWidth: 0.75)
                                        )
                                }
                                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                            .opacity(isEraserSelected ? 0.45 : 1.0)
                            .accessibilityLabel(color == .black ? "墨黑" : "朱红")
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }

                        // Curated 3rd preset: 靛蓝 (#2B4ACB / Dark #6282FF)
                        Button {
                            StudioHaptics.selection()
                            doodleStore.selectCustomColor(Color(hex: ReaderDoodleInkColor.defaultCustomHex))
                        } label: {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(isIndigoPresetSelected ? palette.linen : Color.clear)
                                    .frame(width: 36, height: 36)

                                if isIndigoPresetSelected {
                                    Circle()
                                        .strokeBorder(palette.ink.opacity(0.82), lineWidth: 1.75)
                                        .frame(width: 28, height: 28)
                                }

                                Circle()
                                    .fill(
                                        ReaderDoodleInkColor.custom.adaptiveSwatchColor(
                                            for: effectiveTool,
                                            customHex: ReaderDoodleInkColor.defaultCustomHex
                                        )
                                    )
                                    .frame(width: isIndigoPresetSelected ? 19 : 21, height: isIndigoPresetSelected ? 19 : 21)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(palette.hairline, lineWidth: 0.75)
                                    )
                            }
                            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                        .opacity(isEraserSelected ? 0.45 : 1.0)
                        .accessibilityLabel("靛蓝")
                        .accessibilityAddTraits(isIndigoPresetSelected ? .isSelected : [])

                        // Optional Custom RGB Picker
                        ZStack {
                            if isCustomNonIndigoSelected {
                                Circle()
                                    .strokeBorder(palette.ink.opacity(0.82), lineWidth: 1.75)
                                    .frame(width: 30, height: 30)
                                    .allowsHitTesting(false)
                            }

                            ColorPicker("", selection: customColorBinding, supportsOpacity: false)
                                .labelsHidden()
                                .scaleEffect(0.92)
                                .accessibilityLabel("自选颜色")
                                .accessibilityValue(isCustomNonIndigoSelected ? "已选中" : "未选中")
                                .accessibilityHint("打开系统取色器自定义涂鸦颜色")
                                .accessibilityAddTraits(isCustomNonIndigoSelected ? .isSelected : [])
                        }
                        .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                        .opacity(isEraserSelected ? 0.45 : 1.0)
                    }
                }

                // Row 2: Labeled Mode Segmented Toggle ([手绘 | 翻页]) + [撤销] [重做] + Spacer + Isolated [清空]
                HStack(spacing: 4) {
                    compactModeSegmentedToggle
                        .layoutPriority(1)

                    HStack(spacing: 2) {
                        Button {
                            StudioHaptics.tap()
                            doodleStore.undo()
                        } label: {
                            Image(systemName: "arrow.uturn.backward")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(doodleStore.canUndo ? palette.ink : palette.mutedInk.opacity(0.38))
                                .frame(width: 36, height: 36)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(doodleStore.canUndo ? palette.linen : palette.linen.opacity(0.4))
                                )
                                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                        .disabled(!doodleStore.canUndo)
                        .accessibilityLabel("撤销上一笔")

                        Button {
                            StudioHaptics.tap()
                            doodleStore.redo()
                        } label: {
                            Image(systemName: "arrow.uturn.forward")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(doodleStore.canRedo ? palette.ink : palette.mutedInk.opacity(0.38))
                                .frame(width: 36, height: 36)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(doodleStore.canRedo ? palette.linen : palette.linen.opacity(0.4))
                                )
                                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                        .disabled(!doodleStore.canRedo)
                        .accessibilityLabel("重做上一笔")
                    }

                    Spacer(minLength: 4)

                    // Isolated far-right Clear button (never 1pt next to Redo; confirmation dialog required)
                    Button {
                        StudioHaptics.tap()
                        showClearConfirmation = true
                    } label: {
                        HStack(spacing: 3.5) {
                            Image(systemName: "trash")
                                .font(.system(size: 13.5, weight: .medium))
                            Text("清空")
                                .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(doodleStore.hasStrokes ? palette.vermilion : palette.mutedInk.opacity(0.38))
                        .padding(.horizontal, 9)
                        .frame(height: 36)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(doodleStore.hasStrokes ? palette.vermilionTint : palette.linen.opacity(0.35))
                        )
                        .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                    .disabled(!doodleStore.hasStrokes)
                    .accessibilityLabel("清空本章涂鸦")
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 8)
        }
        .frame(maxWidth: .infinity)
        .background(palette.elevatedSurface.ignoresSafeArea(edges: .bottom))
    }

    private var compactModeSegmentedToggle: some View {
        let isDrawing = doodleStore.allowsFingerDrawing
        let drawBlue = DuolingoTactileIconKind.reader.faceColor

        return HStack(spacing: 2) {
            Button {
                guard !doodleStore.allowsFingerDrawing else { return }
                StudioHaptics.selection()
                EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                    doodleStore.allowsFingerDrawing = true
                }
            } label: {
                HStack(spacing: 3.5) {
                    Image(systemName: "hand.draw")
                        .font(.system(size: 12.5, weight: .semibold))
                        .accessibilityHidden(true)
                    Text("手绘")
                        .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(isDrawing ? Color.white : palette.secondaryInk)
                .padding(.horizontal, 9)
                .frame(minHeight: 36)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(isDrawing ? drawBlue : Color.clear)
                )
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
            .accessibilityLabel("手绘模式")
            .accessibilityAddTraits(isDrawing ? .isSelected : [])

            Button {
                guard doodleStore.allowsFingerDrawing else { return }
                StudioHaptics.selection()
                EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                    doodleStore.allowsFingerDrawing = false
                }
            } label: {
                HStack(spacing: 3.5) {
                    Image(systemName: "hand.point.up.left")
                        .font(.system(size: 12.5, weight: .semibold))
                        .accessibilityHidden(true)
                    Text("翻页")
                        .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(!isDrawing ? palette.ink : palette.secondaryInk)
                .padding(.horizontal, 9)
                .frame(minHeight: 36)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(!isDrawing ? palette.elevatedSurface : Color.clear)
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(!isDrawing ? palette.hairline : Color.clear, lineWidth: 0.75)
                        )
                )
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
            .accessibilityLabel("翻页浏览模式")
            .accessibilityAddTraits(!isDrawing ? .isSelected : [])
        }
        .fixedSize(horizontal: true, vertical: false)
        .padding(.horizontal, 3)
        .frame(minHeight: EditorialMetrics.minTapTarget)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(palette.segmentedTrack)
                .frame(height: 42)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("触控模式切换：手绘或翻页")
    }
}

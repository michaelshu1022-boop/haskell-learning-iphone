import SwiftUI
import UIKit

// MARK: - WeChat Read-Style Minimal Floating Doodle Dock

/// Translucent floating capsule dock displayed at the bottom of the Reader while inline doodle mode is active.
/// Replaces `AppleBooksReadingFolioPill` cleanly with `[钢笔 | 荧光笔 | 橡皮] · [黑/红 + 自选色] · [手绘/翻页] · [撤销 | 重做 | 清空] · [完成]`.
public struct ReaderDoodleFloatingDock: View {
    public let doodleStore: ReaderDoodleStore
    public let chapterNumber: String
    public let onDone: () -> Void

    @Environment(\.editorialPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showClearConfirmation: Bool = false

    public init(
        doodleStore: ReaderDoodleStore,
        chapterNumber: String,
        onDone: @escaping () -> Void
    ) {
        self.doodleStore = doodleStore
        self.chapterNumber = chapterNumber
        self.onDone = onDone
    }

    private var isCompactWidth: Bool {
        horizontalSizeClass == .compact
    }

    public var body: some View {
        Group {
            if isCompactWidth {
                ReaderDoodleCompactDockView(
                    doodleStore: doodleStore,
                    showClearConfirmation: $showClearConfirmation
                )
            } else {
                regularFloatingCapsuleDock
            }
        }
        .confirmationDialog(
            "清空第 \(chapterNumber) 章全部涂鸦？",
            isPresented: $showClearConfirmation,
            titleVisibility: .visible
        ) {
            Button("清空全部涂鸦", role: .destructive) {
                StudioHaptics.tap()
                doodleStore.clearAll()
            }
            Button("取消", role: .cancel) {}
        }
    }

    // MARK: - Regular iPad Floating Capsule Dock (100% Preserved)

    private var regularFloatingCapsuleDock: some View {
        let dockContent = HStack(spacing: 9) {
            // 1. Tools: 钢笔 | 荧光笔 | 橡皮
            HStack(spacing: 3) {
                ForEach(ReaderDoodleTool.allCases) { tool in
                    let isSelected = doodleStore.selectedTool == tool
                    Button {
                        StudioHaptics.selection()
                        doodleStore.selectedTool = tool
                    } label: {
                        Image(systemName: tool.systemImage)
                            .font(.system(size: 14, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(
                                isSelected
                                    ? (tool == .eraser ? palette.vermilion : palette.accent)
                                    : palette.secondaryInk
                            )
                            .frame(width: 38, height: 34)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(
                                        isSelected
                                            ? (tool == .eraser ? palette.vermilionTint : palette.accentTint)
                                            : Color.clear
                                    )
                            )
                            .frame(minHeight: EditorialMetrics.minTapTarget)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                    .hoverEffect(.highlight)
                    .accessibilityLabel(tool.label)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }

            dockDivider

            // 2. 2 Curated Default Swatches (黑色 + 红色) + Native Custom ColorPicker
            HStack(spacing: 7) {
                let effectiveTool = doodleStore.selectedTool == .eraser
                    ? doodleStore.lastInkingTool
                    : doodleStore.selectedTool
                ForEach(ReaderDoodleInkColor.defaultPresets) { color in
                    let isSelected = doodleStore.selectedTool != .eraser && doodleStore.selectedColor == color
                    let dotColor = color.adaptiveSwatchColor(for: effectiveTool)
                    Button {
                        StudioHaptics.selection()
                        doodleStore.selectColor(color)
                    } label: {
                        ZStack {
                            if isSelected {
                                Circle()
                                    .strokeBorder(palette.ink.opacity(0.72), lineWidth: 1.5)
                                    .frame(width: 24, height: 24)
                            }
                            Circle()
                                .fill(dotColor)
                                .frame(width: isSelected ? 16 : 18, height: isSelected ? 16 : 18)
                                .overlay(
                                    Circle()
                                        .strokeBorder(palette.hairline, lineWidth: 0.5)
                                )
                        }
                        .frame(width: 30, height: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                    .hoverEffect(.highlight)
                    .opacity(doodleStore.selectedTool == .eraser ? 0.45 : 1.0)
                    .accessibilityLabel(color.label)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }

                customColorSwatch
            }

            dockDivider

            // 3. Hand Input Toggle: 手绘 <-> 翻页 (Apple Pencil ALWAYS draws!)
            Button {
                StudioHaptics.selection()
                EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                    doodleStore.allowsFingerDrawing.toggle()
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: doodleStore.allowsFingerDrawing ? "hand.draw" : "hand.point.up.left")
                        .font(.system(size: 12.5, weight: .semibold))
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffectsRemoved(reduceMotion)
                        .accessibilityHidden(true)
                    Text(doodleStore.allowsFingerDrawing ? "书写" : "翻页")
                        .font(EditorialFonts.scaled(12, weight: .medium, scale: fontScale))
                        .lineLimit(1)
                }
                .foregroundStyle(doodleStore.allowsFingerDrawing ? palette.ink : palette.accent)
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(
                    Capsule(style: .continuous)
                        .fill(doodleStore.allowsFingerDrawing ? palette.linen : palette.accentTint)
                )
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Capsule())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.95, pressedOpacity: 0.88))
            .hoverEffect(.highlight)
            .accessibilityLabel(doodleStore.allowsFingerDrawing ? "当前手指书写，轻点切换为手指翻页" : "当前手指翻页，Apple Pencil 仍可直接书写")

            dockDivider

            // 4. Undo, Redo & Clear
            HStack(spacing: 2) {
                Button {
                    StudioHaptics.tap()
                    doodleStore.undo()
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(doodleStore.canUndo ? palette.ink : palette.mutedInk.opacity(0.38))
                        .frame(width: 34, height: EditorialMetrics.minTapTarget)
                        .contentShape(Circle())
                }
                .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                .disabled(!doodleStore.canUndo)
                .hoverEffect(.highlight)
                .accessibilityLabel("撤销上一笔")

                Button {
                    StudioHaptics.tap()
                    doodleStore.redo()
                } label: {
                    Image(systemName: "arrow.uturn.forward")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(doodleStore.canRedo ? palette.ink : palette.mutedInk.opacity(0.38))
                        .frame(width: 34, height: EditorialMetrics.minTapTarget)
                        .contentShape(Circle())
                }
                .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                .disabled(!doodleStore.canRedo)
                .hoverEffect(.highlight)
                .accessibilityLabel("重做上一笔")

                Button {
                    StudioHaptics.tap()
                    showClearConfirmation = true
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(doodleStore.hasStrokes ? palette.vermilion : palette.mutedInk.opacity(0.38))
                        .frame(width: 34, height: EditorialMetrics.minTapTarget)
                        .contentShape(Circle())
                }
                .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                .disabled(!doodleStore.hasStrokes)
                .hoverEffect(.highlight)
                .accessibilityLabel("清空本章涂鸦")
            }

            // 5. Primary Finish Pill
            Button {
                StudioHaptics.tap()
                doodleStore.flushSaveNow()
                onDone()
            } label: {
                Text("完成")
                    .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.accentForeground)
                    .padding(.horizontal, 14)
                    .frame(height: 32)
                    .background(palette.accent, in: Capsule())
                    .frame(minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Capsule())
            }
            .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
            .hoverEffect(.highlight)
            .accessibilityLabel("完成")
            .accessibilityHint("保存当前涂鸦并返回正常精读模式")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 2)

        return ZStack(alignment: .bottom) {
            LinearGradient(
                colors: [
                    palette.canvas.opacity(0),
                    palette.canvas.opacity(0.92)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(maxWidth: .infinity)
            .frame(height: 62)
            .allowsHitTesting(false)
            .accessibilityHidden(true)

            Group {
                if #available(iOS 26.0, *) {
                    dockContent
                        .background(
                            Color(uiColor: UIColor { traits in
                                let isDark = traits.userInterfaceStyle == .dark
                                return EditorialRasterColors
                                    .resolve(isDark: isDark, isHighContrast: false)
                                    .elevatedSurface
                                    .withAlphaComponent(isDark ? 0.62 : 0.76)
                            }),
                            in: Capsule()
                        )
                        .glassEffect(.regular.interactive(), in: Capsule())
                        .overlay(
                            Capsule()
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                } else {
                    // Sculpted 100% opaque surface on iPadOS 17–25: zero CABackdropLayer blur & zero alpha-blending over scrolling prose
                    dockContent
                        .background(
                            Capsule()
                                .fill(palette.elevatedSurface)
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                        .studioTopHighlight(cornerRadius: StudioRadius.pill, palette: palette)
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 12)
        }
    }

    private var customColorBinding: Binding<Color> {
        Binding(
            get: { doodleStore.customColor },
            set: { newColor in
                doodleStore.selectCustomColor(newColor)
            }
        )
    }

    private var customColorSwatch: some View {
        let isCustomSelected = doodleStore.selectedTool != .eraser && doodleStore.selectedColor == .custom
        return ZStack {
            if isCustomSelected {
                Circle()
                    .strokeBorder(palette.ink.opacity(0.72), lineWidth: 1.5)
                    .frame(width: 28, height: 28)
                    .allowsHitTesting(false)
            }

            ColorPicker("", selection: customColorBinding, supportsOpacity: false)
                .labelsHidden()
                .scaleEffect(isCompactWidth ? 0.84 : 0.90)
                .accessibilityLabel("自选颜色")
                .accessibilityValue(isCustomSelected ? "已选中" : "未选中")
                .accessibilityHint("打开系统取色器自定义涂鸦颜色")
                .accessibilityAddTraits(isCustomSelected ? .isSelected : [])
        }
        .frame(width: isCompactWidth ? 30 : 32, height: 34)
        .opacity(doodleStore.selectedTool == .eraser ? 0.45 : 1.0)
    }

    private var dockDivider: some View {
        Rectangle()
            .fill(palette.hairline)
            .frame(width: 0.5, height: 18)
            .accessibilityHidden(true)
    }
}

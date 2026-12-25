import SwiftUI
import UIKit

// MARK: - Scratchpad Paper Style

enum ScratchpadPaperStyle: String, CaseIterable, Identifiable {
    case blank
    case dotGrid
    case squareGrid

    var id: String { rawValue }

    var label: String {
        switch self {
        case .blank: return "空白"
        case .dotGrid: return "点阵"
        case .squareGrid: return "方格"
        }
    }

    var systemImage: String {
        switch self {
        case .blank: return "rectangle"
        case .dotGrid: return "circle.grid.3x3"
        case .squareGrid: return "grid"
        }
    }
}

// MARK: - Pencil Scratchpad View

public struct PencilScratchpadView: View {
    public let chapterId: Int

    @Environment(AppStateStore.self) private var store: AppStateStore?
    @Environment(\.editorialPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var displayScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var canvasController = PencilCanvasController()
    @State private var paperStyle: ScratchpadPaperStyle = .dotGrid
    @State private var pencilOnlyInput: Bool = false
    @State private var isEraserActive: Bool = false
    @State private var canUndo: Bool = false
    @State private var canRedo: Bool = false
    @State private var strokeCount: Int = 0
    @State private var showClearConfirmation: Bool = false
    @State private var shareImageItem: ShareImagePayload? = nil

    public init(chapterId: Int) {
        self.chapterId = chapterId
    }

    public var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                // Paper / Ink surface + subtle grid texture (Equatable async Canvas)
                ScratchpadPaperBackground(style: paperStyle, palette: palette)
                    .equatable()
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
                        value: paperStyle
                    )
                    .ignoresSafeArea(edges: .bottom)

                // Native PencilKit drawing surface
                PencilKitCanvasRepresentable(
                    chapterId: chapterId,
                    controller: canvasController,
                    isDarkTheme: colorScheme == .dark,
                    defaultInkUIColor: UIColor(palette.ink),
                    pencilOnlyInput: pencilOnlyInput,
                    isEraserActive: $isEraserActive,
                    canUndo: $canUndo,
                    canRedo: $canRedo,
                    strokeCount: $strokeCount
                )
                .ignoresSafeArea(edges: .bottom)
                .accessibilityLabel("第 \(chapterId) 章 Apple Pencil 推导草稿画布")
                .accessibilityHint("支持 Apple Pencil 与手指书写，双击 Apple Pencil 可快速切换画笔与橡皮擦")

                // Whisper-quiet empty canvas watermark (dot-grid + PKToolPicker speak for themselves)
                if strokeCount == 0 {
                    Image(systemName: "applepencil.and.scribble")
                        .font(.title2)
                        .foregroundStyle(palette.mutedInk.opacity(0.45))
                        .padding(.top, 44)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }

                // Unified global HUD toast overlay rendered cleanly inside the modal sheet
                if let toast = store?.activeHudToast {
                    StudioHudToastView(toast: toast)
                        .id(toast.id)
                        .padding(.top, 14)
                        .allowsHitTesting(false)
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(
                EditorialMotion.resolve(EditorialMotion.hudPop, reduceMotion: reduceMotion),
                value: store?.activeHudToast
            )
            .navigationTitle("第 \(String(format: "%02d", chapterId)) 章 · 草稿纸")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button {
                        StudioHaptics.tap()
                        canvasController.undo()
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                    }
                    .disabled(!canUndo)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("撤销笔迹")

                    Button {
                        StudioHaptics.tap()
                        canvasController.redo()
                    } label: {
                        Image(systemName: "arrow.uturn.forward")
                    }
                    .disabled(!canRedo)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("重做笔迹")

                    Button {
                        StudioHaptics.tap()
                        EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                            canvasController.togglePenEraser(defaultInkColor: UIColor(palette.ink))
                        }
                    } label: {
                        Image(systemName: isEraserActive ? "eraser.fill" : "pencil.tip")
                            .foregroundStyle(isEraserActive ? palette.vermilion : palette.accent)
                            .contentTransition(.symbolEffect(.replace))
                            .symbolEffect(.bounce, value: isEraserActive)
                            .symbolEffectsRemoved(reduceMotion)
                    }
                    .hoverEffect(.highlight)
                    .accessibilityLabel(isEraserActive ? "当前为橡皮擦，轻点切换回钢笔" : "当前为钢笔，轻点切换至橡皮擦")

                    Button {
                        StudioHaptics.selection()
                        EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                            pencilOnlyInput.toggle()
                        }
                        store?.showHud(
                            icon: pencilOnlyInput ? "applepencil" : "hand.draw",
                            message: pencilOnlyInput ? "已开启仅 Apple Pencil 书写" : "已允许手指与 Apple Pencil 共同书写",
                            tone: .accent
                        )
                    } label: {
                        Image(systemName: pencilOnlyInput ? "applepencil" : "hand.draw")
                            .foregroundStyle(pencilOnlyInput ? palette.accent : palette.secondaryInk)
                            .contentTransition(.symbolEffect(.replace))
                            .symbolEffect(.bounce, value: pencilOnlyInput)
                            .symbolEffectsRemoved(reduceMotion)
                    }
                    .hoverEffect(.highlight)
                    .accessibilityLabel(pencilOnlyInput ? "当前仅 Apple Pencil 书写，轻点允许手指输入" : "当前支持手指与手写笔，轻点切换为仅 Apple Pencil")
                }

                if horizontalSizeClass == .regular {
                    ToolbarItem(placement: .principal) {
                        StudioSlidingSegmentedControl(
                            options: ScratchpadPaperStyle.allCases,
                            selection: $paperStyle,
                            style: .compact,
                            accessibilityTitle: "背景网格样式",
                            title: \.label
                        )
                        .frame(width: 220)
                    }
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    if horizontalSizeClass != .regular {
                        Menu {
                            Picker("纸面底纹", selection: $paperStyle) {
                                ForEach(ScratchpadPaperStyle.allCases) { style in
                                    Label(style.label, systemImage: style.systemImage).tag(style)
                                }
                            }
                        } label: {
                            Image(systemName: paperStyle.systemImage)
                                .contentTransition(.symbolEffect(.replace))
                                .symbolEffectsRemoved(reduceMotion)
                        }
                        .hoverEffect(.highlight)
                        .accessibilityLabel("切换纸面底纹，当前为\(paperStyle.label)")
                    }

                    Menu {
                        Toggle(isOn: $pencilOnlyInput) {
                            Label("仅 Apple Pencil 书写", systemImage: pencilOnlyInput ? "applepencil" : "hand.draw")
                        }

                        Divider()

                        Button {
                            prepareSharePNG()
                        } label: {
                            Label("导出 / 分享 PNG", systemImage: "square.and.arrow.up")
                        }
                        .disabled(strokeCount == 0)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .hoverEffect(.highlight)
                    .accessibilityLabel("画布选项与导出")

                    Button(role: .destructive) {
                        showClearConfirmation = true
                    } label: {
                        Image(systemName: "trash")
                    }
                    .disabled(strokeCount == 0)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("清空本章草稿纸")

                    Button {
                        StudioHaptics.tap()
                        canvasController.saveNow(for: chapterId)
                        dismiss()
                    } label: {
                        Text("完成")
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accent)
                    }
                    .hoverEffect(.highlight)
                    .accessibilityLabel("保存并关闭草稿纸")
                }
            }
            .animation(
                EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion),
                value: strokeCount == 0
            )
            .confirmationDialog(
                "清空第 \(String(format: "%02d", chapterId)) 章草稿纸？",
                isPresented: $showClearConfirmation,
                titleVisibility: .visible
            ) {
                Button("清空全部笔迹", role: .destructive) {
                    StudioHaptics.tap()
                    canvasController.clear(for: chapterId)
                    store?.showHud(
                        icon: "trash",
                        message: "已清空本章草稿纸",
                        tone: .neutral
                    )
                }
                Button("取消", role: .cancel) {}
            }
            .sheet(item: $shareImageItem) { payload in
                StudioActivityShareSheet(items: [payload.image])
                    .presentationDetents([.medium, .large])
            }
            .onDisappear {
                canvasController.saveNow(for: chapterId)
            }
        }
    }

    // MARK: - PNG Export

    private func renderCurrentDrawingImage() -> UIImage? {
        canvasController.renderCompositePNG(
            paperStyle: paperStyle,
            palette: palette,
            scale: max(displayScale, 2.0)
        )
    }

    private func prepareSharePNG() {
        guard let image = renderCurrentDrawingImage() else {
            store?.showHud(
                icon: "scribble.variable",
                message: "当前画布为空",
                tone: .neutral
            )
            return
        }
        shareImageItem = ShareImagePayload(image: image)
    }
}

// MARK: - Share Payload

private struct ShareImagePayload: Identifiable {
    let id = UUID()
    let image: UIImage
}

// MARK: - Paper / Ink Grid Background (Equatable Async Canvas — Zero Redundant Metal Backing)

private struct ScratchpadPaperBackground: View, Equatable {
    let style: ScratchpadPaperStyle
    let palette: EditorialPalette

    var body: some View {
        ZStack {
            palette.canvas

            if style != .blank {
                Canvas(opaque: false, rendersAsynchronously: true) { context, size in
                    let ruleColor = palette.hairline
                    switch style {
                    case .dotGrid:
                        let step: CGFloat = 28
                        let dotSize: CGFloat = 2.0
                        let half = dotSize / 2
                        var dotsPath = Path()
                        var y: CGFloat = step
                        while y < size.height {
                            var x: CGFloat = step
                            while x < size.width {
                                dotsPath.addEllipse(in: CGRect(x: x - half, y: y - half, width: dotSize, height: dotSize))
                                x += step
                            }
                            y += step
                        }
                        context.fill(dotsPath, with: .color(ruleColor))

                    case .squareGrid:
                        let step: CGFloat = 32
                        var path = Path()
                        var x: CGFloat = step
                        while x < size.width {
                            path.move(to: CGPoint(x: x, y: 0))
                            path.addLine(to: CGPoint(x: x, y: size.height))
                            x += step
                        }
                        var y: CGFloat = step
                        while y < size.height {
                            path.move(to: CGPoint(x: 0, y: y))
                            path.addLine(to: CGPoint(x: size.width, y: y))
                            y += step
                        }
                        context.stroke(path, with: .color(ruleColor), lineWidth: 0.75)

                    case .blank:
                        break
                    }
                }
            }
        }
    }
}

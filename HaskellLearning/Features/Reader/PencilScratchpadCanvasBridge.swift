import PencilKit
import SwiftUI
import UIKit

// MARK: - Pencil Scratchpad Persistence

public enum ScratchpadStorage {
    private static let ioQueue = DispatchQueue(label: "com.haskelllearning.scratchpad.io", qos: .utility)

    public static func fileURL(for chapterId: Int) -> URL? {
        FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("scratchpad_ch\(chapterId).pkdrawing")
    }

    public static func hasSavedDrawing(for chapterId: Int) -> Bool {
        guard let url = fileURL(for: chapterId),
              let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let fileSize = attrs[.size] as? NSNumber else {
            return false
        }
        return fileSize.intValue > 0
    }

    public static func loadDrawing(for chapterId: Int) -> PKDrawing {
        guard let url = fileURL(for: chapterId),
              let data = try? Data(contentsOf: url),
              let drawing = try? PKDrawing(data: data) else {
            return PKDrawing()
        }
        return drawing
    }

    public static func saveDrawing(_ drawing: PKDrawing, for chapterId: Int) {
        guard let url = fileURL(for: chapterId) else { return }
        if drawing.strokes.isEmpty {
            try? FileManager.default.removeItem(at: url)
            return
        }
        let data = drawing.dataRepresentation()
        try? data.write(to: url, options: .atomic)
    }

    nonisolated static func writeDrawingData(_ data: Data?, for chapterId: Int) {
        ioQueue.sync {
            guard let url = FileManager.default
                .urls(for: .documentDirectory, in: .userDomainMask)
                .first?
                .appendingPathComponent("scratchpad_ch\(chapterId).pkdrawing") else {
                return
            }
            guard let data, !data.isEmpty else {
                try? FileManager.default.removeItem(at: url)
                return
            }
            try? data.write(to: url, options: .atomic)
        }
    }

    nonisolated static func loadDrawingAsync(for chapterId: Int) async -> PKDrawing? {
        guard let url = FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("scratchpad_ch\(chapterId).pkdrawing"),
              FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        guard let data = try? Data(contentsOf: url),
              let drawing = try? PKDrawing(data: data),
              !drawing.strokes.isEmpty else {
            return nil
        }
        return drawing
    }

    public static func clearDrawing(for chapterId: Int) {
        guard let url = fileURL(for: chapterId) else { return }
        try? FileManager.default.removeItem(at: url)
    }
}

// MARK: - Pencil Canvas Controller

@MainActor
final class PencilCanvasController {
    weak var canvasView: PKCanvasView?
    var lastInkingTool: PKTool = PKInkingTool(
        .pen,
        color: EditorialRasterColors.resolve(isDark: false, isHighContrast: false).ink,
        width: 3.5
    )
    var hasUnsavedChanges: Bool = false
    var isSuppressingDrawingChange: Bool = false
    var onStateSync: (@MainActor () -> Void)?
    var onCancelPendingSave: (() -> Void)?

    init() {}

    func undo() {
        guard let undoManager = canvasView?.undoManager, undoManager.canUndo else { return }
        undoManager.undo()
        hasUnsavedChanges = true
        onStateSync?()
    }

    func redo() {
        guard let undoManager = canvasView?.undoManager, undoManager.canRedo else { return }
        undoManager.redo()
        hasUnsavedChanges = true
        onStateSync?()
    }

    func clear(for chapterId: Int) {
        guard let canvasView else { return }
        onCancelPendingSave?()
        isSuppressingDrawingChange = true
        canvasView.drawing = PKDrawing()
        isSuppressingDrawingChange = false
        hasUnsavedChanges = false
        Task.detached(priority: .utility) {
            ScratchpadStorage.writeDrawingData(nil, for: chapterId)
        }
        onStateSync?()
    }

    func saveNow(for chapterId: Int) {
        onCancelPendingSave?()
        guard hasUnsavedChanges, let canvasView else { return }
        hasUnsavedChanges = false
        let drawing = canvasView.drawing
        let data = drawing.strokes.isEmpty ? nil : drawing.dataRepresentation()
        Task.detached(priority: .utility) {
            ScratchpadStorage.writeDrawingData(data, for: chapterId)
        }
    }

    func togglePenEraser(defaultInkColor: UIColor) {
        guard let canvasView else { return }
        if canvasView.tool is PKEraserTool {
            canvasView.tool = lastInkingTool
        } else {
            if canvasView.tool is PKInkingTool {
                lastInkingTool = canvasView.tool
            } else {
                lastInkingTool = PKInkingTool(.pen, color: defaultInkColor, width: 3.5)
            }
            canvasView.tool = PKEraserTool(.vector)
        }
        onStateSync?()
    }

    func renderCompositePNG(
        paperStyle: ScratchpadPaperStyle,
        palette: EditorialPalette,
        scale: CGFloat
    ) -> UIImage? {
        guard let canvasView else { return nil }
        let drawing = canvasView.drawing
        guard !drawing.strokes.isEmpty, !drawing.bounds.isEmpty else { return nil }

        let bounds = canvasView.bounds.isEmpty
            ? CGRect(origin: .zero, size: CGSize(width: 1024, height: 768))
            : canvasView.bounds
        let exportRect = bounds.union(drawing.bounds.insetBy(dx: -32, dy: -32))
        guard exportRect.width > 0, exportRect.height > 0 else { return nil }

        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: exportRect.size, format: format)
        let bgColor = UIColor(palette.canvas)
        let ruleColor = UIColor(palette.hairline)

        return renderer.image { ctx in
            let cg = ctx.cgContext
            bgColor.setFill()
            cg.fill(CGRect(origin: .zero, size: exportRect.size))

            cg.setStrokeColor(ruleColor.cgColor)
            cg.setFillColor(ruleColor.cgColor)
            switch paperStyle {
            case .dotGrid:
                let step: CGFloat = 28
                var y: CGFloat = step
                while y < exportRect.height {
                    var x: CGFloat = step
                    while x < exportRect.width {
                        cg.fillEllipse(in: CGRect(x: x - 1, y: y - 1, width: 2, height: 2))
                        x += step
                    }
                    y += step
                }
            case .squareGrid:
                let step: CGFloat = 32
                cg.setLineWidth(0.75)
                var x: CGFloat = step
                while x < exportRect.width {
                    cg.move(to: CGPoint(x: x, y: 0))
                    cg.addLine(to: CGPoint(x: x, y: exportRect.height))
                    x += step
                }
                var y: CGFloat = step
                while y < exportRect.height {
                    cg.move(to: CGPoint(x: 0, y: y))
                    cg.addLine(to: CGPoint(x: exportRect.width, y: y))
                    y += step
                }
                cg.strokePath()
            case .blank:
                break
            }

            let drawingImage = drawing.image(from: exportRect, scale: scale)
            drawingImage.draw(in: CGRect(origin: .zero, size: exportRect.size))
        }
    }
}

// MARK: - PencilKit UIViewRepresentable (Canonical Single PKToolPicker Lifecycle)

struct PencilKitCanvasRepresentable: UIViewRepresentable {
    let chapterId: Int
    let controller: PencilCanvasController
    let isDarkTheme: Bool
    let defaultInkUIColor: UIColor
    let pencilOnlyInput: Bool
    @Binding var isEraserActive: Bool
    @Binding var canUndo: Bool
    @Binding var canRedo: Bool
    @Binding var strokeCount: Int

    init(
        chapterId: Int,
        controller: PencilCanvasController,
        isDarkTheme: Bool,
        defaultInkUIColor: UIColor,
        pencilOnlyInput: Bool,
        isEraserActive: Binding<Bool>,
        canUndo: Binding<Bool>,
        canRedo: Binding<Bool>,
        strokeCount: Binding<Int>
    ) {
        self.chapterId = chapterId
        self.controller = controller
        self.isDarkTheme = isDarkTheme
        self.defaultInkUIColor = defaultInkUIColor
        self.pencilOnlyInput = pencilOnlyInput
        self._isEraserActive = isEraserActive
        self._canUndo = canUndo
        self._canRedo = canRedo
        self._strokeCount = strokeCount
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.drawingPolicy = pencilOnlyInput ? .pencilOnly : .anyInput
        canvas.alwaysBounceVertical = false
        canvas.alwaysBounceHorizontal = false
        canvas.overrideUserInterfaceStyle = isDarkTheme ? .dark : .light

        let defaultTool = PKInkingTool(.pen, color: defaultInkUIColor, width: 3.5)
        canvas.tool = defaultTool
        controller.lastInkingTool = defaultTool

        canvas.delegate = context.coordinator

        let pencilInteraction = UIPencilInteraction()
        pencilInteraction.delegate = context.coordinator
        canvas.addInteraction(pencilInteraction)

        // Single retained PKToolPicker attached as observer BEFORE becoming first responder
        let toolPicker = context.coordinator.toolPicker
        toolPicker.addObserver(canvas)
        toolPicker.addObserver(context.coordinator)
        toolPicker.setVisible(true, forFirstResponder: canvas)

        controller.canvasView = canvas
        controller.onStateSync = { [weak coordinator = context.coordinator, weak canvas] in
            guard let coordinator, let canvas else { return }
            coordinator.syncState(from: canvas)
        }
        controller.onCancelPendingSave = { [weak coordinator = context.coordinator] in
            coordinator?.cancelPendingSave()
        }

        // Load persisted chapter drawing off the main thread so sheet presentation stays 120fps
        let targetChapterId = chapterId
        let coordinator = context.coordinator
        coordinator.loadTask = Task { @MainActor [weak canvas, weak coordinator] in
            let loaded = await Task.detached(priority: .userInitiated) {
                await ScratchpadStorage.loadDrawingAsync(for: targetChapterId)
            }.value
            guard !Task.isCancelled, let canvas, let coordinator else { return }
            if let loaded, canvas.drawing != loaded, canvas.drawing.strokes.isEmpty {
                coordinator.isApplyingLoadedDrawing = true
                canvas.drawing = loaded
                coordinator.isApplyingLoadedDrawing = false
            }
            coordinator.toolPicker.setVisible(true, forFirstResponder: canvas)
            canvas.becomeFirstResponder()
            coordinator.syncState(from: canvas)
        }

        return canvas
    }

    func updateUIView(_ uiView: PKCanvasView, context: Context) {
        context.coordinator.parent = self
        let desiredStyle: UIUserInterfaceStyle = isDarkTheme ? .dark : .light
        if uiView.overrideUserInterfaceStyle != desiredStyle {
            uiView.overrideUserInterfaceStyle = desiredStyle
        }
        let desiredPolicy: PKCanvasViewDrawingPolicy = pencilOnlyInput ? .pencilOnly : .anyInput
        if uiView.drawingPolicy != desiredPolicy {
            uiView.drawingPolicy = desiredPolicy
        }
    }

    static func dismantleUIView(_ uiView: PKCanvasView, coordinator: Coordinator) {
        coordinator.loadTask?.cancel()
        coordinator.cancelPendingSave()
        if coordinator.parent.controller.hasUnsavedChanges {
            coordinator.parent.controller.hasUnsavedChanges = false
            let drawing = uiView.drawing
            let data = drawing.strokes.isEmpty ? nil : drawing.dataRepresentation()
            let chapterId = coordinator.parent.chapterId
            Task.detached(priority: .utility) {
                ScratchpadStorage.writeDrawingData(data, for: chapterId)
            }
        }
        coordinator.toolPicker.setVisible(false, forFirstResponder: uiView)
        coordinator.toolPicker.removeObserver(uiView)
        coordinator.toolPicker.removeObserver(coordinator)
        uiView.resignFirstResponder()
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate, PKToolPickerObserver, UIPencilInteractionDelegate {
        var parent: PencilKitCanvasRepresentable
        let toolPicker = PKToolPicker()
        var loadTask: Task<Void, Never>?
        var pendingSaveTask: Task<Void, Never>?
        var isApplyingLoadedDrawing: Bool = false

        init(parent: PencilKitCanvasRepresentable) {
            self.parent = parent
        }

        func cancelPendingSave() {
            pendingSaveTask?.cancel()
            pendingSaveTask = nil
        }

        @MainActor
        func syncState(from canvasView: PKCanvasView) {
            let undoAvailable = canvasView.undoManager?.canUndo ?? false
            let redoAvailable = canvasView.undoManager?.canRedo ?? false
            let count = canvasView.drawing.strokes.count
            let eraserOn = canvasView.tool is PKEraserTool

            if parent.canUndo != undoAvailable {
                parent.canUndo = undoAvailable
            }
            if parent.canRedo != redoAvailable {
                parent.canRedo = redoAvailable
            }
            if parent.strokeCount != count {
                parent.strokeCount = count
            }
            if parent.isEraserActive != eraserOn {
                parent.isEraserActive = eraserOn
            }
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            guard !isApplyingLoadedDrawing else { return }
            let isSuppressed = MainActor.assumeIsolated { () -> Bool in
                if parent.controller.isSuppressingDrawingChange {
                    return true
                }
                parent.controller.hasUnsavedChanges = true
                return false
            }
            guard !isSuppressed else { return }

            let chapterId = parent.chapterId
            let drawing = canvasView.drawing
            let isEmpty = drawing.strokes.isEmpty

            Task { @MainActor [weak self, weak canvasView] in
                guard let self, let canvasView else { return }
                self.syncState(from: canvasView)
            }

            pendingSaveTask?.cancel()
            pendingSaveTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 450_000_000)
                guard !Task.isCancelled, let self else { return }
                let shouldWrite = await MainActor.run { () -> Bool in
                    guard self.parent.controller.hasUnsavedChanges else { return false }
                    self.parent.controller.hasUnsavedChanges = false
                    return true
                }
                guard shouldWrite else { return }
                await Task.detached(priority: .utility) {
                    let data = isEmpty ? nil : drawing.dataRepresentation()
                    ScratchpadStorage.writeDrawingData(data, for: chapterId)
                }.value
            }
        }

        func toolPickerSelectedToolDidChange(_ toolPicker: PKToolPicker) {
            let selected = toolPicker.selectedTool
            Task { @MainActor [weak self] in
                guard let self, let canvasView = self.parent.controller.canvasView else { return }
                if selected is PKInkingTool {
                    self.parent.controller.lastInkingTool = selected
                }
                self.syncState(from: canvasView)
            }
        }

        func pencilInteractionDidTap(_ interaction: UIPencilInteraction) {
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.parent.controller.togglePenEraser(defaultInkColor: self.parent.defaultInkUIColor)
            }
        }
    }
}

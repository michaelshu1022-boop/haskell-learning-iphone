import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

// MARK: - 120fps Viewport-Sized Live Inline Drawing Capture Overlay (Apple Pencil + Finger)

/// Mounted ONLY while `isDoodleMode == true`. Strictly viewport-sized (zero giant UIScrollView RAM allocation).
/// Supports simultaneous Apple Pencil drawing even when finger input is toggled to `翻页` (scroll) mode!
public struct ReaderLiveDoodleOverlay: UIViewRepresentable {
    public let doodleStore: ReaderDoodleStore
    public let scrollBridge: ReaderInkScrollBridge
    public let isDark: Bool
    public let tool: ReaderDoodleTool
    public let colorId: ReaderDoodleInkColor
    public let customHex: UInt32
    public let allowsFingerDrawing: Bool

    public init(
        doodleStore: ReaderDoodleStore,
        scrollBridge: ReaderInkScrollBridge,
        isDark: Bool = false,
        tool: ReaderDoodleTool,
        colorId: ReaderDoodleInkColor,
        customHex: UInt32 = ReaderDoodleInkColor.defaultCustomHex,
        allowsFingerDrawing: Bool
    ) {
        self.doodleStore = doodleStore
        self.scrollBridge = scrollBridge
        self.isDark = isDark
        self.tool = tool
        self.colorId = colorId
        self.customHex = customHex
        self.allowsFingerDrawing = allowsFingerDrawing
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(doodleStore: doodleStore)
    }

    public func makeUIView(context: Context) -> ReaderLiveDoodleUIView {
        let view = ReaderLiveDoodleUIView(doodleStore: doodleStore, scrollBridge: scrollBridge)
        view.activeTool = tool
        view.activeColor = colorId
        view.activeCustomHex = customHex
        view.allowsFingerDrawing = allowsFingerDrawing

        let pencilInteraction = UIPencilInteraction()
        pencilInteraction.delegate = context.coordinator
        view.addInteraction(pencilInteraction)

        return view
    }

    public func updateUIView(_ uiView: ReaderLiveDoodleUIView, context: Context) {
        context.coordinator.doodleStore = doodleStore
        if uiView.activeTool != tool {
            uiView.activeTool = tool
        }
        if uiView.activeColor != colorId {
            uiView.activeColor = colorId
        }
        if uiView.activeCustomHex != customHex {
            uiView.activeCustomHex = customHex
        }
        if uiView.allowsFingerDrawing != allowsFingerDrawing {
            uiView.allowsFingerDrawing = allowsFingerDrawing
        }
        uiView.syncPencilPassiveGestureAttachment()
    }

    public static func dismantleUIView(_ uiView: ReaderLiveDoodleUIView, coordinator: Coordinator) {
        uiView.teardown()
    }

    public final class Coordinator: NSObject, UIPencilInteractionDelegate {
        var doodleStore: ReaderDoodleStore

        init(doodleStore: ReaderDoodleStore) {
            self.doodleStore = doodleStore
        }

        public func pencilInteractionDidTap(_ interaction: UIPencilInteraction) {
            Task { @MainActor [weak self] in
                guard let self else { return }
                StudioHaptics.selection()
                self.doodleStore.togglePenAndEraser()
            }
        }
    }
}

/// Pencil-only gesture recognizer attached to the container view ONLY while finger input is in `翻页` scroll mode,
/// letting fingers scroll SwiftUI's `ScrollView` natively while Apple Pencil immediately writes on the chapter!
final class PencilOnlyDoodleGestureRecognizer: UIGestureRecognizer {
    weak var targetCanvasView: ReaderLiveDoodleUIView?
    var bottomDockExclusionHeight: CGFloat = 96

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        allowedTouchTypes = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
        cancelsTouchesInView = true
        delaysTouchesBegan = false
        delaysTouchesEnded = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = touches.first(where: { $0.type == .pencil }),
              let canvas = targetCanvasView else {
            state = .failed
            return
        }
        let loc = touch.location(in: canvas)
        if loc.y >= canvas.bounds.height - bottomDockExclusionHeight {
            state = .failed
            return
        }
        state = .began
        canvas.handleExternalTouchBegan(touch, event: event)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = touches.first(where: { $0.type == .pencil }),
              let canvas = targetCanvasView else {
            return
        }
        state = .changed
        canvas.handleExternalTouchMoved(touch, event: event)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = touches.first(where: { $0.type == .pencil }),
              let canvas = targetCanvasView else {
            state = .ended
            return
        }
        canvas.handleExternalTouchEnded(touch, event: event)
        state = .ended
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        targetCanvasView?.handleExternalTouchCancelled()
        state = .cancelled
    }
}

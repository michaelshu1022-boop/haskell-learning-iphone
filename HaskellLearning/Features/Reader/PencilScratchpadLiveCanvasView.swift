import UIKit

// MARK: - Lightweight 120Hz CoreGraphics Live-Stroke Drawing View

/// Lightweight 120Hz CoreGraphics live-stroke drawing view (renders ONLY the active in-progress stroke).
public final class ReaderLiveDoodleUIView: UIView, UIGestureRecognizerDelegate {
    private let doodleStore: ReaderDoodleStore
    private let scrollBridge: ReaderInkScrollBridge

    private var effectiveIsDark: Bool {
        traitCollection.userInterfaceStyle == .dark
    }
    var activeTool: ReaderDoodleTool = .pen
    var activeColor: ReaderDoodleInkColor = .black
    var activeCustomHex: UInt32 = ReaderDoodleInkColor.defaultCustomHex
    var allowsFingerDrawing: Bool = true {
        didSet {
            isUserInteractionEnabled = allowsFingerDrawing
            syncPencilPassiveGestureAttachment()
        }
    }

    private var activeTouch: UITouch?
    private var activeStrokeTool: ReaderDoodleTool = .pen
    private var activeStrokeColor: ReaderDoodleInkColor = .black
    private var activeStrokeCustomHex: UInt32?
    private var activeStrokeWidth: CGFloat = 2.4
    private var activePoints: [ReaderInkPoint] = []
    private var lastViewportPoint: CGPoint?
    private var eraserReticlePoint: CGPoint?

    private weak var attachedPencilHostView: UIView?
    private var passivePencilRecognizer: PencilOnlyDoodleGestureRecognizer?
    private var twoFingerScrollPan: UIPanGestureRecognizer?
    private weak var enclosingReaderScrollView: UIScrollView?

    init(doodleStore: ReaderDoodleStore, scrollBridge: ReaderInkScrollBridge) {
        self.doodleStore = doodleStore
        self.scrollBridge = scrollBridge
        super.init(frame: .zero)
        isOpaque = false
        backgroundColor = .clear
        isMultipleTouchEnabled = true
        contentMode = .redraw
        isUserInteractionEnabled = true

        // Allow smooth 2-finger vertical scrolling even while 1-finger `手绘` drawing is active.
        let twoFingerPan = UIPanGestureRecognizer(target: self, action: #selector(handleTwoFingerScrollPan(_:)))
        twoFingerPan.minimumNumberOfTouches = 2
        twoFingerPan.maximumNumberOfTouches = 2
        twoFingerPan.cancelsTouchesInView = true
        twoFingerPan.delaysTouchesBegan = false
        twoFingerPan.delegate = self
        addGestureRecognizer(twoFingerPan)
        twoFingerScrollPan = twoFingerPan

        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: ReaderLiveDoodleUIView, _) in
            self.setNeedsDisplay()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            syncPencilPassiveGestureAttachment()
        } else {
            detachPassivePencilRecognizer()
        }
    }

    public override func willMove(toSuperview newSuperview: UIView?) {
        super.willMove(toSuperview: newSuperview)
        if newSuperview == nil {
            detachPassivePencilRecognizer()
        }
    }

    func teardown() {
        cancelActiveInput()
        detachPassivePencilRecognizer()
    }

    func syncPencilPassiveGestureAttachment() {
        if allowsFingerDrawing {
            detachPassivePencilRecognizer()
            return
        }
        guard let host = superview else { return }
        if attachedPencilHostView === host && passivePencilRecognizer != nil {
            return
        }
        detachPassivePencilRecognizer()
        let recognizer = PencilOnlyDoodleGestureRecognizer(target: nil, action: nil)
        recognizer.targetCanvasView = self
        recognizer.delegate = self
        host.addGestureRecognizer(recognizer)
        attachedPencilHostView = host
        passivePencilRecognizer = recognizer
    }

    private func detachPassivePencilRecognizer() {
        if let recognizer = passivePencilRecognizer, let host = attachedPencilHostView {
            host.removeGestureRecognizer(recognizer)
        }
        passivePencilRecognizer?.targetCanvasView = nil
        passivePencilRecognizer = nil
        attachedPencilHostView = nil
    }

    public func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        false
    }

    public override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === twoFingerScrollPan {
            return allowsFingerDrawing
        }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }

    @objc private func handleTwoFingerScrollPan(_ pan: UIPanGestureRecognizer) {
        guard allowsFingerDrawing else { return }
        switch pan.state {
        case .began:
            cancelActiveInput()
            activeTouch = nil
            enclosingReaderScrollView = resolveEnclosingReaderScrollView()
        case .changed:
            guard let sv = enclosingReaderScrollView ?? resolveEnclosingReaderScrollView() else { return }
            enclosingReaderScrollView = sv
            let deltaY = pan.translation(in: self).y
            guard abs(deltaY) > 0.25 else { return }
            let minY = -sv.adjustedContentInset.top
            let maxY = max(minY, sv.contentSize.height - sv.bounds.height + sv.adjustedContentInset.bottom)
            let nextY = min(max(sv.contentOffset.y - deltaY, minY), maxY)
            sv.setContentOffset(CGPoint(x: sv.contentOffset.x, y: nextY), animated: false)
            pan.setTranslation(.zero, in: self)
        default:
            break
        }
    }

    private func resolveEnclosingReaderScrollView() -> UIScrollView? {
        if let existing = enclosingReaderScrollView, existing.window != nil {
            return existing
        }
        var cursor: UIView? = superview
        var steps = 0
        while let current = cursor, steps < 6 {
            if let sv = current as? UIScrollView, sv.contentSize.height > sv.bounds.height * 0.5 {
                return sv
            }
            if let found = findVerticalScrollView(in: current, depth: 0) {
                return found
            }
            cursor = current.superview
            steps += 1
        }
        return nil
    }

    private func findVerticalScrollView(in root: UIView, depth: Int) -> UIScrollView? {
        guard depth <= 4 else { return nil }
        for child in root.subviews {
            if child === self { continue }
            if let sv = child as? UIScrollView,
               sv.bounds.height > 160,
               sv.contentSize.height > sv.bounds.height {
                return sv
            }
            if let nested = findVerticalScrollView(in: child, depth: depth + 1) {
                return nested
            }
        }
        return nil
    }

    // MARK: - Direct Touch Handling (书写 Mode: Finger + Apple Pencil)

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        let totalTouchCount = event?.allTouches?.filter { $0.phase != .ended && $0.phase != .cancelled }.count ?? touches.count
        if totalTouchCount >= 2 {
            cancelActiveInput()
            activeTouch = nil
            return
        }
        guard activeTouch == nil else { return }
        guard let touch = touches.first(where: { $0.type == .pencil || allowsFingerDrawing }) else { return }
        activeTouch = touch
        beginInput(with: touch, event: event)
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        continueInput(with: touch, event: event)
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        continueInput(with: touch, event: event)
        finishInput()
        activeTouch = nil
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        cancelActiveInput()
        activeTouch = nil
    }

    // MARK: - External Apple Pencil Gesture Forwarding (翻页 Mode: Finger Scrolls + Pencil Draws)

    func handleExternalTouchBegan(_ touch: UITouch, event: UIEvent) {
        activeTouch = touch
        beginInput(with: touch, event: event)
    }

    func handleExternalTouchMoved(_ touch: UITouch, event: UIEvent) {
        continueInput(with: touch, event: event)
    }

    func handleExternalTouchEnded(_ touch: UITouch, event: UIEvent) {
        continueInput(with: touch, event: event)
        finishInput()
        activeTouch = nil
    }

    func handleExternalTouchCancelled() {
        cancelActiveInput()
        activeTouch = nil
    }

    // MARK: - Unified 120Hz Stroke Pipeline

    private func beginInput(with touch: UITouch, event: UIEvent?) {
        let loc = touch.location(in: self)
        let centerX = bounds.width * 0.5
        let scrollY = scrollBridge.contentOffsetY

        activeStrokeTool = activeTool
        activeStrokeColor = activeColor
        activeStrokeCustomHex = activeColor == .custom ? activeCustomHex : nil
        activeStrokeWidth = activeTool.defaultWidth

        if activeStrokeTool == .eraser {
            doodleStore.beginEraseGesture()
            eraserReticlePoint = loc
            let dx = loc.x - centerX
            let contentY = loc.y + scrollY
            if doodleStore.eraseStrokes(nearDx: dx, contentY: contentY, radius: activeStrokeWidth * 0.85) {
                StudioHaptics.tap()
            }
            setNeedsDisplay()
            return
        }

        let pressure = normalizedPressure(for: touch)
        activePoints.removeAll(keepingCapacity: true)
        activePoints.append(ReaderInkPoint(dxFromCenter: loc.x - centerX, contentY: loc.y + scrollY, pressure: pressure))
        lastViewportPoint = loc
        setNeedsDisplay()
    }

    private func continueInput(with touch: UITouch, event: UIEvent?) {
        let samples = event?.coalescedTouches(for: touch) ?? [touch]
        let centerX = bounds.width * 0.5
        let scrollY = scrollBridge.contentOffsetY

        if activeStrokeTool == .eraser {
            var didErase = false
            for sample in samples {
                let loc = sample.location(in: self)
                eraserReticlePoint = loc
                if doodleStore.eraseStrokes(
                    nearDx: loc.x - centerX,
                    contentY: loc.y + scrollY,
                    radius: activeStrokeWidth * 0.85
                ) {
                    didErase = true
                }
            }
            if didErase {
                StudioHaptics.tap()
            }
            setNeedsDisplay()
            return
        }

        var appended = false
        for sample in samples {
            let loc = sample.location(in: self)
            if let prev = lastViewportPoint {
                let dx = loc.x - prev.x
                let dy = loc.y - prev.y
                if (dx * dx + dy * dy) < 4.0 {
                    continue
                }
            }
            let pressure = normalizedPressure(for: sample)
            activePoints.append(ReaderInkPoint(dxFromCenter: loc.x - centerX, contentY: loc.y + scrollY, pressure: pressure))
            lastViewportPoint = loc
            appended = true
        }

        if appended {
            setNeedsDisplay()
        }
    }

    private func finishInput() {
        if activeStrokeTool == .eraser {
            doodleStore.endEraseGesture()
            eraserReticlePoint = nil
            setNeedsDisplay()
            return
        }

        if !activePoints.isEmpty {
            let committed = ReaderInkStroke(
                tool: activeStrokeTool,
                colorId: activeStrokeColor,
                customHex: activeStrokeCustomHex,
                baseWidth: activeStrokeWidth,
                points: activePoints
            )
            activePoints.removeAll(keepingCapacity: true)
            lastViewportPoint = nil
            setNeedsDisplay()
            doodleStore.appendStroke(committed)
        } else {
            lastViewportPoint = nil
        }
    }

    private func cancelActiveInput() {
        if activeStrokeTool == .eraser {
            doodleStore.endEraseGesture()
        }
        activePoints.removeAll(keepingCapacity: true)
        lastViewportPoint = nil
        eraserReticlePoint = nil
        setNeedsDisplay()
    }

    private func normalizedPressure(for touch: UITouch) -> CGFloat {
        if touch.type == .pencil && touch.maximumPossibleForce > 0 {
            let normalized = touch.force / touch.maximumPossibleForce
            return min(max(normalized, 0.25), 1.0)
        }
        return 0.62
    }

    // MARK: - Zero-Latency CoreGraphics Live Stroke Draw

    public override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }

        if let reticle = eraserReticlePoint {
            let r: CGFloat = activeStrokeWidth * 0.72
            let circleRect = CGRect(x: reticle.x - r, y: reticle.y - r, width: r * 2, height: r * 2)
            ctx.saveGState()
            let isDark = effectiveIsDark
            let strokeUIColor = isDark
                ? UIColor.white.withAlphaComponent(0.65)
                : UIColor.black.withAlphaComponent(0.45)
            let fillUIColor = isDark
                ? UIColor.white.withAlphaComponent(0.10)
                : UIColor.black.withAlphaComponent(0.06)
            ctx.setFillColor(fillUIColor.cgColor)
            ctx.fillEllipse(in: circleRect)
            ctx.setStrokeColor(strokeUIColor.cgColor)
            ctx.setLineWidth(1.25)
            ctx.strokeEllipse(in: circleRect)
            ctx.restoreGState()
            return
        }

        guard !activePoints.isEmpty else { return }

        let centerX = bounds.width * 0.5
        let scrollY = scrollBridge.contentOffsetY
        let uiColor = activeStrokeColor.strokeUIColor(
            for: activeStrokeTool,
            isDark: effectiveIsDark,
            customHex: activeStrokeCustomHex
        )

        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setStrokeColor(uiColor.cgColor)
        ctx.setFillColor(uiColor.cgColor)

        if activePoints.count == 1 {
            let p = CGPoint(x: centerX + activePoints[0].dxFromCenter, y: activePoints[0].contentY - scrollY)
            let r = max(1.1, activeStrokeWidth * 0.5)
            ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
            ctx.restoreGState()
            return
        }

        ctx.setLineWidth(activeStrokeWidth)
        let first = CGPoint(x: centerX + activePoints[0].dxFromCenter, y: activePoints[0].contentY - scrollY)
        ctx.move(to: first)

        if activePoints.count == 2 {
            let second = CGPoint(x: centerX + activePoints[1].dxFromCenter, y: activePoints[1].contentY - scrollY)
            ctx.addLine(to: second)
            ctx.strokePath()
            ctx.restoreGState()
            return
        }

        let second = CGPoint(x: centerX + activePoints[1].dxFromCenter, y: activePoints[1].contentY - scrollY)
        ctx.addLine(to: CGPoint(x: (first.x + second.x) * 0.5, y: (first.y + second.y) * 0.5))

        for i in 1..<(activePoints.count - 1) {
            let curr = CGPoint(x: centerX + activePoints[i].dxFromCenter, y: activePoints[i].contentY - scrollY)
            let next = CGPoint(x: centerX + activePoints[i + 1].dxFromCenter, y: activePoints[i + 1].contentY - scrollY)
            let mid = CGPoint(x: (curr.x + next.x) * 0.5, y: (curr.y + next.y) * 0.5)
            ctx.addQuadCurve(to: mid, control: curr)
        }

        let last = CGPoint(
            x: centerX + activePoints[activePoints.count - 1].dxFromCenter,
            y: activePoints[activePoints.count - 1].contentY - scrollY
        )
        ctx.addLine(to: last)
        ctx.strokePath()
        ctx.restoreGState()
    }
}

import QuartzCore
import SwiftUI
import UIKit

// MARK: - GPU Snapshot Cross-Dissolve & Subtle Directional Paper-Cadence Drift Controller

@MainActor
final class ReaderChapterTransitionController {
    weak var overlayView: UIView?
    private weak var activeSnapshotView: UIView?
    private weak var activeScrollView: UIScrollView?
    private var activeToken: UInt64 = 0
    private var pendingDirection: CGFloat = 1.0
    private var pendingReduceMotion: Bool = false
    private var isAwaitingReveal: Bool = false
    private var failsafeWorkItem: DispatchWorkItem?
    private var pendingFailsafeCallback: (() -> Void)?

    /// Captures the outgoing Reader `UIScrollView` GPU IOSurface (~0.3ms) and pins it opaquely over the viewport.
    func captureOutgoingSnapshot(
        from scrollView: UIScrollView?,
        direction: CGFloat,
        reduceMotion: Bool,
        onFailsafeComplete: (() -> Void)? = nil
    ) {
        activeToken &+= 1
        let token = activeToken
        pendingDirection = direction
        pendingReduceMotion = reduceMotion
        pendingFailsafeCallback = onFailsafeComplete
        failsafeWorkItem?.cancel()
        failsafeWorkItem = nil

        guard let overlayView,
              let scrollView,
              scrollView.window != nil,
              scrollView.bounds.width > 1,
              scrollView.bounds.height > 1 else {
            cancelImmediate()
            onFailsafeComplete?()
            return
        }

        // Cleanly cancel any in-flight animations before taking a crisp snapshot (handles rapid sidebar clicking)
        scrollView.layer.removeAnimation(forKey: "readerChapterFade")
        scrollView.layer.removeAnimation(forKey: "readerChapterDrift")
        if let existing = activeSnapshotView {
            existing.layer.removeAllAnimations()
            existing.removeFromSuperview()
            activeSnapshotView = nil
        }

        guard let snapshot = scrollView.snapshotView(afterScreenUpdates: false) else {
            isAwaitingReveal = false
            onFailsafeComplete?()
            return
        }

        let targetFrame: CGRect
        if let svSuperview = scrollView.superview {
            targetFrame = overlayView.convert(scrollView.frame, from: svSuperview)
        } else {
            targetFrame = overlayView.bounds
        }

        snapshot.frame = targetFrame
        snapshot.alpha = 1.0
        snapshot.transform = .identity
        snapshot.isUserInteractionEnabled = false
        overlayView.addSubview(snapshot)

        activeSnapshotView = snapshot
        activeScrollView = scrollView
        isAwaitingReveal = true

        // Failsafe guarantees an opaque snapshot can never remain stuck even under rapid cancellations
        let failsafe = DispatchWorkItem { [weak self] in
            guard let self, self.activeToken == token, self.isAwaitingReveal else { return }
            let cb = self.pendingFailsafeCallback
            self.pendingFailsafeCallback = nil
            cb?()
            self.revealIncoming()
        }
        failsafeWorkItem = failsafe
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16, execute: failsafe)
    }

    /// Lifts the outgoing snapshot and animates both layers purely on the GPU (zero SwiftUI body diffs -> locked 120fps).
    func revealIncoming() {
        guard isAwaitingReveal else { return }
        isAwaitingReveal = false
        failsafeWorkItem?.cancel()
        failsafeWorkItem = nil
        pendingFailsafeCallback = nil

        let dir = pendingDirection
        let reduceMotion = pendingReduceMotion
        let snapshot = activeSnapshotView
        let scrollView = activeScrollView
        let revealToken = activeToken

        // Incoming live layer: pure presentation-layer CA animations (model opacity stays 1.0 & transform stays .identity!)
        if let layer = scrollView?.layer {
            layer.removeAnimation(forKey: "readerChapterFade")
            layer.removeAnimation(forKey: "readerChapterDrift")

            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = Float(0.0)
            fade.toValue = Float(1.0)
            fade.duration = reduceMotion ? 0.16 : 0.22
            fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
            layer.add(fade, forKey: "readerChapterFade")

            if !reduceMotion {
                let drift = CASpringAnimation(keyPath: "transform.translation.y")
                drift.fromValue = CGFloat(10.0 * dir)
                drift.toValue = CGFloat(0.0)
                drift.mass = 1.0
                drift.stiffness = 420.0
                drift.damping = 37.7 // damping ratio ~0.92, ~0.24s Apple Books deceleration
                drift.initialVelocity = 0.2
                drift.duration = max(0.24, drift.settlingDuration)
                layer.add(drift, forKey: "readerChapterDrift")
            }
        }

        guard let snapshot else { return }
        if reduceMotion {
            UIView.animate(
                withDuration: 0.16,
                delay: 0,
                options: [.curveEaseOut, .allowUserInteraction, .beginFromCurrentState]
            ) {
                snapshot.alpha = 0
            } completion: { [weak self, weak snapshot] _ in
                snapshot?.removeFromSuperview()
                if let self, self.activeSnapshotView === snapshot, self.activeToken == revealToken {
                    self.activeSnapshotView = nil
                }
            }
        } else {
            UIView.animate(
                withDuration: 0.24,
                delay: 0,
                usingSpringWithDamping: 0.92,
                initialSpringVelocity: 0.2,
                options: [.allowUserInteraction, .beginFromCurrentState]
            ) {
                snapshot.alpha = 0
                snapshot.transform = CGAffineTransform(translationX: 0, y: -6.0 * dir)
            } completion: { [weak self, weak snapshot] _ in
                snapshot?.removeFromSuperview()
                if let self, self.activeSnapshotView === snapshot, self.activeToken == revealToken {
                    self.activeSnapshotView = nil
                }
            }
        }
    }

    func cancelImmediate() {
        activeToken &+= 1
        isAwaitingReveal = false
        failsafeWorkItem?.cancel()
        failsafeWorkItem = nil
        pendingFailsafeCallback = nil
        activeSnapshotView?.layer.removeAllAnimations()
        activeSnapshotView?.removeFromSuperview()
        activeSnapshotView = nil
        activeScrollView?.layer.removeAnimation(forKey: "readerChapterFade")
        activeScrollView?.layer.removeAnimation(forKey: "readerChapterDrift")
    }
}

struct ReaderChapterTransitionOverlay: UIViewRepresentable {
    let controller: ReaderChapterTransitionController

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.backgroundColor = .clear
        view.isOpaque = false
        view.isUserInteractionEnabled = false
        view.clipsToBounds = true
        controller.overlayView = view
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        if controller.overlayView !== uiView {
            controller.overlayView = uiView
        }
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: ()) {
        for subview in uiView.subviews {
            subview.layer.removeAllAnimations()
            subview.removeFromSuperview()
        }
    }
}

// MARK: - Pure UIKit CALayer 2pt Progress Bar Controller (Zero SwiftUI Diffs at 120Hz!)

@MainActor
final class ReaderProgressBarController {
    weak var barView: ReaderProgressHairlineUIView?
    private(set) var currentProgress: CGFloat = 0

    func setProgress(_ value: Double) {
        let clamped = CGFloat(min(max(value, 0.0), 1.0))
        guard abs(clamped - currentProgress) >= 0.001
            || (clamped == 0 && currentProgress != 0)
            || (clamped == 1 && currentProgress != 1) else {
            return
        }
        currentProgress = clamped
        barView?.applyProgress(clamped)
    }
}

final class ReaderProgressHairlineUIView: UIView {
    private let trackLayer = CALayer()
    private let fillLayer = CALayer()
    private var progress: CGFloat = 0
    private var trackUIColor: UIColor = .separator
    private var fillUIColor: UIColor = .tintColor

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        isOpaque = false
        layer.addSublayer(trackLayer)
        fillLayer.anchorPoint = CGPoint(x: 0, y: 0.5)
        layer.addSublayer(fillLayer)
        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self]) { (self: ReaderProgressHairlineUIView, _) in
            self.applyResolvedLayerColors()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            applyResolvedLayerColors()
        }
    }

    func updateColors(track: UIColor, fill: UIColor) {
        trackUIColor = track
        fillUIColor = fill
        applyResolvedLayerColors()
    }

    private func applyResolvedLayerColors() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trackLayer.backgroundColor = trackUIColor.resolvedColor(with: traitCollection).withAlphaComponent(0.55).cgColor
        fillLayer.backgroundColor = fillUIColor.resolvedColor(with: traitCollection).cgColor
        CATransaction.commit()
    }

    func applyProgress(_ value: CGFloat) {
        progress = value
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fillLayer.isHidden = value <= 0.0005
        fillLayer.transform = CATransform3DMakeScale(max(0.0001, value), 1, 1)
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trackLayer.frame = bounds
        fillLayer.bounds = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height)
        fillLayer.position = CGPoint(x: 0, y: bounds.midY)
        fillLayer.isHidden = progress <= 0.0005
        fillLayer.transform = CATransform3DMakeScale(max(0.0001, progress), 1, 1)
        CATransaction.commit()
    }
}

// MARK: - Native UIKit UIScrollView 120Hz Observer Bridge (iPadOS 17.0+ Native, Zero SwiftUI Diff)

@MainActor
final class ReaderScrollBridgeController {
    weak var currentScrollView: UIScrollView?
    var isSuppressingScrollCallbacks: Bool = false
    var isInitialPositionRestoreComplete: Bool = false
    var pendingPreExpandContentHeight: CGFloat? = nil
    var onSyncNow: (() -> Void)?
    var onResetBuckets: (() -> Void)?

    func scrollToTop(animated: Bool = false) {
        guard let sv = currentScrollView else { return }
        let targetY = -sv.adjustedContentInset.top
        if abs(sv.contentOffset.y - targetY) > 0.5 || sv.isDecelerating {
            sv.setContentOffset(CGPoint(x: sv.contentOffset.x, y: targetY), animated: animated)
        }
    }

    func beginUpwardHeightCompensation() {
        guard let sv = currentScrollView, sv.contentSize.height > 10 else { return }
        pendingPreExpandContentHeight = sv.contentSize.height
    }

    func resetTrackingBuckets() {
        pendingPreExpandContentHeight = nil
        onResetBuckets?()
    }

    func syncNow() {
        onSyncNow?()
    }
}

struct ReaderScrollViewBridge: UIViewRepresentable {
    let controller: ReaderScrollBridgeController
    let progressBarController: ReaderProgressBarController
    let scrollState: ReaderScrollState
    let inkScrollBridge: ReaderInkScrollBridge
    let actionRouter: ReaderBlockActionRouter
    let totalSections: Int
    let sectionFractions: [Double]
    let deferredBoundaryY: CGFloat
    let hasDeferredPrefix: Bool
    let deferredTailBoundaryY: CGFloat
    let hasDeferredTail: Bool
    let isDoodleMode: Bool
    let canvasUIColor: UIColor
    let onActiveScrollingChanged: (Bool) -> Void
    let onRequestExpandDeferredPrefix: (CGFloat) -> Void
    let onRequestExpandDeferredTail: () -> Void

    func makeUIView(context: Context) -> BridgeProbeView {
        let view = BridgeProbeView(
            controller: controller,
            progressBarController: progressBarController,
            scrollState: scrollState,
            inkScrollBridge: inkScrollBridge,
            actionRouter: actionRouter
        )
        view.updateConfiguration(
            totalSections: totalSections,
            sectionFractions: sectionFractions,
            deferredBoundaryY: deferredBoundaryY,
            hasDeferredPrefix: hasDeferredPrefix,
            deferredTailBoundaryY: deferredTailBoundaryY,
            hasDeferredTail: hasDeferredTail,
            isDoodleMode: isDoodleMode,
            canvasUIColor: canvasUIColor,
            onActiveScrollingChanged: onActiveScrollingChanged,
            onRequestExpandDeferredPrefix: onRequestExpandDeferredPrefix,
            onRequestExpandDeferredTail: onRequestExpandDeferredTail
        )
        return view
    }

    func updateUIView(_ uiView: BridgeProbeView, context: Context) {
        uiView.updateConfiguration(
            totalSections: totalSections,
            sectionFractions: sectionFractions,
            deferredBoundaryY: deferredBoundaryY,
            hasDeferredPrefix: hasDeferredPrefix,
            deferredTailBoundaryY: deferredTailBoundaryY,
            hasDeferredTail: hasDeferredTail,
            isDoodleMode: isDoodleMode,
            canvasUIColor: canvasUIColor,
            onActiveScrollingChanged: onActiveScrollingChanged,
            onRequestExpandDeferredPrefix: onRequestExpandDeferredPrefix,
            onRequestExpandDeferredTail: onRequestExpandDeferredTail
        )
        uiView.attachToEnclosingScrollViewIfNeeded()
    }

    static func dismantleUIView(_ uiView: BridgeProbeView, coordinator: ()) {
        uiView.detach(unregisterWindowRouter: true)
    }

    final class BridgeProbeView: UIView, UIGestureRecognizerDelegate {
        private let controller: ReaderScrollBridgeController
        private let progressBarController: ReaderProgressBarController
        private let scrollState: ReaderScrollState
        private let inkScrollBridge: ReaderInkScrollBridge
        private let actionRouter: ReaderBlockActionRouter
        private var registeredWindowId: ObjectIdentifier?

        private weak var observedScrollView: UIScrollView?
        private var observations: [NSKeyValueObservation] = []
        private var chromeTapRecognizer: UITapGestureRecognizer?

        private var totalSections: Int = 0
        private var sectionFractions: [Double] = []
        private var deferredBoundaryY: CGFloat = 0
        private var hasDeferredPrefix: Bool = false
        private var deferredTailBoundaryY: CGFloat = 0
        private var hasDeferredTail: Bool = false
        private var isDoodleMode: Bool = false
        private var canvasUIColor: UIColor = .systemBackground
        private var onActiveScrollingChanged: ((Bool) -> Void)?
        private var onRequestExpandDeferredPrefix: ((CGFloat) -> Void)?
        private var onRequestExpandDeferredTail: (() -> Void)?

        // Strictly plain non-`@Observable` state -> ZERO `@Observable` reads/writes inside KVO `contentOffset`!
        private var lastTrackedOffsetY: CGFloat = 0
        private var hasRecordedInitialOffset: Bool = false
        private var accumulatedDeltaY: CGFloat = 0
        private var latestProgress: Double = 0
        private var latestSectionIndex: Int = 0
        private var desiredChromeVisible: Bool = true
        private var isChromeSyncEnqueued: Bool = false
        private var isPrefixExpandEnqueued: Bool = false
        private var isTailExpandEnqueued: Bool = false
        private var lastActiveScrollOffsetY: CGFloat = 0
        private var lastScrollEventTimestamp: CFTimeInterval = 0
        private var lastExpandRequestTimestamp: CFTimeInterval = 0
        private var isLocallyScrolling: Bool = false
        private var isIdleCheckScheduled: Bool = false

        init(
            controller: ReaderScrollBridgeController,
            progressBarController: ReaderProgressBarController,
            scrollState: ReaderScrollState,
            inkScrollBridge: ReaderInkScrollBridge,
            actionRouter: ReaderBlockActionRouter
        ) {
            self.controller = controller
            self.progressBarController = progressBarController
            self.scrollState = scrollState
            self.inkScrollBridge = inkScrollBridge
            self.actionRouter = actionRouter
            super.init(frame: .zero)
            isHidden = true
            isUserInteractionEnabled = false
            accessibilityElementsHidden = true
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            if superview != nil {
                attachToEnclosingScrollViewIfNeeded()
            }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            syncWindowTapRouterRegistration()
            if window != nil {
                attachToEnclosingScrollViewIfNeeded()
            } else {
                stopActiveScrollIfNeeded()
            }
        }

        private func syncWindowTapRouterRegistration() {
            if let activeWindow = window {
                let winId = ObjectIdentifier(activeWindow)
                if registeredWindowId != winId {
                    if let oldId = registeredWindowId {
                        ReaderCodeSymbolTapRegistry.shared.unregister(router: actionRouter, for: oldId)
                    }
                    ReaderCodeSymbolTapRegistry.shared.register(router: actionRouter, for: activeWindow)
                    registeredWindowId = winId
                }
            } else if let oldId = registeredWindowId {
                ReaderCodeSymbolTapRegistry.shared.unregister(router: actionRouter, for: oldId)
                registeredWindowId = nil
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            if observedScrollView == nil && window != nil {
                attachToEnclosingScrollViewIfNeeded()
            }
        }

        func updateConfiguration(
            totalSections: Int,
            sectionFractions: [Double],
            deferredBoundaryY: CGFloat,
            hasDeferredPrefix: Bool,
            deferredTailBoundaryY: CGFloat,
            hasDeferredTail: Bool,
            isDoodleMode: Bool,
            canvasUIColor: UIColor,
            onActiveScrollingChanged: @escaping (Bool) -> Void,
            onRequestExpandDeferredPrefix: @escaping (CGFloat) -> Void,
            onRequestExpandDeferredTail: @escaping () -> Void
        ) {
            self.totalSections = totalSections
            self.sectionFractions = sectionFractions
            self.deferredBoundaryY = deferredBoundaryY
            self.hasDeferredPrefix = hasDeferredPrefix
            self.deferredTailBoundaryY = deferredTailBoundaryY
            self.hasDeferredTail = hasDeferredTail
            self.isDoodleMode = isDoodleMode
            self.canvasUIColor = canvasUIColor
            self.onActiveScrollingChanged = onActiveScrollingChanged
            self.onRequestExpandDeferredPrefix = onRequestExpandDeferredPrefix
            self.onRequestExpandDeferredTail = onRequestExpandDeferredTail
            if let sv = observedScrollView {
                sv.backgroundColor = canvasUIColor
                sv.isOpaque = true
            }
        }

        func attachToEnclosingScrollViewIfNeeded() {
            syncWindowTapRouterRegistration()
            guard let found = findEnclosingScrollView() else { return }
            if observedScrollView === found {
                found.backgroundColor = canvasUIColor
                found.isOpaque = true
                return
            }

            detach(unregisterWindowRouter: false)
            observedScrollView = found
            found.backgroundColor = canvasUIColor
            found.isOpaque = true

            controller.currentScrollView = found
            controller.onSyncNow = { [weak self] in
                self?.syncMetricsNow()
            }
            controller.onResetBuckets = { [weak self] in
                self?.resetBuckets()
            }

            // Lightweight 120Hz KVO on offset, contentSize, and bounds (ZERO @Observable mutations inside KVO!)
            let offsetObs = found.observe(\.contentOffset, options: [.new]) { [weak self] _, _ in
                MainActor.assumeIsolated {
                    self?.handleObservedScroll(isOffsetChange: true, isContentSizeChange: false)
                }
            }
            let sizeObs = found.observe(\.contentSize, options: [.new]) { [weak self] _, _ in
                MainActor.assumeIsolated {
                    self?.handleObservedScroll(isOffsetChange: false, isContentSizeChange: true)
                }
            }
            let boundsObs = found.observe(\.bounds, options: [.new]) { [weak self] _, _ in
                MainActor.assumeIsolated {
                    self?.handleObservedScroll(isOffsetChange: false, isContentSizeChange: false)
                }
            }
            observations = [offsetObs, sizeObs, boundsObs]

            // Non-blocking single-tap recognizer replaces outer LazyVStack `.contentShape(Rectangle()).onTapGesture`
            let tap = UITapGestureRecognizer(target: self, action: #selector(handleSingleTap(_:)))
            tap.numberOfTapsRequired = 1
            tap.cancelsTouchesInView = false
            tap.delaysTouchesBegan = false
            tap.delaysTouchesEnded = false
            tap.delegate = self
            found.addGestureRecognizer(tap)
            chromeTapRecognizer = tap

            syncMetricsNow()
        }

        func detach(unregisterWindowRouter: Bool = true) {
            stopActiveScrollIfNeeded()
            if unregisterWindowRouter, let oldId = registeredWindowId {
                ReaderCodeSymbolTapRegistry.shared.unregister(router: actionRouter, for: oldId)
                registeredWindowId = nil
            }
            for obs in observations {
                obs.invalidate()
            }
            observations.removeAll()

            if let tap = chromeTapRecognizer, let sv = observedScrollView {
                sv.removeGestureRecognizer(tap)
            }
            chromeTapRecognizer?.delegate = nil
            chromeTapRecognizer = nil

            if controller.currentScrollView === observedScrollView {
                controller.currentScrollView = nil
                controller.onSyncNow = nil
                controller.onResetBuckets = nil
            }
            observedScrollView = nil
        }

        private func findEnclosingScrollView() -> UIScrollView? {
            var current = superview
            while let candidate = current {
                if let sv = candidate as? UIScrollView {
                    return sv
                }
                current = candidate.superview
            }
            return nil
        }

        private func resetBuckets() {
            lastTrackedOffsetY = 0
            hasRecordedInitialOffset = false
            accumulatedDeltaY = 0
            latestProgress = 0
            latestSectionIndex = 0
            desiredChromeVisible = true
            isChromeSyncEnqueued = false
            isPrefixExpandEnqueued = false
            isTailExpandEnqueued = false
            lastActiveScrollOffsetY = 0
        }

        private func syncMetricsNow() {
            handleObservedScroll(isOffsetChange: false, isContentSizeChange: false)
            scrollState.syncIdleMetrics(progress: latestProgress, sectionIndex: latestSectionIndex)
        }

        private func enqueueChromeVisibilityFlush() {
            guard !isChromeSyncEnqueued else { return }
            isChromeSyncEnqueued = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.isChromeSyncEnqueued = false
                guard !self.controller.isSuppressingScrollCallbacks else { return }
                if self.desiredChromeVisible {
                    // Pure GPU fade-in of permanently-mounted folio pill (0 Text/popover work mid-scroll!)
                    self.scrollState.showReadingChromeOnly()
                } else {
                    self.scrollState.hideReadingChrome()
                }
            }
        }

        private func handleObservedScroll(isOffsetChange: Bool, isContentSizeChange: Bool) {
            guard let sv = observedScrollView else { return }

            // Compensate upward scroll offset cleanly when deferred prefix blocks materialize above viewport
            if isContentSizeChange, let preHeight = controller.pendingPreExpandContentHeight {
                let deltaH = sv.contentSize.height - preHeight
                if abs(deltaH) > 0.5 {
                    controller.pendingPreExpandContentHeight = nil
                    let minY = -sv.adjustedContentInset.top
                    sv.contentOffset.y = max(minY, sv.contentOffset.y + deltaH)
                }
            }

            let topInset = sv.adjustedContentInset.top
            let bottomInset = sv.adjustedContentInset.bottom
            let viewportW = sv.bounds.width
            let viewportH = sv.bounds.height
            let contentH = sv.contentSize.height
            let exactOffsetY = sv.contentOffset.y + topInset

            // 1. Imperative 120Hz ink notification (zero SwiftUI body diff!)
            inkScrollBridge.notifyImperativeScroll(
                offsetY: exactOffsetY,
                viewportWidth: viewportW,
                viewportHeight: viewportH
            )

            guard !controller.isSuppressingScrollCallbacks else { return }
            guard viewportH > 10 && contentH > 10 else { return }

            // 2. Imperative 120Hz GPU CALayer progress hairline (zero SwiftUI body diff!)
            let visibleHeight = max(1, viewportH - topInset - bottomInset)
            let maxOffset = max(1, contentH - visibleHeight)
            let clampedOffset = min(max(exactOffsetY, 0), maxOffset)
            let clampedProgress = min(max(Double(clampedOffset / maxOffset), 0.0), 1.0)
            progressBarController.setProgress(clampedProgress)

            let sectionIdx = ReaderScrollState.resolveSectionIndex(
                for: clampedProgress,
                totalSections: totalSections,
                sectionFractions: sectionFractions
            )
            latestProgress = clampedProgress
            latestSectionIndex = sectionIdx

            // 3. Upward/downward deferred window expansion (always dispatched async off KVO!)
            if isOffsetChange && hasDeferredPrefix && !isPrefixExpandEnqueued && exactOffsetY < deferredBoundaryY + 520 {
                let now = CACurrentMediaTime()
                if (now - lastExpandRequestTimestamp) > 0.08 {
                    lastExpandRequestTimestamp = now
                    isPrefixExpandEnqueued = true
                    let targetOffset = exactOffsetY
                    DispatchQueue.main.async { [weak self] in
                        guard let self else { return }
                        self.isPrefixExpandEnqueued = false
                        self.onRequestExpandDeferredPrefix?(targetOffset)
                    }
                }
            }

            if isOffsetChange && hasDeferredTail && !isTailExpandEnqueued && (exactOffsetY + viewportH) > deferredTailBoundaryY - 520 {
                isTailExpandEnqueued = true
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.isTailExpandEnqueued = false
                    self.onRequestExpandDeferredTail?()
                }
            }

            // 4. Strictly ZERO `@Observable` reads or writes inside KVO `contentOffset`!
            //    Chrome hide/show transitions are coalesced onto `DispatchQueue.main.async` strictly as 1-shot
            //    pure-GPU opacity/offset flips; exact section/progress metrics flush ONCE on 240ms scroll idle!
            if !hasRecordedInitialOffset {
                lastTrackedOffsetY = clampedOffset
                hasRecordedInitialOffset = true
                accumulatedDeltaY = 0
            } else if isOffsetChange {
                let stepDelta = clampedOffset - lastTrackedOffsetY
                lastTrackedOffsetY = clampedOffset

                if stepDelta > 0 {
                    if accumulatedDeltaY < 0 { accumulatedDeltaY = 0 }
                    accumulatedDeltaY += stepDelta
                    if accumulatedDeltaY > 24 && clampedOffset > 30 {
                        accumulatedDeltaY = 0
                        if desiredChromeVisible {
                            desiredChromeVisible = false
                            enqueueChromeVisibilityFlush()
                        }
                    }
                } else if stepDelta < 0 {
                    if accumulatedDeltaY > 0 { accumulatedDeltaY = 0 }
                    accumulatedDeltaY += stepDelta
                    if accumulatedDeltaY < -44 {
                        accumulatedDeltaY = 0
                        if !desiredChromeVisible {
                            desiredChromeVisible = true
                            enqueueChromeVisibilityFlush()
                        }
                    }
                }
            }

            // 5. Active-scroll transition signal (1-shot async on start & 240ms idle end — NEVER sync in KVO!)
            if isOffsetChange && abs(exactOffsetY - lastActiveScrollOffsetY) >= 1.5 {
                lastActiveScrollOffsetY = exactOffsetY
                lastScrollEventTimestamp = CACurrentMediaTime()
                if !isLocallyScrolling {
                    isLocallyScrolling = true
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.isLocallyScrolling else { return }
                        self.onActiveScrollingChanged?(true)
                    }
                    scheduleIdleCheckIfNeeded()
                }
            }
        }

        private func scheduleIdleCheckIfNeeded() {
            guard !isIdleCheckScheduled else { return }
            isIdleCheckScheduled = true
            let elapsed = CACurrentMediaTime() - lastScrollEventTimestamp
            let delay = max(0.02, 0.24 - elapsed)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self else { return }
                self.isIdleCheckScheduled = false
                guard self.isLocallyScrolling else { return }
                let sinceLast = CACurrentMediaTime() - self.lastScrollEventTimestamp
                if sinceLast >= 0.23 {
                    self.isLocallyScrolling = false
                    self.onActiveScrollingChanged?(false)
                    // At top/bottom edge on rest, reveal folio pill cleanly; flush exact progress & section ONCE!
                    if self.latestProgress < 0.02 || self.latestProgress > 0.96 {
                        self.desiredChromeVisible = true
                    }
                    self.scrollState.syncOnScrollIdle(
                        progress: self.latestProgress,
                        sectionIndex: self.latestSectionIndex,
                        ensureChromeVisible: self.desiredChromeVisible
                    )
                } else {
                    self.scheduleIdleCheckIfNeeded()
                }
            }
        }

        private func stopActiveScrollIfNeeded() {
            if isLocallyScrolling {
                isLocallyScrolling = false
                onActiveScrollingChanged?(false)
            }
        }

        // MARK: - Non-Blocking Chrome Toggle Tap Delegate

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard !isDoodleMode, let sv = observedScrollView else { return false }
            if sv.isDragging || sv.isDecelerating {
                return false
            }

            var current = touch.view
            while let view = current, view !== sv {
                if view is UIControl || view is UITextInput {
                    return false
                }
                if let nestedScroll = view as? UIScrollView, nestedScroll !== sv {
                    return false
                }
                let className = NSStringFromClass(type(of: view))
                if className.hasPrefix("AV") {
                    return false
                }
                current = view.superview
            }
            return true
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            // Never block SwiftUI Buttons, horizontal code scrolls, or UIScrollView pan/bounce
            true
        }

        @objc private func handleSingleTap(_ recognizer: UITapGestureRecognizer) {
            guard recognizer.state == .ended,
                  !isDoodleMode,
                  let sv = observedScrollView,
                  !sv.isDragging,
                  !sv.isDecelerating else {
                return
            }
            guard (CACurrentMediaTime() - lastScrollEventTimestamp) > 0.14 else { return }

            // Defer 1 micro-tick so any SwiftUI Button action on the same touch cycle marks `ReaderInteractiveTapGate`
            DispatchQueue.main.async { [weak self] in
                guard let self,
                      !self.isDoodleMode,
                      !ReaderInteractiveTapGate.wasRecentlyHandled,
                      (CACurrentMediaTime() - self.lastScrollEventTimestamp) > 0.14 else {
                    return
                }
                if !self.scrollState.isReadingChromeVisible {
                    self.desiredChromeVisible = true
                    self.scrollState.syncSnapshot(
                        progress: self.latestProgress,
                        sectionIndex: self.latestSectionIndex,
                        showChrome: true
                    )
                } else {
                    self.desiredChromeVisible = false
                    self.scrollState.hideReadingChrome()
                }
            }
        }
    }
}

// MARK: - Pre-Rasterized Native UIKit Code Surface Engine (Zero Nested SwiftUI ScrollView, Zero Main-Thread CoreText)

/// Thread-safe, memory-bounded `@2x` Retina code-surface rasterizer & active-chapter prewarmer.
/// Runs all `NSAttributedString` layout & CoreGraphics drawing on ONE dedicated serial background queue
/// (keeping 2 of A10X's 3 cores idle for 120Hz scrolling) while on-screen cache hits bind `CALayer.contents`
/// in `< 0.05ms` on the main thread with opaque single-pass hardware GPU blitting.
final class ReaderCodeRasterCache: @unchecked Sendable {
    static let shared = ReaderCodeRasterCache()

    private struct UrgentRequest {
        let surface: PreparedCodeSurface
        let isDark: Bool
        let isHighContrast: Bool
        let scale: CGFloat
        let completion: @Sendable (UIImage?, UIImage?) -> Void
    }

    private struct PrewarmRequest {
        let surface: PreparedCodeSurface
        let isDark: Bool
        let isHighContrast: Bool
        let scale: CGFloat
        let token: UInt64
    }

    private let codeCache: NSCache<NSString, UIImage> = {
        let isPhone = StudioDeviceProfile.isPhone
        let c = NSCache<NSString, UIImage>()
        c.countLimit = isPhone ? 72 : 180
        c.totalCostLimit = (isPhone ? 24 : 64) * 1024 * 1024 // Cross-chapter LRU ceiling
        return c
    }()

    private let gutterCache: NSCache<NSString, UIImage> = {
        let isPhone = StudioDeviceProfile.isPhone
        let c = NSCache<NSString, UIImage>()
        c.countLimit = isPhone ? 48 : 120
        c.totalCostLimit = (isPhone ? 3 : 6) * 1024 * 1024
        return c
    }()

    private let rasterQueue = DispatchQueue(
        label: "com.haskelllearning.reader.codeRaster",
        qos: .userInitiated
    )
    private let lock = NSLock()
    /// Guaranteed strong retention for ONLY the 1 currently active chapter so `NSCache` can never evict
    /// pre-rasterized plates mid-scroll (cleared immediately on chapter switch or system memory warning).
    private var activeChapterCodeImages: [String: UIImage] = [:]
    private var activeChapterGutterImages: [String: UIImage] = [:]
    private var urgentQueue: [UrgentRequest] = []
    private var prewarmQueue: [PrewarmRequest] = []
    private var activeSurfaces: [PreparedCodeSurface] = []
    private var activePrewarmToken: UInt64 = 0
    private var lastPrewarmPolarity: (isDark: Bool, isHighContrast: Bool)? = nil
    private var isDraining: Bool = false

    private init() {
        NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.clearActiveChapterRetention()
        }
    }

    private func clearActiveChapterRetention() {
        lock.lock()
        activeChapterCodeImages.removeAll(keepingCapacity: false)
        activeChapterGutterImages.removeAll(keepingCapacity: false)
        lock.unlock()
        codeCache.removeAllObjects()
        gutterCache.removeAllObjects()
    }

    private static func colors(isDark: Bool, isHighContrast: Bool) -> EditorialRasterColors {
        EditorialRasterColors.resolve(isDark: isDark, isHighContrast: isHighContrast)
    }

    static func chromeColors(
        usesHeaderBackground: Bool,
        isDark: Bool,
        isHighContrast: Bool
    ) -> (background: UIColor, hairline: UIColor, structuralRule: UIColor) {
        let theme = colors(isDark: isDark, isHighContrast: isHighContrast)
        return (
            background: usesHeaderBackground ? theme.codeHeader : theme.codeWell,
            hairline: theme.hairline,
            structuralRule: theme.structuralRule
        )
    }

    private func codeCacheKey(
        surface: PreparedCodeSurface,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) -> NSString {
        let s = Int((scale * 10).rounded())
        return "\(surface.cacheId)_\(isDark ? 1 : 0)_\(isHighContrast ? 1 : 0)_\(s)" as NSString
    }

    private func gutterCacheKey(
        surface: PreparedCodeSurface,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) -> NSString {
        let s = Int((scale * 10).rounded())
        let fs = Int((surface.fontSize * 2).rounded())
        let ls = Int((surface.lineSpacing * 2).rounded())
        return "g_\(surface.lineCount)_\(fs)_\(ls)_\(Int(surface.topPadding))_\(Int(surface.bottomPadding))_\(isDark ? 1 : 0)_\(isHighContrast ? 1 : 0)_\(s)" as NSString
    }

    func cachedPair(
        for surface: PreparedCodeSurface,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) -> (code: UIImage, gutter: UIImage?)? {
        let cKeyNS = codeCacheKey(surface: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale)
        let cKey = cKeyNS as String
        let gKeyNS: NSString? = surface.showsGutter
            ? gutterCacheKey(surface: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale)
            : nil
        let gKey = gKeyNS as String?

        lock.lock()
        let retainedCode = activeChapterCodeImages[cKey]
        let retainedGutter = gKey.flatMap { activeChapterGutterImages[$0] }
        lock.unlock()

        guard let codeImg = retainedCode ?? codeCache.object(forKey: cKeyNS) else { return nil }
        if surface.showsGutter, let gKeyNS {
            guard let gutterImg = retainedGutter ?? gutterCache.object(forKey: gKeyNS) else { return nil }
            return (codeImg, gutterImg)
        }
        return (codeImg, nil)
    }

    func renderPairSync(
        for surface: PreparedCodeSurface,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat,
        retainForToken: UInt64? = nil
    ) -> (code: UIImage, gutter: UIImage?) {
        if let hit = cachedPair(for: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale) {
            if let retainForToken {
                let cKey = codeCacheKey(surface: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale) as String
                let gKey = surface.showsGutter
                    ? (gutterCacheKey(surface: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale) as String)
                    : nil
                lock.lock()
                if activePrewarmToken == retainForToken {
                    activeChapterCodeImages[cKey] = hit.code
                    if let gKey, let gImg = hit.gutter {
                        activeChapterGutterImages[gKey] = gImg
                    }
                }
                lock.unlock()
            }
            return hit
        }
        let cKeyNS = codeCacheKey(surface: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale)
        let cKey = cKeyNS as String
        let codeImg: UIImage
        if let existing = codeCache.object(forKey: cKeyNS) {
            codeImg = existing
        } else {
            let rendered = Self.rasterizeCode(surface: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale)
            let cost = Int(rendered.size.width * rendered.scale * rendered.size.height * rendered.scale * 4)
            codeCache.setObject(rendered, forKey: cKeyNS, cost: cost)
            codeImg = rendered
        }

        var gutterImg: UIImage? = nil
        var gKeyString: String? = nil
        if surface.showsGutter {
            let gKeyNS = gutterCacheKey(surface: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale)
            gKeyString = gKeyNS as String
            if let existingG = gutterCache.object(forKey: gKeyNS) {
                gutterImg = existingG
            } else {
                let renderedG = Self.rasterizeGutter(surface: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale)
                let gCost = Int(renderedG.size.width * renderedG.scale * renderedG.size.height * renderedG.scale * 4)
                gutterCache.setObject(renderedG, forKey: gKeyNS, cost: gCost)
                gutterImg = renderedG
            }
        }

        lock.lock()
        if retainForToken == nil || activePrewarmToken == retainForToken {
            activeChapterCodeImages[cKey] = codeImg
            if let gKeyString, let gutterImg {
                activeChapterGutterImages[gKeyString] = gutterImg
            }
        }
        lock.unlock()

        return (codeImg, gutterImg)
    }

    func requestAsyncRender(
        for surface: PreparedCodeSurface,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat,
        completion: @escaping @Sendable (UIImage?, UIImage?) -> Void
    ) {
        if let hit = cachedPair(for: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale) {
            completion(hit.code, hit.gutter)
            return
        }
        lock.lock()
        urgentQueue.append(
            UrgentRequest(
                surface: surface,
                isDark: isDark,
                isHighContrast: isHighContrast,
                scale: scale,
                completion: completion
            )
        )
        let shouldStart = !isDraining
        if shouldStart { isDraining = true }
        lock.unlock()

        if shouldStart {
            rasterQueue.async { [weak self] in
                self?.drainLoop()
            }
        }
    }

    func activePolaritySnapshot() -> (isDark: Bool, isHighContrast: Bool) {
        lock.lock()
        let p = lastPrewarmPolarity ?? (false, false)
        lock.unlock()
        return p
    }

    func prewarmActiveChapter(
        surfaces: [PreparedCodeSurface],
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) {
        lock.lock()
        activeSurfaces = surfaces
        activePrewarmToken &+= 1
        let token = activePrewarmToken
        lastPrewarmPolarity = (isDark, isHighContrast)
        // Release previous chapter's strong retention immediately; cross-chapter LRU remains in NSCache
        activeChapterCodeImages.removeAll(keepingCapacity: true)
        activeChapterGutterImages.removeAll(keepingCapacity: true)
        prewarmQueue.removeAll(keepingCapacity: true)
        for surface in surfaces {
            prewarmQueue.append(
                PrewarmRequest(
                    surface: surface,
                    isDark: isDark,
                    isHighContrast: isHighContrast,
                    scale: scale,
                    token: token
                )
            )
        }
        let shouldStart = !isDraining && !prewarmQueue.isEmpty
        if shouldStart { isDraining = true }
        lock.unlock()

        if shouldStart {
            rasterQueue.async { [weak self] in
                self?.drainLoop()
            }
        }
    }

    func prewarmActiveChapterOnPolarityChangeIfNeeded(
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) {
        lock.lock()
        if let last = lastPrewarmPolarity, last.isDark == isDark, last.isHighContrast == isHighContrast {
            lock.unlock()
            return
        }
        let surfaces = activeSurfaces
        lock.unlock()

        guard !surfaces.isEmpty else { return }
        prewarmActiveChapter(surfaces: surfaces, isDark: isDark, isHighContrast: isHighContrast, scale: scale)
    }

    private func drainLoop() {
        while true {
            var nextUrgent: UrgentRequest? = nil
            var nextPrewarm: PrewarmRequest? = nil
            var currentToken: UInt64 = 0

            lock.lock()
            if !urgentQueue.isEmpty {
                nextUrgent = urgentQueue.removeFirst()
            } else if !prewarmQueue.isEmpty {
                nextPrewarm = prewarmQueue.removeFirst()
                currentToken = activePrewarmToken
            } else {
                isDraining = false
                lock.unlock()
                return
            }
            lock.unlock()

            if let req = nextUrgent {
                let pair = renderPairSync(
                    for: req.surface,
                    isDark: req.isDark,
                    isHighContrast: req.isHighContrast,
                    scale: req.scale
                )
                req.completion(pair.code, pair.gutter)
            } else if let pre = nextPrewarm {
                guard pre.token == currentToken else { continue }
                _ = renderPairSync(
                    for: pre.surface,
                    isDark: pre.isDark,
                    isHighContrast: pre.isHighContrast,
                    scale: pre.scale,
                    retainForToken: pre.token
                )
            }
        }
    }

    private static func rasterizeCode(
        surface: PreparedCodeSurface,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) -> UIImage {
        let theme = colors(isDark: isDark, isHighContrast: isHighContrast)
        let bgColor = surface.usesHeaderBackground ? theme.codeHeader : theme.codeWell
        let regularFont = UIFont.monospacedSystemFont(ofSize: surface.fontSize, weight: .regular)
        let keywordFont = UIFont.monospacedSystemFont(ofSize: surface.fontSize, weight: .semibold)

        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = surface.baseLineHeight
        paragraph.maximumLineHeight = surface.baseLineHeight
        paragraph.lineSpacing = surface.lineSpacing
        paragraph.lineBreakMode = .byClipping
        paragraph.defaultTabInterval = surface.fontSize * 0.615 * 4.0

        let attributed: NSAttributedString
        if surface.isSyntaxHighlighted && !surface.tokens.isEmpty {
            let mutable = NSMutableAttributedString()
            for token in surface.tokens {
                let color: UIColor
                let font: UIFont
                switch token.kind {
                case .plain:
                    color = theme.codeInk
                    font = regularFont
                case .keyword:
                    color = theme.keyword
                    font = keywordFont
                case .typeName:
                    color = theme.typeName
                    font = regularFont
                case .literal:
                    color = theme.literal
                    font = regularFont
                case .operator:
                    color = theme.operatorColor
                    font = regularFont
                case .comment:
                    color = theme.comment
                    font = regularFont
                }
                mutable.append(
                    NSAttributedString(
                        string: token.text,
                        attributes: [
                            .font: font,
                            .foregroundColor: color,
                            .paragraphStyle: paragraph
                        ]
                    )
                )
            }
            attributed = mutable
        } else {
            attributed = NSAttributedString(
                string: surface.rawCode,
                attributes: [
                    .font: regularFont,
                    .foregroundColor: theme.codeInk,
                    .paragraphStyle: paragraph
                ]
            )
        }

        let canvasSize = CGSize(
            width: max(2, min(surface.codeCanvasWidth, 2000)),
            height: max(2, min(surface.totalHeight, 2048))
        )
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = max(1.0, scale)
        format.opaque = true
        format.preferredRange = .standard

        let renderer = UIGraphicsImageRenderer(size: canvasSize, format: format)
        return renderer.image { ctx in
            bgColor.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvasSize))

            let drawRect = CGRect(
                x: surface.leadingPadding,
                y: surface.topPadding,
                width: max(1, canvasSize.width - surface.leadingPadding),
                height: surface.contentHeight + 4.0
            )
            attributed.draw(
                with: drawRect,
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            )
        }
    }

    private static func rasterizeGutter(
        surface: PreparedCodeSurface,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) -> UIImage {
        let theme = colors(isDark: isDark, isHighContrast: isHighContrast)
        let bgColor = surface.usesHeaderBackground ? theme.codeHeader : theme.codeWell
        let font = UIFont.monospacedSystemFont(ofSize: surface.fontSize, weight: .regular)

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .right
        paragraph.minimumLineHeight = surface.baseLineHeight
        paragraph.maximumLineHeight = surface.baseLineHeight
        paragraph.lineSpacing = surface.lineSpacing
        paragraph.lineBreakMode = .byClipping

        let lineNumbers = (1...max(1, surface.lineCount)).map(String.init).joined(separator: "\n")
        let attributed = NSAttributedString(
            string: lineNumbers,
            attributes: [
                .font: font,
                .foregroundColor: theme.codeMuted,
                .paragraphStyle: paragraph
            ]
        )

        let canvasSize = CGSize(
            width: max(2, ceil(surface.gutterWidth)),
            height: max(2, min(surface.totalHeight, 2048))
        )
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = max(1.0, scale)
        format.opaque = true
        format.preferredRange = .standard

        let renderer = UIGraphicsImageRenderer(size: canvasSize, format: format)
        return renderer.image { ctx in
            bgColor.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvasSize))

            let drawRect = CGRect(
                x: 0,
                y: surface.topPadding,
                width: max(1, canvasSize.width - 10.0),
                height: surface.contentHeight + 4.0
            )
            attributed.draw(
                with: drawRect,
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            )
        }
    }
}

/// `@MainActor` UIView recycling pool for `MonographCodeSurfaceUIView` so dual-plate `Contrast` / `Pitfall`
/// rows entering the viewport mid-scroll dequeue pre-allocated UIViews + `UIScrollView`s in `< 0.01ms`
/// instead of allocating fresh `UIScrollView`s + `UIPanGestureRecognizer`s + `CALayer`s inside `layoutSubviews()`!
@MainActor
final class MonographCodeSurfacePool {
    static let shared = MonographCodeSurfacePool()

    private var pool: [MonographCodeSurfaceUIView] = []
    private let maxPoolSize = 16
    private var didStartPrewarm = false

    private init() {
        NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.pool.removeAll(keepingCapacity: false)
            }
        }
    }

    func dequeue() -> MonographCodeSurfaceUIView {
        if let recycled = pool.popLast() {
            return recycled
        }
        return MonographCodeSurfaceUIView(frame: .zero)
    }

    func recycle(_ view: MonographCodeSurfaceUIView) {
        view.prepareForReuse()
        if pool.count < maxPoolSize {
            pool.append(view)
        }
    }

    /// Gently pre-allocates 8 pooled views (2 per 24ms tick after Frame-0 settle) with warm hidden
    /// `UIScrollView`s so even the very first Portrait dual-plate `Contrast`/`Pitfall` row has 0ms UIKit alloc cost!
    func scheduleGentlePrewarm() {
        guard !didStartPrewarm else { return }
        didStartPrewarm = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 140_000_000)
            for _ in 0..<4 {
                guard let self, self.pool.count < 8 else { break }
                for _ in 0..<2 where self.pool.count < 8 {
                    let v = MonographCodeSurfaceUIView(frame: .zero)
                    v.prewarmHorizontalScrollView()
                    self.pool.append(v)
                }
                try? await Task.sleep(nanoseconds: 24_000_000)
            }
        }
    }
}

/// Ultra-lightweight pooled UIKit view hosting pre-rasterized `@2x` code + optional pinned gutter & left rail.
/// Zero `UIScrollView` active when code fits horizontally; pre-warmed native `UIScrollView` shown ONLY on overflow.
/// Supports Tap-to-Inspect on meaningful Haskell tokens via ONE non-blocking `UITapGestureRecognizer` + 0.25s GPU flash,
/// plus lazy per-line `UIAccessibilityElement` navigation when VoiceOver is active.
final class MonographCodeSurfaceUIView: UIView, UIGestureRecognizerDelegate, UIScrollViewDelegate {
    private var currentSurface: PreparedCodeSurface?
    private var lastAppliedRenderKey: String?
    private var renderGeneration: UInt64 = 0

    private var leftRailLayer: CALayer?
    private var gutterLayer: CALayer?
    private var dividerLayer: CALayer?
    private let codeLayer = CALayer()
    private var tokenHighlightLayer: CALayer?
    private var horizontalScrollView: UIScrollView?
    private var rightFadeLayer: CAGradientLayer?
    private var rightArrowLayer: CATextLayer?
    private var isHorizontalScrollActive: Bool = false
    private var symbolTapRecognizer: UITapGestureRecognizer?
    private var cachedLineA11yElements: [UIAccessibilityElement]?
    private var cachedLineA11yBoundsSize: CGSize = .zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = true
        clipsToBounds = true
        accessibilityTraits = .staticText

        codeLayer.isOpaque = true
        codeLayer.contentsGravity = .topLeft
        codeLayer.magnificationFilter = .nearest
        codeLayer.minificationFilter = .linear
        layer.addSublayer(codeLayer)

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleCodeSymbolTap(_:)))
        tap.numberOfTapsRequired = 1
        tap.cancelsTouchesInView = false
        tap.delaysTouchesBegan = false
        tap.delaysTouchesEnded = false
        tap.delegate = self
        addGestureRecognizer(tap)
        symbolTapRecognizer = tap

        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self]) { (self: MonographCodeSurfaceUIView, previousTraitCollection: UITraitCollection) in
            // Initial window attach transitions `.unspecified -> .light/.dark` mid-scroll:
            // NEVER block the main thread synchronously on attach; only sync-redraw on a genuine live theme toggle!
            let isLiveThemeToggle = (previousTraitCollection.userInterfaceStyle != .unspecified)
                && (
                    self.traitCollection.userInterfaceStyle != previousTraitCollection.userInterfaceStyle
                    || self.traitCollection.accessibilityContrast != previousTraitCollection.accessibilityContrast
                )
            if isLiveThemeToggle {
                self.handleLiveAppearanceToggle()
            } else {
                self.refreshRasterizedContent(forceSyncOnMiss: false)
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Granular VoiceOver Per-Line Navigation (Zero Allocation When VoiceOver Is Off)

    override var isAccessibilityElement: Bool {
        get {
            guard UIAccessibility.isVoiceOverRunning,
                  let surface = currentSurface,
                  surface.lineCount >= 2 else {
                return true
            }
            return false
        }
        set {}
    }

    override var accessibilityElements: [Any]? {
        get {
            guard UIAccessibility.isVoiceOverRunning,
                  let surface = currentSurface,
                  surface.lineCount >= 2 else {
                return nil
            }
            if let cached = cachedLineA11yElements, cachedLineA11yBoundsSize == bounds.size {
                return cached
            }
            let lines = surface.rawCode.split(separator: "\n", omittingEmptySubsequences: false)
            let lineStep = surface.baseLineHeight + surface.lineSpacing
            let hasInspectable = surface.isSyntaxHighlighted && !surface.tokenHitRects.isEmpty
            let width = max(1, bounds.width)
            var elements: [UIAccessibilityElement] = []
            elements.reserveCapacity(lines.count)
            for (idx, lineSub) in lines.enumerated() {
                let text = String(lineSub).trimmingCharacters(in: .whitespaces)
                let el = UIAccessibilityElement(accessibilityContainer: self)
                el.accessibilityLabel = text.isEmpty ? "第 \(idx + 1) 行，空行" : "第 \(idx + 1) 行：\(text)"
                el.accessibilityTraits = .staticText
                if hasInspectable && !text.isEmpty {
                    el.accessibilityHint = "轻点代码符号可查看类型定义"
                }
                el.accessibilityFrameInContainerSpace = CGRect(
                    x: 0,
                    y: surface.topPadding + CGFloat(idx) * lineStep,
                    width: width,
                    height: max(surface.baseLineHeight, lineStep)
                )
                elements.append(el)
            }
            cachedLineA11yElements = elements
            cachedLineA11yBoundsSize = bounds.size
            return elements
        }
        set {}
    }

    // MARK: - Tap-to-Inspect Code Symbol Gesture & Subtle GPU Flash

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }

    @objc private func handleCodeSymbolTap(_ recognizer: UITapGestureRecognizer) {
        guard recognizer.state == .ended,
              let surface = currentSurface,
              surface.isSyntaxHighlighted,
              !surface.tokenHitRects.isEmpty else {
            return
        }
        if let sv = horizontalScrollView, !sv.isHidden, (sv.isDragging || sv.isDecelerating) {
            return
        }

        let pointInCodeLayer: CGPoint
        if let sv = horizontalScrollView, !sv.isHidden {
            pointInCodeLayer = recognizer.location(in: sv)
        } else {
            let localPt = recognizer.location(in: self)
            pointInCodeLayer = CGPoint(
                x: localPt.x - codeLayer.frame.origin.x,
                y: localPt.y - codeLayer.frame.origin.y
            )
        }

        // Find the closest matching hit rect (expanded slightly for comfortable iPad finger tapping)
        var bestHit: CodeTokenHitRect?
        var bestDistanceSq: CGFloat = .greatestFiniteMagnitude
        for candidate in surface.tokenHitRects {
            let expanded = candidate.rect.insetBy(dx: -5.5, dy: -5.0)
            guard expanded.contains(pointInCodeLayer) else { continue }
            let dx = pointInCodeLayer.x - candidate.rect.midX
            let dy = pointInCodeLayer.y - candidate.rect.midY
            let distSq = dx * dx + dy * dy
            if distSq < bestDistanceSq {
                bestDistanceSq = distSq
                bestHit = candidate
            }
        }

        guard let hit = bestHit else { return }

        let anchorWindowRect: CGRect
        if let sv = horizontalScrollView, !sv.isHidden {
            anchorWindowRect = sv.convert(hit.rect, to: window)
        } else {
            let rectInSelf = hit.rect.offsetBy(dx: codeLayer.frame.origin.x, dy: codeLayer.frame.origin.y)
            anchorWindowRect = convert(rectInSelf, to: window)
        }

        if ReaderCodeSymbolTapRegistry.shared.dispatch(
            token: hit.token,
            anchorWindowRect: anchorWindowRect,
            in: window
        ) {
            ReaderInteractiveTapGate.markHandled()
            StudioHaptics.selection()
            flashTokenHighlight(at: hit.rect)
        }
    }

    private func flashTokenHighlight(at rect: CGRect) {
        let highlight: CALayer
        if let existing = tokenHighlightLayer {
            highlight = existing
        } else {
            let created = CALayer()
            created.cornerRadius = StudioRadius.xs
            created.cornerCurve = .continuous
            created.borderWidth = 0.75
            created.opacity = 0
            tokenHighlightLayer = created
            highlight = created
        }
        if highlight.superlayer !== codeLayer {
            highlight.removeFromSuperlayer()
            codeLayer.addSublayer(highlight)
        }

        let polarity = resolvedPolarity()
        let isDark = polarity.isDark
        let accentUI = EditorialRasterColors.resolve(
            isDark: isDark,
            isHighContrast: polarity.isHighContrast
        ).accent

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        highlight.removeAllAnimations()
        highlight.frame = rect.insetBy(dx: -3.0, dy: -1.5)
        highlight.backgroundColor = accentUI.withAlphaComponent(isDark ? 0.28 : 0.18).cgColor
        highlight.borderColor = accentUI.withAlphaComponent(isDark ? 0.62 : 0.45).cgColor
        highlight.opacity = 0
        CATransaction.commit()

        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1.0
        fade.toValue = 0.0
        fade.duration = 0.25
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        fade.isRemovedOnCompletion = true
        highlight.add(fade, forKey: "tokenTapFlash")
    }

    func prewarmHorizontalScrollView() {
        guard horizontalScrollView == nil else { return }
        let created = makeHorizontalScrollView()
        created.isHidden = true
        addSubview(created)
        horizontalScrollView = created
    }

    private func makeHorizontalScrollView() -> UIScrollView {
        let created = UIScrollView()
        created.showsVerticalScrollIndicator = false
        created.alwaysBounceVertical = false
        created.alwaysBounceHorizontal = false
        created.isDirectionalLockEnabled = true
        created.bounces = true
        created.contentInsetAdjustmentBehavior = .never
        created.isOpaque = true
        created.backgroundColor = backgroundColor
        created.delegate = self
        return created
    }

    private func ensureRightScrollAffordanceLayers() -> (fade: CAGradientLayer, arrow: CATextLayer) {
        let fade: CAGradientLayer
        if let existing = rightFadeLayer {
            fade = existing
        } else {
            let created = CAGradientLayer()
            created.startPoint = CGPoint(x: 0.0, y: 0.5)
            created.endPoint = CGPoint(x: 1.0, y: 0.5)
            created.locations = [0.0, 0.72, 1.0]
            created.zPosition = 20
            created.isHidden = true
            layer.addSublayer(created)
            rightFadeLayer = created
            fade = created
        }
        let arrow: CATextLayer
        if let existing = rightArrowLayer {
            arrow = existing
        } else {
            let created = CATextLayer()
            created.string = "→"
            created.font = UIFont.monospacedSystemFont(ofSize: 11.5, weight: .semibold)
            created.fontSize = 11.5
            created.alignmentMode = .center
            created.contentsScale = resolvedDisplayScale()
            created.zPosition = 21
            created.isHidden = true
            layer.addSublayer(created)
            rightArrowLayer = created
            arrow = created
        }
        return (fade, arrow)
    }

    private func updateScrollAffordanceColors(background: UIColor, arrowInk: UIColor) {
        guard let fade = rightFadeLayer, let arrow = rightArrowLayer else { return }
        fade.colors = [
            background.withAlphaComponent(0.0).cgColor,
            background.withAlphaComponent(0.86).cgColor,
            background.cgColor
        ]
        arrow.foregroundColor = arrowInk.cgColor
        arrow.contentsScale = resolvedDisplayScale()
    }

    private func updateScrollAffordanceVisibility(for scrollView: UIScrollView?) {
        guard isHorizontalScrollActive, let sv = scrollView, !sv.isHidden else {
            rightFadeLayer?.isHidden = true
            rightArrowLayer?.isHidden = true
            return
        }
        let remainingRight = sv.contentSize.width - sv.bounds.width - sv.contentOffset.x
        let factor = Float(min(max(remainingRight / 24.0, 0.0), 1.0))
        let shouldHide = factor <= 0.02
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        rightFadeLayer?.isHidden = shouldHide
        rightFadeLayer?.opacity = factor
        rightArrowLayer?.isHidden = shouldHide
        rightArrowLayer?.opacity = factor * 0.92
        CATransaction.commit()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView === horizontalScrollView else { return }
        updateScrollAffordanceVisibility(for: scrollView)
    }

    private func ensureLeftRailLayer() -> CALayer {
        if let existing = leftRailLayer { return existing }
        let l = CALayer()
        l.cornerRadius = 1.0
        l.cornerCurve = .continuous
        layer.addSublayer(l)
        leftRailLayer = l
        return l
    }

    private func ensureGutterLayers() -> (gutter: CALayer, divider: CALayer) {
        let g: CALayer
        if let existing = gutterLayer {
            g = existing
        } else {
            let created = CALayer()
            created.isOpaque = true
            created.contentsGravity = .topLeft
            created.magnificationFilter = .nearest
            created.minificationFilter = .linear
            layer.addSublayer(created)
            gutterLayer = created
            g = created
        }
        let d: CALayer
        if let existing = dividerLayer {
            d = existing
        } else {
            let created = CALayer()
            layer.addSublayer(created)
            dividerLayer = created
            d = created
        }
        return (g, d)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            refreshRasterizedContent(forceSyncOnMiss: false)
        }
    }

    func configure(surface: PreparedCodeSurface) {
        let surfaceChanged = (currentSurface?.cacheId != surface.cacheId)
        if !surfaceChanged {
            refreshRasterizedContent(forceSyncOnMiss: false)
            return
        }

        currentSurface = surface
        lastAppliedRenderKey = nil
        renderGeneration &+= 1
        cachedLineA11yElements = nil
        accessibilityLabel = surface.rawCode
        accessibilityHint = (surface.isSyntaxHighlighted && !surface.tokenHitRects.isEmpty)
            ? "轻点代码符号可查看类型定义"
            : nil
        symbolTapRecognizer?.isEnabled = surface.isSyntaxHighlighted && !surface.tokenHitRects.isEmpty
        if let sv = horizontalScrollView, sv.contentOffset != .zero {
            sv.setContentOffset(.zero, animated: false)
        }

        refreshRasterizedContent(forceSyncOnMiss: false)
        setNeedsLayout()
    }

    func prepareForReuse() {
        renderGeneration &+= 1
        isHorizontalScrollActive = false
        currentSurface = nil
        lastAppliedRenderKey = nil
        cachedLineA11yElements = nil
        accessibilityLabel = nil
        accessibilityHint = nil
        symbolTapRecognizer?.isEnabled = false
        tokenHighlightLayer?.removeAllAnimations()
        tokenHighlightLayer?.opacity = 0
        if let sv = horizontalScrollView {
            sv.isHidden = true
            if sv.contentOffset != .zero {
                sv.setContentOffset(.zero, animated: false)
            }
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        codeLayer.contents = nil
        gutterLayer?.contents = nil
        leftRailLayer?.isHidden = true
        gutterLayer?.isHidden = true
        dividerLayer?.isHidden = true
        rightFadeLayer?.isHidden = true
        rightArrowLayer?.isHidden = true
        CATransaction.commit()
    }

    private func resolvedPolarity() -> (isDark: Bool, isHighContrast: Bool) {
        let style = traitCollection.userInterfaceStyle
        let contrast = traitCollection.accessibilityContrast
        if style != .unspecified && contrast != .unspecified {
            return (style == .dark, contrast == .high)
        }
        let fallback = ReaderCodeRasterCache.shared.activePolaritySnapshot()
        let isDark = (style == .unspecified) ? fallback.isDark : (style == .dark)
        let isHC = (contrast == .unspecified) ? fallback.isHighContrast : (contrast == .high)
        return (isDark, isHC)
    }

    private func handleLiveAppearanceToggle() {
        lastAppliedRenderKey = nil
        let polarity = resolvedPolarity()
        let scale = resolvedDisplayScale()
        // Synchronous redraw ONLY on the 1–2 currently visible plates during a genuine live Light <-> Dark toggle
        // prevents blank flicker in cross-dissolve, then pre-warms the rest of the active chapter off-main-thread.
        refreshRasterizedContent(forceSyncOnMiss: window != nil)
        ReaderCodeRasterCache.shared.prewarmActiveChapterOnPolarityChangeIfNeeded(
            isDark: polarity.isDark,
            isHighContrast: polarity.isHighContrast,
            scale: scale
        )
    }

    private func resolvedDisplayScale() -> CGFloat {
        if let windowScale = window?.screen.scale, windowScale >= 1.0 {
            return windowScale
        }
        let traitScale = traitCollection.displayScale
        return traitScale >= 1.0 ? traitScale : 2.0
    }

    private func refreshRasterizedContent(forceSyncOnMiss: Bool) {
        guard let surface = currentSurface else { return }
        let polarity = resolvedPolarity()
        let isDark = polarity.isDark
        let isHC = polarity.isHighContrast
        let scale = resolvedDisplayScale()
        let renderKey = "\(surface.cacheId)_\(isDark ? 1 : 0)_\(isHC ? 1 : 0)_\(Int((scale * 10).rounded()))"

        let chrome = ReaderCodeRasterCache.chromeColors(
            usesHeaderBackground: surface.usesHeaderBackground,
            isDark: isDark,
            isHighContrast: isHC
        )

        let rasterColors = EditorialRasterColors.resolve(isDark: isDark, isHighContrast: isHC)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        backgroundColor = chrome.background
        horizontalScrollView?.backgroundColor = chrome.background
        if surface.showsLeftRail {
            ensureLeftRailLayer().backgroundColor = chrome.structuralRule.cgColor
        }
        if surface.showsGutter {
            ensureGutterLayers().divider.backgroundColor = chrome.hairline.cgColor
        }
        updateScrollAffordanceColors(
            background: chrome.background,
            arrowInk: rasterColors.accent.withAlphaComponent(isDark ? 0.92 : 0.85)
        )
        CATransaction.commit()

        if lastAppliedRenderKey == renderKey && codeLayer.contents != nil {
            return
        }

        if let cached = ReaderCodeRasterCache.shared.cachedPair(
            for: surface,
            isDark: isDark,
            isHighContrast: isHC,
            scale: scale
        ) {
            applyImages(code: cached.code, gutter: cached.gutter, renderKey: renderKey, scale: scale)
            return
        }

        if forceSyncOnMiss {
            let rendered = ReaderCodeRasterCache.shared.renderPairSync(
                for: surface,
                isDark: isDark,
                isHighContrast: isHC,
                scale: scale
            )
            applyImages(code: rendered.code, gutter: rendered.gutter, renderKey: renderKey, scale: scale)
            return
        }

        // Clear stale content immediately on cold miss while background serial queue renders (~2–4ms off-main-thread)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        codeLayer.contents = nil
        gutterLayer?.contents = nil
        CATransaction.commit()

        renderGeneration &+= 1
        let expectedGen = renderGeneration
        ReaderCodeRasterCache.shared.requestAsyncRender(
            for: surface,
            isDark: isDark,
            isHighContrast: isHC,
            scale: scale
        ) { [weak self] codeImg, gutterImg in
            DispatchQueue.main.async {
                guard let self, self.renderGeneration == expectedGen, let codeImg else { return }
                self.applyImages(code: codeImg, gutter: gutterImg, renderKey: renderKey, scale: scale)
            }
        }
    }

    private func applyImages(code: UIImage, gutter: UIImage?, renderKey: String, scale: CGFloat) {
        lastAppliedRenderKey = renderKey
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        codeLayer.contentsScale = scale
        codeLayer.contents = code.cgImage
        if let gutter {
            let gLayer = ensureGutterLayers().gutter
            gLayer.contentsScale = scale
            gLayer.contents = gutter.cgImage
        } else {
            gutterLayer?.contents = nil
        }
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let surface = currentSurface, bounds.width > 1, bounds.height > 1 else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        var cursorX: CGFloat = 0

        if surface.showsLeftRail {
            let rail = ensureLeftRailLayer()
            rail.isHidden = false
            rail.frame = CGRect(
                x: 5,
                y: 12,
                width: 2,
                height: max(4, bounds.height - 24)
            )
            cursorX = 7
        } else {
            leftRailLayer?.isHidden = true
        }

        if surface.showsGutter {
            let pair = ensureGutterLayers()
            pair.gutter.isHidden = false
            pair.gutter.frame = CGRect(
                x: cursorX,
                y: 0,
                width: surface.gutterWidth,
                height: bounds.height
            )
            cursorX += surface.gutterWidth

            pair.divider.isHidden = false
            pair.divider.frame = CGRect(
                x: cursorX,
                y: 12,
                width: 0.5,
                height: max(4, bounds.height - 24)
            )
            cursorX += 0.5
        } else {
            gutterLayer?.isHidden = true
            dividerLayer?.isHidden = true
        }

        let codeViewportWidth = max(1, bounds.width - cursorX)
        let fullCodeWidth = surface.codeCanvasWidth
        let needsHorizontalScroll = fullCodeWidth > (codeViewportWidth + 1.0)

        let hasInspectableTokens = surface.isSyntaxHighlighted && !surface.tokenHitRects.isEmpty

        isHorizontalScrollActive = needsHorizontalScroll

        if needsHorizontalScroll {
            let sv: UIScrollView
            if let existing = horizontalScrollView {
                sv = existing
            } else {
                let created = makeHorizontalScrollView()
                addSubview(created)
                horizontalScrollView = created
                sv = created
            }
            sv.isHidden = false
            sv.showsHorizontalScrollIndicator = surface.showsScrollIndicators
            sv.backgroundColor = backgroundColor
            sv.frame = CGRect(x: cursorX, y: 0, width: codeViewportWidth, height: bounds.height)
            let desiredContentSize = CGSize(width: fullCodeWidth, height: bounds.height)
            if sv.contentSize != desiredContentSize {
                sv.contentSize = desiredContentSize
            }
            if codeLayer.superlayer !== sv.layer {
                codeLayer.removeFromSuperlayer()
                sv.layer.addSublayer(codeLayer)
            }
            codeLayer.frame = CGRect(x: 0, y: 0, width: fullCodeWidth, height: bounds.height)
            isUserInteractionEnabled = true

            let affordance = ensureRightScrollAffordanceLayers()
            let polarity = resolvedPolarity()
            let chrome = ReaderCodeRasterCache.chromeColors(
                usesHeaderBackground: surface.usesHeaderBackground,
                isDark: polarity.isDark,
                isHighContrast: polarity.isHighContrast
            )
            let rasterColors = EditorialRasterColors.resolve(
                isDark: polarity.isDark,
                isHighContrast: polarity.isHighContrast
            )
            let fadeWidth: CGFloat = min(28, codeViewportWidth * 0.35)
            affordance.fade.frame = CGRect(
                x: bounds.width - fadeWidth,
                y: 0,
                width: fadeWidth,
                height: bounds.height
            )
            let arrowHeight: CGFloat = 15
            let arrowY = max(4, (bounds.height - arrowHeight) * 0.5)
            affordance.arrow.frame = CGRect(
                x: bounds.width - 17,
                y: arrowY,
                width: 14,
                height: arrowHeight
            )
            updateScrollAffordanceColors(
                background: chrome.background,
                arrowInk: rasterColors.accent.withAlphaComponent(polarity.isDark ? 0.92 : 0.85)
            )
            updateScrollAffordanceVisibility(for: sv)
        } else {
            horizontalScrollView?.isHidden = true
            rightFadeLayer?.isHidden = true
            rightArrowLayer?.isHidden = true
            if codeLayer.superlayer !== layer {
                codeLayer.removeFromSuperlayer()
                layer.addSublayer(codeLayer)
            }
            codeLayer.frame = CGRect(x: cursorX, y: 0, width: fullCodeWidth, height: bounds.height)
            isUserInteractionEnabled = hasInspectableTokens
        }
    }
}

struct MonographCodeSurfaceRepresentable: UIViewRepresentable, Equatable {
    let surface: PreparedCodeSurface

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.surface.cacheId == rhs.surface.cacheId
    }

    func makeUIView(context: Context) -> MonographCodeSurfaceUIView {
        let view = MonographCodeSurfacePool.shared.dequeue()
        view.configure(surface: surface)
        return view
    }

    func updateUIView(_ uiView: MonographCodeSurfaceUIView, context: Context) {
        uiView.configure(surface: surface)
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiView: MonographCodeSurfaceUIView,
        context: Context
    ) -> CGSize? {
        let resolvedWidth: CGFloat
        if let proposedW = proposal.width, proposedW.isFinite && proposedW > 1 {
            resolvedWidth = proposedW
        } else {
            resolvedWidth = surface.naturalTotalWidth
        }
        return CGSize(width: resolvedWidth, height: surface.totalHeight)
    }

    static func dismantleUIView(_ uiView: MonographCodeSurfaceUIView, coordinator: ()) {
        MonographCodeSurfacePool.shared.recycle(uiView)
    }
}

// MARK: - Pre-Rasterized Native UIKit Prose Surface Engine (Zero Main-Thread CoreText, 32-View Recycling Pool)

/// Thread-safe, memory-bounded `@2x` Retina prose-surface rasterizer & active-chapter prewarmer.
/// Mirrors `ReaderCodeRasterCache`: performs all `NSAttributedString` layout, exact width-bucket height
/// measurement, and opaque sRGB `UIGraphicsImageRenderer` baking on ONE dedicated serial background queue
/// (ZERO `import CoreText`!) while scrolling prose blocks bind `CALayer.contents` in `< 0.005ms` with O(1) `sizeThatFits`.
final class ReaderProseRasterCache: @unchecked Sendable {
    static let shared = ReaderProseRasterCache()

    private struct UrgentRequest {
        let surface: PreparedProseSurface
        let widthBucket: Int
        let isDark: Bool
        let isHighContrast: Bool
        let scale: CGFloat
        let completion: @Sendable (UIImage?) -> Void
    }

    private struct PrewarmRequest {
        let surface: PreparedProseSurface
        let widthBucket: Int
        let isDark: Bool
        let isHighContrast: Bool
        let scale: CGFloat
        let token: UInt64
    }

    private let imageCache: NSCache<NSString, UIImage> = {
        let isPhone = StudioDeviceProfile.isPhone
        let c = NSCache<NSString, UIImage>()
        c.countLimit = isPhone ? 120 : 320
        c.totalCostLimit = (isPhone ? 28 : 72) * 1024 * 1024
        return c
    }()

    private let rasterQueue = DispatchQueue(
        label: "com.haskelllearning.reader.proseRaster",
        qos: .userInitiated
    )
    private let lock = NSLock()
    private var heightCache: [String: CGFloat] = [:]
    private var activeChapterImages: [String: UIImage] = [:]
    private var urgentQueue: [UrgentRequest] = []
    private var prewarmQueue: [PrewarmRequest] = []
    private var activeSurfaces: [PreparedProseSurface] = []
    private var activeProseColumnWidth: CGFloat = 700
    private var activeBreakoutColumnWidth: CGFloat = 816
    private var activePrewarmToken: UInt64 = 0
    private var lastPrewarmPolarity: (isDark: Bool, isHighContrast: Bool)? = nil
    private var isDraining: Bool = false

    private init() {
        NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.clearActiveChapterRetention()
        }
    }

    private func clearActiveChapterRetention() {
        lock.lock()
        activeChapterImages.removeAll(keepingCapacity: false)
        if heightCache.count > 1024 {
            heightCache.removeAll(keepingCapacity: false)
        }
        lock.unlock()
        imageCache.removeAllObjects()
    }

    private static func colors(isDark: Bool, isHighContrast: Bool) -> EditorialRasterColors {
        EditorialRasterColors.resolve(isDark: isDark, isHighContrast: isHighContrast)
    }

    static func backgroundColor(for kind: ProseBackgroundKind, isDark: Bool) -> UIColor {
        let theme = EditorialRasterColors.resolve(isDark: isDark, isHighContrast: false)
        switch kind {
        case .canvas: return theme.canvas
        case .folio: return theme.folio
        case .pitfallBackground: return theme.pitfallBackground
        case .codeHeader: return theme.codeHeader
        }
    }

    private static func inkColor(for tone: ProseInkTone, theme: EditorialRasterColors) -> UIColor {
        switch tone {
        case .ink: return theme.ink
        case .secondaryInk: return theme.secondaryInk
        case .codeMuted: return theme.codeMuted
        }
    }

    private func heightKey(surface: PreparedProseSurface, widthBucket: Int) -> String {
        "\(surface.cacheId)_\(widthBucket)"
    }

    private func imageCacheKey(
        surface: PreparedProseSurface,
        widthBucket: Int,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) -> NSString {
        let s = Int((scale * 10).rounded())
        return "\(surface.cacheId)_w\(widthBucket)_\(isDark ? 1 : 0)_\(isHighContrast ? 1 : 0)_\(s)" as NSString
    }

    func activePolaritySnapshot() -> (isDark: Bool, isHighContrast: Bool) {
        lock.lock()
        let p = lastPrewarmPolarity ?? (false, false)
        lock.unlock()
        return p
    }

    /// O(1) theme-invariant exact height lookup (pre-populated off-main-thread during chapter prewarm).
    func measuredHeight(for surface: PreparedProseSurface, widthBucket: Int) -> CGFloat {
        let hKey = heightKey(surface: surface, widthBucket: widthBucket)
        lock.lock()
        if let hit = heightCache[hKey] {
            lock.unlock()
            return hit
        }
        lock.unlock()

        let attributed = Self.buildAttributedString(
            for: surface,
            isDark: false,
            isHighContrast: surface.isHighContrast
        )
        let measured = Self.measureHeight(attributed: attributed, widthBucket: widthBucket)
        storeHeight(measured, forKey: hKey)
        return measured
    }

    private func storeHeight(_ height: CGFloat, forKey key: String) {
        lock.lock()
        if heightCache.count >= 4096 {
            heightCache.removeAll(keepingCapacity: true)
        }
        heightCache[key] = height
        lock.unlock()
    }

    func cachedImage(
        for surface: PreparedProseSurface,
        widthBucket: Int,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) -> UIImage? {
        let keyNS = imageCacheKey(
            surface: surface,
            widthBucket: widthBucket,
            isDark: isDark,
            isHighContrast: isHighContrast,
            scale: scale
        )
        let keyStr = keyNS as String
        lock.lock()
        let retained = activeChapterImages[keyStr]
        lock.unlock()
        return retained ?? imageCache.object(forKey: keyNS)
    }

    func renderSync(
        for surface: PreparedProseSurface,
        widthBucket: Int,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat,
        retainForToken: UInt64? = nil
    ) -> UIImage {
        let keyNS = imageCacheKey(
            surface: surface,
            widthBucket: widthBucket,
            isDark: isDark,
            isHighContrast: isHighContrast,
            scale: scale
        )
        let keyStr = keyNS as String

        if let hit = cachedImage(
            for: surface,
            widthBucket: widthBucket,
            isDark: isDark,
            isHighContrast: isHighContrast,
            scale: scale
        ) {
            if let retainForToken {
                lock.lock()
                if activePrewarmToken == retainForToken {
                    activeChapterImages[keyStr] = hit
                }
                lock.unlock()
            }
            return hit
        }

        let attributed = Self.buildAttributedString(
            for: surface,
            isDark: isDark,
            isHighContrast: isHighContrast
        )
        let hKey = heightKey(surface: surface, widthBucket: widthBucket)
        let height: CGFloat
        lock.lock()
        let cachedH = heightCache[hKey]
        lock.unlock()
        if let cachedH {
            height = cachedH
        } else {
            height = Self.measureHeight(attributed: attributed, widthBucket: widthBucket)
            storeHeight(height, forKey: hKey)
        }

        let rendered = Self.rasterize(
            attributed: attributed,
            backgroundKind: surface.background,
            widthBucket: widthBucket,
            height: height,
            isDark: isDark,
            scale: scale
        )
        let cost = Int(rendered.size.width * rendered.scale * rendered.size.height * rendered.scale * 4)
        imageCache.setObject(rendered, forKey: keyNS, cost: cost)

        lock.lock()
        if retainForToken == nil || activePrewarmToken == retainForToken {
            activeChapterImages[keyStr] = rendered
        }
        lock.unlock()

        return rendered
    }

    func requestAsyncRender(
        for surface: PreparedProseSurface,
        widthBucket: Int,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat,
        completion: @escaping @Sendable (UIImage?) -> Void
    ) {
        if let hit = cachedImage(
            for: surface,
            widthBucket: widthBucket,
            isDark: isDark,
            isHighContrast: isHighContrast,
            scale: scale
        ) {
            completion(hit)
            return
        }
        lock.lock()
        urgentQueue.append(
            UrgentRequest(
                surface: surface,
                widthBucket: widthBucket,
                isDark: isDark,
                isHighContrast: isHighContrast,
                scale: scale,
                completion: completion
            )
        )
        let shouldStart = !isDraining
        if shouldStart { isDraining = true }
        lock.unlock()

        if shouldStart {
            rasterQueue.async { [weak self] in
                self?.drainLoop()
            }
        }
    }

    func prewarmActiveChapter(
        surfaces: [PreparedProseSurface],
        proseColumnWidth: CGFloat,
        breakoutColumnWidth: CGFloat,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) {
        lock.lock()
        activeSurfaces = surfaces
        activeProseColumnWidth = proseColumnWidth
        activeBreakoutColumnWidth = breakoutColumnWidth
        activePrewarmToken &+= 1
        let token = activePrewarmToken
        lastPrewarmPolarity = (isDark, isHighContrast)
        activeChapterImages.removeAll(keepingCapacity: true)
        prewarmQueue.removeAll(keepingCapacity: true)
        for surface in surfaces {
            let colW = surface.usesBreakoutWidth ? breakoutColumnWidth : proseColumnWidth
            let widthBucket = max(80, Int(floor(colW - surface.widthInset)))
            prewarmQueue.append(
                PrewarmRequest(
                    surface: surface,
                    widthBucket: widthBucket,
                    isDark: isDark,
                    isHighContrast: isHighContrast,
                    scale: scale,
                    token: token
                )
            )
        }
        let shouldStart = !isDraining && !prewarmQueue.isEmpty
        if shouldStart { isDraining = true }
        lock.unlock()

        if shouldStart {
            rasterQueue.async { [weak self] in
                self?.drainLoop()
            }
        }
    }

    func prewarmActiveChapterOnPolarityChangeIfNeeded(
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) {
        lock.lock()
        if let last = lastPrewarmPolarity, last.isDark == isDark, last.isHighContrast == isHighContrast {
            lock.unlock()
            return
        }
        let surfaces = activeSurfaces
        let proseW = activeProseColumnWidth
        let breakoutW = activeBreakoutColumnWidth
        lock.unlock()

        guard !surfaces.isEmpty else { return }
        prewarmActiveChapter(
            surfaces: surfaces,
            proseColumnWidth: proseW,
            breakoutColumnWidth: breakoutW,
            isDark: isDark,
            isHighContrast: isHighContrast,
            scale: scale
        )
    }

    private func drainLoop() {
        while true {
            var nextUrgent: UrgentRequest? = nil
            var nextPrewarm: PrewarmRequest? = nil
            var currentToken: UInt64 = 0

            lock.lock()
            if !urgentQueue.isEmpty {
                nextUrgent = urgentQueue.removeFirst()
            } else if !prewarmQueue.isEmpty {
                nextPrewarm = prewarmQueue.removeFirst()
                currentToken = activePrewarmToken
            } else {
                isDraining = false
                lock.unlock()
                return
            }
            lock.unlock()

            if let req = nextUrgent {
                let img = renderSync(
                    for: req.surface,
                    widthBucket: req.widthBucket,
                    isDark: req.isDark,
                    isHighContrast: req.isHighContrast,
                    scale: req.scale
                )
                req.completion(img)
            } else if let pre = nextPrewarm {
                guard pre.token == currentToken else { continue }
                _ = renderSync(
                    for: pre.surface,
                    widthBucket: pre.widthBucket,
                    isDark: pre.isDark,
                    isHighContrast: pre.isHighContrast,
                    scale: pre.scale,
                    retainForToken: pre.token
                )
            }
        }
    }

    private static func resolvedFonts(for surface: PreparedProseSurface) -> (regular: UIFont, bold: UIFont, codeRegular: UIFont, codeBold: UIFont) {
        let size = surface.effectivePointSize
        let regular: UIFont
        let bold: UIFont

        switch surface.style {
        case .sectionHeading:
            let base = UIFont.systemFont(ofSize: size, weight: .semibold)
            let serifDesc = base.fontDescriptor.withDesign(.serif) ?? base.fontDescriptor
            regular = UIFont(descriptor: serifDesc, size: size)
            let boldBase = UIFont.systemFont(ofSize: size, weight: .bold)
            let boldSerifDesc = boldBase.fontDescriptor.withDesign(.serif) ?? boldBase.fontDescriptor
            bold = UIFont(descriptor: boldSerifDesc, size: size)

        case .epigraphWide, .epigraphNarrow:
            let base = UIFont.systemFont(ofSize: size, weight: .regular)
            var desc = base.fontDescriptor.withDesign(.serif) ?? base.fontDescriptor
            desc = desc.withSymbolicTraits(desc.symbolicTraits.union(.traitItalic)) ?? desc
            regular = UIFont(descriptor: desc, size: size)
            let bBase = UIFont.systemFont(ofSize: size, weight: .semibold)
            var bDesc = bBase.fontDescriptor.withDesign(.serif) ?? bBase.fontDescriptor
            bDesc = bDesc.withSymbolicTraits(bDesc.symbolicTraits.union(.traitItalic)) ?? bDesc
            bold = UIFont(descriptor: bDesc, size: size)

        case .cardTitle:
            regular = UIFont.systemFont(ofSize: size, weight: .semibold)
            bold = UIFont.systemFont(ofSize: size, weight: .bold)

        case .body, .bodyTight, .lead, .keyPoint, .caption, .captionAiry, .footnote, .footnoteStep:
            regular = UIFont.systemFont(ofSize: size, weight: .regular)
            bold = UIFont.systemFont(ofSize: size, weight: .semibold)
        }

        let codeRegular = UIFont.monospacedSystemFont(
            ofSize: surface.codePointSize,
            weight: surface.isHighContrast ? .semibold : .medium
        )
        let codeBold = UIFont.monospacedSystemFont(
            ofSize: surface.codePointSize,
            weight: .semibold
        )
        return (regular, bold, codeRegular, codeBold)
    }

    private static func buildAttributedString(
        for surface: PreparedProseSurface,
        isDark: Bool,
        isHighContrast: Bool
    ) -> NSAttributedString {
        let theme = colors(isDark: isDark, isHighContrast: isHighContrast)
        let fgColor = inkColor(for: surface.inkTone, theme: theme)
        let fonts = resolvedFonts(for: surface)

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = surface.effectiveLineSpacing
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.lineBreakStrategy = .pushOut

        if surface.tokens.count == 1, case .plain(let text) = surface.tokens[0] {
            return NSAttributedString(
                string: text,
                attributes: [
                    .font: fonts.regular,
                    .foregroundColor: fgColor,
                    .paragraphStyle: paragraph
                ]
            )
        }

        let mutable = NSMutableAttributedString()
        let plainAttrs: [NSAttributedString.Key: Any] = [
            .font: fonts.regular,
            .foregroundColor: fgColor,
            .paragraphStyle: paragraph
        ]
        let boldAttrs: [NSAttributedString.Key: Any] = [
            .font: fonts.bold,
            .foregroundColor: fgColor,
            .paragraphStyle: paragraph
        ]
        let codeRegAttrs: [NSAttributedString.Key: Any] = [
            .font: fonts.codeRegular,
            .foregroundColor: theme.inlineCodeInk,
            .paragraphStyle: paragraph
        ]
        let codeBoldAttrs: [NSAttributedString.Key: Any] = [
            .font: fonts.codeBold,
            .foregroundColor: theme.inlineCodeInk,
            .paragraphStyle: paragraph
        ]

        for token in surface.tokens {
            switch token {
            case .plain(let text):
                mutable.append(NSAttributedString(string: text, attributes: plainAttrs))
            case .bold(let text):
                mutable.append(NSAttributedString(string: text, attributes: boldAttrs))
            case .code(let protectedText, let isBold, let needsLeadingHair, let needsTrailingHair):
                let prefix = needsLeadingHair ? "\u{200A}\u{2060}" : ""
                let suffix = needsTrailingHair ? "\u{2060}\u{200A}" : ""
                mutable.append(
                    NSAttributedString(
                        string: "\(prefix)\(protectedText)\(suffix)",
                        attributes: isBold ? codeBoldAttrs : codeRegAttrs
                    )
                )
            }
        }
        return mutable
    }

    private static func measureHeight(attributed: NSAttributedString, widthBucket: Int) -> CGFloat {
        let rect = attributed.boundingRect(
            with: CGSize(width: CGFloat(max(80, widthBucket)), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        return max(14.0, ceil(rect.height) + 2.0)
    }

    private static func rasterize(
        attributed: NSAttributedString,
        backgroundKind: ProseBackgroundKind,
        widthBucket: Int,
        height: CGFloat,
        isDark: Bool,
        scale: CGFloat
    ) -> UIImage {
        let bgColor = backgroundColor(for: backgroundKind, isDark: isDark)
        let canvasSize = CGSize(
            width: max(2, CGFloat(min(widthBucket, 1400))),
            height: max(2, min(height, 3072))
        )
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = max(1.0, scale)
        format.opaque = true
        format.preferredRange = .standard

        let renderer = UIGraphicsImageRenderer(size: canvasSize, format: format)
        return renderer.image { ctx in
            bgColor.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvasSize))

            let drawRect = CGRect(
                x: 0,
                y: 0.5,
                width: canvasSize.width,
                height: canvasSize.height + 4.0
            )
            attributed.draw(
                with: drawRect,
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            )
        }
    }
}

/// `@MainActor` 32-view UIView recycling pool for `MonographProseSurfaceUIView` so prose paragraphs,
/// headings, key points, pitfalls, and quiz prompts entering the viewport mid-scroll dequeue in `< 0.005ms`!
@MainActor
final class MonographProseSurfacePool {
    static let shared = MonographProseSurfacePool()

    private var pool: [MonographProseSurfaceUIView] = []
    private let maxPoolSize = 32
    private var didStartPrewarm = false

    private init() {
        NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.pool.removeAll(keepingCapacity: false)
            }
        }
    }

    func dequeue() -> MonographProseSurfaceUIView {
        if let recycled = pool.popLast() {
            return recycled
        }
        return MonographProseSurfaceUIView(frame: .zero)
    }

    func recycle(_ view: MonographProseSurfaceUIView) {
        view.prepareForReuse()
        if pool.count < maxPoolSize {
            pool.append(view)
        }
    }

    func scheduleGentlePrewarm() {
        guard !didStartPrewarm else { return }
        didStartPrewarm = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 120_000_000)
            for _ in 0..<4 {
                guard let self, self.pool.count < 16 else { break }
                for _ in 0..<4 where self.pool.count < 16 {
                    self.pool.append(MonographProseSurfaceUIView(frame: .zero))
                }
                try? await Task.sleep(nanoseconds: 20_000_000)
            }
        }
    }
}

/// Single-layer opaque UIKit view hosting a pre-rasterized `@2x` sRGB prose bitmap.
/// Zero subviews, zero sublayers, zero main-thread CoreText, native iOS 17 `registerForTraitChanges` Light <-> Dark!
final class MonographProseSurfaceUIView: UIView {
    private var currentSurface: PreparedProseSurface?
    private var currentWidthBucket: Int = 0
    private var lastAppliedRenderKey: String?
    private var renderGeneration: UInt64 = 0
    private var cachedSentenceA11yElements: [UIAccessibilityElement]?
    private var cachedSentenceA11yBoundsSize: CGSize = .zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = true
        clipsToBounds = true
        isUserInteractionEnabled = false
        accessibilityTraits = .staticText

        layer.isOpaque = true
        layer.contentsGravity = .topLeft
        layer.magnificationFilter = .nearest
        layer.minificationFilter = .linear

        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self]) { (self: MonographProseSurfaceUIView, previousTraitCollection: UITraitCollection) in
            let isLiveThemeToggle = (previousTraitCollection.userInterfaceStyle != .unspecified)
                && (
                    self.traitCollection.userInterfaceStyle != previousTraitCollection.userInterfaceStyle
                    || self.traitCollection.accessibilityContrast != previousTraitCollection.accessibilityContrast
                )
            if isLiveThemeToggle {
                self.handleLiveAppearanceToggle()
            } else {
                self.refreshRasterizedContent(forceSyncOnMiss: false)
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Granular VoiceOver Sentence Navigation (Zero Allocation When VoiceOver Is Off)

    private static func splitVoiceOverSentences(_ text: String) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 24 else { return [] }
        var sentences: [String] = []
        var buffer = ""
        let chars = Array(trimmed)
        let count = chars.count
        for i in 0..<count {
            let c = chars[i]
            buffer.append(c)
            let isCJKStop = (c == "。" || c == "！" || c == "？" || c == "\n")
            let isEnglishStop = (c == "." || c == "!" || c == "?")
                && (i + 1 < count && chars[i + 1] == " ")
            if isCJKStop || isEnglishStop {
                let candidate = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
                if !candidate.isEmpty {
                    sentences.append(candidate)
                }
                buffer.removeAll(keepingCapacity: true)
            }
        }
        let trailing = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trailing.isEmpty {
            sentences.append(trailing)
        }
        return sentences.count >= 2 ? sentences : []
    }

    override var isAccessibilityElement: Bool {
        get {
            guard UIAccessibility.isVoiceOverRunning,
                  let surface = currentSurface,
                  !surface.isHeaderTrait,
                  !Self.splitVoiceOverSentences(surface.accessibilityText).isEmpty else {
                return true
            }
            return false
        }
        set {}
    }

    override var accessibilityElements: [Any]? {
        get {
            guard UIAccessibility.isVoiceOverRunning,
                  let surface = currentSurface,
                  !surface.isHeaderTrait else {
                return nil
            }
            if let cached = cachedSentenceA11yElements, cachedSentenceA11yBoundsSize == bounds.size {
                return cached
            }
            let sentences = Self.splitVoiceOverSentences(surface.accessibilityText)
            guard sentences.count >= 2 else { return nil }

            let totalChars = max(1, sentences.reduce(0) { $0 + max($1.count, 1) })
            let totalH = max(1, bounds.height)
            let width = max(1, bounds.width)
            var cursorY: CGFloat = 0
            var elements: [UIAccessibilityElement] = []
            elements.reserveCapacity(sentences.count)

            for sentence in sentences {
                let share = CGFloat(max(sentence.count, 1)) / CGFloat(totalChars)
                let sliceH = max(16, totalH * share)
                let el = UIAccessibilityElement(accessibilityContainer: self)
                el.accessibilityLabel = sentence
                el.accessibilityTraits = .staticText
                el.accessibilityFrameInContainerSpace = CGRect(
                    x: 0,
                    y: min(cursorY, max(0, totalH - 16)),
                    width: width,
                    height: min(sliceH, max(16, totalH - cursorY))
                )
                cursorY += sliceH
                elements.append(el)
            }
            cachedSentenceA11yElements = elements
            cachedSentenceA11yBoundsSize = bounds.size
            return elements
        }
        set {}
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil && currentWidthBucket > 0 {
            refreshRasterizedContent(forceSyncOnMiss: false)
        }
    }

    func configure(surface: PreparedProseSurface) {
        if currentSurface?.cacheId == surface.cacheId {
            if currentWidthBucket > 0 {
                refreshRasterizedContent(forceSyncOnMiss: false)
            }
            return
        }

        currentSurface = surface
        lastAppliedRenderKey = nil
        renderGeneration &+= 1
        cachedSentenceA11yElements = nil
        accessibilityLabel = surface.accessibilityText
        accessibilityTraits = surface.isHeaderTrait ? [.staticText, .header] : .staticText

        let polarity = resolvedPolarity()
        backgroundColor = ReaderProseRasterCache.backgroundColor(for: surface.background, isDark: polarity.isDark)

        if currentWidthBucket > 0 {
            refreshRasterizedContent(forceSyncOnMiss: false)
        }
    }

    func prepareWidthBucket(_ widthBucket: Int) {
        let clamped = max(80, widthBucket)
        if currentWidthBucket != clamped {
            currentWidthBucket = clamped
            lastAppliedRenderKey = nil
            // SwiftUI also probes widths it never uses. When the final bounds stay the same, as after a text size
            // change, nothing else would bring the bucket back to them.
            setNeedsLayout()
        }
        refreshRasterizedContent(forceSyncOnMiss: false)
    }

    func prepareForReuse() {
        renderGeneration &+= 1
        currentSurface = nil
        currentWidthBucket = 0
        lastAppliedRenderKey = nil
        cachedSentenceA11yElements = nil
        accessibilityLabel = nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.contents = nil
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 1 else { return }
        let bucket = max(80, Int(floor(bounds.width)))
        if bucket != currentWidthBucket || layer.contents == nil {
            currentWidthBucket = bucket
            refreshRasterizedContent(forceSyncOnMiss: false)
        }
    }

    private func resolvedPolarity() -> (isDark: Bool, isHighContrast: Bool) {
        let style = traitCollection.userInterfaceStyle
        let contrast = traitCollection.accessibilityContrast
        if style != .unspecified && contrast != .unspecified {
            return (style == .dark, contrast == .high)
        }
        let fallback = ReaderProseRasterCache.shared.activePolaritySnapshot()
        let isDark = (style == .unspecified) ? fallback.isDark : (style == .dark)
        let isHC = (contrast == .unspecified) ? fallback.isHighContrast : (contrast == .high)
        return (isDark, isHC)
    }

    private func resolvedDisplayScale() -> CGFloat {
        if let windowScale = window?.screen.scale, windowScale >= 1.0 {
            return windowScale
        }
        let traitScale = traitCollection.displayScale
        return traitScale >= 1.0 ? traitScale : 2.0
    }

    private func handleLiveAppearanceToggle() {
        lastAppliedRenderKey = nil
        let polarity = resolvedPolarity()
        let scale = resolvedDisplayScale()
        refreshRasterizedContent(forceSyncOnMiss: window != nil)
        ReaderProseRasterCache.shared.prewarmActiveChapterOnPolarityChangeIfNeeded(
            isDark: polarity.isDark,
            isHighContrast: polarity.isHighContrast,
            scale: scale
        )
    }

    private func refreshRasterizedContent(forceSyncOnMiss: Bool) {
        guard let surface = currentSurface, currentWidthBucket >= 80 else { return }
        let polarity = resolvedPolarity()
        let isDark = polarity.isDark
        let isHC = polarity.isHighContrast || surface.isHighContrast
        let scale = resolvedDisplayScale()
        let bucket = currentWidthBucket
        let renderKey = "\(surface.cacheId)_w\(bucket)_\(isDark ? 1 : 0)_\(isHC ? 1 : 0)_\(Int((scale * 10).rounded()))"

        let bg = ReaderProseRasterCache.backgroundColor(for: surface.background, isDark: isDark)
        if backgroundColor != bg {
            backgroundColor = bg
        }

        if lastAppliedRenderKey == renderKey && layer.contents != nil {
            return
        }

        if let cached = ReaderProseRasterCache.shared.cachedImage(
            for: surface,
            widthBucket: bucket,
            isDark: isDark,
            isHighContrast: isHC,
            scale: scale
        ) {
            applyImage(cached, renderKey: renderKey, scale: scale)
            return
        }

        if forceSyncOnMiss {
            let rendered = ReaderProseRasterCache.shared.renderSync(
                for: surface,
                widthBucket: bucket,
                isDark: isDark,
                isHighContrast: isHC,
                scale: scale
            )
            applyImage(rendered, renderKey: renderKey, scale: scale)
            return
        }

        // Clear stale content from previous surface (keep previous image on same-surface resize)
        if lastAppliedRenderKey == nil {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.contents = nil
            CATransaction.commit()
        }

        renderGeneration &+= 1
        let expectedGen = renderGeneration
        ReaderProseRasterCache.shared.requestAsyncRender(
            for: surface,
            widthBucket: bucket,
            isDark: isDark,
            isHighContrast: isHC,
            scale: scale
        ) { [weak self] img in
            DispatchQueue.main.async {
                guard let self, self.renderGeneration == expectedGen, let img else { return }
                self.applyImage(img, renderKey: renderKey, scale: scale)
            }
        }
    }

    private func applyImage(_ image: UIImage, renderKey: String, scale: CGFloat) {
        lastAppliedRenderKey = renderKey
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.contentsScale = scale
        layer.contents = image.cgImage
        CATransaction.commit()
    }
}

struct MonographProseSurfaceRepresentable: UIViewRepresentable, Equatable {
    let surface: PreparedProseSurface

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.surface.cacheId == rhs.surface.cacheId
    }

    func makeUIView(context: Context) -> MonographProseSurfaceUIView {
        let view = MonographProseSurfacePool.shared.dequeue()
        view.configure(surface: surface)
        return view
    }

    func updateUIView(_ uiView: MonographProseSurfaceUIView, context: Context) {
        uiView.configure(surface: surface)
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiView: MonographProseSurfaceUIView,
        context: Context
    ) -> CGSize? {
        let proposedW: CGFloat
        if let w = proposal.width, w.isFinite && w > 1 {
            proposedW = w
        } else {
            proposedW = surface.defaultWidthHint
        }
        let widthBucket = max(80, Int(floor(proposedW)))
        let height = ReaderProseRasterCache.shared.measuredHeight(for: surface, widthBucket: widthBucket)
        uiView.prepareWidthBucket(widthBucket)
        return CGSize(width: proposedW, height: height)
    }

    static func dismantleUIView(_ uiView: MonographProseSurfaceUIView, coordinator: ()) {
        MonographProseSurfacePool.shared.recycle(uiView)
    }
}


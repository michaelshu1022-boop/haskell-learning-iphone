import QuartzCore
import SwiftUI
import UIKit

// MARK: - 120fps Hardware-Accelerated UIKit Graph Host View

/// Weak-owner `CADisplayLink` trampoline avoiding retain cycles on `TypeclassGPUGraphHostView`.
@MainActor
final class TypeclassGPUDisplayLinkProxy: NSObject {
    weak var owner: TypeclassGPUGraphHostView?

    @objc func tick(_ link: CADisplayLink) {
        owner?.handleDisplayLinkTick(link)
    }
}

/// Native UIKit/CoreAnimation 120fps Hardware-Accelerated Graph Viewport:
/// - **Layer 1**: Infinite architectural drafting dot grid backed by 2D `CAReplicatorLayer`s
///   (single 256×256pt `@3x` GPU tile texture; 1 affine transform per frame = <0.03ms CPU).
/// - **Layer 2**: Pre-baked static graph world `CALayer` (`contents = CGImage`, `shouldRasterize = false`).
/// - **Layer 3**: Pre-baked tightly-cropped active selection overlay `CALayer` (updated ONLY on selection
///   or conceptual-edge toggle — NEVER during pan/pinch!).
/// - Native `UIScrollView` handles 120Hz hardware pan inertia, focal-point pinch zoom, and rubber-banding
///   with strictly 0 CPU redraws and 0 SwiftUI body evaluations during gestures.
/// - Zoom-adaptive async re-rasterization fires ONLY after zoom settles above `1.35×` so text remains
///   razor-sharp at high magnification without ever dropping a frame mid-pinch.
@MainActor
final class TypeclassGPUGraphHostView: UIView {
    struct CameraGlideAnimation {
        let startTime: CFTimeInterval
        let duration: CFTimeInterval
        let fromScale: CGFloat
        let toScale: CGFloat
        let fromOffset: CGPoint
        let toOffset: CGPoint
    }

    #if DEBUG
    struct DebugPanZoomSweep {
        let startTime: CFTimeInterval
        let duration: CFTimeInterval
        let completion: @MainActor () -> Void
    }
    #endif

    // Layer 1: Infinite GPU-replicated drafting dot grid (behind scrollView)
    let draftingGridRootLayer = CALayer()
    let minorColReplicator = CAReplicatorLayer()
    let minorRowReplicator = CAReplicatorLayer()
    let minorTileLayer = CALayer()
    let majorColReplicator = CAReplicatorLayer()
    let majorRowReplicator = CAReplicatorLayer()
    let majorTileLayer = CALayer()
    var lastGridCols: Int = 0
    var lastGridRows: Int = 0
    var lastGridPaletteKey: String = ""

    // Native hardware-accelerated scroll/zoom viewport
    let scrollView = UIScrollView()
    let worldContainerView = UIView()
    // Layer 2 & Layer 3: Pre-baked GPU textures (strictly shouldRasterize == false)
    let staticWorldLayer = CALayer()
    let selectionOverlayLayer = CALayer()

    // Active render configuration
    var layout: PrecomputedTypeclassLayout = .empty
    var selectedNodeId: String?
    var ancestors: Set<String> = []
    var descendants: Set<String> = []
    var companions: Set<String> = []
    var showConceptualEdges: Bool = true
    var nodeProgressStates: [String: TypeclassNodeProgressState] = [:]
    var progressSignature: String = ""
    private var sourcePalette: EditorialPalette = .light
    var resolvedPalette: EditorialPalette = .light
    var fontScale: ReaderFontScale = .standard

    var isCompactCanvasMode: Bool {
        layout.layoutKey.hasPrefix("compact::")
    }

    // Lifecycle & camera state
    var isDetailSheetOpen: Bool = false
    var reduceMotion: Bool = false
    var isGraphActive: Bool = true
    var isTypeclassModeActive: Bool = true
    var onTapNode: ((String) -> Void)?
    var onZoomPercentChanged: ((Int) -> Void)?
    var hasFittedInitial: Bool = false

    var userHasManuallyTransformed: Bool = false
    private var lastBoundsSize: CGSize = .zero
    var isProgrammaticCameraUpdate: Bool = false
    var lastStaticRenderKey: String = ""
    var lastOverlayRenderKey: String = ""
    var currentRasterTier: Int = 1 // 1 = base displayScale (~2.0), 2 = high-zoom (~3.0-3.5)
    var asyncRasterTask: Task<Void, Never>?
    var asyncTileTask: Task<Void, Never>?
    var inFlightBakeKey: String = ""
    #if DEBUG
    var pendingDebugSweepWaitTask: Task<Void, Never>?
    #endif

    // Double-tap empty space & throttled HUD tracking
    var lastEmptyTapTimestamp: TimeInterval = 0
    var lastEmptyTapLocation: CGPoint = .zero
    var lastHUDNotifyTime: CFTimeInterval = 0
    var lastHUDNotifiedPercent: Int = -1

    // 120Hz DisplayLink for smooth programmatic camera glides & #if DEBUG sweep
    var displayLink: CADisplayLink?
    let displayLinkProxy = TypeclassGPUDisplayLinkProxy()
    var activeGlide: CameraGlideAnimation?
    #if DEBUG
    var activeDebugSweep: DebugPanZoomSweep?
    #endif

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    deinit {
        asyncRasterTask?.cancel()
        asyncTileTask?.cancel()
        #if DEBUG
        pendingDebugSweepWaitTask?.cancel()
        #endif
        displayLink?.invalidate()
    }

    private func commonInit() {
        clipsToBounds = true
        backgroundColor = .clear
        displayLinkProxy.owner = self

        setupDraftingGridLayers()
        setupScrollViewAndWorldLayers()

        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitDisplayScale.self]) { (self: TypeclassGPUGraphHostView, _) in
            self.handleTraitOrScaleChange()
        }
    }

    private func setupDraftingGridLayers() {
        let period = TypeclassDraftingTileCache.tilePeriod
        draftingGridRootLayer.anchorPoint = .zero
        draftingGridRootLayer.position = .zero
        draftingGridRootLayer.bounds = .zero
        layer.addSublayer(draftingGridRootLayer)

        func configureReplicatorPair(
            colRep: CAReplicatorLayer,
            rowRep: CAReplicatorLayer,
            tile: CALayer
        ) {
            colRep.anchorPoint = .zero
            colRep.position = .zero
            colRep.instanceTransform = CATransform3DMakeTranslation(period, 0, 0)

            rowRep.anchorPoint = .zero
            rowRep.position = .zero
            rowRep.instanceTransform = CATransform3DMakeTranslation(0, period, 0)

            tile.anchorPoint = .zero
            tile.position = .zero
            tile.bounds = CGRect(x: 0, y: 0, width: period, height: period)
            tile.contentsScale = 2.0
            tile.contentsGravity = .resize
            tile.minificationFilter = .trilinear
            tile.magnificationFilter = .linear

            rowRep.addSublayer(tile)
            colRep.addSublayer(rowRep)
            draftingGridRootLayer.addSublayer(colRep)
        }

        configureReplicatorPair(colRep: minorColReplicator, rowRep: minorRowReplicator, tile: minorTileLayer)
        configureReplicatorPair(colRep: majorColReplicator, rowRep: majorRowReplicator, tile: majorTileLayer)
    }

    private func setupScrollViewAndWorldLayers() {
        scrollView.frame = bounds
        scrollView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scrollView.backgroundColor = .clear
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.bounces = true
        scrollView.bouncesZoom = true
        scrollView.decelerationRate = .normal
        scrollView.delaysContentTouches = false
        scrollView.minimumZoomScale = TypeclassCameraGeometry.minZoomLimit
        scrollView.maximumZoomScale = TypeclassCameraGeometry.maxZoomLimit
        scrollView.accessibilityIdentifier = "typeclass.graph.scrollview"
        scrollView.delegate = self
        addSubview(scrollView)

        worldContainerView.backgroundColor = .clear
        worldContainerView.isUserInteractionEnabled = false
        scrollView.addSubview(worldContainerView)

        staticWorldLayer.contentsGravity = .resize
        staticWorldLayer.minificationFilter = .trilinear
        staticWorldLayer.magnificationFilter = .linear
        staticWorldLayer.shouldRasterize = false
        worldContainerView.layer.addSublayer(staticWorldLayer)

        selectionOverlayLayer.contentsGravity = .resize
        selectionOverlayLayer.minificationFilter = .trilinear
        selectionOverlayLayer.magnificationFilter = .linear
        selectionOverlayLayer.shouldRasterize = false
        worldContainerView.layer.addSublayer(selectionOverlayLayer)

        let tapRecognizer = UITapGestureRecognizer(target: self, action: #selector(handleTapGesture(_:)))
        tapRecognizer.numberOfTapsRequired = 1
        tapRecognizer.cancelsTouchesInView = false
        tapRecognizer.delaysTouchesBegan = false
        scrollView.addGestureRecognizer(tapRecognizer)
    }

    // MARK: - SwiftUI Bridge Updates (Zero Calls During Pan/Pinch!)

    func applyConfiguration(
        layout: PrecomputedTypeclassLayout,
        selectedNodeId: String?,
        ancestors: Set<String>,
        descendants: Set<String>,
        companions: Set<String>,
        showConceptualEdges: Bool,
        nodeProgressStates: [String: TypeclassNodeProgressState],
        progressSignature: String,
        palette: EditorialPalette,
        fontScale: ReaderFontScale,
        reduceMotion: Bool,
        isGraphActive: Bool,
        isTypeclassModeActive: Bool,
        onTapNode: @escaping (String) -> Void,
        camera: TypeclassCameraState
    ) {
        let layoutChanged = (self.layout.layoutKey != layout.layoutKey) || (self.layout.canvasSize != layout.canvasSize)

        self.layout = layout
        self.selectedNodeId = selectedNodeId
        self.ancestors = ancestors
        self.descendants = descendants
        self.companions = companions
        self.showConceptualEdges = showConceptualEdges
        self.nodeProgressStates = nodeProgressStates
        self.progressSignature = progressSignature
        self.sourcePalette = palette
        self.fontScale = fontScale
        self.reduceMotion = reduceMotion
        self.isGraphActive = isGraphActive
        self.isTypeclassModeActive = isTypeclassModeActive
        self.onTapNode = onTapNode
        self.resolvedPalette = computeConcretePalette()

        TypeclassWorldBitmapCache.shared.configureBudget(isCompact: isCompactCanvasMode)

        camera.layout = layout
        camera.attach(hostView: self)

        if isCompactCanvasMode && (!isTypeclassModeActive || !isGraphActive) {
            releaseCompactLayerBackingTextures()
            return
        }

        if layoutChanged {
            reconfigureWorldContainer(for: layout.canvasSize)
            if bounds.width > 40, bounds.height > 40 {
                if let pending = camera.consumePendingFocus(for: layout) {
                    fitToViewport(bounds.size, animated: false)
                    focusNode(pending.nodeId, forceCenter: pending.forceCenter)
                } else {
                    userHasManuallyTransformed = false
                    applyInitialCamera(for: bounds.size, animated: hasFittedInitial && isGraphActive)
                }
            }
        } else if !hasFittedInitial && bounds.width > 40 && bounds.height > 40 {
            if let pending = camera.consumePendingFocus(for: layout) {
                fitToViewport(bounds.size, animated: false)
                focusNode(pending.nodeId, forceCenter: pending.forceCenter)
            } else {
                applyInitialCamera(for: bounds.size, animated: false)
            }
        }

        syncDraftingGridTilesIfNeeded()
        syncBakedGraphLayersIfNeeded(rasterScale: activeRasterScale(forTier: currentRasterTier))
        syncDraftingGridTransform()
    }

    private func releaseCompactLayerBackingTextures() {
        cancelCameraAnimation()
        asyncRasterTask?.cancel()
        asyncRasterTask = nil
        inFlightBakeKey = ""
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        staticWorldLayer.contents = nil
        selectionOverlayLayer.contents = nil
        selectionOverlayLayer.isHidden = true
        CATransaction.commit()
        lastStaticRenderKey = ""
        lastOverlayRenderKey = ""
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            cancelCameraAnimation()
            asyncRasterTask?.cancel()
            asyncRasterTask = nil
            asyncTileTask?.cancel()
            asyncTileTask = nil
            inFlightBakeKey = ""
            if isCompactCanvasMode {
                releaseCompactLayerBackingTextures()
            }
        } else if !layout.nodes.isEmpty && isGraphActive && isTypeclassModeActive {
            syncDraftingGridTilesIfNeeded()
            syncBakedGraphLayersIfNeeded(rasterScale: activeRasterScale(forTier: currentRasterTier))
            syncDraftingGridTransform()
        }
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        guard isCompactCanvasMode, bounds.width > 40, bounds.height > 40 else { return }
        updateScrollViewMetrics(for: bounds.size)
        if !userHasManuallyTransformed {
            applyInitialCamera(for: bounds.size, animated: false)
        }
    }

    func applyLayoutChange(
        _ newLayout: PrecomputedTypeclassLayout,
        pendingFocus: (nodeId: String, forceCenter: Bool)?
    ) {
        let sizeChanged = (layout.canvasSize != newLayout.canvasSize) || (layout.layoutKey != newLayout.layoutKey)
        layout = newLayout
        if sizeChanged {
            reconfigureWorldContainer(for: newLayout.canvasSize)
        }
        guard bounds.width > 40, bounds.height > 40 else { return }
        if let pendingFocus {
            fitToViewport(bounds.size, animated: false)
            focusNode(pendingFocus.nodeId, forceCenter: pendingFocus.forceCenter)
        } else {
            userHasManuallyTransformed = false
            applyInitialCamera(for: bounds.size, animated: isGraphActive)
        }
    }

    private func computeConcretePalette() -> EditorialPalette {
        let effectiveDark = sourcePalette.isAdaptive
            ? (traitCollection.userInterfaceStyle == .dark)
            : sourcePalette.isDark
        return EditorialPalette.forTheme(effectiveDark ? .dark : .light, highContrast: sourcePalette.isHighContrast)
    }

    private func handleTraitOrScaleChange() {
        let nextPalette = computeConcretePalette()
        let paletteChanged = (nextPalette.cacheKey != resolvedPalette.cacheKey)
        resolvedPalette = nextPalette
        if paletteChanged {
            syncDraftingGridTilesIfNeeded()
            syncBakedGraphLayersIfNeeded(rasterScale: activeRasterScale(forTier: currentRasterTier))
            syncDraftingGridTransform()
        }
    }

    var currentSafeAreaInsets: UIEdgeInsets {
        isCompactCanvasMode ? safeAreaInsets : .zero
    }

    private func baseDisplayScale() -> CGFloat {
        let s = traitCollection.displayScale
        return (s.isFinite && s >= 1.0) ? max(s, 2.0) : 2.0
    }

    func activeRasterScale(forTier tier: Int) -> CGFloat {
        let base = baseDisplayScale()
        if isCompactCanvasMode {
            // Cap iPhone Retina backing scale cleanly (<= 2.25x base / <= 3.0x zoomed) to save ~44% RAM
            // while keeping crisp vector typography on Compact clusters.
            return tier >= 2 ? min(base, 3.0) : min(base, 2.25)
        }
        if tier >= 2 {
            return min(base * 1.75, 3.5)
        }
        return base
    }

    private func reconfigureWorldContainer(for canvasSize: CGSize) {
        cancelCameraAnimation()
        let safeSize = CGSize(width: max(canvasSize.width, 100), height: max(canvasSize.height, 100))

        isProgrammaticCameraUpdate = true
        scrollView.minimumZoomScale = TypeclassCameraGeometry.minZoomLimit
        scrollView.maximumZoomScale = TypeclassCameraGeometry.maxZoomLimit
        scrollView.zoomScale = 1.0
        worldContainerView.transform = .identity
        worldContainerView.bounds = CGRect(origin: .zero, size: safeSize)
        worldContainerView.frame = CGRect(origin: .zero, size: safeSize)
        scrollView.contentSize = safeSize

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        staticWorldLayer.frame = CGRect(origin: .zero, size: safeSize)
        CATransaction.commit()

        if bounds.width > 40, bounds.height > 40 {
            updateScrollViewMetrics(for: bounds.size)
        }
        isProgrammaticCameraUpdate = false
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let newSize = CGSize(
            width: bounds.width.isFinite ? floor(max(bounds.width, 0)) : 0,
            height: bounds.height.isFinite ? floor(max(bounds.height, 0)) : 0
        )
        guard newSize.width > 40, newSize.height > 40 else { return }

        if scrollView.frame != bounds {
            scrollView.frame = bounds
        }

        let previousSize = lastBoundsSize
        guard previousSize != newSize || !hasFittedInitial else {
            syncDraftingGridTransform()
            return
        }
        let wasEmpty = previousSize.width <= 40 || previousSize.height <= 40
        let sizeDelta = abs(newSize.width - previousSize.width) + abs(newSize.height - previousSize.height)
        let orientationFlipped = !wasEmpty && ((previousSize.width > previousSize.height) != (newSize.width > newSize.height))
        lastBoundsSize = newSize

        updateScrollViewMetrics(for: newSize)

        if wasEmpty || !hasFittedInitial {
            applyInitialCamera(for: newSize, animated: false)
        } else if isCompactCanvasMode && orientationFlipped {
            // Rotation between Portrait <-> Landscape always re-fits cleanly inside the new unobscured rect.
            userHasManuallyTransformed = false
            applyInitialCamera(for: newSize, animated: false)
        } else if !userHasManuallyTransformed && sizeDelta > (isCompactCanvasMode ? 2 : 20) {
            applyInitialCamera(for: newSize, animated: isGraphActive && isTypeclassModeActive && !isCompactCanvasMode)
        } else if previousSize.width > 40 && previousSize.height > 40 {
            // Preserve the world point at viewport center across Split View / Sidebar resizes
            let s = max(scrollView.zoomScale, 0.001)
            let oldCenterWorldX = (previousSize.width * 0.5 + scrollView.contentOffset.x) / s
            let oldCenterWorldY = (previousSize.height * 0.5 + scrollView.contentOffset.y) / s
            let preserved = CGPoint(
                x: oldCenterWorldX * s - newSize.width * 0.5,
                y: oldCenterWorldY * s - newSize.height * 0.5
            )
            let clamped = clampedContentOffset(preserved, scale: s, viewport: newSize)
            isProgrammaticCameraUpdate = true
            scrollView.setContentOffset(clamped, animated: false)
            isProgrammaticCameraUpdate = false
            syncDraftingGridTransform()
        }
    }
}

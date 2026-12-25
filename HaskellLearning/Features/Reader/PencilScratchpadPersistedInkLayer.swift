import SwiftUI
import UIKit

// MARK: - Pure UIKit 120Hz Viewport-Culled Persisted Ink Layer (Cached Document-Space CGPaths, Zero Scroll Alloc)

private struct ReaderInkStrokeCacheKey: Hashable {
    let id: UUID
    let pointCount: Int
}

private struct ReaderCGPressureWidthBucket {
    let path: CGPath
    let lineWidth: CGFloat
}

private enum ReaderCachedCGStrokeGeometry {
    case empty
    case singleDot(CGRect)
    case uniform(path: CGPath, lineWidth: CGFloat)
    case pressureBuckets([ReaderCGPressureWidthBucket])
}

/// Non-observable cache holding precomputed document-space immutable `CGPath`s keyed by
/// `(stroke.id, stroke.points.count)` so 120Hz CoreGraphics scrolling allocates 0 paths per frame.
@MainActor
private final class ReaderInkCGPathCache {
    private var entries: [ReaderInkStrokeCacheKey: ReaderCachedCGStrokeGeometry] = [:]
    private var lastChapterId: Int = -1
    private var lastRevision: Int = -1

    func reconcileIfNeeded(chapterId: Int, revision: Int, strokes: [ReaderInkStroke]) {
        if lastChapterId != chapterId {
            entries.removeAll(keepingCapacity: true)
            lastChapterId = chapterId
            lastRevision = revision
            return
        }
        guard lastRevision != revision else { return }
        lastRevision = revision
        if entries.count > strokes.count {
            var liveKeys = Set<ReaderInkStrokeCacheKey>()
            liveKeys.reserveCapacity(strokes.count)
            for stroke in strokes {
                liveKeys.insert(ReaderInkStrokeCacheKey(id: stroke.id, pointCount: stroke.points.count))
            }
            entries = entries.filter { liveKeys.contains($0.key) }
        }
    }

    func geometry(for stroke: ReaderInkStroke) -> ReaderCachedCGStrokeGeometry {
        let key = ReaderInkStrokeCacheKey(id: stroke.id, pointCount: stroke.points.count)
        if let cached = entries[key] {
            return cached
        }
        let built = Self.buildDocumentGeometry(for: stroke)
        entries[key] = built
        return built
    }

    private static func buildDocumentGeometry(for stroke: ReaderInkStroke) -> ReaderCachedCGStrokeGeometry {
        let pts = stroke.points
        guard !pts.isEmpty else { return .empty }

        if pts.count == 1 {
            let p = CGPoint(x: pts[0].dxFromCenter, y: pts[0].contentY)
            let w = stroke.tool == .pen
                ? stroke.baseWidth * (0.68 + 0.55 * pts[0].pressure)
                : stroke.baseWidth
            let r = max(1.1, w * 0.5)
            return .singleDot(CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
        }

        if stroke.tool == .pen, let pressureBounds = pressureRangeIfNoticeable(pts) {
            return .pressureBuckets(
                buildPressureQuantizedCGPaths(
                    pts,
                    baseWidth: stroke.baseWidth,
                    minPressure: pressureBounds.min,
                    maxPressure: pressureBounds.max
                )
            )
        }

        return .uniform(
            path: buildDocumentSmoothQuadraticCGPath(pts),
            lineWidth: stroke.baseWidth
        )
    }

    private static func pressureRangeIfNoticeable(_ pts: [ReaderInkPoint]) -> (min: CGFloat, max: CGFloat)? {
        guard pts.count >= 3 else { return nil }
        var lo = pts[0].pressure
        var hi = pts[0].pressure
        for pt in pts {
            if pt.pressure < lo { lo = pt.pressure }
            if pt.pressure > hi { hi = pt.pressure }
        }
        return (hi - lo) > 0.14 ? (lo, hi) : nil
    }

    private static func buildDocumentSmoothQuadraticCGPath(_ pts: [ReaderInkPoint]) -> CGPath {
        let path = CGMutablePath()
        let first = CGPoint(x: pts[0].dxFromCenter, y: pts[0].contentY)
        path.move(to: first)

        if pts.count == 2 {
            path.addLine(to: CGPoint(x: pts[1].dxFromCenter, y: pts[1].contentY))
            return path.copy() ?? path
        }

        let second = CGPoint(x: pts[1].dxFromCenter, y: pts[1].contentY)
        path.addLine(to: CGPoint(x: (first.x + second.x) * 0.5, y: (first.y + second.y) * 0.5))

        for i in 1..<(pts.count - 1) {
            let curr = CGPoint(x: pts[i].dxFromCenter, y: pts[i].contentY)
            let next = CGPoint(x: pts[i + 1].dxFromCenter, y: pts[i + 1].contentY)
            let mid = CGPoint(x: (curr.x + next.x) * 0.5, y: (curr.y + next.y) * 0.5)
            path.addQuadCurve(to: mid, control: curr)
        }

        let last = CGPoint(x: pts[pts.count - 1].dxFromCenter, y: pts[pts.count - 1].contentY)
        path.addLine(to: last)
        return path.copy() ?? path
    }

    /// Quantizes Apple Pencil pressure-modulated pen segments into 5 immutable `CGPath` width buckets
    /// computed ONCE per stroke, reducing 100–300 per-segment draws per frame down to <= 5 cached draws.
    private static func buildPressureQuantizedCGPaths(
        _ pts: [ReaderInkPoint],
        baseWidth: CGFloat,
        minPressure: CGFloat,
        maxPressure: CGFloat
    ) -> [ReaderCGPressureWidthBucket] {
        let bucketCount = 5
        let bucketPaths = (0..<bucketCount).map { _ in CGMutablePath() }
        var bucketHasSegments = Array(repeating: false, count: bucketCount)
        var bucketLastPoints: [CGPoint?] = Array(repeating: nil, count: bucketCount)
        let span = max(maxPressure - minPressure, 0.001)
        let maxBucketIdx = bucketCount - 1

        @inline(__always)
        func bucketIndex(for pressure: CGFloat) -> Int {
            let t = (pressure - minPressure) / span
            return min(max(Int((t * CGFloat(maxBucketIdx)).rounded()), 0), maxBucketIdx)
        }

        @inline(__always)
        func appendLine(bucket: Int, from: CGPoint, to: CGPoint) {
            if bucketLastPoints[bucket] != from {
                bucketPaths[bucket].move(to: from)
            }
            bucketPaths[bucket].addLine(to: to)
            bucketLastPoints[bucket] = to
            bucketHasSegments[bucket] = true
        }

        @inline(__always)
        func appendQuad(bucket: Int, from: CGPoint, control: CGPoint, to: CGPoint) {
            if bucketLastPoints[bucket] != from {
                bucketPaths[bucket].move(to: from)
            }
            bucketPaths[bucket].addQuadCurve(to: to, control: control)
            bucketLastPoints[bucket] = to
            bucketHasSegments[bucket] = true
        }

        let p0 = CGPoint(x: pts[0].dxFromCenter, y: pts[0].contentY)
        let p1 = CGPoint(x: pts[1].dxFromCenter, y: pts[1].contentY)
        var prevMid = CGPoint(x: (p0.x + p1.x) * 0.5, y: (p0.y + p1.y) * 0.5)

        appendLine(bucket: bucketIndex(for: pts[0].pressure), from: p0, to: prevMid)

        for i in 1..<(pts.count - 1) {
            let curr = CGPoint(x: pts[i].dxFromCenter, y: pts[i].contentY)
            let next = CGPoint(x: pts[i + 1].dxFromCenter, y: pts[i + 1].contentY)
            let mid = CGPoint(x: (curr.x + next.x) * 0.5, y: (curr.y + next.y) * 0.5)
            appendQuad(bucket: bucketIndex(for: pts[i].pressure), from: prevMid, control: curr, to: mid)
            prevMid = mid
        }

        let lastPt = pts[pts.count - 1]
        let last = CGPoint(x: lastPt.dxFromCenter, y: lastPt.contentY)
        appendLine(bucket: bucketIndex(for: lastPt.pressure), from: prevMid, to: last)

        var result: [ReaderCGPressureWidthBucket] = []
        result.reserveCapacity(bucketCount)
        for idx in 0..<bucketCount where bucketHasSegments[idx] {
            let bucketPressure = minPressure + span * (CGFloat(idx) / CGFloat(maxBucketIdx))
            let width = baseWidth * (0.62 + 0.68 * bucketPressure)
            let frozen = bucketPaths[idx].copy() ?? bucketPaths[idx]
            result.append(ReaderCGPressureWidthBucket(path: frozen, lineWidth: width))
        }
        return result
    }
}

/// Pure UIKit CoreGraphics persisted ink view driven imperatively at 120Hz via `ReaderInkScrollBridge`.
/// Guarantees strictly ZERO SwiftUI `body` evaluations while scrolling even on heavily doodled chapters!
public final class ReaderPersistedInkUIView: UIView {
    private let pathCache = ReaderInkCGPathCache()
    private var strokes: [ReaderInkStroke] = []
    private var chapterId: Int = 0
    private var renderRevision: Int = -1
    private var isInkHidden: Bool = false
    private var currentOffsetY: CGFloat = 0

    private weak var boundScrollBridge: ReaderInkScrollBridge?
    private var scrollListenerToken: UUID?

    // Static precomputed CGColors for curated presets (zero Color->UIColor bridging per stroke at 120Hz)
    private static let blackPenLight = UIColor(red: 0x18 / 255.0, green: 0x1B / 255.0, blue: 0x22 / 255.0, alpha: 0.92).cgColor
    private static let blackPenDark = UIColor(red: 0xF0 / 255.0, green: 0xF2 / 255.0, blue: 0xF7 / 255.0, alpha: 0.92).cgColor
    private static let blackHighlighterLight = UIColor(red: 0x18 / 255.0, green: 0x1B / 255.0, blue: 0x22 / 255.0, alpha: 0.18).cgColor
    private static let blackHighlighterDark = UIColor(red: 0xF0 / 255.0, green: 0xF2 / 255.0, blue: 0xF7 / 255.0, alpha: 0.24).cgColor
    private static let redPenLight = UIColor(red: 0xC8 / 255.0, green: 0x37 / 255.0, blue: 0x37 / 255.0, alpha: 0.95).cgColor
    private static let redPenDark = UIColor(red: 0xF0 / 255.0, green: 0x68 / 255.0, blue: 0x68 / 255.0, alpha: 0.95).cgColor
    private static let redHighlighterLight = UIColor(red: 0xC8 / 255.0, green: 0x37 / 255.0, blue: 0x37 / 255.0, alpha: 0.24).cgColor
    private static let redHighlighterDark = UIColor(red: 0xF0 / 255.0, green: 0x68 / 255.0, blue: 0x68 / 255.0, alpha: 0.26).cgColor

    public override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        contentMode = .redraw
        clearsContextBeforeDrawing = true
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: ReaderPersistedInkUIView, _) in
            if !self.strokes.isEmpty && !self.isInkHidden {
                self.setNeedsDisplay()
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func bind(scrollBridge: ReaderInkScrollBridge) {
        if boundScrollBridge === scrollBridge, scrollListenerToken != nil {
            if currentOffsetY != scrollBridge.contentOffsetY {
                handleImperativeScroll(offsetY: scrollBridge.contentOffsetY)
            }
            return
        }
        detachScrollListener()
        boundScrollBridge = scrollBridge
        currentOffsetY = scrollBridge.contentOffsetY
        scrollListenerToken = scrollBridge.addImperativeScrollListener { [weak self] offsetY, _, _ in
            self?.handleImperativeScroll(offsetY: offsetY)
        }
    }

    func detachScrollListener() {
        if let token = scrollListenerToken, let bridge = boundScrollBridge {
            bridge.removeImperativeScrollListener(token)
        }
        scrollListenerToken = nil
        boundScrollBridge = nil
    }

    func updateContent(
        chapterId: Int,
        revision: Int,
        strokes: [ReaderInkStroke],
        isInkHidden: Bool
    ) {
        let changed = self.chapterId != chapterId
            || self.renderRevision != revision
            || self.isInkHidden != isInkHidden
        guard changed else { return }

        self.chapterId = chapterId
        self.renderRevision = revision
        self.strokes = strokes
        self.isInkHidden = isInkHidden
        pathCache.reconcileIfNeeded(chapterId: chapterId, revision: revision, strokes: strokes)
        setNeedsDisplay()
    }

    private func handleImperativeScroll(offsetY: CGFloat) {
        guard currentOffsetY != offsetY else { return }
        currentOffsetY = offsetY
        guard !strokes.isEmpty && !isInkHidden else { return }
        setNeedsDisplay()
    }

    public override func draw(_ rect: CGRect) {
        guard !isInkHidden, !strokes.isEmpty, let ctx = UIGraphicsGetCurrentContext() else { return }

        let scrollY = currentOffsetY
        let minVisibleY = scrollY - 100
        let maxVisibleY = scrollY + bounds.height + 100
        let centerX = bounds.width * 0.5

        ctx.saveGState()
        ctx.translateBy(x: centerX, y: -scrollY)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // Pass 1: Translucent highlighters underneath prose annotations
        for stroke in strokes where stroke.tool == .highlighter {
            guard stroke.maxY >= minVisibleY && stroke.minY <= maxVisibleY else { continue }
            drawCachedStroke(
                stroke,
                geometry: pathCache.geometry(for: stroke),
                in: ctx
            )
        }

        // Pass 2: Crisp pen ink on top
        for stroke in strokes where stroke.tool == .pen {
            guard stroke.maxY >= minVisibleY && stroke.minY <= maxVisibleY else { continue }
            drawCachedStroke(
                stroke,
                geometry: pathCache.geometry(for: stroke),
                in: ctx
            )
        }

        ctx.restoreGState()
    }

    private func resolvedCGColor(for stroke: ReaderInkStroke) -> CGColor {
        let isDark = traitCollection.userInterfaceStyle == .dark
        let isHighlighter = stroke.tool == .highlighter
        switch stroke.colorId {
        case .black:
            if isHighlighter {
                return isDark ? Self.blackHighlighterDark : Self.blackHighlighterLight
            }
            return isDark ? Self.blackPenDark : Self.blackPenLight
        case .red:
            if isHighlighter {
                return isDark ? Self.redHighlighterDark : Self.redHighlighterLight
            }
            return isDark ? Self.redPenDark : Self.redPenLight
        case .custom:
            let hex = stroke.customHex ?? ReaderDoodleInkColor.defaultCustomHex
            let r = CGFloat((hex >> 16) & 0xFF) / 255.0
            let g = CGFloat((hex >> 8) & 0xFF) / 255.0
            let b = CGFloat(hex & 0xFF) / 255.0
            let alpha: CGFloat = isHighlighter ? 0.26 : 0.95
            return UIColor(red: r, green: g, blue: b, alpha: alpha).cgColor
        }
    }

    private func drawCachedStroke(
        _ stroke: ReaderInkStroke,
        geometry: ReaderCachedCGStrokeGeometry,
        in ctx: CGContext
    ) {
        let cgColor = resolvedCGColor(for: stroke)
        switch geometry {
        case .empty:
            return
        case .singleDot(let dotRect):
            ctx.setFillColor(cgColor)
            ctx.fillEllipse(in: dotRect)
        case .uniform(let path, let lineWidth):
            ctx.setStrokeColor(cgColor)
            ctx.setLineWidth(lineWidth)
            ctx.addPath(path)
            ctx.strokePath()
        case .pressureBuckets(let buckets):
            ctx.setStrokeColor(cgColor)
            for bucket in buckets {
                ctx.setLineWidth(bucket.lineWidth)
                ctx.addPath(bucket.path)
                ctx.strokePath()
            }
        }
    }
}

private struct ReaderPersistedInkRepresentable: UIViewRepresentable {
    let chapterId: Int
    let revision: Int
    let strokes: [ReaderInkStroke]
    let isInkHidden: Bool
    let scrollBridge: ReaderInkScrollBridge

    func makeUIView(context: Context) -> ReaderPersistedInkUIView {
        let view = ReaderPersistedInkUIView(frame: .zero)
        view.bind(scrollBridge: scrollBridge)
        view.updateContent(
            chapterId: chapterId,
            revision: revision,
            strokes: strokes,
            isInkHidden: isInkHidden
        )
        return view
    }

    func updateUIView(_ uiView: ReaderPersistedInkUIView, context: Context) {
        uiView.bind(scrollBridge: scrollBridge)
        uiView.updateContent(
            chapterId: chapterId,
            revision: revision,
            strokes: strokes,
            isInkHidden: isInkHidden
        )
    }

    static func dismantleUIView(_ uiView: ReaderPersistedInkUIView, coordinator: ()) {
        uiView.detachScrollListener()
    }
}

/// Viewport-sized pure UIKit CoreGraphics ink layer overlaid on the Reader ScrollView with `.allowsHitTesting(false)`.
/// Short-circuits completely when empty/hidden and receives 120Hz scroll updates imperatively (0 SwiftUI body diffs!).
public struct ReaderPersistedInkLayer: View {
    public let doodleStore: ReaderDoodleStore
    public let scrollBridge: ReaderInkScrollBridge
    public let isDark: Bool

    public init(doodleStore: ReaderDoodleStore, scrollBridge: ReaderInkScrollBridge, isDark: Bool = false) {
        self.doodleStore = doodleStore
        self.scrollBridge = scrollBridge
        self.isDark = isDark
    }

    public var body: some View {
        if doodleStore.hasStrokes && !doodleStore.isInkHidden {
            ReaderPersistedInkRepresentable(
                chapterId: doodleStore.chapterId,
                revision: doodleStore.renderRevision,
                strokes: doodleStore.strokes,
                isInkHidden: doodleStore.isInkHidden,
                scrollBridge: scrollBridge
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

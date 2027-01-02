import SwiftUI

// MARK: - Lightweight Cluster & Effect Spine Topology Mini-Map (`TypeclassClusterMiniMapView`)

/// Lightweight SwiftUI `Canvas` topology thumbnail rendered inside iPhone Compact cluster cards
/// and the Effect Spine card. Plots real node positions + smooth cubic Bézier inheritance edges
/// colored by live `TypeclassNodeProgressState`, replacing verbose text counters and prose.
struct TypeclassClusterMiniMapView: View {
    @Environment(\.editorialPalette) private var palette

    let nodes: [TypeclassNode]
    let edges: [TypeclassEdge]
    let nodeProgressStates: [String: TypeclassNodeProgressState]
    let isSpine: Bool

    internal init(
        nodes: [TypeclassNode],
        edges: [TypeclassEdge],
        nodeProgressStates: [String: TypeclassNodeProgressState],
        isSpine: Bool = false
    ) {
        self.nodes = nodes
        self.edges = edges
        self.nodeProgressStates = nodeProgressStates
        self.isSpine = isSpine
    }

    private var nodeIdSet: Set<String> {
        Set(nodes.map(\.id))
    }

    private var internalEdges: [TypeclassEdge] {
        let valid = nodeIdSet
        return edges.filter { valid.contains($0.from) && valid.contains($0.to) }
    }

    var body: some View {
        let activeEdges = internalEdges
        let canvasWidth: CGFloat = isSpine ? 128 : 96
        let canvasHeight: CGFloat = isSpine ? 46 : 36

        Canvas { context, size in
            let points = projectedPoints(in: size)
            guard !points.isEmpty else { return }

            // 1. Draw superclass & conceptual edges beneath node dots
            for edge in activeEdges {
                guard let start = points[edge.from], let end = points[edge.to] else { continue }
                let path = smoothBezierPath(from: start, to: end)
                let isSuperclass = edge.relation == "superclass"
                let edgeColor = resolvedEdgeColor(
                    from: nodeProgressStates[edge.from] ?? .notStarted,
                    to: nodeProgressStates[edge.to] ?? .notStarted,
                    isSuperclass: isSuperclass
                )

                if isSuperclass {
                    context.stroke(
                        path,
                        with: .color(edgeColor),
                        style: StrokeStyle(lineWidth: isSpine ? 1.5 : 1.25, lineCap: .round)
                    )
                } else {
                    context.stroke(
                        path,
                        with: .color(edgeColor),
                        style: StrokeStyle(lineWidth: 1.0, lineCap: .round, dash: [2.5, 2.5])
                    )
                }
            }

            // 2. Draw learning-state colored node dots on top
            for node in nodes {
                guard let center = points[node.id] else { continue }
                let state = nodeProgressStates[node.id] ?? .notStarted
                drawNodeDot(in: &context, at: center, state: state)
            }
        }
        .frame(width: canvasWidth, height: canvasHeight)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(palette.codeWell.opacity(palette.isDark ? 0.72 : 0.78))
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(
                    palette.isHighContrast ? palette.structuralRule : palette.hairline,
                    lineWidth: palette.isHighContrast ? 0.9 : 0.55
                )
        )
        .accessibilityHidden(true)
    }

    // MARK: - Normalized 2D Projection & Bézier Routing

    private func projectedPoints(in size: CGSize) -> [String: CGPoint] {
        guard !nodes.isEmpty, size.width > 0, size.height > 0 else { return [:] }
        let padX: CGFloat = isSpine ? 10 : 8.5
        let padY: CGFloat = isSpine ? 8.5 : 7.5
        let usableW = max(size.width - padX * 2, 1)
        let usableH = max(size.height - padY * 2, 1)

        if nodes.count == 1, let only = nodes.first {
            return [only.id: CGPoint(x: size.width * 0.5, y: size.height * 0.5)]
        }

        let xs = nodes.map(\.x)
        let ys = nodes.map(\.y)
        let minX = xs.min() ?? 0
        let maxX = xs.max() ?? 0
        let minY = ys.min() ?? 0
        let maxY = ys.max() ?? 0
        let spanX = maxX - minX
        let spanY = maxY - minY

        // Vertical clusters & the top-down Effect Spine orient left-to-right inside horizontal cards
        let transposeToHorizontal = spanY > spanX * 1.15

        var result: [String: CGPoint] = [:]
        result.reserveCapacity(nodes.count)

        for (index, node) in nodes.enumerated() {
            let normX: CGFloat = spanX > 1 ? CGFloat((node.x - minX) / spanX) : 0.5
            let normY: CGFloat = spanY > 1
                ? CGFloat((node.y - minY) / spanY)
                : (nodes.count > 1 ? CGFloat(index) / CGFloat(nodes.count - 1) : 0.5)

            let u = transposeToHorizontal ? normY : normX
            let v = transposeToHorizontal ? normX : normY

            result[node.id] = CGPoint(
                x: padX + u * usableW,
                y: padY + v * usableH
            )
        }
        return result
    }

    private func smoothBezierPath(from start: CGPoint, to end: CGPoint) -> Path {
        var path = Path()
        path.move(to: start)
        let dx = end.x - start.x
        let dy = end.y - start.y
        if abs(dx) >= abs(dy) {
            let controlOffset = dx * 0.45
            path.addCurve(
                to: end,
                control1: CGPoint(x: start.x + controlOffset, y: start.y),
                control2: CGPoint(x: end.x - controlOffset, y: end.y)
            )
        } else {
            let controlOffset = dy * 0.45
            path.addCurve(
                to: end,
                control1: CGPoint(x: start.x, y: start.y + controlOffset),
                control2: CGPoint(x: end.x, y: end.y - controlOffset)
            )
        }
        return path
    }

    private func resolvedEdgeColor(
        from: TypeclassNodeProgressState,
        to: TypeclassNodeProgressState,
        isSuperclass: Bool
    ) -> Color {
        if !isSuperclass {
            return palette.mutedInk.opacity(palette.isDark ? 0.34 : 0.28)
        }
        let fromLearned = (from == .holeSolved || from == .chapterRead)
        let toLearned = (to == .holeSolved || to == .chapterRead)
        if fromLearned && toLearned {
            return palette.jade.opacity(palette.isDark ? 0.62 : 0.52)
        }
        if from == .todayRelevant || to == .todayRelevant {
            return palette.accent.opacity(palette.isDark ? 0.55 : 0.44)
        }
        return palette.structuralRule.opacity(palette.isDark ? 0.65 : 0.55)
    }

    private func drawNodeDot(
        in context: inout GraphicsContext,
        at center: CGPoint,
        state: TypeclassNodeProgressState
    ) {
        let baseRadius: CGFloat = isSpine ? 3.5 : 3.0

        switch state {
        case .todayRelevant:
            let haloRadius = baseRadius + 2.4
            let haloRect = CGRect(
                x: center.x - haloRadius,
                y: center.y - haloRadius,
                width: haloRadius * 2,
                height: haloRadius * 2
            )
            context.fill(Path(ellipseIn: haloRect), with: .color(palette.accent.opacity(0.24)))
            let dotRect = CGRect(
                x: center.x - baseRadius,
                y: center.y - baseRadius,
                width: baseRadius * 2,
                height: baseRadius * 2
            )
            context.fill(Path(ellipseIn: dotRect), with: .color(palette.accent))

        case .holeSolved:
            let dotRect = CGRect(
                x: center.x - baseRadius,
                y: center.y - baseRadius,
                width: baseRadius * 2,
                height: baseRadius * 2
            )
            context.fill(Path(ellipseIn: dotRect), with: .color(palette.jade))
            let ringRect = dotRect.insetBy(dx: -1.1, dy: -1.1)
            context.stroke(Path(ellipseIn: ringRect), with: .color(palette.jade.opacity(0.32)), lineWidth: 1.0)

        case .chapterRead:
            let r = baseRadius - 0.2
            let dotRect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
            context.fill(Path(ellipseIn: dotRect), with: .color(palette.jade.opacity(0.78)))

        case .dueReview:
            let haloRadius = baseRadius + 2.0
            let haloRect = CGRect(
                x: center.x - haloRadius,
                y: center.y - haloRadius,
                width: haloRadius * 2,
                height: haloRadius * 2
            )
            context.fill(Path(ellipseIn: haloRect), with: .color(palette.warn.opacity(0.24)))
            let dotRect = CGRect(
                x: center.x - baseRadius,
                y: center.y - baseRadius,
                width: baseRadius * 2,
                height: baseRadius * 2
            )
            context.fill(Path(ellipseIn: dotRect), with: .color(palette.warn))

        case .notStarted:
            let r = baseRadius - 0.4
            let dotRect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
            context.fill(Path(ellipseIn: dotRect), with: .color(palette.canvas))
            context.stroke(
                Path(ellipseIn: dotRect),
                with: .color(palette.structuralRule.opacity(palette.isDark ? 0.85 : 0.72)),
                lineWidth: 1.15
            )
        }
    }
}

// MARK: - Single Visual State Glyph / Ring (`TypeclassNodeStateRingView`)

/// Glanceable 18pt visual state indicator replacing verbose text status pills inside Compact cards.
struct TypeclassNodeStateRingView: View {
    @Environment(\.editorialPalette) private var palette

    let state: TypeclassNodeProgressState

    internal init(state: TypeclassNodeProgressState) {
        self.state = state
    }

    var body: some View {
        ZStack {
            switch state {
            case .todayRelevant:
                // Square pin — shape differs from circles/rings.
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .fill(palette.accentTint)
                    .frame(width: 16, height: 16)
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .strokeBorder(palette.accent.opacity(0.55), lineWidth: 1.2)
                    .frame(width: 16, height: 16)
                RoundedRectangle(cornerRadius: 1.2, style: .continuous)
                    .fill(palette.accent)
                    .frame(width: 7, height: 7)

            case .holeSolved:
                Circle()
                    .fill(palette.jadeTint)
                    .frame(width: 18, height: 18)
                Image(systemName: "checkmark")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(palette.jade)

            case .chapterRead:
                // Horizontal book-bar — not a round fill alone.
                Capsule(style: .continuous)
                    .fill(palette.jadeTint.opacity(0.85))
                    .frame(width: 16, height: 10)
                Capsule(style: .continuous)
                    .fill(palette.jade)
                    .frame(width: 10, height: 4)

            case .dueReview:
                // Hollow ring — outline only.
                Circle()
                    .strokeBorder(palette.warn, lineWidth: 2.0)
                    .frame(width: 15, height: 15)

            case .notStarted:
                Circle()
                    .strokeBorder(palette.structuralRule.opacity(0.55), lineWidth: 1.35)
                    .frame(width: 13, height: 13)
            }
        }
        .frame(width: 18, height: 18)
        .accessibilityHidden(true)
    }
}

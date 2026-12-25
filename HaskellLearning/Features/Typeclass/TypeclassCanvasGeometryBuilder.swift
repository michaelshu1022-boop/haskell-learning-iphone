import CoreGraphics
import SwiftUI
import UIKit

// MARK: - Static World Geometry & Per-Selection Overlay Batch Builders

extension TypeclassCanvasRenderCache {
    static func buildStaticGeometry(
        key: String,
        layout: PrecomputedTypeclassLayout,
        fontScale: ReaderFontScale
    ) -> StaticWorldGeometry {
        // 1. Precompute cluster frame, tick & 4pt-padded opaque header halo pill world paths
        let clusterTitleFont = UIFont.systemFont(ofSize: 12.5, weight: .semibold)
        let clusters: [PrecomputedClusterSpec] = layout.clusters.map { clusterItem in
            let rect = clusterItem.rect
            let corner = min(StudioRadius.lg, min(rect.width, rect.height) * 0.5)
            let framePath = Path(roundedRect: rect, cornerRadius: corner, style: .continuous)
            let tickRect = CGRect(x: rect.minX + 16.0, y: rect.minY + 15.5, width: 2.5, height: 12.0)
            let tickPath = Path(roundedRect: tickRect, cornerRadius: 1.25)
            let titlePoint = CGPoint(x: rect.minX + 25.0, y: rect.minY + 21.5)

            let measuredTitle = (clusterItem.cluster.labelZh as NSString).size(withAttributes: [.font: clusterTitleFont])
            let haloMinX = rect.minX + 12.0 // 4pt left of tick at minX + 16
            let haloMaxX = min(rect.maxX - 10.0, titlePoint.x + ceil(measuredTitle.width) + 6.0)
            let haloHeight = max(22.0, ceil(measuredTitle.height) + 8.0) // 4pt vertical padding top & bottom
            let haloMinY = max(rect.minY + 4.0, titlePoint.y - haloHeight * 0.5)
            let headerHaloRect = CGRect(
                x: haloMinX,
                y: haloMinY,
                width: max(28.0, haloMaxX - haloMinX),
                height: haloHeight
            )
            let headerHaloPath = Path(roundedRect: headerHaloRect, cornerRadius: StudioRadius.xs, style: .continuous)

            return PrecomputedClusterSpec(
                clusterId: clusterItem.cluster.id,
                labelZh: clusterItem.cluster.labelZh,
                rect: rect,
                framePath: framePath,
                tickPath: tickPath,
                titlePoint: titlePoint,
                headerHaloRect: headerHaloRect,
                headerHaloPath: headerHaloPath
            )
        }

        // 2. Corridor-aware conceptual edge routing + static world edge batches
        let routedEdgesById = buildRoutedEdges(layout: layout, clusters: clusters)

        var allSuperCurves = Path()
        var allSuperArrows = Path()
        var allSuperLabels: [EdgeLabelSpec] = []
        var allConceptCurves = Path()
        var allConceptArrows = Path()
        var allConceptLabels: [EdgeLabelSpec] = []

        for item in layout.edges {
            let geom = routedEdgesById[item.id] ?? RoutedEdgeGeometry(
                start: item.start,
                control1: item.control1,
                control2: item.control2,
                end: item.end,
                arrowTip: item.arrowTip,
                arrowLeft: item.arrowLeft,
                arrowRight: item.arrowRight,
                labelCenter: item.labelCenter
            )
            if item.isSuperclass {
                appendRoutedCurve(of: geom, to: &allSuperCurves)
                appendRoutedArrow(of: geom, to: &allSuperArrows)
                if let label = item.labelText, let pt = geom.labelCenter {
                    allSuperLabels.append(buildEdgeLabelSpec(text: label, at: pt, isHighlighted: false))
                }
            } else {
                appendRoutedCurve(of: geom, to: &allConceptCurves)
                appendRoutedArrow(of: geom, to: &allConceptArrows)
                if let label = item.labelText, let pt = geom.labelCenter {
                    allConceptLabels.append(buildEdgeLabelSpec(text: label, at: pt, isHighlighted: false))
                }
            }
        }

        // 3. Precompute all 28 node cards, halo rings, left notches & constant world-space text layouts
        let desiredTitleSize = baseTitleFontSize(for: fontScale)
        let desiredKindSize = baseKindFontSize(for: fontScale)
        let tagFontSize: CGFloat = 8.4
        let tagUnit = measureMonospacedUnit(text: "超类", weight: .semibold)
        let tagPillSize = CGSize(
            width: tagUnit.widthPerPt * tagFontSize * 1.04 + 8.5,
            height: tagUnit.heightPerPt * tagFontSize + 3.2
        )

        var nodes: [PrecomputedNodeSpec] = []
        nodes.reserveCapacity(layout.nodes.count)
        var nodesById: [String: PrecomputedNodeSpec] = [:]
        nodesById.reserveCapacity(layout.nodes.count)

        for item in layout.nodes {
            let rect = item.rect
            let cornerRadius = min(StudioRadius.sm, min(rect.width, rect.height) * 0.5)
            let cardPath = Path(roundedRect: rect, cornerRadius: cornerRadius, style: .continuous)
            let haloRect = rect.insetBy(dx: -3.6, dy: -3.6)
            let haloPath = Path(roundedRect: haloRect, cornerRadius: cornerRadius + 3.6, style: .continuous)

            let notchW: CGFloat = 3.0
            let notchH = min(rect.height * 0.52, 28.0)
            let notchRect = CGRect(
                x: rect.minX + 9.5,
                y: rect.midY - notchH * 0.5,
                width: notchW,
                height: notchH
            )
            let notchPath = Path(roundedRect: notchRect, cornerRadius: notchW * 0.5)

            let titleSemiUnit = measureMonospacedUnit(text: item.node.id, weight: .semibold)
            let titleBoldUnit = measureMonospacedUnit(text: item.node.id, weight: .bold)
            let kindUnit = measureMonospacedUnit(text: item.node.kindShort, weight: .medium)

            func makeTextLayout(
                hasNotch: Bool,
                includeTag: Bool,
                titleUnit: (widthPerPt: CGFloat, heightPerPt: CGFloat)
            ) -> NodeTextLayoutSpec {
                let padLeft: CGFloat = hasNotch ? 9.5 : 11.5
                let padRight: CGFloat = 9.5
                let textLeft = rect.minX + padLeft + (hasNotch ? (notchW + 7.0) : 0)
                let textRight = rect.maxX - padRight
                let availableWidth = max(24.0, textRight - textLeft)
                let reservedTagWidth: CGFloat = includeTag ? (tagPillSize.width + 4.0) : 0
                let titleMaxWidth = max(20.0, availableWidth - reservedTagWidth)

                let measuredTitleW = titleUnit.widthPerPt * desiredTitleSize
                let fittedTitleSize: CGFloat = measuredTitleW > titleMaxWidth
                    ? max(6.0, desiredTitleSize * max(0.68, (titleMaxWidth / max(measuredTitleW, 1)) * 0.975))
                    : desiredTitleSize
                let titleHeight = titleUnit.heightPerPt * fittedTitleSize

                let measuredKindW = kindUnit.widthPerPt * desiredKindSize
                let fittedKindSize: CGFloat = measuredKindW > availableWidth
                    ? max(6.0, desiredKindSize * max(0.66, (availableWidth / max(measuredKindW, 1)) * 0.975))
                    : desiredKindSize
                let kindHeight = kindUnit.heightPerPt * fittedKindSize

                let rowSpacing: CGFloat = 2.4
                let totalTextH = titleHeight + rowSpacing + kindHeight
                let textTop = rect.midY - totalTextH * 0.5
                let titleCenterY = textTop + titleHeight * 0.5
                let kindCenterY = textTop + titleHeight + rowSpacing + kindHeight * 0.5

                let tagRect: CGRect?
                let tagPath: Path?
                let tagCenter: CGPoint?
                if includeTag {
                    let r = CGRect(
                        x: textRight - tagPillSize.width,
                        y: titleCenterY - tagPillSize.height * 0.5,
                        width: tagPillSize.width,
                        height: tagPillSize.height
                    )
                    tagRect = r
                    tagPath = Path(roundedRect: r, cornerRadius: tagPillSize.height * 0.5)
                    tagCenter = CGPoint(x: r.midX, y: r.midY)
                } else {
                    tagRect = nil
                    tagPath = nil
                    tagCenter = nil
                }

                return NodeTextLayoutSpec(
                    textLeft: textLeft,
                    titleFontSize: fittedTitleSize,
                    titleCenterY: titleCenterY,
                    kindFontSize: fittedKindSize,
                    kindCenterY: kindCenterY,
                    tagRect: tagRect,
                    tagPath: tagPath,
                    tagCenter: tagCenter
                )
            }

            let spec = PrecomputedNodeSpec(
                id: item.node.id,
                kindShort: item.node.kindShort,
                clusterId: item.node.cluster,
                rect: rect,
                center: item.center,
                cardPath: cardPath,
                haloPath: haloPath,
                notchPath: notchPath,
                neutralText: makeTextLayout(hasNotch: false, includeTag: false, titleUnit: titleSemiUnit),
                selectedText: makeTextLayout(hasNotch: true, includeTag: false, titleUnit: titleBoldUnit),
                lineageNoTagText: makeTextLayout(hasNotch: true, includeTag: false, titleUnit: titleSemiUnit),
                lineageWithTagText: makeTextLayout(hasNotch: true, includeTag: true, titleUnit: titleSemiUnit)
            )
            nodes.append(spec)
            nodesById[spec.id] = spec
        }

        return StaticWorldGeometry(
            cacheKey: key,
            clusters: clusters,
            nodes: nodes,
            nodesById: nodesById,
            routedEdgesById: routedEdgesById,
            allSuperCurves: allSuperCurves,
            allSuperArrows: allSuperArrows,
            allSuperLabels: allSuperLabels,
            allConceptCurves: allConceptCurves,
            allConceptArrows: allConceptArrows,
            allConceptLabels: allConceptLabels
        )
    }

    static func buildSelectionOverlay(
        layout: PrecomputedTypeclassLayout,
        staticGeometry: StaticWorldGeometry,
        selectedNodeId: String?,
        ancestors: Set<String>,
        descendants: Set<String>,
        companions: Set<String>,
        showConceptualEdges: Bool
    ) -> SelectionOverlayBatch {
        var dimmedConceptCurves = Path()
        var dimmedConceptArrows = Path()

        var ancestorCurves = Path()
        var ancestorArrows = Path()
        var ancestorLabels: [EdgeLabelSpec] = []

        var descendantCurves = Path()
        var descendantArrows = Path()
        var descendantLabels: [EdgeLabelSpec] = []

        var conceptualActiveCurves = Path()
        var conceptualActiveArrows = Path()
        var conceptualActiveLabels: [EdgeLabelSpec] = []

        if let selectedId = selectedNodeId {
            for item in layout.edges {
                let geom = staticGeometry.routedEdgesById[item.id] ?? RoutedEdgeGeometry(
                    start: item.start,
                    control1: item.control1,
                    control2: item.control2,
                    end: item.end,
                    arrowTip: item.arrowTip,
                    arrowLeft: item.arrowLeft,
                    arrowRight: item.arrowRight,
                    labelCenter: item.labelCenter
                )
                let from = item.edge.from
                let to = item.edge.to
                if item.isSuperclass {
                    if (from == selectedId || ancestors.contains(from)) && (to == selectedId || ancestors.contains(to)) {
                        appendRoutedCurve(of: geom, to: &ancestorCurves)
                        appendRoutedArrow(of: geom, to: &ancestorArrows)
                        if let label = item.labelText, let pt = geom.labelCenter {
                            ancestorLabels.append(buildEdgeLabelSpec(text: label, at: pt, isHighlighted: true))
                        }
                    } else if (from == selectedId || descendants.contains(from)) && (to == selectedId || descendants.contains(to)) {
                        appendRoutedCurve(of: geom, to: &descendantCurves)
                        appendRoutedArrow(of: geom, to: &descendantArrows)
                        if let label = item.labelText, let pt = geom.labelCenter {
                            descendantLabels.append(buildEdgeLabelSpec(text: label, at: pt, isHighlighted: true))
                        }
                    }
                } else if showConceptualEdges {
                    if from == selectedId || to == selectedId {
                        appendRoutedCurve(of: geom, to: &conceptualActiveCurves)
                        appendRoutedArrow(of: geom, to: &conceptualActiveArrows)
                        if let label = item.labelText, let pt = geom.labelCenter {
                            conceptualActiveLabels.append(buildEdgeLabelSpec(text: label, at: pt, isHighlighted: true))
                        }
                    } else {
                        appendRoutedCurve(of: geom, to: &dimmedConceptCurves)
                        appendRoutedArrow(of: geom, to: &dimmedConceptArrows)
                    }
                }
            }
        } else if showConceptualEdges {
            dimmedConceptCurves = staticGeometry.allConceptCurves
            dimmedConceptArrows = staticGeometry.allConceptArrows
        }

        // Pre-sort all 24 nodes into exact z-draw order ONCE per selection (zero 5-pass loops or Set.contains at 120Hz!)
        var buckets: [[OrderedNodeDrawItem]] = Array(repeating: [], count: GraphNodeRole.allCases.count)
        for spec in staticGeometry.nodes {
            let role: GraphNodeRole
            if spec.id == selectedNodeId {
                role = .selected
            } else if ancestors.contains(spec.id) {
                role = .ancestor
            } else if descendants.contains(spec.id) {
                role = .descendant
            } else if companions.contains(spec.id) {
                role = .companion
            } else {
                role = .neutral
            }
            buckets[role.rawValue].append(OrderedNodeDrawItem(spec: spec, role: role))
        }
        var orderedNodes: [OrderedNodeDrawItem] = []
        orderedNodes.reserveCapacity(staticGeometry.nodes.count)
        for bucket in buckets {
            orderedNodes.append(contentsOf: bucket)
        }

        let activeClusterId = selectedNodeId.flatMap { staticGeometry.nodesById[$0]?.clusterId }

        return SelectionOverlayBatch(
            activeClusterId: activeClusterId,
            dimmedConceptCurves: dimmedConceptCurves,
            dimmedConceptArrows: dimmedConceptArrows,
            ancestorCurves: ancestorCurves,
            ancestorArrows: ancestorArrows,
            ancestorLabels: ancestorLabels,
            descendantCurves: descendantCurves,
            descendantArrows: descendantArrows,
            descendantLabels: descendantLabels,
            conceptualActiveCurves: conceptualActiveCurves,
            conceptualActiveArrows: conceptualActiveArrows,
            conceptualActiveLabels: conceptualActiveLabels,
            orderedNodes: orderedNodes
        )
    }
}

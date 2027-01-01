import CoreGraphics
import SwiftUI
import UIKit

// MARK: - Pure Thread-Safe Typography Metrics & Corridor-Aware Conceptual Edge Router

extension TypeclassCanvasRenderCache {
    static func baseTitleFontSize(for fontScale: ReaderFontScale) -> CGFloat {
        switch fontScale.step {
        case .compact: return 13.0
        case .standard: return 13.8
        case .comfortable: return 14.2
        case .large: return 14.6
        case .extraLarge: return 15.2
        }
    }

    static func baseKindFontSize(for fontScale: ReaderFontScale) -> CGFloat {
        switch fontScale.step {
        case .compact: return 10.8
        case .standard: return 11.5
        case .comfortable: return 11.8
        case .large: return 12.2
        case .extraLarge: return 12.6
        }
    }

    static func measureMonospacedUnit(text: String, weight: UIFont.Weight) -> (widthPerPt: CGFloat, heightPerPt: CGFloat) {
        let refSize: CGFloat = 20.0
        let font = UIFont.monospacedSystemFont(ofSize: refSize, weight: weight)
        let attr = NSAttributedString(string: text, attributes: [.font: font])
        let bounds = attr.boundingRect(
            with: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        let width = ceil(bounds.width)
        let height = max(ceil(bounds.height), font.lineHeight, refSize * 1.15)
        return (
            widthPerPt: max(width / refSize, 0.2),
            heightPerPt: max(height / refSize, 0.5)
        )
    }

    static func buildEdgeLabelSpec(text: String, at worldPoint: CGPoint, isHighlighted: Bool) -> EdgeLabelSpec {
        let fontSize: CGFloat = 9.8
        let unit = measureMonospacedUnit(text: text, weight: isHighlighted ? .semibold : .medium)
        let measuredW = unit.widthPerPt * fontSize * 1.04
        let measuredH = unit.heightPerPt * fontSize
        let pillW = measuredW + 15.0
        let pillH = measuredH + 6.4
        let pillRect = CGRect(
            x: worldPoint.x - pillW * 0.5,
            y: worldPoint.y - pillH * 0.5,
            width: pillW,
            height: pillH
        )
        return EdgeLabelSpec(
            text: text,
            worldPoint: worldPoint,
            pillRect: pillRect,
            pillPath: Path(roundedRect: pillRect, cornerRadius: pillH * 0.5)
        )
    }

    static func appendRoutedCurve(of geom: RoutedEdgeGeometry, to path: inout Path) {
        path.move(to: geom.start)
        path.addCurve(to: geom.end, control1: geom.control1, control2: geom.control2)
    }

    static func appendRoutedArrow(of geom: RoutedEdgeGeometry, to path: inout Path) {
        path.move(to: geom.arrowTip)
        path.addLine(to: geom.arrowLeft)
        path.addLine(to: geom.arrowRight)
        path.closeSubpath()
    }

    private static func cubicPoint(start: CGPoint, c1: CGPoint, c2: CGPoint, end: CGPoint, t: CGFloat) -> CGPoint {
        let u = 1.0 - t
        let uu = u * u
        let tt = t * t
        let uuu = uu * u
        let ttt = tt * t
        return CGPoint(
            x: uuu * start.x + 3.0 * uu * t * c1.x + 3.0 * u * tt * c2.x + ttt * end.x,
            y: uuu * start.y + 3.0 * uu * t * c1.y + 3.0 * u * tt * c2.y + ttt * end.y
        )
    }

    private static func makeArrowVertices(
        at tip: CGPoint,
        direction: CGVector,
        size: CGFloat
    ) -> (tip: CGPoint, left: CGPoint, right: CGPoint) {
        let length = hypot(direction.dx, direction.dy)
        guard length > 0.001 else { return (tip, tip, tip) }
        let ux = direction.dx / length
        let uy = direction.dy / length
        let px = -uy
        let py = ux
        let base = CGPoint(x: tip.x - ux * size, y: tip.y - uy * size)
        let left = CGPoint(x: base.x + px * size * 0.44, y: base.y + py * size * 0.44)
        let right = CGPoint(x: base.x - px * size * 0.44, y: base.y - py * size * 0.44)
        return (tip, left, right)
    }

    /// Corridor-aware conceptual edge router:
    /// Detects whenever a cross-cluster conceptual cubic Bézier curve (such as `Monad -> Comonad`)
    /// intersects the top `34pt` header band of any intermediate cluster box (e.g. `traversal-dual`)
    /// or any cluster title halo, and smoothly biases the curve & label pill through the open
    /// inter-cluster corridor with zero text or card collisions.
    static func buildRoutedEdges(
        layout: PrecomputedTypeclassLayout,
        clusters: [PrecomputedClusterSpec]
    ) -> [String: RoutedEdgeGeometry] {
        let clusterById = Dictionary(uniqueKeysWithValues: clusters.map { ($0.clusterId, $0) })
        let headerBandById: [String: CGRect] = Dictionary(uniqueKeysWithValues: clusters.map { spec in
            (spec.clusterId, CGRect(x: spec.rect.minX, y: spec.rect.minY, width: spec.rect.width, height: 34.0))
        })

        var placedLabels: [CGRect] = []
        for item in layout.edges where item.isSuperclass {
            if let text = item.labelText, let pt = item.labelCenter {
                let w = max(56, CGFloat(text.count) * 11.0 + 16)
                placedLabels.append(CGRect(x: pt.x - w * 0.5, y: pt.y - 10.5, width: w, height: 21.0))
            }
        }

        func defaultGeometry(for item: PrecomputedTypeclassEdge) -> RoutedEdgeGeometry {
            RoutedEdgeGeometry(
                start: item.start,
                control1: item.control1,
                control2: item.control2,
                end: item.end,
                arrowTip: item.arrowTip,
                arrowLeft: item.arrowLeft,
                arrowRight: item.arrowRight,
                labelCenter: item.labelCenter
            )
        }

        func evaluateCurve(
            start: CGPoint,
            c1: CGPoint,
            c2: CGPoint,
            end: CGPoint,
            srcId: String,
            dstId: String,
            srcClusterId: String,
            dstClusterId: String
        ) -> (score: CGFloat, interHeaderHits: Int, titleHaloHits: Int, nodeHits: Int) {
            var interHeaderHits = 0
            var titleHaloHits = 0
            var nodeHits = 0
            var oobHits = 0
            var curveLength: CGFloat = 0
            var prev = start
            let canvasBounds = CGRect(origin: .zero, size: layout.canvasSize).insetBy(dx: 10, dy: 10)

            for step in 1...27 {
                let t = CGFloat(step) / 28.0
                let pt = cubicPoint(start: start, c1: c1, c2: c2, end: end, t: t)
                curveLength += hypot(pt.x - prev.x, pt.y - prev.y)
                prev = pt

                if !canvasBounds.contains(pt) {
                    oobHits += 1
                }
                for node in layout.nodes where node.id != srcId && node.id != dstId {
                    if node.rect.insetBy(dx: -7, dy: -7).contains(pt) {
                        nodeHits += 1
                        break
                    }
                }
                for cluster in clusters {
                    if cluster.clusterId != srcClusterId && cluster.clusterId != dstClusterId,
                       let band = headerBandById[cluster.clusterId],
                       band.insetBy(dx: -3, dy: -3).contains(pt) {
                        interHeaderHits += 1
                        break
                    }
                }
                for cluster in clusters {
                    if cluster.headerHaloRect.insetBy(dx: -5, dy: -5).contains(pt) {
                        titleHaloHits += 1
                        break
                    }
                }
            }

            let score = CGFloat(interHeaderHits) * 1200.0
                + CGFloat(titleHaloHits) * 800.0
                + CGFloat(nodeHits) * 240.0
                + CGFloat(oobHits) * 600.0
                + curveLength * 0.02
            return (score, interHeaderHits, titleHaloHits, nodeHits)
        }

        func chooseOpenLabelPoint(
            text: String,
            start: CGPoint,
            c1: CGPoint,
            c2: CGPoint,
            end: CGPoint
        ) -> CGPoint {
            let estW = max(58, CGFloat(text.count) * 11.5 + 18)
            let estH: CGFloat = 22
            let candidateTs: [CGFloat] = [0.52, 0.48, 0.58, 0.42, 0.64, 0.36, 0.70]
            let normalOffsets: [CGFloat] = [0, -14, 14, -26, 26]
            let dx = end.x - start.x
            let dy = end.y - start.y
            let len = max(hypot(dx, dy), 1)
            let nx = -dy / len
            let ny = dx / len

            for t in candidateTs {
                let base = cubicPoint(start: start, c1: c1, c2: c2, end: end, t: t)
                for off in normalOffsets {
                    let pt = CGPoint(x: base.x + nx * off, y: base.y + ny * off)
                    let rect = CGRect(x: pt.x - estW * 0.5, y: pt.y - estH * 0.5, width: estW, height: estH)
                    let hitsNode = layout.nodes.contains { $0.rect.insetBy(dx: -6, dy: -6).intersects(rect) }
                    let hitsHeader = clusters.contains {
                        $0.headerHaloRect.insetBy(dx: -6, dy: -6).intersects(rect)
                            || (headerBandById[$0.clusterId]?.insetBy(dx: -2, dy: -2).intersects(rect) ?? false)
                    }
                    let hitsLabel = placedLabels.contains { $0.insetBy(dx: -4, dy: -4).intersects(rect) }
                    if !hitsNode && !hitsHeader && !hitsLabel {
                        placedLabels.append(rect)
                        return pt
                    }
                }
            }

            let fallback = cubicPoint(start: start, c1: c1, c2: c2, end: end, t: 0.52)
            placedLabels.append(CGRect(x: fallback.x - estW * 0.5, y: fallback.y - estH * 0.5, width: estW, height: estH))
            return fallback
        }

        var result: [String: RoutedEdgeGeometry] = [:]
        result.reserveCapacity(layout.edges.count)

        for item in layout.edges {
            guard !item.isSuperclass,
                  let src = layout.nodesById[item.edge.from],
                  let dst = layout.nodesById[item.edge.to],
                  src.node.cluster != dst.node.cluster,
                  let srcCluster = clusterById[src.node.cluster],
                  let dstCluster = clusterById[dst.node.cluster] else {
                result[item.id] = defaultGeometry(for: item)
                continue
            }

            let baseEval = evaluateCurve(
                start: item.start,
                c1: item.control1,
                c2: item.control2,
                end: item.end,
                srcId: src.id,
                dstId: dst.id,
                srcClusterId: srcCluster.clusterId,
                dstClusterId: dstCluster.clusterId
            )

            let labelHitsHeader: Bool = {
                guard let label = item.labelText, let pt = item.labelCenter else { return false }
                let estW = max(58, CGFloat(label.count) * 11.5 + 18)
                let rect = CGRect(x: pt.x - estW * 0.5, y: pt.y - 11, width: estW, height: 22)
                return clusters.contains {
                    $0.headerHaloRect.insetBy(dx: -4, dy: -4).intersects(rect)
                        || (($0.clusterId != srcCluster.clusterId && $0.clusterId != dstCluster.clusterId)
                            && (headerBandById[$0.clusterId]?.intersects(rect) ?? false))
                }
            }()

            guard baseEval.interHeaderHits > 0 || baseEval.titleHaloHits > 0 || labelHitsHeader else {
                if let label = item.labelText, let pt = item.labelCenter {
                    let estW = max(58, CGFloat(label.count) * 11.5 + 18)
                    placedLabels.append(CGRect(x: pt.x - estW * 0.5, y: pt.y - 11, width: estW, height: 22))
                }
                result[item.id] = defaultGeometry(for: item)
                continue
            }

            // Identify offending intermediate clusters whose top 34pt header band was crossed
            var offendingClusters: [PrecomputedClusterSpec] = []
            for cluster in clusters where cluster.clusterId != srcCluster.clusterId && cluster.clusterId != dstCluster.clusterId {
                guard let band = headerBandById[cluster.clusterId] else { continue }
                for step in 1...23 {
                    let pt = cubicPoint(start: item.start, c1: item.control1, c2: item.control2, end: item.end, t: CGFloat(step) / 24.0)
                    if band.insetBy(dx: -4, dy: -4).contains(pt) {
                        offendingClusters.append(cluster)
                        break
                    }
                }
            }

            var endOptions: [CGPoint] = [item.end]
            if dst.rect.minY - dstCluster.rect.minY < 64.0 {
                endOptions.append(CGPoint(x: dst.rect.minX + dst.rect.width * 0.22, y: dst.rect.minY))
                endOptions.append(CGPoint(x: dst.rect.minX + dst.rect.width * 0.78, y: dst.rect.minY))
            }

            var candidates: [(start: CGPoint, c1: CGPoint, c2: CGPoint, end: CGPoint)] = [
                (item.start, item.control1, item.control2, item.end)
            ]

            for candEnd in endOptions {
                for offending in offendingClusters {
                    let corridorX: CGFloat = srcCluster.rect.maxX < offending.rect.minX
                        ? (srcCluster.rect.maxX + offending.rect.minX) * 0.5
                        : (offending.rect.minX - 19.0)
                    let corridorYBelow: CGFloat = offending.rect.maxY < dstCluster.rect.minY
                        ? (offending.rect.maxY + dstCluster.rect.minY) * 0.5
                        : (offending.rect.maxY + 19.0)
                    let corridorYAbove: CGFloat = offending.rect.minY - 19.0

                    // Below/left inter-cluster channel (primary clean corridor for Monad -> Comonad around traversal-dual)
                    for biasY in [CGFloat(24), 48, 70] {
                        candidates.append((
                            item.start,
                            CGPoint(x: corridorX, y: corridorYBelow + biasY),
                            CGPoint(x: candEnd.x - 38.0, y: corridorYBelow - 13.0),
                            candEnd
                        ))
                        candidates.append((
                            item.start,
                            CGPoint(x: corridorX, y: corridorYBelow + biasY),
                            CGPoint(x: corridorX + 120.0, y: corridorYBelow),
                            candEnd
                        ))
                    }

                    // Upper inter-cluster corridor arcing cleanly above offending header band
                    candidates.append((
                        item.start,
                        CGPoint(x: item.start.x - 90.0, y: corridorYAbove),
                        CGPoint(x: corridorX, y: corridorYAbove),
                        candEnd
                    ))
                    candidates.append((
                        item.start,
                        CGPoint(x: corridorX, y: corridorYAbove),
                        CGPoint(x: corridorX, y: candEnd.y - 40.0),
                        candEnd
                    ))
                }

                // Above-destination-cluster channel clearing destination title halo
                let dstAboveY = dstCluster.rect.minY - 19.0
                for dxBias in [CGFloat(0), 70, 140] {
                    candidates.append((
                        item.start,
                        CGPoint(x: item.start.x + dxBias, y: dstAboveY),
                        CGPoint(x: candEnd.x, y: dstAboveY - 12.0),
                        candEnd
                    ))
                }

                // Normal-offset sweeps
                let dx = candEnd.x - item.start.x
                let dy = candEnd.y - item.start.y
                let len = max(hypot(dx, dy), 1)
                let nx = -dy / len
                let ny = dx / len
                for mag in [CGFloat(70), 120, 175] {
                    for sign in [CGFloat(1), -1] {
                        candidates.append((
                            item.start,
                            CGPoint(x: item.control1.x + nx * mag * sign, y: item.control1.y + ny * mag * sign),
                            CGPoint(x: item.control2.x + nx * mag * sign, y: item.control2.y + ny * mag * sign),
                            candEnd
                        ))
                    }
                }
            }

            var bestCand = candidates[0]
            var bestScore = baseEval.score
            for cand in candidates.dropFirst() {
                let eval = evaluateCurve(
                    start: cand.start,
                    c1: cand.c1,
                    c2: cand.c2,
                    end: cand.end,
                    srcId: src.id,
                    dstId: dst.id,
                    srcClusterId: srcCluster.clusterId,
                    dstClusterId: dstCluster.clusterId
                )
                if eval.score < bestScore {
                    bestScore = eval.score
                    bestCand = cand
                }
            }

            let tangent = CGVector(dx: bestCand.end.x - bestCand.c2.x, dy: bestCand.end.y - bestCand.c2.y)
            let arrow = makeArrowVertices(at: bestCand.end, direction: tangent, size: 8.0)
            let newLabelCenter: CGPoint? = item.labelText.map { text in
                chooseOpenLabelPoint(
                    text: text,
                    start: bestCand.start,
                    c1: bestCand.c1,
                    c2: bestCand.c2,
                    end: bestCand.end
                )
            }

            result[item.id] = RoutedEdgeGeometry(
                start: bestCand.start,
                control1: bestCand.c1,
                control2: bestCand.c2,
                end: bestCand.end,
                arrowTip: arrow.tip,
                arrowLeft: arrow.left,
                arrowRight: arrow.right,
                labelCenter: newLabelCenter
            )
        }

        return result
    }
}

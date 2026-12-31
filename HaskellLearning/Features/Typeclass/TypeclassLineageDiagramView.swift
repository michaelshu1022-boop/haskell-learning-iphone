import SwiftUI

// MARK: - Clickable Visual Inheritance Chain Diagram (`TypeclassLineageDiagramView`)

/// Visual directed inheritance chain (`[Superclass] ──▶ [Current] ──▶ [Subclass]`) inside
/// `TypeclassSpecimenSheetView`, replacing plain-text lineage tables and verbose helper captions.
/// Every related node pill is directly tappable, with a subtle cross-cluster indicator dot when
/// jumping across algebraic clusters.
struct TypeclassLineageDiagramView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight

    let node: TypeclassNode
    let repository: CurriculumRepository
    let orderedAncestors: [String]
    let onSelectRelatedNode: (String) -> Void
    let onSelectCrossClusterNode: (TypeclassNode) -> Void

    internal init(
        node: TypeclassNode,
        repository: CurriculumRepository,
        orderedAncestors: [String],
        onSelectRelatedNode: @escaping (String) -> Void,
        onSelectCrossClusterNode: @escaping (TypeclassNode) -> Void
    ) {
        self.node = node
        self.repository = repository
        self.orderedAncestors = orderedAncestors
        self.onSelectRelatedNode = onSelectRelatedNode
        self.onSelectCrossClusterNode = onSelectCrossClusterNode
    }

    private enum PillRole {
        case superclass
        case current
        case subclass
        case companion
    }

    var body: some View {
        let companions = node.companions ?? []
        let crossEdges = repository.crossClusterConceptualEdges(for: node.id)
        let hasPrimaryChain = !orderedAncestors.isEmpty || !node.subclasses.isEmpty
        let hasAnyRelation = hasPrimaryChain || !companions.isEmpty || !crossEdges.isEmpty

        if hasAnyRelation {
            VStack(alignment: .leading, spacing: 11) {
                if hasPrimaryChain {
                    inheritanceChainDiagram
                }

                if !companions.isEmpty {
                    if hasPrimaryChain {
                        HairlineDivider()
                    }
                    companionsStrip(companions)
                }

                if !crossEdges.isEmpty {
                    if hasPrimaryChain || !companions.isEmpty {
                        HairlineDivider()
                    }
                    crossClusterStrip(crossEdges)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                palette.canvas,
                in: RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        }
    }

    // MARK: - Directed Inheritance Chain (`[Super] ──▶ [Current] ──▶ [Sub]`)

    @ViewBuilder
    private var inheritanceChainDiagram: some View {
        let compactInlineChain = orderedAncestors.count <= 2 && node.subclasses.count <= 2

        if compactInlineChain {
            TypeclassChipFlowLayout(horizontalSpacing: 6, verticalSpacing: 8) {
                ForEach(orderedAncestors, id: \.self) { ancestorId in
                    nodeButton(id: ancestorId, role: .superclass)
                    chainArrowConnector
                }

                currentNodePill

                if !node.subclasses.isEmpty {
                    chainArrowConnector
                    ForEach(node.subclasses, id: \.self) { subId in
                        nodeButton(id: subId, role: .subclass)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 9) {
                if !orderedAncestors.isEmpty {
                    TypeclassChipFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(Array(orderedAncestors.enumerated()), id: \.element) { idx, ancestorId in
                            if idx > 0 {
                                chainArrowConnector
                            }
                            nodeButton(id: ancestorId, role: .superclass)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                HStack(alignment: .center, spacing: 7) {
                    if !orderedAncestors.isEmpty {
                        branchDownConnector
                    }
                    currentNodePill
                    if !node.subclasses.isEmpty && node.subclasses.count <= 2 {
                        chainArrowConnector
                        ForEach(node.subclasses, id: \.self) { subId in
                            nodeButton(id: subId, role: .subclass)
                        }
                    }
                }

                if node.subclasses.count > 2 {
                    HStack(alignment: .top, spacing: 7) {
                        branchDownConnector
                            .padding(.top, 9)

                        TypeclassChipFlowLayout(horizontalSpacing: 6, verticalSpacing: 7) {
                            ForEach(node.subclasses, id: \.self) { subId in
                                nodeButton(id: subId, role: .subclass)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }

    // MARK: - Companions & Cross-Cluster Strips

    private func companionsStrip(_ companions: [String]) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "link")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.mutedInk)
                .frame(width: 18, height: 32)
                .accessibilityHidden(true)

            TypeclassChipFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(companions, id: \.self) { compId in
                    nodeButton(id: compId, role: .companion)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func crossClusterStrip(
        _ crossEdges: [(edge: TypeclassEdge, neighbor: TypeclassNode, isOutgoing: Bool)]
    ) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "point.3.connected.trianglepath.dotted")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accent.opacity(0.85))
                .frame(width: 18, height: 34)
                .accessibilityHidden(true)

            TypeclassChipFlowLayout(horizontalSpacing: 7, verticalSpacing: 7) {
                ForEach(Array(crossEdges.enumerated()), id: \.offset) { _, entry in
                    let neighbor = entry.neighbor
                    let clusterShort = repository.typeclassCluster(id: neighbor.cluster)
                        .map { TypeclassClusterChipLabel.compactTitle(for: $0) } ?? neighbor.cluster
                    let relationHint: String = {
                        if let label = entry.edge.label, !label.isEmpty {
                            return label
                        }
                        return entry.isOutgoing ? "→" : "←"
                    }()

                    Button {
                        StudioHaptics.selection()
                        onSelectCrossClusterNode(neighbor)
                    } label: {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(palette.accent)
                                .frame(width: 5, height: 5)
                                .accessibilityHidden(true)

                            Text(neighbor.id)
                                .font(
                                    EditorialFonts.scaledCode(
                                        12.5,
                                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                        scale: fontScale
                                    )
                                )
                                .foregroundStyle(palette.ink)
                                .lineLimit(1)

                            Text("· \(clusterShort)")
                                .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.mutedInk)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .frame(minHeight: 32)
                        .background(Capsule().fill(palette.linen))
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    palette.isHighContrast ? palette.structuralRule : palette.hairline,
                                    lineWidth: palette.isHighContrast ? 1.0 : 0.65
                                )
                        )
                        .frame(minHeight: 36)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.955, pressedOpacity: 0.82))
                    .hoverEffect(.highlight)
                    .accessibilityIdentifier("typeclass_cross_cluster_jump_\(neighbor.id)")
                    .accessibilityLabel("跨簇关联 \(neighbor.id)，所属 \(clusterShort)，关系 \(relationHint)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Node Pills & Directional Connectors

    private var currentNodePill: some View {
        Text(node.id)
            .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale))
            .foregroundStyle(palette.accentForeground)
            .lineLimit(1)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .frame(minHeight: 32)
            .background(Capsule().fill(palette.accent))
            .accessibilityLabel("当前类型类 \(node.id)")
    }

    @ViewBuilder
    private func nodeButton(id targetId: String, role: PillRole) -> some View {
        let isCrossCluster: Bool = {
            guard let target = repository.typeclassNode(id: targetId) else { return false }
            return target.cluster != node.cluster
        }()
        let roleName: String = {
            switch role {
            case .superclass: return "超类"
            case .subclass: return "子类"
            case .companion: return "关联"
            case .current: return "当前"
            }
        }()

        Button {
            StudioHaptics.selection()
            onSelectRelatedNode(targetId)
        } label: {
            lineageNodePill(targetId, role: role, isCrossCluster: isCrossCluster)
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.955, pressedOpacity: 0.80))
        .hoverEffect(.highlight)
        .accessibilityLabel("切换焦点至\(roleName)节点 \(targetId)\(isCrossCluster ? "，跨家族簇" : "")")
    }

    private func lineageNodePill(
        _ text: String,
        role: PillRole,
        isCrossCluster: Bool
    ) -> some View {
        let fg: Color = {
            switch role {
            case .superclass: return palette.accent
            case .subclass: return palette.verified
            case .companion: return palette.secondaryInk
            case .current: return palette.accentForeground
            }
        }()
        let bg: Color = {
            switch role {
            case .superclass: return palette.accentTint
            case .subclass: return palette.verifiedTint
            case .companion: return palette.linen
            case .current: return palette.accent
            }
        }()

        return HStack(spacing: 5) {
            if isCrossCluster {
                Circle()
                    .fill(fg.opacity(0.85))
                    .frame(width: 5, height: 5)
                    .accessibilityHidden(true)
            }

            Text(text)
                .font(
                    EditorialFonts.scaledCode(
                        12.5,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        scale: fontScale
                    )
                )
                .foregroundStyle(fg)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .frame(minHeight: 32)
        .background(Capsule().fill(bg))
        .overlay(
            Capsule()
                .strokeBorder(
                    palette.isHighContrast ? fg.opacity(0.6) : fg.opacity(0.24),
                    lineWidth: palette.isHighContrast ? 1.25 : 0.65
                )
        )
        .contentShape(Capsule())
    }

    private var chainArrowConnector: some View {
        HStack(spacing: 0) {
            Rectangle()
                .fill(palette.structuralRule.opacity(0.75))
                .frame(width: 8, height: 1.4)
            Image(systemName: "arrowtriangle.right.fill")
                .font(.system(size: 6.5, weight: .bold))
                .foregroundStyle(palette.mutedInk)
        }
        .frame(height: 32)
        .accessibilityHidden(true)
    }

    private var branchDownConnector: some View {
        Image(systemName: "arrow.turn.down.right")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(palette.mutedInk)
            .frame(width: 16, height: 16)
            .accessibilityHidden(true)
    }
}

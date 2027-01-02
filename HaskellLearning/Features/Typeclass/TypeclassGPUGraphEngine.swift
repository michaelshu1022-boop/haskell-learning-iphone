import SwiftUI
import UIKit

// MARK: - Hardware-Accelerated 120fps GPU Graph Stage SwiftUI Entry Bridge

/// Full-bleed Apple Freeform / Maps-grade spatial graph shell backed by native UIKit `UIScrollView`
/// + 3-layer pre-baked GPU `CALayer` compositing (0ms CPU drawing & 0 SwiftUI diffs during 120Hz pan/pinch).
struct TypeclassGraphStageView: View {
    let layout: PrecomputedTypeclassLayout
    let camera: TypeclassCameraState
    let showConceptualEdges: Bool
    let isGraphActive: Bool
    let nodeProgressStates: [String: TypeclassNodeProgressState]
    let progressSignature: String
    let onTapNode: (String) -> Void

    init(
        layout: PrecomputedTypeclassLayout,
        camera: TypeclassCameraState,
        showConceptualEdges: Bool,
        isGraphActive: Bool,
        nodeProgressStates: [String: TypeclassNodeProgressState] = [:],
        progressSignature: String = "",
        onTapNode: @escaping (String) -> Void
    ) {
        self.layout = layout
        self.camera = camera
        self.showConceptualEdges = showConceptualEdges
        self.isGraphActive = isGraphActive
        self.nodeProgressStates = nodeProgressStates
        self.progressSignature = progressSignature
        self.onTapNode = onTapNode
    }

    var body: some View {
        TypeclassCanvasViewport(
            layout: layout,
            camera: camera,
            showConceptualEdges: showConceptualEdges,
            isGraphActive: isGraphActive,
            nodeProgressStates: nodeProgressStates,
            progressSignature: progressSignature,
            onTapNode: onTapNode
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }
}

/// Narrowly-scoped viewport leaf observing ONLY `store.activeMode` and `store.selectedTypeclassId`.
/// Never observes pan/zoom transform state: during 120Hz dragging or pinching, SwiftUI performs
/// strictly ZERO body evaluations while Core Animation composites pre-baked GPU textures on A10X.
struct TypeclassCanvasViewport: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let layout: PrecomputedTypeclassLayout
    let camera: TypeclassCameraState
    let showConceptualEdges: Bool
    let isGraphActive: Bool
    let nodeProgressStates: [String: TypeclassNodeProgressState]
    let progressSignature: String
    let onTapNode: (String) -> Void

    init(
        layout: PrecomputedTypeclassLayout,
        camera: TypeclassCameraState,
        showConceptualEdges: Bool,
        isGraphActive: Bool,
        nodeProgressStates: [String: TypeclassNodeProgressState],
        progressSignature: String,
        onTapNode: @escaping (String) -> Void
    ) {
        self.layout = layout
        self.camera = camera
        self.showConceptualEdges = showConceptualEdges
        self.isGraphActive = isGraphActive
        self.nodeProgressStates = nodeProgressStates
        self.progressSignature = progressSignature
        self.onTapNode = onTapNode
    }

    private func accessibilityDescription(for node: TypeclassNode) -> String {
        let clusterName = repository.typeclassCluster(id: node.cluster)?.labelZh ?? node.cluster
        let superText = node.superclasses.isEmpty
            ? "无超类"
            : "超类 \(node.superclasses.joined(separator: "、"))"
        let progressText = (nodeProgressStates[node.id] ?? .notStarted).accessibilityLabel
        return "\(node.id)，\(clusterName)，\(superText)，进度 \(progressText)"
    }

    var body: some View {
        if store.activeMode == .typeclass {
            let selectedId = store.selectedTypeclassId
                ?? repository.typeclassNode(id: "Monad")?.id
                ?? layout.nodes.first?.id
            let ancestors = selectedId.map { repository.typeclassAncestors(for: $0) } ?? []
            let descendants = selectedId.map { repository.typeclassDescendants(for: $0) } ?? []
            let companions = selectedId.map { repository.typeclassCompanions(for: $0) } ?? []
            let selectedValue: String = {
                if let id = selectedId, let node = repository.typeclassNode(id: id) {
                    return "当前选中 \(accessibilityDescription(for: node))"
                }
                return selectedId.map { "当前选中 \($0)" } ?? "未选中节点"
            }()

            TypeclassGPUGraphViewportView(
                layout: layout,
                camera: camera,
                selectedNodeId: selectedId,
                ancestors: ancestors,
                descendants: descendants,
                companions: companions,
                showConceptualEdges: showConceptualEdges,
                nodeProgressStates: nodeProgressStates,
                progressSignature: progressSignature,
                palette: palette,
                fontScale: fontScale,
                reduceMotion: reduceMotion,
                isGraphActive: isGraphActive,
                isTypeclassModeActive: true,
                onTapNode: onTapNode
            )
            .accessibilityLabel("Haskell Typeclassopedia 代数图谱，共 \(layout.nodes.count) 个类型类节点")
            .accessibilityValue(selectedValue)
            .accessibilityHint("轻点节点查看超类与子类谱系，双击节点打开定律与定义，双指缩放或拖动浏览，双击空白恢复全景；可用转子按进度或簇浏览")
            .accessibilityChildren {
                ForEach(layout.nodes) { item in
                    Button(item.node.id) {
                        onTapNode(item.node.id)
                    }
                    .accessibilityLabel(accessibilityDescription(for: item.node))
                    .accessibilityAddTraits(item.node.id == selectedId ? .isSelected : [])
                }
            }
            .typeclassGraphVoiceOverRotors(
                nodes: layout.nodes,
                nodeProgressStates: nodeProgressStates,
                clusterLabel: { clusterId in
                    repository.typeclassCluster(id: clusterId)?.labelZh ?? clusterId
                },
                onSelect: onTapNode
            )
        } else {
            // Strictly 0 GPU texture updates and 0 background work while off-tab!
            Color.clear
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

struct TypeclassGPUGraphViewportView: UIViewRepresentable {
    let layout: PrecomputedTypeclassLayout
    let camera: TypeclassCameraState
    let selectedNodeId: String?
    let ancestors: Set<String>
    let descendants: Set<String>
    let companions: Set<String>
    let showConceptualEdges: Bool
    let nodeProgressStates: [String: TypeclassNodeProgressState]
    let progressSignature: String
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let reduceMotion: Bool
    let isGraphActive: Bool
    let isTypeclassModeActive: Bool
    let onTapNode: (String) -> Void

    func makeUIView(context: Context) -> TypeclassGPUGraphHostView {
        let view = TypeclassGPUGraphHostView(frame: .zero)
        view.applyConfiguration(
            layout: layout,
            selectedNodeId: selectedNodeId,
            ancestors: ancestors,
            descendants: descendants,
            companions: companions,
            showConceptualEdges: showConceptualEdges,
            nodeProgressStates: nodeProgressStates,
            progressSignature: progressSignature,
            palette: palette,
            fontScale: fontScale,
            reduceMotion: reduceMotion,
            isGraphActive: isGraphActive,
            isTypeclassModeActive: isTypeclassModeActive,
            onTapNode: onTapNode,
            camera: camera
        )
        return view
    }

    func updateUIView(_ uiView: TypeclassGPUGraphHostView, context: Context) {
        uiView.applyConfiguration(
            layout: layout,
            selectedNodeId: selectedNodeId,
            ancestors: ancestors,
            descendants: descendants,
            companions: companions,
            showConceptualEdges: showConceptualEdges,
            nodeProgressStates: nodeProgressStates,
            progressSignature: progressSignature,
            palette: palette,
            fontScale: fontScale,
            reduceMotion: reduceMotion,
            isGraphActive: isGraphActive,
            isTypeclassModeActive: isTypeclassModeActive,
            onTapNode: onTapNode,
            camera: camera
        )
    }
}

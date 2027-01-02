import SwiftUI

// MARK: - Typeclass Graph VoiceOver Rotors

/// Progress + cluster rotors for the Typeclassopedia graph accessibility tree.
struct TypeclassGraphVoiceOverRotorsModifier: ViewModifier {
    let nodes: [PrecomputedTypeclassNode]
    let nodeProgressStates: [String: TypeclassNodeProgressState]
    let clusterLabel: (String) -> String
    let onSelect: (String) -> Void

    func body(content: Content) -> some View {
        content
            .accessibilityRotor("进度") {
                ForEach(progressEntries, id: \.id) { entry in
                    AccessibilityRotorEntry(entry.label, id: entry.id, prepare: {
                        onSelect(entry.nodeId)
                    })
                }
            }
            .accessibilityRotor("簇") {
                ForEach(clusterEntries, id: \.id) { entry in
                    AccessibilityRotorEntry(entry.label, id: entry.id, prepare: {
                        onSelect(entry.nodeId)
                    })
                }
            }
    }

    private struct RotorEntry: Identifiable {
        let id: String
        let nodeId: String
        let label: String
    }

    private var progressEntries: [RotorEntry] {
        let orderedStates: [TypeclassNodeProgressState] = [
            .todayRelevant, .holeSolved, .chapterRead, .dueReview, .notStarted
        ]
        var entries: [RotorEntry] = []
        for state in orderedStates {
            let matching = nodes.filter { (nodeProgressStates[$0.node.id] ?? .notStarted) == state }
            for item in matching {
                entries.append(
                    RotorEntry(
                        id: "progress-\(state.rawValue)-\(item.node.id)",
                        nodeId: item.node.id,
                        label: "\(item.node.id)，\(state.accessibilityLabel)"
                    )
                )
            }
        }
        return entries
    }

    private var clusterEntries: [RotorEntry] {
        let grouped = Dictionary(grouping: nodes) { $0.node.cluster }
        let keys = grouped.keys.sorted()
        var entries: [RotorEntry] = []
        for key in keys {
            let labelZh = clusterLabel(key)
            for item in grouped[key] ?? [] {
                entries.append(
                    RotorEntry(
                        id: "cluster-\(key)-\(item.node.id)",
                        nodeId: item.node.id,
                        label: "\(item.node.id)，\(labelZh)"
                    )
                )
            }
        }
        return entries
    }
}

extension View {
    func typeclassGraphVoiceOverRotors(
        nodes: [PrecomputedTypeclassNode],
        nodeProgressStates: [String: TypeclassNodeProgressState],
        clusterLabel: @escaping (String) -> String,
        onSelect: @escaping (String) -> Void
    ) -> some View {
        modifier(
            TypeclassGraphVoiceOverRotorsModifier(
                nodes: nodes,
                nodeProgressStates: nodeProgressStates,
                clusterLabel: clusterLabel,
                onSelect: onSelect
            )
        )
    }
}

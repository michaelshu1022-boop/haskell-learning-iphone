import Foundation
import SwiftUI

// MARK: - ====================================================================
// MARK: - INSTRUMENT 5: OPTICS / LENS 焦点镜 (Immutable Lens / Prism / Traversal)
// MARK: - ====================================================================

private struct OpticsAddress: Equatable {
    var city: String = "Kyoto"
    var zip: String = "604-8006"
}

private enum OpticsBadge: Equatable {
    case just(String)
    case nothing

    var haskellLiteral: String {
        switch self {
        case .just(let s): return "Just \"\(s)\""
        case .nothing: return "Nothing"
        }
    }
}

private enum OpticsStatus: Equatable {
    case right(Int)
    case left(String)

    var haskellLiteral: String {
        switch self {
        case .right(let code): return "Right \(code)"
        case .left(let msg): return "Left \"\(msg)\""
        }
    }
}

private struct OpticsUserRecord: Equatable {
    var name: String = "Ada"
    var role: String = "Architect"
    var address: OpticsAddress = OpticsAddress()
    var scores: [Int] = [12, 7, 18, 5]
    var badge: OpticsBadge = .just("λ")
    var status: OpticsStatus = .right(200)
}

private enum OpticsLabMode: String, CaseIterable, Identifiable, Hashable, Sendable {
    case lens
    case prism
    case traversal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .lens: return "Lens"
        case .prism: return "Prism"
        case .traversal: return "Traversal"
        }
    }
}

private enum OpticsLensPath: String, CaseIterable, Identifiable, Hashable, Sendable {
    case addressCity
    case addressZip
    case name

    var id: String { rawValue }

    var haskellPath: String {
        switch self {
        case .addressCity: return "address . city"
        case .addressZip: return "address . zip"
        case .name: return "name"
        }
    }

    var presetSetValues: [String] {
        switch self {
        case .addressCity: return ["Zurich", "Tokyo", "Cambridge"]
        case .addressZip: return ["8001", "100-0001", "CB2 1TN"]
        case .name: return ["Grace", "Haskell", "Curry"]
        }
    }
}

private enum OpticsLensOp: String, CaseIterable, Identifiable, Hashable, Sendable {
    case view
    case set
    case over

    var id: String { rawValue }

    var title: String {
        switch self {
        case .view: return "view (^.)"
        case .set: return "set (.~)"
        case .over: return "over (%~)"
        }
    }
}

private enum OpticsStringTransform: String, CaseIterable, Identifiable, Hashable, Sendable {
    case toUpper
    case reverse
    case bang

    var id: String { rawValue }

    var haskellCode: String {
        switch self {
        case .toUpper: return "map toUpper"
        case .reverse: return "reverse"
        case .bang: return "(<> \"!\")"
        }
    }

    func apply(_ value: String) -> String {
        switch self {
        case .toUpper: return value.uppercased()
        case .reverse: return String(value.reversed())
        case .bang: return value + "!"
        }
    }
}

private enum OpticsPrismTarget: String, CaseIterable, Identifiable, Hashable, Sendable {
    case badgeJust
    case badgeNothing
    case statusRight
    case statusLeft

    var id: String { rawValue }

    var opticCode: String {
        switch self {
        case .badgeJust: return "badge . _Just"
        case .badgeNothing: return "badge . _Nothing"
        case .statusRight: return "status . _Right"
        case .statusLeft: return "status . _Left"
        }
    }

    var isBadge: Bool {
        self == .badgeJust || self == .badgeNothing
    }
}

private enum OpticsPrismOp: String, CaseIterable, Identifiable, Hashable, Sendable {
    case preview
    case over

    var id: String { rawValue }

    var title: String {
        switch self {
        case .preview: return "preview (^?)"
        case .over: return "over (%~)"
        }
    }
}

private enum OpticsTraversalTarget: String, CaseIterable, Identifiable, Hashable, Sendable {
    case scoresEach
    case scoresEven
    case scoresGt10

    var id: String { rawValue }

    var opticCode: String {
        switch self {
        case .scoresEach: return "scores . each"
        case .scoresEven: return "scores . each . filtered even"
        case .scoresGt10: return "scores . each . filtered (> 10)"
        }
    }

    func matches(_ value: Int) -> Bool {
        switch self {
        case .scoresEach: return true
        case .scoresEven: return value % 2 == 0
        case .scoresGt10: return value > 10
        }
    }
}

private enum OpticsTraversalOp: String, CaseIterable, Identifiable, Hashable, Sendable {
    case toListOf
    case over

    var id: String { rawValue }

    var title: String {
        switch self {
        case .toListOf: return "toListOf (^..)"
        case .over: return "over (%~)"
        }
    }
}

private enum OpticsIntTransform: String, CaseIterable, Identifiable, Hashable, Sendable {
    case mul2
    case add10
    case sub1

    var id: String { rawValue }

    var haskellCode: String {
        switch self {
        case .mul2: return "(* 2)"
        case .add10: return "(+ 10)"
        case .sub1: return "subtract 1"
        }
    }

    func apply(_ x: Int) -> Int {
        switch self {
        case .mul2: return x * 2
        case .add10: return x + 10
        case .sub1: return x - 1
        }
    }
}

private struct OpticsEvaluationResult: Equatable {
    let haskellExpression: String
    let beforeDisplay: String
    let afterDisplay: String
    let nextRecord: OpticsUserRecord
    let didMutate: Bool
    let isSafeNoOp: Bool
    let sharedSiblingCount: Int
    let totalSiblingCount: Int
}

public struct OpticsLensLabView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.studioPlaygroundWidth) private var playgroundWidth
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var mode: OpticsLabMode = .lens
    @State private var user: OpticsUserRecord = OpticsUserRecord()
    @State private var revision: Int = 1

    // Lens controls
    @State private var lensPath: OpticsLensPath = .addressCity
    @State private var lensOp: OpticsLensOp = .over
    @State private var lensSetChoiceIndex: Int = 0
    @State private var lensTransform: OpticsStringTransform = .toUpper

    // Prism controls
    @State private var prismTarget: OpticsPrismTarget = .badgeJust
    @State private var prismOp: OpticsPrismOp = .over

    // Traversal controls
    @State private var traversalTarget: OpticsTraversalTarget = .scoresEven
    @State private var traversalOp: OpticsTraversalOp = .over
    @State private var traversalTransform: OpticsIntTransform = .mul2

    // One-shot GPU focal beam sweep progress (zero idle timer)
    @State private var beamProgress: CGFloat = 1.0

    public init() {}

    private var isWideLandscape: Bool {
        playgroundWidth >= 900 && horizontalSizeClass != .compact
    }

    private var isCompactNarrow: Bool {
        horizontalSizeClass == .compact || (playgroundWidth > 0 && playgroundWidth < 520)
    }

    private var evaluation: OpticsEvaluationResult {
        switch mode {
        case .lens:
            return evaluateLens()
        case .prism:
            return evaluatePrism()
        case .traversal:
            return evaluateTraversal()
        }
    }

    private func evaluateLens() -> OpticsEvaluationResult {
        let setChoices = lensPath.presetSetValues
        let setVal = setChoices[min(max(lensSetChoiceIndex, 0), setChoices.count - 1)]
        let currentVal: String
        switch lensPath {
        case .addressCity: currentVal = user.address.city
        case .addressZip: currentVal = user.address.zip
        case .name: currentVal = user.name
        }

        switch lensOp {
        case .view:
            return OpticsEvaluationResult(
                haskellExpression: "user ^. \(lensPath.haskellPath)",
                beforeDisplay: "\"\(currentVal)\"",
                afterDisplay: "\"\(currentVal)\"",
                nextRecord: user,
                didMutate: false,
                isSafeNoOp: false,
                sharedSiblingCount: 5,
                totalSiblingCount: 5
            )
        case .set:
            var updated = user
            switch lensPath {
            case .addressCity: updated.address.city = setVal
            case .addressZip: updated.address.zip = setVal
            case .name: updated.name = setVal
            }
            return OpticsEvaluationResult(
                haskellExpression: "user & \(lensPath.haskellPath) .~ \"\(setVal)\"",
                beforeDisplay: "\"\(currentVal)\"",
                afterDisplay: "\"\(setVal)\"",
                nextRecord: updated,
                didMutate: updated != user,
                isSafeNoOp: false,
                sharedSiblingCount: 4,
                totalSiblingCount: 5
            )
        case .over:
            let transformed = lensTransform.apply(currentVal)
            var updated = user
            switch lensPath {
            case .addressCity: updated.address.city = transformed
            case .addressZip: updated.address.zip = transformed
            case .name: updated.name = transformed
            }
            return OpticsEvaluationResult(
                haskellExpression: "user & \(lensPath.haskellPath) %~ \(lensTransform.haskellCode)",
                beforeDisplay: "\"\(currentVal)\"",
                afterDisplay: "\"\(transformed)\"",
                nextRecord: updated,
                didMutate: updated != user,
                isSafeNoOp: false,
                sharedSiblingCount: 4,
                totalSiblingCount: 5
            )
        }
    }

    private func evaluatePrism() -> OpticsEvaluationResult {
        switch prismTarget {
        case .badgeJust:
            if case .just(let s) = user.badge {
                if prismOp == .preview {
                    return OpticsEvaluationResult(
                        haskellExpression: "user ^? badge . _Just",
                        beforeDisplay: user.badge.haskellLiteral,
                        afterDisplay: "Just \"\(s)\"",
                        nextRecord: user,
                        didMutate: false,
                        isSafeNoOp: false,
                        sharedSiblingCount: 5,
                        totalSiblingCount: 5
                    )
                } else {
                    let nextStr = s == "λ" ? "Λ" : s.uppercased() + "★"
                    var updated = user
                    updated.badge = .just(nextStr)
                    return OpticsEvaluationResult(
                        haskellExpression: "user & badge . _Just %~ map toUpper",
                        beforeDisplay: user.badge.haskellLiteral,
                        afterDisplay: updated.badge.haskellLiteral,
                        nextRecord: updated,
                        didMutate: true,
                        isSafeNoOp: false,
                        sharedSiblingCount: 4,
                        totalSiblingCount: 5
                    )
                }
            } else {
                let expr = prismOp == .preview
                    ? "user ^? badge . _Just"
                    : "user & badge . _Just %~ map toUpper"
                return OpticsEvaluationResult(
                    haskellExpression: expr,
                    beforeDisplay: "Nothing",
                    afterDisplay: prismOp == .preview ? "Nothing" : "Nothing  (No-Op)",
                    nextRecord: user,
                    didMutate: false,
                    isSafeNoOp: true,
                    sharedSiblingCount: 5,
                    totalSiblingCount: 5
                )
            }

        case .badgeNothing:
            let matched = (user.badge == .nothing)
            let expr = prismOp == .preview
                ? "user ^? badge . _Nothing"
                : "user & badge . _Nothing .~ ()"
            return OpticsEvaluationResult(
                haskellExpression: expr,
                beforeDisplay: user.badge.haskellLiteral,
                afterDisplay: matched ? "Just ()" : "Nothing  (No-Op)",
                nextRecord: user,
                didMutate: false,
                isSafeNoOp: !matched,
                sharedSiblingCount: 5,
                totalSiblingCount: 5
            )

        case .statusRight:
            if case .right(let code) = user.status {
                if prismOp == .preview {
                    return OpticsEvaluationResult(
                        haskellExpression: "user ^? status . _Right",
                        beforeDisplay: user.status.haskellLiteral,
                        afterDisplay: "Just \(code)",
                        nextRecord: user,
                        didMutate: false,
                        isSafeNoOp: false,
                        sharedSiblingCount: 5,
                        totalSiblingCount: 5
                    )
                } else {
                    var updated = user
                    updated.status = .right(code + 1)
                    return OpticsEvaluationResult(
                        haskellExpression: "user & status . _Right %~ (+ 1)",
                        beforeDisplay: user.status.haskellLiteral,
                        afterDisplay: updated.status.haskellLiteral,
                        nextRecord: updated,
                        didMutate: true,
                        isSafeNoOp: false,
                        sharedSiblingCount: 4,
                        totalSiblingCount: 5
                    )
                }
            } else {
                let expr = prismOp == .preview
                    ? "user ^? status . _Right"
                    : "user & status . _Right %~ (+ 1)"
                return OpticsEvaluationResult(
                    haskellExpression: expr,
                    beforeDisplay: user.status.haskellLiteral,
                    afterDisplay: prismOp == .preview ? "Nothing" : "\(user.status.haskellLiteral)  (No-Op)",
                    nextRecord: user,
                    didMutate: false,
                    isSafeNoOp: true,
                    sharedSiblingCount: 5,
                    totalSiblingCount: 5
                )
            }

        case .statusLeft:
            if case .left(let msg) = user.status {
                if prismOp == .preview {
                    return OpticsEvaluationResult(
                        haskellExpression: "user ^? status . _Left",
                        beforeDisplay: user.status.haskellLiteral,
                        afterDisplay: "Just \"\(msg)\"",
                        nextRecord: user,
                        didMutate: false,
                        isSafeNoOp: false,
                        sharedSiblingCount: 5,
                        totalSiblingCount: 5
                    )
                } else {
                    var updated = user
                    updated.status = .left(msg.uppercased())
                    return OpticsEvaluationResult(
                        haskellExpression: "user & status . _Left %~ map toUpper",
                        beforeDisplay: user.status.haskellLiteral,
                        afterDisplay: updated.status.haskellLiteral,
                        nextRecord: updated,
                        didMutate: true,
                        isSafeNoOp: false,
                        sharedSiblingCount: 4,
                        totalSiblingCount: 5
                    )
                }
            } else {
                let expr = prismOp == .preview
                    ? "user ^? status . _Left"
                    : "user & status . _Left %~ map toUpper"
                return OpticsEvaluationResult(
                    haskellExpression: expr,
                    beforeDisplay: user.status.haskellLiteral,
                    afterDisplay: prismOp == .preview ? "Nothing" : "\(user.status.haskellLiteral)  (No-Op)",
                    nextRecord: user,
                    didMutate: false,
                    isSafeNoOp: true,
                    sharedSiblingCount: 5,
                    totalSiblingCount: 5
                )
            }
        }
    }

    private func evaluateTraversal() -> OpticsEvaluationResult {
        let matchedValues = user.scores.filter { traversalTarget.matches($0) }
        let beforeList = "[\(user.scores.map(String.init).joined(separator: ", "))]"
        if traversalOp == .toListOf {
            let focusList = "[\(matchedValues.map(String.init).joined(separator: ", "))]"
            return OpticsEvaluationResult(
                haskellExpression: "user ^.. \(traversalTarget.opticCode)",
                beforeDisplay: beforeList,
                afterDisplay: focusList,
                nextRecord: user,
                didMutate: false,
                isSafeNoOp: matchedValues.isEmpty,
                sharedSiblingCount: 5,
                totalSiblingCount: 5
            )
        } else {
            let nextScores = user.scores.map { val in
                traversalTarget.matches(val) ? traversalTransform.apply(val) : val
            }
            var updated = user
            updated.scores = nextScores
            let afterList = "[\(nextScores.map(String.init).joined(separator: ", "))]"
            return OpticsEvaluationResult(
                haskellExpression: "user & \(traversalTarget.opticCode) %~ \(traversalTransform.haskellCode)",
                beforeDisplay: beforeList,
                afterDisplay: afterList,
                nextRecord: updated,
                didMutate: updated != user,
                isSafeNoOp: matchedValues.isEmpty,
                sharedSiblingCount: 4,
                totalSiblingCount: 5
            )
        }
    }

    public var body: some View {
        let eval = evaluation

        VStack(alignment: .leading, spacing: 18) {
            modeTopBar(eval: eval)
            HairlineDivider()

            if isWideLandscape {
                HStack(alignment: .top, spacing: 24) {
                    immutableRecordTreeColumn(eval: eval)
                        .frame(maxWidth: .infinity, alignment: .topLeading)

                    Rectangle()
                        .fill(palette.hairline)
                        .frame(width: 0.5)

                    VStack(alignment: .leading, spacing: 18) {
                        opticControlsSection
                        HairlineDivider()
                        haskellReadoutAndDiffSection(eval: eval)
                    }
                    .frame(width: min(max(playgroundWidth * 0.40, 350), 430), alignment: .topLeading)
                }
            } else {
                VStack(alignment: .leading, spacing: 18) {
                    immutableRecordTreeColumn(eval: eval)
                    HairlineDivider()
                    opticControlsSection
                    HairlineDivider()
                    haskellReadoutAndDiffSection(eval: eval)
                }
            }
        }
    }

    // MARK: Mode Bar (Pure-GPU StudioLiquidSegmentedControl, ZERO matchedGeometryEffect)

    private func modeTopBar(eval: OpticsEvaluationResult) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 12) {
                StudioLiquidSegmentedControl(
                    options: OpticsLabMode.allCases,
                    selection: mode,
                    title: \.title,
                    accessibilityId: { "optics_mode_\($0.id)" },
                    onSelect: { nextMode in
                        guard mode != nextMode else { return }
                        StudioHaptics.selection()
                        mode = nextMode
                        triggerBeamSweep()
                    }
                )
                .frame(width: 310)

                Spacer(minLength: 8)

                actionButtons(eval: eval)
            }

            VStack(alignment: .leading, spacing: 10) {
                StudioLiquidSegmentedControl(
                    options: OpticsLabMode.allCases,
                    selection: mode,
                    title: \.title,
                    accessibilityId: { "optics_mode_\($0.id)" },
                    onSelect: { nextMode in
                        guard mode != nextMode else { return }
                        StudioHaptics.selection()
                        mode = nextMode
                        triggerBeamSweep()
                    }
                )

                actionButtons(eval: eval)
            }
        }
    }

    private func actionButtons(eval: OpticsEvaluationResult) -> some View {
        HStack(spacing: 8) {
            EditorialBadge("v\(revision)", tone: .neutral)

            if eval.didMutate {
                Button {
                    StudioHaptics.success()
                    EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                        user = eval.nextRecord
                        revision += 1
                    }
                    triggerBeamSweep()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.triangle.branch")
                            .font(.caption.weight(.bold))
                        Text("提交新版本")
                            .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                    }
                }
                .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                .accessibilityLabel("提交不可变更新生成新版本")
            }

            StudioResetButton(
                isDisabled: user == OpticsUserRecord() && revision == 1,
                reduceMotion: reduceMotion,
                accessibilityLabel: "重置不可变数据结构"
            ) {
                EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                    user = OpticsUserRecord()
                    revision = 1
                }
                triggerBeamSweep()
            }
        }
    }

    // MARK: Left Column — Architectural Immutable Record Card-Tree + GPU Focal Beams

    private func immutableRecordTreeColumn(eval: OpticsEvaluationResult) -> some View {
        let isRootRebuilt = eval.didMutate
        let isAddressFocused = (mode == .lens && (lensPath == .addressCity || lensPath == .addressZip))
        let isNameFocused = (mode == .lens && lensPath == .name)
        let isBadgeFocused = (mode == .prism && prismTarget.isBadge)
        let isStatusFocused = (mode == .prism && !prismTarget.isBadge)
        let isScoresFocused = (mode == .traversal)

        let activeBranchIndex: Int = {
            if isNameFocused { return 0 }
            if isAddressFocused { return 1 }
            if isScoresFocused { return 2 }
            if isBadgeFocused { return 3 }
            return 4
        }()

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("不可变数据树 · User")
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)

                Spacer(minLength: 4)

                if eval.isSafeNoOp {
                    EditorialBadge("安全空操作 · No-Op", tone: .neutral, systemImage: "shield.checkmark")
                } else if eval.didMutate {
                    EditorialBadge(
                        "共享 \(eval.sharedSiblingCount)/\(eval.totalSiblingCount) 节点",
                        tone: .verified,
                        systemImage: "link"
                    )
                }
            }

            // Root Record Card (`User`)
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Text(isRootRebuilt ? "User'" : "User")
                        .font(EditorialFonts.scaledCode(14, weight: .bold, scale: fontScale))
                        .foregroundStyle(isRootRebuilt ? palette.accent : palette.ink)

                    Text(":: User")
                        .font(EditorialFonts.scaledCode(12, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)

                    Spacer(minLength: 4)

                    if isRootRebuilt {
                        opticsNodeTag("重建脊柱", color: palette.accent, tint: palette.accentTint)
                    } else {
                        opticsNodeTag("原引用 #\(revision)", color: palette.verified, tint: palette.verifiedTint)
                    }
                }

                // Animated GPU Focus Beam spine routing into active field
                OpticsFocusBeamCanvas(
                    progress: beamProgress,
                    branchIndex: activeBranchIndex,
                    isNoOp: eval.isSafeNoOp,
                    accentColor: palette.accent,
                    hairlineColor: palette.structuralRule.opacity(0.45)
                )
                .frame(height: 22)
                .allowsHitTesting(false)

                // Top Row: _name & _role
                HStack(spacing: 10) {
                    opticsLeafCard(
                        field: "_name",
                        beforeValue: "\"\(user.name)\"",
                        afterValue: isNameFocused && eval.didMutate ? "\"\(eval.nextRecord.name)\"" : nil,
                        isFocused: isNameFocused,
                        isShared: eval.didMutate && !isNameFocused,
                        isNoOp: false
                    )

                    opticsLeafCard(
                        field: "_role",
                        beforeValue: "\"\(user.role)\"",
                        afterValue: nil,
                        isFocused: false,
                        isShared: eval.didMutate,
                        isNoOp: false
                    )
                }

                nestedAddressCard(eval: eval, isAddressFocused: isAddressFocused)

                traversalScoresCard(eval: eval, isScoresFocused: isScoresFocused)

                sumTypesRow(
                    eval: eval,
                    isBadgeFocused: isBadgeFocused,
                    isStatusFocused: isStatusFocused
                )
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .fill(palette.folio)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(
                        isRootRebuilt ? palette.accent.opacity(0.55) : palette.hairline,
                        lineWidth: isRootRebuilt ? 1.2 : 0.75
                    )
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        }
    }

    private func nestedAddressCard(
        eval: OpticsEvaluationResult,
        isAddressFocused: Bool
    ) -> some View {
        let isAddressRebuilt = isAddressFocused && eval.didMutate
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("_address")
                    .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale))
                    .foregroundStyle(isAddressFocused ? palette.accent : palette.secondaryInk)

                Text(isAddressRebuilt ? "= Address'" : "= Address")
                    .font(EditorialFonts.scaledCode(12, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)

                Spacer(minLength: 4)

                if isAddressRebuilt {
                    opticsNodeTag("重建脊柱", color: palette.accent, tint: palette.accentTint)
                } else if eval.didMutate && !isAddressFocused {
                    opticsNodeTag("共享引用", color: palette.verified, tint: palette.verifiedTint)
                }
            }

            HStack(spacing: 10) {
                let cityFocused = (mode == .lens && lensPath == .addressCity)
                let zipFocused = (mode == .lens && lensPath == .addressZip)

                opticsLeafCard(
                    field: "_city",
                    beforeValue: "\"\(user.address.city)\"",
                    afterValue: cityFocused && eval.didMutate ? "\"\(eval.nextRecord.address.city)\"" : nil,
                    isFocused: cityFocused,
                    isShared: eval.didMutate && !cityFocused,
                    isNoOp: false
                )

                opticsLeafCard(
                    field: "_zip",
                    beforeValue: "\"\(user.address.zip)\"",
                    afterValue: zipFocused && eval.didMutate ? "\"\(eval.nextRecord.address.zip)\"" : nil,
                    isFocused: zipFocused,
                    isShared: eval.didMutate && !zipFocused,
                    isNoOp: false
                )
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(isAddressFocused ? palette.accentTint.opacity(0.65) : palette.linen.opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(
                    isAddressFocused ? palette.accent.opacity(0.75) : palette.hairline,
                    lineWidth: isAddressFocused ? 1.25 : 0.7
                )
        )
    }

    private func traversalScoresCard(
        eval: OpticsEvaluationResult,
        isScoresFocused: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("_scores")
                    .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale))
                    .foregroundStyle(isScoresFocused ? palette.accent : palette.secondaryInk)
                Text(":: [Int]")
                    .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                Spacer(minLength: 4)
                if isScoresFocused {
                    let hitCount = user.scores.filter { traversalTarget.matches($0) }.count
                    opticsNodeTag("聚焦 \(hitCount) 项", color: palette.accent, tint: palette.accentTint)
                } else if eval.didMutate {
                    opticsNodeTag("共享引用", color: palette.verified, tint: palette.verifiedTint)
                }
            }

            HStack(spacing: 8) {
                ForEach(Array(user.scores.enumerated()), id: \.offset) { idx, val in
                    let hit = isScoresFocused && traversalTarget.matches(val)
                    let nextVal = eval.nextRecord.scores[idx]
                    let changed = hit && eval.didMutate && nextVal != val

                    VStack(spacing: 3) {
                        Text(changed ? "\(val)→\(nextVal)" : "\(val)")
                            .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale).monospacedDigit())
                            .foregroundStyle(hit ? palette.accent : palette.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)

                        Text("[\(idx)]")
                            .font(EditorialFonts.scaledCode(10, weight: .medium, scale: fontScale).monospacedDigit())
                            .foregroundStyle(hit ? palette.accent.opacity(0.8) : palette.mutedInk)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .fill(hit ? palette.accentTint : palette.elevatedSurface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .strokeBorder(
                                hit ? palette.accent : palette.hairline,
                                lineWidth: hit ? 1.35 : 0.7
                            )
                    )
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(isScoresFocused ? palette.accentTint.opacity(0.45) : palette.linen.opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(
                    isScoresFocused ? palette.accent.opacity(0.75) : palette.hairline,
                    lineWidth: isScoresFocused ? 1.25 : 0.7
                )
        )
    }

    @ViewBuilder
    private func sumTypesRow(
        eval: OpticsEvaluationResult,
        isBadgeFocused: Bool,
        isStatusFocused: Bool
    ) -> some View {
        let badgeCard = prismSumTypeCard(
            field: "_badge",
            typeTag: "Maybe String",
            beforeValue: user.badge.haskellLiteral,
            afterValue: isBadgeFocused && eval.didMutate ? eval.nextRecord.badge.haskellLiteral : nil,
            isFocused: isBadgeFocused,
            isShared: eval.didMutate && !isBadgeFocused,
            isNoOp: isBadgeFocused && eval.isSafeNoOp,
            toggleLabel: user.badge == .nothing ? "切为 Just" : "切为 Nothing"
        ) {
            StudioHaptics.selection()
            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                user.badge = (user.badge == .nothing) ? .just("λ") : .nothing
            }
            triggerBeamSweep()
        }

        let statusCard = prismSumTypeCard(
            field: "_status",
            typeTag: "Either String Int",
            beforeValue: user.status.haskellLiteral,
            afterValue: isStatusFocused && eval.didMutate ? eval.nextRecord.status.haskellLiteral : nil,
            isFocused: isStatusFocused,
            isShared: eval.didMutate && !isStatusFocused,
            isNoOp: isStatusFocused && eval.isSafeNoOp,
            toggleLabel: {
                if case .right = user.status { return "切为 Left" }
                return "切为 Right"
            }()
        ) {
            StudioHaptics.selection()
            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                if case .right = user.status {
                    user.status = .left("timeout")
                } else {
                    user.status = .right(200)
                }
            }
            triggerBeamSweep()
        }

        if isCompactNarrow {
            VStack(spacing: 10) {
                badgeCard
                statusCard
            }
        } else {
            HStack(spacing: 10) {
                badgeCard
                statusCard
            }
        }
    }

    private func opticsNodeTag(_ text: String, color: Color, tint: Color) -> some View {
        Text(text)
            .font(EditorialFonts.scaledCode(10.5, weight: .semibold, scale: fontScale))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule(style: .continuous).fill(tint))
            .lineLimit(1)
    }

    private func opticsLeafCard(
        field: String,
        beforeValue: String,
        afterValue: String?,
        isFocused: Bool,
        isShared: Bool,
        isNoOp: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text(field)
                    .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(isFocused ? palette.accent : palette.mutedInk)
                Spacer(minLength: 2)
                if isFocused {
                    Image(systemName: "scope")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(palette.accent)
                } else if isShared {
                    opticsNodeTag("共享", color: palette.verified, tint: palette.verifiedTint)
                }
            }

            if let afterValue, afterValue != beforeValue {
                HStack(spacing: 5) {
                    Text(beforeValue)
                        .font(EditorialFonts.scaledCode(12, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                        .strikethrough(true, color: palette.mutedInk.opacity(0.7))
                        .lineLimit(1)
                    Text("→")
                        .font(EditorialFonts.scaledCode(11.5, weight: .bold, scale: fontScale))
                        .foregroundStyle(palette.accent)
                    Text(afterValue)
                        .font(EditorialFonts.scaledCode(12.5, weight: .bold, scale: fontScale))
                        .foregroundStyle(palette.accent)
                        .lineLimit(1)
                }
                .minimumScaleFactor(0.78)
            } else {
                Text(beforeValue)
                    .font(EditorialFonts.scaledCode(13, weight: .semibold, scale: fontScale))
                    .foregroundStyle(isFocused ? palette.accent : palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(isFocused ? palette.accentTint : palette.elevatedSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(
                    isFocused ? palette.accent : (isShared ? palette.verified.opacity(0.45) : palette.hairline),
                    style: StrokeStyle(lineWidth: isFocused ? 1.35 : 0.75, dash: isNoOp ? [4, 3] : [])
                )
        )
    }

    private func prismSumTypeCard(
        field: String,
        typeTag: String,
        beforeValue: String,
        afterValue: String?,
        isFocused: Bool,
        isShared: Bool,
        isNoOp: Bool,
        toggleLabel: String,
        onToggle: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 4) {
                Text(field)
                    .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(isFocused ? (isNoOp ? palette.mutedInk : palette.accent) : palette.mutedInk)
                Spacer(minLength: 2)
                if isFocused && isNoOp {
                    opticsNodeTag("No-Op", color: palette.mutedInk, tint: palette.linen)
                } else if isShared {
                    opticsNodeTag("共享", color: palette.verified, tint: palette.verifiedTint)
                }
            }

            if let afterValue, afterValue != beforeValue {
                Text("\(beforeValue) → \(afterValue)")
                    .font(EditorialFonts.scaledCode(12, weight: .bold, scale: fontScale))
                    .foregroundStyle(palette.accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            } else {
                Text(beforeValue)
                    .font(EditorialFonts.scaledCode(12.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(isFocused && !isNoOp ? palette.accent : palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Button(action: onToggle) {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.caption2.weight(.semibold))
                    Text(toggleLabel)
                        .font(EditorialFonts.scaled(11.5, weight: .semibold, scale: fontScale))
                }
                .foregroundStyle(palette.accent)
                .padding(.horizontal, 11)
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .background(Capsule(style: .continuous).fill(palette.accentTint))
            }
            .buttonStyle(StudioTactileButtonStyle())
            .accessibilityLabel("\(field) \(typeTag) \(toggleLabel)")
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(isFocused && !isNoOp ? palette.accentTint : palette.elevatedSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(
                    isFocused ? (isNoOp ? palette.mutedInk.opacity(0.65) : palette.accent) : (isShared ? palette.verified.opacity(0.45) : palette.hairline),
                    style: StrokeStyle(lineWidth: isFocused ? 1.35 : 0.75, dash: isNoOp ? [5, 3] : [])
                )
        )
    }

    // MARK: Right Column Top — Optic Path & Operation Controls

    private var opticControlsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch mode {
            case .lens:
                lensControlsGroup
            case .prism:
                prismControlsGroup
            case .traversal:
                traversalControlsGroup
            }
        }
    }

    @ViewBuilder
    private var lensControlsGroup: some View {
        controlGroup(title: "Lens 路径组合") {
            EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(OpticsLensPath.allCases) { path in
                    opticChip(path.haskellPath, isSelected: lensPath == path) {
                        lensPath = path
                        lensSetChoiceIndex = 0
                        triggerBeamSweep()
                    }
                }
            }
        }

        controlGroup(title: "算子") {
            EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(OpticsLensOp.allCases) { op in
                    opticChip(op.title, isSelected: lensOp == op) {
                        lensOp = op
                        triggerBeamSweep()
                    }
                }
            }
        }

        if lensOp == .set {
            controlGroup(title: "目标新值") {
                EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                    ForEach(Array(lensPath.presetSetValues.enumerated()), id: \.offset) { idx, val in
                        opticChip("\"\(val)\"", isSelected: lensSetChoiceIndex == idx) {
                            lensSetChoiceIndex = idx
                            triggerBeamSweep()
                        }
                    }
                }
            }
        } else if lensOp == .over {
            controlGroup(title: "映射函数") {
                EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                    ForEach(OpticsStringTransform.allCases) { fn in
                        opticChip(fn.haskellCode, isSelected: lensTransform == fn) {
                            lensTransform = fn
                            triggerBeamSweep()
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var prismControlsGroup: some View {
        controlGroup(title: "Prism 分支路径") {
            EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(OpticsPrismTarget.allCases) { target in
                    opticChip(target.opticCode, isSelected: prismTarget == target) {
                        prismTarget = target
                        triggerBeamSweep()
                    }
                }
            }
        }

        controlGroup(title: "算子") {
            EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(OpticsPrismOp.allCases) { op in
                    opticChip(op.title, isSelected: prismOp == op) {
                        prismOp = op
                        triggerBeamSweep()
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var traversalControlsGroup: some View {
        controlGroup(title: "Traversal 多焦点路径") {
            EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(OpticsTraversalTarget.allCases) { target in
                    opticChip(target.opticCode, isSelected: traversalTarget == target) {
                        traversalTarget = target
                        triggerBeamSweep()
                    }
                }
            }
        }

        controlGroup(title: "算子") {
            EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(OpticsTraversalOp.allCases) { op in
                    opticChip(op.title, isSelected: traversalOp == op) {
                        traversalOp = op
                        triggerBeamSweep()
                    }
                }
            }
        }

        if traversalOp == .over {
            controlGroup(title: "批量变换") {
                EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                    ForEach(OpticsIntTransform.allCases) { fn in
                        opticChip(fn.haskellCode, isSelected: traversalTransform == fn) {
                            traversalTransform = fn
                            triggerBeamSweep()
                        }
                    }
                }
            }
        }
    }

    private func controlGroup<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.secondaryInk)
            content()
        }
    }

    private func opticChip(_ label: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            StudioHaptics.selection()
            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                action()
            }
        } label: {
            Text(label)
                .font(EditorialFonts.scaledCode(12, weight: isSelected ? .bold : .medium, scale: fontScale))
                .foregroundStyle(isSelected ? palette.tintedSelectionInk : palette.ink)
                .padding(.horizontal, 11)
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .fill(isSelected ? palette.tintedSelectionFill : palette.elevatedSurface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .strokeBorder(
                            isSelected ? palette.tintedSelectionBorder : palette.hairline,
                            lineWidth: isSelected ? 1.0 : 0.75
                        )
                )
        }
        .buttonStyle(StudioTactileButtonStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: Right Column Bottom — Live Control.Lens Formula + Immutable Diff

    private func haskellReadoutAndDiffSection(eval: OpticsEvaluationResult) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Control.Lens 表达式")
                .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.secondaryInk)

            VStack(alignment: .leading, spacing: 8) {
                Text(HaskellSyntaxHighlighter.highlight(eval.haskellExpression))
                    .font(EditorialFonts.scaledCode(13, weight: .medium, scale: fontScale))
                    .fixedSize(horizontal: false, vertical: true)

                HairlineDivider()

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(eval.beforeDisplay)
                        .font(EditorialFonts.scaledCode(12.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(1)

                    Image(systemName: "arrow.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(eval.isSafeNoOp ? palette.mutedInk : palette.accent)

                    Text(eval.afterDisplay)
                        .font(EditorialFonts.scaledCode(12.5, weight: .bold, scale: fontScale))
                        .foregroundStyle(eval.isSafeNoOp ? palette.mutedInk : (eval.didMutate ? palette.verified : palette.accent))
                        .lineLimit(1)
                }
                .minimumScaleFactor(0.82)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .fill(palette.codeWell)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 0.75)
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        }
    }

    private func triggerBeamSweep() {
        guard !reduceMotion else {
            beamProgress = 1.0
            return
        }
        let next = floor(beamProgress) + 1.0
        withAnimation(.easeOut(duration: 0.42)) {
            beamProgress = next
        }
    }
}

/// One-shot Animatable GPU focus beam canvas linking `User` spine down into the focused field (zero idle timers).
private struct OpticsFocusBeamCanvas: View, Animatable {
    var progress: CGFloat
    let branchIndex: Int
    let isNoOp: Bool
    let accentColor: Color
    let hairlineColor: Color

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { context, size in
            guard size.width > 40, size.height > 8 else { return }
            let startX = size.width * 0.16
            let anchors: [CGFloat] = [0.22, 0.36, 0.50, 0.68, 0.84]
            let clampedIdx = min(max(branchIndex, 0), anchors.count - 1)
            let endX = size.width * anchors[clampedIdx]

            // Quiet architectural rail across all 5 field ports
            var rail = Path()
            rail.move(to: CGPoint(x: startX, y: 2))
            rail.addLine(to: CGPoint(x: startX, y: size.height * 0.5))
            rail.addLine(to: CGPoint(x: size.width * 0.84, y: size.height * 0.5))
            context.stroke(rail, with: .color(hairlineColor), style: StrokeStyle(lineWidth: 1.0, lineCap: .round))

            // Illuminated GPU focal beam to active branch
            var beam = Path()
            beam.move(to: CGPoint(x: startX, y: 2))
            beam.addLine(to: CGPoint(x: startX, y: size.height * 0.5))
            beam.addLine(to: CGPoint(x: endX, y: size.height * 0.5))
            beam.addLine(to: CGPoint(x: endX, y: size.height - 2))

            let rawFrac = progress - floor(progress)
            let trimEnd: CGFloat = (rawFrac > 0.005 && rawFrac < 0.995) ? rawFrac : 1.0
            let trimmed = beam.trimmedPath(from: 0, to: trimEnd)

            context.stroke(
                trimmed,
                with: .color(isNoOp ? hairlineColor : accentColor),
                style: StrokeStyle(
                    lineWidth: isNoOp ? 1.5 : 2.1,
                    lineCap: .round,
                    lineJoin: .round,
                    dash: isNoOp ? [4, 4] : []
                )
            )

            // Crisp focal endpoint jewel
            if trimEnd >= 0.92 {
                let dotR: CGFloat = 3.2
                let rect = CGRect(x: endX - dotR, y: size.height - 2 - dotR, width: dotR * 2, height: dotR * 2)
                context.fill(Path(ellipseIn: rect), with: .color(isNoOp ? hairlineColor : accentColor))
            }
        }
    }
}


import Foundation

// MARK: - Top-Level Bodymovin v5 Animation Model

/// Root Bodymovin / Lottie v5 JSON document model.
/// Designed for zero-dependency native iPadOS 17.0+ rendering with resilient decoding
/// for both static (`a == 0`) and keyframed (`a == 1`) properties.
public struct LottieAnimationData: Codable, Sendable {
    public let version: String
    public let frameRate: Double
    public let inPoint: Double
    public let outPoint: Double
    public let width: Double
    public let height: Double
    public let name: String?
    public let layers: [LottieLayer]

    // Pre-indexed once at decode time to avoid per-frame allocations during rendering.
    public let layersByIndex: [Int: LottieLayer]
    public let renderableShapeLayers: [LottieLayer]

    public var totalFrames: Double {
        max(1.0, outPoint - inPoint)
    }

    public var duration: Double {
        guard frameRate > 0 else { return 1.0 }
        return totalFrames / frameRate
    }

    enum CodingKeys: String, CodingKey {
        case version = "v"
        case frameRate = "fr"
        case inPoint = "ip"
        case outPoint = "op"
        case width = "w"
        case height = "h"
        case name = "nm"
        case layers
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.version = (try? c.decode(String.self, forKey: .version)) ?? "5.7.4"
        self.frameRate = (try? c.decode(Double.self, forKey: .frameRate)) ?? 60.0
        self.inPoint = (try? c.decode(Double.self, forKey: .inPoint)) ?? 0.0
        self.outPoint = (try? c.decode(Double.self, forKey: .outPoint)) ?? 60.0
        self.width = (try? c.decode(Double.self, forKey: .width)) ?? 200.0
        self.height = (try? c.decode(Double.self, forKey: .height)) ?? 200.0
        self.name = try? c.decode(String.self, forKey: .name)
        let decodedLayers = (try? c.decode([LottieLayer].self, forKey: .layers)) ?? []
        self.layers = decodedLayers

        var map: [Int: LottieLayer] = [:]
        map.reserveCapacity(decodedLayers.count)
        for layer in decodedLayers {
            if let idx = layer.index {
                map[idx] = layer
            }
        }
        self.layersByIndex = map
        self.renderableShapeLayers = decodedLayers.reversed().filter { !$0.hidden && $0.type == 4 }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(version, forKey: .version)
        try c.encode(frameRate, forKey: .frameRate)
        try c.encode(inPoint, forKey: .inPoint)
        try c.encode(outPoint, forKey: .outPoint)
        try c.encode(width, forKey: .width)
        try c.encode(height, forKey: .height)
        try c.encodeIfPresent(name, forKey: .name)
        try c.encode(layers, forKey: .layers)
    }
}

// MARK: - Layer

public struct LottieLayer: Codable, Sendable {
    public let index: Int?
    public let type: Int
    public let name: String?
    public let parentIndex: Int?
    public let transform: LottieTransform
    public let shapes: [LottieShapeItem]
    public let inPoint: Double
    public let outPoint: Double
    public let startTime: Double
    public let stretch: Double
    public let hidden: Bool

    enum CodingKeys: String, CodingKey {
        case index = "ind"
        case type = "ty"
        case name = "nm"
        case parentIndex = "parent"
        case transform = "ks"
        case shapes
        case inPoint = "ip"
        case outPoint = "op"
        case startTime = "st"
        case stretch = "sr"
        case hidden = "hd"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.index = try? c.decode(Int.self, forKey: .index)
        self.type = (try? c.decode(Int.self, forKey: .type)) ?? 4
        self.name = try? c.decode(String.self, forKey: .name)
        self.parentIndex = try? c.decode(Int.self, forKey: .parentIndex)
        self.transform = (try? c.decode(LottieTransform.self, forKey: .transform)) ?? .identity
        self.shapes = (try? c.decode([LottieShapeItem].self, forKey: .shapes)) ?? []
        self.inPoint = (try? c.decode(Double.self, forKey: .inPoint)) ?? 0.0
        self.outPoint = (try? c.decode(Double.self, forKey: .outPoint)) ?? 60.0
        self.startTime = (try? c.decode(Double.self, forKey: .startTime)) ?? 0.0
        self.stretch = (try? c.decode(Double.self, forKey: .stretch)) ?? 1.0
        self.hidden = (try? c.decode(Bool.self, forKey: .hidden)) ?? false
    }
}

// MARK: - Transform

public struct LottieTransform: Codable, Sendable {
    public let opacity: LottieAnimatedScalar
    public let rotation: LottieAnimatedScalar
    public let position: LottieAnimatedVector
    public let anchorPoint: LottieAnimatedVector
    public let scale: LottieAnimatedVector
    public let skew: LottieAnimatedScalar?
    public let skewAxis: LottieAnimatedScalar?

    public static let identity = LottieTransform(
        opacity: .constant(100.0),
        rotation: .constant(0.0),
        position: .constant([0.0, 0.0]),
        anchorPoint: .constant([0.0, 0.0]),
        scale: .constant([100.0, 100.0]),
        skew: nil,
        skewAxis: nil
    )

    public init(
        opacity: LottieAnimatedScalar,
        rotation: LottieAnimatedScalar,
        position: LottieAnimatedVector,
        anchorPoint: LottieAnimatedVector,
        scale: LottieAnimatedVector,
        skew: LottieAnimatedScalar? = nil,
        skewAxis: LottieAnimatedScalar? = nil
    ) {
        self.opacity = opacity
        self.rotation = rotation
        self.position = position
        self.anchorPoint = anchorPoint
        self.scale = scale
        self.skew = skew
        self.skewAxis = skewAxis
    }

    enum CodingKeys: String, CodingKey {
        case opacity = "o"
        case rotation = "r"
        case rotationZ = "rz"
        case position = "p"
        case anchorPoint = "a"
        case scale = "s"
        case skew = "sk"
        case skewAxis = "sa"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.opacity = (try? c.decode(LottieAnimatedScalar.self, forKey: .opacity)) ?? .constant(100.0)
        if let rot = try? c.decode(LottieAnimatedScalar.self, forKey: .rotation) {
            self.rotation = rot
        } else if let rotZ = try? c.decode(LottieAnimatedScalar.self, forKey: .rotationZ) {
            self.rotation = rotZ
        } else {
            self.rotation = .constant(0.0)
        }
        self.position = (try? c.decode(LottieAnimatedVector.self, forKey: .position)) ?? .constant([0.0, 0.0])
        self.anchorPoint = (try? c.decode(LottieAnimatedVector.self, forKey: .anchorPoint)) ?? .constant([0.0, 0.0])
        self.scale = (try? c.decode(LottieAnimatedVector.self, forKey: .scale)) ?? .constant([100.0, 100.0])
        self.skew = try? c.decode(LottieAnimatedScalar.self, forKey: .skew)
        self.skewAxis = try? c.decode(LottieAnimatedScalar.self, forKey: .skewAxis)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(opacity, forKey: .opacity)
        try c.encode(rotation, forKey: .rotation)
        try c.encode(position, forKey: .position)
        try c.encode(anchorPoint, forKey: .anchorPoint)
        try c.encode(scale, forKey: .scale)
        try c.encodeIfPresent(skew, forKey: .skew)
        try c.encodeIfPresent(skewAxis, forKey: .skewAxis)
    }
}

// MARK: - Keyframe Easing & Generic Keyframe

public struct LottieEasingTangent: Codable, Sendable {
    public let x: Double
    public let y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    enum CodingKeys: String, CodingKey {
        case x
        case y
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.x = LottieDecodeHelpers.decodeFirstDouble(from: c, forKey: .x) ?? 0.5
        self.y = LottieDecodeHelpers.decodeFirstDouble(from: c, forKey: .y) ?? 0.5
    }
}

public struct LottieNumericKeyframe: Codable, Sendable {
    public let time: Double
    public let startValue: [Double]
    public let endValue: [Double]?
    public let outTangent: LottieEasingTangent?
    public let inTangent: LottieEasingTangent?
    public let hold: Bool

    enum CodingKeys: String, CodingKey {
        case time = "t"
        case startValue = "s"
        case endValue = "e"
        case outTangent = "o"
        case inTangent = "i"
        case hold = "h"
    }

    public init(
        time: Double,
        startValue: [Double],
        endValue: [Double]? = nil,
        outTangent: LottieEasingTangent? = nil,
        inTangent: LottieEasingTangent? = nil,
        hold: Bool = false
    ) {
        self.time = time
        self.startValue = startValue
        self.endValue = endValue
        self.outTangent = outTangent
        self.inTangent = inTangent
        self.hold = hold
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.time = (try? c.decode(Double.self, forKey: .time)) ?? 0.0
        self.startValue = LottieDecodeHelpers.decodeDoubleArray(from: c, forKey: .startValue) ?? []
        self.endValue = LottieDecodeHelpers.decodeDoubleArray(from: c, forKey: .endValue)
        self.outTangent = try? c.decode(LottieEasingTangent.self, forKey: .outTangent)
        self.inTangent = try? c.decode(LottieEasingTangent.self, forKey: .inTangent)
        if let hInt = try? c.decode(Int.self, forKey: .hold) {
            self.hold = hInt != 0
        } else if let hBool = try? c.decode(Bool.self, forKey: .hold) {
            self.hold = hBool
        } else {
            self.hold = false
        }
    }
}

// MARK: - Animated Properties (Scalar, Vector, Color, Path)

public struct LottieAnimatedScalar: Codable, Sendable {
    public let isAnimated: Bool
    public let staticValue: Double
    public let keyframes: [LottieNumericKeyframe]

    public static func constant(_ value: Double) -> LottieAnimatedScalar {
        LottieAnimatedScalar(isAnimated: false, staticValue: value, keyframes: [])
    }

    public init(isAnimated: Bool, staticValue: Double, keyframes: [LottieNumericKeyframe]) {
        self.isAnimated = isAnimated
        self.staticValue = staticValue
        self.keyframes = keyframes
    }

    enum CodingKeys: String, CodingKey {
        case animated = "a"
        case value = "k"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let aFlag = (try? c.decode(Int.self, forKey: .animated)) ?? 0
        if aFlag == 1, let kfs = try? c.decode([LottieNumericKeyframe].self, forKey: .value), !kfs.isEmpty {
            self.isAnimated = true
            self.staticValue = kfs.first?.startValue.first ?? 0.0
            self.keyframes = kfs
        } else if let d = LottieDecodeHelpers.decodeFirstDouble(from: c, forKey: .value) {
            self.isAnimated = false
            self.staticValue = d
            self.keyframes = []
        } else if let kfs = try? c.decode([LottieNumericKeyframe].self, forKey: .value), !kfs.isEmpty {
            self.isAnimated = true
            self.staticValue = kfs.first?.startValue.first ?? 0.0
            self.keyframes = kfs
        } else {
            self.isAnimated = false
            self.staticValue = 0.0
            self.keyframes = []
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(isAnimated ? 1 : 0, forKey: .animated)
        if isAnimated {
            try c.encode(keyframes, forKey: .value)
        } else {
            try c.encode(staticValue, forKey: .value)
        }
    }
}

public struct LottieAnimatedVector: Codable, Sendable {
    public let isAnimated: Bool
    public let isSeparated: Bool
    public let staticValue: [Double]
    public let keyframes: [LottieNumericKeyframe]
    public let separatedX: LottieAnimatedScalar?
    public let separatedY: LottieAnimatedScalar?

    public static func constant(_ value: [Double]) -> LottieAnimatedVector {
        LottieAnimatedVector(
            isAnimated: false,
            isSeparated: false,
            staticValue: value,
            keyframes: [],
            separatedX: nil,
            separatedY: nil
        )
    }

    public init(
        isAnimated: Bool,
        isSeparated: Bool,
        staticValue: [Double],
        keyframes: [LottieNumericKeyframe],
        separatedX: LottieAnimatedScalar?,
        separatedY: LottieAnimatedScalar?
    ) {
        self.isAnimated = isAnimated
        self.isSeparated = isSeparated
        self.staticValue = staticValue
        self.keyframes = keyframes
        self.separatedX = separatedX
        self.separatedY = separatedY
    }

    enum CodingKeys: String, CodingKey {
        case animated = "a"
        case value = "k"
        case separated = "s"
        case x
        case y
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let separated = (try? c.decode(Bool.self, forKey: .separated)) ?? false
        if separated,
           let sx = try? c.decode(LottieAnimatedScalar.self, forKey: .x),
           let sy = try? c.decode(LottieAnimatedScalar.self, forKey: .y) {
            self.isAnimated = sx.isAnimated || sy.isAnimated
            self.isSeparated = true
            self.staticValue = [sx.staticValue, sy.staticValue]
            self.keyframes = []
            self.separatedX = sx
            self.separatedY = sy
            return
        }

        self.isSeparated = false
        self.separatedX = nil
        self.separatedY = nil

        let aFlag = (try? c.decode(Int.self, forKey: .animated)) ?? 0
        if aFlag == 1, let kfs = try? c.decode([LottieNumericKeyframe].self, forKey: .value), !kfs.isEmpty {
            self.isAnimated = true
            self.staticValue = kfs.first?.startValue ?? [0.0, 0.0]
            self.keyframes = kfs
        } else if let arr = LottieDecodeHelpers.decodeDoubleArray(from: c, forKey: .value) {
            self.isAnimated = false
            self.staticValue = arr
            self.keyframes = []
        } else if let kfs = try? c.decode([LottieNumericKeyframe].self, forKey: .value), !kfs.isEmpty {
            self.isAnimated = true
            self.staticValue = kfs.first?.startValue ?? [0.0, 0.0]
            self.keyframes = kfs
        } else {
            self.isAnimated = false
            self.staticValue = [0.0, 0.0]
            self.keyframes = []
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        if isSeparated, let sx = separatedX, let sy = separatedY {
            try c.encode(true, forKey: .separated)
            try c.encode(sx, forKey: .x)
            try c.encode(sy, forKey: .y)
        } else {
            try c.encode(isAnimated ? 1 : 0, forKey: .animated)
            if isAnimated {
                try c.encode(keyframes, forKey: .value)
            } else {
                try c.encode(staticValue, forKey: .value)
            }
        }
    }
}

public struct LottieAnimatedColor: Codable, Sendable {
    public let isAnimated: Bool
    public let staticValue: [Double]
    public let keyframes: [LottieNumericKeyframe]

    public static func constant(_ rgba: [Double]) -> LottieAnimatedColor {
        LottieAnimatedColor(isAnimated: false, staticValue: rgba, keyframes: [])
    }

    public init(isAnimated: Bool, staticValue: [Double], keyframes: [LottieNumericKeyframe]) {
        self.isAnimated = isAnimated
        self.staticValue = staticValue
        self.keyframes = keyframes
    }

    enum CodingKeys: String, CodingKey {
        case animated = "a"
        case value = "k"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let aFlag = (try? c.decode(Int.self, forKey: .animated)) ?? 0
        if aFlag == 1, let kfs = try? c.decode([LottieNumericKeyframe].self, forKey: .value), !kfs.isEmpty {
            self.isAnimated = true
            self.staticValue = kfs.first?.startValue ?? [0.0, 0.0, 0.0, 1.0]
            self.keyframes = kfs
        } else if let arr = LottieDecodeHelpers.decodeDoubleArray(from: c, forKey: .value) {
            self.isAnimated = false
            self.staticValue = arr
            self.keyframes = []
        } else if let kfs = try? c.decode([LottieNumericKeyframe].self, forKey: .value), !kfs.isEmpty {
            self.isAnimated = true
            self.staticValue = kfs.first?.startValue ?? [0.0, 0.0, 0.0, 1.0]
            self.keyframes = kfs
        } else {
            self.isAnimated = false
            self.staticValue = [0.0, 0.0, 0.0, 1.0]
            self.keyframes = []
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(isAnimated ? 1 : 0, forKey: .animated)
        if isAnimated {
            try c.encode(keyframes, forKey: .value)
        } else {
            try c.encode(staticValue, forKey: .value)
        }
    }
}

// MARK: - Bezier Path & Animated Path

public struct LottieBezierShape: Codable, Sendable {
    public let closed: Bool
    public let vertices: [[Double]]
    public let inTangents: [[Double]]
    public let outTangents: [[Double]]

    public static let empty = LottieBezierShape(closed: false, vertices: [], inTangents: [], outTangents: [])

    public init(closed: Bool, vertices: [[Double]], inTangents: [[Double]], outTangents: [[Double]]) {
        self.closed = closed
        self.vertices = vertices
        self.inTangents = inTangents
        self.outTangents = outTangents
    }

    enum CodingKeys: String, CodingKey {
        case closed = "c"
        case vertices = "v"
        case inTangents = "i"
        case outTangents = "o"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.closed = (try? c.decode(Bool.self, forKey: .closed)) ?? false
        self.vertices = (try? c.decode([[Double]].self, forKey: .vertices)) ?? []
        self.inTangents = (try? c.decode([[Double]].self, forKey: .inTangents)) ?? []
        self.outTangents = (try? c.decode([[Double]].self, forKey: .outTangents)) ?? []
    }
}

public struct LottiePathKeyframe: Codable, Sendable {
    public let time: Double
    public let startShape: LottieBezierShape?
    public let endShape: LottieBezierShape?
    public let outTangent: LottieEasingTangent?
    public let inTangent: LottieEasingTangent?
    public let hold: Bool

    enum CodingKeys: String, CodingKey {
        case time = "t"
        case start = "s"
        case end = "e"
        case outTangent = "o"
        case inTangent = "i"
        case hold = "h"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.time = (try? c.decode(Double.self, forKey: .time)) ?? 0.0
        if let arr = try? c.decode([LottieBezierShape].self, forKey: .start) {
            self.startShape = arr.first
        } else {
            self.startShape = try? c.decode(LottieBezierShape.self, forKey: .start)
        }
        if let arr = try? c.decode([LottieBezierShape].self, forKey: .end) {
            self.endShape = arr.first
        } else {
            self.endShape = try? c.decode(LottieBezierShape.self, forKey: .end)
        }
        self.outTangent = try? c.decode(LottieEasingTangent.self, forKey: .outTangent)
        self.inTangent = try? c.decode(LottieEasingTangent.self, forKey: .inTangent)
        if let hInt = try? c.decode(Int.self, forKey: .hold) {
            self.hold = hInt != 0
        } else if let hBool = try? c.decode(Bool.self, forKey: .hold) {
            self.hold = hBool
        } else {
            self.hold = false
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(time, forKey: .time)
        if let s = startShape {
            try c.encode([s], forKey: .start)
        }
        if let e = endShape {
            try c.encode([e], forKey: .end)
        }
        try c.encodeIfPresent(outTangent, forKey: .outTangent)
        try c.encodeIfPresent(inTangent, forKey: .inTangent)
        if hold {
            try c.encode(1, forKey: .hold)
        }
    }
}

public struct LottieAnimatedPath: Codable, Sendable {
    public let isAnimated: Bool
    public let staticShape: LottieBezierShape
    public let keyframes: [LottiePathKeyframe]

    enum CodingKeys: String, CodingKey {
        case animated = "a"
        case value = "k"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let aFlag = (try? c.decode(Int.self, forKey: .animated)) ?? 0
        if aFlag == 1, let kfs = try? c.decode([LottiePathKeyframe].self, forKey: .value), !kfs.isEmpty {
            self.isAnimated = true
            self.staticShape = kfs.first?.startShape ?? .empty
            self.keyframes = kfs
        } else if let shape = try? c.decode(LottieBezierShape.self, forKey: .value) {
            self.isAnimated = false
            self.staticShape = shape
            self.keyframes = []
        } else if let kfs = try? c.decode([LottiePathKeyframe].self, forKey: .value), !kfs.isEmpty {
            self.isAnimated = true
            self.staticShape = kfs.first?.startShape ?? .empty
            self.keyframes = kfs
        } else {
            self.isAnimated = false
            self.staticShape = .empty
            self.keyframes = []
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(isAnimated ? 1 : 0, forKey: .animated)
        if isAnimated {
            try c.encode(keyframes, forKey: .value)
        } else {
            try c.encode(staticShape, forKey: .value)
        }
    }
}

// MARK: - Shape Items (`gr`, `rc`, `el`, `sh`, `fl`, `st`, `tm`, `tr`)

public struct LottieShapeGroup: Codable, Sendable {
    public let name: String?
    public let items: [LottieShapeItem]
    public let hidden: Bool

    enum CodingKeys: String, CodingKey {
        case name = "nm"
        case items = "it"
        case hidden = "hd"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.name = try? c.decode(String.self, forKey: .name)
        self.items = (try? c.decode([LottieShapeItem].self, forKey: .items)) ?? []
        self.hidden = (try? c.decode(Bool.self, forKey: .hidden)) ?? false
    }
}

public struct LottieRectShape: Codable, Sendable {
    public let name: String?
    public let position: LottieAnimatedVector
    public let size: LottieAnimatedVector
    public let cornerRadius: LottieAnimatedScalar
    public let direction: Int
    public let hidden: Bool

    enum CodingKeys: String, CodingKey {
        case name = "nm"
        case position = "p"
        case size = "s"
        case cornerRadius = "r"
        case direction = "d"
        case hidden = "hd"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.name = try? c.decode(String.self, forKey: .name)
        self.position = (try? c.decode(LottieAnimatedVector.self, forKey: .position)) ?? .constant([0.0, 0.0])
        self.size = (try? c.decode(LottieAnimatedVector.self, forKey: .size)) ?? .constant([0.0, 0.0])
        self.cornerRadius = (try? c.decode(LottieAnimatedScalar.self, forKey: .cornerRadius)) ?? .constant(0.0)
        self.direction = (try? c.decode(Int.self, forKey: .direction)) ?? 1
        self.hidden = (try? c.decode(Bool.self, forKey: .hidden)) ?? false
    }
}

public struct LottieEllipseShape: Codable, Sendable {
    public let name: String?
    public let position: LottieAnimatedVector
    public let size: LottieAnimatedVector
    public let direction: Int
    public let hidden: Bool

    enum CodingKeys: String, CodingKey {
        case name = "nm"
        case position = "p"
        case size = "s"
        case direction = "d"
        case hidden = "hd"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.name = try? c.decode(String.self, forKey: .name)
        self.position = (try? c.decode(LottieAnimatedVector.self, forKey: .position)) ?? .constant([0.0, 0.0])
        self.size = (try? c.decode(LottieAnimatedVector.self, forKey: .size)) ?? .constant([0.0, 0.0])
        self.direction = (try? c.decode(Int.self, forKey: .direction)) ?? 1
        self.hidden = (try? c.decode(Bool.self, forKey: .hidden)) ?? false
    }
}

public struct LottiePathShape: Codable, Sendable {
    public let name: String?
    public let path: LottieAnimatedPath
    public let direction: Int
    public let hidden: Bool

    enum CodingKeys: String, CodingKey {
        case name = "nm"
        case path = "ks"
        case direction = "d"
        case hidden = "hd"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.name = try? c.decode(String.self, forKey: .name)
        self.path = try c.decode(LottieAnimatedPath.self, forKey: .path)
        self.direction = (try? c.decode(Int.self, forKey: .direction)) ?? 1
        self.hidden = (try? c.decode(Bool.self, forKey: .hidden)) ?? false
    }
}

// MARK: - Canonical Studio Semantic Color Tokens (`@tok:<channel>`)

/// The 10 canonical semantic color channels governed by `docs/LOTTIE_DESIGN_SYSTEM.md` §3.1.
/// Parsed once from paint layer names (`@tok:<channel>`) during JSON decoding for zero-cost
/// O(1) runtime palette lookup across Light, Light HC, Dark, and Dark HC appearances.
public enum StudioLottieTokenRole: String, CaseIterable, Sendable {
    case primaryInk
    case secondaryInk
    case accentCobalt
    case accentWash
    case vermilionSignal
    case jadeVerified
    case amberWarm
    case hairlineMuted
    case surfaceWell
    case surfaceFolio

    /// Extracts a `@tok:<channel>` semantic token from a Bodymovin `nm` string at decode time.
    public static func parse(fromLayerName name: String?) -> StudioLottieTokenRole? {
        guard let name, let markerRange = name.range(of: "@tok:") else {
            return nil
        }
        let remainder = name[markerRange.upperBound...]
        let channelSlice = remainder.prefix { ch in
            ch.isASCII && (ch.isLetter || ch.isNumber || ch == "_")
        }
        guard !channelSlice.isEmpty else { return nil }
        return StudioLottieTokenRole(rawValue: String(channelSlice))
    }
}

public struct LottieFillStyle: Codable, Sendable {
    public let name: String?
    public let semanticRole: StudioLottieTokenRole?
    public let color: LottieAnimatedColor
    public let opacity: LottieAnimatedScalar
    public let fillRule: Int
    public let hidden: Bool

    enum CodingKeys: String, CodingKey {
        case name = "nm"
        case color = "c"
        case opacity = "o"
        case fillRule = "r"
        case hidden = "hd"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let decodedName = try? c.decode(String.self, forKey: .name)
        self.name = decodedName
        self.semanticRole = StudioLottieTokenRole.parse(fromLayerName: decodedName)
        self.color = (try? c.decode(LottieAnimatedColor.self, forKey: .color)) ?? .constant([0, 0, 0, 1])
        self.opacity = (try? c.decode(LottieAnimatedScalar.self, forKey: .opacity)) ?? .constant(100.0)
        self.fillRule = (try? c.decode(Int.self, forKey: .fillRule)) ?? 1
        self.hidden = (try? c.decode(Bool.self, forKey: .hidden)) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(name, forKey: .name)
        try c.encode(color, forKey: .color)
        try c.encode(opacity, forKey: .opacity)
        try c.encode(fillRule, forKey: .fillRule)
        try c.encode(hidden, forKey: .hidden)
    }
}

public struct LottieStrokeDash: Codable, Sendable {
    public let type: String
    public let value: LottieAnimatedScalar

    enum CodingKeys: String, CodingKey {
        case type = "n"
        case value = "v"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.type = (try? c.decode(String.self, forKey: .type)) ?? "d"
        self.value = (try? c.decode(LottieAnimatedScalar.self, forKey: .value)) ?? .constant(4.0)
    }
}

public struct LottieStrokeStyle: Codable, Sendable {
    public let name: String?
    public let semanticRole: StudioLottieTokenRole?
    public let color: LottieAnimatedColor
    public let opacity: LottieAnimatedScalar
    public let width: LottieAnimatedScalar
    public let lineCap: Int
    public let lineJoin: Int
    public let miterLimit: Double
    public let dashes: [LottieStrokeDash]?
    public let hidden: Bool

    enum CodingKeys: String, CodingKey {
        case name = "nm"
        case color = "c"
        case opacity = "o"
        case width = "w"
        case lineCap = "lc"
        case lineJoin = "lj"
        case miterLimit = "ml"
        case dashes = "d"
        case hidden = "hd"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let decodedName = try? c.decode(String.self, forKey: .name)
        self.name = decodedName
        self.semanticRole = StudioLottieTokenRole.parse(fromLayerName: decodedName)
        self.color = (try? c.decode(LottieAnimatedColor.self, forKey: .color)) ?? .constant([0, 0, 0, 1])
        self.opacity = (try? c.decode(LottieAnimatedScalar.self, forKey: .opacity)) ?? .constant(100.0)
        self.width = (try? c.decode(LottieAnimatedScalar.self, forKey: .width)) ?? .constant(2.0)
        self.lineCap = (try? c.decode(Int.self, forKey: .lineCap)) ?? 2
        self.lineJoin = (try? c.decode(Int.self, forKey: .lineJoin)) ?? 2
        self.miterLimit = (try? c.decode(Double.self, forKey: .miterLimit)) ?? 4.0
        self.dashes = try? c.decode([LottieStrokeDash].self, forKey: .dashes)
        self.hidden = (try? c.decode(Bool.self, forKey: .hidden)) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(name, forKey: .name)
        try c.encode(color, forKey: .color)
        try c.encode(opacity, forKey: .opacity)
        try c.encode(width, forKey: .width)
        try c.encode(lineCap, forKey: .lineCap)
        try c.encode(lineJoin, forKey: .lineJoin)
        try c.encode(miterLimit, forKey: .miterLimit)
        try c.encodeIfPresent(dashes, forKey: .dashes)
        try c.encode(hidden, forKey: .hidden)
    }
}

public struct LottieTrimPath: Codable, Sendable {
    public let name: String?
    public let start: LottieAnimatedScalar
    public let end: LottieAnimatedScalar
    public let offset: LottieAnimatedScalar
    public let mode: Int
    public let hidden: Bool

    enum CodingKeys: String, CodingKey {
        case name = "nm"
        case start = "s"
        case end = "e"
        case offset = "o"
        case mode = "m"
        case hidden = "hd"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.name = try? c.decode(String.self, forKey: .name)
        self.start = (try? c.decode(LottieAnimatedScalar.self, forKey: .start)) ?? .constant(0.0)
        self.end = (try? c.decode(LottieAnimatedScalar.self, forKey: .end)) ?? .constant(100.0)
        self.offset = (try? c.decode(LottieAnimatedScalar.self, forKey: .offset)) ?? .constant(0.0)
        self.mode = (try? c.decode(Int.self, forKey: .mode)) ?? 1
        self.hidden = (try? c.decode(Bool.self, forKey: .hidden)) ?? false
    }
}

public indirect enum LottieShapeItem: Codable, Sendable {
    case group(LottieShapeGroup)
    case rect(LottieRectShape)
    case ellipse(LottieEllipseShape)
    case path(LottiePathShape)
    case fill(LottieFillStyle)
    case stroke(LottieStrokeStyle)
    case trim(LottieTrimPath)
    case transform(LottieTransform)
    case unknown(String)

    enum TypeKey: String, CodingKey {
        case type = "ty"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: TypeKey.self)
        let ty = (try? c.decode(String.self, forKey: .type)) ?? ""
        switch ty {
        case "gr":
            self = .group(try LottieShapeGroup(from: decoder))
        case "rc":
            self = .rect(try LottieRectShape(from: decoder))
        case "el":
            self = .ellipse(try LottieEllipseShape(from: decoder))
        case "sh":
            self = .path(try LottiePathShape(from: decoder))
        case "fl":
            self = .fill(try LottieFillStyle(from: decoder))
        case "st":
            self = .stroke(try LottieStrokeStyle(from: decoder))
        case "tm":
            self = .trim(try LottieTrimPath(from: decoder))
        case "tr":
            self = .transform(try LottieTransform(from: decoder))
        default:
            self = .unknown(ty)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: TypeKey.self)
        switch self {
        case .group(let v):
            try c.encode("gr", forKey: .type)
            try v.encode(to: encoder)
        case .rect(let v):
            try c.encode("rc", forKey: .type)
            try v.encode(to: encoder)
        case .ellipse(let v):
            try c.encode("el", forKey: .type)
            try v.encode(to: encoder)
        case .path(let v):
            try c.encode("sh", forKey: .type)
            try v.encode(to: encoder)
        case .fill(let v):
            try c.encode("fl", forKey: .type)
            try v.encode(to: encoder)
        case .stroke(let v):
            try c.encode("st", forKey: .type)
            try v.encode(to: encoder)
        case .trim(let v):
            try c.encode("tm", forKey: .type)
            try v.encode(to: encoder)
        case .transform(let v):
            try c.encode("tr", forKey: .type)
            try v.encode(to: encoder)
        case .unknown(let ty):
            try c.encode(ty, forKey: .type)
        }
    }
}

// MARK: - Resilient Decoding Helpers

private enum LottieDecodeHelpers {
    static func decodeFirstDouble<K: CodingKey>(
        from container: KeyedDecodingContainer<K>,
        forKey key: K
    ) -> Double? {
        if let d = try? container.decode(Double.self, forKey: key) {
            return d
        }
        if let arr = try? container.decode([Double].self, forKey: key) {
            return arr.first
        }
        if let i = try? container.decode(Int.self, forKey: key) {
            return Double(i)
        }
        return nil
    }

    static func decodeDoubleArray<K: CodingKey>(
        from container: KeyedDecodingContainer<K>,
        forKey key: K
    ) -> [Double]? {
        if let arr = try? container.decode([Double].self, forKey: key) {
            return arr
        }
        if let d = try? container.decode(Double.self, forKey: key) {
            return [d]
        }
        if let i = try? container.decode(Int.self, forKey: key) {
            return [Double(i)]
        }
        return nil
    }
}

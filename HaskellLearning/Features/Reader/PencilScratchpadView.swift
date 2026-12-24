import PencilKit
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

// MARK: - WeChat Read-Style Inline Reader Doodle Model & Atomic Persistence

/// Active tool in the Reader inline doodle overlay.
public enum ReaderDoodleTool: String, Codable, CaseIterable, Identifiable, Sendable {
    case pen
    case highlighter
    case eraser

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .pen: return "钢笔"
        case .highlighter: return "荧光笔"
        case .eraser: return "橡皮"
        }
    }

    public var systemImage: String {
        switch self {
        case .pen: return "pencil.tip"
        case .highlighter: return "highlighter"
        case .eraser: return "eraser"
        }
    }

    public var defaultWidth: CGFloat {
        switch self {
        case .pen: return 2.4
        case .highlighter: return 18.0
        case .eraser: return 22.0
        }
    }
}

/// Two curated default ink presets (`黑色` & `红色`) plus a user-selected custom RGB color.
/// Automatically harmonizes across Light (柔白) and Dark (墨夜), and decodes legacy v1 presets gracefully.
public enum ReaderDoodleInkColor: String, Codable, Hashable, Identifiable, Sendable {
    case black
    case red
    case custom

    public static let defaultPresets: [ReaderDoodleInkColor] = [.black, .red]
    public static let defaultCustomHex: UInt32 = 0x2B4ACB

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .black: return "黑色"
        case .red: return "红色"
        case .custom: return "自选颜色"
        }
    }

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        switch raw {
        case "black", "ink":
            self = .black
        case "red", "rose":
            self = .red
        case "custom", "indigo", "sage":
            self = .custom
        default:
            self = .black
        }
    }

    public func swatchColor(for tool: ReaderDoodleTool, isDark: Bool, customHex: UInt32? = nil) -> Color {
        _ = tool
        switch self {
        case .black:
            return isDark ? Color(hex: 0xF0F2F7) : Color(hex: 0x181B22)
        case .red:
            return isDark ? Color(hex: 0xF06868) : Color(hex: 0xC83737)
        case .custom:
            return Color(hex: customHex ?? Self.defaultCustomHex)
        }
    }

    private static let adaptiveBlackSwatch = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0xF0 / 255.0, green: 0xF2 / 255.0, blue: 0xF7 / 255.0, alpha: 1.0)
            : UIColor(red: 0x18 / 255.0, green: 0x1B / 255.0, blue: 0x22 / 255.0, alpha: 1.0)
    })

    private static let adaptiveRedSwatch = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0xF0 / 255.0, green: 0x68 / 255.0, blue: 0x68 / 255.0, alpha: 1.0)
            : UIColor(red: 0xC8 / 255.0, green: 0x37 / 255.0, blue: 0x37 / 255.0, alpha: 1.0)
    })

    private static let adaptiveIndigoSwatch = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0x62 / 255.0, green: 0x82 / 255.0, blue: 0xFF / 255.0, alpha: 1.0)
            : UIColor(red: 0x2B / 255.0, green: 0x4A / 255.0, blue: 0xCB / 255.0, alpha: 1.0)
    })

    /// Trait-adaptive swatch color (adapts natively in CoreAnimation with zero `palette.isDark` SwiftUI diff).
    public func adaptiveSwatchColor(for tool: ReaderDoodleTool, customHex: UInt32? = nil) -> Color {
        _ = tool
        switch self {
        case .black:
            return Self.adaptiveBlackSwatch
        case .red:
            return Self.adaptiveRedSwatch
        case .custom:
            let resolvedHex = customHex ?? Self.defaultCustomHex
            if resolvedHex == Self.defaultCustomHex {
                return Self.adaptiveIndigoSwatch
            }
            return Color(hex: resolvedHex)
        }
    }

    public func strokeColor(for tool: ReaderDoodleTool, isDark: Bool, customHex: UInt32? = nil) -> Color {
        switch tool {
        case .highlighter:
            switch self {
            case .black:
                return isDark ? Color(hex: 0xF0F2F7, alpha: 0.24) : Color(hex: 0x181B22, alpha: 0.18)
            case .red:
                return isDark ? Color(hex: 0xF06868, alpha: 0.26) : Color(hex: 0xC83737, alpha: 0.24)
            case .custom:
                let resolvedHex = customHex ?? Self.defaultCustomHex
                let effectiveHex = (isDark && resolvedHex == Self.defaultCustomHex) ? 0x6282FF : resolvedHex
                return Color(hex: effectiveHex, alpha: 0.26)
            }
        case .pen, .eraser:
            switch self {
            case .black:
                return isDark ? Color(hex: 0xF0F2F7, alpha: 0.92) : Color(hex: 0x181B22, alpha: 0.92)
            case .red:
                return isDark ? Color(hex: 0xF06868, alpha: 0.95) : Color(hex: 0xC83737, alpha: 0.95)
            case .custom:
                let resolvedHex = customHex ?? Self.defaultCustomHex
                let effectiveHex = (isDark && resolvedHex == Self.defaultCustomHex) ? 0x6282FF : resolvedHex
                return Color(hex: effectiveHex, alpha: 0.95)
            }
        }
    }

    public func strokeUIColor(for tool: ReaderDoodleTool, isDark: Bool, customHex: UInt32? = nil) -> UIColor {
        UIColor(strokeColor(for: tool, isDark: isDark, customHex: customHex))
    }

    public static func hexFromColor(_ color: Color) -> UInt32 {
        let uiColor = UIColor(color)
        if let srgb = CGColorSpace(name: CGColorSpace.sRGB),
           let converted = uiColor.cgColor.converted(to: srgb, intent: .defaultIntent, options: nil),
           let comps = converted.components,
           comps.count >= 3 {
            let ri = UInt32(min(max((comps[0] * 255.0).rounded(), 0), 255))
            let gi = UInt32(min(max((comps[1] * 255.0).rounded(), 0), 255))
            let bi = UInt32(min(max((comps[2] * 255.0).rounded(), 0), 255))
            return (ri << 16) | (gi << 8) | bi
        }
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 1
        if uiColor.getRed(&r, green: &g, blue: &b, alpha: &a) {
            let ri = UInt32(min(max((r * 255.0).rounded(), 0), 255))
            let gi = UInt32(min(max((g * 255.0).rounded(), 0), 255))
            let bi = UInt32(min(max((b * 255.0).rounded(), 0), 255))
            return (ri << 16) | (gi << 8) | bi
        }
        var white: CGFloat = 0
        if uiColor.getWhite(&white, alpha: &a) {
            let wi = UInt32(min(max((white * 255.0).rounded(), 0), 255))
            return (wi << 16) | (wi << 8) | wi
        }
        return defaultCustomHex
    }
}

/// A single sample point anchored horizontally to the centered prose axis and vertically to chapter scroll content.
public struct ReaderInkPoint: Codable, Equatable, Hashable, Sendable {
    public let dxFromCenter: CGFloat
    public let contentY: CGFloat
    public let pressure: CGFloat

    public init(dxFromCenter: CGFloat, contentY: CGFloat, pressure: CGFloat) {
        self.dxFromCenter = dxFromCenter
        self.contentY = contentY
        self.pressure = pressure
    }
}

/// Persisted vector ink stroke with precomputed bounding box for O(1) viewport culling and fast eraser hit-testing.
public struct ReaderInkStroke: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let tool: ReaderDoodleTool
    public let colorId: ReaderDoodleInkColor
    public let customHex: UInt32?
    public let baseWidth: CGFloat
    public let minY: CGFloat
    public let maxY: CGFloat
    public let minDX: CGFloat
    public let maxDX: CGFloat
    public let points: [ReaderInkPoint]

    public init(
        id: UUID = UUID(),
        tool: ReaderDoodleTool,
        colorId: ReaderDoodleInkColor,
        customHex: UInt32? = nil,
        baseWidth: CGFloat,
        points: [ReaderInkPoint]
    ) {
        self.id = id
        self.tool = tool
        self.colorId = colorId
        self.customHex = colorId == .custom ? (customHex ?? ReaderDoodleInkColor.defaultCustomHex) : customHex
        self.baseWidth = baseWidth
        self.points = points

        var loY = CGFloat.greatestFiniteMagnitude
        var hiY = -CGFloat.greatestFiniteMagnitude
        var loDX = CGFloat.greatestFiniteMagnitude
        var hiDX = -CGFloat.greatestFiniteMagnitude

        for pt in points {
            if pt.contentY < loY { loY = pt.contentY }
            if pt.contentY > hiY { hiY = pt.contentY }
            if pt.dxFromCenter < loDX { loDX = pt.dxFromCenter }
            if pt.dxFromCenter > hiDX { hiDX = pt.dxFromCenter }
        }

        let pad = max(baseWidth * 0.5, 2.0)
        if points.isEmpty {
            self.minY = 0
            self.maxY = 0
            self.minDX = 0
            self.maxDX = 0
        } else {
            self.minY = loY - pad
            self.maxY = hiY + pad
            self.minDX = loDX - pad
            self.maxDX = hiDX + pad
        }
    }

    public func resolvedStrokeColor(isDark: Bool) -> Color {
        colorId.strokeColor(for: tool, isDark: isDark, customHex: customHex)
    }

    private enum CodingKeys: String, CodingKey {
        case id, tool, colorId, customHex, baseWidth, minY, maxY, minDX, maxDX, points
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let id = try c.decode(UUID.self, forKey: .id)
        let tool = try c.decode(ReaderDoodleTool.self, forKey: .tool)
        let rawColor = (try? c.decode(String.self, forKey: .colorId)) ?? "black"
        let decodedCustomHex = try c.decodeIfPresent(UInt32.self, forKey: .customHex)
        let resolvedColorId: ReaderDoodleInkColor
        let resolvedCustomHex: UInt32?
        switch rawColor {
        case "black", "ink":
            resolvedColorId = .black
            resolvedCustomHex = decodedCustomHex
        case "red", "rose":
            resolvedColorId = .red
            resolvedCustomHex = decodedCustomHex
        case "indigo":
            resolvedColorId = .custom
            resolvedCustomHex = decodedCustomHex ?? 0x2B4ACB
        case "sage":
            resolvedColorId = .custom
            resolvedCustomHex = decodedCustomHex ?? 0x1B7A5E
        case "custom":
            resolvedColorId = .custom
            resolvedCustomHex = decodedCustomHex ?? ReaderDoodleInkColor.defaultCustomHex
        default:
            resolvedColorId = .black
            resolvedCustomHex = decodedCustomHex
        }
        let baseWidth = try c.decode(CGFloat.self, forKey: .baseWidth)
        let points = try c.decode([ReaderInkPoint].self, forKey: .points)

        self.id = id
        self.tool = tool
        self.colorId = resolvedColorId
        self.customHex = resolvedCustomHex
        self.baseWidth = baseWidth
        self.points = points

        if let minY = try c.decodeIfPresent(CGFloat.self, forKey: .minY),
           let maxY = try c.decodeIfPresent(CGFloat.self, forKey: .maxY),
           let minDX = try c.decodeIfPresent(CGFloat.self, forKey: .minDX),
           let maxDX = try c.decodeIfPresent(CGFloat.self, forKey: .maxDX) {
            self.minY = minY
            self.maxY = maxY
            self.minDX = minDX
            self.maxDX = maxDX
        } else if points.isEmpty {
            self.minY = 0
            self.maxY = 0
            self.minDX = 0
            self.maxDX = 0
        } else {
            var loY = CGFloat.greatestFiniteMagnitude
            var hiY = -CGFloat.greatestFiniteMagnitude
            var loDX = CGFloat.greatestFiniteMagnitude
            var hiDX = -CGFloat.greatestFiniteMagnitude
            for pt in points {
                if pt.contentY < loY { loY = pt.contentY }
                if pt.contentY > hiY { hiY = pt.contentY }
                if pt.dxFromCenter < loDX { loDX = pt.dxFromCenter }
                if pt.dxFromCenter > hiDX { hiDX = pt.dxFromCenter }
            }
            let pad = max(baseWidth * 0.5, 2.0)
            self.minY = loY - pad
            self.maxY = hiY + pad
            self.minDX = loDX - pad
            self.maxDX = hiDX + pad
        }
    }
}

private struct ReaderDoodleFilePayload: Codable, Sendable {
    let version: Int
    let chapterId: Int
    let strokes: [ReaderInkStroke]
}

// MARK: - Isolated 120Hz Imperative Scroll Bridge (Zero SwiftUI Body Diff at 120Hz)

/// Pure imperative (non-`@Observable`) scroll coordinate bridge driving `ReaderPersistedInkUIView`
/// directly in UIKit CoreGraphics and providing exact document coordinates to `ReaderLiveDoodleUIView`.
/// Mutating scroll coordinates here NEVER invalidates any SwiftUI `View.body` at 120Hz!
@MainActor
public final class ReaderInkScrollBridge {
    public private(set) var contentOffsetY: CGFloat = 0
    public private(set) var viewportWidth: CGFloat = 960
    public private(set) var viewportHeight: CGFloat = 800

    private var scrollListeners: [UUID: (CGFloat, CGFloat, CGFloat) -> Void] = [:]

    public init() {}

    @discardableResult
    public func addImperativeScrollListener(
        _ listener: @escaping (CGFloat, CGFloat, CGFloat) -> Void
    ) -> UUID {
        let token = UUID()
        scrollListeners[token] = listener
        return token
    }

    public func removeImperativeScrollListener(_ token: UUID) {
        scrollListeners.removeValue(forKey: token)
    }

    public func notifyImperativeScroll(offsetY: CGFloat, viewportWidth: CGFloat, viewportHeight: CGFloat) {
        let snappedY = (offsetY * 2.0).rounded() / 2.0
        let snappedW = viewportWidth > 0 ? (viewportWidth * 2.0).rounded() / 2.0 : self.viewportWidth
        let snappedH = viewportHeight > 0 ? (viewportHeight * 2.0).rounded() / 2.0 : self.viewportHeight

        guard contentOffsetY != snappedY
            || self.viewportWidth != snappedW
            || self.viewportHeight != snappedH else {
            return
        }

        contentOffsetY = snappedY
        if snappedW > 0 { self.viewportWidth = snappedW }
        if snappedH > 0 { self.viewportHeight = snappedH }

        guard !scrollListeners.isEmpty else { return }
        for listener in scrollListeners.values {
            listener(contentOffsetY, self.viewportWidth, self.viewportHeight)
        }
    }

    public func update(offsetY: CGFloat, viewportWidth: CGFloat, viewportHeight: CGFloat) {
        notifyImperativeScroll(offsetY: offsetY, viewportWidth: viewportWidth, viewportHeight: viewportHeight)
    }

    public func reset() {
        notifyImperativeScroll(offsetY: 0, viewportWidth: viewportWidth, viewportHeight: viewportHeight)
    }
}

// MARK: - Per-Chapter Inline Doodle Store (Atomic JSON in Application Support/ReaderDoodles/)

@MainActor
@Observable
public final class ReaderDoodleStore {
    public private(set) var chapterId: Int = 0
    public private(set) var strokes: [ReaderInkStroke] = []
    public private(set) var renderRevision: Int = 0
    public private(set) var canUndo: Bool = false
    public private(set) var canRedo: Bool = false

    public var selectedTool: ReaderDoodleTool = .pen {
        didSet {
            if selectedTool == .pen || selectedTool == .highlighter {
                lastInkingTool = selectedTool
            }
        }
    }
    public var selectedColor: ReaderDoodleInkColor = .black
    public var customColorHex: UInt32 = ReaderDoodleInkColor.defaultCustomHex
    /// When `true` (`手绘`), 1-finger drag and Apple Pencil both draw directly on content.
    /// When `false` (`翻页`), finger touches scroll natively while Apple Pencil STILL draws!
    /// Defaults to `false` (`翻页浏览`) on iPhone so entering doodle mode never accidentally draws stray lines while scrolling.
    public var allowsFingerDrawing: Bool = (UIDevice.current.userInterfaceIdiom != .phone)
    public var isInkHidden: Bool = false

    public var hasStrokes: Bool { !strokes.isEmpty }
    public var strokeCount: Int { strokes.count }
    public var customColor: Color { Color(hex: customColorHex) }

    @ObservationIgnored private static let customColorHexKey = "haskell.reader.doodle.customColorHex"
    @ObservationIgnored public private(set) var lastInkingTool: ReaderDoodleTool = .pen
    @ObservationIgnored private var undoStack: [[ReaderInkStroke]] = []
    @ObservationIgnored private var redoStack: [[ReaderInkStroke]] = []
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var customColorSaveTask: Task<Void, Never>?
    @ObservationIgnored private var pendingCustomColorHex: UInt32?
    @ObservationIgnored private var loadedStrokesByChapter: [Int: [ReaderInkStroke]] = [:]
    @ObservationIgnored private var isDirty: Bool = false
    @ObservationIgnored private var hasPushedEraseSnapshot: Bool = false
    @ObservationIgnored private let maxUndoDepth: Int = 40

    public init() {
        if let saved = UserDefaults.standard.object(forKey: Self.customColorHexKey) as? Int, saved >= 0 {
            self.customColorHex = UInt32(saved & 0xFFFFFF)
        }
    }

    public func load(chapterId targetId: Int, deferred: Bool = false) {
        guard targetId > 0 else { return }
        if chapterId == targetId && (loadTask == nil || deferred) {
            return
        }

        if chapterId > 0 && chapterId != targetId && isDirty {
            flushSaveNow()
        }

        loadTask?.cancel()
        loadTask = nil
        saveTask?.cancel()
        saveTask = nil

        if chapterId != targetId {
            chapterId = targetId
        }
        undoStack.removeAll(keepingCapacity: true)
        redoStack.removeAll(keepingCapacity: true)
        if canUndo { canUndo = false }
        if canRedo { canRedo = false }
        isDirty = false

        // Warm in-memory hit: zero disk I/O and ZERO `@Observable` churn when both old & new chapters have 0 strokes!
        if let cached = loadedStrokesByChapter[targetId] {
            if cached.isEmpty && strokes.isEmpty {
                return
            }
            strokes = cached
            renderRevision &+= 1
            return
        }

        if !strokes.isEmpty {
            strokes = []
            renderRevision &+= 1
        }

        let priority: TaskPriority = deferred ? .utility : .userInitiated
        loadTask = Task(priority: priority) { [weak self] in
            if deferred {
                // Keep chapter-switch commit frame strictly free of disk I/O
                try? await Task.sleep(nanoseconds: 180_000_000)
                guard !Task.isCancelled else { return }
            }
            let loaded = await Task.detached(priority: priority) {
                Self.loadStrokesFromDisk(chapterId: targetId)
            }.value
            guard !Task.isCancelled, let self else { return }
            self.loadedStrokesByChapter[targetId] = loaded
            guard self.chapterId == targetId else { return }
            self.loadTask = nil
            if !loaded.isEmpty {
                if self.strokes.isEmpty {
                    self.strokes = loaded
                } else {
                    self.strokes = loaded + self.strokes
                }
                self.loadedStrokesByChapter[targetId] = self.strokes
                self.renderRevision &+= 1
            }
        }
    }

    public func appendStroke(_ stroke: ReaderInkStroke) {
        guard !stroke.points.isEmpty else { return }
        pushUndoSnapshot()
        strokes.append(stroke)
        if chapterId > 0 {
            loadedStrokesByChapter[chapterId] = strokes
        }
        if isInkHidden {
            isInkHidden = false
        }
        isDirty = true
        renderRevision &+= 1
        scheduleSave()
    }

    public func beginEraseGesture() {
        hasPushedEraseSnapshot = false
    }

    public func endEraseGesture() {
        hasPushedEraseSnapshot = false
    }

    /// Erases any persisted strokes intersecting `(dx, contentY)` within `radius` pt.
    @discardableResult
    public func eraseStrokes(nearDx dx: CGFloat, contentY: CGFloat, radius: CGFloat = 16.0) -> Bool {
        guard !strokes.isEmpty else { return false }
        var remaining: [ReaderInkStroke] = []
        remaining.reserveCapacity(strokes.count)
        var erasedAny = false

        for stroke in strokes {
            let margin = radius + stroke.baseWidth * 0.55
            if contentY < stroke.minY - margin || contentY > stroke.maxY + margin ||
               dx < stroke.minDX - margin || dx > stroke.maxDX + margin {
                remaining.append(stroke)
                continue
            }

            if Self.strokeHitsPoint(stroke, dx: dx, contentY: contentY, threshold: margin) {
                erasedAny = true
            } else {
                remaining.append(stroke)
            }
        }

        guard erasedAny else { return false }

        if !hasPushedEraseSnapshot {
            pushUndoSnapshot()
            hasPushedEraseSnapshot = true
        }

        strokes = remaining
        if chapterId > 0 {
            loadedStrokesByChapter[chapterId] = strokes
        }
        isDirty = true
        renderRevision &+= 1
        scheduleSave()
        return true
    }

    public func togglePenAndEraser() {
        if selectedTool == .eraser {
            selectedTool = lastInkingTool
        } else {
            selectedTool = .eraser
        }
    }

    public func selectColor(_ color: ReaderDoodleInkColor) {
        selectedColor = color
        if selectedTool == .eraser {
            selectedTool = lastInkingTool
        }
    }

    public func selectCustomColor(_ color: Color) {
        let hex = ReaderDoodleInkColor.hexFromColor(color)
        if customColorHex != hex {
            customColorHex = hex
            scheduleSaveCustomColorHex(hex)
        }
        selectedColor = .custom
        if selectedTool == .eraser {
            selectedTool = lastInkingTool
        }
    }

    private func scheduleSaveCustomColorHex(_ hex: UInt32) {
        pendingCustomColorHex = hex
        customColorSaveTask?.cancel()
        customColorSaveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled, let self else { return }
            self.commitPendingCustomColorHex()
        }
    }

    private func commitPendingCustomColorHex() {
        customColorSaveTask?.cancel()
        customColorSaveTask = nil
        guard let hex = pendingCustomColorHex else { return }
        pendingCustomColorHex = nil
        UserDefaults.standard.set(Int(hex), forKey: Self.customColorHexKey)
    }

    public func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(strokes)
        if redoStack.count > maxUndoDepth {
            redoStack.removeFirst()
        }
        strokes = previous
        if chapterId > 0 {
            loadedStrokesByChapter[chapterId] = strokes
        }
        isDirty = true
        syncHistoryFlags()
        renderRevision &+= 1
        scheduleSave()
    }

    public func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(strokes)
        if undoStack.count > maxUndoDepth {
            undoStack.removeFirst()
        }
        strokes = next
        if chapterId > 0 {
            loadedStrokesByChapter[chapterId] = strokes
        }
        isDirty = true
        syncHistoryFlags()
        renderRevision &+= 1
        scheduleSave()
    }

    public func clearAll() {
        guard !strokes.isEmpty else { return }
        pushUndoSnapshot()
        strokes = []
        if chapterId > 0 {
            loadedStrokesByChapter[chapterId] = []
        }
        isDirty = true
        renderRevision &+= 1
        flushSaveNow()
    }

    public func flushSaveNow() {
        commitPendingCustomColorHex()
        saveTask?.cancel()
        saveTask = nil
        guard chapterId > 0, isDirty else { return }
        let targetId = chapterId
        let snapshot = strokes
        isDirty = false
        Task.detached(priority: .utility) {
            Self.writeStrokesToDisk(snapshot, chapterId: targetId)
        }
    }

    public func cancelPendingWork() {
        loadTask?.cancel()
        loadTask = nil
        flushSaveNow()
    }

    private func pushUndoSnapshot() {
        undoStack.append(strokes)
        if undoStack.count > maxUndoDepth {
            undoStack.removeFirst()
        }
        redoStack.removeAll(keepingCapacity: true)
        syncHistoryFlags()
    }

    private func syncHistoryFlags() {
        let nextUndo = !undoStack.isEmpty
        let nextRedo = !redoStack.isEmpty
        if canUndo != nextUndo { canUndo = nextUndo }
        if canRedo != nextRedo { canRedo = nextRedo }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        let targetId = chapterId
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 360_000_000)
            guard !Task.isCancelled, let self, self.chapterId == targetId else { return }
            let snapshot = self.strokes
            self.isDirty = false
            await Task.detached(priority: .utility) {
                Self.writeStrokesToDisk(snapshot, chapterId: targetId)
            }.value
        }
    }

    private static func strokeHitsPoint(
        _ stroke: ReaderInkStroke,
        dx: CGFloat,
        contentY: CGFloat,
        threshold: CGFloat
    ) -> Bool {
        let pts = stroke.points
        guard !pts.isEmpty else { return false }
        let threshSq = threshold * threshold

        if pts.count == 1 {
            let ddx = dx - pts[0].dxFromCenter
            let ddy = contentY - pts[0].contentY
            return (ddx * ddx + ddy * ddy) <= threshSq
        }

        for i in 0..<(pts.count - 1) {
            let a = pts[i]
            let b = pts[i + 1]
            let segX = b.dxFromCenter - a.dxFromCenter
            let segY = b.contentY - a.contentY
            let lenSq = segX * segX + segY * segY
            let t: CGFloat
            if lenSq > 0.0001 {
                t = min(max(((dx - a.dxFromCenter) * segX + (contentY - a.contentY) * segY) / lenSq, 0), 1)
            } else {
                t = 0
            }
            let projX = a.dxFromCenter + t * segX
            let projY = a.contentY + t * segY
            let distX = dx - projX
            let distY = contentY - projY
            if (distX * distX + distY * distY) <= threshSq {
                return true
            }
        }
        return false
    }

    nonisolated private static func doodlesDirectoryURL() -> URL? {
        FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("ReaderDoodles", isDirectory: true)
    }

    nonisolated private static func fileURL(for chapterId: Int) -> URL? {
        doodlesDirectoryURL()?.appendingPathComponent("chapter_\(chapterId).json")
    }

    nonisolated private static func loadStrokesFromDisk(chapterId: Int) -> [ReaderInkStroke] {
        guard let url = fileURL(for: chapterId),
              FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url),
              let payload = try? JSONDecoder().decode(ReaderDoodleFilePayload.self, from: data) else {
            return []
        }
        return payload.strokes
    }

    nonisolated private static func writeStrokesToDisk(_ strokes: [ReaderInkStroke], chapterId: Int) {
        guard let dir = doodlesDirectoryURL(),
              let url = fileURL(for: chapterId) else {
            return
        }
        if strokes.isEmpty {
            try? FileManager.default.removeItem(at: url)
            return
        }
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let payload = ReaderDoodleFilePayload(version: 1, chapterId: chapterId, strokes: strokes)
            let data = try JSONEncoder().encode(payload)
            try data.write(to: url, options: .atomic)
        } catch {
            // Best-effort atomic persistence; avoid crashing UI on storage errors
        }
    }
}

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

// MARK: - 120fps Viewport-Sized Live Inline Drawing Capture Overlay (Apple Pencil + Finger)

/// Mounted ONLY while `isDoodleMode == true`. Strictly viewport-sized (zero giant UIScrollView RAM allocation).
/// Supports simultaneous Apple Pencil drawing even when finger input is toggled to `翻页` (scroll) mode!
public struct ReaderLiveDoodleOverlay: UIViewRepresentable {
    public let doodleStore: ReaderDoodleStore
    public let scrollBridge: ReaderInkScrollBridge
    public let isDark: Bool
    public let tool: ReaderDoodleTool
    public let colorId: ReaderDoodleInkColor
    public let customHex: UInt32
    public let allowsFingerDrawing: Bool

    public init(
        doodleStore: ReaderDoodleStore,
        scrollBridge: ReaderInkScrollBridge,
        isDark: Bool = false,
        tool: ReaderDoodleTool,
        colorId: ReaderDoodleInkColor,
        customHex: UInt32 = ReaderDoodleInkColor.defaultCustomHex,
        allowsFingerDrawing: Bool
    ) {
        self.doodleStore = doodleStore
        self.scrollBridge = scrollBridge
        self.isDark = isDark
        self.tool = tool
        self.colorId = colorId
        self.customHex = customHex
        self.allowsFingerDrawing = allowsFingerDrawing
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(doodleStore: doodleStore)
    }

    public func makeUIView(context: Context) -> ReaderLiveDoodleUIView {
        let view = ReaderLiveDoodleUIView(doodleStore: doodleStore, scrollBridge: scrollBridge)
        view.activeTool = tool
        view.activeColor = colorId
        view.activeCustomHex = customHex
        view.allowsFingerDrawing = allowsFingerDrawing

        let pencilInteraction = UIPencilInteraction()
        pencilInteraction.delegate = context.coordinator
        view.addInteraction(pencilInteraction)

        return view
    }

    public func updateUIView(_ uiView: ReaderLiveDoodleUIView, context: Context) {
        context.coordinator.doodleStore = doodleStore
        if uiView.activeTool != tool {
            uiView.activeTool = tool
        }
        if uiView.activeColor != colorId {
            uiView.activeColor = colorId
        }
        if uiView.activeCustomHex != customHex {
            uiView.activeCustomHex = customHex
        }
        if uiView.allowsFingerDrawing != allowsFingerDrawing {
            uiView.allowsFingerDrawing = allowsFingerDrawing
        }
        uiView.syncPencilPassiveGestureAttachment()
    }

    public static func dismantleUIView(_ uiView: ReaderLiveDoodleUIView, coordinator: Coordinator) {
        uiView.teardown()
    }

    public final class Coordinator: NSObject, UIPencilInteractionDelegate {
        var doodleStore: ReaderDoodleStore

        init(doodleStore: ReaderDoodleStore) {
            self.doodleStore = doodleStore
        }

        public func pencilInteractionDidTap(_ interaction: UIPencilInteraction) {
            Task { @MainActor [weak self] in
                guard let self else { return }
                StudioHaptics.selection()
                self.doodleStore.togglePenAndEraser()
            }
        }
    }
}

/// Pencil-only gesture recognizer attached to the container view ONLY while finger input is in `翻页` scroll mode,
/// letting fingers scroll SwiftUI's `ScrollView` natively while Apple Pencil immediately writes on the chapter!
private final class PencilOnlyDoodleGestureRecognizer: UIGestureRecognizer {
    weak var targetCanvasView: ReaderLiveDoodleUIView?
    var bottomDockExclusionHeight: CGFloat = 96

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        allowedTouchTypes = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
        cancelsTouchesInView = true
        delaysTouchesBegan = false
        delaysTouchesEnded = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = touches.first(where: { $0.type == .pencil }),
              let canvas = targetCanvasView else {
            state = .failed
            return
        }
        let loc = touch.location(in: canvas)
        if loc.y >= canvas.bounds.height - bottomDockExclusionHeight {
            state = .failed
            return
        }
        state = .began
        canvas.handleExternalTouchBegan(touch, event: event)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = touches.first(where: { $0.type == .pencil }),
              let canvas = targetCanvasView else {
            return
        }
        state = .changed
        canvas.handleExternalTouchMoved(touch, event: event)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = touches.first(where: { $0.type == .pencil }),
              let canvas = targetCanvasView else {
            state = .ended
            return
        }
        canvas.handleExternalTouchEnded(touch, event: event)
        state = .ended
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        targetCanvasView?.handleExternalTouchCancelled()
        state = .cancelled
    }
}

/// Lightweight 120Hz CoreGraphics live-stroke drawing view (renders ONLY the active in-progress stroke).
public final class ReaderLiveDoodleUIView: UIView, UIGestureRecognizerDelegate {
    private let doodleStore: ReaderDoodleStore
    private let scrollBridge: ReaderInkScrollBridge

    private var effectiveIsDark: Bool {
        traitCollection.userInterfaceStyle == .dark
    }
    var activeTool: ReaderDoodleTool = .pen
    var activeColor: ReaderDoodleInkColor = .black
    var activeCustomHex: UInt32 = ReaderDoodleInkColor.defaultCustomHex
    var allowsFingerDrawing: Bool = true {
        didSet {
            isUserInteractionEnabled = allowsFingerDrawing
            syncPencilPassiveGestureAttachment()
        }
    }

    private var activeTouch: UITouch?
    private var activeStrokeTool: ReaderDoodleTool = .pen
    private var activeStrokeColor: ReaderDoodleInkColor = .black
    private var activeStrokeCustomHex: UInt32?
    private var activeStrokeWidth: CGFloat = 2.4
    private var activePoints: [ReaderInkPoint] = []
    private var lastViewportPoint: CGPoint?
    private var eraserReticlePoint: CGPoint?

    private weak var attachedPencilHostView: UIView?
    private var passivePencilRecognizer: PencilOnlyDoodleGestureRecognizer?
    private var twoFingerScrollPan: UIPanGestureRecognizer?
    private weak var enclosingReaderScrollView: UIScrollView?

    init(doodleStore: ReaderDoodleStore, scrollBridge: ReaderInkScrollBridge) {
        self.doodleStore = doodleStore
        self.scrollBridge = scrollBridge
        super.init(frame: .zero)
        isOpaque = false
        backgroundColor = .clear
        isMultipleTouchEnabled = true
        contentMode = .redraw
        isUserInteractionEnabled = true

        // Allow smooth 2-finger vertical scrolling even while 1-finger `手绘` drawing is active.
        let twoFingerPan = UIPanGestureRecognizer(target: self, action: #selector(handleTwoFingerScrollPan(_:)))
        twoFingerPan.minimumNumberOfTouches = 2
        twoFingerPan.maximumNumberOfTouches = 2
        twoFingerPan.cancelsTouchesInView = true
        twoFingerPan.delaysTouchesBegan = false
        twoFingerPan.delegate = self
        addGestureRecognizer(twoFingerPan)
        twoFingerScrollPan = twoFingerPan

        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: ReaderLiveDoodleUIView, _) in
            self.setNeedsDisplay()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            syncPencilPassiveGestureAttachment()
        } else {
            detachPassivePencilRecognizer()
        }
    }

    public override func willMove(toSuperview newSuperview: UIView?) {
        super.willMove(toSuperview: newSuperview)
        if newSuperview == nil {
            detachPassivePencilRecognizer()
        }
    }

    func teardown() {
        cancelActiveInput()
        detachPassivePencilRecognizer()
    }

    func syncPencilPassiveGestureAttachment() {
        if allowsFingerDrawing {
            detachPassivePencilRecognizer()
            return
        }
        guard let host = superview else { return }
        if attachedPencilHostView === host && passivePencilRecognizer != nil {
            return
        }
        detachPassivePencilRecognizer()
        let recognizer = PencilOnlyDoodleGestureRecognizer(target: nil, action: nil)
        recognizer.targetCanvasView = self
        recognizer.delegate = self
        host.addGestureRecognizer(recognizer)
        attachedPencilHostView = host
        passivePencilRecognizer = recognizer
    }

    private func detachPassivePencilRecognizer() {
        if let recognizer = passivePencilRecognizer, let host = attachedPencilHostView {
            host.removeGestureRecognizer(recognizer)
        }
        passivePencilRecognizer?.targetCanvasView = nil
        passivePencilRecognizer = nil
        attachedPencilHostView = nil
    }

    public func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        false
    }

    public override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === twoFingerScrollPan {
            return allowsFingerDrawing
        }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }

    @objc private func handleTwoFingerScrollPan(_ pan: UIPanGestureRecognizer) {
        guard allowsFingerDrawing else { return }
        switch pan.state {
        case .began:
            cancelActiveInput()
            activeTouch = nil
            enclosingReaderScrollView = resolveEnclosingReaderScrollView()
        case .changed:
            guard let sv = enclosingReaderScrollView ?? resolveEnclosingReaderScrollView() else { return }
            enclosingReaderScrollView = sv
            let deltaY = pan.translation(in: self).y
            guard abs(deltaY) > 0.25 else { return }
            let minY = -sv.adjustedContentInset.top
            let maxY = max(minY, sv.contentSize.height - sv.bounds.height + sv.adjustedContentInset.bottom)
            let nextY = min(max(sv.contentOffset.y - deltaY, minY), maxY)
            sv.setContentOffset(CGPoint(x: sv.contentOffset.x, y: nextY), animated: false)
            pan.setTranslation(.zero, in: self)
        default:
            break
        }
    }

    private func resolveEnclosingReaderScrollView() -> UIScrollView? {
        if let existing = enclosingReaderScrollView, existing.window != nil {
            return existing
        }
        var cursor: UIView? = superview
        var steps = 0
        while let current = cursor, steps < 6 {
            if let sv = current as? UIScrollView, sv.contentSize.height > sv.bounds.height * 0.5 {
                return sv
            }
            if let found = findVerticalScrollView(in: current, depth: 0) {
                return found
            }
            cursor = current.superview
            steps += 1
        }
        return nil
    }

    private func findVerticalScrollView(in root: UIView, depth: Int) -> UIScrollView? {
        guard depth <= 4 else { return nil }
        for child in root.subviews {
            if child === self { continue }
            if let sv = child as? UIScrollView,
               sv.bounds.height > 160,
               sv.contentSize.height > sv.bounds.height {
                return sv
            }
            if let nested = findVerticalScrollView(in: child, depth: depth + 1) {
                return nested
            }
        }
        return nil
    }

    // MARK: - Direct Touch Handling (书写 Mode: Finger + Apple Pencil)

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        let totalTouchCount = event?.allTouches?.filter { $0.phase != .ended && $0.phase != .cancelled }.count ?? touches.count
        if totalTouchCount >= 2 {
            cancelActiveInput()
            activeTouch = nil
            return
        }
        guard activeTouch == nil else { return }
        guard let touch = touches.first(where: { $0.type == .pencil || allowsFingerDrawing }) else { return }
        activeTouch = touch
        beginInput(with: touch, event: event)
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        continueInput(with: touch, event: event)
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        continueInput(with: touch, event: event)
        finishInput()
        activeTouch = nil
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        cancelActiveInput()
        activeTouch = nil
    }

    // MARK: - External Apple Pencil Gesture Forwarding (翻页 Mode: Finger Scrolls + Pencil Draws)

    func handleExternalTouchBegan(_ touch: UITouch, event: UIEvent) {
        activeTouch = touch
        beginInput(with: touch, event: event)
    }

    func handleExternalTouchMoved(_ touch: UITouch, event: UIEvent) {
        continueInput(with: touch, event: event)
    }

    func handleExternalTouchEnded(_ touch: UITouch, event: UIEvent) {
        continueInput(with: touch, event: event)
        finishInput()
        activeTouch = nil
    }

    func handleExternalTouchCancelled() {
        cancelActiveInput()
        activeTouch = nil
    }

    // MARK: - Unified 120Hz Stroke Pipeline

    private func beginInput(with touch: UITouch, event: UIEvent?) {
        let loc = touch.location(in: self)
        let centerX = bounds.width * 0.5
        let scrollY = scrollBridge.contentOffsetY

        activeStrokeTool = activeTool
        activeStrokeColor = activeColor
        activeStrokeCustomHex = activeColor == .custom ? activeCustomHex : nil
        activeStrokeWidth = activeTool.defaultWidth

        if activeStrokeTool == .eraser {
            doodleStore.beginEraseGesture()
            eraserReticlePoint = loc
            let dx = loc.x - centerX
            let contentY = loc.y + scrollY
            if doodleStore.eraseStrokes(nearDx: dx, contentY: contentY, radius: activeStrokeWidth * 0.85) {
                StudioHaptics.tap()
            }
            setNeedsDisplay()
            return
        }

        let pressure = normalizedPressure(for: touch)
        activePoints.removeAll(keepingCapacity: true)
        activePoints.append(ReaderInkPoint(dxFromCenter: loc.x - centerX, contentY: loc.y + scrollY, pressure: pressure))
        lastViewportPoint = loc
        setNeedsDisplay()
    }

    private func continueInput(with touch: UITouch, event: UIEvent?) {
        let samples = event?.coalescedTouches(for: touch) ?? [touch]
        let centerX = bounds.width * 0.5
        let scrollY = scrollBridge.contentOffsetY

        if activeStrokeTool == .eraser {
            var didErase = false
            for sample in samples {
                let loc = sample.location(in: self)
                eraserReticlePoint = loc
                if doodleStore.eraseStrokes(
                    nearDx: loc.x - centerX,
                    contentY: loc.y + scrollY,
                    radius: activeStrokeWidth * 0.85
                ) {
                    didErase = true
                }
            }
            if didErase {
                StudioHaptics.tap()
            }
            setNeedsDisplay()
            return
        }

        var appended = false
        for sample in samples {
            let loc = sample.location(in: self)
            if let prev = lastViewportPoint {
                let dx = loc.x - prev.x
                let dy = loc.y - prev.y
                if (dx * dx + dy * dy) < 4.0 {
                    continue
                }
            }
            let pressure = normalizedPressure(for: sample)
            activePoints.append(ReaderInkPoint(dxFromCenter: loc.x - centerX, contentY: loc.y + scrollY, pressure: pressure))
            lastViewportPoint = loc
            appended = true
        }

        if appended {
            setNeedsDisplay()
        }
    }

    private func finishInput() {
        if activeStrokeTool == .eraser {
            doodleStore.endEraseGesture()
            eraserReticlePoint = nil
            setNeedsDisplay()
            return
        }

        if !activePoints.isEmpty {
            let committed = ReaderInkStroke(
                tool: activeStrokeTool,
                colorId: activeStrokeColor,
                customHex: activeStrokeCustomHex,
                baseWidth: activeStrokeWidth,
                points: activePoints
            )
            activePoints.removeAll(keepingCapacity: true)
            lastViewportPoint = nil
            setNeedsDisplay()
            doodleStore.appendStroke(committed)
        } else {
            lastViewportPoint = nil
        }
    }

    private func cancelActiveInput() {
        if activeStrokeTool == .eraser {
            doodleStore.endEraseGesture()
        }
        activePoints.removeAll(keepingCapacity: true)
        lastViewportPoint = nil
        eraserReticlePoint = nil
        setNeedsDisplay()
    }

    private func normalizedPressure(for touch: UITouch) -> CGFloat {
        if touch.type == .pencil && touch.maximumPossibleForce > 0 {
            let normalized = touch.force / touch.maximumPossibleForce
            return min(max(normalized, 0.25), 1.0)
        }
        return 0.62
    }

    // MARK: - Zero-Latency CoreGraphics Live Stroke Draw

    public override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }

        if let reticle = eraserReticlePoint {
            let r: CGFloat = activeStrokeWidth * 0.72
            let circleRect = CGRect(x: reticle.x - r, y: reticle.y - r, width: r * 2, height: r * 2)
            ctx.saveGState()
            let isDark = effectiveIsDark
            let strokeUIColor = isDark
                ? UIColor.white.withAlphaComponent(0.65)
                : UIColor.black.withAlphaComponent(0.45)
            let fillUIColor = isDark
                ? UIColor.white.withAlphaComponent(0.10)
                : UIColor.black.withAlphaComponent(0.06)
            ctx.setFillColor(fillUIColor.cgColor)
            ctx.fillEllipse(in: circleRect)
            ctx.setStrokeColor(strokeUIColor.cgColor)
            ctx.setLineWidth(1.25)
            ctx.strokeEllipse(in: circleRect)
            ctx.restoreGState()
            return
        }

        guard !activePoints.isEmpty else { return }

        let centerX = bounds.width * 0.5
        let scrollY = scrollBridge.contentOffsetY
        let uiColor = activeStrokeColor.strokeUIColor(
            for: activeStrokeTool,
            isDark: effectiveIsDark,
            customHex: activeStrokeCustomHex
        )

        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setStrokeColor(uiColor.cgColor)
        ctx.setFillColor(uiColor.cgColor)

        if activePoints.count == 1 {
            let p = CGPoint(x: centerX + activePoints[0].dxFromCenter, y: activePoints[0].contentY - scrollY)
            let r = max(1.1, activeStrokeWidth * 0.5)
            ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
            ctx.restoreGState()
            return
        }

        ctx.setLineWidth(activeStrokeWidth)
        let first = CGPoint(x: centerX + activePoints[0].dxFromCenter, y: activePoints[0].contentY - scrollY)
        ctx.move(to: first)

        if activePoints.count == 2 {
            let second = CGPoint(x: centerX + activePoints[1].dxFromCenter, y: activePoints[1].contentY - scrollY)
            ctx.addLine(to: second)
            ctx.strokePath()
            ctx.restoreGState()
            return
        }

        let second = CGPoint(x: centerX + activePoints[1].dxFromCenter, y: activePoints[1].contentY - scrollY)
        ctx.addLine(to: CGPoint(x: (first.x + second.x) * 0.5, y: (first.y + second.y) * 0.5))

        for i in 1..<(activePoints.count - 1) {
            let curr = CGPoint(x: centerX + activePoints[i].dxFromCenter, y: activePoints[i].contentY - scrollY)
            let next = CGPoint(x: centerX + activePoints[i + 1].dxFromCenter, y: activePoints[i + 1].contentY - scrollY)
            let mid = CGPoint(x: (curr.x + next.x) * 0.5, y: (curr.y + next.y) * 0.5)
            ctx.addQuadCurve(to: mid, control: curr)
        }

        let last = CGPoint(
            x: centerX + activePoints[activePoints.count - 1].dxFromCenter,
            y: activePoints[activePoints.count - 1].contentY - scrollY
        )
        ctx.addLine(to: last)
        ctx.strokePath()
        ctx.restoreGState()
    }
}

// MARK: - WeChat Read-Style Minimal Floating Doodle Dock

/// Translucent floating capsule dock displayed at the bottom of the Reader while inline doodle mode is active.
/// Replaces `AppleBooksReadingFolioPill` cleanly with `[钢笔 | 荧光笔 | 橡皮] · [黑/红 + 自选色] · [手绘/翻页] · [撤销 | 重做 | 清空] · [完成]`.
public struct ReaderDoodleFloatingDock: View {
    public let doodleStore: ReaderDoodleStore
    public let chapterNumber: String
    public let onDone: () -> Void

    @Environment(\.editorialPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showClearConfirmation: Bool = false

    public init(
        doodleStore: ReaderDoodleStore,
        chapterNumber: String,
        onDone: @escaping () -> Void
    ) {
        self.doodleStore = doodleStore
        self.chapterNumber = chapterNumber
        self.onDone = onDone
    }

    private var isCompactWidth: Bool {
        horizontalSizeClass == .compact
    }

    public var body: some View {
        Group {
            if isCompactWidth {
                compactTwoRowDock
            } else {
                regularFloatingCapsuleDock
            }
        }
        .confirmationDialog(
            "清空第 \(chapterNumber) 章全部涂鸦？",
            isPresented: $showClearConfirmation,
            titleVisibility: .visible
        ) {
            Button("清空全部涂鸦", role: .destructive) {
                StudioHaptics.tap()
                doodleStore.clearAll()
            }
            Button("取消", role: .cancel) {}
        }
    }

    // MARK: - Compact iPhone 2-Row Bottom Bar (Zero Squished Finish Sliver, >= 44pt Tap Targets)

    private var compactTwoRowDock: some View {
        let isEraserSelected = doodleStore.selectedTool == .eraser
        let effectiveTool = isEraserSelected ? doodleStore.lastInkingTool : doodleStore.selectedTool
        let isIndigoPresetSelected = !isEraserSelected
            && doodleStore.selectedColor == .custom
            && doodleStore.customColorHex == ReaderDoodleInkColor.defaultCustomHex
        let isCustomNonIndigoSelected = !isEraserSelected
            && doodleStore.selectedColor == .custom
            && doodleStore.customColorHex != ReaderDoodleInkColor.defaultCustomHex

        return VStack(spacing: 0) {
            Rectangle()
                .fill(palette.hairline)
                .frame(height: 0.5)
                .accessibilityHidden(true)

            VStack(spacing: 6) {
                // Row 1: Tools ([钢笔] [荧光笔] [橡皮]) + Divider + Ink Swatches ([墨黑] [朱红] [靛蓝] + 自选)
                HStack(spacing: 0) {
                    HStack(spacing: 2) {
                        ForEach(ReaderDoodleTool.allCases) { tool in
                            let isSelected = doodleStore.selectedTool == tool
                            Button {
                                StudioHaptics.selection()
                                doodleStore.selectedTool = tool
                                if !doodleStore.allowsFingerDrawing {
                                    doodleStore.allowsFingerDrawing = true
                                }
                            } label: {
                                Image(systemName: tool.systemImage)
                                    .font(.system(size: 16, weight: isSelected ? .semibold : .regular))
                                    .foregroundStyle(
                                        isSelected
                                            ? (tool == .eraser ? palette.vermilion : palette.accent)
                                            : palette.secondaryInk
                                    )
                                    .frame(width: 36, height: 36)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(
                                                isSelected
                                                    ? (tool == .eraser ? palette.vermilionTint : palette.accentTint)
                                                    : palette.linen.opacity(0.55)
                                            )
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .strokeBorder(
                                                isSelected
                                                    ? (tool == .eraser ? palette.vermilion.opacity(0.45) : palette.accent.opacity(0.45))
                                                    : Color.clear,
                                                lineWidth: 1.0
                                            )
                                    )
                                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                            .accessibilityLabel(tool.label)
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    }

                    Spacer(minLength: 4)

                    Rectangle()
                        .fill(palette.hairline)
                        .frame(width: 0.5, height: 22)
                        .accessibilityHidden(true)

                    Spacer(minLength: 4)

                    HStack(spacing: 2) {
                        // Curated presets: 墨黑 & 朱红
                        ForEach(ReaderDoodleInkColor.defaultPresets) { color in
                            let isSelected = !isEraserSelected && doodleStore.selectedColor == color
                            let dotColor = color.adaptiveSwatchColor(for: effectiveTool)
                            Button {
                                StudioHaptics.selection()
                                doodleStore.selectColor(color)
                            } label: {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(isSelected ? palette.linen : Color.clear)
                                        .frame(width: 36, height: 36)

                                    if isSelected {
                                        Circle()
                                            .strokeBorder(palette.ink.opacity(0.82), lineWidth: 1.75)
                                            .frame(width: 28, height: 28)
                                    }

                                    Circle()
                                        .fill(dotColor)
                                        .frame(width: isSelected ? 19 : 21, height: isSelected ? 19 : 21)
                                        .overlay(
                                            Circle()
                                                .strokeBorder(palette.hairline, lineWidth: 0.75)
                                        )
                                }
                                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                            .opacity(isEraserSelected ? 0.45 : 1.0)
                            .accessibilityLabel(color == .black ? "墨黑" : "朱红")
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }

                        // Curated 3rd preset: 靛蓝 (#2B4ACB / Dark #6282FF)
                        Button {
                            StudioHaptics.selection()
                            doodleStore.selectCustomColor(Color(hex: ReaderDoodleInkColor.defaultCustomHex))
                        } label: {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(isIndigoPresetSelected ? palette.linen : Color.clear)
                                    .frame(width: 36, height: 36)

                                if isIndigoPresetSelected {
                                    Circle()
                                        .strokeBorder(palette.ink.opacity(0.82), lineWidth: 1.75)
                                        .frame(width: 28, height: 28)
                                }

                                Circle()
                                    .fill(
                                        ReaderDoodleInkColor.custom.adaptiveSwatchColor(
                                            for: effectiveTool,
                                            customHex: ReaderDoodleInkColor.defaultCustomHex
                                        )
                                    )
                                    .frame(width: isIndigoPresetSelected ? 19 : 21, height: isIndigoPresetSelected ? 19 : 21)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(palette.hairline, lineWidth: 0.75)
                                    )
                            }
                            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                        .opacity(isEraserSelected ? 0.45 : 1.0)
                        .accessibilityLabel("靛蓝")
                        .accessibilityAddTraits(isIndigoPresetSelected ? .isSelected : [])

                        // Optional Custom RGB Picker
                        ZStack {
                            if isCustomNonIndigoSelected {
                                Circle()
                                    .strokeBorder(palette.ink.opacity(0.82), lineWidth: 1.75)
                                    .frame(width: 30, height: 30)
                                    .allowsHitTesting(false)
                            }

                            ColorPicker("", selection: customColorBinding, supportsOpacity: false)
                                .labelsHidden()
                                .scaleEffect(0.92)
                                .accessibilityLabel("自选颜色")
                                .accessibilityValue(isCustomNonIndigoSelected ? "已选中" : "未选中")
                                .accessibilityHint("打开系统取色器自定义涂鸦颜色")
                                .accessibilityAddTraits(isCustomNonIndigoSelected ? .isSelected : [])
                        }
                        .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                        .opacity(isEraserSelected ? 0.45 : 1.0)
                    }
                }

                // Row 2: Labeled Mode Segmented Toggle ([手绘 | 翻页]) + [撤销] [重做] + Spacer + Isolated [清空]
                HStack(spacing: 4) {
                    compactModeSegmentedToggle
                        .layoutPriority(1)

                    HStack(spacing: 2) {
                        Button {
                            StudioHaptics.tap()
                            doodleStore.undo()
                        } label: {
                            Image(systemName: "arrow.uturn.backward")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(doodleStore.canUndo ? palette.ink : palette.mutedInk.opacity(0.38))
                                .frame(width: 36, height: 36)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(doodleStore.canUndo ? palette.linen : palette.linen.opacity(0.4))
                                )
                                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                        .disabled(!doodleStore.canUndo)
                        .accessibilityLabel("撤销上一笔")

                        Button {
                            StudioHaptics.tap()
                            doodleStore.redo()
                        } label: {
                            Image(systemName: "arrow.uturn.forward")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(doodleStore.canRedo ? palette.ink : palette.mutedInk.opacity(0.38))
                                .frame(width: 36, height: 36)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(doodleStore.canRedo ? palette.linen : palette.linen.opacity(0.4))
                                )
                                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                        .disabled(!doodleStore.canRedo)
                        .accessibilityLabel("重做上一笔")
                    }

                    Spacer(minLength: 4)

                    // Isolated far-right Clear button (never 1pt next to Redo; confirmation dialog required)
                    Button {
                        StudioHaptics.tap()
                        showClearConfirmation = true
                    } label: {
                        HStack(spacing: 3.5) {
                            Image(systemName: "trash")
                                .font(.system(size: 13.5, weight: .medium))
                            Text("清空")
                                .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(doodleStore.hasStrokes ? palette.vermilion : palette.mutedInk.opacity(0.38))
                        .padding(.horizontal, 9)
                        .frame(height: 36)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(doodleStore.hasStrokes ? palette.vermilionTint : palette.linen.opacity(0.35))
                        )
                        .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                    .disabled(!doodleStore.hasStrokes)
                    .accessibilityLabel("清空本章涂鸦")
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 8)
        }
        .frame(maxWidth: .infinity)
        .background(palette.elevatedSurface.ignoresSafeArea(edges: .bottom))
    }

    private var compactModeSegmentedToggle: some View {
        let isDrawing = doodleStore.allowsFingerDrawing
        let drawBlue = DuolingoTactileIconKind.reader.faceColor

        return HStack(spacing: 2) {
            Button {
                guard !doodleStore.allowsFingerDrawing else { return }
                StudioHaptics.selection()
                EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                    doodleStore.allowsFingerDrawing = true
                }
            } label: {
                HStack(spacing: 3.5) {
                    Image(systemName: "hand.draw")
                        .font(.system(size: 12.5, weight: .semibold))
                        .accessibilityHidden(true)
                    Text("手绘")
                        .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(isDrawing ? Color.white : palette.secondaryInk)
                .padding(.horizontal, 9)
                .frame(minHeight: 36)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(isDrawing ? drawBlue : Color.clear)
                )
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
            .accessibilityLabel("手绘模式")
            .accessibilityAddTraits(isDrawing ? .isSelected : [])

            Button {
                guard doodleStore.allowsFingerDrawing else { return }
                StudioHaptics.selection()
                EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                    doodleStore.allowsFingerDrawing = false
                }
            } label: {
                HStack(spacing: 3.5) {
                    Image(systemName: "hand.point.up.left")
                        .font(.system(size: 12.5, weight: .semibold))
                        .accessibilityHidden(true)
                    Text("翻页")
                        .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(!isDrawing ? palette.ink : palette.secondaryInk)
                .padding(.horizontal, 9)
                .frame(minHeight: 36)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(!isDrawing ? palette.elevatedSurface : Color.clear)
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(!isDrawing ? palette.hairline : Color.clear, lineWidth: 0.75)
                        )
                )
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
            .accessibilityLabel("翻页浏览模式")
            .accessibilityAddTraits(!isDrawing ? .isSelected : [])
        }
        .fixedSize(horizontal: true, vertical: false)
        .padding(.horizontal, 3)
        .frame(minHeight: EditorialMetrics.minTapTarget)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(palette.segmentedTrack)
                .frame(height: 42)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("触控模式切换：手绘或翻页")
    }

    // MARK: - Regular iPad Floating Capsule Dock (100% Preserved)

    private var regularFloatingCapsuleDock: some View {
        let dockContent = HStack(spacing: 9) {
            // 1. Tools: 钢笔 | 荧光笔 | 橡皮
            HStack(spacing: 3) {
                ForEach(ReaderDoodleTool.allCases) { tool in
                    let isSelected = doodleStore.selectedTool == tool
                    Button {
                        StudioHaptics.selection()
                        doodleStore.selectedTool = tool
                    } label: {
                        Image(systemName: tool.systemImage)
                            .font(.system(size: 14, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(
                                isSelected
                                    ? (tool == .eraser ? palette.vermilion : palette.accent)
                                    : palette.secondaryInk
                            )
                            .frame(width: 38, height: 34)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(
                                        isSelected
                                            ? (tool == .eraser ? palette.vermilionTint : palette.accentTint)
                                            : Color.clear
                                    )
                            )
                            .frame(minHeight: EditorialMetrics.minTapTarget)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                    .hoverEffect(.highlight)
                    .accessibilityLabel(tool.label)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }

            dockDivider

            // 2. 2 Curated Default Swatches (黑色 + 红色) + Native Custom ColorPicker
            HStack(spacing: 7) {
                let effectiveTool = doodleStore.selectedTool == .eraser
                    ? doodleStore.lastInkingTool
                    : doodleStore.selectedTool
                ForEach(ReaderDoodleInkColor.defaultPresets) { color in
                    let isSelected = doodleStore.selectedTool != .eraser && doodleStore.selectedColor == color
                    let dotColor = color.adaptiveSwatchColor(for: effectiveTool)
                    Button {
                        StudioHaptics.selection()
                        doodleStore.selectColor(color)
                    } label: {
                        ZStack {
                            if isSelected {
                                Circle()
                                    .strokeBorder(palette.ink.opacity(0.72), lineWidth: 1.5)
                                    .frame(width: 24, height: 24)
                            }
                            Circle()
                                .fill(dotColor)
                                .frame(width: isSelected ? 16 : 18, height: isSelected ? 16 : 18)
                                .overlay(
                                    Circle()
                                        .strokeBorder(palette.hairline, lineWidth: 0.5)
                                )
                        }
                        .frame(width: 30, height: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                    .hoverEffect(.highlight)
                    .opacity(doodleStore.selectedTool == .eraser ? 0.45 : 1.0)
                    .accessibilityLabel(color.label)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }

                customColorSwatch
            }

            dockDivider

            // 3. Hand Input Toggle: 手绘 <-> 翻页 (Apple Pencil ALWAYS draws!)
            Button {
                StudioHaptics.selection()
                EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                    doodleStore.allowsFingerDrawing.toggle()
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: doodleStore.allowsFingerDrawing ? "hand.draw" : "hand.point.up.left")
                        .font(.system(size: 12.5, weight: .semibold))
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffectsRemoved(reduceMotion)
                        .accessibilityHidden(true)
                    Text(doodleStore.allowsFingerDrawing ? "书写" : "翻页")
                        .font(EditorialFonts.scaled(12, weight: .medium, scale: fontScale))
                        .lineLimit(1)
                }
                .foregroundStyle(doodleStore.allowsFingerDrawing ? palette.ink : palette.accent)
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(
                    Capsule(style: .continuous)
                        .fill(doodleStore.allowsFingerDrawing ? palette.linen : palette.accentTint)
                )
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Capsule())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.95, pressedOpacity: 0.88))
            .hoverEffect(.highlight)
            .accessibilityLabel(doodleStore.allowsFingerDrawing ? "当前手指书写，轻点切换为手指翻页" : "当前手指翻页，Apple Pencil 仍可直接书写")

            dockDivider

            // 4. Undo, Redo & Clear
            HStack(spacing: 2) {
                Button {
                    StudioHaptics.tap()
                    doodleStore.undo()
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(doodleStore.canUndo ? palette.ink : palette.mutedInk.opacity(0.38))
                        .frame(width: 34, height: EditorialMetrics.minTapTarget)
                        .contentShape(Circle())
                }
                .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                .disabled(!doodleStore.canUndo)
                .hoverEffect(.highlight)
                .accessibilityLabel("撤销上一笔")

                Button {
                    StudioHaptics.tap()
                    doodleStore.redo()
                } label: {
                    Image(systemName: "arrow.uturn.forward")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(doodleStore.canRedo ? palette.ink : palette.mutedInk.opacity(0.38))
                        .frame(width: 34, height: EditorialMetrics.minTapTarget)
                        .contentShape(Circle())
                }
                .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                .disabled(!doodleStore.canRedo)
                .hoverEffect(.highlight)
                .accessibilityLabel("重做上一笔")

                Button {
                    StudioHaptics.tap()
                    showClearConfirmation = true
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(doodleStore.hasStrokes ? palette.vermilion : palette.mutedInk.opacity(0.38))
                        .frame(width: 34, height: EditorialMetrics.minTapTarget)
                        .contentShape(Circle())
                }
                .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                .disabled(!doodleStore.hasStrokes)
                .hoverEffect(.highlight)
                .accessibilityLabel("清空本章涂鸦")
            }

            // 5. Primary Finish Pill
            Button {
                StudioHaptics.tap()
                doodleStore.flushSaveNow()
                onDone()
            } label: {
                Text("完成")
                    .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.accentForeground)
                    .padding(.horizontal, 14)
                    .frame(height: 32)
                    .background(palette.accent, in: Capsule())
                    .frame(minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Capsule())
            }
            .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
            .hoverEffect(.highlight)
            .accessibilityLabel("完成")
            .accessibilityHint("保存当前涂鸦并返回正常精读模式")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 2)

        return ZStack(alignment: .bottom) {
            LinearGradient(
                colors: [
                    palette.canvas.opacity(0),
                    palette.canvas.opacity(0.92)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(maxWidth: .infinity)
            .frame(height: 62)
            .allowsHitTesting(false)
            .accessibilityHidden(true)

            Group {
                if #available(iOS 26.0, *) {
                    dockContent
                        .background(
                            Color(uiColor: UIColor { traits in
                                let isDark = traits.userInterfaceStyle == .dark
                                return EditorialRasterColors
                                    .resolve(isDark: isDark, isHighContrast: false)
                                    .elevatedSurface
                                    .withAlphaComponent(isDark ? 0.62 : 0.76)
                            }),
                            in: Capsule()
                        )
                        .glassEffect(.regular.interactive(), in: Capsule())
                        .overlay(
                            Capsule()
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                } else {
                    // Sculpted 100% opaque surface on iPadOS 17–25: zero CABackdropLayer blur & zero alpha-blending over scrolling prose
                    dockContent
                        .background(
                            Capsule()
                                .fill(palette.elevatedSurface)
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                        .studioTopHighlight(cornerRadius: StudioRadius.pill, palette: palette)
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 12)
        }
    }

    private var customColorBinding: Binding<Color> {
        Binding(
            get: { doodleStore.customColor },
            set: { newColor in
                doodleStore.selectCustomColor(newColor)
            }
        )
    }

    private var customColorSwatch: some View {
        let isCustomSelected = doodleStore.selectedTool != .eraser && doodleStore.selectedColor == .custom
        return ZStack {
            if isCustomSelected {
                Circle()
                    .strokeBorder(palette.ink.opacity(0.72), lineWidth: 1.5)
                    .frame(width: 28, height: 28)
                    .allowsHitTesting(false)
            }

            ColorPicker("", selection: customColorBinding, supportsOpacity: false)
                .labelsHidden()
                .scaleEffect(isCompactWidth ? 0.84 : 0.90)
                .accessibilityLabel("自选颜色")
                .accessibilityValue(isCustomSelected ? "已选中" : "未选中")
                .accessibilityHint("打开系统取色器自定义涂鸦颜色")
                .accessibilityAddTraits(isCustomSelected ? .isSelected : [])
        }
        .frame(width: isCompactWidth ? 30 : 32, height: 34)
        .opacity(doodleStore.selectedTool == .eraser ? 0.45 : 1.0)
    }

    private var dockDivider: some View {
        Rectangle()
            .fill(palette.hairline)
            .frame(width: 0.5, height: 18)
            .accessibilityHidden(true)
    }
}

// MARK: - Scratchpad Paper Style

private enum ScratchpadPaperStyle: String, CaseIterable, Identifiable {
    case blank
    case dotGrid
    case squareGrid

    var id: String { rawValue }

    var label: String {
        switch self {
        case .blank: return "空白"
        case .dotGrid: return "点阵"
        case .squareGrid: return "方格"
        }
    }

    var systemImage: String {
        switch self {
        case .blank: return "rectangle"
        case .dotGrid: return "circle.grid.3x3"
        case .squareGrid: return "grid"
        }
    }
}

// MARK: - Pencil Scratchpad Persistence

public enum ScratchpadStorage {
    private static let ioQueue = DispatchQueue(label: "com.haskelllearning.scratchpad.io", qos: .utility)

    public static func fileURL(for chapterId: Int) -> URL? {
        FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("scratchpad_ch\(chapterId).pkdrawing")
    }

    public static func hasSavedDrawing(for chapterId: Int) -> Bool {
        guard let url = fileURL(for: chapterId),
              let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let fileSize = attrs[.size] as? NSNumber else {
            return false
        }
        return fileSize.intValue > 0
    }

    public static func loadDrawing(for chapterId: Int) -> PKDrawing {
        guard let url = fileURL(for: chapterId),
              let data = try? Data(contentsOf: url),
              let drawing = try? PKDrawing(data: data) else {
            return PKDrawing()
        }
        return drawing
    }

    public static func saveDrawing(_ drawing: PKDrawing, for chapterId: Int) {
        guard let url = fileURL(for: chapterId) else { return }
        if drawing.strokes.isEmpty {
            try? FileManager.default.removeItem(at: url)
            return
        }
        let data = drawing.dataRepresentation()
        try? data.write(to: url, options: .atomic)
    }

    nonisolated static func writeDrawingData(_ data: Data?, for chapterId: Int) {
        ioQueue.sync {
            guard let url = FileManager.default
                .urls(for: .documentDirectory, in: .userDomainMask)
                .first?
                .appendingPathComponent("scratchpad_ch\(chapterId).pkdrawing") else {
                return
            }
            guard let data, !data.isEmpty else {
                try? FileManager.default.removeItem(at: url)
                return
            }
            try? data.write(to: url, options: .atomic)
        }
    }

    nonisolated static func loadDrawingAsync(for chapterId: Int) async -> PKDrawing? {
        guard let url = FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("scratchpad_ch\(chapterId).pkdrawing"),
              FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        guard let data = try? Data(contentsOf: url),
              let drawing = try? PKDrawing(data: data),
              !drawing.strokes.isEmpty else {
            return nil
        }
        return drawing
    }

    public static func clearDrawing(for chapterId: Int) {
        guard let url = fileURL(for: chapterId) else { return }
        try? FileManager.default.removeItem(at: url)
    }
}

// MARK: - Pencil Scratchpad View

public struct PencilScratchpadView: View {
    public let chapterId: Int

    @Environment(AppStateStore.self) private var store: AppStateStore?
    @Environment(\.editorialPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var displayScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var canvasController = PencilCanvasController()
    @State private var paperStyle: ScratchpadPaperStyle = .dotGrid
    @State private var pencilOnlyInput: Bool = false
    @State private var isEraserActive: Bool = false
    @State private var canUndo: Bool = false
    @State private var canRedo: Bool = false
    @State private var strokeCount: Int = 0
    @State private var showClearConfirmation: Bool = false
    @State private var shareImageItem: ShareImagePayload? = nil

    public init(chapterId: Int) {
        self.chapterId = chapterId
    }

    public var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                // Paper / Ink surface + subtle grid texture (Equatable async Canvas)
                ScratchpadPaperBackground(style: paperStyle, palette: palette)
                    .equatable()
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
                        value: paperStyle
                    )
                    .ignoresSafeArea(edges: .bottom)

                // Native PencilKit drawing surface
                PencilKitCanvasRepresentable(
                    chapterId: chapterId,
                    controller: canvasController,
                    isDarkTheme: colorScheme == .dark,
                    defaultInkUIColor: UIColor(palette.ink),
                    pencilOnlyInput: pencilOnlyInput,
                    isEraserActive: $isEraserActive,
                    canUndo: $canUndo,
                    canRedo: $canRedo,
                    strokeCount: $strokeCount
                )
                .ignoresSafeArea(edges: .bottom)
                .accessibilityLabel("第 \(chapterId) 章 Apple Pencil 推导草稿画布")
                .accessibilityHint("支持 Apple Pencil 与手指书写，双击 Apple Pencil 可快速切换画笔与橡皮擦")

                // Whisper-quiet empty canvas watermark (dot-grid + PKToolPicker speak for themselves)
                if strokeCount == 0 {
                    Image(systemName: "applepencil.and.scribble")
                        .font(.title2)
                        .foregroundStyle(palette.mutedInk.opacity(0.45))
                        .padding(.top, 44)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }

                // Unified global HUD toast overlay rendered cleanly inside the modal sheet
                if let toast = store?.activeHudToast {
                    StudioHudToastView(toast: toast)
                        .id(toast.id)
                        .padding(.top, 14)
                        .allowsHitTesting(false)
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(
                EditorialMotion.resolve(EditorialMotion.hudPop, reduceMotion: reduceMotion),
                value: store?.activeHudToast
            )
            .navigationTitle("第 \(String(format: "%02d", chapterId)) 章 · 草稿纸")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button {
                        StudioHaptics.tap()
                        canvasController.undo()
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                    }
                    .disabled(!canUndo)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("撤销笔迹")

                    Button {
                        StudioHaptics.tap()
                        canvasController.redo()
                    } label: {
                        Image(systemName: "arrow.uturn.forward")
                    }
                    .disabled(!canRedo)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("重做笔迹")

                    Button {
                        StudioHaptics.tap()
                        EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                            canvasController.togglePenEraser(defaultInkColor: UIColor(palette.ink))
                        }
                    } label: {
                        Image(systemName: isEraserActive ? "eraser.fill" : "pencil.tip")
                            .foregroundStyle(isEraserActive ? palette.vermilion : palette.accent)
                            .contentTransition(.symbolEffect(.replace))
                            .symbolEffect(.bounce, value: isEraserActive)
                            .symbolEffectsRemoved(reduceMotion)
                    }
                    .hoverEffect(.highlight)
                    .accessibilityLabel(isEraserActive ? "当前为橡皮擦，轻点切换回钢笔" : "当前为钢笔，轻点切换至橡皮擦")

                    Button {
                        StudioHaptics.selection()
                        EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                            pencilOnlyInput.toggle()
                        }
                        store?.showHud(
                            icon: pencilOnlyInput ? "applepencil" : "hand.draw",
                            message: pencilOnlyInput ? "已开启仅 Apple Pencil 书写" : "已允许手指与 Apple Pencil 共同书写",
                            tone: .accent
                        )
                    } label: {
                        Image(systemName: pencilOnlyInput ? "applepencil" : "hand.draw")
                            .foregroundStyle(pencilOnlyInput ? palette.accent : palette.secondaryInk)
                            .contentTransition(.symbolEffect(.replace))
                            .symbolEffect(.bounce, value: pencilOnlyInput)
                            .symbolEffectsRemoved(reduceMotion)
                    }
                    .hoverEffect(.highlight)
                    .accessibilityLabel(pencilOnlyInput ? "当前仅 Apple Pencil 书写，轻点允许手指输入" : "当前支持手指与手写笔，轻点切换为仅 Apple Pencil")
                }

                if horizontalSizeClass == .regular {
                    ToolbarItem(placement: .principal) {
                        StudioSlidingSegmentedControl(
                            options: ScratchpadPaperStyle.allCases,
                            selection: $paperStyle,
                            style: .compact,
                            accessibilityTitle: "背景网格样式",
                            title: \.label
                        )
                        .frame(width: 220)
                    }
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    if horizontalSizeClass != .regular {
                        Menu {
                            Picker("纸面底纹", selection: $paperStyle) {
                                ForEach(ScratchpadPaperStyle.allCases) { style in
                                    Label(style.label, systemImage: style.systemImage).tag(style)
                                }
                            }
                        } label: {
                            Image(systemName: paperStyle.systemImage)
                                .contentTransition(.symbolEffect(.replace))
                                .symbolEffectsRemoved(reduceMotion)
                        }
                        .hoverEffect(.highlight)
                        .accessibilityLabel("切换纸面底纹，当前为\(paperStyle.label)")
                    }

                    Menu {
                        Toggle(isOn: $pencilOnlyInput) {
                            Label("仅 Apple Pencil 书写", systemImage: pencilOnlyInput ? "applepencil" : "hand.draw")
                        }

                        Divider()

                        Button {
                            prepareSharePNG()
                        } label: {
                            Label("导出 / 分享 PNG", systemImage: "square.and.arrow.up")
                        }
                        .disabled(strokeCount == 0)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .hoverEffect(.highlight)
                    .accessibilityLabel("画布选项与导出")

                    Button(role: .destructive) {
                        showClearConfirmation = true
                    } label: {
                        Image(systemName: "trash")
                    }
                    .disabled(strokeCount == 0)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("清空本章草稿纸")

                    Button {
                        StudioHaptics.tap()
                        canvasController.saveNow(for: chapterId)
                        dismiss()
                    } label: {
                        Text("完成")
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accent)
                    }
                    .hoverEffect(.highlight)
                    .accessibilityLabel("保存并关闭草稿纸")
                }
            }
            .animation(
                EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion),
                value: strokeCount == 0
            )
            .confirmationDialog(
                "清空第 \(String(format: "%02d", chapterId)) 章草稿纸？",
                isPresented: $showClearConfirmation,
                titleVisibility: .visible
            ) {
                Button("清空全部笔迹", role: .destructive) {
                    StudioHaptics.tap()
                    canvasController.clear(for: chapterId)
                    store?.showHud(
                        icon: "trash",
                        message: "已清空本章草稿纸",
                        tone: .neutral
                    )
                }
                Button("取消", role: .cancel) {}
            }
            .sheet(item: $shareImageItem) { payload in
                StudioActivityShareSheet(items: [payload.image])
                    .presentationDetents([.medium, .large])
            }
            .onDisappear {
                canvasController.saveNow(for: chapterId)
            }
        }
    }

    // MARK: - PNG Export

    private func renderCurrentDrawingImage() -> UIImage? {
        canvasController.renderCompositePNG(
            paperStyle: paperStyle,
            palette: palette,
            scale: max(displayScale, 2.0)
        )
    }

    private func prepareSharePNG() {
        guard let image = renderCurrentDrawingImage() else {
            store?.showHud(
                icon: "scribble.variable",
                message: "当前画布为空",
                tone: .neutral
            )
            return
        }
        shareImageItem = ShareImagePayload(image: image)
    }
}

// MARK: - Share Payload

private struct ShareImagePayload: Identifiable {
    let id = UUID()
    let image: UIImage
}

// MARK: - Paper / Ink Grid Background (Equatable Async Canvas — Zero Redundant Metal Backing)

private struct ScratchpadPaperBackground: View, Equatable {
    let style: ScratchpadPaperStyle
    let palette: EditorialPalette

    var body: some View {
        ZStack {
            palette.canvas

            if style != .blank {
                Canvas(opaque: false, rendersAsynchronously: true) { context, size in
                    let ruleColor = palette.hairline
                    switch style {
                    case .dotGrid:
                        let step: CGFloat = 28
                        let dotSize: CGFloat = 2.0
                        let half = dotSize / 2
                        var dotsPath = Path()
                        var y: CGFloat = step
                        while y < size.height {
                            var x: CGFloat = step
                            while x < size.width {
                                dotsPath.addEllipse(in: CGRect(x: x - half, y: y - half, width: dotSize, height: dotSize))
                                x += step
                            }
                            y += step
                        }
                        context.fill(dotsPath, with: .color(ruleColor))

                    case .squareGrid:
                        let step: CGFloat = 32
                        var path = Path()
                        var x: CGFloat = step
                        while x < size.width {
                            path.move(to: CGPoint(x: x, y: 0))
                            path.addLine(to: CGPoint(x: x, y: size.height))
                            x += step
                        }
                        var y: CGFloat = step
                        while y < size.height {
                            path.move(to: CGPoint(x: 0, y: y))
                            path.addLine(to: CGPoint(x: size.width, y: y))
                            y += step
                        }
                        context.stroke(path, with: .color(ruleColor), lineWidth: 0.75)

                    case .blank:
                        break
                    }
                }
            }
        }
    }
}

// MARK: - Pencil Canvas Controller

@MainActor
private final class PencilCanvasController {
    weak var canvasView: PKCanvasView?
    var lastInkingTool: PKTool = PKInkingTool(
        .pen,
        color: EditorialRasterColors.resolve(isDark: false, isHighContrast: false).ink,
        width: 3.5
    )
    var hasUnsavedChanges: Bool = false
    var isSuppressingDrawingChange: Bool = false
    var onStateSync: (@MainActor () -> Void)?
    var onCancelPendingSave: (() -> Void)?

    func undo() {
        guard let undoManager = canvasView?.undoManager, undoManager.canUndo else { return }
        undoManager.undo()
        hasUnsavedChanges = true
        onStateSync?()
    }

    func redo() {
        guard let undoManager = canvasView?.undoManager, undoManager.canRedo else { return }
        undoManager.redo()
        hasUnsavedChanges = true
        onStateSync?()
    }

    func clear(for chapterId: Int) {
        guard let canvasView else { return }
        onCancelPendingSave?()
        isSuppressingDrawingChange = true
        canvasView.drawing = PKDrawing()
        isSuppressingDrawingChange = false
        hasUnsavedChanges = false
        Task.detached(priority: .utility) {
            ScratchpadStorage.writeDrawingData(nil, for: chapterId)
        }
        onStateSync?()
    }

    func saveNow(for chapterId: Int) {
        onCancelPendingSave?()
        guard hasUnsavedChanges, let canvasView else { return }
        hasUnsavedChanges = false
        let drawing = canvasView.drawing
        let data = drawing.strokes.isEmpty ? nil : drawing.dataRepresentation()
        Task.detached(priority: .utility) {
            ScratchpadStorage.writeDrawingData(data, for: chapterId)
        }
    }

    func togglePenEraser(defaultInkColor: UIColor) {
        guard let canvasView else { return }
        if canvasView.tool is PKEraserTool {
            canvasView.tool = lastInkingTool
        } else {
            if canvasView.tool is PKInkingTool {
                lastInkingTool = canvasView.tool
            } else {
                lastInkingTool = PKInkingTool(.pen, color: defaultInkColor, width: 3.5)
            }
            canvasView.tool = PKEraserTool(.vector)
        }
        onStateSync?()
    }

    func renderCompositePNG(
        paperStyle: ScratchpadPaperStyle,
        palette: EditorialPalette,
        scale: CGFloat
    ) -> UIImage? {
        guard let canvasView else { return nil }
        let drawing = canvasView.drawing
        guard !drawing.strokes.isEmpty, !drawing.bounds.isEmpty else { return nil }

        let bounds = canvasView.bounds.isEmpty
            ? CGRect(origin: .zero, size: CGSize(width: 1024, height: 768))
            : canvasView.bounds
        let exportRect = bounds.union(drawing.bounds.insetBy(dx: -32, dy: -32))
        guard exportRect.width > 0, exportRect.height > 0 else { return nil }

        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: exportRect.size, format: format)
        let bgColor = UIColor(palette.canvas)
        let ruleColor = UIColor(palette.hairline)

        return renderer.image { ctx in
            let cg = ctx.cgContext
            bgColor.setFill()
            cg.fill(CGRect(origin: .zero, size: exportRect.size))

            cg.setStrokeColor(ruleColor.cgColor)
            cg.setFillColor(ruleColor.cgColor)
            switch paperStyle {
            case .dotGrid:
                let step: CGFloat = 28
                var y: CGFloat = step
                while y < exportRect.height {
                    var x: CGFloat = step
                    while x < exportRect.width {
                        cg.fillEllipse(in: CGRect(x: x - 1, y: y - 1, width: 2, height: 2))
                        x += step
                    }
                    y += step
                }
            case .squareGrid:
                let step: CGFloat = 32
                cg.setLineWidth(0.75)
                var x: CGFloat = step
                while x < exportRect.width {
                    cg.move(to: CGPoint(x: x, y: 0))
                    cg.addLine(to: CGPoint(x: x, y: exportRect.height))
                    x += step
                }
                var y: CGFloat = step
                while y < exportRect.height {
                    cg.move(to: CGPoint(x: 0, y: y))
                    cg.addLine(to: CGPoint(x: exportRect.width, y: y))
                    y += step
                }
                cg.strokePath()
            case .blank:
                break
            }

            let drawingImage = drawing.image(from: exportRect, scale: scale)
            drawingImage.draw(in: CGRect(origin: .zero, size: exportRect.size))
        }
    }
}

// MARK: - PencilKit UIViewRepresentable (Canonical Single PKToolPicker Lifecycle)

private struct PencilKitCanvasRepresentable: UIViewRepresentable {
    let chapterId: Int
    let controller: PencilCanvasController
    let isDarkTheme: Bool
    let defaultInkUIColor: UIColor
    let pencilOnlyInput: Bool
    @Binding var isEraserActive: Bool
    @Binding var canUndo: Bool
    @Binding var canRedo: Bool
    @Binding var strokeCount: Int

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.drawingPolicy = pencilOnlyInput ? .pencilOnly : .anyInput
        canvas.alwaysBounceVertical = false
        canvas.alwaysBounceHorizontal = false
        canvas.overrideUserInterfaceStyle = isDarkTheme ? .dark : .light

        let defaultTool = PKInkingTool(.pen, color: defaultInkUIColor, width: 3.5)
        canvas.tool = defaultTool
        controller.lastInkingTool = defaultTool

        canvas.delegate = context.coordinator

        let pencilInteraction = UIPencilInteraction()
        pencilInteraction.delegate = context.coordinator
        canvas.addInteraction(pencilInteraction)

        // Single retained PKToolPicker attached as observer BEFORE becoming first responder
        let toolPicker = context.coordinator.toolPicker
        toolPicker.addObserver(canvas)
        toolPicker.addObserver(context.coordinator)
        toolPicker.setVisible(true, forFirstResponder: canvas)

        controller.canvasView = canvas
        controller.onStateSync = { [weak coordinator = context.coordinator, weak canvas] in
            guard let coordinator, let canvas else { return }
            coordinator.syncState(from: canvas)
        }
        controller.onCancelPendingSave = { [weak coordinator = context.coordinator] in
            coordinator?.cancelPendingSave()
        }

        // Load persisted chapter drawing off the main thread so sheet presentation stays 120fps
        let targetChapterId = chapterId
        let coordinator = context.coordinator
        coordinator.loadTask = Task { @MainActor [weak canvas, weak coordinator] in
            let loaded = await Task.detached(priority: .userInitiated) {
                await ScratchpadStorage.loadDrawingAsync(for: targetChapterId)
            }.value
            guard !Task.isCancelled, let canvas, let coordinator else { return }
            if let loaded, canvas.drawing != loaded, canvas.drawing.strokes.isEmpty {
                coordinator.isApplyingLoadedDrawing = true
                canvas.drawing = loaded
                coordinator.isApplyingLoadedDrawing = false
            }
            coordinator.toolPicker.setVisible(true, forFirstResponder: canvas)
            canvas.becomeFirstResponder()
            coordinator.syncState(from: canvas)
        }

        return canvas
    }

    func updateUIView(_ uiView: PKCanvasView, context: Context) {
        context.coordinator.parent = self
        let desiredStyle: UIUserInterfaceStyle = isDarkTheme ? .dark : .light
        if uiView.overrideUserInterfaceStyle != desiredStyle {
            uiView.overrideUserInterfaceStyle = desiredStyle
        }
        let desiredPolicy: PKCanvasViewDrawingPolicy = pencilOnlyInput ? .pencilOnly : .anyInput
        if uiView.drawingPolicy != desiredPolicy {
            uiView.drawingPolicy = desiredPolicy
        }
    }

    static func dismantleUIView(_ uiView: PKCanvasView, coordinator: Coordinator) {
        coordinator.loadTask?.cancel()
        coordinator.cancelPendingSave()
        if coordinator.parent.controller.hasUnsavedChanges {
            coordinator.parent.controller.hasUnsavedChanges = false
            let drawing = uiView.drawing
            let data = drawing.strokes.isEmpty ? nil : drawing.dataRepresentation()
            let chapterId = coordinator.parent.chapterId
            Task.detached(priority: .utility) {
                ScratchpadStorage.writeDrawingData(data, for: chapterId)
            }
        }
        coordinator.toolPicker.setVisible(false, forFirstResponder: uiView)
        coordinator.toolPicker.removeObserver(uiView)
        coordinator.toolPicker.removeObserver(coordinator)
        uiView.resignFirstResponder()
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate, PKToolPickerObserver, UIPencilInteractionDelegate {
        var parent: PencilKitCanvasRepresentable
        let toolPicker = PKToolPicker()
        var loadTask: Task<Void, Never>?
        var pendingSaveTask: Task<Void, Never>?
        var isApplyingLoadedDrawing: Bool = false

        init(parent: PencilKitCanvasRepresentable) {
            self.parent = parent
        }

        func cancelPendingSave() {
            pendingSaveTask?.cancel()
            pendingSaveTask = nil
        }

        @MainActor
        func syncState(from canvasView: PKCanvasView) {
            let undoAvailable = canvasView.undoManager?.canUndo ?? false
            let redoAvailable = canvasView.undoManager?.canRedo ?? false
            let count = canvasView.drawing.strokes.count
            let eraserOn = canvasView.tool is PKEraserTool

            if parent.canUndo != undoAvailable {
                parent.canUndo = undoAvailable
            }
            if parent.canRedo != redoAvailable {
                parent.canRedo = redoAvailable
            }
            if parent.strokeCount != count {
                parent.strokeCount = count
            }
            if parent.isEraserActive != eraserOn {
                parent.isEraserActive = eraserOn
            }
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            guard !isApplyingLoadedDrawing else { return }
            let isSuppressed = MainActor.assumeIsolated { () -> Bool in
                if parent.controller.isSuppressingDrawingChange {
                    return true
                }
                parent.controller.hasUnsavedChanges = true
                return false
            }
            guard !isSuppressed else { return }

            let chapterId = parent.chapterId
            let drawing = canvasView.drawing
            let isEmpty = drawing.strokes.isEmpty

            Task { @MainActor [weak self, weak canvasView] in
                guard let self, let canvasView else { return }
                self.syncState(from: canvasView)
            }

            pendingSaveTask?.cancel()
            pendingSaveTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 450_000_000)
                guard !Task.isCancelled, let self else { return }
                let shouldWrite = await MainActor.run { () -> Bool in
                    guard self.parent.controller.hasUnsavedChanges else { return false }
                    self.parent.controller.hasUnsavedChanges = false
                    return true
                }
                guard shouldWrite else { return }
                await Task.detached(priority: .utility) {
                    let data = isEmpty ? nil : drawing.dataRepresentation()
                    ScratchpadStorage.writeDrawingData(data, for: chapterId)
                }.value
            }
        }

        func toolPickerSelectedToolDidChange(_ toolPicker: PKToolPicker) {
            let selected = toolPicker.selectedTool
            Task { @MainActor [weak self] in
                guard let self, let canvasView = self.parent.controller.canvasView else { return }
                if selected is PKInkingTool {
                    self.parent.controller.lastInkingTool = selected
                }
                self.syncState(from: canvasView)
            }
        }

        func pencilInteractionDidTap(_ interaction: UIPencilInteraction) {
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.parent.controller.togglePenEraser(defaultInkColor: self.parent.defaultInkUIColor)
            }
        }
    }
}

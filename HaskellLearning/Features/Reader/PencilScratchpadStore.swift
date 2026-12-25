import Observation
import SwiftUI
import UIKit

// MARK: - Per-Chapter Inline Doodle Store (Atomic JSON in Application Support/ReaderDoodles/)

private struct ReaderDoodleFilePayload: Codable, Sendable {
    let version: Int
    let chapterId: Int
    let strokes: [ReaderInkStroke]
}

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

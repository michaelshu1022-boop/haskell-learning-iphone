import CoreGraphics
import Foundation
import SwiftUI

// MARK: - Color Hex Helper (Private to Duolingo Tactile Icons)

private extension Color {
    init(duolingoHex hex: UInt32, opacity: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

// MARK: - Original Option B (Duolingo 轻立体积木) Icon Taxonomy

/// Semantic icon taxonomy for the `λ Haskell` navigation & tool badges,
/// strictly implementing Original Option B (`Duolingo 轻立体积木`, 48×48 geometric vectors).
public enum DuolingoTactileIconKind: String, CaseIterable, Hashable, Sendable, Identifiable {
    case reader
    case reduction
    case graph
    case workshop
    case reference
    case settings
    case daily

    public var id: String { rawValue }

    /// Primary saturated 2.5D block face color (Option B exact hexes).
    public var faceColor: Color {
        switch self {
        case .reader: return Color(duolingoHex: 0x1CB0F6)
        case .reduction: return Color(duolingoHex: 0x58CC02)
        case .graph: return Color(duolingoHex: 0x7A5AF8)
        case .workshop: return Color(duolingoHex: 0xFF9600)
        case .reference: return Color(duolingoHex: 0xFF4B4B)
        case .settings: return Color(duolingoHex: 0x6B7A90)
        case .daily: return Color(duolingoHex: 0xFFC800)
        }
    }

    /// Deeper 3.5–4px physical bottom press-lip bevel color (Option B exact hexes).
    public var lipColor: Color {
        switch self {
        case .reader: return Color(duolingoHex: 0x1485BD)
        case .reduction: return Color(duolingoHex: 0x43A000)
        case .graph: return Color(duolingoHex: 0x5B3FD4)
        case .workshop: return Color(duolingoHex: 0xD67600)
        case .reference: return Color(duolingoHex: 0xD43131)
        case .settings: return Color(duolingoHex: 0x4E5B6E)
        case .daily: return Color(duolingoHex: 0xD99B00)
        }
    }

    /// Soft tinted capsule / pill fill harmonized for Light (`柔白`) and Dark (`墨夜`) surfaces.
    public func tintFill(isDark: Bool) -> Color {
        switch self {
        case .reader:
            return Color(duolingoHex: isDark ? 0x122D40 : 0xE6F7FF)
        case .reduction:
            return Color(duolingoHex: isDark ? 0x173216 : 0xECFCE0)
        case .graph:
            return Color(duolingoHex: isDark ? 0x241D44 : 0xF1EDFF)
        case .workshop:
            return Color(duolingoHex: isDark ? 0x3A250C : 0xFFF4E0)
        case .reference:
            return Color(duolingoHex: isDark ? 0x3A191B : 0xFFECEC)
        case .settings:
            return Color(duolingoHex: isDark ? 0x222938 : 0xEEF1F5)
        case .daily:
            return Color(duolingoHex: isDark ? 0x3A2F0C : 0xFFF7DB)
        }
    }

    /// Brightened legible accent ink for obsidian dark surfaces (`#0B0D12` / `#181F2D`).
    public var darkAccentColor: Color {
        switch self {
        case .reader: return Color(duolingoHex: 0x52C7FF)
        case .reduction: return Color(duolingoHex: 0x7CE229)
        case .graph: return Color(duolingoHex: 0xA994FF)
        case .workshop: return Color(duolingoHex: 0xFFB443)
        case .reference: return Color(duolingoHex: 0xFF7A7A)
        case .settings: return Color(duolingoHex: 0xA5B4CA)
        case .daily: return Color(duolingoHex: 0xFFD84A)
        }
    }

    /// Accessible foreground text/badge color tuned for the active surface polarity.
    public func foregroundAccent(isDark: Bool) -> Color {
        isDark ? darkAccentColor : lipColor
    }

    public var accessibilityTitle: String {
        switch self {
        case .reader: return "精读"
        case .reduction: return "归约"
        case .graph: return "图谱"
        case .workshop: return "交互工坊"
        case .reference: return "速查"
        case .settings: return "设置"
        case .daily: return "今日日课"
        }
    }
}

// MARK: - Option B 48×48 Vector Canvas Renderer

/// Renders any of the 6 Original Option B (`Duolingo 轻立体积木`) 2.5D icons via SwiftUI `Canvas`,
/// scaled cleanly from its canonical `48×48` vector grid to `size × size`.
///
/// - `isActive == true`: Saturated 2.5D colored block with `3.5–4px` darker bottom press-lip bevel,
///   top-left white specular gleam, and crisp white/gold inner glyphs.
/// - `isActive == false`: Sculpted stone block (`#E5E8EE` / `#CBD2DC` / `#8E99AB` in Light;
///   `#2F394B` / `#1B212E` / `#8F9BB0` in Dark).
public struct DuolingoTactileIconView: View {
    public let kind: DuolingoTactileIconKind
    public let isActive: Bool
    public let isDark: Bool
    public let size: CGFloat

    public init(
        kind: DuolingoTactileIconKind,
        isActive: Bool = true,
        isDark: Bool = false,
        size: CGFloat = 24
    ) {
        self.kind = kind
        self.isActive = isActive
        self.isDark = isDark
        self.size = size
    }

    public var body: some View {
        Canvas(opaque: false, colorMode: .nonLinear, rendersAsynchronously: false) { context, canvasSize in
            let side = min(canvasSize.width, canvasSize.height)
            guard side > 0 else { return }
            let scale = side / 48.0
            let dx = (canvasSize.width - side) * 0.5
            let dy = (canvasSize.height - side) * 0.5

            context.translateBy(x: dx, y: dy)
            context.scaleBy(x: scale, y: scale)

            switch kind {
            case .reader:
                Self.drawReader(in: &context, isActive: isActive, isDark: isDark)
            case .reduction:
                Self.drawReduction(in: &context, isActive: isActive, isDark: isDark)
            case .graph:
                Self.drawGraph(in: &context, isActive: isActive, isDark: isDark)
            case .workshop:
                Self.drawWorkshop(in: &context, isActive: isActive, isDark: isDark)
            case .reference:
                Self.drawReference(in: &context, isActive: isActive, isDark: isDark)
            case .settings:
                Self.drawSettings(in: &context, isActive: isActive, isDark: isDark)
            case .daily:
                Self.drawDaily(in: &context, isActive: isActive, isDark: isDark)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    // MARK: - Path Helpers

    private static func roundedRectPath(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat, radius: CGFloat) -> Path {
        let clampedRadius = min(radius, min(width, height) * 0.5)
        return Path(
            roundedRect: CGRect(x: x, y: y, width: width, height: height),
            cornerRadius: clampedRadius,
            style: .circular
        )
    }

    private static func circlePath(cx: CGFloat, cy: CGFloat, r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
    }

    private static func rotatedRoundedRectPath(
        x: CGFloat,
        y: CGFloat,
        width: CGFloat,
        height: CGFloat,
        radius: CGFloat,
        degrees: CGFloat,
        anchorX: CGFloat,
        anchorY: CGFloat
    ) -> Path {
        let base = roundedRectPath(x: x, y: y, width: width, height: height, radius: radius)
        let radians = degrees * .pi / 180.0
        var transform = CGAffineTransform(translationX: anchorX, y: anchorY)
        transform = transform.rotated(by: radians)
        transform = transform.translatedBy(x: -anchorX, y: -anchorY)
        return base.applying(transform)
    }

    // MARK: - 1. Reader (精读 · 硬壳精装书块 + 奶油书页与金书签)

    private static func drawReader(in context: inout GraphicsContext, isActive: Bool, isDark: Bool) {
        let lipColor: Color = isActive
            ? Color(duolingoHex: 0x1485BD)
            : Color(duolingoHex: isDark ? 0x1B212E : 0xCBD2DC)
        let pagesFill: Color = isActive
            ? Color(duolingoHex: 0xFFF8E6)
            : Color(duolingoHex: isDark ? 0x3D485C : 0xF5F7FA)
        let pageRuleColor: Color = isActive
            ? Color(duolingoHex: 0xE3D1A8)
            : Color(duolingoHex: isDark ? 0x252E3E : 0xD2DAE5)
        let coverFace: Color = isActive
            ? Color(duolingoHex: 0x1CB0F6)
            : Color(duolingoHex: isDark ? 0x2F394B : 0xE5E8EE)
        let spineFace: Color = isActive
            ? Color(duolingoHex: 0x1598D8)
            : Color(duolingoHex: isDark ? 0x263042 : 0xD6DCE6)
        let gleamOpacity: Double = isActive ? 0.38 : (isDark ? 0.16 : 0.58)
        let bookmarkFill: Color = isActive
            ? Color(duolingoHex: 0xFFC800)
            : Color(duolingoHex: isDark ? 0x526077 : 0xB2BCCB)
        let bookmarkFold: Color = isActive
            ? Color(duolingoHex: 0xD99B00, opacity: 0.32)
            : Color(duolingoHex: isDark ? 0x1B212E : 0x96A2B5, opacity: isDark ? 0.38 : 0.32)
        let barInk: Color = isActive
            ? Color.white
            : Color(duolingoHex: isDark ? 0x8F9BB0 : 0x8E99AB)
        let barSecondaryOpacity: Double = isActive ? 0.85 : 0.78

        // Back cover / 3D base lip
        var basePath = Path()
        basePath.move(to: CGPoint(x: 9, y: 11))
        basePath.addLine(to: CGPoint(x: 37, y: 11))
        basePath.addCurve(to: CGPoint(x: 42, y: 16.5), control1: CGPoint(x: 40.3, y: 11), control2: CGPoint(x: 42, y: 13.2))
        basePath.addLine(to: CGPoint(x: 42, y: 37.5))
        basePath.addCurve(to: CGPoint(x: 35.5, y: 44), control1: CGPoint(x: 42, y: 41.2), control2: CGPoint(x: 39.2, y: 44))
        basePath.addLine(to: CGPoint(x: 12.5, y: 44))
        basePath.addCurve(to: CGPoint(x: 6, y: 37.5), control1: CGPoint(x: 8.5, y: 44), control2: CGPoint(x: 6, y: 41.2))
        basePath.addLine(to: CGPoint(x: 6, y: 15))
        basePath.addCurve(to: CGPoint(x: 9, y: 11), control1: CGPoint(x: 6, y: 12.8), control2: CGPoint(x: 7.2, y: 11))
        basePath.closeSubpath()
        context.fill(basePath, with: .color(lipColor))

        // Cream page block
        var pagesPath = Path()
        pagesPath.move(to: CGPoint(x: 10, y: 32.5))
        pagesPath.addLine(to: CGPoint(x: 38.6, y: 32.5))
        pagesPath.addCurve(to: CGPoint(x: 40.3, y: 34.2), control1: CGPoint(x: 39.6, y: 32.5), control2: CGPoint(x: 40.3, y: 33.2))
        pagesPath.addLine(to: CGPoint(x: 40.3, y: 37.2))
        pagesPath.addCurve(to: CGPoint(x: 36.6, y: 40.6), control1: CGPoint(x: 40.3, y: 39.3), control2: CGPoint(x: 38.7, y: 40.6))
        pagesPath.addLine(to: CGPoint(x: 11.8, y: 40.6))
        pagesPath.addCurve(to: CGPoint(x: 8.5, y: 37.5), control1: CGPoint(x: 9.8, y: 40.6), control2: CGPoint(x: 8.5, y: 39.4))
        pagesPath.addLine(to: CGPoint(x: 8.5, y: 34))
        pagesPath.addCurve(to: CGPoint(x: 10, y: 32.5), control1: CGPoint(x: 8.5, y: 33.2), control2: CGPoint(x: 9.2, y: 32.5))
        pagesPath.closeSubpath()
        context.fill(pagesPath, with: .color(pagesFill))

        // Page edge rule
        var rulePath = Path()
        rulePath.move(to: CGPoint(x: 12.5, y: 37.3))
        rulePath.addLine(to: CGPoint(x: 36.6, y: 37.3))
        context.stroke(
            rulePath,
            with: .color(pageRuleColor),
            style: StrokeStyle(lineWidth: 1.8, lineCap: .round)
        )

        // Front hardcover face
        var coverPath = Path()
        coverPath.move(to: CGPoint(x: 6, y: 12))
        coverPath.addCurve(to: CGPoint(x: 12.6, y: 5.5), control1: CGPoint(x: 6, y: 8.2), control2: CGPoint(x: 8.8, y: 5.5))
        coverPath.addLine(to: CGPoint(x: 35.5, y: 5.5))
        coverPath.addCurve(to: CGPoint(x: 42, y: 12), control1: CGPoint(x: 39.3, y: 5.5), control2: CGPoint(x: 42, y: 8.2))
        coverPath.addLine(to: CGPoint(x: 42, y: 29.5))
        coverPath.addCurve(to: CGPoint(x: 36, y: 35.2), control1: CGPoint(x: 42, y: 33), control2: CGPoint(x: 39.5, y: 35.2))
        coverPath.addLine(to: CGPoint(x: 12, y: 35.2))
        coverPath.addCurve(to: CGPoint(x: 6, y: 29.5), control1: CGPoint(x: 8.5, y: 35.2), control2: CGPoint(x: 6, y: 33))
        coverPath.closeSubpath()
        context.fill(coverPath, with: .color(coverFace))

        // Left spine band
        var spinePath = Path()
        spinePath.move(to: CGPoint(x: 6, y: 12))
        spinePath.addCurve(to: CGPoint(x: 12.6, y: 5.5), control1: CGPoint(x: 6, y: 8.2), control2: CGPoint(x: 8.8, y: 5.5))
        spinePath.addLine(to: CGPoint(x: 14, y: 5.5))
        spinePath.addLine(to: CGPoint(x: 14, y: 35.2))
        spinePath.addLine(to: CGPoint(x: 12, y: 35.2))
        spinePath.addCurve(to: CGPoint(x: 6, y: 29.5), control1: CGPoint(x: 8.5, y: 35.2), control2: CGPoint(x: 6, y: 33))
        spinePath.closeSubpath()
        context.fill(spinePath, with: .color(spineFace))

        // Lower-left spine wrap
        var spineWrap = Path()
        spineWrap.move(to: CGPoint(x: 6, y: 28.5))
        spineWrap.addLine(to: CGPoint(x: 6, y: 37.5))
        spineWrap.addCurve(to: CGPoint(x: 12.5, y: 44), control1: CGPoint(x: 6, y: 41.2), control2: CGPoint(x: 8.5, y: 44))
        spineWrap.addLine(to: CGPoint(x: 13.8, y: 44))
        spineWrap.addLine(to: CGPoint(x: 13.8, y: 40.6))
        spineWrap.addLine(to: CGPoint(x: 12.2, y: 40.6))
        spineWrap.addCurve(to: CGPoint(x: 8.8, y: 37.4), control1: CGPoint(x: 10, y: 40.6), control2: CGPoint(x: 8.8, y: 39.4))
        spineWrap.addLine(to: CGPoint(x: 8.8, y: 33.6))
        spineWrap.addCurve(to: CGPoint(x: 6, y: 28.5), control1: CGPoint(x: 7, y: 32.6), control2: CGPoint(x: 6, y: 30.8))
        spineWrap.closeSubpath()
        context.fill(spineWrap, with: .color(lipColor))

        // Top-left white specular gleam
        context.fill(
            roundedRectPath(x: 16.8, y: 9, width: 9.5, height: 3.2, radius: 1.6),
            with: .color(Color.white.opacity(gleamOpacity))
        )

        // Ribbon bookmark
        var bookmarkPath = Path()
        bookmarkPath.move(to: CGPoint(x: 29.2, y: 4.5))
        bookmarkPath.addCurve(to: CGPoint(x: 31.2, y: 2.5), control1: CGPoint(x: 29.2, y: 3.4), control2: CGPoint(x: 30.1, y: 2.5))
        bookmarkPath.addLine(to: CGPoint(x: 36.2, y: 2.5))
        bookmarkPath.addCurve(to: CGPoint(x: 38.2, y: 4.5), control1: CGPoint(x: 37.3, y: 2.5), control2: CGPoint(x: 38.2, y: 3.4))
        bookmarkPath.addLine(to: CGPoint(x: 38.2, y: 17.2))
        bookmarkPath.addCurve(to: CGPoint(x: 36.2, y: 18), control1: CGPoint(x: 38.2, y: 18.2), control2: CGPoint(x: 37, y: 18.7))
        bookmarkPath.addLine(to: CGPoint(x: 33.7, y: 15.7))
        bookmarkPath.addLine(to: CGPoint(x: 31.2, y: 18))
        bookmarkPath.addCurve(to: CGPoint(x: 29.2, y: 17.2), control1: CGPoint(x: 30.4, y: 18.7), control2: CGPoint(x: 29.2, y: 18.2))
        bookmarkPath.closeSubpath()
        context.fill(bookmarkPath, with: .color(bookmarkFill))

        // Bookmark fold shadow
        context.fill(
            Path(CGRect(x: 29.2, y: 5.5, width: 9, height: 2.4)),
            with: .color(bookmarkFold)
        )

        // Cover typography bars
        context.fill(
            roundedRectPath(x: 17.5, y: 20.6, width: 18.2, height: 3.6, radius: 1.8),
            with: .color(barInk)
        )
        context.fill(
            roundedRectPath(x: 17.5, y: 27.2, width: 12.2, height: 3.6, radius: 1.8),
            with: .color(barInk.opacity(barSecondaryOpacity))
        )
    }

    // MARK: - 2. Reduction (归约 · 翠绿积木块 + 弧形步进归约星光)

    private static func drawReduction(in context: inout GraphicsContext, isActive: Bool, isDark: Bool) {
        let lipColor: Color = isActive
            ? Color(duolingoHex: 0x43A000)
            : Color(duolingoHex: isDark ? 0x1B212E : 0xCBD2DC)
        let faceColor: Color = isActive
            ? Color(duolingoHex: 0x58CC02)
            : Color(duolingoHex: isDark ? 0x2F394B : 0xE5E8EE)
        let gleamOpacity: Double = isActive ? 0.34 : (isDark ? 0.16 : 0.58)
        let glyphInk: Color = isActive
            ? Color.white
            : Color(duolingoHex: isDark ? 0x8F9BB0 : 0x8E99AB)
        let sparkleColor: Color = isActive
            ? Color(duolingoHex: 0xFFE548)
            : Color(duolingoHex: isDark ? 0x9CA9BE : 0x9CA7BC)

        // 2.5D lip & face rounded pebble blocks
        context.fill(
            roundedRectPath(x: 4, y: 8.5, width: 40, height: 35.5, radius: 12),
            with: .color(lipColor)
        )
        context.fill(
            roundedRectPath(x: 4, y: 4, width: 40, height: 35.5, radius: 12),
            with: .color(faceColor)
        )

        // Top-left specular gleam
        context.fill(
            roundedRectPath(x: 10.2, y: 7.2, width: 11.5, height: 3.1, radius: 1.55),
            with: .color(Color.white.opacity(gleamOpacity))
        )

        // Origin redex dot
        context.fill(circlePath(cx: 14.2, cy: 29, r: 4.5), with: .color(glyphInk))

        // Curved step-reduction arrow shaft
        var arcPath = Path()
        arcPath.move(to: CGPoint(x: 14.8, y: 21.4))
        arcPath.addCurve(
            to: CGPoint(x: 30.8, y: 16.4),
            control1: CGPoint(x: 15.8, y: 14.4),
            control2: CGPoint(x: 23.4, y: 12.2)
        )
        context.stroke(
            arcPath,
            with: .color(glyphInk),
            style: StrokeStyle(lineWidth: 3.6, lineCap: .round)
        )

        // Arrowhead chevron
        var headPath = Path()
        headPath.move(to: CGPoint(x: 26.2, y: 18.2))
        headPath.addLine(to: CGPoint(x: 32, y: 17))
        headPath.addLine(to: CGPoint(x: 30.2, y: 11.4))
        context.stroke(
            headPath,
            with: .color(glyphInk),
            style: StrokeStyle(lineWidth: 3.4, lineCap: .round, lineJoin: .round)
        )

        // Four-point reduction sparkle star
        var starPath = Path()
        starPath.move(to: CGPoint(x: 33.2, y: 20.6))
        starPath.addCurve(to: CGPoint(x: 39.8, y: 27.2), control1: CGPoint(x: 33.9, y: 24.4), control2: CGPoint(x: 36, y: 26.5))
        starPath.addCurve(to: CGPoint(x: 33.2, y: 33.8), control1: CGPoint(x: 36, y: 27.9), control2: CGPoint(x: 33.9, y: 30))
        starPath.addCurve(to: CGPoint(x: 26.6, y: 27.2), control1: CGPoint(x: 32.5, y: 30), control2: CGPoint(x: 30.4, y: 27.9))
        starPath.addCurve(to: CGPoint(x: 33.2, y: 20.6), control1: CGPoint(x: 30.4, y: 26.5), control2: CGPoint(x: 32.5, y: 24.4))
        starPath.closeSubpath()
        context.fill(starPath, with: .color(sparkleColor))

        // Companion sparkle dot
        context.fill(
            circlePath(cx: 23.4, cy: 30.8, r: 2.1),
            with: .color(sparkleColor.opacity(0.92))
        )
    }

    // MARK: - 3. Graph (图谱 · 紫金 3D 鹅卵石节点 + 圆润连接桥)

    private static func drawGraph(in context: inout GraphicsContext, isActive: Bool, isDark: Bool) {
        let backBridgeColor: Color = isActive
            ? Color(duolingoHex: 0x5B3FD4)
            : Color(duolingoHex: isDark ? 0x1F2736 : 0xBCC6D6)
        let frontBridgeColor: Color = isActive
            ? Color(duolingoHex: 0xA994FF)
            : Color(duolingoHex: isDark ? 0x3D4960 : 0xD3DBE6)

        let primaryLip: Color = isActive
            ? Color(duolingoHex: 0x5B3FD4)
            : Color(duolingoHex: isDark ? 0x1B212E : 0xCBD2DC)
        let primaryFace: Color = isActive
            ? Color(duolingoHex: 0x7A5AF8)
            : Color(duolingoHex: isDark ? 0x2F394B : 0xE5E8EE)

        let goldLip: Color = isActive
            ? Color(duolingoHex: 0xD99B00)
            : Color(duolingoHex: isDark ? 0x1E2534 : 0xC2CAD6)
        let goldFace: Color = isActive
            ? Color(duolingoHex: 0xFFC800)
            : Color(duolingoHex: isDark ? 0x364156 : 0xDCE1EA)

        let gleamOpacity: Double = isActive ? 0.36 : (isDark ? 0.16 : 0.58)
        let glyphInk: Color = isActive
            ? Color.white
            : Color(duolingoHex: isDark ? 0x8F9BB0 : 0x8E99AB)

        // Back-lip connector bridges
        var backEdges = Path()
        backEdges.move(to: CGPoint(x: 24, y: 17.6))
        backEdges.addLine(to: CGPoint(x: 13.5, y: 35.6))
        backEdges.move(to: CGPoint(x: 24, y: 17.6))
        backEdges.addLine(to: CGPoint(x: 34.5, y: 35.6))
        backEdges.move(to: CGPoint(x: 15.5, y: 35.6))
        backEdges.addLine(to: CGPoint(x: 32.5, y: 35.6))
        context.stroke(
            backEdges,
            with: .color(backBridgeColor),
            style: StrokeStyle(lineWidth: 4.8, lineCap: .round, lineJoin: .round)
        )

        // Front connector bridges
        var frontEdges = Path()
        frontEdges.move(to: CGPoint(x: 24, y: 15))
        frontEdges.addLine(to: CGPoint(x: 13.5, y: 33))
        frontEdges.move(to: CGPoint(x: 24, y: 15))
        frontEdges.addLine(to: CGPoint(x: 34.5, y: 33))
        frontEdges.move(to: CGPoint(x: 15.5, y: 33))
        frontEdges.addLine(to: CGPoint(x: 32.5, y: 33))
        context.stroke(
            frontEdges,
            with: .color(frontBridgeColor),
            style: StrokeStyle(lineWidth: 4.8, lineCap: .round, lineJoin: .round)
        )

        // Top apex pebble node
        context.fill(roundedRectPath(x: 14.5, y: 8, width: 19, height: 16.5, radius: 8.2), with: .color(primaryLip))
        context.fill(roundedRectPath(x: 14.5, y: 4.5, width: 19, height: 16.5, radius: 8.2), with: .color(primaryFace))
        context.fill(roundedRectPath(x: 18.2, y: 7.1, width: 6.4, height: 2.4, radius: 1.2), with: .color(Color.white.opacity(gleamOpacity)))
        context.fill(
            rotatedRoundedRectPath(x: 21, y: 10.2, width: 6, height: 6, radius: 1.8, degrees: 45, anchorX: 24, anchorY: 13.2),
            with: .color(glyphInk)
        )

        // Bottom-left pebble node
        context.fill(roundedRectPath(x: 4.5, y: 29, width: 17, height: 15, radius: 7.5), with: .color(primaryLip))
        context.fill(roundedRectPath(x: 4.5, y: 25.5, width: 17, height: 15, radius: 7.5), with: .color(primaryFace))
        context.fill(roundedRectPath(x: 8, y: 27.9, width: 5.2, height: 2.2, radius: 1.1), with: .color(Color.white.opacity(gleamOpacity)))
        context.fill(circlePath(cx: 13, cy: 33.4, r: 2.9), with: .color(glyphInk))

        // Bottom-right pebble node (signature gold accent when active)
        context.fill(roundedRectPath(x: 26.5, y: 29, width: 17, height: 15, radius: 7.5), with: .color(goldLip))
        context.fill(roundedRectPath(x: 26.5, y: 25.5, width: 17, height: 15, radius: 7.5), with: .color(goldFace))
        context.fill(roundedRectPath(x: 30, y: 27.9, width: 5.2, height: 2.2, radius: 1.1), with: .color(Color.white.opacity(gleamOpacity)))
        context.fill(circlePath(cx: 35, cy: 33.4, r: 2.9), with: .color(glyphInk))
    }

    // MARK: - 4. Workshop (交互工坊 · 双凸点拼插积木 + 双轨交互滑块)

    private static func drawWorkshop(in context: inout GraphicsContext, isActive: Bool, isDark: Bool) {
        let studLip: Color = isActive
            ? Color(duolingoHex: 0xE08000)
            : Color(duolingoHex: isDark ? 0x1F2634 : 0xCDD5E0)
        let studFace: Color = isActive
            ? Color(duolingoHex: 0xFFB038)
            : Color(duolingoHex: isDark ? 0x384458 : 0xECEFF4)
        let studGleamOpacity: Double = isActive ? 0.42 : (isDark ? 0.18 : 0.65)

        let bodyLip: Color = isActive
            ? Color(duolingoHex: 0xD67600)
            : Color(duolingoHex: isDark ? 0x1B212E : 0xCBD2DC)
        let bodyFace: Color = isActive
            ? Color(duolingoHex: 0xFF9600)
            : Color(duolingoHex: isDark ? 0x2F394B : 0xE5E8EE)
        let bodyGleamOpacity: Double = isActive ? 0.34 : (isDark ? 0.16 : 0.58)

        let trackBg: Color = isActive
            ? Color(duolingoHex: 0xC86C00)
            : Color(duolingoHex: isDark ? 0x1D2432 : 0xC6CFDC)
        let trackFill: Color = isActive
            ? Color(duolingoHex: 0xFFE184)
            : Color(duolingoHex: isDark ? 0x526077 : 0xA6B2C4)
        let knobShadow: Color = isActive
            ? Color(duolingoHex: 0xCC6E00, opacity: 0.45)
            : Color(duolingoHex: isDark ? 0x151A25 : 0xB6C0D0, opacity: isDark ? 0.55 : 0.45)
        let knobFace: Color = isActive
            ? Color.white
            : Color(duolingoHex: isDark ? 0xD0D9E8 : 0xFFFFFF)
        let knobCenter: Color = isActive
            ? Color(duolingoHex: 0xFF9600)
            : Color(duolingoHex: isDark ? 0x2F394B : 0x8E99AB)

        // Left & right interlocking brick studs
        context.fill(roundedRectPath(x: 10.5, y: 5, width: 10.5, height: 7, radius: 3.4), with: .color(studLip))
        context.fill(roundedRectPath(x: 10.5, y: 3.5, width: 10.5, height: 6.2, radius: 3.1), with: .color(studFace))
        context.fill(roundedRectPath(x: 13, y: 4.9, width: 4.6, height: 1.7, radius: 0.85), with: .color(Color.white.opacity(studGleamOpacity)))

        context.fill(roundedRectPath(x: 27, y: 5, width: 10.5, height: 7, radius: 3.4), with: .color(studLip))
        context.fill(roundedRectPath(x: 27, y: 3.5, width: 10.5, height: 6.2, radius: 3.1), with: .color(studFace))
        context.fill(roundedRectPath(x: 29.5, y: 4.9, width: 4.6, height: 1.7, radius: 0.85), with: .color(Color.white.opacity(studGleamOpacity)))

        // Main brick body
        context.fill(roundedRectPath(x: 4.5, y: 12.5, width: 39, height: 31.5, radius: 10.5), with: .color(bodyLip))
        context.fill(roundedRectPath(x: 4.5, y: 8.5, width: 39, height: 31.5, radius: 10.5), with: .color(bodyFace))
        context.fill(roundedRectPath(x: 10, y: 11.4, width: 10, height: 2.8, radius: 1.4), with: .color(Color.white.opacity(bodyGleamOpacity)))

        // Top interactive slider track & knob
        context.fill(roundedRectPath(x: 11, y: 17.5, width: 26, height: 5.2, radius: 2.6), with: .color(trackBg))
        context.fill(roundedRectPath(x: 11, y: 17.5, width: 19, height: 5.2, radius: 2.6), with: .color(trackFill))
        context.fill(circlePath(cx: 31, cy: 21.4, r: 4.5), with: .color(knobShadow))
        context.fill(circlePath(cx: 31, cy: 20.1, r: 4.5), with: .color(knobFace))
        context.fill(circlePath(cx: 31, cy: 20.1, r: 1.8), with: .color(knobCenter))

        // Bottom interactive slider track & knob
        context.fill(roundedRectPath(x: 11, y: 29, width: 26, height: 5.2, radius: 2.6), with: .color(trackBg))
        context.fill(roundedRectPath(x: 11, y: 29, width: 8.5, height: 5.2, radius: 2.6), with: .color(trackFill))
        context.fill(circlePath(cx: 17.5, cy: 32.9, r: 4.5), with: .color(knobShadow))
        context.fill(circlePath(cx: 17.5, cy: 31.6, r: 4.5), with: .color(knobFace))
        context.fill(circlePath(cx: 17.5, cy: 31.6, r: 1.8), with: .color(knobCenter))
    }

    // MARK: - 5. Reference (速查 · 层叠珊瑚索引卡 + :: 类型速查标)

    private static func drawReference(in context: inout GraphicsContext, isActive: Bool, isDark: Bool) {
        let backCard1: Color = isActive
            ? Color(duolingoHex: 0xFFB4B4)
            : Color(duolingoHex: isDark ? 0x3B475C : 0xDFE5EE)
        let backCard2: Color = isActive
            ? Color(duolingoHex: 0xFF8282)
            : Color(duolingoHex: isDark ? 0x263042 : 0xD2D9E4)
        let frontLip: Color = isActive
            ? Color(duolingoHex: 0xD43131)
            : Color(duolingoHex: isDark ? 0x1B212E : 0xCBD2DC)
        let frontFace: Color = isActive
            ? Color(duolingoHex: 0xFF4B4B)
            : Color(duolingoHex: isDark ? 0x2F394B : 0xE5E8EE)
        let gleamOpacity: Double = isActive ? 0.34 : (isDark ? 0.16 : 0.58)
        let glyphInk: Color = isActive
            ? Color.white
            : Color(duolingoHex: isDark ? 0x8F9BB0 : 0x8E99AB)
        let secondBarOpacity: Double = isActive ? 0.84 : 0.76

        // Stacked index cards
        context.fill(roundedRectPath(x: 12.5, y: 4, width: 23, height: 10, radius: 4.5), with: .color(backCard1))
        context.fill(roundedRectPath(x: 8.5, y: 8, width: 31, height: 12, radius: 6), with: .color(backCard2))

        // Front index card with bottom bevel lip
        context.fill(roundedRectPath(x: 4.5, y: 16, width: 39, height: 28, radius: 10), with: .color(frontLip))
        context.fill(roundedRectPath(x: 4.5, y: 12, width: 39, height: 28, radius: 10), with: .color(frontFace))
        context.fill(roundedRectPath(x: 10, y: 15.2, width: 10.5, height: 2.8, radius: 1.4), with: .color(Color.white.opacity(gleamOpacity)))

        // Haskell `::` type-signature 4-dot glyph
        context.fill(circlePath(cx: 13.8, cy: 23, r: 2.55), with: .color(glyphInk))
        context.fill(circlePath(cx: 13.8, cy: 30.6, r: 2.55), with: .color(glyphInk))
        context.fill(circlePath(cx: 20.8, cy: 23, r: 2.55), with: .color(glyphInk))
        context.fill(circlePath(cx: 20.8, cy: 30.6, r: 2.55), with: .color(glyphInk))

        // Type signature bars
        context.fill(roundedRectPath(x: 26.8, y: 21.2, width: 11.6, height: 3.6, radius: 1.8), with: .color(glyphInk))
        context.fill(
            roundedRectPath(x: 26.8, y: 28.8, width: 8.2, height: 3.6, radius: 1.8),
            with: .color(glyphInk.opacity(secondBarOpacity))
        )
    }

    // MARK: - 6. Settings (设置 · 柔圆六瓣 2.5D 旋钮拨盘徽章)

    private static func drawSettings(in context: inout GraphicsContext, isActive: Bool, isDark: Bool) {
        let lipColor: Color = isActive
            ? Color(duolingoHex: 0x4E5B6E)
            : Color(duolingoHex: isDark ? 0x1B212E : 0xCBD2DC)
        let faceColor: Color = isActive
            ? Color(duolingoHex: 0x6B7A90)
            : Color(duolingoHex: isDark ? 0x2F394B : 0xE5E8EE)
        let gleamOpacity: Double = isActive ? 0.32 : (isDark ? 0.16 : 0.58)
        let ringShadow: Color = isActive
            ? Color(duolingoHex: 0x4E5B6E)
            : Color(duolingoHex: isDark ? 0x1B212E : 0xB6C0D0)
        let ringFace: Color = isActive
            ? Color.white
            : Color(duolingoHex: isDark ? 0x8F9BB0 : 0xFFFFFF)
        let axleColor: Color = isActive
            ? Color(duolingoHex: 0x6B7A90)
            : Color(duolingoHex: isDark ? 0x2F394B : 0x8E99AB)

        func fillGearSilhouette(yOffset: CGFloat, color: Color) {
            let base = roundedRectPath(x: 17.4, y: 3.5 + yOffset, width: 13.2, height: 37, radius: 6.6)
            let rot60 = rotatedRoundedRectPath(
                x: 17.4, y: 3.5 + yOffset, width: 13.2, height: 37, radius: 6.6,
                degrees: 60, anchorX: 24, anchorY: 22 + yOffset
            )
            let rot120 = rotatedRoundedRectPath(
                x: 17.4, y: 3.5 + yOffset, width: 13.2, height: 37, radius: 6.6,
                degrees: 120, anchorX: 24, anchorY: 22 + yOffset
            )
            let hub = circlePath(cx: 24, cy: 22 + yOffset, r: 14.2)
            context.fill(base, with: .color(color))
            context.fill(rot60, with: .color(color))
            context.fill(rot120, with: .color(color))
            context.fill(hub, with: .color(color))
        }

        // Bottom 3.8px press-lip & main 6-lobe dial face
        fillGearSilhouette(yOffset: 3.8, color: lipColor)
        fillGearSilhouette(yOffset: 0, color: faceColor)

        // Top-left curved specular highlight arc (matches SVG M14.2 13.8 A12.6 12.6 0 0 1 21.5 9.8)
        var arcGleam = Path()
        arcGleam.addArc(
            center: CGPoint(x: 24, y: 22),
            radius: 12.6,
            startAngle: .degrees(219.8),
            endAngle: .degrees(258.5),
            clockwise: false
        )
        context.stroke(
            arcGleam,
            with: .color(Color.white.opacity(gleamOpacity)),
            style: StrokeStyle(lineWidth: 2.8, lineCap: .round)
        )

        // Center dial bezel shadow, ring face, and center axle dot
        context.fill(circlePath(cx: 24, cy: 23.6, r: 8.8), with: .color(ringShadow))
        context.fill(circlePath(cx: 24, cy: 22, r: 8.3), with: .color(ringFace))
        context.fill(circlePath(cx: 24, cy: 22, r: 4.2), with: .color(axleColor))
    }

    // MARK: - 7. Daily (今日日课 · 暖金 2.5D 日课积木块 + 四芒星光与完成对勾)

    private static func drawDaily(in context: inout GraphicsContext, isActive: Bool, isDark: Bool) {
        let lipColor: Color = isActive
            ? Color(duolingoHex: 0xD99B00)
            : Color(duolingoHex: isDark ? 0x1B212E : 0xCBD2DC)
        let faceColor: Color = isActive
            ? Color(duolingoHex: 0xFFC800)
            : Color(duolingoHex: isDark ? 0x2F394B : 0xE5E8EE)
        let topRibbonColor: Color = isActive
            ? Color(duolingoHex: 0xFFE055, opacity: 0.55)
            : Color(duolingoHex: isDark ? 0x3A455A : 0xEEF1F6, opacity: 0.72)
        let gleamOpacity: Double = isActive ? 0.48 : (isDark ? 0.16 : 0.58)
        let glyphShadow: Color = isActive
            ? Color(duolingoHex: 0xB87E00, opacity: 0.30)
            : Color(duolingoHex: isDark ? 0x181E2A : 0xA8B3C5, opacity: 0.30)
        let glyphInk: Color = isActive
            ? Color.white
            : Color(duolingoHex: isDark ? 0x8F9BB0 : 0x8E99AB)
        let dotInk: Color = isActive
            ? Color(duolingoHex: 0xFFF7DB)
            : Color(duolingoHex: isDark ? 0x9CA9BE : 0x9CA7BC)

        // 2.5D bottom press-lip & warm golden daily-lesson card face
        context.fill(
            roundedRectPath(x: 4.5, y: 8.8, width: 39, height: 35.2, radius: 12),
            with: .color(lipColor)
        )
        context.fill(
            roundedRectPath(x: 4.5, y: 4.2, width: 39, height: 35.2, radius: 12),
            with: .color(faceColor)
        )

        // Subtle luminous top bevel band & specular gleam
        context.fill(
            roundedRectPath(x: 7.5, y: 6.4, width: 33, height: 6.0, radius: 3.0),
            with: .color(topRibbonColor)
        )
        context.fill(
            roundedRectPath(x: 10.4, y: 7.5, width: 11.4, height: 3.0, radius: 1.5),
            with: .color(Color.white.opacity(gleamOpacity))
        )

        // Helper for crisp 4-point daily-spark star
        func fourPointStarPath(cx: CGFloat, cy: CGFloat, radius: CGFloat) -> Path {
            let waist = radius * 0.24
            var p = Path()
            p.move(to: CGPoint(x: cx, y: cy - radius))
            p.addCurve(
                to: CGPoint(x: cx + radius, y: cy),
                control1: CGPoint(x: cx + waist, y: cy - waist),
                control2: CGPoint(x: cx + waist, y: cy - waist)
            )
            p.addCurve(
                to: CGPoint(x: cx, y: cy + radius),
                control1: CGPoint(x: cx + waist, y: cy + waist),
                control2: CGPoint(x: cx + waist, y: cy + waist)
            )
            p.addCurve(
                to: CGPoint(x: cx - radius, y: cy),
                control1: CGPoint(x: cx - waist, y: cy + waist),
                control2: CGPoint(x: cx - waist, y: cy + waist)
            )
            p.addCurve(
                to: CGPoint(x: cx, y: cy - radius),
                control1: CGPoint(x: cx - waist, y: cy - waist),
                control2: CGPoint(x: cx - waist, y: cy - waist)
            )
            p.closeSubpath()
            return p
        }

        // Embossed shadow & crisp white 4-point spark
        context.fill(fourPointStarPath(cx: 19.6, cy: 21.8, radius: 8.8), with: .color(glyphShadow))
        context.fill(fourPointStarPath(cx: 19.6, cy: 20.6, radius: 8.8), with: .color(glyphInk))

        // Companion accent sparkle dot
        context.fill(circlePath(cx: 32.8, cy: 14.2, r: 2.2), with: .color(dotInk))

        // Embossed shadow & crisp white daily check mark
        var checkShadow = Path()
        checkShadow.move(to: CGPoint(x: 24.4, y: 29.8))
        checkShadow.addLine(to: CGPoint(x: 28.6, y: 33.8))
        checkShadow.addLine(to: CGPoint(x: 36.8, y: 24.8))
        context.stroke(
            checkShadow,
            with: .color(glyphShadow),
            style: StrokeStyle(lineWidth: 3.9, lineCap: .round, lineJoin: .round)
        )

        var checkPath = Path()
        checkPath.move(to: CGPoint(x: 24.4, y: 28.6))
        checkPath.addLine(to: CGPoint(x: 28.6, y: 32.6))
        checkPath.addLine(to: CGPoint(x: 36.8, y: 23.6))
        context.stroke(
            checkPath,
            with: .color(glyphInk),
            style: StrokeStyle(lineWidth: 3.9, lineCap: .round, lineJoin: .round)
        )
    }
}

// MARK: - Duolingo × Craft Reusable Mobile Tactile Styling Helpers

/// 2.5D Duolingo-inspired rounded tactile button with a `3pt` darker bottom press-lip
/// that cleanly depresses by `2pt` on press, maintains a `>= 44pt` HIG tap target,
/// and respects `accessibilityReduceMotion`.
public struct DuolingoTactileButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    public var faceColor: Color
    public var lipColor: Color
    public var foregroundColor: Color
    public var cornerRadius: CGFloat
    public var lipHeight: CGFloat
    public var compact: Bool

    public init(
        faceColor: Color,
        lipColor: Color,
        foregroundColor: Color = .white,
        cornerRadius: CGFloat = 14,
        lipHeight: CGFloat = 3,
        compact: Bool = false
    ) {
        self.faceColor = faceColor
        self.lipColor = lipColor
        self.foregroundColor = foregroundColor
        self.cornerRadius = cornerRadius
        self.lipHeight = lipHeight
        self.compact = compact
    }

    public init(
        kind: DuolingoTactileIconKind,
        foregroundColor: Color = .white,
        cornerRadius: CGFloat = 14,
        lipHeight: CGFloat = 3,
        compact: Bool = false
    ) {
        self.faceColor = kind.faceColor
        self.lipColor = kind.lipColor
        self.foregroundColor = foregroundColor
        self.cornerRadius = cornerRadius
        self.lipHeight = lipHeight
        self.compact = compact
    }

    public func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed && isEnabled
        let depressOffset: CGFloat = (pressed && !reduceMotion) ? max(lipHeight - 0.5, 1.5) : 0.0
        let sheenOpacity: Double = isEnabled ? (pressed ? 0.10 : 0.24) : 0.08
        let faceShape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        configuration.label
            .foregroundStyle(foregroundColor.opacity(isEnabled ? 1.0 : 0.55))
            .padding(.horizontal, compact ? 14 : 18)
            .padding(.vertical, compact ? 9 : 11)
            .frame(minHeight: compact ? 38 : EditorialMetrics.minTapTarget)
            .offset(y: depressOffset)
            .background {
                ZStack {
                    // Anchored bottom physical press-lip bevel
                    faceShape
                        .fill(lipColor.opacity(isEnabled ? 1.0 : 0.45))
                        .offset(y: lipHeight)

                    // Top tactile face that depresses almost flush onto the bottom lip
                    faceShape
                        .fill(faceColor.opacity(isEnabled ? 1.0 : 0.52))
                        .overlay(
                            faceShape
                                .strokeBorder(Color.white.opacity(sheenOpacity * 0.65), lineWidth: 0.75)
                        )
                        .overlay(alignment: .top) {
                            // Subtle crisp top-edge specular sheen along top rounded highlight
                            faceShape
                                .stroke(Color.white.opacity(sheenOpacity), lineWidth: 1.5)
                                .mask(
                                    VStack(spacing: 0) {
                                        Rectangle().frame(height: max(cornerRadius * 0.55, 6))
                                        Spacer(minLength: 0)
                                    }
                                )
                                .allowsHitTesting(false)
                        }
                        .clipShape(faceShape)
                        .offset(y: depressOffset)
                }
            }
            .padding(.bottom, lipHeight)
            .opacity((pressed && reduceMotion) ? 0.82 : 1.0)
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
            .animation(
                EditorialMotion.resolve(.spring(response: 0.18, dampingFraction: 0.72), reduceMotion: reduceMotion),
                value: pressed
            )
    }
}

/// Reusable lightweight pure-GPU specular progress bar (`scaleEffect(x:y:anchor:)`, zero `GeometryReader`,
/// zero Core Animation `0 from 0` warnings) with a subtle translucent top specular highlight stripe
/// and Reduce-Motion-safe spring animation.
public struct DuolingoSpecularProgressBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public var progress: Double
    public var fillColor: Color
    public var trackColor: Color
    public var height: CGFloat
    public var specularOpacity: Double

    public init(
        progress: Double,
        fillColor: Color,
        trackColor: Color,
        height: CGFloat = 8,
        specularOpacity: Double = 0.34
    ) {
        self.progress = progress
        self.fillColor = fillColor
        self.trackColor = trackColor
        self.height = height
        self.specularOpacity = specularOpacity
    }

    public var body: some View {
        let clampedProgress = progress.isFinite ? min(max(progress, 0.0), 1.0) : 0.0
        // Keep transform scale strictly > 0 so Core Animation never logs singular/0-from-0 warnings.
        let safeScaleX = max(CGFloat(clampedProgress), 0.001)
        let resolvedHeight = max(height, 3.0)
        let barShape = Capsule(style: .continuous)

        ZStack(alignment: .leading) {
            barShape
                .fill(trackColor)

            barShape
                .fill(fillColor)
                .overlay(alignment: .top) {
                    barShape
                        .fill(Color.white.opacity(specularOpacity))
                        .frame(height: max(1.5, resolvedHeight * 0.28))
                        .padding(.horizontal, max(3.0, resolvedHeight * 0.45))
                        .padding(.top, max(1.0, resolvedHeight * 0.16))
                        .allowsHitTesting(false)
                }
                .scaleEffect(x: safeScaleX, y: 1.0, anchor: .leading)
                .opacity(clampedProgress > 0.0001 ? 1.0 : 0.0)
                .animation(
                    EditorialMotion.resolve(.spring(response: 0.34, dampingFraction: 0.80), reduceMotion: reduceMotion),
                    value: clampedProgress
                )
        }
        .frame(maxWidth: .infinity)
        .frame(height: resolvedHeight)
        .clipShape(barShape)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("进度")
        .accessibilityValue("\(Int((clampedProgress * 100).rounded()))%")
    }
}

/// Warm Craft-folio card surface paired with a subtle `2pt` Duolingo-harmonized tactile bottom edge.
public struct CraftTactileCardModifier: ViewModifier {
    public let palette: EditorialPalette
    public let cornerRadius: CGFloat
    public let bevelColor: Color?

    public init(
        palette: EditorialPalette,
        cornerRadius: CGFloat = StudioRadius.md,
        bevelColor: Color? = nil
    ) {
        self.palette = palette
        self.cornerRadius = cornerRadius
        self.bevelColor = bevelColor
    }

    private var resolvedBevelColor: Color {
        if let bevelColor { return bevelColor }
        return palette.isDark
            ? Color(duolingoHex: 0x181F2E)
            : Color(duolingoHex: 0xDFDCD4)
    }

    public func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(resolvedBevelColor)
                        .offset(y: 2)

                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(palette.folio)
                        .overlay(
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                .strokeBorder(
                                    palette.isHighContrast ? palette.structuralRule : palette.hairline,
                                    lineWidth: palette.isHighContrast ? 1.15 : 0.75
                                )
                        )
                        .overlay(alignment: .top) {
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                .stroke(palette.cardTopHighlight, lineWidth: 0.75)
                                .mask(
                                    VStack(spacing: 0) {
                                        Rectangle().frame(height: 1.5)
                                        Spacer(minLength: 0)
                                    }
                                )
                                .allowsHitTesting(false)
                        }
                }
            }
            .padding(.bottom, 2)
    }
}

public extension View {
    /// Wraps a card surface in a warm Craft folio card with a subtle `2pt` tactile bottom edge.
    func craftTactileCard(
        palette: EditorialPalette,
        cornerRadius: CGFloat = StudioRadius.md,
        bevelColor: Color? = nil
    ) -> some View {
        modifier(
            CraftTactileCardModifier(
                palette: palette,
                cornerRadius: cornerRadius,
                bevelColor: bevelColor
            )
        )
    }
}

// MARK: - Compact Duolingo × Craft Next-Step & Inline Feedback Components

/// Compact Duolingo × Craft next-step task card with a single prominent tactile primary CTA
/// and an optional calm secondary skip button (`>= 44pt` HIG tap targets).
public struct CompactNextStepTaskCard: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let eyebrow: String
    public let title: String
    public let subtitle: String
    public let iconKind: DuolingoTactileIconKind
    public let primaryTitle: String
    public let skipTitle: String
    public let onPrimary: () -> Void
    public let onSkip: (() -> Void)?

    public init(
        eyebrow: String = "下一步建议",
        title: String,
        subtitle: String,
        iconKind: DuolingoTactileIconKind,
        primaryTitle: String,
        skipTitle: String = "先留在这里",
        onPrimary: @escaping () -> Void,
        onSkip: (() -> Void)? = nil
    ) {
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
        self.iconKind = iconKind
        self.primaryTitle = primaryTitle
        self.skipTitle = skipTitle
        self.onPrimary = onPrimary
        self.onSkip = onSkip
    }

    private var primaryForegroundColor: Color {
        iconKind == .daily ? Color(duolingoHex: 0x3A2400) : .white
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                DuolingoTactileIconView(
                    kind: iconKind,
                    isActive: true,
                    isDark: palette.isDark,
                    size: 32
                )
                .padding(.top, 2)

                VStack(alignment: .leading, spacing: 4) {
                    if !eyebrow.isEmpty {
                        Text(eyebrow)
                            .font(
                                EditorialFonts.scaled(
                                    11.5,
                                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                    scale: fontScale
                                )
                            )
                            .foregroundStyle(iconKind.foregroundAccent(isDark: palette.isDark))
                            .lineLimit(1)
                    }

                    EditorialInlineText(
                        title,
                        font: EditorialFonts.scaled(
                            16,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        ),
                        color: palette.ink,
                        codePointSize: 14,
                        lineSpacing: 2,
                        showCodeBackground: false
                    )

                    if !subtitle.isEmpty {
                        EditorialInlineText(
                            subtitle,
                            font: EditorialFonts.scaled(13.5, scale: fontScale),
                            color: palette.secondaryInk,
                            codePointSize: 12.5,
                            lineSpacing: 3
                        )
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            VStack(spacing: 8) {
                Button {
                    StudioHaptics.impact()
                    onPrimary()
                } label: {
                    HStack(spacing: 7) {
                        Text(primaryTitle)
                            .font(
                                EditorialFonts.scaled(
                                    14.5,
                                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                    scale: fontScale
                                )
                            )
                            .lineLimit(1)
                        Image(systemName: "arrow.right")
                            .font(.caption.weight(.bold))
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(
                    DuolingoTactileButtonStyle(
                        kind: iconKind,
                        foregroundColor: primaryForegroundColor
                    )
                )

                if let onSkip {
                    Button {
                        StudioHaptics.selection()
                        onSkip()
                    } label: {
                        Text(skipTitle)
                            .font(
                                EditorialFonts.scaled(
                                    13.5,
                                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold),
                                    scale: fontScale
                                )
                            )
                            .foregroundStyle(palette.secondaryInk)
                            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.98, pressedOpacity: 0.78))
                }
            }
        }
        .padding(16)
        .craftTactileCard(
            palette: palette,
            cornerRadius: StudioRadius.md,
            bevelColor: iconKind.lipColor.opacity(palette.isDark ? 0.36 : 0.22)
        )
    }
}

/// Semantic tone for `CompactInlineFeedbackCallout`.
public enum FeedbackTone: String, CaseIterable, Hashable, Sendable {
    case error
    case warning
    case verified
    case info

    var systemImage: String {
        switch self {
        case .error: return "exclamationmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .verified: return "checkmark.circle.fill"
        case .info: return "info.circle.fill"
        }
    }
}

/// Conversational Craft × Duolingo compact inline feedback callout with a `3.5pt` semantic left rail
/// and a `44pt`-tall progressive `"为什么？"` disclosure toggle for deep explanations.
public struct CompactInlineFeedbackCallout: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let tone: FeedbackTone
    public let shortMessage: String
    public let whyTitle: String
    public let detailedExplanation: String?
    public let initiallyExpanded: Bool

    @State private var isExpanded: Bool

    public init(
        tone: FeedbackTone,
        shortMessage: String,
        whyTitle: String = "为什么？",
        detailedExplanation: String? = nil,
        initiallyExpanded: Bool = false
    ) {
        self.tone = tone
        self.shortMessage = shortMessage
        self.whyTitle = whyTitle
        self.detailedExplanation = detailedExplanation
        self.initiallyExpanded = initiallyExpanded
        self._isExpanded = State(initialValue: initiallyExpanded)
    }

    private var trimmedDetail: String? {
        guard let raw = detailedExplanation?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return nil
        }
        return raw
    }

    private var railColor: Color {
        switch tone {
        case .error:
            return palette.vermilion
        case .warning:
            return Color(duolingoHex: palette.isDark ? 0xFFB833 : 0xD98200)
        case .verified:
            return palette.verified
        case .info:
            return palette.accent
        }
    }

    private var surfaceTint: Color {
        switch tone {
        case .error:
            return palette.vermilionTint
        case .warning:
            return Color(duolingoHex: palette.isDark ? 0x34260B : 0xFFF7E3)
        case .verified:
            return palette.verifiedTint
        case .info:
            return palette.accentTint
        }
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(railColor)
                .frame(width: 3.5)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: tone.systemImage)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(railColor)
                        .padding(.top, 3)
                        .accessibilityHidden(true)

                    EditorialInlineText(
                        shortMessage,
                        font: EditorialFonts.scaled(
                            14.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold),
                            scale: fontScale
                        ),
                        color: palette.ink,
                        codePointSize: 13.5,
                        lineSpacing: 3.5
                    )
                }

                if let detail = trimmedDetail {
                    Button {
                        StudioHaptics.selection()
                        withAnimation(
                            EditorialMotion.resolve(
                                .spring(response: 0.28, dampingFraction: 0.84),
                                reduceMotion: reduceMotion
                            )
                        ) {
                            isExpanded.toggle()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(isExpanded ? "收起解析" : whyTitle)
                                .font(
                                    EditorialFonts.scaled(
                                        13,
                                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                        scale: fontScale
                                    )
                                )
                                .foregroundStyle(railColor)

                            EditorialDisclosureChevron(isExpanded: isExpanded, tint: railColor)

                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isExpanded ? "收起详细解析" : whyTitle)
                    .accessibilityHint(isExpanded ? "轻点折叠详细说明" : "轻点展开详细原理解析")

                    if isExpanded {
                        VStack(alignment: .leading, spacing: 8) {
                            HairlineDivider()

                            EditorialInlineText(
                                detail,
                                font: EditorialFonts.scaled(13.5, scale: fontScale),
                                color: palette.secondaryInk,
                                codePointSize: 12.5,
                                lineSpacing: 4
                            )
                        }
                        .transition(
                            reduceMotion
                                ? .opacity
                                : .opacity.combined(with: .move(edge: .top))
                        )
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(
            ZStack {
                palette.folio
                surfaceTint.opacity(palette.isDark ? 0.48 : 0.62)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(
                    railColor.opacity(palette.isHighContrast ? 0.58 : 0.24),
                    lineWidth: palette.isHighContrast ? 1.15 : 0.6
                )
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
    }
}

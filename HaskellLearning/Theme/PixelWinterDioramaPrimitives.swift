import CoreGraphics
import Foundation
import SwiftUI

extension PixelWinterDioramaRenderer {
    // MARK: Shared Grounding, Glossy Ice Reflections, 60fps Scarf Physics & Pixel Primitives

    /// Renders a subtle vertically-flipped glossy ice reflection (14–18% fading down to 3%) beneath
    /// grounded characters & major props using a pre-baked nearest-neighbor `CGImage` (1 GPU blit).
    static func drawIceReflection(
        _ sprite: PixelSprite,
        in context: inout GraphicsContext,
        originX: CGFloat,
        baselineY: CGFloat,
        hopHeight: CGFloat,
        maxWidth: CGFloat,
        flipX: Bool,
        isDark: Bool,
        opacity: Double = 1.0
    ) {
        let hopFade = max(0.0, 1.0 - Double(hopHeight) * 0.085)
        let baseAlpha = (isDark ? 0.17 : 0.15) * opacity * hopFade
        guard baseAlpha > 0.015 else { return }

        let drawW = CGFloat(sprite.width) * px
        if originX + drawW < 0 || originX > maxWidth { return }

        let reflectionRows = min(9, sprite.height)
        guard reflectionRows > 0,
              let cgImage = sprite.cachedReflectionImage(forPalette: isDark) else {
            return
        }

        let gapY = hopHeight * 0.32
        let refY = snapToRetina(baselineY + 0.5 + gapY)
        let refH = CGFloat(reflectionRows) * 0.45 + 0.10

        var ctx = context
        ctx.opacity *= baseAlpha
        let image = Image(decorative: cgImage, scale: 1.0).interpolation(.none)
        if flipX {
            ctx.translateBy(x: originX + drawW, y: refY)
            ctx.scaleBy(x: -1, y: 1)
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: drawW, height: refH))
        } else {
            ctx.draw(image, in: CGRect(x: originX, y: refY, width: drawW, height: refH))
        }
    }

    /// 60fps independent secondary scarf & ribbon physics: draws 4–5 articulated trailing pixel
    /// segments oscillating smoothly with velocity & alpine breeze.
    static func drawFlowingScarfTail(
        in context: inout GraphicsContext,
        anchorX: CGFloat,
        anchorY: CGFloat,
        trailDir: CGFloat,
        speed: Double,
        time: Double,
        highlight: Color,
        shadow: Color,
        segments: Int,
        opacity: Double
    ) {
        guard opacity > 0.02 else { return }
        let clampedSpeed = min(max(speed, 0.0), 1.4)
        let freq = 7.2 + clampedSpeed * 4.8
        let stretch = 1.15 + clampedSpeed * 0.55
        let droopPerSeg = max(0.12, 0.55 - clampedSpeed * 0.32)

        for i in 0..<segments {
            let idx = Double(i)
            let wave = sin(time * freq - idx * 0.88) * (0.55 + clampedSpeed * 0.55)
            let sx = snapToRetina(anchorX + trailDir * CGFloat(idx * stretch + 0.8))
            let sy = snapToRetina(anchorY + CGFloat(wave + idx * droopPerSeg))
            let segW: CGFloat = (i == segments - 1) ? 1.0 : 1.5
            let segColor = (i % 2 == 0) ? highlight : shadow

            // Sunlit top pixel + deeper shaded underside pixel
            fillFinePixel(in: &context, x: sx, y: sy, width: segW, height: 1.0, color: segColor.opacity(opacity))
            if i < segments - 1 {
                fillFinePixel(in: &context, x: sx, y: sy + 1.0, width: segW, height: 0.5, color: shadow.opacity(opacity * 0.85))
            }
        }
    }

    static func drawContactShadow(
        in context: inout GraphicsContext,
        centerX: CGFloat,
        baselineY: CGFloat,
        radiusX: CGFloat,
        opacityScale: Double = 1.0,
        isDark: Bool
    ) {
        let shadowAlpha = (isDark ? 0.44 : 0.28) * opacityScale
        let shadowColor = isDark
            ? Color(hex: 0x05101D).opacity(shadowAlpha)
            : Color(hex: 0x4573A0).opacity(shadowAlpha)
        let oval = CGRect(
            x: snapToRetina(centerX - radiusX),
            y: snapToRetina(baselineY - 1.2),
            width: radiusX * 2.0,
            height: 2.6
        )
        context.fill(Path(ellipseIn: oval), with: .color(shadowColor))

        let glintAlpha = (isDark ? 0.15 : 0.30) * opacityScale
        let glintColor = isDark
            ? Color(hex: 0xB6E4FF).opacity(glintAlpha)
            : Color(hex: 0xFFFFFF).opacity(glintAlpha)
        fillFinePixel(
            in: &context,
            x: snapToRetina(centerX - radiusX * 0.55),
            y: snapToRetina(baselineY + 1.5),
            width: radiusX * 1.1,
            height: 0.5,
            color: glintColor
        )
    }

    static func drawIceSpraySparks(
        in context: inout GraphicsContext,
        originX: CGFloat,
        baselineY: CGFloat,
        directionX: CGFloat,
        phase: Double,
        isDark: Bool
    ) {
        let sparkBase = isDark ? Color(hex: 0xD4F3FF) : Color(hex: 0xFFFFFF)
        for i in 0..<4 {
            let p = (phase * 3.4 + Double(i) * 0.26).truncatingRemainder(dividingBy: 1.0)
            let sx = snapToRetina(originX + directionX * CGFloat(p * 7.2 + Double(i) * 1.3))
            let sy = snapToRetina(baselineY - CGFloat(sin(p * .pi) * 4.0 + Double(i) * 0.7))
            let alpha = max(0, (1.0 - p) * (isDark ? 0.82 : 0.92))
            fillFinePixel(in: &context, x: sx, y: sy, width: 1.0, height: 1.0, color: sparkBase.opacity(alpha))
        }
    }

    static func drawSnowflakes(
        in context: inout GraphicsContext,
        size: CGSize,
        elapsed: Double,
        isDark: Bool,
        foreground: Bool
    ) {
        let color = foreground
            ? (isDark ? Color(hex: 0xF0FAFF).opacity(0.84) : Color(hex: 0xFFFFFF).opacity(0.92))
            : (isDark ? Color(hex: 0x9ED5FF).opacity(0.42) : Color(hex: 0xE6F4FF).opacity(0.64))
        let w = Double(size.width)
        let h = Double(size.height)
        let flakeSize: CGFloat = foreground ? 1.5 : 1.0

        var batch = Path()
        for seed in snowflakeSeeds where seed.isForeground == foreground {
            let rawX = (seed.xPhase * w + elapsed * seed.driftX * 3.2).truncatingRemainder(dividingBy: w)
            let rawY = (seed.yPhase * h + elapsed * seed.speedY * 2.8).truncatingRemainder(dividingBy: h)
            let gx = snapToRetina(CGFloat(rawX < 0 ? rawX + w : rawX))
            let gy = snapToRetina(CGFloat(rawY < 0 ? rawY + h : rawY))
            batch.addRect(CGRect(x: gx, y: gy, width: flakeSize, height: flakeSize))
        }
        if !batch.isEmpty {
            context.fill(batch, with: .color(color))
        }
    }

    static func drawSteppedPixelCrack(
        in context: inout GraphicsContext,
        from start: CGPoint,
        to end: CGPoint,
        color: Color,
        seed: Int
    ) {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let steps = max(Int(max(abs(dx), abs(dy))), 1)
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let jag = ((i + seed * 3) % 7 == 0) ? CGFloat((seed % 2 == 0) ? 1.0 : -1.0) : 0
            let gx = floor(start.x + dx * t + jag)
            let gy = floor(start.y + dy * t)
            let taper = 1.0 - Double(t) * 0.45
            fillFinePixel(in: &context, x: gx, y: gy, width: finePx, height: finePx, color: color.opacity(taper))
        }
    }

    static func drawSteppedLine(
        in context: inout GraphicsContext,
        from start: CGPoint,
        to end: CGPoint,
        color: Color
    ) {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let steps = max(Int(max(abs(dx), abs(dy))), 1)
        var batch = Path()
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let gx = snapToRetina(start.x + dx * t)
            let gy = snapToRetina(start.y + dy * t)
            batch.addRect(CGRect(x: gx, y: gy, width: finePx, height: finePx))
        }
        context.fill(batch, with: .color(color))
    }

    static func drawEmote(
        _ sprite: PixelSprite,
        in context: inout GraphicsContext,
        anchorX: CGFloat,
        anchorTopY: CGFloat,
        maxWidth: CGFloat,
        phase: Double,
        isDark: Bool,
        opacity: Double = 1.0
    ) {
        guard opacity > 0.02 else { return }
        let popLift = CGFloat(easeOutBack(min(1.0, phase / 0.24)) * 2.0)
        let bob = CGFloat(sin(phase * 5.6) * 1.15)
        let emoteW = CGFloat(sprite.width) * px
        let emoteH = CGFloat(sprite.height) * px
        let clampedX = min(max(anchorX - emoteW * 0.5, 2.0), max(2.0, maxWidth - emoteW - 2.0))
        let clampedY = max(1.5, anchorTopY - emoteH - 1.5 - popLift - bob)
        drawSprite(
            sprite,
            in: &context,
            originX: snapToRetina(clampedX),
            originY: snapToRetina(clampedY),
            maxWidth: maxWidth,
            flipX: false,
            isDark: isDark,
            opacity: opacity
        )
    }

    static func drawSparkleBurst(
        in context: inout GraphicsContext,
        centerX: CGFloat,
        centerY: CGFloat,
        progress: Double,
        radius: CGFloat,
        primary: Color,
        secondary: Color
    ) {
        let p = clamp01(progress)
        let alpha = max(0, (1.0 - p) * 0.95)
        guard alpha > 0.02 else { return }
        let angles: [Double] = [-2.8, -2.25, -1.7, -1.15, -0.6, -0.1, 0.45, 2.55]
        for (idx, ang) in angles.enumerated() {
            let r = CGFloat(easeOutCubic(p)) * (radius + CGFloat(idx % 3) * 2.0)
            let sx = snapToRetina(centerX + CGFloat(cos(ang)) * r)
            let sy = snapToRetina(max(1.5, centerY + CGFloat(sin(ang)) * r * 0.68))
            let color = (idx % 2 == 0 ? primary : secondary).opacity(alpha)
            let size: CGFloat = (idx % 3 == 0) ? 2.0 : 1.5
            fillFinePixel(in: &context, x: sx, y: sy, width: size, height: size, color: color)
        }
    }

    static func drawSprite(
        _ sprite: PixelSprite,
        in context: inout GraphicsContext,
        originX: CGFloat,
        originY: CGFloat,
        maxWidth: CGFloat,
        flipX: Bool,
        isDark: Bool,
        opacity: Double = 1.0
    ) {
        guard opacity > 0.01 else { return }
        let drawW = CGFloat(sprite.width) * px
        let drawH = CGFloat(sprite.height) * px
        if originX + drawW < 0 || originX > maxWidth { return }
        guard let cgImage = sprite.cachedImage(forPalette: isDark) else { return }

        var ctx = context
        if opacity < 0.999 {
            ctx.opacity *= opacity
        }
        let image = Image(decorative: cgImage, scale: 1.0).interpolation(.none)
        if flipX {
            ctx.translateBy(x: originX + drawW, y: originY)
            ctx.scaleBy(x: -1, y: 1)
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: drawW, height: drawH))
        } else {
            ctx.draw(image, in: CGRect(x: originX, y: originY, width: drawW, height: drawH))
        }
    }

    static func drawFrostSprite(
        _ sprite: PixelSprite,
        in context: inout GraphicsContext,
        originX: CGFloat,
        originY: CGFloat,
        flipX: Bool,
        flipY: Bool,
        isDark: Bool
    ) {
        for span in sprite.spans {
            let localX = flipX ? (sprite.width - span.x - span.length) : span.x
            let localY = flipY ? (sprite.height - 1 - span.y) : span.y
            let rx = originX + CGFloat(localX) * finePx
            let ry = originY + CGFloat(localY) * finePx
            context.fill(
                Path(CGRect(x: rx, y: ry, width: CGFloat(span.length) * finePx, height: finePx)),
                with: .color(resolveFrostColor(span.colorKey, isDark: isDark))
            )
        }
    }

    static func fillFinePixel(
        in context: inout GraphicsContext,
        x: CGFloat,
        y: CGFloat,
        width: CGFloat,
        height: CGFloat,
        color: Color
    ) {
        context.fill(Path(CGRect(x: x, y: y, width: width, height: height)), with: .color(color))
    }

    /// Snaps sprite origins to exact `@2x` Retina `0.5pt` physical pixel increments (zero 1.5pt stair-stepping!).
    static func snapToRetina(_ value: CGFloat) -> CGFloat {
        (value * 2.0).rounded() * 0.5
    }

    static func clamp01(_ value: Double) -> Double {
        min(max(value, 0.0), 1.0)
    }

    static func easeOutCubic(_ t: Double) -> Double {
        let u = 1.0 - clamp01(t)
        return 1.0 - u * u * u
    }

    static func easeInCubic(_ t: Double) -> Double {
        let u = clamp01(t)
        return u * u * u
    }

    static func easeInOutCubic(_ t: Double) -> Double {
        let u = clamp01(t)
        return u < 0.5 ? 4.0 * u * u * u : 1.0 - pow(-2.0 * u + 2.0, 3.0) / 2.0
    }

    static func easeOutBack(_ t: Double) -> Double {
        let u = clamp01(t)
        let c1 = 1.45
        let c3 = c1 + 1.0
        return 1.0 + c3 * pow(u - 1.0, 3.0) + c1 * pow(u - 1.0, 2.0)
    }

    /// Smooth parabolic hop with soft deceleration near apex (zero sharp sine kinks).
    static func dampedHop(_ cyclePhase: Double, height: Double) -> Double {
        let frac = cyclePhase.truncatingRemainder(dividingBy: 1.0)
        let u = frac < 0 ? frac + 1.0 : frac
        return sin(u * .pi) * height
    }

    static func lerpCG(_ a: CGFloat, _ b: CGFloat, _ t: Double) -> CGFloat {
        a + (b - a) * CGFloat(clamp01(t))
    }

    static func lerpPoint(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }
}

import CoreGraphics
import Foundation
import SwiftUI

extension PixelWinterDioramaRenderer {
    // MARK: Scene 0 — Hockey Comeback Story (`hockey`, 0–22s)

    static func drawHockeyScene(
        in context: inout GraphicsContext,
        size: CGSize,
        localT: Double,
        isDark: Bool
    ) {
        guard localT < 21.0 else { return }

        let w = size.width
        let iceBaseY = size.height - 4.5
        let spriteW = CGFloat(hockeyIndigoFrames[0].width) * px
        let spriteH = CGFloat(hockeyIndigoFrames[0].height) * px

        let goalBaseX = snapToRetina(w - CGFloat(hockeyGoalSprite.width) * px - 5.0)
        let goalY = snapToRetina(iceBaseY - CGFloat(hockeyGoalSprite.height) * px)

        // 1. Checkered red-white hockey goal slides/freezes in (0.6..2.5s) and frosts away (19.0..20.8s)
        let goalAlpha: Double
        let goalSlideOffset: CGFloat
        if localT < 0.6 {
            goalAlpha = 0
            goalSlideOffset = 18.0
        } else if localT < 2.5 {
            let p = easeOutCubic((localT - 0.6) / 1.9)
            goalAlpha = p
            goalSlideOffset = CGFloat((1.0 - p) * 18.0)
        } else if localT < 19.0 {
            goalAlpha = 1.0
            goalSlideOffset = 0
        } else if localT < 20.8 {
            let p = easeInCubic((localT - 19.0) / 1.8)
            goalAlpha = 1.0 - p
            goalSlideOffset = CGFloat(p * 10.0)
        } else {
            goalAlpha = 0
            goalSlideOffset = 10.0
        }

        // Net rattles smoothly when the glowing `λ` puck rockets home (13.85..14.85s)!
        let goalRattleX: CGFloat
        if localT >= 13.85 && localT < 14.85 {
            let rp = (localT - 13.85) / 1.0
            goalRattleX = CGFloat(sin(rp * 7.0 * .pi) * pow(1.0 - rp, 1.5) * 2.4)
        } else {
            goalRattleX = 0
        }
        let goalDrawX = snapToRetina(goalBaseX + goalSlideOffset + goalRattleX)

        let p1 = hockeyIndigoPose(at: localT, width: w, iceBaseY: iceBaseY)
        let p2 = hockeyCrimsonPose(at: localT, width: w, iceBaseY: iceBaseY)

        // 2. Silky 60fps dual-blade carved ice skate wakes
        drawHockeySkateTrail(in: &context, localT: localT, width: w, iceBaseY: iceBaseY, isDark: isDark, pose: hockeyIndigoPose)
        drawHockeySkateTrail(in: &context, localT: localT, width: w, iceBaseY: iceBaseY, isDark: isDark, pose: hockeyCrimsonPose)

        // 3. Compute glowing `λ` puck trajectory across all 4 acts
        func bladePoint(for pose: HockeySkaterPose) -> CGPoint {
            let offsetX = pose.flipX ? 3.5 : (spriteW - 3.5)
            return CGPoint(x: pose.x + offsetX, y: pose.y - 1.5)
        }
        let p1Blade = bladePoint(for: p1)
        let p2Blade = bladePoint(for: p2)
        let goalInterior = CGPoint(x: goalDrawX + 9.0, y: iceBaseY - 3.5)

        let puckPos: CGPoint
        var puckVelocityX: CGFloat = 0
        var puckInFlight = false
        var puckAlpha: Double = 1.0
        var p1FrameOverride: Int? = nil
        var p2FrameOverride: Int? = nil

        if localT < 3.0 {
            puckPos = p1Blade
        } else if localT < 4.5 {
            let u = easeOutCubic((localT - 3.0) / 1.5)
            let centerIce = CGPoint(x: w * 0.43, y: iceBaseY - 2.0)
            puckPos = lerpPoint(p1Blade, centerIce, CGFloat(u))
            puckVelocityX = centerIce.x - p1Blade.x
            puckInFlight = u < 0.85
        } else if localT < 5.2 {
            let u = easeOutCubic((localT - 4.5) / 0.7)
            let centerIce = CGPoint(x: w * 0.43, y: iceBaseY - 2.0)
            puckPos = lerpPoint(centerIce, p1Blade, CGFloat(u))
            if localT >= 4.88 { p1FrameOverride = 8 } // Anticipation wind-up!
        } else if localT < 6.05 {
            let u = easeOutCubic((localT - 5.2) / 0.85)
            puckPos = lerpPoint(p1Blade, p2Blade, CGFloat(u))
            puckVelocityX = p2Blade.x - p1Blade.x
            puckInFlight = true
            if localT < 5.55 { p1FrameOverride = 9 } // Slap-pass follow-through!
        } else if localT < 8.95 {
            puckPos = p2Blade
            if localT >= 8.45 { p2FrameOverride = 8 } // Crimson wind-up!
        } else if localT < 9.45 {
            let u = easeOutCubic((localT - 8.95) / 0.50)
            puckPos = lerpPoint(p2Blade, p1Blade, CGFloat(u))
            puckVelocityX = p1Blade.x - p2Blade.x
            puckInFlight = true
            if localT < 9.25 { p2FrameOverride = 9 }
            p1FrameOverride = 11 // Clutch defensive stick-block lunge!
        } else if localT < 10.5 {
            puckPos = p1Blade
            p1FrameOverride = 11
            p2FrameOverride = 11 // Crimson stunned recoil!
        } else if localT < 13.2 {
            puckPos = p1Blade
            if localT >= 12.65 { p1FrameOverride = 8 } // Rocket slap-shot anticipation!
        } else if localT < 13.85 {
            let u = easeOutCubic((localT - 13.2) / 0.65)
            puckPos = lerpPoint(p1Blade, goalInterior, CGFloat(u))
            puckVelocityX = goalInterior.x - p1Blade.x
            puckInFlight = true
            p1FrameOverride = 9 // Slap-shot stretch follow-through!
        } else {
            puckPos = goalInterior
            puckAlpha = goalAlpha
        }

        // Victory stick raised overhead
        if localT >= 13.95 && localT < 17.6 {
            p1FrameOverride = 10
        }
        if localT >= 15.1 && localT < 17.6 {
            p2FrameOverride = 10
        }

        // Smooth 8-frame skating cycle!
        let strideTick = Int(floor(localT * 11.0))
        let p1Frame = p1FrameOverride ?? (strideTick % 8)
        let p2Frame = p2FrameOverride ?? ((strideTick + 4) % 8)

        // 4. Depth-sorted skaters with glossy ice reflections & live 60fps trailing scarves!
        func drawIndigoSkater(in context: inout GraphicsContext) {
            guard p1.active else { return }
            let sprite = hockeyIndigoFrames[p1Frame]
            let drawX = snapToRetina(p1.x)
            let drawY = snapToRetina(p1.y - spriteH - p1.hop)
            let shadowScale = max(0.62, 1.0 - Double(p1.hop) * 0.08)

            drawContactShadow(in: &context, centerX: drawX + 9.0, baselineY: p1.y, radiusX: 8.5 * CGFloat(shadowScale), opacityScale: shadowScale, isDark: isDark)
            drawIceReflection(sprite, in: &context, originX: drawX, baselineY: p1.y, hopHeight: p1.hop, maxWidth: w, flipX: p1.flipX, isDark: isDark)

            // 60fps Secondary Cyan Scarf Physics trailing smoothly from collar!
            let scarfAnchorX = p1.flipX ? (drawX + 14.0) : (drawX + 8.0)
            drawFlowingScarfTail(
                in: &context,
                anchorX: scarfAnchorX,
                anchorY: drawY + 9.5,
                trailDir: p1.flipX ? 1.0 : -1.0,
                speed: p1.speed,
                time: localT,
                highlight: isDark ? Color(hex: 0x82F7FF) : Color(hex: 0x38D5F0),
                shadow: isDark ? Color(hex: 0x2AC5E8) : Color(hex: 0x0EA5C6),
                segments: 5,
                opacity: 1.0
            )

            drawSprite(sprite, in: &context, originX: drawX, originY: drawY, maxWidth: w, flipX: p1.flipX, isDark: isDark)
            if p1.hop < 0.2 && p1.speed > 0.35 && (localT < 9.0 || localT > 10.5) {
                drawIceSpraySparks(in: &context, originX: p1.flipX ? (drawX + spriteW - 4.0) : (drawX + 4.0), baselineY: p1.y - 1.0, directionX: p1.flipX ? 1 : -1, phase: localT, isDark: isDark)
            }
        }

        func drawCrimsonSkater(in context: inout GraphicsContext) {
            guard p2.active else { return }
            let sprite = hockeyCrimsonFrames[p2Frame]
            let drawX = snapToRetina(p2.x)
            let drawY = snapToRetina(p2.y - spriteH - p2.hop)
            let shadowScale = max(0.62, 1.0 - Double(p2.hop) * 0.08)

            drawContactShadow(in: &context, centerX: drawX + 9.0, baselineY: p2.y, radiusX: 8.5 * CGFloat(shadowScale), opacityScale: shadowScale, isDark: isDark)
            drawIceReflection(sprite, in: &context, originX: drawX, baselineY: p2.y, hopHeight: p2.hop, maxWidth: w, flipX: p2.flipX, isDark: isDark)

            // 60fps Secondary Honey-Gold Scarf Physics trailing smoothly from collar!
            let scarfAnchorX = p2.flipX ? (drawX + 14.0) : (drawX + 8.0)
            drawFlowingScarfTail(
                in: &context,
                anchorX: scarfAnchorX,
                anchorY: drawY + 9.5,
                trailDir: p2.flipX ? 1.0 : -1.0,
                speed: p2.speed,
                time: localT + 1.3,
                highlight: Color(hex: 0xFFF099),
                shadow: Color(hex: 0xFFC845),
                segments: 5,
                opacity: 1.0
            )

            drawSprite(sprite, in: &context, originX: drawX, originY: drawY, maxWidth: w, flipX: p2.flipX, isDark: isDark)
            if p2.hop < 0.2 && p2.speed > 0.35 && (localT < 9.4 || localT > 10.6) {
                drawIceSpraySparks(in: &context, originX: p2.flipX ? (drawX + spriteW - 4.0) : (drawX + 4.0), baselineY: p2.y - 1.0, directionX: p2.flipX ? 1 : -1, phase: localT + 0.38, isDark: isDark)
            }
        }

        if p1.y <= p2.y {
            drawIndigoSkater(in: &context)
            drawCrimsonSkater(in: &context)
        } else {
            drawCrimsonSkater(in: &context)
            drawIndigoSkater(in: &context)
        }

        // 5. Glowing Crystal `λ` Puck + luminous 60fps cyan streak when passing/shooting
        if puckAlpha > 0.02 && (p1.active || p2.active || goalAlpha > 0.02) {
            let puckFrame = Int(floor(localT * 8.0)) % 2
            let puckSprite = lambdaPuckFrames[puckFrame]
            let puckW = CGFloat(puckSprite.width) * px
            let puckH = CGFloat(puckSprite.height) * px
            let pxOrigin = snapToRetina(puckPos.x - puckW * 0.5)
            let pyOrigin = snapToRetina(puckPos.y - puckH + 1.5)

            if puckInFlight {
                let dir: CGFloat = puckVelocityX >= 0 ? -1.0 : 1.0
                let streakCount = localT >= 13.15 ? 8 : 5
                for step in 1...streakCount {
                    let tx = snapToRetina(puckPos.x + dir * CGFloat(step) * 2.8)
                    let ty = snapToRetina(puckPos.y - 2.5 - CGFloat(step % 2) * 0.5)
                    if tx >= 0 && tx < w {
                        let alpha = max(0, 0.90 - Double(step) * 0.11)
                        let trailColor = isDark
                            ? Color(hex: 0x82F7FF).opacity(alpha)
                            : Color(hex: 0x0EA5E9).opacity(alpha)
                        fillFinePixel(in: &context, x: tx, y: ty, width: 2.5, height: 1.0, color: trailColor)
                    }
                }
            }

            drawContactShadow(in: &context, centerX: puckPos.x, baselineY: puckPos.y + 0.5, radiusX: 4.5, opacityScale: puckAlpha, isDark: isDark)
            drawSprite(puckSprite, in: &context, originX: pxOrigin, originY: pyOrigin, maxWidth: w, flipX: false, isDark: isDark, opacity: puckAlpha)
        }

        // 6. Checkered Red-White Hockey Goal Net + glossy ice reflection (drawn over interior puck!)
        if goalAlpha > 0.02 {
            drawContactShadow(in: &context, centerX: goalDrawX + 8.0, baselineY: iceBaseY, radiusX: 8.5, opacityScale: goalAlpha, isDark: isDark)
            drawIceReflection(hockeyGoalSprite, in: &context, originX: goalDrawX, baselineY: iceBaseY, hopHeight: 0, maxWidth: w, flipX: false, isDark: isDark, opacity: goalAlpha)
            drawSprite(hockeyGoalSprite, in: &context, originX: goalDrawX, originY: goalY, maxWidth: w, flipX: false, isDark: isDark, opacity: goalAlpha)
        }

        // 7. Story Impact Bursts & Spring-Bobbing Emotes
        if localT >= 9.42 && localT < 10.15 {
            drawSparkleBurst(
                in: &context,
                centerX: p1Blade.x,
                centerY: p1Blade.y - 2.0,
                progress: (localT - 9.42) / 0.73,
                radius: 13.5,
                primary: Color(hex: 0x82F7FF),
                secondary: Color(hex: 0xFFFFFF)
            )
        }
        if localT >= 9.45 && localT < 10.65 && p2.active {
            drawEmote(
                emoteExclaimUrgent,
                in: &context,
                anchorX: p2.x + 9.0,
                anchorTopY: p2.y - spriteH,
                maxWidth: w,
                phase: localT - 9.45,
                isDark: isDark
            )
        }

        if localT >= 13.85 && localT < 15.55 {
            let gp = (localT - 13.85) / 1.70
            drawSparkleBurst(
                in: &context,
                centerX: goalDrawX + 5.0,
                centerY: goalY + 6.0,
                progress: gp,
                radius: 19.0,
                primary: Color(hex: 0xFFC845),
                secondary: Color(hex: 0x82F7FF)
            )
            let starLift = CGFloat(easeOutCubic(min(1.0, gp * 1.4)) * 7.5)
            let starAlpha = gp > 0.75 ? max(0, 1.0 - (gp - 0.75) / 0.25) : 1.0
            drawEmote(
                emoteStarSprite,
                in: &context,
                anchorX: goalDrawX + 4.5,
                anchorTopY: goalY - starLift + 2.0,
                maxWidth: w,
                phase: localT - 13.85,
                isDark: isDark,
                opacity: starAlpha
            )
        }

        if localT >= 14.0 && localT < 17.8 && p1.active {
            drawEmote(
                emoteStarSprite,
                in: &context,
                anchorX: p1.x + 9.0,
                anchorTopY: p1.y - spriteH - p1.hop,
                maxWidth: w,
                phase: localT - 14.0,
                isDark: isDark
            )
        }
        if localT >= 16.0 && localT < 18.4 && p2.active {
            drawEmote(
                emoteMusicSprite,
                in: &context,
                anchorX: p2.x + 9.5,
                anchorTopY: p2.y - spriteH - p2.hop,
                maxWidth: w,
                phase: localT - 16.0,
                isDark: isDark
            )
        }
    }

    private static func drawHockeySkateTrail(
        in context: inout GraphicsContext,
        localT: Double,
        width: CGFloat,
        iceBaseY: CGFloat,
        isDark: Bool,
        pose: (Double, CGFloat, CGFloat) -> HockeySkaterPose
    ) {
        let trailColorBase = isDark ? Color(hex: 0xBEE8FF) : Color(hex: 0xFFFFFF)
        let samples = 26
        for i in 1...samples {
            let dt = Double(i) * 0.036
            let sampleT = localT - dt
            guard sampleT > 0 else { break }
            let pt = pose(sampleT, width, iceBaseY)
            guard pt.active, pt.hop < 0.4 else { continue }
            let tx = snapToRetina(pt.x + 9.0)
            guard tx >= 0 && tx < width else { continue }

            let fade = 1.0 - (Double(i) / Double(samples + 1))
            let alpha = fade * (isDark ? 0.42 : 0.64)
            fillFinePixel(in: &context, x: tx, y: snapToRetina(pt.y - 1.0), width: 2.0, height: 1.0, color: trailColorBase.opacity(alpha))
            fillFinePixel(in: &context, x: tx - 2.0, y: snapToRetina(pt.y + 0.5), width: 1.5, height: 1.0, color: trailColorBase.opacity(alpha * 0.72))
        }
    }
}

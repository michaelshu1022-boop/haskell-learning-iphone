import CoreGraphics
import Foundation
import SwiftUI

extension PixelWinterDioramaRenderer {
    // MARK: Scene 1 — Alpine Skiing Tumble & Recovery Story (`skiing`, 0–22s)

    static func drawSkiingScene(
        in context: inout GraphicsContext,
        size: CGSize,
        localT: Double,
        isDark: Bool
    ) {
        guard localT < 21.0 else { return }

        let w = size.width
        let iceBaseY = size.height - 4.5
        let rampX = snapToRetina(min(max(w * 0.37, 82.0), w - 118.0))
        let rampY = snapToRetina(iceBaseY - CGFloat(skiRampSprite.height) * px)
        let pineX = snapToRetina(max(8.0, rampX - 18.0))
        let pineY = snapToRetina(iceBaseY - CGFloat(snowPineSprite.height) * px - 1.0)

        // 1. Sculpted snow jump ramp & layered alpine pine emerge (3.0..4.5s) and frost away (17.0..18.8s)
        let propAlpha: Double
        if localT < 3.0 {
            propAlpha = 0
        } else if localT < 4.5 {
            propAlpha = easeOutCubic((localT - 3.0) / 1.5)
        } else if localT < 17.0 {
            propAlpha = 1.0
        } else if localT < 18.8 {
            propAlpha = 1.0 - easeInCubic((localT - 17.0) / 1.8)
        } else {
            propAlpha = 0
        }

        if propAlpha > 0.02 {
            drawContactShadow(in: &context, centerX: pineX + 7.5, baselineY: iceBaseY - 1.0, radiusX: 6.5, opacityScale: propAlpha, isDark: isDark)
            drawIceReflection(snowPineSprite, in: &context, originX: pineX, baselineY: iceBaseY - 1.0, hopHeight: 0, maxWidth: w, flipX: false, isDark: isDark, opacity: propAlpha)
            drawSprite(snowPineSprite, in: &context, originX: pineX, originY: pineY, maxWidth: w, flipX: false, isDark: isDark, opacity: propAlpha)

            drawContactShadow(in: &context, centerX: rampX + 12.0, baselineY: iceBaseY, radiusX: 12.0, opacityScale: propAlpha, isDark: isDark)
            drawSprite(skiRampSprite, in: &context, originX: rampX, originY: rampY, maxWidth: w, flipX: false, isDark: isDark, opacity: propAlpha)
        }

        let pose = skierStoryPose(at: localT, width: w, iceBaseY: iceBaseY)
        guard pose.active else { return }

        // 2. Silky 60fps twin carved ski tracks across the ice
        let trackBase = isDark ? Color(hex: 0xC8ECFF) : Color(hex: 0xFFFFFF)
        let samples = 30
        for i in 1...samples {
            let sampleT = localT - Double(i) * 0.036
            guard sampleT > 0 else { break }
            let past = skierStoryPose(at: sampleT, width: w, iceBaseY: iceBaseY)
            guard past.active, past.carving, past.hopHeight < 0.6 else { continue }
            let tx = snapToRetina(past.x + 11.0)
            guard tx >= 0 && tx < w else { continue }

            let fade = 1.0 - (Double(i) / Double(samples + 1))
            let alpha = fade * (isDark ? 0.50 : 0.74)
            fillFinePixel(in: &context, x: tx, y: snapToRetina(past.groundY - 1.5), width: 2.5, height: 1.0, color: trackBase.opacity(alpha))
            fillFinePixel(in: &context, x: tx, y: snapToRetina(past.groundY + 0.5), width: 2.5, height: 1.0, color: trackBase.opacity(alpha * 0.80))
        }

        let sprite = skierFrames[pose.frame]
        let spriteW = CGFloat(sprite.width) * px
        let spriteH = CGFloat(sprite.height) * px
        let drawX = snapToRetina(pose.x)
        let drawY = snapToRetina(pose.groundY - spriteH - pose.hopHeight)

        // 3. Ground contact shadow + glossy ice reflection (fades naturally while airborne!)
        let shadowScale = max(0.48, 1.0 - Double(pose.hopHeight) * 0.042)
        drawContactShadow(
            in: &context,
            centerX: drawX + spriteW * 0.5,
            baselineY: pose.groundY,
            radiusX: 10.5 * CGFloat(shadowScale),
            opacityScale: shadowScale,
            isDark: isDark
        )
        drawIceReflection(
            sprite,
            in: &context,
            originX: drawX,
            baselineY: pose.groundY,
            hopHeight: pose.hopHeight,
            maxWidth: w,
            flipX: pose.flipX,
            isDark: isDark
        )

        // 4. Frothy 60fps snow-powder rooster tail when carving
        if pose.carving && pose.hopHeight < 0.5 {
            let isFinale = localT >= 15.5
            let powderBase = isDark ? Color(hex: 0xE6F7FF) : Color(hex: 0xFFFFFF)
            let tick = localT * (isFinale ? 24.0 : 19.0)
            let count = isFinale ? 11 : 7
            for p in 0..<count {
                let phase = (tick + Double(p) * 0.85).truncatingRemainder(dividingBy: 5.0)
                let norm = phase / 5.0
                let dist = CGFloat(phase) * (isFinale ? 3.5 : 2.8) + 2.0
                let lift = CGFloat(sin(norm * .pi)) * (isFinale ? 6.8 : 4.6) + CGFloat(p % 2) * 1.1
                let sx = snapToRetina(drawX + 3.0 - dist)
                let sy = snapToRetina(pose.groundY - 1.5 - lift)
                if sx >= 0 && sx < w {
                    let alpha = max(0, (1.0 - norm) * (isDark ? 0.88 : 0.96))
                    let pSize: CGFloat = (p % 2 == 0) ? 1.5 : 1.0
                    fillFinePixel(in: &context, x: sx, y: sy, width: pSize, height: pSize, color: powderBase.opacity(alpha))
                }
            }
        }

        // 5. Mid-air grab spin glint sparkles (7.9..9.1s)
        if localT >= 7.9 && localT < 9.1 {
            drawSparkleBurst(
                in: &context,
                centerX: drawX + spriteW * 0.5,
                centerY: drawY + spriteH * 0.5,
                progress: (localT - 7.9) / 1.2,
                radius: 14.0,
                primary: Color(hex: 0xFFC845),
                secondary: Color(hex: 0xFFFFFF)
            )
        }

        // 6. Big comic snow-puff burst on off-balance tumble landing (9.85..11.0s)
        if localT >= 9.85 && localT < 11.0 {
            drawSparkleBurst(
                in: &context,
                centerX: drawX + spriteW * 0.45,
                centerY: pose.groundY - 3.0,
                progress: (localT - 9.85) / 1.15,
                radius: 17.5,
                primary: Color(hex: 0xFFFFFF),
                secondary: Color(hex: 0xB8DCFA)
            )
        }

        // 7. Shake-off flying pixel snow flecks (12.4..13.7s)
        if localT >= 12.4 && localT < 13.7 {
            let sp = (localT - 12.4).truncatingRemainder(dividingBy: 0.42) / 0.42
            drawSparkleBurst(
                in: &context,
                centerX: drawX + spriteW * 0.5,
                centerY: drawY + spriteH * 0.5,
                progress: sp,
                radius: 12.5,
                primary: Color(hex: 0xFFFFFF),
                secondary: Color(hex: 0xB8DCFA)
            )
        }

        // 8. Live 60fps Crimson-Gold Alpine Scarf Physics + Skier Sprite!
        if !pose.tumbled {
            let scarfX = pose.flipX ? (drawX + 14.5) : (drawX + 9.5)
            let scarfY = drawY + (pose.frame == 6 || pose.frame == 7 || pose.frame == 10 ? 10.5 : 8.5)
            drawFlowingScarfTail(
                in: &context,
                anchorX: scarfX,
                anchorY: scarfY,
                trailDir: pose.flipX ? 1.0 : -1.0,
                speed: pose.speed,
                time: localT,
                highlight: Color(hex: 0xFF6B7B),
                shadow: Color(hex: 0xFFC845),
                segments: 5,
                opacity: 1.0
            )
        }
        drawSprite(sprite, in: &context, originX: drawX, originY: drawY, maxWidth: w, flipX: pose.flipX, isDark: isDark)

        // 9. Story Emotes & Orbiting Dizzy Stars
        if localT >= 10.55 && localT < 12.4 {
            let dt = localT - 10.55
            drawEmote(
                emoteQuestionSprite,
                in: &context,
                anchorX: drawX + 8.5,
                anchorTopY: drawY + 8.5,
                maxWidth: w,
                phase: dt,
                isDark: isDark
            )
            for s in 0..<2 {
                let ang = dt * 5.8 + Double(s) * .pi
                let ox = snapToRetina(drawX + 8.5 + CGFloat(cos(ang)) * 8.5)
                let oy = snapToRetina(max(2.0, drawY + 7.0 + CGFloat(sin(ang)) * 2.2))
                fillFinePixel(in: &context, x: ox, y: oy, width: 2.0, height: 2.0, color: Color(hex: 0xFFC845))
                fillFinePixel(in: &context, x: ox + 0.5, y: oy + 0.5, width: 1.0, height: 1.0, color: Color(hex: 0xFFFFFF))
            }
        }

        if localT >= 14.15 && localT < 15.35 {
            drawEmote(
                emoteExclaimGold,
                in: &context,
                anchorX: drawX + spriteW * 0.5,
                anchorTopY: drawY,
                maxWidth: w,
                phase: localT - 14.15,
                isDark: isDark
            )
        }

        if localT >= 16.2 && localT < 19.0 {
            drawEmote(
                emoteMusicSprite,
                in: &context,
                anchorX: drawX + spriteW * 0.58,
                anchorTopY: drawY,
                maxWidth: w,
                phase: localT - 16.2,
                isDark: isDark
            )
        }
    }
}

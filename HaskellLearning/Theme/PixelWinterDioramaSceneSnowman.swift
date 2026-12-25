import CoreGraphics
import Foundation
import SwiftUI

extension PixelWinterDioramaRenderer {
    // MARK: Scene 3 — Winter Snowman & Crimson Scarf Magic Story (`snowman`, 0–22s)

    static func drawSnowmanScene(
        in context: inout GraphicsContext,
        size: CGSize,
        localT: Double,
        isDark: Bool
    ) {
        guard localT < 21.0 else { return }

        let w = size.width
        let iceBaseY = size.height - 4.5
        let margin: CGFloat = 30.0

        let snowmanCenterX = snapToRetina(min(max(w * 0.62, 118.0), w - 42.0))
        let snowmanW = CGFloat(snowmanStage1Base.width) * px
        let snowmanH = CGFloat(snowmanStage1Base.height) * px
        let snowmanOriginX = snapToRetina(snowmanCenterX - snowmanW * 0.5)
        let snowmanOriginY = snapToRetina(iceBaseY - snowmanH)
        let travH = CGFloat(travelerWalkFrames[0].height) * px
        let buildStandX = snapToRetina(snowmanOriginX - 18.0)

        let walkTick = Int(floor(localT * 10.0)) % 8
        let pushTick = Int(floor(localT * 8.0)) % 4

        // 1. Rolled-snow path across the ice (0..18.5s)
        let pathAlpha: Double = localT < 18.0 ? 1.0 : max(0, 1.0 - (localT - 18.0) / 2.2)
        if pathAlpha > 0.02 {
            let maxPathX: CGFloat
            if localT < 5.0 {
                let p = easeOutCubic(localT / 5.0)
                maxPathX = -margin + (snowmanCenterX + margin) * CGFloat(p)
            } else {
                maxPathX = snowmanCenterX
            }
            if maxPathX > 4.0 {
                let pathColor = (isDark ? Color(hex: 0xD8F2FF) : Color(hex: 0xFFFFFF)).opacity((isDark ? 0.24 : 0.48) * pathAlpha)
                let startX: CGFloat = 2.0
                let endX = min(w - 4.0, maxPathX)
                var rx = startX
                var idx = 0
                while rx < endX {
                    let rowJitter: CGFloat = (idx % 3 == 0) ? -1.0 : ((idx % 3 == 1) ? 0.5 : 0.0)
                    fillFinePixel(in: &context, x: snapToRetina(rx), y: snapToRetina(iceBaseY - 0.5 + rowJitter), width: 3.0, height: 1.5, color: pathColor)
                    rx += 5.0
                    idx += 1
                }
            }
        }

        // 2. Living Snowman progression & frost-mist dissolve (5.0..20.9s)
        let snowmanAlpha: Double
        if localT < 5.0 {
            snowmanAlpha = 0
        } else if localT < 18.6 {
            snowmanAlpha = 1.0
        } else if localT < 20.9 {
            snowmanAlpha = 1.0 - easeInCubic((localT - 18.6) / 2.3)
        } else {
            snowmanAlpha = 0
        }

        let snowmanSprite: PixelSprite?
        var snowmanBounceY: CGFloat = 0
        var snowmanAlive = false
        if snowmanAlpha > 0.02 {
            if localT < 7.75 {
                snowmanSprite = snowmanStage1Base
            } else if localT < 9.75 {
                snowmanSprite = snowmanStage2Torso
            } else if localT < 11.35 {
                snowmanSprite = snowmanStage3Bare
            } else if localT < 13.0 {
                snowmanSprite = snowmanStage4HatCarrot
            } else if localT < 16.0 {
                // MAGIC MOMENT: Blinks alive, bounces & waves happily with live fluttering crimson scarf!
                snowmanAlive = true
                let mt = localT - 13.0
                let frameSeq = [1, 0, 2, 3, 4, 1, 2, 3, 0, 4]
                let frameIdx = frameSeq[Int(floor(mt * 4.2)) % frameSeq.count]
                snowmanSprite = snowmanAliveFrames[frameIdx]
                if frameIdx == 2 {
                    snowmanBounceY = CGFloat(abs(sin(mt * 4.2 * .pi)) * 2.2)
                }
            } else {
                // Warm fond goodbye wave as traveler departs!
                snowmanAlive = true
                let waveTick = Int(floor((localT - 16.0) * 3.8)) % 2
                snowmanSprite = snowmanAliveFrames[waveTick == 0 ? 5 : 0]
            }
        } else {
            snowmanSprite = nil
        }

        // 3. Draw Living Snowman + Glossy Ice Reflection + 60fps Live Crimson Scarf Physics!
        if let sSprite = snowmanSprite {
            drawContactShadow(
                in: &context,
                centerX: snowmanCenterX,
                baselineY: iceBaseY,
                radiusX: 8.5,
                opacityScale: snowmanAlpha,
                isDark: isDark
            )
            drawIceReflection(
                sSprite,
                in: &context,
                originX: snowmanOriginX,
                baselineY: iceBaseY,
                hopHeight: snowmanBounceY,
                maxWidth: w,
                flipX: false,
                isDark: isDark,
                opacity: snowmanAlpha
            )
            if snowmanAlive {
                drawFlowingScarfTail(
                    in: &context,
                    anchorX: snowmanOriginX + 12.5,
                    anchorY: snapToRetina(snowmanOriginY - snowmanBounceY + 10.0),
                    trailDir: 1.0,
                    speed: 0.45,
                    time: localT,
                    highlight: Color(hex: 0xFF6B7B),
                    shadow: Color(hex: 0xE63950),
                    segments: 4,
                    opacity: snowmanAlpha
                )
            }
            drawSprite(
                sSprite,
                in: &context,
                originX: snowmanOriginX,
                originY: snapToRetina(snowmanOriginY - snowmanBounceY),
                maxWidth: w,
                flipX: false,
                isDark: isDark,
                opacity: snowmanAlpha
            )

            if localT >= 18.6 {
                let dp = clamp01((localT - 18.6) / 2.3)
                let mistColor = (isDark ? Color(hex: 0xD8F2FF) : Color(hex: 0xFFFFFF)).opacity(max(0, (1.0 - dp) * 0.85))
                let offsets: [(CGFloat, CGFloat)] = [(-8, 0), (-4, -3), (0, -1), (4, -4), (8, -2), (-2, -7), (3, -6)]
                for (idx, (dx, dy)) in offsets.enumerated() {
                    let lift = CGFloat(dp * 14.0 + Double(idx % 3) * 2.0)
                    let sway = CGFloat(sin(dp * 5.0 + Double(idx)) * 1.8)
                    let mx = snapToRetina(snowmanCenterX + dx + sway)
                    let my = snapToRetina(max(1.5, iceBaseY - 8.0 + dy - lift))
                    fillFinePixel(in: &context, x: mx, y: my, width: 1.5, height: 1.5, color: mistColor)
                }
            }
        }

        // 4. Blue-Beanie Traveler & Growing Snowballs Choreography
        var travX: CGFloat = buildStandX
        var travHop: CGFloat = 0
        var travSpeed: Double = 0.2
        var travFlipX = false
        var travSprite: PixelSprite = travelerWalkFrames[0]
        var travActive = true

        if localT < 5.0 {
            let p = easeOutCubic(localT / 5.0)
            travX = snapToRetina(-margin + (buildStandX + margin) * CGFloat(p))
            travSprite = travelerPushFrames[pushTick]
            travSpeed = 0.85 - 0.35 * p

            let ballSprite: PixelSprite
            if localT < 1.65 {
                ballSprite = snowballSmallSprite
            } else if localT < 3.30 {
                ballSprite = snowballMediumSprite
            } else {
                ballSprite = snowballLargeSprite
            }
            let ballW = CGFloat(ballSprite.width) * px
            let ballH = CGFloat(ballSprite.height) * px
            let ballRollBob = CGFloat(abs(sin(localT * 9.0)) * 0.75)
            let ballX = snapToRetina(travX + 17.5)
            let ballY = snapToRetina(iceBaseY - ballH - ballRollBob)
            drawContactShadow(in: &context, centerX: ballX + ballW * 0.5, baselineY: iceBaseY, radiusX: ballW * 0.44, isDark: isDark)
            drawIceReflection(ballSprite, in: &context, originX: ballX, baselineY: iceBaseY, hopHeight: ballRollBob, maxWidth: w, flipX: false, isDark: isDark)
            drawSprite(ballSprite, in: &context, originX: ballX, originY: ballY, maxWidth: w, flipX: false, isDark: isDark)
        } else if localT < 5.8 {
            let u = easeInOutCubic((localT - 5.0) / 0.8)
            travX = snapToRetina(lerpCG(buildStandX, buildStandX - 20.0, u))
            travFlipX = u < 0.85
            travSprite = travelerWalkFrames[walkTick]
            travSpeed = 0.65
        } else if localT < 7.75 {
            if localT < 7.05 {
                let u = easeInOutCubic((localT - 5.8) / 1.25)
                travX = snapToRetina(lerpCG(buildStandX - 20.0, buildStandX, u))
                travSprite = travelerPushFrames[pushTick]
                travSpeed = 0.6
                let bw = CGFloat(snowballMediumSprite.width) * px
                let bh = CGFloat(snowballMediumSprite.height) * px
                let bx = snapToRetina(travX + 17.5)
                let by = snapToRetina(iceBaseY - bh)
                drawContactShadow(in: &context, centerX: bx + bw * 0.5, baselineY: iceBaseY, radiusX: bw * 0.44, isDark: isDark)
                drawIceReflection(snowballMediumSprite, in: &context, originX: bx, baselineY: iceBaseY, hopHeight: 0, maxWidth: w, flipX: false, isDark: isDark)
                drawSprite(snowballMediumSprite, in: &context, originX: bx, originY: by, maxWidth: w, flipX: false, isDark: isDark)
            } else {
                let u = easeOutCubic((localT - 7.05) / 0.70)
                travX = buildStandX
                travSprite = u < 0.16 ? travelerCrouchSprite : travelerLiftSprite
                let startPt = CGPoint(x: buildStandX + 17.5, y: iceBaseY - 11.0)
                let endPt = CGPoint(x: snowmanCenterX - 5.5, y: iceBaseY - 16.0)
                let liftPt = lerpPoint(startPt, endPt, CGFloat(u))
                let arc = CGFloat(sin(u * .pi) * 4.5)
                drawSprite(snowballMediumSprite, in: &context, originX: snapToRetina(liftPt.x), originY: snapToRetina(liftPt.y - arc), maxWidth: w, flipX: false, isDark: isDark)
            }
        } else if localT < 9.75 {
            if localT < 8.45 {
                let u = easeInOutCubic((localT - 7.75) / 0.70)
                travX = snapToRetina(lerpCG(buildStandX, buildStandX - 11.0, u))
                travFlipX = u < 0.8
                travSprite = travelerWalkFrames[walkTick]
                travSpeed = 0.55
            } else if localT < 9.10 {
                let u = easeInOutCubic((localT - 8.45) / 0.65)
                travX = snapToRetina(lerpCG(buildStandX - 11.0, buildStandX + 1.0, u))
                travSprite = travelerPushFrames[pushTick]
                travSpeed = 0.55
                let bx = snapToRetina(travX + 17.5)
                let by = snapToRetina(iceBaseY - CGFloat(snowballSmallSprite.height) * px)
                drawSprite(snowballSmallSprite, in: &context, originX: bx, originY: by, maxWidth: w, flipX: false, isDark: isDark)
            } else {
                let u = easeOutCubic((localT - 9.10) / 0.65)
                travX = snapToRetina(buildStandX + 1.0)
                travHop = CGFloat(sin(u * .pi) * 2.5)
                travSprite = u < 0.15 ? travelerCrouchSprite : travelerLiftSprite
                let startPt = CGPoint(x: travX + 16.5, y: iceBaseY - 11.0)
                let endPt = CGPoint(x: snowmanCenterX - 4.0, y: iceBaseY - 19.0)
                let liftPt = lerpPoint(startPt, endPt, CGFloat(u))
                let arc = CGFloat(sin(u * .pi) * 4.0)
                drawSprite(snowballSmallSprite, in: &context, originX: snapToRetina(liftPt.x), originY: snapToRetina(liftPt.y - arc), maxWidth: w, flipX: false, isDark: isDark)
            }
        } else if localT < 13.0 {
            travX = snapToRetina(buildStandX + 2.5)
            travSprite = (localT >= 10.6 && localT < 12.95) ? travelerLiftSprite : travelerWalkFrames[0]
            if localT >= 10.6 && localT < 11.35 {
                travHop = CGFloat(sin((localT - 10.6) / 0.75 * .pi) * 2.2)
            }
            // Traveler wraps cozy crimson scarf onto the snowman's neck (11.95..12.98s)!
            if localT >= 11.95 && localT < 12.98 {
                let sw = easeInOutCubic((localT - 11.95) / 1.03)
                let sx = snapToRetina(lerpCG(travX + 15.0, snowmanOriginX + 5.5, sw))
                let sy = snapToRetina(snowmanOriginY + 9.5)
                fillFinePixel(in: &context, x: sx, y: sy, width: 7.0, height: 2.0, color: Color(hex: 0xFF6B7B))
                fillFinePixel(in: &context, x: sx + 1.0, y: sy + 1.5, width: 5.0, height: 1.0, color: Color(hex: 0x9E1B36))
            }
        } else if localT < 16.0 {
            // Delighted surprise jump backward as snowman comes ALIVE!
            let u = easeOutCubic(min(1.0, (localT - 13.0) / 0.65))
            travX = snapToRetina(lerpCG(buildStandX + 2.5, buildStandX - 9.0, u))
            travSprite = travelerJumpSprite
            travHop = CGFloat(dampedHop((localT - 13.0) / 0.95, height: 4.0))
            travSpeed = 0.5
        } else if localT < 17.4 {
            // Smooth 4-frame friendly goodbye wave!
            travX = snapToRetina(buildStandX - 9.0)
            let waveTick = Int(floor((localT - 16.0) * 6.5)) % 4
            travSprite = travelerWaveFrames[waveTick]
            travSpeed = 0.15
        } else if localT < 20.85 {
            let u = easeInCubic(clamp01((localT - 17.4) / 3.4))
            travX = snapToRetina(lerpCG(buildStandX - 9.0, w + margin, u))
            travSprite = travelerWalkFrames[walkTick]
            travSpeed = 0.4 + 0.85 * u
        } else {
            travActive = false
        }

        if travActive {
            let travY = snapToRetina(iceBaseY - travH - travHop)
            let shadowScale = max(0.62, 1.0 - Double(travHop) * 0.08)
            drawContactShadow(in: &context, centerX: travX + 9.5, baselineY: iceBaseY, radiusX: 8.0 * CGFloat(shadowScale), opacityScale: shadowScale, isDark: isDark)
            drawIceReflection(travSprite, in: &context, originX: travX, baselineY: iceBaseY, hopHeight: travHop, maxWidth: w, flipX: travFlipX, isDark: isDark)

            // Live 60fps trailing crimson scarf on Traveler BEFORE gifting it to the snowman at 11.95s!
            if localT < 11.95 {
                let scarfX = travFlipX ? (travX + 12.5) : (travX + 7.5)
                drawFlowingScarfTail(
                    in: &context,
                    anchorX: scarfX,
                    anchorY: travY + 10.5,
                    trailDir: travFlipX ? 1.0 : -1.0,
                    speed: travSpeed,
                    time: localT,
                    highlight: Color(hex: 0xFF6B7B),
                    shadow: Color(hex: 0xE63950),
                    segments: 4,
                    opacity: 1.0
                )
            }
            drawSprite(travSprite, in: &context, originX: travX, originY: travY, maxWidth: w, flipX: travFlipX, isDark: isDark)
        }

        // 5. Crisp Snow-Dust Sparkle Bursts on Each Stacked Tier & Magic Awakening!
        if localT >= 5.0 && localT < 5.75 {
            drawSparkleBurst(in: &context, centerX: snowmanCenterX, centerY: iceBaseY - 4.0, progress: (localT - 5.0) / 0.75, radius: 11.0, primary: Color(hex: 0xFFFFFF), secondary: Color(hex: 0xB8DCFA))
        }
        if localT >= 7.75 && localT < 8.45 {
            drawSparkleBurst(in: &context, centerX: snowmanCenterX, centerY: iceBaseY - 10.5, progress: (localT - 7.75) / 0.70, radius: 12.0, primary: Color(hex: 0xFFFFFF), secondary: Color(hex: 0xB8DCFA))
        }
        if localT >= 9.75 && localT < 10.45 {
            drawSparkleBurst(in: &context, centerX: snowmanCenterX, centerY: iceBaseY - 16.5, progress: (localT - 9.75) / 0.70, radius: 12.0, primary: Color(hex: 0xFFFFFF), secondary: Color(hex: 0xB8DCFA))
        }
        if localT >= 11.35 && localT < 12.0 {
            drawSparkleBurst(in: &context, centerX: snowmanCenterX, centerY: snowmanOriginY + 3.0, progress: (localT - 11.35) / 0.65, radius: 11.0, primary: Color(hex: 0xFFC845), secondary: Color(hex: 0xFFFFFF))
        }
        if localT >= 13.0 && localT < 14.3 {
            drawSparkleBurst(in: &context, centerX: snowmanCenterX, centerY: snowmanOriginY + 10.5, progress: (localT - 13.0) / 1.3, radius: 18.0, primary: Color(hex: 0xFFC845), secondary: Color(hex: 0xFF8EB6))
        }

        // 6. Story Pixel Emotes: Snowman `♥`, Traveler `!` -> `♥` -> `♪`!
        if localT >= 13.2 && localT < 16.4 && snowmanAlpha > 0.2 {
            drawEmote(
                emoteHeartSprite,
                in: &context,
                anchorX: snowmanCenterX + 11.5,
                anchorTopY: snowmanOriginY + 9.0,
                maxWidth: w,
                phase: localT - 13.2,
                isDark: isDark
            )
        }
        if localT >= 13.1 && localT < 15.95 && travActive {
            let travTopY = snapToRetina(iceBaseY - travH - travHop)
            drawEmote(
                localT < 14.15 ? emoteExclaimGold : emoteHeartSprite,
                in: &context,
                anchorX: travX + 9.5,
                anchorTopY: travTopY,
                maxWidth: w,
                phase: localT - 13.1,
                isDark: isDark
            )
        }
        if localT >= 16.0 && localT < 19.2 && travActive {
            let travTopY = snapToRetina(iceBaseY - travH - travHop)
            drawEmote(
                emoteMusicSprite,
                in: &context,
                anchorX: travX + 9.5,
                anchorTopY: travTopY,
                maxWidth: w,
                phase: localT - 16.0,
                isDark: isDark
            )
        }
    }
}

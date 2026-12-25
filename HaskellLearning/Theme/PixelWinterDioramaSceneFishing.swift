import CoreGraphics
import Foundation
import SwiftUI

extension PixelWinterDioramaRenderer {
    // MARK: Scene 2 — Ice Fishing Story: Old Boot First, Gleaming Trout Next! (`fishing`, 0–22s)

    static func drawFishingScene(
        in context: inout GraphicsContext,
        size: CGSize,
        localT: Double,
        isDark: Bool
    ) {
        guard localT < 21.0 else { return }

        let w = size.width
        let iceBaseY = size.height - 4.5
        let margin: CGFloat = 30.0

        let stopX = snapToRetina(min(max(w * 0.36, 44.0), w - 92.0))
        let holeCenterX = snapToRetina(stopX + 38.0)
        let holeCenterY = snapToRetina(iceBaseY - 1.5)
        let groundedBucketX = snapToRetina(stopX - 11.5)
        let bootRestX = snapToRetina(min(w - 16.0, holeCenterX + 16.0))
        let bootRestY = snapToRetina(iceBaseY - CGFloat(oldBootSprite.height) * px)

        // 1. Shimmering pixel ice-hole smoothly opens (1.6..3.4s) & gently refrosts (18.8..20.6s)
        let holeAlpha: Double
        if localT < 1.6 {
            holeAlpha = 0
        } else if localT < 3.4 {
            holeAlpha = easeOutCubic((localT - 1.6) / 1.8)
        } else if localT < 18.8 {
            holeAlpha = 1.0
        } else if localT < 20.6 {
            holeAlpha = 1.0 - easeOutCubic((localT - 18.8) / 1.8)
        } else {
            holeAlpha = 0
        }

        if holeAlpha > 0.01 {
            drawPixelIceHole(
                in: &context,
                centerX: holeCenterX,
                centerY: holeCenterY,
                alpha: holeAlpha,
                localT: localT,
                isDark: isDark
            )
        }

        // Discarded laced leather old boot sitting comically beside the ice-hole (10.1s+)
        if localT >= 10.1 && holeAlpha > 0.02 {
            drawContactShadow(in: &context, centerX: bootRestX + 5.0, baselineY: iceBaseY, radiusX: 4.5, opacityScale: holeAlpha, isDark: isDark)
            drawIceReflection(oldBootSprite, in: &context, originX: bootRestX, baselineY: iceBaseY, hopHeight: 0, maxWidth: w, flipX: false, isDark: isDark, opacity: holeAlpha)
            drawSprite(oldBootSprite, in: &context, originX: bootRestX, originY: bootRestY, maxWidth: w, flipX: false, isDark: isDark, opacity: holeAlpha)
        }

        // Smooth 8-frame cozy walk & 4-frame energetic trout wiggle!
        let walkTick = Int(floor(localT * 10.0)) % 8
        let fishWiggleTick = Int(floor(localT * 12.0)) % 4
        let lineColor = isDark
            ? Color(hex: 0xD8F2FF).opacity(0.68)
            : Color(hex: 0x263E59).opacity(0.65)

        // 2. 4-Act Story Choreography
        if localT < 3.2 {
            // 起 (0..3.2s): Fur-hooded winter angler waddles smoothly IN from offscreen left
            let p = easeOutCubic(localT / 3.2)
            let x = snapToRetina(-margin + (stopX + margin) * CGFloat(p))
            let sprite = anglerWalkEmptyFrames[walkTick]
            let drawY = snapToRetina(iceBaseY - CGFloat(sprite.height) * px)
            drawBootFootprints(in: &context, upToX: x + 4.0, fromX: max(2.0, x - 34.0), baselineY: iceBaseY, isDark: isDark)
            drawContactShadow(in: &context, centerX: x + 8.5, baselineY: iceBaseY, radiusX: 8.5, isDark: isDark)
            drawIceReflection(sprite, in: &context, originX: x, baselineY: iceBaseY, hopHeight: 0, maxWidth: w, flipX: false, isDark: isDark)
            drawSprite(sprite, in: &context, originX: x, originY: drawY, maxWidth: w, flipX: false, isDark: isDark)
        } else if localT < 18.0 {
            let isBootYank = localT >= 6.75 && localT < 9.75
            let isBigBite = localT >= 11.5 && localT < 12.4
            let isTugOfWar = localT >= 12.4 && localT < 14.3
            let isFishLeaping = localT >= 14.3 && localT < 15.9
            let isAnticipationCrouch = localT >= 16.28 && localT < 16.50
            let isCelebrating = localT >= 16.5 && localT < 18.0
            let fishLandedInBucket = localT >= 15.85

            // Joyful celebration double-hop with smooth damped bounce (16.5..18.0s)
            let hopOffset: CGFloat
            if isCelebrating {
                hopOffset = CGFloat(dampedHop((localT - 16.5) / 0.75, height: 4.0))
            } else {
                hopOffset = 0
            }

            let tugStrainX: CGFloat = isTugOfWar
                ? CGFloat(sin((localT - 12.4) * 28.0) * 0.9 - 1.0)
                : 0

            let anglerSprite: PixelSprite
            let rodTipOffsetX: CGFloat
            let rodTipOffsetY: CGFloat
            if isCelebrating {
                anglerSprite = anglerJoyHopSprite
                rodTipOffsetX = 18.5
                rodTipOffsetY = 1.0
            } else if isAnticipationCrouch {
                anglerSprite = anglerCrouchSprite
                rodTipOffsetX = 19.5
                rodTipOffsetY = 7.0
            } else if isTugOfWar {
                let tugHard = Int(floor((localT - 12.4) * 6.0)) % 2 == 0
                anglerSprite = tugHard ? anglerTugHardSprite : anglerReelSprite
                rodTipOffsetX = 20.5
                rodTipOffsetY = tugHard ? 4.0 : 2.0
            } else if isBootYank || isBigBite || isFishLeaping {
                anglerSprite = anglerReelSprite
                rodTipOffsetX = 20.5
                rodTipOffsetY = 2.0
            } else {
                anglerSprite = anglerCastSprite
                rodTipOffsetX = 22.5
                rodTipOffsetY = 6.0
            }

            let anglerDrawX = snapToRetina(stopX + tugStrainX)
            let anglerY = snapToRetina(iceBaseY - CGFloat(anglerSprite.height) * px - hopOffset)
            let rodTip = CGPoint(x: anglerDrawX + rodTipOffsetX, y: anglerY + rodTipOffsetY)

            // Grounded strapped wooden bucket + glossy ice reflection
            let bucketSprite = fishLandedInBucket ? bucketFishFrames[fishWiggleTick] : bucketEmptySprite
            let bucketY = snapToRetina(iceBaseY - CGFloat(bucketSprite.height) * px)
            drawContactShadow(in: &context, centerX: groundedBucketX + 4.5, baselineY: iceBaseY, radiusX: 4.5, isDark: isDark)
            drawIceReflection(bucketSprite, in: &context, originX: groundedBucketX, baselineY: iceBaseY, hopHeight: 0, maxWidth: w, flipX: false, isDark: isDark)
            drawSprite(bucketSprite, in: &context, originX: groundedBucketX, originY: bucketY, maxWidth: w, flipX: false, isDark: isDark)

            // Angler + contact shadow + glossy ice reflection
            let shadowScale = max(0.62, 1.0 - Double(hopOffset) * 0.08)
            drawContactShadow(in: &context, centerX: anglerDrawX + 7.5, baselineY: iceBaseY, radiusX: 8.5 * CGFloat(shadowScale), opacityScale: shadowScale, isDark: isDark)
            drawIceReflection(anglerSprite, in: &context, originX: anglerDrawX, baselineY: iceBaseY, hopHeight: hopOffset, maxWidth: w, flipX: false, isDark: isDark)
            drawSprite(anglerSprite, in: &context, originX: anglerDrawX, originY: anglerY, maxWidth: w, flipX: false, isDark: isDark)

            // --- Act 1–2: First Cast (3.2..6.75s) & Patient Waiting `...` (4.5..6.4s) ---
            if localT < 6.75 {
                let castProgress = easeOutCubic(clamp01((localT - 3.2) / 0.9))
                let isNibble = localT >= 6.4
                let bobDip: CGFloat = isNibble
                    ? CGFloat(1.8 + sin((localT - 6.4) * 30.0) * 1.1)
                    : CGFloat(sin(localT * 4.5) * 0.85)
                let endPt = lerpPoint(rodTip, CGPoint(x: holeCenterX, y: snapToRetina(holeCenterY - 0.5 + bobDip)), CGFloat(castProgress))
                drawSteppedLine(in: &context, from: rodTip, to: endPt, color: lineColor)

                if castProgress > 0.85 {
                    fillFinePixel(in: &context, x: endPt.x - 1.0, y: endPt.y - 2.0, width: 2.0, height: 1.5, color: Color(hex: 0xE63950))
                    fillFinePixel(in: &context, x: endPt.x - 1.0, y: endPt.y - 0.5, width: 2.0, height: 1.0, color: Color(hex: 0xFFFFFF))
                }
                if localT >= 4.5 && localT < 6.4 {
                    let dotIdx = Int(floor((localT - 4.5) * 2.4)) % 3
                    drawEmote(
                        emoteDotsFrames[dotIdx],
                        in: &context,
                        anchorX: anglerDrawX + 7.5,
                        anchorTopY: anglerY + 1.0,
                        maxWidth: w,
                        phase: localT - 4.5,
                        isDark: isDark
                    )
                }
            }

            // --- Act 2 Twist: Fishing up the Humorous Laced Leather Old Boot (6.75..10.1s) & `?` ---
            if localT >= 6.75 && localT < 10.1 {
                let bootDanglePt = CGPoint(x: snapToRetina(stopX + 27.5), y: snapToRetina(iceBaseY - 17.0))
                let bootCenter: CGPoint
                if localT < 7.9 {
                    let u = easeOutCubic((localT - 6.75) / 1.15)
                    let arcLift = CGFloat(sin(u * .pi) * 7.8)
                    let basePt = lerpPoint(CGPoint(x: holeCenterX, y: holeCenterY), bootDanglePt, CGFloat(u))
                    bootCenter = CGPoint(x: basePt.x, y: basePt.y - arcLift)
                    drawSteppedLine(in: &context, from: rodTip, to: bootCenter, color: lineColor)

                    let dropColor = isDark ? Color(hex: 0x82F7FF).opacity(max(0, 1.0 - u)) : Color(hex: 0x38BDF8).opacity(max(0, 1.0 - u))
                    fillFinePixel(in: &context, x: snapToRetina(holeCenterX - 5.5 * CGFloat(u)), y: snapToRetina(holeCenterY - 6.5 * CGFloat(sin(u * .pi))), width: 1.5, height: 1.5, color: dropColor)
                    fillFinePixel(in: &context, x: snapToRetina(holeCenterX + 6.5 * CGFloat(u)), y: snapToRetina(holeCenterY - 5.5 * CGFloat(sin(u * .pi))), width: 1.5, height: 1.5, color: dropColor)
                } else if localT < 9.3 {
                    let sway = CGFloat(sin((localT - 7.9) * 5.2) * 1.5)
                    bootCenter = CGPoint(x: bootDanglePt.x + sway, y: bootDanglePt.y)
                    drawSteppedLine(in: &context, from: rodTip, to: bootCenter, color: lineColor)

                    drawEmote(
                        emoteQuestionSprite,
                        in: &context,
                        anchorX: anglerDrawX + 7.5,
                        anchorTopY: anglerY,
                        maxWidth: w,
                        phase: localT - 7.9,
                        isDark: isDark
                    )
                } else {
                    let u = clamp01((localT - 9.3) / 0.8)
                    let target = CGPoint(x: bootRestX + 5.0, y: bootRestY + 5.0)
                    let basePt = lerpPoint(bootDanglePt, target, CGFloat(u))
                    bootCenter = CGPoint(x: basePt.x, y: basePt.y - CGFloat(sin(u * .pi) * 10.5))
                }

                let bx = snapToRetina(bootCenter.x - CGFloat(oldBootSprite.width) * px * 0.5)
                let by = snapToRetina(bootCenter.y - CGFloat(oldBootSprite.height) * px * 0.5)
                drawSprite(oldBootSprite, in: &context, originX: bx, originY: by, maxWidth: w, flipX: false, isDark: isDark)
            }

            // --- Act 2->3: Re-cast (10.1..11.5s), Hard Bite `!` (11.5..12.4s) & Tug-of-War (12.4..14.3s) ---
            if localT >= 10.1 && localT < 14.3 {
                let recastProgress = easeOutCubic(clamp01((localT - 10.1) / 0.45))
                let bobDip: CGFloat
                if isTugOfWar {
                    bobDip = CGFloat(2.2 + sin((localT - 12.4) * 36.0) * 1.4)
                } else if isBigBite {
                    bobDip = CGFloat(2.4 + sin((localT - 11.5) * 40.0) * 1.4)
                } else {
                    bobDip = CGFloat(sin(localT * 4.5) * 0.7)
                }
                let waterPt = CGPoint(x: holeCenterX, y: snapToRetina(holeCenterY - 0.5 + bobDip))
                let lineEnd = lerpPoint(rodTip, waterPt, CGFloat(recastProgress))

                if isTugOfWar {
                    let midPt = CGPoint(
                        x: (rodTip.x + lineEnd.x) * 0.5 + CGFloat(sin((localT - 12.4) * 32.0) * 1.3),
                        y: (rodTip.y + lineEnd.y) * 0.5 + 3.2
                    )
                    drawSteppedLine(in: &context, from: rodTip, to: midPt, color: lineColor)
                    drawSteppedLine(in: &context, from: midPt, to: lineEnd, color: lineColor)

                    // 60fps parabolic water droplet arcs bursting from ice-hole!
                    let splashCycle = (localT - 12.4).truncatingRemainder(dividingBy: 0.45) / 0.45
                    let splashColor = isDark
                        ? Color(hex: 0x82F7FF).opacity(max(0, 1.0 - splashCycle))
                        : Color(hex: 0x38BDF8).opacity(max(0, 1.0 - splashCycle))
                    let offsets: [(CGFloat, CGFloat)] = [(-8, -6), (-4, -10), (0, -11), (4, -10), (8, -7)]
                    for (dx, dy) in offsets {
                        let dpx = snapToRetina(holeCenterX + dx * CGFloat(splashCycle))
                        let dpy = snapToRetina(holeCenterY + dy * CGFloat(sin(splashCycle * .pi)))
                        fillFinePixel(in: &context, x: dpx, y: dpy, width: 1.5, height: 1.5, color: splashColor)
                    }
                } else {
                    drawSteppedLine(in: &context, from: rodTip, to: lineEnd, color: lineColor)
                    if recastProgress > 0.8 && (!isBigBite || sin((localT - 11.5) * 32.0) > -0.1) {
                        fillFinePixel(in: &context, x: lineEnd.x - 1.0, y: lineEnd.y - 2.0, width: 2.0, height: 1.5, color: Color(hex: 0xE63950))
                        fillFinePixel(in: &context, x: lineEnd.x - 1.0, y: lineEnd.y - 0.5, width: 2.0, height: 1.0, color: Color(hex: 0xFFFFFF))
                    }
                }
            }

            if localT >= 11.5 && localT < 14.6 {
                drawEmote(
                    emoteExclaimUrgent,
                    in: &context,
                    anchorX: anglerDrawX + 7.5,
                    anchorTopY: anglerY,
                    maxWidth: w,
                    phase: localT - 11.5,
                    isDark: isDark
                )
            }

            // --- Act 3 Climax: Gleaming 16×9 Silver-Cyan Trout Leaping into the Bucket (14.3..15.9s) ---
            if isFishLeaping {
                let lp = clamp01((localT - 14.3) / 1.60)
                let startPt = CGPoint(x: holeCenterX, y: holeCenterY - 1.0)
                let endPt = CGPoint(x: groundedBucketX + 4.5, y: iceBaseY - 8.0)
                let fishX = snapToRetina(startPt.x + (endPt.x - startPt.x) * CGFloat(lp))
                let arcLift = CGFloat(sin(lp * .pi) * 15.0)
                let fishY = snapToRetina(startPt.y + (endPt.y - startPt.y) * CGFloat(lp) - arcLift)

                drawSteppedLine(
                    in: &context,
                    from: rodTip,
                    to: CGPoint(x: fishX + 1.5, y: fishY + 1.5),
                    color: lineColor
                )

                if lp < 0.74 {
                    let dropPhase = lp / 0.74
                    let dropColor = isDark
                        ? Color(hex: 0x82F7FF).opacity(max(0, 1.0 - dropPhase))
                        : Color(hex: 0x38BDF8).opacity(max(0, 1.0 - dropPhase))
                    let offsets: [(CGFloat, CGFloat)] = [(-10, -7), (-6, -11), (-2, -13), (3, -12), (7, -10), (10, -7)]
                    for (dx, dy) in offsets {
                        let dpx = snapToRetina(holeCenterX + dx * CGFloat(dropPhase))
                        let dpy = snapToRetina(holeCenterY + dy * CGFloat(sin(dropPhase * .pi)))
                        fillFinePixel(in: &context, x: dpx, y: dpy, width: 1.5, height: 1.5, color: dropColor)
                    }
                }

                let fishSprite = leapingFishFrames[fishWiggleTick]
                let fx = snapToRetina(fishX - CGFloat(fishSprite.width) * px * 0.5)
                let fy = snapToRetina(fishY - CGFloat(fishSprite.height) * px * 0.5)
                drawSprite(fishSprite, in: &context, originX: fx, originY: fy, maxWidth: w, flipX: false, isDark: isDark)
            }

            if localT >= 15.85 && localT < 16.55 {
                drawSparkleBurst(
                    in: &context,
                    centerX: groundedBucketX + 4.5,
                    centerY: iceBaseY - 8.5,
                    progress: (localT - 15.85) / 0.70,
                    radius: 12.5,
                    primary: Color(hex: 0x82F7FF),
                    secondary: Color(hex: 0xFFFFFF)
                )
            }

            if isCelebrating {
                drawEmote(
                    localT < 17.25 ? emoteStarSprite : emoteHeartSprite,
                    in: &context,
                    anchorX: anglerDrawX + 7.5,
                    anchorTopY: anglerY,
                    maxWidth: w,
                    phase: localT - 16.5,
                    isDark: isDark
                )
            }
        } else {
            // 合 (18.0..20.95s): Angler shoulders rod & fish-filled bucket and strolls merrily OUT right!
            let p = easeInCubic(clamp01((localT - 18.0) / 2.9))
            let x = snapToRetina(stopX + (w + margin - stopX) * CGFloat(p))
            let sprite = anglerWalkFishFrames[walkTick]
            let drawY = snapToRetina(iceBaseY - CGFloat(sprite.height) * px)
            drawBootFootprints(in: &context, upToX: min(w - 2.0, x + 2.0), fromX: max(stopX, x - 34.0), baselineY: iceBaseY, isDark: isDark)
            drawContactShadow(in: &context, centerX: x + 8.5, baselineY: iceBaseY, radiusX: 8.5, isDark: isDark)
            drawIceReflection(sprite, in: &context, originX: x, baselineY: iceBaseY, hopHeight: 0, maxWidth: w, flipX: false, isDark: isDark)
            drawSprite(sprite, in: &context, originX: x, originY: drawY, maxWidth: w, flipX: false, isDark: isDark)
            if localT < 19.6 {
                drawEmote(
                    emoteMusicSprite,
                    in: &context,
                    anchorX: x + 8.0,
                    anchorTopY: drawY,
                    maxWidth: w,
                    phase: localT - 18.0,
                    isDark: isDark
                )
            }
        }
    }

    private static func drawPixelIceHole(
        in context: inout GraphicsContext,
        centerX: CGFloat,
        centerY: CGFloat,
        alpha: Double,
        localT: Double,
        isDark: Bool
    ) {
        let rimColor = (isDark ? Color(hex: 0xB8E6FF) : Color(hex: 0xFFFFFF)).opacity(0.62 * alpha)
        let waterOuter = (isDark ? Color(hex: 0x0A2440) : Color(hex: 0x255B8A)).opacity(0.76 * alpha)
        let waterCore = (isDark ? Color(hex: 0x051529) : Color(hex: 0x133B61)).opacity(0.86 * alpha)

        fillFinePixel(in: &context, x: centerX - 9.0, y: centerY - 2.5, width: 18.0, height: 5.0, color: rimColor)
        fillFinePixel(in: &context, x: centerX - 11.0, y: centerY - 1.5, width: 22.0, height: 3.0, color: rimColor)

        fillFinePixel(in: &context, x: centerX - 8.0, y: centerY - 2.0, width: 16.0, height: 4.0, color: waterOuter)
        fillFinePixel(in: &context, x: centerX - 9.5, y: centerY - 1.0, width: 19.0, height: 2.0, color: waterOuter)
        fillFinePixel(in: &context, x: centerX - 6.5, y: centerY - 1.0, width: 13.0, height: 2.0, color: waterCore)

        let rippleOffset = CGFloat(sin(localT * 5.0) * 2.0)
        let glintColor = Color(hex: 0x82F7FF).opacity(0.65 * alpha)
        fillFinePixel(in: &context, x: snapToRetina(centerX - 3.5 + rippleOffset), y: centerY - 0.5, width: 3.0, height: 1.0, color: glintColor)
    }

    private static func drawBootFootprints(
        in context: inout GraphicsContext,
        upToX: CGFloat,
        fromX: CGFloat,
        baselineY: CGFloat,
        isDark: Bool
    ) {
        guard upToX > fromX + 4.0 else { return }
        let printColor = isDark
            ? Color(hex: 0x9CD6F7).opacity(0.24)
            : Color(hex: 0x6B9AC4).opacity(0.28)
        var x = fromX
        var step = 0
        while x < upToX {
            let py = snapToRetina(baselineY - (step % 2 == 0 ? 0.5 : -0.5))
            fillFinePixel(in: &context, x: snapToRetina(x), y: py, width: 2.0, height: 1.0, color: printColor)
            x += 5.5
            step += 1
        }
    }
}

import CoreGraphics
import Foundation

extension PixelWinterDioramaRenderer {
    // MARK: Scene 0 — Hockey Comeback Story (`hockey`, 0–22s)

    struct HockeySkaterPose {
        let x: CGFloat
        let y: CGFloat
        let hop: CGFloat
        let speed: Double
        let flipX: Bool
        let active: Bool
    }

    static func hockeyIndigoPose(at t: Double, width: CGFloat, iceBaseY: CGFloat) -> HockeySkaterPose {
        let margin: CGFloat = 30.0
        guard t >= 0.0 && t <= 20.85 else {
            return HockeySkaterPose(x: t < 0 ? -margin : width + margin, y: iceBaseY - 3.2, hop: 0, speed: 0, flipX: false, active: false)
        }
        let x: CGFloat
        let y: CGFloat
        var hop: CGFloat = 0
        var speed: Double = 0.75
        var flipX = false

        if t < 3.4 {
            let u = easeOutCubic(t / 3.4)
            x = -margin + (width * 0.26 + margin) * CGFloat(u)
            y = iceBaseY - 3.4 + CGFloat(sin(u * 2.0 * .pi) * 1.5)
            speed = 1.0 - 0.55 * u
        } else if t < 4.5 {
            let u = easeInOutCubic((t - 3.4) / 1.1)
            x = lerpCG(width * 0.26, width * 0.30, u)
            y = iceBaseY - 3.2 + CGFloat(sin(u * .pi) * 0.7)
            speed = 0.35
        } else if t < 6.2 {
            let u = easeInOutCubic((t - 4.5) / 1.7)
            x = lerpCG(width * 0.30, width * 0.37, u)
            y = iceBaseY - 3.2 - CGFloat(sin(u * .pi) * 1.3)
            speed = 0.55
        } else if t < 9.0 {
            let u = easeInOutCubic((t - 6.2) / 2.8)
            x = lerpCG(width * 0.37, width * 0.66, u)
            y = iceBaseY - 2.8 + CGFloat(sin(u * 2.0 * .pi) * 1.7)
            flipX = t >= 8.45
            speed = 0.95
        } else if t < 10.5 {
            let u = easeOutCubic((t - 9.0) / 1.5)
            x = lerpCG(width * 0.66, width * 0.64, u)
            y = iceBaseY - 2.2
            flipX = true
            speed = 0.2
        } else if t < 12.4 {
            let u = easeInOutCubic((t - 10.5) / 1.9)
            x = lerpCG(width * 0.64, width * 0.23, u)
            y = iceBaseY - 2.2 - CGFloat(sin(u * .pi) * 2.6)
            flipX = t < 12.15
            speed = 1.15
        } else if t < 13.7 {
            let u = easeInOutCubic((t - 12.4) / 1.3)
            x = lerpCG(width * 0.23, width * 0.34, u)
            y = iceBaseY - 2.4
            flipX = false
            speed = 0.85
        } else if t < 16.0 {
            let u = easeInOutCubic((t - 13.7) / 2.3)
            x = lerpCG(width * 0.34, width * 0.45, u)
            y = iceBaseY - 3.0
            speed = 0.45
            if t >= 14.0 && t < 15.8 {
                hop = CGFloat(dampedHop((t - 14.0) / 0.9, height: 3.6))
            }
        } else if t < 17.6 {
            let u = easeInOutCubic((t - 16.0) / 1.6)
            x = lerpCG(width * 0.45, width * 0.49, u)
            y = iceBaseY - 3.2
            speed = 0.35
            hop = CGFloat(dampedHop((t - 16.0) / 0.8, height: 3.4))
        } else {
            let u = easeInCubic((t - 17.6) / 3.2)
            x = lerpCG(width * 0.49, width + margin, u)
            y = iceBaseY - 3.2 + CGFloat(sin(u * 2.0 * .pi) * 1.4)
            speed = 0.4 + 0.9 * u
        }
        return HockeySkaterPose(x: x, y: y, hop: hop, speed: speed, flipX: flipX, active: true)
    }

    static func hockeyCrimsonPose(at t: Double, width: CGFloat, iceBaseY: CGFloat) -> HockeySkaterPose {
        let margin: CGFloat = 30.0
        guard t >= 0.45 && t <= 20.95 else {
            return HockeySkaterPose(x: t < 0.45 ? -margin : width + margin, y: iceBaseY - 1.0, hop: 0, speed: 0, flipX: false, active: false)
        }
        let x: CGFloat
        let y: CGFloat
        var hop: CGFloat = 0
        var speed: Double = 0.75
        var flipX = false

        if t < 3.9 {
            let u = easeOutCubic((t - 0.45) / 3.45)
            x = -margin + (width * 0.56 + margin) * CGFloat(u)
            y = iceBaseY - 1.0 - CGFloat(sin(u * 2.0 * .pi) * 1.3)
            flipX = t >= 3.65
            speed = 1.0 - 0.55 * u
        } else if t < 6.2 {
            let u = easeInOutCubic((t - 3.9) / 2.3)
            x = lerpCG(width * 0.56, width * 0.54, u)
            y = iceBaseY - 1.2 + CGFloat(sin(u * .pi) * 0.8)
            flipX = true
            speed = 0.25
        } else if t < 8.4 {
            let u = easeInOutCubic((t - 6.2) / 2.2)
            let dekeOffset = CGFloat(sin(u * 2.0 * .pi) * -14.0)
            x = lerpCG(width * 0.54, width * 0.47, u) + dekeOffset
            y = iceBaseY - 1.4 + CGFloat(sin(u * 3.0 * .pi) * 1.9)
            flipX = t < 7.35
            speed = 1.0
        } else if t < 9.5 {
            let u = easeInOutCubic((t - 8.4) / 1.1)
            x = lerpCG(width * 0.47, width * 0.51, u)
            y = iceBaseY - 1.6
            flipX = false
            speed = 0.65
        } else if t < 10.6 {
            let u = easeOutCubic((t - 9.5) / 1.1)
            x = lerpCG(width * 0.51, width * 0.48, u)
            y = iceBaseY - 1.4
            flipX = false
            speed = 0.15
        } else if t < 12.6 {
            let u = easeInOutCubic((t - 10.6) / 2.0)
            x = lerpCG(width * 0.48, width * 0.37, u)
            y = iceBaseY - 1.0 + CGFloat(sin(u * .pi) * 1.2)
            flipX = t < 12.3
            speed = 0.9
        } else if t < 14.5 {
            let u = easeInOutCubic((t - 12.6) / 1.9)
            x = lerpCG(width * 0.37, width * 0.57, u)
            y = iceBaseY - 1.1
            flipX = false
            speed = 0.85
        } else if t < 16.0 {
            let u = easeInOutCubic((t - 14.5) / 1.5)
            x = lerpCG(width * 0.57, width * 0.60, u)
            y = iceBaseY - 1.2
            flipX = false
            speed = 0.35
        } else if t < 17.6 {
            let u = easeInOutCubic((t - 16.0) / 1.6)
            x = lerpCG(width * 0.60, width * 0.63, u)
            y = iceBaseY - 1.2
            speed = 0.35
            hop = CGFloat(dampedHop((t - 16.0) / 0.8, height: 3.4))
        } else {
            let u = easeInCubic((t - 17.6) / 3.3)
            x = lerpCG(width * 0.63, width + margin, u)
            y = iceBaseY - 1.2 - CGFloat(sin(u * 2.0 * .pi) * 1.3)
            speed = 0.4 + 0.9 * u
        }
        return HockeySkaterPose(x: x, y: y, hop: hop, speed: speed, flipX: flipX, active: true)
    }

    // MARK: Scene 1 — Alpine Skiing Tumble & Recovery Story (`skiing`, 0–22s)

    struct SkierStoryPose {
        let x: CGFloat
        let groundY: CGFloat
        let hopHeight: CGFloat
        let speed: Double
        let flipX: Bool
        let frame: Int
        let carving: Bool
        let tumbled: Bool
        let active: Bool
    }

    static func skierStoryPose(at t: Double, width: CGFloat, iceBaseY: CGFloat) -> SkierStoryPose {
        let margin: CGFloat = 32.0
        guard t >= 0.0 && t <= 20.85 else {
            return SkierStoryPose(x: t < 0 ? -margin : width + margin, groundY: iceBaseY - 2.0, hopHeight: 0, speed: 0, flipX: false, frame: 0, carving: false, tumbled: false, active: false)
        }

        let rampX = snapToRetina(min(max(width * 0.37, 82.0), width - 118.0))
        let rampLipX = rampX + CGFloat(skiRampSprite.width) * px - 10.0
        let landX = min(width - 54.0, rampLipX + 54.0)
        let tumbleX = landX + 9.0
        let baseY = iceBaseY - 2.0

        if t < 4.5 {
            // 起: Silky 6-frame S-turn carving entry from left edge
            let u = clamp01(t / 4.5)
            let x = -margin + (rampX - 22.0 + margin) * CGFloat(u)
            let gy = baseY + CGFloat(sin(u * 4.0 * .pi) * 2.4)
            let frame = Int(floor(t * 10.0)) % 6
            return SkierStoryPose(x: x, groundY: gy, hopHeight: 0, speed: 0.95, flipX: false, frame: frame, carving: true, tumbled: false, active: true)
        } else if t < 6.6 {
            // 承: Crouch into rhythmic 2-frame aerodynamic speed tuck approaching ramp!
            let u = easeInOutCubic((t - 4.5) / 2.1)
            let x = lerpCG(rampX - 22.0, rampX - 5.0, u)
            let gy = baseY + CGFloat(sin(u * .pi) * 0.7)
            let tuckFrame = 6 + (Int(floor((t - 4.5) * 6.0)) % 2)
            return SkierStoryPose(x: x, groundY: gy, hopHeight: 0, speed: 1.15, flipX: false, frame: tuckFrame, carving: true, tumbled: false, active: true)
        } else if t < 7.45 {
            // 承: Climbing smoothly up the curved snow ramp lip!
            let u = clamp01((t - 6.6) / 0.85)
            let x = lerpCG(rampX - 5.0, rampLipX, u)
            let lift = CGFloat(pow(u, 1.2) * 8.5)
            return SkierStoryPose(x: x, groundY: baseY, hopHeight: lift, speed: 1.25, flipX: false, frame: 6, carving: false, tumbled: false, active: true)
        } else if t < 9.85 {
            // 承: Acrobatic mid-air grab spin!
            let u = clamp01((t - 7.45) / 2.40)
            let x = lerpCG(rampLipX, landX, u)
            let hop = CGFloat(8.5 * (1.0 - u) + 10.5 * sin(u * .pi))
            let cappedHop = min(hop, 11.5)
            let isGrab = u >= 0.20 && u <= 0.78
            let isSpinFlip = u >= 0.38 && u <= 0.58
            return SkierStoryPose(x: x, groundY: baseY, hopHeight: cappedHop, speed: 1.35, flipX: isSpinFlip, frame: isGrab ? 9 : 8, carving: false, tumbled: false, active: true)
        } else if t < 10.55 {
            // 转: Squash-on-landing compression → comic tumble into snow puff!
            let u = easeOutCubic((t - 9.85) / 0.70)
            let x = lerpCG(landX, tumbleX, u)
            let isLandSquash = u < 0.28
            return SkierStoryPose(x: x, groundY: baseY, hopHeight: 0, speed: isLandSquash ? 0.6 : 0.1, flipX: false, frame: isLandSquash ? 10 : 11, carving: false, tumbled: !isLandSquash, active: true)
        } else if t < 12.4 {
            // 转: Adorable comic snow tumble pause (dizzy `?` & orbiting stars!)
            return SkierStoryPose(x: tumbleX, groundY: baseY, hopHeight: 0, speed: 0.05, flipX: false, frame: 11, carving: false, tumbled: true, active: true)
        } else if t < 13.7 {
            // 转: Energetic snow shake-off!
            let shake = CGFloat(sin((t - 12.4) * 32.0) * 1.25)
            return SkierStoryPose(x: tumbleX + shake, groundY: baseY, hopHeight: 0, speed: 0.3, flipX: false, frame: 12, carving: false, tumbled: false, active: true)
        } else if t < 15.5 {
            // 转: Anticipation crouch → spring back onto skis → cushioned squash landing!
            let u = clamp01((t - 13.7) / 1.8)
            let springHop: CGFloat
            let frame: Int
            if u < 0.12 {
                springHop = 0
                frame = 10 // anticipation crouch
            } else if u < 0.44 {
                let hp = (u - 0.12) / 0.32
                springHop = CGFloat(sin(hp * .pi) * 5.6)
                frame = 8 // stretch air pose
            } else if u < 0.64 {
                springHop = 0
                frame = 10 // cushioned squash landing
            } else {
                springHop = 0
                frame = 0
            }
            return SkierStoryPose(x: tumbleX, groundY: baseY, hopHeight: springHop, speed: 0.35, flipX: false, frame: frame, carving: false, tumbled: false, active: true)
        } else {
            // 合: Triumphant high-speed final carve & cheerful wave OUT right edge!
            let u = easeInCubic((t - 15.5) / 5.3)
            let x = lerpCG(tumbleX, width + margin, u)
            let gy = baseY + CGFloat(sin(u * 4.5 * .pi) * 2.6)
            let isWaving = t >= 16.2 && t <= 18.8
            let frame = isWaving ? 13 : (Int(floor(t * 11.0)) % 6)
            return SkierStoryPose(x: x, groundY: gy, hopHeight: 0, speed: 0.6 + 0.9 * u, flipX: false, frame: frame, carving: true, tumbled: false, active: true)
        }
    }
}

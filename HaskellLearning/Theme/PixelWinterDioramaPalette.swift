import Foundation
import SwiftUI

extension PixelWinterDioramaRenderer {
    /// Gold pixel `!` surprise/excitement emote (7×9).
    static let emoteExclaimGold: PixelSprite = .compile([
        "..zzz..",
        ".zYGWz.",
        ".zGGgz.",
        ".zGGgz.",
        ".zGggz.",
        "..zzz..",
        ".zYGWz.",
        ".zGggz.",
        "..zzz..",
    ])

    /// Urgent crimson-gold pixel `!` emote (7×9).
    static let emoteExclaimUrgent: PixelSprite = .compile([
        "..vvv..",
        ".vWRRv.",
        ".vRRmv.",
        ".vRrmv.",
        ".vrmmv.",
        "..vvv..",
        ".vYGWv.",
        ".vGggv.",
        "..vvv..",
    ])

    /// Comic gold pixel `?` emote (9×10).
    static let emoteQuestionSprite: PixelSprite = .compile([
        "..zzzzz..",
        ".zYGGGGz.",
        "zYGzzWGGz",
        "zgz..zGgz",
        ".z..zGGz.",
        "...zGgz..",
        "...zzzz..",
        "...zYGz..",
        "...zGgz..",
        "...zzzz..",
    ])

    /// Radiant golden pixel `★` celebration emote (9×8).
    static let emoteStarSprite: PixelSprite = .compile([
        "...zzz...",
        "...zYz...",
        ".zzYGYzz.",
        "zYWGGGGGz",
        ".zGGGGgz.",
        ".zGGgGGz.",
        "zGGz.zGgz",
        "zzz...zzz",
    ])

    /// Warm rose-pink pixel `♥` heart emote (9×9).
    static let emoteHeartSprite: PixelSprite = .compile([
        ".vvv.vvv.",
        "vHHHvHHHv",
        "vWHHHHHhv",
        "vHHHHHHhv",
        "vHHHHHhhv",
        ".vHHHhhv.",
        "..vHhhv..",
        "...vhv...",
        "....v....",
    ])

    /// Cheerful cyan pixel `♪` musical note emote (9×8).
    static let emoteMusicSprite: PixelSprite = .compile([
        "....eeeee",
        "...eWCCCe",
        "...eCeCCe",
        "...eCeeee",
        "..eCCe...",
        ".eWCCce..",
        ".eCCcce..",
        "..eeee...",
    ])

    /// Patient animated `...` waiting dots (13×4, 3 pulsing frames).
    static let emoteDotsFrames: [PixelSprite] = [
        // Frame 0
        .compile([
            ".kkk.........",
            "kWIk.........",
            "kIwk.........",
            ".kkk.........",
        ]),
        // Frame 1
        .compile([
            ".kkk.kkk.....",
            "kWIkkWIk.....",
            "kIwkkIwk.....",
            ".kkk.kkk.....",
        ]),
        // Frame 2
        .compile([
            ".kkk.kkk.kkk.",
            "kWIkkWIkkWIk.",
            "kIwkkIwkkIwk.",
            ".kkk.kkk.kkk.",
        ]),
    ]

    /// Delicate 1px corner frost crystal dendrite patterns (drawn at `finePx = 1.0pt`, Figure 1 signature).
    static let cornerFrostLarge: PixelSprite = .compile([
        "................FFfFfF",
        ".............f..F.fFF.",
        "...........f.F.f.FFf..",
        "........f.F.f..FFf..f.",
        ".......F.f..fFF...fF..",
        ".....f..f.FFf...fF....",
        "....f..fFF..f.fF......",
        "..f..fFf...F.F........",
        "....f.....f...........",
        "..f...................",
    ])

    static let cornerFrostSmall: PixelSprite = .compile([
        "FFfFf...",
        "FfF..f..",
        "f..f....",
        "F.f.....",
        "f.......",
    ])

    /// 14 deterministic gentle drifting snow/frost motes (2 parallax depths).
    static let snowflakeSeeds: [SnowflakeSeed] = [
        SnowflakeSeed(xPhase: 0.04, yPhase: 0.14, speedY: 3.2, driftX: 2.1, isForeground: true),
        SnowflakeSeed(xPhase: 0.11, yPhase: 0.72, speedY: 2.0, driftX: 1.2, isForeground: false),
        SnowflakeSeed(xPhase: 0.19, yPhase: 0.36, speedY: 3.5, driftX: 2.4, isForeground: true),
        SnowflakeSeed(xPhase: 0.27, yPhase: 0.84, speedY: 2.1, driftX: 1.3, isForeground: false),
        SnowflakeSeed(xPhase: 0.35, yPhase: 0.22, speedY: 3.0, driftX: 2.0, isForeground: true),
        SnowflakeSeed(xPhase: 0.43, yPhase: 0.58, speedY: 1.9, driftX: 1.1, isForeground: false),
        SnowflakeSeed(xPhase: 0.51, yPhase: 0.10, speedY: 3.4, driftX: 2.3, isForeground: true),
        SnowflakeSeed(xPhase: 0.59, yPhase: 0.76, speedY: 2.2, driftX: 1.4, isForeground: false),
        SnowflakeSeed(xPhase: 0.67, yPhase: 0.42, speedY: 3.1, driftX: 2.1, isForeground: true),
        SnowflakeSeed(xPhase: 0.75, yPhase: 0.90, speedY: 2.0, driftX: 1.2, isForeground: false),
        SnowflakeSeed(xPhase: 0.83, yPhase: 0.28, speedY: 2.9, driftX: 1.9, isForeground: true),
        SnowflakeSeed(xPhase: 0.90, yPhase: 0.64, speedY: 2.1, driftX: 1.3, isForeground: false),
        SnowflakeSeed(xPhase: 0.47, yPhase: 0.31, speedY: 2.6, driftX: 1.7, isForeground: false),
        SnowflakeSeed(xPhase: 0.79, yPhase: 0.50, speedY: 3.3, driftX: 2.2, isForeground: true),
    ]

    // MARK: 46-Tone Hue-Shifted Winter Palette with Selective Outlines (Sel-Out)

    static func resolveColorHex(_ key: UInt8, isDark: Bool) -> UInt32? {
        switch key {
        // Selective Hue-Shifted Outlines (zero harsh pure-black #000000!)
        case UInt8(ascii: "k"):
            return isDark ? 0x141C34 : 0x1A2540
        case UInt8(ascii: "v"):
            return isDark ? 0x2C1220 : 0x381728
        case UInt8(ascii: "e"):
            return isDark ? 0x102A30 : 0x14363D
        case UInt8(ascii: "z"):
            return isDark ? 0x2A1D16 : 0x36251C
        case UInt8(ascii: "K"):
            return isDark ? 0x162036 : 0x1D2942

        // 4-Tone Snow & Sunlit White Ramp
        case UInt8(ascii: "W"):
            return 0xFFFFFF
        case UInt8(ascii: "I"):
            return isDark ? 0xECF6FF : 0xF2F9FF
        case UInt8(ascii: "w"):
            return isDark ? 0xB8DCFA : 0xA3CCEE
        case UInt8(ascii: "x"):
            return isDark ? 0x78A8D6 : 0x6E9CC7

        // Warm Skin & Rosy Winter Cheek Ramp
        case UInt8(ascii: "S"):
            return 0xFFE1C4
        case UInt8(ascii: "s"):
            return 0xDFA17A
        case UInt8(ascii: "p"):
            return 0xF6949C

        // 4-Tone Indigo / Periwinkle Ramp
        case UInt8(ascii: "B"):
            return 0x95A4FF
        case UInt8(ascii: "b"):
            return 0x5D6CF2
        case UInt8(ascii: "n"):
            return 0x353FA6
        case UInt8(ascii: "N"):
            return 0x212B66

        // 4-Tone Crimson / Berry Red Ramp
        case UInt8(ascii: "R"):
            return 0xFF6B7B
        case UInt8(ascii: "r"):
            return 0xE63950
        case UInt8(ascii: "m"):
            return 0x9E1B36
        case UInt8(ascii: "d"):
            return isDark ? 0x3A2438 : 0x462D44

        // 3-Tone Alpine Teal / Jade Ramp
        case UInt8(ascii: "T"):
            return isDark ? 0x6FF2E6 : 0x4CD4C8
        case UInt8(ascii: "t"):
            return isDark ? 0x22BFB4 : 0x159A92
        case UInt8(ascii: "j"):
            return isDark ? 0x0F7A7D : 0x0C6066

        // 5-Tone Warm Ochre / Gold / Carrot Ramp
        case UInt8(ascii: "Y"):
            return 0xFFF099
        case UInt8(ascii: "G"):
            return 0xFFC845
        case UInt8(ascii: "g"):
            return 0xD98B26
        case UInt8(ascii: "o"):
            return 0xFF7828
        case UInt8(ascii: "O"):
            return 0xCC4B14

        // Cozy Cream Fur & Warm Wood / Leather Ramp
        case UInt8(ascii: "F"):
            return 0xFFF5E6
        case UInt8(ascii: "f"):
            return 0xD9C2A3
        case UInt8(ascii: "U"):
            return 0xE8AE68
        case UInt8(ascii: "u"):
            return 0xB87338
        case UInt8(ascii: "y"):
            return 0x75421D

        // Glacier Cyan / Silver-Cyan Trout / Lambda Crystal Ramp
        case UInt8(ascii: "C"):
            return isDark ? 0x82F7FF : 0x38D5F0
        case UInt8(ascii: "c"):
            return isDark ? 0x2AC5E8 : 0x0EA5C6
        case UInt8(ascii: "q"):
            return isDark ? 0x186FA8 : 0x145B91
        case UInt8(ascii: "Q"):
            return isDark ? 0x5BE3FF : 0x0284C7

        // Gleaming Steel / Skate Blade / Top Hat Ramp
        case UInt8(ascii: "M"):
            return isDark ? 0xEDF7FF : 0x7A98B8
        case UInt8(ascii: "a"):
            return isDark ? 0x9AB8D4 : 0x4E6B8A
        case UInt8(ascii: "A"):
            return 0x546885
        case UInt8(ascii: "D"):
            return 0x2E3B52

        // 3-Tone Alpine Pine Ramp
        case UInt8(ascii: "P"):
            return isDark ? 0x44CF84 : 0x28A664
        case UInt8(ascii: "E"):
            return isDark ? 0x1D965B : 0x167848
        case UInt8(ascii: "L"):
            return isDark ? 0x105E3E : 0x0D4D33

        // Warm Rose-Pink Heart Emote Ramp
        case UInt8(ascii: "H"):
            return isDark ? 0xFF8EB6 : 0xF7598F
        case UInt8(ascii: "h"):
            return isDark ? 0xE0366E : 0xC22157

        default:
            return nil
        }
    }

    static func resolveColor(_ key: UInt8, isDark: Bool) -> Color {
        resolveColorHex(key, isDark: isDark).map { Color(hex: $0) } ?? .clear
    }

    /// Separate frost-crystal color resolver so `F`/`f` on corner dendrites stay delicate translucent ice.
    static func resolveFrostColor(_ key: UInt8, isDark: Bool) -> Color {
        switch key {
        case UInt8(ascii: "F"):
            return isDark ? Color(hex: 0xE4F4FF).opacity(0.46) : Color(hex: 0xFFFFFF).opacity(0.76)
        case UInt8(ascii: "f"):
            return isDark ? Color(hex: 0x9ED5FF).opacity(0.26) : Color(hex: 0xE6F4FF).opacity(0.48)
        default:
            return .clear
        }
    }
}

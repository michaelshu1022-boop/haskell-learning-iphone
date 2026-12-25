import Foundation

extension PixelWinterDioramaRenderer {
    /// Scene 2 — Angler Casting Pose (24×22, rod tip at col 22, row 6).
    static let anglerCastSprite: PixelSprite = .compile([
        "......kkk...............",
        ".....kWWIk..............",
        ".....kIIwk..............",
        "....eTTTtje.............",
        "...etTttttje............",
        "..zFFFFFFffz.........zz.",
        "..zFfSSSSKSz.......zzUUz",
        "..zffSSSpKsz.....zzUUzz.",
        "...zfzsSSsz....zzUuuz...",
        "....zzzzzz...zzUuuzz....",
        "....zFFFffzzzUuuzz......",
        "...vRRrrFmmUuuzz........",
        "...vRRrrfmmuzz..........",
        "..vRRRrrFmmz............",
        "..vRRRrrfmmv............",
        "..zFFFFFfffz............",
        "...zzzNznNz.............",
        "....kNk.knNk............",
        "...zfNkzFFFz............",
        "...zyyyzuUuuz...........",
        "...zuuuuyyyyz...........",
        "....zzzzzzzz............",
    ])

    /// Scene 2 — Angler Reeling / Arched Rod Pose (24×22, rod tip at col 20, row 2).
    static let anglerReelSprite: PixelSprite = .compile([
        ".....kkk................",
        "....kWWIk...........z...",
        "....kIIwk..........zUz..",
        "...eTTTtje.......zzUz...",
        "..etTttttje.....zUUz....",
        ".zFFFFFFffz....zUuz.....",
        ".zFfSSSSKSz...zUuz......",
        ".zffSSSpKsz.zzUuz.......",
        "..zfzsSSsz.zUuuz........",
        "...zzzzzz.zUuzz.........",
        "...zFFFffzUuz...........",
        "..vRRrrFmmuz............",
        "..vRRrrfmmz.............",
        ".vRRRrrFmmv.............",
        ".vRRRrrfmmv.............",
        ".zFFFFFfffz.............",
        "..zzzNzznNk.............",
        "...zkNk.knNk............",
        "..zfNk.zFFFz............",
        "..zyyyzzuUuuz...........",
        "..zuuuuzyyyyz...........",
        "...zzzz.zzzz............",
    ])

    /// Scene 2 — Angler Dramatic Tug-of-War Pose (24×22, bent rod tip at col 20, row 4).
    static let anglerTugHardSprite: PixelSprite = .compile([
        "....kkk.................",
        "...kWWIk.......zzz......",
        "...kIIwk.....zzUUuzz....",
        "..eTTTtje...zUUzzzuuz...",
        ".etTttttje.zUzz...zzuz..",
        "zFFFFFFffz.zUz......z...",
        "zFfSSSSKSzzUz...........",
        "zffSSSpKszzUz...........",
        ".zfzsSSszzUz............",
        "..zzzzzz.zUz............",
        "..zFFFffzUz.............",
        ".vRRrrFmmz..............",
        ".vRRrrfmmv..............",
        "vRRRrrFmmv..............",
        "vRRRrrfmmv..............",
        "zFFFFFfffNk.............",
        ".zzzzNzzznNk............",
        "...zkNk.knNk............",
        "..zfNk..zFFFz...........",
        "..zyyyz.zuUuuz..........",
        "..zuuuuzzyyyyz..........",
        "...zzzz..zzzz...........",
    ])

    /// Scene 2 — Angler Anticipation Crouch Pose (24×22).
    static let anglerCrouchSprite: PixelSprite = .compile([
        "........................",
        "........................",
        "......kkk...............",
        ".....kWWIk..............",
        ".....kIIwk..............",
        "....eTTTtje.............",
        "...etTttttje.......z....",
        "..zFFFFFFffz.....zzUz...",
        "..zFfSSSSKSz....zUUz....",
        "..zffSSSpKsz...zUzz.....",
        "...zfzsSSsz..zzUz.......",
        "....zzzzzz..zUUz........",
        "....zFFFffzzUzz.........",
        "...vRRrrFmmUz...........",
        "...vRRrrfmmz............",
        "..vRRRrrFmmv............",
        "..zFFFFFfffz............",
        "...zzNzzznNk............",
        "...zfNkzFFFz............",
        "...zyyyzuUuuz...........",
        "...zuuuuyyyyz...........",
        "....zzzzzzzz............",
    ])

    /// Scene 2 — Angler Joyful Celebration Hop Pose (24×22).
    static let anglerJoyHopSprite: PixelSprite = .compile([
        ".....kWWIk........z.....",
        ".....kIIwk.......zUz....",
        "....eTTTtje.....zUz.....",
        "...etTttttje...zUz......",
        "..zFFFFFFffz..zUuz......",
        "..zFfSSSSKSz..zuz.......",
        "..zffSSSpKsz.zuz........",
        "...zfzsSSsz.zUuz........",
        "....zzzzzz.zUuz.........",
        "....zFFFffzUuz..........",
        "...vRRrrFmmuz...........",
        "...vRRrrfmmz............",
        "..vRRRrrFmmv............",
        "..vRRRrrfmmv............",
        "..zFFFFFfffz............",
        "...zzzNznNz.............",
        ".....kNknNk.............",
        "....kNk.knNk............",
        "...zfNkzFFFz............",
        "...zyyyzuUuuz...........",
        "...zuuuuyyyyz...........",
        "....zzzzzzzz............",
    ])

    /// Scene 2 — Strapped Wooden Bucket (Empty, 9×9).
    static let bucketEmptySprite: PixelSprite = .compile([
        ".........",
        "...kkk...",
        ".zkMMMkz.",
        "zUUUuuyyz",
        "kMMMaaaak",
        "zUUUuuyyz",
        ".zMMaaaz.",
        ".zUUuuyz.",
        "..zzzzz..",
    ])

    /// Scene 2 — Strapped Wooden Bucket with Wiggling Silver-Cyan Trout Tail (9×12, 4 frames).
    static let bucketFishFrames: [PixelSprite] = [
        // Frame 0
        .compile([
            "..e..ee..",
            ".eCeecCe.",
            "..eWCce..",
            "..kWcce..",
            "..kqCqk..",
            ".zkMMMkz.",
            "zUUUuuyyz",
            "kMMMaaaak",
            "zUUUuuyyz",
            ".zMMaaaz.",
            ".zUUuuyz.",
            "..zzzzz..",
        ]),
        // Frame 1
        .compile([
            "...e..ee.",
            "..eCeecCe",
            "...eWCce.",
            "...kWcce.",
            "...kqCqk.",
            ".zkMMMkz.",
            "zUUUuuyyz",
            "kMMMaaaak",
            "zUUUuuyyz",
            ".zMMaaaz.",
            ".zUUuuyz.",
            "..zzzzz..",
        ]),
        // Frame 2
        .compile([
            "..e..ee..",
            ".eCeecCe.",
            "..eWCce..",
            "..kWcce..",
            "..kqCqk..",
            ".zkMMMkz.",
            "zUUUuuyyz",
            "kMMMaaaak",
            "zUUUuuyyz",
            ".zMMaaaz.",
            ".zUUuuyz.",
            "..zzzzz..",
        ]),
        // Frame 3
        .compile([
            ".e..ee...",
            "eCeecCe..",
            ".eWCce...",
            ".kWcce...",
            ".kqCqk...",
            ".zkMMMkz.",
            "zUUUuuyyz",
            "kMMMaaaak",
            "zUUUuuyyz",
            ".zMMaaaz.",
            ".zUUuuyz.",
            "..zzzzz..",
        ]),
    ]

    /// Scene 2 — Humorous Laced Leather Old Boot (10×10).
    static let oldBootSprite: PixelSprite = .compile([
        "....zzzz..",
        "...zUuuyz.",
        "...zFuuyz.",
        "...zUFuyz.",
        ".z.zFuuyz.",
        "zUzzUuuyz.",
        ".zUUuuuuz.",
        "zuUuuuyyz.",
        "kADDDDDDk.",
        ".kkkkkkk..",
    ])

    /// Scene 2 — Gleaming Multi-Shaded Silver-Cyan Leaping Trout (16×9, 4 wiggle frames).
    static let leapingFishFrames: [PixelSprite] = [
        // Frame 0
        .compile([
            "......eee.......",
            "....kecCcek...k.",
            "..ekqccccqqk.kWk",
            ".ecKCWWCCCcceCCe",
            "eCCWWqWWWWcqcqe.",
            ".eIIWWWWWwIkecce",
            "..kkwwIwwwk..eqk",
            "....kkkcqk....k.",
            ".......ek.......",
        ]),
        // Frame 1
        .compile([
            "......eee.....k.",
            "....kecCcek..kWk",
            "..ekqccccqqkeCCe",
            ".ecKCWWCCCcccqe.",
            "eCCWWqWWWWcqecce",
            ".eIIWWWWWwIk.eqk",
            "..kkwwIwwwk...k.",
            "....kkkcqk......",
            ".......ek.......",
        ]),
        // Frame 2
        .compile([
            "......eee.......",
            "....kecCcek...k.",
            "..ekqccccqqk.kWk",
            ".ecKCWWCCCcceCCe",
            "eCCWWqWWWWcqcqe.",
            ".eIIWWWWWwIkecce",
            "..kkwwIwwwk..eqk",
            "....kkkcqk....k.",
            ".......ek.......",
        ]),
        // Frame 3
        .compile([
            "......eee.......",
            "....kecCcek.....",
            "..ekqccccqqk..k.",
            ".ecKCWWCCCccekWk",
            "eCCWWqWWWWcqkCCe",
            ".eIIWWWWWwIkcqe.",
            "..kkwwIwwwk.ecce",
            "....kkkcqk...eqk",
            ".......ek.....k.",
        ]),
    ]
}

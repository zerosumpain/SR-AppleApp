import Foundation

// The five looks (John, 2026-12-22, shown pictures of them: "i want all of
// those suggestions with a picker. including the sites new palette reflecting
// the current landing page"). They stand before the fourteen palettes in the
// picker, and Daylight is what a phone wears until its owner chooses.
//
// - **Daylight** follows the sun: four sets of paper, light and line, one for
//   each part of the day, light and dark. Its features and its people keep one
//   colour all day, because they are read by it.
// - **Posters** is the website's front page: each section of a main page flat,
//   in a colour of its own (`SRScene.wall`), with cream or ink words on it.
// - **Ember**, **Aurora** and **Signal** are one page each, light and dark.
//
// Every value is `0xRRGGBB`. Posters' come from the site's own tokens
// (`sr-tokens.css` and `Posters.svelte` in SR-Main), its oklch mixes worked
// out. Two are deepened a little, so small type can be read on them, and say so.

enum SRLooks {
    static let daylightID = "daylight"

    static let all: [SRPalette] = [daylight(.midday), posters, ember, aurora, signal]

    // MARK: - Daylight

    private static let daylights = Dictionary(uniqueKeysWithValues: SRDayPhase.allCases.map { ($0, makeDaylight($0)) })

    /// Daylight as it is in one part of the day.
    static func daylight(_ phase: SRDayPhase) -> SRPalette { daylights[phase] ?? makeDaylight(phase) }

    /// Daylight for something that cannot follow the sun (a widget, a Live
    /// Activity, the wrist): midday on a light phone, night on a dark one.
    static let still: SRPalette = {
        let day = daylight(.midday), night = daylight(.night)
        func both(_ token: KeyPath<SRPalette, SRTone>) -> SRTone { SRTone(day[keyPath: token].light, night[keyPath: token].dark) }
        var out = day
        out.paper = both(\.paper)
        out.surface = both(\.surface)
        out.ink = both(\.ink)
        out.inkSecondary = both(\.inkSecondary)
        out.accent = both(\.accent)
        out.accentDeep = both(\.accentDeep)
        out.accentInk = both(\.accentInk)
        out.good = both(\.good)
        out.warn = both(\.warn)
        out.error = both(\.error)
        return out
    }()

    private struct Hour {
        let paper, surface, ink, inkSecondary, accent, accentDeep, accentInk, good, warn, error: SRTone
        let scene: SRScene
    }

    private static func makeDaylight(_ phase: SRDayPhase) -> SRPalette {
        let hour = hour(phase)
        return SRPalette(
            id: daylightID, name: "Daylight", blurb: "The colour of the hour, by the real sun: dawn, midday, dusk and night",
            paper: hour.paper, surface: hour.surface, ink: hour.ink, inkSecondary: hour.inkSecondary,
            accent: hour.accent, accentDeep: hour.accentDeep, accentInk: hour.accentInk,
            good: hour.good, warn: hour.warn, error: hour.error,
            hues: SRPalette.hues(0x1B1B33, [
                (.family, 0xEE6A3A, 0xFFB45E), (.health, 0x1E9E6C, 0x6FE0AC), (.steps, 0xE9801C, 0xFFC46A),
                (.trips, 0x3B74E0, 0x8BB8FF), (.tasks, 0xF0AE2A, 0xFFDD86), (.backlog, 0xD65478, 0xFFA0B4),
                (.messages, 0x13918F, 0x66DAD0), (.games, 0x8752DE, 0xC7A2FF), (.chat, 0x5566E2, 0xA2B0FF),
                (.news, 0x1A83AC, 0x6ECBEA), (.daydream, 0x9A57D2, 0xDCA8FA), (.flows, 0x465FD0, 0x90ACFF),
                (.alerts, 0xD9433F, 0xFF9A80), (.wildmind, 0x4F9438, 0xA6DA7A), (.move, 0xD0309C, 0xFF8AD8),
            ]),
            people: [0xFF4D6D, 0x9B51E0, 0xF79009, 0x12B76A, 0x2F80ED, 0x06AED4, 0xEE46BC, 0x84CC16],
            icon: "AppIcon-Daylight", iconGround: [0xFFD98F, 0xA9DAFF, 0x6FB4F8, 0x3D86E0],
            iconInk: 0x0E1C4F, iconBar: 0xFFE3A6,
            scene: hour.scene
        )
    }

    private static func hour(_ phase: SRDayPhase) -> Hour {
        switch phase {
        // First light: warm cream, a low sun, the line going from amber to blue.
        case .morning:
            return Hour(
                paper: SRTone(0xFFF6EE, 0x0F172C), surface: SRTone(0xFFFFFF, 0x1D2A4A),
                ink: SRTone(0x2A1B2E, 0xFFF6EE), inkSecondary: SRTone(0x5E4A62, 0xC9D3EC),
                accent: SRTone(0xB0430C, 0xFFB37A), accentDeep: SRTone(0x9C3A08, 0xFFB37A),
                accentInk: SRTone(0x1E5FC0, 0x9FC4FF), good: SRTone(0x0B7345, 0x6BE3A4),
                warn: SRTone(0x8A5200, 0xFFC95C), error: SRTone(0xBC1E3C, 0xFF8997),
                scene: SRScene(
                    lamp: SRPair(SRLamp(colour: 0xFFB07A, strength: 0.42, core: 0xFFF3D8, coreStrength: 0.7),
                                 SRLamp(colour: 0xFF9E6B, strength: 0.36, core: 0xFFD9A8, coreStrength: 0.16)),
                    sky: SRPair([0xFFE9D6, 0xFFF4EA, 0xFBF8F6], [0x1C2B4C, 0x121C35, 0x0B1122]),
                    house: SRPair(SRHouse(0xFFB44F, 0xF0702E, symbol: 0x3A1A0C), SRHouse(0xFFCB80, 0xFF8A5C, symbol: 0x2A1B2E)),
                    line: SRPair([0xEC7A26, 0xE2566A, 0x5B74E0, 0x12946A], [0xFFC27A, 0xFF8F84, 0x9FB2FF, 0x6FD9B4])
                )
            )
        // Clear sky over white, the house in full sun.
        case .midday:
            return Hour(
                paper: SRTone(0xEFF8FF, 0x0A1D35), surface: SRTone(0xFFFFFF, 0x14344F),
                ink: SRTone(0x0C2438, 0xF1F9FF), inkSecondary: SRTone(0x3D5B74, 0xBFD6EA),
                accent: SRTone(0x0A62AA, 0x6FD0FF), accentDeep: SRTone(0x085494, 0x6FD0FF),
                accentInk: SRTone(0x9A4B00, 0xFFD56B), good: SRTone(0x0A7045, 0x62E6A6),
                warn: SRTone(0x845000, 0xFFD06A), error: SRTone(0xBC1E3C, 0xFF93A1),
                scene: SRScene(
                    lamp: SRPair(SRLamp(colour: 0x8ED2FF, strength: 0.4, core: 0xFFF6CF, coreStrength: 0.75),
                                 SRLamp(colour: 0x55C4FF, strength: 0.3, core: 0xFFF2B8, coreStrength: 0.15)),
                    sky: SRPair([0xD8EEFF, 0xEBF6FF, 0xF7FBFE], [0x0F3354, 0x0B2340, 0x081426]),
                    house: SRPair(SRHouse(0xFFCF4A, 0xF59A1B, symbol: 0x3A2400), SRHouse(0xFFE48A, 0xFFB53D, symbol: 0x3A2400)),
                    line: SRPair([0xE8941A, 0x1F8FDC, 0x4A63E0, 0x0F9A6C], [0xFFD56B, 0x6FD0FF, 0x6E9BFF, 0x4FDCA8])
                )
            )
        // Coral light on plum.
        case .dusk:
            return Hour(
                paper: SRTone(0xFBEAE4, 0x1A1130), surface: SRTone(0xFFFFFF, 0x2E2048),
                ink: SRTone(0x2B1535, 0xFFF4EE), inkSecondary: SRTone(0x5F4569, 0xDCCBE6),
                accent: SRTone(0xA33A10, 0xFFA36B), accentDeep: SRTone(0x92330C, 0xFFA36B),
                accentInk: SRTone(0x5B3FC4, 0xC3B0FF), good: SRTone(0x0A6A3E, 0x6BE3A4),
                warn: SRTone(0x834C00, 0xFFC860), error: SRTone(0xB01A40, 0xFF7F93),
                scene: SRScene(
                    lamp: SRPair(SRLamp(colour: 0xFF9566, strength: 0.4, core: 0xFFE9C9, coreStrength: 0.65),
                                 SRLamp(colour: 0xFF7A4D, strength: 0.36, core: 0xFFC27A, coreStrength: 0.2)),
                    sky: SRPair([0xF9DDD3, 0xFBEAE4, 0xF6F0F8], [0x2B1A45, 0x1D1233, 0x0F0B1E]),
                    house: SRPair(SRHouse(0xF98F38, 0xDC4626), SRHouse(0xFFB35C, 0xF2603F, symbol: 0x2B1535)),
                    line: SRPair([0xE06826, 0xD63D6B, 0x6D4AE0, 0x12946A], [0xFFB054, 0xFF7583, 0xA98DFF, 0x5AD6B4])
                )
            )
        // Moonlight, and in dark mode a few stars.
        case .night:
            return Hour(
                paper: SRTone(0xECEFFC, 0x090D22), surface: SRTone(0xFFFFFF, 0x182044),
                ink: SRTone(0x161B3D, 0xF1F3FF), inkSecondary: SRTone(0x474F7E, 0xB9C1E6),
                accent: SRTone(0x3C48B4, 0xAEB9FF), accentDeep: SRTone(0x333EA0, 0xAEB9FF),
                accentInk: SRTone(0x0B6773, 0x8FDCE6), good: SRTone(0x0B6C40, 0x66DDA0),
                warn: SRTone(0x845000, 0xFFCB6B), error: SRTone(0xB81B44, 0xFF8093),
                scene: SRScene(
                    lamp: SRPair(SRLamp(colour: 0xA3B0FF, strength: 0.36, core: 0xFFFFFF, coreStrength: 0.7),
                                 SRLamp(colour: 0x8E9BFF, strength: 0.24, core: 0xE3E8FF, coreStrength: 0.13)),
                    sky: SRPair([0xDDE2FA, 0xEBEEFC, 0xF6F7FD], [0x0D1433, 0x090E24, 0x060813]),
                    stars: true,
                    house: SRPair(SRHouse(0x8A97F5, 0x4450C8), SRHouse(0xDCE2FF, 0x8E9BFF, symbol: 0x141B42)),
                    line: SRPair([0x6673E6, 0x4F5BD0, 0x6B45D0, 0x0F9168], [0xDCE2FF, 0xA3AFFF, 0x7C82F0, 0x48C79B])
                )
            )
        }
    }

    // MARK: - Ember

    /// The site’s cream and ink by lamplight, with one teal.
    static let ember = SRPalette(
        id: "ember", name: "Ember", blurb: "Ink, cream and burnt orange by lamplight, with a teal",
        paper: SRTone(0xEDE4D4, 0x14100C), surface: SRTone(0xF9F4EA, 0x241B13),
        ink: SRTone(0x1A1008, 0xF6ECDD), inkSecondary: SRTone(0x4A3A2C, 0xD2C2AC),
        accent: SRTone(0x943F07, 0xF0913F), accentDeep: SRTone(0x853806, 0xF0913F),
        accentInk: SRTone(0x0E5B66, 0x5FB9C6), good: SRTone(0x46602A, 0xA9C27A),
        warn: SRTone(0x764C00, 0xE0B050), error: SRTone(0xA02626, 0xF08A7A),
        hues: SRPalette.hues(0x1A1008, [
            (.family, 0xC4570A, 0xF0913F), (.health, 0x62773C, 0xA9C27A), (.steps, 0xB07F1A, 0xE6C25A),
            (.trips, 0x17707C, 0x5FB9C6), (.tasks, 0xD29A2A, 0xF3CE74), (.backlog, 0x9C4459, 0xD98A9A),
            (.messages, 0x2C7A68, 0x74BBA6), (.games, 0x76569C, 0xB79AD6), (.chat, 0x476386, 0x8FAACC),
            (.news, 0x8C5B35, 0xCFA075), (.daydream, 0x8656A2, 0xC49AD8), (.flows, 0x51668A, 0x93A8C8),
            (.alerts, 0xB03A2E, 0xEE8A74), (.wildmind, 0x5A7630, 0x9DBB6C), (.move, 0xB8306E, 0xF08CB8),
        ]),
        people: [0xD05A22, 0x7F5DB0, 0xBE8C20, 0x4F8A56, 0x2A7F8C, 0xB24E6C, 0x74853A, 0x4F6FA8],
        icon: "AppIcon-Ember", iconGround: [0xE07B2A, 0xC4570A, 0xA84808, 0x5E2604],
        iconInk: 0xF6ECDD, iconBar: 0x5FB9C6,
        scene: SRScene(
            lamp: SRPair(SRLamp(colour: 0xE8863A, strength: 0.26, core: 0xFFE6BE, coreStrength: 0.4),
                         SRLamp(colour: 0xE07B2A, strength: 0.27, core: 0xF5B06A, coreStrength: 0.12)),
            sky: SRPair([0xEADFCB, 0xEDE4D4, 0xF3ECDF], [0x1D140D, 0x14100C, 0x0F0C09]),
            house: SRPair(SRHouse(0xE07B2A, 0xA84808), SRHouse(0xF5A051, 0xC4570A)),
            line: SRPair([0xC4570A, 0xA84808, 0x8A6A1E, 0x0E5B66], [0xF5A051, 0xE07B2A, 0xC2A25A, 0x3FA3B0])
        )
    )

    // MARK: - Aurora

    /// Deep water under northern lights: mint, with violet in the far corner.
    static let aurora = SRPalette(
        id: "aurora", name: "Aurora", blurb: "Deep water under northern lights, mint and violet",
        paper: SRTone(0xEBF8F5, 0x06171E), surface: SRTone(0xFFFFFF, 0x0E2A33),
        ink: SRTone(0x08282B, 0xEDFCF8), inkSecondary: SRTone(0x34585A, 0xAFD2CC),
        accent: SRTone(0x006B56, 0x58F0C0), accentDeep: SRTone(0x005F4C, 0x58F0C0),
        accentInk: SRTone(0x5B3FC8, 0xB7A2FF), good: SRTone(0x0A7045, 0x7BF0A6),
        warn: SRTone(0x845000, 0xFFCB66), error: SRTone(0xB81B44, 0xFF8296),
        hues: SRPalette.hues(0x08282B, [
            (.family, 0x0E967B, 0x5DEBC0), (.health, 0x2A9A4E, 0x8CEE9E), (.steps, 0xDB8A20, 0xFFCB74),
            (.trips, 0x1A83C8, 0x70CCFF), (.tasks, 0xDDAA2C, 0xFFE086), (.backlog, 0xC85584, 0xFFA3C2),
            (.messages, 0x0C8E94, 0x60E0DC), (.games, 0x7757E6, 0xBCA6FF), (.chat, 0x4470DC, 0x90B5FF),
            (.news, 0x17809C, 0x64D0E6), (.daydream, 0x9A54D4, 0xD8A4FF), (.flows, 0x4560CC, 0x93AAFF),
            (.alerts, 0xD43F55, 0xFF98A2), (.wildmind, 0x4A9444, 0xA2E08A), (.move, 0xC93A97, 0xFF93D8),
        ]),
        people: [0xEE5277, 0x7C63F0, 0xE89F26, 0x17AF85, 0x1E9BD0, 0xC45AD6, 0x5FAE3C, 0xE9743A],
        icon: "AppIcon-Aurora", iconGround: [0x0B5F66, 0x6A4BE0, 0x07222A, 0x12A98A],
        iconBar: 0x7CF5C4,
        scene: SRScene(
            lamp: SRPair(SRLamp(colour: 0x6FE0C2, strength: 0.36, core: 0xFFFFFF, coreStrength: 0.4, second: 0xB5A2FF, secondStrength: 0.26),
                         SRLamp(colour: 0x2FE3B0, strength: 0.23, core: 0xBFFFE9, coreStrength: 0.08, second: 0x8B6CFF, secondStrength: 0.2)),
            sky: SRPair([0xD9F3EC, 0xEBF8F5, 0xF6FBFC], [0x07222A, 0x06171E, 0x050D13]),
            house: SRPair(SRHouse(0x19C79C, 0x00806A), SRHouse(0x6BF7C8, 0x12A98A, symbol: 0x04231E)),
            line: SRPair([0x00A082, 0x0A86B8, 0x6A4BE0, 0x0B9468], [0x7CF5C4, 0x3CCBE8, 0xA283FF, 0x4FE3B0])
        )
    )

    // MARK: - Signal

    /// White or black and one bright line. Every feature's mark is the same
    /// graphite, so the only colours on a page are the ones that mean something.
    static let signal = SRPalette(
        id: "signal", name: "Signal", blurb: "Black or white, one bright line, colour only where it means something",
        paper: SRTone(0xFFFFFF, 0x000000), surface: SRTone(0xF3F4F5, 0x17181A),
        ink: SRTone(0x0B0C0E, 0xFFFFFF), inkSecondary: SRTone(0x50555C, 0xA8ACB3),
        accent: SRTone(0x2B3BFF, 0xD4FF3F), accentDeep: SRTone(0x2230E0, 0xD4FF3F),
        accentInk: SRTone(0x0B0C0E, 0xFFFFFF), good: SRTone(0x2B3BFF, 0xD4FF3F),
        warn: SRTone(0x8A5200, 0xFFC24B), error: SRTone(0xD0163A, 0xFF5C6C),
        hues: SRPalette.hues(0x0B0C0E, [
            (.family, 0x2E3136, 0x2E3136), (.health, 0x3A3E44, 0x3A3E44), (.steps, 0x474C53, 0x474C53),
            (.trips, 0x30343A, 0x30343A), (.tasks, 0x5A6068, 0x5A6068), (.backlog, 0x41464D, 0x41464D),
            (.messages, 0x363A40, 0x363A40), (.games, 0x2A2D32, 0x2A2D32), (.chat, 0x33373C, 0x33373C),
            (.news, 0x25282C, 0x25282C), (.daydream, 0x3E4249, 0x3E4249), (.flows, 0x2F3338, 0x2F3338),
            (.alerts, 0x4C5158, 0x4C5158), (.wildmind, 0x393D43, 0x393D43), (.move, 0xE89A00, 0xE89A00),
        ]),
        people: [0x3A3D42, 0x565B63, 0x2A2D32, 0x6A6F77, 0x454950, 0x7C818A, 0x33363B, 0x5F646C],
        icon: "AppIcon-Signal", iconGround: [0x0B0C0E, 0x0B0C0E, 0x0B0C0E, 0x0B0C0E],
        iconBar: 0xD4FF3F,
        scene: SRScene(
            flat: true,
            house: SRPair(SRHouse(0x2B3BFF, 0x2B3BFF), SRHouse(0xD4FF3F, 0xD4FF3F, symbol: 0x0B0C0E)),
            line: SRPair([0x2B3BFF, 0x2B3BFF, 0xA5AAB1, 0xC9CCD1], [0xD4FF3F, 0xD4FF3F, 0x5D6167, 0x3A3D42]),
            rings: SRPair([0x2B3BFF, 0x0B0C0E, 0x848992], [0xD4FF3F, 0xFFFFFF, 0x7E838B]),
            hueInk: SRTone(0x23262A, 0xE6E8EB), hueMark: SRTone(0x23262A, 0x34373C),
            // Amber: what has stopped until somebody answers it.
            loud: [.move]
        )
    )

    // MARK: - Posters

    /// The website's front page. Its hues are the poster colours, flat, with
    /// the site's cream for type wherever cream can be read.
    static let posters: SRPalette = {
        let hues = SRPalette.hues(0x1A1008, [
            (.family, 0xD9701F, 0xD9701F), (.health, 0x55653C, 0x55653C), (.steps, 0xE98639, 0xE98639),
            (.trips, 0x075B67, 0x075B67), (.tasks, 0xD4AB4A, 0xD4AB4A), (.backlog, 0x943C00, 0x943C00),
            (.messages, 0x0E7482, 0x0E7482), (.games, 0x03414A, 0x03414A), (.chat, 0x7DB8C2, 0x7DB8C2),
            (.news, 0xBD5004, 0xBD5004), (.daydream, 0x5E4A3A, 0x5E4A3A), (.flows, 0x2F6B6E, 0x2F6B6E),
            (.alerts, 0xA8321E, 0xA8321E), (.wildmind, 0x879D63, 0x879D63), (.move, 0xC9481F, 0xC9481F),
        ]).mapValues { hue in
            var hue = hue
            hue.onFill = SRRGB.contrast(0xF4EEE4, hue.base) >= 3 ? 0xF4EEE4 : 0x1A1008
            return hue
        }
        return SRPalette(
            id: "posters", name: "Posters", blurb: "The website’s front page: bold flat posters, a colour to a section",
            paper: SRTone(0xEDE4D4, 0x1A1008), surface: SRTone(0xF9F5EC, 0x2B1E13),
            ink: SRTone(0x1A1008, 0xF4EEE4), inkSecondary: SRTone(0x33241A, 0xE3D8C6),
            accent: SRTone(0x03343C, 0xFFC58E), accentDeep: SRTone(0x02343B, 0xF7C397),
            accentInk: SRTone(0x4B2200, 0xA9D6DD), good: SRTone(0x133512, 0xD3E2A8),
            warn: SRTone(0x412A00, 0xF6D27E), error: SRTone(0x5E0A0E, 0xFFC2B4),
            hues: hues,
            people: [0xD9701F, 0x075B67, 0xB8892A, 0x55653C, 0x943C00, 0x4A94A2, 0x7B8F56, 0x5E4A3A],
            icon: "AppIcon-Posters", iconGround: [0xE98639, 0xE98639, 0x075B67, 0x075B67],
            iconInk: 0x1A1008, iconBar: 0xEDE4D4, iconFlat: true,
            scene: SRScene(flat: true, rings: SRPair([0xBD5004, 0x075B67, 0x1A1008], [0xE98639, 0x7DB8C2, 0xEDE4D4]), wall: SRPoster.wall)
        )
    }()
}

/// The wall. Ink and cream change places with the phone's mode and the rest are
/// the same in both, as on the site.
///
/// The first poster of a page is always one whose words are the phone's own,
/// because the bar over it does not scroll; so is any section something is
/// presented from (Chat's threads, Family's next stops, the games' ideas), or
/// the menu or the sheet would come up in the wrong half of every colour.
extension SRPoster {
    static let ink = SRPoster(ground: 0x1A1008, dark: true, mark: 0xE98639, onMark: 0x1A1008,
        two: 0x7DB8C2, three: 0xEDE4D4, line: 0xE98639)
    static let cream = SRPoster(ground: 0xEDE4D4, dark: false, mark: 0xBD5004, onMark: 0xF4EEE4,
        two: 0x075B67, three: 0x1A1008, line: 0xBD5004)
    static let orange = SRPoster(ground: 0xE98639, dark: false, mark: 0x1A1008, onMark: 0xE98639,
        two: 0x03414A, three: 0x582900, line: 0x1A1008)
    /// Orange measures 2.9:1 here, so what is drawn on it is a lamplit one.
    static let petrol = SRPoster(ground: 0x075B67, dark: true, mark: 0xF2A25C, onMark: 0x03414A,
        two: 0x7DB8C2, three: 0xEDE4D4, line: 0xF2A25C)
    static let deep = SRPoster(ground: 0x03414A, dark: true, mark: 0xE98639, onMark: 0x03414A,
        two: 0x7DB8C2, three: 0xEDE4D4, line: 0xE98639)
    static let pale = SRPoster(ground: 0x7DB8C2, dark: false, mark: 0x03414A, onMark: 0x7DB8C2,
        two: 0x582900, three: 0x1A1008, line: 0x03414A)
    /// The site’s olive (0x55653C), darkened until cream and orange both read.
    static let olive = SRPoster(ground: 0x45532F, dark: true, mark: 0xF2A25C, onMark: 0x45532F,
        two: 0x7DB8C2, three: 0xEDE4D4, line: 0xF2A25C)
    static let leaf = SRPoster(ground: 0x879D63, dark: false, mark: 0x1A1008, onMark: 0x879D63,
        two: 0x03414A, three: 0x582900, line: 0x1A1008)
    /// The site’s burnt orange (0xBD5004), deepened until cream reads at any size.
    static let brick = SRPoster(ground: 0x943C00, dark: true, mark: 0xEDE4D4, onMark: 0x943C00,
        two: 0xF2B36E, three: 0x7DB8C2, line: 0xEDE4D4)
    static let rust = SRPoster(ground: 0x582900, dark: true, mark: 0xE98639, onMark: 0x582900,
        two: 0x7DB8C2, three: 0xEDE4D4, line: 0xE98639)
    static let mustard = SRPoster(ground: 0xD4AB4A, dark: false, mark: 0x1A1008, onMark: 0xD4AB4A,
        two: 0x03414A, three: 0x943C00, line: 0x1A1008)
    /// Half orange, half cream: More opens on it.
    static let apricot = SRPoster(ground: 0xEBB587, dark: false, mark: 0x582900, onMark: 0xEDE4D4,
        two: 0x075B67, three: 0x1A1008, line: 0x582900)

    /// Newsprint, by day, and the ink of a press by night: News opens on them.
    static let newsprint = SRPoster(ground: 0xCBC6B9, dark: false, mark: 0x943C00, onMark: 0xF4EEE4,
        two: 0x03414A, three: 0x1A1008, line: 0x943C00)
    static let press = SRPoster(ground: 0x232C31, dark: true, mark: 0xE98639, onMark: 0x1A1008,
        two: 0x7DB8C2, three: 0xEDE4D4, line: 0xE98639)

    /// Lichen, by day, and a reading room after dark: Research opens on them.
    static let lichen = SRPoster(ground: 0xC2CCB4, dark: false, mark: 0x03414A, onMark: 0xF4EEE4,
        two: 0x943C00, three: 0x1A1008, line: 0x03414A)
    static let study = SRPoster(ground: 0x2A3626, dark: true, mark: 0xF2A25C, onMark: 0x1A1008,
        two: 0x7DB8C2, three: 0xEDE4D4, line: 0xF2A25C)

    /// Each main page's sections, top to bottom, light and dark. A different
    /// first colour a page, so the page says where you are before a word does.
    /// Games has one to a shelf (`GamesScreen.section`), each chosen against
    /// the colour of that shelf's own tiles.
    static let wall: [SRPage: SRPair<[SRPoster]>] = [
        .home: SRPair([.cream, .orange, .petrol], [.ink, .orange, .petrol]),
        .chat: SRPair([.pale, .cream, .orange], [.petrol, .ink, .brick]),
        .health: SRPair([.orange, .cream, .petrol], [.brick, .ink, .petrol]),
        .family: SRPair([.leaf, .cream, .orange, .petrol], [.olive, .ink, .brick, .petrol]),
        .games: SRPair([.mustard, .cream, .orange, .pale, .cream, .apricot, .petrol, .leaf, .deep, .cream],
                       [.rust, .ink, .brick, .petrol, .ink, .rust, .deep, .orange, .olive, .ink]),
        .more: SRPair([.apricot, .cream], [.deep, .ink]),
        // The top, the headlines, what is being said, what is moving, the wires.
        .news: SRPair([.newsprint, .cream, .orange, .petrol, .cream], [.press, .ink, .brick, .petrol, .ink]),
        // The answer, what was found, what is new, what is not settled.
        .research: SRPair([.lichen, .cream, .orange, .petrol], [.study, .ink, .brick, .petrol]),
    ]
}

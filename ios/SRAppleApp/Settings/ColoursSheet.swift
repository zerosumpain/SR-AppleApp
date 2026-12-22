import SwiftUI
import UIKit

/// Colours: how the app looks, chosen while the reader watches it change.
///
/// A sheet at half height over whatever was open, with the page behind still
/// live: pick a look, or re-pick one feature's colour on its wheel, and the app
/// behind redraws a moment later (`SRPaletteStore.epoch`). The sheet is outside
/// what redraws, so the wheel the reader is dragging stays put.
///
/// The five looks come first and larger, then the fourteen palettes. Each is
/// shown as a small drawing of a page in it (`SRLookPicture`), in the phone's
/// own mode or, at a tap, the other one.
struct SRPaletteSheet: View {
    @ObservedObject private var store = SRPaletteStore.shared
    @ObservedObject private var access = AccessStore.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    /// The cards are being looked at in the mode the phone is not in.
    @State private var turned = false

    private var dark: Bool { (scheme == .dark) != turned }

    var body: some View {
        let palette = store.palette
        NavigationStack {
            List {
                Section {
                    cards(SRLooks.all, chosen: palette.id, width: 128)
                } header: {
                    HStack(spacing: 8) {
                        SRSectionLabel(text: "Looks")
                        modeButton
                    }
                } footer: {
                    note(palette.blurb)
                }

                Section {
                    cards(SRPalette.classics, chosen: palette.id, width: 92)
                } header: {
                    SRSectionLabel(text: "Palettes")
                }

                Section {
                    accentRow(palette)
                    ForEach(Self.keys(access: access.current, sitePaired: SiteClient.shared.isPaired)) { key in
                        hueRow(key, palette)
                    }
                } header: {
                    SRSectionLabel(text: "Change a colour")
                } footer: {
                    note(Self.wheelNote(palette))
                }

                Section {
                    glowRow(palette)
                    if UIApplication.shared.supportsAlternateIcons { iconRow(palette) }
                }

                if store.choice.customised {
                    Section {
                        Button("Back to \(palette.name)'s own colours") {
                            SRHaptic.tap()
                            store.update { $0.resetCurrent() }
                        }
                        .foregroundStyle(SR.accent)
                        .srGlassRow()
                        .accessibilityIdentifier("colours-reset")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(SR.paper.ignoresSafeArea())
            .navigationTitle("Colours")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("colours-done")
                }
            }
        }
        .tint(SR.accentDeep)
        // Half height, with the app behind still live: the point of the
        // sheet is seeing Home change.
        .presentationDetents([.medium, .large])
        .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        .presentationContentInteraction(.scrolls)
        .accessibilityIdentifier("colours-sheet")
        .onDisappear { store.syncIcon() }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(SR.Text.secondary(13))
            .foregroundStyle(SR.inkMuted)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Looks

    /// One row of cards, scrolled to the chosen one when the sheet opens. One
    /// row, so that at half height the looks, the start of the palettes and
    /// Home changing behind them are all in sight at once.
    private func cards(_ looks: [SRPalette], chosen: String, width: CGFloat) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(looks) { look in
                        Button {
                            SRHaptic.select()
                            store.update { $0.preset = look.id }
                        } label: {
                            SRLookCard(name: look.name, looks: pictures(of: look), dark: dark, glow: store.choice.glow.scale,
                                       width: width, chosen: look.id == chosen)
                        }
                        .buttonStyle(SRPressStyle())
                        .accessibilityLabel(look.name)
                        .accessibilityHint(look.blurb)
                        .accessibilityAddTraits(look.id == chosen ? .isSelected : [])
                        .accessibilityIdentifier("colours-preset-\(look.id)")
                        .id(look.id)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 4)
            }
            .scrollClipDisabled()
            .onAppear { proxy.scrollTo(chosen, anchor: .center) }
        }
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
    }

    /// The look as it would be if it were picked now, WITH whatever the reader
    /// did to it; and Daylight as it is all through the day.
    private func pictures(of look: SRPalette) -> [SRPalette] {
        var choice = store.choice
        choice.preset = look.id
        guard look.id == SRLooks.daylightID else { return [SRPalette.resolve(choice)] }
        return SRDayPhase.allCases.map { SRPalette.resolve(choice, phase: $0) }
    }

    /// Every look has a light side and a dark one, and the phone is only ever
    /// in one of them.
    private var modeButton: some View {
        Button {
            SRHaptic.select()
            turned.toggle()
        } label: {
            Label(dark ? "Dark" : "Light", systemImage: dark ? "moon.fill" : "sun.max.fill")
                .font(SR.Text.secondary(13).weight(.semibold))
                .foregroundStyle(SR.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: 32)
                .background(Capsule().fill(SR.ink.opacity(0.08)))
                .contentShape(Rectangle().inset(by: -6))
        }
        .buttonStyle(.plain)
        .textCase(nil)
        .accessibilityLabel(dark ? "Shown as on a dark phone" : "Shown as on a light phone")
        .accessibilityHint("Shows the other")
        .accessibilityIdentifier("colours-mode")
    }

    // MARK: - Rows

    private func accentRow(_ palette: SRPalette) -> some View {
        let picked = store.choice.accent[palette.id]
        return HStack(spacing: 12) {
            HStack(spacing: 0) {
                Rectangle().fill(SRRGB.color(palette.accent.light))
                Rectangle().fill(SRRGB.color(palette.accent.dark))
            }
            .frame(width: 30, height: 30)
            .clipShape(Circle())
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Accent").font(SR.Text.title(16)).foregroundStyle(SR.ink)
                Text("Buttons, links, and whatever is waiting on you")
                    .font(SR.Text.secondary(13))
                    .foregroundStyle(SR.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            if picked != nil {
                resetButton("accent") { store.update { $0.accent[palette.id] = nil } }
            }
            ColorPicker("Accent", selection: Binding(
                get: { SRRGB.color(picked ?? palette.accent.light) },
                set: { colour in
                    let hex = SRRGB.hex(of: colour)
                    store.update { $0.accent[palette.id] = hex }
                }
            ), supportsOpacity: false)
            .labelsHidden()
        }
        .srGlassRow()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("colours-accent")
    }

    /// A feature, with the mark it has on the line.
    private func hueRow(_ key: SR.HueKey, _ palette: SRPalette) -> some View {
        let picked = store.choice.picked(key)
        return HStack(spacing: 12) {
            SRSymbolMark(symbol: Self.symbol(key), hue: SRPaint.current.hue(key), size: 30, glyph: 14)
            Text(key.title).font(SR.Text.title(16)).foregroundStyle(SR.ink)
            Spacer(minLength: 4)
            if picked != nil {
                resetButton(key.title) { store.update { $0.pick(key, nil) } }
            }
            ColorPicker(key.title, selection: Binding(
                get: { SRRGB.color(palette.hue(key).base) },
                set: { colour in
                    let hex = SRRGB.hex(of: colour)
                    store.update { $0.pick(key, hex) }
                }
            ), supportsOpacity: false)
            .labelsHidden()
        }
        .srGlassRow()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("colours-hue-\(key.rawValue)")
    }

    private func resetButton(_ what: String, _ action: @escaping () -> Void) -> some View {
        Button {
            SRHaptic.tap()
            action()
        } label: {
            Image(systemName: "arrow.uturn.backward.circle.fill")
                .font(.system(size: 20))
                .foregroundStyle(SR.inkMuted)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Back to the look's own \(what)")
    }

    private func glowRow(_ palette: SRPalette) -> some View {
        Picker(selection: Binding(
            get: { store.choice.glow },
            set: { glow in store.update { $0.glow = glow } }
        )) {
            ForEach(SRPaletteChoice.Glow.allCases) { Text($0.title).tag($0) }
        } label: {
            SRRow(title: "Glow", subtitle: palette.scene.flat ? "\(palette.name) is flat, so it has none" : "The soft light round the house and the rings", icon: "sparkles")
        }
        .pickerStyle(.menu)
        .tint(SR.accent)
        .disabled(palette.scene.flat)
        .srGlassRow()
        .accessibilityIdentifier("colours-glow")
    }

    private func iconRow(_ palette: SRPalette) -> some View {
        Toggle(isOn: Binding(
            get: { store.choice.iconFollows },
            set: { follows in store.update { $0.iconFollows = follows } }
        )) {
            HStack(spacing: 12) {
                SRAppIconMark(palette: palette)
                    .frame(width: 32, height: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Matching app icon").font(SR.Text.title(16)).foregroundStyle(SR.ink)
                    note("Changed when you close this. iOS will tell you it changed.")
                }
            }
        }
        .tint(SRPaint.current.isGrey ? SR.accentDeep : SR.accent)
        .srGlassRow()
        .accessibilityIdentifier("colours-icon")
    }

    /// What changing a feature's colour does in this look. PURE.
    static func wheelNote(_ palette: SRPalette) -> String {
        let kept = "What you change stays with this look, and is there when you come back to it."
        if !palette.scene.wall.isEmpty { return "A poster draws every mark in its own colour, until you pick one for a feature here. " + kept }
        if palette.scene.hueMark != nil { return "\(palette.name) keeps every feature grey, until you pick a colour for one here. " + kept }
        return "Its marks, its figures and its line follow, moved just far enough to be read on the page. " + kept
    }

    // MARK: - Which colours to offer

    /// The hues this person's app actually wears: the tiles they may have,
    /// plus Health's Move ring and, for the owner, the alerts. PURE.
    static func keys(access: AppAccess, sitePaired: Bool) -> [SR.HueKey] {
        var out: [SR.HueKey] = []
        // The briefing has no colour of its own to change: each of its lines
        // wears its source's.
        for kind in HomeTileKind.available(access: access, sitePaired: sitePaired)
        where kind != .briefing && !out.contains(kind.hueKey) {
            out.append(kind.hueKey)
            if kind == .health { out.append(.move) }
        }
        if access.owner { out.append(.alerts) }
        return out
    }

    static func symbol(_ key: SR.HueKey) -> String {
        switch key {
        case .move: return "flame.fill"
        case .alerts: return "bell.fill"
        default:
            return HomeTileKind.allCases.first { $0.hueKey == key }?.symbol ?? "circle.fill"
        }
    }
}

/// One look in the picker: a page in it, and its name.
struct SRLookCard: View {
    let name: String
    let looks: [SRPalette]
    let dark: Bool
    let glow: Double
    let width: CGFloat
    let chosen: Bool

    var body: some View {
        let corner = width * 0.15
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        VStack(spacing: 5) {
            SRLookPicture(looks: looks, dark: dark, glow: glow)
                .equatable()
                .frame(width: width)
                .clipShape(shape)
                .overlay(shape.strokeBorder(SR.ink.opacity(0.14), lineWidth: 1))
                // The ring is round the picture, not on it: it has to be seen
                // whatever the picture is of.
                .padding(4)
                .overlay {
                    if chosen {
                        RoundedRectangle(cornerRadius: corner + 4, style: .continuous)
                            .strokeBorder(SR.accent, lineWidth: 2.5)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if chosen {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 19, weight: .bold))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(SR.paper, SR.accent)
                            .offset(x: 3, y: -3)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
            Text(name)
                .font(SR.Text.title(width > 110 ? 15 : 13))
                .foregroundStyle(SR.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(maxWidth: width + 8)
        }
        .animation(.snappy, value: chosen)
    }
}

/// The app icon, drawn: the pixel `SR` and its bar on the palette's ground.
/// The same geometry `scripts/app-icons.py` renders the real icons from, so
/// the picker shows the icon the Home Screen will get.
struct SRAppIconMark: View {
    let palette: SRPalette

    /// The mark's cells on an 11 × 7 grid: `S` in columns 0–4, `R` in 6–10.
    static let cells: [(Int, Int)] = {
        let rows = [
            "#####.####.",
            "#.....#...#",
            "#.....#...#",
            "#####.####.",
            "....#.#.#..",
            "....#.#..#.",
            "#####.#...#",
        ]
        var out: [(Int, Int)] = []
        for (y, row) in rows.enumerated() {
            for (x, cell) in row.enumerated() where cell == "#" { out.append((x, y)) }
        }
        return out
    }()

    var body: some View {
        ZStack {
            ground
            Canvas { context, size in
                let u = size.width / 1024
                let ink = SRRGB.color(palette.iconInk)
                for (x, y) in Self.cells {
                    // `S` starts at 185, `R` at 545: a 70-unit gap, not a cell.
                    let left = (x < 6 ? 185 + CGFloat(x) * 58 : 545 + CGFloat(x - 6) * 58) * u
                    let cell = CGRect(x: left + 4 * u, y: (260 + CGFloat(y) * 58 + 4) * u, width: 50 * u, height: 50 * u)
                    context.fill(Path(roundedRect: cell, cornerRadius: 12 * u, style: .continuous), with: .color(ink))
                }
                let bar = CGRect(x: 185 * u, y: 734 * u, width: 650 * u, height: 26 * u)
                context.fill(Path(roundedRect: bar, cornerRadius: 13 * u, style: .continuous), with: .color(SRRGB.color(palette.iconBar)))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .accessibilityHidden(true)
    }

    /// Where a flat icon's two blocks meet: between the letters and the bar.
    private static let split: CGFloat = 700 / 1024

    /// The four corners blended, as the icon's own ground is; or, flat, the
    /// first over the third.
    @ViewBuilder
    private var ground: some View {
        let corners = palette.iconGround.map { SRRGB.color($0) }
        if palette.iconFlat {
            GeometryReader { geo in
                VStack(spacing: 0) {
                    corners[0].frame(height: geo.size.height * Self.split)
                    corners[2]
                }
            }
        } else if #available(iOS 18.0, *) {
            MeshGradient(width: 2, height: 2, points: [[0, 0], [1, 0], [0, 1], [1, 1]], colors: corners)
        } else {
            LinearGradient(colors: [corners[0], corners[1], corners[2], corners[3]], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

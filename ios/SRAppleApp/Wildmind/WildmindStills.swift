import SwiftUI
import UIKit

// The drawings of what they made.
//
// The valley draws each invention from the parts its 3D world builds it out of,
// so a page shows the thing itself. They are asked for as they come on screen,
// a couple of dozen in one go, and kept while the app runs. Until one is here,
// and for one the valley cannot draw, the symbol of the problem it solves
// stands in its place: a page never waits for a picture.

@MainActor
final class WildmindStills: ObservableObject {
    static let shared = WildmindStills()

    enum Size: String { case small, large }

    struct Key: Hashable {
        let id: String
        let size: Size
    }

    @Published private(set) var images: [Key: UIImage] = [:]

    /// Waiting to be asked for; the last is the one that came on screen last.
    private var wanted: [Key] = []
    private var asked: Set<Key> = []
    /// The valley has no drawing of these.
    private var missing: Set<Key> = []
    private var worker: Task<Void, Never>?
    /// Not before this: the last ask got nowhere.
    private var rest = Date.distantPast
    /// Whose inventions these are. The next life may use the same names again.
    private var life: String?

    func image(_ id: String, _ size: Size = .small) -> UIImage? { images[Key(id: id, size: size)] }

    func want(_ id: String, _ size: Size = .small) {
        let key = Key(id: id, size: size)
        guard WildmindLink.cleanId(id) != nil, images[key] == nil, !missing.contains(key), !asked.contains(key) else { return }
        wanted.removeAll { $0 == key }
        wanted.append(key)
        start()
    }

    private func start() {
        guard worker == nil, !wanted.isEmpty, Date() >= rest else { return }
        worker = Task {
            // Rows ask one by one as they are laid out: a moment, and they go
            // as one request.
            try? await Task.sleep(for: .milliseconds(60))
            await work()
            worker = nil
        }
    }

    /// Somebody pulled to refresh: ask again now, whatever happened last time.
    func again() {
        rest = .distantPast
        missing = []
        start()
    }

    private func work() async {
        while let next = batch() {
            let answered = await fetch(next)
            asked.subtract(next)
            guard answered else {
                // An older valley or site, or no signal. The symbols do, and
                // these go again with whatever comes on screen after a minute.
                wanted.insert(contentsOf: next.filter { !wanted.contains($0) }, at: 0)
                rest = Date().addingTimeInterval(60)
                return
            }
        }
    }

    /// One large one, or up to two dozen small, the last on screen first.
    private func batch() -> [Key]? {
        guard let last = wanted.last else { return nil }
        let next = last.size == .large ? [last] : Array(wanted.filter { $0.size == .small }.suffix(24))
        wanted.removeAll { next.contains($0) }
        asked.formUnion(next)
        return next
    }

    /// False when nobody answered.
    private func fetch(_ keys: [Key]) async -> Bool {
        guard let size = keys.first?.size else { return true }
        let ids = keys.map(\.id).joined(separator: ",")
        let reply: WildmindPictures
        do {
            reply = try await SiteClient.shared.send("api/native/wildmind/pictures?ids=\(ids)&size=\(size.rawValue)")
        } catch {
            return false
        }
        guard !reply.offline else { return false }
        let pictures = reply.pictures
        let drawn = await Task.detached(priority: .userInitiated) { () -> [(id: String, image: UIImage)] in
            pictures.compactMap { picture in
                guard let data = Data(base64Encoded: picture.png), let image = UIImage(data: data) else { return nil }
                return (picture.id, image.preparingForDisplay() ?? image)
            }
        }.value
        var next = images
        if let valley = reply.valley {
            let now = "\(valley.seed ?? 0)-\(valley.generation ?? 0)"
            if let life, life != now {
                next = [:]
                missing = []
            }
            life = now
        }
        for one in drawn { next[Key(id: one.id, size: size)] = one.image }
        missing.formUnion(keys.filter { next[$0] == nil })
        images = next
        return true
    }
}

/// One of theirs in a round: on the line, in a list, in a recipe.
struct WildmindStill: View {
    let id: String
    /// The problem it solves, for its ground and for the symbol.
    var need: String? = nil
    /// The valley says it can draw it.
    var drawable = true
    var size: CGFloat = 42
    @ObservedObject private var stills = WildmindStills.shared
    @Environment(\.colorScheme) private var scheme

    /// How much brighter a drawing is on a dark page. They are drawn in the
    /// browns and greens of what they are made of, and a stick or a hand line
    /// this small was all but lost there: of 236 real ones the thin drawings
    /// stood 2.5 to 1 off the ground, and with this 4.5 to 1. A lighter ground
    /// was worse for the thin ones, and a pale one lost 31 others.
    private static let lift = 0.16

    var body: some View {
        let hue = WildmindTone.need(need)
        ZStack {
            Circle().fill(SR.surface)
            Circle().fill(hue.wash)
            if let image = stills.image(id) {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .scaleEffect(1.06)
                    .brightness(scheme == .dark ? Self.lift : 0)
            } else {
                Image(systemName: WildmindThings.symbol(need))
                    .font(.system(size: size * 0.36, weight: .bold))
                    .foregroundStyle(WildmindTone.drawn(hue))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay { Circle().stroke(SR.paper, lineWidth: 1.5) }
        .onAppear { if drawable { stills.want(id) } }
        .accessibilityHidden(true)
    }
}

/// One of theirs, large, standing on a round of its problem's colour. The line
/// leaves from the foot of it.
struct WildmindPlinth: View {
    let id: String
    var need: String? = nil
    var drawable = true
    @ObservedObject private var stills = WildmindStills.shared

    static let round: CGFloat = 212

    var body: some View {
        let hue = WildmindTone.need(need)
        let image = stills.image(id, .large) ?? stills.image(id)
        ZStack {
            Circle()
                .fill(SR.surface)
                // One flat colour in a flat look, where nothing fades.
                .overlay { Circle().fill(RadialGradient(colors: SRPaint.current.isFlat ? [hue.wash, hue.wash] : [hue.onPage.opacity(0.3), hue.onPage.opacity(0.1)],
                                                        center: .center, startRadius: 8, endRadius: Self.round / 2)) }
                .frame(width: Self.round, height: Self.round)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 312, height: 234)
            } else {
                Image(systemName: WildmindThings.symbol(need))
                    .font(.system(size: 72, weight: .bold))
                    .foregroundStyle(WildmindTone.drawn(hue).opacity(0.75))
            }
        }
        // The picture hangs over the round; the round is what takes the room.
        .frame(width: Self.round, height: Self.round)
        .onAppear {
            guard drawable else { return }
            stills.want(id, .large)
        }
        .accessibilityHidden(true)
    }
}

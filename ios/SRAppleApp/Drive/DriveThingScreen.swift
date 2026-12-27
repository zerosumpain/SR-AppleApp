import SwiftUI

// One thing from Drive's search, on a page of its own: an email with its words,
// an event with its time and place, a note, a run of photos. What the search
// knew is there at once; the rest is read from where it is kept, and the button
// goes there. A file, a trip, a recording and a chat have screens already.

extension Router {
    func openThing(_ t: Thing) {
        switch ThingsLogic.place(t) {
        case .file(let id): pushFromHub(DriveFileRef(space: .mine, id: id))
        case .recording(let id): pushFromHub(CaptureRef(id: id))
        case .trip(let id):
            // Trips are on Home's stack alone. There already, it goes over the
            // list it was found in, so Back is that list.
            if tab == .today { today.append(TripRef(tripId: id)) } else { openTrip(TripLink(tripId: id, date: nil)) }
        case .chat(let id): openThread(id)
        case .page: pushFromHub(t)
        }
    }
}

extension PhotoHit {
    init?(_ asset: String, of t: Thing) {
        guard let path = ThingsLogic.thumb(asset) else { return nil }
        self.init(key: asset, assetId: asset, place: t.title, thumbPath: path, previewPath: path + "?size=preview")
    }
}

/// What a thing is, when, and a line of it: a row's words.
struct ThingWords: View {
    let thing: Thing

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text([ThingsLogic.word(thing.kind), ThingsLogic.when(thing)].filter { !$0.isEmpty }.joined(separator: ", "))
                .font(SR.Text.secondary(12)).foregroundStyle(SR.inkMuted)
            Text(thing.title).font(SR.Text.bodyMedium(15)).foregroundStyle(SR.ink).lineLimit(2)
            if let says = thing.why ?? (thing.says.isEmpty || thing.says == thing.title ? nil : thing.says) {
                Text(says).font(SR.Text.secondary(13)).foregroundStyle(SR.inkSecondary).lineLimit(2)
            }
        }
        .multilineTextAlignment(.leading)
    }
}

struct DriveThingScreen: View {
    let thing: Thing
    @EnvironmentObject private var router: Router
    @Environment(\.openURL) private var openURL
    @State private var read: ThingRead?
    @State private var reading = false
    @State private var unread = false
    @State private var with: [Thing] = []
    @State private var photo: PhotoHit?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                heading
                buttons
                if let messages = read?.messages { letters(messages) } else { said }
                files
                pictures
                names
                goesWith
            }
            .padding(SR.gutter)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .srPaper()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("drive-thing")
        .navigationTitle(ThingsLogic.word(thing.kind))
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .fullScreenCover(item: $photo) { DrivePhotoPreview(hit: $0) }
    }

    private func load() async {
        async let around: ThingAbout? = try? await SiteClient.shared.send(ThingsLogic.about(thing.ref), timeout: 30)
        if ThingsLogic.reads(thing) && read == nil {
            reading = true
            read = try? await SiteClient.shared.send(ThingsLogic.read(thing.ref), timeout: 30)
            reading = false
            unread = read == nil && !Task.isCancelled
        }
        if let around = await around { with = around.with }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(thing.title).font(SR.Text.display()).foregroundStyle(SR.ink)
            let times = ThingsLogic.times(thing, read)
            if !times.isEmpty { Text(times).font(SR.Text.bodyMedium(15)).foregroundStyle(SR.inkSecondary) }
            if let place = read?.where { Text(place).font(SR.Text.body()).foregroundStyle(SR.inkSecondary) }
        }
        .textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var buttons: some View {
        if let source = ThingsLogic.source(thing, read: read) {
            SRButton(title: source.label, filled: true) { go(source.link) }
                .accessibilityIdentifier("drive-thing-source")
        }
        if let map = ThingsLogic.map(read?.where) {
            SRButton(title: "Find it on the map") { go(map) }
        }
    }

    /// The search's own line about it, until or instead of the whole of it.
    @ViewBuilder
    private var said: some View {
        let known = ThingsLogic.saysBeside(thing, read)
        if !known.isEmpty && known != thing.title {
            Text(known).font(SR.Text.body()).foregroundStyle(SR.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        if reading {
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text(thing.kind == "email" ? "Getting the email" : "Getting the time").font(SR.Text.secondary()).foregroundStyle(SR.inkMuted)
            }
        } else if unread {
            Text(thing.kind == "email" ? "The email itself can't be read here just now. That is what the site noted about it." : "The time can't be read here just now.")
                .font(SR.Text.secondary()).foregroundStyle(SR.inkMuted)
        }
    }

    private func letters(_ messages: [ThingRead.Message]) -> some View {
        ForEach(Array(messages.enumerated()), id: \.offset) { _, m in
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(m.from).font(SR.Text.bodyMedium(15)).foregroundStyle(SR.ink)
                    Text([m.to.isEmpty ? "" : "To \(m.to.joined(separator: ", "))", ThingsLogic.sent(m)].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(SR.Text.secondary(13)).foregroundStyle(SR.inkMuted)
                }
                // Somebody else's words: shown as they are, never as formatting.
                Text(verbatim: m.text.isEmpty ? "No words in this one." : m.text)
                    .font(SR.Text.body()).foregroundStyle(SR.ink)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                if m.cut { Text("There is more of it in Gmail.").font(SR.Text.secondary(13)).foregroundStyle(SR.inkMuted) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 14)
            .overlay(alignment: .top) { Rectangle().fill(SR.divider).frame(height: 1).accessibilityHidden(true) }
        }
    }

    @ViewBuilder
    private var files: some View {
        if let files = read?.files, !files.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SRSectionLabel(text: "Came with it")
                ForEach(files, id: \.self) { f in
                    if let id = f.file {
                        Button { router.pushFromHub(DriveFileRef(space: .mine, id: id)) } label: { SRRow(title: f.name, subtitle: "In Drive", icon: "doc") }
                            .buttonStyle(.plain)
                    } else {
                        SRRow(title: f.name, subtitle: "In Gmail", icon: "paperclip")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var pictures: some View {
        let shown = (thing.photos?.assets ?? []).filter { ThingsLogic.thumb($0) != nil }
        if !shown.isEmpty {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 4)], spacing: 4) {
                ForEach(shown, id: \.self) { asset in
                    Button { photo = PhotoHit(asset, of: thing) } label: {
                        DrivePhotoThumb(path: ThingsLogic.thumb(asset)!, pixels: 360, icon: "photo").frame(height: 104)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open a photo, \(thing.title)")
                }
            }
        }
    }

    @ViewBuilder
    private var names: some View {
        if !thing.names.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                SRSectionLabel(text: "Who and what is in it")
                Text(thing.names.map(\.name).joined(separator: ", ")).font(SR.Text.body()).foregroundStyle(SR.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var goesWith: some View {
        if !with.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SRSectionLabel(text: "Goes with")
                ForEach(with) { t in
                    Button { SRHaptic.tap(); router.openThing(t) } label: {
                        ThingWords(thing: t)
                            .frame(maxWidth: .infinity, minHeight: SR.tapTarget, alignment: .leading)
                            .padding(.vertical, 8)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func go(_ link: String) {
        let url = link.hasPrefix("calshow:") ? URL(string: link) : DeskLinks.resolve(link, origin: SiteClient.shared.origin)
        if let url { openURL(url) }
    }
}

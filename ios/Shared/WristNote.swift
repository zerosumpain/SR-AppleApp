import Foundation

/// A note spoken on the Watch, on its way to the notebook: a recording, named by
/// an id that becomes the note's own on the site. However many times it is
/// handed over or sent, it is one note.
///
/// Foundation only, and compiled into both ends of the handover. The file's name
/// carries everything, so a recording left behind by either app says what it is.
struct WristNote: Equatable {
    let id: String
    let seconds: Double

    init(id: String, seconds: Double) {
        self.id = id
        self.seconds = seconds
    }

    // MARK: Over WatchConnectivity

    static let key = "note"

    var metadata: [String: Any] { [Self.key: id, "seconds": seconds] }

    init?(metadata: [String: Any]?) {
        guard let id = metadata?[Self.key] as? String, let uuid = UUID(uuidString: id) else { return nil }
        self.init(id: uuid.uuidString.lowercased(), seconds: max(0, metadata?["seconds"] as? Double ?? 0))
    }

    // MARK: On disk

    /// Out of the way of everything else either app keeps.
    static var folder: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("notes") }
    /// The one being spoken now. Not a note until it is finished and named.
    static var recording: URL { folder.appendingPathComponent("recording.m4a") }

    var name: String { "\(id)_\(Int(seconds.rounded())).m4a" }
    var file: URL { Self.folder.appendingPathComponent(name) }

    init?(name: String) {
        guard name.hasSuffix(".m4a") else { return nil }
        let parts = name.dropLast(4).split(separator: "_")
        guard parts.count == 2, let uuid = UUID(uuidString: String(parts[0])), let seconds = Double(parts[1]) else { return nil }
        self.init(id: uuid.uuidString.lowercased(), seconds: seconds)
    }

    /// Those waiting in `folder`.
    static func all(in folder: URL = Self.folder) -> [WristNote] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.sorted().compactMap { WristNote(name: $0) }
    }

    /// How much of the voice the line on the screen remembers: four seconds.
    static let trace = 40
}

import UIKit

/// Notes spoken on the Watch, on their way to the notebook on the site.
///
/// The Watch hands over a file and then deletes its own, so from that moment
/// this is the only copy: it goes only when the site says it has the note. The
/// site keeps a note under the id the Watch gave it, so one sent twice, because
/// the answer to the first was lost, is still one note.
@MainActor
final class NoteQueue: ObservableObject {
    static let shared = NoteQueue()

    @Published private(set) var waiting: Int

    private let folder: URL
    private let put: @MainActor (WristNote, Data) async throws -> Void
    private let allowed: @MainActor () -> Bool
    private var sending = false

    init(folder: URL = WristNote.folder,
         allowed: @escaping @MainActor () -> Bool = { AccessStore.ownerSite && AccessStore.shared.viewingAs == nil && !SRDemo.isOn },
         put: @escaping @MainActor (WristNote, Data) async throws -> Void = NoteQueue.upload) {
        self.folder = folder
        self.allowed = allowed
        self.put = put
        waiting = WristNote.all(in: folder).count
    }

    /// Called off the main actor, and finished when it returns: the system
    /// deletes what it delivered straight after.
    nonisolated static func take(_ delivered: URL, as note: WristNote, into folder: URL = WristNote.folder) {
        let files = FileManager.default
        try? files.createDirectory(at: folder, withIntermediateDirectories: true)
        let mine = folder.appending(path: note.name)
        // The same one again: the Watch never heard that the first arrived.
        try? files.removeItem(at: mine)
        do { try files.moveItem(at: delivered, to: mine) } catch { try? files.copyItem(at: delivered, to: mine) }
        // Readable with the phone locked, which is where it is during a walk.
        try? files.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: mine.path)
    }

    /// Everything waiting, one at a time. Whatever fails stays for the next time
    /// the app is opened or woken.
    func send() async {
        waiting = WristNote.all(in: folder).count
        guard waiting > 0, allowed(), !sending else { return }
        sending = true
        let task = CaptureBackgroundTask()
        var tried: Set<String> = []
        // Read again each time: another can arrive while one is going.
        while let note = WristNote.all(in: folder).first(where: { !tried.contains($0.id) }) {
            tried.insert(note.id)
            let file = folder.appending(path: note.name)
            do {
                try await put(note, try Data(contentsOf: file))
                try? FileManager.default.removeItem(at: file)
                waiting = WristNote.all(in: folder).count
            } catch is URLError {
                // No signal: the rest would fare no better.
                break
            } catch {
                // This one was refused. It shouldn't hold up the others.
                continue
            }
        }
        sending = false
        // Long enough for the Watch to be told before iOS suspends the app.
        if UIApplication.shared.applicationState == .background { try? await Task.sleep(for: .seconds(1)) }
        task.end()
    }

    static func upload(_ note: WristNote, _ audio: Data) async throws {
        struct Kept: Decodable { let noteId: String }
        let _: Kept = try await SiteClient.shared.upload(
            "api/native/notes/voice", file: audio, filename: note.name, mimeType: "audio/mp4",
            fields: ["id": note.id, "durationSec": String(Int(note.seconds.rounded()))], timeout: 120)
    }
}

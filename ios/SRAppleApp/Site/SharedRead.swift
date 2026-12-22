import Foundation

/// One read at a time, for a store that more than one page draws from.
///
/// Home reads the figures Health opens on, so whoever asks while a read is
/// under way waits for that one. The read is nobody's own: a page that leaves
/// half way cancels its own waiting and not the answer, which would otherwise
/// reach the other page as "Health is not answering".
@MainActor
final class SharedRead {
    private var running: Task<Void, Never>?

    /// `again` is a pull to refresh: it waits its turn, and then reads.
    func join(again: Bool = false, _ read: @escaping @MainActor () async -> Void) async {
        if let running {
            await running.value
            guard again else { return }
        }
        // Somebody else who was waiting may have started the next one.
        if let running { return await running.value }
        let task = Task { @MainActor in
            await read()
            self.running = nil
        }
        running = task
        await task.value
    }
}

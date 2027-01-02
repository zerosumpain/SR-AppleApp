import Foundation

/// Segments, small enough to be handed to a Watch: one message holds about 64 KB.
enum SegmentPack {
    private static let most = 55_000

    /// The nearest come first, so it's the furthest that are left behind.
    static func pack(_ all: LiveSegments) -> Data? {
        var segments = all.sound
        while true {
            guard let plain = try? JSONEncoder().encode(LiveSegments(segments: segments)),
                  let small = try? (plain as NSData).compressed(using: .lzfse) as Data else { return nil }
            if small.count <= most { return small }
            segments.removeLast(max(1, segments.count / 5))
        }
    }

    static func unpack(_ data: Data) -> [LiveSegment]? {
        guard let plain = try? (data as NSData).decompressed(using: .lzfse) as Data else { return nil }
        return (try? JSONDecoder().decode(LiveSegments.self, from: plain))?.sound
    }
}

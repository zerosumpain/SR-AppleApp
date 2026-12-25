import Foundation
import Combine
import CoreLocation

struct WorkoutEventRecord: Codable, Equatable { var type: String; var start: String; var end: String }
struct HealthRecord: Codable, Equatable, Identifiable {
    var id: String
    var kind: String
    var start: String
    var end: String
    var value: Double?
    var unit: String?
    var source: String
    var stage: String?
    var activity: String?
    var distance: Double?
    var energy: Double?
    /// The phone's IANA zone when this was collected, so /health can write
    /// the local date the webhook used to (spec E12).
    var tz: String?
    // Workout depth (kind "workout").
    var indoor: Bool?
    var elevation: Double?
    var mets: Double?
    var temperature: Double?
    var humidity: Double?
    var effort: Double?
    var events: [WorkoutEventRecord]?
    // A chunk of a workout's route or series (kinds "workout_route" / "workout_series").
    var workout: String?
    var metric: String?
    var chunk: Int?
    var points: [[Double?]]?
}
struct LocationRecord: Codable, Identifiable {
    var id: String = UUID().uuidString
    var recorded: String
    var latitude: Double
    var longitude: Double
    var accuracy: Double
    var speed: Double
    var moving: Bool
    /// Whole percent, for the family's view of this phone. Optional twice
    /// over: a record queued before this field existed decodes without it
    /// (an Optional is `decodeIfPresent` in the synthesised decoder), and a
    /// device that cannot read its battery — the simulator — sends none.
    var battery: Int? = nil
    /// `true` when the owner's e-bike was connected to this phone at the fix;
    /// otherwise absent, never `false` — see `BikePresence.connectedNow`.
    var bike: Bool? = nil
    /// How Core Motion says the phone was moving at the fix (`MotionKind`'s
    /// raw value), set when the fix is uploaded; absent when nothing confident
    /// covers it, or motion permission is off. Old queued records decode
    /// without it.
    var motion: String? = nil
}
struct UploadBatch: Codable, Identifiable {
    var id = UUID()
    var health: [HealthRecord] = []
    var locations: [LocationRecord] = []
    var deleted: [String] = []
    enum CodingKeys: String, CodingKey { case health, locations, deleted }
}
/// `owner` is optional so a pilot that predates it still decodes; nil means
/// "not told", which nothing treats as either answer.
struct Profile: Codable, Equatable { var id: String; var name: String; var sharing: Bool; var owner: Bool?; var stepsSharing: Bool?; var deletionPending: Bool? }
struct FamilyMember: Codable, Identifiable {
    var id: String
    var name: String
    var sharing: Bool
    var location: LocationRecord?
}
struct FamilyResponse: Codable { var members: [FamilyMember] }
struct HealthResponse: Codable { var records: [HealthRecord] }
func parseTimestamp(_ text: String) -> Date? {
    let format = ISO8601DateFormatter()
    format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return format.date(from: text) ?? ISO8601DateFormatter().date(from: text)
}
func timestamp(_ date: Date) -> String { ISO8601DateFormatter().string(from: date) }

/// The complete outbox and HealthKit anchors are replaced atomically together.
struct PersistedState: Codable {
    var batches: [UploadBatch] = []
    var anchors: [String: Data] = [:]
    var healthEnabled: [String] = []
    var sharing = false
    var pendingSharing: Bool?
    var lastUpload: Date?
    /// The last accepted batch that carried Health records or deletions.
    /// `lastUpload` moves with every location fix too, so on a phone that
    /// shares its location it says nothing about Health.
    var lastHealthUpload: Date?
    var historyStart = Calendar.current.date(byAdding: .day, value: -30, to: Date())!
    /// How far back WORKOUTS are read, once the owner has asked to re-send
    /// older ones (Settings → Apple Health → Workout history). Nil means
    /// `historyStart`. Workouts only: their routes, heart rate and splits are
    /// what the website was missing from before this app (Health Auto Export
    /// never sent many routes), and reading every other kind back to 2021
    /// would be hundreds of thousands of records nobody asked for.
    var workoutHistoryStart: Date?
    /// Everything the settings screen controls. Decoded with a default so an
    /// existing install upgrades without losing its queue — a new non-optional
    /// field with no default makes the whole state file undecodable, which here
    /// would throw away unsent health records.
    var location = LocationSettings()
    /// Bounded ring of battery readings. See Battery.swift for what they can
    /// honestly be used to say.
    var battery: [BatterySample] = []
    /// What the recorded points actually achieved, so the drain has something
    /// to be weighed against.
    var pointsRecorded = 0
    var accuracySum: Double = 0
    var countingSince: Date?
    /// Whether GPS is running or the motion gate has it asleep, and where the
    /// geofence that will wake it was dropped. Persisted because a relaunch —
    /// including the background relaunch a geofence exit itself causes — would
    /// otherwise start continuous GPS again, which is the cost the gate exists
    /// to avoid.
    var gateState: GateState = .tracking
    var anchor: GateAnchor?
    /// Every time the gate opened or closed, and why. A gate that manages GPS
    /// by itself has to be watchable: "slept all night and saved a fortune" and
    /// "stopped recording at nine and nobody noticed" look identical without it.
    var gateEvents: [GateEvent] = []
    /// 0 = toggles are per-kind (pre-catalogue); 1 = toggles are groups, but
    /// workouts collected before the catalogue still lack their series, route
    /// and events; 2 = workouts re-read with depth, after the reader granted the
    /// new permissions. Fresh state (a new install, or `clear()` on re-pair)
    /// starts at the current version: it has nothing old to migrate. A file on
    /// disk without the key decodes as 0 (below).
    static let currentCatalogueVersion = 2
    var catalogueVersion = PersistedState.currentCatalogueVersion
    /// Where each hourly-statistics kind resumes. Re-reads the last 48 hours
    /// every pass, because a Watch can sync a day late.
    var hourlyFrom: [String: Date] = [:]
    /// Workouts whose route watchOS has not saved yet (it lands after the
    /// workout), by workout UUID → workout end. Retried for 7 days.
    var pendingRoutes: [String: Date] = [:]
    /// The value last queued per hourly (and daily `steps`) bucket, by kind →
    /// bucket id. Every pass re-reads the last 48 hours (30 days for `steps`);
    /// only a bucket whose value moved is queued again. Holds exactly the
    /// buckets the last pass read, so it prunes itself to that window.
    var hourlySent: [String: [String: Double]] = [:]
    /// The site's connections that last needed the owner (a lapsed Gmail and
    /// the like), so the banner is up before the first request of a launch.
    /// Belongs to the SITE pairing, not the companion one — see `clear()`.
    var connections: ConnectionsSnapshot?
    /// Whether "Share your location with the household?" has been answered
    /// since this pairing. In the state file rather than `UserDefaults` so a
    /// re-pair (which calls `clear()`) asks again — possibly a different person.
    var sharingAsked = false
    /// Close tracking after leaving a watched place. On for everyone sharing
    /// (John's call, 2026-09-26); each phone can switch it off.
    var closeTracking = true
    /// The places the site flagged "track closely after leaving", from the
    /// last household view. Kept here so a relaunch can re-register them
    /// before the network answers.
    var watchedPlaces: [WatchedPlace] = []
    /// The close-tracking stretch in progress, if any. Persisted so a
    /// relaunch mid-walk carries on rather than dropping back to the gate.
    var outing: OutingState?
    /// What the site last said this person may use (see `AccessStore`). Nil
    /// until it has said anything. Belongs to the COMPANION pairing — it rides
    /// in that server's household view — so `clear()` on a re-pair drops it:
    /// the next person to pair this phone may not be the last one.
    var access: AppAccess?
    /// Whether the motion gate was switched on for this phone, once, when
    /// sleeping GPS while still became everyone's default (John, 2026-10-15).
    /// A file without the key predates that and gets it turned on by
    /// `Outbox`; after that the phone's own toggle is left alone.
    var motionGateOn = true
    /// Whether the faster moving cadence (a point every 5 s, every second in
    /// a car — John, 2026-11-01) was applied to this phone's saved settings,
    /// once. A file without the key predates it: `Outbox` moves the old
    /// Accurate cadence (30 s) to the new one and gives a saved preset its
    /// own car cadence, so it still reads as that preset.
    var liveCadenceOn = true

    /// Decode every field as OPTIONAL-with-a-default.
    ///
    /// Swift's synthesised `Codable` does NOT fall back to a property's default
    /// value when a key is missing — it throws `keyNotFound` unless the property
    /// is `Optional`. So adding `location`, `battery` and the counters made every
    /// EXISTING state file undecodable, and this file is the upload queue: an
    /// upgrade would have silently discarded unsent health records, HealthKit
    /// anchors and the sharing flag, then started again from empty.
    ///
    /// Caught by `testExistingStateDecodesWithoutTheNewFields`, which is why it
    /// was written. Anything added below must be decoded the same way.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        batches = try c.decodeIfPresent([UploadBatch].self, forKey: .batches) ?? []
        anchors = try c.decodeIfPresent([String: Data].self, forKey: .anchors) ?? [:]
        healthEnabled = try c.decodeIfPresent([String].self, forKey: .healthEnabled) ?? []
        sharing = try c.decodeIfPresent(Bool.self, forKey: .sharing) ?? false
        pendingSharing = try c.decodeIfPresent(Bool.self, forKey: .pendingSharing)
        lastUpload = try c.decodeIfPresent(Date.self, forKey: .lastUpload)
        lastHealthUpload = try c.decodeIfPresent(Date.self, forKey: .lastHealthUpload)
        historyStart = try c.decodeIfPresent(Date.self, forKey: .historyStart)
            ?? Calendar.current.date(byAdding: .day, value: -30, to: Date())!
        location = try c.decodeIfPresent(LocationSettings.self, forKey: .location) ?? LocationSettings()
        battery = try c.decodeIfPresent([BatterySample].self, forKey: .battery) ?? []
        pointsRecorded = try c.decodeIfPresent(Int.self, forKey: .pointsRecorded) ?? 0
        accuracySum = try c.decodeIfPresent(Double.self, forKey: .accuracySum) ?? 0
        countingSince = try c.decodeIfPresent(Date.self, forKey: .countingSince)
        gateState = try c.decodeIfPresent(GateState.self, forKey: .gateState) ?? .tracking
        anchor = try c.decodeIfPresent(GateAnchor.self, forKey: .anchor)
        gateEvents = try c.decodeIfPresent([GateEvent].self, forKey: .gateEvents) ?? []
        catalogueVersion = try c.decodeIfPresent(Int.self, forKey: .catalogueVersion) ?? 0
        hourlyFrom = try c.decodeIfPresent([String: Date].self, forKey: .hourlyFrom) ?? [:]
        pendingRoutes = try c.decodeIfPresent([String: Date].self, forKey: .pendingRoutes) ?? [:]
        hourlySent = try c.decodeIfPresent([String: [String: Double]].self, forKey: .hourlySent) ?? [:]
        // `try?` as well as `IfPresent`: this is a cache of a server answer,
        // and a shape it cannot read must cost the cache, never the queue.
        connections = (try? c.decodeIfPresent(ConnectionsSnapshot.self, forKey: .connections)) ?? nil
        sharingAsked = try c.decodeIfPresent(Bool.self, forKey: .sharingAsked) ?? false
        closeTracking = try c.decodeIfPresent(Bool.self, forKey: .closeTracking) ?? true
        // `try?`: a cache of a server answer, like `connections`.
        watchedPlaces = (try? c.decodeIfPresent([WatchedPlace].self, forKey: .watchedPlaces)) ?? []
        outing = (try? c.decodeIfPresent(OutingState.self, forKey: .outing)) ?? nil
        // `try?`: a cache of a server answer, like `connections`.
        access = (try? c.decodeIfPresent(AppAccess.self, forKey: .access)) ?? nil
        motionGateOn = try c.decodeIfPresent(Bool.self, forKey: .motionGateOn) ?? false
        liveCadenceOn = try c.decodeIfPresent(Bool.self, forKey: .liveCadenceOn) ?? false
        // `try?`: a date it cannot read costs the re-send, never the queue.
        workoutHistoryStart = (try? c.decodeIfPresent(Date.self, forKey: .workoutHistoryStart)) ?? nil
    }

    /// The memberwise init the rest of the app uses, which writing `init(from:)`
    /// suppresses.
    init() {}

    /// Where an anchored read of `kind` starts: `historyStart`, or for
    /// workouts the earlier of that and `workoutHistoryStart`.
    func readStart(for kind: String) -> Date {
        guard kind == "workout", let workouts = workoutHistoryStart else { return historyStart }
        return min(workouts, historyStart)
    }
}
/// What a change that would push the outbox past 50,000 records throws.
let outboxFullMessage = "Offline queue is full. Connect and sync before collecting more data."
@MainActor final class Outbox: ObservableObject {
    @Published private(set) var state: PersistedState
    private let url: URL
    /// Set by a deferred `change`, whose write `persistIfDirty()` owes the
    /// disk. Any immediate `change` clears it, because it writes the current
    /// state in full anyway — deferred removals included.
    private var dirty = false
    init(url: URL? = nil) throws {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        self.url = url ?? directory.appendingPathComponent("sync-state.json")
        try FileManager.default.createDirectory(at: self.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: self.url.path) {
            state = try JSONDecoder().decode(PersistedState.self, from: Data(contentsOf: self.url))
            if !state.motionGateOn {
                // Once: GPS sleeps when still on every phone now. Written
                // straight away so a later "off" in Settings sticks.
                state.location.motion.enabled = true
                state.motionGateOn = true
                try? write()
            }
            if !state.liveCadenceOn {
                state.location = LocationSettings.withLiveCadence(state.location)
                state.liveCadenceOn = true
                try? write()
            }
        } else { state = PersistedState() }
        var resource = URLResourceValues(); resource.isExcludedFromBackup = true
        var dir = self.url.deletingLastPathComponent(); try dir.setResourceValues(resource)
    }
    /// `persist: false` updates `state` and marks the outbox dirty WITHOUT
    /// writing — for removing a batch the server has already accepted, where
    /// a crash before the next write just re-sends it and the server upserts
    /// by id. Every other change (appends, anchors, settings, drops) must
    /// keep writing immediately, or a crash could lose collected records that
    /// exist nowhere else.
    func change(persist: Bool = true, _ transform: (inout PersistedState) throws -> Void) throws {
        var next = state; try transform(&next)
        let count = next.batches.reduce(0) { $0 + $1.health.count + $1.locations.count + $1.deleted.count }
        guard count <= 50000 else { throw CompanionError.message(outboxFullMessage) }
        // A failed write leaves the state exactly as it was, as before this
        // change: callers treat a throw as "not committed" and re-collect.
        let previous = state
        state = next
        if persist {
            do { try write() } catch { state = previous; throw error }
        } else { dirty = true }
    }
    /// Writes the current state once, if a deferred `change` left it dirty.
    /// Call at the end of a flush, periodically during a long one, and on
    /// backgrounding — the points a deferred removal must not outlive.
    func persistIfDirty() throws {
        guard dirty else { return }
        try write()
    }
    private func write() throws {
        let data = try JSONEncoder().encode(state)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        dirty = false
    }
    /// Resets the COMPANION's state. The site's connection cache is kept: it
    /// belongs to the other pairing, which disconnecting this one must not touch.
    func clear() throws { try change { let kept = $0.connections; $0 = PersistedState(); $0.connections = kept } }
}

/// Upload cadence is separate from Core Location's sensor/update frequency.
///
/// Every threshold in here used to be a literal. They come from settings now,
/// and the defaults reproduce those literals exactly, so an install that never
/// opens the settings screen behaves as it always did.
struct MovementPolicy {
    private(set) var moving = false
    private var lastMovement: Date?
    private var lastRecorded: Date?
    var settings: LocationSettings

    init(settings: LocationSettings = LocationSettings()) {
        self.settings = settings
    }

    /// `fromLast` is the distance from the last RECORDED point. Core Location
    /// has no distance filter any more (`EverydayRadio`), so "Move after" is
    /// kept here: a moving phone that has not gone that far waits, for a
    /// minute at most, so a queue of traffic is not a hole in the trail.
    mutating func shouldRecord(at time: Date, speed: Double, distance: Double, accuracy: Double, fromLast: Double? = nil) -> Bool {
        guard accuracy >= 0, accuracy <= settings.accuracyCeiling else { return false }
        let wasMoving = moving
        if speed >= settings.movingSpeed || distance > max(30, accuracy * 2) { moving = true; lastMovement = time }
        else if let lastMovement, time.timeIntervalSince(lastMovement) >= settings.stopThreshold { moving = false }
        let interval: TimeInterval = !moving ? settings.stationaryInterval
            : speed >= settings.vehicleSpeed ? min(settings.vehicleInterval, settings.movingInterval) : settings.movingInterval
        if let lastRecorded, wasMoving == moving {
            let since = time.timeIntervalSince(lastRecorded)
            guard since >= interval else { return false }
            if moving, let fromLast, fromLast < settings.movingDistanceFilter, since < Self.longestQuietWhileMoving { return false }
        }
        lastRecorded = time
        return true
    }

    private static let longestQuietWhileMoving: TimeInterval = 60
}

/// What Core Location is asked for while GPS is awake for everyday sharing.
///
/// From 2026-10-20 to 2026-12-25 a journey reached the family as a few seconds
/// of GPS every five minutes: 2–4% of the distance travelled had no points in
/// it before, 57–93% after. The blue location pill had been turned off, and an
/// app with a distance filter and no pill is suspended by iOS seconds after a
/// background wake, until the next significant change. Apple's rule
/// (developer.apple.com/forums/thread/726945) is no distance filter, or the
/// pill on. Both hold: the collector never sets a filter ("Move after" is
/// applied to what is recorded instead), and the pill is decided here. Close
/// tracking runs that way and streamed throughout; other developers report
/// either one alone falling short.
///
/// The pill is on only while the phone is on the move or settling. A phone
/// that has settled shows none (John, 2026-10-20), whether its GPS then sleeps
/// or something stops it sleeping.
struct EverydayRadio: Equatable {
    let accuracy: LocationAccuracy
    let showsPill: Bool
    let pausesAutomatically: Bool

    init(settings: LocationSettings, moving: Bool, settled: Bool) {
        accuracy = moving ? settings.movingAccuracy : settings.stationaryAccuracy
        showsPill = moving || !settled
        // iOS does not restart updates it has paused in the background. With
        // the motion gate on, the gate is what stops GPS, and it leaves
        // something behind to wake it.
        pausesAutomatically = settings.pausesAutomatically && !settings.motion.enabled
    }
}

// MARK: - Location settings
//
// Every constant that used to be hard-coded in `LocationCollector` and
// `MovementPolicy`. They are here, and persisted, because the honest way to find
// the right trade-off is to change one and watch what it costs — which needs the
// setting and the measurement in the same place.

/// How hard the phone works to know where it is.
///
/// `Best` runs the full GPS chip continuously and is the single most expensive
/// thing this app can do. Family location does not need it: ten metres is the
/// difference between "at the shops" and "at the shops".
enum LocationAccuracy: String, Codable, CaseIterable, Identifiable {
    case best, tenMetres, hundredMetres, kilometre
    var id: String { rawValue }

    var label: String {
        switch self {
        case .best: return "Best"
        case .tenMetres: return "10 m"
        case .hundredMetres: return "100 m"
        case .kilometre: return "1 km"
        }
    }

    /// What it costs, in words, because a menu of four values is not a frame.
    var cost: String {
        switch self {
        case .best: return "Full GPS. Most accurate, most battery."
        case .tenMetres: return "GPS with a looser fix. Enough to place somebody on a street."
        case .hundredMetres: return "Mostly wifi and cell. Enough to place somebody in an area."
        case .kilometre: return "Cell towers only. Barely costs anything."
        }
    }

    var coreLocationValue: CLLocationAccuracy {
        switch self {
        case .best: return kCLLocationAccuracyBest
        case .tenMetres: return kCLLocationAccuracyNearestTenMeters
        case .hundredMetres: return kCLLocationAccuracyHundredMeters
        case .kilometre: return kCLLocationAccuracyKilometer
        }
    }
}

/// What iOS is told the phone is doing, which decides how aggressively it may
/// optimise. `.other` is the least optimisable value there is — it tells the
/// system nothing, so it assumes the worst and keeps the radio warm.
enum LocationActivity: String, Codable, CaseIterable, Identifiable {
    case other, fitness, automotive, otherNavigation
    var id: String { rawValue }

    var label: String {
        switch self {
        case .other: return "Unspecified"
        case .fitness: return "On foot"
        case .automotive: return "Driving"
        case .otherNavigation: return "Other vehicle"
        }
    }

    var cost: String {
        switch self {
        case .other: return "Tells iOS nothing, so it cannot optimise. The current default."
        case .fitness: return "Lets iOS pause updates when you stop walking."
        case .automotive: return "Tuned for road speeds; pauses when parked."
        case .otherNavigation: return "For trains and boats."
        }
    }

    var coreLocationValue: CLActivityType {
        switch self {
        case .other: return .other
        case .fitness: return .fitness
        case .automotive: return .automotiveNavigation
        case .otherNavigation: return .otherNavigation
        }
    }
}

/// The levers on the motion gate.
///
/// Everything here is off by default, and that is deliberate: the shipped
/// `LocationSettings()` has to keep reproducing exactly what the app did before
/// this existed, or an upgrade silently changes how a family location app
/// behaves. The two cheaper presets turn it on; "Accurate" does not.
struct MotionSettings: Codable, Equatable {
    /// The master switch. Off means the app behaves exactly as it did before —
    /// continuous GPS, no sleeping, no geofence.
    var enabled = false

    // MARK: Going to sleep

    /// How long the phone has to be still before GPS is switched off. Longer
    /// than `stopThreshold` on purpose: dropping to cheap settings and dropping
    /// the sensor entirely are different sizes of decision.
    var sleepAfter: TimeInterval = 300
    /// The geofence's minimum radius. The actual radius is derived from the
    /// accuracy of the fix that placed it — an anchor smaller than the error in
    /// its own fix exits itself, and that is where a wake storm comes from.
    var anchorRadius: Double = 150
    /// The ceiling on that derivation, including the widening below.
    var maxAnchorRadius: Double = 1000
    /// More wakes than this in an hour and the anchor is widened automatically.
    /// The history screen shows the wake count that triggers it, so the lever
    /// and the evidence for moving it are two taps apart.
    var maxWakesPerHour = 6

    // MARK: Waking up

    /// How far back to read the motion log on waking. Short on purpose: the
    /// question is "is somebody moving NOW", and a window of hours would
    /// accumulate enough walking to answer yes every single time.
    var historyWindow: TimeInterval = 900
    /// Ignore classifications below this confidence. Low confidence is common
    /// and frequently wrong, and acting on it is most of a wake storm.
    var confidenceFloor: MotionConfidence = .medium
    /// Any driving or cycling in the most recent classification turns GPS on
    /// immediately, with no minimum duration — a geofence exit by car happens
    /// seconds after setting off, and that is exactly when location matters.
    var vehicleAlwaysWakes = true
    /// Travel totalled across the whole window that counts even once it has
    /// stopped. Catches "you drove here", where the anchor is now wrong.
    var travelMinimum: TimeInterval = 60
    /// Sustained walking that counts as going somewhere rather than crossing a
    /// room. This is the five-minutes-of-consistent-steps test, asked of the
    /// activity log rather than a step counter.
    var sustainedWalk: TimeInterval = 300
    /// Steps inside the recent burst window that count on their own. Catches
    /// somebody who has just set off and has not accumulated enough classified
    /// walking yet. Zero turns the test off.
    var stepBurst = 150
    var stepBurstWindow: TimeInterval = 120

    // MARK: What to keep

    /// Cheap and it wakes a suspended app on arriving and leaving. Costs
    /// essentially nothing; the reason it is a toggle at all is that it also
    /// produces wakes, and a wake budget is the thing being tuned.
    var visitMonitoring = true
    /// Record the one coarse fix taken to re-anchor after a blip, so a long
    /// sleep is not a hole in the record. It is already being paid for.
    var coarseOnBlip = true

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = MotionSettings()
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? d.enabled
        sleepAfter = try c.decodeIfPresent(TimeInterval.self, forKey: .sleepAfter) ?? d.sleepAfter
        anchorRadius = try c.decodeIfPresent(Double.self, forKey: .anchorRadius) ?? d.anchorRadius
        maxAnchorRadius = try c.decodeIfPresent(Double.self, forKey: .maxAnchorRadius) ?? d.maxAnchorRadius
        maxWakesPerHour = try c.decodeIfPresent(Int.self, forKey: .maxWakesPerHour) ?? d.maxWakesPerHour
        historyWindow = try c.decodeIfPresent(TimeInterval.self, forKey: .historyWindow) ?? d.historyWindow
        confidenceFloor = try c.decodeIfPresent(MotionConfidence.self, forKey: .confidenceFloor) ?? d.confidenceFloor
        vehicleAlwaysWakes = try c.decodeIfPresent(Bool.self, forKey: .vehicleAlwaysWakes) ?? d.vehicleAlwaysWakes
        travelMinimum = try c.decodeIfPresent(TimeInterval.self, forKey: .travelMinimum) ?? d.travelMinimum
        sustainedWalk = try c.decodeIfPresent(TimeInterval.self, forKey: .sustainedWalk) ?? d.sustainedWalk
        stepBurst = try c.decodeIfPresent(Int.self, forKey: .stepBurst) ?? d.stepBurst
        stepBurstWindow = try c.decodeIfPresent(TimeInterval.self, forKey: .stepBurstWindow) ?? d.stepBurstWindow
        visitMonitoring = try c.decodeIfPresent(Bool.self, forKey: .visitMonitoring) ?? d.visitMonitoring
        coarseOnBlip = try c.decodeIfPresent(Bool.self, forKey: .coarseOnBlip) ?? d.coarseOnBlip
    }

    init(enabled: Bool = true,
         sleepAfter: TimeInterval = 300,
         anchorRadius: Double = 150,
         maxAnchorRadius: Double = 1000,
         maxWakesPerHour: Int = 6,
         historyWindow: TimeInterval = 900,
         confidenceFloor: MotionConfidence = .medium,
         vehicleAlwaysWakes: Bool = true,
         travelMinimum: TimeInterval = 60,
         sustainedWalk: TimeInterval = 300,
         stepBurst: Int = 150,
         stepBurstWindow: TimeInterval = 120,
         visitMonitoring: Bool = true,
         coarseOnBlip: Bool = true) {
        self.enabled = enabled
        self.sleepAfter = sleepAfter
        self.anchorRadius = anchorRadius
        self.maxAnchorRadius = maxAnchorRadius
        self.maxWakesPerHour = maxWakesPerHour
        self.historyWindow = historyWindow
        self.confidenceFloor = confidenceFloor
        self.vehicleAlwaysWakes = vehicleAlwaysWakes
        self.travelMinimum = travelMinimum
        self.sustainedWalk = sustainedWalk
        self.stepBurst = stepBurst
        self.stepBurstWindow = stepBurstWindow
        self.visitMonitoring = visitMonitoring
        self.coarseOnBlip = coarseOnBlip
    }
}

struct LocationSettings: Codable, Equatable {
    /// Accuracy asked for while moving, and while stopped. Two values because
    /// the whole point is that standing still does not need a GPS fix.
    var movingAccuracy: LocationAccuracy = .best
    var stationaryAccuracy: LocationAccuracy = .hundredMetres
    /// Metres from the last recorded point before a moving phone records
    /// another. Not given to Core Location: see `EverydayRadio`. The stopped
    /// one is kept so saved settings and presets still read the same.
    var movingDistanceFilter: Double = 10
    var stationaryDistanceFilter: Double = 30
    /// How often a point is RECORDED. Separate from how often the sensor reports.
    var movingInterval: TimeInterval = 5
    var stationaryInterval: TimeInterval = 600
    /// At or above `vehicleSpeed` (m/s) a point is recorded this often: a
    /// point a second in a car is what harsh braking is read from, and what
    /// makes the family's map move smoothly (John, 2026-11-01).
    var vehicleInterval: TimeInterval = 1
    var vehicleSpeed: Double = 8
    /// Still for this long and the phone is considered stopped.
    var stopThreshold: TimeInterval = 180
    /// Above this speed (m/s) the phone is considered moving.
    var movingSpeed: Double = 0.8
    /// Fixes looser than this many metres are discarded rather than recorded.
    var accuracyCeiling: Double = 100
    /// The timer that asks for a fix while the app is running. This is the
    /// biggest single lever in here and the least obvious: at 60 seconds it
    /// forces a fresh fix every minute even when stationary and only recording
    /// every ten. Zero turns it off entirely and leaves Core Location to report
    /// when it has something.
    var heartbeatInterval: TimeInterval = 60
    var activity: LocationActivity = .other
    /// Let iOS stop the radio when it decides nothing is happening.
    var pausesAutomatically = true
    /// The cheap fallback that wakes a suspended app when you change city.
    var significantChangeMonitoring = true
    /// Let movement decide when GPS is needed, instead of running GPS to find
    /// out. On in every preset: GPS always sleeps when still (John,
    /// 2026-10-15) and wakes on leaving the anchor.
    var motion = MotionSettings()

    /// Named starting points. A row of sliders with no frame is the failure
    /// /health names for a header figure — these say what a combination IS.
    enum Preset: String, CaseIterable, Identifiable {
        case saver, balanced, accurate
        var id: String { rawValue }

        var label: String {
            switch self {
            case .saver: return "Battery saver"
            case .balanced: return "Balanced"
            case .accurate: return "Accurate"
            }
        }

        var detail: String {
            switch self {
            case .saver:
                return "Cell and wifi only, no heartbeat, iOS free to pause. GPS sleeps after three minutes still and needs real, sustained movement to come back. Expect a position within a few hundred metres, minutes old."
            case .balanced:
                return "GPS to ten metres while moving, cheap fixes when stopped, heartbeat every five minutes. GPS sleeps after five minutes still and wakes on movement the motion chip already recorded."
            case .accurate:
                return "Full GPS while moving and a fix every minute. GPS sleeps after five minutes still and wakes when you leave, as in Balanced. The most expensive of the three."
            }
        }

        var settings: LocationSettings {
            switch self {
            case .saver:
                return LocationSettings(
                    movingAccuracy: .hundredMetres, stationaryAccuracy: .kilometre,
                    movingDistanceFilter: 100, stationaryDistanceFilter: 500,
                    movingInterval: 300, stationaryInterval: 1800, vehicleInterval: 300,
                    stopThreshold: 300, movingSpeed: 1.2, accuracyCeiling: 500,
                    heartbeatInterval: 0, activity: .fitness,
                    pausesAutomatically: true, significantChangeMonitoring: true,
                    // Sleeps quickly and is hard to wake: a wider anchor, a
                    // higher step bar and only movement Core Motion is sure
                    // about. The trade is latency — you will be a minute or two
                    // late noticing somebody has set off.
                    motion: MotionSettings(
                        enabled: true, sleepAfter: 180, anchorRadius: 250,
                        maxWakesPerHour: 4, confidenceFloor: .high,
                        sustainedWalk: 300, stepBurst: 250))
            case .balanced:
                return LocationSettings(
                    movingAccuracy: .tenMetres, stationaryAccuracy: .hundredMetres,
                    movingDistanceFilter: 25, stationaryDistanceFilter: 100,
                    movingInterval: 60, stationaryInterval: 900, vehicleInterval: 5,
                    stopThreshold: 240, movingSpeed: 0.8, accuracyCeiling: 150,
                    heartbeatInterval: 300, activity: .fitness,
                    pausesAutomatically: true, significantChangeMonitoring: true,
                    motion: MotionSettings(enabled: true))
            case .accurate:
                // The shipped default. Once GPS-all-day; now the motion gate
                // is on here too (John, 2026-10-15: "always sleep the GPS when
                // still"), which `PersistedState.motionGateOn` applied once to
                // phones that already had settings saved.
                return LocationSettings()
            }
        }
    }

    /// Saved settings from before the car cadence existed, moved onto it
    /// once (`PersistedState.liveCadenceOn`). The old Accurate default
    /// recorded every 30 s while moving; a saver or balanced preset gets its
    /// own car cadence, so it is still recognised as that preset. Anything
    /// else changed by hand keeps its moving cadence. PURE.
    static func withLiveCadence(_ old: LocationSettings) -> LocationSettings {
        var s = old
        for preset in [Preset.saver, .balanced] {
            var was = preset.settings
            was.vehicleInterval = s.vehicleInterval
            if was == s { return preset.settings }
        }
        if s.movingInterval == 30 { s.movingInterval = LocationSettings().movingInterval; return s }
        // A cadence set by hand stays that cadence in a car too.
        s.vehicleInterval = s.movingInterval
        return s
    }

    /// Which preset this matches, or nil once a value has been changed by hand.
    var matchingPreset: Preset? {
        Preset.allCases.first { $0.settings == self }
    }

    /// Same reasoning as `PersistedState.init(from:)`: a field added here later
    /// must not make a stored settings blob undecodable, which would take the
    /// whole state file — queue included — down with it.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = LocationSettings()
        movingAccuracy = try c.decodeIfPresent(LocationAccuracy.self, forKey: .movingAccuracy) ?? d.movingAccuracy
        stationaryAccuracy = try c.decodeIfPresent(LocationAccuracy.self, forKey: .stationaryAccuracy) ?? d.stationaryAccuracy
        movingDistanceFilter = try c.decodeIfPresent(Double.self, forKey: .movingDistanceFilter) ?? d.movingDistanceFilter
        stationaryDistanceFilter = try c.decodeIfPresent(Double.self, forKey: .stationaryDistanceFilter) ?? d.stationaryDistanceFilter
        movingInterval = try c.decodeIfPresent(TimeInterval.self, forKey: .movingInterval) ?? d.movingInterval
        stationaryInterval = try c.decodeIfPresent(TimeInterval.self, forKey: .stationaryInterval) ?? d.stationaryInterval
        vehicleInterval = try c.decodeIfPresent(TimeInterval.self, forKey: .vehicleInterval) ?? d.vehicleInterval
        vehicleSpeed = try c.decodeIfPresent(Double.self, forKey: .vehicleSpeed) ?? d.vehicleSpeed
        stopThreshold = try c.decodeIfPresent(TimeInterval.self, forKey: .stopThreshold) ?? d.stopThreshold
        movingSpeed = try c.decodeIfPresent(Double.self, forKey: .movingSpeed) ?? d.movingSpeed
        accuracyCeiling = try c.decodeIfPresent(Double.self, forKey: .accuracyCeiling) ?? d.accuracyCeiling
        heartbeatInterval = try c.decodeIfPresent(TimeInterval.self, forKey: .heartbeatInterval) ?? d.heartbeatInterval
        activity = try c.decodeIfPresent(LocationActivity.self, forKey: .activity) ?? d.activity
        pausesAutomatically = try c.decodeIfPresent(Bool.self, forKey: .pausesAutomatically) ?? d.pausesAutomatically
        significantChangeMonitoring = try c.decodeIfPresent(Bool.self, forKey: .significantChangeMonitoring) ?? d.significantChangeMonitoring
        motion = try c.decodeIfPresent(MotionSettings.self, forKey: .motion) ?? d.motion
    }

    init(movingAccuracy: LocationAccuracy = .best,
         stationaryAccuracy: LocationAccuracy = .hundredMetres,
         movingDistanceFilter: Double = 10,
         stationaryDistanceFilter: Double = 30,
         movingInterval: TimeInterval = 5,
         stationaryInterval: TimeInterval = 600,
         vehicleInterval: TimeInterval = 1,
         vehicleSpeed: Double = 8,
         stopThreshold: TimeInterval = 180,
         movingSpeed: Double = 0.8,
         accuracyCeiling: Double = 100,
         heartbeatInterval: TimeInterval = 60,
         activity: LocationActivity = .other,
         pausesAutomatically: Bool = true,
         significantChangeMonitoring: Bool = true,
         motion: MotionSettings = MotionSettings()) {
        self.movingAccuracy = movingAccuracy
        self.stationaryAccuracy = stationaryAccuracy
        self.movingDistanceFilter = movingDistanceFilter
        self.stationaryDistanceFilter = stationaryDistanceFilter
        self.movingInterval = movingInterval
        self.stationaryInterval = stationaryInterval
        self.vehicleInterval = vehicleInterval
        self.vehicleSpeed = vehicleSpeed
        self.stopThreshold = stopThreshold
        self.movingSpeed = movingSpeed
        self.accuracyCeiling = accuracyCeiling
        self.heartbeatInterval = heartbeatInterval
        self.activity = activity
        self.pausesAutomatically = pausesAutomatically
        self.significantChangeMonitoring = significantChangeMonitoring
        self.motion = motion
    }
}

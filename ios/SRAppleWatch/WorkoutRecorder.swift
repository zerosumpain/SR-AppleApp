import CoreLocation
import CoreMotion
import HealthKit
import SwiftUI
import WatchKit

/// Everything on the screen during a workout, as of the last second.
struct WorkoutFigures: Equatable {
    var elapsed: Double = 0
    var bpm: Double?
    var bpmMean: Double?
    var bpmMax: Double?
    var kcal: Double?
    var metres: Double = 0
    /// Seconds a kilometre.
    var pace: Double?
    /// Metres a second.
    var speed: Double?
    var speedMax: Double = 0
    /// Steps a minute, or turns of the pedals.
    var cadence: Double?
    var power: Double?
    /// Metres.
    var stride: Double?
    /// Centimetres up and down with each step.
    var bounce: Double?
    /// Milliseconds each foot is down.
    var contact: Double?
    var climb: Double = 0
    var altitude: Double?
    /// Up or down from where it started, by the barometer.
    var height: Double?
    /// How many metres out a fix may be. Nil is none yet.
    var fix: Double?
    var zones = ZoneClock()
    var splits: [SplitBook.Split] = []

    var sample: WorkoutSample {
        WorkoutSample(at: elapsed, metres: metres, bpm: bpm, pace: pace, cadence: cadence, power: power, height: height)
    }

    var paceMean: Double? { metres > 50 ? elapsed / metres * 1000 : nil }
    var speedMean: Double? { metres > 50 && elapsed > 0 ? metres / elapsed : nil }
}

/// Records a workout on the Watch: the sensors through a HealthKit workout
/// session, the route from the Watch's own GPS, the climb from its barometer.
/// The result is an ordinary workout in Apple Health, so the iPhone uploads it
/// to the site as it does any other, and nothing here talks to the site.
///
/// A second at a time it asks `WorkoutGuide` whether anything needs saying.
@MainActor
final class WorkoutRecorder: NSObject, ObservableObject {
    static let shared = WorkoutRecorder()

    enum Stage: Equatable {
        case idle, asking, counting(Int), running, paused, saving, saved, failed(String)
    }

    @Published private(set) var stage: Stage = .idle
    @Published private(set) var choice: WorkoutChoice?
    @Published private(set) var guide: WorkoutGuide?
    @Published private(set) var now = WorkoutFigures()
    /// What the line is drawn from.
    @Published private(set) var story = WorkoutStory()
    /// Where it has been, a fix every few metres.
    private(set) var track: [(lat: Double, lon: Double)] = []
    /// The segments round about, and how it stands on the one that matters.
    @Published private(set) var chase = SegmentChase()
    @Published private(set) var standing: SegmentChase.Standing?
    /// Being led back the way it came.
    @Published private(set) var home: WayHome?
    /// Which way the wrist points, in degrees from north, while it is.
    @Published private(set) var facing: Double?
    @Published private(set) var liftsDone: Set<Int> = []
    /// The last thing said, on the screen for a few seconds.
    @Published private(set) var cue: WorkoutGuide.Cue?

    private let store = HKHealthStore()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var route: HKWorkoutRouteBuilder?
    private var workout: HKWorkout?
    private let place = WorkoutPlace()
    private let altimeter = CMAltimeter()
    private let pedometer = CMPedometer()

    private var timer: Timer?
    private var lastAt: Double = 0
    private var pace = PaceWindow()
    private var book = SplitBook(every: 1000)
    private var climb = ClimbCounter()
    private var steps: Double?
    /// The ground covered by the fixes alone, for a ride Health measures nothing for.
    private var gpsMetres: Double = 0
    private var lastFix: CLLocation?
    private var keeping = true
    private var finishing = false
    private var askingSegments = false
    private var askSegmentsAt = Date.distantPast
    private var cueTask: Task<Void, Never>?

    var isOn: Bool { stage != .idle }
    var heartMax: Double { choice?.heartMax ?? 190 }

    // MARK: - What is asked for

    private static func quantities(_ ids: [HKQuantityTypeIdentifier]) -> Set<HKQuantityType> { Set(ids.map { HKQuantityType($0) }) }

    private static let runForm: [HKQuantityTypeIdentifier] = [
        .runningSpeed, .runningPower, .runningStrideLength, .runningVerticalOscillation, .runningGroundContactTime,
    ]
    private static let rideForm: [HKQuantityTypeIdentifier] = [.cyclingSpeed, .cyclingPower, .cyclingCadence]

    private static var writes: Set<HKSampleType> {
        var types: Set<HKSampleType> = [
            .workoutType(), HKSeriesType.workoutRoute(),
            HKQuantityType(.distanceWalkingRunning), HKQuantityType(.distanceCycling),
        ]
        if #available(watchOS 11.0, *) { types.insert(HKQuantityType(.workoutEffortScore)) }
        return types
    }

    private static var reads: Set<HKObjectType> {
        let ids: [HKQuantityTypeIdentifier] = [
            .heartRate, .activeEnergyBurned, .basalEnergyBurned, .stepCount, .distanceWalkingRunning, .distanceCycling, .physicalEffort,
        ] + runForm + rideForm
        var types: Set<HKObjectType> = [.workoutType(), .activitySummaryType(), HKCharacteristicType(.dateOfBirth)]
        quantities(ids).forEach { types.insert($0) }
        return types
    }

    // MARK: - Start

    func start(_ wanted: WorkoutChoice) {
        guard stage == .idle else { return }
        forget()
        choice = wanted
        stage = .asking
        Task { await begin(wanted) }
    }

    private func begin(_ wanted: WorkoutChoice) async {
        guard HKHealthStore.isHealthDataAvailable() else { return fail("This Watch has no Apple Health.") }
        do {
            try await store.requestAuthorization(toShare: Self.writes, read: Self.reads)
        } catch {
            return fail("Apple Health could not be asked. \(error.localizedDescription)")
        }
        guard store.authorizationStatus(for: .workoutType()) == .sharingAuthorized else {
            return fail("SR isn’t allowed to save workouts. Turn Workouts on for SR in the Watch’s Settings, under Health, Apps.")
        }
        var choice = wanted
        if choice.heartMax == nil { choice.heartMax = heartMaxByAge() }
        self.choice = choice
        ready(choice)
        if outdoors(choice) { await place.ask() }

        do {
            let configuration = HKWorkoutConfiguration()
            configuration.activityType = choice.sport.activity
            configuration.locationType = choice.sport.travels ? (choice.indoors ? .indoor : .outdoor) : .indoor
            let session = try HKWorkoutSession(healthStore: store, configuration: configuration)
            adopt(session)
            // The sensors and the GPS warm up through the count, so the first
            // figure is there when the running starts.
            session.prepare()
            startSensors(choice)
            for n in [3, 2, 1] {
                stage = .counting(n)
                WKInterfaceDevice.current().play(.click)
                try await Task.sleep(for: .seconds(1))
            }
            let at = Date()
            session.startActivity(with: at)
            try await builder?.beginCollection(at: at)
            stage = .running
            startTicking()
        } catch {
            session?.end()
            stopSensors()
            fail("The workout could not start. \(error.localizedDescription)")
        }
    }

    private func ready(_ choice: WorkoutChoice) {
        let defaults = UserDefaults.standard
        guide = WorkoutGuide(choice, settings: .init(
            corrections: defaults.object(forKey: WorkoutSetting.corrections) as? Bool ?? true,
            splits: defaults.object(forKey: WorkoutSetting.splits) as? Bool ?? true
        ))
        book = SplitBook(every: choice.sport.isRide ? 5000 : 1000)
        pace = PaceWindow(window: choice.sport.isRide ? 15 : 30)
    }

    private func adopt(_ session: HKWorkoutSession) {
        let builder = session.associatedWorkoutBuilder()
        let source = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: session.workoutConfiguration)
        let sport = choice?.sport ?? .other
        var extra: [HKQuantityTypeIdentifier] = [.physicalEffort]
        if sport.isRun { extra += Self.runForm }
        if sport.isRide { extra += Self.rideForm }
        if sport.onFoot { extra.append(.stepCount) }
        for type in Self.quantities(extra) { source.enableCollection(for: type, predicate: nil) }
        builder.dataSource = source
        session.delegate = self
        builder.delegate = self
        self.session = session
        self.builder = builder
        if let choice, outdoors(choice) {
            // Joined to the workout by itself when that is finished.
            route = builder.seriesBuilder(for: HKSeriesType.workoutRoute()) as? HKWorkoutRouteBuilder
        }
    }

    private func outdoors(_ choice: WorkoutChoice) -> Bool { choice.sport.travels && !choice.indoors }

    private func heartMaxByAge() -> Double? {
        guard let born = (try? store.dateOfBirthComponents())?.year else { return nil }
        return 208 - 0.7 * Double(Calendar.current.component(.year, from: Date()) - born)
    }

    private func fail(_ why: String) {
        stage = .failed(why)
        WKInterfaceDevice.current().play(.failure)
    }

    // MARK: - Sensors

    private func startSensors(_ choice: WorkoutChoice) {
        if outdoors(choice) {
            place.onFixes = { [weak self] in self?.took($0) }
            place.onFacing = { [weak self] in self?.facing = $0 }
            place.start()
            if CMAltimeter.isRelativeAltitudeAvailable() {
                altimeter.startRelativeAltitudeUpdates(to: .main) { [weak self] data, _ in
                    guard let height = data?.relativeAltitude.doubleValue else { return }
                    Task { @MainActor in
                        guard let self, self.stage == .running else { return }
                        self.climb.add(height)
                        self.now.height = height
                    }
                }
            }
        }
        if choice.sport.onFoot, CMPedometer.isCadenceAvailable() {
            pedometer.startUpdates(from: Date()) { [weak self] data, _ in
                let cadence = data?.currentCadence?.doubleValue
                Task { @MainActor in self?.steps = cadence.map { $0 * 60 } }
            }
        }
    }

    private func stopSensors() {
        place.stop()
        altimeter.stopRelativeAltitudeUpdates()
        pedometer.stopUpdates()
        timer?.invalidate()
        timer = nil
    }

    private func took(_ fixes: [CLLocation]) {
        // A fix from before the start, or one that could be streets away, would
        // draw a line through houses.
        let good = fixes.filter { $0.horizontalAccuracy >= 0 && $0.horizontalAccuracy <= 50 && -$0.timestamp.timeIntervalSinceNow < 10 }
        guard let latest = good.last else { return }
        now.fix = latest.horizontalAccuracy
        if latest.verticalAccuracy > 0 { now.altitude = latest.altitude }
        guard stage == .running else { return }
        for fix in good {
            if let lastFix { gpsMetres += fix.distance(from: lastFix) }
            lastFix = fix
            if track.last.map({ CLLocation(latitude: $0.lat, longitude: $0.lon).distance(from: fix) > 8 }) ?? true {
                track.append((fix.coordinate.latitude, fix.coordinate.longitude))
            }
        }
        route?.insertRouteData(good) { _, _ in }
        for fix in good where fix.horizontalAccuracy <= 30 {
            let (lat, lon) = (fix.coordinate.latitude, fix.coordinate.longitude)
            chase.add(lat: lat, lon: lon, at: fix.timestamp.timeIntervalSince1970).map(\.cue).forEach(give)
            if var way = home {
                let said = way.add(lat: lat, lon: lon)
                home = way
                said.map(\.cue).forEach(give)
                if way.arrived { leave() }
            }
        }
        askForSegments(latest)
    }

    /// Only the iPhone can ask the site. Without it there are none, and the rest
    /// of the workout is none the worse.
    private func askForSegments(_ here: CLLocation) {
        guard let sport = choice?.sport, !askingSegments, Date() > askSegmentsAt,
              chase.wantsMore(lat: here.coordinate.latitude, lon: here.coordinate.longitude) else { return }
        askingSegments = true
        Task {
            let (lat, lon) = (here.coordinate.latitude, here.coordinate.longitude)
            let reply = await WatchModel.shared.tell(.segments(lat: lat, lon: lon, sport: sport.rawValue), within: 20)
            askingSegments = false
            askSegmentsAt = Date().addingTimeInterval(90)
            // It may have been ended, or another begun, in the meantime.
            guard isOn, choice?.sport == sport, let found = reply?.data.flatMap(SegmentPack.unpack) else { return }
            chase.take(found, lat: lat, lon: lon)
        }
    }

    // MARK: - Back the way it came

    var canGoHome: Bool { choice.map(outdoors) == true && track.count > 5 }

    func toggleHome() {
        if home != nil { return leave() }
        guard let way = WayHome(track: track) else { return }
        home = way
        place.face(true)
        keepStory()
        give(.init(kind: .way, say: "Follow the arrow. It’s \(WayHome.spell(way.length)) back the way you came.", word: "Way back", line: "\(WayHome.words(way.length)) the way you came"))
    }

    private func leave() {
        home = nil
        facing = nil
        place.face(false)
        keepStory()
    }

    // MARK: - Coached from here

    func coach(_ effort: WorkoutGuide.Effort?) {
        guard var guide, stage == .running || stage == .paused else { return }
        let cues = guide.coach(effort, at: now.elapsed)
        self.guide = guide
        story.entered(guide.index, at: guide.stepBegan)
        cues.forEach(give)
        keep()
    }

    // MARK: - A second going by

    private func startTicking() {
        timer?.invalidate()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        guard stage == .running, let builder, let choice, var guide else { return }
        let at = builder.elapsedTime
        let dt = at - lastAt
        lastAt = at

        var n = now
        n.elapsed = at
        let beats = HKUnit.count().unitDivided(by: .minute())
        n.bpm = latest(.heartRate, beats, within: 15)
        let heart = builder.statistics(for: HKQuantityType(.heartRate))
        n.bpmMean = heart?.averageQuantity()?.doubleValue(for: beats)
        n.bpmMax = heart?.maximumQuantity()?.doubleValue(for: beats)
        n.zones.add(dt, bpm: n.bpm, max: heartMax)
        n.kcal = builder.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie())

        var split: SplitBook.Split?
        if choice.sport.travels {
            let measured = healthMetres(choice.sport)
            n.metres = measured > 0 || gpsMetres < 100 ? measured : gpsMetres
            pace.add(at: at, metres: n.metres)
            n.speed = pace.speed
            n.pace = pace.pace
            n.speedMax = max(n.speedMax, n.speed ?? 0)
            n.climb = climb.up
            split = book.add(at: at, dt: dt, metres: n.metres, bpm: n.bpm)
            n.splits = book.splits
        }
        if choice.sport.onFoot { n.cadence = steps }
        if choice.sport.isRun {
            n.power = latest(.runningPower, .watt(), within: 20)
            n.stride = latest(.runningStrideLength, .meter(), within: 20)
            n.bounce = latest(.runningVerticalOscillation, .meterUnit(with: .centi), within: 20)
            n.contact = latest(.runningGroundContactTime, .secondUnit(with: .milli), within: 20)
        }
        if choice.sport.isRide {
            n.power = latest(.cyclingPower, .watt(), within: 20)
            n.cadence = latest(.cyclingCadence, beats, within: 20)
        }
        now = n
        standing = chase.standing(at: Date().timeIntervalSince1970, speed: n.speed)

        let cues = guide.tick(.init(at: at, bpm: n.bpm, pace: n.pace, split: split))
        self.guide = guide
        story.entered(guide.index, at: guide.stepBegan)
        story.add(n.sample)
        cues.forEach(give)
        if Int(at) % 15 == 0 { keep() }
        if Int(at) % 60 == 0 { keepStory() }
    }

    private func latest(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, within seconds: Double) -> Double? {
        guard let stats = builder?.statistics(for: HKQuantityType(id)), let quantity = stats.mostRecentQuantity() else { return nil }
        if let when = stats.mostRecentQuantityDateInterval(), -when.end.timeIntervalSinceNow > seconds { return nil }
        return quantity.doubleValue(for: unit)
    }

    private func healthMetres(_ sport: WristSport) -> Double {
        builder?.statistics(for: sport.distance)?.sumQuantity()?.doubleValue(for: .meter()) ?? 0
    }

    private func give(_ cue: WorkoutGuide.Cue) {
        WKInterfaceDevice.current().play(cue.kind.tap)
        self.cue = cue
        cueTask?.cancel()
        cueTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self?.cue = nil
        }
        if let say = cue.say { WatchVoice.shared.say(say) }
    }

    /// Seen, and out of the way.
    func seen() {
        cueTask?.cancel()
        cue = nil
    }

    func toggleLift(_ i: Int) {
        if liftsDone.remove(i) == nil { liftsDone.insert(i) }
    }

    func skipStep() {
        guard var guide, stage == .running else { return }
        let cues = guide.skip(at: now.elapsed)
        self.guide = guide
        story.entered(guide.index, at: guide.stepBegan)
        cues.forEach(give)
    }

    // MARK: - Pause and end

    func togglePause() {
        if stage == .running { session?.pause() } else if stage == .paused { session?.resume() }
    }

    private func settled(_ state: HKWorkoutSessionState, at: Date) {
        switch state {
        case .paused where stage == .running:
            stage = .paused
            pace.clear()
            climb.restart()
            lastFix = nil
            now.pace = nil
            now.speed = nil
            keep()
        case .running where stage == .paused:
            stage = .running
            WKInterfaceDevice.current().play(.start)
        // Stopped by the button, or ended by the system because another app
        // started a workout. Either way what there is is kept.
        case .stopped, .ended:
            Task { await finish(at: at) }
        default: break
        }
    }

    func end(save: Bool) {
        guard stage == .running || stage == .paused else { return }
        keeping = save
        stage = .saving
        stopSensors()
        WKInterfaceDevice.current().play(.stop)
        let at = Date()
        session?.stopActivity(with: at)
        Task {
            // If the session never says it stopped.
            try? await Task.sleep(for: .seconds(4))
            await finish(at: at)
        }
    }

    private func finish(at: Date) async {
        guard !finishing, let session, let builder else { return }
        finishing = true
        stage = .saving
        stopSensors()
        Self.defaults.removeObject(forKey: Self.keptKey)
        try? FileManager.default.removeItem(at: Self.storyFile)
        guard keeping else {
            builder.discardWorkout()
            session.end()
            close()
            return
        }
        do {
            try await builder.endCollection(at: at)
            await addDistance(to: builder, until: at)
            try? await builder.addMetadata(metadata())
            workout = try await builder.finishWorkout()
            session.end()
            stage = .saved
            WKInterfaceDevice.current().play(.success)
            // It reaches the iPhone's Health by itself. This is so it goes on to
            // the site now and not within the hour.
            WatchModel.shared.pass(.syncNow)
        } catch {
            session.end()
            fail("It could not be saved to Apple Health. \(error.localizedDescription)")
        }
    }

    private func metadata() -> [String: Any] {
        guard let choice else { return [:] }
        var out: [String: Any] = [HKMetadataKeyIndoorWorkout: choice.indoors]
        if outdoors(choice), climb.up > 0 { out[HKMetadataKeyElevationAscended] = HKQuantity(unit: .meter(), doubleValue: climb.up) }
        return out
    }

    /// Where Health measured no distance and the GPS did, the workout gets that.
    private func addDistance(to builder: HKLiveWorkoutBuilder, until: Date) async {
        guard let sport = choice?.sport, sport.travels, healthMetres(sport) <= 0, gpsMetres > 100, let from = builder.startDate else { return }
        let sample = HKQuantitySample(type: sport.distance, quantity: HKQuantity(unit: .meter(), doubleValue: gpsMetres), start: from, end: until)
        try? await builder.addSamples([sample])
    }

    /// How hard it felt, 1 to 10, where Apple Health keeps it. The coach weighs
    /// a session by it.
    var takesEffort: Bool {
        #if DEBUG
        if WorkoutDemo.name != nil { return true }
        #endif
        if #available(watchOS 11.0, *) { return workout != nil }
        return false
    }

    func rate(_ effort: Int) {
        guard #available(watchOS 11.0, *), let workout, (1...10).contains(effort) else { return }
        let sample = HKQuantitySample(type: HKQuantityType(.workoutEffortScore),
                                      quantity: HKQuantity(unit: .appleEffortScore(), doubleValue: Double(effort)),
                                      start: workout.startDate, end: workout.endDate)
        store.relateWorkoutEffortSample(sample, with: workout, activity: nil) { _, _ in }
    }

    /// Done with the summary, or with what went wrong.
    func close() {
        forget()
        stage = .idle
    }

    private func forget() {
        stopSensors()
        (session, builder, route, workout) = (nil, nil, nil, nil)
        (choice, guide, cue) = (nil, nil, nil)
        now = WorkoutFigures()
        (story, track, liftsDone) = (WorkoutStory(), [], [])
        (lastAt, gpsMetres, steps, lastFix) = (0, 0, nil, nil)
        (chase, standing, home, facing) = (SegmentChase(), nil, nil, nil)
        askSegmentsAt = .distantPast
        climb = ClimbCounter()
        (keeping, finishing) = (true, false)
    }

    // MARK: - A restart in the middle

    /// What HealthKit doesn't keep for us.
    private struct Kept: Codable {
        let choice: WorkoutChoice
        let guide: WorkoutGuide
        let book: SplitBook
        let climb: ClimbCounter
        let zones: ZoneClock
        let gpsMetres: Double
        let speedMax: Double
    }

    /// Longer, so it's put away less often. Losing the last minute of a drawing is no loss.
    private struct KeptStory: Codable {
        let story: WorkoutStory
        let track: [[Double]]
        let lifts: Set<Int>
        /// Somebody lost is still lost after a crash.
        let home: WayHome?
    }

    private static let keptKey = "workout.kept"
    /// A file and not a default: after hours on a bike it can be a megabyte.
    private static let storyFile = URL.cachesDirectory.appending(path: "workout-story.json")
    private static let defaults = UserDefaults.standard

    private func keep() {
        guard let choice, let guide else { return }
        let kept = Kept(choice: choice, guide: guide, book: book, climb: climb, zones: now.zones, gpsMetres: gpsMetres, speedMax: now.speedMax)
        Self.defaults.set(try? JSONEncoder().encode(kept), forKey: Self.keptKey)
    }

    private func keepStory() {
        let kept = KeptStory(story: story, track: track.map { [$0.lat, $0.lon] }, lifts: liftsDone, home: home)
        try? JSONEncoder().encode(kept).write(to: Self.storyFile, options: .atomic)
    }

    /// watchOS opens the app again after a crash with the workout still going.
    func recover() {
        store.recoverActiveWorkoutSession { [weak self] session, _ in
            guard let session else { return }
            Task { @MainActor in self?.carryOn(session) }
        }
    }

    private func carryOn(_ session: HKWorkoutSession) {
        guard stage == .idle else { return }
        forget()
        let kept = Self.defaults.data(forKey: Self.keptKey).flatMap { try? JSONDecoder().decode(Kept.self, from: $0) }
        let configuration = session.workoutConfiguration
        let choice = kept?.choice ?? .free(WristSport(activity: configuration.activityType), indoors: configuration.locationType == .indoor,
                                           minutes: nil, easy: false, heart: nil)
        self.choice = choice
        ready(choice)
        adopt(session)
        if let kept {
            guide = kept.guide
            book = kept.book
            climb = kept.climb
            climb.restart()
            now.zones = kept.zones
            now.speedMax = kept.speedMax
            gpsMetres = kept.gpsMetres
        }
        if let data = try? Data(contentsOf: Self.storyFile), let kept = try? JSONDecoder().decode(KeptStory.self, from: data) {
            story = kept.story
            track = kept.track.compactMap { $0.count == 2 ? ($0[0], $0[1]) : nil }
            liftsDone = kept.lifts
            home = kept.home
        }
        lastAt = builder?.elapsedTime ?? 0
        startSensors(choice)
        if home != nil { place.face(true) }
        stage = session.state == .paused ? .paused : .running
        startTicking()
    }

    #if DEBUG
    /// A screen with figures on it, for the simulator, which has no heart and
    /// goes nowhere. See `WorkoutDemo`.
    func pretend(_ choice: WorkoutChoice, guide: WorkoutGuide?, now: WorkoutFigures, story: WorkoutStory, track: [(lat: Double, lon: Double)], lifts: Set<Int>, cue: WorkoutGuide.Cue?, stage: Stage,
                 chase: SegmentChase = SegmentChase(), standing: SegmentChase.Standing? = nil, home: WayHome? = nil, facing: Double? = nil) {
        (self.chase, self.standing, self.home, self.facing) = (chase, standing, home, facing)
        (self.story, self.track, liftsDone) = (story, track, lifts)
        self.choice = choice
        self.guide = guide
        self.now = now
        self.cue = cue
        self.stage = stage
    }
    #endif
}

extension WorkoutRecorder: HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
                                    from fromState: HKWorkoutSessionState, date: Date) {
        Task { @MainActor in self.settled(toState, at: date) }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        Task { @MainActor in
            // Before it began there is nothing to keep, and `begin` says why.
            guard self.stage == .running || self.stage == .paused else { return }
            await self.finish(at: Date())
        }
    }

    /// The crown and the side button pressed together.
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didGenerate event: HKWorkoutEvent) {
        guard event.type == .pauseOrResumeRequest else { return }
        Task { @MainActor in self.togglePause() }
    }

    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {}
    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
}

/// The Watch's own GPS, only while a workout runs.
@MainActor
final class WorkoutPlace: NSObject, CLLocationManagerDelegate {
    var onFixes: (([CLLocation]) -> Void)?
    var onFacing: ((Double) -> Void)?
    private let manager = CLLocationManager()
    private var waiting: CheckedContinuation<Void, Never>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.activityType = .fitness
    }

    /// Asked once. Refused, the workout still runs, without a map.
    func ask() async {
        guard manager.authorizationStatus == .notDetermined else { return }
        await withCheckedContinuation { continuation in
            waiting = continuation
            manager.requestWhenInUseAuthorization()
        }
    }

    func start() {
        guard manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways else { return }
        manager.allowsBackgroundLocationUpdates = true
        manager.startUpdatingLocation()
    }

    /// The compass, which is only on while somebody is being led.
    func face(_ on: Bool) {
        guard CLLocationManager.headingAvailable() else { return }
        manager.headingFilter = 4
        if on { manager.startUpdatingHeading() } else { manager.stopUpdatingHeading() }
    }

    func stop() {
        manager.stopUpdatingLocation()
        manager.stopUpdatingHeading()
        onFixes = nil
        onFacing = nil
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard manager.authorizationStatus != .notDetermined else { return }
        Task { @MainActor in
            self.waiting?.resume()
            self.waiting = nil
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in self.onFixes?(locations) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading heading: CLHeading) {
        guard heading.headingAccuracy >= 0 else { return }
        let way = heading.trueHeading >= 0 ? heading.trueHeading : heading.magneticHeading
        Task { @MainActor in self.onFacing?(way) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}

extension WristSport {
    var activity: HKWorkoutActivityType {
        switch self {
        case .run, .trailRun: return .running
        case .walk: return .walking
        case .hike: return .hiking
        case .ride, .mtb: return .cycling
        case .strength: return .traditionalStrengthTraining
        case .hiit: return .highIntensityIntervalTraining
        case .row: return .rowing
        case .elliptical: return .elliptical
        case .yoga: return .yoga
        case .other: return .other
        }
    }

    init(activity: HKWorkoutActivityType) {
        self = Self.allCases.first { $0.activity == activity } ?? .other
    }

    var distance: HKQuantityType { HKQuantityType(isRide ? .distanceCycling : .distanceWalkingRunning) }
}

private extension WorkoutGuide.Cue.Kind {
    /// Felt before it is heard, and told apart without looking.
    var tap: WKHapticType {
        switch self {
        case .start: return .start
        case .step, .time, .chase, .way: return .notification
        case .soon, .split: return .click
        case .slower: return .directionDown
        case .faster: return .directionUp
        case .good, .done, .best: return .success
        case .high, .astray: return .failure
        }
    }
}

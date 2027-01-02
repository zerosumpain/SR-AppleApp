import Foundation
import HealthKit

struct FamilyCoachRef: Hashable {}

/// The coach for whoever's phone this is, if they want one.
///
/// What they tell it stays on this phone. Each time it's asked, the phone sends
/// what Apple Health and the check-ins say, the site answers by the same rules
/// as the owner's coach, and the site keeps none of it.
@MainActor
final class FamilyCoach: ObservableObject {
    static let shared = FamilyCoach()

    @Published private(set) var state: FamilyCoachState?
    /// The light one's answer: a child's, or somebody with no age in Apple Health.
    @Published private(set) var light: FamilyCoachLight?
    @Published private(set) var failure: String?
    @Published private(set) var busy = false

    /// The full one's page, drawn and answered as the owner's is.
    let store = ReadStore<CoachRead>("family/coach")
    private(set) lazy var desk = CoachDesk(store: store) { [unowned self] path, body in try await self.told(path, body) }

    private let client = SiteClient.shared
    private var kept = FamilyCoachKept()

    private static let path = "api/native/family/coach"
    private static let file = URL.applicationSupportDirectory.appending(path: "family-coach.json")

    private init() {
        if let data = try? Data(contentsOf: Self.file), let had = try? JSONDecoder().decode(FamilyCoachKept.self, from: data) { kept = had }
    }

    /// Whose is on. Quiet when it can't be read: the Steps page does without it.
    func look() async {
        guard client.isPaired, AccessStore.shared.viewingAs == nil else { return state = nil }
        if let fetched: FamilyCoachState = try? await client.send(Self.path) { state = fetched }
    }

    func open() async {
        await look()
        if state?.on == true { await refresh() }
    }

    func turn(_ on: Bool) async {
        busy = true
        defer { busy = false }
        do {
            if on { try await FamilyCoachHealth.ask(full: state?.kind == "full") }
            state = try await client.send(Self.path, method: "POST", body: JSONEncoder().encode(["on": on]))
            failure = nil
            if on { await refresh() } else { forget() }
        } catch { failure = error.localizedDescription }
    }

    func refresh() async {
        do {
            if let read = try await answer() { store.take(read) }
            failure = nil
        } catch is CancellationError {} catch { failure = error.localizedDescription }
    }

    /// Nil when it was the light one that answered.
    private func answer() async throws -> CoachRead? {
        var sent = await FamilyCoachHealth.read(full: state?.kind == "full")
        if sent.age != nil { (sent.logs, sent.profile) = (kept.logs, kept.profile) }
        let answer: FamilyCoachAnswer = try await client.send(Self.path + "/today", method: "POST", body: JSONEncoder().encode(sent))
        light = answer.light
        return answer.read
    }

    /// An answer on the page: kept here, and the day worked out again with it in.
    private func told(_ path: String, _ body: Data) async throws -> CoachRead {
        let before = kept
        if path == CoachPath.profile { kept.profile = try JSONDecoder().decode(CoachProfile.self, from: body) } else {
            kept.say(try JSONDecoder().decode(CoachLog.self, from: body), day: FamilyCoachSums.day(Date()))
        }
        do {
            guard let read = try await answer() else { throw CompanionError.message("Your age has gone from Apple Health, so this can\u{2019}t be worked out.") }
            save()
            return read
        } catch {
            // Told off for a bad one, it isn't sent again with every other. A
            // danger sign is kept whatever became of the answer.
            if kept.logs.last?.log.flag == true { save() } else { kept = before }
            throw error
        }
    }

    private func save() {
        try? FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(kept).write(to: Self.file, options: [.atomic, .completeFileProtection])
    }

    /// Turned off, or signed out.
    func forget() {
        kept = FamilyCoachKept()
        light = nil
        try? FileManager.default.removeItem(at: Self.file)
    }

    func reset() {
        forget()
        state = nil
    }
}

/// What of Apple Health the coach goes by. Read when it's asked, and never kept.
enum FamilyCoachHealth {
    private static let store = HKHealthStore()
    private static let perMinute = HKUnit.count().unitDivided(by: .minute())

    /// A child's is steps, moving about and sleep, and no more is even asked for.
    static func ask(full: Bool) async throws {
        guard !SRDemo.isOn, HKHealthStore.isHealthDataAvailable() else { return }
        var ids: [HKQuantityTypeIdentifier] = [.stepCount, .appleExerciseTime]
        var types: Set<HKObjectType> = [HKCategoryType(.sleepAnalysis)]
        if full {
            ids += [.restingHeartRate, .heartRateVariabilitySDNN, .vo2Max, .heartRate, .activeEnergyBurned, .distanceWalkingRunning, .distanceCycling]
            types.formUnion([.workoutType(), HKCharacteristicType(.dateOfBirth), HKCharacteristicType(.biologicalSex)])
        }
        ids.forEach { types.insert(HKQuantityType($0)) }
        try await store.requestAuthorization(toShare: [], read: types)
    }

    static func read(full: Bool, now: Date = Date()) async -> FamilyCoachSent {
        let today = FamilyCoachSums.day(now)
        guard !SRDemo.isOn, HKHealthStore.isHealthDataAvailable() else { return FamilyCoachSent(today: today, age: full ? 40 : nil, columns: [:]) }
        // Already answered, no sheet. New since it was turned on, one.
        try? await ask(full: full)
        let days = full ? 365 : 28
        async let steps = daily(.stepCount, .count(), .cumulativeSum, days, now)
        async let slept = nights(days, now)
        guard full else {
            async let active = daily(.appleExerciseTime, .minute(), .cumulativeSum, days, now)
            return await FamilyCoachSent(today: today, columns: ["steps": steps, "slept": slept, "active": active])
        }
        async let rhr = daily(.restingHeartRate, perMinute, .discreteAverage, days, now)
        async let hrv = daily(.heartRateVariabilitySDNN, .secondUnit(with: .milli), .discreteAverage, days, now)
        async let vo2 = daily(.vo2Max, HealthReadings.vo2Unit, .discreteAverage, days, now)
        async let went = outings(days, now)
        let born = (try? store.dateOfBirthComponents()).flatMap { Calendar(identifier: .gregorian).date(from: $0) }
        let age = born.flatMap { Calendar.current.dateComponents([.year], from: $0, to: now).year }
        let sex = (try? store.biologicalSex().biologicalSex).flatMap { $0 == .female ? "female" : $0 == .male ? "male" : nil }
        return await FamilyCoachSent(today: today, age: age, sex: sex, columns: ["steps": steps, "slept": slept, "rhr": rhr, "hrv": hrv, "vo2": vo2], outings: went)
    }

    /// A day to an entry, ending today; nil for a day with nothing in it.
    private static func daily(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, _ how: HKStatisticsOptions, _ days: Int, _ now: Date) async -> [Double?] {
        let calendar = Calendar.current, today = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: 1 - days, to: today) else { return [] }
        return await withCheckedContinuation { continuation in
            let query = HKStatisticsCollectionQuery(quantityType: HKQuantityType(id), quantitySamplePredicate: HKQuery.predicateForSamples(withStart: start, end: now, options: .strictStartDate),
                                                    options: how, anchorDate: today, intervalComponents: DateComponents(day: 1))
            query.initialResultsHandler = { _, results, _ in
                var out = [Double?](repeating: nil, count: days)
                results?.enumerateStatistics(from: start, to: now) { one, _ in
                    guard let i = calendar.dateComponents([.day], from: start, to: one.startDate).day, out.indices.contains(i) else { return }
                    let value = (how == .cumulativeSum ? one.sumQuantity() : one.averageQuantity())?.doubleValue(for: unit)
                    out[i] = value.flatMap { $0 > 0 ? ($0 * 10).rounded() / 10 : nil }
                }
                continuation.resume(returning: out)
            }
            store.execute(query)
        }
    }

    private static func samples(_ type: HKSampleType, _ days: Int, _ now: Date) async -> [HKSample] {
        let start = Calendar.current.date(byAdding: .day, value: -days, to: Calendar.current.startOfDay(for: now)) ?? now
        return await withCheckedContinuation { continuation in
            store.execute(HKSampleQuery(sampleType: type, predicate: HKQuery.predicateForSamples(withStart: start, end: now), limit: HKObjectQueryNoLimit,
                                        sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]) { _, found, _ in
                continuation.resume(returning: found ?? [])
            })
        }
    }

    private static func nights(_ days: Int, _ now: Date) async -> [Double?] {
        let asleep = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
        let found = await samples(HKCategoryType(.sleepAnalysis), days, now).compactMap { $0 as? HKCategorySample }.filter { asleep.contains($0.value) }
        return FamilyCoachSums.nights(found.map { (start: $0.startDate, end: $0.endDate) }, days: days, now: now)
    }

    private static func outings(_ days: Int, _ now: Date) async -> [FamilyCoachOuting] {
        await samples(.workoutType(), days, now).compactMap { $0 as? HKWorkout }.suffix(1500).compactMap { one in
            guard one.duration >= 60, one.duration <= 2880 * 60 else { return nil }
            let (type, name) = kind(one.workoutActivityType)
            func sum(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit) -> Double? { one.statistics(for: HKQuantityType(id))?.sumQuantity()?.doubleValue(for: unit) }
            func tidy(_ value: Double?) -> Double? { value.flatMap { $0 > 0 ? ($0 * 100).rounded() / 100 : nil } }
            let metres = sum(.distanceWalkingRunning, .meter()) ?? sum(.distanceCycling, .meter())
            return FamilyCoachOuting(id: one.uuid.uuidString, name: name, type: type, indoor: one.metadata?[HKMetadataKeyIndoorWorkout] as? Bool ?? false,
                                     day: FamilyCoachSums.day(one.startDate), minutes: (one.duration / 6).rounded() / 10, km: tidy(metres.map { $0 / 1000 }),
                                     climbM: tidy((one.metadata?[HKMetadataKeyElevationAscended] as? HKQuantity)?.doubleValue(for: .meter())),
                                     bpm: tidy(one.statistics(for: HKQuantityType(.heartRate))?.averageQuantity()?.doubleValue(for: perMinute)),
                                     kcal: tidy(sum(.activeEnergyBurned, .kilocalorie())))
        }
    }

    private static func kind(_ type: HKWorkoutActivityType) -> (String, String) {
        switch type {
        case .running: return ("run", "Run")
        case .walking: return ("walk", "Walk")
        case .hiking: return ("hike", "Hike")
        case .cycling: return ("ride", "Ride")
        case .swimming: return ("swim", "Swim")
        case .traditionalStrengthTraining, .functionalStrengthTraining: return ("strength", "Strength")
        default: return ("other", "Workout")
        }
    }
}

import Foundation

/// Every call to `/api/native/research`, over the site's credential.
@MainActor
enum ResearchAPI {
    private static var client: SiteClient { SiteClient.shared }

    private static func get<T: Decodable>(_ path: String) async throws -> T { try await client.send(path, timeout: 45) }

    private static func send<T: Decodable>(_ path: String, _ method: String = "POST", _ body: some Encodable) async throws -> T {
        try await client.send(path, method: method, body: JSONEncoder().encode(body), timeout: 45)
    }

    private struct Nothing: Encodable {}
    private struct Action: Encodable {
        let action: String
        var id: String? = nil
        var important: Bool? = nil
        var everyHours: Int? = nil
        var note: String? = nil
    }

    // MARK: The board

    static func board() async throws -> ResearchBoard { try await get(ResearchPaths.root) }
    static func library(q: String, status: String, cursor: String?) async throws -> ResearchLibrary {
        try await get(ResearchPaths.library(q: q, status: status, cursor: cursor))
    }
    static func start(_ ask: ResearchAsk) async throws -> ResearchStarted { try await send(ResearchPaths.root, "POST", ask) }
    static func whatIsNew() async throws -> ResearchNew { try await get(ResearchPaths.new) }

    // MARK: One run

    static func run(_ id: String, since: String?) async throws -> ResearchRunReply { try await get(ResearchPaths.run(id, since: since)) }

    static func delete(_ id: String) async throws { try await client.call(ResearchPaths.run(id), method: "DELETE") }

    static func seen(_ id: String) async throws {
        try await client.post(ResearchPaths.under(id, "seen"), body: JSONEncoder().encode(Nothing()))
    }

    /// `pause`, `resume` or `stop`.
    static func control(_ id: String, _ action: String) async throws -> ResearchControlled {
        try await send(ResearchPaths.under(id, "control"), "POST", Action(action: action))
    }

    static func add(_ id: String, _ input: ResearchInput) async throws -> ResearchAdded {
        struct Body: Encodable { var urls: [String]? = nil; var text: String? = nil }
        let body = input.urls.isEmpty ? Body(text: input.question) : Body(urls: input.urls)
        return try await send(ResearchPaths.under(id, "add"), "POST", body)
    }

    static func followUp(_ id: String, _ question: String) async throws -> ResearchFollowed {
        try await send(ResearchPaths.under(id, "follow-up"), "POST", ["question": question])
    }

    // MARK: Findings and sources

    static func findings(_ id: String, offset: Int, standing: String?, dismissed: Bool) async throws -> ResearchFindingPage {
        try await get(ResearchPaths.findings(id, offset: offset, standing: standing, dismissed: dismissed))
    }

    static func finding(_ id: String, _ factId: String) async throws -> ResearchFinding {
        struct Reply: Decodable { let finding: ResearchFinding }
        let reply: Reply = try await get(ResearchPaths.oneFinding(id, factId))
        return reply.finding
    }

    static func setDismissed(_ id: String, finding: String, _ dismissed: Bool) async throws {
        try await client.call(ResearchPaths.finding(id, finding), method: "PATCH",
                              body: JSONEncoder().encode(Action(action: dismissed ? "dismiss" : "restore")))
    }

    static func sources(_ id: String, offset: Int, q: String) async throws -> ResearchSourcePage {
        try await get(ResearchPaths.sources(id, offset: offset, q: q))
    }

    static func source(_ id: String, _ sourceId: String, text: Bool = false) async throws -> ResearchSource {
        let reply: ResearchSourceReply = try await get(ResearchPaths.source(id, sourceId, text: text))
        return reply.source
    }

    static func watch(_ id: String, _ sourceId: String, everyHours: Int, important: Bool) async throws {
        try await client.post(ResearchPaths.source(id, sourceId),
                              body: JSONEncoder().encode(Action(action: "watch", important: important, everyHours: everyHours)))
    }

    static func unwatch(_ id: String, _ sourceId: String) async throws {
        try await client.post(ResearchPaths.source(id, sourceId), body: JSONEncoder().encode(Action(action: "unwatch")))
    }

    static func keep(_ id: String, _ sourceId: String) async throws -> ResearchKept {
        try await send(ResearchPaths.source(id, sourceId), "POST", Action(action: "keep"))
    }

    static func updates(_ id: String, offset: Int) async throws -> ResearchUpdatePage {
        try await get(ResearchPaths.updates(id, offset: offset))
    }

    // MARK: Connections

    static func graph(_ id: String, about: String? = nil) async throws -> ThingAbout { try await get(ResearchPaths.graph(id, about: about)) }
    static func connections(_ id: String) async throws -> ResearchConnections { try await get(ResearchPaths.under(id, "connections")) }

    static func setConnection(_ id: String, link: String, dismissed: Bool) async throws {
        try await client.call(ResearchPaths.under(id, "connections"), method: "PATCH",
                              body: JSONEncoder().encode(Action(action: dismissed ? "dismiss" : "restore", id: link)))
    }

    // MARK: Things made

    static func things(run id: String) async throws -> [ResearchThing] {
        let reply: ResearchRunThings = try await get(ResearchPaths.under(id, "things"))
        return reply.things
    }

    static func allThings(kind: String? = nil, offset: Int = 0) async throws -> ResearchThingPage {
        try await get(ResearchPaths.things(kind: kind, offset: offset))
    }

    /// `need`: for a drawing or a casebook. `capUsd`: a casebook's, typed by the person.
    static func make(run id: String, kind: String, need: String? = nil, template: String? = nil, capUsd: Double? = nil) async throws -> ResearchThing {
        struct Options: Encodable { var template: String? = nil; var capUsd: Double? = nil }
        struct Body: Encodable { let kind: String; let need: String?; let options: Options? }
        let options = template == nil && capUsd == nil ? nil : Options(template: template, capUsd: capUsd)
        let reply: ResearchThingReply = try await send(ResearchPaths.under(id, "things"), "POST", Body(kind: kind, need: need, options: options))
        return reply.thing
    }

    static func thing(_ thingId: String) async throws -> ResearchThingReply { try await get(ResearchPaths.thing(thingId)) }

    static func remake(_ thingId: String) async throws -> ResearchThing {
        let reply: ResearchThingReply = try await send(ResearchPaths.thing(thingId), "POST", Nothing())
        return reply.thing
    }

    static func keepInDrive(thing thingId: String) async throws -> ResearchKept {
        try await send(ResearchPaths.thing(thingId), "POST", Action(action: "drive"))
    }

    static func delete(thing thingId: String) async throws { try await client.call(ResearchPaths.thing(thingId), method: "DELETE") }

    /// The raw file, for the system's share sheet.
    static func file(thing thingId: String) async throws -> Data { try await client.bytes(ResearchPaths.thingFile(thingId)) }

    /// A finished page's public link: the path, returned once.
    static func share(thing thingId: String) async throws -> ResearchShared {
        try await send(ResearchPaths.thingShare(thingId), "POST", Nothing())
    }

    static func unshare(thing thingId: String) async throws { try await client.call(ResearchPaths.thingShare(thingId), method: "DELETE") }

    // MARK: Studio

    static func studio(runs: [String] = [], q: String = "", standing: String? = nil, offset: Int = 0) async throws -> ResearchStudio {
        try await get(ResearchPaths.studio(runs: runs, q: q, standing: standing, offset: offset))
    }

    static func draft(need: String, audience: String?, form: String, words: Int, voice: Bool, factIds: [String], runIds: [String]) async throws -> ResearchThing {
        struct Body: Encodable {
            let need: String, audience: String?, form: String, words: Int, voice: Bool, factIds: [String], sessionIds: [String]
        }
        let body = Body(need: need, audience: audience, form: form, words: words, voice: voice, factIds: factIds, sessionIds: runIds)
        let reply: ResearchThingReply = try await send(ResearchPaths.drafts, "POST", body)
        return reply.thing
    }

    static func checkDraft(_ thingId: String) async throws -> ResearchDraftChecked {
        try await send(ResearchPaths.draft(thingId), "POST", Action(action: "check"))
    }

    static func reviseDraft(_ thingId: String, note: String) async throws -> ResearchThing {
        let reply: ResearchThingReply = try await send(ResearchPaths.draft(thingId), "POST", Action(action: "revise", note: note))
        return reply.thing
    }

    // MARK: Claim checks

    static func checks(offset: Int = 0) async throws -> ResearchCheckPage { try await get(ResearchPaths.checks(offset: offset)) }

    static func checkClaim(_ claim: String, runId: String? = nil, allowPaid: Bool = false) async throws -> ResearchCheck {
        struct Body: Encodable { let claim: String; let runId: String?; let wait: Bool; let allowPaid: Bool }
        let reply: ResearchCheckReply = try await send("\(ResearchPaths.root)/checks", "POST",
                                                       Body(claim: claim, runId: runId, wait: false, allowPaid: allowPaid))
        return reply.check
    }

    static func check(_ checkId: String) async throws -> ResearchCheck {
        let reply: ResearchCheckReply = try await get(ResearchPaths.check(checkId))
        return reply.check
    }
}

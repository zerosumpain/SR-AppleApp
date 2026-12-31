import XCTest
@testable import SRAppleApp

/// Research on the phone, against the answers SR-Main gives
/// (`Fixtures/Research`, copied from its `src/lib/research/native-fixtures`).
final class ResearchTests: XCTestCase {

    private func fixture(_ name: String) throws -> Data {
        let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        return try Data(contentsOf: here.appendingPathComponent("Fixtures/Research/\(name).json"))
    }

    private func read<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
        try JSONDecoder().decode(T.self, from: fixture(name))
    }

    private func date(_ iso: String) -> Date { ResearchWords.date(iso)! }

    // MARK: - Reading the site

    func testReadsTheBoardAndTheList() throws {
        let board = try read(ResearchBoard.self, "board")
        XCTAssertTrue(board.owner)
        XCTAssertEqual(board.ways.map(\.label), ["Quick answer", "Scan", "Brief", "Look into it", "Keep looking"])
        XCTAssertEqual(board.ways.map(\.long), [false, false, false, true, true])
        XCTAssertEqual(board.kinds.count, 8)
        XCTAssertEqual(board.lead?.headline, "A new timetable")
        XCTAssertEqual(board.live.first?.live, true)
        XCTAssertEqual(board.can?.draft, true)
        XCTAssertFalse(board.runs.isEmpty)
        let library = try read(ResearchLibrary.self, "library")
        XCTAssertEqual(library.runs.count, 2)
        XCTAssertEqual(library.nextCursor, "2026-05-14T09:30:00.000Z|00000000-0000-4000-8000-000000000004")
        XCTAssertNil(library.runs[0].completedAt)
        XCTAssertEqual(try read(ResearchStarted.self, "start").run?.status, "working")
        XCTAssertEqual(try read(ResearchNew.self, "new").latest?.line, "A new timetable")
    }

    func testReadsARun() throws {
        let reply = try read(ResearchRunReply.self, "run")
        XCTAssertTrue(reply.changed)
        XCTAssertEqual(reply.version, "9f2c41d0a7b35e68")
        let run = try XCTUnwrap(reply.run)
        XCTAssertEqual(run.report?.answer, "Trains run every ten minutes on weekdays [1].")
        XCTAssertEqual(run.report?.tables.first?.rows, [["Weekday", "10 minutes"]])
        XCTAssertEqual(run.report?.openQuestions, ["What happens at weekends?"])
        XCTAssertEqual(run.refs.map(\.number), [1])
        XCTAssertEqual(run.counts?.findings, 1)
        XCTAssertEqual(run.can?.followUp, true)
        XCTAssertEqual(run.can?.pause, false)
        XCTAssertEqual(run.things.count, 2)
        XCTAssertEqual(run.watches.first?.everyHours, 24)
        XCTAssertEqual(run.ran?.limits?.paidPerRun, 10)
        let same = try read(ResearchRunReply.self, "run-unchanged")
        XCTAssertFalse(same.changed)
        XCTAssertNil(same.run)
    }

    func testReadsTheRest() throws {
        XCTAssertEqual(try read(ResearchFindingPage.self, "findings").items.first?.quotes.first?.number, 1)
        XCTAssertEqual(try read(ResearchSourcePage.self, "sources").items.first?.readState, "used")
        XCTAssertEqual(try read(ResearchSourceReply.self, "source").source.can?.watch, true)
        XCTAssertEqual(try read(ResearchUpdatePage.self, "updates").items.first?.headline, "A new timetable")
        XCTAssertEqual(try read(ResearchAdded.self, "add").message, "1 added to read.")
        XCTAssertEqual(try read(ResearchControlled.self, "control").note, "Paused.")
        XCTAssertTrue(try read(ResearchFollowed.self, "follow-up").newRun)
        let connections = try read(ResearchConnections.self, "connections")
        XCTAssertEqual(connections.runs.first?.reason, "Both read the timetable.")
        XCTAssertEqual(connections.things.first?.path, "/trips/trip-1")
        // The graph is Drive's own shape.
        let graph = try read(ThingAbout.self, "graph")
        XCTAssertEqual(graph.id, "research:00000000-0000-4000-8000-000000000001")
        XCTAssertEqual(graph.ties.map(\.label), ["Example Rail", "Exampleton"])
        XCTAssertEqual(graph.with.first?.why, "Both read the timetable.")
    }

    func testReadsThingsStudioAndChecks() throws {
        XCTAssertEqual(try read(ResearchRunThings.self, "run-things").things.map { $0.preview?.type }, ["markdown", "svg"])
        XCTAssertEqual(try read(ResearchThingPage.self, "things").total, 5)
        XCTAssertEqual(try read(ResearchThingReply.self, "thing-page").content?.alt, "Gaps between trains")
        XCTAssertEqual(try read(ResearchThingReply.self, "thing-markdown").content?.type, "markdown")
        XCTAssertEqual(try read(ResearchThingReply.self, "thing-chapters").content?.chapters.first?.title, "Trains")
        XCTAssertEqual(try read(ResearchThingReply.self, "make").thing.status, "queued")
        XCTAssertEqual(try read(ResearchThingReply.self, "draft").thing.kind, "draft")
        let studio = try read(ResearchStudio.self, "studio")
        XCTAssertEqual(studio.forms.count, 8)
        XCTAssertEqual(studio.lengths.map(\.words), [200, 500, 1200])
        XCTAssertEqual(studio.findings?.items.first?.source?.title, "The timetable")
        XCTAssertEqual(try read(ResearchDraftChecked.self, "draft-check").unsupported.count, 1)
        XCTAssertEqual(try read(ResearchCheckReply.self, "check").check.verdictLabel, "Supported")
        XCTAssertNil(try read(ResearchCheckReply.self, "check-asked").check.verdict)
        XCTAssertEqual(try read(ResearchCheckPage.self, "checks").items.first?.evidence.first?.stance, "supports")
        XCTAssertEqual(try read(ResearchShared.self, "share").path, "/api/research/artefacts/shared/EXAMPLE-token")
        struct Message: Decodable { let factCheck: ResearchFactCheck? }
        XCTAssertEqual(try read(Message.self, "message-fact-check").factCheck?.found.first?.line, "Sources disagree about this")
    }

    func testAnOlderOrNewerSiteStillReads() throws {
        let row = try JSONDecoder().decode(ResearchRow.self, from: Data(#"{"id":"x","status":"something-new","live":null,"sources":"many","extra":1}"#.utf8))
        XCTAssertEqual(row.status, "something-new")
        XCTAssertFalse(row.live)
        XCTAssertEqual(row.sources, 0)
        XCTAssertEqual(row.topic, "")
        // One row that cannot be read costs that row, not the list.
        let list = try JSONDecoder().decode(ResearchLibrary.self, from: Data(#"{"runs":[{"topic":"no id"},{"id":"ok"}]}"#.utf8))
        XCTAssertEqual(list.runs.map(\.id), ["ok"])
        XCTAssertEqual(ResearchWords.statusWords("something-new"), "Something-new")
    }

    // MARK: - Citations

    func testCutsCitationsAsTheSiteReadsThem() {
        let known: Set<Int> = [1, 2, 7]
        XCTAssertEqual(ResearchCitations.pieces("Every ten minutes [1, 7].", known: known),
                       [.words("Every ten minutes "), .cite([1, 7], written: "[1, 7]"), .words(".")])
        XCTAssertEqual(ResearchCitations.linked("So [1][2].", known: known), "So [\\[1\\]](sr-cite://1)[\\[2\\]](sr-cite://2).")
        // Not a page held, a range, an index, code, or a link's own words.
        for plain in ["see [9]", "the range [0, 1]", "rows[9]", "`a [1]`", "[1](https://example.test)", "[note]", "[01]"] {
            XCTAssertEqual(ResearchCitations.linked(plain, known: known), plain, plain)
        }
        // Written hard against its word: a citation when the run holds it.
        XCTAssertEqual(ResearchCitations.cited("minutes[1] and[2, 9]", known: known), [1])
        XCTAssertEqual(ResearchCitations.cited("[2] then [1] then [2]", known: known), [2, 1])
    }

    func testATappedCitationNamesItsSource() throws {
        XCTAssertEqual(ResearchCitations.number(from: URL(string: "sr-cite://12")!), 12)
        XCTAssertNil(ResearchCitations.number(from: URL(string: "https://example.test/12")!))
        // Words from the web cannot open the app's own places.
        XCTAssertFalse(ResearchCitations.mayLeave(URL(string: "sr://drive")!))
        XCTAssertTrue(ResearchCitations.mayLeave(URL(string: "https://example.test")!))
        // The link survives the system's Markdown reader, which only Apple has.
        #if canImport(Darwin)
        let said = try AttributedString(markdown: ResearchCitations.linked("Trains [1].", known: [1]))
        XCTAssertEqual(said.runs.compactMap(\.link).map(\.absoluteString), ["sr-cite://1"])
        XCTAssertEqual(String(said.characters), "Trains [1].")
        #endif
    }

    func testCutsAnAnswerIntoBlocks() {
        let blocks = ResearchCitations.blocks("## Times\n\nOne line\nand more.\n\n- first\n2. second\n\n| Day | Gap |\n|---|---|\n| Weekday | 10 |\n```\ncode [1]\n```")
        XCTAssertEqual(blocks.map(\.kind), [.heading, .paragraph, .item("•"), .item("2."), .paragraph, .paragraph, .code])
        XCTAssertEqual(blocks.map(\.text), ["Times", "One line and more.", "first", "second", "Day · Gap", "Weekday · 10", "code [1]"])
    }

    // MARK: - Words

    /// A board, from the shape Main sends, with only what a test is about.
    private func board(live: [String] = [], recent: [String] = [], lead: String? = nil, total: Int) throws -> ResearchBoard {
        let lead = lead.map { #""lead":\#($0),"# } ?? ""
        return try JSONDecoder().decode(ResearchBoard.self, from: Data(
            #"{"owner":true,\#(lead)"live":[\#(live.joined(separator: ","))],"recent":[\#(recent.joined(separator: ","))],"runs":[],"total":\#(total)}"#.utf8))
    }

    private func row(_ id: String, _ status: String, new: Int = 0, live: Bool = false, summary: String = "") -> String {
        #"{"id":"\#(id)","topic":"About \#(id)","status":"\#(status)","live":\#(live),"newCount":\#(new),"summary":"\#(summary)","sentence":"Read 4 pages"}"#
    }

    func testTheFrontPageSaysTheNewestThingFirst() throws {
        let found = try board(lead: #"{"run":\#(row("a", "resting", new: 2, live: true)),"headline":"The fast line reopens in March, a month early","at":null}"#, total: 3)
        XCTAssertEqual(ResearchLine.board(found).runs.map(\.text), ["The fast line reopens in March", ", a month early."])
        XCTAssertEqual(ResearchLine.about(found), "About a")
        // It is not said again under itself.
        XCTAssertTrue(ResearchLine.news(found).isEmpty)
        XCTAssertTrue(ResearchLine.finished(found).isEmpty)
        XCTAssertEqual(ResearchLine.board(try board(live: [row("a", "running", live: true)], total: 1)).spoken, "Looking into one question for you now.")
        // Between looks is not being looked into.
        XCTAssertEqual(ResearchLine.board(try board(live: [row("a", "resting", live: true)], total: 1)).spoken,
                       "Nothing new since you last looked. You have 1 piece of research to go back to.")
        XCTAssertTrue(ResearchLine.board(try board(total: 0)).spoken.hasPrefix("Ask about anything."))
        XCTAssertNil(ResearchLine.about(try board(total: 0)))
    }

    func testEachRunIsOnTheFrontPageOnce() throws {
        let held = try board(live: [row("rest", "resting", live: true), row("go", "running", live: true), row("new", "resting", new: 1, live: true)],
                             recent: [row("new", "resting", new: 1, live: true), row("done", "complete", summary: "**Yes** [1]. More."), row("bad", "failed")], total: 5)
        XCTAssertEqual(ResearchLine.news(held).map(\.id), ["new"])
        XCTAssertEqual(ResearchLine.news(held).map(\.figure), ["1 new"])
        XCTAssertEqual(ResearchLine.working(held).map(\.id), ["go", "rest"])
        XCTAssertEqual(ResearchLine.working(held).map(\.later), [false, true])
        XCTAssertEqual(ResearchLine.finished(held).map(\.id), ["done", "bad"])
        XCTAssertEqual(ResearchLine.finished(held).map(\.mark), [.done, .stopped])
        XCTAssertFalse(ResearchLine.finished(held)[0].detail.contains("["))
    }

    func testWordsComeOutOfAnAnswerPlain() {
        XCTAssertEqual(ResearchLine.plain("# Trains\n\nThey run **hourly** [1] on weekdays [2, 3].\n\n- See [the times](https://x.test/t)", known: [1, 2, 3]),
                       "They run hourly on weekdays. See the times")
        XCTAssertEqual(ResearchLine.plain("They run hourly [1]."), "They run hourly.")
        XCTAssertEqual(ResearchLine.plain("It is rows[1] there"), "It is rows[1] there")
        XCTAssertEqual(ResearchLine.first("Trains run every hour on weekdays. Fewer run on Sundays."), "Trains run every hour on weekdays.")
        XCTAssertEqual(ResearchLine.first("It costs 3.5 million pounds a year to run."), "It costs 3.5 million pounds a year to run.")
        let long = ResearchLine.first(String(repeating: "word ", count: 80), most: 40)
        XCTAssertTrue(long.hasSuffix("word\u{2026}"))
        XCTAssertLessThanOrEqual(long.count, 41)
        XCTAssertEqual(ResearchLine.ended("Yes"), "Yes.")
        XCTAssertEqual(ResearchLine.ended("Is it?"), "Is it?")
        XCTAssertEqual(ResearchLine.onDay("Today"), "today")
        XCTAssertEqual(ResearchLine.onDay("Tuesday"), "on Tuesday")
    }

    func testAskingSaysWhatIsMissing() {
        XCTAssertEqual(ResearchLine.missing(question: "  ", links: ""), "Type a question first.")
        XCTAssertNotNil(ResearchLine.missing(question: "Why?", links: "not a link"))
        XCTAssertNil(ResearchLine.missing(question: "Why?", links: "https://example.org"))
    }

    func testAClaimIsMarkedByTheWayItCameOut() throws {
        func check(_ status: String, _ verdict: String?, error: String? = nil) throws -> ResearchLine.Verdict {
            let words = { (text: String?) in text.map { "\"\($0)\"" } ?? "null" }
            return ResearchLine.verdict(try JSONDecoder().decode(ResearchCheck.self, from: Data(
                #"{"id":"c","claim":"x","status":"\#(status)","verdict":\#(words(verdict)),"error":\#(words(error)),"evidence":[]}"#.utf8)))
        }
        XCTAssertEqual(try check("done", "supported"), .holds)
        XCTAssertEqual(try check("done", "contradicted"), .against)
        XCTAssertEqual(try check("done", "disputed"), .unclear)
        XCTAssertEqual(try check("done", "not-found"), .unclear)
        XCTAssertEqual(try check("failed", nil, error: "It stopped."), .failed)
    }

    func testSaysWhatIsNewForHome() {
        XCTAssertNil(ResearchWords.homeLine(try JSONDecoder().decode(ResearchNew.self, from: Data(#"{"runs":0,"latest":null}"#.utf8))))
        XCTAssertEqual(ResearchWords.homeLine(ResearchNew(runs: 2, latest: nil))?.title, "New in 2 pieces of research")
        XCTAssertNil(ResearchWords.homeLine(ResearchNew(runs: 2, latest: nil))?.runId)
        XCTAssertEqual(["agreed", "single", "disputed", "contradicted"].compactMap(ResearchWords.standing),
                       ["Several sources agree", "One source", "Disputed", "Contradicted"])
        XCTAssertEqual(ResearchWords.trouble(status: 404, message: "404"), "This needs the site to be updated first.")
        XCTAssertEqual(ResearchWords.trouble(status: 404, message: "404", one: true), "That is not there any more.")
        XCTAssertEqual(ResearchWords.trouble(status: 429, message: "Too many today."), "Too many today.")
    }

    func testFollowsOnlyARunThatIsLive() {
        XCTAssertEqual(ResearchWords.pollSeconds(status: "working", live: true), 5)
        XCTAssertEqual(ResearchWords.pollSeconds(status: "draft", live: true), 5)
        XCTAssertEqual(ResearchWords.pollSeconds(status: "paused", live: true), 15)
        XCTAssertEqual(ResearchWords.pollSeconds(status: "resting", live: true), 15)
        XCTAssertNil(ResearchWords.pollSeconds(status: "complete", live: false))
    }

    func testDatesAndWhatIsNew() throws {
        let now = date("2026-12-30T12:00:00.000Z")
        XCTAssertEqual(ResearchWords.ago("2026-12-30T11:59:30.000Z", now: now), "just now")
        XCTAssertEqual(ResearchWords.ago("2026-12-30T10:00:00Z", now: now), "2 hours ago")
        XCTAssertEqual(ResearchWords.ago("2026-12-29T10:00:00.000Z", now: now), "Yesterday")
        XCTAssertEqual(ResearchWords.dayName("2026-12-28T10:00:00.000Z", now: now), "Monday")
        XCTAssertEqual(ResearchWords.dayName("2026-11-12T10:00:00.000Z", now: now), "12 November")
        XCTAssertEqual(ResearchWords.day("2025-05-01T00:00:00.000Z"), "1 May 2025")
        XCTAssertEqual(ResearchWords.day("1970-01-01T00:00:00.000Z"), "")
        XCTAssertEqual(ResearchWords.duration(ms: 60_000), "1 min 0 s")

        var updates = try read(ResearchUpdatePage.self, "updates").items
        updates[0].isNew = true
        var seen: Set<String> = []
        _ = ResearchWords.keepNew(updates, seen: &seen)
        updates[0].isNew = false
        XCTAssertTrue(ResearchWords.keepNew(updates, seen: &seen)[0].isNew)
        XCTAssertEqual(ResearchWords.byDay(updates, now: now).map(\.id), ["14 May"])
    }

    func testReadsWhatIsTyped() {
        XCTAssertEqual(ResearchWords.readInput(" https://example.test/a  www.example.test "),
                       ResearchInput(urls: ["https://example.test/a", "https://www.example.test"]))
        XCTAssertEqual(ResearchWords.readInput("is https://example.test right?"), ResearchInput(question: "is https://example.test right?"))
        XCTAssertNil(ResearchWords.badLink("https://example.test\nhttp://example.test/b"))
        XCTAssertEqual(ResearchWords.badLink("https://example.test ftp://x"), "ftp://x")
    }

    func testOnlyAnUnansweredCheckIsFollowed() {
        XCTAssertEqual(["queued", "working", "done", "failed", "new-word"].map(ResearchWords.checking), [true, true, false, false, false])
    }

    // MARK: - What is asked

    func testSendsOnlyWhatBelongsToTheWay() throws {
        let ways = try read(ResearchBoard.self, "board").ways
        func ask(_ id: String) -> ResearchAsk {
            ResearchAsk.made(question: " Why? ", way: ways.first { $0.id == id }!, kind: "policy", links: "https://example.test\nnot-one",
                             everyHours: 168, until: Date(timeIntervalSince1970: 0), grounding: "free")
        }
        XCTAssertEqual(ask("brief"), ResearchAsk(question: "Why?", way: "brief", links: ["https://example.test"]))
        XCTAssertEqual(ask("instant").grounding, "free")
        XCTAssertNil(ask("once").everyHours)
        XCTAssertEqual(ask("once").kind, "policy")
        XCTAssertEqual(ask("standing").everyHours, 168)
        XCTAssertEqual(ask("standing").until, "1970-01-01T00:00:00Z")
    }

    func testAsksTheRightAddresses() {
        XCTAssertEqual(ResearchPaths.run("R1"), "api/native/research/R1")
        XCTAssertEqual(ResearchPaths.run("R1", since: "abc"), "api/native/research/R1?since=abc")
        XCTAssertEqual(ResearchPaths.library(q: " a & b ", status: "", cursor: "2026-05-14T09:30:00.000Z|R9"),
                       "api/native/research?q=a%20%26%20b&cursor=2026-05-14T09%3A30%3A00.000Z%7CR9")
        XCTAssertEqual(ResearchPaths.findings("R1", standing: "disputed", dismissed: true), "api/native/research/R1/findings?standing=disputed&dismissed=1")
        XCTAssertEqual(ResearchPaths.source("R1", "S1", text: true), "api/native/research/R1/sources/S1?text=1")
        XCTAssertEqual(ResearchPaths.graph("R1", about: "research:R2"), "api/native/research/R1/graph?about=research%3AR2")
        XCTAssertEqual(ResearchPaths.studio(runs: ["R1", "R2"]), "api/native/research/studio?run=R1&run=R2")
        XCTAssertEqual(ResearchPaths.thingFile("T1"), "api/native/research/things/T1/file?download=1")
    }

    func testLinks() {
        XCTAssertEqual(ResearchLink.from(path: "/research/R1"), ResearchLink(runId: "R1"))
        XCTAssertEqual(ResearchLink.from(path: "/research"), ResearchLink())
        XCTAssertEqual(ResearchLink.from(path: "https://example.test/research/R1"), ResearchLink(runId: "R1"))
        XCTAssertEqual(ResearchLink.from(url: URL(string: "sr://research/R1")!), ResearchLink(runId: "R1"))
        XCTAssertEqual(ResearchLink.from(userInfo: ["url": "/research/R1"]), ResearchLink(runId: "R1"))
        XCTAssertEqual(ResearchLink(runId: "R1").url.absoluteString, "sr://research/R1")
        for not in ["/research/made", "/research/studio", "/research/R1/x", "/trips/1", "sr://drive", ""] {
            XCTAssertNil(ResearchLink.from(path: not), not)
        }
    }

    // MARK: - Things made, listening and Studio

    func testReadsWhatWasMade() throws {
        XCTAssertEqual(try read(ResearchRunThings.self, "run-things").things.map(\.kind), ["report-md", "chart"])
        let page = try read(ResearchThingReply.self, "thing-page")
        XCTAssertEqual(page.content?.type, "page")
        XCTAssertEqual(ResearchMadeWords.filename(page.thing), "Chart.svg")
        XCTAssertTrue(ResearchMadeWords.hasFile(page.content))
        let spoken = try read(ResearchThingReply.self, "thing-chapters")
        XCTAssertFalse(ResearchMadeWords.hasFile(spoken.content))
        XCTAssertEqual(ResearchMadeWords.chapterWords(spoken.content!.chapters), "Trains\nEvery ten minutes.")
        let report = try read(ResearchThingReply.self, "thing-markdown")
        XCTAssertEqual(ResearchMadeWords.filename(report.thing), "Report.md")
        XCTAssertEqual(try read(ResearchStudio.self, "studio").forms.count, 8)
    }

    func testFollowsOnlyWhatIsBeingMade() throws {
        let ready = try read(ResearchRunThings.self, "run-things").things
        XCTAssertNil(ResearchMadeWords.pollSeconds(ready))
        XCTAssertEqual(ResearchMadeWords.pollSeconds([try read(ResearchThingReply.self, "make").thing]), 5)
    }

    func testACasebookWaitsForATypedCap() {
        let casebook = ResearchMakeKind.all.first { $0.id == "casebook" }!
        XCTAssertFalse(casebook.ready(capTyped: ""))
        XCTAssertFalse(casebook.ready(capTyped: "0"))
        XCTAssertFalse(casebook.ready(capTyped: "26"))
        XCTAssertTrue(casebook.ready(capTyped: "7,5"))
        XCTAssertEqual(ResearchMakeKind.cap(" 25 "), 25)
        XCTAssertTrue(ResearchMakeKind.all.first { $0.id == "audio" }!.ready(capTyped: ""))
    }

    func testAPageIsSealedAheadOfItsOwnWords() {
        let sealed = ResearchSeal.sealed("<!DOCTYPE html><html><head><script>x</script></head></html>")
        XCTAssertTrue(sealed.hasPrefix("<!DOCTYPE html><meta http-equiv=\"Content-Security-Policy\""))
        XCTAssertTrue(sealed.contains("default-src 'none'"))
        XCTAssertTrue(ResearchSeal.sealed("<p>hello</p>").hasPrefix("<meta http-equiv"))
    }

    func testChaptersAreSteppedThrough() {
        var place = ResearchListen(count: 2)
        XCTAssertEqual(place.words, "Chapter 1 of 2")
        XCTAssertTrue(place.advance())
        XCTAssertFalse(place.hasNext)
        XCTAssertFalse(place.advance())
        XCTAssertEqual(place.index, 0)
        place.go(to: 9)
        XCTAssertEqual(place.index, 1)
        XCTAssertEqual(ResearchListen(count: 0).words, "")
    }

    func testReadsADraftsSources() {
        let read = ResearchDraftRead.read("Trains are frequent [1].\n\n## Sources\n1. [The timetable](https://example.test/t) (1 May 2026)\n2. A file (notes)\n\nDrafted by software.")
        XCTAssertEqual(read.body, "Trains are frequent [1].\n")
        XCTAssertEqual(read.refs.map(\.title), ["The timetable", "A file"])
        XCTAssertEqual(read.refs.first?.url, "https://example.test/t")
        XCTAssertEqual(read.note, "Drafted by software.")
        XCTAssertEqual(ResearchDraftRead.read("No list here.").body, "No list here.")
        // A heading of the draft's own with that name is not the list.
        let own = ResearchDraftRead.read("One.\n\n## Sources\nWhere water comes from.\n\n## Sources\n1. A file (notes)")
        XCTAssertTrue(own.body.contains("Where water comes from."))
        XCTAssertEqual(own.refs.count, 1)
    }

    func testStudioSaysWhatIsMissing() {
        func why(_ need: String, _ form: String, _ picked: Int, _ run: String) -> String? {
            ResearchStudioRules.missing(need: need, form: form, audience: "", picked: picked, runId: run)
        }
        XCTAssertEqual(why("For the meeting", "briefing", 0, ""), "Tick some findings, or choose one piece of research.")
        XCTAssertEqual(why(" ", "briefing", 1, ""), "Say what the draft is for.")
        XCTAssertEqual(why("For Sam", "summary", 0, "R1"), "Say who the summary is for.")
        XCTAssertNil(why("For Sam", "briefing", 0, "R1"))
    }

    // MARK: - The share sheet

    func testWhatIsSharedBecomesARunOrIsAddedToOne() throws {
        let board = try read(ResearchShareBoard.self, "board")
        XCTAssertEqual(ResearchShare.ways(board).count, 5)
        let runs = [ResearchShareBoard.Run(id: "R1", topic: "Trains", canAdd: true), .init(id: "R2", topic: nil, canAdd: false)]
        let owner = ResearchShareBoard(ways: board.ways, runs: runs, can: .init(add: true))
        XCTAssertEqual(ResearchShare.targets(owner).map(\.id), ["R1"])
        let member = ResearchShareBoard(ways: board.ways, runs: runs, can: .init(add: false))
        XCTAssertTrue(ResearchShare.targets(member).isEmpty)
        let url = URL(string: "https://example.test/a")!
        XCTAssertEqual(ResearchShare.question(url: url, text: "A title"), "")
        XCTAssertEqual(ResearchShare.question(url: nil, text: " Why? "), "Why?")
        XCTAssertNil(ResearchShare.start(question: " ", way: "brief", url: url))
        XCTAssertEqual(ResearchShare.start(question: "Why?", way: "standing", url: url),
                       ResearchShare.Start(question: "Why?", way: "standing", links: ["https://example.test/a"], everyHours: 24))
        XCTAssertNil(ResearchShare.start(question: "Why?", way: "brief", url: nil)?.links)
        XCTAssertEqual(ResearchShare.add(url: url, question: "ignored"), ResearchShare.Add(urls: ["https://example.test/a"]))
        XCTAssertEqual(ResearchShare.add(url: nil, question: "And weekends?"), ResearchShare.Add(text: "And weekends?"))
        XCTAssertNil(ResearchShare.add(url: nil, question: " "))
        XCTAssertNil(ResearchShare.addPath("../x"))
        XCTAssertEqual(ResearchShare.addPath("R1"), "api/native/research/R1/add")
        XCTAssertEqual(ResearchShare.question(url: nil, text: String(repeating: "a", count: 700)).count, ResearchShare.maxQuestion)
    }

    // MARK: - Home and jkai

    func testTheHomeLineAndTheReplyLine() throws {
        let new = try read(ResearchNew.self, "new")
        XCTAssertEqual(ResearchWords.homeLine(new)?.detail, "How often do trains run from Exampleton?: A new timetable")
        XCTAssertNil(ResearchWords.homeLine(try JSONDecoder().decode(ResearchNew.self, from: Data(#"{"runs":0,"latest":null}"#.utf8))))
        struct Reply: Decodable { let factCheck: ResearchFactCheck? }
        XCTAssertEqual(try read(Reply.self, "message-fact-check").factCheck?.found.first?.line, "Sources disagree about this")
    }
}

import Foundation

#if DEBUG
// Research in the demo (`SRDemo.isOn`): invented runs about an invented town,
// answered in the shape SR-Main answers in. Nothing here is kept or sent.

extension SRDemoFixtures {
    static func researchRoute(method: String, parts: [String], query: [String: String]) -> String? {
        // api, native, research, then what is under it.
        let under = Array(parts.dropFirst(3))
        switch under.count {
        case 0:
            if method == "POST" { return #"{"id":"demo-trains","run":null}"# }
            let asked = query["q"] ?? query["status"] ?? query["cursor"]
            return asked == nil ? researchBoard : #"{"runs":[\#(researchTrains),\#(researchOlder)],"nextCursor":null}"#
        case 1:
            if under[0] == "studio" { return researchStudio }
            if under[0] == "checks" { return method == "GET" ? researchChecks : nil }
            if under[0] == "things" { return #"{"items":[\#(researchThing),\#(researchAudio)],"total":2,"next":null}"# }
            if under[0] == "new" { return #"{"runs":1,"latest":{"id":"demo-trains","topic":"How often do trains run from Exampleton?","line":"A new timetable from May"}}"# }
            if under[0].hasPrefix("demo-") {
                if method != "GET" { return #"{"ok":true,"topic":"","everyHours":null,"endsAt":null}"# }
                if query["since"] == "demo" { return #"{"changed":false,"version":"demo"}"# }
                return under[0] == "demo-pay" ? researchWorking : researchRun
            }
            return nil
        default:
            if under[0] == "things" {
                if method != "GET" { return #"{"thing":\#(researchThing)}"# }
                if under[1] == "demo-audio" { return #"{"thing":\#(researchAudio),"content":\#(researchChapters)}"# }
                return #"{"thing":\#(researchThing),"content":{"type":"markdown","markdown":"Trains run every ten minutes on weekdays [1].\n\n## Sources\n1. [The timetable](https://example.test/timetable) (1 May 2026)","unsupported":[]}}"#
            }
            guard under[0].hasPrefix("demo-") else { return nil }
            return researchPart(method: method, part: under[1], rest: under.dropFirst(2).first, query: query)
        }
    }

    private static func researchPart(method: String, part: String, rest: String?, query: [String: String]) -> String? {
        switch part {
        case "things": return method == "GET" ? #"{"things":[\#(researchThing)]}"# : #"{"thing":\#(researchThing)}"#
        case "seen": return #"{"ok":true,"marked":true}"#
        case "control": return #"{"ok":true,"status":"paused","note":"Paused."}"#
        case "add": return #"{"ok":true,"as":"links","added":1,"already":0,"rejected":0,"started":false,"message":"1 added to read."}"#
        case "follow-up": return #"{"ok":true,"runId":"demo-trains","newRun":false,"message":"Added to this run."}"#
        case "findings" where query["id"] != nil: return #"{"finding":\#(researchFinding)}"#
        case "findings": return method == "GET" ? #"{"items":[\#(researchFinding),\#(researchDispute)],"total":2,"next":null}"# : #"{"ok":true,"dismissed":true}"#
        case "sources":
            guard rest != nil else { return #"{"items":[\#(researchSourceRow),\#(researchSourceMore)],"total":3,"next":null}"# }
            return method == "GET" ? researchSource : #"{"ok":true,"folder":"Research/Trains"}"#
        case "connections":
            if method != "GET" { return #"{"ok":true}"# }
            return #"{"runs":[{"runId":"demo-buses","linkId":"demo-link","title":"Buses in Exampleton","reason":"Both read the timetable."}],"things":[],"dismissed":[]}"#
        case "graph": return researchGraph
        default: return nil
        }
    }

    private static let researchChecks = #"""
    {"items":[{"id":"demo-check-1","claim":"Trains from Exampleton run all night.","status":"done","verdict":"contradicted","verdictLabel":"Contradicted","summary":"The timetable's last train is at 23:52.","evidence":[{"url":"https://example.test/timetable","title":"The timetable","publisher":"Example Gazette","stance":"contradicts","quote":"The last train leaves at 23:52"}],"runId":"demo-trains","error":null,"createdAt":"2026-12-29T09:00:00.000Z","checkedAt":"2026-12-29T09:01:00.000Z"},
              {"id":"demo-check-2","claim":"The station has a lift to every platform.","status":"done","verdict":"supported","verdictLabel":"Supported","summary":"Supported by Exampleton Council and Example Rail.","evidence":[],"runId":null,"error":null,"createdAt":"2026-12-27T09:00:00.000Z","checkedAt":"2026-12-27T09:01:00.000Z"},
              {"id":"demo-check-3","claim":"Fares go up in March.","status":"done","verdict":"not-found","verdictLabel":"Not enough to say","summary":"No page was found that settles this either way.","evidence":[],"runId":null,"error":null,"createdAt":"2026-12-26T09:00:00.000Z","checkedAt":"2026-12-26T09:01:00.000Z"}],"total":3,"next":null}
    """#

    private static let researchAudio = #"""
    {"id":"demo-audio","runId":"demo-trains","runIds":["demo-trains"],"kind":"audio","kindLabel":"Audio edition","title":"Trains from Exampleton, to listen to","status":"ready","statusWords":"Ready","error":null,"stale":null,"unsupported":[],"shared":false,"createdAt":"2026-12-28T11:00:00.000Z","updatedAt":"2026-12-28T11:00:00.000Z","preview":null,"costUsd":null,"can":{"remake":true,"delete":true,"share":false,"drive":true}}
    """#

    private static let researchChapters = #"""
    {"type":"chapters","chapters":[{"title":"How often they run","text":"Trains leave every ten minutes on weekdays, and every twenty at weekends."},{"title":"The first and the last","text":"The first is at twenty to six. The last is just before midnight."}]}
    """#

    private static let researchThing = #"""
    {"id":"demo-report","runId":"demo-trains","runIds":["demo-trains"],"kind":"report-md","kindLabel":"Report (text)","title":"Trains from Exampleton","status":"ready","statusWords":"Ready","error":null,"stale":null,"unsupported":[],"shared":false,"createdAt":"2026-12-28T10:00:00.000Z","updatedAt":"2026-12-28T10:00:00.000Z","preview":{"type":"markdown","text":"Every ten minutes."},"costUsd":null,"can":{"remake":true,"delete":true,"share":false,"drive":true}}
    """#

    private static let researchStudio = #"""
    {"canDraft":true,"forms":[{"id":"briefing","label":"Briefing"},{"id":"letter","label":"Letter"}],"lengths":[{"words":500,"label":"Middling, about 500 words"}],"runs":[{"id":"demo-trains","topic":"How often do trains run from Exampleton?","findings":1}],"findings":{"items":[{"id":"demo-fact","text":"Trains run every ten minutes on weekdays.","standing":"agreed","standingLabel":"Several sources agree","date":null,"runId":"demo-trains","runTopic":"Trains from Exampleton","number":1,"source":{"title":"The timetable","url":"https://example.test/timetable"}},{"id":"demo-fact-2","text":"The last train leaves just before midnight.","standing":"disputed","standingLabel":"Disputed","date":null,"runId":"demo-trains","runTopic":"Trains from Exampleton","number":2,"source":{"title":"Weekend services","url":"https://example.test/weekends"}}],"total":2,"next":null},"drafts":[]}
    """#

    private static let researchTrains = #"""
    {"id":"demo-trains","topic":"How often do trains run from Exampleton?","way":"Keeps looking, knowledge","status":"resting","live":true,"sentence":"3 sources, 2 findings","summary":"Every ten minutes on weekdays, half as often at weekends.","createdAt":"2026-12-28T09:30:00.000Z","completedAt":"2026-12-28T09:42:00.000Z","newCount":1,"sources":3,"findings":2,"canAdd":true}
    """#

    private static let researchPay = #"""
    {"id":"demo-pay","topic":"What does a signaller earn?","way":"Look into it, knowledge","status":"working","live":true,"sentence":"Working: 2 sources","summary":"","createdAt":"2026-12-29T08:00:00.000Z","completedAt":null,"newCount":0,"sources":2,"findings":0,"canAdd":true}
    """#

    private static let researchOlder = #"""
    {"id":"demo-buses","topic":"Buses in Exampleton","way":"Brief, knowledge","status":"complete","live":false,"sentence":"6 sources, 9 findings","summary":"The 14 is the only one that runs after ten at night. It stops at the station and the hospital.","createdAt":"2026-12-20T09:30:00.000Z","completedAt":"2026-12-20T09:42:00.000Z","newCount":0,"sources":6,"findings":9,"canAdd":true},
    {"id":"demo-kitchen","topic":"Is an induction hob worth it in a rented flat?","way":"Look into it, decision","status":"complete","live":false,"sentence":"8 sources, 12 findings","summary":"Yes, if it is a plug-in one. A fitted hob needs its own circuit, and the landlord's word.","createdAt":"2026-12-14T09:30:00.000Z","completedAt":"2026-12-14T10:12:00.000Z","newCount":0,"sources":8,"findings":12,"canAdd":true}
    """#

    private static let researchTides = #"""
    {"id":"demo-tides","topic":"Plans for the old harbour","way":"Keeps looking, policy","status":"resting","live":true,"sentence":"Looks again tomorrow","summary":"","createdAt":"2026-12-22T08:00:00.000Z","completedAt":null,"newCount":0,"sources":4,"findings":5,"canAdd":true}
    """#

    private static var researchBoard: String {
        #"""
        {"owner":true,"can":{"add":true,"watch":true,"make":true,"draft":true},
         "ways":[{"id":"instant","label":"Quick answer","gets":"A short answer from what the model already knows.","long":false,"takes":"Under 30 seconds"},
                 {"id":"scan","label":"Scan","gets":"One round of searching, written up with its sources.","long":false,"takes":"Under 2 minutes"},
                 {"id":"brief","label":"Brief","gets":"A fuller cited write-up, while you wait.","long":false,"takes":"Under 2 minutes"},
                 {"id":"once","label":"Look into it","gets":"Reads widely, tests what it finds and says what is still open.","long":true,"takes":"No fixed time"},
                 {"id":"standing","label":"Keep looking","gets":"Does the same, then comes back to see what has changed.","long":true,"takes":"Until the date you give, or until you stop it"}],
         "kinds":[{"id":"knowledge","label":"Knowledge","blurb":"Understand a subject: what is agreed, what is not, and what is still open."},
                  {"id":"decision","label":"Decision","blurb":"Choose between options against criteria set first."}],
         "grounding":[{"id":"off","label":"No search"},{"id":"free","label":"Search, free"}],
         "lead":{"run":\#(researchTrains),"headline":"Weekend trains double from May, when the new timetable starts","body":"They go from hourly to every half hour.","material":true,"at":"2026-12-29T07:00:00.000Z"},
         "live":[\#(researchPay),\#(researchTides)],"recent":[\#(researchTrains),\#(researchOlder)],"total":5,"runs":[\#(researchPay),\#(researchTrains),\#(researchTides),\#(researchOlder)],"nextCursor":null}
        """#
    }

    private static var researchRun: String { #"""
    {"changed":true,"version":"demo","run":{"id":"demo-trains","topic":"How often do trains run from Exampleton?","way":"Keeps looking, knowledge","mode":"standing","engine":"steps","status":"resting","live":true,"sentence":"3 sources, 2 findings","now":null,"error":null,"goals":[],"createdAt":"2026-12-28T09:30:00.000Z","completedAt":null,"elapsedMs":720000,"round":2,"nextRoundAt":"2027-02-01T09:00:00.000Z","endsAt":"2027-03-01T09:00:00.000Z","everyHours":24,"parent":null,
     "can":{"pause":true,"resume":false,"stop":true,"add":true,"followUp":true,"watch":true,"make":true,"dismiss":true,"delete":true},
     "counts":{"sources":3,"newSources":0,"findings":2,"counterFindings":0,"updates":1},
     "report":{"summary":"Every ten minutes on weekdays, and half as often at weekends.","answer":"Trains run **every ten minutes** on weekdays [1]. At weekends they are half as often [1, 2].","sections":[{"key":"detail","title":"The detail","markdown":"- The first train leaves at 05:40 [1].\n- The last one is just before midnight [2]."},{"key":"why","title":"Why weekends are slower","markdown":"Track work takes one of the two lines out of use from Saturday morning [2]. The council expects that to end in the spring [2]."}],
       "tables":[{"title":"How often","columns":["Day","Gap"],"rows":[["Weekday","10 minutes"],["Weekend","20 minutes"]]}],
       "disputes":[{"headline":"Sources give two times for the last train","factIds":["demo-fact"]}],"openQuestions":["What happens on bank holidays?"],"wouldChange":["A new timetable."],"cited":{"sentences":2,"cited":2}},
     "standings":[{"id":"agreed","label":"Several sources agree","n":1},{"id":"disputed","label":"Disputed","n":1}],
     "refs":[{"number":1,"sourceId":"demo-source","title":"The timetable","publisher":"Example Gazette","url":"https://example.test/timetable"},
             {"number":2,"sourceId":"demo-source","title":"Weekend services","publisher":"Exampleton Council","url":"https://example.test/weekends"}],
     "updates":[{"id":"demo-update","kind":"finding","headline":"A new timetable from May","body":"Weekend trains go from hourly to every half hour.","material":true,"at":"2026-12-29T07:00:00.000Z","factIds":[],"sourceIds":[],"isNew":true}],
     "things":[\#(researchThing)],"watches":[{"id":"demo-watch","sourceId":"demo-source","title":"The timetable","url":"https://example.test/timetable","status":"on","everyHours":24,"important":true,"lastCheckedAt":"2026-12-29T07:00:00.000Z","lastChangedAt":null,"error":null}],
     "ran":{"rounds":2,"documents":3,"steps":[{"kind":"read","status":"done","note":"Read The timetable","at":"2026-12-28T09:33:00.000Z"}],"searches":[{"query":"weekend timetable","status":"done","reason":null}],
            "used":{"paidSearches":2,"paidToday":0,"modelCalls":14,"modelToday":0},"limits":{"paidPerRun":10,"paidPerDay":10,"modelCallsPerRun":160,"modelCallsPerDay":160,"maxDocuments":40,"maxRounds":3}}}}
    """# }

    private static let researchWorking = #"""
    {"changed":true,"version":"demo","run":{"id":"demo-pay","topic":"What does a signaller earn?","way":"Look into it, knowledge","mode":"once","engine":"steps","status":"working","live":true,"sentence":"Working: 2 sources","now":"Reading a page","error":null,"goals":[],"createdAt":"2026-12-29T08:00:00.000Z","round":1,
     "can":{"pause":true,"resume":false,"stop":true,"add":true,"followUp":true,"watch":true,"make":true,"dismiss":true,"delete":true},
     "counts":{"sources":2,"newSources":0,"findings":0,"counterFindings":0,"updates":0},"report":null,"standings":[],"refs":[],"updates":[],"things":[],"watches":[],"ran":null}}
    """#

    private static let researchFinding = #"""
    {"id":"demo-fact","text":"Trains run every ten minutes on weekdays.","standing":"agreed","standingLabel":"Several sources agree","dismissed":false,"isCounter":false,"round":1,"eventDate":"2026-05-01T00:00:00.000Z","backing":[1,2],"against":[],"quotes":[{"sourceId":"demo-source","number":1,"stance":"supports","quote":"Trains run every ten minutes"}]}
    """#

    private static let researchDispute = #"""
    {"id":"demo-fact-2","text":"The last train leaves just before midnight.","standing":"disputed","standingLabel":"Disputed","dismissed":false,"isCounter":false,"round":2,"eventDate":null,"backing":[1],"against":[2],"quotes":[{"sourceId":"demo-source","number":1,"stance":"supports","quote":"The last train leaves at 23:52"},{"sourceId":"demo-source-2","number":2,"stance":"contradicts","quote":"The last service is at 23:20"}]}
    """#

    private static let researchSourceMore = #"""
    {"id":"demo-source-2","number":2,"title":"Weekend services","publisher":"Exampleton Council","url":"https://example.test/weekends","isFile":false,"kind":"page","addedBy":"search","readState":"used","publishedAt":null,"fetchedAt":"2026-12-28T09:34:00.000Z","isNew":true,"findings":1,"watched":false,"hasText":true,"driveFileId":null},
    {"id":"demo-source-3","number":null,"title":"Notes from the platform","publisher":null,"url":null,"isFile":true,"kind":"file","addedBy":"you","readState":"used","publishedAt":null,"fetchedAt":"2026-12-28T09:35:00.000Z","isNew":false,"findings":0,"watched":false,"hasText":true,"driveFileId":"demo-file"}
    """#

    private static let researchSourceRow = #"""
    {"id":"demo-source","number":1,"title":"The timetable","publisher":"Example Gazette","url":"https://example.test/timetable","isFile":false,"kind":"page","addedBy":"search","readState":"used","publishedAt":null,"fetchedAt":"2026-12-28T09:33:00.000Z","isNew":false,"findings":2,"watched":true,"hasText":true,"driveFileId":null}
    """#

    private static let researchSource = #"""
    {"source":{"id":"demo-source","number":1,"title":"The timetable","publisher":"Example Gazette","author":null,"url":"https://example.test/timetable","isFile":false,"publishedAt":null,"fetchedAt":"2026-12-28T09:33:00.000Z","snippet":"Every ten minutes.","quotes":[{"factId":"demo-fact","finding":"Trains run every ten minutes on weekdays.","stance":"supports","quote":"Trains run every ten minutes"}],"hasText":true,"text":"Trains run every ten minutes on weekdays.\n\nAt weekends they run every twenty.","textCut":false,"watched":true,"can":{"watch":true,"keep":true}}}
    """#

    private static let researchGraph = #"""
    {"name":null,"thing":{"ref":"research:demo-trains","kind":"research","title":"Trains from Exampleton","says":"Every ten minutes on weekdays.","day":"2026-12-28","until":null,"href":"/research/demo-trains","names":[]},
     "ties":[{"id":"demo-rail","label":"Example Rail","group":"organisation","how":"in it"},{"id":"demo-town","label":"Exampleton","group":"place","how":"in it"}],
     "with":[{"ref":"research:demo-buses","kind":"research","title":"Buses in Exampleton","says":"","day":"2026-12-20","until":null,"href":"/research/demo-buses","names":[],"why":"Both read the timetable."}]}
    """#
}
#endif

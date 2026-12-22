import Foundation

/// The Family tab's demo household. Central Park, never a real address: the
/// repo is public, and a route starts at somebody's front door.
///
/// Built as JSON and DECODED, not constructed in Swift, so the fixture goes
/// through the same decoder a real view does and cannot quietly drift from it.
extension SRDemoFixtures {
    static func householdView(now: Date) -> HouseholdViewResponse {
        let iso = ISO8601DateFormatter()
        let at = { (minutesAgo: Double) in iso.string(from: now.addingTimeInterval(-minutesAgo * 60)) }
        let epoch = { (minutesAgo: Double) in Int(now.addingTimeInterval(-minutesAgo * 60).timeIntervalSince1970) }

        // A walk up the park's east side and back, a fix a minute, with a
        // twenty-minute hole in the middle so the line breaks where it should.
        var walk: [String] = []
        for i in 0..<40 {
            let minutesAgo = Double(115 - i * 2 - (i >= 20 ? 20 : 0))
            let t = Double(i) / 39
            let lat = 40.7644 + 0.012 * sin(t * .pi)
            let lon = -73.9730 + 0.004 * t
            walk.append("[\(String(format: "%.5f", lat)),\(String(format: "%.5f", lon)),\(epoch(minutesAgo))]")
        }
        let school = (0..<12).map { i in
            "[\(String(format: "%.5f", 40.7812 - Double(i) * 0.0009)),\(String(format: "%.5f", -73.9665 - Double(i) * 0.0004)),\(epoch(Double(400 - i * 3)))]"
        }

        // The same answer `AccessStore` holds in demo mode, so the view and
        // the tab bar never disagree.
        let access = SRDemo.access
        let accessJSON = "{\"owner\":\(access.owner),\"chat\":\(access.chat),\"news\":\(access.news),\"research\":\(access.research),\"notes\":\(access.notes),\"intel\":\(access.intel),\"family\":\(access.family),\"games\":\(access.games),\"sitePair\":null}"

        // Sam's week: school days out, a weekend in. Dates count back from
        // `now`, so "Yesterday" is always the first row.
        let dayFormat = DateFormatter()
        dayFormat.calendar = Calendar(identifier: .gregorian)
        dayFormat.locale = Locale(identifier: "en_US_POSIX")
        dayFormat.dateFormat = "yyyy-MM-dd"
        let week = [(312, 1.9, "07:48"), (298, 2.1, "07:51"), (0, 0.0, ""), (41, 1.2, "10:30"), (305, 1.8, "07:45"), (320, 2.4, "07:40"), (290, 1.9, "07:55")]
        let days = week.enumerated().map { index, day -> String in
            let date = dayFormat.string(from: now.addingTimeInterval(-Double(index + 1) * 86_400))
            let firstOut = day.2.isEmpty ? "null" : "\"\(day.2)\""
            let stops = day.0 == 0 ? "[]" : day.0 < 60 ? "[\"Home\",\"The Boathouse\",\"Home\"]" : "[\"Home\",\"School\",\"Home\"]"
            return "{\"date\":\"\(date)\",\"firstOut\":\(firstOut),\"minutesOut\":\(day.0),\"distanceKm\":\(day.1),\"stops\":\(stops)}"
        }

        // When Alex and Sam first went out, on the sky's clock, so the
        // horizon under Today's sun has them there at whatever time the
        // showcase asked for (`-SRDemoClock`). In step with their time out:
        // Alex has been out 127 minutes. A time that would land yesterday
        // is just after midnight instead.
        let sky = SRDemo.skyNow()
        let hhmm = { (minutesAgo: Double) -> String in
            let calendar = Calendar.current
            let then = sky.addingTimeInterval(-minutesAgo * 60)
            guard calendar.isDate(then, inSameDayAs: sky) else { return "00:05" }
            let hm = calendar.dateComponents([.hour, .minute], from: then)
            return String(format: "%02d:%02d", hm.hour ?? 0, hm.minute ?? 0)
        }
        let alexOut = hhmm(127)
        let samOut = hhmm(160)

        // An evening in (`-SRDemoTogether`): these three are home with Robin.
        let together = SRDemo.isTogetherShot
        let house = { (minutesAgo: Double) in "{\"lat\":40.7644,\"lon\":-73.9730,\"at\":\"\(at(minutesAgo))\"}" }
        let alexIs = together ? #""status":"home","line":"At home · seen 2m ago""# : #""status":"out","line":"Bethesda Terrace · seen 2m ago""#
        let alexAt = together ? house(2) : "{\"lat\":40.7740,\"lon\":-73.9708,\"at\":\"\(at(2))\"}"
        let alexMoving = together ? "null" : "{\"mode\":\"walking\",\"speedKmh\":4.8,\"since\":\"\(at(9))\"}"
        let samIs = together ? #""status":"home","line":"At home · seen 6m ago""# : #""status":"out","line":"At School · seen 6m ago""#
        let samAt = together ? house(6) : "{\"lat\":40.7713,\"lon\":-73.9709,\"at\":\"\(at(6))\"}"
        let patIs = together ? #""status":"home","line":"At home · seen 9m ago""# : #""status":"off","line":"Not sharing their location.""#
        let patSeen = together ? "\"\(at(9))\"" : "null", patAt = together ? house(9) : "null"

        let json = """
        {"view":{"generatedAt":"\(at(1))","viewer":"owner","people":[
          {"subject":"alex","name":"Alex","self":true,\(alexIs),
           "batteryPct":64,"lastSeenAt":"\(at(2))","position":\(alexAt),
           "moving":\(alexMoving),
           "today":{"firstOut":"\(alexOut)","minutesOut":127,"distanceKm":4.6,"stops":["Home","The Boathouse","Bethesda Terrace"],"trail":[\(walk.joined(separator: ","))]}},
          {"subject":"sam","name":"Sam","self":false,\(samIs),
           "batteryPct":18,"lastSeenAt":"\(at(6))","position":\(samAt),
           "today":{"firstOut":"\(samOut)","minutesOut":312,"distanceKm":1.9,"stops":["Home","School"],"trail":[\(school.joined(separator: ","))]},
           "days":[\(days.joined(separator: ","))]},
          {"subject":"robin","name":"Robin","self":false,"status":"home","line":"At home · seen 4m ago",
           "batteryPct":91,"lastSeenAt":"\(at(4))","position":{"lat":40.7644,"lon":-73.9730,"at":"\(at(4))"},
           "today":{"firstOut":null,"minutesOut":0,"distanceKm":0,"stops":[],"trail":[]}},
          {"subject":"kit","name":"Kit","self":false,"status":"unknown","line":"Last at The Reservoir · 2h ago",
           "batteryPct":null,"lastSeenAt":"\(at(130))","position":{"lat":40.7851,"lon":-73.9626,"at":"\(at(130))"},"today":null},
          {"subject":"pat","name":"Pat","self":false,\(patIs),
           "batteryPct":null,"lastSeenAt":\(patSeen),"position":\(patAt),"today":null}
        ],"access":\(accessJSON)},"updated":"\(at(1))"}
        """
        do {
            return try JSONDecoder().decode(HouseholdViewResponse.self, from: Data(json.utf8))
        } catch {
            // A fixture that no longer decodes is a test failure, not a blank tab.
            fatalError("demo household view no longer decodes: \(error)")
        }
    }
}

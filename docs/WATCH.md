# Apple Watch

What the companion does on a wrist, what it deliberately does not, and what
each step costs. Phases 0, 1, 2 and 4 (workouts) are built. Phase 3 is not (see
below).

**Signing.** Phases 1 and 2 need an App Group and two App IDs registered by
hand once ([Apple Watch setup](WATCH-SETUP.md)); the TestFlight job then gets
their profiles from Apple itself (`scripts/asc-watch-profiles.py`). Until then
it uploads the iPhone app alone, exactly as before, and says so in its log. CI
builds everything for the simulator, where no profile is needed.

## What a watch is for, here

The phone does two jobs: it **collects** (HealthKit, location, the motion gate)
and it **reads the site** (Today, Chat, News, Flows). The Watch already does
most of the first job for free: what it records reaches the phone's HealthKit,
and the phone uploads it. So the watch app mirrors no tab, and the only thing it
collects is a workout you start on it (Phase 4). It is three things:

1. **A glance:** Today, shrunk to what fits on a wrist.
2. **A few verbs that need no reading:** clear an alert, sync now, speak a note.
3. **A workout recorder** that knows what the coach asked for today.

## Two constraints that shape it

**Signing.** The TestFlight lane holds one distribution certificate and ONE App
Store profile, for the app. That is why the app has no widgets, no share
extension and no push (see `SRAppIntents.swift` and `AlertStore.swift`). A
watch app is a second target with its own bundle identifier and profile.
Complications are a WidgetKit extension, which is a third. The phases are cut so
that each new profile is a decision of its own.

**Credentials.** Both device tokens are in the Keychain as `…ThisDeviceOnly`,
and the README takes the question of who holds which credential seriously. So
the Watch starts out holding NONE. The phone pushes it a small snapshot over
WatchConnectivity, the Watch sends its actions back as messages, and the phone
makes every network call. Revoking the phone therefore revokes the Watch. The
cost is that a Watch away from its phone (on its own Wi-Fi or LTE) cannot
refresh; Phase 3 addresses that, if it ever matters.

## Phase 0: buttons on the alerts you already get (built)

iOS forwards a local notification to the Watch whenever the phone is locked and
the Watch is on a wrist, and it brings the notification category's actions with
it. A background action is handed back to this app on the phone, which iOS wakes
to handle it. Nothing on the Watch has to exist.

Until now every alert was raised with `categoryIdentifier = alert.category` and
no category was ever registered, so no alert had a button anywhere. Now:

| Category | Worn by | Buttons |
| --- | --- | --- |
| `sr.alert` | every site alert but a lapsed connection | **Mark read**, **Clear from Today** |
| `sr.connections` | a lapsed connection | none |
| `sr.gate.confirm` | a jkai turn about to send, unlock, delete or spend | **Approve** (opens the app), **Reject** |
| `sr.gate.plan` | a jkai turn waiting on its plan | **Approve plan**, **Reject** |
| `sr.gate.clarify` | a jkai turn with a question | **Reply** |

- **Two fixed identifiers, not one per site category.** A category is matched
  by identifier, and the site's categories are open-ended. An unregistered one
  would raise with no buttons at all. The site's category moves to `userInfo`,
  which it was already copied into, and the tap handler reads it from there. A
  notification raised before this change still routes, because the handler
  falls back to the identifier. Household and game notifications keep their
  own unregistered identifiers, so they have no buttons, and route as before.
  The personal-health connection check sets no identifier at all, so a tap on it
  used to land on Today; reading `userInfo` first now opens the connections
  list it was meant to.
- **Clear from Today** is local, exactly like the swipe on the Today card
  (`AlertStore.clearedFromToday`). A store a screen is already holding is told to
  re-read, so the card is right the moment the phone is unlocked.
- **Mark read** sends the same `{"read": [id]}` as opening an alert on the
  phone (`AlertStore.markRead`), then reads the unread count back from the site
  for the badge rather than subtracting one: the alert may already have been
  read on the website. It is owner-only, like every inbox call, because a
  notification can outlive the access that raised it. If the request fails,
  nothing changes, so the badge never drops against a server that disagrees.
- **Lapsed connections get no buttons.** The fix is a sign-in in a browser or a
  password typed into the app, and a wrist can do neither. Clearing one would
  hide the only alert that means something has stopped working.
- **One button opens the app: Approve on a confirmation.** The site takes that
  yes only with a signature Face ID opened (`Site/Presence.swift`), and iOS
  asks for Face ID only in the app. Pressed on the wrist it opens the Watch app
  instead, which says it is not approved yet and to do it on the iPhone
  (`WatchNotices`). Every other button does its whole job in the background, so
  it behaves the same on the Watch as on a lock-screen banner. Tapping the
  notification still opens the app, as before.

The limitation from `AlertStore.swift` still applies: with no push certificate
the phone PULLS alerts during background refresh, so an alert reaches the wrist
as late as it reaches the phone.

The routing is pure and covered by `AlertActionsTests`. Pressing a button is
device-only; see [Device testing](DEVICE-TESTING.md#apple-watch).

## Phase 1: the watch app (built; one new target, one new profile)

As built, and where it differs from the plan below:

- **Code.** `ios/SRAppleWatch/` (the app), `ios/Shared/WatchShared.swift`
  (`WatchSnapshot`, `WatchCommand`, `WatchReply`: compiled into the phone, the
  Watch and the complications, so the contract cannot drift), and
  `ios/SRAppleApp/Watch/WatchBridge.swift` (the phone's side).
- **When the snapshot is sent.** Not on named events: the bridge subscribes to
  the stores that already hold each input (Today's payload, the inbox the app
  shell holds, the connections, the upload queue and gate, the pins, the
  access) and sends when any moves, coalesced to one send per burst and
  skipped when only the timestamp changed. Still no network call of its own.
- **Areas, side by side.** Today, Train, Note, Alerts, Workflows, iPhone, with
  the phone's line lying along the foot of the screen and a stop on it for each
  (`WatchArea`). Across is always another area; up and down is always more of
  this one. They were vertical pages until January 2027, which nobody could tell
  from a long page. So nothing inside an area may use a sideways swipe: an
  alert is tapped, then marked read or cleared.
- **Nothing is asked from here.** Ask jkai and the quick answer were on Today
  until January 2027 and went because they weren't wanted. Siri still gives a quick
  answer (`QuickAnswerIntent`).
- **Figures.** Readiness and recovery (same sources as Today's rings), then
  HRV, resting heart rate and sleep when the site sent them.
- **Sync now** answers at once ("Syncing on your iPhone") and runs a sync with
  the 15-second collection window a background refresh gets: a sync can take
  longer than a Watch waits for a reply, and the next snapshot's queue count
  is the result.
- **Out of reach.** A command is sent with `sendMessage` when the phone is
  reachable and queued with `transferUserInfo` when it is not; the Watch says
  "Queued for your iPhone".
- **Spec.** `ios/app.yml` is the iPhone app alone; `ios/watch.yml` adds the two
  Watch targets; `ios/project.yml` includes both. Every bundle ID derives from
  `SR_BUNDLE_ID`, and each target names its own `SR_*_PROFILE`.
- **CI.** A step builds the Watch scheme for a watchOS simulator before the
  iPhone tests, and fetches the watchOS platform if the runner image lacks it.
  The job's timeout went from 35 to 50 minutes.
- **Tests.** `WatchBridgeTests`: who gets what in the snapshot, the context and
  every command round-tripping, malformed commands refused, the pin limit.

The plan, as written before it was built:

- **Target.** `SRAppleWatch`, a single-target SwiftUI watchOS app, watchOS 10+
  (the release alongside iOS 17), embedded in the iOS app through `project.yml`.
  Bundle identifier `com.strangeramblings.com.appleapp.watchkitapp`.
- **Phone side.** A `WatchBridge.swift` builds a small `Codable`
  `WatchSnapshot` and sends it with `updateApplicationContext`. That happens
  whenever the Today payload loads, alerts refresh or a `flush()` finishes, so it
  costs no extra network calls. It is built from what this person's access
  allows (`AccessStore`), exactly as their Today is: a family member's Watch
  never carries the owner's inbox or site figures. The snapshot holds:
  - readiness score and label; recovery, HRV, resting heart rate and sleep
    figures (from `TodayHealth`)
  - the three uncleared alerts Today would show (`TodayAlerts.rows`) and the
    unread count
  - sync health: queue count, last upload, motion-gate state. "An app that
    switches its own sensor off has to be watchable", and the wrist is where
    you would look.
  - whether a site connection needs re-authorising
- **Screens.**
  1. **Today:** the Readiness and Recovery rings from the snapshot. The Move
     ring is read on the Watch itself with `HKActivitySummaryQuery`, the way
     `MoveRingStore` does it on the phone, so it is live rather than hours
     behind the last upload.
  2. **Alerts:** swipe to mark read or clear, sent to the phone as a
     `sendMessage` and handled by `AlertStore`. The phone stays the single
     source of truth.
  3. **Status:** queue, last upload, gate state, and **Sync now** (the
     `SyncNowIntent` path).
- **Design.** `SRRegister.ink`: cream type on ink. watchOS is always dark,
  the phone is light-locked, and the ink register exists for exactly this. Bundle
  two faces only: JetBrains Mono for labels, Inter Display for figures.

### Build and CI changes

- **`project.yml`:** a watchOS `application` target with
  `WKCompanionAppBundleIdentifier`, and the iOS target depending on it so it is
  embedded. Signing settings move to per-target: `testflight.yml` passes ONE
  `PROVISIONING_PROFILE_SPECIFIER` on the command line, which would apply to
  both targets and fail the archive.
- **Portal:** register the watch App ID and mint its App Store profile.
- **`testflight.yml`:** a `WATCH_PROVISION_PROFILE_BASE64` secret;
  `install-signing.sh` installs both profiles, and `ExportOptions` maps both
  bundle identifiers.
- **`check.yml`:** build the watch scheme for a watchOS simulator inside the
  existing macOS job, not a second 10x runner. The `ios/` path filter already
  covers it.
- **Tests:** WatchConnectivity barely works in a simulator, so the snapshot
  builder stays pure and unit-tested, the same approach the motion gate takes.
  The round trip goes on the device checklist.

## Phase 2: complications and pinned flows (built; a third profile)

As built: `ios/SRAppleWatchWidgets/` has two complications, **Readiness**
(circular gauge, corner, inline, rectangular with recovery and unread) and
**Alerts** (unread count). They read the snapshot the Watch app writes to the
App Group, and the app reloads their timelines on every new snapshot.
Pinned workflows are chosen on the phone (a workflow's menu → Pin to Apple
Watch; three at most, kept on the phone, titles kept current from the list).
The phone runs one only if it is STILL pinned when the request arrives, so an
old snapshot on the wrist cannot start a workflow unpinned since.

The plan:

- **Complications and Smart Stack:** a WidgetKit extension on the Watch
  showing the Readiness ring and an unread count. It reads the snapshot through
  an App Group, which is one more capability on both App IDs.
- **Pinned flows:** run up to three chosen workflows, each behind a
  confirmation step, through the phone and
  `POST api/native/workflows/:slug/run`. A tap on a wrist is too easy to make by
  accident for a side effect without one.

## Phase 3 (optional, not built): refresh without the phone

Not built, deliberately. It needs a new endpoint on the site (SR-Main) that
mints and revokes a watch-scoped token, which is outside this repository;
building the Watch half against an endpoint that does not exist would be
guessing at its contract. Worth doing only if the phone is often left behind.

A read-only, watch-scoped token, minted on the phone and handed over WCSession,
good for `api/native/today` only. It would be listed and revocable beside the
other devices. Worth it only if the phone is often left behind.

## Phase 4: workouts (built; no new profile)

Records the coach's session for today, or any of a dozen other activities, and
talks the wearer through it.

**Who decides what.** The coach in SR-Health cuts today's sessions into steps
(`wrist` in its brief, `docs/coach.md` there): how long each is, and the heart
rate or pace it is held to. The site and the phone pass that on unread. The
Watch follows it. `ios/Shared/WorkoutPlan.swift` is its shape.

**The path of a workout.** `HKWorkoutSession` and its live builder on the Watch,
with the route from the Watch's GPS and the climb from its barometer, saved to
Apple Health as an ordinary workout. `HealthCollector` on the phone uploads it
with its route, series and effort as it does any other. Nothing new talks to the
site, and the Watch still holds no credential. When one is saved the Watch asks
the phone to sync, so it doesn't wait for the hour.

**What is said.** `WorkoutGuide` takes a second's readings and answers with what
to say about them, usually nothing. It is pure and tested on Linux
(`WorkoutGuideTests`, `scripts/home-check.sh`). Its rules are at the top of the
file; the ones to keep:

- A heart rate gets two minutes to settle before it is judged, and a repeat under
  three minutes is never judged by it.
- Off for twenty seconds before anything is said, then 75 seconds before it is
  said again, and twice that each time after.
- Only a hard step is ever told to speed up.
- The end of the session is announced and the recording carries on.

**Who says it.** Only the iPhone can turn its own music down. So the Watch sends
the words (`WatchCommand.say`) and `WorkoutVoice` says them there: music dips, a
podcast pauses. It refuses when nothing is playing and no headphones are in, when
a capture is recording, or when the words arrive more than four seconds late, and
then the Watch speaks (`WatchVoice`). Settings on the Watch can pin it to either
or turn it off. Every cue is a tap on the wrist as well.

**The screen.** The session is the phone's line, and whoever is running is the
dot going down it (`WorkoutLive`, `WatchLine`; what it shows is decided in
`WorkoutStory`, which is pure and tested with the guide).

- The stop at the top is the step just left, the one at the foot is the next. With
  no plan they are kilometres, or ten minutes indoors.
- Behind the dot the line is what was measured, and swings right for harder. Its
  colour is the heart's zone. When the step is held to that figure, the faint lane
  is what was asked for. Ahead it is dotted.
- The light behind it means one thing on every figure: whether this is what was
  asked for. With nothing asked for, it is the zone.
- The crown, or a finger up and down, changes the figure and bends the line into
  the new one: heart, pace or speed, form, power, climb. Only those that can be
  measured are there.
- A tap stands back from it: every stop so far, every one to come, and the time of
  day it ends.
- Across: the buttons, the line, the music (`NowPlayingView`, which must have the
  screen to itself). Weights have a page more, with a stop for each lift.
- What is said is also a poster for four seconds, for a wrist raised at the tap.

Screens are photographed on two sizes of Watch by running `check.yml` by hand
(`watch-screens`), from invented figures in `WorkoutDemo`.

**Drawn, not listed.** Each screen has one big figure and a chart of the rest
(`WorkoutCharts`): heart on a scale of the five zones, pace as the last kilometres,
form, power and climb as their last five minutes.

**Zones and the segment.** Two more on the crown. Zones are five coloured bars, as
tall as the time spent in each, with the one you are in lit. The segment is the one
you are on, or the nearest ahead: you and your best go side by side down it, and a
dial for how hard the rest would be, with the pace it takes. `SegmentChase` (pure,
tested) works it out.

- The phone fetches the segments round the start (`WatchCommand.segments`,
  `SegmentPack`), each with its best go laid along it. From then on the Watch does
  the sums alone; it asks again a few kilometres on, if the phone is there.
- How hard it is goes by one figure: how much quicker than now the rest has to be,
  against how the best go took the same ground, so its hills are allowed for. Up to
  5% is close, up to 15% hard, more a long way off. The heart isn't part of that.

**Coach.** A button on the controls page: easy, steady or hard, for an outing with no
plan. It is held by the same rules as a planned step.

**Way back.** Also on the controls page. `WayHome` (pure, tested) turns the route so
far round and leads along it, with the turn by the compass and a tap when you stray.
It needs neither the phone nor a signal, and only knows the way this workout came.

**If it crashes.** watchOS opens the app again and hands the session back; the
step, the splits and the zones are kept every fifteen seconds and picked up, and
the line and the route once a minute.

**Background modes.** `workout-processing`, plus `audio` and `location` for the
voice and the route with the wrist down. Info.plist only: no capability, so no
change to the profiles.

**Not known.** Apple says VO₂ max is estimated from walks, runs and hikes "in the
Workout app". Whether one recorded here counts is not documented; see the device
checklist.

**Screens in CI.** `gh workflow run check.yml --ref <branch> -f watch_only=true`
builds the Watch alone and photographs every screen on invented figures
(`WorkoutDemo`, DEBUG only).

## Phase 5: spoken notes (built; no new profile)

Press, talk, save, and it is a note in the site's notebook, with the recording on
it and the words written out. The owner's only, as the notebook is.

**The path of a note.** `WatchNotes` records it to a file named by a new id
(`WristNote`, in both apps). `transferFile` hands it to the iPhone, now or when
the two next meet; the Watch's copy goes only when watchOS says it arrived.
`NoteQueue` on the phone holds it until `POST api/native/notes/voice` says the site
has it, trying again each time the app is opened or woken. The id becomes the
note's own, so a repeat is the same note and not a second one. The site writes the
words out afterwards, so nothing waits on that.

- The Note page says how many are still here or still on the phone, and nothing
  when there are none.
- Ten minutes at most, about what the site's transcriber writes down in one go; then
  it saves itself. Under a second is not kept. A call
  ends it and keeps what was said. Lowering the wrist doesn't (`audio`).
- A recording cut off by a crash is lost: the file can't be read without its end.
- The phone sends notes while it is locked, so its copies are readable from the
  first unlock after a restart, and not before.
- Not during a workout, whose screen has no room for another button.

## Deliberately not on the Watch

- Chat transcripts, the news desk, the movement map, the flow editor. They are
  reading and editing screens.
- HealthKit collection or location outside a workout. The phone already uploads
  what the Watch records by itself, and a second collector would double-count
  steps, which the README already warns about for phone-plus-Watch sums.
- In a workout: pausing by itself when you stop, swimming, the Action button, and
  the same screen on the iPhone.

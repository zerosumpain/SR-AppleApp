# SR-AppleApp

Native iPhone companion and private API pilot for Strange Ramblings. Its browser
views live on the main site: pairing and sharing on `/welcome`, phones on
`/admin/access/devices`, health on `/health`, movement on `/home/people`.

- **Private health:** steps, heart rate, resting heart rate, sleep stages and workouts.
- **Family locations:** latest shared position, accuracy, recorded time and received time.
- **Your own movement, as data for a map:** a day listed as journeys and the stops between them, with the gaps left as gaps, and that day's heart rate, workouts, sleep and steps for one timeline under it. The main site's `/home/people` draws it (`GET /api/apple/household/day`), for that person's own page only — the family tab shares a latest position, this shares a history.
- **Adaptive location recording:** targets 10 minutes stationary, 5 seconds moving and 1 second in a vehicle, with a 3-minute stop threshold. These are best-effort recording intervals, not guaranteed GPS or upload schedules.
- **Motion-gated GPS (optional, off by default):** when the phone has been still long enough the app drops a geofence, switches GPS off and lets iOS suspend it. A geofence exit, significant change or visit departure wakes it; it then reads the movement the motion coprocessor recorded while it slept and decides whether to start GPS at all. Motion cannot wake a suspended app — the hardware log is what makes this work. Everything ambiguous fails towards running GPS rather than going quiet.
- **A history of that:** every time the gate opened or closed, with the cause, the duty cycle it adds up to, and what share of wakes found real movement. An app that switches its own sensor off has to be watchable.
- **Offline sync:** protected on-device queue, retry, idempotent ingestion, HealthKit change anchors/deletions, and server-side device revocation.

Private Health reads are scoped to the authenticated person. Family steps require a separate, default-off consent and use a minimal steps-only export. Household location views are scoped by Main, consent-versioned and expire after five minutes; the old broad `/family` endpoint is retired. The configured owner's Health export is copied into SR-Health, whose public dashboard can publish selected owner figures. Server operators can access stored data; this is not end-to-end encryption. Main's current family permission is required for companion browser, pairing and device access. All legacy credentials require re-pairing on this security release.

## The retired dashboard

Until 2026-09-26 this server also served a browser dashboard at `/apple-app/`
(My health, Family locations, Movement, Connect & privacy). Every one of those
now has a home on the main site, so the dashboard is gone: `/apple-app`,
`/apple-app/*` and `/` answer **308 → `${APPLE_PUBLIC_ORIGIN}/welcome`**, and
this server serves JSON and nothing else (its CSP is `default-src 'none'`).
Every `/api/apple/*` route is unchanged, including the session-authenticated
ones.

## Local preview

Run it locally (below) and exercise the API with `npm test` or curl. The
synthetic accounts the seed writes:

| Synthetic account | Family |
| --- | --- |
| `alex@example.test` | Demo family |
| `sam@example.test` | Demo family |
| `robin@example.test` | Separate family |

**There is no password.** Signing in uses the main site's Google session, and a
laptop on loopback has no main site to get one from, so the preview names an
account instead (`POST /api/apple/demo-signin`). That lane needs `DEMO_MODE=1`
**and** a non-https origin, so it cannot exist on production — see
`server/session.mjs`.

This HTTP preview contains synthetic data only. It is **not connected to production**, does not read Apple Health, and is not the iPhone app. Real-device pairing requires trusted HTTPS and an installed signed build.

## Signing in

The companion uses **the main site's account** — the same Google sign-in as the
rest of strangeramblings.com. It has no password of its own, no `sr_apple`
session cookie, and no scrypt hashes; opening an existing database drops the
`users.password` column outright, because a password hash is credential material
whether or not anything still reads it.

Two lanes reach the API, and only two:

| Caller | Credential | Notes |
| --- | --- | --- |
| Browser | the site's Auth.js session cookie | verified by Main through the audience-bound session introspection endpoint; the companion does not receive the signing secret |
| Paired iPhone | a device token from a pairing code | unchanged; background sync runs while the phone is locked and has no browser session |

**Authentication says who; the `users` table says whether.** Somebody the site
knows but this server does not gets a 403 telling them to ask the owner, not an
account. Family membership decides who can see a location, so it is never
inferred from a successful Google login.

A family member therefore needs two things: the ability to sign in to
strangeramblings.com (owner, or a guest on the allow-list), and a row here.

The container requires `SESSION_INTROSPECTION_URL`, `SESSION_INTROSPECTION_TOKEN` and `SESSION_INTROSPECTION_AUDIENCE` on HTTPS. Main alone keeps `AUTH_SECRET`; the companion presents a separate key scoped to the `sr-companion` audience. An unavailable authority denies browser access.

### Where a phone is paired

A phone can hold two credentials, and both are minted on the main site:

| Credential | Minted by | Where | Grants |
| --- | --- | --- | --- |
| Companion device token | this server, asked over the household lane | `/welcome` (anyone in the family), `/admin/access/devices` | health upload, family location |
| Site device token | **the main site**, `/api/admin/native-devices` | `/admin/access/devices`, the owner's `/welcome` | jkai threads, the news desk |

This server never mints, stores or sees the site token.

### Browser session authority

Main validates browser sessions. The companion and extracted-application gateways
send the cookie to Main using separate, audience-bound introspection keys. Neither
needs Main's session-signing secret. Main rejects registration-only sessions and
removed users; an unavailable authority denies access. The companion also checks
current family membership and access versions before serving personal data.

The companion handles its own device-token requests, so it does not need a separate
identity-header gateway. Extracted applications retain gateways that strip supplied
identity headers and issue short-lived assertions for their own audiences.

## Repository

```
ios/                 SwiftUI app, HealthKit/Core Location collectors, XCTest
server/              Node HTTP API, SQLite
server/test/         API integration and privacy tests
.github/workflows/   Mac simulator checks, screenshot walks and signed TestFlight upload
scripts/             Signing setup and iOS source checks
deploy/              Container configuration
```

Run API tests with Node **22.23.2** or later:

```sh
npm ci --ignore-scripts
npm test
APP_ORIGIN=http://127.0.0.1:5295 DEMO_MODE=1 npm run seed:demo
APP_ORIGIN=http://127.0.0.1:5295 DEMO_MODE=1 npm start
```

QR images are generated locally with the pinned `qrcode` package; no external QR service receives pairing credentials. SQLite is provided by Node; its experimental warning on Node 22 is expected. A single application process owns the database; do not scale replicas against the same SQLite file. Database files belong in the mounted volume, never Git.

For a local container:

```sh
APP_ORIGIN=http://127.0.0.1:5295 docker compose -f deploy/compose.yaml config
APP_ORIGIN=http://127.0.0.1:5295 docker compose -f deploy/compose.yaml up -d --build --wait
```

The long-running LAN preview is a separate Compose project with its **own
volume**, bound to loopback and reached through the existing preview gateway,
which forwards `/api/apple/` without injecting the site's
owner session. It never touches production data, credentials or the Docker
socket. Its host, paths and volume name are deliberately not published here.

### Environment variables

| Variable | Required | Notes |
| --- | --- | --- |
| `APP_ORIGIN` | yes | the HTTPS origin the companion is served on |
| `DATABASE_PATH` | no | SQLite file path; defaults to `./data/apple.sqlite`, and Compose pins it to `/app/data/apple.sqlite` in the mounted volume rather than leaving it operator-settable through `pilot.env` |
| `SESSION_INTROSPECTION_TOKEN` | yes on https | distinct key for Main session validation; never copy `AUTH_SECRET` here |
| `APPLE_SERVICE_TOKEN` | no | shared bearer token for /health's service lane; empty = both service-lane reads 404 |
| `APPLE_SERVICE_OWNER` | no | the fixed owner (an email already in `users`) those reads are scoped to |
| `APPLE_HOUSEHOLD_TOKEN` | no | SR-Main's household lane (`/api/apple/household`, `/api/apple/household/events`, `/api/apple/household/views`, the onboarding routes `/api/apple/household/users`, `/pair-code`, `/devices`, `/sharing`, and `/data/delete` + `/day` — see docs/INTEGRATION.md), scoped to the owner's family; empty = all 404; must differ from `APPLE_SERVICE_TOKEN` |
| `APPLE_PUBLIC_ORIGIN` | no | the origin a phone reaches this server on from outside, written into pairing QRs minted over the household lane (SR-Main asks over loopback, so `APP_ORIGIN` is not it), and where the retired `/apple-app` 308s to (`/welcome`); defaults to `https://strangeramblings.com` |
| `APPLE_DOORBELL_URL` | no | POSTed (empty body, `Authorization: Bearer $APPLE_DOORBELL_TOKEN`) after each owner upload so /health pulls the export at once; empty = no ring, and /health still catches up on its own page-load backstop |
| `APPLE_DOORBELL_TOKEN` | no | the doorbell's own ring-only secret — distinct from `APPLE_SERVICE_TOKEN`, can only trigger a pull, and grants no read access |

## CI cost

The `ios` job runs on macOS, which GitHub bills at a **10x minute multiplier**
and which takes ~20 minutes cold. `check.yml` therefore runs on **pull requests
and `main`**, not on every branch push, and skips the Mac jobs entirely unless the
change touches `ios/`. A merged pull request is not rebuilt on `main`: it was
checked as a pull request, and `testflight.yml` archives it on merge.

The simulator check builds the app once (`ios-build`), then runs the tests from
that build on three runners (`ios-test` 1 to 3), and `ios` is the overall result.
Parts 1 and 2 are listed UI test classes; part 3 is everything else, so a new test
class runs without being listed. Each part uploads `ios-simulator-results-<part>`;
the built app is inside `ios-test-products`.

The required check runs the unit tests and the behavioural UI tests. The
screenshot walks are separate: `ShowcaseTests` in **Showcase screenshots**
(`showcase.yml`, by hand or with the `showcase` label on a pull request) and
`AppStoreShotsTests` in **App Store screenshots**. Showcase's lookups are soft,
so its run summary lists what it missed instead of failing.

If jobs start failing in under ten seconds with no steps, that is not the code —
it is the Actions spending limit, and the message is only visible in the check
run's *annotations*, not in the logs or `gh run view`:

```sh
gh api repos/zerosumpain/SR-AppleApp/commits/<sha>/check-runs --jq '.check_runs[].id' \
  | xargs -I{} gh api repos/zerosumpain/SR-AppleApp/check-runs/{}/annotations \
      --jq '.[] | "\(.annotation_level): \(.message)"'
```

Re-running does not help; the job never starts.

## iPhone build and installation

The **Check app and API** GitHub workflow builds and tests on a hosted Mac. Its simulator `.app` artifact is **not installable on an iPhone**.

For an actual phone, follow [TestFlight setup](docs/TESTFLIGHT.md). This requires your Apple Developer membership, registered app and signing material. No Apple credentials were present when this repository was created. They must be entered in GitHub's protected `testflight` environment, not committed or pasted into chat.

On a Mac with Xcode and XcodeGen:

```sh
xcodegen generate --spec ios/project.yml  # the iPhone app and the Watch app; ios/app.yml is the iPhone app alone
open ios/SRAppleApp.xcodeproj
```

Deployment target: iOS 17.0, iPhone only. Pair in the app using a one-time code from strangeramblings.com/welcome. Pairing expires after 10 minutes; device credentials expire after 90 days and can be revoked immediately. A pairing code binds the phone to the person who generated it. Pair each family member's own phone with their own account.

## Pilot behaviour and limits

- Initial health history starts 30 days before the local app state was created. HR/RHR/sleep/workout changes use persisted HealthKit anchors. Deleted sample IDs remove the corresponding uploaded sample.
- Steps use HealthKit cumulative daily statistics, not raw phone-plus-Watch sums. The most recent 30 daily buckets are recomputed, allowing updated totals to replace older uploads. If a whole bucket disappears or permission is withdrawn, HealthKit's absence cannot reliably distinguish deletion from denied access; existing server totals remain until explicitly deleted. Historical bucket timezone changes and long-running backfills need further real-device validation.
- Sleep stages retain source and interval. Overlapping sources are unioned, never summed, into a sleep total (`asleepSeconds` on the timeline).
- HR is available historical readings, not continuous real-time sensing. Watch-originated records must first reach the phone.
- HealthKit reads can fail while locked; retry after unlock. Apple deliberately does not disclose denied read permission, so empty data is not presented as confirmed permission.
- With motion gating on, GPS is switched off entirely while the phone is still. That trades latency for battery: movement is noticed on leaving the anchor, not the second somebody stands up. It refuses to sleep at all unless Always location access, significant-change monitoring, geofencing and a readable motion history are ALL available, and records a reason in the history when it cannot — the app keeps recording expensively rather than silently stopping. Motion & Fitness permission is required; step and activity history is read only to decide whether to start GPS and is never uploaded.
- Continuous/low-accuracy location monitoring and significant-change recovery detect movement. While GPS is awake the blue location pill is shown and Core Location has no distance filter: without them iOS suspends the app seconds after a background wake and a journey arrives as a burst every five minutes. The pill goes once the phone has settled. GPS drift is filtered; inaccurate or old fixes are discarded. Recording frequency does not equal sensor frequency. The best-effort timer works only while iOS runs the process. Suspension, force-quit, disabled Background App Refresh, low power and poor reception cause gaps. Stationary points are not fabricated from stale coordinates.
- Pausing sharing on the website hides the last position immediately. The phone stops collection when it next reaches the server. Pausing on an offline phone stops collection immediately; server visibility changes only once the pause reaches the server.
- Queue and anchors are persisted atomically with iOS file protection and excluded from backup. Tokens use device-only Keychain storage. The queue caps at 50,000 records and stops advancing collection when full. Uploads retry on subsequent events, foreground launch, a best-effort retry timer, and OS-scheduled background refresh.
- Native history views are bounded recent-record views, not full historical analytics. A family location still opens explicitly in Apple Maps rather than being embedded.
- Locations are kept until the owner deletes them (no age-based prune since 2026-11-01); family reads expose the latest point only. Health records remain until deletion. Delete uploaded data revokes paired devices to prevent immediate automatic re-upload.
- Family account provisioning is administrator CLI-only, and deliberately so: `family` decides who can see a location, and there is nothing in a Google login to infer it from. See [site integration](docs/INTEGRATION.md).

## The movement map

A day's track, with that day's health on a timeline under it. The person's own
lanes read it as `GET /api/apple/track` for the geometry and
`GET /api/apple/timeline` for the health, both scoped to the signed-in person.
The main site reads the same two shapes in one response from
`GET /api/apple/household/day` (see docs/INTEGRATION.md) and draws the map on
the person's own `/home/people` page; the same functions build both. There is no user parameter to reject: `family` discloses a
LATEST position, this discloses a HISTORY, and a month of positions says where
somebody sleeps, works and takes their children. Reading your own track does
not depend on the sharing switch — that governs uploading and what the family
sees, and pausing it should not lock you out of what you already recorded.

**A break is judged on MOVEMENT, not on missing data.** `segmentsOf` decides
where a line may be drawn — runs of continuous recording. That is the wrong
question to ask of a day, and one real day showed both ways it goes wrong:

- A stop the phone sampled through is invisible to it. An hour at a desk with a
  fix every two minutes has no gap over ten minutes anywhere in it, so the walk
  in and the walk home come out as ONE journey that never happened.
- A stop the phone slept through leaves lone stationary fixes, and each becomes
  a "segment" of one point and nought metres. A real day read as seven
  segments, five of which were somebody standing still.

So `activitiesOf` joins two fixes into a journey when they are close in time
**and at least one of them reported moving** — the flag the phone's own movement
policy sets, which is the only thing that can tell a parked car from a slow one.
The day comes back as journeys and the stops between them, and a journey is
named by whichever HealthKit workout overlaps it, with the Watch's own distance
alongside the track's.

**Gaps are drawn as gaps.** The motion gate lets iOS suspend the app when you
are still, so a day is runs of fixes thirty seconds apart separated by hours of
nothing — in production the median gap is 37 seconds and the largest so far is
eight and a half hours, which is a night's sleep. Anything over ten minutes
starts a new segment, drawn as a dashed hop rather than joined, and distance is
summed within segments only. That makes the distance an undercount whenever the
phone slept through a journey, which is the honest direction to be wrong in.
Nothing here is called "distance travelled".

**Days are the reader's days.** Everything is stored in UTC and bucketed using
the offset the reader's browser reports, because a walk that starts at half past midnight
in summer otherwise lands on the day before. One offset covers the whole window,
so on the two days a year the clocks move an hour of fixes sits on the
neighbouring day. Named in `server/movement.mjs` rather than engineered around.

**Steps are not added up.** The phone uploads one HealthKit cumulative-sum row
per calendar day, so `timeline` returns step records rather than a total: a
window that overlaps two of them would otherwise report a day that never
happened. Sleep is unioned rather than summed (`asleepSeconds`) because stages overlap
across sources.

## Validation

`npm test` verifies authentication, owner isolation, family boundaries, consent enforcement, input validation, idempotent retries, deletion isolation, pairing replay/expiry, CSRF and device revocation. It also covers the movement lane: that a track is readable by nobody but the person who recorded it, that pausing sharing does not lock you out of your own history, that a gap becomes a second segment rather than a straight line, that distance is never summed across one, that days bucket in the reader's timezone, and that sleep and workouts are selected by overlap so a night that began yesterday evening is not lost. XCTest checks movement cadence, bad GPS accuracy, HTTPS URL rules, queue persistence, corrupt-state handling, the motion-gate decision (including that unreadable motion turns GPS on rather than going quiet) and the duty-cycle arithmetic behind the history screen. Core Motion answers nothing in a simulator, so the gate's judgement is deliberately pure and the state machine itself is device-only. The household lane's tests cover onboarding, delete-my-data on someone's behalf (that person only, never another family) and the day read (the same track and timeline the person's own routes return, a 48-hour cap, family scope), and that every `/apple-app` path 308s to `/welcome`.

[Device acceptance checklist](docs/DEVICE-TESTING.md) covers the remaining physical-iPhone checks. Passing API/simulator tests does not establish battery life, continuous background delivery, TestFlight installation or production integration.

## QR pairing

On strangeramblings.com, open **/welcome** (or, for the owner, **Admin → Access → Devices**) and create a pairing QR code. In the iPhone app, choose **Pair by QR code**, allow camera access, scan the code on another screen, and confirm the displayed server. The QR carries the HTTPS origin and a single-use token. It expires after ten minutes; creating another QR invalidates the previous token. The app rejects unrelated QR codes and non-HTTPS origins. Manual paste remains available, with a Show pairing code switch. The app uses a consistent light paper appearance even when the system is in dark mode.

## Chat and news, natively

The **Chat** and **News** tabs are native SwiftUI, not a web view. They read
`/api/native/*` on strangeramblings.com over a paired device token.

- **Chat** — opens on a sentence about the day and questions built from it
  (`ChatLine.asks`: a late task, a raised heart rate, what is next in the
  diary), then today's threads on the same line, with earlier ones and a search
  of the whole archive a tap away. In a conversation, paged history, send, and a
  live SSE stream carrying tokens, reasoning and tool-step summaries: the line
  links the question, what jkai looked up and the answer, which ends with two or
  three next taps. Markdown and fenced code render natively; a stop button
  cancels the turn. The **Family** side is the family's messages, drawn the same
  way.
- **News** — the five desk views (top, new, best, for you, saved), source and
  heat detail, cross-wire "also on" evidence, correlation against the knowledge
  base, and all four row actions (save, keep in graph, link in note, commission
  research). A saved story is the same row the desk shows.
- **Research** (More) — opens on the newest thing found, then one line through
  what is new, what is being looked into and what is done. A piece of research
  is its answer as the sentence, how sure it is, what was found, and, reached
  dotted, what is not settled yet. Each part, finding and source opens on a page
  of its own. What it says is `Research/ResearchLine.swift`, tested by
  `scripts/research-check.sh`.

Everything jkai stops for is answered here, on the same card in the thread and
on **Waiting on you**:

| jkai stops for | Answered with |
| --- | --- |
| something that sends, changes, deletes, spends or starts a build | **Approve** and Face ID, or **Reject** |
| a plan | **Approve**, a change to it, or **Reject** |
| a question | one of its choices, or a reply |
| a key or a password | a private form and Face ID, or **Reject** |

- **The site checks the Face ID, not only the app.** `Site/Presence.swift` keeps
  a key in the Secure Enclave that Face ID alone opens, and a yes is signed with
  it over exactly the thing on the card. Without that signature the site refuses.
  A no needs nothing, and neither does a plan or a question.
- **From the lock screen,** Approve opens the app and asks for Face ID at once if
  the notification showed all of it. If it could not, the card comes first.
  Reject works where it is.
- **A key never goes into the thread.** The form (`Keys/KeyForm.swift`) sends it
  to the site's own store, encrypted, and jkai is told only that there is one.
  The same form puts a dropped connection right, where a typed password can.

A kind of stop this build has not heard of still says so and offers the website.

### Waiting on you

One list of everything that is held up until the owner answers
(`GET /api/native/waiting`), opened from Home, Chat or More whenever there is
something in it, and from the alert about it.

- **Now** is a turn jkai has stopped in the middle of. **Stopped** is a dropped
  connection, a workflow that failed or has a question, and a paused build. **When
  you like** is the workflow doctor's fixes, Daydream's notes and the best few
  ideas for the site.
- The site writes the words and says which answers each one takes, and
  `POST /api/native/waiting/answer` carries one out. So something new to ask is a
  change to the site and not to the app.
- A yes that starts a build asks for Face ID over that item, that button and the
  version that was read. One that has changed since is refused and shown again.
- What could not be read is named. It never says nothing is waiting when it does
  not know.

### On the Watch

A site alert the phone raises reaches a paired Apple Watch while the phone is
locked, with **Mark read** and **Clear from Today** under it. Both run on the
phone in the background, so there is no watch app yet. What a real one would add,
and the provisioning profile each step costs, is in [Apple Watch](docs/WATCH.md).

### Family steps and tasks

Two pages under **More** (or, for a member with no More, the Family tab's
toolbar), for everyone with the family and the site credential:

- **Steps** — today's family step board from `GET /api/native/family/steps`:
  your place, the gap, everyone ranked, yesterday's winner. Your own row takes
  this iPhone's Apple Health count when it is ahead of the board's ("live").
  Your day is drawn hour by hour against the middle half of your last eight
  weeks, and on to where it is likely to be by midnight; both come off this
  iPhone (`StepsLine.swift`, pure) and are only ever about whoever holds it.
- **Tasks** — `GET/POST /api/native/family/tasks`, `PATCH …/tasks/[id]`:
  Open / Completed / Owed. Swipe Done; a parent Confirms or Sends back with a
  note, and marks rewards paid.

Each has a "Show on Home" switch (your steps in Home's sentence, late tasks on
its line) and a **Home Screen widget** (small, medium, Lock
Screen) in the `SRAppleLive` extension. Pushes and widget taps open the pages
through `sr://family/steps` and `sr://family/tasks`.

The widgets read what the app leaves in a shared **Keychain access group**
(`<TEAM>.<bundle>.shared`): a snapshot of each board, and the site credential so
a widget can refresh itself every twenty minutes. Not an App Group — the team's
group is attached only to the Watch App IDs, and adding one to the iPhone app
or the extension would need a hand re-minted profile before TestFlight could
archive again. Every Apple profile already allows `<TEAM>.*` Keychain groups.

### Two pairings, deliberately

The app holds two independent credentials:

| Pairing | Server | Grants |
| --- | --- | --- |
| **Companion** | your health/family server, `/api/apple/*` | health upload, family location |
| **Connect** | strangeramblings.com, `/api/native/*` | chat threads, the news desk |

They are separate so revoking one never silently takes the other with it. The
site credential is minted at **Admin → Access → Devices**, is single-use, expires
in ten minutes, and the device token it yields lasts ninety days and is revocable
from that page at any time. Only the SHA-256 is stored server-side.

## Design

The app's shape is its own and never changes: SF Pro and SF Pro Rounded, the
`sr.` mark, one line down every page. Its colours are the reader's choice
(**Settings → Colours**), in light and dark both.

### Looks and palettes

Five looks (2026-12-22), then fourteen palettes. **Daylight** is what a new
phone wears; a choice once made is kept.

- **Daylight** follows the real sun at the phone's last known place
  (`SRSun`, `SRDayPhase`): dawn, midday, dusk and night. It turns when the app
  starts, or comes back to the front after two minutes with nothing open in it,
  and never while somebody is looking (`SRDayClock`). Widgets and the Watch
  cannot follow it, so they wear midday or night (`SRLooks.still`).
- **Posters** is the website's front page: each section of a main page is one
  flat colour from edge to edge, with cream or ink words on it, and the line
  turns colour where two meet. The colours are the site's own.
- **Ember**, **Aurora** and **Signal** are one page each, light and dark.

The values are in `SRLooks.swift` and `SRPalette.swift`, and only values. What
they are drawn as is worked out in one place, `SRInks` (`SRScene.swift`),
against the grounds that look really has, so nothing in a palette and nothing a
reader picks can produce a page that cannot be read. `LookTests` holds every
look to that, on Linux. Four rules follow from it:

- **A hue is filled or drawn.** `hue.gradient` with `hue.onFill` on it is a
  fill: a tile, a button. Straight on the page it is `hue.onPage`, and a
  symbol's disc is `hue.mark` with `hue.onMark` in it. `hue.base` on a page is a
  bug: on a dark one it is a smudge.
- **Type on the accent, or on good, warn or error, is `SR.paper`.** Never white:
  in dark mode every one of those is bright. A button the system fills takes
  `.srOnAccent()`.
- **A main page says which it is** (`.srGround(.warm, page: .home)`) and which
  section is which (`.srPoster(0)`, or `.srInkRow(poster: 0)` for a list row).
  That is all it takes to be made of posters in the look that has them, and it
  does nothing in the others. Do not attach a sheet or a menu inside a section
  whose poster is in the other mode from the phone.
- **One light to a page,** in one colour, behind whatever the page is drawn
  round (`.srLampHere()`). Three at once went brown where they met.

A look is added in `SRLooks.swift` (or a palette in `SRPalette.swift`), with its
icon in `scripts/app-icons.py`.

Two colour registers exist (`SRRegister.paper` / `.ink`) because a paper token
is invisible on the ink band, which is dark in both modes.

### Screens: paper under glass

The phone's layer on top of the site's system, and the design system of record
is the **Strange Ramblings** design-system artifact (tokens, Monogram, glass,
ink band, component cards). The rules every screen follows:

- **No page titles on a tab's root.** The tab bar already says where you are,
  the bar carries the `sr.` mark (and, on Today, the date), and the first thing
  under the bar is the thing the tab is opened for. `SRPageHeader` is for
  screens whose headline *is* the content — a game's result, a workflow.
- **Five tabs, family second:** Today, Family, Chat, Health, then More holding
  Games, News and Flows once the bar is full (`AccessPolicy.tabs`).
- **Home is one line through the day** (2026-12-22): a sentence about you, the
  family round the house, and one line that leaves the house and runs down
  through at most four things that need you, in the order they happen — late or
  waiting now, then by the clock, then a trip days away, dotted. No tiles and no
  arranging. A feature with nothing to say is not on Home; it is in the tray or
  More. `HomeLine` (what it says) and `HomeOrbitLayout` (where faces and names
  go) are pure and tested on Linux; `HomeLinePage` draws. **Settings → Home**
  switches off what may come up. The bat phone is at Home's top left, where
  every other place has the house.
- **Every other tab is drawn the same way** (2026-12-22): a sentence that
  answers what the tab is opened for, then one line down through its stops.
  Pictures stay where they earn it: the rings on Health, the Orbit on Family,
  the art on Games and More. Home's own line carries on past today into your
  body (`HomeBody`). What a page says is a pure file with tests that run on
  Linux (`ChatLine`, `HealthLine`, `FamilyLine`, `GamesLine`, `MoreLine`);
  `Design/SRLine.swift` draws them all. A page whose rows all exist has one path
  behind it (`srLine`); in a `List`, where they come and go, each row draws its
  own length (`LineSpan`).
- **So is every page behind Health** (2026-12-23), and they all run the same
  way: where it is now, the last few weeks, the year, what goes with it, and
  where it is heading, reached dotted. The parts are in `Health/Reads/`
  (`ReadPage`, `ReadStopRow`, the charts). **SR-Health decides every number and
  sentence** (`src/lib/health/reads/` there) and the app only draws them, so a
  page can never say one thing here and another on the site. Two are worked out
  on this iPhone instead: today's steps, and what a route would be for you,
  which goes by the outings it has been sent (`RouteLine.swift`, pure). Every
  answer says when it was made, so one kept from yesterday says so
  (`ReadStore`) and is never passed off as this morning's. Two things that go
  together are described and never called a cause; too little to go on says so
  and is never a nought; an average is never drawn from zero and a total always
  is. `health-reads-demo.json` is that same code run on made-up days: change the
  words there, then write it again with `PHONE_DEMO_OUT=<path> npx vitest run
  src/lib/health/reads/phone-demo.test.ts`.
- **The bell is loud when it has to be:** filled, in the accent, with the
  unread count, and it rings once every five seconds until read (not with
  Reduce Motion). An unread alert at the loudest level takes the place of
  Home's sentence until it is opened or dismissed.
- **Settings live in More,** at the foot of the hub, with Daydream at its
  head. A phone with no More (four places or fewer) keeps the cog on Today.
- **Wildmind sits beside Daydream in More** (owner only): a native page for
  the valley of two Claude minds, with its map on an opaque card and the rest
  in the same glass cards, section labels and stat tiles as every other screen.
  From it: **Talk** (what JKai and Wren said, thought and wrote, read like a
  chat thread, with a composer to whisper to JKai and see him hear it),
  **Chronicle** (each life's now, timeline and diary) and **Inventions**.
- **One filled control per screen,** in `SR.accentDeep` so its cream label
  holds 5:1; everything else is paper glass.
- **The mark is `SRMark`:** `sr` in DM Mono Medium with a drawn accent dot and
  halo, 26pt in the bar, 20pt on the ink top bar. Never a typed full stop.

The app follows the phone between light and dark, or keeps to one of them
(**Settings → Appearance**). The simulator in CI is booted in **dark**, so a
colour that only works in light shows up as a screenshot; the light side has
showcase tests of its own.

Fonts are the four OFL families, instanced to static cuts and bundled under
`ios/SRAppleApp/Fonts/` with their licences. `Font.custom` fails silently on a
missing face, so `SiteTests.testEveryNamedFontIsRegistered` asserts all nine
arrived.

`@auth/core` remains pinned for the legacy session-decoding tests. Production browser
sessions are validated by Main; the companion never receives Main's signing key.

### Security lifecycle (28 September 2026)

Configure a dedicated `APPLE_POLICY_TOKEN` matching Main's `COMPANION_POLICY_TOKEN`, and `APPLE_POLICY_URL` to Main's `/api/native/companion-policy` (HTTPS, or loopback HTTP locally). Never reuse the household or Health export token. Apply Main's security SQL migration before deploying this companion. Missing/unavailable policy denies access.

Locations are kept until deleted; alerts expire after seven days; household snapshots after five minutes. Health remains until deletion. Delete creates a durable job: raw data, recipient views and credentials are removed immediately; Main and Health acknowledge their derived copies independently. Pairing and uploads remain blocked while either acknowledgement is missing. Deletion manifests and tombstones are retained as retry records (not health values); named places, other-source trail, accounts and separately expiring backups are outside this control.

Website disconnect clears local views/widgets/Live Activities and queues revoke-self in the device-only Keychain. Retries occur at launch/foreground, without retaining an active website login. Companion disconnect is separate: it pauses location collection and revokes that credential.

Lock Screen details and journey Live Activities are off by default on each new site pairing. Everyone can change their own device choices in Settings → Lock Screen privacy.

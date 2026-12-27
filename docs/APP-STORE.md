# App Store submission

Everything App Store Connect asks for, in the order it asks. The app ships
**unlisted**: it passes the same App Review as any other app, but it is not
searchable or browsable, and only people with the direct link can install it.

Nothing secret belongs in this file. The repo is public, so the reviewer demo
code goes in App Store Connect's review notes and nowhere else.

## 1. Unlisted distribution

1. Create the app record in App Store Connect (bundle `com.strangeramblings.com.appleapp`) and fill in sections 2–5 below.
2. Submit a build for review as usual.
3. Send Apple's **Unlisted App Distribution request** (developer.apple.com → Distribute → Unlisted app distribution),
   naming the app and saying who it is for: "a private companion for one family and a handful of invited people;
   every account is invitation-only and approved by hand".
4. Once Apple approves the request, the app is released as unlisted and App Store Connect shows the direct link.
   Send that link to the family. TestFlight keeps working alongside it.

## 2. Listing

| Field | Value |
| --- | --- |
| Name (30) | `Strange Rambler` (the Home Screen name stays `SR Companion`, from `CFBundleDisplayName`) |
| Subtitle (30) | `Family, health and chat` |
| Primary category | Health & Fitness |
| Secondary category | Lifestyle |
| Support URL | `https://strangeramblings.com/welcome` |
| Marketing URL | leave blank |
| Privacy policy URL | `https://strangeramblings.com/privacy` |
| Copyright | `2026 John Kelly` |

**Promotional text (170)**

> Where everyone is, how many steps they've done today, and who has earned their game time. The companion to strangeramblings.com, for invited family and friends.

**Description**

> Strange Rambler (SR Companion on your Home Screen) is the phone half of strangeramblings.com, my personal site, and it's for my family and a few people I've invited. You can't sign up without an invitation, and every account is checked by hand before it opens.
>
> Family. Everyone who shares their location shows up on one map with their battery, where they are and what they've been up to today. When someone leaves home the app keeps a closer track until they get where they're going, and the journey can sit on the Lock Screen while it's happening.
>
> Steps. A daily leaderboard for the family, reset every morning, with a nudge at four o'clock about where you stand and another if someone takes the top spot off you.
>
> Tasks. Anyone can add a job, with a deadline and a reward if there is one — cash, a day out, game time, lunch out — and a parent confirms it's done before it comes off the list. Everyone can see what they've finished and what they're owed.
>
> Health. The Apple Health figures you choose go to your own private health dashboard on the site. Family steps appear on the leaderboard only after separate opt-in. The site owner may publish selected figures on their public Health page; server operators administer the stored data.
>
> Messages. A family chat with replies and polls, and a way to report anything that shouldn't be there.
>
> Chat. Talk to jkai, the site's assistant, by text, photo or voice note. The app tells you which outside AI companies are involved and asks first.
>
> Also games to play against each other, the news desk, and widgets for the Home Screen and Lock Screen.
>
> Location sharing can be paused at any time, and you can delete your account from Settings.

**Keywords (100)**

> `family,location,steps,leaderboard,chores,tasks,rewards,health,chat,companion,journey,widgets`

**What's New** (first release): `First release.`

## 3. App Review information

- **Sign-in required:** yes. **Demo account:** leave username/password blank and put this in the notes instead.
- **Contact:** John Kelly, john@strangeramblings.com (phone: the owner's, entered in App Store Connect only).

**Notes and reply to Apple.** On 28 September 2026 Apple rejected version 1.0 under guideline 2.1, asking for
information only. The answer goes in two places, word for word the same: as a reply to their message in App Store
Connect, and in the Notes field. Replace `<CODE>` with `APP_REVIEW_DEMO_CODE` from the VPS, and attach the
recording (section 8) to both. The Notes field holds 4,000 characters.

<!-- notes:start -->
> 1. RECORDING. Attached, made on a physical iPhone. It starts from launch and shows signing in with the demo code, the main screens, permission for outside AI, reporting a message, blocking a person, and deleting the account. Nothing in the app is paid for.
>
> 2. PURPOSE. Strange Rambler (SR Companion under the icon) is a private companion app for one family and a small number of invited people. It puts a family map, shared tasks, a steps leaderboard, family messages, games, private health figures and an assistant in one place, instead of in several apps run by companies. Accounts are by invitation and John Kelly, the developer, approves each one by hand. We are requesting Unlisted App Distribution.
>
> 3. HOW TO REVIEW IT. Real accounts show real people's live locations, so we provide a full demo. On the first screen tap "I have a pairing code" and enter <CODE>. No username or password is needed. The app then runs on made-up data and uploads nothing. Settings > Delete account shows the deletion flow; in the demo it returns to the first screen.
>
> 4. EXTERNAL SERVICES. Sign-in: Apple, Google. Our own server: strangeramblings.com, hosted by Hetzner behind Cloudflare. AI, only after the person agrees in the app: OpenRouter, OpenAI, OpenCode, and ElevenLabs for audio. Apple: HealthKit, Maps, Speech, push notifications. Maps: OpenFreeMap. Trip weather: Open-Meteo. Exchange rates: Frankfurter. Playing on a TV: Google Cast. A speaker-recognition model file for the owner's recordings: Hugging Face. There are no payments, adverts or trackers.
>
> 5. REGIONS. The app works the same everywhere. It is offered in the United Kingdom only.
>
> 6. REGULATED INDUSTRIES. None. The app gives no medical advice and shows people their own figures. The games are our own versions, written by us under our own names, with nothing licensed from another publisher.
>
> AI PERMISSION. The first time someone opens a chat with the assistant, the app names the companies, says what is sent and waits for Allow. Settings > AI and your data withdraws it.
>
> MESSAGES. Only approved family members can read or write them. Touch and hold a message to report it: it disappears from that phone and an email to John opens. The same menu blocks its sender for between an hour and a week; the block can be ended early at the top of the chat. Only a call for help (the Bat phone) gets through a block. John can remove any member's access.
>
> LOCATION IN THE BACKGROUND. Family members choose to share their location with each other. It keeps the map current and records a journey in more detail after someone leaves a place they chose. Motion data only switches GPS off while the phone is still. Pause it in Settings > Location & battery.
>
> AUDIO IN THE BACKGROUND. The owner can record a conversation or voice memo that carries on when the screen locks. iOS shows its recording indicator throughout.
>
> HEALTHKIT. The app reads only the categories the person chooses, for their own dashboard. It writes nothing to Apple Health, and health data is never used for advertising.
>
> BLUETOOTH AND LOCAL NETWORK. Bluetooth finds the owner's e-bike and nearby players. The local network is for playing nearby without internet and for TVs. PHOTOS. Photo sync is off until turned on, and copies photos to the person's own storage on our server.
<!-- notes:end -->

A block lasts an hour, 8 hours, a day or a week, and always ends by itself (John, 27 December 2026). The site keeps
it, so it stops notifications too. Bat phone messages and the SOS alarm are never blocked.

## 4. App Privacy ("nutrition label")

Tracking: **No** for every type. Nothing is used for third-party advertising or shared with data brokers.
Every type below is **linked to the user** and used for **App Functionality** only.

| Data type | Why |
| --- | --- |
| Contact Info → Name | From Sign in with Apple / Google, shown to family |
| Contact Info → Email Address | Account identity |
| Health & Fitness → Health | Apple Health categories the person chooses, for their private dashboard |
| Health & Fitness → Fitness | Steps, workouts; daily step total shown on the family leaderboard |
| Location → Precise Location | Family map, journeys |
| User Content → Photos or Videos | Photos sent in chat; photo sync, if turned on |
| User Content → Audio Data | Voice notes sent in chat; the owner's recordings |
| User Content → Emails or Text Messages | Family messages |
| User Content → Other User Content | Chat with the assistant, family tasks, files |
| Identifiers → User ID | Account id |
| Identifiers → Device ID | Push notification token |

Not collected: financial info (a task reward is a number typed by a parent, not a payment), contacts, browsing
history, search history, purchases, usage data, diagnostics, sensitive info.

`ios/SRAppleApp/PrivacyInfo.xcprivacy` declares the same list, so the label and the manifest agree.

## 5. Age rating

Answer the questionnaire honestly. The September answers are out of date, because family messages came later:

- **Messaging and chat: yes** (it was no).
- **User-generated content: yes** (it was no). Only approved family members see it.
- **Location sharing: yes**, only with approved family members. A new question, unanswered so far.
- **Dating and relationships: no.** Also new and unanswered.
- **AI assistant or chatbot: yes. Unrestricted web access: no.**

The rating may come out higher than before. It doesn't stop anyone installing from a direct link unless Screen
Time content restrictions are set on their phone.

## 6. Export compliance

`ITSAppUsesNonExemptEncryption` is `false` in `Info.plist` (HTTPS only), so no questions per build.

## 7. Screenshots

App Store Connect needs the **6.9-inch** set (1320 × 2868; any 6.5-inch set is accepted instead). Run the
**App Store screenshots** workflow (Actions → App Store screenshots → Run workflow, or
`gh workflow run "App Store screenshots" -R zerosumpain/SR-AppleApp --ref <branch>`). It runs
`AppStoreShotsTests`, and only that, on the largest iPhone Pro Max simulator: light appearance, status bar
pinned to 9:41 with full bars. Minutes of test time, not the showcase suite's forty.

The tests launch the demo with `-SRDemo -SRStoreShots` (both DEBUG-only). `-SRStoreShots` keeps the demo
fixtures but takes out what a listing must not show: no "a connection needs you" banner, no urgent alert
pinned under Today, no Word Race room in the Games lobby, and every real brand in the fixtures (news desks,
model names, other companies' products) swapped for a made-up one on the way out (`Site/StoreShots.swift`).
Each test hard-asserts that its screen is up and waits out spinners before it shoots, so a green run is the
right eight screens:

| File | Screen |
| --- | --- |
| `01-today.png` | Home: the sentence, the family and the day's line |
| `02-family-map.png` | Family: the map and everyone's row |
| `03-steps-leaderboard.png` | The family step board |
| `04-tasks-open.png` | Tasks, Open |
| `05-tasks-owed.png` | Tasks, Owed |
| `06-health.png` | Health |
| `07-chat-thread.png` | A chat thread |
| `08-games.png` | Games |

The `app-store-screenshots` artifact is those eight, named as above: the workflow picks the `Store NN — …`
attachments out of the result bundle's export by its `manifest.json`. `store-shots-raw` is the whole export,
for when a test failed and the set is short. Look at every picture before uploading it. `ShowcaseTests`
(the **Showcase screenshots** workflow) still photographs everything, banners included, for reviewing the look; its pictures are not for the store.

## 8. The recording Apple asked for

On a real iPhone on the latest iOS, with the build being submitted. Turn on Do Not Disturb, then start Screen
Recording from Control Centre.

First get to the first screen. Deleting the app is not enough: iOS keeps the sign-in. In Settings → Connections, tap
Sync now and let it finish, then **Disconnect this iPhone**, then **Disconnect from the website**. If the first screen
doesn't appear, delete the app and install it again. The **DEMO** strip must be at the top from step 2 onwards; without
it you are in a real account. Afterwards sign in again with Google and turn location sharing back on.

1. Open the app. Tap "I have a pairing code", type the review code, Continue.
2. Home, then Family: the map, then one person.
3. Family messages: touch and hold someone else's message, Report…, Report and hide. Come back from Mail without sending.
   Then touch and hold another, Block … for…, 1 hour. Tap Unblock at the top.
4. Steps, Tasks (confirm one), Health.
5. Chat: open a thread, read the AI question slowly enough to follow, Allow, send one message.
6. Settings → AI and your data: turn it off.
7. Settings → Delete account, through to the first screen.
8. On the first screen, show the Apple and Google sign-in buttons. Stop.

The demo code will be readable in the video. Send it to Apple only, and change the code once the app is approved.

# Say yes from your phone

Status: built and shipped to TestFlight in PR #186, 22 and 23 December 2026. The site's half went live first (SR-Main #1432, #1435, #1436, #1438 and #1439, SR-Jkai-Core #85, #86 and #87, SR-Workflows #43). Wildmind's own figures come from its #307.

## What was asked for

Approvals popped up on the phone and then needed the website. The owner wanted the chat to do much more on the phone, approvals included, with new colours taken from the website's front page, stats for Wildmind, and an alert when either of its two minds dies.

The answers that settled the design:

1. Everything can be approved on the phone, with Face ID each time. A no needs nothing. Looking something up stops asking at all. This replaces the rule from October that approvals belong to the website.
2. One list of everything that is waiting, answered where it is. Then the workflow doctor's fixes and the ideas for the site, keys and sign-ins, and starting a build.
3. All the suggested looks in a picker, and the website's front page as one of them.
4. Alerts for deaths and discoveries and nothing else, a stats page, and an inventions page that explains.

## How each part works

**A yes.** The site streams a card with every fact the tool will act on. The app draws it whole (`Chat/ApprovalCard.swift`) and never adds to it. Approve asks `Site/Presence.swift` for a signature by a key in the Secure Enclave that only the enrolled face can open, over a plain statement naming the turn and the card (`PresenceStatement`). The site checks it against the public key it was given when the phone was paired. A token stolen from the phone cannot approve anything.

**Waiting on you.** `GET /api/native/waiting` returns items with the words, the facts and the answers each takes (`Waiting/Waiting.swift`). The app knows how to draw a kind of item but not what it means, so a new thing to ask is a change to the site. An item that was read is answered with its version, and one that has changed since is refused and shown again.

**Keys.** The form is the site's own (`KeyAsk`), kept on the row of the question it answers, so any screen can answer it and a restart does not lose it. What is typed lives in the form's state and in one request.

**Looks.** `Design/SRPaint.swift` resolves the reader's choice once into every colour the app draws with. A hue has a fill side and a page side, and the page side is moved only as far as it takes to be read there (`SRInks`). Daylight has four palettes and turns between them when the app comes back after two minutes away with nothing open, typed or recording, because turning redraws the app. Posters gives each section of a main page a colour of its own and everything drawn on it takes that poster's inks.

**Wildmind.** The pages read `api/native/wildmind/stats` and `/invention`, and say in plain words what the valley sends. A valley from before the figures existed still gets every page.

## Decision log

| Question | Chosen | Why | Undoing it |
| --- | --- | --- | --- |
| One pull request or five | One | The parts share Home, Chat, the demo and the picture tests | By feature |
| Does a plan or a question need Face ID | No | Neither does anything until the next thing it wants to do is approved | One flag on the site |
| Does a yes to an idea need Face ID | Yes | It starts a build, which spends | One flag on the site |
| Approve on the lock screen | Opens the app for Face ID | iOS only offers the prompt in the app. Where the notification showed all of it the prompt comes at once, otherwise the card first | `AlertActions` |
| Several approvals open at once | One at a time: the one that was pressed, then the oldest | A turn's tools run side by side, so three things for the calendar are three approvals. The server lists them all, the phone keeps the ones its place in the stream is past, and none is asked twice | `TurnRejoin`, `AnsweredCards` |
| When a question goes up | A third of a second after it arrives | A phone that was away catches up from the stream, and one answered at the desk has its answer right behind it. Put up at once, it stood in front of a turn that was already over | `GateHold.pause` |
| Approve on the Watch | Says to use the iPhone | A wrist cannot open the Enclave's key | n/a |
| The look for somebody who never picked one | Daylight | It is the one that answers "colours and themes need updating" without anybody opening Settings. A choice already made is kept | `SRPaletteChoice` |
| A new key that the service turns down | Nothing is replaced | The old one may still be good | n/a |
| Discoveries | At most one a day, evening, silent | Deaths have to be noticed, and they would not be if everything rang | The site's watcher |

## Not proven by any of the tests

- Face ID, and the Secure Enclave key behind it, on a real iPhone. The simulator signs with a stand-in.
- A real password or key being accepted. Made-up ones were turned down by Apple, OpenRouter and ElevenLabs, and nothing was replaced.
- A tapped notification from a locked phone.
- Several approvals open at once on a real turn. `ChatQuestionsTests` drives whole ones against a stand-in for the site.

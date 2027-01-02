import SwiftUI
import UIKit

/// "What's new", on the first open after an update.
///
/// The notes are written here, by hand, in the words the family would use —
/// not commit subjects, which say "one policy call per household". Each
/// release has an id of its own rather than a build number: the number is
/// the CI run, unknown when the notes are written, and a rebuild of the same
/// code (a phone added to the ad-hoc profile) must not show them again.
///
/// The phone remembers the ids it has shown. Anything in the app it has not
/// shown yet is new to this person, so the one rule covers an update, a
/// skipped update (both sets of notes), and a TestFlight build alike.
///
/// To add notes: put a release at the TOP of `releases` with a fresh id.
struct WhatsNewRelease: Identifiable, Equatable {
    let id: String
    /// Shown under the title: "October 2026".
    let when: String
    let title: String
    let items: [WhatsNewItem]
}

struct WhatsNewItem: Identifiable, Equatable {
    let icon: String
    let title: String
    let detail: String
    /// Something only the owner can open is not news to anyone else.
    var ownerOnly = false
    var id: String { title }
}

enum WhatsNew {
    /// Newest first.
    static let releases: [WhatsNewRelease] = [
        WhatsNewRelease(id: "2027-01-02-together", when: "January 2027", title: "Out together", items: [
            WhatsNewItem(icon: "figure.walk", title: "Beat last year",
                         detail: "Steps has a target of your own: last year's same month, and a bit more. It starts at 5% and you choose how much. You need last year's steps in Apple Health."),
            WhatsNewItem(icon: "figure.walk.motion", title: "A coach, if you'd like one",
                         detail: "Under Steps. It's off until you turn it on, and what it says to a grown-up is theirs alone."),
            WhatsNewItem(icon: "circle.dashed", title: "Press the ring",
                         detail: "Press any part of the ring round an outing to see which heart rate zone it is and how long you were in it.", ownerOnly: true),
            WhatsNewItem(icon: "person.2.fill", title: "Who came too",
                         detail: "An outing says so when one of the family was on it with you.", ownerOnly: true),
            WhatsNewItem(icon: "applewatch", title: "More on your Watch",
                         detail: "Turn the crown in a workout for your heart rate zones and for the segment you're on: how far off your best you are and how much quicker you'd need to go. Swipe right for Coach, and for Way back, which leads you home the way you came.", ownerOnly: true),
        ]),
        WhatsNewRelease(id: "2026-12-31-coach", when: "December 2026", title: "Your coach", items: [
            WhatsNewItem(icon: "figure.run", title: "A coach at the top of Health",
                         detail: "One word for what to do today, and why. Say how you feel, what hurts or whether you're ill and it changes on the spot.", ownerOnly: true),
            WhatsNewItem(icon: "checklist", title: "Told straight",
                         detail: "Every outing is held against what was asked for and what you're aiming at, and the week is written again round it. When it corrects you, the study is there to open.", ownerOnly: true),
            WhatsNewItem(icon: "target", title: "Goals within reach",
                         detail: "What you could race today and in a few weeks. A goal without enough time is turned down, with a later day or a nearer target to choose from.", ownerOnly: true),
            WhatsNewItem(icon: "dumbbell.fill", title: "Weights, if you want them",
                         detail: "Ask for a routine for your gym or for dumbbells at home. Write down what you lift and it works out the next weight.", ownerOnly: true),
        ]),
        WhatsNewRelease(id: "2026-12-31-hometowns", when: "December 2026", title: "Hometowns, made simpler", items: [
            WhatsNewItem(icon: "wand.and.stars", title: "Find a spot",
                         detail: "Not sure where a school or some shops should go? Tap Find a spot and the map shows you a good place. Nothing is built until you say so."),
            WhatsNewItem(icon: "flag.checkered", title: "Goals",
                         detail: "Exactly what your town needs to become a village, a town or a city, ticked off as you go."),
            WhatsNewItem(icon: "forward.fill", title: "Next month",
                         detail: "Playing a county on your own? Jump ahead a month, up to six times a day."),
            WhatsNewItem(icon: "hand.point.up.left.fill", title: "A shorter menu on the map",
                         detail: "Touch and hold anything to help it grow or clear it away. The map now opens on your town, and there are fewer buttons around it."),
            WhatsNewItem(icon: "building.columns", title: "Policies",
                         detail: "From a village up, Town Hall has ideas to switch on, such as a farmers' market or free buses on Fridays."),
        ]),
        WhatsNewRelease(id: "2026-12-28-news", when: "December 2026", title: "News, rebuilt", items: [
            WhatsNewItem(icon: "newspaper", title: "The news in a sentence",
                         detail: "News opens on what is going on, what to look at first and why, the headlines, and what people are saying about them. It is written three times a day.", ownerOnly: true),
            WhatsNewItem(icon: "chart.dots.scatter", title: "What is moving",
                         detail: "Every story as a dot: higher is more talked about, further right is gaining faster, and a filled one is about something of yours. Tap one to see what it is.", ownerOnly: true),
            WhatsNewItem(icon: "slider.horizontal.3", title: "Your topics",
                         detail: "Follow a word or a name and its stories come near the top. Leave one out and they are gone. Touch and hold a story for more or less like it.", ownerOnly: true),
        ]),
        WhatsNewRelease(id: "2026-12-27-your-say", when: "December 2026", title: "You decide", items: [
            WhatsNewItem(icon: "sparkles", title: "jkai asks first",
                         detail: "The next time you open a chat with jkai, it tells you which outside AI companies help it answer, and waits for a yes. Change your mind in Settings, under AI and your data."),
            WhatsNewItem(icon: "exclamationmark.bubble", title: "Report a message",
                         detail: "Touch and hold anything in the family chat to report it. It goes from your phone, and an email to John opens for you to send."),
            WhatsNewItem(icon: "hand.raised", title: "Block someone for a while",
                         detail: "Touch and hold a family message and choose from an hour to a week. You get none of their messages until then, except the Bat phone."),
            WhatsNewItem(icon: "gamecontroller", title: "New names for three games",
                         detail: "Word Race, Tile Table and Spy Words. They play exactly as before."),
        ]),
        WhatsNewRelease(id: "2026-12-27-family-games", when: "December 2026", title: "Games you can share", items: [
            WhatsNewItem(icon: "calendar", title: "Today's game",
                         detail: "One word and one question about the family, the same for everyone. Play whenever you have two minutes, then see how the others did. It's at the top of Games."),
            WhatsNewItem(icon: "person.2.fill", title: "Stick Together",
                         detail: "Two to five phones in the same room, no signal needed. Stand on each other's heads, hold doors open and get everyone home. It's under Play nearby."),
            WhatsNewItem(icon: "arrow.up.circle", title: "Sky Hop",
                         detail: "Tilt to steer and hop as high as you can. Today's climb is the same sky for everyone."),
            WhatsNewItem(icon: "crown", title: "Beat the family",
                         detail: "Your best at Sky Hop, Snake, 2048, Pinball and Lander now shows next to everyone else's."),
            WhatsNewItem(icon: "clock", title: "Chess over days",
                         detail: "Start a game, choose Over days and move when you can. Your phone tells you when it's your turn."),
            WhatsNewItem(icon: "hand.tap", title: "Quicker to start",
                         detail: "The people you played with last time are already ticked, invites wait 15 minutes, and Play again no longer waits for someone who has gone."),
        ]),
        WhatsNewRelease(id: "2026-12-27-family-live", when: "December 2026", title: "Family, live", items: [
            WhatsNewItem(icon: "hand.tap", title: "Tap a face",
                         detail: "On Home, tap someone's circle to open their page. A small icon on the circle shows when they're walking, driving or on a train, and under their name is where they've got to."),
            WhatsNewItem(icon: "chart.xyaxis.line", title: "Everyone's day, easier to read",
                         detail: "At the foot of Family, each person now has a line of their own: flat at home, higher the further away they went. Run a finger along it to see where everyone was at that time."),
            WhatsNewItem(icon: "location.north.line", title: "Watch them move",
                         detail: "On Family, choose Map. When someone's out and about, their dot glides along the road they're taking, a few seconds behind, with a short trail and an arrow showing which way they're going. Everyone's pin is now the same colour as their circle, and a tap opens their page. If their signal drops, the route they took fills in when it comes back."),
            WhatsNewItem(icon: "bell.badge", title: "Alerts that arrive on time",
                         detail: "\"Arrived at school\" now comes straight away, not when your phone next wakes up. Leaving and arriving are both noticed within about half a minute. If someone's battery drops to 15%, the family is told once. Tap an alert to see that person."),
            WhatsNewItem(icon: "figure.walk.motion", title: "Your walking",
                         detail: "From your own page on Family: your usual walking pace and whether it's getting quicker, the journeys you make most with how long each takes and how fast you walk it, and how you walk from Apple Health."),
        ]),
        WhatsNewRelease(id: "2026-12-26-drive-connections", when: "December 2026", title: "Drive finds everything", items: [
            WhatsNewItem(icon: "point.3.connected.trianglepath.dotted", title: "Connections",
                         detail: "Drive opens on one search over your files, photos, email, calendar, trips, chats and the rest, with the graph above it. Press a name and it grows from there.",
                         ownerOnly: true),
        ]),
        WhatsNewRelease(id: "2026-12-25-jkai-gets-on-with-it", when: "December 2026", title: "jkai gets on with it", items: [
            WhatsNewItem(icon: "checklist", title: "It shows you its steps",
                         detail: "Ask for something bigger and jkai says how it'll go about it, then ticks each step off as it goes."),
            WhatsNewItem(icon: "hand.tap", title: "Choices you can tap",
                         detail: "When something is up to you, you get the options with its pick first. Tap one, or type something else."),
            WhatsNewItem(icon: "arrow.turn.down.right", title: "What it can do next",
                         detail: "An answer ends with two or three things jkai can do from there. Tap one and it does it."),
            WhatsNewItem(icon: "lock", title: "It only asks when it matters",
                         detail: "jkai goes ahead with anything of yours that can be put back. It still checks before messaging someone, spending, deleting for good or unlocking a door.",
                         ownerOnly: true),
            WhatsNewItem(icon: "text.cursor", title: "The box clears when you send",
                         detail: "The message box has been rebuilt, so what you've just sent doesn't hang around in it."),
        ]),
        WhatsNewRelease(id: "2026-12-25-actions", when: "December 2026", title: "Actions", items: [
            WhatsNewItem(icon: "link", title: "What goes together",
                         detail: "Once an hour jkai looks across your email, calendar, documents, trips, chats and the rest for things that matter more together. You only see one if there's something in it for you, with why, and buttons to deal with it.",
                         ownerOnly: true),
            WhatsNewItem(icon: "tray.full", title: "One page for all of it",
                         detail: "Waiting on you is now called Actions, and it's always on Home, under your day.",
                         ownerOnly: true),
        ]),
        WhatsNewRelease(id: "2026-12-23-health-all-the-way-down", when: "December 2026", title: "Health, all the way down", items: [
            WhatsNewItem(icon: "figure.walk", title: "Steps, as the day climbs",
                         detail: "Your steps are drawn against a usual day of yours, hour by hour, with a guess at what you'll have done by midnight. Everyone's race is under it, then how you've been doing lately, then Landgrab."),
            WhatsNewItem(icon: "chart.xyaxis.line", title: "A page for every figure",
                         detail: "Recovery, HRV, resting heart rate, sleep, strain and the rest each open on where they are now, then the last few weeks, the year, what goes with them and the next four weeks.",
                         ownerOnly: true),
            WhatsNewItem(icon: "figure.run", title: "Activities and Segments",
                         detail: "Your year of training is drawn against last year's. Any outing is set beside the ones most like it, and every segment says whether you're getting quicker and which bests are within reach.",
                         ownerOnly: true),
            WhatsNewItem(icon: "map", title: "Routes know how fast you go",
                         detail: "A route you've saved or are planning says how long it'd take you, how it sits beside what you usually do, and when to set off to be back before dark.",
                         ownerOnly: true),
            WhatsNewItem(icon: "sparkle.magnifyingglass", title: "Insights shows its workings",
                         detail: "What goes with what is one picture you can tap, taken from your own days. It says what it tried and didn't find too.",
                         ownerOnly: true),
        ]),
        WhatsNewRelease(id: "2026-12-22-from-your-phone", when: "December 2026", title: "Say yes from your phone", items: [
            WhatsNewItem(icon: "paintpalette", title: "Five new looks",
                         detail: "Unless you've picked your own colours, the app now follows the sun, from first light to moonlight. Settings → Colours has Posters, Ember, Aurora and Signal too, and every palette you already had is easier to read."),
            WhatsNewItem(icon: "faceid", title: "Approve with Face ID",
                         detail: "When jkai wants to send or change something, the card shows everything it'll do. Say yes in the app or from the lock screen, with Face ID. It no longer asks before looking something up.",
                         ownerOnly: true),
            WhatsNewItem(icon: "tray.full", title: "Waiting on you",
                         detail: "Approvals, plans, questions, stopped workflows, paused builds and ideas are in one list, and you answer them there. Home tells you when something is held up.",
                         ownerOnly: true),
            WhatsNewItem(icon: "key.fill", title: "Keys and sign-ins",
                         detail: "When jkai needs a key, or a connection wants its password again, you get a private form in the app. The key goes to the site's safe store and never into the chat.",
                         ownerOnly: true),
            WhatsNewItem(icon: "hammer", title: "Start a build",
                         detail: "Ask jkai for a change to the site, read the whole brief and what it may spend, then start it with Face ID.",
                         ownerOnly: true),
            WhatsNewItem(icon: "leaf", title: "Wildmind, up close",
                         detail: "How JKai and Wren are doing, their figures, and everything they've invented with how each one works. You're told if either of them dies, and about a discovery no more than once a day.",
                         ownerOnly: true),
        ]),
        WhatsNewRelease(id: "2026-12-22-one-line-everywhere", when: "December 2026", title: "Every page like Home", items: [
            WhatsNewItem(icon: "text.line.first.and.arrowtriangle.forward", title: "Each page starts with the answer",
                         detail: "Family says who's out and where, Games says whose move it is and More says what's waiting for you. Below that, one line runs down through the rest. Tap whatever you want on it."),
            WhatsNewItem(icon: "figure.walk", title: "Keep scrolling on Home",
                         detail: "Under today, the line carries on into you. Your rings and steps are there, and your sleep, recovery and training if the app has them."),
            WhatsNewItem(icon: "circle.dashed", title: "How far away is that?",
                         detail: "The outer ring round the house on Home now says how far away it is."),
            WhatsNewItem(icon: "sparkle", title: "Chat knows your day",
                         detail: "Chat opens with questions about what's really happening today. In a conversation you can see what jkai looked up, and each answer ends with useful next taps.",
                         ownerOnly: true),
        ]),
        WhatsNewRelease(id: "2026-12-22-one-line-home", when: "December 2026", title: "A calmer Home", items: [
            WhatsNewItem(icon: "point.topleft.down.to.point.bottomright.curvepath", title: "Your day on one line",
                         detail: "Home is one page now: how you're doing in a sentence, where everyone is, and a line down through the few things that need you today, in order. Tap any of them to open it."),
            WhatsNewItem(icon: "square.grid.2x2", title: "Where the tiles went",
                         detail: "Everything that had a tile is in the bar along the bottom or in More. Settings → Home chooses what Home may bring up."),
            WhatsNewItem(icon: "light.beacon.max.fill", title: "Bat phone, top left",
                         detail: "It's at the top left of Home. Tap once, then again to send."),
        ]),
        WhatsNewRelease(id: "2026-11-30-keynote-mode", when: "November 2026", title: "Keynote mode", items: [
            WhatsNewItem(icon: "play.rectangle.fill", title: "Give a talk from your phone",
                         detail: "Keynote in More follows the keynote you are presenting in Casebook: your notes in large white type on black, and two big buttons, Next and Back.",
                         ownerOnly: true),
        ]),
        WhatsNewRelease(id: "2026-11-02-sr-tv", when: "November 2026", title: "Games on the TV", items: [
            WhatsNewItem(icon: "tv", title: "Join the TV",
                         detail: "Scan the QR code on sr. tv with your camera and you're in as yourself, with no name to type. The app waits for the TV to start, then opens the game."),
            WhatsNewItem(icon: "square.grid.4x3.fill", title: "Kelloggle",
                         detail: "The letter dice game has a new name. Same dice, same words."),
        ]),
        WhatsNewRelease(id: "2026-11-02-photo-sync", when: "November 2026", title: "Your photos, kept in Drive", items: [
            WhatsNewItem(icon: "arrow.triangle.2.circlepath", title: "Photo sync",
                         detail: "Turn on Photo Sync from + in Drive and your photos and videos go to My files by themselves. It carries on with SR shut, more slowly: a batch at a time, and faster on charge overnight. New ones follow after you take them. Anything Drive already has is never sent twice."),
            WhatsNewItem(icon: "checkmark.icloud", title: "See what's in Drive",
                         detail: "Photo Sync shows how many of this phone's photos are in Drive, how many are on their way and how many are still to go. You can see the ones not there yet."),
            WhatsNewItem(icon: "trash", title: "Free up space when you like",
                         detail: "Nothing is removed from your phone by itself. When you want the space back, Remove from this phone takes only the photos Drive has confirmed it holds, and your phone asks first."),
        ]),
        WhatsNewRelease(id: "2026-11-01-workout-history", when: "November 2026", title: "Older workouts, with their maps", items: [
            WhatsNewItem(icon: "map", title: "Re-send older workouts",
                         detail: "Settings → Apple Health → Workout history sends your workouts again from a date you pick, each with its route, heart rate and splits, so older outings get their maps on the website.",
                         ownerOnly: true),
        ]),
        WhatsNewRelease(id: "2026-11-01-tray-home", when: "November 2026", title: "Tap again for Home", items: [
            WhatsNewItem(icon: "house", title: "Tap again for Home",
                         detail: "Tap the button for the page you're on, Family say, and you're back Home. Tap it again and you're back on Family."),
            WhatsNewItem(icon: "film.stack", title: "Incoming movies",
                         detail: "Videos you add to Drive go into their own Incoming movies folder, next to Incoming photos. Both stay put and stand out at the top of your Drive."),
        ]),
        WhatsNewRelease(id: "2026-11-02-big-uploads", when: "November 2026", title: "Big videos into Drive", items: [
            WhatsNewItem(icon: "film.stack", title: "Big videos and photos go up",
                         detail: "Big videos and photos now upload, a piece at a time, and carry on where they left off, even if the signal drops or the app is shut. That works from Drive, the Share button and Shortcuts."),
        ]),
        WhatsNewRelease(id: "2026-11-02-drive-native", when: "November 2026", title: "Drive, made for the phone", items: [
            WhatsNewItem(icon: "photo.stack", title: "Photos as they are",
                         detail: "Add up to a hundred photos and videos at once. They go up in the background, even with the app shut, and keep when and where they were taken. Turn off Keep photo originals in the … menu if you'd rather send JPEGs."),
            WhatsNewItem(icon: "arrow.up.bin", title: "Free up space on your phone",
                         detail: "Choose Move Photos off This Phone from +, pick the days or an album, and they're copied to Drive. Once Drive has every one, you can remove them from your phone. It always asks first."),
            WhatsNewItem(icon: "square.and.arrow.up", title: "Share straight into Drive",
                         detail: "In Photos, Files or any app, tap Share, then SR, and choose My files or Shared and a folder. Save to Files and Save to Photos work the other way round."),
            WhatsNewItem(icon: "hand.tap", title: "Press and hold a file",
                         detail: "Share it, save it, rename it, move it to another folder or see its details. Search finds names across the whole of My files or Shared, and you can sort by name, date, size or kind, or see photos as a grid."),
            WhatsNewItem(icon: "sparkles", title: "jkai reads your files",
                         detail: "Analyse a file for a summary, its key facts, dates and amounts, and anything you need to do. Extract entities adds it to the knowledge graph, and attachments saved from important email arrive with a notification that opens them.",
                         ownerOnly: true),
        ]),
        WhatsNewRelease(id: "2026-11-01-codenames-quiz-tv", when: "November 2026", title: "Spy Words, and the quiz on the TV", items: [
            WhatsNewItem(icon: "rectangle.grid.3x2.fill", title: "Spy Words, for two to eight",
                         detail: "Twenty-five words on the TV, two teams, and a spymaster each who knows which words are their agents. They give one word and a number, and the team taps the cards they think it means. Keep away from the assassin."),
            WhatsNewItem(icon: "key.fill", title: "The key stays on the spymaster's phone",
                         detail: "The spymaster sees every card in its colour and types the clue there. Everyone else gets plain words until a card is turned. Two or three of you play together against blue instead."),
            WhatsNewItem(icon: "tv", title: "Quiz Night on the TV too",
                         detail: "Open strangeramblings.com/games/quiz-night on the TV and tap the TV at the top of the quiz. The questions go up big, with who has answered and the scores, and everyone still answers on their phone."),
        ]),
        WhatsNewRelease(id: "2026-10-31-azul", when: "October 2026", title: "Tile Table", items: [
            WhatsNewItem(icon: "square.grid.3x3.topleft.filled", title: "A new game for two to four",
                         detail: "Take every tile of one colour, fill your lines and tile your wall. Whatever doesn't fit falls to the floor and costs you. Play in one sitting or a turn a day."),
            WhatsNewItem(icon: "iphone", title: "The whole table on every phone",
                         detail: "Everyone's board is on your phone, so nobody needs to crowd round one screen. Tap a tile and the lines it can go on light up, with how many fit."),
            WhatsNewItem(icon: "tv", title: "Or on the TV",
                         detail: "Open strangeramblings.com/games/azul on the TV, tap Show on TV in the game and type the four letters it shows."),
        ]),
        WhatsNewRelease(id: "2026-10-30-hometowns-polish", when: "October 2026", title: "A town worth a closer look", items: [
            WhatsNewItem(icon: "building.2", title: "Hometowns, redrawn",
                         detail: "Every house, shop, office and factory is drawn properly now: windows, roofs, awnings, chimneys and gardens. Roads have markings and crossings, forests have trees, and cars drive round the streets."),
            WhatsNewItem(icon: "hand.draw", title: "Drag without falling out",
                         detail: "Dragging the town in Hometowns, or the island in Homestead, no longer swipes you out of the game. Use the back button to leave."),
            WhatsNewItem(icon: "hand.point.up.left", title: "Press and hold to look closer",
                         detail: "Press and hold a building to see what's going on there. A quick tap no longer opens it by accident."),
        ]),
        WhatsNewRelease(id: "2026-10-30-drive", when: "October 2026", title: "Drive", items: [
            WhatsNewItem(icon: "lock.fill", title: "Your own files",
                         detail: "Drive is in More. My files is your own space for photos and files: nobody else in the family can see it."),
            WhatsNewItem(icon: "person.3.fill", title: "A shared family folder",
                         detail: "Shared is one folder everyone in the family can see and add to. Only whoever added a file can delete it."),
            WhatsNewItem(icon: "plus.circle", title: "Add, open and tidy",
                         detail: "Add photos, videos and files with +, make folders, and tap a file to open, share or save it."),
        ]),
        WhatsNewRelease(id: "2026-10-30-games-overhaul", when: "October 2026", title: "Nine new games", items: [
            WhatsNewItem(icon: "steeringwheel", title: "Car Racer+",
                         detail: "A proper racing game. Tyres that grip and slide, gears, weight that shifts as you brake, and gravel that punishes a mistake. Race a season against rivals, win prize money and spend it upgrading your car."),
            WhatsNewItem(icon: "figure.golf", title: "Mini Golf, Pinball, Tilt Maze and Orbit",
                         detail: "Eighteen holes of crazy golf to pass round, a full pinball table you nudge by shaking the phone, a wooden maze you tilt, and gravity puzzles that fling a probe round the planets."),
            WhatsNewItem(icon: "suit.spade.fill", title: "Solitaire, 2048, Minesweeper and Snake",
                         detail: "The classics, on a new Puzzles shelf. Unlimited undo and deals you can always win in Solitaire, three board sizes in 2048, a first dig that's always safe in Minesweeper, and mazes to unlock in Snake."),
            WhatsNewItem(icon: "sparkles", title: "Every game, made over",
                         detail: "The Games page has a picture for every game and a big jump-back-in card. Every game has bigger buttons, clearer turns, how-to-play cards, animation and your bests, with confetti when you win."),
            WhatsNewItem(icon: "wifi.slash", title: "Play nearby, made over",
                         detail: "Real card tables, rolling dice, dropping discs, a ring that shows whose turn it is, and a podium at the end."),
            WhatsNewItem(icon: "pause.circle", title: "Pause the race",
                         detail: "Car Race on one phone now pauses from the race menu or when you leave the app, and Lander pauses too."),
        ]),
        WhatsNewRelease(id: "2026-10-29-jkai-overhaul", when: "October 2026", title: "jkai, everywhere", items: [
            WhatsNewItem(icon: "arrow.triangle.2.circlepath", title: "Pick up where it left off",
                         detail: "Close the app mid-answer and jkai keeps going. Open it again, here or on the website, and the reply carries on. If it is still working somewhere else, it says so.",
                         ownerOnly: true),
            WhatsNewItem(icon: "arrow.clockwise", title: "Try again, safely",
                         detail: "A dropped connection never sends your message twice, and Try again picks the same turn back up rather than starting over.",
                         ownerOnly: true),
            WhatsNewItem(icon: "rectangle.split.2x1", title: "The desk, live",
                         detail: "The side panel on jkai fills in as it works: trips, captures, daydreams and builds, the same as on the website.",
                         ownerOnly: true),
            WhatsNewItem(icon: "link", title: "Straight to the thread",
                         detail: "Links and Handoff open the exact conversation, on the phone or the Mac, and threads are labelled by what they're about.",
                         ownerOnly: true),
            WhatsNewItem(icon: "speaker.wave.2", title: "Read aloud and Ask jkai",
                         detail: "Have any answer read out, and press Ask jkai on a trip, a capture or a place to ask about that thing. Places open in Maps.",
                         ownerOnly: true),
            WhatsNewItem(icon: "applewatch", title: "Quick answer anywhere",
                         detail: "Ask from Siri, the Action Button or the Watch. The iPhone needs to be unlocked, so nobody can ask jkai from a locked phone.",
                         ownerOnly: true),
        ]),
        WhatsNewRelease(id: "2026-10-29-car-race-boost", when: "October 2026", title: "Car Race, faster", items: [
            WhatsNewItem(icon: "bolt.fill", title: "Boost",
                         detail: "Hold Boost for a burst of speed down the straights. It fills up again as you drive, and faster while you drift. On a split screen, hold the middle of your part."),
            WhatsNewItem(icon: "map", title: "Five new tracks",
                         detail: "Harbour Wall out along the pier, Pinewood Esses through the trees, Canyon Run in the desert, Alpine Pass in the snow, and Night Streets round the city blocks."),
            WhatsNewItem(icon: "hand.tap", title: "Bigger buttons",
                         detail: "The arrows, Brake and Boost are much bigger. Using the arrows, both are under your left thumb, with Boost and Brake under your right."),
        ]),
        WhatsNewRelease(id: "2026-10-28-offline-everything", when: "October 2026", title: "Play anywhere", items: [
            WhatsNewItem(icon: "wifi.slash", title: "Every board game offline",
                         detail: "Kelloggle, Anagram Blitz, Categories, Chess, Liar's Dice and Fireworks now play with no internet — alone against the phone or with phones nearby. Tap Play offline when you start one; scores sync when you're back online."),
            WhatsNewItem(icon: "car.2", title: "Car Race, together",
                         detail: "Cars bump into each other when you race nearby, and split screen lets two to four of you race at once on one phone."),
            WhatsNewItem(icon: "rectangle.3.group", title: "More widgets",
                         detail: "Family now (who's home, out or on the move), Trips (your next stop and when to leave), Games (invites and your move) and Health today. Long-press the Home Screen or Lock Screen to add them."),
        ]),
        WhatsNewRelease(id: "2026-10-28-widgets-games", when: "October 2026", title: "Widgets, chat and games", items: [
            WhatsNewItem(icon: "square.grid.2x2", title: "Home is widgets",
                         detail: "Press Arrange on Home to drag tiles, take them off, add them back and change their size. Tiles with nothing on fold to a square and open out when there is."),
            WhatsNewItem(icon: "house", title: "Home, top left",
                         detail: "The house at the top of every page goes Home, and More is in the tray along the foot — every app there a square, the ones you use most first."),
            WhatsNewItem(icon: "rectangle.stack", title: "Widgets on your phone",
                         detail: "Add msg family and the bat phone to your Home Screen or Lock Screen. The bat phone opens SR to check before anything is sent."),
            WhatsNewItem(icon: "phone.connection.fill", title: "Bat phone messages the family",
                         detail: "It sends msg family where you are, your battery and a map link — no alarm. It has its own tile on Home, and a big press-and-hold button on Chat."),
            WhatsNewItem(icon: "bubble.left.and.bubble.right", title: "msg family like WhatsApp",
                         detail: "Your messages on the right, everyone else's on the left with their name, replies quoting what they answer, and it opens at the newest."),
            WhatsNewItem(icon: "sparkles", title: "Chat has two sides",
                         detail: "jkai with quick help buttons like Plan my day, and Family with msg family, the bat phone and one-tap messages in a list."),
            WhatsNewItem(icon: "gamecontroller", title: "Games, sorted for you",
                         detail: "Your most-played first, the rest on shelves by kind with a filter and search. Parents can close a lobby, a banner shows one waiting, and you can suggest a game."),
            WhatsNewItem(icon: "dot.radiowaves.left.and.right", title: "Play offline that connects",
                         detail: "Phones find each other over Bluetooth and Wi-Fi at once and rejoin after a drop. Nine games play alone against the phone, and results sync when you're back online."),
            WhatsNewItem(icon: "moon.stars", title: "Lander and Car Race",
                         detail: "Tilt to land a craft on the pad, level after level, or race your ghost, pass the phone, or race phones nearby."),
        ]),
        WhatsNewRelease(id: "2026-10-27-trips-keep-up", when: "October 2026", title: "A plan that keeps up", items: [
            WhatsNewItem(icon: "clock.arrow.circlepath", title: "Keeping to the plan",
                         detail: "On a trip day the app checks every ten minutes where you are against the plan. Running a little behind, it quietly moves the rest of the day later. When the plan can't bend any further, it offers things to do near you — or to stop prompting for the day."),
            WhatsNewItem(icon: "location.north.line.fill", title: "Which way you're facing",
                         detail: "The trip map shows the way your phone points. Tap the location button twice and the map turns with you."),
            WhatsNewItem(icon: "magnifyingglass", title: "Find a place",
                         detail: "Search the trip map for anywhere, see what's near, and show the route — walk it with the app or open it in Maps."),
            WhatsNewItem(icon: "square.grid.3x3", title: "A tidier More",
                         detail: "Every door on More is the same size now, and the ones you use most come first."),
            WhatsNewItem(icon: "phone.connection.fill", title: "Bat phone on every phone",
                         detail: "The bat phone is at the top of Home, beside the date, on every family phone — and on the app icon's long-press menu too."),
        ]),
        WhatsNewRelease(id: "2026-10-27-family-extras", when: "October 2026", title: "Closer to the family", items: [
            WhatsNewItem(icon: "person.crop.circle", title: "Your photo",
                         detail: "Settings → Your photo puts a picture of you in place of your initials — on the map, in msg family and on the step board."),
            WhatsNewItem(icon: "phone.connection.fill", title: "Bat phone",
                         detail: "Bat phone messages the family in msg family: where you are, your battery and a map link, with a minute to take it back. Nothing sounds or pops up on your phone. On Chat's Family side, press and hold the big one."),
            WhatsNewItem(icon: "bubble.left.and.text.bubble.right", title: "One-tap messages",
                         detail: "\u{201C}On my way\u{201D}, \u{201C}Home in 10\u{201D}, where you are and more, sent in one tap from Home or Chat — with a few seconds to take it back."),
            WhatsNewItem(icon: "person.2.wave.2", title: "Family now",
                         detail: "The people button at the top of msg family opens Family now: who is where, with a low battery marked — tap someone to write to them — what came in since you last looked, the one-tap messages and bat phone, and an idea or two for the moment, like a dinner poll at teatime."),
            WhatsNewItem(icon: "figure.walk", title: "Steps, fresh",
                         detail: "Opening Steps asks everyone's phone for its count and where it is, so the race is up to the minute."),
            WhatsNewItem(icon: "map.fill", title: "Landgrab, together",
                         detail: "Landgrab under Steps now opens on everywhere the family has explored between you, all time: the total, a solid map with today's new ground lit up, the places and everyone's part. This week's game is one tap away."),
            WhatsNewItem(icon: "suitcase.rolling", title: "Trips move on",
                         detail: "A slot whose time has gone drops off the Lock Screen and alerts, done or not — no more breakfast at noon."),
        ]),
        WhatsNewRelease(id: "2026-10-27-morning-report", when: "October 2026", title: "Your morning, in full", items: [
            WhatsNewItem(icon: "sun.horizon", title: "Morning report",
                         detail: "Tap Morning report at the foot of Worth knowing on Home. The day's briefing, what connects across it, and the nineteen things it looked at — tap any card for its facts, or pick an earlier day.",
                         ownerOnly: true),
        ]),
        WhatsNewRelease(id: "2026-10-27-trip-walked", when: "October 2026", title: "Behind you", items: [
            WhatsNewItem(icon: "map", title: "Trip maps lose what you've walked",
                         detail: "On a trip day the route you have already walked comes off the map, the walk you are on starts where you are, and days gone by leave the trip map. Days still to come stay as planned."),
        ]),
        WhatsNewRelease(id: "2026-10-27-msg-family", when: "October 2026", title: "More to msg family", items: [
            WhatsNewItem(icon: "chart.bar", title: "Polls",
                         detail: "Tap Poll over the box, ask a question with up to four answers, and everyone votes with a tap. Tap again to change your mind."),
            WhatsNewItem(icon: "at", title: "Mentions",
                         detail: "Type @ to pick someone. Their name stands out, and a thread that mentions you says so."),
            WhatsNewItem(icon: "circle.badge", title: "What's new to you",
                         detail: "A line shows what came in since you last looked, and Chat and Home count it."),
            WhatsNewItem(icon: "text.bubble", title: "Quicker to write",
                         detail: "One tap for \u{201C}On my way\u{201D}, \u{201C}Running late\u{201D} or where you are. What you were writing waits for you if you leave."),
            WhatsNewItem(icon: "bell.badge", title: "Pin, search, remind, share",
                         detail: "Hold a message to pin it to the top, be reminded about it later, or share it. Search finds any message, reply or name, and days have headings."),
        ]),
        WhatsNewRelease(id: "2026-10-27-home-pulse", when: "October 2026", title: "A Home that tells you things", items: [
            WhatsNewItem(icon: "sparkle", title: "Worth knowing",
                         detail: "The top of Home picks the three things that matter right now — who is leaving soon, a task that is late, how far you are behind on steps and how long a walk would close it. Tap one to go straight there."),
            WhatsNewItem(icon: "chart.bar.xaxis", title: "Charts, not buttons",
                         detail: "Steps is a race with everyone's count on it, Health shows today's rings, and News lists the top stories. The numbers fit their boxes now."),
            WhatsNewItem(icon: "waveform.path.ecg", title: "Your figures against your week",
                         detail: "Readiness on a dial, and each figure with how it compares to your last seven days. Tap one for its chart.",
                         ownerOnly: true),
            WhatsNewItem(icon: "paintpalette", title: "More colours",
                         detail: "Eight new palettes in Colours, each with its own app icon."),
        ]),
        WhatsNewRelease(id: "2026-10-26-captures-quick", when: "October 2026", title: "Quicker to start", items: [
            WhatsNewItem(icon: "app.badge", title: "New capture",
                         detail: "Long-press the app icon, or say \u{201C}New capture in SR Companion\u{201D}. Settings → Captures lists every quick way in, and adds the screenshot Shortcut in one tap once its link is pasted there.",
                         ownerOnly: true),
        ]),
        WhatsNewRelease(id: "2026-10-26-captures", when: "October 2026", title: "Say it once", items: [
            WhatsNewItem(icon: "waveform.badge.mic", title: "Captures",
                         detail: "In More. Record a thought or a conversation: it is written out on the phone, voices are told apart, and the site suggests follow-ups that run only when you approve them.",
                         ownerOnly: true),
            WhatsNewItem(icon: "button.horizontal.top.press", title: "From anywhere",
                         detail: "Start and stop a capture with the Action Button, Back Tap or a Control Center control, with the timer on the Lock Screen. A Shortcut can add a screenshot. Set it up in Settings → Captures.",
                         ownerOnly: true),
            WhatsNewItem(icon: "magnifyingglass", title: "Find what was said",
                         detail: "Search your captures by words, person, app or date, and open anyone mentioned to see every capture they are in.",
                         ownerOnly: true),
        ]),
        WhatsNewRelease(id: "2026-10-26-battery", when: "October 2026", title: "Easier on the battery", items: [
            WhatsNewItem(icon: "battery.75percent", title: "Quieter in your pocket",
                         detail: "SR stops checking for news, family updates and Health data every few minutes while it is closed. It catches up the moment you open it."),
        ]),
        WhatsNewRelease(id: "2026-10-26-chess-valley", when: "October 2026", title: "Blue against red", items: [
            WhatsNewItem(icon: "checkerboard.rectangle", title: "Chess in colour",
                         detail: "Pieces are blue and red now, the board edge shows whose turn it is, and a Captured card counts what each side has taken."),
            WhatsNewItem(icon: "mountain.2", title: "Walk the valley",
                         detail: "Wildmind opens the 3D valley on the phone, with the desktop's panels and controls.",
                         ownerOnly: true),
        ]),
        WhatsNewRelease(id: "2026-10-26-forecast", when: "October 2026", title: "Better guesses", items: [
            WhatsNewItem(icon: "figure.walk.motion", title: "Walking, cycling or driving",
                         detail: "The phone now says how you were moving, so journey times and arrival guesses stop mixing up a bike ride with a car."),
            WhatsNewItem(icon: "heart.text.square", title: "Who sees your health",
                         detail: "If you upload from Apple Health, John can now see your week as a summary - steps, sleep and workouts. You see your own on the website, nobody else does, and you can turn uploads off in Settings → Apple Health."),
            WhatsNewItem(icon: "calendar.day.timeline.left", title: "The rest of today",
                         detail: "The website lays out where everyone's routines usually take them for the rest of the day, and skips the school run in the holidays."),
        ]),
        WhatsNewRelease(id: "2026-10-25-hometowns", when: "October 2026", title: "Build a town", items: [
            WhatsNewItem(icon: "building.2", title: "Hometowns",
                         detail: "In Games. Each of you builds a town around Kingsport, and a year passes every day. Playing alone, you can pause it."),
            WhatsNewItem(icon: "location.north.circle", title: "Family Orbit turns with you",
                         detail: "On the Family tab the Orbit centres on you and turns as the phone does, so everyone is shown the way they really are. The compass button puts north back at the top."),
            WhatsNewItem(icon: "map", title: "Trip planning on the phone",
                         detail: "The planner suggests changes with what each one costs, asks its questions as cards you can answer from a notification, and Share → SR adds a place to a trip.",
                         ownerOnly: true),
            WhatsNewItem(icon: "sparkles.rectangle.stack", title: "Daydream cards stay put",
                         detail: "A card you rate stays where it is until you leave the screen.",
                         ownerOnly: true),
        ]),
        // The Travel kit's notes went with it (withdrawn 2026-11-02, to come back reworked).
        WhatsNewRelease(id: "2026-10-25-travel", when: "October 2026", title: "What's new, and chess", items: [
            WhatsNewItem(icon: "checkerboard.rectangle", title: "Chess fits its box",
                         detail: "The whole board shows now, not just one corner."),
            WhatsNewItem(icon: "sparkles", title: "This screen",
                         detail: "After each update, SR says what changed. It is in Settings → About too."),
        ]),
        WhatsNewRelease(id: "2026-10-24-play-nearby", when: "October 2026", title: "Play nearby", items: [
            WhatsNewItem(icon: "dot.radiowaves.left.and.right", title: "Games without signal",
                         detail: "Twenty games to play with phones in the same room, over Bluetooth or a hotspot. No internet needed."),
        ]),
        WhatsNewRelease(id: "2026-10-23-family-games", when: "October 2026", title: "Family games", items: [
            WhatsNewItem(icon: "gamecontroller", title: "Seven new games",
                         detail: "And a game you leave halfway is still there when you come back."),
        ]),
    ]

    /// How many releases one splash shows. A phone a long way behind sees the
    /// latest few, not a history lesson; About has the rest.
    static let shownAtOnce = 3

    static let seenKey = "whatsNew.seen"

    /// The releases this person has not been shown, trimmed to what they can
    /// use. A release left with no items for them counts as seen.
    static func unseen(in releases: [WhatsNewRelease] = releases, seen: Set<String>, owner: Bool) -> [WhatsNewRelease] {
        releases
            .filter { !seen.contains($0.id) }
            .map { visible($0, owner: owner) }
            .filter { !$0.items.isEmpty }
            .prefix(shownAtOnce)
            .map { $0 }
    }

    /// Every release, for About.
    static func all(owner: Bool) -> [WhatsNewRelease] {
        releases.map { visible($0, owner: owner) }.filter { !$0.items.isEmpty }
    }

    static func visible(_ release: WhatsNewRelease, owner: Bool) -> WhatsNewRelease {
        WhatsNewRelease(id: release.id, when: release.when, title: release.title,
                        items: release.items.filter { owner || !$0.ownerOnly })
    }

    static var seen: Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: seenKey) ?? [])
    }

    static func markSeen(_ ids: [String]) {
        UserDefaults.standard.set(Array(seen.union(ids)).sorted(), forKey: seenKey)
    }

    /// At launch, before anything pairs. A fresh install has nothing to be
    /// told: everything in it is new, and Welcome is the introduction. So a
    /// phone with no record and no site pairing starts with every note seen.
    ///
    /// One with no record but a pairing is an update from a build older than
    /// this screen, and is shown what it has missed. Undecided while the phone
    /// has not been unlocked since it started: the pairing cannot be read then,
    /// and "not paired" would be a guess that loses every note.
    static func prepareLaunch(paired: Bool, protectedDataAvailable: Bool = true) {
        guard UserDefaults.standard.object(forKey: seenKey) == nil, protectedDataAvailable, !paired else { return }
        markSeen(releases.map(\.id))
    }

    /// What to show now, if anything. Never in a demo: the review demo is for
    /// someone who has never seen the app, and every screenshot test would
    /// open on this sheet. `-SRWhatsNew` shows it in the showcase anyway.
    @MainActor static func pending(owner: Bool) -> [WhatsNewRelease] {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-SRWhatsNew") {
            return unseen(seen: [], owner: owner)
        }
        #endif
        if SRDemo.isOn { return [] }
        return unseen(seen: seen, owner: owner)
    }
}

/// The splash: the newest release in full, anything else missed below it.
struct WhatsNewSheet: View {
    let releases: [WhatsNewRelease]
    /// From About: the whole history, opened on purpose, nothing to mark.
    var history = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: SR.sectionGap) {
                    ForEach(Array(releases.enumerated()), id: \.element.id) { index, release in
                        section(release, first: index == 0)
                    }
                }
                .padding(.horizontal, SR.gutter)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .accessibilityIdentifier("whats-new")
            .safeAreaInset(edge: .bottom) {
                if !history {
                    SRButton(title: "Got it", filled: true) { dismiss() }
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, SR.gutter)
                        .padding(.vertical, 12)
                        .accessibilityIdentifier("whats-new-done")
                }
            }
            .srPaper()
            .navigationTitle(history ? String(localized: "What's new") : "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if history {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
            }
        }
        // Seen once it is on screen in front of somebody: an active scene, not
        // merely presented. iOS relaunches the app in the background after an
        // update (a location wake, a push, a refresh) and SwiftUI builds the
        // window then too; marking on appear there lost the notes unseen
        // (build 154, 10-25). Not on close, so a phone killed with the sheet
        // up is not shown it twice.
        .onAppear { markIfSeen(scenePhase) }
        .onChange(of: scenePhase) { _, phase in markIfSeen(phase) }
    }

    private func markIfSeen(_ phase: ScenePhase) {
        guard !history, phase == .active, UIApplication.shared.applicationState == .active else { return }
        WhatsNew.markSeen(releases.map(\.id))
    }

    @ViewBuilder
    private func section(_ release: WhatsNewRelease, first: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                SRLabel(text: first && !history ? "New in SR · \(release.when)" : release.when)
                Text(release.title)
                    .font(first ? SR.Text.hero(30) : SR.Text.display())
                    .foregroundStyle(SR.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 16) {
                ForEach(release.items) { item in row(item) }
            }
        }
    }

    private func row(_ item: WhatsNewItem) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: item.icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(SR.paper)
                .frame(width: 38, height: 38)
                .background(Circle().fill(SR.accent))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(SR.Text.title())
                    .foregroundStyle(SR.ink)
                Text(item.detail)
                    .font(SR.Text.secondary())
                    .foregroundStyle(SR.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

# Kindling

A small, free dictation app for the Mac menu bar, with a pixel-art flame called **Ember** for company. You talk, and clean, punctuated text appears wherever you're typing. Everything runs on your own Mac: no account, no subscription, no internet needed after the first launch.

![Ember in different colors, outfits and trinkets](Design/ember-wardrobe.png)

## How it works, in plain words

You hold a key combination and talk. Kindling records your voice only while you hold it, turns the recording into text with a speech model that lives on your Mac, tidies that text (taking out "um"s, fixing punctuation, and following corrections you say out loud, like "actually, make that Tuesday"), and then types the result into whatever app you're using. Ember pops up while you talk, flickers along with your voice, thinks while the text is written, does a little hop when it lands, and then tucks itself away.

Step by step:

1. **You press the keys.** Hold **Fn + left Control** (on a Windows keyboard, the same bottom-left pair: **Ctrl + Windows key**) to talk, or double-tap them to keep listening hands-free, then tap once more to stop. **Esc** throws the recording away.
2. **Kindling listens.** The microphone turns on only now, and a small bar appears at the bottom of the screen with Ember beside it.
3. **Speech becomes text.** When you stop, the recording goes to an on-device speech model (NVIDIA's Parakeet, English) running on your Mac's Neural Engine.
4. **The text gets cleaned up.** Filler words and stutters go, "new line" becomes a line break, and "scratch that" deletes what you just said. On Macs with Apple Intelligence, Apple's built-in on-device model also follows natural corrections like "wait, delete that last part" or "actually, make it 3 pm".
5. **Your words are spelled your way.** Names and terms already on your screen come out spelled the way they appear there (Screen Words), and your Personal Words list fixes the rest. If Kindling gets a name wrong and you fix it by hand, it notices and asks whether to remember the fix.
6. **The text is typed for you.** Kindling pastes it at your cursor and then puts your clipboard back the way it was.
7. **Ember reacts and rests.** Ember hops, then tucks away. When nothing is happening, Kindling does no work at all.

## Under the hood

```
 Fn + left Control
        │
        ▼
 ┌──────────────┐   hold = talk · double-tap = hands-free · Esc = cancel
 │ Hotkey       │   (HotkeyMachine: tested against every press pattern)
 └──────┬───────┘
        ▼
 ┌──────────────┐   microphone on only while dictating
 │ Recorder     │   16 kHz mono audio, kept in memory, never saved to disk
 └──────┬───────┘
        ▼
 ┌──────────────┐   Parakeet TDT 0.6B v2 (English), Core ML on the Neural Engine
 │ Speech model │   via FluidAudio · about 0.5 GB, downloaded once on first launch
 └──────┬───────┘
        ▼
 ┌──────────────┐   1. rules: fillers, stutters, "scratch that", "new line"
 │ Cleanup      │   2. Smart Cleanup (macOS 26 + Apple Intelligence): Apple's
 └──────┬───────┘      on-device model follows spoken corrections; its answer is
        │              checked, and the rules are used if it looks wrong
        ▼
 ┌──────────────┐   Screen Words: names, terms and code words read from the
 │ Spelling     │   window you're in (in memory, for this dictation only),
 └──────┬───────┘   then your personal word list, which always wins
        ▼
 ┌──────────────┐
 │ Paste        │   Cmd+V at your cursor, then your old clipboard comes back
 └──────────────┘

 Ember and the listening bar watch all of this and react.
```

| Part | What it is | Where it runs | Size | Internet |
|---|---|---|---|---|
| Speech to text | NVIDIA Parakeet TDT 0.6B v2, English (CC-BY-4.0), via [FluidAudio](https://github.com/FluidInference/FluidAudio) (Apache 2.0) | Your Mac's Neural Engine | about 0.5 GB | Once, to download the model on first launch |
| Smart Cleanup | Apple's on-device foundation model (part of macOS 26) | Your Mac | Nothing extra; it's part of macOS | Never |
| Basic cleanup, Screen Words and word list | Plain rules written in Swift | Your Mac | A few KB | Never |
| The app itself | Swift, AppKit and SwiftUI | Your Mac | about 25 MB | Never |

**Offline and private.** After the speech model is downloaded, your speech never touches the network. The only time Kindling goes online is a once-a-day check of this repo's public releases page for updates. Audio stays in memory only for the few seconds it takes to transcribe. On disk, Kindling keeps your settings, your personal words, your stats and (unless you turn History off) your last 100 dictations, all in your own user folder. The text Kindling pastes is marked so clipboard managers don't keep it. Screen Words reads the text around your cursor only when you start talking, holds it in memory for that one dictation, and never reads password fields, secure input or password managers.

**Light on battery.** The microphone and audio engine are fully shut down between dictations. When Ember is idle or asleep it's a still picture; it only animates (at 8 frames a second) while you're dictating. No timers run while nothing is happening.

## How heavy is it?

**On disk**

| Part | Size |
|---|---|
| Download (Kindling.dmg) | 12 MB |
| The app, installed | 25 MB |
| Speech model, downloaded once on first launch | 450 MB |
| Smart Cleanup | Nothing extra. It uses Apple's on-device model, which macOS already keeps when Apple Intelligence is on. |
| **Total** | **about 0.5 GB** |

**While it runs** (measured on a MacBook Air with an M4 chip, 16 GB, macOS 26.5.1)

| | Idle in the menu bar | While you dictate |
|---|---|---|
| Memory | 80 MB | 145 MB at the peak |
| CPU | 0 to 1.5% | 16% at the peak |

- **Idle means idle:** while it waits, Kindling uses no GPU and wakes your Mac 0 times a second.
- **Speed:** the speech model turns 30 seconds of talking into text in about a second.
- **Battery:** Activity Monitor's 12-hour energy average for Kindling is about 3. Between dictations the microphone is off and nothing runs.
- **First launch:** after the download, the Mac spends about half a minute getting the speech model ready. After that it loads in under a second.

## Install

Kindling is a Mac app only: it doesn't run on Windows or Linux. You need a Mac with Apple silicon (M1 or newer) running macOS 14 or later. Smart Cleanup needs macOS 26 with Apple Intelligence turned on; everything else works without it.

**Option 1: the installer (most people)**

1. Download [Kindling.dmg](https://github.com/Anshuman-Singhal/kindling/releases/latest/download/Kindling.dmg) from the [latest release](https://github.com/Anshuman-Singhal/kindling/releases/latest).
2. Open it and drag **Kindling** into **Applications**.
3. Open Kindling from Applications. The first time, macOS says it can't check the app, because Kindling isn't signed through Apple's paid developer program. Click **Done**, open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**. You only do this once.

**Option 2: one line in Terminal (no warning)**

Open Terminal and paste:

```
curl -fsSL https://raw.githubusercontent.com/Anshuman-Singhal/kindling/main/install.sh | bash
```

It downloads the latest release, puts Kindling in Applications and opens it. Files downloaded this way aren't flagged by macOS, so there's no warning. Run the same line again any time to update. You can [read the script](install.sh) first; it only touches `/Applications/Kindling.app`.

**Then, the short setup guide opens.** It walks you through:
- **Microphone:** click Allow.
- **Keyboard access:** turn Kindling on under **Privacy & Security → Accessibility**. This lets it notice the hotkey and type for you.
- **The Fn key:** if the emoji picker pops up when you press Fn, set **Keyboard → Press 🌐 key to → Do Nothing**.
- **The speech model:** it downloads in the background (about 0.5 GB).
- **Try it:** a box to dictate into, and a link to Ember's Room.

Look for the little flame in your menu bar: that's Kindling. Kindling updates itself from the menu (see Updates below), and keeps its permissions when it does.

To uninstall, quit Kindling from its menu and move it to the Trash. The speech model lives in `~/Library/Application Support/FluidAudio` if you want to remove it too.

## Using it

- **Dictate:** hold **Fn + left Control**, talk, let go. Or double-tap to start and tap again to stop. **Esc** cancels. If you plug a Windows keyboard into your Mac, use **Ctrl + Windows key**, the same two keys at the bottom left. Both work by default; pick one in Settings.
- **Screen Words:** names and terms already on your screen are spelled the way they appear there. Reply to a thread with Arjun in it and "Erjan" comes out "Arjun"; say "fetch user prefs" in a file that uses `fetchUserPrefs` and you get `fetchUserPrefs`. It only changes a word when it's a close, clear match, never changes everyday words, and leaves it alone when two words on screen sound alike. Your Personal Words always win. Nothing is saved, and password fields and password managers are never read. Turn it off in Settings.
- **Settings** (menu → Settings…, or ⌘,): all the on/off switches in one window: the dictation keys, Smart Cleanup, Screen Words, Match the App, Learn My Corrections, Edit by Voice, Live Text, Hide Ember in Full Screen, Sounds, Open at Login and automatic updates.
- **Say it to fix it:** no pause needed, and it works the same in the live box and the pasted text.
  - **Take back a sentence:** "delete that last sentence", "scratch that", "delete that", "delete the last part", "delete the last two sentences". An "um", "okay" or "actually" in front is fine.
  - **Take back some words:** "delete that last word", "delete the last three words", "delete the word really", "delete that part about the budget", or "delete that" plus what you just said ("eggs, milk and bread, delete that bread").
  - **Swap a day, time or number:** "let's meet Monday, actually Tuesday" gives "let's meet Tuesday".
  - **Talking about deleting stays as words:** "I told him to delete that last sentence", "can you delete that file", "open the readme and remove the last line".
  - **Also:** "new line", "new paragraph", and "slash" for a slash ("N slash A" gives N/A, "and slash or" gives and/or). Smart Cleanup follows looser corrections too, like "wait, no…" and "make that…".
- **Ums and ahs** always go, however long you stretch them, and so do stutters.
- **Ember:** drag it anywhere on screen; it remembers the spot. Right-click it to snooze it for an hour or until tomorrow, hide it, or open its room.
- **Ember's Room** (menu bar flame → Ember's Room): dress Ember up. There are 10 colors, 16 things to wear (beanie, bow, cat ears, bandana, scarf, glasses, sunglasses, bow tie, top hat, party hat, headphones, flower crown, winter hat, crown, wizard hat, halo), 12 trinkets to keep nearby (star, leaf, heart, cocoa mug, book, marshmallow, music note, moon, cactus, rubber duck, snowflake, gem) and 4 effects (sparkles, hearts, snow, fireflies). You can also choose when Ember shows up (while you talk, always, or never) and its size. Ember steps aside while any app is full screen, like a movie or slides (on by default; switch it off in Settings). Ember grows as you dictate, and new things unlock as it levels up.
- **Personal Words & Style** (menu bar flame → Personal Words & Style…): one word per line to always spell it that way, or `what it hears -> what you want`. Under Writing Style, describe how you like to write ("casual, no exclamation marks") and Smart Cleanup follows it.
- **Smart formatting:** with Smart Cleanup on, "first… second… third…" becomes a numbered list, and "five thousand dollars" becomes $5,000.
- **Edit by voice:** select some text, hold the keys and say what to do, like "make this friendlier" or "turn this into bullet points". Kindling rewrites the selection in place. Needs Smart Cleanup (Apple Intelligence). Turn it off in Settings.
- **"Send it":** end with "send it" or "press enter" and Kindling presses Return after pasting, so a chat message goes straight out. It only counts when said on its own, at the start or after a pause like a comma or full stop, so "and I'll send it" stays text. In double-tap mode, say "send it" and pause: a Send badge appears, the dictation ends by itself, and your message goes out (the words "send it" never land in your text).
- **Stats** (menu → Stats…): total words, time saved, words per minute and your streak, a chart of words by day, month or year (hover a bar for its number), when in the day you talk most, your dictation counts and lengths, and Ember's level.
- **Cleanup level** (Personal Words & Style): **Thorough** (the default for new installs) is a full editing pass: it fixes slips, false starts and tangled phrasing so the text says what you meant (“work with me through this by starting by explaining” becomes “work through this with me, starting by explaining”, “started to what the team found” becomes “started what the team found”), splits run-on sentences, and drops filler like “actually”, “go ahead and”, “you know” and “kind of” when it adds nothing. **Light** keeps your phrasing and fixes only obvious slips, like a word said twice or “we was”. Both follow spoken corrections, including quick ones mid-sentence (“Monday, actually make it Tuesday” gives “Tuesday”, “decided, or proposed actually” gives “proposed”), and neither summarizes, swaps in fancier words or drops a sentence. If you used Kindling before Thorough became the default, you stay on the level you had. Both use Apple's on-device model, so they need Smart Cleanup on.
- **Open at login:** on by default after setup; change it in Settings or in System Settings → General → Login Items.
- **Match the app you're in** (on by default, in Settings): in Terminal your words read like a command (no capital, no period), in chat apps a message has no closing period (periods between sentences stay), and in code editors short phrases have none either. Smart Cleanup also knows which kind of app you're in. Hold-to-talk and double-tap go through exactly the same cleanup, Screen Words and app matching.
- **History** (menu → History…): your last 100 dictations, kept only on your Mac, with copy buttons. Turn it off or clear it there.
- **Progress cards:** the top of the menu shows this week at a glance. Now and then after a dictation, a small card above Ember marks a milestone, a new level or your streak, with a soft chime.
- **Live text:** in double-tap mode, your words show up at the bottom of the screen as you talk, so you can see it's keeping up. The finished, cleaned-up text is typed once when you stop. Hold-to-talk stays quiet. Turn it off in Settings.
- **Sounds:** a soft tick when Kindling starts listening, a pop when it pastes, a whoosh when "send it" sends, a low click when you cancel with Esc, and a soft thud if it didn't catch anything. Turn them off in Settings.
- **Learn my corrections:** if Kindling types "Erjan" and you change it to "Arjun" (or fix a few words into one, like "N slash A" into "N/A"), a small card asks "Add “Arjun” to your words?". Click Add and it's spelled right from then on. Kindling only looks at the text field it just typed into, only for 30 seconds afterwards, and saves nothing unless you click Add. Turn it off in Settings.
- **Copy Last Dictation:** in the menu, in case a paste went somewhere unexpected.

## Updates

Kindling checks GitHub for a new release once a day (it only reads the public release page; nothing about you is sent). When one is out, the menu shows **Update to Kindling x.y…**. Click Update and the menu stays open to show the download, the check and the restart (a small card under the menu bar shows it too if you close the menu). Kindling checks the download's fingerprint (SHA-256) against the one published with the release, swaps itself out, restarts, and confirms when it's ready. Your personal words, writing style, Ember's look, history and stats are stored outside the app (in Kindling's settings and `~/Library/Application Support/Kindling`), so updates never touch them. Turn on **Install updates automatically** in Settings to skip the click; it waits until you're not dictating.

Kindling isn't signed with a paid Apple certificate, so it signs itself in a way that names the app by its identifier. macOS then treats each new version as the same app and keeps its keyboard and microphone permissions, so you don't have to allow it again after every update. (Versions before 1.1.3 were signed per build, so updating from those asks one last time.) If Kindling ever can't type, it tells you, copies your text so you can paste it, and opens the setup guide at the keyboard step.

If you installed 1.0.1 or earlier, install once more (DMG or the Terminal line above) to get the updater. After that, updates come in the app.

## Build from source

Needs macOS 14 or later on Apple silicon and Swift 6 (Xcode or the command line tools). Smart Cleanup needs the macOS 26 SDK to compile in.

```
swift test                 # runs the test suite
scripts/bundle.sh          # builds dist/Kindling.app and dist/Kindling.zip
.build/release/kindling-transcribe some.wav --clean --smart   # try the pipeline on a file
```

Project layout:

```
Kindling/
├── Sources/
│   ├── KindlingCore/          pure logic, fully tested, no UI
│   │   ├── HotkeyMachine      hold / double-tap / cancel rules
│   │   ├── HotkeyChecker      walks every reachable hotkey state
│   │   ├── AudioClip          16 kHz buffer and loudness
│   │   ├── TextCleaner        fillers, stutters, "scratch that", new lines
│   │   ├── SmartCleanup       prompt and safety check for the AI cleanup
│   │   ├── WordList           personal words
│   │   ├── ScreenWords        spells names and terms the way they appear on screen
│   │   ├── CommonWords        everyday words Screen Words never changes
│   │   ├── HotkeyChord        Mac (fn + control) and Windows (ctrl + windows key) chords
│   │   ├── CorrectionFinder   spots words you fixed by hand after a paste
│   │   ├── PasteText          spacing and clipboard rules
│   │   ├── Pet, EmberArt      Ember's settings, wardrobe, growth, moods and animation
│   │   └── EmberSprites       generated from Design/*.json
│   ├── KindlingSpeech/        Parakeet transcriber and Apple model cleanup
│   ├── Kindling/              the menu bar app (AppKit + SwiftUI)
│   └── kindling-transcribe/   command line tool, used by CI to check accuracy
├── Tests/KindlingCoreTests/   unit tests
├── Design/                    Ember's pixel art as JSON, plus the wardrobe picture
├── scripts/                   bundle, sprite generator, test-count gate
└── .github/workflows/         ci.yml: build, test, accuracy, idle CPU, screenshot
                               release.yml: publishes Kindling.dmg, .zip and .zip.sha256 for each new version
```

Every change runs through CI on a macOS 26 machine: the tests, a check that no tests were deleted or skipped, a speech accuracy test (the system voice reads a sentence and the transcript must match), a launch check, and a screenshot of the app.

To change Ember's art, edit `Design/ember-cozy.json` and run `python3 scripts/gen-sprites.py`. Each wearable follows Ember's head, face or neck as it moves, using the offsets stored in that file.

To publish a new version, raise `AppInfo.version` (and the version in `Resources/Info.plist`) and merge to main; the release workflow builds, tests and attaches `Kindling.dmg`, `Kindling.zip` and its SHA-256 to a new release. Installed copies pick it up within a day.

## License

MIT. The Parakeet model is licensed separately by NVIDIA under CC-BY-4.0, and FluidAudio under Apache 2.0.

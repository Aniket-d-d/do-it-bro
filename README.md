# do-it-bro 🐂

A Mac menu-bar agent for procrastinators — **Sarvam Year-End Hackathon, Resolution 05: "Stop Procrastinating"**.

> One line: *A lightweight Mac menu-bar agent that arranges your daily tasks, completes the small ones for you, and shows clear progress to keep you moving.*

**In this repo:** a clean dark menu-bar popover with day-based task planning, push-to-talk voice intake in 10 languages, **AI breakdown of big vague goals into subtasks**, and a real-progress stats screen. Tasks are saved as daily `.md` files you own.

---

## Features

- **Menu-bar popover** — click the bull icon (⚙️ settings, 📊 stats, 🐂 logo)
- **Plan by day** — a week strip (today pre-selected) plus a 📅 month picker; new tasks land on the day you're viewing
- **Task cards** — one-line title with a checkbox and a ✦ *"bro's got this"* button. Click a card to **expand it**: full text, progress dropdown, inline ✏️ edit / 🗑 delete
- **AI subtask breakdown** — dictate one big vague goal ("plan the hackathon demo") and Sarvam 105B breaks it into up to **5 concrete steps** shown as a checklist; tick them all and the task auto-completes (with a little celebration). Separate chores stay separate tasks
- **Progress that stays honest** — a progress dropdown per card (Not started / In progress / Done); dictated details are kept as a hidden `note` you can reveal
- **📊 Stats** — done today, all-time, current & best streak, plus a separate subtask-step tracker. Streaks count parent tasks only, and we show your *best* streak — never a reset shame counter
- **Three ways to add a task** — type in the bottom box, press **`g g g`** (in-app hotkey), or tap 🎙 to speak; the voice flow auto-starts listening and you review the transcript before anything is added

## Zero dependencies

Pure Swift + SwiftUI. **No third-party packages at all.** Only Apple frameworks: SwiftUI, AppKit, Foundation, AVFoundation, Security. Sarvam API calls are plain `URLSession`.

| Sarvam product | Where it's used |
|---|---|
| **Saaras (saaras:v4)** | speech-to-text of your dictated tasks (10 languages, incl. Hindi/English/Marathi) |
| **Sarvam 105B** | parsing the transcript into clean task titles + notes, and breaking big/vague goals into ≤5 concrete subtasks (JSON mode) |

## Requirements

- macOS 14+ (Sonoma)
- Xcode command line tools: `xcode-select --install`
- A Sarvam API key from [indus.sarvam.ai](https://indus.sarvam.ai) → Key Management (hackathon: 1,000 free credits)

## Build & run

```bash
cd do-it-bro

# dev run (menu bar app from terminal)
swift run

# proper .app bundle (recommended — mic permissions work reliably)
./build-app.sh
open build/do-it-bro.app

# edit → rebuild → relaunch loop (kills old instance, installs to /Applications)
./run.sh
# or run in place without the /Applications copy:
# DOITBRO_INSTALL=none ./run.sh
```

A bull icon appears in your menu bar. Click it → ⚙️ Settings → paste your Sarvam API key (stored in the **macOS Keychain**). Then type in the bottom box, press `g g g`, or tap 🎙 — speak your brain-dump, review the transcript, **Add tasks**.

> Voice input needs the bundled `.app` (`./build-app.sh`). With `swift run` the binary is unbundled, so macOS may silently block the microphone.

## Where your notes live

```
~/Documents/do-it-bro/
├── tasks.json        # app state
└── 2026-01-03.md     # human-readable daily notes (checkbox list, incl. nested subtask checkboxes)
```

## The bull logo

Drop your logo file at:

```
Sources/DoItBro/Resources/bull.png
```

Square, transparent background, ≥512×512 PNG. It becomes the in-app mascot and `build-app.sh` auto-converts it into the macOS app icon (`AppIcon.icns`). Without it, the app still runs with a 🐂 emoji fallback.

## Statuses

- **Not started / In progress / Done** — via the progress dropdown on an expanded card, the right-click menu, or just tick the checkbox
- **⏳ Pending** — auto-shown on tasks unfinished for 2+ days
- **Subtask badge** — tasks with a breakdown show `✓ done/total` on the collapsed card

## Roadmap

- [x] Phase 1 — UI + voice intake (Saaras STT → 105B task extraction), daily `.md`
- [x] Phase 2 (started) — AI task breakdown of big/vague goals into subtasks; stats & streak panel with separate subtask tracker
- [ ] Phase 2 (rest) — on-demand "break down" trigger on the ✦ button, deeper motivation screen
- [ ] Phase 3 — small-task execution: email drafts (with approval), PDF/CSV summaries, git commit messages, idea expansion
- [ ] Phase 4 — out-of-reach handling ("Can I help in any way?"), leaderboard polish

## Privacy

- API key: macOS Keychain only
- Audio: recorded locally, sent to Sarvam **only** when you stop recording, deleted right after transcription
- Notes: never leave your Mac (stored as plain `.md` you own)

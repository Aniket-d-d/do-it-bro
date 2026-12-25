# do-it-bro 🐂

A Mac menu-bar agent for procrastinators — **Sarvam Year-End Hackathon, Resolution 05: "Stop Procrastinating"**.

> One line: *A lightweight Mac menu-bar agent that arranges your daily tasks, completes the small ones for you, and shows clear progress to keep you moving.*

**Phase 1 (this repo):** clean dark menu-bar popover + push-to-talk voice intake. You speak your brain-dump in any of 10 languages, Sarvam transcribes it and turns it into clean tasks, you review, and tasks land in the list — saved as daily `.md` files.

---

## Zero dependencies

Pure Swift + SwiftUI. **No third-party packages at all.** Only Apple frameworks: SwiftUI, AppKit, Foundation, AVFoundation, Security. Sarvam API calls are plain `URLSession`.

| Sarvam product | Where it's used |
|---|---|
| **Saaras (saaras:v4)** | speech-to-text of your dictated tasks (10 languages) |
| **Sarvam 105B** | parsing the transcript into clean task titles + notes (JSON mode) |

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
```

A bull icon appears in your menu bar. Click it → ⚙️ Settings → paste your Sarvam API key (stored in the **macOS Keychain**). Then tap **Speak your tasks**, talk, review the transcript, **Add tasks**.

> Voice input needs the bundled `.app` (`./build-app.sh`). With `swift run` the binary is unbundled, so macOS may silently block the microphone.

## Where your notes live

```
~/Documents/do-it-bro/
├── tasks.json        # app state
└── 2026-01-03.md     # human-readable daily notes (checkbox list)
```

## The bull logo

Drop your logo file at:

```
Sources/DoItBro/Resources/bull.png
```

Square, transparent background, ≥512×512 PNG. It becomes the in-app mascot and `build-app.sh` auto-converts it into the macOS app icon (`AppIcon.icns`). Without it, the app still runs with a 🐂 emoji fallback.

## Statuses

- **Not started / In progress / Done** — pick from any task card
- **⏳ Pending** — auto-shown on tasks unfinished for 2+ days
- Badges: 🎙 voice-intaken · ⌨️ typed

## Roadmap

- [x] Phase 1 — UI + voice intake (Saaras STT → 105B task extraction), daily `.md`
- [ ] Phase 2 — task breakdown (big/vague → 2–4 steps), progress & motivation panel
- [ ] Phase 3 — small-task execution: email drafts (with approval), PDF/CSV summaries, git commit messages, idea expansion
- [ ] Phase 4 — out-of-reach handling ("Can I help in any way?"), leaderboard polish

## Privacy

- API key: macOS Keychain only
- Audio: recorded locally, sent to Sarvam **only** when you stop recording, deleted right after transcription
- Notes: never leave your Mac (stored as plain `.md` you own)

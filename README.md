# do-it-bro 🐂

A Mac menu-bar agent for procrastinators — **Sarvam Year-End Hackathon, Resolution 05: "Stop Procrastinating"**.

> One line: *A lightweight Mac menu-bar agent that arranges your daily tasks, breaks big vague goals into small steps, does the document work for you — and always asks before it acts.*

**In this repo:** a clean dark menu-bar popover with day-based task planning, voice intake in **English + 10 Indian languages**, **AI breakdown of big goals into subtasks**, and an approval-first ✦ agent that **reads your documents** (PDFs — even scans & handwriting — TXT, MD, CSV, RTF; one or many at once), **summarizes / compares them**, and saves the result to a folder you own.

---

## What bro can do

Tap the **?** in the header for the in-app version. The short list:

- **📝 Add tasks your way** — type, press `g g g`, or dictate in 10 Indian languages + English (Hindi, Marathi, Tamil, Telugu, Kannada, Bengali, Gujarati, Malayalam, Punjabi, Odia). You always review the transcript before anything is added
- **🪜 Big vague goals become small steps** — "plan the hackathon demo" becomes a ≤5-step checklist. Tick them all and the task completes itself (with a little celebration)
- **✦ Bro does the document work** — a ✦ appears on tasks bro can do. Click it: you see **what bro will do** first, pick the file(s), then he reads them and writes the result
- **📄 Summarize any document** — PDFs (digital, scanned, even handwritten — via Sarvam Vision), TXT, MD, CSV, RTF, in any Indic language → key points + action items, tailored to *why* you're reading ("…is he fit for DevOps?" → a fit-focused summary)
- **⚖️ Compare multiple files at once** — pick 2+ documents, get one combined verdict, not separate summaries ("compare my two resumes — which fits DevOps better?")
- **🛡 Nothing happens without your OK** — plan → result → you choose: **copy, save, or discard**. Every time
- **📊 Progress that stays honest** — done-today, all-time, current & best streak (never a reset shame counter), plus a separate step tracker

## The ✦ agent, step by step

1. Bro flags AI-doable tasks **at creation time** (calibrated yes/no decision, ≥ 0.90 confidence — no sparkle, no chance of chaos)
2. Tasks with steps show ✦ **on the steps**; a step stays locked until the earlier ones are done
3. ✦ → preview ("bro will: summarize `report.pdf` → key points + action items") → pick file(s) → **go bro**
4. Live progress while he works ("reading page 2/5…", "reading file 2/3…")
5. You get the result → **copy / discard / save & done ✦** — saved to `~/Documents/do-it-bro/<today>/` and the task (or step) is marked done

## Zero dependencies

Pure Swift + SwiftUI. **No third-party packages at all.** Only Apple frameworks: SwiftUI, AppKit, Foundation, AVFoundation, Security, PDFKit (RTF), UniformTypeIdentifiers. Sarvam API calls are plain `URLSession` (the only shell-out is the system `ditto` for unzipping Document AI results).

**Four Sarvam products, each doing what it's best at:**

| Sarvam product | Role in do-it-bro |
|---|---|
| **Saaras** (`saaras:v4`) | *ears* — speech-to-text of dictated tasks (English + 10 Indian languages) |
| **Sarvam 105B** | *brain* — transcript → clean tasks + ≤5-step breakdowns; document text → tailored summaries |
| **Sarvam Prism** | *judgement* — calibrated yes/no decisions ("can bro do this task?") with a 0.90 confidence bar, 105B fallback |
| **Sarvam Vision** (Document AI) | *eyes* — reads PDFs incl. **scans & handwriting**, any Indic language, tables & layout preserved (₹0.50/page) |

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

A bull icon appears in your menu bar. Click it → ⚙️ Settings → paste your Sarvam API key (stored in the **macOS Keychain**). Then type in the bottom box, press `g g g`, or tap 🎙 — speak your brain-dump, review the transcript, **add tasks**. When a task shows a ✦, that's bro offering to do it.

> Voice input needs the bundled `.app` (`./build-app.sh`). With `swift run` the binary is unbundled, so macOS may silently block the microphone.

## Where your files live

```
~/Documents/do-it-bro/
├── tasks.json              # app state
└── 2026-01-03/             # one folder per day
    ├── notes.md            # human-readable daily notes (checkbox list, incl. subtask checkboxes)
    └── <output>-summary.md # ✦ results, saved under the day they were created
```

You own all of it — plain markdown, no lock-in. (Older flat `YYYY-MM-DD.md` files are migrated into date folders automatically on first launch.)

## Task states

- **Not started / In progress / Done** — via the progress dropdown on an expanded card, the right-click menu, or the checkbox. Done-state syncs both ways: tick the parent → all steps complete; complete all steps → the parent auto-completes
- **⏳ Pending** — auto-shown on tasks unfinished for 2+ days (never red — no guilt palette)
- **✦ sparkle** — only on tasks/steps bro can actually execute; invisible on chores like "clean the garage"
- **🔒 step locking** — a step's ✦ unlocks only after every earlier step is finished

## The bull logo

Drop your logo file at:

```
Sources/DoItBro/Resources/bull.png
```

Square, transparent background, ≥512×512 PNG. It becomes the in-app mascot and `build-app.sh` auto-converts it into the macOS app icon (`AppIcon.icns`). Without it, the app still runs with a 🐂 emoji fallback.

## Roadmap

- [x] Phase 1 — UI + voice intake (Saaras STT → 105B task extraction), daily `.md` notes
- [x] Phase 2 — UI redesign (mockup v0.4), editable/expandable cards, AI subtask breakdown, stats & streaks
- [x] Phase 3 (core) — ✦ agent: document summarization & comparison (Sarvam Vision), approval-first run flow, Prism-based task classification, multi-file runs, subtask-level execution with sequence locking
- [ ] Phase 3 (rest) — more executors: idea → next steps, git commit/PR text from `git diff`, email drafts (with approval)
- [ ] Phase 4 — DOCX/XLSX parsing tier, out-of-reach handling, demo video, leaderboard polish

## Privacy

- API key: macOS Keychain only, never a file
- Audio: recorded locally, sent to Sarvam **only** when you stop recording, deleted right after transcription
- Documents: sent to Sarvam Document AI **only when you press "go bro"** — never silently
- Notes & results: never leave your Mac (plain `.md` you own)

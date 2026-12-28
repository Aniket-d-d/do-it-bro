# do-it-bro 🐂

A Mac menu-bar agent for procrastinators — **Sarvam Year-End Hackathon, Resolution 05: "Stop Procrastinating"**.

> One line: *A lightweight Mac menu-bar agent that arranges your daily tasks, breaks big vague goals into small steps, and does the work for you — summarizes documents, commits & pushes your code, drafts your emails — always asking before it acts.*

**In this repo:** a clean dark menu-bar popover with day-based task planning, voice intake in **English + 10 Indian languages**, **AI breakdown of big goals into subtasks** (dictated *and* typed), and an approval-first ✦ agent with **three executors**: it **reads your documents** (PDFs — even scans & handwriting — TXT, MD, CSV, RTF, EML; one or many at once), **commits & pushes your code** (always on a `bro-bot` branch, never main), and **drafts your emails** (you press send). A guided tour walks new users through everything; results are saved to folders you own, and summaries & email drafts can be **read aloud** in any of the 11 languages.

---

## What bro can do

Tap the **?** in the header — it runs a **guided tour** that spotlights every part of the app and ends on the full capability list. The short version:

- **📝 Add tasks your way** — type, press `g g g`, or dictate in 10 Indian languages + English (Hindi, Marathi, Tamil, Telugu, Kannada, Bengali, Gujarati, Malayalam, Punjabi, Odia). You always review the transcript before anything is added
- **🪜 Big vague goals become small steps** — dictated or typed, "plan the hackathon demo" becomes a concrete checklist (as many steps as the goal truly needs, max 5 — never padded). Tick them all and the task completes itself (with a little celebration)
- **🔔 The bell** — everything you haven't finished, one list sorted by date (soonest/latest toggle); tap a task to jump to its day. The bell wiggles with an orange dot while work is pending
- **📁 Every day has a folder** — one tap opens `~/Documents/do-it-bro/<day>/` to drop that day's files next to its notes
- **✦ Bro does the work** — a ✦ appears on tasks bro can handle. Click it: you see **what bro will do** first, approve each step, and bro executes
- **📄 Summarize any document** — PDFs (digital, scanned, even handwritten — via Sarvam Vision), TXT, MD, CSV, RTF, EML, in any Indic language → key points + action items, tailored to *why* you're reading ("…is he fit for DevOps?" → a fit-focused summary)
- **⚖️ Compare multiple files at once** — pick 2+ documents, get one combined verdict, not separate summaries
- **🌿 Commit & push your code** — bro reads the diff, writes a Conventional Commit, and hands it over on a **`bro-bot` branch** (never main). One click = one git action: commit, then push. Raw git errors (origin missing, auth, conflicts) shown verbatim on screen
- **✉️ Draft your emails** — subject + body in your tone, replies included (attach the original `.eml` → quote block + `Re:` subject). You edit every word, then **copy / open in Mail / open Gmail** — **bro never sends**
- **🛡 Nothing happens without your OK** — every ✦ shows its plan first; you approve every step
- **🔊 Proofread by ear** — any ✦ result or email draft can be read aloud in all 11 languages (Bulbul) — hear a summary on your commute, hear an email the way its recipient will
- **📊 Progress that stays honest** — done-today, all-time, current & best streak (never a reset shame counter), plus a separate step tracker

## The ✦ agent, executor by executor

Bro flags AI-doable tasks **at creation time** (deterministic rules for unambiguous cases, calibrated Prism yes/no ≥ 0.90 confidence with a 105B second opinion otherwise — no sparkle, no chance of chaos). Three executors share one approval-first pattern:

**📄 Documents** — ✦ → preview → pick file(s) → bro reads (Sarvam Vision for PDFs, local for text) → tailored summary → **copy / save & done** (🔊 hear it out loud first) — saved to `~/Documents/do-it-bro/<today>/`

**🌿 Git** — ✦ → point bro at the repo folder (remembered) → he reviews branch, origin, and diff → writes the commit message (**editable**) → you click **commit**, then **push** (first push sets the upstream itself). Your uncommitted changes ride along when bro moves you to `bro-bot`; untracked files are listed and only staged if you tick the box; any git failure shows its own words on screen

**✉️ Email** — ✦ → optional recipient, tone (formal / friendly / short), context file → bro writes subject + body (never invents facts, `[placeholders]` for unknowns) → you edit everything, 🔊 proofread by ear, then **copy / open in Mail / open Gmail** — the send button is always yours

## Zero dependencies

Pure Swift + SwiftUI. **No third-party packages at all.** Only Apple frameworks: SwiftUI, AppKit, Foundation, AVFoundation, Security, PDFKit (RTF), UniformTypeIdentifiers. Sarvam API calls are plain `URLSession` (the only shell-out is the system `ditto` for unzipping Document AI results).

**Four Sarvam products do the heavy lifting; a fifth reads it back:**

| Sarvam product | Role in do-it-bro |
|---|---|
| **Saaras** (`saaras:v4`) | *ears* — speech-to-text of dictated tasks (English + 10 Indian languages) |
| **Sarvam 105B** | *brain* — transcript → clean tasks + adaptive step breakdowns (dictated & typed); document text → tailored summaries; diffs → Conventional Commit messages; intent + context → email drafts |
| **Sarvam Prism** | *judgement* — calibrated yes/no decisions ("can bro do this task?") with a 0.90 confidence bar, 105B fallback |
| **Sarvam Vision** (Document AI) | *eyes* — reads PDFs incl. **scans & handwriting**, any Indic language, tables & layout preserved (₹0.50/page) |
| **Bulbul** (text-to-speech) | *voice* — reads summaries and email drafts aloud in all 11 languages, so you can proofread by ear before saving or sending |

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
    ├── <output>-summary.md # ✦ document results, saved under the day they were created
    └── <email>-draft.md    # ✦ email drafts, saved when you accept them
```

You own all of it — plain markdown, no lock-in. (Older flat `YYYY-MM-DD.md` files are migrated into date folders automatically on first launch.)

## The bro-bot rule (git)

Commits and pushes made through bro **never touch `main`/`master`**:

- On `main`? An explicit "switch to bro-bot" click moves you there first (uncommitted changes ride along) — the branch is created on demand
- On any other branch? Bro refuses and shows you the manual `git checkout bro-bot` command
- On `bro-bot`? Full speed — commit, then push, one click each

Nothing is ever chained or automatic: read-only inspection runs by itself, but every write to your repo is a button you pressed.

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
- [x] Phase 3 (rest) — ✦ git executor (bro-bot branch, conventional commits, click-gated push) · ✦ email executor (drafts, .eml replies, mailto/Gmail handover) · typed-task auto-breakdown (adaptive 1–5 steps) · guided tour · bell · day folders
- [ ] Phase 4 — out-of-reach handling, demo video, leaderboard polish, (post-hackathon: GitHub OAuth draft-to-Gmail)

## Privacy

- API key: macOS Keychain only, never a file
- Audio: recorded locally, sent to Sarvam **only** when you stop recording, deleted right after transcription
- Documents: sent to Sarvam Document AI **only when you press "go bro"** — never silently
- Git: bro only ever runs git **inside the folder you picked**; read-only inspection is automatic, but commits and pushes happen **only on your button clicks**, always on `bro-bot`, never `main`
- Email: bro writes drafts and hands them over — he has **no credentials and no ability to send**
- Read-aloud: the summary/draft text goes to Sarvam's TTS **only when you tap 🔊**; the audio plays locally and is never stored
- Notes, results & drafts: never leave your Mac (plain `.md` you own)

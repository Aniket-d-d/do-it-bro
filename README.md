# do-it-bro 🐂

A Mac menu-bar agent for procrastinators — **Sarvam Year-End Hackathon, Resolution 05: "Stop Procrastinating"**.

> One line: *A lightweight Mac menu-bar agent that arranges your daily tasks, breaks big vague goals into small steps, and does the work for you — summarizes documents, commits & pushes your code, drafts your emails — always asking before it acts.*

**Landing page:** [aniket-d-d.github.io/do-it-bro](https://aniket-d-d.github.io/do-it-bro/) · **Latest download:** [releases/latest](https://github.com/Aniket-d-d/do-it-bro/releases/latest)

**In this repo:** a clean dark menu-bar popover with day-based task planning, voice intake in **English + 10 Indian languages**, **AI breakdown of big goals into subtasks** (dictated *and* typed), and an approval-first ✦ agent with **three executors**: it **reads your documents** (PDFs — even scans & handwriting — TXT, MD, CSV, RTF, EML; one or many at once), **commits & pushes your code** (always on a `bro-bot` branch, never main), and **drafts your emails** (you press send). A guided tour walks new users through everything; results are saved to folders you own, and summaries & email drafts can be **read aloud** in any of the 11 languages.

---

## Get the app

Download → unzip → drag to Applications → one-time unlock → bull in your menu bar.

1. **Download** [`do-it-bro.zip`](https://github.com/Aniket-d-d/do-it-bro/releases/latest/download/do-it-bro.zip) and double-click it → you get `do-it-bro.app`
2. **Drag it into Applications**
3. **Unlock it (one time):** the first open may say *"damaged and can't be opened"* — it isn't. The app just isn't Apple-notarized (free indie build). Paste this into Terminal:

   ```bash
   xattr -rd com.apple.quarantine /Applications/do-it-bro.app
   ```

4. **Open it** — a bull appears in your menu bar. Click it → ⚙️ → paste your Sarvam API key (free credits at [indus.sarvam.ai](https://indus.sarvam.ai) → Key Management). Done.

**Comfortable with Terminal?** One command installs everything with **zero warnings** (`curl` downloads never get the quarantine flag — download, unzip into Applications, launch):

```bash
curl -L -o /tmp/do-it-bro.zip https://github.com/Aniket-d-d/do-it-bro/releases/latest/download/do-it-bro.zip && ditto -x -k /tmp/do-it-bro.zip /Applications && rm /tmp/do-it-bro.zip && open /Applications/do-it-bro.app
```

**Why "damaged"?** Gatekeeper is Apple's gate for downloaded apps; this free indie build has no paid notarization. The `xattr` command above simply removes the "downloaded" flag — one time only, nothing else changes, no password needed. After that, bro opens like any normal app, forever. (You can verify your download: `shasum -a 256 do-it-bro.zip` against the SHA256 in the [release notes](https://github.com/Aniket-d-d/do-it-bro/releases/latest).)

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

**Five Sarvam products do the heavy lifting:**

| Sarvam product | Role in do-it-bro |
|---|---|
| **Saaras** (`saaras:v4`) | *ears* — speech-to-text of dictated tasks (English + 10 Indian languages) |
| **Sarvam 105B** | *brain* — transcript → clean tasks + adaptive step breakdowns (dictated & typed); document text → tailored summaries; diffs → Conventional Commit messages; intent + context → email drafts |
| **Sarvam Prism** | *judgement* — calibrated yes/no decisions ("can bro do this task?") with a 0.90 confidence bar, 105B fallback |
| **Sarvam Vision** (Document AI) | *eyes* — reads PDFs incl. **scans & handwriting**, any Indic language, tables & layout preserved (₹0.50/page) |
| **Bulbul** (text-to-speech) | *voice* — reads summaries and email drafts aloud in all 11 languages, so you can proofread by ear before saving or sending |

## Requirements

- macOS 14+ (Sonoma), Apple Silicon
- A Sarvam API key from [indus.sarvam.ai](https://indus.sarvam.ai) → Key Management (hackathon: 1,000 free credits)

## How it was built — the four phases

- [x] **Phase 1 — capture:** menu-bar UI + voice intake (Saaras STT → 105B task extraction), review-before-add, daily `.md` notes, Keychain-stored key
- [x] **Phase 2 — understand:** full UI redesign (mockup v0.4), expandable/editable cards, day planning (week strip + month picker), AI subtask breakdown with auto status sync, honest stats & streaks, `ggg` hotkey
- [x] **Phase 3 — do:** the ✦ agent — document summarization & comparison (Sarvam Vision), Prism-based classification, multi-file runs, subtask-level execution with sequence locking, git executor (bro-bot branch, Conventional Commits, click-gated commit & push), email executor (drafts, `.eml` replies, mailto/Gmail handover), typed-task auto-breakdown, guided tour, bell, day folders, read-aloud (Bulbul)
- [x] **Phase 4 — ship:** packaged as a proper `.app` and **released as v0.1.0** on [GitHub Releases](https://github.com/Aniket-d-d/do-it-bro/releases) with a one-minute install, a [landing page](https://aniket-d-d.github.io/do-it-bro/), and a release pipeline (`make-release.sh`: build → secret-scan → zip → SHA256)

## Build from source (for developers)

```bash
git clone https://github.com/Aniket-d-d/do-it-bro.git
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

# release packaging: build → secret-scan → do-it-bro.zip → SHA256
./make-release.sh
```

Requires the Xcode command line tools (`xcode-select --install`).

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

## Privacy

- API key: macOS Keychain only, never a file
- Audio: recorded locally, sent to Sarvam **only** when you stop recording, deleted right after transcription
- Documents: sent to Sarvam Document AI **only when you press "go bro"** — never silently
- Git: bro only ever runs git **inside the folder you picked**; read-only inspection is automatic, but commits and pushes happen **only on your button clicks**, always on `bro-bot`, never `main`
- Email: bro writes drafts and hands them over — he has **no credentials and no ability to send**
- Read-aloud: the summary/draft text goes to Sarvam's TTS **only when you tap 🔊**; the audio plays locally and is never stored
- Notes, results & drafts: never leave your Mac (plain `.md` you own)

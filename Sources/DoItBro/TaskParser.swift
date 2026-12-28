import Foundation

/// Converts a raw dictated transcript into clean tasks using sarvam-105b.
enum TaskParser {
    static func extractTasks(fromTranscript transcript: String) async throws -> [TaskItem] {
        let system = """
        You are do-it-bro, the task-capture brain of a Mac menu-bar app that helps people stop procrastinating.
        The user dictated a messy brain-dump, possibly in Hindi, Marathi, another Indian language, English, or a mix.
        Extract the real tasks they want to get done today.

        Respond with ONLY JSON in exactly this shape:
        {"tasks":[{"title":"...","note":"...","subtasks":[{"title":"...","executable":false}],"executable":false,"exec_kind":null}]}

        Rules:
        - 1 to 8 tasks. Merge duplicates. NEVER invent tasks that were not said.
        - If the user dictates ONE big or vague goal (e.g. "plan the demo",
          "get fit", "finish the project"), return it as ONE task and break
          it into concrete, small, doable steps in "subtasks" — as many as
          the goal truly needs (1 to 5), never padded to five; a simple
          goal may need just 2.
        - If the user lists several separate tasks, return them as separate
          tasks with no "subtasks".
        - Each subtask is an OBJECT: {"title": "...", "executable": true|false}.
          Set a subtask's "executable" to true when doing THAT STEP mainly
          means reading/summarizing a document (e.g. "read the candidate's
          resume" → true; "shortlist based on the summary" → false).
        - Do NOT split a document task into separate "read file X" steps.
          The app can summarize MULTIPLE files in one run (the user picks
          several at once), so keep it as ONE summarization step. Example:
          "summarize my hackathon two-day reports" → ONE task with ONE step
          like "read both reports and write a combined summary"
          (executable: true) — NOT "read day 1" + "read day 2" + "summarize".
          Also judge each subtask's "executable" in the context of the whole
          task, not the step title alone: "summarize them" under "summarize
          my two reports" IS executable.
        - "executable" (task level): true when doing the task mainly means
          READING and SUMMARIZING a document the user already has — a file
          (PDF, CSV, TXT) or any named document type: resume, CV, report,
          notes, invoice, proposal, contract, paper, transcript. The filename
          is OPTIONAL: "summarize report.pdf", "go through the sales CSV",
          "read the meeting notes", "review and summarize a candidate's
          resume for the devops role" are ALL executable. In that case set
          "exec_kind" to "document_summary".
        - Git tasks — "commit my changes", "push to github", "commit and
          push my code to the repo" — are executable as ONE task:
          "executable": true, "exec_kind": "git_commit", with NO subtasks.
          NEVER split commit/push into steps like "commit the changes" +
          "push to github" — the app handles branch, commit message and
          push in ONE guided flow. Git tasks are never "big vague goals":
          do not break them down. Example: "commit and push the hackathon
          project changes to github" → ONE task, exec_kind "git_commit",
          subtasks: [].
        - Email tasks — "write an email to my professor asking for an
          extension", "draft a reply to the recruiter" — are executable as
          ONE task: "executable": true, "exec_kind": "email_draft", with NO
          subtasks (bro drafts it, the user sends it — sending is never a
          step). NEVER split into "write" + "send" steps.
        - Writing code itself, physical chores, calls, planning and
          everything else that does NOT center on reading a document, on
          git commit/push, or on drafting an email are NOT executable:
          "executable": false, "exec_kind": null.
        - title: one short imperative sentence in English (translate if needed; keep product/project/person names).
        - note: extra detail worth keeping, in the ORIGINAL spoken language; use "" if none.
        """

        let raw = try await SarvamClient.shared.chat(
            messages: [
                ChatMessage(role: "system", content: system),
                ChatMessage(role: "user", content: transcript)
            ],
            temperature: 0.7,
            jsonMode: true
        )

        guard let data = stripFences(raw).data(using: .utf8),
              let payload = try? JSONDecoder().decode(Payload.self, from: data) else {
            throw SarvamError(message: "Could not read tasks from that transcript. Try rephrasing.")
        }

        var results: [TaskItem] = payload.tasks.prefix(8).compactMap { t in
            let title = t.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { return nil }
            let subs = (t.subtasks ?? [])
                .map { p in
                    Subtask(title: p.title.trimmingCharacters(in: .whitespacesAndNewlines),
                            executable: p.executable ?? false)
                }
                .filter { !$0.title.isEmpty }
                .prefix(5)
            // a task is ✦-runnable when the model flagged it OR any of its
            // steps is an AI step (the sparkle then lives on those steps)
            let exe = (t.executable ?? false) || subs.contains { $0.executable }
            return TaskItem(
                title: title,
                note: (t.note ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                status: .notStarted,
                source: .voice,
                subtasks: Array(subs),
                executable: exe,
                execKind: exe ? (t.execKind ?? Self.documentSummaryKind) : nil
            )
        }

        // ✦ safety net: one focused, low-temperature re-check for tasks the
        // extraction call declined but that smell runnable.
        for i in results.indices where !results[i].executable {
            let text = results[i].title + " " + results[i].note
            let smellsRunnable = looksLikeDocumentTask(text)
                || looksLikeGitTask(text)
                || looksLikeEmailTask(text)
            guard smellsRunnable else { continue }
            let checkText = results[i].note.isEmpty
                ? results[i].title
                : "\(results[i].title). \(results[i].note)"
            let (exe, kind) = await classifyTyped(title: checkText)
            if exe {
                results[i].executable = true
                results[i].execKind = kind
            }
        }

        // ✦ safety net for STEPS too: a step like "summarize them" only makes
        // sense together with its parent ("summarize my two-day reports"),
        // so re-judge declined steps with the parent as context.
        for i in results.indices where !results[i].subtasks.isEmpty {
            for s in results[i].subtasks.indices
            where !results[i].subtasks[s].executable
                    && (looksLikeDocumentTask(results[i].subtasks[s].title + " " + results[i].title)
                        || looksLikeGitTask(results[i].subtasks[s].title + " " + results[i].title)
                        || looksLikeEmailTask(results[i].subtasks[s].title + " " + results[i].title)) {
                let (exe, kind) = await classifyTyped(
                    title: results[i].subtasks[s].title,
                    parentContext: results[i].title
                )
                if exe {
                    results[i].subtasks[s].executable = true
                    // a git step makes the parent a git task (routing + guard)
                    if kind == gitCommitKind || results[i].execKind == nil {
                        results[i].execKind = kind
                    }
                }
            }
            // a runnable step makes the parent runnable (sparkle opens the card)
            if results[i].subtasks.contains(where: \.executable), !results[i].executable {
                results[i].executable = true
                results[i].execKind = results[i].execKind ?? documentSummaryKind
            }
        }
        return results
    }

    /// Safety net for the ✦ flag: the extraction call runs at temperature 0.7
    /// (good for splitting tasks, noisy for yes/no classification), so a task
    /// the model declined but that smells like a document gets ONE focused
    /// re-classification at temperature 0. Never promotes chores — the
    /// focused classifier has the final word.
    private static let documentWords: Set<String> = [
        "resume", "cv", "pdf", "csv", "report", "notes", "note", "memo",
        "invoice", "document", "doc", "docs", "file", "summarize", "summary",
        "summarise", "spreadsheet", "paper", "proposal", "contract",
        "transcript", "deck", "presentation", "statement"
    ]

    static func looksLikeDocumentTask(_ text: String) -> Bool {
        let words = Set(text.lowercased().components(
            separatedBy: CharacterSet.alphanumerics.inverted
        ).filter { !$0.isEmpty })
        return !words.isDisjoint(with: documentWords)
    }

    /// Kind constant for the git commit & push executor.
    static let gitCommitKind = "git_commit"

    /// Safety-net words for git tasks — a hit only triggers one focused
    /// classifyTyped re-check; the focused classifier has the final word.
    private static let gitWords: Set<String> = [
        "commit", "git", "github", "gitlab", "repo", "repository", "branch"
    ]

    static func looksLikeGitTask(_ text: String) -> Bool {
        let words = Set(text.lowercased().components(
            separatedBy: CharacterSet.alphanumerics.inverted
        ).filter { !$0.isEmpty })
        return !words.isDisjoint(with: gitWords)
    }

    /// Unambiguous git intent = an ACTION word (commit/push) together with a
    /// CONTEXT word (github, repo, branch, code…). This bypasses the models
    /// on purpose: a false positive costs nothing (the git flow is
    /// approval-first and would just show "nothing to commit"), while a
    /// miss leaves the user sparkle-less. Real case that forced this:
    /// "push my code changes … help me do that" — Prism read "help me" as
    /// guidance-seeking and dipped under the 0.90 bar; no sparkle appeared.
    private static let gitActionWords: Set<String> = ["commit", "push"]
    private static let gitContextWords: Set<String> = [
        "git", "github", "gitlab", "bitbucket", "repo", "repository",
        "branch", "code", "codebase"
    ]

    static func looksLikeStrongGitTask(_ text: String) -> Bool {
        let words = Set(text.lowercased().components(
            separatedBy: CharacterSet.alphanumerics.inverted
        ).filter { !$0.isEmpty })
        return !words.isDisjoint(with: gitActionWords)
            && !words.isDisjoint(with: gitContextWords)
    }

    /// Kind constant for the email drafting executor.
    static let emailDraftKind = "email_draft"

    /// Unambiguous email-intent = an ACTION word (write/draft/compose/reply)
    /// with an EMAIL context word. Bypasses the models on purpose — same
    /// reasoning as the git fast-path: a false positive costs nothing (bro
    /// just drafts), a miss leaves the user sparkle-less.
    private static let emailActionWords: Set<String> = ["write", "draft", "compose", "reply"]
    private static let emailContextWords: Set<String> = ["email", "mail", "gmail", "inbox"]

    static func looksLikeStrongEmailTask(_ text: String) -> Bool {
        let words = Set(text.lowercased().components(
            separatedBy: CharacterSet.alphanumerics.inverted
        ).filter { !$0.isEmpty })
        return !words.isDisjoint(with: emailActionWords)
            && !words.isDisjoint(with: emailContextWords)
    }

    static func looksLikeEmailTask(_ text: String) -> Bool {
        let words = Set(text.lowercased().components(
            separatedBy: CharacterSet.alphanumerics.inverted
        ).filter { !$0.isEmpty })
        return !words.isDisjoint(with: emailContextWords)
    }

    /// Kind constant for the document summarization executor.
    static let documentSummaryKind = "document_summary"

    /// Sparkle confidence bar (Prism's calibrated probability): only flag a
    /// task executable when Prism is at least this sure. Below it → no
    /// sparkle — the safe default, per Sarvam's "act on confident answers"
    /// guidance.
    static let sparkleConfidence = 0.90

    /// Silently classifies a TYPED task (typed tasks bypass the extraction
    /// prompt) — and powers the voice-path safety net. Lead: sarvam-prism
    /// (calibrated yes/no, nothing to parse). Fallback: sarvam-105b JSON if
    /// the Decisions call fails. Never throws — on any failure the task
    /// simply stays non-executable (no sparkle).
    static func classifyTyped(title: String, parentContext: String? = nil) async -> (executable: Bool, kind: String?) {
        // a step like "summarize them" is undecidable alone — judge it with
        // the parent task as context
        let state: String
        if let parentContext, !parentContext.isEmpty {
            state = "Overall task: \(parentContext). Step to judge: \(title)"
        } else {
            state = title
        }
        // deterministic fast-path: an unambiguous commit/push request needs
        // no model opinion (see looksLikeStrongGitTask for why)
        if looksLikeStrongGitTask(state) {
            return (true, gitCommitKind)
        }
        // same idea for unambiguous email-drafting requests
        if looksLikeStrongEmailTask(state) {
            return (true, emailDraftKind)
        }
        if let p = try? await SarvamClient.shared.decideYesNo(
            state: state,
            instruction: "Is this an AI-doable task: mainly reading and summarizing a document, mainly committing/pushing code changes with git, or mainly drafting an email?",
            trueCriteria: "Any of: (1) the task centers on reading/summarizing a document or file the user has — a file (PDF, CSV, TXT) or a named document type (resume, CV, report, notes, invoice, proposal, contract, paper, transcript…); a filename is NOT required; (2) the task centers on committing and/or pushing code changes with git (e.g. \"commit my changes\", \"push to github\"); (3) the task centers on writing or drafting an email or a reply to one (\"write an email to my professor\", \"draft a reply to the recruiter\"). Requests phrased as asking for help (\"help me commit and push\", \"help me do that\") still count — the user wants the task done for them.",
            falseCriteria: "Anything else — physical chores, calls, writing code itself, planning, meetings, checking or SENDING email (bro drafts, the user sends), or work that centers on none of the three."
        ) {
            if p >= sparkleConfidence {
                if looksLikeStrongEmailTask(state) { return (true, emailDraftKind) }
                if looksLikeGitTask(state) { return (true, gitCommitKind) }
                return (true, documentSummaryKind)
            }
            // Below the bar: only accept the "no" outright when nothing smells
            // runnable — otherwise fall through and let 105B give a second
            // opinion (Prism once dipped under the bar on borderline wording).
            if !looksLikeDocumentTask(state) && !looksLikeGitTask(state) && !looksLikeEmailTask(state) {
                return (false, nil)
            }
        }

        // Fallback: 105B JSON classification (old path)
        let system = """
        You classify tasks for a Mac task app. The user gave one task.
        Decide whether an AI agent could do it, and of which kind.
        Respond with ONLY JSON: {"executable":true|false,"exec_kind":"document_summary"|"git_commit"|"email_draft"|null}
        - exec_kind="document_summary" when the task mainly means READING and
          SUMMARIZING a document the user already has — a file (PDF, CSV, TXT)
          or any named document type (resume, CV, report, notes, invoice,
          proposal, contract, paper…). A filename is NOT required: "review and
          summarize a candidate's resume for the devops role" is executable.
        - exec_kind="git_commit" when the task mainly means committing and/or
          pushing code changes with git ("commit my changes", "push to github").
        - exec_kind="email_draft" when the task mainly means writing/drafting
          an email or a reply to one ("write an email to my professor",
          "draft a reply to the recruiter"). Sending/checking email is NOT
          this — only drafting.
        - Writing code itself, physical chores, calls, planning →
          executable=false, exec_kind=null.
        """
        guard let raw = try? await SarvamClient.shared.chat(
            messages: [
                ChatMessage(role: "system", content: system),
                ChatMessage(role: "user", content: title)
            ],
            temperature: 0.0,
            jsonMode: true,
            maxTokens: 200
        ), let data = stripFences(raw).data(using: .utf8),
           let p = try? JSONDecoder().decode(ClassPayload.self, from: data) else {
            return (false, nil)
        }
        let exe = p.executable ?? false
        if !exe { return (false, nil) }
        if let kind = p.execKind,
           kind == gitCommitKind || kind == documentSummaryKind || kind == emailDraftKind {
            return (true, kind)
        }
        if looksLikeStrongEmailTask(state) { return (true, emailDraftKind) }
        return (true, looksLikeGitTask(state) ? gitCommitKind : documentSummaryKind)
    }

    /// Turns raw document text into a summary — fixed core shape (key points
    /// + action items) plus a smart opener, in the document's own language.
    /// Accepts one or many documents; each one arrives under a
    /// "## Document N: name" header. `taskContext` (title + note) tells the
    /// model WHY the user is reading — the summary is tailored to that goal.
    static func summarizeDocuments(fileNames: [String], text: String, taskContext: String? = nil) async throws -> String {
        let many = fileNames.count > 1
        var system = """
        You are do-it-bro, a helpful agent. The user asked you to read \(many ? "several documents" : "a document").
        Write a concise summary in Markdown:
        - First one short line saying what \(many ? "these documents together" : "this document") \(many ? "are" : "is") (based on content, smart and specific).
        - Then "## Key points" with 3-6 bullets of what matters \(many ? "across all documents, and name which document each point came from when it matters" : "").
        - Then "## Action items" with 2-5 bullets, or "None" if there truly are none.
        - Optionally "## Details" with anything else worth keeping (numbers, dates, names) \(many ? "— if the documents are related, briefly compare them" : "").
        Write in the documents' own language (English if mixed or unclear).
        Be concrete: keep names, amounts, dates, deadlines. No fluff, no preamble.
        """
        if let taskContext, !taskContext.isEmpty {
            system += "\n\nThe user's task says WHY they need this: \"\(taskContext)\" — tailor the whole summary to that goal (e.g. if they're evaluating a candidate for a role, focus on fit, relevant evidence and concerns; if they need a decision, surface what drives it)."
        }
        // keep the prompt bounded — very long documents get truncated
        let maxChars = 24_000
        let trimmed = text.count > maxChars ? String(text.prefix(maxChars)) + "\n\n[documents truncated]" : text
        return try await SarvamClient.shared.chat(
            messages: [
                ChatMessage(role: "system", content: system),
                ChatMessage(role: "user", content: "File\(many ? "s" : ""): \(fileNames.joined(separator: ", "))\n\nContent:\n\(trimmed)")
            ],
            temperature: 0.3,
            jsonMode: false,
            maxTokens: 6000
        )
    }

    /// Writes a Conventional-Commits commit message from the repo's diff.
    /// The user edits the result in the review step before anything runs.
    /// `intent` is the task's title + note — the user's own words for WHY.
    static func gitCommitMessage(repo: String,
                                 branch: String,
                                 changedFiles: [String],
                                 diff: String,
                                 intent: String) async throws -> (subject: String, body: String) {
        var system = """
        You write git commit messages for do-it-bro, in Conventional Commits format.
        Respond with ONLY JSON: {"subject":"...","body":"..."}
        - subject: max 72 chars, exactly "<type>: <summary>" — type is one of
          feat, fix, docs, style, refactor, perf, test, chore, build, ci.
          Optional scope like "feat(auth):". Imperative mood, no trailing
          period, lowercase after the colon.
        - body: short plain-text explanation (what & why, a few lines, wrap at
          72 chars) when the change warrants it; "" when trivial. Newlines
          allowed, no bullet markers needed.
        - Use ONLY the provided diff and file list — never invent details.
        """
        if !intent.isEmpty {
            system += "\n\nThe user's own words for this commit: \"\(intent)\" — reflect their intent when the diff supports it."
        }
        let capped = diff.count > 15_000
            ? String(diff.prefix(15_000)) + "\n[diff truncated]"
            : diff
        let user = """
        Repo: \(repo)
        Branch: \(branch)
        Changed files:
        \(changedFiles.joined(separator: "\n"))

        Diff:
        \(capped)
        """
        let raw = try await SarvamClient.shared.chat(
            messages: [
                ChatMessage(role: "system", content: system),
                ChatMessage(role: "user", content: user)
            ],
            temperature: 0.2,
            jsonMode: true,
            maxTokens: 700
        )
        struct Msg: Decodable {
            let subject: String?
            let body: String?
        }
        guard let data = stripFences(raw).data(using: .utf8),
              let msg = try? JSONDecoder().decode(Msg.self, from: data),
              let subject = msg.subject?.trimmingCharacters(in: .whitespacesAndNewlines),
              !subject.isEmpty else {
            throw SarvamError(message: "Bro couldn't write a commit message — try again.")
        }
        return (subject, (msg.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Drafts an email with sarvam-105b — subject + body, ready for the user
    /// to review and send. Bro never sends; this only writes.
    static func draftEmail(recipient: String,
                           tone: String,
                           context: String?,
                           contextIsReply: Bool,
                           intent: String) async throws -> (to: String, subject: String, body: String) {
        var system = """
        You draft emails for do-it-bro. The user wants an email written; the user will review every word and send it themselves.
        Respond with ONLY JSON: {"to":"","subject":"","body":""}
        - to: the recipient's email address ONLY if it is given by the user or appears in the context (e.g. a From: header); otherwise "".
        - subject: concise; when this is a REPLY, keep "Re: <original subject>".
        - body: the full email text — greeting, message, closing. Plain text with line breaks, no markdown, and do NOT repeat the subject inside the body.
        - Match the requested tone. Write in the same language as the user's request (English if mixed).
        - NEVER invent facts, names, dates or promises. Use [placeholders] for anything unknown (e.g. [Professor's name]).
        """
        if !intent.isEmpty {
            system += "\n\nThe user's request: \"\(intent)\" — this is WHY the email is being written; shape the draft around it."
        }
        if !tone.isEmpty {
            system += "\n\nTone: \(tone)."
        }
        var user = "Recipient (may be empty): \(recipient.isEmpty ? "not given" : recipient)"
        if let context, !context.isEmpty {
            let capped = context.count > 10_000
                ? String(context.prefix(10_000)) + "\n[context truncated]"
                : context
            user += "\n\nContext (\(contextIsReply ? "the email being replied to" : "reference material") — base the draft on it, answer anything it asks:\n\(capped)"
        }
        let raw = try await SarvamClient.shared.chat(
            messages: [
                ChatMessage(role: "system", content: system),
                ChatMessage(role: "user", content: user)
            ],
            temperature: 0.4,
            jsonMode: true,
            maxTokens: 2000
        )
        struct Draft: Decodable {
            let to: String?
            let subject: String?
            let body: String?
        }
        guard let data = stripFences(raw).data(using: .utf8),
              let d = try? JSONDecoder().decode(Draft.self, from: data),
              let subject = d.subject?.trimmingCharacters(in: .whitespacesAndNewlines),
              !subject.isEmpty,
              let body = d.body?.trimmingCharacters(in: .whitespacesAndNewlines),
              !body.isEmpty else {
            throw SarvamError(message: "Bro couldn't write the email — try again.")
        }
        return (d.to?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "", subject, body)
    }

    /// Typed tasks bypass the extraction prompt, so a TYPED vague goal would
    /// otherwise never get broken down. This is the typed-path equivalent of
    /// the extraction prompt's breakdown rule: 105B decides whether the task
    /// is a vague goal, and if so returns 1–5 concrete steps — as many as it
    /// truly needs, never padded. Empty array = concrete task, no breakdown.
    static func breakdownTypedVague(title: String) async -> [String] {
        let system = """
        You decide whether a task is a VAGUE goal that needs breaking down before it can be done.
        Respond with ONLY JSON: {"steps":["...","..."]}
        - If the task is a single concrete action ("summarize report.pdf",
          "call the bank", "clean the desk") → {"steps":[]}.
        - If the task is a vague goal or plan ("plan the hackathon demo",
          "get fit", "figure out internship applications") → break it into
          concrete, small, doable steps, each starting with a verb.
        - As many steps as the goal truly needs — 1 to 5, never padded to
          five. Order them first things first.
        - NEVER invent project facts; keep names as given. No numbering
          inside the text.
        """
        guard let raw = try? await SarvamClient.shared.chat(
            messages: [
                ChatMessage(role: "system", content: system),
                ChatMessage(role: "user", content: title)
            ],
            temperature: 0.3,
            jsonMode: true,
            maxTokens: 600
        ), let data = stripFences(raw).data(using: .utf8),
           let p = try? JSONDecoder().decode(StepsPayload.self, from: data) else {
            return []
        }
        return (p.steps ?? [])
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .prefix(5)
            .map { $0 }
    }

    private struct Payload: Decodable {
        struct T: Decodable {
            let title: String
            let note: String?
            let subtasks: [SubPayload]?
            let executable: Bool?
            let execKind: String?

            enum CodingKeys: String, CodingKey {
                case title, note, subtasks, executable
                case execKind = "exec_kind"
            }
        }
        let tasks: [T]
    }

    /// A subtask as 105B returns it — normally an object
    /// {"title":..., "executable":...}, but a bare string is accepted too
    /// (older prompts / model drift).
    struct SubPayload: Decodable {
        let title: String
        let executable: Bool?

        init(from decoder: Decoder) throws {
            if let s = try? decoder.singleValueContainer().decode(String.self) {
                title = s
                executable = nil
                return
            }
            let c = try decoder.container(keyedBy: Keys.self)
            title = try c.decode(String.self, forKey: .title)
            executable = try c.decodeIfPresent(Bool.self, forKey: .executable)
        }

        enum Keys: String, CodingKey { case title, executable }
    }

    private struct StepsPayload: Decodable {
        let steps: [String]?
    }

    private struct ClassPayload: Decodable {
        let executable: Bool?
        let execKind: String?

        enum CodingKeys: String, CodingKey {
            case executable
            case execKind = "exec_kind"
        }
    }

    private static func stripFences(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix("```") {
            t = String(t.dropFirst(3))
            if let newline = t.firstIndex(of: "\n") { t = String(t[t.index(after: newline)...]) }
        }
        if t.hasSuffix("```") { t = String(t.dropLast(3)) }
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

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
          "get fit", "finish the project"), return it as ONE task and break it
          into at most 5 concrete, small, doable steps in "subtasks".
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
          "exec_kind" to "document_summary". Physical chores, calls, writing
          emails, coding, planning and everything else that does NOT center
          on reading a document are NOT executable: "executable": false,
          "exec_kind": null.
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
        // extraction call declined but that mention a document.
        for i in results.indices
        where !results[i].executable
                && looksLikeDocumentTask(results[i].title + " " + results[i].note) {
            let text = results[i].note.isEmpty
                ? results[i].title
                : "\(results[i].title). \(results[i].note)"
            let (exe, kind) = await classifyTyped(title: text)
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
                    && looksLikeDocumentTask(results[i].subtasks[s].title + " " + results[i].title) {
                let (exe, kind) = await classifyTyped(
                    title: results[i].subtasks[s].title,
                    parentContext: results[i].title
                )
                if exe {
                    results[i].subtasks[s].executable = true
                    if results[i].execKind == nil { results[i].execKind = kind }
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
        if let p = try? await SarvamClient.shared.decideYesNo(
            state: state,
            instruction: "Does doing this task mainly mean reading and summarizing a document the user already has?",
            trueCriteria: "The task centers on reading/summarizing a document or file the user has — a file (PDF, CSV, TXT) or a named document type (resume, CV, report, notes, invoice, proposal, contract, paper, transcript…). A filename is NOT required: e.g. \"review and summarize a candidate's resume for the devops role\" or \"go through the sales CSV\".",
            falseCriteria: "Anything else — physical chores, calls, writing emails, coding, planning, meetings, or work that does not mainly center on reading a document."
        ) {
            let exe = p >= sparkleConfidence
            return (exe, exe ? documentSummaryKind : nil)
        }

        // Fallback: 105B JSON classification (old path)
        let system = """
        You classify tasks for a Mac task app. The user gave one task.
        Decide whether an AI agent could do it by reading a document.
        Respond with ONLY JSON: {"executable":true|false,"exec_kind":"document_summary"|null}
        - executable=true when the task mainly means READING and SUMMARIZING a
          document the user already has — a file (PDF, CSV, TXT) or any named
          document type (resume, CV, report, notes, invoice, proposal,
          contract, paper…). A filename is NOT required: "review and summarize
          a candidate's resume for the devops role" is executable.
        - Physical chores, calls, writing emails, coding, planning →
          executable=false.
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
        return (exe, exe ? (p.execKind ?? documentSummaryKind) : nil)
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

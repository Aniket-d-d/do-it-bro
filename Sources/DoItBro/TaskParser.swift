import Foundation

/// Converts a raw dictated transcript into clean tasks using sarvam-105b.
enum TaskParser {
    static func extractTasks(fromTranscript transcript: String) async throws -> [TaskItem] {
        let system = """
        You are do-it-bro, the task-capture brain of a Mac menu-bar app that helps people stop procrastinating.
        The user dictated a messy brain-dump, possibly in Hindi, Marathi, another Indian language, English, or a mix.
        Extract the real tasks they want to get done today.

        Respond with ONLY JSON in exactly this shape:
        {"tasks":[{"title":"...","note":"...","subtasks":["..."]}]}

        Rules:
        - 1 to 8 tasks. Merge duplicates. NEVER invent tasks that were not said.
        - If the user dictates ONE big or vague goal (e.g. "plan the demo",
          "get fit", "finish the project"), return it as ONE task and break it
          into at most 5 concrete, small, doable steps in "subtasks".
        - If the user lists several separate tasks, return them as separate
          tasks with no "subtasks".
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

        return payload.tasks.prefix(8).compactMap { t in
            let title = t.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { return nil }
            let subs = (t.subtasks ?? [])
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .prefix(5)
                .map { Subtask(title: $0) }
            return TaskItem(
                title: title,
                note: (t.note ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                status: .notStarted,
                source: .voice,
                subtasks: subs
            )
        }
    }

    private struct Payload: Decodable {
        struct T: Decodable { let title: String; let note: String?; let subtasks: [String]? }
        let tasks: [T]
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

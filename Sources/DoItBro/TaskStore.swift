import AppKit
import Foundation

/// Single source of truth for tasks. Persists to:
///   ~/Documents/do-it-bro/tasks.json            (machine-readable state)
///   ~/Documents/do-it-bro/YYYY-MM-DD/notes.md   (human-readable daily notes)
///   ~/Documents/do-it-bro/YYYY-MM-DD/<output>   (✦ agent outputs — summaries
///                                                etc., saved under the day
///                                                they were created)
@MainActor
final class TaskStore: ObservableObject {
    @Published private(set) var tasks: [TaskItem] = []

    /// The day new tasks land on — kept in sync with the selected day in the UI.
    var intakeDay: Date = Calendar.current.startOfDay(for: Date())

    static var dir: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("do-it-bro", isDirectory: true)
    }

    private var stateURL: URL { Self.dir.appendingPathComponent("tasks.json") }

    init() {
        Self.ensureDir()
        Self.migrateLegacyFlatFiles()
        if let data = try? Data(contentsOf: stateURL),
           let loaded = try? JSONDecoder().decode([TaskItem].self, from: data) {
            tasks = loaded
        }
    }

    func add(_ items: [TaskItem], day: Date? = nil) {
        guard !items.isEmpty else { return }
        let day = Calendar.current.startOfDay(for: day ?? intakeDay)
        var stamped = items
        for i in stamped.indices { stamped[i].dueDate = day }
        tasks.append(contentsOf: stamped)
        persist()
    }

    func add(title: String, source: TaskSource) {
        add([TaskItem(title: title, status: .notStarted, source: source)])
    }

    /// Tasks for a given day — unfinished first, newest first within each group.
    func tasks(on day: Date) -> [TaskItem] {
        let d = Calendar.current.startOfDay(for: day)
        return tasks
            .filter { Calendar.current.startOfDay(for: $0.day) == d }
            .sorted {
                if ($0.status == .done) != ($1.status == .done) { return $1.status == .done }
                return $0.createdAt > $1.createdAt
            }
    }

    func toggleDone(for id: UUID) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        setStatus(tasks[index].status == .done ? .notStarted : .done, for: id)
    }

    func setStatus(_ status: TaskStatus, for id: UUID) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[index].status = status
        tasks[index].completedAt = (status == .done) ? Date() : nil
        if status == .done {
            // checking the main task done ⇒ every subtask is done too
            // (the mirror of: all subtasks done ⇒ main task auto-done)
            for s in tasks[index].subtasks.indices {
                tasks[index].subtasks[s].isDone = true
                if tasks[index].subtasks[s].completedAt == nil {
                    tasks[index].subtasks[s].completedAt = Date()
                }
            }
        }
        persist()
    }

    func update(title: String, note: String, for id: UUID) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return }
        tasks[index].title = cleanTitle
        tasks[index].note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        persist()
    }

    // MARK: - Subtasks (breakdown of big/vague tasks)

    /// Auto-sync parent status: all subtasks done → Done (celebration-worthy);
    /// some done → In progress; parent manually Done with an unticked subtask → back to In progress.
    private func syncParentStatus(index: Int) {
        let subs = tasks[index].subtasks
        guard !subs.isEmpty else { return }
        if subs.allSatisfy(\.isDone) {
            tasks[index].status = .done
            tasks[index].completedAt = Date()
        } else if tasks[index].status == .done || subs.contains(where: \.isDone) {
            tasks[index].status = .inProgress
            tasks[index].completedAt = nil
        }
    }

    func toggleSubtask(taskID: UUID, subtaskID: UUID) {
        guard let ti = tasks.firstIndex(where: { $0.id == taskID }) else { return }
        guard let si = tasks[ti].subtasks.firstIndex(where: { $0.id == subtaskID }) else { return }
        setSubtask(ti: ti, si: si, done: !tasks[ti].subtasks[si].isDone)
    }

    /// Explicitly marks a step done/undone — used by the ✦ run flow
    /// ("save & done" completes the STEP, and the parent syncs itself).
    func setSubtaskDone(taskID: UUID, subtaskID: UUID, done: Bool) {
        guard let ti = tasks.firstIndex(where: { $0.id == taskID }) else { return }
        guard let si = tasks[ti].subtasks.firstIndex(where: { $0.id == subtaskID }) else { return }
        setSubtask(ti: ti, si: si, done: done)
    }

    private func setSubtask(ti: Int, si: Int, done: Bool) {
        tasks[ti].subtasks[si].isDone = done
        tasks[ti].subtasks[si].completedAt = done ? Date() : nil
        syncParentStatus(index: ti)
        persist()
    }

    /// Sets the subtask checklist of a task — the typed-path vague-goal
    /// breakdown (dictated tasks get theirs from the extraction prompt).
    /// Only fills EMPTY checklists — never overwrites steps the user made.
    func setSubtasks(titles: [String], for id: UUID) {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        guard tasks[i].subtasks.isEmpty else { return }
        let cleaned = titles
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !cleaned.isEmpty else { return }
        tasks[i].subtasks = cleaned.map { Subtask(title: $0) }
        syncParentStatus(index: i)
        persist()
    }

    func updateSubtask(taskID: UUID, subtaskID: UUID, title: String) {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty,
              let ti = tasks.firstIndex(where: { $0.id == taskID }),
              let si = tasks[ti].subtasks.firstIndex(where: { $0.id == subtaskID }) else { return }
        tasks[ti].subtasks[si].title = clean
        persist()
    }

    func removeSubtask(taskID: UUID, subtaskID: UUID) {
        guard let ti = tasks.firstIndex(where: { $0.id == taskID }) else { return }
        tasks[ti].subtasks.removeAll { $0.id == subtaskID }
        syncParentStatus(index: ti)
        persist()
    }

    func remove(_ id: UUID) {
        tasks.removeAll { $0.id == id }
        persist()
    }

    func task(with id: UUID) -> TaskItem? {
        tasks.first { $0.id == id }
    }

    /// Flags a task as ✦-executable (typed tasks get classified silently
    /// right after being added; voice tasks are flagged by the parser).
    func setExecutable(_ flag: Bool, kind: String?, for id: UUID) {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[i].executable = flag
        tasks[i].execKind = flag ? kind : nil
        persist()
    }

    func openFolder() {
        Self.ensureDir()
        NSWorkspace.shared.open(Self.dir)
    }

    /// Open (creating on demand) a specific day's folder —
    /// ~/Documents/do-it-bro/YYYY-MM-DD/ — e.g. to drop that day's
    /// task files (PDFs, notes) next to its notes.md and ✦ outputs.
    func openDayFolder(_ day: Date) {
        NSWorkspace.shared.open(Self.dayDir(day))
    }

    // MARK: - Stats (real data only)

    struct DayStats {
        let doneToday: Int
        let openToday: Int
        let totalDone: Int
        let totalTasks: Int
        let currentStreak: Int
        let bestStreak: Int
        // separate subtask tracker (subtasks never inflate task/streak counts)
        let subtasksDoneToday: Int
        let subtasksDoneTotal: Int
        let subtasksOpen: Int
    }

    func stats() -> DayStats {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let done = tasks.filter { $0.status == .done }
        let doneDays = Set(done.map { cal.startOfDay(for: $0.completedAt ?? $0.createdAt) })

        // current streak: consecutive days with ≥1 completion, ending today or yesterday
        var streak = 0
        var cursor = today
        if !doneDays.contains(cursor) {
            guard let y = cal.date(byAdding: .day, value: -1, to: cursor) else {
                let subs = tasks.flatMap { $0.subtasks }
                let subsDone = subs.filter { $0.isDone }
                return DayStats(doneToday: 0, openToday: 0, totalDone: done.count,
                                totalTasks: tasks.count, currentStreak: 0, bestStreak: 0,
                                subtasksDoneToday: 0, subtasksDoneTotal: subsDone.count,
                                subtasksOpen: subs.count - subsDone.count)
            }
            cursor = y
        }
        while doneDays.contains(cursor) {
            streak += 1
            guard let prev = cal.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = prev
        }

        // best streak ever
        let sorted = doneDays.sorted()
        var best = 0, run = 0, prevDay: Date?
        for d in sorted {
            if let p = prevDay, let nextOfP = cal.date(byAdding: .day, value: 1, to: p), nextOfP == d {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
            prevDay = d
        }

        let doneToday = done.filter { cal.isDate($0.completedAt ?? $0.createdAt, inSameDayAs: today) }.count
        let openToday = tasks(on: today).filter { $0.status != .done }.count

        // separate subtask tracker
        let subs = tasks.flatMap { $0.subtasks }
        let subsDone = subs.filter { $0.isDone }
        let subsDoneToday = subsDone.filter { cal.isDate($0.completedAt ?? .distantPast, inSameDayAs: today) }.count

        return DayStats(doneToday: doneToday, openToday: openToday,
                        totalDone: done.count, totalTasks: tasks.count,
                        currentStreak: streak, bestStreak: best,
                        subtasksDoneToday: subsDoneToday,
                        subtasksDoneTotal: subsDone.count,
                        subtasksOpen: subs.count - subsDone.count)
    }

    // MARK: - Persistence

    private func persist() {
        Self.ensureDir()
        if let data = try? JSONEncoder().encode(tasks) {
            try? data.write(to: stateURL, options: .atomic)
        }
        writeMarkdownFiles()
    }

    private func writeMarkdownFiles() {
        let prettyFormatter = DateFormatter()
        prettyFormatter.dateFormat = "d MMM yyyy"

        let groups = Dictionary(grouping: tasks) { $0.day }

        for (day, items) in groups {
            var md = "# do-it-bro — \(prettyFormatter.string(from: day))\n\n"
            for task in items.sorted(by: { $0.createdAt < $1.createdAt }) {
                let box: String
                switch task.status {
                case .done: box = "x"
                case .inProgress, .notStarted: box = " "
                }
                var line = "- [\(box)] \(task.title)"
                if task.status == .inProgress { line += " _(in progress)_" }
                if task.isPending { line += " ⚠️ **pending 2+ days**" }
                line += task.source == .voice ? " 🎙" : " ⌨️"
                md += line + "\n"
                if !task.note.isEmpty {
                    md += "  > \(task.note.replacingOccurrences(of: "\n", with: " "))\n"
                }
                for sub in task.subtasks {
                    md += "  - [\(sub.isDone ? "x" : " ")] \(sub.title)\n"
                }
            }
            let done = items.filter { $0.status == .done }.count
            md += "\n---\n_\(done)/\(items.count) done_\n"

            let url = Self.dayDir(day).appendingPathComponent("notes.md")
            try? md.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    private static func ensureDir() {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    // MARK: - Date-directory layout

    private static let dayFolderFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    /// The folder for a given day — created on demand:
    ///   ~/Documents/do-it-bro/2025-06-11/
    static func dayDir(_ day: Date) -> URL {
        let url = dir.appendingPathComponent(dayFolderFormatter.string(from: day), isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// ✦ outputs land in TODAY's directory, so over time it's obvious
    /// what was produced on which date. `suffix` distinguishes the kind of
    /// output ("-summary" for document runs, "-draft" for emails).
    @discardableResult
    func saveOutput(_ text: String, baseName: String, suffix: String = "-summary") -> URL {
        let folder = Self.dayDir(Date())
        var candidate = folder.appendingPathComponent("\(baseName)\(suffix).md")
        var n = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent("\(baseName)\(suffix)-\(n).md")
            n += 1
        }
        try? text.write(to: candidate, atomically: true, encoding: .utf8)
        return candidate
    }

    /// One-time migration from the Phase 1/2 flat layout
    /// (YYYY-MM-DD.md at the root) into date directories.
    private static func migrateLegacyFlatFiles() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(atPath: dir.path) else { return }
        for f in files where f.hasSuffix(".md") {
            let stem = String(f.dropLast(3))
            guard let day = dayFolderFormatter.date(from: stem) else { continue } // only date-named files
            let source = dir.appendingPathComponent(f)
            let dest = dayDir(day).appendingPathComponent("notes.md")
            if fm.fileExists(atPath: dest.path) {
                try? fm.removeItem(at: source)
            } else {
                try? fm.moveItem(at: source, to: dest)
            }
        }
    }
}

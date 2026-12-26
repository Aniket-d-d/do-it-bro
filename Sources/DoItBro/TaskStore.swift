import AppKit
import Foundation

/// Single source of truth for tasks. Persists to:
///   ~/Documents/do-it-bro/tasks.json          (machine-readable state)
///   ~/Documents/do-it-bro/YYYY-MM-DD.md       (human-readable daily notes)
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
        let newStatus: TaskStatus = tasks[index].status == .done ? .notStarted : .done
        tasks[index].status = newStatus
        tasks[index].completedAt = (newStatus == .done) ? Date() : nil
        persist()
    }

    func setStatus(_ status: TaskStatus, for id: UUID) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[index].status = status
        tasks[index].completedAt = (status == .done) ? Date() : nil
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
        tasks[ti].subtasks[si].isDone.toggle()
        tasks[ti].subtasks[si].completedAt = tasks[ti].subtasks[si].isDone ? Date() : nil
        syncParentStatus(index: ti)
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

    func openFolder() {
        Self.ensureDir()
        NSWorkspace.shared.open(Self.dir)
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
        let fileFormatter = DateFormatter()
        fileFormatter.dateFormat = "yyyy-MM-dd"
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

            let url = Self.dir.appendingPathComponent("\(fileFormatter.string(from: day)).md")
            try? md.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    private static func ensureDir() {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }
}

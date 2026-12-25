import AppKit
import Foundation

/// Single source of truth for tasks. Persists to:
///   ~/Documents/do-it-bro/tasks.json          (machine-readable state)
///   ~/Documents/do-it-bro/YYYY-MM-DD.md       (human-readable daily notes)
@MainActor
final class TaskStore: ObservableObject {
    @Published private(set) var tasks: [TaskItem] = []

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

    func add(_ items: [TaskItem]) {
        guard !items.isEmpty else { return }
        tasks.append(contentsOf: items)
        persist()
    }

    func add(title: String, source: TaskSource) {
        add([TaskItem(title: title, status: .notStarted, source: source)])
    }

    func setStatus(_ status: TaskStatus, for id: UUID) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[index].status = status
        tasks[index].completedAt = (status == .done) ? Date() : nil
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

        let groups = Dictionary(grouping: tasks) {
            Calendar.current.startOfDay(for: $0.createdAt)
        }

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

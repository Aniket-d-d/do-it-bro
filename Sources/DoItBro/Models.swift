import Foundation

enum TaskStatus: String, Codable, CaseIterable, Identifiable {
    case notStarted = "not_started"
    case inProgress = "in_progress"
    case done = "done"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .notStarted: return "Not started"
        case .inProgress: return "In progress"
        case .done: return "Done"
        }
    }

    var icon: String {
        switch self {
        case .notStarted: return "circle"
        case .inProgress: return "circle.lefthalf.filled"
        case .done: return "checkmark.circle.fill"
        }
    }
}

enum TaskSource: String, Codable {
    case voice
    case typed
}

struct Subtask: Identifiable, Codable {
    var id: UUID = UUID()
    var title: String
    var isDone: Bool = false
    var completedAt: Date? = nil
}

struct TaskItem: Identifiable, Codable {
    var id: UUID = UUID()
    var title: String
    var note: String = ""
    var status: TaskStatus = .notStarted
    var source: TaskSource = .typed
    var createdAt: Date = Date()
    var completedAt: Date? = nil
    /// The day this task belongs to in the UI (week strip / month picker).
    /// Optional so tasks.json from Phase 1 still decodes (falls back to createdAt).
    var dueDate: Date? = nil
    /// Breakdown of a big/vague task into small steps (max 5). Optional for
    /// decoding older tasks.json files.
    var subtasks: [Subtask] = []

    /// Day the task shows up on: the scheduled day, or the day it was created.
    var day: Date {
        Calendar.current.startOfDay(for: dueDate ?? createdAt)
    }

    /// "Pending" is not a stored status: a task counts as pending
    /// when it has been sitting unfinished for 2+ days.
    var isPending: Bool {
        guard status != .done else { return false }
        guard let cutoff = Calendar.current.date(byAdding: .day, value: -2, to: Date()) else { return false }
        return createdAt < cutoff
    }

    enum CodingKeys: String, CodingKey {
        case id, title, note, status, source, createdAt, completedAt, dueDate, subtasks
    }

    /// Tolerant decoder: older tasks.json files may lack newer fields.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decode(String.self, forKey: .title)
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        status = try c.decodeIfPresent(TaskStatus.self, forKey: .status) ?? .notStarted
        source = try c.decodeIfPresent(TaskSource.self, forKey: .source) ?? .typed
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        completedAt = try c.decodeIfPresent(Date.self, forKey: .completedAt)
        dueDate = try c.decodeIfPresent(Date.self, forKey: .dueDate)
        subtasks = try c.decodeIfPresent([Subtask].self, forKey: .subtasks) ?? []
    }

    init(title: String, note: String = "", status: TaskStatus = .notStarted,
         source: TaskSource = .typed, subtasks: [Subtask] = []) {
        self.title = title
        self.note = note
        self.status = status
        self.source = source
        self.subtasks = subtasks
    }
}

struct SpeechLanguage: Identifiable, Hashable {
    let code: String   // BCP-47 code accepted by Sarvam speech-to-text
    let name: String
    let native: String

    var id: String { code }
    var displayName: String { "\(native) (\(name))" }

    /// 10 intake languages. Hindi, English and Marathi are mandatory.
    static let all: [SpeechLanguage] = [
        .init(code: "en-IN", name: "English",  native: "English"),
        .init(code: "hi-IN", name: "Hindi",    native: "हिन्दी"),
        .init(code: "mr-IN", name: "Marathi",  native: "मराठी"),
        .init(code: "ta-IN", name: "Tamil",    native: "தமிழ்"),
        .init(code: "te-IN", name: "Telugu",   native: "తెలుగు"),
        .init(code: "kn-IN", name: "Kannada",  native: "ಕನ್ನಡ"),
        .init(code: "bn-IN", name: "Bengali",  native: "বাংলা"),
        .init(code: "gu-IN", name: "Gujarati", native: "ગુજરાતી"),
        .init(code: "ml-IN", name: "Malayalam", native: "മലയാളം"),
        .init(code: "pa-IN", name: "Punjabi",  native: "ਪੰਜਾਬੀ"),
    ]

    static func by(code: String) -> SpeechLanguage {
        all.first { $0.code == code } ?? all[0]
    }
}

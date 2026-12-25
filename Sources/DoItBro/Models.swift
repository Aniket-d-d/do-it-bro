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

struct TaskItem: Identifiable, Codable {
    var id: UUID = UUID()
    var title: String
    var note: String = ""
    var status: TaskStatus = .notStarted
    var source: TaskSource = .typed
    var createdAt: Date = Date()
    var completedAt: Date? = nil

    /// "Pending" is not a stored status: a task counts as pending
    /// when it has been sitting unfinished for 2+ days.
    var isPending: Bool {
        guard status != .done else { return false }
        guard let cutoff = Calendar.current.date(byAdding: .day, value: -2, to: Date()) else { return false }
        return createdAt < cutoff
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

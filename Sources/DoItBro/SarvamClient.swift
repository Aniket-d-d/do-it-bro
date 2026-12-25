import Foundation

struct ChatMessage {
    let role: String
    let content: String
}

struct SarvamError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// Thin, dependency-free client for the Sarvam APIs.
/// - Speech-to-text: POST /speech-to-text  (model: saaras:v4)
/// - Chat:           POST /v2/chat/completions (model: sarvam-105b)
/// Auth: `api-subscription-key` header.
final class SarvamClient {
    static let shared = SarvamClient()

    private let baseURL = "https://api.sarvam.ai"
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    // MARK: - Chat completions

    func chat(messages: [ChatMessage],
              temperature: Double = 0.2,
              jsonMode: Bool = false,
              maxTokens: Int = 1500) async throws -> String {
        guard let key = Keychain.load(), !key.isEmpty else {
            throw SarvamError(message: "No Sarvam API key set. Open Settings (⚙️) and paste your key.")
        }

        var request = URLRequest(url: URL(string: "\(baseURL)/v2/chat/completions")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 90
        request.setValue(key, forHTTPHeaderField: "api-subscription-key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var body: [String: Any] = [
            "model": "sarvam-105b",
            "messages": messages.map { ["role": $0.role, "content": $0.content] },
            "temperature": temperature,
            "max_tokens": maxTokens,
            "reasoning_effort": "low"
        ]
        if jsonMode {
            body["response_format"] = ["type": "json_object"]
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw SarvamError(message: "Unexpected network response.")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw SarvamError(message: Self.friendlyError(status: http.statusCode, data: data, context: "Chat"))
        }

        struct ChatResponse: Decodable {
            struct Choice: Decodable {
                struct Message: Decodable { let content: String? }
                let message: Message
            }
            let choices: [Choice]
        }
        let decoded = try JSONDecoder().decode(ChatResponse.self, from: data)
        guard let content = decoded.choices.first?.message.content?.trimmingCharacters(in: .whitespacesAndNewlines),
              !content.isEmpty else {
            throw SarvamError(message: "Sarvam returned an empty response. Try again.")
        }
        return content
    }

    // MARK: - Speech to text

    func transcribe(audioURL: URL, languageCode: String) async throws -> (transcript: String, language: String?) {
        guard let key = Keychain.load(), !key.isEmpty else {
            throw SarvamError(message: "No Sarvam API key set. Open Settings (⚙️) and paste your key.")
        }

        let boundary = "Boundary-\(UUID().uuidString)"
        var request = URLRequest(url: URL(string: "\(baseURL)/speech-to-text")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 90
        request.setValue(key, forHTTPHeaderField: "api-subscription-key")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        let fileData = try Data(contentsOf: audioURL)
        var body = Data()

        func field(_ name: String, _ value: String) {
            body.append("--\(boundary)\r\n")
            body.append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n")
            body.append("\(value)\r\n")
        }
        field("model", "saaras:v4")
        field("language_code", languageCode) // "unknown" => auto-detect

        body.append("--\(boundary)\r\n")
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"audio.wav\"\r\n")
        body.append("Content-Type: audio/wav\r\n\r\n")
        body.append(fileData)
        body.append("\r\n--\(boundary)--\r\n")
        request.httpBody = body

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw SarvamError(message: "Unexpected network response.")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw SarvamError(message: Self.friendlyError(status: http.statusCode, data: data, context: "Speech-to-text"))
        }

        struct STTResponse: Decodable {
            let transcript: String?
            let language_code: String?
        }
        let decoded = try JSONDecoder().decode(STTResponse.self, from: data)
        guard let transcript = decoded.transcript else {
            throw SarvamError(message: "Could not transcribe that clip. Try again.")
        }
        return (transcript, decoded.language_code)
    }

    // MARK: - Errors

    private static func friendlyError(status: Int, data: Data, context: String) -> String {
        struct ErrorBody: Decodable {
            struct Detail: Decodable { let message: String? }
            let error: Detail?
        }
        let apiMessage = (try? JSONDecoder().decode(ErrorBody.self, from: data))?.error?.message

        switch status {
        case 401, 403:
            return "\(context) failed (\(status)): invalid or missing API key. Check Settings ⚙️."
        case 402:
            return "\(context) failed (\(status)): your Sarvam account is out of credits."
        case 429:
            return "\(context) failed (\(status)): rate limited. Wait a moment and retry."
        case 503:
            return "\(context) failed (\(status)): Sarvam is overloaded. Retry shortly."
        default:
            let snippet = apiMessage ?? String(data: data.prefix(240), encoding: .utf8) ?? "no details"
            return "\(context) failed (\(status)): \(snippet)"
        }
    }
}

private extension Data {
    mutating func append(_ string: String) {
        append(Data(string.utf8))
    }
}

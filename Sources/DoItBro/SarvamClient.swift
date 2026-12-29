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
/// - Document AI:    POST /doc-ai/v1/job/parse  (model: sarvam-vision — reads
///   PDFs incl. scans & handwriting, returns Markdown; async job: submit →
///   poll status → fetch results)
/// - Decisions:      POST /v2/systemone  (model: sarvam-prism — calibrated
///   yes/no probabilities, used for task classification)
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
                let finish_reason: String?
            }
            let choices: [Choice]
        }
        let decoded = try JSONDecoder().decode(ChatResponse.self, from: data)
        guard let choice = decoded.choices.first else {
            throw SarvamError(message: "Sarvam returned no choices. Try again.")
        }
        let content = choice.message.content?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !content.isEmpty { return content }

        // Empty content — often the reasoning model burning its token budget
        // before writing (finish_reason "length") or a transient glitch.
        // One automatic retry with more headroom.
        if maxTokens < 8192 {
            let bumped = choice.finish_reason == "length"
                ? min(maxTokens * 3, 8192)
                : maxTokens
            return try await chat(messages: messages,
                                  temperature: temperature,
                                  jsonMode: jsonMode,
                                  maxTokens: bumped)
        }
        throw SarvamError(message: "Sarvam returned an empty response (finish: \(choice.finish_reason ?? "unknown")). Try again.")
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

    // MARK: - Document AI (Parse — sarvam-vision)

    /// Reads a document (PDF — digital, scanned or handwritten) and returns
    /// its text as Markdown. Runs an async job on Sarvam Document AI and
    /// reports progress through `onProgress` ("reading page 2/5…").
    func parseDocument(fileURL: URL,
                       languageCode: String = "en-IN",
                       onProgress: @escaping (String) -> Void = { _ in }) async throws -> String {
        guard let key = Keychain.load(), !key.isEmpty else {
            throw SarvamError(message: "No Sarvam API key set. Open Settings (⚙️) and paste your key.")
        }

        // 1. Submit the parse job (multipart)
        let boundary = "Boundary-\(UUID().uuidString)"
        var request = URLRequest(url: URL(string: "\(baseURL)/doc-ai/v1/job/parse")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue(key, forHTTPHeaderField: "api-subscription-key")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        let fileData = try Data(contentsOf: fileURL)
        let mime = fileURL.pathExtension.lowercased() == "pdf" ? "application/pdf" : "application/octet-stream"
        var body = Data()
        func field(_ name: String, _ value: String) {
            body.append("--\(boundary)\r\n")
            body.append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n")
            body.append("\(value)\r\n")
        }
        field("language", languageCode)
        field("output_format", "md") // note: "markdown" returns 400, "md" is correct
        body.append("--\(boundary)\r\n")
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"\(fileURL.lastPathComponent)\"\r\n")
        body.append("Content-Type: \(mime)\r\n\r\n")
        body.append(fileData)
        body.append("\r\n--\(boundary)--\r\n")
        request.httpBody = body

        let (submitData, submitResponse) = try await session.data(for: request)
        guard let submitHTTP = submitResponse as? HTTPURLResponse else {
            throw SarvamError(message: "Unexpected network response.")
        }
        guard (200..<300).contains(submitHTTP.statusCode) else {
            throw SarvamError(message: Self.friendlyError(status: submitHTTP.statusCode, data: submitData, context: "Document AI"))
        }
        struct SubmitResponse: Decodable { let job_id: String? }
        guard let jobID = (try? JSONDecoder().decode(SubmitResponse.self, from: submitData))?.job_id, !jobID.isEmpty else {
            throw SarvamError(message: "Document AI did not accept the file. Try a different one.")
        }

        // 2. Poll status until a terminal state (or ~3 min timeout)
        let deadline = Date().addingTimeInterval(180)
        var statusText = "pending"
        while true {
            try Task.checkCancellation()
            if Date() > deadline {
                throw SarvamError(message: "Reading the document took too long. Try a smaller file.")
            }
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            var statusRequest = URLRequest(url: URL(string: "\(baseURL)/doc-ai/v1/job/\(jobID)/status")!)
            statusRequest.timeoutInterval = 30
            statusRequest.setValue(key, forHTTPHeaderField: "api-subscription-key")
            guard let (sData, sResponse) = try? await session.data(for: statusRequest),
                  let http = sResponse as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  let st = try? JSONDecoder().decode(JobStatus.self, from: sData),
                  let s = st.status else { continue }
            statusText = s
            if let usage = st.usage, let total = usage.pages_total, total > 0 {
                let done = usage.pages_processed ?? 0
                onProgress("reading page \(max(done, 1))/\(total)…")
            } else {
                onProgress("reading your document…")
            }
            if ["completed", "partially_completed", "failed", "rejected"].contains(s) { break }
        }
        guard statusText == "completed" || statusText == "partially_completed" else {
            throw SarvamError(message: "Bro couldn't read that document (\(statusText)). Try a clearer copy.")
        }

        // 3. Fetch results. The endpoint can answer with plain Markdown,
        //    structured JSON blocks, or a ZIP — handle all three tolerantly.
        var resultsRequest = URLRequest(url: URL(string: "\(baseURL)/doc-ai/v1/job/\(jobID)/results?format=md")!)
        resultsRequest.timeoutInterval = 60
        resultsRequest.setValue(key, forHTTPHeaderField: "api-subscription-key")
        let (rData, rResponse) = try await session.data(for: resultsRequest)
        guard let rHTTP = rResponse as? HTTPURLResponse, (200..<300).contains(rHTTP.statusCode) else {
            throw SarvamError(message: Self.friendlyError(status: (rResponse as? HTTPURLResponse)?.statusCode ?? 0, data: rData, context: "Document AI"))
        }
        return try Self.textFromResults(rData)
    }

    private struct JobStatus: Decodable {
        let status: String?
        let usage: Usage?
        struct Usage: Decodable {
            let pages_processed: Int?
            let pages_total: Int?
        }
    }

    /// Tolerant results decoder: plain text / JSON text blocks / ZIP.
    private static func textFromResults(_ data: Data) throws -> String {
        // ZIP? Starts with the "PK" magic bytes.
        if data.prefix(2) == Data([0x50, 0x4B]) {
            return try extractTextFromZip(data)
        }
        // JSON blocks? { documents: [ { pages: [ { blocks: [ { text: ... } ] } ] } ] }
        if let obj = try? JSONSerialization.jsonObject(with: data) {
            var texts: [String] = []
            func walk(_ any: Any) {
                if let dict = any as? [String: Any] {
                    if let t = dict["text"] as? String, !t.isEmpty { texts.append(t) }
                    for (_, v) in dict.sorted(by: { "\($0.key)" < "\($1.key)" }) { walk(v) }
                } else if let arr = any as? [Any] {
                    for v in arr { walk(v) }
                }
            }
            walk(obj)
            let joined = texts.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !joined.isEmpty { return joined }
        }
        // Plain Markdown / text
        if let s = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
            return s
        }
        throw SarvamError(message: "Bro read the document but couldn't make sense of it. Try another file.")
    }

    /// Unzips the results archive using the system `ditto` tool (not a
    /// third-party dependency) and returns the first Markdown/HTML file.
    private static func extractTextFromZip(_ zipData: Data) throws -> String {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory.appendingPathComponent("doitbro-doc-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmp) }
        let zipURL = tmp.appendingPathComponent("results.zip")
        try zipData.write(to: zipURL)
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        proc.arguments = ["-x", "-k", zipURL.path, tmp.path]
        try proc.run()
        proc.waitUntilExit()
        guard proc.terminationStatus == 0 else {
            throw SarvamError(message: "Bro read the document but the results came back garbled. Try again.")
        }
        let files = (try? fm.subpathsOfDirectory(atPath: tmp.path)) ?? []
        let name = files.first { $0.hasSuffix(".md") }
            ?? files.first { $0.hasSuffix(".html") }
            ?? files.first { $0.hasSuffix(".txt") }
        guard let name,
              let s = try? String(contentsOf: tmp.appendingPathComponent(name), encoding: .utf8),
              !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw SarvamError(message: "Bro read the document but found no readable text in it.")
        }
        return s
    }

    // MARK: - Decisions API (sarvam-prism)

    /// Asks sarvam-prism one calibrated yes/no question about a state and
    /// returns the probability of "yes" (0...1). No text generation, nothing
    /// to parse — ideal for classifications like "is this task AI-doable?".
    func decideYesNo(state: String,
                     instruction: String,
                     trueCriteria: String,
                     falseCriteria: String) async throws -> Double {
        guard let key = Keychain.load(), !key.isEmpty else {
            throw SarvamError(message: "No Sarvam API key set. Open Settings (⚙️) and paste your key.")
        }

        var request = URLRequest(url: URL(string: "\(baseURL)/v2/systemone")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue(key, forHTTPHeaderField: "api-subscription-key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = [
            "model": "sarvam-prism",
            "state": state,
            "questions": [
                "q": [
                    "type": "noul",
                    "instructions": instruction,
                    "criteria": ["true": trueCriteria, "false": falseCriteria]
                ]
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw SarvamError(message: "Unexpected network response.")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw SarvamError(message: Self.friendlyError(status: http.statusCode, data: data, context: "Decisions"))
        }

        struct DecideResponse: Decodable {
            struct Answer: Decodable { let noul: Double? }
            let answers: [String: Answer]?
        }
        let decoded = try JSONDecoder().decode(DecideResponse.self, from: data)
        guard let probability = decoded.answers?["q"]?.noul else {
            throw SarvamError(message: "Decisions API returned no answer.")
        }
        return probability
    }

    // MARK: - Text to speech (Bulbul — reads results & drafts aloud)

    /// bulbul:v3 over v4-flash on purpose: v3's plain named speakers are
    /// language-neutral (one voice works for all 11 codes), while v4-flash
    /// personas are locked to one language/style — its default is an "ads"
    /// persona, wrong fit for reading documents in 10 Indic languages.
    /// Swap these two constants if a persona voice is ever wanted.
    private static let ttsModel = "bulbul:v3"
    private static let ttsSpeaker = "shubh"

    /// Sarvam TTS caps one request at 2,500 characters — stay under it.
    private static let ttsMaxChars = 2_200

    /// Synthesizes speech for `text` (Markdown summaries and email drafts
    /// are both fine — markdown noise is stripped first) as a pipelined
    /// chunk stream: chunk 1 is requested first and yielded the moment it
    /// lands (playback starts after ONE request, not after all of them),
    /// while the remaining chunks are synthesized in parallel behind it
    /// and yielded in text order. A failed later chunk is skipped — the
    /// read continues with what exists; a failed first chunk ends the
    /// stream with the error.
    func speakStream(text: String, languageCode: String) -> AsyncThrowingStream<Data, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let chunks = Self.speechChunks(from: text, maxChars: Self.ttsMaxChars)
                    guard !chunks.isEmpty else {
                        throw SarvamError(message: "Nothing to read out loud.")
                    }
                    let session = self.session
                    let base = self.baseURL
                    let language = languageCode
                    let first = try await Self.ttsRequest(session: session, baseURL: base,
                                                          text: chunks[0], languageCode: language)
                    for d in first where !d.isEmpty { continuation.yield(d) }
                    guard chunks.count > 1 else {
                        continuation.finish()
                        return
                    }
                    // Remaining chunks in parallel, yielded in text order.
                    var rest: [(Int, [Data])] = []
                    rest.reserveCapacity(chunks.count - 1)
                    await withTaskGroup(of: (Int, [Data]).self) { group in
                        for index in chunks.indices.dropFirst() {
                            let chunk = chunks[index]
                            group.addTask {
                                let datas = (try? await Self.ttsRequest(session: session, baseURL: base,
                                                                        text: chunk, languageCode: language)) ?? []
                                return (index, datas)
                            }
                        }
                        for await pair in group { rest.append(pair) }
                    }
                    for (_, datas) in rest.sorted(by: { $0.0 < $1.0 }) {
                        for d in datas where !d.isEmpty { continuation.yield(d) }
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()          // stopped on purpose — not an error
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// One POST /text-to-speech for a single (≤ ttsMaxChars) chunk;
    /// returns the decoded WAV audio data.
    private static func ttsRequest(session: URLSession, baseURL: String,
                                   text: String, languageCode: String) async throws -> [Data] {
        guard let key = Keychain.load(), !key.isEmpty else {
            throw SarvamError(message: "No Sarvam API key set. Open Settings (⚙️) and paste your key.")
        }
        var request = URLRequest(url: URL(string: "\(baseURL)/text-to-speech")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 90
        request.setValue(key, forHTTPHeaderField: "api-subscription-key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = [
            "text": text,
            "language_code": languageCode,
            "speaker": Self.ttsSpeaker,
            "model": Self.ttsModel,
            "enable_preprocessing": true // numbers & dates spoken properly
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw SarvamError(message: "Unexpected network response.")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw SarvamError(message: Self.friendlyError(status: http.statusCode, data: data, context: "Text to speech"))
        }
        struct TTSResponse: Decodable { let audios: [String]? }
        let decoded = try JSONDecoder().decode(TTSResponse.self, from: data)
        return (decoded.audios ?? []).compactMap { b64 -> Data? in
            guard let d = Data(base64Encoded: b64), !d.isEmpty else { return nil }
            return d
        }
    }

    /// Markdown → speakable plain text. Bulbul must never read "##" or
    /// asterisks aloud: headings/bullets/quotes/bold are stripped, list
    /// items survive as plain sentences.
    static func speakableText(_ markdown: String) -> String {
        var lines: [String] = []
        for rawLine in markdown.components(separatedBy: "\n") {
            var l = rawLine.trimmingCharacters(in: .whitespaces)
            guard !l.isEmpty else { continue }
            if l == "---" { continue }
            while l.hasPrefix("#") { l = String(l.dropFirst()).trimmingCharacters(in: .whitespaces) }
            if l.hasPrefix("- ") || l.hasPrefix("* ") {
                l = String(l.dropFirst(2))
            } else if l.hasPrefix("> ") {
                l = String(l.dropFirst(2))
            }
            l = l.replacingOccurrences(of: "**", with: "")
            l = l.replacingOccurrences(of: "__", with: "")
            l = l.replacingOccurrences(of: "`", with: "")
            l = l.trimmingCharacters(in: .whitespaces)
            if !l.isEmpty { lines.append(l) }
        }
        return lines.joined(separator: "\n")
    }

    /// Splits speakable text into TTS-sized chunks: paragraph-first, then
    /// sentence breaks, then a hard split — every chunk under `maxChars`.
    static func speechChunks(from markdown: String, maxChars: Int) -> [String] {
        let clean = speakableText(markdown)
        guard !clean.isEmpty else { return [] }
        var chunks: [String] = []
        var current = ""
        for paragraph in clean.components(separatedBy: "\n") {
            let p = paragraph.trimmingCharacters(in: .whitespaces)
            guard !p.isEmpty else { continue }
            for piece in splitLong(p, maxChars: maxChars) {
                if current.isEmpty {
                    current = piece
                } else if current.count + piece.count + 1 <= maxChars {
                    current += " " + piece
                } else {
                    chunks.append(current)
                    current = piece
                }
            }
        }
        if !current.isEmpty { chunks.append(current) }
        return chunks
    }

    /// Breaks one over-long paragraph at the last sentence (or word)
    /// boundary before the cap; hard-splits only when there is no boundary.
    private static func splitLong(_ text: String, maxChars: Int) -> [String] {
        guard text.count > maxChars else { return [text] }
        var out: [String] = []
        var rest = Substring(text)
        while rest.count > maxChars {
            let head = rest.prefix(maxChars)
            let cut = head.lastIndex(where: { ".!?".contains($0) }).map { head.index(after: $0) }
                ?? head.lastIndex(of: " ").map { head.index(after: $0) }
            let idx = cut ?? head.endIndex
            out.append(String(rest[..<idx]).trimmingCharacters(in: .whitespaces))
            rest = rest[idx...]
        }
        let tail = rest.trimmingCharacters(in: .whitespaces)
        if !tail.isEmpty { out.append(tail) }
        return out.filter { !$0.isEmpty }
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

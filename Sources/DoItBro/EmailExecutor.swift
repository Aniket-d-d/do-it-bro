import AppKit
import Foundation

/// The ✦ executor for email tasks ("email_draft").
///
/// Trust model (locked with the user):
/// - Bro DRAFTS the email; the human always presses Send, in their own mail
///   client. Nothing in this file ever sends.
/// - Delivery = copy · open in Mail (mailto:) · open Gmail (browser compose
///   URL). No OAuth, no tokens, no credentials — deliberately (Google's
///   restricted-scope verification is out of hackathon scope; revisit later).
/// - Reply support: an .eml file (plain-text MIME, readable locally) gives
///   bro the original's sender/date/subject/body; the reply's body gets the
///   classic "On <date>, <sender> wrote:" quote block prepended, and the
///   subject becomes "Re: <original subject>".
enum EmailExecutor {

    struct OriginalEmail {
        let from: String
        let date: String
        let subject: String
        let body: String
    }

    // MARK: - Context reading (used by the email flow + document summaries)

    /// Reads a context file. `.eml` files are parsed locally (headers + body,
    /// plus a ready-made quote block for replies); everything else goes
    /// through the existing document readers (PDF via Sarvam Vision, the
    /// rest read directly).
    static func readContext(from url: URL) async throws -> (text: String, quote: String?) {
        if url.pathExtension.lowercased() == "eml" {
            let email = try parseEMLFile(url)
            let text = "From: \(email.from)\nDate: \(email.date)\nSubject: \(email.subject)\n\n\(email.body)"
            let quotedLines = email.body.split(separator: "\n").prefix(15)
            let quote = "On \(email.date), \(email.from) wrote:\n"
                + quotedLines.map { "> " + String($0) }.joined(separator: "\n")
            return (text, quote)
        }
        return (try await DocumentExecutor.extractText(from: url), nil)
    }

    /// Plain-text view of an .eml file (also used by the document flow).
    static func textFromEML(_ url: URL) throws -> String {
        let email = try parseEMLFile(url)
        return "From: \(email.from)\nDate: \(email.date)\nSubject: \(email.subject)\n\n\(email.body)"
    }

    // MARK: - .eml parsing (local, minimal but real)

    private static func parseEMLFile(_ url: URL) throws -> OriginalEmail {
        let data = try Data(contentsOf: url)
        guard let raw = String(data: data, encoding: .utf8)
                ?? String(data: data, encoding: .isoLatin1) else {
            throw SarvamError(message: "Couldn't read that .eml file as text.")
        }
        return parseEML(raw)
    }

    /// Minimal RFC-822-ish reader: unfolded headers, first text/plain part of
    /// a multipart body, base64 and quoted-printable transfer encodings.
    /// Good enough for saved mails — this is not a full MIME library.
    static func parseEML(_ raw: String) -> OriginalEmail {
        let normalized = raw.replacingOccurrences(of: "\r\n", with: "\n")
        guard let split = normalized.range(of: "\n\n") else {
            return OriginalEmail(from: "", date: "", subject: "", body: normalized)
        }
        let headerBlock = String(normalized[..<split.lowerBound])
        var body = String(normalized[split.upperBound...])

        var headers: [String: String] = [:]
        var currentKey = ""
        for line in headerBlock.split(separator: "\n") {
            if line.hasPrefix(" ") || line.hasPrefix("\t") {
                // folded header continuation
                if let key = headers.keys.first(where: { $0 == currentKey }) {
                    headers[key]? += " " + line.trimmingCharacters(in: .whitespaces)
                }
            } else if let colon = line.firstIndex(of: ":") {
                currentKey = String(line[..<colon]).lowercased()
                headers[currentKey] = String(line[line.index(after: colon)...])
                    .trimmingCharacters(in: .whitespaces)
            }
        }

        let contentType = headers["content-type"] ?? ""
        let transferEncoding = (headers["content-transfer-encoding"] ?? "").lowercased()

        if let boundary = headerBoundary(from: contentType) {
            // prefer the first text/plain part of the multipart body
            let parts = body.components(separatedBy: "--" + boundary)
            for part in parts where part.lowercased().contains("text/plain") {
                guard let partSplit = part.range(of: "\n\n") else { continue }
                let partHeaders = String(part[..<partSplit.lowerBound]).lowercased()
                var partBody = String(part[partSplit.upperBound...])
                if partHeaders.contains("base64") {
                    partBody = decodeBase64Body(partBody) ?? partBody
                } else if partHeaders.contains("quoted-printable") {
                    partBody = decodeQuotedPrintable(partBody)
                }
                body = partBody
                break
            }
        } else if transferEncoding.contains("base64") {
            body = decodeBase64Body(body) ?? body
        } else if transferEncoding.contains("quoted-printable") {
            body = decodeQuotedPrintable(body)
        }

        return OriginalEmail(from: headers["from"] ?? "",
                             date: headers["date"] ?? "",
                             subject: headers["subject"] ?? "",
                             body: body.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private static func headerBoundary(from contentType: String) -> String? {
        guard let range = contentType.range(of: "boundary=") else { return nil }
        var boundary = String(contentType[range.upperBound...]).trimmingCharacters(in: .whitespaces)
        if boundary.hasPrefix("\"") {
            boundary = String(boundary.dropFirst().prefix { $0 != "\"" })
        } else {
            boundary = String(boundary.prefix { $0 != ";" && $0 != " " })
        }
        return boundary.isEmpty ? nil : boundary
    }

    private static func decodeBase64Body(_ body: String) -> String? {
        let clean = body.replacingOccurrences(of: "\n", with: "")
        guard let data = Data(base64Encoded: clean) else { return nil }
        return String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .isoLatin1)
    }

    /// Quoted-printable: `=XX` hex escapes and `=\n` soft line breaks.
    private static func decodeQuotedPrintable(_ input: String) -> String {
        let cleaned = input
            .replacingOccurrences(of: "=\r\n", with: "")
            .replacingOccurrences(of: "=\n", with: "")
        var data = Data()
        var i = cleaned.startIndex
        while i < cleaned.endIndex {
            let c = cleaned[i]
            if c == "=" {
                let i1 = cleaned.index(after: i)
                if i1 < cleaned.endIndex,
                   let i2 = cleaned.index(i1, offsetBy: 1, limitedBy: cleaned.endIndex),
                   i2 < cleaned.endIndex,
                   let h1 = cleaned[i1].hexDigitValue,
                   let h2 = cleaned[i2].hexDigitValue {
                    data.append(UInt8(h1 * 16 + h2))
                    i = cleaned.index(after: i2)
                    continue
                }
                data.append(contentsOf: "=".utf8)
            } else {
                data.append(contentsOf: String(c).utf8)
            }
            i = cleaned.index(after: i)
        }
        return String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .isoLatin1)
            ?? cleaned
    }

    // MARK: - Handover (bro opens the draft; the human sends)

    /// Opens the default mail app's compose window pre-filled.
    static func openMail(to: String, subject: String, body: String) -> Bool {
        var comps = URLComponents()
        comps.scheme = "mailto"
        comps.path = to.trimmingCharacters(in: .whitespaces)
        var items: [URLQueryItem] = []
        if !subject.isEmpty { items.append(URLQueryItem(name: "subject", value: subject)) }
        if !body.isEmpty { items.append(URLQueryItem(name: "body", value: body)) }
        if !items.isEmpty { comps.queryItems = items }
        guard let url = comps.url else { return false }
        return NSWorkspace.shared.open(url)
    }

    /// Opens Gmail's browser compose pre-filled (no login inside bro — the
    /// user is already logged in in their browser). URL length caps around
    /// 2000 chars; the copy button covers longer drafts.
    static func openGmail(to: String, subject: String, body: String) -> Bool {
        guard var comps = URLComponents(string: "https://mail.google.com/mail/") else { return false }
        comps.queryItems = [
            URLQueryItem(name: "view", value: "cm"),
            URLQueryItem(name: "fs", value: "1"),
            URLQueryItem(name: "to", value: to),
            URLQueryItem(name: "su", value: subject),
            URLQueryItem(name: "body", value: body)
        ]
        guard let url = comps.url else { return false }
        return NSWorkspace.shared.open(url)
    }
}

import AppKit
import Foundation

/// The ✦ executor for document tasks ("document_summary"):
/// extract the document's text, then let sarvam-105b summarize it.
/// - PDF (digital, scanned, handwritten) → Sarvam Document AI (sarvam-vision)
/// - TXT / MD / CSV → read locally (already text — instant, free)
/// - RTF → built-in NSAttributedString reader
enum DocumentExecutor {
    static let supportedExtensions: Set<String> = ["pdf", "txt", "md", "csv", "rtf", "eml"]

    static func isSupported(_ url: URL) -> Bool {
        supportedExtensions.contains(url.pathExtension.lowercased())
    }

    /// What the ✦ will do — shown in the preview BEFORE running (approval-first).
    static func plan(for fileURLs: [URL]) -> String {
        let anyPDF = fileURLs.contains { $0.pathExtension.lowercased() == "pdf" }
        let how = anyPDF
            ? "Sarvam Vision reads the PDFs (even scans & handwriting), the rest are read directly"
            : "read directly"
        let names: String
        if fileURLs.count == 1 {
            names = "\(fileURLs[0].lastPathComponent)"
        } else if fileURLs.count <= 3 {
            names = fileURLs.map { $0.lastPathComponent }.joined(separator: ", ")
        } else {
            names = fileURLs.prefix(3).map { $0.lastPathComponent }.joined(separator: ", ")
                + " +\(fileURLs.count - 3) more"
        }
        let what = fileURLs.count == 1 ? "summarize “\(names)”" : "summarize \(fileURLs.count) documents (\(names))"
        return "\(what) → key points + action items (\(how))"
    }

    /// Full run: extract text from every document → one combined summary.
    /// A file that fails to read is noted in the output instead of aborting
    /// the whole run — as long as at least one file succeeds.
    static func run(task: TaskItem,
                    fileURLs: [URL],
                    onProgress: @escaping (String) -> Void = { _ in }) async throws -> String {
        guard !fileURLs.isEmpty else {
            throw SarvamError(message: "Pick at least one file first.")
        }
        if let bad = fileURLs.first(where: { !isSupported($0) }) {
            throw SarvamError(message: "\(bad.lastPathComponent) isn't supported yet (PDF, TXT, MD, CSV, RTF).")
        }

        var parts: [String] = []
        var failures: [String] = []
        for (i, url) in fileURLs.enumerated() {
            onProgress("reading file \(i + 1)/\(fileURLs.count): \(url.lastPathComponent)…")
            do {
                let text = try await extractText(from: url, onProgress: onProgress)
                if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    failures.append("\(url.lastPathComponent) (no readable text)")
                } else {
                    // keep each document's share of the prompt bounded
                    let capped = text.count > 15_000
                        ? String(text.prefix(15_000)) + "\n[truncated]"
                        : text
                    parts.append("## Document \(i + 1): \(url.lastPathComponent)\n\n\(capped)")
                }
            } catch {
                failures.append("\(url.lastPathComponent) (\(error.localizedDescription))")
            }
        }
        guard !parts.isEmpty else {
            throw SarvamError(message: "Bro couldn't read any of those files. "
                + failures.joined(separator: "; "))
        }

        onProgress("thinking about it… ✦")
        let names = fileURLs.map { $0.lastPathComponent }
        var combined = parts.joined(separator: "\n\n---\n\n")
        if !failures.isEmpty {
            combined += "\n\n(Note: bro couldn't read — " + failures.joined(separator: "; ") + " — mention this if it matters.)"
        }
        // tell the model WHY we're reading: task title + dictated note
        let context = task.note.isEmpty
            ? task.title
            : "\(task.title). \(task.note)"
        return try await TaskParser.summarizeDocuments(fileNames: names, text: combined, taskContext: context)
    }

    // MARK: - Extraction

    static func extractText(from url: URL,
                            onProgress: @escaping (String) -> Void = { _ in }) async throws -> String {
        switch url.pathExtension.lowercased() {
        case "pdf":
            return try await SarvamClient.shared.parseDocument(fileURL: url, onProgress: onProgress)
        case "rtf":
            return try readRTF(url)
        case "eml":
            return try EmailExecutor.textFromEML(url)
        default: // txt, md, csv — plain text, read directly
            let data = try Data(contentsOf: url)
            guard let s = String(data: data, encoding: .utf8)
                    ?? String(data: data, encoding: .isoLatin1) else {
                throw SarvamError(message: "Couldn't read that file as text.")
            }
            return s
        }
    }

    private static func readRTF(_ url: URL) throws -> String {
        guard let attr = try? NSAttributedString(
            url: url,
            options: [.documentType: NSAttributedString.DocumentType.rtf],
            documentAttributes: nil) else {
            throw SarvamError(message: "Couldn't read that RTF file.")
        }
        return attr.string
    }
}

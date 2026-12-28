import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The ✦ "bro's got this" flow — approval-first, in three phases:
///   preview  → what bro WILL do + which file (pick it if not obvious)
///   working  → live progress (reading page 2/5… / thinking…)
///   result   → full preview; nothing is applied until you Copy / Save / Discard
/// Saving writes into ~/Documents/do-it-bro/<today's date>/ and marks the task done.
struct RunView: View {
    @EnvironmentObject private var store: TaskStore

    let task: TaskItem
    /// The specific subtask being run — nil when running the whole task.
    var subtask: Subtask? = nil
    var onClose: () -> Void
    var onCelebrate: () -> Void

    private enum Phase: Equatable {
        case preview, working, result
    }

    @State private var phase: Phase = .preview
    @State private var fileURLs: [URL] = []
    @State private var progressLine = ""
    @State private var resultText = ""
    @State private var errorText: String?
    @State private var savedAt: URL?
    @State private var busyPulse = false

    // 🔊 read the result aloud (Bulbul)
    @StateObject private var speaker = SpeechPlayer()
    @State private var speechState: SpeechState = .idle
    @AppStorage("speechLanguageCode") private var speechLanguageCode = "en-IN"

    private enum SpeechState { case idle, loading, playing }

    var body: some View {
        ZStack {
            DepthBackground()

            VStack(spacing: 14) {
                header
                switch phase {
                case .preview: previewStage
                case .working: workingStage
                case .result:  resultStage
                }
                if let errorText {
                    Text(errorText)
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.accentSoft)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 8)
                }
            }
            .padding(16)
        }
        .onAppear { busyPulse = true }
        .onDisappear { speaker.stop() }
        .onReceive(speaker.$isPlaying) { playing in
            if !playing, speechState == .playing { speechState = .idle }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                (Text("bro's got ").foregroundStyle(Palette.text)
                 + Text("this").foregroundStyle(Palette.accentSoft))
                    .font(.system(size: 16, weight: .heavy))
                Text("nothing happens without your OK")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Palette.faint)
            }
            Spacer()
            Button {
                onClose()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.textDim)
                    .frame(width: 30, height: 30)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Palette.card))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Palette.edge, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(phase == .working)
            .opacity(phase == .working ? 0.4 : 1)
            .help(phase == .working ? "working…" : "close")
        }
    }

    // MARK: - Preview (approval-first)

    private var previewStage: some View {
        VStack(spacing: 12) {
            // the task (and which step, when running a subtask)
            VStack(alignment: .leading, spacing: 6) {
                Text(subtask == nil ? "THE TASK" : "THE STEP")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Palette.faint)
                if let subtask {
                    Text(task.title)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Palette.faint)
                        .lineLimit(1)
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "sparkle")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Palette.accentSoft)
                        Text(subtask.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    Text(task.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(Palette.card))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.stroke, lineWidth: 1))

            // what bro will do
            VStack(alignment: .leading, spacing: 8) {
                Text("BRO WILL")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Palette.faint)
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "sparkle")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.accentSoft)
                        .padding(.top, 2)
                    Text(fileURLs.isEmpty
                         ? "summarize document(s) → key points + action items"
                         : DocumentExecutor.plan(for: fileURLs))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Palette.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                fileChip
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(Palette.card))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.stroke, lineWidth: 1))

            Spacer()

            HStack {
                Button {
                    onClose()
                } label: {
                    Text("not now")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.textDim)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(Palette.card))
                        .overlay(Capsule().stroke(Palette.edge, lineWidth: 1))
                }
                .buttonStyle(.plain)

                Spacer()

                Button(action: startRun) {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkle")
                        Text("go bro")
                    }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(fileURLs.isEmpty ? Palette.faint : Palette.onAccent)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(fileURLs.isEmpty ? Palette.chip : Palette.accent))
                }
                .buttonStyle(.plain)
                .disabled(fileURLs.isEmpty)
                .help(fileURLs.isEmpty ? "pick file(s) first" : "run it")
            }
        }
    }

    private var fileChip: some View {
        Button {
            pickFile()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: fileURLs.isEmpty ? "doc.badge.plus"
                                    : (fileURLs.count > 1 ? "doc.on.doc.fill" : "doc.fill"))
                    .font(.system(size: 10))
                    .foregroundStyle(fileURLs.isEmpty ? Palette.blueSoft : Palette.accentSoft)
                Text(fileURLs.isEmpty ? "choose file(s)… (PDF · TXT · MD · CSV · RTF · EML)"
                                      : fileLabel)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(fileURLs.isEmpty ? Palette.blueSoft : Palette.text)
                    .lineLimit(1)
                if !fileURLs.isEmpty {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Palette.faint)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 8).fill(Palette.deep))
            .overlay(RoundedRectangle(cornerRadius: 8)
                .stroke(fileURLs.isEmpty ? Palette.blue.opacity(0.5) : Palette.edge, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("pick one or more documents")
    }

    private var fileLabel: String {
        if fileURLs.count == 1 { return fileURLs[0].lastPathComponent }
        if fileURLs.count <= 3 {
            return "\(fileURLs.count) files: " + fileURLs.map { $0.lastPathComponent }.joined(separator: ", ")
        }
        return "\(fileURLs.count) files: " + fileURLs.prefix(3).map { $0.lastPathComponent }.joined(separator: ", ")
            + " +\(fileURLs.count - 3) more"
    }

    // MARK: - Working

    private var workingStage: some View {
        VStack(spacing: 14) {
            Image(systemName: "sparkles")
                .font(.system(size: 34))
                .foregroundStyle(Palette.accent)
                .scaleEffect(busyPulse ? 1.15 : 0.9)
                .opacity(busyPulse ? 1 : 0.55)
                .animation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true),
                           value: busyPulse)
            Text(progressLine.isEmpty ? "working on it…" : progressLine)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Palette.textDim)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Result (nothing applied without approval)

    private var resultStage: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 5) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.blueSoft)
                Text("done reading it ✦")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Palette.text)
                Spacer()
                speechButton
            }

            ScrollView {
                Text(resultText)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 12).fill(Palette.card))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.edge, lineWidth: 1))

            if let savedAt {
                Text("saved to \(savedAt.path.replacingOccurrences(of: NSHomeDirectory() + "/", with: "~/"))")
                    .font(.system(size: 9))
                    .foregroundStyle(Palette.faint)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            HStack(spacing: 8) {
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(resultText, forType: .string)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 10, weight: .semibold))
                        Text("copy")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(Palette.textDim)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Palette.card))
                    .overlay(Capsule().stroke(Palette.edge, lineWidth: 1))
                }
                .buttonStyle(.plain)

                Button {
                    discard()
                } label: {
                    Text("discard")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.textDim)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(Palette.card))
                        .overlay(Capsule().stroke(Palette.edge, lineWidth: 1))
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    saveAndDone()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "tray.and.arrow.down.fill")
                        Text("save & done ✦")
                    }
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Palette.onAccent)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Palette.accent))
                }
                .buttonStyle(.plain)
                .help("save to today's folder and mark the task done")
            }
        }
    }

    // MARK: - Actions

    private func pickFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true // one task, many documents
        var contentTypes: [UTType] = [.pdf, .plainText, .commaSeparatedText, .rtf]
        if let eml = UTType(filenameExtension: "eml") { contentTypes.append(eml) }
        panel.allowedContentTypes = contentTypes
        panel.message = "Pick the document(s) bro should read"
        panel.begin { response in
            guard response == .OK else { return }
            let picked = panel.urls
            guard !picked.isEmpty else { return }
            if let bad = picked.first(where: { !DocumentExecutor.isSupported($0) }) {
                errorText = "\(bad.lastPathComponent) isn't supported yet (PDF, TXT, MD, CSV, RTF)."
                return
            }
            errorText = nil
            fileURLs = picked
        }
    }

    private func startRun() {
        guard !fileURLs.isEmpty else { return }
        errorText = nil
        phase = .working
        progressLine = "opening \(fileURLs[0].lastPathComponent)…"
        let taskID = task.id
        let urls = fileURLs
        Task {
            do {
                let summary = try await DocumentExecutor.run(
                    task: task,
                    fileURLs: urls,
                    onProgress: { line in
                        Task { @MainActor in progressLine = line }
                    }
                )
                await MainActor.run {
                    guard store.task(with: taskID) != nil else { return }
                    resultText = summary
                    phase = .result
                }
            } catch {
                await MainActor.run {
                    errorText = error.localizedDescription
                    phase = .preview
                }
            }
        }
    }

    private func discard() {
        onClose() // nothing was applied — task stays exactly as it was
    }

    // MARK: - Read aloud (Bulbul)

    private var speechButton: some View {
        Button(action: toggleSpeech) {
            Image(systemName: speechState == .playing ? "stop.fill" : "speaker.wave.2.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(speechState == .playing ? Palette.accentSoft : Palette.blueSoft)
                .frame(width: 26, height: 26)
                .background(RoundedRectangle(cornerRadius: 7).fill(Palette.chip))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(Palette.edge, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(speechState == .loading)
        .opacity(speechState == .loading ? 0.4 : 1)
        .help(speechState == .playing ? "stop reading"
             : speechState == .loading ? "getting the voice…"
             : "hear it out loud ✦")
    }

    private func toggleSpeech() {
        switch speechState {
        case .idle:
            speechState = .loading
            errorText = nil
            let text = resultText
            let lang = speechLanguageCode
            Task {
                do {
                    let chunks = try await SarvamClient.shared.speak(text: text, languageCode: lang)
                    speechState = .playing
                    speaker.playOrStop(chunks)
                } catch {
                    speechState = .idle
                    errorText = error.localizedDescription
                }
            }
        case .loading:
            break
        case .playing:
            speaker.stop()
            speechState = .idle
        }
    }

    /// "Summarize the Q3 report.pdf!" → "summarize-the-q3-report"
    private func slugBase(_ title: String) -> String {
        let cleaned = title.lowercased().map { ($0.isLetter || $0.isNumber) ? $0 : Character("-") }
        let parts = String(cleaned).split(separator: "-")
        let short = parts.prefix(5).joined(separator: "-")
        return short.isEmpty ? "document" : short
    }

    private func saveAndDone() {
        savedAt = store.saveOutput(resultText, baseName: slugBase(task.title))
        if let subtask {
            store.setSubtaskDone(taskID: task.id, subtaskID: subtask.id, done: true)
        } else {
            store.setStatus(.done, for: task.id)
        }
        onCelebrate()
        Task {
            try? await Task.sleep(nanoseconds: 900_000_000)
            onClose()
        }
    }
}

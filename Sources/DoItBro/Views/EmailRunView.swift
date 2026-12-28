import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The ✦ flow for email tasks ("email_draft") — bro drafts, the human sends:
///   preview → optional recipient, tone chips, context file (the email
///             being replied to — .eml, or a resume/report as reference)
///   working → 105B writes subject + body
///   result  → editable To / Subject / Body + copy · open in Mail · open
///             Gmail. Pressing Send is ALWAYS the user's job.
struct EmailRunView: View {
    @EnvironmentObject private var store: TaskStore

    let task: TaskItem
    /// The specific step being run — nil when running the whole task.
    var subtask: Subtask? = nil
    var onClose: () -> Void
    var onCelebrate: () -> Void

    private enum Phase: Equatable { case preview, working, result }
    @State private var phase: Phase = .preview
    @State private var busy = false
    @State private var progressLine = ""
    @State private var errorText: String?

    private enum Tone: String, CaseIterable, Identifiable {
        case formal
        case friendly
        case short = "short & direct"
        var id: String { rawValue }
    }
    @State private var tone: Tone = .formal

    @State private var toInput = ""
    @State private var contextURL: URL?

    @State private var toField = ""
    @State private var subject = ""
    // NB: not "body" — that name is reserved for the View's body
    @State private var emailBody = ""

    // 🔊 proofread the draft by ear (Bulbul)
    @StateObject private var speaker = SpeechPlayer()
    @State private var speechState: SpeechState = .idle
    @AppStorage("speechLanguageCode") private var speechLanguageCode = "en-IN"

    private enum SpeechState { case idle, loading, playing }

    var body: some View {
        ZStack {
            DepthBackground()
            VStack(spacing: 12) {
                header
                switch phase {
                case .preview: ScrollView { previewStage }
                case .working: workingStage
                case .result:  ScrollView { resultStage }
                }
                if phase == .result { actionBar }
                if let err = errorText { errorCard(err) }
            }
            .padding(16)
        }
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
                Text("bro writes it — you send it. always.")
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
            .disabled(busy)
            .opacity(busy ? 0.4 : 1)
            .help(busy ? "working…" : "close")
        }
    }

    // MARK: - Preview

    private var previewStage: some View {
        VStack(spacing: 12) {
            taskCard

            VStack(alignment: .leading, spacing: 8) {
                Text("BRO WILL")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Palette.faint)
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "sparkle")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.accentSoft)
                        .padding(.top, 2)
                    Text("write the email (subject + body) → show it to you → open it in Mail or Gmail — YOU press send. bro never sends.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Palette.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                toInputField
                toneChips
                contextChip
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(Palette.card))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.stroke, lineWidth: 1))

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

                Button(action: startGenerate) {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkle")
                        Text("go bro")
                    }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Palette.onAccent)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Palette.accent))
                }
                .buttonStyle(.plain)
                .disabled(busy)
                .help("write the draft")
            }
        }
    }

    private var taskCard: some View {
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
    }

    private var toInputField: some View {
        TextField("to (optional) — name or address", text: $toInput)
            .textFieldStyle(.plain)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Palette.text)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 8).fill(Palette.deep))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Palette.edge, lineWidth: 1))
    }

    private var toneChips: some View {
        HStack(spacing: 6) {
            Text("TONE")
                .font(.system(size: 8, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(Palette.faint)
            ForEach(Tone.allCases) { t in
                Button {
                    tone = t
                } label: {
                    Text(t.rawValue)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(tone == t ? Palette.text : Palette.textDim)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 7)
                            .fill(tone == t ? Palette.blue : Palette.card))
                        .overlay(RoundedRectangle(cornerRadius: 7)
                            .stroke(tone == t ? Palette.blue : Palette.edge, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var contextChip: some View {
        Button(action: pickContext) {
            HStack(spacing: 6) {
                Image(systemName: contextURL == nil ? "doc.badge.plus" : "doc.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(contextURL == nil ? Palette.blueSoft : Palette.accentSoft)
                Text(contextURL == nil
                     ? "attach context (optional) — the email you're replying to (.eml), a resume…"
                     : contextURL!.lastPathComponent)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(contextURL == nil ? Palette.blueSoft : Palette.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if contextURL != nil {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Palette.faint)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 8).fill(Palette.deep))
            .overlay(RoundedRectangle(cornerRadius: 8)
                .stroke(contextURL == nil ? Palette.blue.opacity(0.5) : Palette.edge, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("pick one context file — .eml replies include a quote block")
    }

    // MARK: - Working

    private var workingStage: some View {
        VStack(spacing: 14) {
            Image(systemName: "sparkles")
                .font(.system(size: 34))
                .foregroundStyle(Palette.accent)
                .scaleEffect(busy ? 1.15 : 0.9)
                .opacity(busy ? 1 : 0.55)
                .animation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true),
                           value: busy)
            Text(progressLine.isEmpty ? "working on it…" : progressLine)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Palette.textDim)
        }
        .frame(maxWidth: .infinity, minHeight: 340)
    }

    // MARK: - Result (editable draft — the last word is yours)

    private var resultStage: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 5) {
                Image(systemName: "pencil.and.sparkles")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.blueSoft)
                Text("draft ready — edit anything ✦")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Palette.text)
                Spacer()
                speechButton
            }

            VStack(alignment: .leading, spacing: 8) {
                fieldLabel("TO")
                TextField("recipient", text: $toField)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.text)
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Palette.deep))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Palette.edge, lineWidth: 1))

                fieldLabel("SUBJECT")
                TextField("subject", text: $subject)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.text)
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Palette.deep))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Palette.edge, lineWidth: 1))

                fieldLabel("BODY")
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $emailBody)
                        .scrollContentBackground(.hidden)
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.text)
                        .frame(minHeight: 130, maxHeight: 240)
                        .padding(4)
                    if emailBody.isEmpty {
                        Text("email body…")
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.faint)
                            .padding(10)
                            .allowsHitTesting(false)
                    }
                }
                .background(RoundedRectangle(cornerRadius: 8).fill(Palette.deep))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Palette.edge, lineWidth: 1))
            }
        }
    }

    private func fieldLabel(_ label: String) -> some View {
        Text(label)
            .font(.system(size: 9, weight: .bold))
            .tracking(0.6)
            .foregroundStyle(Palette.faint)
    }

    // MARK: - Action bar (pinned — hand over the draft)

    private var actionBar: some View {
        HStack(spacing: 8) {
            Button {
                copyDraft()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "doc.on.doc")
                    Text("copy")
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.textDim)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(Palette.card))
                .overlay(Capsule().stroke(Palette.edge, lineWidth: 1))
            }
            .buttonStyle(.plain)

            Button {
                openInMail()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "envelope.fill")
                    Text("open in Mail")
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Palette.onAccent)
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .background(Capsule().fill(Palette.accent))
            }
            .buttonStyle(.plain)
            .disabled(busy)
            .help("opens your mail app pre-filled — you press send")

            Button {
                openInGmail()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "safari.fill")
                    Text("open Gmail")
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.textDim)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(Palette.card))
                .overlay(Capsule().stroke(Palette.edge, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(busy)
            .help("pre-filled Gmail compose in your browser (long drafts → copy)")

            Spacer()

            Button {
                onClose() // nothing was applied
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
        }
    }

    // MARK: - Error card

    private func errorCard(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.accentSoft)
                Text("bro hit a snag")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.5)
                    .textCase(.uppercase)
                    .foregroundStyle(Palette.accentSoft)
                Spacer()
            }
            Text(message)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Palette.accentSoft)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Palette.accentDeep))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Palette.accent.opacity(0.35), lineWidth: 1))
    }

    // MARK: - Actions

    private func pickContext() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        var contentTypes: [UTType] = [.pdf, .plainText, .commaSeparatedText, .rtf]
        if let eml = UTType(filenameExtension: "eml") { contentTypes.append(eml) }
        panel.allowedContentTypes = contentTypes
        panel.message = "Pick the email you're replying to (.eml) or reference material"
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            contextURL = url
            errorText = nil
        }
    }

    private func startGenerate() {
        guard !busy else { return }
        errorText = nil
        speaker.stop() // a fresh draft invalidates any read-aloud in progress
        speechState = .idle
        phase = .working
        progressLine = "reading the context…"
        busy = true
        let chosenTone = tone.rawValue
        let recipient = toInput.trimmingCharacters(in: .whitespaces)
        let userIntent = task.note.isEmpty ? task.title : "\(task.title). \(task.note)"
        let ctxURL = contextURL
        Task.detached {
            do {
                var contextText: String?
                var quote: String?
                if let url = ctxURL {
                    let ctx = try await EmailExecutor.readContext(from: url)
                    contextText = ctx.text
                    quote = ctx.quote
                }
                await MainActor.run { progressLine = "writing the draft… ✦" }
                let draft = try await TaskParser.draftEmail(
                    recipient: recipient,
                    tone: chosenTone,
                    context: contextText,
                    contextIsReply: quote != nil,
                    intent: userIntent)
                // immutable copies across the actor boundary (Swift 6 clean)
                let finalTo = draft.to.isEmpty ? recipient : draft.to
                let finalSubject = draft.subject
                let finalBody = quote != nil ? (quote! + "\n\n" + draft.body) : draft.body
                await MainActor.run {
                    busy = false
                    toField = finalTo
                    subject = finalSubject
                    emailBody = finalBody
                    phase = .result
                }
            } catch {
                await MainActor.run {
                    busy = false
                    errorText = error.localizedDescription
                    phase = .preview
                }
            }
        }
    }

    private func copyDraft() {
        let text = "To: \(toField)\nSubject: \(subject)\n\n\(emailBody)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        acceptDraft()
    }

    private func openInMail() {
        guard EmailExecutor.openMail(to: toField, subject: subject, body: emailBody) else {
            errorText = "No mail app is configured on this Mac — use copy instead."
            return
        }
        acceptDraft()
    }

    private func openInGmail() {
        guard EmailExecutor.openGmail(to: toField, subject: subject, body: emailBody) else {
            errorText = "Couldn't open the browser — use copy instead."
            return
        }
        acceptDraft()
    }

    // MARK: - Read aloud (Bulbul)

    /// Subject first, then the body — the way the recipient will meet it.
    private var speakableDraft: String {
        subject.isEmpty ? emailBody : "\(subject).\n\(emailBody)"
    }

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
             : "proofread by ear ✦")
    }

    private func toggleSpeech() {
        switch speechState {
        case .idle:
            speechState = .loading
            errorText = nil
            let text = speakableDraft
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

    /// Saving the draft + marking done happens on any accept action —
    /// the human already has the draft in hand at that point.
    private func acceptDraft() {
        let draftText = "To: \(toField)\nSubject: \(subject)\n\n\(emailBody)"
        _ = store.saveOutput(draftText, baseName: slug, suffix: "-draft")
        if let s = subtask {
            store.setSubtaskDone(taskID: task.id, subtaskID: s.id, done: true)
        } else {
            store.setStatus(.done, for: task.id)
        }
        onCelebrate()
        Task {
            try? await Task.sleep(nanoseconds: 900_000_000)
            onClose()
        }
    }

    /// "Write an email to my professor" → "write-an-email-to-my"
    private var slug: String {
        let cleaned = task.title.lowercased().map { ($0.isLetter || $0.isNumber) ? $0 : Character("-") }
        let parts = String(cleaned).split(separator: "-")
        let short = parts.prefix(5).joined(separator: "-")
        return short.isEmpty ? "email" : short
    }
}

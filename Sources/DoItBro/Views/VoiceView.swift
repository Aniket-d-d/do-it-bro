import SwiftUI

/// Push-to-talk flow:
///   idle → recording → transcribing (Saaras) → reviewing (edit transcript)
///   → parsing (sarvam-105b) → added (tasks land in the list).
struct VoiceView: View {
    @EnvironmentObject private var store: TaskStore

    var onClose: () -> Void
    /// Start listening immediately when the view appears (mic button / ggg hotkey).
    var autoStart: Bool = true

    @StateObject private var recorder = AudioRecorder()

    private enum Phase: Equatable {
        case idle, recording, transcribing, reviewing, parsing, added
    }

    @State private var phase: Phase = .idle
    @State private var transcript = ""
    @State private var detectedLanguage: String?
    @State private var addedCount = 0
    @State private var errorText: String?
    @State private var pulsing = false

    @AppStorage("speechLanguageCode") private var languageCode = "en-IN"

    private var language: SpeechLanguage { SpeechLanguage.by(code: languageCode) }

    var body: some View {
        VStack(spacing: 16) {
            header
            Spacer()
            switch phase {
            case .idle, .recording:
                micStage
            case .transcribing, .parsing:
                busyStage
            case .reviewing:
                reviewStage
            case .added:
                successStage
            }
            Spacer()
            if let errorText {
                Text(errorText)
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.danger)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 8)
            }
        }
        .padding(16)
        .onAppear {
            pulsing = true
            if autoStart && phase == .idle {
                toggleRecording() // skip the extra tap — start listening right away
            }
        }
        .onChange(of: recorder.elapsed) { _, seconds in
            if seconds >= 28 && recorder.isRecording {
                finishRecording()
            }
        }
        .onChange(of: phase) { _, newPhase in
            if newPhase == .added {
                Task {
                    try? await Task.sleep(nanoseconds: 1_400_000_000)
                    onClose()
                }
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Speak your tasks")
                    .font(.system(size: 15, weight: .bold))
                languageMenu
            }
            Spacer()
            Button {
                if recorder.isRecording { _ = recorder.stop() }
                onClose()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(Palette.ghost)
            }
            .buttonStyle(.plain)
        }
    }

    private var languageMenu: some View {
        Menu {
            ForEach(SpeechLanguage.all) { lang in
                Button {
                    languageCode = lang.code
                } label: {
                    if lang.code == languageCode {
                        Label(lang.displayName, systemImage: "checkmark")
                    } else {
                        Text(lang.displayName)
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(language.displayName)
                    .font(.system(size: 10, weight: .medium))
                Image(systemName: "chevron.down")
                    .font(.system(size: 8))
            }
            .foregroundStyle(Palette.accent)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    // MARK: - Mic stage

    private var micStage: some View {
        VStack(spacing: 16) {
            Button(action: toggleRecording) {
                ZStack {
                    if recorder.isRecording {
                        Circle()
                            .stroke(Palette.danger.opacity(0.7), lineWidth: 3)
                            .frame(width: 132, height: 132)
                            .scaleEffect(pulsing ? 1.15 : 0.92)
                            .opacity(pulsing ? 0.25 : 0.7)
                            .animation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true), value: pulsing)
                    }
                    Circle()
                        .fill(recorder.isRecording ? Palette.danger.opacity(0.18) : Palette.accent.opacity(0.15))
                        .frame(width: 132, height: 132)
                    Image(systemName: recorder.isRecording ? "stop.fill" : "mic.fill")
                        .font(.system(size: 42))
                        .foregroundStyle(recorder.isRecording ? Palette.danger : Palette.accent)
                }
                .frame(width: 140, height: 140)
            }
            .buttonStyle(.plain)

            Text(recorder.isRecording
                 ? String(format: "Listening… %.0fs / 30s", recorder.elapsed)
                 : "Tap and speak your tasks")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white)

            Text(recorder.isRecording
                 ? "Tap again when done — keep it under 30 seconds"
                 : "in \(language.displayName) · then review before adding")
                .font(.system(size: 11))
                .foregroundStyle(Palette.textDim)
        }
    }

    // MARK: - Busy stage

    private var busyStage: some View {
        VStack(spacing: 12) {
            ProgressView()
                .controlSize(.large)
                .tint(Palette.accent)
            Text(phase == .transcribing ? "Got it — writing it down…" : "Turning that into tasks…")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textDim)
        }
    }

    // MARK: - Review stage

    private var reviewStage: some View {
        VStack(spacing: 12) {
            if let detectedLanguage {
                Text("heard in \(detectedLanguage)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Palette.faint)
            }
            TextEditor(text: $transcript)
                .scrollContentBackground(.hidden)
                .font(.system(size: 13))
                .foregroundStyle(.white)
                .frame(minHeight: 110, maxHeight: 170)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 12).fill(Palette.card))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.stroke))
            HStack {
                Button("Re-record") {
                    transcript = ""
                    errorText = nil
                    phase = .idle
                }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.textDim)
                Spacer()
                Button(action: parseAndAdd) {
                    HStack(spacing: 5) {
                        Image(systemName: "plus.circle.fill")
                        Text("Add tasks")
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.onAccent)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Palette.accent))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Success stage

    private var successStage: some View {
        VStack(spacing: 12) {
            Mascot(size: 72)
            Text("Added \(addedCount) task\(addedCount == 1 ? "" : "s"), bro!")
                .font(.system(size: 16, weight: .semibold))
            Text("Now go do the first one 🫡")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textDim)
        }
    }

    // MARK: - Actions

    private func toggleRecording() {
        errorText = nil
        if recorder.isRecording {
            finishRecording()
        } else {
            Task {
                guard await recorder.requestPermission() else {
                    errorText = "Microphone access denied. Allow it in System Settings → Privacy & Security → Microphone."
                    return
                }
                do {
                    try recorder.start()
                    phase = .recording
                } catch {
                    errorText = error.localizedDescription
                }
            }
        }
    }

    private func finishRecording() {
        guard let url = recorder.stop() else {
            phase = .idle
            return
        }
        phase = .transcribing
        Task {
            defer { try? FileManager.default.removeItem(at: url) }
            do {
                let result = try await SarvamClient.shared.transcribe(
                    audioURL: url,
                    languageCode: languageCode
                )
                transcript = result.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
                detectedLanguage = result.language
                if transcript.isEmpty {
                    errorText = "Couldn't hear anything. Get a bit closer to the mic and try again."
                    phase = .idle
                } else {
                    phase = .reviewing
                }
            } catch {
                errorText = error.localizedDescription
                phase = .idle
            }
        }
    }

    private func parseAndAdd() {
        errorText = nil
        phase = .parsing
        Task {
            do {
                let items = try await TaskParser.extractTasks(fromTranscript: transcript)
                if items.isEmpty {
                    errorText = "No clear tasks found. Mention them one by one, e.g. \"email Rahul the report\"."
                    phase = .reviewing
                } else {
                    addedCount = items.count
                    store.add(items)
                    phase = .added
                }
            } catch {
                errorText = error.localizedDescription
                phase = .reviewing
            }
        }
    }
}

import SwiftUI

/// Push-to-talk flow:
///   idle → recording → transcribing (Saaras) → reviewing (edit transcript)
///   → parsing (sarvam-105b) → added (tasks land in the list).
/// Restyled to the mockup v0.4 design language: card tiles, edge strokes,
/// orange capsule CTA, friendly ✦ microcopy.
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
    @State private var busyPulse = false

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
                    .foregroundStyle(Palette.accentSoft)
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
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 8) {
                (Text("talk to ").foregroundStyle(Palette.text)
                 + Text("bro").foregroundStyle(Palette.accentSoft))
                    .font(.system(size: 16, weight: .heavy))
                languageChip
            }
            Spacer()
            Button {
                if recorder.isRecording { _ = recorder.stop() }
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
            .help("close")
        }
    }

    private var languageChip: some View {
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
            HStack(spacing: 5) {
                Image(systemName: "globe")
                    .font(.system(size: 9))
                    .foregroundStyle(Palette.blueSoft)
                Text(language.displayName)
                    .font(.system(size: 10, weight: .semibold))
                Image(systemName: "chevron.down")
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(Palette.faint)
            }
            .foregroundStyle(Palette.textDim)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Capsule().fill(Palette.card))
            .overlay(Capsule().stroke(Palette.edge, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    // MARK: - Mic stage

    private var micStage: some View {
        VStack(spacing: 18) {
            Button(action: toggleRecording) {
                ZStack {
                    // pulsing rings while recording
                    if recorder.isRecording {
                        Circle()
                            .stroke(Palette.accent.opacity(0.45), lineWidth: 2)
                            .frame(width: 132, height: 132)
                            .scaleEffect(pulsing ? 1.22 : 0.95)
                            .opacity(pulsing ? 0.12 : 0.55)
                        Circle()
                            .stroke(Palette.accent.opacity(0.25), lineWidth: 1)
                            .frame(width: 132, height: 132)
                            .scaleEffect(pulsing ? 1.38 : 0.9)
                            .opacity(pulsing ? 0.05 : 0.35)
                    }
                    Circle()
                        .fill(recorder.isRecording
                              ? Palette.accentDeep
                              : Palette.blueDeep)
                        .frame(width: 132, height: 132)
                        .overlay(Circle().stroke(
                            recorder.isRecording ? Palette.accent.opacity(0.6) : Palette.edge,
                            lineWidth: 1.5))
                    Image(systemName: recorder.isRecording ? "stop.fill" : "mic.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(recorder.isRecording ? Palette.accentSoft : Palette.blueSoft)
                }
                .frame(width: 140, height: 140)
            }
            .buttonStyle(.plain)

            VStack(spacing: 5) {
                Text(recorder.isRecording
                     ? String(format: "listening… %.0fs / 30s", recorder.elapsed)
                     : "dump it out loud, bro ✦")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.text)
                Text(recorder.isRecording
                     ? "tap again when done — keep it under 30 seconds"
                     : "tap the mic · speaking \(language.displayName) · review before anything is added")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.textDim)
            }
        }
    }

    // MARK: - Busy stage

    private var busyStage: some View {
        VStack(spacing: 14) {
            Image(systemName: "sparkles")
                .font(.system(size: 34))
                .foregroundStyle(Palette.accent)
                .scaleEffect(busyPulse ? 1.15 : 0.9)
                .opacity(busyPulse ? 1 : 0.55)
                .animation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true),
                           value: busyPulse)
            Text(phase == .transcribing ? "got it — writing it down… ✦" : "turning that into tasks… ✦")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Palette.textDim)
        }
        .onAppear { busyPulse = true }
    }

    // MARK: - Review stage

    private var reviewStage: some View {
        VStack(spacing: 12) {
            if let detectedLanguage {
                HStack(spacing: 4) {
                    Image(systemName: "ear")
                        .font(.system(size: 8))
                    Text("heard in \(detectedLanguage)")
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(Palette.blueSoft)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(Palette.card))
                .overlay(Capsule().stroke(Palette.edge, lineWidth: 1))
            }
            Text("did bro hear you right?")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Palette.textDim)
                .frame(maxWidth: .infinity, alignment: .leading)

            TextEditor(text: $transcript)
                .scrollContentBackground(.hidden)
                .font(.system(size: 13))
                .foregroundStyle(Palette.text)
                .frame(minHeight: 110, maxHeight: 170)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 12).fill(Palette.card))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.edge))

            HStack {
                Button {
                    transcript = ""
                    errorText = nil
                    phase = .idle
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 10, weight: .semibold))
                        Text("re-record")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(Palette.textDim)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Palette.card))
                    .overlay(Capsule().stroke(Palette.edge, lineWidth: 1))
                }
                .buttonStyle(.plain)

                Spacer()

                Button(action: parseAndAdd) {
                    HStack(spacing: 5) {
                        Image(systemName: "plus.circle.fill")
                        Text("add tasks, bro")
                    }
                    .font(.system(size: 13, weight: .bold))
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
            Text("added \(addedCount) task\(addedCount == 1 ? "" : "s"), bro ✦")
                .font(.system(size: 16, weight: .bold))
            Text("now go do the first one ✦")
                .font(.system(size: 12, weight: .medium))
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

import AVFoundation

/// Push-to-talk recorder: 16 kHz / mono / 16-bit WAV, the format Sarvam
/// speech-to-text works best with. Clips are kept under 30 s (REST limit).
final class AudioRecorder: ObservableObject {
    @Published private(set) var isRecording = false
    @Published private(set) var elapsed: TimeInterval = 0

    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var currentURL: URL?

    func requestPermission() async -> Bool {
        await withCheckedContinuation { continuation in
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                continuation.resume(returning: granted)
            }
        }
    }

    func start() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("do-it-bro-\(UUID().uuidString).wav")
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16_000.0,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false
        ]
        let rec = try AVAudioRecorder(url: url, settings: settings)
        guard rec.record() else {
            throw SarvamError(message: "Could not start recording. Is another app using the mic?")
        }
        recorder = rec
        currentURL = url
        elapsed = 0
        isRecording = true
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self, let rec = self.recorder else { return }
            self.elapsed = rec.currentTime
        }
    }

    /// Stops recording and returns the temporary WAV file (caller deletes it
    /// after transcription).
    func stop() -> URL? {
        timer?.invalidate()
        timer = nil
        recorder?.stop()
        recorder = nil
        isRecording = false
        elapsed = 0
        let url = currentURL
        currentURL = nil
        return url
    }
}

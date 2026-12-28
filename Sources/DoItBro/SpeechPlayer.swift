import AVFoundation

/// Plays the audio chunks Sarvam TTS returns — one after another, so a
/// multi-chunk summary sounds like one continuous read. Each overlay owns
/// one instance: when the view goes away the player is released and the
/// sound stops with it (nothing plays over the next screen).
@MainActor
final class SpeechPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var isPlaying = false

    private var player: AVAudioPlayer?
    private var chunks: [Data] = []
    private var index = 0

    /// Starts playing a chunk list — or stops if already playing (toggle).
    func playOrStop(_ audioChunks: [Data]) {
        if isPlaying {
            stop()
            return
        }
        guard !audioChunks.isEmpty else { return }
        chunks = audioChunks
        index = 0
        startCurrentChunk()
    }

    func stop() {
        player?.stop()
        player = nil
        chunks = []
        index = 0
        isPlaying = false
    }

    private func startCurrentChunk() {
        guard index < chunks.count else {
            stop()
            return
        }
        let p: AVAudioPlayer
        do {
            p = try AVAudioPlayer(data: chunks[index])
        } catch {
            stop()
            return
        }
        p.delegate = self
        p.play()
        player = p
        isPlaying = true
    }

    private func advance() {
        index += 1
        startCurrentChunk()
    }

    /// AVAudioPlayerDelegate — fires off the main thread; hop to MainActor.
    /// The identity check makes a stale callback from a stopped player a
    /// no-op instead of skipping a chunk of the next playback.
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            guard player === self.player else { return }
            self.advance()
        }
    }
}

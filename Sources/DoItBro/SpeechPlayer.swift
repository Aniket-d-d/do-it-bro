import AVFoundation

/// Plays the audio chunks the Sarvam TTS stream delivers — one after
/// another, so a multi-chunk summary sounds like one continuous read.
/// Audio starts the moment the FIRST chunk arrives; later chunks queue
/// up behind it while they are still synthesizing. Each overlay owns one
/// instance: when the view goes away the player is released and the
/// sound stops with it (nothing plays over the next screen).
@MainActor
final class SpeechPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var isPlaying = false
    /// Fired when the first chunk fails before anything was audible.
    var onError: ((String) -> Void)?

    private var player: AVAudioPlayer?
    private var queue: [Data] = []
    private var consumeTask: Task<Void, Never>?
    private var streamDone = false

    /// Starts consuming a chunk stream — or stops if already active (toggle).
    func playOrStop(_ stream: AsyncThrowingStream<Data, Error>) {
        if consumeTask != nil {
            stop()
            return
        }
        streamDone = false
        consumeTask = Task { [weak self] in
            do {
                for try await data in stream {
                    guard let self else { return }
                    self.queue.append(data)
                    if self.player == nil { self.startCurrentChunk() }
                }
                guard let self else { return }
                self.streamDone = true
                if self.player == nil, self.queue.isEmpty { self.stop() }
            } catch {
                guard let self else { return }
                if self.player != nil {
                    // already audible — keep what we have and let it finish
                    self.streamDone = true
                } else if !(error is CancellationError) {
                    self.onError?(error.localizedDescription)
                    self.stop()
                }
            }
        }
    }

    func stop() {
        consumeTask?.cancel()
        consumeTask = nil
        player?.stop()
        player = nil
        queue = []
        streamDone = true
        isPlaying = false
    }

    private func startCurrentChunk() {
        guard !queue.isEmpty else { return }
        let data = queue.removeFirst()
        let p: AVAudioPlayer
        do {
            p = try AVAudioPlayer(data: data)
        } catch {
            advance()
            return
        }
        p.delegate = self
        p.play()
        player = p
        isPlaying = true
    }

    private func advance() {
        player = nil
        if queue.isEmpty {
            if streamDone {
                // read complete — nothing left to wait for
                isPlaying = false
                queue = []
            }
            // else: next chunk is still in flight; it starts playback on arrival
            return
        }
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

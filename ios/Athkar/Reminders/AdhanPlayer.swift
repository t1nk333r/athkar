import AVFoundation
import Foundation
import Observation

/// «الأذان كاملًا»: the whole adhan, which the app plays when its reminder is opened or arrives while the app is on
/// screen (``AppModel/playAdhan(for:)``), with ``AdhanBar`` and its «إيقاف» on screen while it plays.
@MainActor
@Observable
final class AdhanPlayer {
    private(set) var isPlaying = false

    @ObservationIgnored private let audio: any AdhanAudio

    init(audio: any AdhanAudio) {
        self.audio = audio
    }

    /// Starts the adhan from the beginning, unless it already plays.
    func play() {
        guard !isPlaying else { return }
        isPlaying = audio.start { [weak self] in self?.isPlaying = false }
    }

    func stop() {
        guard isPlaying else { return }
        audio.stop()
        isPlaying = false
    }
}

/// Plays the adhan: AVFoundation in the app (``SystemAdhanAudio``), a recorder in the tests.
@MainActor
protocol AdhanAudio: AnyObject {
    /// Starts playing; `onEnd` runs when it ends by itself, never after `stop()`. Returns whether it started.
    func start(onEnd: @escaping @MainActor () -> Void) -> Bool
    func stop()
}

/// `audio/adhan-full.m4a` (Sheikh Nasser Al-Qatami, audio/README.md), bundled at the app's root. The `.playback`
/// session plays it with the silent switch on: the user chose «الأذان كاملًا» and opened its reminder. The session ends
/// when the adhan stops or ends, so the audio it interrupted resumes.
@MainActor
final class SystemAdhanAudio: NSObject, AdhanAudio, AVAudioPlayerDelegate {
    private var player: AVAudioPlayer?
    private var onEnd: (@MainActor () -> Void)?

    func start(onEnd: @escaping @MainActor () -> Void) -> Bool {
        guard let url = Bundle.main.url(forResource: "adhan-full", withExtension: "m4a") else { return false }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            let player = try AVAudioPlayer(contentsOf: url)
            player.delegate = self
            guard player.play() else {
                end()
                return false
            }
            self.player = player
            self.onEnd = onEnd
            return true
        } catch {
            end()
            return false
        }
    }

    func stop() {
        player?.stop()
        end()
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let finished = ObjectIdentifier(player)
        Task { @MainActor in self.finish(finished) }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: (any Error)?) {
        let finished = ObjectIdentifier(player)
        Task { @MainActor in self.finish(finished) }
    }

    /// The adhan that `finished` played ended by itself, unless it was stopped or another one started since.
    private func finish(_ finished: ObjectIdentifier) {
        guard let player, ObjectIdentifier(player) == finished else { return }
        let onEnd = onEnd
        end()
        onEnd?()
    }

    private func end() {
        player = nil
        onEnd = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

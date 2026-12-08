import AVFoundation
import Foundation
import Observation

/// «الأذان كاملًا»: the whole adhan, which the app plays when its reminder is opened or arrives while the app is on
/// screen (``AppModel/playAdhan(for:from:)``), with ``AdhanBar`` and its «إيقاف» on screen while it plays.
@MainActor
@Observable
final class AdhanPlayer {
    private(set) var isPlaying = false

    @ObservationIgnored private let audio: any AdhanAudio

    init(audio: any AdhanAudio) {
        self.audio = audio
    }

    /// Starts the adhan `offset` seconds in (``AdhanSound/startOffset(deliveredAt:openedAt:)``), unless it already
    /// plays.
    func play(from offset: TimeInterval = 0) {
        guard !isPlaying else { return }
        isPlaying = audio.start(at: offset) { [weak self] in self?.isPlaying = false }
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
    /// Starts playing `offset` seconds in; `onEnd` runs when it ends by itself or iOS stops it, never after `stop()`.
    /// Returns whether it started.
    func start(at offset: TimeInterval, onEnd: @escaping @MainActor () -> Void) -> Bool
    func stop()
}

/// `audio/adhan-full.m4a` (Sheikh Nasser Al-Qatami, audio/README.md), bundled at the app's root. The `.playback`
/// session plays it with the silent switch on and the phone locked (`UIBackgroundModes` `audio`): the user chose
/// «الأذان كاملًا» and opened its reminder. A call or another app's audio interrupting it, or the headphones coming out,
/// ends it without resuming. The session ends when the adhan does, so the audio it interrupted resumes.
@MainActor
final class SystemAdhanAudio: NSObject, AdhanAudio, AVAudioPlayerDelegate {
    private var player: AVAudioPlayer?
    private var onEnd: (@MainActor () -> Void)?
    /// The session was activated for the adhan playing, so it is deactivated when it ends.
    private var isSessionActive = false
    private var observers: [any NSObjectProtocol] = []

    func start(at offset: TimeInterval, onEnd: @escaping @MainActor () -> Void) -> Bool {
        guard let url = Bundle.main.url(forResource: "adhan-full", withExtension: "m4a") else {
            AdhanTrace.log("start: adhan-full.m4a not in the bundle")
            return false
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            isSessionActive = true
            let player = try AVAudioPlayer(contentsOf: url)
            player.delegate = self
            player.currentTime = min(max(0, offset), player.duration)
            guard player.play() else {
                AdhanTrace.log("start: play() returned false")
                end()
                return false
            }
            self.player = player
            self.onEnd = onEnd
            observe(session)
            return true
        } catch {
            AdhanTrace.log("start: \(error)")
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

    /// An interruption that begins (a call, another app's audio) and the headphones coming out stop the adhan, as iOS
    /// pauses it; it is not resumed.
    private func observe(_ session: AVAudioSession) {
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: AVAudioSession.interruptionNotification, object: session, queue: .main) {
                [weak self] note in
                let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                guard type == AVAudioSession.InterruptionType.began.rawValue else { return }
                MainActor.assumeIsolated { self?.cutOff() }
            },
            center.addObserver(forName: AVAudioSession.routeChangeNotification, object: session, queue: .main) {
                [weak self] note in
                let reason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
                guard reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
                MainActor.assumeIsolated { self?.cutOff() }
            },
        ]
    }

    /// iOS stopped the adhan: it ends as if it had played out.
    private func cutOff() {
        guard let player else { return }
        AdhanTrace.log("cut off by an interruption or route change")
        let onEnd = onEnd
        player.stop()
        end()
        onEnd?()
    }

    /// The adhan the player `finished` played ended by itself. A player stopped or replaced since is passed over: the
    /// one held now is another, or still playing.
    private func finish(_ finished: ObjectIdentifier) {
        guard let player, ObjectIdentifier(player) == finished, !player.isPlaying else { return }
        let onEnd = onEnd
        end()
        onEnd?()
    }

    private func end() {
        player = nil
        onEnd = nil
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers = []
        guard isSessionActive else { return }
        isSessionActive = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

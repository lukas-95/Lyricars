import AVFoundation
import Foundation

/// Keeps the app running while the iPhone is locked so lyric lines can keep
/// updating the Live Activity. iOS suspends ordinary apps shortly after lock,
/// and a free Apple ID cannot use push updates.
///
/// Tradeoff: a silent audio loop is the most reliable way to stay alive for a
/// whole drive. It uses some battery, and iOS shows that the app is using audio.
/// The session mixes with Spotify so the music keeps playing.
final class BackgroundAudioKeeper {
    private var player: AVAudioPlayer?
    private var observers: [NSObjectProtocol] = []

    var isRunning: Bool {
        player?.isPlaying == true
    }

    func start() {
        configureSession()
        if player == nil {
            player = try? AVAudioPlayer(data: Self.silentWAV())
            player?.numberOfLoops = -1
            player?.volume = 0.01
            player?.prepareToPlay()
        }
        player?.play()
        observeInterruptions()
    }

    func stop() {
        player?.stop()
        player = nil
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }

    private func configureSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            // If the session cannot activate, polling still works while the app is open.
        }
    }

    private func observeInterruptions() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let type = raw.flatMap(AVAudioSession.InterruptionType.init(rawValue:))
            if type == .ended {
                self?.configureSession()
                self?.player?.play()
            }
        })
        observers.append(center.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.player?.play()
        })
    }

    /// One second of 8 kHz mono silence, looped forever.
    private static func silentWAV() -> Data {
        let sampleRate: Int32 = 8000
        let seconds = 1
        let sampleCount = Int(sampleRate) * seconds
        let dataSize = sampleCount * 2
        var data = Data()

        func appendASCII(_ string: String) {
            data.append(contentsOf: string.utf8)
        }
        func appendUInt16(_ value: UInt16) {
            var little = value.littleEndian
            data.append(Data(bytes: &little, count: 2))
        }
        func appendUInt32(_ value: UInt32) {
            var little = value.littleEndian
            data.append(Data(bytes: &little, count: 4))
        }
        func appendInt32(_ value: Int32) {
            var little = value.littleEndian
            data.append(Data(bytes: &little, count: 4))
        }

        appendASCII("RIFF")
        appendUInt32(UInt32(36 + dataSize))
        appendASCII("WAVE")
        appendASCII("fmt ")
        appendUInt32(16)
        appendUInt16(1)
        appendUInt16(1)
        appendInt32(sampleRate)
        appendInt32(sampleRate * 2)
        appendUInt16(2)
        appendUInt16(16)
        appendASCII("data")
        appendUInt32(UInt32(dataSize))
        data.append(Data(count: dataSize))
        return data
    }
}

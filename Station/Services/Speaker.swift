import AVFoundation
import UIKit

/// 하차·환승 알림을 소리 내어 읽는다. 듣고 있던 음악은 읽는 동안만 작게 줄였다가 되돌린다.
/// 화면을 잠가도 열차를 따라갈 수 있도록, 안내 중에는 앱이 잠들지 않게 붙잡아 두는 일도 맡는다.
@MainActor
final class Speaker: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    /// 읽을 문장 하나. 미리 만든 음성 파일이 없거나 틀 수 없으면 같은 글을 기기 음성으로 읽는다.
    private struct Line {
        let clip: String
        let text: String
    }

    /// 지금 트는 음성 파일과 그 문장
    private var recording: AVAudioPlayer?
    private var current: Line?
    /// 기기 음성으로 읽는 중인 문장. 지난 안내의 종료 알림이 뒤늦게 와서 새 안내의 순서를 건너뛰지 않도록 구분한다.
    private var reading: AVSpeechUtterance?
    /// 아직 읽지 않은 문장들
    private var queue: [Line] = []
    private var busy: Bool { recording != nil || !queue.isEmpty || synthesizer.isSpeaking }

    private let synthesizer = AVSpeechSynthesizer()
    /// 소리 없는 음원을 되풀이해 트는 재생기. 오디오를 재생하는 앱은 화면이 잠겨도 멈추지 않는다.
    private var keeper: AVAudioPlayer?
    /// 지금 앱을 깨워 두고 있는지.
    private(set) var isAwake = false

    override init() {
        super.init()
        synthesizer.delegate = self
        // 전화나 알람이 끝나면 멈췄던 재생을 다시 잇는다.
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let ended = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init(rawValue:)) == .ended
            guard ended else { return }
            Task { @MainActor in self?.resumeKeeping() }
        }
    }

    /// 화면을 잠그거나 앱을 내려 둬도 열차를 계속 따라갈지. 서버가 없어 밖에서 깨워 줄 수 없으므로 앱이 스스로 깨어 있어야 한다.
    /// 간편 알림은 위치를 확인하지 않으므로 깨워 둘 이유가 없다.
    /// 열차를 고르지 않은 채 오래 두면 호출만 쌓이므로(하루 한도) `idleLimit`을 넘기면 놓아준다.
    /// 끄는 설정은 두지 않는다. 꺼 두면 내릴 역을 놓칠 수 있는데, 그 차이를 사용자가 미리 알기 어렵다.
    static func staysAwake(simple: Bool, phase: TripTracker.Phase, idle: TimeInterval) -> Bool {
        guard !simple, phase != .arrived else { return false }
        // 탑승 후 열차가 조회에서 빠져도 복구를 계속한다. 방치된 안내는 복원 기한까지만 유지한다.
        if case .riding = phase { return idle < AppModel.restoreLimit }
        return idle < idleLimit
    }

    static let idleLimit: TimeInterval = 10 * 60

    /// 앱을 깨워 두거나 놓아준다. 같은 값으로 여러 번 불러도 된다.
    func keepAwake(_ on: Bool) {
        guard on != isAwake else { return }
        isAwake = on
        if on {
            resumeKeeping()
        } else {
            keeper?.stop()
            // 읽는 중이면 다 읽은 뒤에 `release`가 세션을 닫는다.
            if !busy {
                try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            }
        }
    }

    /// 앱이 다시 화면에 떴을 때처럼, 재생이 끊겼을 수 있을 때 부른다.
    func resumeKeeping() {
        guard isAwake, !busy, keeper?.isPlaying != true else { return }
        let session = AVAudioSession.sharedInstance()
        // 다른 앱의 소리와 섞이게 해서, 듣고 있던 음악을 멈추지 않는다.
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
        if keeper == nil {
            keeper = try? AVAudioPlayer(data: Self.silence)
            keeper?.numberOfLoops = -1
        }
        keeper?.play()
    }

    /// `evenWhenSilent`가 참이면 무음 모드에서도 들리는 재생용 오디오 세션을 쓴다.
    /// 거짓이면 무음 스위치를 따르는 세션을 써서, 무음 모드일 때는 소리가 나지 않는다.
    func speak(_ message: TripAnnouncement, evenWhenSilent: Bool) {
        let session = AVAudioSession.sharedInstance()
        if evenWhenSilent {
            try? session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers])
        } else {
            // 무음 스위치를 따르는 세션은 화면이 잠기면 소리를 낼 수 없고, 깨워 두던 재생까지 끊는다. 그때는 알림에 맡긴다.
            guard UIApplication.shared.applicationState == .active else { return }
            try? session.setCategory(.ambient, mode: .default, options: [.duckOthers])
        }
        try? session.setActive(true)
        // 새 안내가 오면 지난 역의 안내가 뒤늦게 이어지지 않도록 한다.
        recording?.stop()
        recording = nil
        current = nil
        reading = nil
        synthesizer.stopSpeaking(at: .immediate)
        queue = [Line(clip: message.clip.rawValue, text: "\(message.title).")]
            + message.sentences.map { Line(clip: TripAnnouncement.clipName(for: $0), text: $0) }
        next()
    }

    /// 다음 문장을 읽는다. 문장마다 파일이 따로라서 하나가 끝나면 이어서 튼다.
    private func next() {
        guard !queue.isEmpty else {
            release()
            return
        }
        let line = queue.removeFirst()
        if let url = Bundle.main.url(forResource: line.clip, withExtension: "mp3"),
           let player = try? AVAudioPlayer(contentsOf: url) {
            player.delegate = self
            if player.play() {
                recording = player
                current = line
                return
            }
        }
        read(line)
    }

    private func read(_ line: Line) {
        let utterance = AVSpeechUtterance(string: line.text)
        utterance.voice = AVSpeechSynthesisVoice(language: "ko-KR")
        reading = utterance
        synthesizer.speak(utterance)
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            guard self.recording === player, let line = self.current else { return }
            self.recording = nil
            self.current = nil
            if flag { self.next() } else { self.read(line) }
        }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        audioPlayerDidFinishPlaying(player, successfully: false)
    }

    func stop() {
        queue = []
        recording?.stop()
        recording = nil
        current = nil
        reading = nil
        synthesizer.stopSpeaking(at: .immediate)
        // 기기 음성을 읽던 중이면 취소 알림이 온 뒤에 세션이 닫힌다.
        release()
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            guard self.reading === utterance else { return }
            self.reading = nil
            self.next()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.release() }
    }

    /// 다 읽었으면 줄여 두었던 다른 소리를 되돌린다. 세션을 닫아야 되돌아오므로, 깨워 두는 중이면 닫았다가 바로 다시 연다.
    private func release() {
        guard !busy else { return }
        keeper?.pause()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        resumeKeeping()
    }

    /// 1초 길이의 소리 없는 WAV. 파일을 따로 싣지 않으려고 여기서 만든다.
    private static let silence: Data = {
        let rate: UInt32 = 8000
        let samples = Data(count: Int(rate) * 2)   // 16비트 모노, 값은 모두 0
        var data = Data()
        func put<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8)); put(UInt32(36 + samples.count))
        data.append(contentsOf: Array("WAVEfmt ".utf8)); put(UInt32(16)); put(UInt16(1)); put(UInt16(1))
        put(rate); put(rate * 2); put(UInt16(2)); put(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); put(UInt32(samples.count))
        data.append(samples)
        return data
    }()
}

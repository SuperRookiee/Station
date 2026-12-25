import AVFoundation

/// 하차·환승 알림을 소리 내어 읽는다. 듣고 있던 음악은 읽는 동안만 작게 줄였다가 되돌린다.
@MainActor
final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    /// `evenWhenSilent`가 참이면 무음 모드에서도 들리는 재생용 오디오 세션을 쓴다.
    /// 거짓이면 무음 스위치를 따르는 세션을 써서, 무음 모드일 때는 소리가 나지 않는다.
    func speak(_ text: String, evenWhenSilent: Bool) {
        let session = AVAudioSession.sharedInstance()
        if evenWhenSilent {
            try? session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers])
        } else {
            try? session.setCategory(.ambient, mode: .default, options: [.duckOthers])
        }
        try? session.setActive(true)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "ko-KR")
        synthesizer.speak(utterance)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.release() }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.release() }
    }

    private func release() {
        guard !synthesizer.isSpeaking else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

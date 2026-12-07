import SwiftUI
import AVFoundation

/// 中文语音播报：分段成绩到达时朗读，方便录制视频时被听见。
final class VoiceAnnouncer {
    static let shared = VoiceAnnouncer()

    private let synth = AVSpeechSynthesizer()
    private var configured = false

    private func configure() {
        guard !configured else { return }
        configured = true
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers, .mixWithOthers])
        try? session.setActive(true)
    }

    func speak(_ text: String) {
        guard !text.isEmpty else { return }
        configure()
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "zh-CN")
        u.rate = 0.52
        u.pitchMultiplier = 1.02
        synth.speak(u)
    }

    func stop() {
        synth.stopSpeaking(at: .immediate)
    }

    static func chinese(_ v: Double) -> String {
        switch Int(v.rounded()) {
        case 25: return "二十五"
        case 30: return "三十"
        case 40: return "四十"
        case 50: return "五十"
        case 60: return "六十"
        case 70: return "七十"
        case 80: return "八十"
        case 100: return "一百"
        case 120: return "一百二十"
        case 160: return "一百六"
        case 200: return "两百"
        default: return String(Int(v.rounded()))
        }
    }

    func announceMilestone(to speed: Double, time: Double) {
        let t = String(format: "%.2f", time)
        speak("零到\(VoiceAnnouncer.chinese(speed))公里，\(t)秒")
    }

    func announceStart() {
        speak("开始计时，加油")
    }
}

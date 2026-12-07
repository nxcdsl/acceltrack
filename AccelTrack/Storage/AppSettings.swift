import Foundation
import Combine
import UIKit

/// 轻量设置存储（车型名、摄像头背景、语音播报）。
final class AppSettings: ObservableObject {

    @Published var vehicleName: String {
        didSet { UserDefaults.standard.set(vehicleName, forKey: "vehicleName") }
    }
    @Published var cameraEnabled: Bool {
        didSet { UserDefaults.standard.set(cameraEnabled, forKey: "cameraEnabled") }
    }
    @Published var voiceEnabled: Bool {
        didSet { UserDefaults.standard.set(voiceEnabled, forKey: "voiceEnabled") }
    }
    @Published var showHUDClock: Bool {
        didSet { UserDefaults.standard.set(showHUDClock, forKey: "showHUDClock") }
    }

    init() {
        let d = UserDefaults.standard
        vehicleName = d.string(forKey: "vehicleName") ?? "我的车"
        cameraEnabled = d.object(forKey: "cameraEnabled") as? Bool ?? true
        voiceEnabled = d.object(forKey: "voiceEnabled") as? Bool ?? true
        showHUDClock = d.object(forKey: "showHUDClock") as? Bool ?? true
    }
}

/// 检测系统录屏（用户用系统录屏功能录制，本 App 只做提示，方便核验真实性）。
final class CaptureMonitor: ObservableObject {
    @Published var isCaptured: Bool = false
    private var token: NSObjectProtocol?

    init() {
        isCaptured = UIScreen.main.isCaptured
        token = NotificationCenter.default.addObserver(
            forName: UIScreen.capturedDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.isCaptured = UIScreen.main.isCaptured
        }
    }

    deinit {
        if let token = token {
            NotificationCenter.default.removeObserver(token)
        }
    }
}

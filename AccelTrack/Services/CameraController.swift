import SwiftUI
import AVFoundation

/// 摄像头实时画面（作为测量界面的背景，用于录屏时展示车内/车外环境）。
final class CameraController: NSObject, ObservableObject {

    @Published var authorized = false
    @Published var running = false
    @Published var unavailable = false

    let session = AVCaptureSession()

    private var configured = false
    private var wantRun = false
    private let queue = DispatchQueue(label: "acceltrack.camera")

    func requestPermission() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            authorized = true
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { ok in
                DispatchQueue.main.async {
                    self.authorized = ok
                    if ok && self.wantRun { self.start() }
                }
            }
        default:
            authorized = false
        }
    }

    func start() {
        wantRun = true
        requestPermission()
        guard authorized else { return }
        configureIfNeeded()
        guard !unavailable else { return }
        let s = session
        queue.async {
            if !s.isRunning { s.startRunning() }
        }
        running = true
    }

    func stop() {
        wantRun = false
        let s = session
        queue.async {
            if s.isRunning { s.stopRunning() }
        }
        running = false
    }

    private func configureIfNeeded() {
        guard !configured else { return }
        configured = true

        session.beginConfiguration()
        session.sessionPreset = .hd1280x720

        let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
            ?? AVCaptureDevice.default(for: .video)

        guard let cam = device,
              let input = try? AVCaptureDeviceInput(device: cam),
              session.canAddInput(input) else {
            unavailable = true
            session.commitConfiguration()
            return
        }
        session.addInput(input)
        session.commitConfiguration()

        if (try? cam.lockForConfiguration()) != nil {
            if cam.isFocusModeSupported(.continuousAutoFocus) {
                cam.focusMode = .continuousAutoFocus
            }
            if cam.isExposureModeSupported(.continuousAutoExposure) {
                cam.exposureMode = .continuousAutoExposure
            }
            cam.unlockForConfiguration()
        }
    }
}

final class CameraPreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> CameraPreviewView {
        let v = CameraPreviewView()
        v.backgroundColor = .black
        v.preview.session = session
        v.preview.videoGravity = .resizeAspectFill
        return v
    }

    func updateUIView(_ uiView: CameraPreviewView, context: Context) {
        if uiView.preview.session !== session {
            uiView.preview.session = session
        }
    }
}

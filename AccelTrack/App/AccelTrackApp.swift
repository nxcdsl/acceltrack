import SwiftUI
import UIKit

@main
struct AccelTrackApp: App {
    @StateObject private var store = RunStore()
    @StateObject private var engine = SpeedEngine()
    @StateObject private var settings = AppSettings()
    @StateObject private var weather = WeatherService()
    @StateObject private var camera = CameraController()

    var body: some Scene {
        WindowGroup {
            MeasureView()
                .environmentObject(store)
                .environmentObject(engine)
                .environmentObject(settings)
                .environmentObject(weather)
                .environmentObject(camera)
                .preferredColorScheme(.dark)
                .onAppear {
                    UIApplication.shared.isIdleTimerDisabled = true
                    engine.voiceEnabled = settings.voiceEnabled
                    engine.onFinish = { result in
                        var r = result
                        r.vehicle = settings.vehicleName
                        store.add(r)
                    }
                    engine.prepare()
                    camera.requestPermission()
                    if settings.cameraEnabled {
                        camera.start()
                    }
                }
        }
    }
}

import Foundation
import Combine
import CoreLocation
import CoreMotion
import QuartzCore
import UIKit

enum EngineState: String {
    case idle
    case armed
    case running
    case finished

    var title: String {
        switch self {
        case .idle: return "待机"
        case .armed: return "已就绪 · 等待起步"
        case .running: return "测量中"
        case .finished: return "已完成"
        }
    }
}

/// GPS 速度 + 惯性传感器融合的测速引擎。
///
/// 速度来源：
///  1. CLLocation 的 `speed`（1 Hz，绝对精度高，但刷新率低）
///  2. CMMotionManager 的 `userAcceleration`（50 Hz，投影到车辆前进方向后积分）
/// 用一维卡尔曼滤波把两者融合：加速度负责高频细节，GPS 负责长期精度与零漂校正。
final class SpeedEngine: NSObject, ObservableObject {

    static let g0: Double = 9.80665
    static let targetOptions: [Double] = [25, 50, 60, 100, 120, 160, 200]

    static let tableSpecs: [(Double, Double)] = [
        (0, 10), (0, 20), (0, 25), (0, 30), (0, 40), (0, 50),
        (0, 60), (0, 70), (0, 80), (0, 100), (0, 120), (0, 160), (0, 200)
    ]
    static let rollSpecs: [(Double, Double)] = [(60, 100), (80, 120), (100, 200)]
    static let allSpecs: [(Double, Double)] = tableSpecs + rollSpecs

    // MARK: - Published state

    @Published var state: EngineState = .idle
    @Published var speedKmh: Double = 0
    @Published var gLive: Double = 0
    @Published var gPeak: Double = 0
    @Published var gpsAccuracy: Double = -1
    @Published var altitude: Double = 0
    @Published var altGain: Double = 0
    @Published var slope: Double = 0
    @Published var distance: Double = 0
    @Published var elapsed: Double = 0
    @Published var samples: [ChartSample] = []
    @Published var splits: [SplitRecord] = []
    @Published var target: Double = 100
    @Published var targetTime: Double?
    @Published var lastResult: RunResult?
    @Published var unauthorized = false
    @Published var motionAvailable = true
    /// 最近达成的分段成绩（例如 0-50 达成后即为 0-50）
    @Published var milestone: SplitRecord?
    @Published var coordinate: CLLocationCoordinate2D?

    var onFinish: ((RunResult) -> Void)?
    var voiceEnabled: Bool = true

    // MARK: - Sensors

    private let loc = CLLocationManager()
    private let motion = CMMotionManager()
    private var ticker: Timer?

    // MARK: - Fusion state

    private var v: Double = 0            // m/s
    private var pv: Double = 4           // 速度方差
    private var lastPredict: TimeInterval = 0

    private var hasForward = false
    private var fx: Double = 1
    private var fy: Double = 0
    private var lockStart: TimeInterval = 0
    private var sumX: Double = 0
    private var sumY: Double = 0
    private var gFilt: Double = 0
    private var gNow: Double = 0
    private var biasX: Double = 0
    private var biasY: Double = 0
    private var biasZ: Double = 0
    private var lastMotionTime: TimeInterval = 0

    // MARK: - Run state

    private var t0: TimeInterval = 0
    private var armedAt: TimeInterval = 0
    private var distAcc: Double = 0
    private var altStart: Double = 0
    private var altMax: Double = -9999
    private var lastRecord: TimeInterval = 0
    private var peak: Double = 0
    private var buffer: [(TimeInterval, Double)] = []
    private var targetHit = false
    private var announcedTo: Double = 0

    override init() {
        super.init()
        loc.delegate = self
        loc.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        loc.activityType = .automotiveNavigation
        loc.distanceFilter = kCLDistanceFilterNone
        loc.pausesLocationUpdatesAutomatically = false
        motion.deviceMotionUpdateInterval = 0.02
        motionAvailable = motion.isDeviceMotionAvailable
    }

    // MARK: - Lifecycle

    func prepare() {
        startTicker()
        if CLLocationManager.locationServicesEnabled() {
            switch loc.authorizationStatus {
            case .notDetermined:
                loc.requestWhenInUseAuthorization()
            case .denied, .restricted:
                unauthorized = true
            default:
                loc.startUpdatingLocation()
            }
        } else {
            unauthorized = true
        }
    }

    private func startTicker() {
        guard ticker == nil else { return }
        let t = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            self?.publish()
        }
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    func arm() {
        reset()
        peak = 0
        gPeak = 0
        targetHit = false
        armedAt = CACurrentMediaTime()
        buffer.removeAll()
        startSensors()
        state = .armed
    }

    func reset() {
        state = .idle
        motion.stopDeviceMotionUpdates()
        lastMotionTime = 0
        v = 0
        pv = 4
        gFilt = 0
        gNow = 0
        speedKmh = 0
        gLive = 0
        elapsed = 0
        distance = 0
        distAcc = 0
        altGain = 0
        slope = 0
        targetTime = nil
        milestone = nil
        announcedTo = 0
        samples = []
        splits = []
        buffer = []
        hasForward = false
        lockStart = 0
        sumX = 0
        sumY = 0
    }

    func setTarget(_ t: Double) {
        guard state != .running else { return }
        target = t
        targetTime = nil
        if state == .finished {
            state = .idle
        }
    }

    func cycleTarget() {
        guard let idx = SpeedEngine.targetOptions.firstIndex(of: target) else {
            setTarget(100)
            return
        }
        let next = SpeedEngine.targetOptions[(idx + 1) % SpeedEngine.targetOptions.count]
        setTarget(next)
    }

    private func startSensors() {
        if !CLLocationManager.locationServicesEnabled() {
            unauthorized = true
            return
        }
        switch loc.authorizationStatus {
        case .notDetermined:
            loc.requestWhenInUseAuthorization()
        case .denied, .restricted:
            unauthorized = true
        default:
            break
        }
        loc.startUpdatingLocation()

        if motion.isDeviceMotionAvailable && !motion.isDeviceMotionActive {
            motion.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: .main) { [weak self] data, _ in
                guard let self = self, let d = data else { return }
                self.onMotion(d)
            }
        }
    }

    // MARK: - Motion

    private func onMotion(_ d: CMDeviceMotion) {
        let now = CACurrentMediaTime()
        var dt = lastMotionTime == 0 ? 0.02 : now - lastMotionTime
        if dt <= 0.0001 || dt > 0.5 { dt = 0.02 }
        lastMotionTime = now

        let ua = d.userAcceleration
        let rawX = ua.x
        let rawY = ua.y
        let rawZ = ua.z

        // 静止时缓慢学习零偏
        if state != .running && v * 3.6 < 3 {
            let k = 0.02
            biasX += (rawX - biasX) * k
            biasY += (rawY - biasY) * k
            biasZ += (rawZ - biasZ) * k
        }

        let ax = rawX - biasX
        let ay = rawY - biasY
        let az = rawZ - biasZ

        // 用重力方向取水平面
        let gx = d.gravity.x
        let gy = d.gravity.y
        let gz = d.gravity.z
        let gm = max(0.0001, (gx * gx + gy * gy + gz * gz).squareRoot())
        let ux = gx / gm
        let uy = gy / gm
        let uz = gz / gm
        let dot = ax * ux + ay * uy + az * uz
        let hx = ax - dot * ux
        let hy = ay - dot * uy
        let hmag = (hx * hx + hy * hy).squareRoot()

        var gInst: Double
        if hasForward {
            gInst = hx * fx + hy * fy
            // 缓慢跟踪前进方向（仅在明显纵向加速时更新，避免转弯污染）
            if hmag > 0.04 {
                let dx = hx / hmag
                let dy = hy / hmag
                if dx * fx + dy * fy > 0.6 {
                    let nx = fx + 0.02 * dx
                    let ny = fy + 0.02 * dy
                    let nm = max(0.0001, (nx * nx + ny * ny).squareRoot())
                    fx = nx / nm
                    fy = ny / nm
                }
            }
        } else {
            // 起跑阶段：用水平加速度的模长近似纵向加速度，同时锁定前进方向
            gInst = hmag
            if state == .running {
                if hmag > 0.05 {
                    sumX += hx
                    sumY += hy
                    if lockStart == 0 { lockStart = now }
                }
                if lockStart > 0 && now - lockStart > 0.8 {
                    let m = (sumX * sumX + sumY * sumY).squareRoot()
                    if m > 0.02 {
                        fx = sumX / m
                        fy = sumY / m
                        hasForward = true
                    }
                }
            }
        }

        gFilt += (gInst - gFilt) * 0.2
        gNow = gFilt

        guard state == .running else { return }

        let a = max(-1.6, min(1.6, gNow)) * SpeedEngine.g0
        v += a * dt
        if v < 0 { v = 0 }
        pv += 0.05 * dt
        if pv > 25 { pv = 25 }
        distAcc += v * dt
        let absG = abs(gNow)
        if absG > peak { peak = absG }
    }

    // MARK: - Ticker

    private func publish() {
        let now = CACurrentMediaTime()

        if state == .running {
            elapsed = max(0, now - t0)
        }
        speedKmh = max(0, v * 3.6)
        gLive = gNow
        distance = distAcc

        switch state {
        case .armed:
            if now - armedAt > 240 { reset(); return }
            buffer.append((now, speedKmh))
            if buffer.count > 400 { buffer.removeFirst(buffer.count - 400) }
            if speedKmh >= 1.2 { launch(now: now) }

        case .running:
            if altitude.isFinite && altitude > altMax { altMax = altitude }
            if distAcc > 15 && altMax > -9000 {
                let d = altMax - altStart
                altGain = max(0, d)
                slope = d / distAcc * 100
            }
            if now - lastRecord >= 0.09 {
                lastRecord = now
                appendSample()
                refreshSplits()
                if !targetHit && speedKmh >= target {
                    targetHit = true
                    finish()
                    return
                }
                if elapsed > 60 {
                    finish()
                    return
                }
            }

        case .idle, .finished:
            break
        }
    }

    private func launch(now: TimeInterval) {
        var cross = now
        if buffer.count >= 2 {
            var i = buffer.count - 1
            while i > 0 {
                let a = buffer[i - 1]
                let b = buffer[i]
                if a.1 < 0.5 && b.1 >= 0.5 {
                    let span = b.1 - a.1
                    let f = span > 0.0001 ? (0.5 - a.1) / span : 0
                    cross = a.0 + f * (b.0 - a.0)
                    break
                }
                i -= 1
            }
        }
        begin(at: cross)
    }

    private func begin(at t: TimeInterval) {
        t0 = t
        distAcc = 0
        peak = 0
        gPeak = 0
        gFilt = 0
        targetHit = false
        altStart = altitude
        altMax = altitude
        lastRecord = 0
        elapsed = 0
        targetTime = nil
        samples = [ChartSample(id: 0, t: 0, speed: 0, g: 0, alt: 0, dist: 0)]
        splits = []
        milestone = nil
        announcedTo = 0
        hasForward = false
        lockStart = 0
        sumX = 0
        sumY = 0
        buffer.removeAll()
        state = .running
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        if voiceEnabled {
            VoiceAnnouncer.shared.announceStart()
        }
    }

    private func appendSample() {
        let s = ChartSample(id: samples.count,
                            t: elapsed,
                            speed: speedKmh,
                            g: gNow,
                            alt: altitude - altStart,
                            dist: distAcc)
        samples.append(s)
        if samples.count > 3000 {
            samples.removeFirst(500)
        }
        if peak > gPeak { gPeak = peak }
    }

    private func refreshSplits() {
        let live = SplitMath.compute(samples: samples, specs: SpeedEngine.allSpecs)
        splits = live

        if targetTime == nil {
            if let hit = live.first(where: { $0.from < 0.001 && $0.to >= target }) {
                targetTime = hit.time
            }
        }

        // 取已经达成的最快档位作为「当前成绩」，并做语音播报
        guard let best = live.filter({ $0.from < 0.001 }).max(by: { $0.to < $1.to }) else { return }
        if milestone == nil || best.to > (milestone?.to ?? 0) {
            milestone = best
            if best.to > announcedTo {
                let keySpeeds: [Double] = [25, 50, 60, 100, 200]
                let isKey = keySpeeds.contains { abs($0 - best.to) < 0.5 } || abs(best.to - target) < 0.5
                if isKey {
                    announcedTo = best.to
                    if voiceEnabled {
                        VoiceAnnouncer.shared.announceMilestone(to: best.to, time: best.time)
                    }
                }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
        }
    }

    // MARK: - Finish

    func finish() {
        guard state == .running else { return }
        elapsed = max(elapsed, 0.02)
        appendSample()

        let all = SplitMath.compute(samples: samples, specs: SpeedEngine.allSpecs)
        let top = samples.map { $0.speed }.max() ?? 0
        let tt = all.first(where: { $0.from < 0.001 && $0.to >= target })?.time ?? 0

        let result = RunResult(
            target: target,
            time: tt,
            maxG: gPeak,
            topSpeed: top,
            altitudeGain: altGain,
            slope: slope,
            quality: gpsAccuracy,
            samples: samples,
            splits: all
        )

        splits = all
        targetTime = tt > 0 ? tt : targetTime
        lastResult = result
        state = .finished
        motion.stopDeviceMotionUpdates()
        lastMotionTime = 0
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        onFinish?(result)
    }

    // MARK: - Location

    private func ingest(_ l: CLLocation) {
        if l.horizontalAccuracy > 0 { gpsAccuracy = l.horizontalAccuracy }
        if l.verticalAccuracy > 0 { altitude = l.altitude }
        if l.horizontalAccuracy < 200 { coordinate = l.coordinate }

        guard l.speed >= 0, l.speedAccuracy >= 0 else { return }

        let z = l.speed
        let r = max(Double(l.speedAccuracy), 0.15)
        var rv = r * r + 0.04
        if l.horizontalAccuracy > 25 { rv *= 4 }

        let k = pv / (pv + rv)
        v += k * (z - v)
        pv = (1 - k) * pv
        if v < 0 { v = 0 }
    }
}

// MARK: - CLLocationManagerDelegate

extension SpeedEngine: CLLocationManagerDelegate {

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        for l in locations { ingest(l) }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // 定位暂时失败时保持上一次融合结果
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let s = manager.authorizationStatus
        unauthorized = (s == .denied || s == .restricted)
        if s == .authorizedWhenInUse || s == .authorizedAlways {
            manager.startUpdatingLocation()
        }
    }
}

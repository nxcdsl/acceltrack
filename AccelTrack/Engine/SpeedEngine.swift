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

/// GPS 速度 + 惯性传感器融合的测速引擎（v2）。
///
/// 速度模型（关键改动）：
///   每次 GPS 定位到达时把速度「钉」在 GPS 值上（GPS Doppler 速度精度约 ±0.1~0.3 m/s），
///   之后只用一个 GPS 周期（约 1 秒）内的加速度积分做插值，下次定位到达时重新对齐。
///   → 不会累积漂移，也不会因为加速度计方向估错而出现「没速度」。
///   定位包按 `timestamp` 回推到真实采样时刻（补偿系统延迟）；`speedAccuracy < 0`
///   的定位包不再丢弃（iPhone 上很常见），改用保守噪声估计。
///
/// 起跑判定（关键改动）：
///   不再用「速度 > 1.2 km/h」触发（热胎蠕行、怠速溜车会误触发）。
///   改成 **加速度突变边沿检测**：先有一段接近静止的安静期，随后纵向加速度持续 > 0.12 g
///   超过 0.25 秒才认定起跑，并要求随后速度确实上升，否则自动取消。
///   计时零点默认再往后推 0.3 m（1 英尺 rollout，与 Dragy / RaceLogic 口径一致），
///   起步瞬间的残余速度、轮胎打滑都不会污染成绩。
final class SpeedEngine: NSObject, ObservableObject {

    static let g0: Double = 9.80665
    static let targetOptions: [Double] = [25, 50, 60, 100, 120, 160, 200]
    static let rolloutOptions: [Double] = [0, 0.3, 1.0]

    static let tableSpecs: [(Double, Double)] = [
        (0, 10), (0, 20), (0, 25), (0, 30), (0, 40), (0, 50),
        (0, 60), (0, 70), (0, 80), (0, 100), (0, 120), (0, 160), (0, 200)
    ]
    static let rollSpecs: [(Double, Double)] = [(10, 20), (25, 50), (50, 100), (60, 100), (80, 120), (100, 200)]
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
    @Published var milestone: SplitRecord?
    @Published var coordinate: CLLocationCoordinate2D?

    // 诊断信息
    @Published var gpsFixAge: Double = 99
    @Published var gpsHz: Double = 0
    @Published var launchSpeed: Double = 0
    @Published var launching = false
    /// GPS 信号质量 0 无 / 1 弱 / 2 良 / 3 优
    @Published var gpsQuality: Int = 0
    /// 是否已达到可以开始测试的信号水平
    @Published var gpsReady = false
    @Published var armBlockReason: String?

    var onFinish: ((RunResult) -> Void)?
    var voiceEnabled: Bool = true

    /// 起跑滑行距离（米）：0 = 严格按加速度起点；0.3 = 1 英尺 rollout（默认）
    var rollout: Double = 0.3 {
        didSet { UserDefaults.standard.set(rollout, forKey: "rolloutDistance") }
    }

    // MARK: - Sensors

    private let loc = CLLocationManager()
    private let motion = CMMotionManager()
    private var ticker: Timer?

    // MARK: - Speed fusion

    private var baseSpeed: Double = 0      // m/s，最近一次 GPS 定位的速度
    private var integ: Double = 0          // 加速度积分 (m/s)
    private var integRing: [(t: TimeInterval, i: Double)] = []
    private var v: Double = 0              // m/s
    private var gpsValid = false
    private var lastFixWall = Date.distantPast
    private var fixStamps: [Date] = []
    private var goodStreak = 0

    // MARK: - Accelerometer

    private var aFilt: Double = 0
    private var hasForward = false
    private var fx: Double = 1
    private var fy: Double = 0
    private var sumX: Double = 0
    private var sumY: Double = 0
    private var sumN: Double = 0
    private var biasX: Double = 0
    private var biasY: Double = 0
    private var biasZ: Double = 0
    private var lastMotionT: TimeInterval = 0

    // MARK: - Launch detector

    private var lastQuiet: TimeInterval = -99
    private var onsetStart: TimeInterval = 0
    private var launchT: TimeInterval = 0
    private var launchDist: Double = 0
    private var launchPending = false
    private var armedAt: TimeInterval = 0

    // MARK: - Run state

    private var t0: TimeInterval = 0
    private var distTotal: Double = 0
    private var altStart: Double = 0
    private var altMax: Double = -9999
    private var lastRecord: TimeInterval = 0
    private var peak: Double = 0
    private var targetHit = false
    private var announcedTo: Double = 0
    private var rawSamples: [ChartSample] = []

    override init() {
        super.init()
        loc.delegate = self
        loc.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        loc.activityType = .automotiveNavigation
        loc.distanceFilter = kCLDistanceFilterNone
        loc.pausesLocationUpdatesAutomatically = false
        motion.deviceMotionUpdateInterval = 0.02
        motionAvailable = motion.isDeviceMotionAvailable
        rollout = UserDefaults.standard.object(forKey: "rolloutDistance") as? Double ?? 0.3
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

    @discardableResult
    func arm(force: Bool = false) -> Bool {
        if !force && !gpsReady {
            armBlockReason = gpsAccuracy > 0
                ? String(format: "GPS 信号未稳定（当前精度 ±%.0f m），请等定位稳定后再开始", gpsAccuracy)
                : "GPS 还没有定位，请在室外等待"
            return false
        }
        armBlockReason = nil
        reset()
        startSensors()
        armedAt = CACurrentMediaTime()
        lastQuiet = armedAt - 5
        state = .armed
        return true
    }

    func reset() {
        state = .idle
        motion.stopDeviceMotionUpdates()
        lastMotionT = 0
        v = 0
        aFilt = 0
        hasForward = false
        sumX = 0
        sumY = 0
        sumN = 0
        launchPending = false
        launching = false
        onsetStart = 0
        peak = 0
        gPeak = 0
        speedKmh = 0
        gLive = 0
        elapsed = 0
        distance = 0
        distTotal = 0
        altGain = 0
        slope = 0
        targetTime = nil
        milestone = nil
        announcedTo = 0
        samples = []
        splits = []
        rawSamples = []
        launchSpeed = 0
        targetHit = false
        armBlockReason = nil
    }

    /// 重新学习加速度计零偏与安装方向
    func recalibrate() {
        biasX = 0
        biasY = 0
        biasZ = 0
        sumX = 0
        sumY = 0
        sumN = 0
        hasForward = false
        lastQuiet = CACurrentMediaTime() - 5
    }

    func setTarget(_ t: Double) {
        guard state != .running else { return }
        target = t
        targetTime = nil
        if state == .finished { state = .idle }
    }

    func cycleTarget() {
        guard let idx = SpeedEngine.targetOptions.firstIndex(of: target) else {
            setTarget(100)
            return
        }
        target = SpeedEngine.targetOptions[(idx + 1) % SpeedEngine.targetOptions.count]
        targetTime = nil
        if state == .finished { state = .idle }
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
        var dt = lastMotionT == 0 ? 0.02 : now - lastMotionT
        if dt <= 0.0001 || dt > 0.5 { dt = 0.02 }
        lastMotionT = now

        let ua = d.userAcceleration

        if state != .running && abs(ua.x) < 0.08 && abs(ua.y) < 0.08 && abs(ua.z) < 0.08 {
            let k = 0.008
            biasX += (ua.x - biasX) * k
            biasY += (ua.y - biasY) * k
            biasZ += (ua.z - biasZ) * k
        }

        let ax = ua.x - biasX
        let ay = ua.y - biasY
        let az = ua.z - biasZ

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
            if hmag > 0.04 {
                let dx = hx / hmag
                let dy = hy / hmag
                if dx * fx + dy * fy > 0.6 {
                    let nx = fx + 0.015 * dx
                    let ny = fy + 0.015 * dy
                    let nm = max(0.0001, (nx * nx + ny * ny).squareRoot())
                    fx = nx / nm
                    fy = ny / nm
                }
            }
        } else {
            gInst = hmag
            if hmag > 0.06 {
                sumX += hx
                sumY += hy
                sumN += 1
                if sumN >= 10 {
                    let m = (sumX * sumX + sumY * sumY).squareRoot()
                    if m > 0.04 {
                        fx = sumX / m
                        fy = sumY / m
                        hasForward = true
                    }
                }
            }
        }

        aFilt += (gInst - aFilt) * 0.22

        // 死区：静止振动不参与积分，避免速度自己往上爬
        var aUse = aFilt
        if abs(aUse) < 0.028 { aUse = 0 }
        if !hasForward && (state == .running || launchPending) { aUse = gInst * 0.9 }

        if state == .armed || state == .running || launchPending {
            integ += aUse * SpeedEngine.g0 * dt
            integRing.append((now, integ))
            if integRing.count > 400 { integRing.removeFirst(integRing.count - 400) }
        }

        if state == .armed && !launchPending {
            detectLaunch(now: now)
        }

        if state == .running || launchPending {
            distTotal += max(0, baseSpeed + integ) * dt
            let absG = abs(gInst)
            if absG > peak { peak = absG }

            if launchPending || state == .running {
                rawSamples.append(ChartSample(id: rawSamples.count,
                                              t: now - launchT,
                                              speed: max(0, baseSpeed + integ) * 3.6,
                                              g: aFilt,
                                              alt: altitude - altStart,
                                              dist: max(0, distTotal - launchDist)))
                if rawSamples.count > 4000 { rawSamples.removeFirst(1000) }
            }
        }
    }

    // MARK: - Launch detection

    private func detectLaunch(now: TimeInterval) {
        if abs(aFilt) < 0.07 {
            lastQuiet = now
            onsetStart = 0
            return
        }

        guard aFilt > 0.12, now - lastQuiet < 2.0 else { return }

        if onsetStart == 0 { onsetStart = now }
        guard now - onsetStart >= 0.25 else { return }

        launchT = onsetStart - 0.04
        launchDist = distTotal
        launchPending = true
        launching = true
        onsetStart = 0
        launchSpeed = max(0, baseSpeed + integ) * 3.6
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()

        rawSamples = [ChartSample(id: 0, t: 0, speed: launchSpeed, g: aFilt, alt: altitude - altStart, dist: 0)]

        if rollout <= 0.001 {
            startTiming(at: launchT)
        }
    }

    private func cancelLaunch() {
        launchPending = false
        launching = false
        state = .armed
        rawSamples = []
        lastQuiet = CACurrentMediaTime() - 5
    }

    private func startTiming(at tCross: TimeInterval) {
        t0 = tCross
        state = .running
        launching = true
        launchPending = false
        targetHit = false
        peak = 0
        gPeak = 0
        targetTime = nil
        milestone = nil
        announcedTo = 0
        altStart = altitude
        altMax = altitude
        lastRecord = 0
        elapsed = 0
        splits = []

        let s = interpolate(at: tCross)
        samples = [ChartSample(id: 0, t: 0, speed: s.speed, g: 0, alt: 0, dist: 0)]

        if voiceEnabled {
            VoiceAnnouncer.shared.announceStart()
        }
    }

    private func interpolate(at t: TimeInterval) -> (speed: Double, dist: Double) {
        guard let first = rawSamples.first, let last = rawSamples.last else {
            return (launchSpeed, 0)
        }
        if t <= first.t { return (first.speed, first.dist) }
        if t >= last.t { return (last.speed, last.dist) }
        var i = 1
        while i < rawSamples.count {
            let a = rawSamples[i - 1]
            let b = rawSamples[i]
            if a.t <= t && b.t >= t {
                let span = b.t - a.t
                let f = span > 0.0001 ? (t - a.t) / span : 0
                return (a.speed + f * (b.speed - a.speed), a.dist + f * (b.dist - a.dist))
            }
            i += 1
        }
        return (last.speed, last.dist)
    }

    // MARK: - Ticker

    private func publish() {
        let now = CACurrentMediaTime()

        v = max(0, baseSpeed + integ)
        // 静止时 GPS 速度有 ±0.5 km/h 抖动，显示上直接归零，避免「起始速度没归零」
        if v * 3.6 < 0.6 && abs(aFilt) < 0.05 {
            speedKmh = 0
        } else {
            speedKmh = v * 3.6
        }
        gLive = aFilt
        distance = max(0, distTotal - launchDist - rollout)
        gpsFixAge = lastFixWall == .distantPast ? 99 : Date().timeIntervalSince(lastFixWall)

        // 定位丢了就立刻降级，避免用旧数据蒙混过关
        if gpsFixAge > 3.0 {
            gpsQuality = 0
            gpsReady = false
            goodStreak = 0
        }

        if state == .armed && !launchPending && now - armedAt > 300 {
            reset()
            return
        }

        if launchPending {
            let d = distTotal - launchDist
            if d >= rollout {
                var tCross = now
                var i = 1
                while i < rawSamples.count {
                    let a = rawSamples[i - 1]
                    let b = rawSamples[i]
                    if a.dist < rollout && b.dist >= rollout {
                        let span = b.dist - a.dist
                        let f = span > 0.0001 ? (rollout - a.dist) / span : 0
                        tCross = launchT + a.t + f * (b.t - a.t)
                        break
                    }
                    i += 1
                }
                startTiming(at: tCross)
            } else if now - launchT > 3.0 {
                cancelLaunch()
            }
        }

        if state == .running {
            elapsed = max(0, now - t0)

            if altitude.isFinite && altitude > altMax { altMax = altitude }
            if distTotal - launchDist > 20 && altMax > -9000 {
                let d = altMax - altStart
                altGain = max(0, d)
                slope = d / max(1, distTotal - launchDist) * 100
            }

            if now - lastRecord >= 0.09 {
                lastRecord = now
                appendChartSample()
                refreshSplits()
                if !targetHit && speedKmh >= target {
                    targetHit = true
                    finish()
                    return
                }
                if elapsed > 60 { finish() }
            }
        }
    }

    private func appendChartSample() {
        let relAlt = altitude - altStart
        let d = max(0, distTotal - launchDist)
        samples.append(ChartSample(id: samples.count,
                                   t: elapsed,
                                   speed: speedKmh,
                                   g: aFilt,
                                   alt: relAlt,
                                   dist: max(0, d - rollout)))
        if samples.count > 2000 { samples.removeFirst(300) }
        if peak > gPeak { gPeak = peak }
    }

    /// rawSamples（t 相对起跑瞬间）→ 以 rollout 终点为 0 时刻
    private func normalizedSamples() -> [ChartSample] {
        let rel = t0 - launchT
        guard rel > 0.0001 else { return rawSamples }
        var out: [ChartSample] = []
        out.reserveCapacity(rawSamples.count)
        for s in rawSamples where s.t >= rel - 0.0001 {
            var c = s
            c.t = s.t - rel
            out.append(c)
        }
        return out
    }

    private func refreshSplits() {
        let live = SplitMath.compute(samples: normalizedSamples(), specs: SpeedEngine.allSpecs)
        splits = live

        if targetTime == nil {
            if let hit = live.first(where: { $0.from < 0.001 && $0.to >= target }) {
                targetTime = hit.time
            }
        }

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
        appendChartSample()

        let norm = normalizedSamples()
        let all = SplitMath.compute(samples: norm, specs: SpeedEngine.allSpecs)
        let top = norm.map { $0.speed }.max() ?? speedKmh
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
        launchPending = false
        launching = false
        motion.stopDeviceMotionUpdates()
        lastMotionT = 0
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        onFinish?(result)
    }

    // MARK: - Location

    private func ingest(_ l: CLLocation) {
        if l.horizontalAccuracy > 0 { gpsAccuracy = l.horizontalAccuracy }
        if l.verticalAccuracy > 0 { altitude = l.altitude }
        if l.horizontalAccuracy < 200 { coordinate = l.coordinate }

        // 用 timestamp 回推真实采样时刻，补偿系统延迟
        let now = CACurrentMediaTime()
        let age = min(max(Date().timeIntervalSince(l.timestamp), 0), 1.5)
        let tFix = now - age

        guard l.speed >= 0, l.horizontalAccuracy > 0, l.horizontalAccuracy < 60 else { return }
        if gpsValid && l.timestamp <= lastFixWall { return }

        lastFixWall = l.timestamp

        fixStamps.append(l.timestamp)
        if fixStamps.count > 10 { fixStamps.removeFirst(fixStamps.count - 10) }
        if fixStamps.count >= 3 {
            let span = fixStamps[fixStamps.count - 1].timeIntervalSince(fixStamps[0])
            if span > 0.5 { gpsHz = Double(fixStamps.count - 1) / span }
        }

        // ---- GPS 信号质量（iOS 不开放卫星数量，用水平精度 + 连续稳定定位作为等效判据）----
        let acc = l.horizontalAccuracy
        if acc <= 12 {
            goodStreak += 1
        } else if acc > 25 {
            goodStreak = 0
        }
        var q = 0
        if acc <= 8 {
            q = 3
        } else if acc <= 15 {
            q = 2
        } else if acc <= 30 {
            q = 1
        }
        if gpsHz > 0 && gpsHz < 0.45 { q = min(q, 1) }
        if goodStreak >= 5 && q >= 2 { q = 3 }
        gpsQuality = q
        gpsReady = (q >= 2 && goodStreak >= 3)

        let z = l.speed
        var sigma = 0.25
        if l.speedAccuracy > 0 { sigma = max(0.12, Double(l.speedAccuracy)) }
        if l.horizontalAccuracy > 30 { sigma = max(sigma, 0.6) }

        if gpsValid {
            let vAtFix = speedAt(tFix)
            var delta = z - vAtFix
            let maxJump = max(2.5, 4.0 * sigma)
            if delta > maxJump { delta = maxJump }
            if delta < -maxJump { delta = -maxJump }
            baseSpeed = max(0, baseSpeed + delta)
        } else {
            baseSpeed = z
            integ = 0
            integRing.removeAll()
            gpsValid = true
        }
    }

    /// 在积分曲线上插值得到某个时刻的速度
    private func speedAt(_ t: TimeInterval) -> Double {
        guard let last = integRing.last else { return max(0, baseSpeed + integ) }
        if t >= last.t { return max(0, baseSpeed + integ) }
        guard let first = integRing.first else { return max(0, baseSpeed + integ) }
        if t <= first.t { return max(0, baseSpeed + first.i) }
        var lo = 0
        var hi = integRing.count - 1
        while hi - lo > 1 {
            let mid = (lo + hi) / 2
            if integRing[mid].t <= t { lo = mid } else { hi = mid }
        }
        let a = integRing[lo]
        let b = integRing[hi]
        let span = b.t - a.t
        let f = span > 0.0001 ? (t - a.t) / span : 0
        return max(0, baseSpeed + a.i + (b.i - a.i) * f)
    }
}

// MARK: - CLLocationManagerDelegate

extension SpeedEngine: CLLocationManagerDelegate {

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        for l in locations { ingest(l) }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let s = manager.authorizationStatus
        unauthorized = (s == .denied || s == .restricted)
        if s == .authorizedWhenInUse || s == .authorizedAlways {
            manager.startUpdatingLocation()
        }
    }
}

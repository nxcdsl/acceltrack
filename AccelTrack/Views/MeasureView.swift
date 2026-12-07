import SwiftUI
import UIKit

struct MeasureView: View {
    @EnvironmentObject private var engine: SpeedEngine
    @EnvironmentObject private var store: RunStore
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var weather: WeatherService
    @EnvironmentObject private var camera: CameraController
    @Environment(\.scenePhase) private var scenePhase

    @StateObject private var capture = CaptureMonitor()

    @State private var showHistory = false
    @State private var showAbout = false
    @State private var showVehicle = false
    @State private var showSettings = false
    @State private var flash = false

    private static let clockFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    var body: some View {
        ZStack(alignment: .bottom) {
            background

            VStack(spacing: 0) {
                topHUD

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 12) {
                        if engine.unauthorized { permissionBanner }
                        resultCard
                        statusRow
                        if flash, let m = engine.milestone {
                            flashBanner(m)
                        }
                        metricRow
                        speedBlock
                        chartCard
                        splitsCard
                        footnote
                        if startBlocked {
                            Button {
                                engine.arm(force: true)
                            } label: {
                                Text("信号弱，仍然开始（成绩可能不准）")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(Theme.orange.opacity(0.85))
                                    .padding(.vertical, 6)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 120)
                }
            }

            bottomBar
        }
        .sheet(isPresented: $showHistory) { HistoryView() }
        .sheet(isPresented: $showAbout) { AboutView() }
        .sheet(isPresented: $showVehicle) { VehicleSheet() }
        .sheet(isPresented: $showSettings) { SettingsSheet() }
        .onAppear {
            applyCameraState()
            updateWeatherIfNeeded()
        }
        .onChange(of: settings.cameraEnabled) { _ in applyCameraState() }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                applyCameraState()
            } else {
                camera.stop()
            }
        }
        .onChange(of: engine.milestone?.to) { _ in
            guard engine.milestone != nil else { return }
            withAnimation(.spring(response: 0.32, dampingFraction: 0.72)) { flash = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                withAnimation(.easeOut(duration: 0.3)) { flash = false }
            }
        }
        .onChange(of: engine.coordinate?.latitude) { _ in
            updateWeatherIfNeeded()
        }
    }

    // MARK: - Background

    private var background: some View {
        ZStack {
            Theme.bg

            if settings.cameraEnabled && camera.authorized {
                CameraPreview(session: camera.session)
                    .transition(.opacity)
            }

            LinearGradient(
                colors: [
                    Color.black.opacity(0.80),
                    Color.black.opacity(0.34),
                    Color.black.opacity(0.90)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }

    // MARK: - Top HUD

    private var topHUD: some View {
        HStack(spacing: 8) {
            vehicleChip
            weatherChip
            gpsChip
            Spacer(minLength: 0)
            if capture.isCaptured { recBadge }
            clockView
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 6)
    }

    private var vehicleChip: some View {
        Button {
            showVehicle = true
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "car.fill")
                    .font(.system(size: 10, weight: .semibold))
                Text(settings.vehicleName.isEmpty ? "添加车型" : settings.vehicleName)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 7, weight: .bold))
                    .foregroundColor(Theme.dim)
            }
            .foregroundColor(Theme.text)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Capsule().fill(Color.black.opacity(0.5)))
            .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var weatherChip: some View {
        if let w = weather.current {
            HStack(spacing: 4) {
                Image(systemName: WeatherCode.symbol(w.code))
                    .font(.system(size: 10))
                    .foregroundColor(Theme.orange)
                Text("\(Int(w.temperature.rounded()))°")
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
                if !weather.place.isEmpty {
                    Text(weather.place)
                        .font(.system(size: 11))
                        .foregroundColor(Theme.dim)
                        .lineLimit(1)
                }
            }
            .foregroundColor(Theme.text)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Capsule().fill(Color.black.opacity(0.5)))
            .overlay(Capsule().stroke(Color.white.opacity(0.08), lineWidth: 1))
        }
    }

    private var gpsText: String {
        switch engine.gpsQuality {
        case 3: return "优"
        case 2: return "良"
        case 1: return "弱"
        default: return "GPS"
        }
    }

    private var gpsBarColor: Color {
        switch engine.gpsQuality {
        case 3: return Theme.green
        case 2: return Theme.orange
        case 1: return Theme.red
        default: return Theme.faint
        }
    }

    private var gpsChip: some View {
        HStack(spacing: 5) {
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<3, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 1, style: .continuous)
                        .fill(i < engine.gpsQuality ? gpsBarColor : Theme.faint)
                        .frame(width: 3, height: CGFloat(4 + i * 3))
                }
            }
            Text(gpsText)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(engine.gpsQuality >= 2 ? Theme.text : Theme.dim)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(Capsule().fill(Color.black.opacity(0.5)))
        .overlay(Capsule().stroke(Color.white.opacity(0.1), lineWidth: 1))
    }

    private var startBlocked: Bool {
        (engine.state == .idle || engine.state == .finished) && !engine.gpsReady
    }

    private var recBadge: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(Theme.red)
                .frame(width: 6, height: 6)
            Text("REC")
                .font(.system(size: 9, weight: .heavy))
                .tracking(0.5)
        }
        .foregroundColor(Theme.text)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Capsule().fill(Theme.red.opacity(0.28)))
        .overlay(Capsule().stroke(Theme.red.opacity(0.6), lineWidth: 1))
    }

    private var clockView: some View {
        TimelineView(.periodic(from: Date(), by: 1)) { ctx in
            Text(Self.clockFormatter.string(from: ctx.date))
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(Theme.text.opacity(0.92))
        }
    }

    private var permissionBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(Theme.orange)
            Text("需要定位与运动权限才能测速")
                .font(.system(size: 12))
                .foregroundColor(Theme.text)
            Spacer(minLength: 0)
            Button("去设置") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(Theme.orange)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Theme.orange.opacity(0.16))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Result

    private var resultTitle: String {
        if let m = engine.milestone { return "0-\(Int(m.to)) km/h" }
        return "0-\(Int(engine.target)) km/h"
    }

    private var resultValue: String {
        if let m = engine.milestone { return Fmt.t(m.time) }
        return Fmt.t(engine.targetTime)
    }

    private var tempText: String {
        if let w = weather.current {
            return String(format: "%.1f ℃", w.temperature)
        }
        return "--"
    }

    private var resultCard: some View {
        VStack(spacing: 8) {
            HStack {
                Text(resultTitle)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.dim)
                Spacer(minLength: 0)
                Text(engine.state == .running ? "实时成绩" : "成绩")
                    .font(.system(size: 10))
                    .foregroundColor(Theme.dim.opacity(0.7))
            }

            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(resultValue)
                    .font(.system(size: 50, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Theme.orange)
                    .contentTransition(.numericText())
                Text("s")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(Theme.orange.opacity(0.75))
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 4) {
                    infoLine("最大 G", String(format: "%.2f G", engine.gPeak))
                    infoLine("温度", tempText)
                    if engine.launchSpeed > 0.5 {
                        infoLine("起跑速度", String(format: "%.1f km/h", engine.launchSpeed))
                    } else {
                        infoLine("海拔", engine.altitude > 0 ? String(format: "%.0f m", engine.altitude) : "--")
                    }
                }
            }
        }
        .padding(14)
        .background(Color.black.opacity(0.44))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    private func infoLine(_ key: String, _ value: String) -> some View {
        HStack(spacing: 5) {
            Text(key).foregroundColor(Theme.dim)
            Text(value).foregroundColor(Theme.text)
        }
        .font(.system(size: 11, weight: .medium))
    }

    // MARK: - Status

    private var stateColor: Color {
        switch engine.state {
        case .idle: return Theme.dim
        case .armed: return Theme.blue
        case .running: return Theme.orange
        case .finished: return Theme.green
        }
    }

    private var statusRow: some View {
        HStack(spacing: 10) {
            HStack(spacing: 7) {
                Circle()
                    .fill(stateColor)
                    .frame(width: 7, height: 7)
                Text(engine.state.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Theme.text)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            .background(Capsule().fill(stateColor.opacity(0.20)))
            .overlay(Capsule().stroke(stateColor.opacity(0.5), lineWidth: 1))

            Spacer(minLength: 4)

            Text(stateHint)
                .font(.system(size: 11))
                .foregroundColor(Theme.dim)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    private var stateHint: String {
        if engine.state != .idle && engine.gpsFixAge > 3.0 && engine.gpsFixAge < 50 {
            return String(format: "GPS 延迟 %.1fs，尽量保持天空视野", engine.gpsFixAge)
        }
        switch engine.state {
        case .idle:
            if !engine.gpsReady {
                return engine.gpsAccuracy > 0
                    ? String(format: "GPS 精度 ±%.0f m，正在稳定信号…", engine.gpsAccuracy)
                    : "正在搜索 GPS，请到室外空旷处"
            }
            return "点击开始后踩下油门"
        case .armed: return engine.launching ? "已检测到起步" : "起步自动计时，不用手动按"
        case .running: return "保持直线，全力加速"
        case .finished: return "成绩已保存到历史记录"
        }
    }

    private func flashBanner(_ m: SplitRecord) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "bolt.fill")
                .font(.system(size: 12, weight: .bold))
            Text("0-\(Int(m.to)) km/h")
                .font(.system(size: 15, weight: .heavy, design: .rounded))
            Text(String(format: "%.2f s", m.time))
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .monospacedDigit()
            Spacer(minLength: 0)
        }
        .foregroundColor(.black)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Capsule().fill(Theme.orange))
        .transition(.scale(scale: 0.92).combined(with: .opacity))
    }

    private var metricRow: some View {
        HStack(spacing: 0) {
            metricCell(icon: "dot.radiowaves.left.and.right", value: Fmt.accuracy(engine.gpsAccuracy), label: "精度")
            metricCell(icon: "angle", value: Fmt.pct(engine.slope), label: "坡度")
            metricCell(icon: "ruler", value: String(format: "%.1f", engine.distance), label: "距离 m")
            metricCell(icon: "arrow.up.and.down", value: String(format: "%.1f", engine.altGain), label: "高差 m")
        }
    }

    private func metricCell(icon: String, value: String, label: String) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(Theme.dim)
                Text(value)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
            Text(label)
                .font(.system(size: 9))
                .foregroundColor(Theme.dim)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Live speed

    private var speedBlock: some View {
        HStack(alignment: .center, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(Fmt.speed(engine.speedKmh))
                    .font(.system(size: 64, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Theme.text)
                    .shadow(color: .black.opacity(0.6), radius: 8, y: 2)
                Text("km/h")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.text.opacity(0.7))
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 7) {
                Text(String(format: "%.2f G", engine.gLive))
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(engine.gLive < -0.05 ? Theme.blue : Theme.orange)
                GBar(value: engine.gLive)
                    .frame(width: 108, height: 6)
            }
        }
        .padding(.horizontal, 2)
    }

    // MARK: - Chart

    private var chartCard: some View {
        VStack(spacing: 10) {
            PerfChart(samples: engine.samples, target: engine.target, altGain: engine.altGain)
                .frame(height: 200)

            HStack(spacing: 12) {
                legendItem(color: Theme.orange, text: "加速度 (G)")
                legendItem(color: Theme.blue, text: "速度 (km/h)")
                legendItem(color: Theme.green, text: "高度差 (m)")
                Spacer(minLength: 0)
                Text("时间 (秒)")
                    .font(.system(size: 9))
                    .foregroundColor(Theme.dim)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .background(Color.black.opacity(0.44))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.07), lineWidth: 1)
        )
    }

    private func legendItem(color: Color, text: String) -> some View {
        HStack(spacing: 5) {
            Capsule()
                .fill(color)
                .frame(width: 14, height: 2)
            Text(text)
                .font(.system(size: 9))
                .foregroundColor(Theme.dim)
        }
    }

    // MARK: - Splits

    private var splitsCard: some View {
        SplitsTable(splits: engine.splits, target: engine.target)
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 6)
            .background(Color.black.opacity(0.44))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.white.opacity(0.07), lineWidth: 1)
            )
    }

    // MARK: - Bottom bar

    private var buttonTitle: String {
        switch engine.state {
        case .idle: return "开始测量"
        case .armed: return "取消"
        case .running: return "停止并保存"
        case .finished: return "再测一次"
        }
    }

    private var buttonColor: Color {
        switch engine.state {
        case .idle, .finished: return Theme.orange
        case .armed: return Color.white.opacity(0.14)
        case .running: return Theme.red
        }
    }

    private var buttonTextColor: Color {
        switch engine.state {
        case .idle, .finished, .running: return .black
        case .armed: return Theme.text
        }
    }

    private var mainButton: some View {
        Button {
            switch engine.state {
            case .idle, .finished: engine.arm()
            case .armed: engine.reset()
            case .running: engine.finish()
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: engine.state == .running ? "stop.fill" : "flag.checkered")
                    .font(.system(size: 15, weight: .bold))
                Text(startBlocked ? "等待 GPS 定位" : buttonTitle)
                    .font(.system(size: 17, weight: .bold))
            }
            .foregroundColor(buttonTextColor)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(Capsule().fill(startBlocked ? Color.white.opacity(0.14) : buttonColor))
            .overlay(Capsule().stroke(Color.white.opacity(startBlocked ? 0.12 : 0), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(startBlocked)
    }

    private var cameraButton: some View {
        Button {
            settings.cameraEnabled.toggle()
        } label: {
            Image(systemName: settings.cameraEnabled ? "video.fill" : "video.slash.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(settings.cameraEnabled ? Theme.text : Theme.dim)
                .frame(width: 54, height: 54)
                .background(Circle().fill(Color.black.opacity(0.5)))
                .overlay(Circle().stroke(Color.white.opacity(0.12), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var voiceButton: some View {
        Button {
            settings.voiceEnabled.toggle()
            engine.voiceEnabled = settings.voiceEnabled
            if !settings.voiceEnabled { VoiceAnnouncer.shared.stop() }
        } label: {
            Image(systemName: settings.voiceEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(settings.voiceEnabled ? Theme.orange : Theme.dim)
                .frame(width: 54, height: 54)
                .background(Circle().fill(Color.black.opacity(0.5)))
                .overlay(Circle().stroke(Color.white.opacity(0.12), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            LinearGradient(
                colors: [Color.black.opacity(0.0), Color.black.opacity(0.65)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 34)
            .allowsHitTesting(false)

            HStack(spacing: 10) {
                cameraButton
                mainButton
                voiceButton
            }
            .padding(.horizontal, 16)
            .padding(.top, 2)
            .padding(.bottom, 8)
            .background(Color.black.opacity(0.65).ignoresSafeArea(edges: .bottom))
        }
    }

    private var footnote: some View {
        Text("手机固定在车内（竖直或水平均可）。点开始后保持静止片刻，起步瞬间自动计时（加速度突变触发，蠕行不会误触发）。可用系统「屏幕录制」把画面和数据一起录下来。")
            .font(.system(size: 10))
            .foregroundColor(Theme.dim.opacity(0.75))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 8)
            .padding(.top, 2)
    }

    // MARK: - Helpers

    private func applyCameraState() {
        if settings.cameraEnabled {
            camera.requestPermission()
            camera.start()
        } else {
            camera.stop()
        }
    }

    private func updateWeatherIfNeeded() {
        guard let c = engine.coordinate else { return }
        weather.update(lat: c.latitude, lon: c.longitude)
    }
}

/// 纵向加速度条：左半区为减速（蓝），右半区为加速（橙）
struct GBar: View {
    var value: Double

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let clamped = max(-0.5, min(1.5, value.isFinite ? value : 0))
            let zeroX = w * 0.25

            ZStack(alignment: .leading) {
                Capsule().fill(Theme.faint.opacity(0.8))

                if clamped >= 0 {
                    let span = max(2, CGFloat(clamped / 1.5) * (w - zeroX))
                    Capsule()
                        .fill(Theme.orange)
                        .frame(width: span)
                        .offset(x: zeroX)
                } else {
                    let span = max(2, CGFloat(-clamped / 0.5) * zeroX)
                    Capsule()
                        .fill(Theme.blue)
                        .frame(width: min(span, zeroX))
                        .offset(x: max(0, zeroX - span))
                }

                Rectangle()
                    .fill(Color.white.opacity(0.28))
                    .frame(width: 1)
                    .offset(x: zeroX)
            }
        }
    }
}

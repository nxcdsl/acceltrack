import SwiftUI

struct SettingsSheet: View {
    @EnvironmentObject private var engine: SpeedEngine
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.bg.ignoresSafeArea()

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {

                        card("起跑判定") {
                            Text("计时从「起步后前进 X 米」开始。默认 0.3 米（1 英尺），和 Dragy / RaceLogic 口径一致，可以抵消起步瞬间的残余速度与轮胎打滑。")
                                .font(.system(size: 11))
                                .foregroundColor(Theme.dim)
                                .fixedSize(horizontal: false, vertical: true)

                            Picker("", selection: Binding(
                                get: { engine.rollout },
                                set: { engine.rollout = $0 }
                            )) {
                                Text("严格 0 m").tag(0.0)
                                Text("1 英尺 0.3 m").tag(0.3)
                                Text("1 米").tag(1.0)
                            }
                            .pickerStyle(.segmented)
                        }

                        card("开关") {
                            toggleRow("语音播报", isOn: Binding(
                                get: { settings.voiceEnabled },
                                set: {
                                    settings.voiceEnabled = $0
                                    engine.voiceEnabled = $0
                                    if !$0 { VoiceAnnouncer.shared.stop() }
                                }
                            ))
                            Divider().overlay(Theme.faint)
                            toggleRow("摄像头背景", isOn: Binding(
                                get: { settings.cameraEnabled },
                                set: { settings.cameraEnabled = $0 }
                            ))
                        }

                        card("传感器") {
                            row("GPS 定位", String(format: "%.1f 次/秒", engine.gpsHz))
                            row("定位延迟", engine.gpsFixAge > 50 ? "--" : String(format: "%.1f 秒", engine.gpsFixAge))
                            row("定位精度", Fmt.accuracy(engine.gpsAccuracy))
                            row("运动传感器", engine.motionAvailable ? "可用（50 Hz）" : "不可用")
                            Divider().overlay(Theme.faint)
                            Button {
                                engine.recalibrate()
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "arrow.triangle.2.circlepath")
                                    Text("重新校准加速度计")
                                }
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(Theme.orange)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 6)
                            }
                            .buttonStyle(.plain)
                        }

                        card("判定逻辑") {
                            bullet("起跑：纵向加速度先安静，再持续 > 0.12 G 超过 0.25 秒才触发，因此热胎蠕行、怠速溜车不会误开始。")
                            bullet("速度：每次 GPS 定位把速度对齐到 GPS 值，两次定位之间只用加速度积分插值，不会累积漂移。")
                            bullet("成绩：在 0.5 km/h 与目标速度处做线性插值，时间分辨率约 0.02 秒。")
                            bullet("信号门禁：iOS 不开放卫星数量，因此用「水平精度 ≤ 15 m 且连续 3 次定位稳定」作为等效判据；不达标时开始按钮会被锁住，避免用噪声数据跑测试。")
                        }

                        Text("版本 " + Bundle.main.appVersion)
                            .font(.system(size: 10))
                            .foregroundColor(Theme.dim.opacity(0.7))
                    }
                    .padding(16)
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .foregroundColor(Theme.orange)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func card<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(Theme.dim)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card.opacity(0.8))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func row(_ key: String, _ value: String) -> some View {
        HStack {
            Text(key)
                .font(.system(size: 13))
                .foregroundColor(Theme.text)
            Spacer()
            Text(value)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundColor(Theme.dim)
        }
    }

    private func toggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title)
                .font(.system(size: 13))
                .foregroundColor(Theme.text)
        }
        .toggleStyle(SwitchToggleStyle(tint: Theme.orange))
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Circle()
                .fill(Theme.orange.opacity(0.8))
                .frame(width: 4, height: 4)
                .padding(.top, 6)
            Text(text)
                .font(.system(size: 11))
                .foregroundColor(Theme.text.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

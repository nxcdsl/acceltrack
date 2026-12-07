import Foundation
import SwiftUI

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss

    private let items: [(String, String)] = [
        ("1. 固定手机", "把手机竖直或水平固定在车内（支架/杯架），起步前不要用手拿着。运行中不要移动手机。"),
        ("2. 静止校准", "点「开始测量」后保持车辆静止 2-3 秒，App 会自动学习加速度计零偏与安装方向；界面上会显示 GPS 定位频率与延迟。"),
        ("3. 自动计时", "车辆起步、速度超过 0.5 km/h 的瞬间自动开始计时，不需要手动点按，避免反应延迟。"),
        ("4. 到点结束", "速度达到目标（例如 100 km/h）后自动结束并保存成绩，同时给出所有分段的用时、距离与平均 G。起跑速度、定位精度会一起记录，方便核对。")
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.bg.ignoresSafeArea()
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("AccelTrack")
                                .font(.system(size: 22, weight: .bold, design: .rounded))
                                .foregroundColor(Theme.text)
                            Text("GPS + 惯性传感器融合的车载性能计时器 · 摄像头背景 · 语音播报")
                                .font(.system(size: 12))
                                .foregroundColor(Theme.dim)
                        }

                        section("使用步骤") {
                            ForEach(items, id: \.0) { item in
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.0)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundColor(Theme.orange)
                                    Text(item.1)
                                        .font(.system(size: 12))
                                        .foregroundColor(Theme.text.opacity(0.85))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(.bottom, 8)
                            }
                        }

                        section("数据是怎么来的") {
                            bullet("速度：每收到一次 GPS 定位（约 1 Hz，按 timestamp 回推真实采样时刻、补偿系统延迟）就把速度对齐到 GPS 值；两次定位之间只用加速度计 50 Hz 积分做插值，下次定位到达时重新对齐。因此速度不会漂移，也不会出现「跑了却没速度」。")
                            bullet("起跑：不再用「速度超过 1.2 km/h」触发。改为先要求一段安静期，再检测纵向加速度持续 > 0.12 G 超过 0.25 秒；随后还要求速度确实上升，否则自动取消。热胎蠕行、怠速溜车都不会误触发。")
                            bullet("计时零点：默认比加速度起点再往后推 0.3 米（1 英尺 rollout，与 Dragy / RaceLogic 相同口径），起步瞬间的残余速度、轮胎打滑都不会污染成绩。可在「设置 → 起跑判定」改成严格 0 米或 1 米。")
                            bullet("分段表里的「平均 G」= 该区间的速度变化 ÷ 用时 ÷ 9.80665，与厂商公布数据口径一致。")
                        }

                        section("精度说明") {
                            bullet("空旷道路、天空视野良好时，GPS 速度误差约 ±0.2 km/h，成绩重复性通常在 ±0.05 秒内。")
                            bullet("隧道、高楼密集、树荫下 GPS 精度会下降，此时加速度计积分仍然工作，但长时间（>15 秒）可能累积漂移。")
                            bullet("手机若有厚重的金属支架或车载磁吸，可能影响 GPS 天线，请尽量靠近前挡风玻璃。")
                            bullet("开始测试前会检查 GPS 信号：水平精度 ≤ 15 m、连续 3 次定位稳定才解锁开始按钮（iOS 不提供卫星数量，精度就是等效指标）。顶部「优/良/弱」三格就是这个信号等级。")
                            bullet("本 App 仅用于个人性能测试与娱乐，请务必在封闭道路或赛道使用，遵守交通法规。")
                        }

                        Text("版本 " + Bundle.main.appVersion)
                            .font(.system(size: 10))
                            .foregroundColor(Theme.dim.opacity(0.7))
                            .padding(.top, 4)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 16)
                }
            }
            .navigationTitle("说明")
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

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Theme.text)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card.opacity(0.75))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Circle()
                .fill(Theme.orange.opacity(0.8))
                .frame(width: 4, height: 4)
                .padding(.top, 6)
            Text(text)
                .font(.system(size: 12))
                .foregroundColor(Theme.text.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}


extension Bundle {
    var appVersion: String {
        let v = infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.1.0"
        let b = infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }
}

import Foundation
import SwiftUI

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss

    private let items: [(String, String)] = [
        ("1. 固定手机", "把手机竖直或水平固定在车内（支架/杯架），起步前不要用手拿着。运行中不要移动手机。"),
        ("2. 静止校准", "点「开始测量」后，保持车辆静止 3 秒以上，App 会自动学习加速度计的零偏与设备姿态。"),
        ("3. 自动计时", "车辆起步、速度超过 0.5 km/h 的瞬间自动开始计时，不需要手动点按，避免反应延迟。"),
        ("4. 到点结束", "速度达到目标（例如 100 km/h）后自动结束并保存成绩，同时给出所有分段的用时、距离与平均 G。")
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
                            bullet("速度：以 CLLocation 的 GPS 速度（1 Hz）为绝对基准，用加速度计 50 Hz 积分做插值，卡尔曼滤波融合后得到 ~0.02 秒级的时间分辨率。")
                            bullet("时间：在 0.5 km/h 与目标速度两个阈值处做线性插值，因此成绩不受 GPS 1 Hz 刷新率的量化误差影响。")
                            bullet("G 值：把加速度计的 userAcceleration 去掉重力后投影到车辆前进方向，自动校准方向，显示纵向加速/减速。")
                            bullet("分段表里的「平均 G」= 该区间的速度变化 ÷ 用时 ÷ 9.80665，与厂商公布数据口径一致。")
                        }

                        section("精度说明") {
                            bullet("空旷道路、天空视野良好时，GPS 速度误差约 ±0.2 km/h，成绩重复性通常在 ±0.05 秒内。")
                            bullet("隧道、高楼密集、树荫下 GPS 精度会下降，此时加速度计积分仍然工作，但长时间（>15 秒）可能累积漂移。")
                            bullet("手机若有厚重的金属支架或车载磁吸，可能影响 GPS 天线，请尽量靠近前挡风玻璃。")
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

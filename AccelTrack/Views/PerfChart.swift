import SwiftUI

/// 三轴曲线：左轴加速度 (G)，右轴速度 (km/h)，绿色细线为高度差。
struct PerfChart: View {
    let samples: [ChartSample]
    let target: Double
    let altGain: Double

    private let gTop: Double = 1.5
    private let gBot: Double = -0.5

    private var axisMaxSpeed: Double {
        let m = max(samples.map { $0.speed }.max() ?? 0, target)
        if m <= 30 { return 30 }
        return (m / 25.0).rounded(.up) * 25.0
    }

    private var axisMaxTime: Double {
        let m = samples.last?.t ?? 0
        return max(4.0, (m * 1.12).rounded(.up))
    }

    private func gLabel(_ i: Int) -> String {
        let vals: [Double] = [1.5, 1.0, 0.5, 0.0, -0.5]
        return String(format: "%.1f", vals[max(0, min(4, i))])
    }

    private func sLabel(_ i: Int) -> String {
        let v = axisMaxSpeed * (1.0 - Double(i) / 4.0)
        return String(format: "%.0f", v)
    }

    private func tLabel(_ i: Int) -> String {
        let v = axisMaxTime * Double(i) / 4.0
        return String(format: "%.2f", v)
    }

    var body: some View {
        GeometryReader { geo in
            let insetL: CGFloat = 30
            let insetR: CGFloat = 36
            let insetT: CGFloat = 8
            let insetB: CGFloat = 16
            let pw = max(1, geo.size.width - insetL - insetR)
            let ph = max(1, geo.size.height - insetT - insetB)
            let maxT = axisMaxTime
            let maxS = axisMaxSpeed

            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in
                    func px(_ t: Double) -> CGFloat {
                        insetL + CGFloat(max(0, min(t, maxT)) / maxT) * pw
                    }
                    func pyS(_ s: Double) -> CGFloat {
                        insetT + CGFloat(1 - max(0, min(s, maxS)) / maxS) * ph
                    }
                    func pyG(_ g: Double) -> CGFloat {
                        insetT + CGFloat((gTop - max(gBot, min(g, gTop))) / (gTop - gBot)) * ph
                    }

                    // 横向网格
                    for i in 0...4 {
                        let y = insetT + CGFloat(i) * ph / 4
                        var p = Path()
                        p.move(to: CGPoint(x: insetL, y: y))
                        p.addLine(to: CGPoint(x: insetL + pw, y: y))
                        ctx.stroke(p,
                                   with: .color(.white.opacity(i == 4 ? 0.12 : 0.06)),
                                   style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                    }
                    // 纵向网格
                    for i in 0...4 {
                        let x = insetL + CGFloat(i) * pw / 4
                        var p = Path()
                        p.move(to: CGPoint(x: x, y: insetT))
                        p.addLine(to: CGPoint(x: x, y: insetT + ph))
                        ctx.stroke(p,
                                   with: .color(.white.opacity(0.05)),
                                   style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                    }

                    guard samples.count > 1, let lastSample = samples.last else { return }

                    // 速度曲线 + 填充
                    var line = Path()
                    var area = Path()
                    area.move(to: CGPoint(x: px(0), y: insetT + ph))
                    for (i, s) in samples.enumerated() {
                        let pt = CGPoint(x: px(s.t), y: pyS(s.speed))
                        if i == 0 {
                            line.move(to: pt)
                            area.addLine(to: pt)
                        } else {
                            line.addLine(to: pt)
                        }
                    }
                    area.addLine(to: CGPoint(x: px(lastSample.t), y: insetT + ph))
                    area.closeSubpath()
                    ctx.fill(area, with: .linearGradient(
                        Gradient(colors: [Theme.blue.opacity(0.45), Theme.blue.opacity(0.02)]),
                        startPoint: CGPoint(x: 0, y: insetT),
                        endPoint: CGPoint(x: 0, y: insetT + ph)))
                    ctx.stroke(line,
                               with: .color(Theme.blue),
                               style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))

                    // G 值曲线
                    var gLine = Path()
                    for (i, s) in samples.enumerated() {
                        let pt = CGPoint(x: px(s.t), y: pyG(s.g))
                        if i == 0 { gLine.move(to: pt) } else { gLine.addLine(to: pt) }
                    }
                    ctx.stroke(gLine,
                               with: .color(Theme.orange),
                               style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))

                    // 高度差
                    if altGain >= 2 {
                        let vals = samples.map { $0.alt }
                        let lo = vals.min() ?? 0
                        let hi = vals.max() ?? 1
                        let span = max(0.5, hi - lo)
                        var aLine = Path()
                        for (i, s) in samples.enumerated() {
                            let f = (s.alt - lo) / span
                            let y = insetT + ph * 0.9 - CGFloat(f) * ph * 0.8
                            let pt = CGPoint(x: px(s.t), y: y)
                            if i == 0 { aLine.move(to: pt) } else { aLine.addLine(to: pt) }
                        }
                        ctx.stroke(aLine,
                                   with: .color(Theme.green.opacity(0.85)),
                                   style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
                    }

                    // 当前点
                    let c = CGPoint(x: px(lastSample.t), y: pyS(lastSample.speed))
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - 3, y: c.y - 3, width: 6, height: 6)),
                             with: .color(Theme.blue))
                }

                // 左轴（G）
                ForEach(0..<5, id: \.self) { i in
                    Text(gLabel(i))
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(Theme.green.opacity(0.75))
                        .position(x: insetL / 2, y: insetT + CGFloat(i) * ph / 4)
                }
                // 右轴（速度）
                ForEach(0..<5, id: \.self) { i in
                    Text(sLabel(i))
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(Theme.blue.opacity(0.85))
                        .position(x: insetL + pw + insetR / 2, y: insetT + CGFloat(i) * ph / 4)
                }
                // 底部（时间）
                ForEach(0..<5, id: \.self) { i in
                    Text(tLabel(i))
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(Theme.dim)
                        .position(x: insetL + CGFloat(i) * pw / 4, y: insetT + ph + 8)
                }
            }
        }
    }
}

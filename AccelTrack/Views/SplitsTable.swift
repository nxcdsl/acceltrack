import SwiftUI

struct SplitsTable: View {
    let splits: [SplitRecord]
    let target: Double

    private var fromZero: [SplitRecord] {
        splits.filter { $0.from < 0.001 }.sorted { $0.to < $1.to }
    }

    private var midRange: [SplitRecord] {
        splits.filter { $0.from > 0.001 }.sorted { $0.from < $1.from }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text("速度 (km/h)").frame(width: 84, alignment: .leading)
                Text("平均 G").frame(width: 60, alignment: .leading)
                Spacer(minLength: 0)
                Text("距离 (m)").frame(width: 74, alignment: .trailing)
                Text("时间 (s)").frame(width: 64, alignment: .trailing)
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(Theme.dim)
            .padding(.bottom, 8)

            if fromZero.isEmpty && midRange.isEmpty {
                HStack {
                    Text("开始测量后，这里会逐行显示每个速度区间的成绩")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.dim)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 20)
            } else {
                ForEach(Array(fromZero.enumerated()), id: \.element.id) { idx, r in
                    row(r, dashed: false)
                    if idx < fromZero.count - 1 || !midRange.isEmpty {
                        separator
                    }
                }

                if !midRange.isEmpty {
                    HStack(spacing: 6) {
                        Text("中途加速")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(Theme.dim)
                        Rectangle()
                            .fill(Theme.faint.opacity(0.6))
                            .frame(height: 0.5)
                    }
                    .padding(.vertical, 8)

                    ForEach(Array(midRange.enumerated()), id: \.element.id) { idx, r in
                        row(r, dashed: true)
                        if idx < midRange.count - 1 {
                            separator
                        }
                    }
                }
            }
        }
    }

    private var separator: some View {
        Rectangle()
            .fill(Theme.faint.opacity(0.55))
            .frame(height: 0.5)
    }

    private func row(_ r: SplitRecord, dashed: Bool) -> some View {
        let hit = abs(r.to - target) < 0.51 && r.from < 0.001
        return HStack(spacing: 0) {
            Text(r.label)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundColor(hit ? Theme.orange : Theme.text)
                .frame(width: 84, alignment: .leading)

            Text(String(format: "%.2fG", r.avgG))
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundColor(Theme.orange.opacity(hit ? 0.95 : (dashed ? 0.45 : 0.62)))
                .frame(width: 60, alignment: .leading)

            Spacer(minLength: 0)

            Text(String(format: "%.2f", r.distance))
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundColor(dashed ? Theme.text.opacity(0.75) : Theme.text)
                .frame(width: 74, alignment: .trailing)

            Text(String(format: "%.2f", r.time))
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(hit ? Theme.orange : (dashed ? Theme.text.opacity(0.8) : Theme.text))
                .frame(width: 64, alignment: .trailing)
        }
        .padding(.vertical, 10)
    }
}

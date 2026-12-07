import SwiftUI

struct SplitsTable: View {
    let splits: [SplitRecord]
    let target: Double

    private var rows: [SplitRecord] {
        splits.filter { $0.from < 0.001 }.sorted { $0.to < $1.to }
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

            if rows.isEmpty {
                HStack {
                    Text("开始测量后，这里会逐行显示每个速度区间的成绩")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.dim)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 20)
            } else {
                ForEach(rows) { r in
                    row(r)
                    if r.id != rows.last?.id {
                        Rectangle()
                            .fill(Theme.faint.opacity(0.55))
                            .frame(height: 0.5)
                    }
                }
            }
        }
    }

    private func row(_ r: SplitRecord) -> some View {
        let hit = abs(r.to - target) < 0.51
        return HStack(spacing: 0) {
            Text("0-\(Int(r.to))")
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundColor(hit ? Theme.orange : Theme.text)
                .frame(width: 84, alignment: .leading)

            Text(String(format: "%.2fG", r.avgG))
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundColor(Theme.orange.opacity(hit ? 0.95 : 0.62))
                .frame(width: 60, alignment: .leading)

            Spacer(minLength: 0)

            Text(String(format: "%.2f", r.distance))
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundColor(Theme.text)
                .frame(width: 74, alignment: .trailing)

            Text(String(format: "%.2f", r.time))
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(hit ? Theme.orange : Theme.text)
                .frame(width: 64, alignment: .trailing)
        }
        .padding(.vertical, 10)
    }
}

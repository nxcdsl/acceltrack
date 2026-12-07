import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var store: RunStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.bg.ignoresSafeArea()

                if store.runs.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "timer")
                            .font(.system(size: 36))
                            .foregroundColor(Theme.faint)
                        Text("还没有记录")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(Theme.dim)
                        Text("完成一次测量后会自动保存在这里")
                            .font(.system(size: 12))
                            .foregroundColor(Theme.dim.opacity(0.7))
                    }
                } else {
                    List {
                        ForEach(store.runs) { run in
                            NavigationLink {
                                RunDetailView(run: run)
                            } label: {
                                runRow(run)
                            }
                            .listRowBackground(Theme.card)
                            .listRowSeparatorTint(Theme.faint)
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("历史记录")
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

    private func runRow(_ run: RunResult) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(run.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(Theme.text)
                HStack(spacing: 5) {
                    if !run.vehicle.isEmpty {
                        Text(run.vehicle)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(Theme.orange.opacity(0.9))
                        Text("·")
                            .font(.system(size: 11))
                            .foregroundColor(Theme.dim)
                    }
                    Text(Fmt.date(run.date))
                        .font(.system(size: 11))
                        .foregroundColor(Theme.dim)
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 4) {
                Text(Fmt.t(run.time) + " s")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Theme.orange)
                Text("最大 \(String(format: "%.2f", run.maxG)) G")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.dim)
            }
        }
        .padding(.vertical, 6)
    }
}

struct RunDetailView: View {
    let run: RunResult

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 12) {
                    HStack(spacing: 0) {
                        cell("成绩", Fmt.t(run.time), "s", true)
                        divider
                        cell("最大 G", String(format: "%.2f", run.maxG), "G", false)
                        divider
                        cell("极速", String(format: "%.0f", run.topSpeed), "km/h", false)
                    }
                    .padding(.vertical, 12)
                    .background(Theme.card.opacity(0.8))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                    HStack(spacing: 0) {
                        cell("爬升", String(format: "%.1f", run.altitudeGain), "m", false)
                        divider
                        cell("坡度", Fmt.pct(run.slope), "", false)
                        divider
                        cell("定位精度", Fmt.accuracy(run.quality), "", false)
                    }
                    .padding(.vertical, 12)
                    .background(Theme.card.opacity(0.8))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                    PerfChart(samples: run.samples, target: run.target, altGain: run.altitudeGain)
                        .frame(height: 200)
                        .padding(12)
                        .background(Theme.card.opacity(0.8))
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                    SplitsTable(splits: run.splits, target: run.target)
                        .padding(.horizontal, 12)
                        .padding(.top, 12)
                        .padding(.bottom, 6)
                        .background(Theme.card.opacity(0.8))
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                    Text(footerText)
                        .font(.system(size: 10))
                        .foregroundColor(Theme.dim)
                        .padding(.top, 4)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
        .navigationTitle(run.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var footerText: String {
        var parts: [String] = []
        if !run.vehicle.isEmpty { parts.append(run.vehicle) }
        parts.append(Fmt.date(run.date))
        parts.append(run.title)
        return parts.joined(separator: " · ")
    }

    private func cell(_ label: String, _ value: String, _ unit: String, _ highlight: Bool) -> some View {
        VStack(spacing: 4) {
            Text(label)
                .font(.system(size: 11))
                .foregroundColor(Theme.dim)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.system(size: highlight ? 24 : 18, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(highlight ? Theme.orange : Theme.text)
                if !unit.isEmpty {
                    Text(unit)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(Theme.dim)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var divider: some View {
        Rectangle().fill(Theme.faint).frame(width: 1, height: 26)
    }
}

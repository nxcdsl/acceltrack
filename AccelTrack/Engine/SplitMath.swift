import Foundation

enum SplitMath {

    /// 在采样序列里插值求出达到某速度的时刻与距离
    static func crossing(_ speed: Double, samples: [ChartSample]) -> (t: Double, d: Double)? {
        guard let first = samples.first, let last = samples.last else { return nil }
        if speed <= 0 { return (first.t, first.dist) }
        if first.speed >= speed { return (first.t, first.dist) }
        if last.speed < speed { return nil }

        var i = 1
        while i < samples.count {
            let a = samples[i - 1]
            let b = samples[i]
            if a.speed < speed && b.speed >= speed {
                let span = b.speed - a.speed
                let f = span > 0.0001 ? (speed - a.speed) / span : 0.0
                return (a.t + f * (b.t - a.t), a.dist + f * (b.dist - a.dist))
            }
            i += 1
        }
        return nil
    }

    /// 计算所有区间成绩（未达到的区间自动跳过）
    static func compute(samples: [ChartSample], specs: [(Double, Double)]) -> [SplitRecord] {
        guard samples.count > 1 else { return [] }
        var out: [SplitRecord] = []
        for (from, to) in specs {
            guard let a = crossing(from, samples: samples),
                  let b = crossing(to, samples: samples) else { continue }
            let dt = b.t - a.t
            guard dt > 0.02 else { continue }
            let dv = (to - from) / 3.6
            let g = dv / (dt * SpeedEngine.g0)
            out.append(SplitRecord(from: from, to: to, time: dt, distance: max(0, b.d - a.d), avgG: g))
        }
        return out
    }
}

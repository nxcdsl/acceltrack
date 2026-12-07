import Foundation

/// 一次测速采样点（10 Hz 存储，用于画曲线）
struct ChartSample: Codable, Identifiable, Hashable {
    var id: Int
    var t: Double        // 秒，相对起跑
    var speed: Double    // km/h（融合后）
    var g: Double        // 纵向加速度 G
    var alt: Double      // 相对高度 m
    var dist: Double     // 累计距离 m
}

/// 一个区间的成绩
struct SplitRecord: Codable, Identifiable, Hashable {
    var from: Double
    var to: Double
    var time: Double      // 秒
    var distance: Double  // m
    var avgG: Double

    var id: String { "\(Int(from))-\(Int(to))" }
    var label: String { "\(Int(from))-\(Int(to))" }
}

/// 一次完整测量结果
struct RunResult: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var date: Date = Date()
    var target: Double = 100
    var time: Double = 0
    var maxG: Double = 0
    var topSpeed: Double = 0
    var altitudeGain: Double = 0
    var slope: Double = 0
    var quality: Double = 0
    var vehicle: String = ""
    var samples: [ChartSample] = []
    var splits: [SplitRecord] = []

    var title: String { "0-\(Int(target)) km/h" }
}

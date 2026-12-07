import Foundation

enum Fmt {
    private static let df: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm"
        return f
    }()

    /// 秒，两位小数；无效值显示 --.--
    static func t(_ v: Double?) -> String {
        guard let v = v, v.isFinite, v > 0.001 else { return "--.--" }
        return String(format: "%.2f", v)
    }

    static func speed(_ v: Double) -> String {
        let s = v.isFinite ? max(0, v) : 0
        return String(format: "%.0f", s)
    }

    static func g(_ v: Double) -> String {
        String(format: "%.2f G", v.isFinite ? v : 0)
    }

    static func m(_ v: Double) -> String {
        String(format: "%.1f m", v.isFinite ? v : 0)
    }

    static func pct(_ v: Double) -> String {
        String(format: "%+.1f%%", v.isFinite ? v : 0)
    }

    static func date(_ d: Date) -> String {
        df.string(from: d)
    }

    static func accuracy(_ v: Double) -> String {
        guard v > 0 else { return "--" }
        return String(format: "±%.0f m", v)
    }
}

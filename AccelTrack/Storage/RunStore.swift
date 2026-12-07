import Foundation

final class RunStore: ObservableObject {
    @Published private(set) var runs: [RunResult] = []

    private let fileURL: URL

    init() {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        fileURL = dir.appendingPathComponent("acceltrack-runs.json")
        load()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        if let decoded = try? JSONDecoder().decode([RunResult].self, from: data) {
            runs = decoded
        }
    }

    private func save() {
        let enc = JSONEncoder()
        if let data = try? enc.encode(runs) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    func add(_ r: RunResult) {
        runs.insert(r, at: 0)
        if runs.count > 40 {
            runs = Array(runs.prefix(40))
        }
        save()
    }

    func remove(_ id: UUID) {
        runs.removeAll { $0.id == id }
        save()
    }

    func clearAll() {
        runs = []
        save()
    }
}

import Foundation
import CoreLocation
import Combine

/// 通过 Open-Meteo（无需 API Key）获取当前温度 / 湿度 / 风速，供 HUD 显示。
final class WeatherService: ObservableObject {

    struct Snapshot: Equatable {
        var temperature: Double = 0
        var humidity: Double = 0
        var wind: Double = 0
        var code: Int = 0
        var updated: Date = Date()
    }

    @Published var current: Snapshot?
    @Published var place: String = ""

    private var lastFetch = Date.distantPast
    private var lastCoord: CLLocationCoordinate2D?
    private var lastPlace = Date.distantPast
    private var geocoding = false

    func update(lat: Double, lon: Double) {
        let now = Date()
        let moved = lastCoord.map { abs($0.latitude - lat) > 0.02 || abs($0.longitude - lon) > 0.02 } ?? true
        if !moved && now.timeIntervalSince(lastFetch) < 600 { return }
        if moved && now.timeIntervalSince(lastFetch) < 60 { return }
        lastFetch = now
        lastCoord = CLLocationCoordinate2D(latitude: lat, longitude: lon)

        fetchWeather(lat: lat, lon: lon)
        reverseGeocode(lat: lat, lon: lon)
    }

    private func fetchWeather(lat: Double, lon: Double) {
        var comps = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        comps?.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.3f", lat)),
            URLQueryItem(name: "longitude", value: String(format: "%.3f", lon)),
            URLQueryItem(name: "current", value: "temperature_2m,relative_humidity_2m,weather_code,wind_speed_10m"),
            URLQueryItem(name: "timezone", value: "auto")
        ]
        guard let url = comps?.url else { return }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.cachePolicy = .reloadIgnoringLocalCacheData

        URLSession.shared.dataTask(with: req) { [weak self] data, _, _ in
            guard let self = self, let data = data else { return }
            guard let resp = try? JSONDecoder().decode(Response.self, from: data),
                  let cur = resp.current else { return }
            let snap = Snapshot(
                temperature: cur.temperature_2m ?? 0,
                humidity: cur.relative_humidity_2m ?? 0,
                wind: cur.wind_speed_10m ?? 0,
                code: cur.weather_code ?? 0,
                updated: Date()
            )
            DispatchQueue.main.async {
                self.current = snap
            }
        }.resume()
    }

    private func reverseGeocode(lat: Double, lon: Double) {
        guard !geocoding, Date().timeIntervalSince(lastPlace) > 600 else { return }
        geocoding = true
        lastPlace = Date()
        let loc = CLLocation(latitude: lat, longitude: lon)
        CLGeocoder().reverseGeocodeLocation(loc) { [weak self] places, _ in
            guard let self = self else { return }
            self.geocoding = false
            guard let p = places?.first else { return }
            let name = p.locality ?? p.subAdministrativeArea ?? p.administrativeArea ?? ""
            DispatchQueue.main.async {
                self.place = name
            }
        }
    }

    private struct Response: Decodable {
        struct Current: Decodable {
            let temperature_2m: Double?
            let relative_humidity_2m: Double?
            let weather_code: Int?
            let wind_speed_10m: Double?
        }
        let current: Current?
    }
}

enum WeatherCode {
    static func symbol(_ code: Int) -> String {
        switch code {
        case 0: return "sun.max.fill"
        case 1, 2: return "cloud.sun.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51, 53, 55, 56, 57: return "cloud.drizzle.fill"
        case 61, 63, 65, 66, 67: return "cloud.rain.fill"
        case 71, 73, 75, 77: return "cloud.snow.fill"
        case 80, 81, 82: return "cloud.heavyrain.fill"
        case 85, 86: return "cloud.snow.fill"
        case 95, 96, 99: return "cloud.bolt.rain.fill"
        default: return "thermometer"
        }
    }

    static func text(_ code: Int) -> String {
        switch code {
        case 0: return "晴"
        case 1: return "少云"
        case 2: return "多云"
        case 3: return "阴"
        case 45, 48: return "雾"
        case 51, 53, 55, 56, 57: return "毛毛雨"
        case 61, 63, 65, 66, 67: return "雨"
        case 71, 73, 75, 77: return "雪"
        case 80, 81, 82: return "阵雨"
        case 85, 86: return "阵雪"
        case 95, 96, 99: return "雷雨"
        default: return ""
        }
    }
}

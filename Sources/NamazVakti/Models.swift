import CoreLocation
import Foundation

enum Prayer: String, CaseIterable, Codable, Identifiable, Sendable {
    case imsak, gunes, ogle, ikindi, aksam, yatsi

    var id: String { rawValue }

    var name: String {
        switch self {
        case .imsak: "İmsak"
        case .gunes: "Güneş"
        case .ogle: "Öğle"
        case .ikindi: "İkindi"
        case .aksam: "Akşam"
        case .yatsi: "Yatsı"
        }
    }

    /// "İkindi'ye", "Akşam'a" ...
    var dative: String {
        switch self {
        case .imsak: "İmsak'a"
        case .gunes: "Güneş'e"
        case .ogle: "Öğle'ye"
        case .ikindi: "İkindi'ye"
        case .aksam: "Akşam'a"
        case .yatsi: "Yatsı'ya"
        }
    }

    /// Aladhan `timings` anahtarı. Diyanet'in İmsak vakti Aladhan'da `Fajr`'dır.
    var apiKey: String {
        switch self {
        case .imsak: "Fajr"
        case .gunes: "Sunrise"
        case .ogle: "Dhuhr"
        case .ikindi: "Asr"
        case .aksam: "Maghrib"
        case .yatsi: "Isha"
        }
    }

    var symbol: String {
        switch self {
        case .imsak: "moon.haze"
        case .gunes: "sunrise"
        case .ogle: "sun.max"
        case .ikindi: "sun.min"
        case .aksam: "sunset"
        case .yatsi: "moon.stars"
        }
    }
}

struct Coordinate: Codable, Equatable, Sendable {
    let latitude: Double
    let longitude: Double

    init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    init(_ c: CLLocationCoordinate2D) {
        self.init(latitude: c.latitude, longitude: c.longitude)
    }

    /// Metre cinsinden mesafe.
    func distance(to other: Coordinate) -> Double {
        CLLocation(latitude: latitude, longitude: longitude)
            .distance(from: CLLocation(latitude: other.latitude, longitude: other.longitude))
    }
}

struct PrayerDay: Codable, Sendable {
    /// yyyy-MM-dd (konumun saat diliminde)
    let key: String
    let times: [String: Date]
    let hijri: String

    func time(_ prayer: Prayer) -> Date? { times[prayer.rawValue] }
}

struct PrayerMonth: Codable, Sendable {
    let year: Int
    let month: Int
    let coordinate: Coordinate
    /// Aladhan ikindi usulü (0 = Şafii, 1 = Hanefi). Eski kayıtlarda yok → yeniden alınır.
    let school: Int?
    let timezone: String
    let fetchedAt: Date
    let days: [PrayerDay]

    var timeZone: TimeZone { TimeZone(identifier: timezone) ?? .current }
}

struct PrayerEvent: Sendable {
    let prayer: Prayer
    let date: Date
}

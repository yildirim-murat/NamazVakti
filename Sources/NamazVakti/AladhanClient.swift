import Foundation

/// Aladhan aylık takvim istemcisi. Tek istekte bütün ayın vakitlerini alır.
/// Yöntem: Diyanet İşleri Başkanlığı (method=13), İkindi: Şafii / asr-ı evvel (school=0) —
/// Diyanet'in yayımladığı ikindi vaktiyle aynıdır. (Hanefi için school=1.)
enum AladhanClient {
    static let method = 13
    static let school = 0

    private struct Response: Decodable {
        let code: Int
        let data: [Day]
    }

    private struct Day: Decodable {
        struct DateInfo: Decodable {
            struct Gregorian: Decodable { let date: String }
            struct Hijri: Decodable {
                struct Month: Decodable { let number: Int }
                let day: String
                let year: String
                let month: Month
            }
            let gregorian: Gregorian
            let hijri: Hijri
        }
        struct Meta: Decodable { let timezone: String }

        let timings: [String: String]
        let date: DateInfo
        let meta: Meta
    }

    private static let hijriMonths = [
        "Muharrem", "Safer", "Rebiülevvel", "Rebiülahir", "Cemaziyelevvel", "Cemaziyelahir",
        "Receb", "Şaban", "Ramazan", "Şevval", "Zilkade", "Zilhicce",
    ]

    static func fetchMonth(year: Int, month: Int, coordinate: Coordinate) async throws -> PrayerMonth {
        var components = URLComponents(string: "https://api.aladhan.com/v1/calendar/\(year)/\(month)")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.4f", coordinate.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.4f", coordinate.longitude)),
            URLQueryItem(name: "method", value: String(method)),
            URLQueryItem(name: "school", value: String(school)),
        ]
        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 30

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw AppError.message("Aladhan HTTP \(status)")
        }
        let decoded = try JSONDecoder().decode(Response.self, from: data)
        guard decoded.code == 200, let first = decoded.data.first else {
            throw AppError.message("Aladhan boş yanıt döndürdü")
        }

        let timezone = first.meta.timezone
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timezone) ?? .current

        let days: [PrayerDay] = decoded.data.compactMap { day in
            // "14-12-2026"
            let parts = day.date.gregorian.date.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3 else { return nil }
            let (d, m, y) = (parts[0], parts[1], parts[2])

            var times: [String: Date] = [:]
            for prayer in Prayer.allCases {
                // "06:42 (+03)"
                guard let raw = day.timings[prayer.apiKey] else { continue }
                let hm = raw.prefix(5).split(separator: ":").compactMap { Int($0) }
                guard hm.count == 2,
                      let date = calendar.date(from: DateComponents(year: y, month: m, day: d, hour: hm[0], minute: hm[1]))
                else { continue }
                times[prayer.rawValue] = date
            }

            let hijriMonth = hijriMonths.indices.contains(day.date.hijri.month.number - 1)
                ? hijriMonths[day.date.hijri.month.number - 1] : ""
            let hijri = "\(Int(day.date.hijri.day) ?? 0) \(hijriMonth) \(day.date.hijri.year)"

            return PrayerDay(key: String(format: "%04d-%02d-%02d", y, m, d), times: times, hijri: hijri)
        }

        return PrayerMonth(
            year: year,
            month: month,
            coordinate: coordinate,
            school: school,
            timezone: timezone,
            fetchedAt: .now,
            days: days
        )
    }
}

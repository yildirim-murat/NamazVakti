import AppKit
import Combine
import CoreLocation
import Foundation

/// Vakit verisi, konum ve bildirim zamanlaması.
///
/// İstek politikası (Aladhan'a mümkün olduğunca az istek):
/// - Bir ayın vakitleri tek istekte alınır ve diske kaydedilir.
/// - Yeni istek yalnızca: o ayın verisi yoksa, konum 10 km'den fazla değiştiyse
///   veya kullanıcı elle güncelle derse atılır. Ayın son günü bir sonraki ay da alınır.
/// - Başarısız bir istek aynı ay için 30 dakika boyunca tekrarlanmaz.
@MainActor
final class PrayerStore: ObservableObject {
    @Published private(set) var months: [PrayerMonth] = []
    @Published private(set) var autoPlaceName: String?
    @Published private(set) var status: String?
    @Published private(set) var isFetching = false
    @Published private(set) var locationDenied = false
    @Published private(set) var notificationsDenied = false

    let settings: Settings
    let location = LocationProvider()
    let notifier = Notifier()

    static let refetchDistance: Double = 10_000
    private static let retryInterval: TimeInterval = 1800

    private var autoCoordinate: Coordinate? {
        didSet { defaults.set(autoCoordinate.flatMap { try? JSONEncoder().encode($0) }, forKey: "autoCoordinate") }
    }
    private var lastAttempt: [String: Date] = [:]
    private var lastDayKey: String?
    private var cancellables = Set<AnyCancellable>()
    private var minuteTimer: Timer?
    private let defaults = UserDefaults.standard

    private static let cacheURL: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("NamazVakti", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("months.json")
    }()

    init(settings: Settings) {
        self.settings = settings
        autoCoordinate = defaults.data(forKey: "autoCoordinate").flatMap { try? JSONDecoder().decode(Coordinate.self, from: $0) }
        autoPlaceName = defaults.string(forKey: "autoPlaceName")
        if let data = try? Data(contentsOf: Self.cacheURL),
           let cached = try? JSONDecoder().decode([PrayerMonth].self, from: data) {
            months = cached
        }
    }

    // MARK: - Yaşam döngüsü

    func start(useLocation: Bool = true) {
        location.onLocation = { [weak self] in self?.handle($0) }
        location.onAuthorizationChange = { [weak self] in
            guard let self else { return }
            self.locationDenied = self.location.isDenied
            Task { await self.ensureData() }
        }
        locationDenied = location.isDenied
        if useLocation, settings.useAutomaticLocation { location.start() }

        settings.objectWillChange
            .debounce(for: .milliseconds(400), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.settingsChanged() }
            .store(in: &cancellables)

        minuteTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.minuteTick() }
        }

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.location.refresh()
                await self?.ensureData()
            }
        }

        Task {
            await notifier.requestAuthorization()
            notificationsDenied = await notifier.isDenied()
            await ensureData()
        }
    }

    private func settingsChanged() {
        if settings.useAutomaticLocation { location.start() } else { location.stop() }
        Task { await ensureData() }
    }

    private func minuteTick() {
        reschedule()
        let key = Fmt.dayKey(.now, timeZone)
        guard key != lastDayKey else { return }
        lastDayKey = key
        Task { await ensureData() }
    }

    private func handle(_ newLocation: CLLocation) {
        let coordinate = Coordinate(newLocation.coordinate)
        if let old = autoCoordinate, old.distance(to: coordinate) < 1000, autoPlaceName != nil { return }
        autoCoordinate = coordinate
        Task {
            if let name = await Geocoder.name(for: newLocation) {
                autoPlaceName = name
                defaults.set(name, forKey: "autoPlaceName")
            }
            await ensureData()
        }
    }

    // MARK: - Konum

    private var usesAutomaticLocation: Bool {
        settings.useAutomaticLocation && !locationDenied && autoCoordinate != nil
    }

    var activeCoordinate: Coordinate? {
        usesAutomaticLocation ? autoCoordinate : (settings.manualCoordinate ?? autoCoordinate)
    }

    var placeName: String? {
        if usesAutomaticLocation || settings.manualCoordinate == nil { return autoPlaceName }
        return settings.manualCity
    }

    var isAutomatic: Bool { usesAutomaticLocation }

    func searchCity(_ query: String) async -> Bool {
        guard let (coordinate, name) = await Geocoder.search(query) else { return false }
        settings.manualCoordinate = coordinate
        settings.manualCity = name
        await ensureData()
        return true
    }

    // MARK: - Veri

    func ensureData(force: Bool = false) async {
        defer { reschedule() }
        guard let coordinate = activeCoordinate else {
            status = settings.useAutomaticLocation && !locationDenied
                ? "Konum bekleniyor…"
                : "Ayarlardan bir şehir seçin"
            return
        }
        guard !isFetching else { return }
        if status == "Konum bekleniyor…" || status == "Ayarlardan bir şehir seçin" { status = nil }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let now = Date.now
        var needed = [(calendar.component(.year, from: now), calendar.component(.month, from: now))]
        if let days = calendar.range(of: .day, in: .month, for: now),
           calendar.component(.day, from: now) >= days.count,
           let next = calendar.date(byAdding: .month, value: 1, to: now) {
            needed.append((calendar.component(.year, from: next), calendar.component(.month, from: next)))
        }

        for (year, month) in needed {
            let cached = months.contains { $0.year == year && $0.month == month && matches($0, coordinate) }
            if cached && !force { continue }

            let key = "\(year)-\(month)"
            if !force, let last = lastAttempt[key], now.timeIntervalSince(last) < Self.retryInterval { continue }
            lastAttempt[key] = now

            isFetching = true
            do {
                let fetched = try await AladhanClient.fetchMonth(year: year, month: month, coordinate: coordinate)
                months.removeAll { $0.year == year && $0.month == month }
                months.append(fetched)
                months = Array(
                    months
                        .filter { matches($0, coordinate) }
                        .sorted { ($0.year, $0.month) < ($1.year, $1.month) }
                        .suffix(3)
                )
                save()
                status = nil
                Log.write(String(format: "aladhan isteği: %04d-%02d (%.3f, %.3f)%@", year, month, coordinate.latitude, coordinate.longitude, force ? " [elle]" : ""))
            } catch {
                status = "Vakitler alınamadı: \(error.localizedDescription)"
                Log.write("aladhan HATA \(key): \(error.localizedDescription)")
            }
            isFetching = false
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(months) {
            try? data.write(to: Self.cacheURL, options: .atomic)
        }
    }

    // MARK: - Sorgular

    /// Güncel ayarlarla (konum + ikindi usulü) uyumlu kayıt mı?
    private func matches(_ month: PrayerMonth, _ coordinate: Coordinate) -> Bool {
        month.school == AladhanClient.school && month.coordinate.distance(to: coordinate) < Self.refetchDistance
    }

    private var relevantMonths: [PrayerMonth] {
        guard let coordinate = activeCoordinate else { return months }
        let near = months.filter { matches($0, coordinate) }
        return near.isEmpty ? months : near
    }

    var timeZone: TimeZone { relevantMonths.last?.timeZone ?? .current }

    var currentMonth: PrayerMonth? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let now = Date.now
        return relevantMonths.first {
            $0.year == calendar.component(.year, from: now) && $0.month == calendar.component(.month, from: now)
        }
    }

    func events() -> [PrayerEvent] {
        relevantMonths
            .flatMap(\.days)
            .flatMap { day in Prayer.allCases.compactMap { p in day.time(p).map { PrayerEvent(prayer: p, date: $0) } } }
            .sorted { $0.date < $1.date }
    }

    func nextEvent(after now: Date, trackedOnly: Bool) -> PrayerEvent? {
        events().first { $0.date > now && (!trackedOnly || settings.tracked.contains($0.prayer)) }
    }

    func day(for date: Date) -> PrayerDay? {
        let key = Fmt.dayKey(date, timeZone)
        return relevantMonths.lazy.flatMap(\.days).first { $0.key == key }
    }

    // MARK: - Bildirimler

    /// Tanılama modunda (--snapshot) bildirim zamanlanmaz.
    var schedulesNotifications = true

    /// Sıradaki tek bildirimi zamanlar. Her dakika çağrılır; hedef değişmediyse hiçbir şey yapmaz.
    func reschedule() {
        guard schedulesNotifications else { return }
        let earliestFire = Date.now.addingTimeInterval(5)
        let lead = Double(settings.notifyMinutes) * 60
        let next = settings.notifyEnabled
            ? events().first { settings.tracked.contains($0.prayer) && $0.date.addingTimeInterval(-lead) > earliestFire }
            : nil
        notifier.schedule(next: next, minutesBefore: settings.notifyMinutes, timeZone: timeZone, place: placeName)
    }

    func refreshNotificationStatus() async {
        notificationsDenied = await notifier.isDenied()
    }
}

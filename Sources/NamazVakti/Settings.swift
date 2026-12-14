import Foundation

@MainActor
final class Settings: ObservableObject {
    private let defaults = UserDefaults.standard

    /// Vakte bu kadar dakika kala menü çubuğunda geri sayım gösterilir.
    @Published var countdownMinutes: Int {
        didSet { defaults.set(countdownMinutes, forKey: Keys.countdownMinutes) }
    }

    @Published var notifyEnabled: Bool {
        didSet { defaults.set(notifyEnabled, forKey: Keys.notifyEnabled) }
    }

    /// Vakte bu kadar dakika kala bildirim gönderilir.
    @Published var notifyMinutes: Int {
        didSet { defaults.set(notifyMinutes, forKey: Keys.notifyMinutes) }
    }

    /// Geri sayım ve bildirimlerde dikkate alınan vakitler.
    @Published var tracked: Set<Prayer> {
        didSet { defaults.set(tracked.map(\.rawValue), forKey: Keys.tracked) }
    }

    @Published var useAutomaticLocation: Bool {
        didSet { defaults.set(useAutomaticLocation, forKey: Keys.useAutomaticLocation) }
    }

    /// Konum izni yoksa veya otomatik konum kapalıysa kullanılan yedek konum.
    @Published var manualCity: String? {
        didSet { defaults.set(manualCity, forKey: Keys.manualCity) }
    }

    @Published var manualCoordinate: Coordinate? {
        didSet { defaults.set(manualCoordinate.flatMap { try? JSONEncoder().encode($0) }, forKey: Keys.manualCoordinate) }
    }

    private enum Keys {
        static let countdownMinutes = "countdownMinutes"
        static let notifyEnabled = "notifyEnabled"
        static let notifyMinutes = "notifyMinutes"
        static let tracked = "tracked"
        static let useAutomaticLocation = "useAutomaticLocation"
        static let manualCity = "manualCity"
        static let manualCoordinate = "manualCoordinate"
    }

    init() {
        defaults.register(defaults: [
            Keys.countdownMinutes: 60,
            Keys.notifyEnabled: true,
            Keys.notifyMinutes: 15,
            Keys.tracked: Prayer.allCases.map(\.rawValue),
            Keys.useAutomaticLocation: true,
        ])
        countdownMinutes = defaults.integer(forKey: Keys.countdownMinutes)
        notifyEnabled = defaults.bool(forKey: Keys.notifyEnabled)
        notifyMinutes = defaults.integer(forKey: Keys.notifyMinutes)
        tracked = Set((defaults.stringArray(forKey: Keys.tracked) ?? []).compactMap(Prayer.init(rawValue:)))
        useAutomaticLocation = defaults.bool(forKey: Keys.useAutomaticLocation)
        manualCity = defaults.string(forKey: Keys.manualCity)
        manualCoordinate = defaults.data(forKey: Keys.manualCoordinate).flatMap { try? JSONDecoder().decode(Coordinate.self, from: $0) }
    }
}

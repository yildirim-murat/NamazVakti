import CoreLocation
import Foundation

/// Konum takibi: önemli konum değişikliklerini izler (düşük enerji), uyanınca tek seferlik konum ister.
@MainActor
final class LocationProvider: NSObject, CLLocationManagerDelegate {
    var onLocation: ((CLLocation) -> Void)?
    var onAuthorizationChange: (() -> Void)?

    private let manager = CLLocationManager()
    private var running = false

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        manager.distanceFilter = 1000
    }

    var isAuthorized: Bool {
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse: true
        default: false
        }
    }

    var isDenied: Bool {
        switch manager.authorizationStatus {
        case .denied, .restricted: true
        default: false
        }
    }

    func start() {
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else if isAuthorized {
            begin()
        }
    }

    func stop() {
        guard running else { return }
        running = false
        manager.stopMonitoringSignificantLocationChanges()
        manager.stopUpdatingLocation()
    }

    /// Tek seferlik güncel konum (ör. uykudan uyanınca).
    func refresh() {
        guard running, CLLocationManager.significantLocationChangeMonitoringAvailable() else { return }
        manager.requestLocation()
    }

    private func begin() {
        guard !running else { return }
        running = true
        if CLLocationManager.significantLocationChangeMonitoringAvailable() {
            manager.startMonitoringSignificantLocationChanges()
            manager.requestLocation()
        } else {
            manager.startUpdatingLocation()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in self.onLocation?(location) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Log.write("konum hatası: \(error.localizedDescription)")
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            if self.isAuthorized { self.begin() } else { self.stop() }
            self.onAuthorizationChange?()
        }
    }
}

enum Geocoder {
    static func name(for location: CLLocation) async -> String? {
        guard let placemark = try? await CLGeocoder()
            .reverseGeocodeLocation(location, preferredLocale: Fmt.locale).first else { return nil }
        return format(placemark)
    }

    static func search(_ query: String) async -> (Coordinate, String)? {
        guard let placemark = try? await CLGeocoder()
            .geocodeAddressString(query, in: nil, preferredLocale: Fmt.locale).first,
              let location = placemark.location else { return nil }
        return (Coordinate(location.coordinate), format(placemark) ?? query)
    }

    /// "Fatih, İstanbul"
    private static func format(_ placemark: CLPlacemark) -> String? {
        var parts: [String] = []
        for part in [placemark.subAdministrativeArea ?? placemark.locality, placemark.administrativeArea] {
            if let part, !part.isEmpty, !parts.contains(part) { parts.append(part) }
        }
        return parts.isEmpty ? placemark.name : parts.joined(separator: ", ")
    }
}

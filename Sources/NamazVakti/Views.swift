import Combine
import ServiceManagement
import SwiftUI

struct PrayerPanel: View {
    @EnvironmentObject private var store: PrayerStore
    @State private var showSettings = false

    var body: some View {
        Group {
            if showSettings {
                SettingsView { showSettings = false }
            } else {
                // Dakika başlarında yeniden çizilir (saniyelik güncelleme yok).
                TimelineView(.everyMinute) { context in
                    main(now: context.date)
                }
            }
        }
        .padding(14)
        .frame(width: 300)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func main(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Label(store.placeName ?? "Konum bekleniyor…", systemImage: store.isAutomatic ? "location.fill" : "mappin.and.ellipse")
                        .font(.headline)
                        .lineLimit(1)
                    Text(dateLine(now))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "gearshape")
                }
                .buttonStyle(.borderless)
                .help("Ayarlar")
            }

            if let next = store.nextEvent(after: now, trackedOnly: false) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(next.prayer.dative) kalan süre")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(Fmt.remaining(next.date.timeIntervalSince(now)))
                            .font(.system(size: 26, weight: .semibold, design: .rounded).monospacedDigit())
                    }
                    Spacer()
                    Image(systemName: next.prayer.symbol)
                        .font(.system(size: 26))
                        .foregroundStyle(.tint)
                }
                .padding(10)
                .background(.quinary, in: RoundedRectangle(cornerRadius: 10))
            }

            if let day = store.day(for: now) {
                let next = store.nextEvent(after: now, trackedOnly: false)
                VStack(spacing: 2) {
                    ForEach(Prayer.allCases) { prayer in
                        if let time = day.time(prayer) {
                            PrayerRow(
                                prayer: prayer,
                                time: Fmt.time(time, store.timeZone),
                                isNext: next?.prayer == prayer && next.map { Fmt.dayKey($0.date, store.timeZone) } == day.key,
                                isPast: time <= now,
                                isTracked: store.settings.tracked.contains(prayer)
                            )
                        }
                    }
                }
            }

            if let status = store.status {
                Label(status, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            Divider()

            HStack(alignment: .center) {
                Text(dataInfo)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Çıkış") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
                    .controlSize(.small)
            }
        }
    }

    private func dateLine(_ now: Date) -> String {
        let date = Fmt.longDate(now, store.timeZone)
        guard let hijri = store.day(for: now)?.hijri else { return date }
        return "\(date) · \(hijri)"
    }

    private var dataInfo: String {
        guard let month = store.currentMonth else { return "Diyanet İşleri Başkanlığı" }
        return "Diyanet İşleri Başkanlığı\n\(Fmt.monthName(year: month.year, month: month.month)) vakitleri, \(Fmt.shortDateTime(month.fetchedAt))'de alındı"
    }
}

private struct PrayerRow: View {
    let prayer: Prayer
    let time: String
    let isNext: Bool
    let isPast: Bool
    let isTracked: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: prayer.symbol)
                .frame(width: 18)
                .foregroundStyle(isNext ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            Text(prayer.name)
            if !isTracked {
                Image(systemName: "bell.slash")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .help("Geri sayım ve bildirim kapalı")
            }
            Spacer()
            Text(time).monospacedDigit()
        }
        .font(.body.weight(isNext ? .semibold : .regular))
        .foregroundStyle(isPast && !isNext ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
        .padding(.vertical, 4)
        .padding(.horizontal, 8)
        .background(isNext ? AnyShapeStyle(Color.accentColor.opacity(0.18)) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 6))
    }
}

private struct SettingsView: View {
    @EnvironmentObject private var store: PrayerStore
    @EnvironmentObject private var settings: Settings
    @State private var cityQuery = ""
    @State private var searching = false
    @State private var searchFailed = false
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button(action: close) {
                    Label("Geri", systemImage: "chevron.left")
                }
                .buttonStyle(.borderless)
                Spacer()
                Text("Ayarlar").font(.headline)
                Spacer()
                Color.clear.frame(width: 40, height: 1)
            }

            section("Menü çubuğu") {
                Stepper(value: $settings.countdownMinutes, in: 5...240, step: 5) {
                    Text("Vakte \(settings.countdownMinutes) dk kala geri sayım")
                }
            }

            section("Bildirim") {
                Toggle("Bildirim gönder", isOn: $settings.notifyEnabled)
                Stepper(value: $settings.notifyMinutes, in: 1...120) {
                    Text("Vakte \(settings.notifyMinutes) dk kala")
                }
                .disabled(!settings.notifyEnabled)
                if store.notificationsDenied {
                    warning("Bildirim izni kapalı.", button: "Bildirim ayarları") {
                        open("x-apple.systempreferences:com.apple.Notifications-Settings.extension")
                    }
                }
            }

            section("Geri sayım ve bildirimde kullanılan vakitler") {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], alignment: .leading) {
                    ForEach(Prayer.allCases) { prayer in
                        Toggle(prayer.name, isOn: binding(for: prayer))
                            .toggleStyle(.checkbox)
                    }
                }
            }

            section("Konum") {
                Toggle("Otomatik konum", isOn: $settings.useAutomaticLocation)
                if settings.useAutomaticLocation && store.locationDenied {
                    warning("Konum izni yok; yedek şehir kullanılıyor.", button: "Konum ayarları") {
                        open("x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices")
                    }
                }
                HStack {
                    TextField("Yedek şehir / ilçe", text: $cityQuery)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(search)
                    Button(searching ? "…" : "Ara", action: search)
                        .disabled(cityQuery.trimmingCharacters(in: .whitespaces).isEmpty || searching)
                }
                if searchFailed {
                    Text("Şehir bulunamadı.").font(.caption).foregroundStyle(.orange)
                } else if let city = settings.manualCity {
                    Text("Yedek konum: \(city)").font(.caption).foregroundStyle(.secondary)
                }
            }

            section("Genel") {
                Toggle("Oturum açılışında başlat", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        do {
                            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
                HStack {
                    Button(store.isFetching ? "Güncelleniyor…" : "Vakitleri şimdi güncelle") {
                        Task { await store.ensureData(force: true) }
                    }
                    .disabled(store.isFetching)
                    .controlSize(.small)
                    Text("Aladhan'a 1 istek")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .toggleStyle(.checkbox)
        .task { await store.refreshNotificationStatus() }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            content()
        }
    }

    private func warning(_ text: String, button: String, action: @escaping () -> Void) -> some View {
        HStack {
            Label(text, systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(.orange)
            Spacer()
            Button(button, action: action).controlSize(.mini)
        }
    }

    private func binding(for prayer: Prayer) -> Binding<Bool> {
        Binding(
            get: { settings.tracked.contains(prayer) },
            set: { on in
                if on { settings.tracked.insert(prayer) } else { settings.tracked.remove(prayer) }
            }
        )
    }

    private func search() {
        let query = cityQuery.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return }
        searching = true
        searchFailed = false
        Task {
            let ok = await store.searchCity(query)
            searching = false
            searchFailed = !ok
            if ok { cityQuery = "" }
        }
    }

    private func open(_ url: String) {
        if let url = URL(string: url) { NSWorkspace.shared.open(url) }
    }
}

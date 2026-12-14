import AppKit
import Combine
import ServiceManagement
import SwiftUI
import UserNotifications

/// Menü çubuğu öğesi: normalde yalnızca ikon; vakte belirlenen süre kala geri sayım ("İkindi'ye 42:15").
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = Settings()
    private lazy var store = PrayerStore(settings: settings)
    private let popover = NSPopover()
    private var statusItem: NSStatusItem?
    private var ticker: Timer?
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--snapshot"), args.indices.contains(i + 1) {
            snapshot(to: URL(fileURLWithPath: args[i + 1]), dark: args.contains("--dark"))
            return
        }
        // `NamazVakti --login-item on|off`: oturum açılışında başlatmayı terminalden aç/kapat (kaldırma öncesi için).
        if let i = args.firstIndex(of: "--login-item"), args.indices.contains(i + 1) {
            do {
                if args[i + 1] == "on" {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                print("Hata: \(error.localizedDescription)")
            }
            print("Oturum açılışında başlat: \(SMAppService.mainApp.status == .enabled ? "açık" : "kapalı")")
            exit(0)
        }
        if args.contains("--clear-notifications") {
            Task {
                await store.notifier.clearPending()
                exit(0)
            }
            return
        }
        if args.contains("--list-notifications") {
            Task {
                await store.notifier.printAll()
                exit(0)
            }
            return
        }
        if args.contains("--test-notification") {
            Task {
                await store.notifier.sendTest()
                try? await Task.sleep(for: .seconds(3))
                exit(0)
            }
            return
        }

        // Tek kopya: uygulama zaten çalışıyorsa (ör. ikili dosya terminalden doğrudan çalıştırıldıysa) çık.
        let me = ProcessInfo.processInfo.processIdentifier
        let alreadyRunning = NSRunningApplication
            .runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            .contains { $0.processIdentifier != me }
        if alreadyRunning {
            FileHandle.standardError.write(Data("NamazVakti zaten çalışıyor.\n".utf8))
            exit(0)
        }

        UNUserNotificationCenter.current().delegate = store.notifier
        let launchedAtLogin = Self.isLoginItemLaunch

        let hosting = NSHostingController(rootView: PrayerPanel().environmentObject(store).environmentObject(settings))
        hosting.sizingOptions = .preferredContentSize
        popover.contentViewController = hosting
        popover.behavior = .transient
        popover.animates = false

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            let image = NSImage(systemSymbolName: "moon.stars", accessibilityDescription: "Namaz Vakti")
            image?.isTemplate = true
            button.image = image
            button.imagePosition = .imageLeading
            button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            button.target = self
            button.action = #selector(togglePopover)
        }
        statusItem = item

        store.start()

        startMinuteTicker()
        // Veri/ayar değişince ve uykudan uyanınca hemen güncelle.
        Publishers.Merge(store.objectWillChange, settings.objectWillChange)
            .debounce(for: .milliseconds(200), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.updateTitle() }
            .store(in: &cancellables)
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.startMinuteTicker() }
        }

        if !launchedAtLogin {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.showPopover() }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPopover()
        return false
    }

    /// Vakitler tam dakikaya denk geldiği için kalan dakika yalnızca dakika başlarında değişir;
    /// bu yüzden saniyelik değil, dakika başına hizalı bir zamanlayıcı yeterli.
    private func startMinuteTicker() {
        ticker?.invalidate()
        let now = Date.now
        let nextMinute = Calendar.current.nextDate(after: now, matching: DateComponents(second: 0), matchingPolicy: .nextTime)
            ?? now.addingTimeInterval(60)
        let timer = Timer(fire: nextMinute.addingTimeInterval(0.2), interval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateTitle() }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
        updateTitle()
    }

    /// Menü çubuğu: normalde yalnızca ikon; eşik içinde ikonun yanında kalan dakika ("34").
    private func updateTitle() {
        guard let button = statusItem?.button else { return }
        let now = Date.now
        var title = ""
        if let next = store.nextEvent(after: now, trackedOnly: true) {
            let remaining = next.date.timeIntervalSince(now)
            if remaining <= Double(settings.countdownMinutes) * 60 {
                let minutes = Int(remaining / 60)
                title = minutes < 1 ? " <1" : " \(minutes)"
                button.toolTip = "\(next.prayer.dative) \(Fmt.remaining(remaining))"
            } else {
                button.toolTip = "Namaz Vakti"
            }
        }
        if button.title != title { button.title = title }
    }

    @objc private func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
        } else {
            showPopover()
        }
    }

    private func showPopover() {
        guard let button = statusItem?.button, !popover.isShown else { return }
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private static var isLoginItemLaunch: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              event.eventID == kAEOpenApplication else { return false }
        return event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    /// Paneli PNG olarak kaydeder (konum/bildirim başlatmaz): `NamazVakti --snapshot panel.png [--dark]`
    private func snapshot(to url: URL, dark: Bool) {
        store.schedulesNotifications = false
        Task {
            await store.ensureData()
            let content = PrayerPanel()
                .environmentObject(store)
                .environmentObject(settings)
                .background(Color(nsColor: dark ? .black : .windowBackgroundColor).opacity(dark ? 0.85 : 1))
                .environment(\.colorScheme, dark ? .dark : .light)
            let renderer = ImageRenderer(content: content)
            renderer.scale = 2
            if let image = renderer.nsImage,
               let tiff = image.tiffRepresentation,
               let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                try? png.write(to: url)
            }
            exit(0)
        }
    }
}

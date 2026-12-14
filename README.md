# NamazVakti

macOS menü çubuğunda namaz vakitlerini gösteren küçük bir uygulama.

- Menü çubuğunda normalde yalnızca bir ikon (☾) görünür.
- Bir vakte **ayarlanan süre** kala (varsayılan 60 dk) ikonun yanında kalan dakika görünür: `☾ 34` (son dakikada `<1`; üzerine gelince "İkindi'ye 34 dk"). Menü çubuğu saniyede değil, **dakika başlarında** güncellenir.
- Vakte **ayarlanan süre** kala (varsayılan 15 dk) bildirim gelir.
- İkona tıklayınca: konum, miladi/hicri tarih, sıradaki vakte kalan süre ve günün altı vakti.
- Konum otomatik alınır (Konum Servisleri); izin yoksa ayarlardan yedek şehir seçilir.

Vakitler [Aladhan](https://aladhan.com/) üzerinden şu ayarlarla alınır:

| Ayar | Değer |
|---|---|
| Hesaplama yöntemi | Diyanet İşleri Başkanlığı (`method=13`) |
| İkindi | Şafii / asr-ı evvel — gölge = 1 × boy (`school=0`), Diyanet takvimiyle aynı |

> **Not:** Aladhan'ın Diyanet yöntemi yaklaşık bir hesaplamadır ("experimental"); vakitler resmi Diyanet takviminden 1–2 dk farklı olabilir. Hanefi ikindi (gölge = 2 × boy) istenirse `AladhanClient.school = 1` yapılır; bu durumda ikindi Diyanet takviminden ~35–45 dk sonra çıkar. Usul değişince diskteki eski veriler otomatik geçersiz sayılır ve bir kez yeniden alınır.

Vakit eşlemesi: İmsak = `Fajr`, Güneş = `Sunrise`, Öğle = `Dhuhr`, İkindi = `Asr`, Akşam = `Maghrib`, Yatsı = `Isha`.

## Aladhan istek politikası

Amaç mümkün olduğunca az istek atmak:

- Bir ayın bütün vakitleri **tek istekte** alınır (`/v1/calendar/{yıl}/{ay}`) ve `~/Library/Application Support/NamazVakti/months.json` dosyasına kaydedilir.
- Yeni istek yalnızca şu durumlarda atılır:
  - O ayın verisi yoksa (ayda bir; ayın son günü bir sonraki ay da alınır),
  - Konum, verinin alındığı noktadan **10 km'den fazla** uzaklaştıysa,
  - Ayarlardaki **"Vakitleri şimdi güncelle"** düğmesine basılırsa.
- Başarısız bir istek aynı ay için 30 dakika boyunca tekrarlanmaz.
- Uygulamanın yeniden açılması, uykudan uyanma veya gün dönümü istek atmaz (veri diskte varsa).

Atılan her istek günlüğe yazılır:

```bash
cat ~/Library/Logs/NamazVakti.log
```

Konum adı (ör. "Fatih, İstanbul") ve şehir araması Apple'ın kendi servisleriyle yapılır; Aladhan'a istek sayılmaz.

## Gizlilik

- Konumunuz yalnızca vakit hesaplaması için **koordinat** (4 ondalık) olarak Aladhan'a gönderilir; ayda bir veya 10 km'den fazla yer değiştirdiğinizde.
- Konum adı ve şehir araması Apple'ın coğrafi kodlama servisiyle yapılır.
- Son konum, ayarlar ve vakit önbelleği yalnızca bu Mac'te saklanır (`UserDefaults`, `~/Library/Application Support/NamazVakti/`). Hiçbir analitik veya üçüncü taraf servis yoktur.

## Gereksinimler

- macOS 14 (Sonoma) veya üstü
- Xcode veya Xcode Command Line Tools (Swift 5.10+) — `xcode-select --install`

## Kurulum

```bash
git clone https://github.com/yildirim-murat/NamazVakti.git
cd NamazVakti
./build.sh
```

`build.sh` derler, `build/NamazVakti.app` paketini oluşturur (Dock'ta görünmeyen menü çubuğu uygulaması), ad-hoc imzalar, `~/Applications/NamazVakti.app` olarak kurar ve başlatır.

İlk açılışta macOS iki izin ister:

1. **Konum** — vakitlerin bulunduğunuz yere göre hesaplanması için. Vermezseniz ayarlardan yedek şehir seçin.
2. **Bildirimler** — vakit yaklaşınca uyarı için.

İzinleri sonradan *Sistem Ayarları → Gizlilik ve Güvenlik → Konum Servisleri* ve *Sistem Ayarları → Bildirimler* altından değiştirebilirsiniz.

> Uygulama ad-hoc imzalı olduğundan, `./build.sh` ile yeniden derlemeden sonra macOS izinleri tekrar sorabilir.

### Güncelleme

```bash
git pull
./build.sh
```

### Kaldırma

```bash
APP=~/Applications/NamazVakti.app/Contents/MacOS/NamazVakti
pkill -x NamazVakti
"$APP" --login-item off          # "Oturum açılışında başlat" kaydını kaldır
"$APP" --clear-notifications     # sıradaki bekleyen bildirimi sil
rm -rf ~/Applications/NamazVakti.app ~/Library/Application\ Support/NamazVakti ~/Library/Logs/NamazVakti.log
defaults delete io.github.yildirim-murat.NamazVakti
```

Uygulama kimliği (bundle identifier) `io.github.yildirim-murat.NamazVakti`'dir; macOS izinleri, bildirim kayıtları ve ayarlar bu kimliğe bağlıdır.

## Ayarlar

Paneldeki ⚙︎ simgesinden:

| Ayar | Varsayılan | Açıklama |
|---|---|---|
| Geri sayım | 60 dk | Vakte bu kadar kala menü çubuğunda geri sayım görünür |
| Bildirim gönder | Açık | |
| Bildirim zamanı | 15 dk | Vakte bu kadar kala bildirim gelir |
| Kullanılan vakitler | Altısı da | Geri sayım ve bildirimde dikkate alınan vakitler (ör. Güneş kapatılabilir). Kapalı vakitler listede 🔕 ile görünür |
| Otomatik konum | Açık | Kapalıysa veya izin yoksa yedek şehir kullanılır |
| Yedek şehir / ilçe | — | Örn. "Kadıköy, İstanbul" |
| Oturum açılışında başlat | Kapalı | |

macOS'a her seferinde yalnızca **sıradaki tek bildirim** zamanlanır; o gelince bir sonraki zamanlanır. Ayarlar, konum veya veri değiştiğinde yeniden zamanlanır. Bildirim süresini bir vakit için bildirim geldikten sonra kısaltırsanız (ör. 15 → 10 dk) aynı vakit için yeni sürede bir bildirim daha gelir.

macOS bekleyen bildirimleri uygulamanın derlemesine (ad-hoc imzasına) bağlı tutar: yeni bir derleme, eskisinin zamanladığı bildirimleri silemez. Bu yüzden `build.sh`, eski sürümü değiştirmeden önce ona kendi bekleyen bildirimini sildirir (`--clear-notifications`).

## Davranış

- **Uygulama simgesine tıklama** (Finder/Launchpad): pencere açılmaz, menü çubuğundaki panel açılır.
- **Tek kopya**: uygulama çalışırken ikili dosya terminalden doğrudan çalıştırılırsa ikinci bir kopya açılmaz ("NamazVakti zaten çalışıyor.").
- **Oturum açılışında başlatıldığında** panel açılmadan sessizce başlar.
- **Konum takibi**: Konum Servisleri'nin düşük enerjili "önemli konum değişikliği" izlemesi kullanılır; ayrıca Mac uykudan uyanınca konum bir kez yenilenir.

## Sorun giderme

| Durum | Çözüm |
|---|---|
| "Konum bekleniyor…" | Konum izni verildi mi kontrol edin veya ayarlardan yedek şehir seçin. |
| "Konum izni yok; yedek şehir kullanılıyor" | *Konum ayarları* düğmesiyle izni açın. |
| "Bildirim izni kapalı" | *Bildirim ayarları* düğmesiyle NamazVakti için bildirimleri açın. |
| "Vakitler alınamadı" | İnternet bağlantısını kontrol edin; 30 dk sonra otomatik ya da *Vakitleri şimdi güncelle* ile elle tekrar denenir. |

Bildirimin nasıl göründüğünü denemek için test bildirimi göndermek:

```bash
~/Applications/NamazVakti.app/Contents/MacOS/NamazVakti --test-notification
```

Teslim edilmiş ve bekleyen bildirimleri listelemek:

```bash
~/Applications/NamazVakti.app/Contents/MacOS/NamazVakti --list-notifications
```

Paneli PNG olarak kaydetmek (konum/bildirim başlatmaz):

```bash
~/Applications/NamazVakti.app/Contents/MacOS/NamazVakti --snapshot panel.png --dark
```

## Proje yapısı

```
NamazVakti/
├── Package.swift
├── build.sh                    # derle + .app paketi (konum izni açıklamalarıyla) + kur + başlat
├── Resources/
│   ├── AppIcon.icon/           # ikon kaynağı (Icon Composer biçimi)
│   ├── Assets.car              # derlenmiş yerel ikon (Finder ve bildirimlerde görünür)
│   └── AppIcon.icns            # eski macOS sürümleri için yedek ikon
├── scripts/
│   ├── make-icon.swift         # hilal ve yıldızları çizen betik (SF Symbols kullanmaz)
│   └── make-icon.sh            # ikonu yeniden üretir (tam Xcode / actool gerekir)
└── Sources/NamazVakti/
    ├── main.swift              # uygulama girişi (saf AppKit, pencere yok)
    ├── AppDelegate.swift       # menü çubuğu ikonu, geri sayım başlığı, panel
    ├── PrayerStore.swift       # veri, önbellek, istek politikası, sıradaki vakit, bildirim zamanlama
    ├── AladhanClient.swift     # Aladhan aylık takvim istemcisi
    ├── Location.swift          # Konum Servisleri ve Apple coğrafi kodlama
    ├── Notifier.swift          # bildirim izni ve zamanlama
    ├── Settings.swift          # kullanıcı ayarları (UserDefaults)
    ├── Models.swift            # vakit, gün, ay, koordinat modelleri
    ├── Views.swift             # SwiftUI panel ve ayarlar
    └── Helpers.swift           # günlük, tarih/saat biçimlendirme
```

## Lisans

[MIT](LICENSE) © 2026 Murat YILDIRIM

Vakit verileri [Aladhan](https://aladhan.com/) API'sinden alınır. Bu proje Aladhan veya Diyanet İşleri Başkanlığı ile bağlantılı değildir.

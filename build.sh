#!/bin/zsh
# Derler, .app paketi oluşturur ve ~/Applications'a kurup başlatır.
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="NamazVakti"
BUNDLE_ID="io.github.yildirim-murat.NamazVakti"
DEST="$HOME/Applications/$APP_NAME.app"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/$APP_NAME"

APP="build/$APP_NAME.app"
# Her derlemede artan sürüm numarası: sistemin ikon ve uygulama kaydı önbelleklerini yeniler.
BUILD_NUMBER="$(date +%Y%m%d%H%M)"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$APP_NAME"
cp Resources/AppIcon.icns Resources/Assets.car "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>$APP_NAME</string>
    <key>CFBundleDisplayName</key><string>Namaz Vakti</string>
    <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
    <key>CFBundleExecutable</key><string>$APP_NAME</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleIconName</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSLocationUsageDescription</key><string>Namaz vakitlerini bulunduğunuz konuma göre hesaplamak için kullanılır.</string>
    <key>NSLocationWhenInUseUsageDescription</key><string>Namaz vakitlerini bulunduğunuz konuma göre hesaplamak için kullanılır.</string>
</dict>
</plist>
EOF

codesign --force --sign - "$APP"

pkill -x "$APP_NAME" 2>/dev/null && sleep 1 || true

# macOS bekleyen bildirimleri derlemeye (ad-hoc imzaya) bağlı tutar; yeni derleme eskisininkileri silemez.
# Bu yüzden değiştirmeden önce eski derlemeye kendi bekleyen bildirimini sildiriyoruz.
OLD_BIN="$DEST/Contents/MacOS/$APP_NAME"
if [ -x "$OLD_BIN" ] && grep -q -a -- "--clear-notifications" "$OLD_BIN"; then
    "$OLD_BIN" --clear-notifications || true
fi

mkdir -p "$HOME/Applications"
rm -rf "$DEST"
cp -R "$APP" "$DEST"
# İkon değişikliklerinin (Finder, bildirimler) hemen görünmesi için yeniden kaydet.
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST" 2>/dev/null || true
open "$DEST"
echo "Kuruldu: $DEST"

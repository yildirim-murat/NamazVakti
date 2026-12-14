#!/bin/zsh
# Uygulama ikonunu yeniden üretir (tam Xcode gerekir: actool).
#   Resources/AppIcon.icon   → kaynak (Icon Composer biçimi; ön katman make-icon.swift ile çizilir)
#   Resources/Assets.car     → derlenmiş yerel ikon (CFBundleIconName)
#   Resources/AppIcon.icns   → eski macOS sürümleri için yedek (CFBundleIconFile)
# Derlenmiş dosyalar depoda tutulur; build.sh yalnızca kopyalar.
set -euo pipefail
cd "$(dirname "$0")/.."

swift scripts/make-icon.swift Resources/AppIcon.icon/Assets/moon.png --layer

OUT="$(mktemp -d)"
xcrun actool Resources/AppIcon.icon --compile "$OUT" --app-icon AppIcon --platform macosx \
    --minimum-deployment-target 14.0 --output-partial-info-plist "$OUT/partial.plist" >/dev/null
cp "$OUT/Assets.car" "$OUT/AppIcon.icns" Resources/
rm -rf "$OUT"
echo "Üretildi: Resources/Assets.car, Resources/AppIcon.icns"

#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/{sparkle,AppIcon.iconset} dist
if [ ! -f build/Sparkle.tar.xz ]; then
  curl -fLsS --retry 3 https://github.com/sparkle-project/Sparkle/releases/download/2.11.0/Sparkle-2.11.0.tar.xz -o build/Sparkle.tar.xz
fi
echo '34940e60a4f8a0b1c3bcbb8a6ecc15a0708b55d0b667e9a3bfc732df354bb89e  build/Sparkle.tar.xz' | shasum -a 256 -c -
tar xf build/Sparkle.tar.xz -C build/sparkle
for n in 16 32 128 256 512; do
  for scale in 1 2; do
    suffix=""
    if [ "$scale" = 2 ]; then suffix=@2x; fi
    sips -Z $((n*scale)) Media/Icon.png --out "build/AppIcon.iconset/icon_${n}x${n}${suffix}.png" >/dev/null
  done
done
iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
python3 tools/project.py
xcodegen generate --spec project.json
runbuild() {
  local opt="-O"
  if [ "${HOME_TEST:-}" = true ]; then opt="-Onone"; fi
  xcodebuild -project MadeThisHome.xcodeproj -scheme "$1" -configuration Release -destination "generic/platform=$2" \
    -derivedDataPath "$PWD/build/Derived$1" ENABLE_DEBUG_DYLIB=NO CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO ONLY_ACTIVE_ARCH=NO SWIFT_OPTIMIZATION_LEVEL="$opt" build
}
work=$(mktemp -d)
products="$PWD/build/DerivedPhone/Build/Products"
runbuild Desktop macOS &
macbuild=$!
runbuild Phone iOS
mkdir "$work/Payload"
ditto "$products/Release-iphoneos/MadeThisHome.app" "$work/Payload/MadeThisHome.app"
test -x "$work/Payload/MadeThisHome.app/PlugIns/PhoneWidget.appex/PhoneWidget"
ditto -c -k --keepParent --norsrc "$work/Payload" "$work/MadeThisHome.ipa"
unzip -tq "$work/MadeThisHome.ipa"
mv "$work/MadeThisHome.ipa" dist/
wait "$macbuild"
products="$PWD/build/DerivedDesktop/Build/Products"
mac="$products/Release/MadeThisHome.app"
ext="$mac/Contents/PlugIns/DesktopWidget.appex"
test -x "$ext/Contents/MacOS/DesktopWidget"
codesign --force --deep --sign - "$mac/Contents/Frameworks/Sparkle.framework"
if [ -z "${MAC_GROUP:-}" ]; then
  /usr/libexec/PlistBuddy -c 'Delete :com.apple.security.application-groups' build/DesktopWidget.entitlements
fi
codesign --force --sign - --entitlements build/DesktopWidget.entitlements "$ext"
if [ -n "${MAC_GROUP:-}" ]; then
  codesign --force --sign - --entitlements build/Desktop.entitlements "$mac"
else
  codesign --force --sign - "$mac"
fi
codesign --verify --deep --strict "$mac"
ditto -c -k --keepParent "$mac" "$work/MadeThisHome-Mac.zip"
mv "$work/MadeThisHome-Mac.zip" dist/

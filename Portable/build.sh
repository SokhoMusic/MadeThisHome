#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
T=${MTH_SDK:-/tmp/mth}
D=$(mktemp -d)
trap 'rm -rf "$D"' EXIT
export JAVA_HOME="$T/jdk" PATH="$T/jdk/bin:$T/build/android-15:$PATH"
V=$(cat build-version.txt)
CLIENT=$(cat ../YandexClientID.txt)
CODE=$(echo "$V"|awk -F. '{print $1*1000000+$2*1000+$3}')
mkdir -p "$D"/{assets,res/drawable,classes,win} ../dist
convert ../Media/Icon.png -resize 256x256 "$D/res/drawable/icon.png"
convert "$D/res/drawable/icon.png" -define icon:auto-resize=256,128,64,48,32,16 "$D/icon.ico"
python3 - "$D" "$V" <<'PY'
from pathlib import Path
import sys,base64
d=Path(sys.argv[1])
html=Path('ui/index.html').read_text().replace('__VERSION__',sys.argv[2]).replace('__SCRIPT__',Path('ui/demo.js').read_text()+'\n'+Path('ui/app.js').read_text()).replace('__STYLE__',Path('ui/style.css').read_text()).replace('__ICON__',base64.b64encode((d/'res/drawable/icon.png').read_bytes()).decode())
(d/'assets/app.html').write_text(html)
PY
cp ui/callback.html "$D/assets/"
sed "s/__CLIENT__/$CLIENT/g" windows/Main.cs > "$D/Main.cs"
FX="$T/fx/build/.NETFramework/v4.8"
cp "$T/edge/lib/net462/"Microsoft.Web.WebView2.{Core,WinForms}.dll "$T/edge/runtimes/win-x64/native/WebView2Loader.dll" "$D/win/"
cp "$T/edge/LICENSE.txt" "$T/edge/NOTICE.txt" ../LICENSE "$D/win/"
"$T/net/dotnet" "$T/roslyn/tasks/netcore/bincore/csc.dll" -nologo -nostdlib -target:winexe -optimize+ -platform:x64 -win32icon:"$D/icon.ico" -out:"$D/win/MadeThisHome.exe" -resource:"$D/assets/app.html",app.html -resource:"$D/assets/callback.html",callback.html -r:"$FX"/{mscorlib,System,System.Core,System.Security,System.Web.Extensions,System.Drawing,System.Windows.Forms,System.Net.Http}.dll -r:"$D/win"/Microsoft.Web.WebView2.{Core,WinForms}.dll "$D/Main.cs"
cp windows/App.config "$D/win/MadeThisHome.exe.config"
rm -f ../dist/MadeThisHome-Windows.zip
zip -qj ../dist/MadeThisHome-Windows.zip "$D/win/"*
A="$T/platform/android-35/android.jar"
sed "s/__VERSION__/$V/g;s/__CODE__/$CODE/g" android/AndroidManifest.xml > "$D/AndroidManifest.xml"
sed "s/__CLIENT__/$CLIENT/g" android/Main.java > "$D/Main.java"
aapt2 compile --dir "$D/res" -o "$D/res.zip"
aapt2 link -I "$A" -A "$D/assets" --manifest "$D/AndroidManifest.xml" -o "$D/raw.apk" "$D/res.zip"
javac -source 8 -target 8 -bootclasspath "$A:$T/build/android-15/core-lambda-stubs.jar" -d "$D/classes" "$D/Main.java"
d8 --min-api 28 --lib "$A" --output "$D" "$D/classes/home/madethis/mobile/"*.class
zip -qj "$D/raw.apk" "$D/classes.dex"
zipalign -f 4 "$D/raw.apk" "$D/aligned.apk"
apksigner sign --v4-signing-enabled false --ks "$MTH_KEYSTORE" --ks-pass file:"$MTH_PASSWORD_FILE" --out ../dist/MadeThisHome.apk "$D/aligned.apk"
apksigner verify --verbose ../dist/MadeThisHome.apk

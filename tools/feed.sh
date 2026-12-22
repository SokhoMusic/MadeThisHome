#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -z "${SPARKLE_PUBLIC_KEY:-}" && -z "${SPARKLE_PRIVATE_KEY:-}" ]]; then exit 0; fi
: "${SPARKLE_PRIVATE_KEY:?Missing private key}"
: "${SPARKLE_PUBLIC_KEY:?Missing public key}"
version=$(cat VERSION)
attrs=$(printf '%s' "$SPARKLE_PRIVATE_KEY" | build/sparkle/bin/sign_update --ed-key-file - dist/MadeThisHome-Mac.zip)
cat > dist/appcast.xml <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
<channel><title>Made This Home</title><item>
<title>Made This Home $version</title>
<sparkle:version>$version</sparkle:version>
<sparkle:shortVersionString>$version</sparkle:shortVersionString>
<sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
<enclosure url="https://github.com/SokhoMusic/MadeThisHome/releases/download/v$version/MadeThisHome-Mac.zip" $attrs type="application/octet-stream"/>
</item></channel></rss>
XML

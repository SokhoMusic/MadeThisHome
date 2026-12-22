#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -z "${SPARKLE_PRIVATE_KEY:-}" ]; then
  echo "Publish appcast.xml from the trusted signing workspace."
  exit 0
fi
printf '%s' "$SPARKLE_PRIVATE_KEY" | python3 tools/sign_feed.py /dev/stdin
git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
git add appcast.xml
git diff --cached --quiet && exit 0
git commit -m "Publish signed Mac feed for $(cat VERSION)"
git push origin HEAD:main

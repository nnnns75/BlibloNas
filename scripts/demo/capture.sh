#!/bin/bash
# Captures d'écran du README, dans les simulateurs (sur GitHub Actions, voir screenshots.yml).
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p docs/screenshots

device() {
  xcrun simctl list devices available -j | python3 -c '
import json, sys
platform, prefix = sys.argv[1], sys.argv[2]
for runtime, devices in sorted(json.load(sys.stdin)["devices"].items(), reverse=True):
    if "SimRuntime." + platform + "-" in runtime:
        for d in devices:
            if d["name"].startswith(prefix):
                print(d["udid"]); sys.exit()
sys.exit("aucun simulateur " + prefix)' "$1" "$2"
}

capture() { # plateforme sdk udid préfixe taille écran...
  local platform=$1 sdk=$2 udid=$3 prefix=$4 size=$5
  shift 5
  xcodebuild -project BlibloNas.xcodeproj -scheme "BlibloNas-$platform" -configuration Debug -sdk "$sdk" \
    -destination "id=$udid" -derivedDataPath "build/sim-$platform" CODE_SIGNING_ALLOWED=NO build > "sim-$platform.log" 2>&1 \
    || { grep -E "error:" "sim-$platform.log" | sort -u | head -10 | sed 's/^/::error::/'; exit 1; }
  xcrun simctl bootstatus "$udid" -b
  xcrun simctl status_bar "$udid" override --time 9:41 --batteryLevel 100 2>/dev/null || true
  xcrun simctl install "$udid" "build/sim-$platform/Build/Products/Debug-$sdk/BlibloNas.app"
  python3 scripts/demo/seed.py "$(xcrun simctl get_app_container "$udid" app.bliblonas.essai data)"
  for screen in "$@"; do
    xcrun simctl terminate "$udid" app.bliblonas.essai 2>/dev/null || true
    xcrun simctl launch "$udid" app.bliblonas.essai -demoScreen "$screen"
    sleep 12
    xcrun simctl io "$udid" screenshot "docs/screenshots/$prefix-$screen.png"
    sips -Z "$size" "docs/screenshots/$prefix-$screen.png" >/dev/null
  done
  xcrun simctl shutdown "$udid"
}

capture iOS iphonesimulator "$(device iOS 'iPhone 16')" iphone 1400 profils accueil bibliotheque fiche dossiers
capture iOS iphonesimulator "$(device iOS 'iPad Pro')" ipad 1600 accueil
capture tvOS appletvsimulator "$(device tvOS 'Apple TV')" tv 1600 profils accueil bibliotheque fiche

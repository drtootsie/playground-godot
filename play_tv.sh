#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TV_IP="${1:-}"

if [[ -z "$TV_IP" ]]; then
  TV_IP="$(adb mdns services 2>/dev/null | awk '/_adb-tls-connect\._tcp/ && /09181HFDD0JBCE/ {split($3, a, ":"); print a[1]; exit}')"
fi

if [[ -z "$TV_IP" ]]; then
  echo "Usage: $0 <GOOGLE_TV_IP>"
  echo "Could not auto-detect Chromecast on mDNS."
  exit 1
fi

echo "Launching Living Room Playground on Google TV ($TV_IP)..."
TV_SERIAL="$(adb mdns services 2>/dev/null | awk '/_adb-tls-connect\._tcp/ && /09181HFDD0JBCE/ {print $1 "._adb-tls-connect._tcp"; exit}')"
if [[ -n "$TV_SERIAL" ]]; then
  adb -s "$TV_SERIAL" shell monkey -p com.pepperpancoast.playgroundgodot -c android.intent.category.LEANBACK_LAUNCHER 1 >/dev/null || true
fi

echo "Starting laptop webcam bridge -> $TV_IP:4242 (Ctrl+C to stop)..."
exec python3 "$DIR/vision/vision_bridge.py" --host "$TV_IP" --no-preview

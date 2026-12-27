#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TV_IP="${1:-}"
TV_SERIAL="${TV_SERIAL:-}"

if [[ -z "$TV_SERIAL" ]]; then
  TV_SERIAL="$(adb devices -l 2>/dev/null | awk '/model:Chromecast/ || /sabrina/ {print $1; exit}')"
fi

if [[ -z "$TV_IP" && -n "$TV_SERIAL" ]]; then
  if [[ "$TV_SERIAL" == *":"* ]]; then
    TV_IP="${TV_SERIAL%%:*}"
  else
    BASE_ID="${TV_SERIAL%%.*}"
    TV_IP="$(adb mdns services 2>/dev/null | awk -v id="$BASE_ID" '$1 == id && /_adb-tls-connect\._tcp/ {split($3, a, ":"); print a[1]; exit}')"
  fi
fi

if [[ -z "$TV_IP" ]]; then
  echo "Usage: $0 <GOOGLE_TV_IP>"
  echo "Could not auto-detect Google TV / Chromecast over ADB."
  exit 1
fi

echo "Launching Living Room Playground on Google TV ($TV_IP)..."
if [[ -n "$TV_SERIAL" ]]; then
  adb -s "$TV_SERIAL" shell monkey -p com.pepperpancoast.playgroundgodot -c android.intent.category.LEANBACK_LAUNCHER 1 >/dev/null || true
fi

echo "Starting laptop webcam bridge -> $TV_IP:4242 (Ctrl+C to stop)..."
exec python3 "$DIR/vision/vision_bridge.py" --host "$TV_IP" --no-preview

#!/usr/bin/env bash
set -euo pipefail

apk=${1:?Pass the demo debug APK}
app=app.zeepnotti.nativescript.demo
log=$(mktemp)
trap 'rm -f "$log"' EXIT

adb -e install -r "$apk"
adb -e shell am force-stop "$app"
adb -e shell am start -W -n "$app/com.tns.NativeScriptActivity"

# Use the new app process so a previous launch cannot satisfy this smoke test.
pid=
for ((attempt = 0; attempt < 90; attempt++)); do
  if [[ -z "$pid" ]]; then
    pid=$(adb -e shell pidof -s "$app" | tr -d '\r') || true
  fi
  if [[ -n "$pid" ]]; then
    adb -e logcat -d --pid="$pid" > "$log"
    if grep -Eq 'FATAL EXCEPTION|\[notti-demo\] (smoke run failed|launch events failed)' "$log"; then
      break
    fi
    if grep -Fq '[notti-demo] smoke run done' "$log"; then
      for message in 'Notti.initialize returned' 'listeners added (4)' 'getInitialNotificationClick -> null' 'listeners removed (4)' 'addListeners ok'; do
        grep -F "[notti-demo] $message" "$log" || { echo "Missing demo output: $message" >&2; exit 1; }
      done
      if ! awk '
        /\[notti-demo\] listeners removed \(4\)/ { removed = 1 }
        removed && /\[notti-demo\] listeners added \(4\)/ { added_again = 1 }
        END { exit !added_again }
      ' "$log"; then
        echo 'Expected four listeners to be registered again after removal.' >&2
        exit 1
      fi
      exit 0
    fi
    if ! adb -e shell pidof -s "$app" >/dev/null; then break; fi
  fi
  sleep 1
done

echo 'Android demo failed to complete its native smoke run.' >&2
if [[ -s "$log" ]]; then tail -120 "$log" >&2; else adb -e logcat -b crash -d -t 80 >&2; fi
exit 1

#!/usr/bin/env bash
set -euo pipefail

# Requires one attached Android device with Luqma installed.
app=com.example.luqma_app
action=FLUTTER_NOTIFICATION_CLICK
category=android.intent.category.DEFAULT
resolve=$(adb shell cmd package resolve-activity --brief -a "$action" -c "$category" -p "$app" | tr -d '\r')
grep -Eq "^com\.example\.luqma_app/(\.MainActivity|com\.example\.luqma_app\.MainActivity)$" <<< "$resolve"

adb shell input keyevent KEYCODE_HOME
adb shell am kill "$app"
if adb shell pidof "$app" | grep -q '[0-9]'; then
  echo 'Luqma is still running. Dismiss it from Recents and retry.' >&2
  exit 1
fi

launch() {
  adb shell am start -W -f 0x14000000 -a "$action" -c "$category" -p "$app"
  local activities
  activities=$(adb shell dumpsys activity activities)
  grep -Eq '(mResumedActivity|topResumedActivity).*com\.example\.luqma_app/(\.MainActivity|com\.example\.luqma_app\.MainActivity)' <<< "$activities"
}

# Synthetic intents exercise Android's native resolution without Firebase data.
launch
cold_process=$(adb shell pidof "$app" | tr -d '\r')
test -n "$cold_process"

adb shell input keyevent KEYCODE_HOME
launch
test "$(adb shell pidof "$app" | tr -d '\r')" = "$cold_process"

#!/usr/bin/env bash
set -euo pipefail

# Requires one attached Android device with the Luqma debug build installed.
app=com.example.luqma_app
activity="$app/.MainActivity"

adb shell input keyevent KEYCODE_HOME
adb shell am kill "$app"
if adb shell pidof "$app" | grep -q '[0-9]'; then
  echo 'Luqma is still running. Dismiss it from Recents and retry.' >&2
  exit 1
fi

since=$(adb shell "date '+%m-%d %H:%M:%S.000'" | tr -d '\r')
adb shell am start -W -n "$activity" -a android.intent.action.MAIN \
  -c android.intent.category.LAUNCHER
adb shell input keyevent KEYCODE_HOME
# Exercise intent delivery without impersonating a real Firebase notification.
adb shell am start -W --activity-single-top -n "$activity" \
  -a android.intent.action.MAIN -c android.intent.category.LAUNCHER \
  --es google.message_id luqma-native-smoke-test

trace=$(adb logcat -d -T "$since" -s LuqmaFcmIntent:D)
printf '%s\n' "$trace"
grep -q 'onCreate action=MAIN hasFcmMessageId=false' <<< "$trace"
grep -q 'onNewIntent action=MAIN hasFcmMessageId=true' <<< "$trace"

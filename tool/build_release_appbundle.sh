#!/usr/bin/env bash
# Build a store-bound Android App Bundle with Dart obfuscation.
# Debug symbols are written under build/symbols and must not be committed.
set -euo pipefail

cd "$(dirname "$0")/.."

if [[ ! -f android/key.properties ]]; then
  echo "Refusing to build: android/key.properties is missing." >&2
  echo "A bundle signed with the debug key is not a production artifact." >&2
  echo "Copy android/key.properties.example, fill it locally, and retry." >&2
  exit 1
fi

mkdir -p build/symbols/android
flutter build appbundle --release \
  --obfuscate \
  --split-debug-info=build/symbols/android

echo "App bundle written. Keep build/symbols/android outside the repository."

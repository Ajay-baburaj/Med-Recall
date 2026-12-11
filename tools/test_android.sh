#!/usr/bin/env bash
set -euo pipefail

serial=${1:?Usage: bash tools/test_android.sh emulator-5554}
if [[ "$serial" != emulator-* ]]; then
  echo "Select the dedicated Android test emulator." >&2
  exit 2
fi
cd "$(dirname "$0")/.."
export ORG_GRADLE_PROJECT_medrecallInstrumented=true
abi=$(adb -s "$serial" shell getprop ro.product.cpu.abi | tr -d '\r')
case "$abi" in
  arm64-v8a) platform=android-arm64 ;;
  armeabi-v7a) platform=android-arm ;;
  x86_64) platform=android-x64 ;;
  *) echo "Unsupported Android test emulator ABI: $abi" >&2; exit 2 ;;
esac
export ORG_GRADLE_PROJECT_medrecallTestAbi="$abi"
# Flutter 3.38.7 chooses the teardown package before starting its own build.
# Give it an instrumented manifest even when the last APK was a personal build.
flutter build apk --debug --target-platform="$platform" --target=integration_test/study_flow_test.dart
sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:?Set ANDROID_HOME to the Android SDK directory.}}
package=$("$sdk/cmdline-tools/latest/bin/apkanalyzer" manifest application-id build/app/outputs/flutter-apk/app-debug.apk)
if [[ "$package" != app.medrecall.medrecall.instrumented ]]; then
  echo "Unexpected integration APK package: $package" >&2
  exit 1
fi
flutter test --no-pub integration_test/study_flow_test.dart -d "$serial" --reporter expanded

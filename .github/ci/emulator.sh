#!/bin/sh
# Runs both emulator tests, keeps the real exit code, and turns failure lines into annotations.
cd app
adb shell settings put secure show_ime_with_hard_keyboard 1
printf 'Native IME setup: '
adb shell settings get secure default_input_method
adb shell ime list -s
adb shell settings get secure show_ime_with_hard_keyboard
# Gradle resolves the Flutter plugin's classpath from Maven Central, which answers
# 429 under load. Resolve it once here with the same bounded retry the app and
# bundle jobs already use (30s then 60s), so a rate-limited first drive cannot
# kill the job. Only a 429 is retried; any other build failure fails at once.
attempt=1
code=0
while [ $attempt -le 3 ]; do
  flutter build apk --debug --no-pub > /tmp/gradle_warmup.log 2>&1
  code=$?
  if [ $code -eq 0 ]; then break; fi
  if ! grep -q "status code 429" /tmp/gradle_warmup.log || [ $attempt -eq 3 ]; then break; fi
  echo "Maven 429 while resolving Gradle plugins, waiting $((attempt*30))s before retrying"
  sleep $((attempt*30))
  attempt=$((attempt+1))
done
if [ $code -ne 0 ]; then
  tail -40 /tmp/gradle_warmup.log | cut -c1-280 | sed 's/%/%25/g' | while read -r l; do echo "::error title=gradle warmup::$l"; done
  exit $code
fi

rc=0
for t in ${NATIVE_FLOW_TARGETS:-smoke signed_in flows native_media upload_retry}; do
  extra=""
  if [ "$t" = signed_in ] || [ "$t" = flows ] || [ "$t" = native_media ]; then
    extra="--dart-define=API_BASE_URL=http://10.0.2.2:8000/api/v1 --dart-define=E2E_TOKEN_BASE=http://10.0.2.2:8000 --dart-define=E2E_TOKEN=$(cat /tmp/e2e/token.txt)"
  fi
  if [ "$t" = native_media ]; then
    extra="$extra --dart-define=E2E_VIEWER_TOKEN=$(cat /tmp/e2e/viewer-token.txt)"
  fi
  if [ "$t" = upload_retry ]; then
    # Second disposable local API behind the loopback socket-gate proxy (tests
    # hit 8002; proxy forwards to the fault-injecting API on 8003): replay-safe
    # uploads ON and a one-shot lost-response fault.
    extra="--dart-define=API_BASE_URL=http://10.0.2.2:8002/api/v1 --dart-define=E2E_TOKEN_BASE=http://10.0.2.2:8002 --dart-define=E2E_TOKEN=$(cat /tmp/e2e/token.txt)"
  fi
  mkdir -p build/screenshots
  adb shell "screenrecord --bit-rate 1500000 --time-limit 170 /sdcard/rec_$t.mp4" > /dev/null 2>&1 &
  sleep 2
  timeout 600 flutter drive --driver=test_driver/integration_test.dart --target=integration_test/${t}_test.dart --no-pub $extra > /tmp/drive_$t.log 2>&1
  code=$?
  adb shell pkill -2 screenrecord > /dev/null 2>&1; sleep 3
  adb pull /sdcard/rec_$t.mp4 build/screenshots/rec_$t.mp4 > /dev/null 2>&1
  tail -4 /tmp/drive_$t.log | cut -c1-200
  if [ $code -ne 0 ]; then
    rc=$code
    grep -n -E "EXCEPTION|Exception|Expected|Actual|Error|error:|FAILURE|\[E\]|Could not|failed" /tmp/drive_$t.log | head -25 | cut -c1-280 | sed 's/%/%25/g' | while read -r l; do echo "::error title=emulator $t::$l"; done
  fi
done
cd ..
case "${GITHUB_REF_NAME:-}" in
  design-pass-*|ci/*) echo "contacts picker gate: skipped on ${GITHUB_REF_NAME:-unknown branch} (it belongs to the polish-android branch)" ;;
  *) sh .github/ci/contacts_picker_gate.sh || rc=1 ;;
esac
if [ "${DESIGN_VERIFY:-0}" = "1" ]; then
  sh .github/ci/design_verify.sh || rc=1
fi
sh .github/ci/real_launch_gate.sh || rc=1
if [ $rc -ne 0 ]; then tail -8 /tmp/e2e/server.log | cut -c1-240 | sed 's/%/%25/g' | while read -r l; do echo "::error title=local api log::$l"; done; fi
exit $rc

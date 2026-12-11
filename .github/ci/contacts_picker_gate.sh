#!/bin/sh
# Emulator check for the contacts flow: no contacts permission may ship, the real
# system picker must return only a chosen display name, cancelling must return
# nothing, and the synthetic contact must never reach logcat or storage.
set -u
cd app
NAME="${CONTACT_NAME:-Sanjaal Test Contact}"
NUMBER="${CONTACT_NUMBER:-+15550100999}"
rc=0

# 1. Manifest evidence: the built APK must declare no contacts permission.
APK=build/app/outputs/flutter-apk/app-debug.apk
AAPT=$(ls "${ANDROID_HOME:-/usr/local/lib/android/sdk}"/build-tools/*/aapt 2>/dev/null | tail -1)
if [ -n "$AAPT" ] && [ -f "$APK" ]; then
  PERMS=$("$AAPT" dump permissions "$APK")
  echo "--- built APK permissions ---"
  echo "$PERMS"
  for p in READ_CONTACTS WRITE_CONTACTS GET_ACCOUNTS READ_PROFILE WRITE_PROFILE; do
    if echo "$PERMS" | grep -q "android.permission.$p"; then
      echo "::error title=contacts manifest::android.permission.$p is declared and must not be"
      rc=1
    fi
  done
else
  echo "::error title=contacts manifest::no APK or aapt found, cannot prove the manifest"
  rc=1
fi

# 2. Exactly one synthetic contact, seeded only in this disposable emulator.
adb shell content insert --uri content://com.android.contacts/raw_contacts \
  --bind account_type:s: --bind account_name:s: >/dev/null 2>&1
RAW=$(adb shell content query --uri content://com.android.contacts/raw_contacts --projection _id 2>/dev/null | tail -1 | sed 's/.*_id=\([0-9]*\).*/\1/')
if [ -z "$RAW" ]; then
  echo "::error title=contacts seed::could not seed the synthetic contact"
  rc=1
else
  adb shell content insert --uri content://com.android.contacts/data \
    --bind raw_contact_id:i:"$RAW" --bind mimetype:s:vnd.android.cursor.item/name \
    --bind data1:s:"$NAME" >/dev/null 2>&1
  adb shell content insert --uri content://com.android.contacts/data \
    --bind raw_contact_id:i:"$RAW" --bind mimetype:s:vnd.android.cursor.item/phone_v2 \
    --bind data1:s:"$NUMBER" >/dev/null 2>&1
fi

drive() {
  # $1 target file, $2 interaction (tap|back)
  adb logcat -c >/dev/null 2>&1
  # Only this app's own Flutter log, so system provider chatter cannot mask an app leak.
  adb logcat -s flutter > "/tmp/contacts_logcat_$2.txt" 2>/dev/null &
  LOGPID=$!
  (
    sleep 10
    i=0
    while [ $i -lt 30 ]; do
      if [ "$2" = "tap" ]; then
        adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
        adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
        if python3 ../.github/ci/tap_ui_text.py "$NAME" /tmp/ui.xml; then break; fi
      else
        adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1
        break
      fi
      i=$((i + 1))
      sleep 2
    done
  ) &
  DRIVER=$!
  timeout 300 flutter drive --driver=test_driver/integration_test.dart \
    --target="integration_test/$1" --no-pub --dart-define=CONTACT_NAME="$NAME" > "/tmp/drive_contacts_$2.log" 2>&1
  code=$?
  kill "$LOGPID" >/dev/null 2>&1
  wait "$DRIVER" >/dev/null 2>&1
  tail -12 "/tmp/drive_contacts_$2.log"
  if [ $code -ne 0 ]; then
    rc=$code
    grep -E "Expected|Actual|EXCEPTION|\[E\]" "/tmp/drive_contacts_$2.log" | head -8 | sed 's/%/%25/g' |
      while read -r l; do echo "::error title=contacts $2::$l"; done
  fi
  if grep -q "$NAME" "/tmp/contacts_logcat_$2.txt" 2>/dev/null || grep -q "$NUMBER" "/tmp/contacts_logcat_$2.txt" 2>/dev/null; then
    echo "::error title=contacts logcat::$2 flow wrote the synthetic contact to the log"
    rc=1
  fi
}

drive contacts_picker_test.dart tap
drive contacts_picker_cancel_test.dart back
exit $rc

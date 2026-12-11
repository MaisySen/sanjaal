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
# The whole insert goes to the device as one quoted command: `adb shell` re-splits
# its arguments on the device, so an unquoted display name would arrive as three
# words and the name row would be dropped, leaving a number-only contact.
adb shell content insert --uri content://com.android.contacts/raw_contacts \
  --bind account_type:s: --bind account_name:s: >/dev/null 2>&1
RAW=$(adb shell content query --uri content://com.android.contacts/raw_contacts --projection _id 2>/dev/null | tail -1 | sed 's/.*_id=\([0-9]*\).*/\1/')
if [ -z "$RAW" ]; then
  echo "::error title=contacts seed::could not seed the synthetic contact"
  rc=1
else
  adb shell "content insert --uri content://com.android.contacts/data --bind raw_contact_id:i:$RAW --bind mimetype:s:vnd.android.cursor.item/name --bind data1:s:'$NAME'"
  adb shell "content insert --uri content://com.android.contacts/data --bind raw_contact_id:i:$RAW --bind mimetype:s:vnd.android.cursor.item/phone_v2 --bind data1:s:'$NUMBER'"
fi

# Dump every data row rather than filtering with --where: adb re-splits the
# argument on the device, so a quoted WHERE clause arrives mangled and the query
# silently returns nothing even when the row is there.
SEEDED=$(adb shell content query --uri content://com.android.contacts/data --projection data1 2>&1)
echo "--- seeded contact rows ---"
echo "$SEEDED" | head -10
if ! echo "$SEEDED" | grep -q "$NAME"; then
  echo "::error title=contacts seed::the synthetic contact has no display name in the provider"
  rc=1
fi

echo "--- contacts packages on this emulator ---"
adb shell pm list packages 2>/dev/null | grep -i contact || echo "none"

# The system picker must actually be in front before we tap or press back, so a
# cancel case can never pass (or fail) on an app that never left its own screen.
picker_open() {
  adb shell dumpsys window 2>/dev/null | grep -E 'mCurrentFocus|mFocusedApp' | grep -qi contact && return 0
  adb shell dumpsys activity activities 2>/dev/null | grep -E 'mResumedActivity' | grep -qi contact && return 0
  return 1
}

drive() {
  # $1 target file, $2 interaction (tap|back)
  adb logcat -c >/dev/null 2>&1
  rm -f /tmp/picker_never_opened_tap /tmp/picker_never_opened_back /tmp/contact_never_tapped
  # Only this app's own Flutter log, so system provider chatter cannot mask an app leak.
  adb logcat -s flutter > "/tmp/contacts_logcat_$2.txt" 2>/dev/null &
  LOGPID=$!
  rm -f "/tmp/picker_never_opened_$2"
  (
    opened=0
    i=0
    while [ $i -lt 45 ]; do
      if picker_open; then opened=1; break; fi
      i=$((i + 1))
      sleep 2
    done
    if [ $opened -eq 0 ]; then
      echo "the system contact picker never came to the front" > "/tmp/picker_never_opened_$2"
      adb shell dumpsys activity activities 2>/dev/null | grep -E 'mResumedActivity' | head -3
      exit 0
    fi
    echo "system contact picker is in front"
    adb shell dumpsys window 2>/dev/null | grep -E 'mCurrentFocus' | head -2
    if [ "$2" = "tap" ]; then
      rm -f "/tmp/contact_never_tapped"
      i=0
      tapped=0
      while [ $i -lt 20 ]; do
        adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
        adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
        if python3 ../.github/ci/tap_ui_text.py "$NAME" /tmp/ui.xml; then tapped=1; break; fi
        i=$((i + 1))
        sleep 2
      done
      if [ $tapped -eq 0 ]; then
        # Fallback: the picker may render the row by number only. The assertion on
        # the value the app receives stays strict either way.
        adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
        adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
        if python3 ../.github/ci/tap_ui_text.py "$NUMBER" /tmp/ui.xml; then tapped=1; fi
      fi
      if [ $tapped -eq 0 ]; then
        echo "the synthetic contact never appeared in the picker" > "/tmp/contact_never_tapped"
        grep -oE '(text|content-desc)="[^"]*"' /tmp/ui.xml 2>/dev/null | head -20 | sed 's/%/%25/g' | while read -r l; do echo "::error title=contacts ui::$l"; done
      fi
    else
      adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1
    fi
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
  if [ -f "/tmp/contact_never_tapped" ]; then
    echo "::error title=contacts tap::the synthetic contact never appeared in the picker"
    rc=1
  fi
  if [ -f "/tmp/picker_never_opened_$2" ]; then
    echo "::error title=contacts $2::the system contact picker never opened, so this case proves nothing"
    rc=1
  fi
  if grep -q "$NAME" "/tmp/contacts_logcat_$2.txt" 2>/dev/null || grep -q "$NUMBER" "/tmp/contacts_logcat_$2.txt" 2>/dev/null; then
    echo "::error title=contacts logcat::$2 flow wrote the synthetic contact to the log"
    rc=1
  fi
}

drive contacts_picker_test.dart tap
drive contacts_picker_cancel_test.dart back
exit $rc

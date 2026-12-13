#!/bin/sh
# Device verification for the v4 glass bar over scrolling content.
# 320x844 at 1.8x text, hard scroll over the bar, blur on and off, then a high
# contrast pass. Synthetic fixture only: no account, no live API, nothing sent.
set -u
cd app
OUT=build/screenshots/design_verify
mkdir -p "$OUT"
rc=0

apply_device() {
  adb shell wm size 320x844
  adb shell wm density 160
  adb shell settings put system font_scale 1.8
  # Flutter reports disableAnimations from the platform animator scale, and the
  # glass surface falls back to an opaque paint when it is set. Zero difference
  # between the transparency pair could mean the blur was never painted at all,
  # so the scales are pinned to 1 for the verification phase and the value is
  # printed in the log.
  adb shell settings put global window_animation_scale 1
  adb shell settings put global transition_animation_scale 1
  adb shell settings put global animator_duration_scale 1
  adb shell settings get global animator_duration_scale
  adb shell am force-stop au.fintex.sanjaal
}

restore_device() {
  adb shell wm size reset
  adb shell wm density reset
  adb shell settings put system font_scale 1.0
  adb shell settings put secure high_text_contrast_enabled 0
  adb shell am force-stop au.fintex.sanjaal
}

pull_shots() {
  phase=$1
  log=$2
  # The line is "I/flutter ( 9841): DESIGN_VERIFY shot <name> <path>", so take the
  # two fields after the marker rather than the first two of the whole line.
  grep -o 'DESIGN_VERIFY shot [^ ]* [^ ]*' "$log" 2>/dev/null | while read -r _ _ name path; do
    dest="$OUT/${phase}-${name}.png"
    got=0
    case "$path" in
      /sdcard/*|/storage/*)
        if adb pull "$path" "$dest" >/dev/null 2>&1; then got=1; fi ;;
    esac
    # The app writes into its own external files dir, and adb pull is refused
    # there, so fall back to run-as for anything the pull could not read.
    if [ $got -eq 0 ]; then
      if adb exec-out run-as au.fintex.sanjaal cat "$path" > "$dest" 2>/dev/null && [ -s "$dest" ]; then got=1; fi
    fi
    if [ $got -eq 0 ]; then
      rm -f "$dest"
      echo "::warning title=design verify::could not read $path"
    fi
  done
}

run_phase() {
  phase=$1
  log=/tmp/design_verify_$phase.log
  adb shell am force-stop au.fintex.sanjaal
  timeout 900 flutter drive --driver=test_driver/integration_test.dart \
    --target=integration_test/design_verify_test.dart --no-pub \
    --keep-app-running \
    --dart-define=DESIGN_PHASE="$phase" > "$log" 2>&1
  code=$?
  # The second phase on a long-lived emulator sometimes fails to attach at all
  # ("Application failed to start", "The log reader stopped unexpectedly"), which
  # is the tool losing the device, not the test failing. One retry, after a
  # force-stop, is enough to tell the two apart.
  if [ $code -ne 0 ] && grep -qE 'Application failed to start|log reader stopped unexpectedly|Error waiting for a debug connection' "$log"; then
    echo "::warning title=design verify $phase::drive could not attach, retrying once"
    adb shell am force-stop au.fintex.sanjaal
    sleep 5
    timeout 900 flutter drive --driver=test_driver/integration_test.dart \
      --target=integration_test/design_verify_test.dart --no-pub \
      --keep-app-running \
      --dart-define=DESIGN_PHASE="$phase" > "$log" 2>&1
    code=$?
  fi
  grep -E 'DESIGN_VERIFY' "$log" || echo "::error title=design verify $phase::no DESIGN_VERIFY lines were printed"
  # The numbers as annotations as well, so a green run is readable without
  # the job log. GitHub caps warnings per step, so only the lines that matter.
  grep -E 'DESIGN_VERIFY (blur|noBlur|matrix)' "$log" | cut -c1-280 | sed 's/%/%25/g' \
    | while read -r l; do echo "::warning title=design verify $phase numbers::$l"; done
  pull_shots "$phase" "$log"
  if [ $code -ne 0 ]; then
    # The tool's own messages are block-buffered into the log, so its tail is
    # startup chatter and never the reason. Print the exception lines as well,
    # and the whole log goes to the shots branch for a full read.
    grep -nE 'EXCEPTION|Exception|StateError|Bad state|Test failed|failed to|Timed out|timed out|DriverError|Could not find' "$log" \
      | tail -25 | cut -c1-280 | sed 's/%/%25/g' \
      | while read -r l; do echo "::error title=design verify $phase reason::$l"; done
    tail -40 "$log" | cut -c1-280 | sed 's/%/%25/g' | while read -r l; do echo "::error title=design verify $phase::$l"; done
    rc=1
  fi
}

apply_device
adb shell settings put secure high_text_contrast_enabled 0
run_phase normal

# The contrast pass is opt-in: the emulator job has a 40 minute ceiling and the
# native flows already take about 19, so one harness phase is the default.
if [ "${DESIGN_VERIFY_CONTRAST:-0}" = "1" ]; then
  adb shell settings put secure high_text_contrast_enabled 1
  # The second phase has failed twice to attach with the app from the first phase
  # still installed and running: "Application failed to start", "log reader
  # stopped unexpectedly". Clear it out so the drive starts from a clean install.
  adb shell am force-stop au.fintex.sanjaal
  adb uninstall au.fintex.sanjaal >/dev/null 2>&1 || true
  adb logcat -c >/dev/null 2>&1 || true
  sleep 5
  run_phase contrast
fi

restore_device
ls -la "$OUT" 2>/dev/null || true
exit $rc

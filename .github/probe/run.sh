#!/bin/bash
# Debug simulator launch probe. Fails explicitly on install/launch/first-frame problems.
# Evidence goes to $OUT (uploaded by the workflow even on failure).
OUT="${OUT:-/tmp/probe-out}"; mkdir -p "$OUT"
APP=build/ios/iphonesimulator/Runner.app
BID=au.fintex.sanjaal
FAIL=0
fail(){ echo "FAIL: $*" | tee -a "$OUT/result.txt"; FAIL=1; }
{ xcrun --show-sdk-version; xcodebuild -version | head -1; } > "$OUT/toolchain.txt" 2>&1
DEV=$(xcrun simctl list devices available | grep -m1 'iPhone' | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
[ -n "$DEV" ] || { fail "no iPhone simulator available"; exit 1; }
echo "device $DEV" >> "$OUT/result.txt"
xcrun simctl boot "$DEV" || fail "simctl boot failed"
xcrun simctl bootstatus "$DEV" -b >/dev/null 2>&1 || fail "bootstatus failed"
[ -d "$APP" ] || { fail "app bundle missing at $APP"; exit 1; }
xcrun simctl install "$DEV" "$APP" || { fail "simctl install failed"; exit 1; }
xcrun simctl launch --console "$DEV" "$BID" > "$OUT/console.raw" 2>&1 &
LPID=$!
for t in 8 25 50; do
  case $t in 8) s=8;; 25) s=17;; 50) s=25;; esac
  sleep $s
  if xcrun simctl io "$DEV" screenshot "$OUT/shot_${t}s.png" >/dev/null 2>&1 && [ -s "$OUT/shot_${t}s.png" ]; then
    python3 "$GITHUB_WORKSPACE"/.github/probe/analyze.py "$OUT/shot_${t}s.png" | tee -a "$OUT/frames.jsonl" > "$OUT/last.json"
    PW=$(python3 -c "import json;print(json.load(open('$OUT/last.json'))['pure_white_pct'])")
    DC=$(python3 -c "import json;print(json.load(open('$OUT/last.json'))['distinct_colors'])")
    # a first frame that is almost all pure white or has almost no colour variety counts as a blank frame
    python3 -c "import sys;sys.exit(0 if float('$PW')>=97 or int('$DC')<=3 else 1)" && fail "blank frame at ${t}s (pure_white=${PW}% distinct=${DC})"
  else
    fail "screenshot at ${t}s failed"
  fi
  if ! xcrun simctl spawn "$DEV" launchctl list 2>/dev/null | grep -q "$BID"; then fail "app process not running at ${t}s (crashed or exited)"; fi
done
kill $LPID 2>/dev/null
xcrun simctl spawn "$DEV" log show --last 3m --style compact --predicate 'process == "Runner"' > "$OUT/oslog.raw" 2>&1
ls ~/Library/Logs/DiagnosticReports 2>/dev/null | grep -i runner > "$OUT/crash_reports.txt"
for f in console oslog; do
  sed -E 's/(Bearer|bearer) [A-Za-z0-9._~+\/=-]+/\1 [redacted]/g; s/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/[email]/g; s/(token|secret|password|key)=[^& ]+/\1=[redacted]/Ig' "$OUT/$f.raw" | cut -c1-400 | tail -400 > "$OUT/$f.redacted.log"
  rm -f "$OUT/$f.raw"
done
grep -qiE "unhandled exception" "$OUT/oslog.redacted.log" "$OUT/console.redacted.log" && fail "Dart unhandled exception during launch"
grep -qiE 'unhandled exception|fatal|terminat|crash' "$OUT/console.redacted.log" && echo "NOTE: console contains exception/crash keywords, review console.redacted.log" >> "$OUT/result.txt"
[ -s "$OUT/crash_reports.txt" ] && fail "crash report present for Runner"
echo "exit=$FAIL" >> "$OUT/result.txt"
exit $FAIL

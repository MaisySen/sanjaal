#!/bin/sh
# Strict first-frame gate. Installs the real app (lib/main.dart entrypoint, NOT a
# test entrypoint) and cold-starts it from the launcher. The integration tests
# initialize the Flutter binding themselves, so they cannot see a startup crash
# in main(). This fails if the screen stays blank or the log shows a startup error.
cd app
mkdir -p build/screenshots
flutter build apk --debug --no-pub --target lib/main.dart > /tmp/real_build.log 2>&1 || { echo "::error title=real launch::debug build failed"; tail -5 /tmp/real_build.log; exit 1; }
adb uninstall au.fintex.sanjaal > /dev/null 2>&1
adb install -r build/app/outputs/flutter-apk/app-debug.apk > /dev/null || { echo "::error title=real launch::install failed"; exit 1; }
adb logcat -c
adb shell monkey -p au.fintex.sanjaal -c android.intent.category.LAUNCHER 1 > /dev/null 2>&1
sleep 25
adb exec-out screencap > /tmp/real_launch.raw
adb exec-out screencap -p > build/screenshots/real_launch.png
adb logcat -d > build/screenshots/real_launch_logcat.txt 2>&1
python3 - <<'PY'
import struct, sys
d = open('/tmp/real_launch.raw', 'rb').read()
w, h, fmt = struct.unpack('<III', d[:12])
px = d[12:]
step = 4
total = nonwhite = 0
colors = set()
for y in range(int(h * 0.12), int(h * 0.88), 7):
    for x in range(0, w, 7):
        i = (y * w + x) * 4
        r, g, b = px[i], px[i + 1], px[i + 2]
        total += 1
        colors.add((r >> 4, g >> 4, b >> 4))
        if not (r >= 245 and g >= 245 and b >= 245):
            nonwhite += 1
frac = nonwhite / max(total, 1)
print('real_launch: %dx%d nonwhite=%.2f%% colors=%d' % (w, h, frac * 100, len(colors)))
log = open('build/screenshots/real_launch_logcat.txt', errors='replace').read()
bad = [m for m in ('Binding has not yet been initialized', 'FATAL EXCEPTION', 'Unhandled Exception') if m in log]
fail = False
if frac < 0.004 or len(colors) < 6:
    print('::error title=real launch::first frame is blank (nonwhite %.2f%%, %d colors)' % (frac * 100, len(colors))); fail = True
if bad:
    print('::error title=real launch::startup log has: ' + ', '.join(bad)); fail = True
sys.exit(1 if fail else 0)
PY

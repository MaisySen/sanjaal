#!/usr/bin/env python3
"""Tap the centre of the first UiAutomator node whose text or content-desc
matches, so the contacts gate can drive the system picker without fixed
coordinates. Prints the tapped bounds, or exits 2 when the text is absent."""
import re
import subprocess
import sys
import xml.etree.ElementTree as ET


def main() -> int:
    target, path = sys.argv[1], sys.argv[2]
    try:
        root = ET.parse(path).getroot()
    except Exception:
        return 2
    for node in root.iter('node'):
        for attr in ('text', 'content-desc'):
            if target in (node.get(attr) or ''):
                bounds = re.findall(r'\d+', node.get('bounds') or '')
                if len(bounds) != 4:
                    continue
                x1, y1, x2, y2 = (int(v) for v in bounds)
                x, y = (x1 + x2) // 2, (y1 + y2) // 2
                subprocess.run(['adb', 'shell', 'input', 'tap', str(x), str(y)], check=False)
                print(f'tapped {target!r} at {x},{y}')
                return 0
    return 2


if __name__ == '__main__':
    sys.exit(main())

"""Negative-control helper for the call-status workflow.

Reverts the long-error scroll fix in lib/call_view.dart so the
'long call error retains reachable End' test must fail with a
RenderFlex overflow. The workflow restores the file afterwards.

History: the control used to swap in a pinned old revision of
lib/call_page.dart (7f984877). That stopped working when CallPage
gained a controller parameter (d404385): no committed revision both
compiles against the current tree and still exhibits the overflow,
so the control now synthesizes the regression from the current file
by reverting the exact fix block (originally 647295f).
"""

import pathlib
import sys

TARGET = pathlib.Path("lib/call_view.dart")

FIXED = """            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: box.maxHeight * 0.3),
              child: SingleChildScrollView(
                key: const ValueKey('call-status-scroll'),
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    t_(status),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70),
                  ),
                ),
              ),
            ),"""

BUGGY = """            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  t_(status),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
            ),"""

src = TARGET.read_text()
if src.count(FIXED) != 1:
    sys.exit(
        "regress_call_status_layout: fix block not found exactly once in "
        f"{TARGET}; the call_view layout changed, review this control"
    )
TARGET.write_text(src.replace(FIXED, BUGGY))
print(f"regress_call_status_layout: reverted scroll fix in {TARGET}")

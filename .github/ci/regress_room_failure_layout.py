"""Negative-control helper for the room-mic-failure workflow.

Reverts the bounded failure-exit layout in lib/rooms_page.dart so the
'uncertain room end=false keeps exit reachable' test must fail with a
RenderFlex overflow. The workflow restores the file afterwards.

History: the control used to swap in a pinned old revision of
lib/rooms_page.dart (b6cbf87). That revision no longer matches the
current RoomView API and the focused test was renamed when it became
parameterized, so the control now synthesizes the regression from the
current file by restoring the historical unbounded Center layout.
"""

import pathlib
import sys

TARGET = pathlib.Path("lib/rooms_page.dart")

FIXED = """      body: failed
          ? Column(children: [
              Expanded(child: SingleChildScrollView(
                key: const ValueKey('room-failure-scroll'),
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  PhIcon('warning-circle', size: 64, color: scheme.error),
                  const SizedBox(height: 12),
                  Semantics(liveRegion: true, child: Text(t_(status), textAlign: TextAlign.center)),
                ]),
              )),
              SafeArea(top: false, child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: SizedBox(width: double.infinity, child: FilledButton(
                  onPressed: () => Navigator.pop(context), child: Text(t_('Back')))),
              )),
            ])"""

BUGGY = """      body: failed
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  PhIcon('warning-circle', size: 64, color: scheme.error),
                  const SizedBox(height: 12),
                  Text(t_(status), textAlign: TextAlign.center),
                  const SizedBox(height: 20),
                  FilledButton(onPressed: () => Navigator.pop(context), child: Text(t_('Back'))),
                ]),
              ),
            )"""

src = TARGET.read_text()
if src.count(FIXED) != 1:
    sys.exit(
        "regress_room_failure_layout: fix block not found exactly once in "
        f"{TARGET}; the failure layout changed, review this control"
    )
TARGET.write_text(src.replace(FIXED, BUGGY))
print(f"regress_room_failure_layout: reverted bounded failure layout in {TARGET}")

"""Negative-control helper for the media-safety-language workflow.

Usage: regress_safety_translation.py call|room

Removes the localization wrapper from the safety warning text so the
'safety warning <kind> ne' test must fail with an Actual: mismatch
(the English source renders instead of the Nepali translation). The
workflow restores the file afterwards.

History: the controls used to swap in pinned old revisions of
lib/call_page.dart and lib/rooms_page.dart (cb3093d4). Those revisions
no longer compile against the current tree (CallPage gained a
controller parameter in d404385; RoomView's constructor changed), so
each control now synthesizes the regression from the current file.
"""

import pathlib
import sys

KIND = sys.argv[1] if len(sys.argv) > 1 else ""

if KIND == "call":
    TARGET = pathlib.Path("lib/call_view.dart")
    FIXED = """                  child: Text(
                    t_(status),"""
    BUGGY = """                  child: Text(
                    status,"""
elif KIND == "room":
    TARGET = pathlib.Path("lib/rooms_page.dart")
    FIXED = "Semantics(liveRegion: true, child: Text(t_(status), textAlign: TextAlign.center)),"
    BUGGY = "Semantics(liveRegion: true, child: Text(status, textAlign: TextAlign.center)),"
else:
    sys.exit("usage: regress_safety_translation.py call|room")

src = TARGET.read_text()
if src.count(FIXED) != 1:
    sys.exit(
        f"regress_safety_translation: target not found exactly once in "
        f"{TARGET}; the warning layout changed, review this control"
    )
TARGET.write_text(src.replace(FIXED, BUGGY))
print(f"regress_safety_translation: removed localization wrapper in {TARGET}")

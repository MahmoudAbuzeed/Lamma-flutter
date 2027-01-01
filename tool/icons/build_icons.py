#!/usr/bin/env python3
"""Writes lib/core/theme/lamma_icons.dart from the table below.

    python3 tool/icons/build_icons.py

Each row names an icon by what it means in Lamma and points it at a Phosphor glyph. Code points
come from the phosphor_flutter package in the pub cache. Phosphor's own constants mirror every
glyph in right-to-left; here only the rows marked MIRROR do (arrows and carets), so clocks, play
buttons and check marks keep their shape in Arabic.
"""

from __future__ import annotations

import json
import pathlib
import re
import subprocess
import sys
from urllib.parse import urlparse
from urllib.request import url2pathname

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "lib/core/theme/lamma_icons.dart"
BOLD, FILL = "Bold", "Fill"
MIRROR = True

# (name, phosphor glyph, weight[, MIRROR])
ICONS = [
    # tabs
    ("home", "house", BOLD), ("homeActive", "house", FILL),
    ("discover", "compass", BOLD), ("discoverActive", "compass", FILL),
    ("together", "usersThree", BOLD), ("togetherActive", "usersThree", FILL),
    ("studio", "paintBrush", BOLD), ("studioActive", "paintBrush", FILL),
    ("me", "userCircle", BOLD), ("meActive", "userCircle", FILL),
    # direction
    ("back", "caretLeft", BOLD, MIRROR), ("chevronEnd", "caretRight", BOLD, MIRROR),
    ("chevronStart", "caretLeft", BOLD, MIRROR), ("chevronDown", "caretDown", BOLD),
    ("chevronUp", "caretUp", BOLD), ("arrowForward", "arrowRight", BOLD, MIRROR),
    ("arrowUp", "arrowUp", BOLD), ("arrowDown", "arrowDown", BOLD),
    ("undo", "arrowUUpLeft", BOLD, MIRROR), ("backspace", "backspace", BOLD, MIRROR),
    ("send", "paperPlaneRight", FILL, MIRROR),
    # actions
    ("close", "x", BOLD), ("more", "dotsThreeVertical", BOLD), ("search", "magnifyingGlass", BOLD),
    ("settings", "gearSix", BOLD), ("tune", "slidersHorizontal", BOLD), ("info", "info", BOLD),
    ("share", "shareNetwork", BOLD), ("copy", "copy", BOLD), ("paste", "clipboardText", BOLD),
    ("link", "link", BOLD), ("edit", "pencilSimple", BOLD), ("delete", "trash", BOLD),
    ("add", "plus", BOLD), ("remove", "minus", BOLD), ("check", "check", BOLD),
    ("checkCircle", "checkCircle", FILL), ("cancelCircle", "xCircle", FILL),
    ("block", "prohibit", BOLD), ("flag", "flag", BOLD), ("lock", "lock", FILL),
    ("eye", "eye", BOLD), ("eyeOff", "eyeSlash", BOLD), ("bell", "bell", BOLD),
    ("pin", "pushPin", BOLD), ("pinOff", "pushPinSlash", BOLD), ("callOut", "megaphone", BOLD),
    ("mail", "envelopeSimple", BOLD),
    ("signIn", "signIn", BOLD), ("signOut", "signOut", BOLD), ("refresh", "arrowClockwise", BOLD),
    ("replay", "arrowCounterClockwise", BOLD), ("sync", "arrowsClockwise", BOLD),
    ("swap", "arrowsLeftRight", BOLD), ("shuffle", "shuffle", BOLD), ("dragHandle", "dotsSix", BOLD),
    ("dot", "circle", FILL), ("radioOff", "circle", BOLD), ("radioOn", "radioButton", FILL),
    ("hash", "hash", BOLD), ("bug", "bug", BOLD), ("translate", "translate", BOLD),
    ("palette", "palette", BOLD), ("eraser", "eraser", BOLD), ("vibrate", "vibrate", BOLD), ("volume", "speakerHigh", BOLD),
    ("motionOff", "pauseCircle", BOLD), ("pulse", "pulse", BOLD), ("leaf", "leaf", BOLD),
    ("apple", "appleLogo", FILL), ("whatsapp", "whatsappLogo", FILL), ("warning", "warning", FILL),
    # play
    ("play", "play", FILL), ("playCircle", "playCircle", BOLD), ("playlist", "playlist", BOLD),
    ("timer", "timer", BOLD), ("clock", "clock", BOLD), ("hourglass", "hourglassHigh", BOLD),
    ("history", "clockCounterClockwise", BOLD), ("countdown", "clockCountdown", BOLD),
    ("question", "question", BOLD), ("trophy", "trophy", FILL), ("crown", "crownSimple", FILL),
    ("star", "star", BOLD), ("starFilled", "star", FILL), ("sparkle", "sparkle", FILL),
    ("flame", "fire", FILL), ("lightning", "lightning", FILL), ("target", "target", BOLD),
    ("dice", "diceFive", FILL), ("gamepad", "gameController", BOLD), ("confetti", "confetti", BOLD),
    ("gavel", "gavel", BOLD), ("vote", "handPalm", BOLD), ("tap", "handTap", BOLD),
    ("flip", "flipHorizontal", BOLD), ("insights", "chartLineUp", BOLD),
    ("category", "squaresFour", BOLD), ("globe", "globeHemisphereWest", BOLD),
    ("map", "mapTrifold", BOLD), ("live", "broadcast", BOLD),
    ("bluetooth", "bluetooth", BOLD), ("keyboard", "keyboard", BOLD),
    ("draw", "scribble", BOLD), ("image", "image", BOLD), ("imageAdd", "imageSquare", BOLD),
    ("camera", "camera", BOLD), ("sticker", "sticker", BOLD), ("gift", "gift", FILL), ("medal", "medal", FILL),
    ("ranking", "ranking", BOLD), ("listChecks", "listChecks", BOLD),
    # people and calls
    ("user", "user", BOLD), ("userAdd", "userPlus", BOLD), ("userRemove", "userMinus", BOLD),
    ("users", "users", BOLD), ("heart", "heart", BOLD), ("heartFilled", "heart", FILL),
    ("thumbUp", "thumbsUp", BOLD), ("thumbUpFilled", "thumbsUp", FILL),
    ("thumbDown", "thumbsDown", BOLD), ("thumbDownFilled", "thumbsDown", FILL),
    ("chat", "chatCircleText", BOLD), ("mic", "microphone", FILL),
    ("micOff", "microphoneSlash", FILL), ("video", "videoCamera", FILL),
    ("videoOff", "videoCameraSlash", FILL), ("headset", "headset", BOLD),
    ("waveform", "waveform", BOLD), ("phoneOff", "phoneSlash", BOLD),
    ("phone", "deviceMobile", BOLD),
    ("callEnd", "phoneDisconnect", FILL),
]  # fmt: skip


def code_points() -> dict[str, str]:
    config = json.loads((ROOT / ".dart_tool/package_config.json").read_text(encoding="utf-8"))
    package = next(p for p in config["packages"] if p["name"] == "phosphor_flutter")
    root = pathlib.Path(url2pathname(urlparse(package["rootUri"]).path))
    source = (root / "lib/src/phosphor_icons_bold.dart").read_text(encoding="utf-8")
    return dict(re.findall(r"static const (\w+) = PhosphorFlatIconData\((0x[0-9a-f]+),", source))


def main() -> int:
    points = code_points()
    seen: set[str] = set()
    lines = [
        "// Generated by tool/icons/build_icons.py. Do not edit.",
        "",
        "import 'package:flutter/widgets.dart';",
        "",
        "/// The app's icons, named by what they mean here. The glyphs are Phosphor (bold for",
        "/// lines, fill for solid and selected states); only arrows and carets mirror in",
        "/// right-to-left.",
        "@staticIconProvider",
        "abstract final class LammaIcons {",
    ]
    for name, glyph, weight, *flags in ICONS:
        if name in seen:
            sys.exit(f"duplicate icon name: {name}")
        if glyph not in points:
            sys.exit(f"{name}: Phosphor has no glyph named {glyph}")
        seen.add(name)
        mirror = ", matchTextDirection: true" if flags else ""
        lines.append(
            f"  static const IconData {name} = IconData({points[glyph]}, "
            f"fontFamily: 'Phosphor{weight}', fontPackage: _package{mirror});"
        )
    lines += ["", "  static const String _package = 'phosphor_flutter';", "}", ""]
    OUT.write_text("\n".join(lines), encoding="utf-8")
    subprocess.run(["dart", "format", "-l", "100", str(OUT)], check=True, capture_output=True)
    print(f"wrote {len(ICONS)} icons to {OUT.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

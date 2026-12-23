#!/usr/bin/env python3
"""Fetches the animated line icons of packs and categories from LottieFiles' free library
into assets/lottie/packs/.

    python3 tool/pack_icons/fetch_pack_icons.py

One file per `PackIcon` (lib/shared/widgets/pack_icon.dart), which tints them all in one
colour. They come from different artists, so each is brought to one size on a 100-point
square and its strokes to about one weight. Free LottieFiles animations are under the Lottie
Simple License: commercial use, changes allowed, no attribution required; CREDITS.md names
them anyway.
"""

from __future__ import annotations

import json
import pathlib
import sys
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/lottie/packs"
API = "https://graphql.lottiefiles.com/2022-08"
HEADERS = {"content-type": "application/json", "user-agent": "Mozilla/5.0 (lamma asset fetch)"}

SIDE = 100
INNER = 88

# icon -> (LottieFiles public animation id, the box the drawing fills over the whole
# animation as fractions of its canvas (left, top, right, bottom), stroke weight factor, and,
# where the drawing also has filled shapes, which one tint would turn into blobs, the width of
# the stroke that takes their place (0 for none)).
ICONS = {
    "sports": (11449, (0.142, 0.142, 0.858, 0.858), 1.0),
    "geography": (131251, (0.205, 0.205, 0.795, 0.795), 1.0),
    "music": (12257, (0.011, 0.122, 0.988, 0.88), 1.2),
    "movies": (19117, (0.144, 0.0, 0.817, 0.852), 2.9, 0),
    "television": (72367, (0.045, 0.078, 0.955, 0.891), 0.9),
    "history": (87277, (0.155, 0.086, 0.845, 0.803), 0.9),
    "literature": (98956, (0.127, 0.144, 0.864, 0.85), 0.75, 0),
    "language": (12248, (0.08, 0.127, 0.92, 0.875), 1.1),
    "science": (146092, (0.128, 0.077, 0.905, 0.908), 3.4),
    "gaming": (64075, (0.05, 0.05, 0.95, 0.95), 1.0),
    "entertainment": (1045981, (0.308, 0.3, 0.7, 0.691), 0.8),
    "religion": (148256, (0.236, 0.237, 0.761, 0.762), 1.2),
    "food": (95081, (0.042, 0.092, 0.96, 0.939), 1.3),
    "holidays": (71158, (0.14, 0.03, 0.855, 0.889), 1.8),
    "puzzle": (8736, (0.1, 0.098, 0.898, 0.897), 2.4, 6),
    "knowledge": (82546, (0.08, 0.077, 0.92, 0.923), 0.9),
    "bulb": (1031480, (0.189, 0.13, 0.814, 0.863), 0.9),
    "search": (12273, (0.08, 0.08, 0.92, 0.92), 1.4),
    "microphone": (122155, (0.305, 0.008, 0.733, 0.794), 1.0),
    "chat": (12712, (0.113, 0.125, 0.898, 0.875), 1.1),
    "retro": (1038796, (0.153, 0.109, 0.841, 0.827), 2.4),
    "rocket": (26893, (0.1, 0.1, 0.9, 0.9), 0.9),
    "trophy": (12729, (0.083, 0.03, 0.933, 0.933), 1.0),
    "camera": (100390, (0.138, 0.12, 0.925, 0.884), 1.1),
    "smile": (86002, (0.2, 0.2, 0.8, 0.8), 1.4),
}


def open_url(url: str, body: bytes | None = None) -> bytes:
    request = urllib.request.Request(url, body, HEADERS)
    with urllib.request.urlopen(request, timeout=30) as response:
        return response.read()


def info_of(animation: int) -> dict:
    query = (
        "{ publicAnimation(id: %d) { name jsonUrl url createdBy { firstName lastName username } } }"
        % animation
    )
    body = json.dumps({"query": query}).encode()
    return json.loads(open_url(API, body))["data"]["publicAnimation"]


def scale_strokes(node: object, factor: float) -> None:
    if isinstance(node, list):
        for child in node:
            scale_strokes(child, factor)
    elif isinstance(node, dict):
        if node.get("ty") in ("st", "gs") and isinstance(node.get("w"), dict):
            width = node["w"]
            if isinstance(width.get("k"), (int, float)):
                width["k"] = round(width["k"] * factor, 3)
            else:
                for key in width.get("k", []):
                    for end in ("s", "e"):
                        if isinstance(key, dict) and end in key:
                            key[end] = [round(v * factor, 3) for v in key[end]]
        for child in node.values():
            scale_strokes(child, factor)


def replace_fills(node: object, width: float) -> None:
    if isinstance(node, list):
        fills = [c for c in node if isinstance(c, dict) and c.get("ty") in ("fl", "gf")]
        for fill in fills:
            at = node.index(fill)
            still = {"a": 0, "k": 100}
            color = {"a": 0, "k": [1, 1, 1, 1]}
            line = {"a": 0, "k": width}
            stroke = {"ty": "st", "c": color, "o": still, "w": line, "lc": 2, "lj": 2}
            node[at : at + 1] = [stroke] if width else []
        for child in node:
            replace_fills(child, width)
    elif isinstance(node, dict) and not node.get("td"):  # a matte's fill is its shape
        for child in node.values():
            replace_fills(child, width)


def name_shapes(node: object) -> None:
    """The lottie package cannot tint a shape that has no name."""
    if isinstance(node, list):
        for child in node:
            name_shapes(child)
    elif isinstance(node, dict):
        if isinstance(node.get("ty"), str):
            node.setdefault("nm", "")
        for child in node.values():
            name_shapes(child)


def normalized(doc: dict, box: tuple[float, float, float, float], weight: float) -> dict:
    """The animation as one layer, its drawing centred and filling INNER of a SIDE square."""
    scale_strokes(doc, weight)
    name_shapes(doc)
    width, height = doc["w"], doc["h"]
    left, top, right, bottom = box[0] * width, box[1] * height, box[2] * width, box[3] * height
    scale = 100 * INNER / max(right - left, bottom - top)
    # A solid behind the drawing would tint into a filled square.
    layers = [layer for layer in doc["layers"] if layer.get("ty") != 1]
    still = lambda value: {"a": 0, "k": value}  # noqa: E731
    return {
        "v": doc.get("v", "5.7.0"),
        "fr": doc["fr"],
        "ip": doc["ip"],
        "op": doc["op"],
        "w": SIDE,
        "h": SIDE,
        "nm": "",
        "ddd": 0,
        "assets": [*doc.get("assets", []), {"id": "pack_icon", "layers": layers}],
        "layers": [
            {
                "ddd": 0,
                "ind": 1,
                "ty": 0,
                "nm": "icon",
                "refId": "pack_icon",
                "sr": 1,
                "ks": {
                    "o": still(100),
                    "r": still(0),
                    "p": still([SIDE / 2, SIDE / 2, 0]),
                    "a": still([(left + right) / 2, (top + bottom) / 2, 0]),
                    "s": still([scale, scale, 100]),
                },
                "ao": 0,
                "w": width,
                "h": height,
                "ip": doc["ip"],
                "op": doc["op"],
                "st": 0,
                "bm": 0,
            }
        ],
    }


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    files: dict[str, str] = {}
    rows: list[str] = []
    for icon, (animation, box, weight, *outline) in ICONS.items():
        info = info_of(animation)
        doc = json.loads(open_url(info["jsonUrl"]))
        if any(str(a.get("p", "")).startswith("data:") for a in doc.get("assets", [])):
            print(f"{icon}: embeds raster images; pick a vector animation", file=sys.stderr)
            return 1
        if outline:
            replace_fills(doc["layers"], outline[0])
            replace_fills(doc.get("assets", []), outline[0])
        files[icon] = json.dumps(
            normalized(doc, box, weight), separators=(",", ":"), ensure_ascii=False
        )
        by = info["createdBy"] or {}
        artist = f'{by.get("firstName") or ""} {by.get("lastName") or ""}'.strip()
        rows.append(
            f'| `{icon}.json` | {info["name"].strip()} | {artist or by.get("username", "")} '
            f'| {info["url"]} |'
        )

    for stale in OUT.glob("*.json"):
        stale.unlink()
    for icon, text in files.items():
        (OUT / f"{icon}.json").write_text(text, encoding="utf-8")
    (OUT / "CREDITS.md").write_text(
        "# Pack icons\n\n"
        "Lottie animations from the free LottieFiles library, resized and with their stroke\n"
        "weights evened out; the app tints them.\n\n"
        "- Licence: Lottie Simple License (https://lottiefiles.com/page/license): free for\n"
        "  commercial and personal use, attribution not required.\n"
        "- Rebuild: `python3 tool/pack_icons/fetch_pack_icons.py`\n\n"
        "| File | Animation | Artist | Source |\n"
        "|---|---|---|---|\n" + "\n".join(rows) + "\n",
        encoding="utf-8",
    )
    print(f"fetched {len(files)} icons, {sum(map(len, files.values())) / 1024:.0f} KB")
    return 0


if __name__ == "__main__":
    sys.exit(main())

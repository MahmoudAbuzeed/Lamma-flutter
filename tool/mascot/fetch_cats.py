#!/usr/bin/env python3
"""Fetches the mascot's Lottie cats from LottieFiles' free library into assets/lottie/cat/.

    python3 tool/mascot/fetch_cats.py

One file per mood, named after `MascotMood` (lib/shared/widgets/mascot.dart; a mood without a
file of its own, such as wave, borrows one there). All are by the same artist so the cat stays
one character, a mischievous one. Free LottieFiles animations are under the Lottie Simple
License: commercial use, no attribution required; CREDITS.md names them anyway.
"""

from __future__ import annotations

import json
import pathlib
import sys
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/lottie/cat"
API = "https://graphql.lottiefiles.com/2022-08"
HEADERS = {"content-type": "application/json", "user-agent": "Mozilla/5.0 (lamma asset fetch)"}

# mood -> LottieFiles public animation id. Christine Somkunwar's orange cat, picked for mischief:
# it knocks things over, plots, gloats and rage-quits.
CATS = {
    "idle": 1518825,  # knocks a chess pawn over, then whistles as if nothing happened
    "happy": 1518799,  # puts on sunglasses and a crown, smug
    "thinking": 1518857,  # plotting over a chess board, eyes darting
    "celebrate": 1518791,  # arms up in confetti
    "cheer": 1519659,  # jumping with a trophy
    "wow": 1519401,  # a treasure chest opens in front of it
    "oops": 1518897,  # loses at chess and fumes, fire in its eyes
    "sad": 1521371,  # worried, paws together, in a mortarboard
    "sleepy": 1521292,  # tired, eyes drooping, in a mortarboard
}


def call(query: str) -> dict:
    body = json.dumps({"query": query}).encode()
    request = urllib.request.Request(API, body, HEADERS)
    with urllib.request.urlopen(request) as response:
        return json.load(response)


def fetch(url: str) -> bytes:
    with urllib.request.urlopen(urllib.request.Request(url, headers=HEADERS)) as response:
        return response.read()


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    for stale in OUT.glob("*.json"):
        stale.unlink()
    rows: list[str] = []
    meta: dict[int, dict] = {}
    for mood, animation in CATS.items():
        if animation not in meta:
            meta[animation] = call(
                "{ publicAnimation(id: %d) { name jsonUrl url createdBy { firstName lastName } } }"
                % animation
            )["data"]["publicAnimation"]
        info = meta[animation]
        doc = json.loads(fetch(info["jsonUrl"]))
        if any(str(a.get("p", "")).startswith("data:") for a in doc.get("assets", [])):
            print(f"{mood}: embeds raster images; pick a vector animation", file=sys.stderr)
            return 1
        (OUT / f"{mood}.json").write_text(
            json.dumps(doc, separators=(",", ":"), ensure_ascii=False), encoding="utf-8"
        )
        by = f'{info["createdBy"]["firstName"]} {info["createdBy"]["lastName"] or ""}'.strip()
        rows.append(f'| `{mood}.json` | {info["name"].strip()} | {by} | {info["url"]} |')

    (OUT / "CREDITS.md").write_text(
        "# Mascot cats\n\n"
        "Lottie animations from the free LottieFiles library, used unmodified.\n\n"
        "- Licence: Lottie Simple License (https://lottiefiles.com/page/license): free for\n"
        "  commercial and personal use, attribution not required.\n"
        "- Rebuild: `python3 tool/mascot/fetch_cats.py`\n\n"
        "| File | Animation | Artist | Source |\n"
        "|---|---|---|---|\n" + "\n".join(rows) + "\n",
        encoding="utf-8",
    )
    total = sum(p.stat().st_size for p in OUT.glob("*.json"))
    print(f"fetched {len(CATS)} cats, {total / 1024:.0f} KB")
    return 0


if __name__ == "__main__":
    sys.exit(main())

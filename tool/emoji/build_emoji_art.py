#!/usr/bin/env python3
"""Builds assets/emoji/ from Microsoft's Fluent 3D emoji (MIT licence).

    python3 tool/emoji/build_emoji_art.py          # build what tool/emoji/manifest.json lists
    python3 tool/emoji/build_emoji_art.py --scan   # first add emoji found in lib/ and the backend seeds

Needs git and ffmpeg. The source repo is cached, blobs on demand, under build/emoji_cache/.
Outputs: assets/emoji/<codepoints>.png, assets/emoji/CREDITS.md and
lib/shared/widgets/emoji_art_index.dart (the set LammaEmoji checks before it asks for an asset).
"""

from __future__ import annotations

import argparse
import json
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
MANIFEST = ROOT / "tool/emoji/manifest.json"
CACHE = ROOT / "build/emoji_cache/fluentui-emoji"
OUT = ROOT / "assets/emoji"
INDEX = ROOT / "lib/shared/widgets/emoji_art_index.dart"
SIZES = {"large": 192, "small": 112}

# One emoji: a flag pair, a keycap, or a pictograph with optional ZWJ joins.
EMOJI = re.compile(
    "(?:[\U0001F1E6-\U0001F1FF]{2}"
    "|[0-9#*]️?⃣"
    "|[\U0001F300-\U0001FAFF☀-➿⭐⭕⌚-⏿]️?"
    "(?:‍[\U0001F300-\U0001FAFF☀-➿]️?)*)"
)
# Typographic marks the app draws as text or icons, never as art.
NOT_ART = set("✓✗✔✕➖➕✖")
SCAN = [
    (ROOT / "lib", "**/*.dart"),
    (ROOT.parent / "lamma-backend/prisma", "seed-badges.ts"),
    (ROOT.parent / "lamma-backend/prisma", "seed-categories.ts"),
]


def key_of(emoji: str) -> str:
    """Asset key: hex code points joined by '-', variation selectors dropped."""
    return "-".join(f"{ord(ch):x}" for ch in emoji if ch != "️")


def git(*args: str) -> str:
    done = subprocess.run(
        ["git", "-C", str(CACHE), *args], check=True, capture_output=True, text=True
    )
    return done.stdout.strip()


def scan() -> list[str]:
    found: dict[str, None] = {}
    for base, pattern in SCAN:
        if not base.exists():
            continue
        for path in sorted(base.glob(pattern)):
            if path.name.endswith((".g.dart", ".freezed.dart")) or "/gen/" in str(path):
                continue
            if path == INDEX:
                continue
            for match in EMOJI.findall(path.read_text(encoding="utf-8", errors="ignore")):
                emoji = match.replace("️", "")
                if emoji not in NOT_ART:
                    found[emoji] = None
    return list(found)


def checkout(ref: str, patterns: list[str]) -> str:
    if not (CACHE / ".git").exists():
        CACHE.mkdir(parents=True, exist_ok=True)
        subprocess.run(["git", "init", "-q", str(CACHE)], check=True)
        git("remote", "add", "origin", "https://github.com/microsoft/fluentui-emoji.git")
        git("config", "remote.origin.promisor", "true")
        git("config", "remote.origin.partialclonefilter", "blob:none")
    git("sparse-checkout", "set", "--no-cone", *patterns)
    git("fetch", "-q", "--depth", "1", "--filter=blob:none", "origin", ref)
    git("checkout", "-q", "--detach", "FETCH_HEAD")
    return git("rev-parse", "HEAD")


def folders_by_key() -> dict[str, pathlib.Path]:
    index: dict[str, pathlib.Path] = {}
    for meta in sorted((CACHE / "assets").glob("*/metadata.json")):
        data = json.loads(meta.read_text(encoding="utf-8"))
        # The repo zero-pads short code points ("0035 fe0f 20e3").
        codes = [int(c, 16) for c in data.get("unicode", "").split()]
        key = "-".join(f"{c:x}" for c in codes if c != 0xFE0F)
        if key:
            index[key] = meta.parent
    return index


def main() -> int:
    args = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    args.add_argument("--scan", action="store_true", help="add emoji found in the sources")
    opts = args.parse_args()

    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    large = [e.replace("️", "") for e in manifest["large"]]
    small = [e.replace("️", "") for e in manifest["small"] if e not in large]
    if opts.scan:
        known = set(large) | set(small)
        small += [e for e in scan() if e not in known]
    wanted = {e: "large" for e in large} | {e: "small" for e in small if e not in large}

    sha = checkout(manifest["ref"], ["/assets/*/metadata.json"])
    folders = folders_by_key()
    missing = [e for e in wanted if key_of(e) not in folders]
    have = {e: folders[key_of(e)] for e in wanted if key_of(e) in folders}
    patterns = ["/assets/*/metadata.json"]
    for folder in have.values():
        patterns += [f"/assets/{folder.name}/3D/*.png", f"/assets/{folder.name}/Default/3D/*.png"]
    checkout(sha, patterns)

    OUT.mkdir(parents=True, exist_ok=True)
    for stale in OUT.glob("*.png"):
        stale.unlink()
    built: list[str] = []
    for emoji, folder in have.items():
        sources = sorted(folder.glob("3D/*.png")) + sorted(folder.glob("Default/3D/*.png"))
        if not sources:
            missing.append(emoji)
            continue
        px = SIZES[wanted[emoji]]
        subprocess.run(
            [
                "ffmpeg", "-loglevel", "error", "-y", "-i", str(sources[0]),
                "-vf", f"scale={px}:{px}:flags=lanczos",
                "-compression_level", "100", "-pred", "mixed",
                str(OUT / f"{key_of(emoji)}.png"),
            ],
            check=True,
        )  # fmt: skip
        built.append(emoji)

    keys = sorted(key_of(e) for e in built)
    INDEX.write_text(
        "// Generated by tool/emoji/build_emoji_art.py. Do not edit.\n\n"
        "/// Keys of the emoji that have bundled art under assets/emoji/.\n"
        "const Set<String> emojiArtKeys = {\n"
        + "".join(f"  '{k}',\n" for k in keys)
        + "};\n",
        encoding="utf-8",
    )
    (OUT / "CREDITS.md").write_text(
        "# Emoji art\n\n"
        "The images in this folder are the 3D set of Fluent Emoji by Microsoft, resized.\n\n"
        f"- Source: https://github.com/microsoft/fluentui-emoji (commit `{sha}`)\n"
        "- Licence: MIT. Copyright (c) Microsoft Corporation.\n"
        "- Rebuild: `python3 tool/emoji/build_emoji_art.py`\n\n"
        "Permission is hereby granted, free of charge, to any person obtaining a copy of this\n"
        "software and associated documentation files (the \"Software\"), to deal in the Software\n"
        "without restriction, including without limitation the rights to use, copy, modify, merge,\n"
        "publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons\n"
        "to whom the Software is furnished to do so, subject to the following conditions:\n\n"
        "The above copyright notice and this permission notice shall be included in all copies or\n"
        "substantial portions of the Software.\n\n"
        "THE SOFTWARE IS PROVIDED \"AS IS\", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED,\n"
        "INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR\n"
        "PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE\n"
        "FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR\n"
        "OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER\n"
        "DEALINGS IN THE SOFTWARE.\n",
        encoding="utf-8",
    )

    manifest["ref"] = sha
    manifest["large"] = large
    manifest["small"] = small
    MANIFEST.write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )

    total = sum(p.stat().st_size for p in OUT.glob("*.png"))
    print(f"built {len(built)} images, {total / 1024:.0f} KB, from {sha[:10]}")
    if missing:
        print("no Fluent art (these stay text):", " ".join(missing))
    return 0


if __name__ == "__main__":
    sys.exit(main())

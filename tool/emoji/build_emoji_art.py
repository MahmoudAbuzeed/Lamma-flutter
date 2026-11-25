#!/usr/bin/env python3
"""Builds assets/emoji/ from Microsoft's Fluent 3D emoji (MIT licence).

    python3 tool/emoji/build_emoji_art.py          # build what tool/emoji/manifest.json lists
    python3 tool/emoji/build_emoji_art.py --scan   # first add emoji found in lib/ and the backend seeds

Needs git and ffmpeg. The source repos are cached, blobs on demand, under build/emoji_cache/.
Outputs: assets/emoji/<codepoints>.png, assets/emoji/animated/<codepoints>.png (the manifest's
"animated" list, from the animated Fluent set), assets/emoji/CREDITS.md and
lib/shared/widgets/emoji_art_index.dart (the sets LammaEmoji checks before it asks for an asset).
"""

from __future__ import annotations

import argparse
import json
import pathlib
import re
import subprocess
import sys
import urllib.parse
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[2]
MANIFEST = ROOT / "tool/emoji/manifest.json"
CACHE = ROOT / "build/emoji_cache/fluentui-emoji"
ANIMATED_CACHE = ROOT / "build/emoji_cache/fluentui-emoji-animated"
OUT = ROOT / "assets/emoji"
ANIMATED_OUT = OUT / "animated"
INDEX = ROOT / "lib/shared/widgets/emoji_art_index.dart"
SIZES = {"large": 192, "small": 112}
# A loop decodes one frame at a time, but every frame ships: 160 px at 12 fps keeps a 3 s loop
# under 1 MB and still looks smooth at the 14-80 px the app draws it.
ANIMATED_PX = 160
ANIMATED_FPS = 12
# The animated repo keeps its images in Git LFS; a clone holds pointers, this host the bytes.
ANIMATED_MEDIA = "https://media.githubusercontent.com/media/microsoft/fluentui-emoji-animated"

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


def git(*args: str, cache: pathlib.Path = CACHE) -> str:
    done = subprocess.run(
        ["git", "-C", str(cache), *args], check=True, capture_output=True, text=True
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


def checkout(
    ref: str,
    patterns: list[str],
    cache: pathlib.Path = CACHE,
    repo: str = "microsoft/fluentui-emoji",
) -> str:
    if not (cache / ".git").exists():
        cache.mkdir(parents=True, exist_ok=True)
        subprocess.run(["git", "init", "-q", str(cache)], check=True)
        git("remote", "add", "origin", f"https://github.com/{repo}.git", cache=cache)
        git("config", "remote.origin.promisor", "true", cache=cache)
        git("config", "remote.origin.partialclonefilter", "blob:none", cache=cache)
    git("sparse-checkout", "set", "--no-cone", *patterns, cache=cache)
    git("fetch", "-q", "--depth", "1", "--filter=blob:none", "origin", ref, cache=cache)
    # The animated repo's images are LFS pointers; skip the smudge so git-lfs is not needed.
    subprocess.run(
        ["git", "-C", str(cache), "-c", "filter.lfs.smudge=", "-c", "filter.lfs.process=",
         "-c", "filter.lfs.required=false", "checkout", "-q", "--detach", "FETCH_HEAD"],
        check=True, capture_output=True,
    )  # fmt: skip
    return git("rev-parse", "HEAD", cache=cache)


def build_animated(ref: str, wanted: list[str]) -> tuple[str, list[str], list[str]]:
    """Loops for [wanted] under assets/emoji/animated/; returns the commit, built and missing."""
    sha = checkout(
        ref, ["/assets/*/metadata.json"], ANIMATED_CACHE, "microsoft/fluentui-emoji-animated"
    )
    folders = folders_by_key(ANIMATED_CACHE)
    ANIMATED_OUT.mkdir(parents=True, exist_ok=True)
    for stale in ANIMATED_OUT.glob("*.png"):
        stale.unlink()
    built: list[str] = []
    missing: list[str] = []
    for emoji in wanted:
        folder = folders.get(key_of(emoji))
        if folder is None:
            missing.append(emoji)
            continue
        checkout(sha, [f"/assets/{folder.name}/"], ANIMATED_CACHE)
        sources = sorted(folder.glob("animated/*.png")) + sorted(
            folder.glob("Default/animated/*.png")
        )
        if not sources:
            missing.append(emoji)
            continue
        rel = sources[0].relative_to(ANIMATED_CACHE).as_posix()
        raw = ANIMATED_CACHE.parent / f"{key_of(emoji)}.apng"
        url = f"{ANIMATED_MEDIA}/{sha}/{urllib.parse.quote(rel)}"
        with urllib.request.urlopen(url) as response:
            raw.write_bytes(response.read())
        subprocess.run(
            [
                "ffmpeg", "-loglevel", "error", "-y", "-i", str(raw),
                "-vf", f"fps={ANIMATED_FPS},scale={ANIMATED_PX}:{ANIMATED_PX}:flags=lanczos",
                "-plays", "0", "-compression_level", "100", "-pred", "mixed", "-f", "apng",
                str(ANIMATED_OUT / f"{key_of(emoji)}.png"),
            ],
            check=True,
        )  # fmt: skip
        built.append(emoji)
    return sha, built, missing


def folders_by_key(cache: pathlib.Path = CACHE) -> dict[str, pathlib.Path]:
    index: dict[str, pathlib.Path] = {}
    for meta in sorted((cache / "assets").glob("*/metadata.json")):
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
    animated = [e.replace("️", "") for e in manifest.get("animated", [])]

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

    # A loop needs the still image too: reduced motion and paused tickers draw that.
    animated_sha, looped, animated_missing = build_animated(
        manifest.get("animatedRef", "main"), [e for e in animated if e in built]
    )
    missing += [e for e in animated if e not in built] + animated_missing

    keys = sorted(key_of(e) for e in built)
    loop_keys = sorted(key_of(e) for e in looped)
    INDEX.write_text(
        "// Generated by tool/emoji/build_emoji_art.py. Do not edit.\n\n"
        "/// Keys of the emoji that have bundled art under assets/emoji/.\n"
        "const Set<String> emojiArtKeys = {\n"
        + "".join(f"  '{k}',\n" for k in keys)
        + "};\n\n"
        "/// Keys of the emoji that also have a loop under assets/emoji/animated/.\n"
        "const Set<String> emojiAnimatedKeys = {\n"
        + "".join(f"  '{k}',\n" for k in loop_keys)
        + "};\n",
        encoding="utf-8",
    )
    (OUT / "CREDITS.md").write_text(
        "# Emoji art\n\n"
        "The images in this folder are the 3D set of Fluent Emoji by Microsoft, resized; the\n"
        "loops in `animated/` are the animated Fluent Emoji, resized and resampled.\n\n"
        f"- Source: https://github.com/microsoft/fluentui-emoji (commit `{sha}`)\n"
        "- Animated source: https://github.com/microsoft/fluentui-emoji-animated "
        f"(commit `{animated_sha}`)\n"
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
    manifest["animatedRef"] = animated_sha
    manifest["animated"] = animated
    MANIFEST.write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )

    total = sum(p.stat().st_size for p in OUT.glob("*.png"))
    loops = sum(p.stat().st_size for p in ANIMATED_OUT.glob("*.png"))
    print(f"built {len(built)} images, {total / 1024:.0f} KB, from {sha[:10]}")
    print(f"built {len(looped)} loops, {loops / 1024:.0f} KB, from {animated_sha[:10]}")
    if missing:
        print("no Fluent art (these stay text):", " ".join(missing))
    return 0


if __name__ == "__main__":
    sys.exit(main())

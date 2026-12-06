#!/usr/bin/env python3
"""Builds the store images from the raw app renders.

    flutter test tool/store/store_screens_test.dart   # raw renders → build/store/raw
    python3 tool/store/compose.py                      # store images → build/store/out

Each image is an HTML page drawn by headless Chrome at the store's exact pixel size, then
flattened (no alpha channel: App Store Connect refuses one). Needs Google Chrome (or Edge on
Windows) and Pillow (`pip install pillow`); runs on macOS and Windows.
"""

import html
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
RAW_ROOT = os.path.join(ROOT, 'build', 'store', 'raw')
RAW = os.path.join(RAW_ROOT, 'iphone')
OUT = os.path.join(ROOT, 'build', 'store', 'out')
FONTS = os.path.join(ROOT, 'assets', 'fonts')
MARK = os.path.join(ROOT, 'assets', 'images', 'lamma_mark.png')
ICON = os.path.join(ROOT, 'assets', 'brand', 'app_icon_1024.png')
CHROMES = [
    '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    r'C:\Program Files\Google\Chrome\Application\chrome.exe',
    r'C:\Program Files (x86)\Google\Chrome\Application\chrome.exe',
    r'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe',
]
CHROME = next((c for c in CHROMES if os.path.exists(c)), CHROMES[0])


def uri(path):
    """A file:// URL that Chrome reads on macOS and Windows alike."""
    return Path(path).resolve().as_uri()


TEAL = ('#1A8478', '#0E4B44')
PINK = ('#C2187A', '#6E0C45')

# (file name, raw render, headline with the accent in [brackets], line under it, colours)
SLIDES = [
    ('01_party', 'party_judge', 'لِمّ صحابك [والعبوا سوا]',
     'انت المذيع: تشوف إجابة كل واحد وتحكم صح ولا غلط', TEAL),
    ('02_daily', 'home', 'تحدّي جديد [كل يوم]',
     'جرعة النهارده، ومهام، وسلسلة ما تتقطعش', TEAL),
    ('03_globe', 'map', 'لِف العالم [من مكانك]',
     'دوّر على البلاد على الكرة الأرضية', TEAL),
    ('04_typing', 'list', 'اكتب بسرعة [قبل الوقت ما يخلص]',
     'الإجابة بتتحسب أول ما تكتبها صح', TEAL),
    ('05_winner', 'party_winner', 'مين [ملك اللمّة] النهارده؟',
     'سؤال الحسم بيقلب الترتيب لآخر لحظة', TEAL),
    ('06_progress', 'results', 'اكسب نقاط [وارفع مستواك]',
     'شارات، ودوري كل أسبوع، وترتيب بين صحابك', TEAL),
    ('07_invite', 'lobby', 'اعزم صحابك [بكود واحد]',
     'ابعته على واتساب وابدأوا في ثواني', TEAL),
    ('08_looks', 'blossom_home', 'شكلين: [كلاسيك ووردي]',
     'اختار الشكل اللي على مزاجك', PINK),
]

FONT_FACES = f"""
@font-face {{ font-family: Baloo; src: url('{uri(os.path.join(FONTS, 'BalooBhaijaan2-Variable.ttf'))}'); font-weight: 400 800; }}
@font-face {{ font-family: Readex; src: url('{uri(os.path.join(FONTS, 'ReadexPro-Variable.ttf'))}'); font-weight: 200 700; }}
"""

LATTICE = """
<svg class="lattice" xmlns="http://www.w3.org/2000/svg" width="100%" height="100%">
  <defs>
    <pattern id="p" width="120" height="120" patternUnits="userSpaceOnUse">
      <g fill="none" stroke="#fff" stroke-width="2" opacity=".10">
        <rect x="35" y="35" width="50" height="50"/>
        <rect x="35" y="35" width="50" height="50" transform="rotate(45 60 60)"/>
        <path d="M0 60H35M85 60H120M60 0V35M60 85V120"/>
      </g>
    </pattern>
  </defs>
  <rect width="100%" height="100%" fill="url(#p)"/>
</svg>
"""

STATUS_BAR = """
<div class="status">
  <span class="time">9:41</span>
  <span class="icons">
    <svg viewBox="0 0 18 12" class="sig"><rect x="0" y="8" width="3" height="4" rx=".7"/><rect x="5" y="5.5" width="3" height="6.5" rx=".7"/><rect x="10" y="3" width="3" height="9" rx=".7"/><rect x="15" y="0" width="3" height="12" rx=".7"/></svg>
    <svg viewBox="0 0 16 12" class="wifi"><path d="M8 11.5 5.6 9a3.4 3.4 0 0 1 4.8 0z"/><path d="M8 5.6c1.9 0 3.6.7 4.9 2l-1.5 1.5a4.8 4.8 0 0 0-6.8 0L3.1 7.6a6.9 6.9 0 0 1 4.9-2z"/><path d="M8 1.5c3 0 5.8 1.2 7.9 3.2l-1.5 1.5A9 9 0 0 0 1.6 6.2L.1 4.7A11.2 11.2 0 0 1 8 1.5z"/></svg>
    <svg viewBox="0 0 27 13" class="bat"><rect x=".5" y=".5" width="23" height="12" rx="3.5" fill="none" stroke="currentColor" opacity=".4"/><rect x="2" y="2" width="20" height="9" rx="2"/><path d="M25 4.5v4c.8-.3 1.3-1.1 1.3-2s-.5-1.7-1.3-2z" opacity=".4"/></svg>
  </span>
</div>
"""


def headline(text):
    """`[x]` becomes the accent span; the rest is escaped."""
    out = html.escape(text)
    return out.replace('[', '<span class="accent">').replace(']', '</span>')


def aspect(raw):
    """Height over width of a raw render."""
    with Image.open(raw) as im:
        return im.height / im.width


def phone(raw, width_px, status=.1542, island=True):
    """A black phone frame around the raw render, sized by its outer width. The frame takes
    the render's own proportions; [status] is the status bar's height over the screen width."""
    a = aspect(raw)
    return f"""
<div class="phone" style="--w:{width_px}px; --a:{a}; --st:{status}">
  <div class="screen">
    <img src="{uri(raw)}">
    {STATUS_BAR}
    {'<div class="island"></div>' if island else ''}
  </div>
</div>"""


PHONE_CSS = """
.phone { width: var(--w); aspect-ratio: 1 / var(--a); padding: calc(var(--w) * .028);
  box-sizing: content-box; background: #0b0f0e; border-radius: calc(var(--w) * .165);
  box-shadow: 0 calc(var(--w)*.05) calc(var(--w)*.12) rgba(0,0,0,.35),
              inset 0 0 0 calc(var(--w)*.006) #3a403f; position: relative; }
.screen { position: absolute; inset: calc(var(--w) * .028); border-radius: calc(var(--w) * .14);
  overflow: hidden; background: #eef3f1; }
.screen img { width: 100%; height: 100%; display: block; }
.status { position: absolute; top: 0; left: 0; right: 0; height: calc(var(--w) * var(--st));
  display: flex; align-items: center; justify-content: space-between; direction: ltr;
  padding: 0 calc(var(--w) * .085) 0 calc(var(--w) * .1); color: #111;
  font: 600 calc(var(--w) * .043)/1 -apple-system, 'SF Pro Text', Helvetica, sans-serif; }
.status .icons { display: flex; gap: calc(var(--w) * .016); align-items: center; }
.status svg { fill: currentColor; height: calc(var(--w) * .03); }
.status .bat { height: calc(var(--w) * .033); }
.island { position: absolute; top: calc(var(--w) * .028); left: 50%; transform: translateX(-50%);
  width: calc(var(--w) * .31); height: calc(var(--w) * .092); background: #000;
  border-radius: calc(var(--w) * .05); }
"""


def page(width, height, body, extra_css, colours):
    top, bottom = colours
    return f"""<!doctype html><html lang="ar" dir="rtl"><head><meta charset="utf-8"><style>
{FONT_FACES}
html, body {{ margin: 0; width: {width}px; height: {height}px; overflow: hidden; }}
body {{ background: radial-gradient(120% 80% at 50% 0%, {top} 0%, {bottom} 100%);
  position: relative; font-family: Baloo, sans-serif; color: #FFF6E5; }}
.lattice {{ position: absolute; inset: 0; }}
.accent {{ color: #EDA445; }}
{PHONE_CSS}
{extra_css}
</style></head><body>{LATTICE}{body}</body></html>"""


def screenshot_page(width, height, slide, raw_dir=None, status=.1542, island=True):
    _, raw, title, sub, colours = slide
    raw_path = os.path.join(raw_dir or RAW, raw + '.png')
    a = aspect(raw_path)
    ratio = height / width
    # A squat canvas (a foldable's screen) has room above the phone: let it grow.
    phone_h = height * (0.735 if ratio > 2 else 0.70 if ratio > 1.6 else 0.79)
    phone_w = phone_h / (a + 0.056)
    if ratio > 1.6:
        title_size = width * (0.083 if ratio > 2 else 0.078)
    else:
        # The type follows the height there, so the copy and the phone still share it.
        title_size = height * 0.040
    css = f"""
.copy {{ position: absolute; top: {height * 0.055}px; left: {width * 0.07}px; right: {width * 0.07}px;
  text-align: center; }}
h1 {{ margin: 0; font-weight: 800; font-size: {title_size}px; line-height: 1.25; text-wrap: balance; }}
p {{ margin: {height * 0.012}px 0 0; font-family: Readex, sans-serif; font-weight: 400;
  font-size: {title_size * 0.46}px; line-height: 1.6; opacity: .92; text-wrap: balance; }}
.stage {{ position: absolute; left: 0; right: 0; bottom: {height * 0.035}px;
  display: flex; justify-content: center; }}
"""
    body = f"""
<div class="copy"><h1>{headline(title)}</h1><p>{html.escape(sub)}</p></div>
<div class="stage">{phone(raw_path, phone_w, status, island)}</div>"""
    return page(width, height, body, css, colours)


def banner_page(width, height, tagline):
    """Feature graphic and the App Store's wide artwork: the mark, the name, two phones.
    Sizes follow [u] so a narrower canvas (3:2) shrinks the group instead of overlapping it."""
    u = min(height, width / 2.05)
    phone_w = u * 0.30
    css = f"""
.row {{ position: absolute; inset: 0; display: flex; align-items: center; justify-content: center;
  gap: {u * 0.16}px; direction: ltr; }}
.phones {{ display: flex; gap: {u * 0.04}px; }}
.phones .phone:first-child {{ transform: rotate(-6deg) translateY({u * 0.05}px); }}
.phones .phone:last-child {{ transform: rotate(5deg) translateY(-{u * 0.02}px); }}
.brand {{ display: flex; align-items: center; gap: {u * 0.05}px; direction: rtl; }}
.brand img {{ height: {u * 0.36}px; }}
.name {{ font-weight: 800; font-size: {u * 0.24}px; line-height: 1.15; }}
.tag {{ font-family: Readex, sans-serif; font-size: {u * 0.068}px; opacity: .92; white-space: nowrap; }}
"""
    body = f"""
<div class="row">
  <div class="phones">{phone(os.path.join(RAW, 'map.png'), phone_w)}{phone(os.path.join(RAW, 'party_judge.png'), phone_w)}</div>
  <div class="brand"><img src="{uri(MARK)}"><div><div class="name">لمّة</div>
  <div class="tag">{html.escape(tagline)}</div></div></div>
</div>"""
    return page(width, height, body, css, TEAL)


def render(markup, width, height, out_path, fmt='png'):
    """Draws [markup] at width×height and writes it without an alpha channel."""
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        page_path = os.path.join(tmp, 'page.html')
        shot = os.path.join(tmp, 'shot.png')
        with open(page_path, 'w', encoding='utf-8') as f:
            f.write(markup)
        subprocess.run(
            [CHROME, '--headless=new', '--disable-gpu', '--hide-scrollbars',
             '--allow-file-access-from-files', '--force-device-scale-factor=1',
             '--virtual-time-budget=3000', f'--window-size={width},{height}',
             f'--screenshot={shot}', uri(page_path)],
            check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        flatten(shot, out_path, fmt)
    check_size(out_path, width, height)


def flatten(src, dst, fmt):
    """Drops the alpha channel onto white."""
    with Image.open(src) as im:
        rgb = Image.new('RGB', im.size, 'white')
        rgb.paste(im, mask=im.getchannel('A') if 'A' in im.getbands() else None)
    if fmt == 'jpg':
        rgb.save(dst, 'JPEG', quality=95)
    else:
        rgb.save(dst, 'PNG', optimize=True)


def check_size(path, width, height):
    with Image.open(path) as im:
        got, alpha = im.size, 'A' in im.getbands()
    if got != (width, height) or alpha:
        sys.exit(f'{path}: {got}, alpha {alpha}; wanted {width}x{height}')
    print(f'{os.path.relpath(path, OUT)}  {width}x{height}  {os.path.getsize(path) / 1e6:.1f} MB')


def icon(size, out_path):
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with Image.open(ICON) as im:
        im.convert('RGB').resize((size, size), Image.LANCZOS).save(out_path, 'PNG', optimize=True)
    print(f'{os.path.relpath(out_path, OUT)}  {size}x{size}  {os.path.getsize(out_path) / 1e6:.2f} MB')


# The foldable iPhone's two screens, rendered by the store test at their own size. The status
# bar height is the safe-area top over the screen width (harness.dart, Device).
DUO = [
    ('duo_outer', 1398, 2034, 44 / 466),
    ('duo_inner', 2007, 2853, 44 / 669),
]


def main():
    for raw in {s[1] for s in SLIDES} | {'map', 'party_judge'}:
        if not os.path.exists(os.path.join(RAW, raw + '.png')):
            sys.exit(f'missing raw render {raw}.png: run the flutter test first')
    # Only the images: listing.py's texts in the same folder stay.
    for store in ('app-store', 'google-play', 'huawei'):
        shutil.rmtree(os.path.join(OUT, store), ignore_errors=True)

    for slide in SLIDES:
        name = slide[0]
        render(screenshot_page(1206, 2622, slide), 1206, 2622,
               os.path.join(OUT, 'app-store', 'iphone-6.3in-1206x2622', name + '.png'))
        render(screenshot_page(1179, 2556, slide), 1179, 2556,
               os.path.join(OUT, 'app-store', 'iphone-6.1in-1179x2556', name + '.png'))
        for device, width, height, status in DUO:
            raw_dir = os.path.join(RAW_ROOT, device)
            if os.path.exists(os.path.join(raw_dir, slide[1] + '.png')):
                render(screenshot_page(width, height, slide, raw_dir, status, island=False),
                       width, height,
                       os.path.join(OUT, 'app-store', f'iphone-duo-{device[4:]}-{width}x{height}',
                                    name + '.png'))
        render(screenshot_page(1080, 1920, slide), 1080, 1920,
               os.path.join(OUT, 'google-play', 'phone-1080x1920', name + '.png'))
        render(screenshot_page(1080, 1920, slide), 1080, 1920,
               os.path.join(OUT, 'huawei', 'screenshots-1080x1920', name + '.jpg'), fmt='jpg')

    tagline = 'مسابقات ولمّة صحاب'
    render(banner_page(1024, 500, tagline), 1024, 500,
           os.path.join(OUT, 'google-play', 'feature-graphic-1024x500.png'))
    render(banner_page(5244, 2950, tagline), 5244, 2950,
           os.path.join(OUT, 'app-store', 'optional-artwork', 'universal-5244x2950.png'))
    render(banner_page(3840, 1646, tagline), 3840, 1646,
           os.path.join(OUT, 'app-store', 'optional-artwork', 'header-3840x1646.png'))
    render(banner_page(3840, 2560, tagline), 3840, 2560,
           os.path.join(OUT, 'app-store', 'optional-artwork', 'search-results-3840x2560.png'))
    render(banner_page(1920, 1280, tagline), 1920, 1280,
           os.path.join(OUT, 'app-store', 'optional-artwork', 'search-results-1920x1280.png'))

    icon(1024, os.path.join(OUT, 'app-store', 'icon-1024x1024.png'))
    icon(512, os.path.join(OUT, 'google-play', 'icon-512x512.png'))
    icon(512, os.path.join(OUT, 'huawei', 'icon-512x512.png'))
    icon(216, os.path.join(OUT, 'huawei', 'icon-216x216.png'))


if __name__ == '__main__':
    main()

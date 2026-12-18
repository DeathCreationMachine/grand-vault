#!/usr/bin/env python3
"""Render Grand Vault preview screens (780x1688 = 390x844pt @2x).

2026-12-16 rework, mirroring Theme.swift: deep navy/black, mint
primary, gold/amber secondary, cyan + pink accents, heavy tight
numerals, glowing chamfered HUD result card, gradient-ring centre
button, full-bleed photo over the top ~72% with a navy control bar.
Branding is ours: parking-bracket logo, "Grand Vault", "Vice bonus".
"""
import os, re, math
from PIL import Image, ImageDraw, ImageFont, ImageFilter

ROOT = os.path.expanduser("~/workspace/grand-vault")
OUT = os.path.join(ROOT, "previews")
os.makedirs(OUT, exist_ok=True)
W, H = 780, 1688
PHOTO_H = int(H * 0.72)          # 1215

# Theme.swift tokens
BG = (4, 11, 22)
BAR = (3, 9, 18)
CARD = (9, 21, 37)
NAVY = (7, 18, 34)
RAISED = (16, 31, 52)
HAIR = (38, 74, 102)
TEXT = (255, 255, 255)
SECONDARY = (189, 207, 224)
MUTED = (130, 153, 179)
MINT = (95, 242, 182)
MINT_DIM = (157, 184, 173)
GOLD = (246, 182, 62)
GOLD_PALE = (242, 217, 143)
CYAN = (77, 219, 242)
PINK = (245, 138, 196)
FLAME = (248, 126, 39)
BROWN = (37, 19, 9)
DARK = (4, 20, 14)
SILVER = (199, 212, 226)
BRONZE = (218, 147, 92)
PILL = (5, 15, 27, 225)

SANS = "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf"
SANS_B = "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"
MONO = "/usr/share/fonts/truetype/liberation/LiberationMono-Regular.ttf"

def font(size, bold=False, mono=False):
    return ImageFont.truetype(MONO if mono else (SANS_B if bold else SANS), size)

def canvas(color=BG):
    im = Image.new("RGB", (W, H), color)
    return im, ImageDraw.Draw(im, "RGBA")

def rr(d, box, r, fill=None, outline=None, width=1):
    d.rounded_rectangle(box, radius=r, fill=fill, outline=outline, width=width)

def text(d, xy, s, size=30, color=TEXT, bold=False, mono=False, anchor="la", tracking=0):
    if tracking:
        x, y = xy
        for ch in s:
            d.text((x, y), ch, font=font(size, bold, mono), fill=color, anchor="la")
            x += d.textlength(ch, font=font(size, bold, mono)) + tracking
        return x
    d.text(xy, s, font=font(size, bold, mono), fill=color, anchor=anchor)

def tw(d, s, size=30, bold=False, mono=False):
    return d.textlength(s, font=font(size, bold, mono))

def text_condensed(im, xy, s, size, color, anchor="la", squeeze=0.82, italic=False):
    """Heavy tight numeral/headline: render bold, squeeze horizontally."""
    f = font(size, bold=True)
    tmp = Image.new("RGBA", (int(ImageDraw.Draw(im).textlength(s, font=f)) + 8, size + 24), (0, 0, 0, 0))
    td = ImageDraw.Draw(tmp)
    td.text((2, 2), s, font=f, fill=color + (255,))
    tmp = tmp.resize((max(1, int(tmp.width * squeeze)), tmp.height))
    if italic:
        tmp = tmp.transform((tmp.width + 24, tmp.height), Image.AFFINE, (1, -0.22, 4, 0, 1, 0))
    x, y = xy
    if anchor == "ra":
        x -= tmp.width
    elif anchor == "ma":
        x -= tmp.width / 2
    im.paste(tmp, (int(x), int(y)), tmp)
    return tmp.width

def wrap(d, s, size, max_w, bold=False):
    words, lines, cur = s.split(), [], ""
    for w in words:
        t = (cur + " " + w).strip()
        if tw(d, t, size, bold) <= max_w:
            cur = t
        else:
            lines.append(cur); cur = w
    if cur:
        lines.append(cur)
    return lines

def brackets(d, x, y, size, color, width=6, dot=False):
    arm = size * 0.34
    corners = [((x, y + arm), (x, y), (x + arm, y)),
               ((x + size - arm, y), (x + size, y), (x + size, y + arm)),
               ((x + size, y + size - arm), (x + size, y + size), (x + size - arm, y + size)),
               ((x + arm, y + size), (x, y + size), (x, y + size - arm))]
    for a, b, c in corners:
        d.line([a, b, c], fill=color, width=width, joint="curve")
        for pt in (a, c):
            d.ellipse([pt[0] - width / 2, pt[1] - width / 2,
                       pt[0] + width / 2, pt[1] + width / 2], fill=color)
    if dot:
        r = size * 0.07
        d.ellipse([x + size / 2 - r, y + size / 2 - r,
                   x + size / 2 + r, y + size / 2 + r], fill=color)

def gradient_border_tile(im, x, y, s):
    """Logo tile: navy fill, cyan->pink gradient edge, mint brackets."""
    layer = Image.new("RGBA", (s + 24, s + 24), (0, 0, 0, 0))
    ld = ImageDraw.Draw(layer)
    for i in range(s):
        t = i / max(s - 1, 1)
        col = tuple(int(CYAN[k] + (PINK[k] - CYAN[k]) * t) for k in range(3))
        ld.line([(12 + i, 12), (12 + i, 12 + s)], fill=col + (255,))
    mask = Image.new("L", layer.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([12, 12, 12 + s, 12 + s], radius=int(s * 0.28), fill=255)
    im.paste(layer, (x - 12, y - 12), mask)
    d = ImageDraw.Draw(im, "RGBA")
    rr(d, [x + 4, y + 4, x + s - 4, y + s - 4], int(s * 0.24), fill=NAVY)
    g = s * 0.58
    brackets(d, x + (s - g) / 2, y + (s - g) / 2, g, MINT, width=5, dot=True)
    return d

def logo(im, x, y, compact=False):
    s = 72 if compact else 104
    d = gradient_border_tile(im, x, y, s)
    tx = x + s + (16 if compact else 20)
    if compact:
        # Stacked wordmark (device fix: single line overflowed 390pt)
        text_condensed(im, (tx, y + 2), "Grand", 34, TEXT)
        text_condensed(im, (tx, y + 38), "Vault", 34, TEXT)
    else:
        text_condensed(im, (tx, y + 2), "Grand Vault", 48, TEXT)
        d = ImageDraw.Draw(im, "RGBA")
        text(d, (tx + 2, y + 64), "STREET SCANNER",
             22, CYAN, bold=True, tracking=6)
    return ImageDraw.Draw(im, "RGBA")

def close_btn(d, x, y):
    d.ellipse([x, y, x + 72, y + 72], fill=RAISED, outline=HAIR, width=2)
    d.line([(x + 26, y + 26), (x + 46, y + 46)], fill=TEXT, width=5)
    d.line([(x + 46, y + 26), (x + 26, y + 46)], fill=TEXT, width=5)

def photo_cover(path, w, h, crop_y=0.5):
    im = Image.open(path).convert("RGB")
    scale = max(w / im.width, h / im.height)
    im = im.resize((int(im.width * scale) + 1, int(im.height * scale) + 1))
    x = (im.width - w) // 2
    y = int((im.height - h) * crop_y)
    return im.crop((x, y, x + w, y + h))

def paste_rounded(im, photo, x, y, r=24):
    mask = Image.new("L", photo.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, photo.width - 1, photo.height - 1], radius=r, fill=255)
    im.paste(photo, (x, y), mask)

def scrim(im, height=380, alpha=150):
    layer = Image.new("RGBA", (W, height), (0, 0, 0, 0))
    ld = ImageDraw.Draw(layer)
    for yy in range(height):
        ld.line([(0, yy), (W, yy)], fill=(0, 0, 0, int(alpha * (1 - yy / height))))
    im.paste(layer, (0, 0), layer)

ASSETS = os.path.join(ROOT, "GrandVault/Assets.xcassets")
HERO = os.path.join(ASSETS, "HeroSports.imageset/HeroSports.jpg")
SUV = os.path.join(ASSETS, "DemoSUV.imageset/DemoSUV.jpg")
SEDAN = os.path.join(ASSETS, "DemoSedan.imageset/DemoSedan.jpg")

OUTLINES = {
    "SUVs": [(.04,.78),(.05,.55),(.10,.50),(.18,.30),(.26,.24),(.72,.24),(.82,.28),(.94,.42),(.96,.55),(.96,.78),(.86,.80),(.66,.80),(.34,.80),(.14,.80)],
    "default": [(.04,.77),(.06,.58),(.16,.52),(.30,.32),(.42,.27),(.62,.27),(.76,.42),(.92,.50),(.96,.60),(.96,.77),(.86,.80),(.66,.80),(.34,.80),(.14,.80)],
}

def silhouette(d, x, y, w, h, cat="default", fill=MUTED, wheel_bg=RAISED):
    pts = [(x + px * w, y + py * h) for px, py in OUTLINES.get(cat, OUTLINES["default"])]
    d.polygon(pts, fill=fill)
    for cx in (.24, .76):
        r = h * .11
        cy = y + h * .80
        d.ellipse([x + w * cx - r, cy - r, x + w * cx + r, cy + r], fill=wheel_bg)
        d.ellipse([x + w * cx - r * .45, cy - r * .45,
                   x + w * cx + r * .45, cy + r * .45], fill=SECONDARY)

# --- small icons ---
def flame(d, cx, cy, s=40, color=FLAME):
    # Teardrop flame: pointed tip leaning right, round base.
    pts = [(cx + s * .18, cy - s * .95), (cx + s * .30, cy - s * .45),
           (cx + s * .62, cy - s * .05), (cx + s * .55, cy + s * .45),
           (cx + s * .25, cy + s * .78), (cx - s * .25, cy + s * .78),
           (cx - s * .58, cy + s * .42), (cx - s * .52, cy - s * .05),
           (cx - s * .22, cy - s * .38), (cx - s * .05, cy - s * .62)]
    d.polygon(pts, fill=color)
    d.ellipse([cx - s * .20, cy + s * .18, cx + s * .20, cy + s * .68], fill=(255, 214, 150))

def trophy(d, cx, cy, s=44, color=GOLD, fill=False):
    d.polygon([(cx - s * .42, cy - s * .52), (cx + s * .42, cy - s * .52),
               (cx + s * .30, cy + s * .06), (cx - s * .30, cy + s * .06)],
              fill=color if fill else None, outline=color, width=5)
    d.arc([cx - s * .74, cy - s * .54, cx - s * .18, cy + s * .04], 90, 270, fill=color, width=5)
    d.arc([cx + s * .18, cy - s * .54, cx + s * .74, cy + s * .04], 270, 90, fill=color, width=5)
    d.line([(cx, cy + s * .06), (cx, cy + s * .36)], fill=color, width=6)
    d.line([(cx - s * .32, cy + s * .46), (cx + s * .32, cy + s * .46)], fill=color, width=6)

def target_icon(d, cx, cy, s=24, color=CYAN):
    for r in (s, s * .62, s * .26):
        d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=color, width=4)

def check_circle(d, cx, cy, r=20, color=MINT, width=5):
    d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=color, width=width)
    d.line([(cx - r * .45, cy), (cx - r * .12, cy + r * .38), (cx + r * .52, cy - r * .42)],
           fill=color, width=width, joint="curve")

def gamepad(d, cx, cy, s=26, color=PINK):
    rr(d, [cx - s, cy - s * .55, cx + s, cy + s * .55], int(s * .5), outline=color, width=4)
    d.line([(cx - s * .55, cy), (cx - s * .25, cy)], fill=color, width=4)
    d.line([(cx - s * .40, cy - s * .18), (cx - s * .40, cy + s * .18)], fill=color, width=4)
    for dx, dy in [(0.38, -0.18), (0.62, 0.10)]:
        d.ellipse([cx + s * dx - 4, cy + s * dy - 4, cx + s * dx + 4, cy + s * dy + 4], fill=color)

def diamond(d, cx, cy, s=24, color=GOLD_PALE):
    d.polygon([(cx - s, cy - s * .35), (cx - s * .45, cy - s * .8), (cx + s * .45, cy - s * .8),
               (cx + s, cy - s * .35), (cx, cy + s * .95)], outline=color, width=4)
    d.line([(cx - s, cy - s * .35), (cx + s, cy - s * .35)], fill=color, width=3)
    d.line([(cx - s * .45, cy - s * .8), (cx, cy + s * .95)], fill=color, width=3)
    d.line([(cx + s * .45, cy - s * .8), (cx, cy + s * .95)], fill=color, width=3)

def car_icon(d, cx, cy, s=26, color=TEXT):
    rr(d, [cx - s, cy - s * .1, cx + s, cy + s * .55], 8, outline=color, width=4)
    d.line([(cx - s * .72, cy - s * .1), (cx - s * .42, cy - s * .62),
            (cx + s * .42, cy - s * .62), (cx + s * .72, cy - s * .1)], fill=color, width=4, joint="curve")
    for dx in (-0.55, 0.55):
        d.ellipse([cx + s * dx - 6, cy + s * .42, cx + s * dx + 6, cy + s * .42 + 12], fill=color)

def garage_icon(d, cx, cy, s=30, color=TEXT):
    d.line([(cx - s, cy - s * .25), (cx, cy - s * .85), (cx + s, cy - s * .25)], fill=color, width=5, joint="curve")
    d.rectangle([cx - s * .72, cy - s * .25, cx + s * .72, cy + s * .8], outline=color, width=5)
    for i in range(3):
        yy = cy + s * (0.02 + i * 0.26)
        d.line([(cx - s * .72, yy), (cx + s * .72, yy)], fill=color, width=4)

def lock_icon(d, cx, cy, s=26, color=GOLD):
    d.arc([cx - s * .34, cy - s * .55, cx + s * .34, cy + s * .1], 180, 360, fill=color, width=5)
    rr(d, [cx - s * .48, cy - s * .08, cx + s * .48, cy + s * .55], 5, fill=color)

def save(im, name):
    im.save(os.path.join(OUT, name))
    print(name)

src = open(os.path.join(ROOT, "GrandVault/ViceCatalog.swift")).read()
VICE = [{"fictional": m.group(1), "real": m.group(2), "category": m.group(3)}
        for m in re.finditer(r'fictionalName: "([^"]+)", realName: "([^"]+)", category: "([^"]+)"', src)]
assert len(VICE) == 176, len(VICE)

# ---------- scanner chrome ----------
def scanner_base(photo, crop_y=0.42, streak=1, bounties="0/3"):
    im = Image.new("RGB", (W, H), BAR)
    im.paste(photo_cover(photo, W, PHOTO_H, crop_y), (0, 0))
    scrim(im)
    d = logo(im, 28, 104, compact=True)
    # alias + streak pill
    px0, py0, px1, py1 = 320, 104, 572, 192
    rr(d, [px0, py0, px1, py1], 46, fill=PILL, outline=HAIR, width=2)
    text(d, (px0 + 26, py0 + 46), "Driver-27…", 29, TEXT, bold=True, anchor="lm")
    d.line([(px1 - 92, py0 + 20), (px1 - 92, py1 - 20)], fill=HAIR, width=2)
    flame(d, px1 - 58, py0 + 46, 30)
    text_condensed(im, (px1 - 28, py0 + 24), str(streak), 36, TEXT)
    d = ImageDraw.Draw(im, "RGBA")
    # share + help circles
    for cx, glyph in [(632, "down"), (724, "?")]:
        d.ellipse([cx - 40, 104, cx + 40, 184], fill=PILL, outline=HAIR, width=2)
        if glyph == "down":
            d.line([(cx, 126), (cx, 158)], fill=TEXT, width=5)
            d.line([(cx - 14, 146), (cx, 160), (cx + 14, 146)], fill=TEXT, width=5, joint="curve")
            d.line([(cx - 18, 170), (cx + 18, 170)], fill=TEXT, width=5)
        else:
            text(d, (cx, 146), "?", 40, TEXT, bold=True, anchor="mm")
    # Daily Bounties pill
    bx0, by0 = 28, 224
    bw = 452
    rr(d, [bx0, by0, bx0 + bw, by0 + 96], 48, fill=PILL, outline=CYAN + (200,), width=3)
    target_icon(d, bx0 + 52, by0 + 48, 24)
    text(d, (bx0 + 96, by0 + 48), "Daily Bounties", 33, TEXT, bold=True, anchor="lm")
    d.line([(bx0 + 336, by0 + 22), (bx0 + 336, by0 + 74)], fill=HAIR, width=2)
    text_condensed(im, (bx0 + 356, by0 + 26), bounties, 36, CYAN)
    d = ImageDraw.Draw(im, "RGBA")
    text(d, (bx0 + bw - 26, by0 + 48), "›", 40, SECONDARY, bold=True, anchor="mm")
    return im, d

def tab_bar(d, selected="Scanner"):
    """Bottom tab bar: Scanner / Garage / Leaderboard / Settings."""
    top = H - 168
    d.rectangle([0, top, W, H], fill=BAR)
    d.line([(0, top), (W, top)], fill=HAIR, width=2)
    tabs = [("Scanner", "viewfinder"), ("Garage", "garage"),
            ("Leaderboard", "trophy"), ("Settings", "gear")]
    for i, (label, kind) in enumerate(tabs):
        cx = int(W * (i + 0.5) / 4)
        col = MINT if label == selected else MUTED
        cy = top + 52
        if kind == "viewfinder":
            brackets(d, cx - 24, cy - 24, 48, col, width=5, dot=True)
        elif kind == "garage":
            garage_icon(d, cx, cy, 30, col)
        elif kind == "trophy":
            trophy(d, cx, cy, 40, col, fill=(label == selected))
        else:
            d.ellipse([cx - 22, cy - 22, cx + 22, cy + 22], outline=col, width=6)
            d.ellipse([cx - 7, cy - 7, cx + 7, cy + 7], fill=col)
        text(d, (cx, top + 96), label, 24, col, bold=True, anchor="ma")
    return d

def bottom_bar(im, state="idle", pct="Hold to scan"):
    """Smaller 80pt hold-to-scan button low in thumb reach, Photo and
    Demo flanking it, tab bar below."""
    d = ImageDraw.Draw(im, "RGBA")
    d.rectangle([0, PHOTO_H, W, H], fill=BAR)
    cy = H - 168 - 150          # centre row just above the tab bar
    for cx, lab in [(140, "Photo"), (W - 140, "Demo")]:
        d.ellipse([cx - 54, cy - 54, cx + 54, cy + 54], fill=CARD, outline=HAIR, width=2)
        if lab == "Photo":
            rr(d, [cx - 26, cy - 20, cx + 26, cy + 20], 8, outline=TEXT, width=5)
            d.ellipse([cx - 9, cy - 9, cx + 9, cy + 9], outline=TEXT, width=5)
        else:
            d.polygon([(cx - 14, cy - 22), (cx - 14, cy + 22), (cx + 24, cy)], fill=TEXT)
        text(d, (cx, cy + 68), lab, 25, SECONDARY, bold=True, anchor="ma")
    # centre mint button (80pt) with gradient ring
    cx, cyy, r = W // 2, cy - 18, 80
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse([cx - r - 10, cyy - r - 10, cx + r + 10, cyy + r + 10], fill=MINT + (90,))
    im.paste(Image.alpha_composite(im.convert("RGBA"), glow.filter(ImageFilter.GaussianBlur(24))).convert("RGB"), (0, 0))
    d = ImageDraw.Draw(im, "RGBA")
    d.ellipse([cx - r, cyy - r, cx + r, cyy + r], fill=MINT)
    for i in range(180):
        a0 = -90 + i * 2
        t = i / 180
        stops = [(0.0, CYAN), (0.38, (111, 141, 245)), (0.72, PINK), (1.0, CYAN)]
        for (t0, c0), (t1, c1) in zip(stops, stops[1:]):
            if t0 <= t <= t1:
                u = (t - t0) / (t1 - t0)
                col = tuple(int(c0[k] + (c1[k] - c0[k]) * u) for k in range(3))
        d.arc([cx - r - 10, cyy - r - 10, cx + r + 10, cyy + r + 10],
              a0, a0 + 3, fill=col, width=9)
    if state == "result":
        check_circle(d, cx, cyy, 44, DARK, width=7)
    else:
        brackets(d, cx - 36, cyy - 36, 72, DARK, width=8, dot=True)
    text_condensed(im, (cx, cyy + r + 22), pct, 34, TEXT, anchor="ma")
    d = ImageDraw.Draw(im, "RGBA")
    tab_bar(d, "Scanner")
    return d

def connector(d, card_top, height):
    dot_x, dot_y = int(W * 0.62), card_top - height
    foot_x = int(W * 0.30)
    d.line([(dot_x, dot_y), (foot_x, card_top - 30), (foot_x, card_top)],
           fill=CYAN, width=5, joint="curve")
    d.ellipse([dot_x - 26, dot_y - 26, dot_x + 26, dot_y + 26], outline=CYAN, width=6)
    d.ellipse([dot_x - 11, dot_y - 11, dot_x + 11, dot_y + 11], fill=TEXT)

def chamfer_points(x0, y0, x1, y1, cut=40, notch=True):
    pts = [(x0 + cut, y0)]
    if notch:
        n1, n2 = x0 + (x1 - x0) * 0.30, x0 + (x1 - x0) * 0.52
        pts += [(n1, y0), (n1 + 28, y0 - 14), (n2, y0 - 14), (n2 + 28, y0)]
    pts += [(x1 - cut, y0), (x1, y0 + cut), (x1, y1 - cut), (x1 - cut, y1),
            (x0 + cut, y1), (x0, y1 - cut), (x0, y0 + cut)]
    return pts

ROWS = [
    ("car", "Base Value", "$202.5K", TEXT),
    ("trophy", "World First", "+$101.25K", GOLD),
    ("pad", "Vice bonus", "+$50,625", PINK),
    ("diamond", "Legendary Rarity", "+$15,000", GOLD_PALE),
]

def breakdown_rows(im, d, x, y, w, rows=ROWS, step=62):
    for icon, label, amount, col in rows:
        cx, cy = x + 24, y + 24
        if icon == "car":
            car_icon(d, cx, cy, 26, col)
        elif icon == "trophy":
            trophy(d, cx, cy, 30, col, fill=True)
        elif icon == "pad":
            gamepad(d, cx, cy, 27, col)
        elif icon == "diamond":
            diamond(d, cx, cy, 24, col)
        elif icon == "flame":
            flame(d, cx, cy, 30, col)
        text(d, (x + 68, cy), label, 33, col, bold=True, anchor="lm")
        text_condensed(im, (x + w, y), amount, 38, col, anchor="ra")
        d = ImageDraw.Draw(im, "RGBA")
        y += step
    return y, d

def streak_banner(im, x, y, w, days=1, sub="2 more days to +2%"):
    d = ImageDraw.Draw(im, "RGBA")
    rr(d, [x, y, x + w, y + 118], 28, fill=BROWN, outline=FLAME + (160,), width=2)
    flame(d, x + 62, y + 59, 46)
    text_condensed(im, (x + 128, y + 18), f"{days}-DAY STREAK!", 48, TEXT, italic=True)
    d = ImageDraw.Draw(im, "RGBA")
    text(d, (x + 130, y + 76), sub, 31, GOLD, bold=True)
    return d

# ---------- 00 Landing ----------
im = Image.new("RGB", (W, H), BG)
hero_h = int(H * 0.52)
im.paste(photo_cover(HERO, W, hero_h, 0.52), (0, 0))
scrim(im, 340, 150)
fade = Image.new("RGBA", (W, 300), (0, 0, 0, 0))
fd = ImageDraw.Draw(fade)
for yy in range(300):
    fd.line([(0, yy), (W, yy)], fill=BG + (int(255 * yy / 300),))
im.paste(fade, (0, hero_h - 300), fade)
d = logo(im, 40, 104)
y = hero_h + 24
for line in wrap(d, "Scan a car. Know what it is, and what it is worth.", 58, W - 80, bold=True):
    text_condensed(im, (40, y), line, 58, TEXT)
    y += 70
d = ImageDraw.Draw(im, "RGBA")
y += 10
for line in wrap(d, "Hold the scanner on a real vehicle. It lands in your garage "
                    "with every bonus it earns, and your garage value ranks you "
                    "against other drivers.", 31, W - 80):
    text(d, (40, y), line, 31, SECONDARY)
    y += 42
y += 22
for row in [[("trophy", "World First +50%", GOLD), ("flame", "Streaks", FLAME)],
            [("target", "Daily Bounties", CYAN), ("pad", "Vice bonus +25%", PINK)]]:
    x = 40
    for icon, label, col in row:
        w = int(tw(d, label, 27, bold=True)) + 96
        rr(d, [x, y, x + w, y + 72], 36, fill=CARD, outline=col + (170,), width=2)
        if icon == "trophy":
            trophy(d, x + 40, y + 36, 26, col, fill=True)
        elif icon == "flame":
            flame(d, x + 40, y + 36, 26, col)
        elif icon == "target":
            target_icon(d, x + 40, y + 36, 20, col)
        else:
            gamepad(d, x + 40, y + 36, 24, col)
        text(d, (x + 76, y + 36), label, 27, TEXT, bold=True, anchor="lm")
        x += w + 16
    y += 88
rr(d, [40, H - 264, W - 40, H - 156], 28, fill=MINT)
text(d, (W / 2, H - 210), "Sign in", 34, DARK, bold=True, anchor="mm")
text(d, (W / 2, H - 100), "How it works", 30, CYAN, bold=True, anchor="mm")
save(im, "00-landing.png")

# ---------- 01 Scanner home ----------
im, d = scanner_base(SUV, 0.42, streak=1, bounties="1/3")
arm, inset = 68, 50
for (x, yy, fx, fy) in [(inset, 372, 1, 1), (W - inset, 372, -1, 1),
                        (inset, PHOTO_H - 62, 1, -1), (W - inset, PHOTO_H - 62, -1, -1)]:
    d.line([(x, yy + fy * arm), (x, yy), (x + fx * arm, yy)], fill=CYAN, width=6, joint="curve")
hint = "Frame the whole vehicle"
hw = int(tw(d, hint, 27, bold=True)) + 56
rr(d, [(W - hw) / 2, PHOTO_H - 112, (W + hw) / 2, PHOTO_H - 40], 36, fill=PILL, outline=HAIR, width=2)
text(d, (W / 2, PHOTO_H - 76), hint, 27, TEXT, bold=True, anchor="mm")
bottom_bar(im, "idle", "Hold to scan")
save(im, "01-scanner.png")

# ---------- 02 Result expanded (reference composition) ----------
im, d = scanner_base(SUV, 0.40, streak=1, bounties="0/3")
card_x0, card_x1 = 28, W - 28
card_y1 = PHOTO_H - 20
card_y0 = card_y1 - 640
connector(d, card_y0, 118)
# gold glow
glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
ImageDraw.Draw(glow).polygon(chamfer_points(card_x0, card_y0, card_x1, card_y1),
                             outline=GOLD + (200,), width=10)
im.paste(Image.alpha_composite(im.convert("RGBA"), glow.filter(ImageFilter.GaussianBlur(18))).convert("RGB"), (0, 0))
d = ImageDraw.Draw(im, "RGBA")
d.polygon(chamfer_points(card_x0, card_y0, card_x1, card_y1), fill=NAVY + (248,))
d.line(chamfer_points(card_x0, card_y0, card_x1, card_y1) + [chamfer_points(card_x0, card_y0, card_x1, card_y1)[0]],
       fill=GOLD, width=5, joint="curve")
x, y, inner_w = card_x0 + 36, card_y0 + 34, (card_x1 - card_x0) - 72
check_circle(d, x + 20, y + 22, 20, MINT)
# Header: "Added to garage" single line on its own row, X far right
# of that row only; name/total share the next baseline (device fix).
text(d, (x + 56, y + 22), "Added to garage", 32, MINT, bold=True, anchor="lm")
d.ellipse([x + inner_w - 52, y - 4, x + inner_w, y + 48], fill=RAISED)
d.line([(x + inner_w - 38, y + 8), (x + inner_w - 14, y + 36)], fill=MUTED, width=5)
d.line([(x + inner_w - 14, y + 8), (x + inner_w - 38, y + 36)], fill=MUTED, width=5)
text_condensed(im, (x, y + 62), "Lamborghini Urus", 48, TEXT)
text_condensed(im, (x + inner_w, y + 44), "+$369,375", 66, MINT, anchor="ra")
d = ImageDraw.Draw(im, "RGBA")
y += 150
d.line([(x, y), (x + inner_w, y)], fill=HAIR, width=2)
y += 26
y, d = breakdown_rows(im, d, x, y, inner_w, step=56)
y += 10
d = streak_banner(im, x, y, inner_w)
y += 136
text(d, (x, y + 18), "Not this vehicle?", 28, CYAN, bold=True, anchor="lm")
text(d, (x + inner_w - 40, y + 18), "SUVs", 26, MUTED, bold=True, anchor="rm")
d.line([(x + inner_w - 14, y + 10), (x + inner_w, y + 24), (x + inner_w + 14, y + 10)], fill=MUTED, width=5, joint="curve")
bottom_bar(im, "result", "100%")
save(im, "02-result-expanded.png")

# ---------- 03 Result collapsed ----------
im, d = scanner_base(SUV, 0.40, streak=1, bounties="0/3")
card_y1 = PHOTO_H - 236
card_y0 = card_y1 - 176
connector(d, card_y0, 240)
rr(d, [card_x0, card_y0, card_x1, card_y1], 44, fill=NAVY + (248,), outline=CYAN + (170,), width=3)
x, y = card_x0 + 36, card_y0 + 30
check_circle(d, x + 20, y + 22, 20, MINT)
text(d, (x + 56, y + 22), "Added to garage", 34, MINT, bold=True, anchor="lm")
text_condensed(im, (x, y + 62), "Lamborghini Urus", 46, TEXT)
text_condensed(im, (card_x1 - 76, y + 40), "+$369,375", 64, MINT_DIM, anchor="ra")
d = ImageDraw.Draw(im, "RGBA")
d.line([(card_x1 - 50, card_y0 + 96), (card_x1 - 36, card_y0 + 82), (card_x1 - 22, card_y0 + 96)], fill=MUTED, width=5, joint="curve")
bottom_bar(im, "result", "100%")
save(im, "03-result-collapsed.png")

# ---------- sheets ----------
def sheet_header(im, title, trailing=None):
    d = ImageDraw.Draw(im, "RGBA")
    text_condensed(im, (40, 44), title, 50, TEXT)
    if trailing:
        text_condensed(im, (W - 150, 52), trailing, 40, MINT, anchor="ra")
        d = ImageDraw.Draw(im, "RGBA")
    close_btn(d, W - 112, 40)
    return d

def filter_row(d, selected):
    x = 40
    for label in ["All", "Vice Vehicles"]:
        w = int(tw(d, label, 30, bold=True)) + 72
        sel = label == selected
        rr(d, [x, 150, x + w, 234], 42, fill=MINT if sel else CARD,
           outline=None if sel else HAIR, width=2)
        text(d, (x + w / 2, 192), label, 30, DARK if sel else SECONDARY, bold=True, anchor="mm")
        x += w + 16

# ---------- 04 Garage ----------
im, d = canvas()
text_condensed(im, (40, 60), "Garage", 56, TEXT)
text_condensed(im, (W - 40, 66), "$482,375", 40, MINT, anchor="ra")
d = ImageDraw.Draw(im, "RGBA")
filter_row(d, "All")
rr(d, [40, 262, W - 40, 346], 28, fill=CARD, outline=GOLD + (170,), width=2)
target_icon(d, 84, 304, 20, GOLD)
text(d, (124, 304), "Bounty credit", 29, SECONDARY, bold=True, anchor="lm")
text_condensed(im, (W - 300, 282), "+$3,000", 36, GOLD, anchor="ra")
d = ImageDraw.Draw(im, "RGBA")
text(d, (W - 64, 304), "included in total", 24, MUTED, bold=True, anchor="rm")
cards = [(SUV, "Lamborghini Urus", "SUVs", "$369,375", "+$50,625 Vice bonus", 0.40),
         (HERO, "Ford Mustang GT", "Muscle", "$53,750", "+$10,750 Vice bonus", 0.55),
         (SEDAN, "Hyundai Sonata", "Sedans", "$31,500", None, 0.45),
         (SUV, "Toyota Corolla Cross", "SUVs", "$28,500", None, 0.42)]
for i, (photo, title, cat, val, bonus, cy_) in enumerate(cards):
    x = 40 + (i % 2) * 360
    y = 382 + (i // 2) * 512
    w = 340
    # Fixed card height per row; photo clipped to its 4:3 box inside
    # the padding, text block below it (device overlap fix).
    rr(d, [x, y, x + w, y + 472], 36, fill=CARD, outline=HAIR, width=2)
    paste_rounded(im, photo_cover(photo, w - 40, 225, cy_), x + 20, y + 20, 24)
    d = ImageDraw.Draw(im, "RGBA")
    for j, line in enumerate(wrap(d, title, 29, w - 40, bold=True)[:2]):
        text(d, (x + 20, y + 262 + j * 38), line, 29, TEXT, bold=True)
    text(d, (x + 20, y + 346), cat, 26, CYAN, bold=True)
    text_condensed(im, (x + 20, y + 384), val, 40, MINT)
    d = ImageDraw.Draw(im, "RGBA")
    if bonus:
        text(d, (x + 20, y + 436), bonus, 25, PINK, bold=True)
tab_bar(d, "Garage")
save(im, "04-garage.png")

# ---------- 05 Vice catalog ----------
im, d = canvas()
text_condensed(im, (40, 60), "Garage", 56, TEXT)
text_condensed(im, (W - 40, 66), "$482,375", 40, MINT, anchor="ra")
d = ImageDraw.Draw(im, "RGBA")
filter_row(d, "Vice Vehicles")
text_condensed(im, (40, 276), "Vice Vehicles", 40, TEXT)
d = ImageDraw.Draw(im, "RGBA")
text(d, (40, 336), "3/176 found", 27, PINK, bold=True)
rr(d, [W - 280, 268, W - 40, 352], 28, fill=CARD, outline=HAIR, width=2)
text(d, (W - 176, 310), "Category", 29, TEXT, bold=True, anchor="mm")
d.line([(W - 92, 302), (W - 78, 316), (W - 64, 302)], fill=SECONDARY, width=5, joint="curve")
text(d, (40, 408), "Coupes", 32, TEXT, bold=True)
text(d, (196, 414), "1/25", 25, CYAN, bold=True)
coupes = [v for v in VICE if v["category"] == "Coupes"][:6]
for i, v in enumerate(coupes):
    x = 40 + (i % 2) * 360
    y = 472 + (i // 2) * 392
    w = 340
    found = i == 0
    rr(d, [x, y, x + w, y + 216], 28, fill=RAISED,
       outline=MINT + (170,) if found else HAIR, width=2)
    silhouette(d, x + 24, y + 40, w - 48, 150, fill=MINT if found else MUTED)
    if not found:
        lock_icon(d, x + w - 42, y + 46, 26)
    text(d, (x, y + 240), v["fictional"], 30, TEXT if found else SECONDARY, bold=True)
    text(d, (x, y + 288), v["real"], 26, MUTED)
save(im, "05-vice-catalog.png")

# ---------- 06 Leaderboard ----------
im, d = canvas()
trophy(d, 70, 78, 44, GOLD, fill=True)
text_condensed(im, (128, 44), "Leaderboard", 54, TEXT)
d = ImageDraw.Draw(im, "RGBA")
close_btn(d, W - 112, 40)
rr(d, [40, 160, W - 40, 292], 36, fill=CARD, outline=MINT + (190,), width=3)
text_condensed(im, (72, 192), "#128", 44, GOLD)
d = ImageDraw.Draw(im, "RGBA")
text(d, (210, 196), "Driver-8f3ka92d1", 31, TEXT, bold=True)
text(d, (210, 240), "Your garage · $482,375", 27, SECONDARY, bold=True)
rr(d, [40, 320, W - 40, 472], 36, fill=CARD, outline=GOLD + (160,), width=2)
for i, line in enumerate(wrap(d, "Refer a friend and you both get $1,000 added to "
                                 "your garage when they scan their first vehicle.", 28, 440)):
    text(d, (72, 352 + i * 38), line, 28, SECONDARY, bold=True)
rr(d, [W - 216, 352, W - 72, 440], 28, fill=RAISED, outline=HAIR, width=2)
text(d, (W - 144, 396), "Refer", 30, TEXT, bold=True, anchor="mm")
text_condensed(im, (40, 516), "Top 50", 42, TEXT)
d = ImageDraw.Draw(im, "RGBA")
text(d, (64, 592), "Rank", 25, CYAN, bold=True)
text(d, (180, 592), "Driver", 25, CYAN, bold=True)
text(d, (W - 64, 592), "Value", 25, CYAN, bold=True, anchor="ra")
rows = [("Driver-9f2ac41bd", "$31.4M"), ("Driver-07be19c3a", "$27.9M"),
        ("Driver-d41f08e72", "$24.6M"), ("Driver-3aa90f1c8", "$21.8M"),
        ("Driver-b812de045", "$19.3M"), ("Driver-5c6e27a91", "$17.1M"),
        ("Driver-8f3ka92d1", "$482k")]
medals = [GOLD, SILVER, BRONZE]
for i, (alias, val) in enumerate(rows):
    y = 640 + i * 108
    rank = i + 1
    you = i == len(rows) - 1
    if you:
        rr(d, [40, y, W - 40, y + 108], 28, fill=(16, 52, 44))
    rank_col = medals[i] if rank <= 3 else MUTED
    text_condensed(im, (64, y + 34), str(rank), 38 if rank <= 3 else 32, rank_col)
    d = ImageDraw.Draw(im, "RGBA")
    text(d, (180, y + 54), alias + (" (you)" if you else ""), 29, TEXT, bold=True, anchor="lm")
    text_condensed(im, (W - 64, y + 34), val, 36, MINT if you else TEXT, anchor="ra")
    d = ImageDraw.Draw(im, "RGBA")
    if not you:
        d.line([(40, y + 108), (W - 40, y + 108)], fill=HAIR, width=2)
save(im, "06-leaderboard.png")

# ---------- 07 Vehicle detail ----------
im, d = canvas()
im.paste(photo_cover(SUV, W, 560, 0.40), (0, 0))
d = ImageDraw.Draw(im, "RGBA")
close_btn(d, W - 112, 40)
y = 596
text_condensed(im, (40, y), "Lamborghini Urus", 52, TEXT)
d = ImageDraw.Draw(im, "RGBA")
y += 80
text(d, (40, y), "SUVs", 27, CYAN, bold=True)
text(d, (150, y), "Blue", 27, SECONDARY, bold=True)
y += 58
stats = [("Curb weight", "2,197 kg"), ("Power", "657 hp"), ("Torque", "850 Nm"),
         ("0–100 km/h", "3.3 s"), ("Top speed", "305 km/h"), ("Seats", "5")]
for label, val in stats[:3]:
    text(d, (40, y), label, 30, SECONDARY, bold=True)
    text(d, (W - 40, y), val, 30, TEXT, bold=True, anchor="ra")
    y += 46
    d.line([(40, y), (W - 40, y)], fill=HAIR, width=2)
    y += 26
# breakdown HUD card
card_y0, card_y1 = y + 8, y + 8 + 470
d.polygon(chamfer_points(40, card_y0, W - 40, card_y1, cut=32, notch=False), fill=NAVY)
d.line(chamfer_points(40, card_y0, W - 40, card_y1, cut=32, notch=False) +
       [chamfer_points(40, card_y0, W - 40, card_y1, cut=32, notch=False)[0]], fill=GOLD, width=4, joint="curve")
text_condensed(im, (72, card_y0 + 28), "Value breakdown", 38, TEXT)
d = ImageDraw.Draw(im, "RGBA")
yy, d = breakdown_rows(im, d, 72, card_y0 + 96, W - 144, step=58)
d.line([(72, yy + 4), (W - 72, yy + 4)], fill=HAIR, width=2)
text(d, (72, yy + 52), "Vehicle value", 30, SECONDARY, bold=True, anchor="lm")
text_condensed(im, (W - 72, yy + 22), "$369,375", 56, MINT, anchor="ra")
d = ImageDraw.Draw(im, "RGBA")
y = card_y1 + 28
d = streak_banner(im, 40, y, W - 80)
y += 160
rr(d, [40, y, W - 40, y + 108], 28, fill=MINT)
text(d, (W / 2, y + 54), "Back to garage", 33, DARK, bold=True, anchor="mm")
save(im, "07-vehicle-detail.png")

# ---------- 08 Daily Bounties ----------
im, d = canvas()
d = sheet_header(im, "Daily Bounties", "1/3")
y = 170
for line in wrap(d, "Three bounties a day. Each one you complete adds +$1,000 "
                    "bounty credit to your garage total.", 29, W - 80):
    text(d, (40, y), line, 29, SECONDARY, bold=True)
    y += 40
y += 26
bounties = [("Scan an SUV", 1, 1, True), ("Scan 2 cars today", 1, 2, False),
            ("Scan a Vice vehicle", 0, 1, False)]
for title, prog, target, done in bounties:
    rr(d, [40, y, W - 40, y + 172], 36, fill=CARD,
       outline=MINT + (190,) if done else HAIR, width=3 if done else 2)
    d.ellipse([72, y + 44, 168, y + 140], fill=MINT if done else RAISED)
    if done:
        d.line([(98, y + 92), (114, y + 110), (144, y + 72)], fill=DARK, width=8, joint="curve")
    else:
        target_icon(d, 120, y + 92, 30, CYAN)
    text(d, (200, y + 40), title, 33, TEXT, bold=True)
    rr(d, [200, y + 96, W - 240, y + 110], 7, fill=RAISED)
    if prog:
        rr(d, [200, y + 96, 200 + (W - 440) * prog // target, y + 110], 7, fill=MINT)
    text(d, (200, y + 126), f"{prog}/{target}", 27, CYAN, bold=True)
    text_condensed(im, (W - 72, y + 62), "+$1,000" if done else "$1,000", 38,
                   MINT if done else GOLD, anchor="ra")
    d = ImageDraw.Draw(im, "RGBA")
    y += 200
rr(d, [40, y + 8, W - 40, y + 140], 36, fill=CARD, outline=HAIR, width=2)
target_icon(d, 84, y + 74, 22, GOLD)
text(d, (128, y + 74), "Bounty credit earned so far", 30, TEXT, bold=True, anchor="lm")
text_condensed(im, (W - 72, y + 50), "+$3,000", 40, GOLD, anchor="ra")
d = ImageDraw.Draw(im, "RGBA")
y += 190
for line in wrap(d, "Bounties reset at midnight local time. Credit is credited once "
                    "per bounty per day, stays in your garage total, and counts "
                    "on the leaderboard.", 27, W - 80):
    text(d, (40, y), line, 27, MUTED, bold=True)
    y += 38
save(im, "08-bounties.png")

# ---------- 09 Settings ----------
im, d = canvas()
text_condensed(im, (40, 84), "Settings", 56, TEXT)
d = ImageDraw.Draw(im, "RGBA")
def settings_card(y, h):
    rr(d, [40, y, W - 40, y + h], 36, fill=CARD, outline=HAIR, width=2)
    return y
y = settings_card(190, 300)
d.ellipse([72, y + 36, 184, y + 148], fill=RAISED, outline=HAIR, width=2)
text(d, (128, y + 92), "◉", 52, MINT, bold=True, anchor="mm")
text(d, (212, y + 52), "Driver-27f3a9c1d", 34, TEXT, bold=True)
text(d, (212, y + 104), "Guest driver", 27, SECONDARY)
text(d, (W - 72, y + 52), "Edit", 28, CYAN, bold=True, anchor="ra")
for i, (val, lab) in enumerate([("$56,250", "Garage value"), ("4", "Scans"), ("1", "Streak")]):
    x = 72 + i * 220
    text_condensed(im, (x, y + 176), val, 36, MINT)
    d = ImageDraw.Draw(im, "RGBA")
    text(d, (x, y + 228), lab, 24, MUTED, bold=True)
y = settings_card(530, 470)
text(d, (72, y + 40), "Account", 34, TEXT, bold=True)
for i, line in enumerate(wrap(d, "You are playing as a guest. Sign in only to back up "
                                 "your garage and restore it on a new phone.", 27, W - 144)):
    text(d, (72, y + 96 + i * 36), line, 27, SECONDARY)
rr(d, [72, y + 190, W - 72, y + 290], 28, outline=TEXT, width=3)
text(d, (W / 2, y + 240), "Continue with Apple", 30, TEXT, bold=True, anchor="mm")
rr(d, [72, y + 314, W - 72, y + 414], 28, fill=RAISED, outline=HAIR, width=2)
text(d, (W / 2, y + 364), "G   Continue with Google", 30, TEXT, bold=True, anchor="mm")
y = settings_card(1040, 330)
text(d, (72, y + 40), "Ads", 34, TEXT, bold=True)
for i, line in enumerate(wrap(d, "Free with a small banner and an occasional ad. "
                                 "Remove them forever — no subscription.", 27, W - 144)):
    text(d, (72, y + 96 + i * 36), line, 27, SECONDARY)
rr(d, [72, y + 190, W - 72, y + 294], 28, fill=MINT)
text(d, (W / 2, y + 242), "Remove Ads — $2.99", 31, DARK, bold=True, anchor="mm")
tab_bar(d, "Settings")
save(im, "09-settings.png")

print("done")

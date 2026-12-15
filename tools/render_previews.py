#!/usr/bin/env python3
"""Render Grand Vault preview screens (780x1688 = 390x844pt @2x).

Unslopped design: ink neutral ramp, one streetlight-amber accent,
quiet chrome, colour only in the car photos. Mirrors Theme.swift.
Design pass follows "unslop" by Damir Sokolovsky (@heydamir), CC BY 4.0.
"""
import os, re
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.expanduser("~/workspace/grand-vault")
OUT = os.path.join(ROOT, "previews")
os.makedirs(OUT, exist_ok=True)
W, H = 780, 1688

# Theme.swift tokens
BG = (11, 13, 20)            # #0B0D14
CARD = (17, 20, 28)          # #11141C
RAISED = (26, 30, 40)        # #1A1E28
HAIR = (34, 37, 46)          # white 8% over bg, approx
TEXT = (238, 240, 245)       # #EEF0F5
SECONDARY = (163, 169, 184)  # #A3A9B8
MUTED = (122, 130, 150)      # #7A8296
AMBER = (240, 168, 50)       # #F0A832
DARK = (11, 13, 20)
SILVER = (184, 194, 207)
BRONZE = (186, 127, 86)

SANS = "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf"
SANS_M = "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"  # medium stand-in
MONO = "/usr/share/fonts/truetype/liberation/LiberationMono-Regular.ttf"
MONO_M = "/usr/share/fonts/truetype/liberation/LiberationMono-Bold.ttf"

def font(size, medium=False, mono=False):
    path = (MONO_M if medium else MONO) if mono else (SANS_M if medium else SANS)
    return ImageFont.truetype(path, size)

def canvas(color=BG):
    im = Image.new("RGB", (W, H), color)
    return im, ImageDraw.Draw(im, "RGBA")

def rr(d, box, r, fill=None, outline=None, width=1):
    d.rounded_rectangle(box, radius=r, fill=fill, outline=outline, width=width)

def text(d, xy, s, size=30, color=TEXT, medium=False, mono=False, anchor="la"):
    d.text(xy, s, font=font(size, medium, mono), fill=color, anchor=anchor)

def tw(d, s, size=30, medium=False, mono=False):
    return d.textlength(s, font=font(size, medium, mono))

def wrap(d, s, size, max_w, medium=False):
    words, lines, cur = s.split(), [], ""
    for w in words:
        t = (cur + " " + w).strip()
        if tw(d, t, size, medium) <= max_w:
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

def logo(d, x, y, compact=False):
    s = 72 if compact else 88
    rr(d, [x, y, x + s, y + s], 24, fill=CARD, outline=HAIR, width=2)
    g = s * 0.56
    brackets(d, x + (s - g) / 2, y + (s - g) / 2, g, AMBER, width=5, dot=True)
    text(d, (x + s + 24, y + 4), "Grand Vault", 32 if compact else 36, TEXT, medium=True)
    text(d, (x + s + 24, y + (42 if compact else 48)), "Street scanner",
         24 if compact else 26, MUTED)

def close_btn(d, x, y):
    d.ellipse([x, y, x + 72, y + 72], fill=CARD, outline=HAIR, width=2)
    d.line([(x + 26, y + 26), (x + 46, y + 46)], fill=SECONDARY, width=4)
    d.line([(x + 46, y + 26), (x + 26, y + 46)], fill=SECONDARY, width=4)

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

ASSETS = os.path.join(ROOT, "GrandVault/Assets.xcassets")
HERO = os.path.join(ASSETS, "HeroSports.imageset/HeroSports.jpg")
SUV = os.path.join(ASSETS, "DemoSUV.imageset/DemoSUV.jpg")
SEDAN = os.path.join(ASSETS, "DemoSedan.imageset/DemoSedan.jpg")

OUTLINES = {
    "SUVs": [(.04,.78),(.05,.55),(.10,.50),(.18,.30),(.26,.24),(.72,.24),(.82,.28),(.94,.42),(.96,.55),(.96,.78),(.86,.80),(.66,.80),(.34,.80),(.14,.80)],
    "default": [(.04,.77),(.06,.58),(.16,.52),(.30,.32),(.42,.27),(.62,.27),(.76,.42),(.92,.50),(.96,.60),(.96,.77),(.86,.80),(.66,.80),(.34,.80),(.14,.80)],
    "Vans": [(.05,.78),(.05,.30),(.10,.24),(.62,.24),(.80,.34),(.94,.52),(.95,.78),(.86,.80),(.66,.80),(.34,.80),(.14,.80)],
    "Motorcycles": [(.10,.72),(.20,.52),(.34,.46),(.44,.34),(.58,.36),(.68,.28),(.78,.30),(.86,.55),(.90,.72),(.80,.76),(.60,.70),(.40,.70),(.22,.76)],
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

def trophy(d, cx, cy, s=36, color=SECONDARY):
    d.polygon([(cx - s * .42, cy - s * .5), (cx + s * .42, cy - s * .5),
               (cx + s * .3, cy + s * .05), (cx - s * .3, cy + s * .05)], outline=color, width=4)
    d.arc([cx - s * .72, cy - s * .52, cx - s * .2, cy + s * .02], 90, 270, fill=color, width=4)
    d.arc([cx + s * .2, cy - s * .52, cx + s * .72, cy + s * .02], 270, 90, fill=color, width=4)
    d.line([(cx, cy + s * .05), (cx, cy + s * .34)], fill=color, width=4)
    d.line([(cx - s * .3, cy + s * .42), (cx + s * .3, cy + s * .42)], fill=color, width=4)

def lock_icon(d, cx, cy, s=26, color=MUTED):
    d.arc([cx - s * .34, cy - s * .55, cx + s * .34, cy + s * .1], 180, 360, fill=color, width=4)
    rr(d, [cx - s * .48, cy - s * .08, cx + s * .48, cy + s * .55], 5, outline=color, width=4)

def save(im, name):
    im.save(os.path.join(OUT, name))
    print(name)

# Vice catalog data straight from the Swift source
src = open(os.path.join(ROOT, "GrandVault/ViceCatalog.swift")).read()
VICE = [{"fictional": m.group(1), "real": m.group(2), "category": m.group(3)}
        for m in re.finditer(r'fictionalName: "([^"]+)", realName: "([^"]+)", category: "([^"]+)"', src)]
assert len(VICE) == 176, len(VICE)

# ---------- 00 Landing ----------
im, d = canvas()
logo(d, 40, 36)
im.paste(photo_cover(HERO, W, 704, 0.52), (0, 176))
d = ImageDraw.Draw(im, "RGBA")
y = 936
for line in wrap(d, "Scan a car. Know what it is, and what it is worth.", 56, W - 80, medium=True):
    text(d, (40, y), line, 56, TEXT, medium=True)
    y += 68
y += 16
for line in wrap(d, "Hold the scanner on a real vehicle. It lands in your garage, "
                    "and your garage value ranks you against other drivers.", 30, W - 80):
    text(d, (40, y), line, 30, SECONDARY)
    y += 42
rr(d, [40, H - 248, W - 40, H - 144], 24, fill=TEXT)
text(d, (W / 2, H - 196), "Sign in", 32, DARK, medium=True, anchor="mm")
text(d, (W / 2, H - 88), "How it works", 30, SECONDARY, anchor="mm")
save(im, "00-landing.png")

# ---------- scanner chrome ----------
def scanner_base(photo, crop_y=0.45, locked=False):
    im, d = canvas()
    logo(d, 40, 36, compact=True)
    rr(d, [384, 36, 544, 116], 24, fill=CARD, outline=HAIR, width=2)
    text(d, (464, 76), "Driver-8…", 26, TEXT, mono=True, anchor="mm")
    for cx, glyph in [(612, "↓"), (700, "?")]:
        d.ellipse([cx - 40, 36, cx + 40, 116], fill=CARD, outline=HAIR, width=2)
        text(d, (cx, 76), glyph, 32, SECONDARY, anchor="mm")
    vx, vy, vw, vh = 40, 168, W - 80, 856
    paste_rounded(im, photo_cover(photo, vw, vh, crop_y), vx, vy, 40)
    d = ImageDraw.Draw(im, "RGBA")
    rr(d, [vx, vy, vx + vw, vy + vh], 40, outline=HAIR, width=2)
    arm, inset = 64, 40
    col = AMBER if locked else TEXT
    for (x, yy, fx, fy) in [(vx + inset, vy + inset, 1, 1), (vx + vw - inset, vy + inset, -1, 1),
                            (vx + inset, vy + vh - inset, 1, -1), (vx + vw - inset, vy + vh - inset, -1, -1)]:
        d.line([(x, yy + fy * arm), (x, yy), (x + fx * arm, yy)], fill=col, width=6, joint="curve")
    return im, d, (vx, vy, vw, vh)

def status_label(d, cx, y, label):
    w = tw(d, label, 26, medium=True) + 48
    rr(d, [cx - w / 2, y, cx + w / 2, y + 64], 20, fill=(11, 13, 20, 210), outline=HAIR, width=2)
    text(d, (cx, y + 32), label, 26, TEXT, medium=True, anchor="mm")

def bottom_row(im, label="Hold to scan"):
    d = ImageDraw.Draw(im, "RGBA")
    for cx, kind, lab in [(128, "trophy", "Leaderboard"), (W - 128, "house", "Garage")]:
        d.ellipse([cx - 56, 1136, cx + 56, 1248], fill=CARD, outline=HAIR, width=2)
        if kind == "trophy":
            trophy(d, cx, 1192, 40)
        else:
            d.line([(cx - 24, 1192), (cx, 1168), (cx + 24, 1192)], fill=SECONDARY, width=4, joint="curve")
            d.rectangle([cx - 18, 1192, cx + 18, 1218], outline=SECONDARY, width=4)
        text(d, (cx, 1272), lab, 26, SECONDARY, anchor="ma")
    cx, cy, r = W // 2, 1184, 88
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=TEXT)
    brackets(d, cx - 40, cy - 40, 80, DARK, width=6, dot=True)
    text(d, (cx, cy + r + 24), label, 30, TEXT, medium=True, anchor="ma")
    text(d, (cx - 120, cy + r + 96), "Photo", 26, SECONDARY, anchor="ma")
    text(d, (cx + 120, cy + r + 96), "Demo scan", 26, SECONDARY, anchor="ma")
    return d

# ---------- 01 Scanner ----------
im, d, (vx, vy, vw, vh) = scanner_base(SUV, 0.42)
status_label(d, W / 2, vy + 32, "Frame the whole vehicle")
bottom_row(im)
save(im, "01-scanner.png")

# ---------- 02 Result ----------
im, d, (vx, vy, vw, vh) = scanner_base(SEDAN, 0.45, locked=True)
status_label(d, W / 2, vy + 32, "Added to your garage")
cx0, cy0 = vx + 32, vy + 128
rr(d, [cx0, cy0, cx0 + 448, cy0 + 292], 32, fill=(17, 20, 28, 245), outline=HAIR, width=2)
text(d, (cx0 + 32, cy0 + 28), "Added to your garage", 26, SECONDARY)
text(d, (cx0 + 32, cy0 + 68), "2022 Hyundai Sonata SEL", 32, TEXT, medium=True)
text(d, (cx0 + 32, cy0 + 122), "Sedans", 26, SECONDARY)
text(d, (cx0 + 32, cy0 + 168), "$24,000", 40, TEXT, medium=True, mono=True)
text(d, (cx0 + 32, cy0 + 234), "Not this vehicle?", 26, SECONDARY)
d.line([(cx0 + 64, cy0 + 292), (cx0 + 64, cy0 + 380)], fill=AMBER, width=2)
d.ellipse([cx0 + 56, cy0 + 380, cx0 + 72, cy0 + 396], fill=AMBER)
bottom_row(im, "Hold to scan again")
save(im, "02-scan-result.png")

# ---------- 03 Garage ----------
def sheet_header(d, title, trailing=None):
    text(d, (40, 48), title, 44, TEXT, medium=True)
    if trailing:
        text(d, (W - 136, 56), trailing, 32, TEXT, medium=True, mono=True, anchor="ra")
    close_btn(d, W - 112, 40)

def filter_row(d, selected):
    x = 40
    for label in ["All", "Vice Vehicles"]:
        w = tw(d, label, 30, medium=(label == selected)) + 64
        rr(d, [x, 144, x + w, 224], 24,
           fill=RAISED if label == selected else CARD, outline=HAIR, width=2)
        text(d, (x + w / 2, 184), label, 30,
             TEXT if label == selected else SECONDARY,
             medium=(label == selected), anchor="mm")
        x += w + 16

im, d = canvas()
sheet_header(d, "Garage", "$110,750")
filter_row(d, "All")
cards = [(SUV, "2023 Toyota Corolla Cross", "SUVs", "$26,000", None, 0.42),
         (SEDAN, "2022 Hyundai Sonata", "Sedans", "$24,000", None, 0.45),
         (HERO, "2024 Ford Mustang GT", "Muscle", "$53,750", "+$10,750 Vice bonus", 0.55)]
for i, (photo, title, cat, val, bonus, cy_) in enumerate(cards):
    x = 40 + (i % 2) * 360
    y = 272 + (i // 2) * 480
    w = 340
    paste_rounded(im, photo_cover(photo, w, 240, cy_), x, y, 24)
    d = ImageDraw.Draw(im, "RGBA")
    t = title
    while tw(d, t, 30, medium=True) > w and len(t) > 4:
        t = t[:-2]
    if t != title:
        t = t.rstrip() + "…"
    text(d, (x, y + 260), t, 30, TEXT, medium=True)
    text(d, (x, y + 308), cat, 26, SECONDARY)
    text(d, (x, y + 352), val, 30, TEXT, medium=True, mono=True)
    if bonus:
        text(d, (x, y + 400), bonus, 26, AMBER, mono=True)
save(im, "03-garage.png")

# ---------- 04 Vice catalog ----------
im, d = canvas()
sheet_header(d, "Garage", "$110,750")
filter_row(d, "Vice Vehicles")
text(d, (40, 264), "Vice Vehicles", 34, TEXT, medium=True)
text(d, (40, 312), "1/176 found", 26, MUTED, mono=True)
rr(d, [W - 264, 256, W - 40, 336], 24, fill=CARD, outline=HAIR, width=2)
text(d, (W - 152, 296), "Category  v", 28, TEXT, medium=True, anchor="mm")
text(d, (40, 384), "Coupes", 30, TEXT, medium=True)
text(d, (176, 390), "0/25", 24, MUTED, mono=True)
coupes = [v for v in VICE if v["category"] == "Coupes"][:6]
for i, v in enumerate(coupes):
    x = 40 + (i % 2) * 360
    y = 448 + (i // 2) * 368
    w = 340
    rr(d, [x, y, x + w, y + 208], 24, fill=RAISED)
    silhouette(d, x + 24, y + 40, w - 48, 144)
    lock_icon(d, x + w - 40, y + 44, 26)
    text(d, (x, y + 228), v["fictional"], 30, SECONDARY, medium=True)
    text(d, (x, y + 272), v["real"], 26, MUTED)
save(im, "04-vice-catalog.png")

# ---------- 05 Leaderboard ----------
im, d = canvas()
trophy(d, 64, 76, 40)
text(d, (112, 48), "Leaderboard", 44, TEXT, medium=True)
close_btn(d, W - 112, 40)
rr(d, [40, 152, W - 40, 304], 32, fill=CARD, outline=HAIR, width=2)
for i, line in enumerate(wrap(d, "Refer a friend and you both get $1,000 added to "
                                 "your garage when they scan their first vehicle.", 28, 440)):
    text(d, (72, 184 + i * 38), line, 28, SECONDARY)
rr(d, [W - 216, 184, W - 72, 272], 24, fill=RAISED, outline=HAIR, width=2)
text(d, (W - 144, 228), "Refer", 30, TEXT, medium=True, anchor="mm")
text(d, (40, 352), "Top 50", 34, TEXT, medium=True)
text(d, (64, 416), "Rank", 24, MUTED)
text(d, (168, 416), "Driver", 24, MUTED)
text(d, (W - 64, 416), "Value", 24, MUTED, anchor="ra")
rows = [("Driver-9f2ac41bd", "$31.4M"), ("Driver-07be19c3a", "$27.9M"),
        ("Driver-d41f08e72", "$24.6M"), ("Driver-3aa90f1c8", "$21.8M"),
        ("Driver-b812de045", "$19.3M"), ("Driver-5c6e27a91", "$17.1M"),
        ("Driver-8f3ka92d1", "$110k")]
medals = [AMBER, SILVER, BRONZE]
for i, (alias, val) in enumerate(rows):
    y = 464 + i * 104
    rank = i + 1
    you = i == len(rows) - 1
    if you:
        rr(d, [40, y, W - 40, y + 104], 24, fill=RAISED)
    rank_col = medals[i] if rank <= 3 else MUTED
    text(d, (64, y + 52), str(rank), 28, rank_col, medium=(rank <= 3), mono=True, anchor="lm")
    text(d, (168, y + 52), alias + (" (you)" if you else ""), 28, TEXT, mono=True, anchor="lm")
    text(d, (W - 64, y + 52), val, 28, TEXT, mono=True, anchor="rm")
    if not you:
        d.line([(40, y + 104), (W - 40, y + 104)], fill=HAIR, width=2)
save(im, "05-leaderboard.png")

# ---------- 06 Vehicle detail ----------
im, d = canvas()
im.paste(photo_cover(HERO, W, 520, 0.52), (0, 0))
d = ImageDraw.Draw(im, "RGBA")
close_btn(d, W - 112, 40)
y = 560
text(d, (40, y), "2024 Ford Mustang GT", 48, TEXT, medium=True)
y += 76
text(d, (40, y), "Muscle", 26, SECONDARY)
text(d, (168, y), "Orange", 26, SECONDARY)
y += 64
stats = [("Curb weight", "1,746 kg"), ("Power", "486 hp"), ("Torque", "567 Nm"),
         ("0–100 km/h", "4.3 s"), ("Top speed", "250 km/h"), ("Seats", "4")]
for label, val in stats:
    text(d, (40, y), label, 30, SECONDARY)
    text(d, (W - 40, y), val, 30, TEXT, mono=True, anchor="ra")
    y += 48
    d.line([(40, y), (W - 40, y)], fill=HAIR, width=2)
    y += 28
mustang = [v for v in VICE if v["real"] == "Ford Mustang GT"][0]
rr(d, [40, y, W - 40, y + 112], 32, fill=CARD, outline=HAIR, width=2)
text(d, (72, y + 56), "Vice", 26, AMBER, medium=True, anchor="lm")
text(d, (168, y + 26), mustang["fictional"], 30, TEXT, medium=True)
text(d, (168, y + 66), "Vice vehicle · +25% bonus", 26, SECONDARY)
text(d, (W - 72, y + 56), "›", 40, MUTED, anchor="mm")
y += 144
d.line([(40, y), (W - 40, y)], fill=HAIR, width=2)
y += 32
text(d, (40, y + 20), "Vehicle value", 30, SECONDARY)
text(d, (W - 40, y), "$53,750", 56, TEXT, medium=True, mono=True, anchor="ra")
y += 88
text(d, (W - 40, y), "+$10,750 Vice bonus", 26, AMBER, mono=True, anchor="ra")
y += 64
rr(d, [40, y, W - 40, y + 104], 24, fill=TEXT)
text(d, (W / 2, y + 52), "Back to garage", 32, DARK, medium=True, anchor="mm")
save(im, "06-vehicle-detail.png")
print("done")

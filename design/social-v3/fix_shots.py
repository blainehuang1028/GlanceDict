"""Repair the crops in shots/ that were cut on straight lines through rounded UI.

`prep_shots.py` derived these PNGs from raw screen captures that no longer exist, so
this script works on what is already committed in shots/. Three problems are fixed:

  * border lines and native corners sliced off (heatmap, icloud, reminder, settings
    footer) or desktop wallpaper left inside the corner arc (the two floating panels);
  * card / menu corners clipped by the outer transparent rounded mask (tag menu,
    tags sheet, export menu);
  * every rebuilt canvas gets a 4x supersampled (ImageDraw at 4x -> LANCZOS) outer
    rounded mask, so the 2x cards have no stair-stepping on their edge.

Run once. A second run is a no-op: each step checks the size it produced (`DONE`).
"""
from PIL import Image, ImageDraw
from pathlib import Path

SHOTS = Path(__file__).parent / "shots"
BG = (251, 251, 250)        # #FBFBFA, the window / settings-page background
CARD = (255, 255, 255)      # card fill
LINE = (229, 229, 229)      # #E5E5E5, card border
CARD_R = 26                 # measured on crop-flomo.png: 2 px border, 26 px corner
MARGIN = 20                 # #FBFBFA breathing room around a rebuilt card
PANEL_R = 28.5              # the panel window's corner arc, fitted on the desk scenes

# produced sizes, used as the "already fixed" guard
DONE = {
    "crop-heatmap": (1110, 496),
    "crop-heatmap-selected": (1110, 496),
    "crop-icloud": (1560, 160),
    "crop-reminder": (1560, 304),
    "crop-settings-footer": (1560, 517),
    "crop-export-menu": (1040, 310),
    "crop-tag-menu": (1053, 556),
    "crop-tags-sheet": (1042, 542),
    "panel-word": (759, 1439),
    "panel-sentence": (759, 663),
}


def load(name):
    return Image.open(SHOTS / f"{name}.png").convert("RGBA")


def save(im, name):
    im.save(SHOTS / f"{name}.png")
    print(f"  {name}.png {im.size[0]}x{im.size[1]}")


def masked(im, radius, box=None, ss=4):
    """Outer transparent rounded mask, 4x supersampled then Lanczos.

    `box` is the rounded rect in image pixels; it defaults to the whole image. A crop
    that is a whole window can be a pixel larger than the window on some sides, and the
    mask has to follow the window, not the file."""
    w, h = im.size
    x0, y0, x1, y1 = box or (0, 0, w, h)
    m = Image.new("L", (w * ss, h * ss), 0)
    ImageDraw.Draw(m).rounded_rectangle(
        (x0 * ss, y0 * ss, x1 * ss - 1, y1 * ss - 1), int(round(radius * ss)), fill=255)
    m = m.resize((w, h), Image.Resampling.LANCZOS)
    m = m.point(lambda v: 0 if v <= 2 else v)     # drop Lanczos ringing outside the shape
    out = im.convert("RGBA")
    out.putalpha(m)
    return out


def needs(*names):
    """True on the first run only: the repairs that cannot be re-derived from a clean
    source are written at a size that differs from the broken crop."""
    return any(Image.open(SHOTS / f"{n}.png").size != DONE[n] for n in names)


def card_layer(rect, radius=CARD_R, width=2):
    """A white card with a `width` px inner border, drawn at 4x and scaled down."""
    x0, y0, x1, y1 = rect
    ss = 4
    lay = Image.new("RGBA", ((x1 - x0) * ss, (y1 - y0) * ss), (0, 0, 0, 0))
    ImageDraw.Draw(lay).rounded_rectangle(
        (0, 0, lay.width - 1, lay.height - 1), radius * ss,
        fill=CARD + (255,), outline=LINE + (255,), width=width * ss)
    return lay.resize((x1 - x0, y1 - y0), Image.Resampling.LANCZOS)


def flip_corner(im, box, bottom_edge):
    """Take a top corner patch, mirror it vertically and paste it as the bottom corner."""
    x0, y0, x1, y1 = box
    pat = im.crop((x0, y0, x1, y1)).transpose(Image.Transpose.FLIP_TOP_BOTTOM)
    im.paste(pat.convert("RGB"), (x0, bottom_edge - (y1 - y0)))


# ---------------------------------------------------------------- heatmap
def fix_heatmap():
    """The old crop started inside the card's #E5E5E5 frame, so its left/right/bottom
    border and all four native corners were gone. Re-cut from the whole window."""
    if not needs("crop-heatmap", "crop-heatmap-selected"):
        return
    main = load("main-heatmap")
    base = main.crop((886, 869, 1996, 1365))     # card frame at 910..1972 x 893..1341, 24 px around
    save(masked(base, 24), "crop-heatmap")

    # the selected state: same frame, interior content from the old crop, pixel aligned
    sel = load("crop-heatmap-selected")
    interior = sel.crop((0, 1, 1058, 445)).convert("RGB")   # drop the leftover top border row
    out = base.copy()
    out.paste(interior, (26, 26))                # old crop began at window (912, 894)
    save(masked(out, 24), "crop-heatmap-selected")


# ---------------------------------------------------------------- panels
PANELS = {
    "panel-word": ("desk-hero", (1802, 384, 2561, 1823)),
    "panel-sentence": ("desk-hero-11", (1802, 384, 2561, 1047)),
}


def fix_panels():
    """PANEL_RADIUS_PX = 26 was smaller than the window's own corner (~29 px fitted),
    so 2-3 px of dark desktop wallpaper stayed inside the arc. Re-cut from the desk
    scene, where the panel still has its wallpaper surround, with the fitted radius."""
    for name, (src, box) in PANELS.items():      # always re-cut from the desk scene
        im = load(src).crop(box).convert("RGB")
        w, h = im.size
        # the measured box is ~1 px loose on the left/top/right: those pixels still hold
        # the desktop wallpaper, so the mask has to sit on the window's own edge
        save(masked(im, PANEL_R, (1, 1, w - 1, h)), name)


# ---------------------------------------------------------------- settings cards
def fix_icloud():
    """A middle slice of a taller settings card: top and bottom edges were missing."""
    if not needs("crop-icloud"):
        return
    old = load("crop-icloud")
    content = old.crop((23, 16, 1539, 132)).convert("RGB")   # the row's white band, 1516x116
    w, h = 1560, MARGIN * 2 + 116 + 4
    out = Image.new("RGB", (w, h), BG)
    frame = card_layer((MARGIN, MARGIN, w - MARGIN, h - MARGIN))
    out.paste(frame, (MARGIN, MARGIN), frame)
    out.paste(content, (MARGIN + 2, MARGIN + 2))
    save(masked(out, 24), "crop-icloud")


def fix_reminder():
    """Keep the section title and the card's native top corners; close the card under
    the last row with a real bottom border and margin, dropping the cut-off separator."""
    if not needs("crop-reminder"):
        return
    old = load("crop-reminder")
    w = 1560
    x0, x1, r = 21, 1541, CARD_R
    top = 66                       # first native border row of the card
    body = old.crop((0, 0, w, 282))          # rows 282,283 are the sliced separator
    out = Image.new("RGB", (w, 282 + 2 + MARGIN), BG)
    out.paste(body.convert("RGB"), (0, 0))
    ImageDraw.Draw(out).rectangle((x0 + r, 282, x1 - r - 1, 283), fill=LINE)
    for patch_x in (x0, x1 - r):             # mirror the native top corners down
        flip_corner(out, (patch_x, top, patch_x + r, top + r), 284)
    save(masked(out, 24), "crop-reminder")


def fix_settings_footer():
    """Card top was cut; the footer line sat on the page background. Close the card at
    the top and keep everything on one #FBFBFA background."""
    if not needs("crop-settings-footer"):
        return
    old = load("crop-settings-footer")
    w = 1560
    x0, x1, r = 21, 1541, CARD_R
    body = old.crop((0, 0, w, 336)).convert("RGB")            # card incl. its bottom border
    foot = old.crop((520, 392, 1040, 467)).convert("RGB")     # "Made by Blaine · 官网 · © 2026"
    top = MARGIN
    card_h = body.height
    foot_y = top + card_h + 58
    out = Image.new("RGB", (w, foot_y + foot.height + 28), BG)
    out.paste(body, (0, top + 2))
    ImageDraw.Draw(out).rectangle((x0 + r, top, x1 - r - 1, top + 1), fill=LINE)
    for patch_x in (x0, x1 - r):             # mirror the native bottom corners up
        x, y = patch_x, body.height
        pat = old.crop((x, y - r, x + r, y)).transpose(Image.Transpose.FLIP_TOP_BOTTOM)
        out.paste(pat.convert("RGB"), (x, top))
    out.paste(foot, ((w - foot.width) // 2, foot_y))
    save(masked(out, 24), "crop-settings-footer")


# ---------------------------------------------------------------- menus / sheet
def fix_export_menu():
    """The dropdown's bottom shadow was 2 px from the frame, so the outer mask ate into
    it and the sliced word cards underneath read as a hard cut. Give the bottom and the
    right edge a band that fades the shadow out into the page colour."""
    if not needs("crop-export-menu"):
        return
    old = load("crop-export-menu").convert("RGB")
    src = old.copy()
    w, h = src.size
    pad_r, pad_b = 10, 16
    out = Image.new("RGB", (w + pad_r, h + pad_b), BG)
    out.paste(src, (0, 0))
    px = src.load()
    d = ImageDraw.Draw(out)
    for i in range(pad_r):                   # right band: the menu's shadow fading out
        t = (i + 1) / (pad_r + 1)
        t = t * t * (3 - 2 * t)
        for y in range(h):
            c = px[w - 1, y]
            d.point((w + i, y), tuple(int(c[k] + (BG[k] - c[k]) * t) for k in range(3)))
    for j in range(pad_b):                   # bottom band, same fade
        t = (j + 1) / (pad_b + 1)
        t = t * t * (3 - 2 * t)
        for x in range(w + pad_r):
            c = out.getpixel((x, h - 1))
            d.point((x, h + j), tuple(int(c[k] + (BG[k] - c[k]) * t) for k in range(3)))
    save(masked(out, 24), "crop-export-menu")


def fix_tag_menu():
    """The four cards sit 10 px / 8 px from the frame, so the 24 px outer mask cut their
    corners. Pad every side with the page background the crop already ends in."""
    if not needs("crop-tag-menu"):
        return
    old = load("crop-tag-menu").convert("RGB")
    w, h = old.size
    pad = (15, 12, 6, 16)                    # measured margins 9/18/12/8 -> 24 px on every side
    out = Image.new("RGB", (w + pad[0] + pad[2], h + pad[1] + pad[3]), BG)
    out.paste(old, (pad[0], pad[1]))
    save(masked(out, 24), "crop-tag-menu")


def fix_tags_sheet():
    """The crop's outer 1-2 px were the sheet's own shadow, and the 38 px mask sat just
    inside the sheet's corner, so a grey hairline showed against the stage. Wipe the
    shadow border and round a little further inside, where the sheet is flat #FBFBFA."""
    im = load("crop-tags-sheet").convert("RGB")
    w, h = im.size
    edge = (list(im.crop((0, 0, w, 3)).getdata()) + list(im.crop((0, h - 3, w, h)).getdata())
            + list(im.crop((0, 0, 3, h)).getdata()) + list(im.crop((w - 3, 0, w, h)).getdata()))
    if all(p == BG for p in edge):                    # already wiped: nothing to do
        return
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, w - 1, 2), fill=BG)
    d.rectangle((0, h - 3, w - 1, h - 1), fill=BG)
    d.rectangle((0, 0, 2, h - 1), fill=BG)
    d.rectangle((w - 3, 0, w - 1, h - 1), fill=BG)
    save(masked(im, 40), "crop-tags-sheet")


def main():
    steps = [fix_heatmap, fix_panels, fix_icloud, fix_reminder, fix_settings_footer,
             fix_export_menu, fix_tag_menu, fix_tags_sheet]
    for step in steps:
        print(step.__name__)
        step()
    fixed = {p.stem: Image.open(p).size for p in SHOTS.glob("crop-*.png")}
    print("sizes:", {k: v for k, v in DONE.items() if fixed.get(k) == v})


if __name__ == "__main__":
    main()

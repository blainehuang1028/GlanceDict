"""Crop raw captures into card images (shots/).

Raw captures lived in a session scratchpad (gone now); the results in shots/ are committed. v11-* were shot from a
v1.1.0 Debug build, v13-* and main-* from feature/1.3, all with -sampleData YES in light mode.

NOTE: several crops this script produced cut through rounded UI (card borders and native corners sliced off,
desktop wallpaper left inside the floating panels' corner arcs). Those were repaired afterwards by `fix_shots.py`,
which works on shots/ itself because the raws are gone. Re-running this script would bring the defects back —
re-run `fix_shots.py` afterwards if you ever do.
"""
from PIL import Image, ImageDraw
from pathlib import Path
RAW = Path("/private/tmp/claude-501/-Users-blaine-dict-search/bb940e3e-0e23-4130-9e8a-525520833c33/scratchpad/raw-mac"); OUT = Path(__file__).parent / "shots"
SIDEBAR_PX = 480   # main-window captures are 2400x1560 px; the sidebar is the first 480

def load(n): return Image.open(RAW / f"{n}.png").convert("RGBA")
def save(im, n): im.save(OUT / f"{n}.png"); print(n, im.size)

def rounded(im, r=24):
    m = Image.new("L", im.size, 0); ImageDraw.Draw(m).rounded_rectangle((0, 0, *im.size), r, fill=255)
    im = im.convert("RGBA"); im.putalpha(m); return im

WINDOW_RADIUS_PX = 36   # macOS window corner at 2x

def window(n):
    """A whole window, traffic lights and corners intact. Region captures get the window's corner mask."""
    im = load(n)
    return im if im.getpixel((0, 0))[3] == 0 else rounded(im, WINDOW_RADIUS_PX)

def desk(n, box):
    im = load(n).convert("RGB")
    return im.crop(box)

# whole windows
for raw, name in [("v13-home", "main-home"), ("v11-vocab-filter", "v11-vocab-filter"), ("v11-review-back", "v11-review-back"),
                  ("v11-settings", "v11-settings"), ("v11-entry", "v11-entry"),
                  ("n-offline", "main-offline"), ("n-entry", "main-entry"), ("n-review-back", "main-review-back"),
                  ("v13-vocab", "main-vocab-grid"), ("v13-history", "main-history"), ("v13-review-done", "main-heatmap"),
                  ("n-history-filter", "main-history-filter"), ("v13-history-edit", "main-history-edit")]:
    save(window(raw), name)

# desk scenes: the whole Safari window and the panel, widgets on the left, menu bar and Dock cropped away
DESK = (760, 70, 3500, 2022)   # 2740x1952: about 180px of wallpaper around Safari and the panel, between the widgets and the Dock
save(desk("desk-hero-glance", DESK), "desk-hero")
save(desk("desk-sentence-1133", DESK), "desk-hero-11")
save(desk("desk-panel-tr", DESK), "desk-panel-reading")   # panel moved to the top-right of the page

# the panel on its own, cut on its own edges (measured on the 3840x2160 captures)
PANEL_RADIUS_PX = 26
save(rounded(load("desk-hero-glance").crop((2562, 454, 3321, 1893)), PANEL_RADIUS_PX), "panel-word")
save(rounded(load("desk-sentence-1133").crop((2562, 454, 3321, 1117)), PANEL_RADIUS_PX), "panel-sentence")

# tight crops, cut on whitespace so no text row is sliced
save(rounded(load("v13-review-done").crop((912, 894, 1970, 1339)), 28), "crop-heatmap")
save(rounded(load("v13-heatmap-selected").crop((912, 894, 1970, 1339)), 28), "crop-heatmap-selected")
save(rounded(load("main-tag-menu").crop((672, 816, 1704, 1344)), 24), "crop-tag-menu")
save(rounded(load("main-tags-sheet").crop((679, 509, 1721, 1051)), 38), "crop-tags-sheet")
save(rounded(load("v13-export-menu").crop((1190, 90, 2220, 384)), 24), "crop-export-menu")
save(rounded(load("main-settings-sync").crop((660, 980, 2220, 1250)), 24), "crop-flomo")
save(rounded(load("main-settings-sync").crop((660, 700, 2220, 840)), 24), "crop-icloud")
save(rounded(load("main-settings-review-on").crop((660, 900, 2220, 1210)), 24), "crop-reminder")
g = load("main-settings-general")
card = g.crop((660, 296, 2220, 640)); foot = g.crop((1180, 1440, 1700, 1512))
c = Image.new("RGBA", (card.width, card.height + 150), g.getpixel((1000, 1400)))
c.paste(card, (0, 0)); c.paste(foot, ((c.width - foot.width) // 2, card.height + 50))
save(rounded(c, 24), "crop-settings-footer")

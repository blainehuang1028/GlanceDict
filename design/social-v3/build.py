"""Build GlanceDict social cards: cards.json -> out/<set>/NN.png (1242x1660 CSS px, rendered at 2x = 2484x3320) via headless Chrome."""
import json, subprocess, sys, html
from pathlib import Path

ROOT = Path(__file__).parent
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
CSS = (ROOT / "card.css").read_text()

SWIRL = None

def shot_img(name, cls=""):
    shot = ROOT / "shots" / f"{name}.png"
    if not shot.exists():
        return f'<div class="missing">{name}</div>'
    return f'<img class="{cls}" src="{shot.as_uri()}">' if cls else f'<img src="{shot.as_uri()}">'

def card_html(meta, card, n, total, compact=False):
    tag = f"{meta} · {card['tag']}" if card.get("tag") else meta
    layout = card.get("layout", "list" if "list" in card else "stage")
    if layout == "rows":
        def row(r):
            thumb = f'<div class="thumb">{shot_img(r["img"])}</div>' if r.get("img") else ""
            return f'<div class="row">{thumb}<div class="rt"><h3>{r["t"]}</h3><p>{r["d"]}</p></div></div>'
        rows = "".join(row(r) for r in card["rows"])
        body = f'<div class="rows{" tight" if compact else ""}">{rows}</div>'
    elif layout == "hero":
        def hrow(r):
            return f'<div class="row"><div class="rt"><h3>{r["t"]}</h3><p>{r["d"]}</p></div></div>'
        cells = [f'<div class="pi"><h3>{pt["t"]}</h3><p>{pt["d"]}</p></div>' for pt in card["points"]]
        if len(cells) > 2:
            cells.insert(2, '<div class="grule"></div>')
        grid = '<div class="pgrid">' + "".join(cells) + "</div>" \
            if card.get("points") else '<div class="rows tight">' + "".join(hrow(r) for r in card["rows"]) + "</div>"
        ih = f' style="height:{card["ih"]}px"' if card.get("ih") else ""
        body = f'<div class="hero"{ih}>{shot_img(card["img"])}</div>' + grid
    elif layout == "split":
        art = "".join(shot_img(i) for i in card["imgs"])
        pts = "".join(f'<div class="point"><h3>{p["t"]}</h3><p>{p["d"]}</p></div>' for p in card["points"])
        body = f'<div class="split"><div class="art">{art}</div><div class="points">{pts}</div></div>'
    elif layout == "list":
        body = '<ul class="list">' + "".join(f"<li>{html.escape(x)}</li>" for x in card["list"]) + "</ul>"
    else:
        stage = "stage full" if card["img"].startswith("desk-") else "stage"
        body = f'''<div class="{stage}" style="--bg:url('{(ROOT/'shots/swirl-core.webp').as_uri()}')">{shot_img(card['img'])}</div>'''
    note = f'<p class="note">{card["note"]}</p>' if card.get("note") else ""
    if note and layout == "rows" and compact:
        pass
    chips = ""
    if card.get("chips"):
        chips = '<div class="chips">' + "".join(f"<span>{c}</span>" for c in card["chips"]) + "</div>"
    dense = compact and layout in ("rows", "hero")
    if layout == "rows" and compact and note:
        body = f'<div class="flow">{body}{note}</div>'; note = ""
    cls = "card compact" + (" dense" if dense else "") if compact else "card"
    return f"""<!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><style>{CSS}</style></head><body>
<section class="{cls}"><div class="meta">{html.escape(tag)}</div><h1>{card['h']}</h1><p class="sub">{card['s']}</p>{chips}
{body}{note}
<div class="page-number">{n:02d} / {total:02d}</div></section></body></html>"""

def render(page: Path, png: Path, height=1660):
    subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=2",
                    f"--window-size=1242,{height}", f"--screenshot={png}", page.as_uri()],
                   check=True, capture_output=True)

def main(only=None):
    sets = json.loads((ROOT / "cards.json").read_text())
    for name, s in sets.items():
        if only and only not in name: continue
        out = ROOT / "out" / name; out.mkdir(parents=True, exist_ok=True)
        cards = s["cards"]
        for i, c in enumerate(cards, 1):
            page = out / f"{i:02d}.html"
            page.write_text(card_html(s["meta"], c, i, len(cards), s.get("theme") == "compact"))
            render(page, out / f"{i:02d}.png")
        print(name, len(cards))
    for extra in sorted((ROOT / "pages").glob("*.html")) if (ROOT / "pages").exists() else []:
        if only and only not in extra.stem: continue
        render(extra, ROOT / "out" / f"{extra.stem}.png"); print(extra.stem)

if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else None)

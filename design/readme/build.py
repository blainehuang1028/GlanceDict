"""Build the README and repository social images from the app's own screenshots.

Every image is a composition of real captures already in the repository:
website/assets/shots/*.webp. The palette,
type and stage treatment follow website/assets/site.css and design/social-v3/card.css so a
reader moving between the site, the cards and the README sees one design.

Usage: python3 design/readme/build.py
Needs Google Chrome for the headless render. Output: docs/images/*.png @2x.
"""
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "docs" / "images"
BUILD = Path(__file__).resolve().parent / "build"
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"


def uri(path: Path) -> str:
    return path.resolve().as_uri()


MAC = ROOT / "website" / "assets" / "shots"
BG = ROOT / "website" / "assets" / "bg"
FONT = ROOT / "website" / "assets" / "fonts" / "Newsreader.woff2"
FONT_IT = ROOT / "website" / "assets" / "fonts" / "Newsreader-Italic.woff2"
ICON = ROOT / "website" / "assets" / "icon-512.png"

BASE_CSS = f"""
@font-face {{
  font-family: "Newsreader";
  src: url("{uri(FONT)}") format("woff2");
  font-weight: 200 800; font-style: normal;
}}
@font-face {{
  font-family: "Newsreader";
  src: url("{uri(FONT_IT)}") format("woff2");
  font-weight: 200 800; font-style: italic;
}}
* {{ box-sizing: border-box; margin: 0; padding: 0; }}
:root {{
  --page: #F3F2EE; --paper: #FBFBFA; --ink: #1A1A1A; --text2: #55554F;
  --brand: #1B365D; --mark: #AD5B2C; --line: rgba(0,0,0,.12); --stone: #6B6B66;
  --serif: "Newsreader", "Songti SC", "STSong", Georgia, serif;
}}
html, body {{ background: var(--page); color: var(--ink); }}
body {{ font-family: var(--serif); -webkit-font-smoothing: antialiased; overflow: hidden; }}
.stage {{ position: absolute; border-radius: 20px; overflow: hidden;
  background-position: center; background-size: cover; }}
.win {{ position: absolute; display: block;
  filter: drop-shadow(0 22px 34px rgba(20,20,19,.26)) drop-shadow(0 2px 6px rgba(20,20,19,.10)); }}
"""

PAGES = []


def page(name, width, height, body, css):
    PAGES.append((name, width, height, f"""<!doctype html><html lang="en"><head><meta charset="utf-8">
<style>{BASE_CSS}{css}</style></head><body>{body}</body></html>"""))


# ---------------------------------------------------------------- hero: Mac windows
page("hero", 1200, 720, f"""
<div class="stage green">
  <img class="win main" src="{uri(MAC / 'main-entry.webp')}" alt="">
  <img class="win panel" src="{uri(MAC / 'float-panel.webp')}" alt="">
</div>
""", f"""
body {{ width: 1200px; height: 720px; padding: 30px; }}
.stage.green {{ inset: 30px; background-image: url("{uri(BG / 'swirl-core.webp')}"); }}
.main {{ left: 70px; top: 100px; width: 704px; }}
.panel {{ left: 806px; top: 90px; width: 246px;
  filter: drop-shadow(0 26px 38px rgba(20,20,19,.32)); }}
""")

# ------------------------------------------------- vocabulary and review on paper
page("vocabulary", 1200, 640, f"""
<div class="stage sky">
  <img class="win cards" src="{uri(MAC / 'vocabulary-cards.webp')}" alt="">
  <img class="win review" src="{uri(MAC / 'review-card.webp')}" alt="">
</div>
""", f"""
body {{ width: 1200px; height: 640px; padding: 30px; }}
.stage.sky {{ inset: 30px; background-image: url("{uri(BG / 'swirl-sky.webp')}"); }}
.cards {{ left: 40px; top: 80px; width: 580px; }}
.review {{ left: 620px; top: 200px; width: 470px; }}
""")

# ------------------------------------------------------- repository social preview
page("social", 1200, 630, f"""
<div class="left">
  <div class="brand"><img src="{uri(ICON)}" alt=""><span>GLANCE <i>DICT</i></span></div>
  <p class="ipa">/ˈɡlɑːns dɪkt/</p>
  <h1>A dictionary<br>that gets out<br>of the way.</h1>
  <p class="chips"><span>macOS 15+</span><span>Free</span><span>Offline</span></p>
  <p class="url">glancedict.heyblaine.com</p>
</div>
<div class="stage green">
  <img class="win panel" src="{uri(MAC / 'float-panel.webp')}" alt="">
</div>
""", f"""
body {{ width: 1200px; height: 630px; }}
.left {{ position: absolute; left: 72px; top: 66px; width: 660px; }}
.brand {{ display: flex; align-items: center; gap: 18px; }}
.brand img {{ width: 64px; height: 64px; border-radius: 15px; }}
.brand span {{ font-size: 25px; letter-spacing: .22em; color: var(--ink); }}
.brand i {{ color: var(--stone); }}
.ipa {{ margin-top: 26px; font-style: italic; font-size: 24px; color: var(--text2); }}
h1 {{ margin-top: 12px; font-weight: 500; font-size: 62px; line-height: 1.06;
  letter-spacing: -.015em; }}
.chips {{ margin-top: 40px; display: flex; gap: 12px; }}
.url {{ margin-top: 26px; font-size: 21px; color: var(--stone);
  letter-spacing: .02em; }}
.chips span {{ font-size: 19px; line-height: 1; padding: 12px 20px; border-radius: 999px;
  border: 1px solid var(--line); color: var(--brand); background: rgba(255,255,255,.5); }}
.stage.green {{ left: 800px; top: 58px; width: 348px; height: 514px;
  background-image: url("{uri(BG / 'swirl-core.webp')}"); }}
.panel {{ left: 62px; top: 40px; width: 226px; }}
""")


def render(name, width, height, html):
    BUILD.mkdir(parents=True, exist_ok=True)
    page_path = BUILD / f"{name}.html"
    page_path.write_text(html)
    png = OUT / f"{name}.png"
    OUT.mkdir(parents=True, exist_ok=True)
    subprocess.run([
        CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars",
        "--force-device-scale-factor=2", "--default-background-color=00000000",
        f"--window-size={width},{height}", f"--screenshot={png}", page_path.as_uri(),
    ], check=True, capture_output=True)
    print(f"{png.relative_to(ROOT)}  {png.stat().st_size // 1024} KB")


if __name__ == "__main__":
    for name, width, height, html in PAGES:
        render(name, width, height, html)

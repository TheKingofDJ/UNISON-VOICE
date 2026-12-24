"""Capture mockups with console logging and multi-time result screenshots."""
import hashlib
from io import BytesIO
from pathlib import Path

from PIL import Image
from playwright.sync_api import sync_playwright

OUT = Path("mockups")


def teal_centroid(png_bytes):
    img = Image.open(BytesIO(png_bytes)).convert("RGB")
    pixels = img.load()
    xs, ys = [], []
    for y in range(0, img.height, 4):
        for x in range(0, img.width, 4):
            r, g, b = pixels[x, y]
            if 10 <= r <= 60 and 120 <= g <= 175 and 160 <= b <= 205:
                xs.append(x)
                ys.append(y)
    if not xs:
        return None
    return sum(xs) / len(xs), sum(ys) / len(ys)


def shot(page, name):
    path = OUT / f"{name}.png"
    page.screenshot(path=str(path))
    print(name, hashlib.md5(path.read_bytes()).hexdigest()[:8])
    return path.read_bytes()


with sync_playwright() as p:
    browser = p.chromium.launch(headless=True)
    page = browser.new_page(viewport={"width": 420, "height": 860})
    page.on("console", lambda m: print("CONSOLE:", m.type, m.text[:300]))
    page.on("pageerror", lambda e: print("PAGEERROR:", str(e)[:300]))
    page.goto("http://localhost:8100")
    page.wait_for_load_state("networkidle")
    page.wait_for_timeout(5000)

    png = shot(page, "1-home")
    center = teal_centroid(png)
    page.mouse.click(*center)
    page.wait_for_timeout(1500)

    png = shot(page, "2-talk-idle")
    center = teal_centroid(png)

    page.mouse.move(*center)
    page.mouse.down()
    page.wait_for_timeout(2000)
    shot(page, "3-talk-listening")
    page.mouse.up()

    for delay in (3, 6, 10, 15):
        page.wait_for_timeout((delay - (3 if delay == 3 else 0)) * 1000 if delay == 3 else 3000)
        shot(page, f"4-after-{delay}s")

    browser.close()
print("done")

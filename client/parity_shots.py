"""Capture all parity-checklist states at 390x812 (phone width per demo)."""
import hashlib
from io import BytesIO
from pathlib import Path

from PIL import Image
from playwright.sync_api import sync_playwright

OUT = Path("mockups")


def teal_button(png_bytes):
    img = Image.open(BytesIO(png_bytes)).convert("RGB")
    px = img.load()
    buckets = {}
    for y in range(0, img.height, 3):
        for x in range(0, img.width, 3):
            r, g, b = px[x, y]
            if 25 <= r <= 45 and 110 <= g <= 135 and 140 <= b <= 165:
                buckets.setdefault((x // 80, y // 80), []).append((x, y))
    if not buckets:
        return None
    best = max(buckets.values(), key=len)
    xs = [p[0] for p in best]
    ys = [p[1] for p in best]
    return sum(xs) / len(xs), sum(ys) / len(ys)


def shot(page, name):
    path = OUT / f"parity-{name}.png"
    page.screenshot(path=str(path))
    print(name, hashlib.md5(path.read_bytes()).hexdigest()[:8])
    return path.read_bytes()


with sync_playwright() as p:
    browser = p.chromium.launch(headless=True)
    page = browser.new_page(viewport={"width": 390, "height": 812}, locale="de-DE")
    page.goto("http://localhost:8100")
    page.wait_for_timeout(8000)

    # 1. Onboarding: both switches "Nicht erlaubt", draft banner, Weiter.
    png = shot(page, "1-onboarding")
    # Toggle both switches ON (no navigation allowed) — capture.
    page.keyboard.press("Tab"); page.wait_for_timeout(200)
    page.keyboard.press("Space"); page.wait_for_timeout(300)
    page.keyboard.press("Tab"); page.wait_for_timeout(200)
    page.keyboard.press("Space"); page.wait_for_timeout(300)
    shot(page, "1-onboarding-toggled")
    # Continue enters the app.
    page.keyboard.press("Tab"); page.wait_for_timeout(200)
    page.keyboard.press("Enter"); page.wait_for_timeout(1000)
    png = shot(page, "2-home")

    # 3. Talk idle.
    center = teal_button(png)
    if center:
        page.mouse.click(*center)
        page.wait_for_timeout(1100)
    png = shot(page, "3-talk-idle")

    # 4. Listening: hold via manual 600 ms press on the mic.
    mic = teal_button(png)
    if mic:
        page.mouse.move(*mic)
        page.mouse.down()
        page.wait_for_timeout(1200)
        shot(page, "4-listening")
        # 5. Release -> processing.
        page.mouse.up()
        page.wait_for_timeout(400)
        shot(page, "5-processing")
        page.wait_for_timeout(6000)
        # 8. Result review.
        png = shot(page, "8-result")

    browser.close()
print("done")

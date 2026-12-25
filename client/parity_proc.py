"""Capture the processing state: shot immediately after mouse-up."""
import hashlib
from io import BytesIO
from PIL import Image
from playwright.sync_api import sync_playwright


def petrol_button(png_bytes):
    img = Image.open(BytesIO(png_bytes)).convert("RGB")
    px = img.load()
    buckets = {}
    for y in range(60, img.height, 3):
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


with sync_playwright() as p:
    browser = p.chromium.launch(headless=True)
    page = browser.new_page(viewport={"width": 390, "height": 812}, locale="de-DE")
    page.goto("http://localhost:8100")
    page.wait_for_timeout(12000)
    page.mouse.move(195, 400)
    weiter = None
    for _ in range(10):
        png = page.screenshot()
        weiter = petrol_button(png)
        if weiter and weiter[1] > 500:
            break
        page.mouse.wheel(0, 400)
        page.wait_for_timeout(400)
    if weiter:
        page.mouse.click(*weiter)
        page.wait_for_timeout(2000)
    png = page.screenshot()
    mic = petrol_button(png)
    if mic:
        page.mouse.click(*mic)
        page.wait_for_timeout(1500)
    png = page.screenshot()
    mic = petrol_button(png)
    page.mouse.move(*mic)
    page.mouse.down()
    page.wait_for_timeout(1200)
    page.screenshot(path="mockups/parity-4-listening.png")
    page.mouse.up()
    page.wait_for_timeout(120)
    page.screenshot(path="mockups/parity-5-processing.png")
    page.wait_for_timeout(600)
    page.screenshot(path="mockups/parity-5b-processing-late.png")
    page.wait_for_timeout(4000)
    page.screenshot(path="mockups/parity-8-result.png")
    browser.close()
print("done")

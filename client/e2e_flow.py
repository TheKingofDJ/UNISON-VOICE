"""End-to-end: web client -> native fake server.

Keyboard drives onboarding/home (focus traversal), the teal-centroid mouse
drives Talk/Result (large brand-coloured buttons are pixel-detectable).
"""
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
    path = OUT / f"e2e-{name}.png"
    page.screenshot(path=str(path))
    print(name, hashlib.md5(path.read_bytes()).hexdigest()[:8])
    return path.read_bytes()


with sync_playwright() as p:
    browser = p.chromium.launch(headless=True)
    page = browser.new_page(viewport={"width": 420, "height": 860})
    page.on("pageerror", lambda e: print("PAGEERROR:", str(e)[:200]))
    page.goto("http://localhost:8100")
    page.wait_for_load_state("networkidle")
    page.wait_for_timeout(5000)

    # Onboarding via keyboard: Tab -> switch 1 (Space), Tab -> switch 2 (Space),
    # Tab -> Continue (Enter).
    page.keyboard.press("Tab")
    page.wait_for_timeout(250)
    page.keyboard.press("Space")
    page.wait_for_timeout(400)
    shot(page, "1-switch1")

    page.keyboard.press("Tab")
    page.wait_for_timeout(250)
    page.keyboard.press("Space")
    page.wait_for_timeout(400)
    shot(page, "2-switch2")

    page.keyboard.press("Tab")
    page.wait_for_timeout(250)
    page.keyboard.press("Enter")
    page.wait_for_timeout(1000)
    png = shot(page, "3-home")

    # Enter Talk via the Sprechen button (teal centroid).
    center = teal_centroid(png)
    print("home button:", center)
    page.mouse.click(*center)
    page.wait_for_timeout(1200)
    png = shot(page, "4-talk")

    # Hold to talk on the teal button.
    center = teal_centroid(png)
    print("talk button:", center)
    page.mouse.move(*center)
    page.mouse.down()
    page.wait_for_timeout(1500)
    shot(page, "5-listening")
    page.mouse.up()

    page.wait_for_timeout(2500)
    shot(page, "6-processing")
    page.wait_for_timeout(6000)
    png = shot(page, "7-result")

    # Speak: bottom-left teal pill on the Result screen.
    center = teal_centroid(png)
    print("speak button:", center)
    if center:
        page.mouse.click(*center)
    page.wait_for_timeout(2000)
    shot(page, "8-after-speak")

    browser.close()
print("done")

"""Step 1 diagnosis v2: screenshots at key moments (canvas app — no DOM text)."""
import sys
from io import BytesIO
from PIL import Image
from playwright.sync_api import sync_playwright

TARGET = sys.argv[1] if len(sys.argv) > 1 else "http://localhost:8100"
LABEL = sys.argv[2] if len(sys.argv) > 2 else "main"


def teal_clusters(png_bytes):
    img = Image.open(BytesIO(png_bytes)).convert("RGB")
    px = img.load()
    buckets = {}
    for y in range(60, img.height, 3):
        for x in range(0, img.width, 3):
            r, g, b = px[x, y]
            if 25 <= r <= 45 and 110 <= g <= 135 and 140 <= b <= 165:
                buckets.setdefault((x // 80, y // 80), []).append((x, y))
    return [(sum(p[0] for p in v) / len(v), sum(p[1] for p in v) / len(v), len(v))
            for v in buckets.values() if len(v) >= 8]


with sync_playwright() as p:
    browser = p.chromium.launch(headless=True)
    page = browser.new_page(viewport={"width": 390, "height": 812}, locale="de-DE")
    mp4 = []
    page.on("request", lambda r: mp4.append(r.url) if ".mp4" in r.url else None)
    page.goto(TARGET)

    # Splash window: 1.0 s and 2.5 s after load.
    page.wait_for_timeout(1000)
    page.screenshot(path=f"mockups/diag-{LABEL}-splash-1s.png")
    page.wait_for_timeout(1500)
    page.screenshot(path=f"mockups/diag-{LABEL}-splash-2.5s.png")
    print(f"mp4 requests: {len(mp4)}")

    page.wait_for_timeout(6000)  # splash done, app up
    png = page.screenshot(path=f"mockups/diag-{LABEL}-app.png")
    clusters = teal_clusters(png)
    print(f"app teal clusters: {clusters}")

    # Consent: toggle switch 1 via keyboard, then screenshot.
    page.keyboard.press("Tab"); page.wait_for_timeout(150)
    page.keyboard.press("Space"); page.wait_for_timeout(400)
    png = page.screenshot(path=f"mockups/diag-{LABEL}-toggled.png")
    print(f"toggled teal clusters: {teal_clusters(png)}")

    # Try to reach Talk: Tab to Weiter + Enter, then several Tabs.
    for _ in range(6):
        page.keyboard.press("Tab"); page.wait_for_timeout(120)
    page.keyboard.press("Enter"); page.wait_for_timeout(1000)
    png = page.screenshot(path=f"mockups/diag-{LABEL}-after-enter.png")
    print(f"after-enter clusters: {teal_clusters(png)}")
    browser.close()
print("done")

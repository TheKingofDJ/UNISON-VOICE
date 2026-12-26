"""Step 3 flow capture v2: pixel-target the correct buttons."""
import hashlib
from io import BytesIO
from PIL import Image
from playwright.sync_api import sync_playwright


def petrol_clusters(png_bytes):
    img = Image.open(BytesIO(png_bytes)).convert("RGB")
    px = img.load()
    buckets = {}
    for y in range(60, img.height, 3):  # skip app bar
        for x in range(0, img.width, 3):
            r, g, b = px[x, y]
            if 25 <= r <= 45 and 110 <= g <= 135 and 140 <= b <= 165:
                buckets.setdefault((x // 80, y // 80), []).append((x, y))
    out = []
    for v in buckets.values():
        if len(v) >= 8:
            xs = [p[0] for p in v]
            ys = [p[1] for p in v]
            out.append((sum(xs) / len(xs), sum(ys) / len(ys), len(v)))
    return sorted(out, key=lambda c: -c[2])


def shot(page, name):
    path = "mockups/s3-flow-" + name + ".png"
    page.screenshot(path=str(path))
    print(name, hashlib.md5(open(path, "rb").read()).hexdigest()[:8])
    return open(path, "rb").read()


with sync_playwright() as p:
    browser = p.chromium.launch(headless=True)
    page = browser.new_page(viewport={"width": 390, "height": 812}, locale="de-DE")
    page.goto("http://localhost:8100")
    page.wait_for_timeout(12000)  # video + splash
    png = shot(page, "390-login")

    # Login: the petrol Anmelden button is the largest cluster; the outlined
    # "Ohne Konto fortfahren" sits ~78 px below it.
    clusters = petrol_clusters(png)
    print("login clusters:", clusters)
    anmelden = clusters[0] if clusters else None
    if anmelden:
        page.mouse.click(anmelden[0], anmelden[1] + 78)  # Ohne Konto fortfahren
        page.wait_for_timeout(1000)
    png = shot(page, "390-about")

    # About: the petrol Weiter button is the largest cluster.
    weiter = petrol_clusters(png)
    print("about weiter:", weiter)
    if weiter:
        page.mouse.click(weiter[0][0], weiter[0][1])
        page.wait_for_timeout(1000)
    png = shot(page, "390-consent")

    # Consent: scroll until the Weiter button is well inside the viewport.
    target = None
    for _ in range(10):
        cs = petrol_clusters(png)
        target = cs[0] if cs else None
        if target and 300 < target[1] < 700:
            break
        page.mouse.move(195, 400)
        page.mouse.wheel(0, 400)
        page.wait_for_timeout(400)
        png = page.screenshot()
    print("consent weiter:", target)
    if target:
        page.mouse.click(*target[:2])
        page.wait_for_timeout(1500)
    shot(page, "390-app")
    browser.close()
print("done")

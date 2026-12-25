"""After-rebuild UI flows v2: colour-detected targets, German locale."""
import hashlib
from io import BytesIO
from pathlib import Path

from PIL import Image
from playwright.sync_api import sync_playwright

OUT = Path("mockups")


def clusters(png_bytes, match, step=3):
    """Connected-ish clusters of matching pixels as (cx, cy, count)."""
    img = Image.open(BytesIO(png_bytes)).convert("RGB")
    px = img.load()
    pts = []
    for y in range(0, img.height, step):
        for x in range(0, img.width, step):
            if match(*px[x, y]):
                pts.append((x, y))
    # cluster by proximity (grid buckets of 60px)
    buckets = {}
    for x, y in pts:
        key = (x // 80, y // 80)
        buckets.setdefault(key, []).append((x, y))
    out = []
    for group in buckets.values():
        if len(group) < 6:
            continue
        xs = [p[0] for p in group]
        ys = [p[1] for p in group]
        out.append((sum(xs) / len(xs), sum(ys) / len(ys), len(group)))
    return out


def teal_button(png_bytes):
    """Largest petrol cluster = the filled primary button / mic."""
    def is_petrol(r, g, b):
        return 25 <= r <= 45 and 110 <= g <= 135 and 140 <= b <= 165
    found = clusters(png_bytes, is_petrol)
    if not found:
        return None
    return max(found, key=lambda c: c[2])[:2]


def switch_tracks(png_bytes):
    """Switch tracks: OFF grey #C6D6DE or ON petrol — small wide clusters."""
    def is_track(r, g, b):
        off = 190 <= r <= 210 and 205 <= g <= 222 and 215 <= b <= 228
        on = 25 <= r <= 45 and 110 <= g <= 135 and 140 <= b <= 165
        return off or on
    found = clusters(png_bytes, is_track)
    # switches are ~58x32: keep clusters with plausible aspect (wide, small)
    return sorted([c for c in found if 40 <= c[2] <= 400], key=lambda c: c[1])[:2]


def shot(page, name):
    path = OUT / f"after-{name}.png"
    page.screenshot(path=str(path))
    print(name, hashlib.md5(path.read_bytes()).hexdigest()[:8])
    return path.read_bytes()


def run_flow(page, tag):
    page.goto("http://localhost:8100")
    page.wait_for_load_state("networkidle")
    page.wait_for_timeout(5000)

    png = shot(page, f"{tag}-1-onboarding")

    # Toggle switch 1 by clicking its detected track centre.
    tracks = switch_tracks(png)
    print(tag, "tracks:", tracks)
    if tracks:
        page.mouse.click(tracks[0][0], tracks[0][1])
        page.wait_for_timeout(400)
        png = shot(page, f"{tag}-2-consent1-on")
        page.mouse.click(tracks[0][0], tracks[0][1])
        page.wait_for_timeout(400)
        png = shot(page, f"{tag}-3-consent1-off")
        # switch 2 ON (independent)
        if len(tracks) > 1:
            page.mouse.click(tracks[1][0], tracks[1][1])
            page.wait_for_timeout(400)
            png = shot(page, f"{tag}-4-consent2-on")

    # Continue = bottom-most teal cluster.
    center = teal_button(png)
    print(tag, "continue:", center)
    if center:
        page.mouse.click(*center)
        page.wait_for_timeout(1000)
    png = shot(page, f"{tag}-5-home")

    # Home buttons: Sprechen (teal), Wörter and Einstellungen outlined below.
    if center:
        cx = center[0]
        page.mouse.click(cx, center[1] + 78)   # Wörter
        page.wait_for_timeout(900)
        png = shot(page, f"{tag}-6-glossary")
        page.mouse.click(30, 34)               # app-bar back
        page.wait_for_timeout(800)
        png = shot(page, f"{tag}-7-back-home")

        page.mouse.click(cx, center[1] + 156)  # Einstellungen
        page.wait_for_timeout(900)
        png = shot(page, f"{tag}-8-settings")
        page.mouse.click(30, 34)               # app-bar back
        page.wait_for_timeout(800)

        # Browser back while on home -> previous history entry.
        page.go_back()
        page.wait_for_timeout(900)
        shot(page, f"{tag}-9-browser-back")

        # Talk.
        png = shot(page, f"{tag}-10-home-again")
        speak = teal_button(png)
        print(tag, "sprechen:", speak)
        if speak:
            page.mouse.click(*speak)
            page.wait_for_timeout(1100)
        png = shot(page, f"{tag}-11-talk")

        mic = teal_button(png)
        print(tag, "mic:", mic)
        if mic:
            page.mouse.move(*mic)
            page.mouse.down()
            page.wait_for_timeout(1400)
            shot(page, f"{tag}-12-listening")
            page.mouse.up()
            page.wait_for_timeout(2000)
            shot(page, f"{tag}-13-processing")
            page.wait_for_timeout(6000)
            png = shot(page, f"{tag}-14-result")
            speak_btn = teal_button(png)
            print(tag, "speak btn:", speak_btn)
            if speak_btn:
                page.mouse.click(*speak_btn)
                page.wait_for_timeout(1500)
                shot(page, f"{tag}-15-speaking")


with sync_playwright() as p:
    browser = p.chromium.launch(headless=True)
    mobile = browser.new_page(viewport={"width": 420, "height": 900}, locale="de-DE")
    run_flow(mobile, "m")
    desktop = browser.new_page(viewport={"width": 1280, "height": 800}, locale="de-DE")
    run_flow(desktop, "d")
    browser.close()
print("done")

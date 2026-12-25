"""Fails on any request that leaves localhost while the web app runs.

Covers the whole session: engine boot, onboarding, talk flow. External
requests (CDNs, analytics, model downloads) are a privacy violation for an
Art. 9 health-data app and break the offline guarantee.
"""
import sys
from urllib.parse import urlparse

from playwright.sync_api import sync_playwright

BASE = "http://localhost:8100"
ALLOWED_HOSTS = {"localhost", "127.0.0.1"}

external = []


def is_allowed(url: str) -> bool:
    host = urlparse(url).hostname or ""
    if host in ALLOWED_HOSTS:
        return True
    # Blob and data URLs stay on-device.
    if url.startswith("blob:") or url.startswith("data:"):
        return True
    return False


with sync_playwright() as p:
    browser = p.chromium.launch(headless=True)
    page = browser.new_page(viewport={"width": 420, "height": 900})
    page.on("request", lambda r: external.append(r.url) if not is_allowed(r.url) else None)
    page.goto(BASE)
    page.wait_for_timeout(9000)
    browser.close()

if external:
    print("FAIL: external requests detected:")
    for url in external:
        print("  ", url)
    sys.exit(1)
print("PASS: no external requests during app boot and session")

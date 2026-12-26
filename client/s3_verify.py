"""Browser verification of the Step 3 web flow at 390 and 1440."""
from playwright.sync_api import sync_playwright

with sync_playwright() as p:
    browser = p.chromium.launch(headless=True)
    # 390: first visit → login → Ohne Konto → About → Consent → App.
    page = browser.new_page(viewport={"width": 390, "height": 812}, locale="de-DE")
    page.goto("http://localhost:8100")
    page.wait_for_timeout(12000)  # video + splash
    page.screenshot(path="mockups/s3-flow-390-login.png")
    print("390 login captured")

    page.keyboard.press("Tab"); page.wait_for_timeout(150)
    page.keyboard.press("Enter"); page.wait_for_timeout(1000)
    page.screenshot(path="mockups/s3-flow-390-about.png")
    print("390 about captured")

    page.keyboard.press("Tab"); page.wait_for_timeout(150)
    page.keyboard.press("Enter"); page.wait_for_timeout(1000)
    page.screenshot(path="mockups/s3-flow-390-consent.png")
    print("390 consent captured")

    for _ in range(6):
        page.keyboard.press("Tab"); page.wait_for_timeout(120)
    page.keyboard.press("Enter"); page.wait_for_timeout(1200)
    page.screenshot(path="mockups/s3-flow-390-app.png")
    print("390 app captured")

    # Refresh: flow restarts (web storage is in-memory — documented).
    page.reload(); page.wait_for_timeout(12000)
    page.screenshot(path="mockups/s3-flow-390-after-refresh.png")
    print("390 after-refresh captured")
    page.close()

    # 1440: first visit shows the desktop login.
    page = browser.new_page(viewport={"width": 1440, "height": 900}, locale="de-DE")
    page.goto("http://localhost:8100")
    page.wait_for_timeout(12000)
    page.screenshot(path="mockups/s3-flow-1440-first.png")
    print("1440 first captured")
    page.close()
    browser.close()
print("done")

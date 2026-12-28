"""Post-build: (1) force the local canvaskit/ folder (no Google CDN) and keep
the engine from fetching fonts for missing glyphs from fonts.gstatic.com,
(2) inject the brand intro video into the web shell (muted, playsinline,
once; reduced-motion and failures skip to the static Flutter splash).

Flutter 3.50's buildConfig has no useLocalCanvasKit switch for `flutter build
web`, so we rewrite the generated `_flutter.loader.load({...})` call to carry
`canvasKitBaseUrl` and `fontFallbackBaseUrl`. The latter points at a folder
that does not exist: a character our fonts lack (an emoji typed into the
glossary) shows as a box instead of telling Google which one it is. Run after
`flutter build web`.
"""
import pathlib
import re
import sys

index = pathlib.Path("build/web/flutter_bootstrap.js")
js = index.read_text(encoding="utf-8")
if 'config: { canvasKitBaseUrl' in js:
    print("already patched")
    sys.exit(0)
patched, n = re.subn(
    r"_flutter\.loader\.load\(\{",
    '_flutter.loader.load({ config: { canvasKitBaseUrl: "canvaskit/", '
    'fontFallbackBaseUrl: "fallback-fonts/" },',
    js,
    count=1,
)
if n != 1:
    print("load( call not found")
    sys.exit(1)
index.write_text(patched, encoding="utf-8")
print("patched canvaskit and font fallback -> local")

# (2) intro video into the web shell.
shell = pathlib.Path("build/web/index.html")
html = shell.read_text(encoding="utf-8")
if "intro-video" in html:
    print("intro video already injected")
elif "<body>" not in html:
    print("no <body> in index.html")
    sys.exit(1)
video_snippet = (
    "<body>\n"
    "  <style>\n"
    "    #intro-video { position: fixed; inset: 0; z-index: 50; background: #081827;\n"
    "                   display: flex; align-items: center; justify-content: center; }\n"
    "    #intro-video video { width: min(100vw, 100vh * 9 / 16); height: auto; }\n"
    "    #intro-video.done { display: none; }\n"
    "    @media (prefers-reduced-motion: reduce) { #intro-video { display: none; } }\n"
    "  </style>\n"
    "  <div id=\"intro-video\">\n"
    "    <video src=\"assets/video/logo-entre.mp4\" muted playsinline autoplay\n"
    "           poster=\"assets/brand/icon.png\" aria-label=\"Unison Voice Logo-Animation\"></video>\n"
    "  </div>\n"
    "  <script>\n"
    "    (function () {\n"
    "      var reduced = false;\n"
    "      try { reduced = matchMedia('(prefers-reduced-motion: reduce)').matches; } catch (e) {}\n"
    "      var host = document.getElementById('intro-video');\n"
    "      var v = host.querySelector('video');\n"
    "      function done() {\n"
    "        if (host.classList.contains('done')) return;\n"
    "        host.classList.add('done');\n"
    "        setTimeout(function () { host.remove(); }, 300);\n"
    "      }\n"
    "      if (reduced) { done(); return; }\n"
    "      v.addEventListener('ended', done);\n"
    "      v.addEventListener('error', done);\n"
    "      setTimeout(done, 6000);\n"
    "      v.play().catch(function () { done(); });\n"
    "    })();\n"
    "  </script>")
html = html.replace("<body>", video_snippet, 1)
shell.write_text(html, encoding="utf-8")
print("injected intro video -> web shell")

"""Post-build: force the local canvaskit/ folder (no Google CDN).

Flutter 3.50's buildConfig has no useLocalCanvasKit switch for `flutter build
web`, so we rewrite the generated `_flutter.loader.load({...})` call to carry
`canvasKitBaseUrl: "canvaskit/"`. Run after `flutter build web`.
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
    '_flutter.loader.load({ config: { canvasKitBaseUrl: "canvaskit/" },',
    js,
    count=1,
)
if n != 1:
    print("load( call not found")
    sys.exit(1)
index.write_text(patched, encoding="utf-8")
print("patched canvaskit -> local")

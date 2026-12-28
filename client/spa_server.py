"""Static server with SPA fallback: any unknown path serves index.html."""
import http.server
import pathlib

ROOT = pathlib.Path("build/web")


class SpaHandler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(ROOT), **kwargs)

    def send_head(self):
        path = self.translate_path(self.path)
        if not pathlib.Path(path).is_file() and not self.path.startswith("/assets"):
            self.path = "/index.html"
        return super().send_head()


if __name__ == "__main__":
    http.server.ThreadingHTTPServer(("0.0.0.0", 8100), SpaHandler).serve_forever()

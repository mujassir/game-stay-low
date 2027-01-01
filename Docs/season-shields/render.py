"""Makes the season shield pictures of both apps from render.html (needs Pillow).

Run from the project folder, open the printed address in a browser, and it ends by itself.
"""
import io, json, pathlib
from http.server import BaseHTTPRequestHandler, HTTPServer
from PIL import Image

HERE = pathlib.Path(__file__).parent
ANDROID = HERE.parent.parent / "android-native" / "app" / "src" / "main" / "res" / "drawable-nodpi"
ASSETS = HERE.parent.parent / "StayLow" / "Resources" / "Assets.xcassets" / "SeasonShields"
left = 10


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.end_headers()
        self.wfile.write((HERE / "render.html").read_bytes())

    def do_POST(self):
        global left
        name = self.path.split("/")[-1]
        if not name.replace("-", "").isalnum():
            return self.send_error(400)
        image = Image.open(io.BytesIO(self.rfile.read(int(self.headers["Content-Length"])))).convert("RGBA")
        # Drawn 4 times as big, for smooth edges: 6 pixels for each of the shield's units.
        image = image.resize((image.width // 4, image.height // 4), Image.LANCZOS)
        folder = ASSETS / f"{name}.imageset"
        folder.mkdir(parents=True, exist_ok=True)
        image.save(folder / f"{name}.png", optimize=True)
        image.save(ANDROID / f"{name.replace('-', '_')}.png", optimize=True)
        contents = {"images": [{"filename": f"{name}.png", "idiom": "universal"}], "info": {"author": "xcode", "version": 1}}
        (folder / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n")
        self.send_response(204)
        self.end_headers()
        left -= 1


server = HTTPServer(("127.0.0.1", 8744), Handler)
print("Open http://127.0.0.1:8744/", flush=True)
while left:
    server.handle_request()

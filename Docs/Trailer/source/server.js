// Serves the page to the headless browsers and saves the frames they send back. Usage: node server.js <build folder> <port>
const http = require("http"), fs = require("fs"), path = require("path");
const [dir, port] = [process.argv[2], Number(process.argv[3])], root = path.join(dir, "web");
const TYPES = { ".html": "text/html", ".js": "text/javascript", ".css": "text/css", ".svg": "image/svg+xml", ".ttf": "font/ttf" };
http.createServer((q, r) => {
  const name = decodeURIComponent(new URL(q.url, "http://x").pathname);
  if (q.method === "POST") {
    const parts = [];
    q.on("data", (d) => parts.push(d));
    q.on("end", () => { const n = path.basename(name); fs.writeFileSync(path.join(dir, n.endsWith(".jpg") ? "frames" : "", n), Buffer.concat(parts)); r.end("ok"); });
    return;
  }
  const file = path.join(root, name);
  if (!file.startsWith(root + path.sep)) { r.statusCode = 404; return r.end(); }
  fs.readFile(file, (e, d) => { if (e) { r.statusCode = 404; return r.end(); } r.setHeader("content-type", TYPES[path.extname(file)] || "application/octet-stream"); r.end(d); });
}).listen(port, "127.0.0.1");

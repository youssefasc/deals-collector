"""وسيط للاختبارات بس (على جيت هب): بيفتكر رد السيرفر، فالاختبارات المتكررة متزودش أي ضغط على سيرفر العروض الحقيقي."""
import hashlib
import http.server
import os
import threading
import time
import urllib.error
import urllib.request

UP = {"site": "https://orood-eg.vercel.app", "sb": "https://unwzvhdwxmlmknvgvrhp.supabase.co"}
D = os.environ.get("CACHE", "proxy-cache"); os.makedirs(D, exist_ok=True); LOCKS, N, G = {}, {"hit": 0, "miss": 0, "bad": 0}, threading.Lock()


class H(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *a):
        pass

    def send(self, code, body):
        self.send_response(code); self.send_header("Content-Type", "application/json; charset=utf-8"); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)

    def go(self, body=None):
        if self.path == "/stats":
            return self.send(200, repr(N).encode())
        _, h, rest = self.path.split("/", 2); u = UP[h] + "/" + rest; f = D + "/" + hashlib.sha1((self.command + u).encode() + (body or b"")).hexdigest()
        with G:
            lock = LOCKS.setdefault(f, threading.Lock())
        with lock:
            if os.path.exists(f):
                N["hit"] += 1; return self.send(200, open(f, "rb").read())
            N["miss"] += 1; code, d = 599, b"{}"
            for i in range(3):
                try:
                    r = urllib.request.Request(u, data=body, method=self.command, headers={k: self.headers[k] for k in ("apikey", "Authorization", "Content-Type") if self.headers.get(k)} | {"User-Agent": "OroodApp-test"})
                    d = urllib.request.urlopen(r, timeout=40).read(); code = 200; break
                except urllib.error.HTTPError as e:
                    code, d = e.code, e.read()
                    if code < 500:
                        break
                except Exception as e:
                    code, d = 599, str(e).encode()
                time.sleep(4)
            if code == 200:
                open(f + ".t", "wb").write(d); os.replace(f + ".t", f)
            else:
                N["bad"] += 1; print("PROXY", code, u[:200], d[:120], flush=True)
        self.send(code if code < 599 else 504, d)

    def do_GET(self):
        self.go()

    def do_POST(self):
        self.go(self.rfile.read(int(self.headers.get("Content-Length") or 0)))


http.server.ThreadingHTTPServer(("0.0.0.0", 8899), H).serve_forever()

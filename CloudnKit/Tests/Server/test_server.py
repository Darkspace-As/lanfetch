#!/usr/bin/env python3
"""下载引擎集成测试用的本地服务器：Range、无 Range、慢速、HLS。"""
import http.server, re, sys, time, socketserver

def payload(size):
    return bytes((i * 7 + 3) % 251 for i in range(size))

CACHE = {}

def data_for(size):
    if size not in CACHE:
        CACHE[size] = payload(size)
    return CACHE[size]

class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *a):
        pass

    def send_bytes(self, status, body, extra=None):
        self.send_response(status)
        for k, v in (extra or {}).items():
            self.send_header(k, v)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        if self.command != "HEAD":
            slow = "slow=1" in self.path
            step = 64 * 1024
            for i in range(0, len(body), step):
                try:
                    self.wfile.write(body[i:i + step])
                except (BrokenPipeError, ConnectionResetError):
                    return
                if slow:
                    time.sleep(0.05)

    def do_PROPFIND(self):
        self.rfile.read(int(self.headers.get("Content-Length", 0)))
        if self.path != "/dav/" or not self.headers.get("Authorization", "").startswith("Basic "):
            return self.send_bytes(401, b"")
        xml = b"""<d:multistatus xmlns:d="DAV:">
          <d:response><d:href>/dav/</d:href><d:propstat><d:prop><d:resourcetype><d:collection/></d:resourcetype></d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response>
          <d:response><d:href>/dav/test%20file.bin</d:href><d:propstat><d:prop><d:resourcetype/><d:getcontentlength>4096</d:getcontentlength></d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response>
        </d:multistatus>"""
        return self.send_bytes(207, xml, {"Content-Type": "application/xml"})

    def do_HEAD(self):
        self.do_GET()

    def do_GET(self):
        path = self.path.split("?")[0]
        m = re.match(r"^/(file|norange)/(\d+)$", path)
        if m:
            data = data_for(int(m.group(2)))
            tag = f'"fixture-{len(data)}"'
            if "changed=1" in self.path:
                data = bytes([42]) * len(data)
                tag = f'"changed-{len(data)}"'
            rng = self.headers.get("Range")
            if rng == "bytes=0-0" and "delayprobe=1" in self.path:
                time.sleep(0.7)
            if m.group(1) == "file" and rng:
                r = re.match(r"bytes=(\d+)-(\d*)", rng)
                start = int(r.group(1))
                end = int(r.group(2)) if r.group(2) else len(data) - 1
                end = min(end, len(data) - 1)
                if start >= len(data):
                    return self.send_bytes(416, b"", {"Content-Range": f"bytes */{len(data)}"})
                if rng != "bytes=0-0" and "ignored=1" in self.path:
                    return self.send_bytes(200, data, {"ETag": tag})
                if rng != "bytes=0-0" and "wrong=1" in self.path:
                    start += 1
                return self.send_bytes(206, data[start:end + 1], {
                    "ETag": tag,
                    "Content-Range": f"bytes {start}-{end}/{len(data)}", "Accept-Ranges": "bytes",
                    "Content-Type": "application/octet-stream"})
            return self.send_bytes(200, data, {"Content-Type": "application/octet-stream"})
        # Test-only sign-in pages. The metadata endpoints refuse guests,
        # and the delivery endpoints refuse account cookies.
        origin = "http://127.0.0.1:%s" % self.server.server_port
        cookie = self.headers.get("Cookie", "")
        logged115 = "UID=lf-test" in cookie and "SEID=lf-test" in cookie
        loggedXHS = "web_session=lf-test" in cookie
        if path in ("/sign-in/115", "/sign-in/note"):
            print("Loopback sign-in page", path, flush=True)
            names = ["UID", "CID", "SEID"] if path.endswith("115") else ["web_session"]
            # Exercise the actual WKHTTPCookieStore, including cookies that
            # page scripts cannot read. No login state is injected into the app.
            page = b"<html><body>LanFetch local sign-in</body></html>"
            self.send_response(200)
            for name in names:
                self.send_header("Set-Cookie", f"{name}=lf-test; Path=/; HttpOnly; SameSite=Lax")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(page)))
            self.send_header("Connection", "close")
            self.end_headers()
            if self.command != "HEAD":
                self.wfile.write(page)
            return
        if path == "/user/info":
            print("Loopback 115 account verified", logged115, flush=True)
            return self.send_json({"state": logged115, "data": "Test" if logged115 else ""})
        if path.startswith("/explore"):
            print("Loopback note", "account" if path == "/explore" else "resource", "signed in", loggedXHS, flush=True)
            if not loggedXHS:
                return self.send_bytes(401, b"sign in")
            if path == "/explore":
                return self.send_bytes(200, b'<script>window.__INITIAL_STATE__={"user":{"loggedIn":true}}</script>')
            if "xsec_token=lf%2Bsample" not in self.path:
                return self.send_bytes(400, b"lost query")
            import json
            video = {"title": "LFNote", "video": {"media": {"stream": {"h264": [
                {"masterUrl": origin + "/lf-note.mp4", "width": 160, "height": 96}]}}}}
            state = {"note": {"noteDetailMap": {path.split("/")[-1]: {"note": video}}}}
            page = "<script>window.__INITIAL_STATE__=" + json.dumps(state) + ";</script>"
            return self.send_bytes(200, page.encode(), {"Content-Type": "text/html"})
        if path == "/lf-note.mp4":
            print("Loopback note media, no account", not cookie, flush=True)
            if cookie:
                return self.send_bytes(403, b"unexpected session on media origin")
            path = "/silent.mp4"
        if path in ("/bili/view", "/bili/play", "/lf-video.m4s", "/lf-audio.m4s"):
            print("Loopback Bili", path, "has session", bool(cookie), flush=True)
        if path == "/bili/view":
            return self.send_json({"code": 0, "data": {"title": "LFDash", "cid": 42, "bvid": "BV1LF1234567"}})
        if path == "/bili/play":
            return self.send_json({"code": 0, "data": {"dash": {
                "video": [{"id": 32, "codecid": 7, "baseUrl": origin + "/lf-video.m4s"}],
                "audio": [{"id": 30280, "bandwidth": 128000, "mimeType": "audio/mp4",
                           "codecs": "mp4a.40.2", "baseUrl": origin + "/lf-audio.m4s"}]}}})
        if path in ("/lf-video.m4s", "/lf-audio.m4s"):
            if cookie:
                return self.send_bytes(403, b"unexpected session on media origin")
            from pathlib import Path
            return self.send_bytes(200, Path(__file__).with_name(path[1:]).read_bytes(), {"Content-Type": "video/mp4"})
        if path == "/share/snap":
            from urllib.parse import parse_qs, urlsplit
            fields = parse_qs(urlsplit(self.path).query)
            if fields.get("receive_code") != ["abc1"]:
                return self.send_json({"state": False, "errno": 4100008})
            return self.send_json({"state": True, "data": {"userinfo": {"user_id": "123"},
                "shareinfo": {"share_title": "fixture"}, "count": 1,
                "list": [{"fid": "42", "fc": "1", "n": "fixture.bin", "s": 4096}]}})
        if path == "/share/downurl":
            if "file_id=42" not in self.path or "user_id=123" not in self.path or "receive_code=abc1" not in self.path:
                return self.send_json({"state": False, "errno": 4100008})
            print("Loopback 115 download address, signed in", logged115, flush=True)
            if "share_code=sw76543210" in self.path and not logged115:
                return self.send_json({"state": False, "errno": 990001})
            return self.send_json({"state": True, "data": {"fs": "4096",
                "file_url_302": "http://127.0.0.1:%s/115-file" % self.server.server_port}},
                {"Set-Cookie": "fixture=only; Path=/115-file"})
        if path == "/115-file":
            print("Loopback 115 file, object ticket only", cookie == "fixture=only", flush=True)
            if self.headers.get("Cookie") != "fixture=only":
                return self.send_bytes(403, b"")
            return self.send_bytes(200, data_for(4096))
        if path == "/silent.mp4":
            from pathlib import Path
            return self.send_bytes(200, Path(__file__).with_name("silent.mp4").read_bytes(), {"Content-Type": "video/mp4"})
        if path == "/dav/test%20file.bin":
            if not self.headers.get("Authorization", "").startswith("Basic "):
                return self.send_bytes(401, b"")
            return self.send_bytes(200, data_for(4096))
        if path == "/dav/remote":
            return self.send_bytes(302, b"", {"Location": "http://127.0.0.1:9876/file?part=1"})
        if path == "/expired.mp4":
            return self.send_bytes(200, b"\xef\xbb\xbf  <!Doctype HTML><html><title>Login</title></html>",
                                   {"Content-Type": "application/octet-stream"})
        if path == "/redirect":
            return self.send_bytes(302, b"", {"Location": "/file/42"})
        if path == "/hls/master.m3u8":
            body = b"#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=100000\nlow.m3u8\n#EXT-X-STREAM-INF:BANDWIDTH=900000\nmedia.m3u8\n"
            return self.send_bytes(200, body, {"Content-Type": "application/vnd.apple.mpegurl"})
        if path == "/hls/media.m3u8":
            lines = ["#EXTM3U", "#EXT-X-TARGETDURATION:4", "#EXT-X-MEDIA-SEQUENCE:0"]
            for i in range(5):
                lines += ["#EXTINF:4.0,", f"seg{i}.ts"]
            lines.append("#EXT-X-ENDLIST")
            return self.send_bytes(200, ("\n".join(lines) + "\n").encode())
        m = re.match(r"^/hls/seg(\d+)\.ts$", path)
        if m:
            return self.send_bytes(200, bytes([int(m.group(1))]) * 1000)
        if path == "/1/clouddrive/share/sharepage/detail":
            q = self.path
            assert "stoken=ST%2B%2F%3D" in q, q
            files = [{"fid": "d1", "file_name": "目录", "dir": True, "pdir_fid": "0"},
                     {"fid": "f1", "file_name": "a.mp4", "size": 10, "dir": False, "pdir_fid": "0", "share_fid_token": "tok1"}]
            return self.send_json({"status": 200, "data": {"list": files}})
        if path == "/1/clouddrive/file/sort":
            assert "pdir_fid=0" in self.path, self.path
            files = [{"fid": "d9", "file_name": "我的文件夹", "dir": True}, {"fid": "f9", "file_name": "a.txt", "dir": False}]
            return self.send_json({"status": 200, "data": {"list": files}})
        if path == "/1/clouddrive/task":
            assert "task_id=t1" in self.path, self.path
            return self.send_json({"status": 200, "data": {"status": 2, "finished_at": 1, "save_as": {"save_as_top_fids": ["n1"]}}})
        if path == "/forbidden":
            return self.send_bytes(403, b"no")
        self.send_bytes(404, b"not found")

    def do_POST(self):
        import json
        length = int(self.headers.get("Content-Length") or 0)
        body = json.loads(self.rfile.read(length) or b"{}")
        path = self.path.split("?")[0]
        if path == "/1/clouddrive/share/sharepage/token":
            if body.get("passcode") != "abcd":
                return self.send_json({"status": 400, "code": 41008, "message": "提取码错误"})
            return self.send_json({"status": 200, "data": {"stoken": "ST+/=", "title": "测试分享"}})
        if path == "/1/clouddrive/file/download":
            if body.get("fids_token") != ["tok1"] or body.get("stoken") != "ST+/=":
                return self.send_json({"status": 400, "code": 41020, "message": "bad token"})
            if "Cookie" in self.headers and "__pus=" in self.headers["Cookie"]:
                return self.send_json({"status": 200, "data": [{"fid": "f1", "file_name": "a.mp4", "download_url": "https://cdn/login", "size": 10}]},
                                      {"Set-Cookie": "__puus=renewed; Path=/; Domain=127.0.0.1"})
            return self.send_json({"status": 200, "data": [{"fid": "f1", "file_name": "a.mp4", "download_url": "https://cdn/guest", "size": 10}]},
                                  {"Set-Cookie": "__pugs=guest123; Path=/; Expires=Wed, 21 Oct 2026 07:28:00 GMT; HttpOnly"})
        if path == "/1/clouddrive/share/sharepage/save":
            ok = (body.get("fid_list") == ["f1"] and body.get("fid_token_list") == ["tok1"] and body.get("to_pdir_fid") == "d9"
                  and body.get("stoken") == "ST+/=" and body.get("pdir_fid") == "0")
            if not ok:
                return self.send_json({"status": 400, "code": 1, "message": "bad save body: %s" % json.dumps(body)})
            return self.send_json({"status": 200, "data": {"task_id": "t1"}})
        self.send_bytes(404, b"")

    def send_json(self, obj, extra=None):
        import json
        headers = {"Content-Type": "application/json"}
        headers.update(extra or {})
        self.send_bytes(200, json.dumps(obj).encode(), headers)

class Server(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True
    allow_reuse_address = True

if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8765
    Server(("127.0.0.1", port), Handler).serve_forever()

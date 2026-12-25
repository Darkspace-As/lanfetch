"""Optional WebDAV interoperability test. Use an isolated Python environment with WsgiDAV==4.3.3."""
from pathlib import Path
import io
import os
import secrets
import subprocess
import tempfile
import threading
from wsgiref.simple_server import make_server
from wsgidav.wsgidav_app import WsgiDAVApp


def main():
    with tempfile.TemporaryDirectory() as root:
        password = secrets.token_hex(20)
        app = WsgiDAVApp({
            "provider_mapping": {"/dav": root},
            "simple_dc": {"user_mapping": {"*": {"fixture": {"password": password}}}},
            "http_authenticator": {"accept_basic": True, "accept_digest": False, "default_to_digest": False},
            "dir_browser": {"enable": False}, "verbose": 0,
        })

        def bounded(environ, start_response):
            # wsgiref exposes the unbounded socket. WsgiDAV reads PUT to EOF.
            length = int(environ.get("CONTENT_LENGTH") or 0)
            if not 0 <= length <= 16384:
                raise ValueError("unexpected request size")
            environ["wsgi.input"] = io.BytesIO(environ["wsgi.input"].read(length))
            return app(environ, start_response)

        with make_server("127.0.0.1", 0, bounded) as server:
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            try:
                subprocess.run(["swift", "test", "-j", "5", "--filter", "DownloadEngineTests.testIndependentWebDAV"],
                               cwd=Path(__file__).resolve().parents[2], check=True, timeout=240,
                               env={**os.environ, "CLOUDN_TEST_SERVER": f"http://127.0.0.1:{server.server_port}",
                                    "LANFETCH_LOCAL_DAV_PASSWORD": password})
                assert (Path(root) / "media" / "澜取 sample.mp4").read_bytes() == Path(__file__).with_name("silent.mp4").read_bytes()
            finally:
                server.shutdown()
                thread.join()


if __name__ == "__main__":
    main()

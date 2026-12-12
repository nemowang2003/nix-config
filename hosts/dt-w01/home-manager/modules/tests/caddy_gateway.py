"""Exercise the generated gateway against a mock HTTP/WebSocket backend."""

import base64
import hashlib
import http.client
import http.server
import json
import pathlib
import re
import socket
import subprocess
import sys
import threading
import time


class Backend(http.server.BaseHTTPRequestHandler):
    def log_message(self, *_args):
        pass

    def do_GET(self):
        if self.headers.get("Upgrade", "").lower() == "websocket":
            accept = base64.b64encode(
                hashlib.sha1(
                    (
                        self.headers["Sec-WebSocket-Key"] + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
                    ).encode()
                ).digest()
            ).decode()
            self.send_response(101)
            self.send_header("Upgrade", "websocket")
            self.send_header("Connection", "Upgrade")
            self.send_header("Sec-WebSocket-Accept", accept)
            self.end_headers()
            self.wfile.write(b"\x81\x02ok")
            self.wfile.flush()
            return
        body = json.dumps({"path": self.path, "host": self.headers["Host"]}).encode()
        self.send_response(200)
        self.send_header("Set-Cookie", "auth=value; Path=/; HttpOnly; SameSite=Strict")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


def main():
    caddy, source = sys.argv[1:]
    subprocess.run([caddy, "validate", "--adapter", "caddyfile", "--config", source], check=True)
    with http.server.ThreadingHTTPServer(("127.0.0.1", 0), Backend) as backend:
        threading.Thread(target=backend.serve_forever, daemon=True).start()
        with socket.socket() as reservation:
            reservation.bind(("127.0.0.1", 0))
            port = reservation.getsockname()[1]
        text = pathlib.Path(source).read_text()
        mounts = re.findall(r"redir /([a-z0-9-]+) ", text)
        assert {"dsh", "llm", "diffusion", "subsonic"} <= set(mounts), mounts
        text = re.sub(r"http://:\d+", f"http://:{port}", text)
        text = re.sub(
            r"reverse_proxy 127.0.0.1:\d+", f"reverse_proxy 127.0.0.1:{backend.server_port}", text
        )
        pathlib.Path("Caddyfile").write_text(text)
        with open("caddy.log", "w") as log:
            process = subprocess.Popen(
                [caddy, "run", "--adapter", "caddyfile", "--config", "Caddyfile"], stderr=log
            )
            try:
                for _ in range(100):
                    assert process.poll() is None, pathlib.Path("caddy.log").read_text()
                    try:
                        with socket.create_connection(("127.0.0.1", port), timeout=0.1):
                            break
                    except OSError:
                        time.sleep(0.05)
                else:
                    raise AssertionError("Caddy did not start")
                for mount in mounts:
                    for method in ["GET", "POST"]:
                        conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
                        conn.request(
                            method, f"/{mount}?a=1&b=two", headers={"Host": "test.example"}
                        )
                        response = conn.getresponse()
                        assert response.status == 308
                        assert response.getheader("Location") == f"/{mount}/?a=1&b=two"
                        conn.close()
                    conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
                    conn.request("GET", f"/{mount}/api/test?x=1", headers={"Host": "test.example"})
                    response = conn.getresponse()
                    assert response.status == 200
                    assert json.loads(response.read()) == {
                        "path": "/api/test?x=1",
                        "host": "test.example",
                    }
                    cookie = response.getheader("Set-Cookie")
                    assert (
                        f"Path=/{mount}/; Secure" in cookie
                        if f'"$1/{mount}/; Secure"' in text
                        else "Path=/; HttpOnly" in cookie
                    )
                    conn.close()
                    with socket.create_connection(("127.0.0.1", port), timeout=5) as ws:
                        ws.sendall(
                            (
                                f"GET /{mount}/ws HTTP/1.1\r\nHost: test.example\r\nConnection: Upgrade\r\nUpgrade: websocket\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n\r\n"
                            ).encode()
                        )
                        data = b""
                        while b"\r\n\r\n" not in data or not data.endswith(b"\x81\x02ok"):
                            chunk = ws.recv(4096)
                            assert chunk, data
                            data += chunk
                        assert b"101 Switching Protocols" in data
                conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
                conn.request("GET", "/unregistered/")
                assert conn.getresponse().status == 404
                conn.close()
            finally:
                process.terminate()
                process.wait(timeout=10)
                backend.shutdown()
    print("Gateway redirects, prefix stripping, Host, cookies and WebSocket checks passed")


if __name__ == "__main__":
    main()

"""Передаёт HTTP на сервер из курса, а задания — в приватную Cloud Function."""

import json
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


def metadata(path):
    req = urllib.request.Request(
        "http://169.254.169.254/computeMetadata/v1/" + path,
        headers={"Metadata-Flavor": "Google"},
    )
    with urllib.request.urlopen(req, timeout=3) as response:
        return response.read().decode()


class Handler(BaseHTTPRequestHandler):
    def handle_request(self):
        try:
            length = int(self.headers.get("Content-Length", "0"))
            if length < 0 or length > 16384 or self.headers.get("Transfer-Encoding"):
                self.send_error(413)
                return
            data = self.rfile.read(length) if length else None
            headers = {"Content-Type": "application/json"}
            if self.path.startswith("/tasks"):
                endpoint = metadata("instance/attributes/function-url").strip()
                if not endpoint:
                    self.send_error(404)
                    return
                token = json.loads(metadata("instance/service-accounts/default/token"))["access_token"]
                headers["Authorization"] = "Bearer " + token
                url = endpoint + "?" + urllib.parse.urlencode({"path": self.path})
            else:
                url = "http://127.0.0.1:8081" + self.path
            req = urllib.request.Request(url, data=data, headers=headers, method=self.command)
            try:
                response = urllib.request.urlopen(req, timeout=25)
            except urllib.error.HTTPError as error:
                response = error
            with response:
                body = response.read()
                self.send_response(response.status)
                self.send_header("Content-Type", response.headers.get("Content-Type", "application/json"))
                self.send_header("Content-Length", str(len(body)))
                self.send_header("Cache-Control", "no-store")
                self.end_headers()
                self.wfile.write(body)
        except Exception as error:
            self.log_error("upstream failed: %s", type(error).__name__)
            self.send_error(503)

    do_GET = handle_request
    do_POST = handle_request


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", 8080), Handler).serve_forever()

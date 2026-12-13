#!/usr/bin/env python3
"""Record Alertmanager webhook deliveries to a file and serve them back.

This is a stand-in for an on-call integration, not a pager. It proves that an
alert left Alertmanager and reached an HTTP receiver.
"""

from __future__ import annotations

import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

LOG = os.environ.get("SINK_LOG", "/data/alerts.jsonl")
os.makedirs(os.path.dirname(LOG), exist_ok=True)


class Handler(BaseHTTPRequestHandler):
    def do_POST(self):  # noqa: N802
        if self.path != "/alerts":
            self.send_error(404)
            return
        length = int(self.headers.get("content-length", "0"))
        body = self.rfile.read(length)
        try:
            payload = json.loads(body)
        except json.JSONDecodeError:
            self.send_error(400, "invalid json")
            return
        with open(LOG, "a", encoding="utf-8") as handle:
            handle.write(json.dumps(payload, sort_keys=True) + "\n")
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b"ok")

    def do_GET(self):  # noqa: N802
        if self.path != "/alerts":
            self.send_error(404)
            return
        try:
            with open(LOG, "r", encoding="utf-8") as handle:
                body = handle.read().encode("utf-8")
        except FileNotFoundError:
            body = b""
        self.send_response(200)
        self.send_header("content-type", "application/x-ndjson")
        self.send_header("content-length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):  # keep the container log quiet
        return


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", 5001), Handler).serve_forever()

"""mitmproxy addon for the BYOAIK runtime probe.

Writes one JSON line per request the probed tool makes: the host, and whether
any of the test keys appears in its URL, headers or body. Bodies and header
values are never written, only where a key was seen. A TLS handshake the tool
refused (it does not trust the probe's certificate) is recorded with its
hostname, so a host is never missed just because its traffic could not be read.
"""
import base64
import json
import os

KEYS = json.loads(os.environ["PROBE_KEYS"])  # {"OPENAI_API_KEY": "sk-..."}
OUT = os.environ["PROBE_LOG"]


def _write(record):
    with open(OUT, "a") as f:
        f.write(json.dumps(record) + "\n")


def _forms(value):
    """The key as sent plainly, or inside HTTP Basic auth."""
    raw = value.encode()
    return [raw, base64.b64encode(raw), base64.b64encode(b":" + raw), base64.b64encode(raw + b":")]


def request(flow):
    req = flow.request
    body = req.get_content(strict=False) or b""
    seen = []
    for name, value in KEYS.items():
        where = set()
        for form in _forms(value):
            if form in req.pretty_url.encode():
                where.add("url")
            for header, header_value in req.headers.items(multi=True):
                if form in header_value.encode("utf-8", "replace"):
                    where.add("header " + header.lower())
            if form in body:
                where.add("body")
        if where:
            seen.append({"key": name, "where": sorted(where)})
    _write({
        "t": "request",
        "host": req.pretty_host,
        "port": req.port,
        "scheme": req.scheme,
        "method": req.method,
        "path": req.path.split("?")[0][:160],
        "keys": seen,
    })


def response(flow):
    _write({"t": "response", "host": flow.request.pretty_host, "status": flow.response.status_code})


def tls_failed_client(data):
    host = data.conn.sni
    if not host and data.context.server.address:
        host = data.context.server.address[0]
    _write({"t": "tls_refused", "host": host})

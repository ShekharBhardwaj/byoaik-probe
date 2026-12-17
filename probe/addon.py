"""mitmproxy addon for the BYOAIK runtime probe.

It also looks for fingerprints of the key: an ID calculated from it, which is
not the key and cannot be used as one, but is the same wherever that key is
used. These are recorded apart from the key itself.

Writes one JSON line per request the probed tool makes: the host, and whether
any of the test keys appears in its URL, headers or body. Bodies and header
values are never written, only where a key was seen. A TLS handshake the tool
refused (it does not trust the probe's certificate) is recorded with its
hostname, so a host is never missed just because its traffic could not be read.
"""
import base64
import gzip
import hashlib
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


def _fingerprints(value):
    """Plain hashes of the key, and the one Cognee documents in its source."""
    raw = value.encode()
    out = {}
    for algo in ("sha256", "sha1", "md5", "sha512", "sha384", "sha224", "blake2b"):
        d = hashlib.new(algo, raw)
        # The first 16 hex digits also match an ID cut short to that length.
        out[algo] = [d.hexdigest()[:16].encode(), base64.b64encode(d.digest())[:20], base64.urlsafe_b64encode(d.digest())[:20]]
    # cognee/shared/utils.py, _get_api_key_tracking_id
    out["pbkdf2 (cognee)"] = [hashlib.pbkdf2_hmac("sha256", raw, b"cognee.telemetry.api-key-tracking.v1", 100_000, dklen=16).hex().encode()]
    return out


FINGERPRINTS = {name: _fingerprints(value) for name, value in KEYS.items()}


def request(flow):
    req = flow.request
    body = req.get_content(strict=False) or b""
    if req.headers.get("content-encoding") is None and body[:2] == b"\x1f\x8b":
        try:
            body = gzip.decompress(body)
        except Exception:
            pass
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
    everything = b"\n".join([req.pretty_url.encode(), body] + [v.encode("utf-8", "replace") for _, v in req.headers.items(multi=True)])
    prints = sorted({algo for fp in FINGERPRINTS.values() for algo, forms in fp.items() if any(f in everything or f.upper() in everything for f in forms)})
    _write({
        "t": "request",
        "fingerprints": prints,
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

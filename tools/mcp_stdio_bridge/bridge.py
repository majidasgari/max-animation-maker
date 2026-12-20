#!/usr/bin/env python3
"""Lightweight stdio-to-HTTP bridge for Max Animation Maker's local MCP server."""

import json
import os
import sys
import urllib.error
import urllib.request


def main() -> int:
    port = os.environ.get("MCP_PORT", "18765").strip()
    token = os.environ.get("MCP_AUTH_TOKEN", "").strip()
    url = f"http://127.0.0.1:{port}/mcp"

    for raw_line in sys.stdin:
        line = raw_line.strip()
        if not line:
            continue
        headers = {"Content-Type": "application/json"}
        if token:
            headers["Authorization"] = f"Bearer {token}"

        req = urllib.request.Request(
            url,
            data=line.encode("utf-8"),
            headers=headers,
            method="POST",
        )
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                body = resp.read().decode("utf-8")
                sys.stdout.write(body + "\n")
                sys.stdout.flush()
        except urllib.error.HTTPError as exc:
            err_body = exc.read().decode("utf-8", errors="replace")
            sys.stdout.write(
                json.dumps(
                    {
                        "jsonrpc": "2.0",
                        "id": None,
                        "error": {"code": -32000, "message": f"HTTP {exc.code}: {err_body}"},
                    }
                )
                + "\n"
            )
            sys.stdout.flush()
        except Exception as exc:
            sys.stdout.write(
                json.dumps(
                    {
                        "jsonrpc": "2.0",
                        "id": None,
                        "error": {"code": -32000, "message": str(exc)},
                    }
                )
                + "\n"
            )
            sys.stdout.flush()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

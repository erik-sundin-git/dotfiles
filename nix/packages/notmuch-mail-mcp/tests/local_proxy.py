"""Optional smoke test with OpenAI's offline dev proxy and a synthetic HOME."""

import json
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path

import httpx

from fixture import create


def check(client, path, canary):
    def rpc(number, method, **params):
        request = {"jsonrpc": "2.0", "method": method, "params": params}
        if number is not None:
            request["id"] = number
        reply = client.post(path, json=request)
        reply.raise_for_status()
        if "mcp-session-id" in reply.headers:
            client.headers["mcp-session-id"] = reply.headers["mcp-session-id"]
        if number is not None:
            data = reply.json()
            assert "result" in data, (method, data.get("error", {}).get("code"))
            return data["result"]

    rpc(1, "initialize", protocolVersion="2025-06-18", capabilities={},
        clientInfo={"name": "mail-test", "version": "1"})
    rpc(None, "notifications/initialized")
    tools = rpc(2, "tools/list")["tools"]
    assert {t["name"] for t in tools} == {"search_mail", "read_mail"}
    found = rpc(3, "tools/call", name="search_mail", arguments={"query": "invoice", "limit": 1})
    mid = json.loads(found["content"][0]["text"])["messages"][0]["message_id"]
    result = rpc(4, "tools/call", name="read_mail", arguments={"message_id": mid})
    assert canary in result["content"][0]["text"]
    denied = rpc(5, "tools/call", name="read_mail", arguments={"message_id": "private@example.invalid"})
    assert denied["isError"]
    html = rpc(6, "tools/call", name="read_mail", arguments={"message_id": "html@example.invalid"})
    data = json.loads(html["content"][0]["text"])
    assert data["untrusted"] and data["status"] == "html_to_text"
    assert canary in data["body"] and "49,50 kr | 2031-04-30" in data["body"]
    assert "https:" not in data["body"] and "hidden-script" not in data["body"]
    print("Local proxy passed discovery, search, plain and HTML reads and denied read.")


def main(tunnel, server):
    with tempfile.TemporaryDirectory() as temp:
        base = Path(temp)
        home = base / "isolated"
        _, canary = create(home)
        metadata = base / "proxy.json"
        sock = base / "mcp.sock"
        env = {"HOME": str(home), "PATH": os.environ["PATH"]}
        cmd = [tunnel, "dev", "proxy", "--duration", "45s", "--mcp-command", server,
               "--listen-unix-socket", str(sock), "--url-file", str(metadata)]
        with subprocess.Popen(cmd, env=env, stdout=subprocess.DEVNULL,
                              stderr=subprocess.DEVNULL) as proxy:
            try:
                for _ in range(150):
                    if proxy.poll() is not None:
                        raise RuntimeError("Proxy startup failed")
                    if metadata.exists():
                        break
                    time.sleep(0.1)
                path = json.loads(metadata.read_text())["mcp_url_path"]
                with httpx.Client(transport=httpx.HTTPTransport(uds=str(sock)),
                                  base_url="http://localhost", timeout=12,
                                  headers={"Accept": "application/json, text/event-stream"}) as client:
                    check(client, path, canary)
            finally:
                proxy.terminate()


if __name__ == "__main__":
    main(*sys.argv[1:])

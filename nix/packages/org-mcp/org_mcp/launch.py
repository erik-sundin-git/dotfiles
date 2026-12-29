"""Start the authenticated tunnel with an explicit, clean environment."""
import os
from pathlib import Path
import re
import sys


def main():
    client, server, ca = sys.argv[1:]
    creds = Path(os.environ["CREDENTIALS_DIRECTORY"])
    identifier = (creds / "tunnel-id").read_text().strip()
    key = creds / "runtime-key"
    if not re.fullmatch("tunnel_[a-zA-Z0-9]+", identifier) or not key.stat().st_size:
        raise SystemExit("Missing or invalid tunnel credentials.")

    os.execve(client, [
        client, "run", "--control-plane.api-key", f"file:{key}",
        "--mcp.command", server,
        "--mcp.max-concurrent-requests", "1", "--mcp.stdio-send-initialized-notification",
        "--health.unix-socket", os.environ["RUNTIME_DIRECTORY"] + "/health.sock",
        "--admin-ui.enabled=false", "--tracing.enabled=false",
        "--log.format", "json", "--log.level", "warn", "--log.http-raw-unsafe=false",
    ], {"HOME": os.environ["HOME"], "CONTROL_PLANE_TUNNEL_ID": identifier,
        "SSL_CERT_FILE": ca})

"""Interactive provisioning, outside the server. No keys on the command line."""
import argparse
import getpass
import json
import os
from pathlib import Path
import re
import sys
import tempfile

base = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "org-mcp"


def save(name, value):
    with tempfile.NamedTemporaryFile(dir=base, delete=False) as out:
        out.write(value.encode())
    os.replace(out.name, base / name)


def secret(prompt):
    key = getpass.getpass(prompt)
    if not key.isascii() or not key.isprintable() or " " in key or not 12 <= len(key) <= 512:
        raise SystemExit("Invalid key.")
    return key


parser = argparse.ArgumentParser()
parser.add_argument("service", choices=["tunnel", "gitlab"])
args = parser.parse_args()
if not sys.stdin.isatty():
    raise SystemExit("Use a private terminal.")
os.umask(0o077)
base.mkdir(parents=True, exist_ok=True)
if args.service == "tunnel":
    identifier = input("Dedicated Org tunnel ID: ").strip()
    if not re.fullmatch(r"tunnel_[a-zA-Z0-9]+", identifier):
        raise SystemExit("Invalid ID.")
    key = secret("Restricted Org tunnel runtime key: ")
    save("tunnel-id", identifier)
    save("runtime-key", key)
else:
    project = int(input("Numeric private GitLab inbox project ID: "))
    author = int(input("Numeric GitLab user ID of the issue creator: "))
    if min(project, author) < 1:
        raise SystemExit("Invalid IDs.")
    token = secret("Dedicated GitLab inbox token: ")
    save("gitlab", json.dumps(dict(project=project, author=author, token=token)))

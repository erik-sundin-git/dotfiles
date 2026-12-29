"""Read-only, per-message authorization. Only this module invokes notmuch."""

import json
import os
import re
import selectors
import subprocess
import time
import tomllib
from dataclasses import dataclass
from pathlib import Path

from .plain import read_plain

MAX_RESULTS = 20
MAX_JSON = 512 * 1024
TIMEOUT = 8
MESSAGE_ID = re.compile(r"[A-Za-z0-9._%+@!#$&'=?^~{}|-]{1,240}")
NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9_.+-]{0,63}")


def terms(query):
    if query == "*":
        return "()"
    if not isinstance(query, str) or not re.fullmatch(r"[\w@.+ -]{1,160}", query):
        raise ValueError
    words = query.split()
    if not 1 <= len(words) <= 12 or not all(any(c.isalnum() for c in w) for w in words):
        raise ValueError
    # Nothing supplied by the caller is ever an operator, field name or macro.
    return "(and " + " ".join(f'"{w}"' for w in words) + ")"


def run_json(args, config, deadline):
    # A Linux anonymous config keeps user input off disk and out of ps/journald.
    with os.fdopen(os.memfd_create("mail-mcp"), "w+b") as f:
        f.write(config.encode())
        f.seek(0)
        cmd = ["notmuch", f"--config=/proc/self/fd/{f.fileno()}", *args,
               "--format=json", "--query=sexp", "--", "(MailMcpScope)"]
        with subprocess.Popen(
            cmd, pass_fds=(f.fileno(),), stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
            env={"PATH": os.environ["PATH"], "HOME": "/var/empty", "LC_ALL": "C.UTF-8"},
        ) as proc:
            try:
                data = bytearray()
                with selectors.DefaultSelector() as selector:
                    selector.register(proc.stdout, selectors.EVENT_READ)
                    while True:
                        remaining = deadline - time.monotonic()
                        if remaining <= 0 or not selector.select(remaining):
                            raise TimeoutError
                        block = os.read(proc.stdout.fileno(), 65536)
                        if not block:
                            break
                        data.extend(block)
                        if len(data) > MAX_JSON:
                            raise ValueError
                if proc.wait(timeout=deadline - time.monotonic()):
                    raise ValueError
            finally:
                if proc.poll() is None:
                    proc.kill()
    return json.loads(data)


@dataclass(frozen=True)
class Index:
    root: Path
    tags: frozenset[str]
    folders: frozenset[str]

    @classmethod
    def load(cls, path):
        with path.open("rb") as f:
            cfg = tomllib.load(f)
        if cfg.keys() - {"database", "allow_tags", "allow_folders"}:
            raise ValueError
        root = Path(cfg["database"])
        if not re.fullmatch(r"/[A-Za-z0-9_./+-]+", str(root)) or ".." in root.parts:
            raise ValueError
        tags = cfg.get("allow_tags", [])
        folders = cfg.get("allow_folders", [])
        if not all(isinstance(v, list) and len(v) <= 32 for v in (tags, folders)):
            raise ValueError
        if not all(NAME.fullmatch(t) for t in tags):
            raise ValueError
        if not all(len(p) <= 200 and all(NAME.fullmatch(s) for s in p.split("/"))
                   for p in folders):
            raise ValueError
        return cls(root, frozenset(tags), frozenset(folders))

    def _query(self, args, constraint, deadline):
        grants = [f'(tag "{t}")' for t in self.tags]
        grants.extend(f'(folder "{p}")' for p in self.folders)
        if not grants:
            return []
        query = (f"(and (or {' '.join(grants)}) (not (tag spam)) "
                 f"(not (tag deleted)) {constraint})")
        config = (f"[database]\npath={self.root}\n[search]\nexclude_tags=spam;deleted;\n"
                  f"[squery]\nMailMcpScope={query}\n")
        return run_json(args, config, deadline)

    def _messages(self, constraint, limit, deadline):
        rows = self._query(
            ["show", "--unthreaded", "--entire-thread=false", "--body=false",
             "--decrypt=false", "--exclude=true", f"--limit={limit}"],
            constraint, deadline,
        )
        for [[msg]] in rows:
            # Even a scoped notmuch match can have another copy in a private folder.
            if (msg["match"] is not True or msg["excluded"] is not False
                    or len(msg["filename"]) != 1 or not MESSAGE_ID.fullmatch(msg["id"])):
                continue
            tags = set(msg["tags"])
            path = Path(msg["filename"][0]).relative_to(self.root)
            if (".." in path.parts or path.parent.name not in {"cur", "new"}
                    or tags & {"spam", "deleted"}):
                continue
            if tags & self.tags or str(path.parent.parent) in self.folders:
                yield msg, path

    def search(self, query, limit=10):
        if type(limit) is not int or not 1 <= limit <= MAX_RESULTS:
            raise ValueError
        deadline = time.monotonic() + TIMEOUT
        results = []
        for msg, _ in self._messages(terms(query), limit, deadline):
            mid = msg["id"]
            threads = self._query(["search", "--output=threads", "--limit=1"],
                                  f'(id "{mid}")', deadline)
            if len(threads) != 1 or not re.fullmatch("[0-9a-f]{1,32}", threads[0]):
                continue
            h = msg["headers"]
            results.append({"message_id": mid, "thread_id": threads[0],
                            "date": h.get("Date", "")[:100], "sender": h.get("From", "")[:300],
                            "subject": h.get("Subject", "")[:500]})
        return {"messages": results}

    def read(self, message_id):
        if not MESSAGE_ID.fullmatch(message_id):
            raise ValueError
        deadline = time.monotonic() + TIMEOUT
        for msg, path in self._messages(f'(id "{message_id}")', 1, deadline):
            if msg["id"] != message_id:
                continue
            headers = {k: v[:1000] for k, v in msg["headers"].items()
                       if k in {"From", "To", "Cc", "Date", "Subject", "Reply-To"}}
            body = read_plain(self.root, path, message_id)
            return {"message_id": message_id, "headers": headers, **body}
        raise ValueError

"""Local maintenance only. Never imported by the MCP server."""
import argparse
import secrets
from pathlib import Path
import os

from org_mcp import storage
from org_mcp.org import Document, WORKFLOW, new_id, new_task


def initialize(tasks):
    lines = [WORKFLOW, ""]
    for state, title in tasks:
        lines.extend(new_task(new_id(), title, state))
    with storage.directory(create=True) as fd:
        try:
            storage.commit(fd, ("\n".join(lines) + "\n").encode())
        except FileExistsError:
            print("Already exists. No changes.")
            return
    print("Created new file.")


def prepare(write):
    with storage.directory() as fd:
        previous = storage.snapshot(fd)
        doc = Document(previous[1])
        old_tasks = [entry.data for entry in doc.tasks.values()]
        doc.prepare()
        payload = doc.encode()
        fresh = Document(payload)
        # Each original line must survive byte-for-byte, in order.
        original = previous[1].decode("utf-8-sig").splitlines()
        it = iter(fresh.lines)
        if not all(line in it for line in original):
            raise storage.Invalid("Original lines would change.")
        if len(fresh.tasks) != len(old_tasks):
            raise storage.Invalid("Task count changed.")
        for original, key in zip(old_tasks, fresh.tasks):
            expected = dict(original)
            if expected["id"].startswith("~"):
                expected["id"] = key
            if key.startswith("~") or fresh.tasks[key].data != expected:
                raise storage.Invalid("Unexpected task change.")
        count = sum(t["id"].startswith("~") for t in old_tasks)
        print(f"{len(old_tasks)} tasks, {count} missing IDs, {int(not doc.workflows)} missing workflow.")
        if write and payload != previous[1]:
            storage.commit(fd, payload, previous)
            if storage.snapshot(fd)[1] != payload:
                raise storage.Conflict()
            print("Applied and verified metadata.")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("command", choices=["demo", "check", "prepare"])
    cmd = parser.parse_args().command
    if cmd == "demo":
        home = Path.home() / ".local/share/org-mcp/demo"
        home.mkdir(mode=0o700, parents=True, exist_ok=True)
        os.environ["HOME"] = str(home)
        initialize([("TODO", "Test " + secrets.token_hex(6))])
    else:
        prepare(cmd == "prepare")


if __name__ == "__main__":
    main()

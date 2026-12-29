"""Line-delimited JSON-RPC over real OS pipes, using a fresh temporary HOME."""
import json
import os
from pathlib import Path
import select
import subprocess
import sys
import tempfile
import unittest


class Stdio(unittest.TestCase):
    def test_roundtrip(self):
        with tempfile.TemporaryDirectory() as home:
            path = Path(home) / "notes/todo/todo.org"
            path.parent.mkdir(parents=True)
            path.write_text("#+TODO: TODO WAITING | DONE\n* TODO Övning\nPrivate note\n")
            binary = os.environ.get("TEST_ORG_MCP")
            cmd = [binary] if binary else [sys.executable, "-m", "org_mcp.server"]
            with subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                  env={"HOME": home, "PYTHONNOUSERSITE":"1"}, bufsize=0) as proc:
                try:
                    self.check(proc, path)
                finally:
                    proc.terminate()

    def check(self, proc, path):
        def rpc(method, **params):
            request = dict(jsonrpc="2.0", method=method, params=params)
            if method != "notifications/initialized":
                request["id"] = 1
            proc.stdin.write(json.dumps(request).encode() + b"\n")
            if "id" in request:
                self.assertTrue(select.select([proc.stdout], [], [], 8)[0], "MCP timeout")
                raw = proc.stdout.readline()
                self.assertNotIn(b"Private note", raw)
                return json.loads(raw)["result"]

        def call(name, **args):
            reply = rpc("tools/call", name=name, arguments=args)
            self.assertFalse(reply.get("isError"), reply)
            return json.loads(reply["content"][0]["text"])

        rpc("initialize", protocolVersion="2025-06-18", capabilities={}, clientInfo={"name":"test","version":"1"})
        rpc("notifications/initialized")
        tools = rpc("tools/list")["tools"]
        self.assertEqual({t["name"] for t in tools}, {"list_tasks", "get_task", "add_task",
                                                     "update_task", "complete_task", "reopen_task"})
        self.assertEqual(call("list_tasks")["tasks"][0]["title"], "Övning")
        new = call("add_task", title="Köp bröd")
        key = new["task"]["id"]
        got = call("get_task", id=key)
        self.assertEqual(got, new)
        done = call("complete_task", id=key, revision=got["revision"])
        self.assertEqual(done["task"]["state"], "DONE")
        self.assertIn("* DONE Köp bröd", path.read_text())
        self.assertEqual(call("get_task", id=key)["task"], done["task"])
        for tool, args in [("list_tasks", {"file":"../secret"}), ("add_task", {"title":"x\n* TODO y"}),
                           ("complete_task", {"id":key, "revision":got["revision"]})]:
            self.assertTrue(rpc("tools/call", name=tool, arguments=args)["isError"])

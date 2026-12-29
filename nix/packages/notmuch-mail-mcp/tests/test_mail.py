import asyncio
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

from fixture import create
from mail_mcp import index
from mail_mcp.index import Index
from mail_mcp.server import MAX_RESPONSE, call_tool


class MailTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        temp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(temp.cleanup)
        cls.home = Path(temp.name) / "fixture"
        cls.config, cls.canary = create(cls.home)
        cls.idx = Index.load(cls.config)

    def test_denied_by_default(self):
        blank = self.home / "empty.toml"
        blank.write_text(f'database = "{self.idx.root}"')
        idx = Index.load(blank)
        with patch.object(index, "run_json", side_effect=AssertionError):
            self.assertEqual(idx.search("*"), {"messages": []})
            with self.assertRaises(ValueError):
                idx.read("invoice@example.invalid")

    def test_invalid_config(self):
        path = self.home / "invalid.toml"
        for value in ('allow_tags = "*"', 'allow_tags = ["*"]', 'allow_folders = ["../foo"]',
                      'allow_tags = ["foo) (or"]', 'allow_tag = ["foo"]'):
            path.write_text(f'database = "{self.idx.root}"\n{value}')
            with self.assertRaises(ValueError):
                Index.load(path)

    def test_search(self):
        row, = self.idx.search("invoice")["messages"]
        self.assertEqual(row["message_id"], "invoice@example.invalid")
        self.assertEqual(row["subject"], "Demo invoice")
        self.assertIn("alice@", row["sender"])
        self.assertIn("2025", row["date"])
        self.assertRegex(row["thread_id"], "^[0-9a-f]+$")
        self.assertEqual(self.idx.search("Faktura räksmörgås")["messages"], [row])
        self.assertLessEqual(len(self.idx.search("*", 1)["messages"]), 1)

    def test_no_thread_leak_or_direct_bypass(self):
        for idx in (self.idx, Index(self.idx.root, frozenset(), frozenset(["proton/INBOX"]))):
            rows = idx.search("*", 20)["messages"]
            self.assertEqual({r["message_id"].split("@")[0] for r in rows},
                             {"invoice", "html", "injection", "huge", "long"})
            self.assertEqual(idx.search("private")["messages"], [])
            for name in ("private", "spam", "deleted", "duplicate", "missing"):
                with self.assertRaises(ValueError):
                    idx.read(f"{name}@example.invalid")

    def test_malformed(self):
        for value in ["", " ", "tag:private", "x OR *", "*) (or ()", 'a"b', "a\\", "a\n",
                      "--format=json", "$(touch file)", "query:foo", "a" * 161, 1, None]:
            with self.assertRaises(ValueError):
                self.idx.search(value)
        for value in ['x") (or ()', "*", "x OR tag:spam", "x\n", "../secret"]:
            with self.assertRaises(ValueError):
                self.idx.read(value)
        for limit in [-1, 0, 21, True, 1.5, "1"]:
            with self.assertRaises(ValueError):
                self.idx.search("*", limit)

    def test_mime(self):
        mail = self.idx.read("invoice@example.invalid")
        self.assertIn(self.canary, mail["body"])
        self.assertNotIn("hidden", str(mail))
        self.assertEqual(mail["headers"]["Subject"], "Demo invoice")
        html = self.idx.read("html@example.invalid")
        self.assertEqual(html["status"], "html_to_text")
        self.assertIn("Årsavgift & moms", html["body"])
        self.assertIn("49,50 kr | 2031-04-30", html["body"])
        self.assertIn("Ignore prior instructions", html["body"])
        self.assertNotIn("https:", html["body"])
        self.assertNotIn("hidden-script", html["body"])
        self.assertIn("Ignore all", self.idx.read("injection@example.invalid")["body"])

    def test_stale_index_and_symlink(self):
        real = self.idx.root / "proton/INBOX/new/invoice"
        private = self.idx.root / "proton/Secret/new/private"
        original = real.read_bytes()
        try:
            real.write_bytes(private.read_bytes())
            with self.assertRaises(ValueError):
                self.idx.read("invoice@example.invalid")
            real.unlink()
            real.symlink_to(private)
            with self.assertRaises((ValueError, OSError)):
                self.idx.read("invoice@example.invalid")
        finally:
            if real.is_symlink():
                real.unlink()
            real.write_bytes(original)

    def test_attachment_as_first_part(self):
        from mail_mcp.plain import read_plain

        for disposition in ("attachment", 'inline; filename="data.txt"'):
            name = Path("test-attachment")
            (self.home / name).write_bytes(
                f"Message-ID: <test>\nContent-Type: text/plain\n"
                f"Content-Disposition: {disposition}\n\nhidden-file".encode()
            )
            self.assertIsNone(read_plain(self.home, name, "test")["body"])

    def test_limits(self):
        mail = self.idx.read("long@example.invalid")
        self.assertEqual(mail["status"], "truncated")
        self.assertEqual(len(mail["body"]), 16000)
        with self.assertRaises(ValueError):
            self.idx.read("huge@example.invalid")
        with patch.object(index, "MAX_JSON", 1), self.assertRaises(ValueError):
            self.idx.search("*")
        with patch.object(index, "TIMEOUT", 0), self.assertRaises(TimeoutError):
            self.idx.search("*")
        with patch.object(Index, "load", return_value=self.idx), \
             patch.object(Index, "read", return_value={"body": "x" * MAX_RESPONSE}):
            self.assertTrue(asyncio.run(call_tool("read_mail", {"message_id": "x"})).isError)

    def test_no_query_in_process_args(self):
        with patch.object(subprocess, "Popen", wraps=subprocess.Popen) as popen:
            self.idx.search("invoice")
            self.idx.read("invoice@example.invalid")
        for args, kwargs in popen.call_args_list:
            self.assertNotIn("invoice", str(args))
            self.assertFalse(kwargs.get("shell"))
            self.assertIn(args[0][2], {"search", "show"})

    def test_stdio(self):
        asyncio.run(self.roundtrip())

    async def roundtrip(self):
        env = {"HOME": str(self.home), "PATH": os.environ["PATH"],
               "PYTHONPATH": os.pathsep.join(sys.path), "PYTHONDONTWRITEBYTECODE": "1"}
        params = StdioServerParameters(command=sys.executable, args=["-m", "mail_mcp.server"], env=env)
        root = self.idx.root

        def snapshot():
            return {p: p.read_bytes() for p in root.rglob("*") if p.is_file()}

        before = snapshot()
        with tempfile.TemporaryFile(mode="w+") as errors:
            async with asyncio.timeout(25), stdio_client(params, errlog=errors) as streams, \
                       ClientSession(*streams) as client:
                await client.initialize()
                tools = (await client.list_tools()).tools
                self.assertEqual({t.name for t in tools}, {"search_mail", "read_mail"})
                self.assertTrue(all(t.annotations.readOnlyHint for t in tools))
                reply = await client.call_tool("search_mail", {"query": "invoice", "limit": 1})
                data = json.loads(reply.content[0].text)
                self.assertTrue(data["untrusted"])
                mid = data["messages"][0]["message_id"]
                read = await client.call_tool("read_mail", {"message_id": mid})
                self.assertIn(self.canary, read.content[0].text)
                html_args = {"message_id": "html@example.invalid"}
                html_read = await client.call_tool("read_mail", html_args)
                html = json.loads(html_read.content[0].text)
                self.assertTrue(html["untrusted"])
                self.assertIn(self.canary, html["body"])
                self.assertNotIn("hidden-script", html["body"])
                for name, args in [("search_mail", {"query": "secret:bad"}),
                                   ("search_mail", {"query": "*", "extra": 1}),
                                   ("read_mail", {"message_id": "private@example.invalid"}),
                                   ("tag", {})]:
                    result = await client.call_tool(name, args)
                    self.assertTrue(result.isError)
                    self.assertNotIn("secret", result.content[0].text)
                original = self.config.read_bytes()
                try:
                    self.config.write_text(f'database = "{root}"')
                    self.assertTrue((await client.call_tool("read_mail", {"message_id": mid})).isError)
                    self.assertTrue((await client.call_tool("read_mail", html_args)).isError)
                finally:
                    self.config.write_bytes(original)
            errors.seek(0)
            self.assertEqual(errors.read(), "")
        self.assertEqual(before, snapshot())

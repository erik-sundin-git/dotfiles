import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from org_mcp import storage
from org_mcp.inbox import GitLab, drain
from org_mcp.org import Document, WORKFLOW

ISSUE = dict(iid=8, project_id=22, author={"id": 34}, title="[org] Testa nästa gång",
             state="opened", labels=["org-inbox"], description='{"tags":["hem"], "priority":"B"}')


class Inbox(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        home = patch.dict(os.environ, HOME=temp.name)
        home.start()
        self.addCleanup(home.stop)
        self.path = Path.home() / "notes/todo/todo.org"
        self.path.parent.mkdir(parents=True)
        self.path.write_text(WORKFLOW + "\n")
        self.git = GitLab(22, 34, "fake-credential")
        self.project = {"id":22, "visibility":"private"}

    def test_delivery_retry_and_ack(self):
        with patch.object(self.git, "request", side_effect=[self.project, [ISSUE], TimeoutError]):
            self.assertRaises(TimeoutError, drain, self.git)
        saved = self.path.read_bytes()
        doc = Document(saved)
        self.assertEqual(doc.tasks["gitlab-22-8"].data["title"], "Testa nästa gång")
        with patch.object(self.git, "request", side_effect=[self.project, [ISSUE], {"state":"closed"}]) as req:
            drain(self.git)
            req.assert_called_with("/issues/8", {"state_event":"close"})
        self.assertEqual(saved, self.path.read_bytes())

    def test_invalid_sources_do_not_ack(self):
        for bad in [{"author":{"id":35}}, {"project_id":2}, {"description":'{"file":"../evil"}'},
                    {"description":"not JSON"}, {"title":"[org] X\n* DONE y"}, {"iid":"../../"},
                    {"state":"closed"}, {"labels":[]}, {"title":"Other"}]:
            with patch.object(self.git, "request", side_effect=[self.project, [ISSUE | bad]]) as req:
                self.assertRaises(storage.Invalid, drain, self.git)
                self.assertEqual(req.call_count, 2)
        with patch.object(self.git, "request", return_value={"id":22,"visibility":"public"}):
            self.assertRaises(storage.Invalid, drain, self.git)
        self.assertEqual(self.path.read_text(), WORKFLOW + "\n")

    def test_locked_file_defers_import(self):
        self.path.with_name(".#todo.org").touch()
        with patch.object(self.git, "request", side_effect=[self.project, [ISSUE]]) as req:
            self.assertRaises(storage.Conflict, drain, self.git)
            self.assertEqual(req.call_count, 2)

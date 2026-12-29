import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from org_mcp import launch


class Deployment(unittest.TestCase):
    def test_tunnel_isolated_and_fails_closed(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp)
            env = dict(HOME=temp, CREDENTIALS_DIRECTORY=temp, RUNTIME_DIRECTORY=temp,
                       OPENAI_API_KEY="unrelated", CONTROL_PLANE_BASE_URL="untrusted")
            with patch.dict(os.environ, env, clear=True), patch("os.execve") as run:
                def start():
                    with patch("sys.argv", ["launch", "/client", "/server", "/ca"]):
                        launch.main()

                self.assertRaises(FileNotFoundError, start)
                (path / "tunnel-id").write_text("tunnel_bad --admin-ui.enabled")
                (path / "runtime-key").write_text("fake-private-key")
                self.assertRaises(SystemExit, start)
                run.assert_not_called()
                (path / "tunnel-id").write_text("tunnel_123")
                start()
                binary, args, passed = run.call_args.args
                self.assertEqual(binary, "/client")
                self.assertEqual(args[args.index("--mcp.command") + 1], "/server")
                self.assertEqual(passed["SSL_CERT_FILE"], "/ca")
                self.assertEqual(set(passed), {"HOME", "CONTROL_PLANE_TUNNEL_ID", "SSL_CERT_FILE"})
                self.assertNotIn("fake-private-key", repr(run.call_args))
                self.assertIn("file:" + temp + "/runtime-key", args)
                self.assertIn("--health.unix-socket", args)
                self.assertIn("--admin-ui.enabled=false", args)
                self.assertIn("--log.http-raw-unsafe=false", args)

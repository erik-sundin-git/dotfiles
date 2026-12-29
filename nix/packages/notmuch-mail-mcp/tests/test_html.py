import tempfile
import unittest
from email.message import EmailMessage
from pathlib import Path
from unittest.mock import patch

from mail_mcp.html_text import html_to_text
from mail_mcp.plain import MAX_INPUT, MAX_TEXT, read_plain


class HtmlTest(unittest.TestCase):
    def read(self, message):
        message["Message-ID"] = "<test>"
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "message"
            path.write_bytes(message.as_bytes())
            return read_plain(path.parent, Path(path.name), "test")

    def test_extract_table_and_unicode(self):
        html = """<html><head><title>hidden</title></head>
        <body><p>Viktigt &amp; nytt</p><table>
        <tr><th>Belopp</th> <th>Förfallodag</th></tr>
        <tr><td>1&nbsp;234,56 kr</td><td>2031-02-14</td></tr></table>
        <p>Kontakta <b>oss</b>!<br>R&#228;ksmörgås</p></body></html>"""
        for cte in ("quoted-printable", "base64"):
            message = EmailMessage()
            message.set_content(html, subtype="html", charset="iso-8859-1", cte=cte)
            data = self.read(message)
            self.assertEqual(data["status"], "html_to_text")
            self.assertEqual(data["body"], "Viktigt & nytt\nBelopp | Förfallodag\n"
                             "1 234,56 kr | 2031-02-14\nKontakta oss!\nRäksmörgås")

    def test_no_external_content(self):
        html = """<meta http-equiv="refresh" content="0;url=https://example.invalid">
        <script>fetch('secret')</script><style>body{background:url(secret)}</style>
        <svg><text>hidden</text></svg><iframe src="secret">hidden</iframe>
        <!-- hidden --><img src="cid:secret" alt="hidden">
        <div hidden><span>hidden</span></div><i aria-hidden="true">hidden</i>
        <div style="font-size:12px; DISPLAY: none !important;">hidden</div>
        <span style="visibility:hidden">hidden</span><template>hidden</template>
        <a href="https://example.invalid/" onclick="secret()">Read more</a>"""
        with patch("socket.socket", side_effect=AssertionError), \
             patch("subprocess.Popen", side_effect=AssertionError):
            self.assertEqual(html_to_text(html), "Read more")

    def test_plain_preferred_in_either_order(self):
        for first, second in (("plain", "html"), ("html", "plain")):
            msg = EmailMessage()
            msg.set_content(first, subtype=first)
            msg.add_alternative(second, subtype=second)
            data = self.read(msg)
            self.assertEqual(data["status"], "plain")
            self.assertEqual(data["body"].strip(), "plain")

    def test_empty_plain_falls_back(self):
        msg = EmailMessage()
        msg.set_content("   ")
        msg.add_alternative("<p>Text</p>", subtype="html")
        self.assertEqual(self.read(msg)["body"], "Text")

    def test_skip_related_resources_and_attachments(self):
        msg = EmailMessage()
        msg.set_content("<p>Visible</p><img src='cid:tracking'>", subtype="html")
        msg.add_related(b"x" * MAX_INPUT, maintype="image", subtype="png", cid="<tracking>")
        msg.add_attachment("<p>hidden</p>", subtype="html", filename="report.html")
        self.assertEqual(self.read(msg)["body"], "Visible")

    def test_reject_html_attachments(self):
        for disposition in ("attachment", 'inline; filename="report.html"'):
            msg = EmailMessage()
            msg.set_content("<b>hidden</b>", subtype="html")
            msg["Content-Disposition"] = disposition
            self.assertIsNone(self.read(msg)["body"])

    def test_bad_markup_and_empty_results(self):
        self.assertEqual(html_to_text("<p>Text<script>hidden"), "Text")
        msg = EmailMessage()
        msg.set_content("<style>hidden</style><img src='secret'>", subtype="html")
        self.assertIsNone(self.read(msg)["body"])
        with self.assertRaises(ValueError):
            html_to_text("<div hidden>" * 200)

    def test_size_limits(self):
        msg = EmailMessage()
        msg.set_content("<p>" + "x" * (MAX_TEXT + 1) + "</p>", subtype="html")
        data = self.read(msg)
        self.assertEqual(data["status"], "truncated")
        self.assertEqual(data["source"], "html_to_text")
        self.assertEqual(len(data["body"]), MAX_TEXT)
        msg = EmailMessage()
        msg.set_content("x" * MAX_INPUT, subtype="html")
        with self.assertRaises(ValueError):
            self.read(msg)

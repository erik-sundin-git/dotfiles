"""Extract untrusted text with a tokenizer. No browser, URL handling or CSS engine."""

import re
from html.parser import HTMLParser

SKIP = {
    "head", "title", "script", "style", "noscript", "template", "iframe",
    "object", "svg", "math", "canvas", "audio", "video", "select", "textarea",
}
VOID = {
    "area", "base", "br", "col", "embed", "hr", "img", "input", "link",
    "meta", "param", "source", "track", "wbr",
}
BLOCK = {
    "address", "article", "aside", "blockquote", "div", "footer", "header",
    "h1", "h2", "h3", "h4", "h5", "h6", "li", "main", "ol", "p", "pre",
    "section", "table", "tr", "ul",
}
HIDDEN_STYLE = re.compile(
    r"(?:^|;)\s*(?:display\s*:\s*none|visibility\s*:\s*(?:hidden|collapse)"
    r"|mso-hide\s*:\s*all|opacity\s*:\s*0(?:\.0+)?)(?:\s*!important)?\s*(?:;|$)",
    re.I,
)


def hidden(attrs):
    for name, value in attrs:
        value = value or ""
        if name == "hidden" or (name == "aria-hidden" and value.strip().lower() == "true"):
            return True
        if name == "style" and HIDDEN_STYLE.search(value):
            return True
    return False


class _Text(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.parts = []
        self.skipped = []
        self.separator = ""

    def handle_starttag(self, tag, attrs):
        if tag in VOID:
            if not self.skipped and tag in {"br", "hr"}:
                self.separator = "\n"
            return
        if self.skipped or tag in SKIP or hidden(attrs):
            if len(self.skipped) >= 128:
                raise ValueError
            self.skipped.append(tag)
        elif tag in BLOCK:
            self.separator = "\n"
        elif tag in {"td", "th"} and self.separator != "\n":
            self.separator = " | "

    def handle_endtag(self, tag):
        if self.skipped:
            # Tolerate omitted end tags within a skipped subtree.
            for i in range(len(self.skipped) - 1, -1, -1):
                if self.skipped[i] == tag:
                    del self.skipped[i:]
                    break
        elif tag in BLOCK:
            self.separator = "\n"

    def handle_data(self, data):
        if self.skipped or not data:
            return
        text = " ".join(data.split())
        if self.parts and not self.separator and data[0].isspace():
            self.separator = " "
        if text:
            if self.parts:
                self.parts.append(self.separator)
            self.parts.append(text)
            self.separator = " " if data[-1].isspace() else ""


def html_to_text(source):
    parser = _Text()
    parser.feed(source)
    parser.close()
    return "".join(parser.parts)

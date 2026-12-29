"""Read only the leading inline MIME body. Never walk into attachments."""

import os
import stat
from email import policy
from email.parser import BytesHeaderParser, BytesParser

from .html_text import html_to_text

MAX_INPUT = 256 * 1024
MAX_TEXT = 16000
NO_TEXT = {"body": None, "status": "no_supported_plain_text"}


def open_message(root, relative):
    # Anchor every lookup to the Maildir, rejecting links and special files.
    if relative.is_absolute() or ".." in relative.parts:
        raise ValueError
    flags = os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK
    directory = os.open(root, flags | os.O_DIRECTORY)
    try:
        for component in relative.parts[:-1]:
            child = os.open(component, flags | os.O_DIRECTORY, dir_fd=directory)
            os.close(directory)
            directory = child
        fd = os.open(relative.name, flags, dir_fd=directory)
    finally:
        os.close(directory)
    if not stat.S_ISREG(os.fstat(fd).st_mode):
        os.close(fd)
        raise ValueError
    return os.fdopen(fd, "rb")


def read_plain(root, relative, mid):
    with open_message(root, relative) as source:
        def line():
            data = source.readline(MAX_INPUT - source.tell() + 1)
            if source.tell() > MAX_INPUT:
                raise ValueError
            return data

        boundaries = set()
        alternative = None
        fallback = None
        # Probe siblings only for direct multipart/alternative text parts.
        # Mixed, related and signed containers expose only their first child.
        for _ in range(16):
            raw = bytearray()
            while (chunk := line()) not in (b"\n", b"\r\n"):
                if not chunk or len(raw) + len(chunk) > 32768:
                    raise ValueError
                raw.extend(chunk)
            raw.extend(chunk)
            part = BytesHeaderParser(policy=policy.default).parsebytes(bytes(raw))
            if not boundaries and part.get_all("Message-ID", []) != [f"<{mid}>"]:
                raise ValueError
            if (part.defects or any(len(part.get_all(k, [])) > 1 for k in
                                    ("Content-Type", "Content-Disposition", "Content-Transfer-Encoding"))
                    or part.get_content_disposition() not in (None, "inline")
                    or part.get_filename() is not None):
                return NO_TEXT
            mime = part.get_content_type()
            if mime in {"text/plain", "text/html"}:
                if part.get("Content-Transfer-Encoding", "7bit").lower() not in {
                    "7bit", "8bit", "quoted-printable", "base64"
                }:
                    return NO_TEXT
                while chunk := line():
                    if chunk.rstrip() in boundaries:
                        break
                    raw.extend(chunk)
                leaf = BytesParser(policy=policy.default).parsebytes(bytes(raw))
                text = leaf.get_content(errors="replace")
                if leaf.defects or not isinstance(text, str):
                    return NO_TEXT
                if text.strip():
                    if mime == "text/plain":
                        return result(text, "plain")
                    if fallback is None:
                        fallback = text
                if alternative and chunk.rstrip() == alternative:
                    continue
                break
            if mime not in {"multipart/mixed", "multipart/alternative",
                            "multipart/related", "multipart/signed"}:
                return NO_TEXT
            if len(boundaries) >= 10 or not part.get_boundary():
                return NO_TEXT
            marker = b"--" + part.get_boundary().encode("ascii")
            if marker in boundaries or marker + b"--" in boundaries:
                return NO_TEXT
            alternative = marker if mime == "multipart/alternative" else None
            while chunk := line():
                if chunk.rstrip() == marker:
                    break
                if chunk.rstrip() in boundaries or chunk.rstrip() == marker + b"--":
                    return NO_TEXT
            else:
                return NO_TEXT
            boundaries.update((marker, marker + b"--"))
    if fallback:
        text = html_to_text(fallback)
        if text:
            return result(text, "html_to_text")
    return NO_TEXT


def result(text, source):
    return {"body": text[:MAX_TEXT], "source": source,
            "status": "truncated" if len(text) > MAX_TEXT else source}

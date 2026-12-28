"""Command line access to the Bokio Company API (https://docs.bokio.se).

Reads are free to run. The only write is `upload`, which shows what it would
send and does nothing without --yes. Credentials are in gnome-keyring:
  secret-tool store --label="Bokio token" service bokio key token
  secret-tool store --label="Bokio companyId" service bokio key company-id
"""

import argparse
import json
import mimetypes
import re
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request
import uuid
from pathlib import Path

API = "https://api.bokio.se/v1/companies"
UUID = re.compile(r"[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}", re.I)
UPLOAD_TYPES = ("application/pdf", "image/jpeg", "image/png")


class NoRedirect(urllib.request.HTTPRedirectHandler):
    """A redirect would carry the token along to another address."""

    def redirect_request(self, *_args):
        return None


OPENER = urllib.request.build_opener(NoRedirect)


def secret(key):
    out = subprocess.run(
        ["secret-tool", "lookup", "service", "bokio", "key", key],
        capture_output=True,
        text=True,
    )
    return out.stdout.strip()


def credentials():
    """Check the format first, so a mistyped password is never sent."""
    token, company = secret("token"), secret("company-id")
    if len(token) < 100 or not token.isascii() or any(c.isspace() for c in token):
        sys.exit("bokio: no valid token in the keyring (service bokio, key token)")
    if not UUID.fullmatch(company):
        sys.exit("bokio: no valid company id in the keyring (key company-id)")
    return token, company


def request(path, params=None, data=None, content_type=None):
    token, company = credentials()
    url = f"{API}/{company}/{path.strip('/')}"
    if params:
        url += "?" + urllib.parse.urlencode(params)
    headers = {
        "Authorization": f"Bearer {token}",
        "Accept": "application/json",
        "User-Agent": "bokio-cli",
    }
    if content_type:
        headers["Content-Type"] = content_type
    try:
        with OPENER.open(
            urllib.request.Request(url, data=data, headers=headers), timeout=30
        ) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        sys.exit(f"bokio: HTTP {e.code} for {path}: {e.read().decode()[:500]}")
    except (urllib.error.URLError, TimeoutError) as e:
        sys.exit(f"bokio: {path}: {e}")


def pages(path, params=None):
    page = 1
    while True:
        r = request(path, {**(params or {}), "page": page, "pageSize": 100})
        yield from r["items"]
        if page >= r["totalPages"]:
            return
        page += 1


def show(rows, as_json, line):
    if as_json:
        json.dump(rows, sys.stdout, indent=2, ensure_ascii=False)
        print()
        return
    for row in rows:
        print(line(row))
    print(f"({len(rows)} rows)", file=sys.stderr)


def cmd_get(a):
    params = dict(p.split("=", 1) for p in a.params)
    json.dump(request(a.path, params), sys.stdout, indent=2, ensure_ascii=False)
    print()


def cmd_entries(a):
    rows = list(pages("journal-entries", {"query": a.query} if a.query else None))
    if a.since:
        rows = [e for e in rows if e["date"] >= a.since]
    if a.until:
        rows = [e for e in rows if e["date"] <= a.until]
    if a.account:
        rows = [e for e in rows if any(i["account"] == a.account for i in e["items"])]
    if a.amount:
        rows = [
            e
            for e in rows
            if any(abs(i["debit"] + i["credit"] - a.amount) < 0.005 for i in e["items"])
        ]
    rows.sort(key=lambda e: e["date"])

    def line(e):
        reversed_ = " [reversed]" if e["reversedByJournalEntryId"] else ""
        head = f"{e['date']} {e['journalEntryNumber']} {e['title']}{reversed_}"
        items = [
            f"    {i['account']}  debit {i['debit']:>10.2f}  credit {i['credit']:>10.2f}"
            for i in e["items"]
        ]
        return "\n".join([head, *items])

    show(rows, a.json, line)


def cmd_accounts(a):
    rows = request("chart-of-accounts")
    needle = a.filter.lower()
    rows = [r for r in rows if needle in f"{r['account']} {r['name']}".lower()]
    show(rows, a.json, lambda r: f"{r['account']} {r['name']}")


def cmd_invoices(a):
    rows = [i for i in pages("invoices") if not a.status or i["status"] == a.status]
    rows.sort(key=lambda i: i["invoiceDate"] or "")

    def line(i):
        customer = (i["customerRef"] or {}).get("name", "-")
        return (
            f"{i['invoiceDate']} no {i['invoiceNumber'] or '-'} {customer}: "
            f"{i['totalAmount']:.2f} {i['currency']}, paid {i['paidAmount']:.2f}, "
            f"due {i['dueDate']}, {i['status']}"
        )

    show(rows, a.json, line)


def cmd_uploads(a):
    rows = [u for u in pages("uploads") if not (a.unlinked and u["journalEntryId"])]
    show(
        rows,
        a.json,
        lambda u: f"{u['id']} {u['contentType']} "
        f"{'linked' if u['journalEntryId'] else 'UNLINKED'} {u['description'] or '-'}",
    )


def cmd_upload(a):
    kind = mimetypes.guess_type(a.file.name)[0]
    if kind not in UPLOAD_TYPES:
        sys.exit("bokio: only pdf, jpg and png files can be uploaded")
    content = a.file.read_bytes()
    if a.entry and not UUID.fullmatch(a.entry):
        sys.exit("bokio: --entry takes the journal entry's id, not its number")
    fields = {"description": a.description or a.file.name}
    if a.entry:
        fields["journalEntryId"] = a.entry
    print(f"{a.file} ({len(content)} bytes, {kind}) {fields}")
    if not a.yes:
        print("Dry run, nothing sent. Add --yes to upload.")
        return
    boundary = uuid.uuid4().hex
    body = b""
    for name, value in fields.items():
        body += (
            f"--{boundary}\r\nContent-Disposition: form-data; "
            f'name="{name}"\r\n\r\n{value}\r\n'
        ).encode()
    filename = re.sub(r'["\r\n\\]', "_", a.file.name)
    body += (
        f'--{boundary}\r\nContent-Disposition: form-data; name="file"; '
        f'filename="{filename}"\r\nContent-Type: {kind}\r\n\r\n'
    ).encode()
    body += content + f"\r\n--{boundary}--\r\n".encode()
    r = request(
        "uploads", data=body, content_type=f"multipart/form-data; boundary={boundary}"
    )
    print(f"Uploaded: {r['id']}")


def main():
    p = argparse.ArgumentParser(prog="bokio", description=__doc__.split("\n")[0])
    sub = p.add_subparsers(required=True, metavar="command")

    def command(name, func, help_, listing=True):
        s = sub.add_parser(name, help=help_)
        s.set_defaults(func=func)
        if listing:
            s.add_argument("--json", action="store_true", help="full JSON output")
        return s

    s = command("get", cmd_get, "GET any company endpoint, as JSON", listing=False)
    s.add_argument("path", help="e.g. fiscal-years, customers, invoices/<id>")
    s.add_argument("params", nargs="*", metavar="key=value")

    s = command("entries", cmd_entries, "journal entries (verifikat)")
    s.add_argument("--query", help="Bokio filter, e.g. 'title~hyrbil'")
    s.add_argument("--since", metavar="YYYY-MM-DD")
    s.add_argument("--until", metavar="YYYY-MM-DD")
    s.add_argument("--account", type=int)
    s.add_argument("--amount", type=float, help="an exact amount on any row")

    s = command("accounts", cmd_accounts, "chart of accounts")
    s.add_argument("filter", nargs="?", default="", help="part of the number or name")

    s = command("invoices", cmd_invoices, "customer invoices")
    s.add_argument("--status", help="e.g. draft")

    s = command("uploads", cmd_uploads, "uploaded receipts")
    s.add_argument("--unlinked", action="store_true", help="not on a journal entry")

    s = command("upload", cmd_upload, "upload a receipt (needs --yes)", listing=False)
    s.add_argument("file", type=Path)
    s.add_argument("--description")
    s.add_argument("--entry", metavar="ID", help="journal entry id to attach it to")
    s.add_argument("--yes", action="store_true", help="really upload")

    a = p.parse_args()
    a.func(a)


if __name__ == "__main__":
    main()

"""Optional timer job, separate from the MCP process. Only GitLab.com Issues."""
import http.client
import json
import os
from pathlib import Path
import re
import sys

from . import storage
from .org import Document
from .tools import FIELDS, Invalid, validate

LABEL = "org-inbox"


def number(value):
    if type(value) is not int or not 0 < value < 2**63:
        raise Invalid("Invalid GitLab identifier.")
    return value


class GitLab:
    def __init__(self, project, author, token):
        self.project = number(project)
        self.author = number(author)
        self.base = f"/api/v4/projects/{self.project}"
        if not re.fullmatch(r"[a-zA-Z0-9._~-]{12,512}", token):
            raise Invalid("Invalid credential.")
        self.token = token

    def request(self, suffix, body=None):
        # No proxy, redirects, links from a response, or caller-selected host.
        client = http.client.HTTPSConnection("gitlab.com", timeout=12)
        try:
            client.request("GET" if body is None else "PUT", self.base + suffix,
                           body=None if body is None else json.dumps(body),
                           headers={"PRIVATE-TOKEN": self.token, "Content-Type": "application/json"})
            response = client.getresponse()
            if response.status != 200:
                raise Invalid("GitLab request failed.")
            raw = response.read(2_000_001)
            if len(raw) > 2_000_000:
                raise Invalid("GitLab response too large.")
            return json.loads(raw)
        finally:
            client.close()

    def pending(self):
        project = self.request("")
        if project.get("id") != self.project or project.get("visibility") != "private":
            raise Invalid("Private project required.")
        return self.request(f"/issues?scope=all&state=opened&author_id={self.author}&labels={LABEL}"
                            "&order_by=created_at&sort=asc&per_page=20")

    def acknowledge(self, iid):
        issue = self.request(f"/issues/{number(iid)}", {"state_event": "close"})
        if issue.get("state") != "closed":
            raise Invalid("Issue not closed.")


def deliver(identifier, fields):
    validate("add_task", fields)
    with storage.directory() as fd:
        before = storage.snapshot(fd)
        doc = Document(before[1])
        if identifier in doc.tasks:
            return  # Idempotent after crash or failed acknowledgement.
        doc.append(fields, identifier)
        data = doc.encode()
        fresh = Document(data)
        if identifier not in fresh.tasks or any(fresh.tasks[identifier].data[k] != v for k, v in fields.items()):
            raise Invalid("Ambiguous task.")
        storage.commit(fd, data, before)
        if storage.snapshot(fd)[1] != data:
            raise storage.Conflict()


def drain(client):
    failed = False
    for issue in client.pending():
        try:
            iid = number(issue["iid"])
            if (issue["project_id"] != client.project or issue["author"]["id"] != client.author
                    or issue["state"] != "opened" or LABEL not in issue["labels"]
                    or not issue["title"].startswith("[org] ")):
                raise Invalid("Wrong source.")
            extra = json.loads(issue["description"] or "{}")
            if not isinstance(extra, dict) or extra.keys() - (FIELDS.keys() - {"title"}):
                raise Invalid("Invalid task metadata.")
            fields = {"title": issue["title"][6:], **extra}
            deliver(f"gitlab-{client.project}-{iid}", fields)
        except storage.Conflict:
            raise
        except (Invalid, ValueError, TypeError, KeyError, AttributeError):
            failed = True
            continue
        client.acknowledge(iid)
    if failed:
        raise Invalid("Review malformed inbox entries locally.")


def main():
    try:
        config = json.loads((Path(os.environ["CREDENTIALS_DIRECTORY"]) / "gitlab").read_bytes())
        drain(GitLab(**config))
    except Exception:
        sys.exit("GitLab inbox incomplete. Check credentials, issue format, connectivity and file locks.")


if __name__ == "__main__":
    main()

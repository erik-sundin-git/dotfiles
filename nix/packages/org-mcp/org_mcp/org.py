"""Small line editor for an explicit subset of Org. Never render or execute content."""
import datetime
import re
import uuid
from dataclasses import dataclass

from .storage import Invalid, revision

WORKFLOW = "#+TODO: TODO WAITING | DONE"
ID = r"[A-Za-z0-9][A-Za-z0-9_.@+-]{0,127}"
TAG = r"[\w@#%]+"
TAGS = re.compile(r"(?<![ \t])([ \t]+)(:" + TAG + r"(?::" + TAG + r")*:)[ \t]*$")
HEAD = re.compile(r"^(\*+[ \t]+)(TODO|WAITING|DONE)([ \t]+|$)(?:\[#([A-Z0-9])\]([ \t]+|$))?(.*)$")
PLAN = re.compile(r"(SCHEDULED|DEADLINE|CLOSED):[ \t]*(<[^<>]+>|\[[^\[\]]+\])")
PLANNING = re.compile(r"^[ \t]*(?:SCHEDULED|DEADLINE|CLOSED):")
BLOCK = re.compile(r"^[ \t]*#\+begin_(\S+)", re.I)
DRAWER = re.compile(r"[ \t]*:PROPERTIES:[ \t]*$", re.I)


def day(value):
    if not re.fullmatch(r"[0-9]{4}-[0-9]{2}-[0-9]{2}", value):
        raise Invalid("Use YYYY-MM-DD.")
    try:
        return datetime.date.fromisoformat(value)
    except ValueError:
        raise Invalid("Invalid calendar date.") from None


def timestamp(value):
    weekday = "Mon Tue Wed Thu Fri Sat Sun".split()[day(value).weekday()]
    return f"<{value} {weekday}>"


def new_id():
    return str(uuid.uuid4())


def drawer(identifier):
    return [":PROPERTIES:", ":ID: " + identifier, ":END:"]


def tags_text(tags):
    return " :" + ":".join(tags) + ":" if tags else ""


def new_task(identifier, title, state="TODO", tags=(), priority=None, **dates):
    cookie = f"[#{priority}] " if priority else ""
    lines = [f"* {state} {cookie}{title}{tags_text(tags)}"]
    plan = [k.upper() + ": " + timestamp(dates[k]) for k in ("scheduled", "deadline") if dates.get(k)]
    if plan:
        lines.append(" ".join(plan))
    return lines + drawer(identifier)


def planning(line):
    fields = {}
    end = 0
    for m in PLAN.finditer(line):
        key = m[1].lower()
        if line[end:m.start()].strip() or key in fields:
            raise Invalid("Ambiguous planning line.")
        if key != "closed":
            if not re.fullmatch(r"<[0-9]{4}-[0-9]{2}-[0-9]{2}(?:[ \t][^<>]*)?>", m[2]):
                raise Invalid("Unsupported planning timestamp.")
            day(m[2][1:11])
        fields[key] = m
        end = m.end()
    if line[end:].strip():
        raise Invalid("Unsupported planning line.")
    return fields


def edit_plan(line, changes):
    fields = planning(line)
    for key, match in reversed(list(fields.items())):
        if key not in changes:
            continue
        value = changes[key]
        if value == match[2][1:11]:
            continue
        # Do not silently drop times, repeaters or warning intervals.
        if not re.fullmatch(r"<[0-9-]+(?:[ \t]+[^\d+> \t-]+)?>", match[2]):
            raise Invalid("Edit timed or repeating dates in Emacs.")
        if value:
            line = line[:match.start(2)] + timestamp(value) + line[match.end(2):]
        else:
            line = line[:match.start()] + line[match.end():]
    for key in ("scheduled", "deadline"):
        if key not in fields and changes.get(key):
            line = line.rstrip() + (" " if line.strip() else "") + key.upper() + ": " + timestamp(changes[key])
    return line if line.strip() else ""


@dataclass
class Entry:
    index: int
    props: int
    has_drawer: bool
    head: re.Match
    suffix: re.Match | None
    data: dict

    def assign(self, lines):
        if not self.data["id"].startswith("~"):
            return self.data["id"]
        identifier = new_id()
        if self.has_drawer:
            indent = re.match(r"[ \t]*", lines[self.props])[0]
            lines.insert(self.props + 1, indent + ":ID: " + identifier)
        else:
            lines[self.props:self.props] = drawer(identifier)
        return identifier

    def edit(self, lines, changes):
        identifier = self.assign(lines)
        if {"scheduled", "deadline"} & changes.keys():
            i = self.index + 1
            old = lines[i] if self.props > i else ""
            plan = edit_plan(old, changes)
            lines[i:self.props] = [plan] if plan else []
        h = self.head
        line = h[0]
        if "tags" in changes:
            cut = self.suffix.start() if self.suffix else len(line.rstrip())
            line = line[:cut] + tags_text(changes["tags"])
        if "title" in changes:
            line = line[:h.start(6)] + changes["title"] + line[h.start(6) + len(self.data["title"]):]
        if "priority" in changes:
            p = changes["priority"]
            line = line[:h.end(3)] + (f"[#{p}] " if p else "") + line[h.start(6):]
        if "state" in changes:
            line = line[:h.start(2)] + changes["state"] + line[h.end(2):]
        lines[self.index] = line
        return identifier


class Document:
    def __init__(self, data):
        text = data.decode("utf-8-sig")
        self.bom = data.startswith(b"\xef\xbb\xbf")
        self.nl = "\r\n" if "\r\n" in text else "\n"
        if "\r" in text.replace(self.nl, "") or "\n" in text.replace(self.nl, "") or "\0" in text:
            raise Invalid("Mixed line endings or binary file.")
        self.lines = text.split(self.nl) if text else []
        self.trailing = bool(text) and self.lines[-1] == ""
        if self.trailing:
            self.lines.pop()
        self.rev = revision(data)
        self.tasks = {}
        self.workflows = []
        self.footer = len(self.lines)
        ids = set()
        block = None
        commented = None
        for i, line in enumerate(self.lines):
            if block:
                if line.strip().lower() == "#+end_" + block:
                    block = None
                continue
            if m := BLOCK.match(line):
                block = m[1].lower()
                continue
            if re.search(r"(?i)\blocal variables:[ \t]*$", line):
                self.footer = min(self.footer, i)
            if re.match(r"(?i)^[ \t]*#\+(?:SEQ_|TYP_)?TODO:", line):
                self.workflows.append(line.split(":", 1)[1])
            if re.match(r"(?i)^[ \t]*:ID:", line):
                identifier = line.split(":", 2)[2].strip()
                if identifier in ids or not re.fullmatch(ID, identifier):
                    raise Invalid("Invalid or duplicate Org ID.")
                ids.add(identifier)
            if not (stars := re.match(r"^(\*+)[ \t]+", line)):
                continue
            if commented and len(stars[1]) > commented:
                continue
            commented = None
            if re.match(r"(?:[A-Z]+[ \t]+)?COMMENT(?:[ \t]|$)", line[stars.end():]):
                commented = len(stars[1])
                continue
            if len(line) > 16384:
                raise Invalid("Org heading too long.")
            if head := HEAD.fullmatch(line):
                entry = self.entry(i, head)
                self.tasks[entry.data["id"]] = entry
        if block:
            raise Invalid("Unclosed Org block.")

    def entry(self, i, head):
        suffix = TAGS.search(head[0])
        title = head[0][head.start(6):suffix.start() if suffix else None].rstrip(" \t")
        props = i + 1
        plan = {}
        if props < len(self.lines) and PLANNING.match(self.lines[props]):
            plan = planning(self.lines[props])
            props += 1
        has_drawer = props < len(self.lines) and bool(DRAWER.fullmatch(self.lines[props]))
        identifier = None
        if has_drawer:
            for j in range(props + 1, len(self.lines)):
                line = self.lines[j].strip()
                if line.upper() == ":END:":
                    break
                if not re.fullmatch(r":[^:\s]+:(?:[ \t].*)?", line):
                    raise Invalid("Malformed property drawer.")
                if line.upper().startswith(":ID:"):
                    if identifier is not None:
                        raise Invalid("Multiple IDs on a task.")
                    identifier = line[4:].strip()
            else:
                raise Invalid("Unclosed property drawer.")
        if identifier is None:
            identifier = f"~{i}-{self.rev}"
        fields = dict(id=identifier, title=title, state=head[2], priority=head[4],
                      tags=suffix[2][1:-1].split(":") if suffix else [])
        for key in ("scheduled", "deadline"):
            fields[key] = plan[key][2][1:11] if key in plan else None
        return Entry(i, props, has_drawer, head, suffix, fields)

    def prepare(self):
        if self.workflows:
            words = [w.split("(")[0] for seq in self.workflows for w in seq.split()]
            if not {"TODO", "WAITING", "|", "DONE"}.issubset(words):
                raise Invalid("Review existing workflow in Emacs before preparing.")
        for task in reversed(self.tasks.values()):
            task.assign(self.lines)
        if not self.workflows:
            i = int(bool(self.lines) and "-*-" in self.lines[0])
            self.lines.insert(i, WORKFLOW)

    def append(self, fields, identifier=None):
        if self.footer < len(self.lines):
            raise Invalid("Cannot append after an Emacs local variables footer.")
        identifier = identifier or new_id()
        self.lines.extend(new_task(identifier, **fields))
        self.trailing = True
        return identifier

    def encode(self):
        text = self.nl.join(self.lines) + (self.nl if self.trailing else "")
        return text.encode("utf-8-sig" if self.bom else "utf-8")

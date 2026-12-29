"""One fixed pathname, relative to a trusted login HOME. Linux only."""
import ctypes
import fcntl
import os
import secrets
import stat
from contextlib import contextmanager
from hashlib import sha256
from pathlib import Path

NAME = "todo.org"
LIMIT = 4 * 1024 * 1024


class Invalid(Exception):
    """Only use constant, safe-to-return messages."""


class Conflict(Invalid):
    def __init__(self):
        super().__init__("File changed or locked. Save in Emacs, refresh and review before retrying.")


def regular(info):
    if (not stat.S_ISREG(info.st_mode) or info.st_nlink != 1
            or info.st_uid != os.getuid() or info.st_mode & 0o7022 or info.st_size > LIMIT):
        raise Invalid("Unsafe task file or size limit exceeded.")


@contextmanager
def directory(create=False):
    flags = os.O_DIRECTORY | os.O_NOFOLLOW | os.O_RDONLY
    fd = os.open(Path.home(), flags)
    try:
        for name in ("notes", "todo"):
            if create:
                try:
                    os.mkdir(name, 0o700, dir_fd=fd)
                except FileExistsError:
                    pass
            child = os.open(name, flags, dir_fd=fd)
            os.close(fd)
            fd = child
            info = os.fstat(fd)
            if (info.st_uid not in (0, os.getuid()) or info.st_mode & 0o022):
                raise Invalid("Unsafe task directory.")
        # Directory inode survives atomic saves. Fail fast on a concurrent writer.
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise Conflict() from None
        yield fd
    finally:
        os.close(fd)


def snapshot(fd):
    before = os.stat(NAME, dir_fd=fd, follow_symlinks=False)
    regular(before)
    file = os.open(NAME, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW, dir_fd=fd)
    with os.fdopen(file, "rb") as stream:
        info = os.fstat(file)
        regular(info)
        data = stream.read(LIMIT + 1)
        if (len(data) != info.st_size or version(before) != version(info)
                or version(info) != version(os.fstat(file))):
            raise Conflict()
        return info, data


def version(info):
    return info.st_dev, info.st_ino, info.st_mtime_ns, info.st_ctime_ns, info.st_size


def revision(data):
    return sha256(data).hexdigest()


def check_editor(fd):
    try:
        os.stat(".#todo.org", dir_fd=fd, follow_symlinks=False)
    except FileNotFoundError:
        return
    raise Conflict()


def commit(fd, data, previous=None):
    if len(data) > LIMIT:
        raise Invalid("File size limit exceeded.")
    tmp = ".org-mcp-" + secrets.token_hex(16)
    file = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600, dir_fd=fd)
    cleanup = True
    try:
        with os.fdopen(file, "wb") as stream:
            stream.write(data)
            stream.flush()
            if previous:
                os.fchmod(file, previous[0].st_mode & 0o777)
            os.fsync(file)
        check_editor(fd)
        if previous is None:
            # Atomic no-clobber publication, even if another program created it.
            os.link(tmp, NAME, src_dir_fd=fd, dst_dir_fd=fd, follow_symlinks=False)
        else:
            old, original = previous
            current, contents = snapshot(fd)
            if version(old) != version(current) or contents != original:
                raise Conflict()
            check_editor(fd)
            # Exchange keeps even a last-instant racing editor's version recoverable.
            # renameat2 changes ctime, so compare identity, size and mtime afterwards.
            rename = ctypes.CDLL(None, use_errno=True).renameat2
            if rename(fd, tmp.encode(), fd, NAME.encode(), 2):  # RENAME_EXCHANGE
                raise Conflict()
            cleanup = False
            displaced = os.stat(tmp, dir_fd=fd, follow_symlinks=False)
            if (not os.path.samestat(displaced, old) or displaced.st_mtime_ns != old.st_mtime_ns
                    or displaced.st_size != old.st_size):
                os.fsync(fd)
                raise Invalid("Concurrent save during exchange. Stop and reconcile todo.org with .org-mcp-* locally.")
            cleanup = True
    finally:
        if cleanup:
            os.unlink(tmp, dir_fd=fd)
        os.fsync(fd)

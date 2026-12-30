"""Running commands: quiet queries, and logged steps that stream to the terminal."""

from __future__ import annotations

import fcntl
import os
import shlex
import shutil
import stat
import subprocess
import sys
import tempfile
from contextlib import contextmanager
from pathlib import Path

INSTALL_DIR = Path("/run/install-host")
STATE_DIR = INSTALL_DIR


@contextmanager
def session(dry_run: bool):
    """Lock the directory itself. A dry run never opens privileged state."""
    global STATE_DIR
    directory = Path(tempfile.mkdtemp(prefix="install-host-")) if dry_run else INSTALL_DIR
    directory.mkdir(mode=0o700, exist_ok=True)
    fd = os.open(directory, os.O_DIRECTORY | os.O_NOFOLLOW)
    previous = STATE_DIR
    try:
        info = os.fstat(fd)
        if info.st_uid != os.geteuid() or stat.S_IMODE(info.st_mode) != 0o700:
            raise PermissionError(f"Expected a private installer directory owned by this user: {directory}")
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise SystemExit("Another installation is running.") from None
        STATE_DIR = directory
        yield
    finally:
        STATE_DIR = previous
        os.close(fd)
        # Keep answers and logs but remove the disposable unlocked clone.
        if dry_run and (directory / "dotfiles").is_dir():
            shutil.rmtree(directory / "dotfiles")


def log_file() -> Path:
    return STATE_DIR / "install.log"


def answers_file() -> Path:
    return STATE_DIR / "answers.json"


class CommandFailed(Exception):
    def __init__(self, cmd: list[str], returncode: int, output: str = ""):
        self.cmd = cmd
        self.returncode = returncode
        self.output = output
        super().__init__(f"{shlex.join(cmd)} failed (exit {returncode})")


def log(message: str) -> None:
    with log_file().open("a") as f:
        f.write(message.rstrip("\n") + "\n")


def capture(cmd: list[str], *, check: bool = True, input: str | None = None) -> str:
    """Run a query and return its stdout. stderr goes to the log, and into the
    exception on failure (the caller shows it, e.g. a nix eval error)."""
    proc = subprocess.run(cmd, capture_output=True, text=True, input=input)
    if proc.stderr:
        log(f"$ {shlex.join(cmd)}\n{proc.stderr}")
    if check and proc.returncode != 0:
        raise CommandFailed(cmd, proc.returncode, proc.stderr)
    return proc.stdout


def ok(cmd: list[str]) -> bool:
    return subprocess.run(cmd, capture_output=True).returncode == 0


def run(cmd: list[str], *, check: bool = True) -> int:
    """Run an install step outside the TUI: output streams to the terminal and
    the log (nix's -L logs and progress included)."""
    log(f"$ {shlex.join(cmd)}")
    print(f"\033[1m$ {shlex.join(cmd)}\033[0m", flush=True)
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    assert proc.stdout is not None
    with log_file().open("ab") as logf:
        for chunk in iter(lambda: proc.stdout.read1(4096), b""):  # type: ignore[union-attr]
            sys.stdout.buffer.write(chunk)
            sys.stdout.flush()
            logf.write(chunk)
    proc.wait()
    if check and proc.returncode != 0:
        raise CommandFailed(cmd, proc.returncode)
    return proc.returncode


def interactive(cmd: list[str]) -> int:
    """Hand the terminal to a program (nmtui, passwd, a shell)."""
    log(f"$ {shlex.join(cmd)}  (interactive)")
    return subprocess.run(cmd).returncode

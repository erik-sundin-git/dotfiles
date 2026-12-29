import subprocess
from pathlib import Path

import pytest

from install_host import flow, install, system, util
from install_host.install import Aborted
from install_host.repo import HOSTS, Changes, Repo
from install_host.spec import HostSpec


def git(root: Path, *args: str) -> str:
    return subprocess.run(
        ["git", "-C", str(root), "-c", "user.name=t", "-c", "user.email=t@t", *args],
        check=True, capture_output=True, text=True,
    ).stdout


@pytest.fixture
def repo(tmp_path: Path) -> Repo:
    root = tmp_path / "dotfiles"
    hosts = root / HOSTS
    (hosts / "nomad").mkdir(parents=True)
    (hosts / "topology.nix").write_text("den.hosts.x86_64-linux.nomad = { };\n")
    (hosts / "nomad/nomad.nix").write_text("old\n")
    (root / "README").write_text("other\n")
    git(root, "init", "-q")
    git(root, "add", "-A")
    git(root, "commit", "-qm", "init")
    return Repo(root)


def status(repo: Repo) -> str:
    return git(repo.root, "status", "--porcelain")


def test_has_crypt_key_only_when_git_crypt_holds_a_key(repo):
    # A fork with plaintext secrets: finish() must not try to export a key
    assert not repo.has_crypt_key()
    (repo.root / ".git/git-crypt/keys").mkdir(parents=True)
    assert repo.has_crypt_key()


def test_changes_rollback_restores_tracked_and_removes_new(repo):
    changes = Changes(repo)
    changes.write(repo.hosts_dir / "nomad/nomad.nix", "new\n")
    changes.write(repo.hosts_dir / "fresh/fresh.nix", "x\n")
    assert "fresh/fresh.nix" in status(repo)  # git-added: the flake sees it
    changes.rollback()
    assert (repo.hosts_dir / "nomad/nomad.nix").read_text() == "old\n"
    assert not (repo.hosts_dir / "fresh").exists()
    assert status(repo) == ""


def test_changes_keep_skips_rollback(repo):
    changes = Changes(repo)
    changes.write(repo.hosts_dir / "nomad/nomad.nix", "new\n")
    changes.keep = True
    changes.rollback()
    assert (repo.hosts_dir / "nomad/nomad.nix").read_text() == "new\n"


def test_discard_host_changes_stays_under_hosts(repo):
    (repo.hosts_dir / "nomad/nomad.nix").write_text("dirty\n")
    (repo.root / "README").write_text("dirty too\n")
    repo.discard_host_changes()
    assert (repo.hosts_dir / "nomad/nomad.nix").read_text() == "old\n"
    assert (repo.root / "README").read_text() == "dirty too\n"


def test_resume_never_discards_a_user_checkout(repo, monkeypatch):
    # Not the installer's own clone (/run/install-host/dotfiles): uncommitted host work stays
    (repo.hosts_dir / "nomad/nomad.nix").write_text("my work\n")
    monkeypatch.setattr(flow.ui, "menu", lambda *a, **k: pytest.fail("nothing to offer"))
    assert flow.resume_choice(repo) is None
    assert (repo.hosts_dir / "nomad/nomad.nix").read_text() == "my work\n"


def disk(**kw) -> system.Disk:
    base = dict(path="/dev/sda", size=500 * 1024**3, model="SSD", serial="S1", tran="sata", removable=False)
    return system.Disk(**{**base, **kw})


def spec(**kw) -> HostSpec:
    return HostSpec(host="nomad", disk="/dev/disk/by-id/ata-SSD_S1", disk_serial="S1", disk_size=500 * 1024**3, **kw)


@pytest.mark.parametrize(
    "found, error",
    [
        (None, "is gone"),
        (disk(serial="OTHER"), "different disk"),
        (disk(size=1), "different disk"),
        (disk(installer=True), "installer medium"),
        (disk(in_use=["/mnt"]), "in use"),
    ],
)
def test_revalidate_refuses(monkeypatch, found, error):
    monkeypatch.setattr(system, "resolve", lambda _: found)
    with pytest.raises(Aborted, match=error):
        install.revalidate(spec())


def test_revalidate_accepts_the_same_disk(monkeypatch):
    monkeypatch.setattr(system, "resolve", lambda _: disk())
    install.revalidate(spec())


def test_back_invalidates_serial_authorization(monkeypatch):
    reviews = iter([flow.ui.BACK, None])
    confirmed = []
    monkeypatch.setattr(flow, "review", lambda *args: next(reviews))
    monkeypatch.setattr(flow, "choose_mode", lambda *args: None)
    monkeypatch.setattr(flow, "pick_disk", lambda ctx, s: setattr(s, "disk_serial", "S2"))
    monkeypatch.setattr(flow, "confirm_erase", lambda s: confirmed.append(s.disk_serial))
    flow.run(None, spec(new=False), None, authorized_serial="S1")
    assert confirmed == ["S2"]


@pytest.mark.parametrize("devices", [[], ["/dev/sdb"], ["/dev/sda", "/dev/sdb"], ["/dev/sda"]])
@pytest.mark.parametrize("disko", [True, False])
def test_evaluated_targets(repo, monkeypatch, devices, disko):
    import json

    monkeypatch.setattr(system, "resolve", lambda _: disk())
    def evaluate(attr, *args):
        assert attr.endswith("disko.devices.disk" if disko else "boot.loader.grub.devices")
        return json.dumps(devices)

    monkeypatch.setattr(repo, "nix", evaluate)
    monkeypatch.setattr(util, "STATE_DIR", repo.root)
    monkeypatch.setattr(repo, "disk_layout", lambda *_: {"disk": {"main": {"device": "/dev/sda"}}})
    if devices == ["/dev/sda"]:
        install.verify_targets(spec(efi=disko), repo, disko)
    else:
        with pytest.raises(Aborted):
            install.verify_targets(spec(efi=disko), repo, disko)


def test_failed_teardown_never_starts_disko(monkeypatch):
    monkeypatch.setattr(system, "resolve", lambda _: disk())
    monkeypatch.setattr(system, "lsblk_tree", lambda: {})
    monkeypatch.setattr(system, "teardown_commands", lambda *_: [["vgchange", "-an", "vg"]])

    def fail(cmd, *, check=True):
        assert check and cmd[0] == "vgchange"
        raise util.CommandFailed(cmd, 1)

    monkeypatch.setattr(util, "run", fail)
    with pytest.raises(util.CommandFailed):
        install.wipe_and_mount(spec(), [])


def test_partition_lookup_scoped_to_disk(monkeypatch):
    monkeypatch.setattr(system, "resolve", lambda _: disk())
    devices = [
        {"name": d, "type": "disk", "children": [
            {"name": d + "1", "type": "part", "partlabel": "disk-main-swap"}
        ]} for d in ["/dev/sdb", "/dev/sda"]
    ]
    monkeypatch.setattr(system, "lsblk_tree", lambda: {"blockdevices": devices})
    assert install.target_partitions(spec()) == {"disk-main-swap": "/dev/sda1"}
    with pytest.raises(system.UnsafeStorage, match="conflicting"):
        system.teardown_commands(system.lsblk_tree(), "/dev/sda")


def test_rollback_preserves_index_worktree_and_untracked_files(repo):
    tracked = repo.host_dir("nomad") / "nomad.nix"
    tracked.write_text("staged")
    repo.git("add", str(tracked))
    tracked.write_text("unstaged")
    untracked = tracked.with_name("local.nix")
    untracked.write_text("mine")
    changes = Changes(repo)
    changes.write(repo.topology, "temporary")
    for path in [tracked, untracked]:
        with pytest.raises(ValueError, match="Local changes"):
            changes.write(path, "installer")
    changes.rollback()
    assert tracked.read_text() == "unstaged"
    assert repo.git("show", f":{tracked.relative_to(repo.root)}") == "staged"
    assert untracked.read_text() == "mine"


def test_rollback_leaves_unrelated_files_in_new_directory(repo):
    changes = Changes(repo)
    directory = repo.host_dir("fresh")
    changes.write(directory / "fresh.nix", "new")
    (directory / "mine").write_text("mine")
    changes.rollback()
    assert (directory / "mine").read_text() == "mine"
    assert not (directory / "fresh.nix").exists()


def test_refuse_symlinked_host(repo):
    link = repo.host_dir("link")
    link.symlink_to(repo.host_dir("nomad"))
    with pytest.raises(ValueError, match="Unsafe"):
        Changes(repo).write(link / "nomad.nix", "new")


def test_private_session_is_locked_and_separate_from_dry_runs(tmp_path, monkeypatch):
    monkeypatch.setattr(util, "INSTALL_DIR", tmp_path / "live")
    monkeypatch.setattr(util.tempfile, "tempdir", str(tmp_path))
    with util.session(False):
        assert util.STATE_DIR.stat().st_mode & 0o777 == 0o700
        util.answers_file().write_text("live")
        with pytest.raises(SystemExit, match="Another installation"):
            with util.session(False):
                pytest.fail("second session acquired the lock")
        with util.session(True):
            assert not util.answers_file().exists()
            util.answers_file().write_text("dry")
        assert util.answers_file().read_text() == "live"
    util.INSTALL_DIR.chmod(0o755)
    with pytest.raises(PermissionError):
        with util.session(False):
            pytest.fail("public directory accepted")


def test_resume_requires_same_revision_and_answers(repo, monkeypatch):
    saved = spec(new=False)
    flow.save_answers(repo, saved)
    monkeypatch.setattr(flow.ui, "menu", lambda *a, **k: "resume")
    assert flow.resume_choice(repo) == saved
    util.answers_file().write_text(spec().to_json())
    assert flow.resume_choice(repo) is None
    flow.save_answers(repo, saved)
    git(repo.root, "commit", "--allow-empty", "-qm", "new revision")
    assert flow.resume_choice(repo) is None


def test_resume_revalidates_before_wizard(repo, opts, monkeypatch):
    from install_host import main

    flow.save_answers(repo, spec(new=True))  # existing host cannot be created
    monkeypatch.setattr(flow, "unlock", lambda _: True)
    monkeypatch.setattr(flow.ui, "menu", lambda *a, **k: "resume")
    monkeypatch.setattr(flow.ui, "spinner", lambda title, msg, action: opts)
    monkeypatch.setattr(flow, "run", lambda *a, **k: pytest.fail("invalid answers reached wizard"))
    with pytest.raises(SystemExit, match="already a host"):
        main.run(main.parse_args(["--repo", str(repo.root), "--skip-preflight"]), [])


def test_cleanup_targets_only_selected_swap(monkeypatch):
    commands = []
    monkeypatch.setattr(install, "target_partitions", lambda _: {"disk-main-swap": "/dev/sdb2"})
    monkeypatch.setattr(install, "MNT", util.STATE_DIR)
    monkeypatch.setattr(install.subprocess, "run", lambda cmd, **kwargs: commands.append(cmd))
    install.unmount(spec())
    assert commands == [["swapoff", "/dev/sdb2"]]


@pytest.fixture
def answers_run(repo, opts, monkeypatch, tmp_path):
    """main.run with --answers for a new host that a failed run left behind."""
    from install_host import main

    answers = tmp_path / "given.json"
    given = spec(new=True)
    given.host = "fresh"
    answers.write_text(given.to_json())
    changes = Changes(repo)
    changes.write(repo.host_dir("fresh") / "fresh.nix", "left behind")
    changes.write(repo.topology, repo.topology.read_text() + "den.hosts.x86_64-linux.fresh = { };\n")
    monkeypatch.setattr(Repo, "clone", lambda dest: repo)
    monkeypatch.setattr(flow, "unlock", lambda _: True)
    monkeypatch.setattr(flow.ui, "spinner", lambda title, msg, action: opts)
    monkeypatch.setattr(main, "validate", lambda s, o, hosts, dirs: ["already a host"] if s.host in hosts else [])
    return lambda *extra: main.run(main.parse_args(["--answers", str(answers), "--skip-preflight", *extra]), [])


def test_answers_discard_leftovers_in_own_clone(repo, answers_run, monkeypatch):
    reached = []
    monkeypatch.setattr(flow.ui, "menu", lambda *a, **k: "discard")
    monkeypatch.setattr(flow, "run", lambda ctx, s, *a, **k: reached.append(s.host))
    assert answers_run() == 1  # the stubbed wizard returns no spec
    assert reached == ["fresh"]
    assert status(repo) == ""


def test_answers_keep_leftovers_when_declined(repo, answers_run, monkeypatch):
    monkeypatch.setattr(flow.ui, "menu", lambda *a, **k: "quit")
    before = status(repo)
    with pytest.raises(SystemExit, match="without discarding"):
        answers_run()
    assert status(repo) == before != ""


def test_answers_never_discard_a_user_checkout(repo, answers_run, monkeypatch):
    monkeypatch.setattr(flow.ui, "menu", lambda *a, **k: pytest.fail("nothing to offer"))
    before = status(repo)
    with pytest.raises(SystemExit, match="already a host"):
        answers_run("--repo", str(repo.root))
    assert status(repo) == before != ""

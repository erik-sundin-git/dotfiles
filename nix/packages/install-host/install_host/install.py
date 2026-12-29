"""The destructive part, run in the plain terminal after the TUI: wipe and
partition with disko, install, copy the dotfiles, set the user's password."""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

from . import nixgen, system, util
from .repo import Repo
from .spec import HostSpec

MNT = Path("/mnt")


class Aborted(Exception):
    pass


def revalidate(spec: HostSpec) -> system.Disk:
    """Right before wiping: the chosen disk is still the same, unused disk."""
    disk = system.resolve(spec.disk)
    if disk is None:
        raise Aborted(f"{spec.disk} is gone.")
    if disk.size != spec.disk_size or disk.serial != spec.disk_serial:
        raise Aborted(f"{spec.disk} is now a different disk ({disk.label()}).")
    if disk.installer:
        raise Aborted(f"{disk.path} is the installer medium.")
    if disk.in_use:
        raise Aborted(f"{disk.path} is in use: {', '.join(disk.in_use)}")

    return disk


def verify_targets(spec: HostSpec, repo: Repo, uses_disko: bool) -> list[str]:
    """Check evaluated targets, including overrides outside the generated file."""
    config = f"nixosConfigurations.{spec.host}.config"
    targets = {}
    if uses_disko:
        targets["disko"] = json.loads(repo.nix(
            f"{config}.disko.devices.disk", "--json", "--apply",
            "disks: map (d: d.device) (builtins.attrValues disks)",
        ))
        args = ["--flake", f"{repo.root}#{spec.host}"]
    else:
        layout = repo.disk_layout(spec.disk, spec.swap_gib, spec.efi)
        targets["disko"] = [d.get("device") for d in layout.get("disk", {}).values()]
        args = [str(util.STATE_DIR / "disko.nix")]
    if not spec.efi:
        targets["GRUB"] = json.loads(repo.nix(f"{config}.boot.loader.grub.devices", "--json"))
    disk = revalidate(spec)
    for name, devices in targets.items():
        if not isinstance(devices, list) or len(devices) != 1 or not isinstance(devices[0], str) or (
            not devices[0].startswith("/dev/") or Path(devices[0]).resolve() != Path(disk.path)
        ):
            raise Aborted(f"{name} must target only {disk.path}, got {devices!r}.")
    if not uses_disko:
        (util.STATE_DIR / "disko.json").write_text(json.dumps(layout))
        (util.STATE_DIR / "disko.nix").write_text(
            "{ disko.devices = builtins.fromJSON (builtins.readFile ./disko.json); }\n"
        )
    return args


def wipe_and_mount(spec: HostSpec, args: list[str]) -> None:
    disk_path = revalidate(spec).path
    try:
        teardown = system.teardown_commands(system.lsblk_tree(), disk_path)
    except system.UnsafeStorage as e:
        raise Aborted(f"{disk_path}: {e}. Free it by hand first.") from e
    for cmd in teardown:
        util.run(cmd)

    revalidate(spec)
    util.run(["disko", "--mode", "destroy,format,mount", "--yes-wipe-all-disks", *args])
    util.run(["udevadm", "settle"])


def target_partitions(spec: HostSpec) -> dict[str, str]:
    """Only direct partitions of the selected disk, even when labels repeat elsewhere."""
    disk = system.resolve(spec.disk)
    if not disk or disk.installer or (disk.serial, disk.size) != (spec.disk_serial, spec.disk_size):
        raise Aborted("Target disk changed after partitioning.")
    tree = system.lsblk_tree()
    parent = next((d for d in tree["blockdevices"] if d["name"] == disk.path), None)
    if not parent:
        raise Aborted("Target disk disappeared.")
    parts = {}
    for child in parent.get("children") or []:
        label = child.get("partlabel")
        if child["type"] == "part" and label:
            if label in parts:
                raise Aborted(f"Ambiguous partition label {label} on {disk.path}.")
            parts[label] = child["name"]
    return parts


def patch_hardware_nix(spec: HostSpec, repo: Repo) -> None:
    """Point a hand-written _hardware.nix at the new filesystems."""
    hw = repo.host_dir(spec.host) / "_hardware.nix"
    parts = {"root": "root", "swap": "swap", "boot": "ESP"}
    devices = target_partitions(spec)
    new = {}
    for what in nixgen.uuid_parts(spec.efi):
        device = devices.get(f"disk-main-{parts[what]}")
        if not device:
            raise Aborted(f"Missing {what} partition on {spec.disk}.")
        uuid = util.capture(["blkid", "-s", "UUID", "-o", "value", device]).strip()
        if len(uuid.split()) != 1:
            raise Aborted(f"Missing or ambiguous UUID on {device}.")
        new[what] = uuid
    hw.write_text(nixgen.patch_uuids(hw.read_text(), new))
    repo.git("add", str(hw))
    util.log(f"_hardware.nix UUIDs: {new}")


def host_ssh_key(host: str) -> Path:
    """Made now (sshd would only make it on first boot), so the sops age key
    can be printed before the first boot."""
    key = MNT / "etc/ssh/ssh_host_ed25519_key"
    if not key.exists():
        key.parent.mkdir(parents=True, exist_ok=True)
        util.run(["ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-f", str(key), "-C", f"root@{host}"])
    return key.with_suffix(".pub")


def ask(prompt: str, choices: str) -> str:
    while True:
        answer = input(f"{prompt} ").strip().lower()[:1]
        if answer in choices:
            return answer


def nixos_install(spec: HostSpec, repo: Repo) -> None:
    cmd = ["nixos-install", "--no-root-passwd", "-L", "--flake", f"{repo.root}#{spec.host}"]
    while util.run(cmd, check=False) != 0:
        print(f"\nnixos-install failed; the log is in {util.log_file()}.")
        print("The disk stays mounted at /mnt, so a retry doesn't repartition.")
        choice = ask("[r]etry, open a [s]hell, or [a]bort?", "rsa")
        if choice == "a":
            raise Aborted("nixos-install failed.")
        if choice == "s":
            print("Exit the shell to come back here.")
            util.interactive([shutil.which("bash") or "/bin/sh"])


def finish(spec: HostSpec, repo: Repo) -> None:
    user = repo.user_name(spec.host)
    home = MNT / "home" / user
    home.mkdir(parents=True, exist_ok=True)
    home.chmod(0o700)
    dest = home / "dotfiles"
    shutil.rmtree(dest, ignore_errors=True)
    util.run(["cp", "-a", str(repo.root), str(dest)])
    # Every rebuild evaluates the git-crypt encrypted hosts.nix. A fork with
    # plaintext secrets has no key to copy.
    if repo.has_crypt_key():
        repo.export_key(home / ".config/git-crypt/dotfiles.key")
    # The user only exists inside the new system
    util.run(["nixos-enter", "--root", str(MNT), "-c", f"chown -R {user}:users /home/{user}"])

    print(f"\nSet a password for {user} (ssh is key-only, and there's no root password):")
    while util.interactive(["nixos-enter", "--root", str(MNT), "-c", f"passwd {user}"]) != 0:
        print("Try again.")

    logs = MNT / "var/log"
    logs.mkdir(parents=True, exist_ok=True)
    shutil.copy(util.log_file(), logs / "install-host.log")


def unmount(spec: HostSpec) -> None:
    if MNT.is_mount():
        result = subprocess.run(["umount", "-R", str(MNT)], capture_output=True, text=True)
        if result.returncode:
            print(f"Could not unmount {MNT}: {result.stderr.strip()}")
    try:
        swap = target_partitions(spec).get("disk-main-swap")
    except (Aborted, util.CommandFailed) as e:
        print(f"Skipping swap cleanup: {e}")
        return
    if swap:
        subprocess.run(["swapoff", swap], capture_output=True)


def network_summary() -> str:
    """For the hosts.nix entry: addresses as seen from the ISO."""
    lines = []
    for iface in sorted(Path("/sys/class/net").iterdir()):
        if iface.name == "lo":
            continue
        out = util.capture(["ip", "-4", "-o", "addr", "show", "dev", iface.name, "scope", "global"], check=False)
        for line in out.splitlines():
            addr = line.split()[3].split("/")[0]
            mac = (iface / "address").read_text().strip()
            lines.append(f"{iface.name}: {addr} ({mac})")
    return "\n".join(lines)


def done(spec: HostSpec, pubkey: Path) -> None:
    print(f"\n\033[1mDone: {spec.host} is installed.\033[0m Dotfiles are in ~/dotfiles.")
    print("After the first boot, commit the host changes there and push.")
    if spec.new:
        age = util.capture(["ssh-to-age"], input=pubkey.read_text(), check=False).strip()
        print("\nAdd it to nix/secrets/hosts.nix (the address may differ once installed):")
        print(network_summary() or "  (no network address)")
        print(f'  {spec.host} = {{ ip = "..."; }};')
        if age:
            print("\nIts sops age key, for nix/secrets/.sops.yaml (see CLAUDE.md, Secrets):")
            print(f"  - &{spec.host} {age}")
    print("\nReboot when ready.")

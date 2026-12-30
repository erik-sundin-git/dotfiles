# Hosts and installing

This page covers the machines the flake builds, how a new one gets installed
from the live ISO, and how to add a host by hand. For how profiles, stacks and
named modules fit together, see [architecture.md](architecture.md); for
day-to-day rebuilds, checks and secrets, see [operations.md](operations.md).

## The hosts

Every host is a short file under [`nix/modules/hosts/`](../nix/modules/hosts/)
that picks one **profile** (what kind of machine it is), at most one **window
manager stack**, and a few extras. Shared settings live in the profiles and
modules, so a host file mostly wires things together and holds what is truly
specific to that machine.

| Host | What it is | Profile | Desktop | Notable extras |
|------|------------|---------|---------|----------------|
| [`nomad`](../nix/modules/hosts/nomad/nomad.nix) | ThinkPad T480s, the daily laptop | `laptopBaseProfile` | swayfxStack | gaming (no Battle.net), virt-manager, mail in Emacs, suspend-then-hibernate, theme `ef-bio` |
| [`specter`](../nix/modules/hosts/specter/specter.nix) | Laptop | `laptopBaseProfile` | swayfxStack | Nothing beyond the base setup and two kernel parameters |
| [`xps`](../nix/modules/hosts/xps/xps.nix) | Dell XPS 15 7590 | `laptopBaseProfile` | swayfxStack | gaming, GTX 1650 via PRIME offload, CPU undervolt, theme `catppuccin` in OLED mode |
| [`ether`](../nix/modules/hosts/ether/ether.nix) | Virtual machine | `vmProfile` | XFCE (from the profile) | BIOS boot with GRUB instead of systemd-boot |
| [`wisp`](../nix/modules/hosts/wisp/wisp.nix) | Headless server | `serverProfile` | none | Nothing but the server profile |
| [`live-iso`](../nix/modules/hosts/live-iso/configuration.nix) | Installer ISO | none (plain `nixosSystem`) | sway, no display manager | Runs `install-host` |

The profiles are defined in
[`profiles/profiles.nix`](../nix/modules/profiles/profiles.nix):

- **`laptopBaseProfile` / `desktopBaseProfile`**: the full desktop base
  (`commonDesktop`) plus Bluetooth, with no window manager. The host adds one
  stack, such as `swayfxStack`.
- **`vmProfile`**: the desktop base with the XFCE stack built in and the QEMU
  and SPICE guest agents.
- **`serverProfile`**: only the base system and memory tuning; no desktop, no
  developer tools. Suspend and hibernate are disabled and lid close is ignored,
  so a laptop used as a server keeps running with the lid shut.

Every profile also creates the user, wires in Home Manager and the shared
overlays, and records the machine type (laptop, desktop or server). Other
modules branch on that type: TLP and the closed ssh port are laptop-only, for
example, and a server doesn't trust the user in the Nix daemon.

### nomad

The main laptop and the most configured host.

- **Hibernate.** `commonConfig.suspendThenHibernate` is on: closing the lid or
  idling suspends, and after two hours the machine hibernates to its disk swap
  partition. It is opt-in per host because hibernate has to be seen working on
  the hardware first (NVIDIA machines are the risky ones). On AC power
  (`commonConfig.stayAwakeOnAc`) the lid is ignored and the screen locks but
  doesn't sleep, which suits a docked laptop. Both options are in
  [`profiles/common-config.nix`](../nix/modules/profiles/common-config.nix).
- **throttled, not thermald.** The nixos-hardware T480s module brings
  `throttled`, which raises the CPU power limits this model is known to cap
  too low. thermald is switched off because the two fight over the same
  limits. `turbostat` and `stress-ng` are installed for checking the result.
- **Graphics and battery.** Intel graphics come from the shared
  [`intelGen9Graphics`](../nix/modules/hardware/intel-gen9-graphics.nix) module;
  nomad adds framebuffer compression and panel self-refresh for battery life.
- **Home Assistant forward.** nomad runs a Home Assistant VM under libvirt and
  forwards port 8123 to it, but only for clients on the home network. A
  forwarded connection never passes the normal input firewall, so the rule
  explicitly ignores traffic from other networks; otherwise the port would be
  open on every café Wi-Fi the laptop joins. The home subnet is derived from
  nomad's own entry in the encrypted host inventory rather than written in the
  module.
- **Home Manager extras**: `gh`, Chromium, Proton mail in Emacs, a
  YouTube remote for Emacs, the desk monitor layout
  ([`dellU2722d`](../nix/modules/hardware/dell-u2722d.nix)). No TeX Live,
  since the full distribution is several GB.

### xps

Split over [`xps.nix`](../nix/modules/hosts/xps/xps.nix),
[`nvidia.nix`](../nix/modules/hosts/xps/nvidia.nix) and
[`power.nix`](../nix/modules/hosts/xps/power.nix).

**NVIDIA PRIME offload.** The laptop has an Intel iGPU and a GTX 1650. Sway
and everything else run on the iGPU; the 1650 is only used when asked for,
because anything that opens it keeps it powered up and drains the battery.

- `nvidia-offload <command>` runs one program on the 1650.
- `game` is a wrapper that adds gamemode on top. In Steam, set a game's launch
  option to `game %command%`. Without it the game runs on the iGPU, because
  Steam itself is shown only the Intel Vulkan drivers (its GPU probing would
  otherwise keep the 1650 awake for as long as the client is open).
- Battle.net (umu), Prism Launcher and Bolt (RuneLite) are wrapped to always
  start on the 1650.
- Sway normally refuses to start with the NVIDIA driver loaded, so it runs
  with `--unsupported-gpu` and is pinned to the iGPU through a stable
  `/dev/dri/igpu` symlink (the `cardN` numbering changes between boots).
- The driver is NVIDIA 615, built with nixpkgs' `mkDriver` against the
  latest kernel that the gaming module selects, because stable's newest driver
  doesn't build on that kernel. The comment in `nvidia.nix` says when to drop
  this. NVIDIA's new kernel suspend notifiers are disabled: the first suspend
  with them never resumed.

**Power.** A -110 mV core/cache undervolt is applied at boot and after every
resume. It needs a firmware lock cleared first; `power.nix` documents how, and
why it stops working after a BIOS update or CMOS reset. While a game runs
under gamemode, a small service switches the firmware to its performance
profile and pauses thermald (whose tables would hold the CPU at 20 W), then
restores both afterwards. It is too hot to leave on all the time.

**Other differences.** Unlike the other laptops, xps opens ssh in the firewall
and allows password login. The console uses a large Terminus font for the 4K
panel. The OLED theme variant makes backgrounds true black.

### ether and wisp

**ether** is a VM: it boots with GRUB on `/dev/vda` (`commonConfig.bootEFI =
false`), and its hardware file imports the QEMU guest profile. It is a handy
target for trying the XFCE stack without touching real hardware.

**wisp** is a headless server and the smallest host file: the server profile
and its hardware file. The server profile leaves out the desktop, the developer
tools and `rebuild remote` (wisp has no builder key and doesn't trust the
user in Nix). CI builds wisp's full system weekly, since evaluation alone
can't catch build failures.

### live-iso

The ISO is not a den host; it is a plain `nixosSystem` in
[`live-iso.nix`](../nix/modules/hosts/live-iso/live-iso.nix), built with
`nix build .#iso`. It logs `nixos` straight into a pared-down sway session
(catppuccin, waybar, fuzzel, foot, Firefox, Emacs, claude-code) with
NetworkManager for Wi-Fi, and puts `install-host` on the PATH. See
[installing a new machine](#installing-a-new-machine) below.

## The VPS build host

`vps` is a rented Debian server whose system this flake does **not** manage,
so its state has to be checked on the machine itself. Only erik's home there is
managed: `homeConfigurations.vps`
([`hosts/vps/vps.nix`](../nix/modules/hosts/vps/vps.nix)), a standalone Home
Manager config with the shell layer (`shellHome`) and claude-code. `home-deploy
vps` evaluates it on the laptop (the VPS has no checkout and no git-crypt key),
copies the derivations over, builds them on the VPS and activates the result
there; files it replaces are kept as `*.backup`. Its job is to build systems for
the laptops: `rebuild remote` builds the configuration there and activates it
locally, which is much faster than compiling on battery.

- The build runs as an unprivileged `nixbuilder` user (ssh alias
  `vps-builder`, with its own key that isn't in the repo). It is not a trusted
  Nix user, so it can't push arbitrary paths into the daemon.
- The VPS signs what it builds, and every host trusts that one signing key
  ([`nix/modules/nix/daemon.nix`](../nix/modules/nix/daemon.nix)). It is not
  a binary cache; only paths copied back by the rebuild are checked against
  it.
- The script ([`nix/modules/nix/nh/rebuild.nix`](../nix/modules/nix/nh/rebuild.nix))
  checks the builder is reachable first and fails rather than quietly
  building locally. The builder fetches from the public caches itself instead
  of the laptop uploading them. On servers `rebuild.buildHost` is `null`, so
  `rebuild remote` is disabled.

The ssh aliases come from [`shell/ssh.nix`](../nix/modules/shell/ssh.nix),
which turns every entry in the encrypted host inventory into an ssh host, so
`ssh wisp` or `ssh vps` just works.

## Installing a new machine

The supported way to put NixOS on real hardware is the live ISO and its
installer, `install-host`: a Python + urwid terminal UI in
[`nix/packages/install-host/`](../nix/packages/install-host/). The full
reference is the
[`install-host` skill](../.claude/skills/install-host/SKILL.md).

The installer clones the owner's repo and needs the owner's git-crypt key. In a
fork, point it at your repo and your own key first; see
[forking.md](forking.md#4-hosts).

1. `nix build .#iso` and write `result/iso/*.iso` to a USB stick.
2. Boot it. It opens sway with a terminal.
3. Put the git-crypt key somewhere the installer can find it: in
   `/home/nixos`, or on a second USB stick. Every host evaluates the
   encrypted host inventory, so nothing works without it.
4. Run `install-host`.

### What the installer does

The wizard runs in two halves. The TUI part only changes a clone of the repo
in `/run/install-host/dotfiles`; nothing touches the disk until the very end. The install
itself then runs in the plain terminal so Nix's output scrolls and can be
copied.

1. **Preflight**: terminal size, a warning when running over ssh outside
   tmux, and a network check that opens `nmtui` until GitHub is reachable.
2. **Clone and unlock** the repo with a key it finds (or a path you type).
3. **Reinstall or new host.** Pick an existing host from
   [`topology.nix`](../nix/modules/hosts/topology.nix), or fill in a form:
   hostname, type (profile), stack, nixos-hardware module (ranked by how well
   it matches the machine's DMI data), theme, and extras. The choices come
   from `nix eval --json .#installer`, which modules register themselves into
   (see below), so a new stack or feature shows up without editing the
   installer.
4. **Disk and swap.** Swap defaults to the size of RAM so the machine can
   hibernate.
5. **Review, then type the disk's name** to confirm the wipe.
6. **Install.** disko partitions the disk (GPT, an ESP or a BIOS boot
   partition, swap, ext4 root, addressed by `/dev/disk/by-id`), then
   `nixos-install` runs. The clone is copied to the user's `~/dotfiles`, the
   git-crypt key to `~/.config/git-crypt/dotfiles.key`, and it asks for a
   password (there is no root password, and ssh is key-only).
7. **Afterwards**, for a new host it prints what to add by hand: the host's
   entry for the encrypted inventory and its sops age key for
   [`nix/secrets/.sops.yaml`](../nix/secrets/.sops.yaml). Commit the new host
   files from the installed machine and push.

For a new host it writes `hosts/<name>/<name>.nix` (shaped like the
hand-written ones, so it can be edited later), a `_hardware.nix` from
`nixos-generate-config --no-filesystems`, and a line in `topology.nix` just
above the `# install-host inserts new hosts above this line` anchor. Keep
that line. The disk layout comes from the host's `diskLayout` option
([`profiles/disk-layout.nix`](../nix/modules/profiles/disk-layout.nix)).
When it picks an NVIDIA nixos-hardware module, it also fills in the PRIME bus
IDs.

### Safety checks

Wiping the wrong disk is the failure that matters, so the installer is
careful about it:

- It **evaluates the host's full system before wiping**. The new files are
  git-added for that, and rolled back (only those paths) if evaluation fails,
  you go Back, or it is a dry run. Commit or move local edits to installer
  targets first. The installer refuses to overwrite dirty or untracked files.
- On a reinstall it checks the host's boot mode (UEFI or BIOS) against how
  the ISO was booted. Hosts with a hand-written `_hardware.nix` (all the
  current ones) are partitioned with the same layout, and the new filesystem
  UUIDs are patched into that file.
- Right before wiping it re-checks the disk: same serial and size, not
  mounted, not the installer stick. It releases only that disk's LVM, LUKS or
  RAID holders. It checks the evaluated disko target and BIOS GRUB destination
  against the selected disk. Going back to disk selection cancels any
  `--yes-wipe` authorization. Disconnect other disks with `disk-main-*` labels
  before installation. If storage discovery or teardown fails, inspect the
  devices manually before retrying. An existing mount at `/mnt` must be
  checked and unmounted manually.
- It warns when the firmware hides NVMe disks behind Intel RST (SATA mode set
  to RAID); switch it to AHCI.
- If `nixos-install` fails, `/mnt` stays mounted and it offers retry, a shell
  or abort. Running it again offers the earlier answers
  (`/run/install-host/answers.json`). The log is
  `/run/install-host/install.log`, copied to `/var/log/install-host.log` on
  the new system. The private directory under `/run` is root-only and lasts
  until reboot. Only one installation can run at once. Automatic resume
  requires unchanged answers and the same checkout and commit. To use
  answers from another revision, review them and pass `--answers` explicitly;
  it asks before discarding host files a failed run left in its own clone.

### Trying it without installing

```bash
nix run .#install-host -- --dry-run --repo . --skip-preflight
```

This runs the wizard and the evaluation without root and without touching any
disk, then rolls the clone back. Dry runs use a fresh private temporary
directory and print the saved answers path. They remove their disposable
clone on exit. `--answers spec.json` replays saved answers.
On the ISO, `sudo nix run /run/install-host/dotfiles#install-host` tests an installer fix
without rebuilding the ISO. `nix build .#install-host` runs its pytest suite.

### Offering new options in the installer

A module registers itself next to its definition, under `flake.installer`
(declared in [`installer/options.nix`](../nix/modules/installer/options.nix)):
stacks in their `stacks/*-stack.nix` file, features such as `gaming` or
`virtManager`, and Home Manager modules such as `mail` or `gh`. Themes are
picked up from the theme files automatically. CI evaluates a laptop with each
stack and one with every extra, and checks that every registered name exists,
so combinations no host uses still evaluate.

## Adding a host by hand

For a VM, a machine that is already installed, or copying an existing host's
setup, write the files yourself. The
[`add-host` skill](../.claude/skills/add-host/SKILL.md) has the checklist; in
short:

1. **Topology.** Add `den.hosts.x86_64-linux.<host> = { };` to
   [`topology.nix`](../nix/modules/hosts/topology.nix), above the anchor line.
2. **Host file** `hosts/<host>/<host>.nix` defining `den.aspects.<host>.nixos`.
   The name must match the topology entry exactly. A mismatch silently applies
   nothing and fails much later with "boot loader not configured"; the
   `den-aspects` check catches it. Copy
   [`wisp.nix`](../nix/modules/hosts/wisp/wisp.nix) for a server or
   [`specter.nix`](../nix/modules/hosts/specter/specter.nix) for a laptop.
3. **Profile and stack.** Import exactly one profile and, for laptops and
   desktops, one WM stack. Don't import Home Manager's NixOS module yourself;
   the profile does.
4. **Identity.** Set `systemConstants.system.host = "<host>";`. The profile
   sets the type.
5. **stateVersion.** Set `system.stateVersion` to the release being installed,
   and never change it afterwards: it records what the host was installed
   with, and some services use it to decide data formats.
6. **Hardware.** Generate `hosts/<host>/_hardware.nix` with
   `nixos-generate-config` and import it explicitly. The leading underscore
   keeps the auto-importer away from it, since it isn't a flake-parts module.
   Use `diskLayout` or hand-written `fileSystems`, add a nixos-hardware module
   if one fits, and set `commonConfig.bootEFI = false` on BIOS machines.
7. **`git add`** every new file. Flakes only see tracked files, and the error
   for a missed one is an unhelpful "undefined variable".
8. **CI.** CI can't decrypt the host inventory and uses
   [`.github/ci/hosts-stub.nix`](../.github/ci/hosts-stub.nix) instead. If a
   module refers to the new host by name, add a stub entry there too.
9. **sops.** If the host will get runtime secrets, add its age key to
   `.sops.yaml` and re-encrypt (see [operations.md](operations.md)).

Then evaluate it (`nix eval .#nixosConfigurations.<host>.config.system.build.toplevel.drvPath`,
or the dry-run installer above) and run `/check` or `nix flake check
--no-build` before switching.

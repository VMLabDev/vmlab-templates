# vmlab-templates

A collection of [vmlab](https://github.com/wiltaylor/vmlab) template
definitions for common operating systems. Each directory is a standalone
template: `cd` into it and run `vmlab template build`.

The root [`vmlab.wcl`](vmlab.wcl) is a unified catalog of every definition in
this repository. It is generated from the standalone files with
`scripts/generate-unified-wcl.sh`; edit the per-template definitions and
regenerate rather than editing the root file directly.

## Build from the Web UI

The included Compose stack runs the unified catalog with the vmlab
`0.6.0-alpha` prerelease, which supports same-name templates on multiple
architectures:

```sh
docker compose pull
docker compose up -d
```

Open <http://localhost:7879>, select the `templates` lab, then use the
**Templates** tab to build or publish an exact architecture/template pair.
The template store, build working data, and downloaded artefacts live in named
Docker volumes, so they survive container replacement. Override the image when
testing another build:

```sh
VMLAB_IMAGE=ghcr.io/vmlabdev/vmlab:latest docker compose up -d
```

The repository is bind-mounted at `/lab`, so prerequisites generated on the
host are immediately visible in the container. Compose deliberately does not
run `fetch-deps.sh` automatically: prepare the templates that need staged
drivers, extracted images, or answer files with their existing `just` recipe
or script before clicking Build. Templates backed by proprietary media also
need the documented ISO in `iso/`; `windows-2000` additionally needs the
product key in `.env`. The Windows 11 ARM64 definition remains experimental
and retains its deliberate placeholder URL/hash tripwire.

The sysprep-generalized Windows templates (`windows-10`, `windows-11`,
`windows-11-arm64` and the Server 2019/2022/2025 desktop and core templates)
need vmlab `0.29.0-alpha` or later, to build and to clone: their first-boot
script uses `vm.boot_id()` and `vm.wait_rebooted()` (wscript surface 2). An
older vmlab refuses them by name and asks to be upgraded.

`windows-10` and `windows-11` are a **base plus variants** and need vmlab
`0.30.0-alpha` or later. Their build seals an installed, patched base that is
not generalized, then a default `standard` variant that runs sysprep on an
overlay of it. `x86_64/windows-11` and `x86_64/windows-10` still mean the
sealed `standard` variant, so lab files keep working; `#<name>` selects
another variant. The `windows-11` README shows how to add one. Their `win3d`
variant (the vmlab-win3d 3D driver package) builds with `gpu { mode =
"vulkan" }` on the variant, which needs vmlab `0.31.0-alpha` or later and a
host with a Venus-capable GPU.

Linux/KVM is required by the Compose stack (`/dev/kvm`). Non-native ARM64 and
RISC-V builds still use TCG inside vmlab and can take substantially longer.

## Templates

| Directory | OS | Source strategy |
|---|---|---|
| `ubuntu-24.04/` | Ubuntu Server 24.04 LTS | Installer ISO + subiquity autoinstall |
| `ubuntu-26.04/` | Ubuntu Server 26.04 LTS | Cloud qcow2 + cloud-init |
| `debian-13/` | Debian 13 (trixie) | Cloud qcow2 + cloud-init |
| `arch/` | Arch Linux (rolling) | Cloud qcow2 + cloud-init |
| `almalinux-10/` | AlmaLinux 10 | GenericCloud qcow2 + cloud-init |
| `fedora-44/` | Fedora 44 | Cloud Base qcow2 + cloud-init |
| `rocky-9/` | Rocky Linux 9 | GenericCloud qcow2 + cloud-init |
| `alpine-3.23/` | Alpine Linux 3.23 | NoCloud qcow2 + cloud-init |
| `nixos-25.11/` | NixOS 25.11 | Minimal ISO + scripted nixos-install |
| `kali/` | Kali Linux 2026.1 | Official QEMU qcow2 (run `fetch-deps.sh` first) |
| `parrot/` | Parrot OS Security 7.2 | Official QEMU qcow2 (run `fetch-deps.sh` first) |
| `steamos/` | SteamOS 3.8 (Steam Deck) | Valve recovery image, installed in a throwaway lab by `fetch-deps.sh`; needs a Venus-capable GPU to build |
| `macos-tahoe/` | macOS Tahoe 26 (Intel) | Apple recovery image booted through OpenCore, installed by Recovery's `startosinstall` (run `fetch-deps.sh` first); local-only, see below |
| `windows-server-2025/` | Windows Server 2025 Eval | Installer ISO + autounattend, sysprep-generalized (run `fetch-deps.sh` first) |
| `windows-server-2022/` | Windows Server 2022 Eval | Installer ISO + autounattend, sysprep-generalized (run `fetch-deps.sh` first) |
| `windows-server-2019/` | Windows Server 2019 Eval | Installer ISO + autounattend, sysprep-generalized (run `fetch-deps.sh` first) |
| `windows-server-2025-core/` | Windows Server 2025 Eval (Server Core) | As above, installing the Server Core image (no Desktop Experience) |
| `windows-server-2022-core/` | Windows Server 2022 Eval (Server Core) | As above, installing the Server Core image (no Desktop Experience) |
| `windows-server-2019-core/` | Windows Server 2019 Eval (Server Core) | As above, installing the Server Core image (no Desktop Experience) |
| `windows-11/` | Windows 11 Enterprise Eval | Installer ISO + autounattend; base plus a sysprep-generalized `standard` variant (run `fetch-deps.sh` first) |
| `windows-10/` | Windows 10 Enterprise Eval | Installer ISO + autounattend; base plus a sysprep-generalized `standard` variant (run `fetch-deps.sh` first) |

The `-core` templates build from the same ISO and answer file as the template
they are named after, selecting the Server Core image instead of the Desktop
Experience one. vmlab drives them through the guest agent exactly the same way;
only the console differs. Server Core variants of the local-media servers
(`windows-server-2008-core/` … `windows-server-2016-core/`) exist too and build
with `just build-windows-local`.

All Windows eval ISOs are downloaded and sha256-verified by vmlab just like the
Linux ones; `fetch-deps.sh` only fetches the virtio guest drivers that get baked
into the answer-file media (and `just` runs it for you).

### macOS (Intel)

You must only use this template on an Intel Mac. You are responsible for following Apple's software licence agreement.

`macos-tahoe/` builds macOS Tahoe 26, the final Intel macOS, on vmlab's
`macos` profile. It needs a vmlab with that profile and the macOS agent. The
build runs on vmlab-hv, and the host needs no `kvm.ignore_msrs` setting.
`fetch-deps.sh` downloads Apple's recovery
image (`iso/fetch-macos-tahoe.sh`) and the pinned OpenCore release. The build
then installs Tahoe from Apple's servers (about 12 GB, about 50 minutes) and
puts OpenCore in the disk's own EFI system partition, so a clone boots from its
one disk. The template carries only the vmlab agent; the login is
`vmlab` / `vmlab`.

The template is local-only, has no `registry` and is not part of `just build`.
Build it with `just macos-tahoe-build`. See [the template README](macos-tahoe/README.md).

### Vintage x86 (DOS / Windows 3.x–2000)

These predate answer files, so they install from local or downloaded media
driven over the live screen (VNC + OCR). `freedos-1.3` then installs vmlab's
exec-only legacy agent over COM1; the others carry no agent. They run on the
x86_64 emulator but show as arch `x86`. Built via `just build-vintage` (the
proprietary entries need their ISOs placed in `iso/` first — see `iso/README.md`).

The Windows 9x entries take the vanilla CD images as they are. Each
`fetch-deps.sh` (which `just <name>-build` runs) extracts the CD's install
folder, patches it with [patcher9x](https://github.com/JHRobotics/patcher9x)
for the CPU speed and TLB invalidation bugs that stop Windows 9x on modern
CPUs, and stages it with an `MSBATCH.INF` answer floppy. The build installs
from the patched copy on a period `pentium3` CPU model and bakes in vmlab's
exec-only legacy agent on COM1. These CDs are OEM media, so they need the OEM
key variables in `.env`, and a vmlab with `Machine.eject_cdrom` and
`cpu_model`.

| Directory | OS | Source strategy |
|---|---|---|
| `freedos-1.3/` | FreeDOS 1.3 (Full set) | LiveCD download + sha256 (run `fetch-deps.sh` first); **publishable** |
| `dos-6.22/` | MS-DOS 6.22 | Local bootable ISO, screen-driven install |
| `windows-3.11/` | Windows for Workgroups 3.11 | Pre-installed tree layered on `dos-6.22` |
| `windows-2000/` | Windows 2000 Professional SP4 | Local ISO + `winnt.sif` unattend (needs `.env` key) |
| `windows-95/` | Windows 95 (4.00.950) | Vanilla CD + `MSBATCH.INF`, patched for modern CPUs; legacy agent (needs `.env` OEM ID) |
| `windows-95-osr2/` | Windows 95 OSR2 (4.00.1111) | Same, from the OSR2 CD |
| `windows-95-osr25/` | Windows 95 OSR2.5 (4.03.1216) | Same, from the OSR2.5 CD |
| `windows-98/` | Windows 98 first edition | Vanilla CD + `MSBATCH.INF`, patched for modern CPUs; legacy agent (needs `.env` OEM key) |
| `windows-98-se/` | Windows 98 Second Edition | Same, from the SE CD |

FreeDOS is the one vintage template that is FOSS / freely redistributable, so it
is download-backed and can be pushed to the registry (`just freedos-push`); the
proprietary entries are local-only.

### arm64 (aarch64)

These build the same distros for `aarch64`, all from cloud images +
cloud-init. They boot UEFI (AAVMF) on the QEMU `virt` machine; on x86 hosts
they run under **TCG** (no KVM), so builds are slow.

| Directory | OS | Store ref |
|---|---|---|
| `alpine-3.23-arm64/` | Alpine Linux 3.23 | `aarch64/alpine-3.23` |
| `debian-13-arm64/` | Debian 13 (trixie) | `aarch64/debian-13` |
| `fedora-44-arm64/` | Fedora 44 | `aarch64/fedora-44` |
| `ubuntu-arm64/` | Ubuntu Server 24.04 LTS | `aarch64/ubuntu-24.04` |

`windows-11-arm64/` also exists but is **experimental and not part of
`just build-arm64`**: Microsoft publishes no stable ARM64 eval ISO link/hash, so
you must fill in `url`/`sha256`/`version` in its `vmlab.wcl` first, then build it
on its own with `just windows-11-arm64-build`. See its README.

### Apple M1 (aarch64)

`fedora-asahi-remix/` builds Fedora Asahi Remix 44 on vmlab's Apple M1
machine (board `j274`), emulated by vmlab-hv. It needs a vmlab built from
`next` with vmlab PR #1450. `fetch-deps.sh` builds the boot chain (m1n1,
the J274 tree and U-Boot) and the disk with vmlab's own `hv/scripts`; no
Apple file takes part. It is local-only: vmlab refuses to push a `j274`
template, and the Fedora Remix trademark conditions do not clearly allow
republishing a modified image. It is not part of `just build-arm64`. Build
it with `just fedora-asahi-remix-build`. See `fedora-asahi-remix/README.md`.

| Directory | OS | Store ref |
|---|---|---|
| `fedora-asahi-remix/` | Fedora Asahi Remix 44 (minimal) | `aarch64/fedora-asahi-remix` |
| `macos-27-arm64/` | macOS 27.3.1 | `aarch64/macos-27` |
| `macos-13-arm64/` | macOS 13.5 | `aarch64/macos-13` |

`macos-27-arm64/` builds macOS 27.3.1 on the same machine from a restore image
and keys that you supply. You must only use this template on Apple hardware. You are responsible for following Apple's software licence agreement.

It is local-only, has no `registry` and is not part of `just build-arm64`: vmlab
refuses to push or export it. Build it with `just macos-27-arm64-build`. The
login is `vmlab` / `vmlab123!`. [The template README](macos-27-arm64/README.md)
has the steps from nothing to a desktop.

`macos-13-arm64/` builds macOS 13.5 on the same machine from a restore image
that you supply. It needs no keys. You must only use this template on Apple hardware. You are responsible for following Apple's software licence agreement.

It is local-only in the same way. Build it with `just macos-13-arm64-build`. The
login is `vmlab` / `vmlab123!`. [Its README](macos-13-arm64/README.md) has the
steps from nothing to a desktop.

## Conventions

- Build credentials: user `vmlab`, password `vmlab` (Windows:
  `Administrator` / `vmlab123!`). The published templates do not keep them:
  each clone's first boot sets a password from a `login {}` the lab declares
  for the account, or else a random one stored in the guest
  (`/root/vmlab-password`, or `C:\ProgramData\vmlab\password.txt` on
  Windows). The "Login password" section of each template's README says how
  to read or set it. The templates built from local media (the `iso/`
  Windows and vintage targets), `macos-tahoe`, `macos-27-arm64` and
  `macos-13-arm64` still keep their build credentials.
- The QEMU guest agent is installed and enabled, so lab clones come up
  with the "ready" flag and support `vmlab exec` / `vmlab cp`.
- Versions are pinned; ISO/qcow2 sources carry sha256 sums from the
  vendor's official checksum files. Downloads are cached and verified by
  vmlab under `~/.cache/vmlab/artefacts/`.
- Build VMs get NAT (`nic { nat = true }`) for package installs during
  provisioning.
- Secure Boot is off. Every template that boots UEFI firmware sets
  `secure_boot = false`, so its build and its clones boot without Secure Boot
  on any vmlab version. See
  [ADR 0007](docs/adr/0007-secure-boot-off.md).

## Usage

With [just](https://github.com/casey/just):

```sh
just                    # list recipes
just debian-build       # build one template (skips if already in the store)
just build              # build all x86_64 templates
just debian-arm64-build # build one arm64 template
just build-arm64        # build all arm64 templates (slow under TCG)
```

Or by hand:

```sh
cd debian-13
vmlab template build    # download, install, seal into the local store
vmlab template list     # confirm it landed
```

The `just` build recipes skip a template that is already in the store, in any
version. They look in `vmlab template list --json` and need `jq` for it. To
build it again, remove it with `vmlab template rm <arch>/<name>@<version>`, or
run `vmlab template build` by hand, which never skips. The recipes also run the
`fetch-deps.sh` of a template that has one.

Reference a built template from a lab:

```wcl
vm "box" { template = "x86_64/debian-13" }
```

## Verification

`just ci::check` is the merge bar — everything a change must pass before it
lands. It runs in under a second from a clean checkout, needs no network, and
needs `vmlab`, `git`, `uv`, and the pinned docs CLI. Install the docs CLI once
before running the gate. This setup step needs Cargo and network access:

```sh
just docs-tool-install
```

The docs build and preview use the WCL revision in `.wcl-rev`, installed under
`.scratch/tools/wcl/<revision>/`. Deployment uses the same pin and installer.
The installer leaves host tools unchanged, including config-weave-managed
binaries and `~/.local/share/wcl`. The docs use the `HtmlFundamental` and
`WdocBlock` APIs from that revision; newer WCL releases changed those APIs.

After setup, the gate runs offline:

```sh
just ci                 # list the parts
just ci::check          # the whole gate
just ci::wcl-sync-check # vmlab.wcl matches a regen from the per-template files
just ci::wcl-check      # parse + schema-check every template definition
just ci::examples-check # parse + schema-check every examples/<name>/ lab
just ci::docs-build     # build the docs site (what deploy-site.yml deploys)
```

A single template definition cannot be checked on its own: each one begins
`import <vmlab.wcl>`, a system import that only the `vmlab` binary registers (so
plain `wcl check` fails on all of them), and `vmlab validate` wants a `lab`
block. `ci::wcl-check` therefore validates them through the generated unified
`vmlab.wcl`, which is why `ci::wcl-sync-check` runs first — a per-template edit
that was never regenerated would otherwise go unchecked.

Because the gate builds and downloads nothing, two classes of `vmlab validate`
error are tolerated, and only these: a reference to a **gitignored** local
artefact (the `iso/` media, the `fetch-deps.sh` payloads) and a lab whose
template is **not in this machine's store**. Anything else fails — including a
diagnostic the checker cannot parse.

Building templates is **not** in the gate: hours of runtime, KVM, and
hand-supplied ISOs. Neither is `just docs-data`, which needs GHCR auth and a
network. The `autounattend.xml`, `.ps1` and `.sh` files are not verified by
anything yet.

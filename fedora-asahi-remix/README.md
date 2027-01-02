# fedora-asahi-remix (Apple M1)

Fedora Asahi Remix 44 (minimal) on vmlab's Apple M1 machine: board `j274`,
the Mac mini of 2020, emulated by vmlab-hv on an x86_64 host. Store ref:
`aarch64/fedora-asahi-remix`.

- No Apple file takes part. The disk is the published Fedora Asahi Remix
  package laid out as its installer lays it out, without Apple's steps (no
  APFS stub, no boot policy, no vendor firmware). The machine boots m1n1
  v1.9.9 with a device tree of the J274 and U-Boot 2025.10, all built from
  their pinned open sources, in place of iBoot.
- Credentials: `vmlab` with a password per clone (see
  [Login password](#login-password)), passwordless sudo via wheel. The
  image's first-boot setup (`initial-setup`) is turned off.
- The vmlab guest agent is in the image (on the machine's second serial
  port), so `vmlab exec`, `cp`, `shell`, provisions and `wait_ready` work.
- SELinux stays enforcing, as the image ships it.
- **Local-only, build it yourself.** The definition has no `registry`, and
  vmlab refuses `template push` for a `j274` template. The image is not
  published to ghcr.io/vmlabdev: see [Licence](#licence).

## Requirements

- vmlab built from `next` with vmlab PR #1450 (card #1676, the `j274`
  template build), and its vmlab-hv. Point `vmlab_hv` in
  `~/.config/vmlab/config.wcl` at the vmlab-hv binary, or put it on `PATH`.
- The `linux-aarch64` vmlab agent (`guest/build-agent.sh linux-aarch64` in
  the vmlab checkout) goes in `/usr/local/lib/vmlab/current/guest/agent/linux-aarch64/`
  or, for older installs, `~/.local/share/vmlab/guest/agent/linux-aarch64/`.
  Set `VMLAB_GUEST_ASSET_DIR` to override the guest directory.
- guestfish (libguestfs): the build writes the agent into the image with it.
- For `fetch-deps.sh`: a vmlab checkout (default `../../vmlab`, the sibling
  of this repo, else `VMLAB_SRC`), `unzip`, `mkfs.fat`, `mcopy`, `sfdisk` and
  `fdtput`, and to build the boot chain from source: rustup with `rust-src`,
  clang and make (m1n1), and the Linux kernel build tools (the J274 tree
  comes from a Linux 7.3.7 build).
- No Apple SMC key. vmlab reads `apple_smc_osk` only for the x86 SMC of
  macOS guests.
- About 15 GB free: the package (1.2 GB), its unpacked images and the 7 GB
  disk in `fedora/`, and the build copy.

## Build

```sh
./fetch-deps.sh         # fedora/disk.img and fedora/fedora.macho
vmlab template build    # about 2 minutes
```

`just fedora-asahi-remix-build` from the repo root does both.

`fetch-deps.sh` calls vmlab's own scripts, the ones its Fedora Asahi
acceptance runs (`hv/scripts/asahi-m1n1.sh`, `asahi-linux.sh`,
`asahi-uboot.sh`, `asahi-fedora.sh`); each pins its source by URL and
sha256. With no environment set it builds m1n1, the Linux 7.3.7 kernel of
the stage z12 (for its J274 tree) and U-Boot in
`~/.cache/vmlab-templates/fedora-asahi-remix`; the kernel build is the long
step. To reuse files already built, for example the `.ci-cache/asahi-g1`
directory of vmlab's `just ci::hv-gate`, give all three:

```sh
g=<vmlab ci cache>/asahi-g1
ASAHI_M1N1=$g/m1n1/m1n1-1.9.9/build/m1n1.macho \
ASAHI_DTB=$g/linux-z12/t8103-j274.dtb \
ASAHI_UBOOT=$g/u-boot/u-boot-nodtb.bin.gz \
FEDORA_ASAHI_PACKAGE=$g/fedora/fedora-44-minimal-202612011600.zip \
  ./fetch-deps.sh
```

The package is `fedora-44-minimal-202612011600.zip`. The Fedora Asahi
installer lists only its newest builds, so the pinned URL works for some
days after that date only. After that, give a kept copy with
`FEDORA_ASAHI_PACKAGE`, or move the pin in vmlab's `asahi-fedora.sh`.

The build writes the agent into the image's root (its btrfs `root`
subvolume) with guestfish, boots the machine to the agent, runs
`scripts/install.ws` (the `vmlab` account, `initial-setup` off, and the
image's first-boot swap file off: it wants 8 GiB and the root has 5 GiB) and
seals. The store keeps the m1n1 Mach-O beside the disk as `m1n1.macho`.

## Start it

```sh
cd ../examples/fedora-asahi-remix
vmlab up --wait
vmlab exec mac -- cat /etc/fedora-release
vmlab console mac        # the display: a text console with the login prompt
```

A lab VM on the template is a plain `vm` block: the board, the m1n1 Mach-O
and the eight cores are inherited. A `j274` VM takes up to eight vCPUs and
8 or 16 GiB, one NIC, and no second disk, CD-ROM, `media`, `gpu {}`, audio
or `usb`.

## What to expect

Measured on helios (x86_64, vmlab `c1287c1f3`, vmlab-hv), 2026-12-06:

| What | Result |
|---|---|
| `vmlab template build` (after `fetch-deps.sh`) | 114 s and 124 s |
| `vmlab up --wait` of a clone to agent ready | 72 s and 73 s |
| Guest boot (`systemd-analyze`) | 63.5 s: kernel 4.2 s, initrd 24.7 s, userspace 34.6 s |
| `head -c 1GiB /dev/zero \| sha256sum` in the guest | 4.1 s and 4.2 s |

The display shows `fedora login:` on tty1 by the time the clone is ready.
The network comes up a few seconds after the agent, when the boot finishes.

## Devices

| Device | State | Evidence |
|---|---|---|
| Disk | Works: the internal NVMe (`nvme0n1`, 6.6 GB: ESP, `/boot`, a 5.1 GB btrfs root) | vmlab phase asahi Z11 and Z16, this clone check |
| Network | Works: one NIC, the LAN7800 USB adapter (`enu1`) on type C port 0; DHCP and outbound HTTPS on a NAT segment | Z14, this clone check |
| Display | Works as the boot framebuffer (`/dev/dri/card0`, simpledrm): text console. No GPU and no 3D | Z17, this clone check |
| Keyboard and pointer | Work: a USB keyboard and a USB tablet, with the display | Z17, this clone check |
| Serial console | Works (`ttySAC0`); the agent uses the second port | Z15, Z16 |
| USB pass-through, audio, a second disk, CD-ROM, `media` | Not available on a `j274` VM: vmlab refuses them | vmlab `lab-file-vm` reference |

## Known limits

- Emulated: every instruction runs on vmlab-hv's aarch64 emulator on the
  x86_64 host, so CPU-bound work is much slower than on a real M1.
- The root file system is small (5.1 GB, 3.4 GB free). The template does not
  grow the disk.
- No GPU acceleration: the display is a framebuffer text console.
- Clones keep the image's host name `fedora`.
- Local-only: no registry pull. Each host builds its own copy.

## Login password

Each clone gets its own password for `vmlab` at its first boot
(`scripts/firstboot.ws`), before the clone is reported ready, so no lab
starts with the build password.

- To choose the password, declare a login for the account on the machine in
  the lab file: `login "vmlab" { user = "vmlab" password = "..." }`.
- An account without a declared password gets a random 20-character
  password. Read it with `vmlab exec <vm> -- cat /root/vmlab-password`.

## Licence

The template is not pushed to ghcr.io/vmlabdev. The image in the store is a
modified Fedora Asahi Remix (the vmlab agent and the account added), and
redistributing it is not clearly allowed: the
[Fedora trademark guidelines](https://docs.fedoraproject.org/en-US/legal/trademarks/)
allow the "Fedora Remix" name only under conditions, with the distributor's
own brand more prominent, and the [Remix page](https://fedoraproject.org/wiki/Remix)
asks for the Fedora logos and release packages to be replaced. The GPL
packages would also need a source offer. Building locally from the published
package avoids all three.

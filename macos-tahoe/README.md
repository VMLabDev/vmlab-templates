# macos-tahoe

macOS Tahoe 26 for Intel, the final Intel macOS, on vmlab's `macos` profile.
The template carries the vmlab agent and nothing else.

You must only use this template on an Intel Mac. You are responsible for following Apple's software licence agreement.

- Credentials: `vmlab` / `vmlab`, an administrator. The login window shows on
  every boot; there is no auto-login.
- The agent runs as root under launchd (`dev.vmlab.agent`). It serves `exec`,
  `cp`, `shell`, metrics and the clipboard; the clipboard needs someone logged
  in at the console. Clones turn ready on its handshake.
- SSH (Remote Login) is off, as macOS ships it. The template has no SSH host
  keys.
- Each clone's first boot sets its ComputerName, LocalHostName and HostName to
  its VM's name. If sshd is on by then, it also regenerates the host keys.
- The Keyboard Setup Assistant does not appear: the build records QEMU's USB
  keyboard as an ANSI keyboard.
- Screen 1280x800 (OpenCore's GOP mode on VMware SVGA). There is no 3D: Apple
  ships no virtio GPU driver for x86.
- The template is local-only and has no `registry`. Build it on the host
  that runs it.

## Requirements

- vmlab with the `macos` profile, the macOS agent (`macos/` on the VMLAB
  bootstrap ISO), and a vmlab-hv from vmlab PR #661 or later. The build needs
  three vmlab-hv changes: the MSRs macOS reads are answered (#603), the USB
  keyboard works in the firmware and OpenCore (#637), and AHCI commands run
  off the vCPU thread (#661). Without the last one macOS panics with an IPI
  timeout during the install. vmlab selects vmlab-hv for a macOS VM by
  itself, for the build VM and for clones.
- KVM. The host needs no `kvm.ignore_msrs` setting: vmlab-hv answers XNU's
  Intel MSR reads in user space, for macOS guests only.
- About 13 GB of downloads, about 1 GB of it cached in `../iso/`, and about 40
  GB free for the build disk.

## Build

```sh
./fetch-deps.sh         # Apple's recovery image and OpenCore, staged
vmlab template build    # about 50 minutes
```

`just macos-tahoe-build` from the repo root does both.

`fetch-deps.sh` stages three things, all gitignored:

| Path | What |
|---|---|
| `bootdisk/` | The build's FAT boot disk: OpenCore with the `build` config, and Apple's recovery image under `com.apple.recovery.boot/`. |
| `setup/EFI/` | OpenCore with the `disk` config, for the installed disk's ESP. `setup/` is the MACSETUP ISO, and `recovery.sh` and the keyboard plist beside it are tracked. |
| `opencore/smbios.conf` | The iMac20,1 serial, board serial, UUID and ROM. These are generated once with macserial and kept, so a rebuild keeps the same identity. |

The recovery image is what `../iso/fetch-macos-tahoe.sh` downloads from
Apple's Internet Recovery service. The script checks it against Apple's
RSA-signed chunklist.

OpenCore is acidanthera's OpenCorePkg 1.0.8 release, pinned by sha256 in
`fetch-deps.sh`. `opencore/mkconfig.py` writes both configs from that
release's own `Sample.plist`, and the release's `ocvalidate` checks them.
To bump OpenCore, change `OC_VERSION` and `OC_SHA256`.

## How the build works

The build VM boots OpenCore from the FAT boot disk. `scripts/install.ws`
drives the picker and the Recovery Terminal over the screen. A fresh macOS
has no unattended hook, so the work inside Recovery is done by
`setup/recovery.sh`, run from the MACSETUP ISO:

1. **Install.** The build boots the recovery image (`NO NAME (dmg)` in the
   picker), opens Utilities > Terminal and runs `recovery.sh install`. That
   erases the largest internal disk to APFS and runs the Recovery's own
   `startosinstall`. `startosinstall` downloads Tahoe from Apple (about 12 GB),
   reboots into the installer, and installs. The build waits for Setup
   Assistant's first screen. This took about 40 minutes on a fast
   connection.
2. **Finish.** The build resets the VM into the recovery image again and runs
   `recovery.sh finish`, which does three things:
   - It runs the VMLAB ISO's `macos/install.sh --user vmlab --password vmlab`,
     which installs the agent, skips Setup Assistant, and creates the account
     on first boot.
   - It writes `/Library/Preferences/com.apple.keyboardtype.plist`.
   - It copies OpenCore with the `disk` config into the disk's own EFI system
     partition.
3. **First boot.** The build resets the VM into the installed system. That
   boot goes through the ESP's OpenCore, which is the path a clone takes. The
   build then waits for the agent's handshake, checks the version, the
   account and the keyboard setting, and gives the machine a generic name.
   It zeroes the free space (about 5 minutes) so that the sealed image does
   not carry the deleted 12 GB download. That makes the image about 18 GB
   instead of 37 GB. vmlab then shuts the machine down and seals the disk.

The FAT boot disk and the MACSETUP ISO are build-only. A clone has one disk,
boots with a fresh UEFI VARS, and finds OpenCore in that disk's ESP.

### OpenCore configuration

The two configs differ only in what the picker lists. Everything else is set
by `mkconfig.py`:

- **Kexts and ACPI tables:** none. QEMU's `isa-applesmc` is a real SMC, and
  macOS drives AHCI, virtio-net and the GOP framebuffer natively.
- **CPU:** `ProvideCurrentCpuInfo`, for the MSR 0x35 KVM does not provide, and
  `DummyPowerManagement`.
- **SMBIOS:** iMac20,1, a model Tahoe supports, with the generated serials.
- **Security:** `SecureBootModel = Disabled`. A VM has no T2 chip, and the
  SMBIOS is not one Apple personalises. SIP stays on.
- **Picker:** the text picker (`Builtin`), shown for 5 seconds before it boots
  the default entry. The build reads it by image match: tesseract misreads its
  font. The reference crops are in `scripts/images/`.
- **`build` config:** `ScanPolicy = 0` and auxiliary entries shown, so the
  recovery image on the FAT disk is listed.
- **`disk` config (the clone's):** APFS and HFS+ only (`ScanPolicy = 0x301`),
  auxiliary entries hidden.
  - A fresh VARS puts the firmware's boot option for the disk itself first in
    `BootOrder`. Listed, that option would be the default, and OpenCore would
    boot into itself and stop at "Timeout". Hidden, the default falls to
    Macintosh HD.
  - To reach Recovery on a clone, press a key during the countdown, then
    space.

### The shutdown hang

During vmlab's macOS spikes on an AMD host (Ryzen 9 9950X), Tahoe sometimes panicked on the
way down. The panic handler then spun every vCPU and the guest never reset.
That happened on about 2 of 5 shutdowns or reboots. Those spikes used
OSX-KVM's OpenCore, which also loads Lilu, VirtualSMC and WhateverGreen.

With this template's kext-free config, no hang was seen. The builds and
clones were checked over 25 guest shutdowns and reboots, plus the
installer's own reboots in two builds. The cause was never isolated, so the
build still guards against the hang:

- The build never asks the guest to reboot. Stages 2 and 3 start with a host
  reset: a QEMU quit, which flushes the block caches, then a fresh start.
  Before its reset, stage 2 syncs and unmounts the disk.
- During the install, the build watches the screen. While Recovery
  downloads, it prints a heartbeat line every 20 seconds. If the screen stays
  the same for 10 minutes, the build resets the VM and points OpenCore back
  at the installer.
- If the agent does not answer within 20 minutes of the first boot, the build
  resets the VM once.

The final shutdown is vmlab's stop ladder: the agent's shutdown, then ACPI,
then a QEMU quit. The ladder ends a hung guest within about a minute. The same
ladder ends a hung `vmlab down` on a clone.

## Versions

`version = "26.7"`. `startosinstall` installs whatever Tahoe build Apple
serves on the day, and the build fails unless `sw_vers` says 26.x. The
recovery image is pinned by Apple product ID in `../iso/fetch-macos-tahoe.sh`.

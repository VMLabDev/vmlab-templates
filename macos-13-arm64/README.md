# macos-13-arm64

macOS 13.5 on vmlab's Apple M1 machine, the Mac mini of 2020 (board `j274`),
on the `macos-m1` profile.

You must only use this template on Apple hardware. You are responsible for following Apple's software licence agreement.

- **Login:** `vmlab` / `vmlab123!`, an administrator. This password is public:
  everyone who reads this page knows it. To use another one, change `password`
  in the `login` block of `vmlab.wcl` before the build. After the build it
  cannot be changed in the guest.
- **Local only:** the template has no `registry`. vmlab marks it
  `apple-derived` and refuses to push or export it. Build it on the host that
  runs it.
- **You supply** the restore image of macOS 13.5. It needs no keys. This
  repository does not have the image, and the build makes no request to Apple.
- **Settings:** the build has no network and makes no Apple account. FileVault,
  analytics, automatic updates, location services and Siri are off.

## What you need

| | |
|---|---|
| Host | x86_64 Linux |
| Host GPU | Vulkan 1.3, and the driver must take the memory of the VM (step 2 checks both) |
| Memory | 20 GiB available |
| Disk | 13 GB for the restore image and 60 GB for the build, which took 37 GB at its peak in a measured run. The finished template takes about 18 GB |
| Programs | `git`, `curl`, `vulkaninfo`, and [`just`](https://github.com/casey/just) if you want the recipes |
| vmlab | v0.53.0-alpha or newer, with `vmlab-hv` from the same version |
| A Mac | any model, with an internet connection and 14 GB free, for steps 3 and 4 only |

Time: the download on the Mac, then about 30 to 45 minutes for the build and
about 3 to 5 minutes from `vmlab up` to the desktop.

## From nothing to a desktop

No command below asks a question, except `sudo` and `scp` when they need a
password. Run them on the Linux host unless the step says otherwise.

### 1. Get vmlab and this repository

v0.53.0-alpha is published without a signature, so its installation needs
`--insecure-skip-signature`. The installer then checks the files against the
`SHA256SUMS` of the release only, which does not prove who made them. For a
later release that is signed, leave that option out and have
[`cosign`](https://vmlab.io/manual/gs_install) on the `PATH`.

```sh
VERSION=0.53.0-alpha
ASSET="vmlab-hv-$VERSION-linux-x86_64.tar.gz"
curl -fsSL https://vmlab.io/install.sh | sh -s -- --version "$VERSION" --no-fastpath --insecure-skip-signature
cd "$(mktemp -d)"
curl -fsSL https://vmlab.io/install.sh | sh -s -- --version "$VERSION" --insecure-skip-signature --fetch "$ASSET"
mkdir -p ~/.local/opt
tar -xzf "$ASSET" -C ~/.local/opt
# Look in /usr/local/bin first, then in the older per-user install.
export PATH="/usr/local/bin:$HOME/.local/bin:$HOME/.local/opt/vmlab-hv-$VERSION-linux-x86_64/bin:$PATH"
git clone https://github.com/VMLabDev/vmlab-templates.git ~/vmlab-templates
```

Add the `export` line, with the version written out, to the profile of your
shell, so that a new terminal finds both programs. Then check:

```sh
vmlab --version
command -v vmlab-hv
ls ~/vmlab-templates/macos-13-arm64
```

It worked when the version is 0.53.0-alpha or newer, `vmlab-hv` has a path,
and the folder has a `vmlab.wcl`. The installer may name `remote-viewer` as
missing. This template does not need it: `vmlab-hv` has its own viewer. The
manual page [Install](https://vmlab.io/manual/gs_install) has more on each step.

### 2. Check the host

```sh
uname -m
vulkaninfo --summary | grep -E 'deviceName|apiVersion'
free -g
df -h ~
cat /sys/module/udmabuf/parameters/size_limit_mb
```

The host is good when you see:

- `x86_64`,
- a GPU with `apiVersion` 1.3 or higher that is not `llvmpipe`,
- 20 or more in the column `available`,
- 73 GB or more available on the disk,
- 8192 or more in the last line. NVIDIA's driver does not need this limit. For
  every other GPU raise it:

```sh
echo 8192 | sudo tee /sys/module/udmabuf/parameters/size_limit_mb
echo 'w /sys/module/udmabuf/parameters/size_limit_mb - - - - 8192' | sudo tee /etc/tmpfiles.d/udmabuf.conf
```

With more than one GPU, name the one that vmlab must use in
`~/.config/vmlab/config.wcl`. `lspci -D | grep -E 'VGA|3D|Display'` shows the
address of each one. Without this file, make it with these lines. With one, add
only the `gpu` line, outside the block `host`:

```wcl
import <vmlab-host.wcl>

gpu "main" { address = "0000:03:00.0" default = true }
```

[Host configuration](https://vmlab.io/manual/guide_host) names the GPUs that
macOS 13.5 was shown to work on.

### 3. On the Mac: get the restore image

```sh
curl -fLO https://raw.githubusercontent.com/VMLabDev/vmlab/main/scripts/macos-image-keys.pl
perl macos-image-keys.pl 13.5
```

The script downloads 12.9 GB from Apple and checks the file. If the download
stops, run it again: it goes on where it stopped. It worked when it says
`macOS 13.5 has no encrypted image, so vmlab needs no key.` and
`Wrote pmp_clpc_name to vmlab-image-keys-13.5.wcl`. These two files are then in
the folder:

- `macos-13.5-restore.ipsw`
- `vmlab-image-keys-13.5.wcl`, which has the one value `pmp_clpc_name` and no key

`pmp_clpc_name` may stay empty: macOS then starts and works, but it uses only
the first four of the eight virtual CPUs, and the build begins with a warning
that says so. When the script warns that it did not find the value, it writes no
second file. Go on without it: leave out the commands of step 4 that name
`vmlab-image-keys-13.5.wcl`, and step 5.

The manual page [macOS image keys](https://vmlab.io/manual/guide_macos_image_keys)
says what the script does and what Apple sees.

### 4. On the Mac: copy the files to the Linux host

Put the name of your Linux host in the first line. `scp` needs a login with an
SSH key, or it asks for the password.

```sh
HOST=user@linux-host
scp macos-13.5-restore.ipsw "$HOST":vmlab-templates/iso/
```

If the script wrote `vmlab-image-keys-13.5.wcl`, copy it too and remove it from
the Mac:

```sh
scp vmlab-image-keys-13.5.wcl "$HOST": &&
  rm vmlab-image-keys-13.5.wcl
```

A restore image that is on the Linux host already can be a link instead:
`ln -s /path/to/restore.ipsw ~/vmlab-templates/iso/macos-13.5-restore.ipsw`.

Then on the Linux host:

```sh
ls -lhL ~/vmlab-templates/iso/macos-13.5-restore.ipsw
ls -l ~/vmlab-image-keys-13.5.wcl
```

It worked when the image has 13G and, if you copied it, the second file is
listed.

### 5. Put the value into the host configuration

```sh
~/vmlab-templates/macos-13-arm64/add-host-value.sh ~/vmlab-image-keys-13.5.wcl
rm ~/vmlab-image-keys-13.5.wcl
```

It worked when it says `Made` or `Added`, `pmp_clpc_name` and the name of the
file `~/.config/vmlab/config.wcl`, or that the file has this value already. The
script keeps what the file has and does not show the value. The file then has
this form:

```wcl
import <vmlab-host.wcl>

host {
  apple {
    pmp_clpc_name = "<3 characters>"
  }
}
```

Keep this file private. [Host configuration](https://vmlab.io/manual/ref_host)
describes the block `apple`.

### 6. Build the template

```sh
cd ~/vmlab-templates/macos-13-arm64
vmlab template build
```

`just macos-13-arm64-build` from the root of the repository starts the same
build.

This takes about 30 to 45 minutes. A run on a 16-core desktop CPU, without
`pmp_clpc_name` and with no boot tried again, took 33 minutes. The build checks
the image, makes the disk (8 minutes in that run), and boots macOS three times
without a network: to make the user (7 minutes), to log the user in once (13
minutes), and to turn updates and analytics off (2 minutes). Then it writes the
template (2 minutes). For long stretches the log only counts processes. A boot
that panics or stops is tried again by itself: each boot gets three tries. Such
a boot can wait up to 50 minutes before the next try, so let the build run. It
worked when the last line begins with:

```
installed aarch64/macos-13@13.5.0
```

Check it with `vmlab template list`: it has a line with `aarch64`, `macos-13` and
`13.5.0`. The last number grows by one when you build again. To stop a build,
run `vmlab template stop macos-13`. A build that fails or is stopped leaves
nothing in the template store.

### 7. Start the example lab

```sh
cd ~/vmlab-templates/examples/macos-13-arm64
vmlab up
```

It worked when the last line is `lab "macos-13-arm64" is up`. That takes less
than a minute, and macOS then goes on starting: the login window comes 1 to 4
minutes after the start. The restore image is not needed any more after the
build.

### 8. Log in

With a viewer on the screen of the VM:

```sh
vmlab console guest
```

Type `vmlab123!` at the login window and press Enter.

Without a viewer, wait until the login window is there, and send the keys. The
first line says `has not answered yet` until macOS has started, and then prints
a number:

```sh
until vmlab exec guest -- pgrep -x loginwindow; do sleep 5; done
sleep 120
for key in v m l a b 1 2 3 shift-1 enter; do vmlab vm sendkeys guest "$key"; done
sleep 30
vmlab exec guest -- stat -f %Su /dev/console
vmlab vm screenshot guest ~/desktop.png
```

It worked when `stat` says `vmlab` and not `root`. While it says `root`, wait a
minute and send the keys again. The desktop with the Dock follows 1 to 2
minutes after the login: take the picture again when it is not there yet.

macOS can restart by itself in the first minutes. The login window then comes
back, and `stat` says `root` or the agent does not answer for a while. Log in
again in the same way.

### Stop and remove

```sh
cd ~/vmlab-templates/examples/macos-13-arm64
vmlab down                                    # shut the VM down, keep its disk
vmlab destroy                                 # remove the VM
vmlab template rm aarch64/macos-13@13.5.0     # remove the template
```

## Known limits

- Without `pmp_clpc_name` macOS counts eight CPUs but uses only four, and the
  build is slower and may need more tries.
- The example lab has a closed network: the guest reaches the lab and nothing
  outside it.
- The password cannot be changed in the guest, and FileVault, encrypted volumes
  and the protected items of the keychain do not work.
- The guest is slow for the first minutes after each login.
- Some icons of the Dock can be blank in the first start on a host, while the
  GPU driver compiles shaders.
- There is no sound unless the VM sets `audio = true`, and it can have breaks.
- Online snapshots are refused. Offline snapshots work.
- Some starts end in a panic of the guest in the first minutes, also after the
  login. macOS then restarts by itself in the running VM. If it does not come
  back, start the VM again with `vmlab down` and `vmlab up`.

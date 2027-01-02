# macos-27-arm64

macOS 27.3.1 on vmlab's Apple M1 machine, the Mac mini of 2020 (board `j274`),
on the `macos-m1` profile.

You must only use this template on Apple hardware. You are responsible for following Apple's software licence agreement.

- **Login:** `vmlab` / `vmlab123!`, an administrator. This password is public:
  everyone who reads this page knows it. To use another one, change `password`
  in the `login` block of `vmlab.wcl` before the build. After the build it
  cannot be changed in the guest.
- **Local only:** the template has no `registry`. vmlab marks it
  `apple-derived` and refuses to push or export it. Build it on the host that
  runs it.
- **You supply** the restore image of macOS 27.3.1, the keys of its encrypted
  images and two values, all of which one script gets on a Mac (step 3). This
  repository has none of them, and the build makes no request to Apple.

## What you need

| | |
|---|---|
| Host | x86_64 Linux with glibc 2.39 or newer, such as Ubuntu 24.04 |
| Host GPU | Vulkan 1.3, and the driver must take the memory of the VM (step 2 checks both) |
| Memory | 20 GiB available |
| Disk | 26 GB for the restore image and 60 GB for the build. The finished template takes about 20 GB |
| Programs | `git`, `curl`, `tesseract` with its English data, `vulkaninfo`, and [`just`](https://github.com/casey/just) and `jq` if you want the recipes. A VNC viewer such as `remote-viewer` (package `virt-viewer`) if you want to see the screen of the VM: step 7 also has a way without one |
| vmlab | v0.53.0-alpha or newer, with `vmlab-hv` from the same version |
| A Mac | with an internet connection and 27 GB free, for step 3 only |

Time: the download on the Mac, then 1 to 2 hours for the build and about 5 minutes
from `vmlab up` to the desktop, or up to 12 minutes on a busy host.

## From nothing to a desktop

No command below asks a question, except `sudo` and `scp` when they need a
password. Run them on the Linux host unless the step says otherwise.

### 1. Get vmlab and this repository

```sh
VERSION=0.53.0-alpha
ASSET="vmlab-hv-$VERSION-linux-x86_64.tar.gz"
curl -fsSL https://vmlab.io/install.sh | sh -s -- --version "$VERSION" --insecure-skip-signature --no-fastpath
cd "$(mktemp -d)"
curl -fsSL https://vmlab.io/install.sh | sh -s -- --version "$VERSION" --insecure-skip-signature --fetch "$ASSET"
mkdir -p ~/.local/opt
tar -xzf "$ASSET" -C ~/.local/opt
# Look in /usr/local/bin first, then in the older per-user install.
export PATH="/usr/local/bin:$HOME/.local/bin:$HOME/.local/opt/vmlab-hv-$VERSION-linux-x86_64/bin:$PATH"
git clone https://github.com/VMLabDev/vmlab-templates.git ~/vmlab-templates
```

v0.53.0-alpha has no signature, so the installer refuses it without
`--insecure-skip-signature`. It still checks each file against the `SHA256SUMS`
of the release, but nothing proves who made that list. For a release with a
signature, leave the option out and put `cosign` v2.6.1 on your `PATH`.
`--no-fastpath` leaves out an optional network helper that asks for `sudo`.

The `export` line holds for this terminal only. Add it to the startup file of
your shell, with the version in place of `$VERSION`. The manual page
[Install](https://vmlab.io/manual/gs_install) has more on each step.

```sh
vmlab --version
command -v vmlab-hv
ls -d ~/vmlab-templates/macos-27-arm64
```

It worked when the version is 0.53.0-alpha or newer, `vmlab-hv` has a path, and
the folder is listed.

### 2. Check the host

```sh
uname -m
vulkaninfo --summary | grep -E 'deviceName|apiVersion'
tesseract --list-langs
free -g
df -h ~
cat /sys/module/udmabuf/parameters/size_limit_mb
```

The host is good when you see:

- `x86_64`,
- a GPU with `apiVersion` 1.3 or higher that is not `llvmpipe`,
- `eng` in the list of languages,
- 20 or more in the column `available`,
- 86 GB or more available on the disk,
- 8192 or more in the last line. NVIDIA's driver does not need this limit. For
  every other GPU raise it:

```sh
echo 8192 | sudo tee /sys/module/udmabuf/parameters/size_limit_mb
echo 'w /sys/module/udmabuf/parameters/size_limit_mb - - - - 8192' | sudo tee /etc/tmpfiles.d/udmabuf.conf
```

With one GPU, go on with step 3. With more than one, tell vmlab which one to use,
else it warns and takes the first one of the host. Find its address:

```sh
lspci -D | grep -Ei 'vga|3d|display'
```

Then put this block into `~/.config/vmlab/config.wcl`, with your address. Make
the folder and the file when they are not there. When the file has the `import`
line already, add only the `gpu` line:

```wcl
import <vmlab-host.wcl>

gpu "main" { address = "0000:01:00.0" default = true }
```

Step 4 keeps this block. The page
[Host configuration](https://vmlab.io/manual/guide_host) has more on it. This
template was built and logged in on an NVIDIA GeForce RTX 5090. The page names
the GPUs that macOS 13.5 was shown to work on.

### 3. On the Mac: get the restore image, the keys and the values

```sh
curl -fLO https://raw.githubusercontent.com/VMLabDev/vmlab/main/scripts/macos-image-keys.pl
perl macos-image-keys.pl 27.3.1
```

The script downloads 25.7 GB from Apple and checks the file. If the download
stops, run it again: it goes on where it stopped. It worked when it ends without
an error or a warning, and its line that begins with `Wrote` names all four:
`pmp_clpc_name`, `dcp_interface`, `the key of "system"` and
`the key of "os-cryptex"`. These two files are then in the folder:

- `macos-27.3.1-restore.ipsw`
- `vmlab-image-keys-27.3.1.wcl`

If the script warned about `pmp_clpc_name`, move `vmlab-image-keys-27.3.1.wcl`
away and run the script again, else macOS uses four of its eight CPUs. Do the
same after an error about `dcp_interface`: without it macOS 27.3.1 has no
display, and vmlab refuses the build. The script never overwrites that file,
and it does not download the image again.

Now copy both files to the Linux host. Put the name of your host in the first
line. `scp` needs a login with an SSH key, or it asks for the password.

```sh
HOST=user@linux-host
scp macos-27.3.1-restore.ipsw "$HOST":vmlab-templates/iso/ &&
  scp vmlab-image-keys-27.3.1.wcl "$HOST": &&
  rm vmlab-image-keys-27.3.1.wcl
```

The manual page [macOS image keys](https://vmlab.io/manual/guide_macos_image_keys)
says what the script does and what Apple sees.

### 4. On the Linux host: put the file into the host configuration

A restore image that is on the host already need not be copied. Make a link to it:
`ln -s /path/to/restore.ipsw ~/vmlab-templates/iso/macos-27.3.1-restore.ipsw`.

```sh
ls -lhL ~/vmlab-templates/iso/macos-27.3.1-restore.ipsw
~/vmlab-templates/macos-27-arm64/add-image-keys.sh ~/vmlab-image-keys-27.3.1.wcl &&
  rm ~/vmlab-image-keys-27.3.1.wcl
```

It worked when the image has 24G and the script names these four, each with
`added` or `kept` in front, or says that the configuration has everything
already:

```
added pmp_clpc_name
added dcp_interface
added image_key "27.3.1" "system"
added image_key "27.3.1" "os-cryptex"
```

The script shows no key and no value. It keeps what
`~/.config/vmlab/config.wcl` has. When that file has another value for one of
the four, the script names it and changes nothing: compare the two, remove the
wrong one and run the script again. The file then has this form:

```wcl
import <vmlab-host.wcl>

host {
  apple {
    pmp_clpc_name = "<3 characters>"
    dcp_interface = "<8 hexadecimal digits>"
    image_key "27.3.1" "system" { key = "<44 characters>" }
    image_key "27.3.1" "os-cryptex" { key = "<44 characters>" }
  }
}
```

Keep this file private.

### 5. Build the template

```sh
cd ~/vmlab-templates/macos-27-arm64
vmlab template build
```

Each run builds again, also when the template is there already.
`just macos-27-arm64-build` from the root of the repository does the same, but
it skips a template that is there already.

This takes 1 to 2 hours and up to 60 GB of disk space. The build checks the image
and the keys, makes the disk, boots macOS two times without a network, makes
the user, answers the pages of the setup and logs the user in once. For long
stretches the log only counts processes. A boot that panics or stops is tried
again by itself, three times at most. Such a boot can wait up to 50 minutes
before the next try, so let the build run. It worked when the last line begins with:

```
installed aarch64/macos-27@27.3.1.0
```

Check it with `vmlab template list`: it has a line with `aarch64`, `macos-27` and
`27.3.1.0`. To stop a build, run `vmlab template stop macos-27`. A build that fails or is stopped leaves nothing
in the template store.

### 6. Start the example lab

```sh
cd ~/vmlab-templates/examples/macos-27-arm64
vmlab up
```

It worked when the last line is `lab "macos-27-arm64" is up`. That takes a few
seconds, and macOS then goes on starting: the login window comes 1 to 4 minutes
later. The restore image is not needed any more after the build.

### 7. Log in

With a viewer on the screen of the VM:

```sh
vmlab console guest
```

The login window shows the name `vmlab` and a field for the password. Type
`vmlab123!` and press Enter, also when nothing shows in the field while you
type.

Without a viewer, wait until the login window is there, and send the keys:

```sh
until vmlab exec guest -- pgrep -x loginwindow; do sleep 5; done
sleep 120
for key in v m l a b 1 2 3 shift-1 enter; do vmlab vm sendkeys guest "$key"; done
sleep 30
vmlab exec guest -- stat -f %Su /dev/console
vmlab vm screenshot guest ~/desktop.png
```

The first line waits for the login window. It is normal that it prints `has not
answered yet` some times before a number ends it. When it still waits after 10
minutes, stop it with Ctrl+C, run `vmlab vm restart guest` and start again with
the first line.

It worked when `stat` says `vmlab` and not `root`. While it says `root`, wait a
minute and send the keys again.

The desktop comes later than the login: after about 2 minutes, or up to 8 minutes
on a busy host. Until then the screen still shows the login window, or a black
background with the Dock. Do not type the password again when `stat` says
`vmlab`. Take the picture again later when `~/desktop.png` has no desktop yet.

A window can say that a program such as `logd` experienced a problem. Click
`Don't Send`. macOS goes on working. The guest is slow for the first 10 to 20
minutes after the login.

### Stop and remove

```sh
cd ~/vmlab-templates/examples/macos-27-arm64
vmlab down                                    # shut the VM down, keep its disk
vmlab destroy                                 # remove the VM
vmlab template rm aarch64/macos-27@27.3.1.0   # remove the template
```

## Known limits

- Without `dcp_interface` there is no display, so no build and no login.
- Without `pmp_clpc_name` macOS uses four of its eight CPUs.
- Without `sep_session` the widgets of the desktop stay empty. It is optional,
  and [Templates](https://vmlab.io/manual/guide_templates) describes it.
- The guest works hard for the first 10 to 20 minutes after each login.
- The example lab has a closed network: the guest reaches the lab and nothing
  outside it.
- macOS 27.3.1 goes on searching for updates when a `nic` of the VM reaches the
  internet. Downloads and installations of updates are off.
- The password cannot be changed in the guest, and FileVault, encrypted volumes
  and the protected items of the keychain do not work.
- Some icons of the Dock can be blank after the first login.
- macOS starts a moving screen saver after 20 minutes without input, which keeps
  the CPUs busy.
- There is no sound unless the VM sets `audio = true`, and it can have breaks.
- Online snapshots are refused. Offline snapshots work.
- Some starts end in a panic of the guest in the first minutes. Start the VM
  again with `vmlab vm restart guest`.

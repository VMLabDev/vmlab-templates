// Build provision for the fedora-asahi-remix template. The image reads no
// cloud-init seed, so this makes what cloud-init makes on the other Fedora
// templates: the account vmlab (wheel, passwordless sudo) with the build
// password vmlab, which each clone's first boot replaces. It also turns off
// the image's first-boot setup (initial-setup), which would otherwise wait on
// the serial console for someone to create an account, and the image's
// first-boot swap file (asahi-setup-swap-firstboot), which wants 8 GiB and
// fails on this disk's 5 GiB root, leaving every clone `degraded` (the clone
// swaps to zram as the image sets up). The build shuts the VM down and seals
// it afterwards.

use vmlab

fn setup_script() -> string {
    "set -e; if ! id vmlab >/dev/null 2>&1; then useradd -m -G wheel -s /bin/bash vmlab; fi; echo vmlab:vmlab | chpasswd; umask 077; echo 'vmlab ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/90-vmlab; chmod 0440 /etc/sudoers.d/90-vmlab; restorecon -F /etc/sudoers.d/90-vmlab || true; systemctl disable initial-setup.service || true; systemctl disable asahi-setup-swap-firstboot.service || true; rm -f /.unconfigured; sync; cat /etc/fedora-release; uname -r"
}

fn provision(lab: Lab) -> Result[unit, string] {
    let vm = lab.vm("build")?

    lab.log("waiting for the guest agent...")
    vm.wait_ready(1800)?
    let r = vm.exec_timeout("/bin/sh", ["-c", setup_script()], 300)?
    if r.exit_code != 0 {
        return Err(fmt("the account setup exited {}: {}", r.exit_code, r.stderr.trim()))
    }
    lab.log("account vmlab made, initial-setup off: " + r.stdout.trim())
    Ok(())
}

fn main(lab: Lab) {
    // `expect` drops the Err payload, so the cause rides the message.
    match provision(lab) {
        Ok(u)  => u,
        Err(e) => {
            let failed: Result[unit, string] = Err(e)
            failed.expect("fedora-asahi-remix build failed: " + e)
        },
    }
}

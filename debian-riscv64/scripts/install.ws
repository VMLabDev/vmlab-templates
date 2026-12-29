// Build provision for the debian-13 (riscv64) template. The generic image
// boots straight into cloud-init, which installs the vmlab guest agent (VMLAB bootstrap ISO) — so
// "the agent answers" doubles as "cloud-init got far enough". We then block
// on `cloud-init status --wait` so the image is only sealed after first-boot
// configuration fully finished. The build shuts the VM down gracefully
// after the provision returns.

use vmlab

fn provision(lab: Lab) -> Result[unit, string] {
    let vm = lab.vm("build")?

    lab.log("waiting for the guest agent (cloud-init installs it on first boot)...")
    vm.wait_ready(1500)?
    lab.log("guest agent is up")

    let r = vm.exec_timeout("cloud-init", ["status", "--wait"], 1800)?
    lab.log("cloud-init finished: " + r.stdout)

    // Cloud-init matched the build NIC by MAC. Clones have new MACs and
    // may have multiple Ethernet interfaces (eth* or predictable en* names).
    let config = "network:\n  version: 2\n  ethernets:\n    ethernet:\n      match:\n        name: 'e*'\n      dhcp4: true\n      dhcp6: true\n      dhcp-identifier: mac\n      optional: true\n"
    let net = vm.exec("/bin/sh", ["-ec",
        "umask 077; printf '%s' \"$1\" > /etc/netplan/50-cloud-init.yaml; netplan generate",
        "sh", config])?
    if net.exit_code != 0 {
        return Err("configuring clone DHCP: " + net.stderr)
    }
    Ok(())
}

fn main(lab: Lab) {
    // `expect` drops the Err payload, so a bare expect prints the
    // failure and nothing about its cause (windows-11, 2026-09-04: a
    // whole failed build whose reason was never recorded). The cause
    // rides the message instead.
    match provision(lab) {
        Ok(u)  => u,
        Err(e) => {
            let failed: Result[unit, string] = Err(e)
            failed.expect("debian-13 riscv64 build failed: " + e)
        },
    }
}

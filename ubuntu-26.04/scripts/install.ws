// Build provision for the ubuntu-26.04 template (PRD §6.1, §10.4). The cloud
// image boots straight to a login; cloud-init (from the CIDATA seed) creates
// the vmlab user and installs the vmlab guest agent on first boot. There's no
// installer to drive — we wait for the agent to come up (which proves the
// install landed), let cloud-init finish, and return. The build then powers
// the VM off gracefully and seals the disk.

use vmlab

fn build(lab: Lab) -> Result[unit, string] {
    let vm = lab.vm("build")?

    lab.log("waiting for cloud-init to provision (installs the vmlab guest agent)...")
    vm.wait_ready(1800)?
    lab.log("guest agent is up; waiting for cloud-init to finish")

    // Ensure every module ran (incl. the cloud-init self-disable) before seal.
    match vm.exec("cloud-init", ["status", "--wait"]) {
        Ok(r) => lab.log("cloud-init " + r.stdout),
        Err(e) => lab.log("cloud-init status unavailable, continuing: " + e),
    }

    // Cloud-init matched the build NIC by MAC. Clones have new MACs and
    // may have multiple Ethernet interfaces (eth* or predictable en* names).
    let config = "network:\n  version: 2\n  ethernets:\n    ethernet:\n      match:\n        name: 'e*'\n      dhcp4: true\n      dhcp6: true\n      dhcp-identifier: mac\n      optional: true\n"
    let net = vm.exec("/bin/sh", ["-ec",
        "umask 077; printf '%s' \"$1\" > /etc/netplan/50-cloud-init.yaml; netplan generate",
        "sh", config])?
    if net.exit_code != 0 {
        return Err("configuring clone DHCP: " + net.stderr)
    }

    lab.log("provisioned; the build will seal once the VM powers off")
    Ok(())
}

fn main(lab: Lab) {
    // `expect` drops the Err payload, so a bare expect prints the
    // failure and nothing about its cause (windows-11, 2026-09-04: a
    // whole failed build whose reason was never recorded). The cause
    // rides the message instead.
    match build(lab) {
        Ok(u)  => u,
        Err(e) => {
            let failed: Result[unit, string] = Err(e)
            failed.expect("ubuntu-26.04 build failed: " + e)
        },
    }
}

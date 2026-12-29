// Build provision for the almalinux-10 template (PRD §6.1, §10.4). The cloud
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

    // Replace the MAC-bound build profile. Multi-connect allows the same
    // DHCP profile to activate on every Ethernet NIC simultaneously.
    let net = vm.exec("/bin/sh", ["-ec",
        "nmcli connection add type ethernet ifname '*' con-name vmlab-dhcp connection.multi-connect 3 ipv4.method auto ipv6.method auto; rm /etc/NetworkManager/system-connections/cloud-init-*.nmconnection"])?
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
            failed.expect("almalinux-10 build failed: " + e)
        },
    }
}

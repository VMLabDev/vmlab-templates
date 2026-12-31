// Build provision for macos-13-arm64: turn automatic updates and analytics
// off, and read each setting back. The first login of 13.5 shows no setup page
// that asks for them, and without a value macOS uses its own default. The
// agent runs the commands as root.

use vmlab

fn off(vm: Machine, file: string, key: string) -> Result[unit, string] {
    let cmd = "defaults write '" + file + "' " + key + " -bool false && [ \"$(defaults read '" + file + "' " + key + ")\" = 0 ]"
    let r = vm.exec_timeout("/bin/sh", ["-c", cmd], 120)?
    if r.exit_code != 0 {
        return Err(fmt("{} was not turned off: {}{}", key, r.stdout, r.stderr))
    }
    Ok(())
}

fn settings(lab: Lab, vm: Machine) -> Result[unit, string] {
    let updates = "/Library/Preferences/com.apple.SoftwareUpdate"
    for key in ["AutomaticCheckEnabled", "AutomaticDownload", "AutomaticallyInstallMacOSUpdates", "ConfigDataInstall", "CriticalUpdateInstall"] {
        off(vm, updates, key)?
    }
    let analytics = "/Library/Application Support/CrashReporter/DiagnosticMessagesHistory"
    for key in ["AutoSubmit", "ThirdPartyDataSubmit"] {
        off(vm, analytics, key)?
    }
    lab.log("macos-13: automatic updates and analytics are off")
    Ok(())
}

fn main(lab: Lab) {
    let vm = lab.this_vm().expect("no target VM")
    settings(lab, vm).expect("macos-13 settings failed")
}

---
status: accepted
---

# Secure Boot is off in every template

Every template whose build boots UEFI firmware (OVMF, AAVMF or the RISC-V
EDK2 build) sets `secure_boot = false` in its `template {}` block. vmlab
records that value in the image, so the build and every clone boot without
Secure Boot. A template that wants Secure Boot must say `secure_boot = true`
and record why. Templates on SeaBIOS set nothing: SeaBIOS has no Secure Boot.

The setting is explicit and does not rely on the profile. vmlab before the
change of its card #1335 turned Secure Boot on in the `windows-11` profile,
and a template that set nothing then got Secure Boot from whichever vmlab
built or cloned it. Two Windows drivers vmlab uses load only with Secure Boot
off: the IVSHMEM driver behind the apps console's window device, and the
test-signed win3d display driver.

`windows-11` keeps working with Secure Boot off. Its setup needs firmware
that can do Secure Boot and a TPM 2.0, not Secure Boot switched on. The
`windows-11` profile still gives both: its `secure_boot_capable = true` boots
OVMF's secure-boot build in setup mode with no keys enrolled.

## Consequences

A variant follows the base, so a variant needs no `secure_boot` of its own.
The `win3d` variants of `windows-10` and `windows-11` dropped theirs.

An image built before this rule records no `secure_boot`, so a clone of it
takes the value from the profile of the vmlab that runs the clone. A vmlab
before #1335 turns Secure Boot on for a `windows-11` clone, a later one turns
it off. A machine that already exists keeps its UEFI variable store, and with
it the Secure Boot state it was made with, until it is made again.

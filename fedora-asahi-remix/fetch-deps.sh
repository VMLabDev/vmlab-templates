#!/usr/bin/env bash
# Stage the two files of the fedora-asahi-remix template, both gitignored:
#
#   fedora/disk.img       the Fedora Asahi Remix package on a raw GPT disk in
#                         blocks of 4096 bytes, without the vmlab agent (the
#                         template build writes it in)
#   fedora/fedora.macho   m1n1 with the J274 tree and U-Boot as its payloads,
#                         and the agent's port in its variables
#
# Nothing here is new: the scripts that make these files are vmlab's own
# (hv/scripts/asahi-*.sh), the ones its Fedora Asahi acceptance (phase asahi,
# Z16) runs, and each pins its source by URL and sha256. This script only
# calls them. No Apple file takes part.
#
# Environment:
#   VMLAB_SRC             a vmlab checkout of next with card #1676 (default:
#                         ../../vmlab, the sibling of this repo)
#   ASAHI_CACHE           where m1n1, the Linux tree and U-Boot are built
#                         (default: ~/.cache/vmlab-templates/fedora-asahi-remix)
#   ASAHI_M1N1, ASAHI_DTB, ASAHI_UBOOT
#                         take these three inputs as they are instead of
#                         building them: m1n1.macho (m1n1 v1.9.9), the J274
#                         tree of the stage z12 (linux-z12/t8103-j274.dtb) and
#                         u-boot-nodtb.bin.gz (U-Boot 2025.10). An hv-gate
#                         cache of vmlab (.ci-cache/asahi-g1) holds all three.
#                         Give all three or none.
#   FEDORA_ASAHI_PACKAGE  a copy of fedora-44-minimal-202612011600.zip. The
#                         installer data lists only the newest builds, so the
#                         pinned URL works for a few days after its date.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
src=${VMLAB_SRC:-$here/../../vmlab}
scripts=$src/hv/scripts
[ -x "$scripts/asahi-fedora.sh" ] || {
	echo "fetch-deps: no vmlab checkout at $src (set VMLAB_SRC)" >&2
	exit 1
}

if [ -n "${ASAHI_M1N1:-}${ASAHI_DTB:-}${ASAHI_UBOOT:-}" ]; then
	m1n1=${ASAHI_M1N1:?give ASAHI_M1N1, ASAHI_DTB and ASAHI_UBOOT together}
	dtb=${ASAHI_DTB:?give ASAHI_M1N1, ASAHI_DTB and ASAHI_UBOOT together}
	uboot=${ASAHI_UBOOT:?give ASAHI_M1N1, ASAHI_DTB and ASAHI_UBOOT together}
	for f in "$m1n1" "$dtb" "$uboot"; do
		[ -s "$f" ] || { echo "fetch-deps: no file at $f" >&2; exit 1; }
	done
else
	# The steps of `just asahi-z16` in vmlab's hv/justfile. Building the
	# Linux 7.3.7 kernel of the stage z12 is the long one (its tree is the
	# one m1n1 needs: with another, m1n1 stops with "Failed to prepare FDT").
	cache=${ASAHI_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/vmlab-templates/fedora-asahi-remix}
	m1n1_src=$("$scripts/asahi-m1n1.sh" "$cache/m1n1")
	m1n1=$m1n1_src/build/m1n1.macho
	linux=$("$scripts/asahi-linux.sh" "$cache/linux-z12" "$m1n1" z12)
	dtb=$(dirname "$linux")/t8103-j274.dtb
	"$scripts/asahi-uboot.sh" "$cache/u-boot" "$m1n1" "$dtb" >/dev/null
	uboot=$cache/u-boot/u-boot-nodtb.bin.gz
fi

# No agent argument: the template build writes the agent (vmlab's
# src/template/asahi.rs, the same files as asahi-fedora.sh writes).
out=$("$scripts/asahi-fedora.sh" "$here/fedora" "$m1n1" "$dtb" "$uboot")
[ -s "$out/disk.img" ] && [ -s "$out/fedora.macho" ] || {
	echo "fetch-deps: asahi-fedora.sh wrote no disk.img or fedora.macho in $out" >&2
	exit 1
}
echo "staged: $out/disk.img and $out/fedora.macho"

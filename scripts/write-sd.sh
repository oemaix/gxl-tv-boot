#!/usr/bin/env bash
# Write the packed FIP to a removable card. Refuses to run unless
# WRITE_SD=yes and the argument is a block device.
set -euo pipefail

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
image=${IMAGE:-"$root/out/u-boot.gxl.sd.bin"}
dev=${1:-}

if [ "${WRITE_SD:-}" != yes ]; then
	echo "set WRITE_SD=yes to write $image" >&2
	exit 1
fi
if [ -z "$dev" ] || [ ! -b "$dev" ]; then
	echo "usage: WRITE_SD=yes $0 /dev/sdX" >&2
	exit 1
fi
if [ ! -f "$image" ]; then
	echo "missing $image" >&2
	exit 1
fi

"$root/scripts/check.sh" "$image" "$root/out/uboot/u-boot.bin"
dd if="$image" of="$dev" bs=512 status=progress conv=fsync
echo "wrote $image to $dev"

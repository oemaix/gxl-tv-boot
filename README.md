# gxl-tv-boot

Boot loader for cheap Amlogic GXL television boxes in the S905L class.

The measured units are the Bestv R3300-L (S905L) and the Jiesai S65
(S905L-B). Both are 2-layer boards. The same recipe is the starting
point for other boxes that show the same ROM line, chip id, DDR path,
UART, and eMMC host. S905L2 and S905L3 stay candidates until a unit of
that name has been measured. The Libre Computer Le Potato is a
different FIP and is not this tree.

This loader is not tied to one operating system. It waits two seconds,
stops for any key, and then runs `distro_bootcmd`. A FAT filesystem can
supply `extlinux/extlinux.conf`, or a prompt can `booti` an Image.

## Status

On the Bestv R3300-L the same pack recipe has reached a U-Boot prompt
from SD, and that card image has been written to the eMMC with the DOS
table left in place. This repository's own build has passed the image
checks. It has not been written to a card in this tree. A kernel
handoff has not produced a userspace. The Jiesai S65 has not been
flashed with this FIP. Open faults are in
[docs/issues.md](docs/issues.md).

## Build

The pack step needs an x86_64 host, because `aml_encrypt_gxl` is an
x86_64 binary. U-Boot itself is cross-built for aarch64.

`nix develop` opens the development shell. Inside it, run the scripts
directly:

```sh
scripts/fetch-blobs.sh
scripts/build.sh
scripts/check.sh
```

The image is `out/u-boot.gxl.sd.bin`. [docs/build.md](docs/build.md)
lists the tools and the pinned firmware commit.

A Dev Container is optional. On a NixOS host or any other host that
already has Nix, it uses that store and the same shell. On a host with
no Nix, the Other profile installs a private Nix inside the container.
Without Docker, `nix develop` is unchanged. Opening the container asks
for gxl-tv-boot (NixOS host), gxl-tv-boot (Nix host), or gxl-tv-boot
(Other host).

## Write

Write the whole file to a removable card, with no seek:

```sh
WRITE_SD=yes scripts/write-sd.sh /dev/sdX
```

[docs/flash.md](docs/flash.md) is the board procedure. Pin 9 of the
eMMC package is the SD recovery on the measured Bestv unit. Identify
that pad on any other board before using the same hold.

## Maps

- [docs/image-map.md](docs/image-map.md) is the packed file.
- [docs/emmc-map.md](docs/emmc-map.md) is the eMMC, including the
  regions that are not partitions.
- [docs/boards.md](docs/boards.md) is the measured board class.
- [docs/load.md](docs/load.md) is how a payload is loaded.
- [docs/ram-check.md](docs/ram-check.md) is the RAM and file-load check.
- [docs/constraints.md](docs/constraints.md) is the measured rule behind
  each `T-nnnn` comment in the U-Boot changes.

## Source

Upstream U-Boot is pinned in `uboot-pin.nix`: tag `v2026.10`, commit
`5508406582f6f7120dce0c4b3059819a41788db2`. `uboot/` is a working tree
and is not stored in git. `scripts/prepare-uboot.sh` creates it from
that pin and applies `patches/0001-gxl-tv-board.patch`. A later U-Boot
release is a new pin and a refreshed patch. The signed BL2 is the
published p212 BL2 with the ACS DDR clock set to 792 MHz. BL30, BL301,
and BL31 come from the `p212` directory of LibreELEC `amlogic-boot-fip`.
They are not bytes from an eMMC dump.

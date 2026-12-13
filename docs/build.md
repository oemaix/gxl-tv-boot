# Build

| Field | Value |
|-------|-------|
| U-Boot | `v2026.10`, commit `5508406582f6f7120dce0c4b3059819a41788db2`, `p212_defconfig` |
| Firmware | LibreELEC/amlogic-boot-fip `4369a138ca24c5ab932b8cbd1af4504570b709df`, directory `p212` |
| Host | x86_64 Linux |
| Output | `out/u-boot.gxl.sd.bin` |

## Development shell

`nix develop` puts the tools below on `PATH` and sets `CROSS_COMPILE`.
Inside that shell, run the scripts directly.

## Tools

- `aarch64-linux-gnu-gcc` or `aarch64-unknown-linux-gnu-gcc`
- host `gcc`, `make`, `bison`, `flex`, `bc`, `dtc`, `pkg-config`
- OpenSSL headers, GnuTLS headers, and libuuid headers, for the U-Boot host tools
- `python3`, `bash`, `git`, `patch`, `tar`, `dd`, `awk`, `curl` or a local firmware directory

## Commands

```sh
scripts/fetch-blobs.sh
scripts/prepare-uboot.sh
scripts/build.sh
scripts/check.sh
scripts/test-prepare.sh
```

`fetch-blobs.sh` downloads the pinned firmware archive, or copies
`FIRMWARE_SRC` when that directory already holds the `p212` files. It
checks each blob against the SHA-256 in the script.

`prepare-uboot.sh` creates `uboot/` when it is absent. It uses
`UBOOT_SRC` when that directory is set. The NAR hash of that tree must
match `uboot-pin.nix`. A `.git` directory and `.gxl-tv-upstream` are
left out of the hash. Otherwise it uses the unpacked U-Boot
`v2026.10` tree when
`/nix/store/0ldnk9rknh8fm8p2r3xy720yxxq0chy7-source` is present and
that same hash matches. Otherwise it clones tag `v2026.10` and checks
that `HEAD` is commit `5508406582f6f7120dce0c4b3059819a41788db2`. It
then applies `patches/0001-gxl-tv-board.patch`.

If `uboot/` already matches that patched tree, the script leaves it. If
the tree is the clean pin, the script applies the patch. If the tree
has any other change, the script stops. Ignored files, such as editor
swap files, are left out of that compare. `scripts/refresh-patch.sh`
writes uncommitted edits into the patch. The patch base is the
prepared commit recorded in `uboot/.gxl-tv-upstream`. A commit inside
`uboot/` makes refresh stop, and the patch file stays as it is.
`UBOOT_RESTORE=yes` discards the working-tree edits, restores the pin,
and applies the patch again. On a clone it also removes ignored files.

`build.sh` runs `prepare-uboot.sh`, builds U-Boot out of tree in
`out/uboot`, packs the FIP, and runs `check.sh`.

Set `CROSS_COMPILE` when the compiler prefix is not found automatically.
Set `JOBS` to change the parallel build count.

## Bump U-Boot

1. Set `tag`, `rev`, and `hash` in `uboot-pin.nix` to the new release.
   Point `UBOOT_SRC` at that tree, or leave it unset.
2. Run `UBOOT_RESTORE=yes scripts/prepare-uboot.sh`. If the old patch
   does not apply, apply it by hand, fix the rejects, and run
   `scripts/refresh-patch.sh`.
3. Build and check the image.

## What the pack changes

The published p212 ACS clock is 912 MHz. This pack writes 792 MHz, a
1 µs count of 396, and a 100 ns count of 39. The p212 `ddr_set` body
stays. The stock 2-layer `ddr_set` body is not copied into this BL2.

p212 BL30 rejects chip id `0xc0`. The pack changes the Thumb check at
`bl30.bin` offset `0x49d6` from `30 2a 14 d1` to `c0 2a 02 d0`.

The four `bl21.bin` rail moves are set to 1070 mV. The `pll_set`
voltage words are left as published.

The pack then runs `acs_tool.py`, `blx_fix.sh`, and `aml_encrypt_gxl`.
The result must contain `gc3c9a84`. It must not contain the stock Bestv
BL2 id `g64082aa` or the string `2layers board`.

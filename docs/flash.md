# Flash and recovery

These boxes boot from soldered eMMC. The normal ROM line is `EMMC:0`.
The SD slot is the recovery medium. A card written with this file
starts only while the eMMC is masked.

## SD card

Use a card the ROM can read. Write `out/u-boot.gxl.sd.bin` from the
start of the card, `bs=512`, no seek. Sector 0 of the card then holds
the start of the signed BL2 area.

## Mask the eMMC

On the Bestv R3300-L the eMMC clock shares a pad with NAND `CE0`. That
pad is pin 9 of the eMMC package, the ninth pad from the white triangle
toward the DDR. Hold it to ground for the ROM read. Release it at the
U-Boot prompt so the eMMC can answer. The card stays in the slot.

A hold through the ROM read prints `EMMC:800`. A released pad prints
`EMMC:0`. Identify the same pad on any other board before using this
hold. The pin 9 note is a measurement of that Bestv package.

## Prompt

The countdown is two seconds. Any key opens `=>`. The environment is
not stored. `saveenv` does not persist.

`mmc 1` is the SD slot. `mmc 2` is the eMMC. Do not run `mmc dev 1`
when the slot is empty.

## eMMC write

Write the eMMC only from a prompt that has already compared the live
sectors with the card. Write one block, or at most 16 blocks, then read
the same blocks back. A larger write has hung on the Bestv unit.

Do not write eMMC sector 0 past byte `0x1BB`. The DOS table stays.

If a write prints no result line, stop. Power off. Hold the mask pad
and boot the SD card.

## ROM results

| Line | Meaning |
|------|---------|
| `CHK:0` | The ROM accepted the blob it read |
| `CHK:AA` | This ROM refused the SD blob. The stock Bestv BL2 gets this result on SD |
| `CHK:A7` | The SD header was not accepted |
| `Wrong chip c0` | BL30 rejected the chip id. This pack changes that check |
| `AddrBus test failed!!!` | The BL2 did not train this DRAM |
| `AddrBus test pass!` | The short BL2 address test returned |

A failed signed BL2 on eMMC loops. The SD escape is the mask pad held
to ground.

## What not to run

Do not run `update`, `usb_burn`, or `usb_update`. Those commands belong
to the stock loader. Do not copy BL30, BL31, BL33, or a user image out
of an eMMC dump.

# Boards

This tree builds one FIP for a class of GXL television boxes. A box
belongs to the class only after these points match a measured unit.

| Point | Measured value |
|-------|----------------|
| SoC family | Meson GXL |
| Measured chips | S905L on the Bestv R3300-L, S905L-B on the Jiesai S65 |
| Board | 2-layer |
| ROM | `GXL:BL1`, `POC:3`, eMMC user area |
| Chip id seen by BL30 | `0xc0` on the Bestv unit |
| UART | `0xc81004c0`, 115200 8N1, 3.3 V TTL |
| eMMC host | `0xd0074000` |
| Ethernet | DesignWare MAC `0xc9410000`, RMII, internal PHY `0181:4400` at address 8 |
| DRAM on the lab units | 1 GiB DDR3. Other sizes of the same printed names exist |
| Stock DDR | rank 0, 792 MHz, 2T, timing 11, `vcck` and `vddee` 1070 mV |

## What this tree does not freeze

The profile of a consumer must not take 1 GiB, or a CMA size, from
these two units. `dram_init` reads the size the firmware trained.

## Candidates

S905L2 and S905L3 boxes with the same 2-layer shape may use this FIP
after a unit shows the same ROM line, chip id, DDR result, UART, and
eMMC host. Until that measurement, they are not supported boards.

## Not this tree

The Libre Computer AML-S905X-CC uses the `lepotato` FIP and
`meson-gxl-s905x-libretech-cc.dtb`.

## Device tree

U-Boot builds `meson-gxl-s905x-p212.dtb` and edits its own copy:

- delete `mmc-hs200-1_8v`
- set the eMMC `max-frequency` to 50000000
- keep `mmc-ddr-1_8v`
- keep `VDDIO_BOOT` at 1.8 V
- delete the p212 `linux,cma` node

A kernel that boots this box needs the same eMMC edit. The mainline
`mmc@74000` window is size `0x800`. The vendor tree uses `0x2000`.

## Storage controllers

`sd_emmc_a` is mmc 0, `sd_emmc_b` is mmc 1, and `sd_emmc_c` is mmc 2.
The boot targets are `mmc2` then `mmc1`, so the eMMC is scanned before
the SD slot. Disabling the SDIO node makes the eMMC look like mmc 1.

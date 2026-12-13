# Packed image map

`out/u-boot.gxl.sd.bin` is the file the ROM reads from SD or from eMMC
sector 1. The current pack is 999936 bytes, 1953 sectors of 512 bytes.
The last sector index is `0x7A0`. Offsets below are file offsets.

| Offset | What |
|--------|------|
| `0x0000` | Start of the signed BL2 area. Sector 0 of this file is not a DOS partition table |
| `0x0210` | `@AML` |
| `0x0250` | BL2 signature area |
| `0xc200` | FIP header. The four bytes at `0xc20c` are `AMLC` |
| `0x10200` | Next `AMLC` header in the packed file |
| `0xb810`, `0xb828`, `0xb840`, `0xb85c` | The four 1070 mV rail immediates, `c08580d2`, `c1858052`, `c08580d2`, `c1858052` |
| `0xf4200` | End of the 999936-byte file |

The ROM SD check looks for `@AML` at byte 16 of the card when the blob
starts at LBA 0. This file places `@AML` at `0x210`, which is byte 16
of sector 1. A card written from the start of this file has that header
at the sector the p212 SD path expects.

## Write rule

Write the whole file with `bs=512` and no seek. A consumer that keeps a
DOS table writes this file at sector 1 and leaves sector 0 alone,
except for a splice of the signed header that stops before byte `0x1BC`
of that sector. The DOS signature stays `55 aa`.

## What the file must contain

- BL2 id `gc3c9a84`
- ACS DDR clock 792, 1 µs count 396, 100 ns count 39
- p212 `ddr_set` header `0f 0f`
- `ddrt` head `070607070714061b`
- the four 1070 mV immediates
- no `008c80d2` and no `018c8052`
- no `g64082aa`
- no `2layers board`

`scripts/check.sh` tests those bytes, the U-Boot device tree, and the
autoboot strings.

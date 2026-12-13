# eMMC map

The mask ROM reads the user area. `boot0` and `boot1` are separate
devices. On the two measured units each is a 4 MiB copy of the first
4 MiB of that unit's user area. RPMB is a third separate device. This
loader is written to the user area. The write procedure leaves `boot0`,
`boot1`, and RPMB unchanged.

User-area size is a property of the eMMC, not of the SoC name. The two
lab units are 15269888 sectors, 7456 MiB, ending at byte `0x1d2000000`.
Another box in this class can have another size. Read the size before
writing a full disk image.

## Regions that are not a filesystem

| Region | Where | Note |
|--------|-------|------|
| `boot0` | separate device, 4 MiB | Copy of user bytes `0` through `0x3fffff` on the measured units |
| `boot1` | separate device, 4 MiB | Same copy |
| RPMB | separate device | 512 KiB on the Bestv unit, 4 MiB on the S65 |
| User sector 0 | bytes `0x000` through `0x1ff` | A DOS table ends in `55 aa`. The FIP is not stored in this sector when sector 1 holds the loader |
| FIP | sector 1, byte `0x200` | `u-boot.gxl.sd.bin` when a consumer installs it the same way as the Le Potato `dd` lines |
| Firmware gap | after the FIP, before the first filesystem | A 4 MiB start for the first FAT leaves room for the packed file, which ends at `0xf4200` |
| Stock key range | LBA `0x12020` through `0x12220`, byte `0x2404000` | 513 sectors. Holds per-unit `mac` and `usid` keys. Save it before a user-area write. Do not copy it back onto a new filesystem |

## Stock partition map

The stock map is the same through `params` on both measured units.
Offsets are bytes. This loader does not keep that map. A consumer that
replaces the user area replaces these partitions.

| Name | Offset | Size |
|------|--------|------|
| bootloader | `0x0` | 4 MiB |
| reserved | `0x2400000` | 64 MiB |
| cache | `0x6c00000` | 512 MiB |
| env | `0x27400000` | 8 MiB |
| logo | `0x28400000` | 32 MiB |
| recovery | `0x2ac00000` | 32 MiB |
| rsv | `0x2d400000` | 8 MiB |
| tee | `0x2e400000` | 8 MiB |
| crypt | `0x2f400000` | 32 MiB |
| misc | `0x31c00000` | 32 MiB |
| instaboot | `0x34400000` | 512 MiB |
| boot | `0x54c00000` | 32 MiB |
| system | `0x57400000` | 1 GiB |
| params | `0x97c00000` | 64 MiB |

The tail differs. The Bestv unit has `data` at `0x9c400000`. The S65
has `bootfiles` at `0x9c400000` and `data` at `0xbcc00000`. Both user
areas end at `0x1d2000000`.

The stock MPT sits at the start of `reserved`, byte `0x2400000`. The
stock FIP offsets inside the first 4 MiB are a property of that stock
image: header `0xc200`, BL30 `0x10200`, BL301 `0x18200`, BL31 `0x1c200`,
BL33 `0x38200`. Those stock stages are AES-CBC and differ by unit. Do
not copy them into this FIP.

## Consumer disk

A consumer may place its own filesystems after the firmware gap. One
measured layout uses a DOS table in sector 0, this FIP at sector 1, and
a FAT that starts at 4 MiB. The backup GPT, if the consumer uses one,
lives at the end of the disk. Sector 1 stays the loader.

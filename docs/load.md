# Loading a payload

U-Boot scans `mmc2` and then `mmc1` for a distro boot file. The usual
file is `extlinux/extlinux.conf` on a FAT filesystem. USB storage is
not in `boot_targets`. Start it with `usb start` before `usb info` or a
USB load.

## Addresses

| Name | Address | Note |
|------|---------|------|
| `loadaddr` | `0x01000000` | Do not load a file here. This is the U-Boot text base |
| default kernel address | `0x08080000` | Not 2 MiB aligned |
| aligned kernel address | `0x08200000` | Used when the Image must stay where it is loaded |
| FDT | `0x08008000` | |
| ramdisk | `0x13000000` | |
| alternate load | `0x0c000000` | Inside the first 1 GiB, used by the RAM check |

`booti` uses the Image `text_offset`. With `text_offset` 0, the entry
is the address where the Image was loaded.

## Checks before a jump

A printed byte count is the size of the read. It is not a proof that
RAM holds the file. Compare `crc32` of the loaded range with the file
CRC. Do not `booti` or `sysboot` a buffer whose CRC differs.

On the Bestv unit, a USB load of a 49441280-byte Image to `0x08200000`
printed the full byte count and CRC `e69e10b9`. The file CRC is
`29802e81`. That buffer is not a boot candidate. The check order is
[ram-check.md](ram-check.md).

## Console

The kernel console name follows the driver that kernel builds. Mainline
Meson UART registers `ttyAML0`. The stock kernel registers `ttyS0`.
This U-Boot console is the same UART at 115200.

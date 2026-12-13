#!/usr/bin/env bash
# Check the packed FIP and the U-Boot image it contains.
set -euo pipefail

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
sd=${1:-"$root/out/u-boot.gxl.sd.bin"}
uboot=${2:-"$root/out/uboot/u-boot.bin"}

need() {
	if ! command -v "$1" >/dev/null; then
		echo "missing tool: $1" >&2
		exit 1
	fi
}

need python3
need dtc
need fdtget
dtc_bin=$(command -v dtc)
fdtget_bin=$(command -v fdtget)

if [ ! -f "$sd" ] || [ ! -f "$uboot" ]; then
	echo "missing $sd or $uboot" >&2
	exit 1
fi

python3 - "$sd" "$uboot" "$dtc_bin" "$fdtget_bin" << 'PY'
import pathlib, subprocess, sys, tempfile

sd = pathlib.Path(sys.argv[1]).read_bytes()
uboot = pathlib.Path(sys.argv[2]).read_bytes()
dtc = sys.argv[3]
fdtget = sys.argv[4]

if len(sd) != 999936:
    raise SystemExit(f"sd.bin size {len(sd)}, expected 999936")
if sd[0x210:0x214] != b"@AML":
    raise SystemExit("sd.bin @AML is not at 0x210")
if b"gc3c9a84" not in sd:
    raise SystemExit("sd.bin missing gc3c9a84")
if b"g64082aa" in sd:
    raise SystemExit("sd.bin still contains the Bestv stock BL2")
if b"2layers board" in sd:
    raise SystemExit("sd.bin still contains the stock 2-layer BL2")
if sd[0xb810:0xb814] != bytes.fromhex("c08580d2"):
    raise SystemExit("sd.bin vcck x0 immediate is not 1070")
if sd[0xb828:0xb82c] != bytes.fromhex("c1858052"):
    raise SystemExit("sd.bin vcck w1 immediate is not 1070")
if sd[0xb840:0xb844] != bytes.fromhex("c08580d2"):
    raise SystemExit("sd.bin vddee x0 immediate is not 1070")
if sd[0xb85c:0xb860] != bytes.fromhex("c1858052"):
    raise SystemExit("sd.bin vddee w1 immediate is not 1070")
if sd.find(bytes.fromhex("008c80d2")) >= 0 or sd.find(bytes.fromhex("018c8052")) >= 0:
    raise SystemExit("sd.bin still has a 1120 mV immediate")

for text in (
    b"bootdelay=2",
    b"Hit any key to stop autoboot",
    b"bootcmd=run distro_bootcmd",
    b"mmc2 mmc1",
):
    if text not in uboot:
        raise SystemExit(f"u-boot.bin missing {text.decode()}")
if b"bootdelay=0" in uboot or b"bootdelay=-2" in uboot:
    raise SystemExit("u-boot.bin has a zero or disabled boot delay")

off = uboot.find(b"\xd0\x0d\xfe\xed")
if off < 0:
    raise SystemExit("u-boot.bin has no device tree")
size = int.from_bytes(uboot[off + 4:off + 8], "big")
if size < 64 or off + size > len(uboot):
    raise SystemExit("u-boot.bin device tree size is wrong")

with tempfile.TemporaryDirectory() as tmp:
    dtb = pathlib.Path(tmp) / "uboot.dtb"
    dts = pathlib.Path(tmp) / "uboot.dts"
    dtb.write_bytes(uboot[off:off + size])
    subprocess.check_call([dtc, "-q", "-I", "dtb", "-O", "dts", "-o", str(dts), str(dtb)])
    text = dts.read_text()
    if "mmc-hs200-1_8v" in text:
        raise SystemExit("U-Boot device tree still advertises HS200")
    if "mmc-ddr-1_8v" not in text:
        raise SystemExit("U-Boot device tree dropped 1.8 V DDR")
    if "linux,cma" in text:
        raise SystemExit("U-Boot device tree still has the CMA node")
    freq = subprocess.check_output(
        [fdtget, "-t", "i", str(dtb), "/soc/apb@d0000000/mmc@74000", "max-frequency"],
        text=True,
    ).strip()
    if freq != "50000000":
        raise SystemExit(f"eMMC max-frequency is {freq}")
    for prop in ("regulator-min-microvolt", "regulator-max-microvolt"):
        value = subprocess.check_output(
            [fdtget, "-t", "i", str(dtb), "/regulator-vddio-boot", prop],
            text=True,
        ).strip()
        if value != "1800000":
            raise SystemExit(f"VDDIO_BOOT {prop} is {value}")

def le32(blob, off):
    return int.from_bytes(blob[off:off + 4], "little")

if bytes.fromhex("df4f03d5") not in uboot:
    raise SystemExit("u-boot.bin does not mask SError")
if bytes.fromhex("ff4403d5") in uboot:
    raise SystemExit("u-boot.bin unmasks SError")

watchdog = False
for off in range(0, len(uboot) - 8, 4):
    first = le32(uboot, off)
    second = le32(uboot, off + 4)
    reg = first & 0x1F
    if (first & ~0x1F) != 0xD2931A00 or (second & ~0x1F) != 0xF2B82200:
        continue
    if reg != (second & 0x1F):
        continue
    window = uboot[off:off + 128]
    store = (0xB900001F | (reg << 5)).to_bytes(4, "little")
    store_pet = (0xB9000C1F | (reg << 5)).to_bytes(4, "little")
    if store in window and store_pet in window:
        watchdog = True
        break
if not watchdog:
    raise SystemExit("u-boot.bin is missing the GX watchdog zero write")

early_stack = False
align = bytes.fromhex("1fec7c92")
start = 0
while True:
    found = uboot.find(align, start)
    if found < 4:
        if found < 0:
            break
        start = found + 1
        continue
    prev = le32(uboot, found - 4)
    if (prev & 0xFF00001F) == 0x58000000:
        imm19 = (prev >> 5) & 0x7FFFF
        if imm19 & 0x40000:
            imm19 -= 0x80000
        literal = found - 4 + imm19 * 4
        if 0 <= literal <= len(uboot) - 8:
            value = int.from_bytes(uboot[literal:literal + 8], "little")
            if value == 0x20000000:
                raise SystemExit("early stack is 0x20000000")
            if value == 0x04000000:
                early_stack = True
    start = found + 1
if not early_stack:
    raise SystemExit("early stack is not 0x04000000")

print("check ok")
PY

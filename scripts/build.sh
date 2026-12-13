#!/usr/bin/env bash
# Build U-Boot and pack out/u-boot.gxl.sd.bin.
set -euo pipefail

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
out="$root/out"
uboot_out="$out/uboot"
fw="$root/firmware/p212"
jobs=${JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)}

need() {
	if ! command -v "$1" >/dev/null; then
		echo "missing tool: $1" >&2
		exit 1
	fi
}

if [ -z "${CROSS_COMPILE:-}" ]; then
	if command -v aarch64-linux-gnu-gcc >/dev/null; then
		CROSS_COMPILE=aarch64-linux-gnu-
	elif command -v aarch64-unknown-linux-gnu-gcc >/dev/null; then
		CROSS_COMPILE=aarch64-unknown-linux-gnu-
	else
		echo "set CROSS_COMPILE to an aarch64 gcc prefix" >&2
		exit 1
	fi
fi

need "${CROSS_COMPILE}gcc"
need make
need gcc
need bison
need flex
need bc
need dtc
need python3
need pkg-config
need git
need patch
need tar

bash "$root/scripts/fetch-blobs.sh"
# The Nix build prepares the tree and then rewrites script interpreters.
# A second prepare would treat those rewritten scripts as local edits.
if [ "${SKIP_UBOOT_PREPARE:-}" != yes ]; then
	bash "$root/scripts/prepare-uboot.sh"
fi

mkdir -p "$uboot_out" "$out"
make -C "$root/uboot" O="$uboot_out" p212_defconfig
make -C "$root/uboot" O="$uboot_out" -j"$jobs" CROSS_COMPILE="$CROSS_COMPILE"

work="$out/pack"
rm -rf "$work"
mkdir -p "$work"
cp "$fw/bl2.bin" "$fw/bl21.bin" "$fw/acs.bin" "$fw/acs_tool.py" \
	"$fw/bl30.bin" "$fw/bl301.bin" "$fw/bl31.img" \
	"$fw/aml_encrypt_gxl" "$fw/blx_fix.sh" \
	"$uboot_out/u-boot.bin" "$work/"
chmod u+w "$work/acs.bin" "$work/bl21.bin" "$work/bl30.bin"
chmod u+x "$work/aml_encrypt_gxl" "$work/blx_fix.sh"

python3 - "$work" << 'PY'
import pathlib, struct, sys
work = pathlib.Path(sys.argv[1])

acs = work / "acs.bin"
b = bytearray(acs.read_bytes())
if struct.unpack_from("<H", b, 0x72) != (912,):
    raise SystemExit("acs ddr_clk is not 912")
if struct.unpack_from("<H", b, 0x174) != (456,):
    raise SystemExit("acs 1us count is not 456")
if struct.unpack_from("<H", b, 0x176) != (45,):
    raise SystemExit("acs 100ns count is not 45")
struct.pack_into("<H", b, 0x72, 792)
struct.pack_into("<H", b, 0x174, 396)
struct.pack_into("<H", b, 0x176, 39)
if b[0x64] != 0x72:
    raise SystemExit("acs ddr set pointer moved")
if b[0x68:0x6a] != bytes.fromhex("0f0f"):
    raise SystemExit("acs ddr set header is not 0f0f")
if b[0x160:0x16c] != bytes.fromhex("5dd905005dd905005dd90500"):
    raise SystemExit("acs ddr timing words are not the 912-set residue")
if b[0x1e8:0x1f0] != bytes.fromhex("070607070714061b"):
    raise SystemExit("acs ddrt head moved")
acs.write_bytes(b)

bl30 = work / "bl30.bin"
b = bytearray(bl30.read_bytes())
if b[0x49d6:0x49da] != bytes.fromhex("302a14d1"):
    raise SystemExit("bl30 chip check bytes moved")
if b[0x6fd9:0x6fe6] != b"Wrong chip %x":
    raise SystemExit("bl30 Wrong chip string moved")
b[0x49d6:0x49da] = bytes.fromhex("c02a02d0")
bl30.write_bytes(b)
PY

(
	cd "$work"
	python3 acs_tool.py bl2.bin bl2_acs.bin acs.bin 0
)

python3 - "$work" << 'PY'
import pathlib, struct, sys
work = pathlib.Path(sys.argv[1])
b = (work / "bl2_acs.bin").read_bytes()
if struct.unpack_from("<H", b, 0x900a) != (792,):
    raise SystemExit("bl2_acs ddr_clk is not 792")
if struct.unpack_from("<H", b, 0x910c) != (396,):
    raise SystemExit("bl2_acs 1us count is not 396")
if struct.unpack_from("<H", b, 0x910e) != (39,):
    raise SystemExit("bl2_acs 100ns count is not 39")
if b[0x9000:0x9002] != bytes.fromhex("0f0f"):
    raise SystemExit("bl2_acs ddr set header is not 0f0f")
if b[0x90f8:0x9104] != bytes.fromhex("5dd905005dd905005dd90500"):
    raise SystemExit("bl2_acs ddr timing words are not the p212 set")
if b[0x9180:0x9188] != bytes.fromhex("070607070714061b"):
    raise SystemExit("bl2_acs ddrt head overwritten")

bl21 = work / "bl21.bin"
b = bytearray(bl21.read_bytes())
old = {
    0x210: bytes.fromhex("008c80d2"),
    0x228: bytes.fromhex("018c8052"),
    0x240: bytes.fromhex("007d80d2"),
    0x25c: bytes.fromhex("017d8052"),
}
new = {
    0x210: bytes.fromhex("c08580d2"),
    0x228: bytes.fromhex("c1858052"),
    0x240: bytes.fromhex("c08580d2"),
    0x25c: bytes.fromhex("c1858052"),
}
for off, expect in old.items():
    if b[off:off + 4] != expect:
        raise SystemExit(f"bl21 rail immediate at {off:#x} moved")
for off, word in new.items():
    b[off:off + 4] = word
bl21.write_bytes(b)
PY

(
	cd "$work"
	bash -e blx_fix.sh bl2_acs.bin zero bl2_zero.bin bl21.bin bl21_zero.bin bl2_new.bin bl2
	rm -f zero
	./aml_encrypt_gxl --bl2sig --input bl2_new.bin --output bl2.n.bin.sig
	bash -e blx_fix.sh bl30.bin zero bl30_zero.bin bl301.bin bl301_zero.bin bl30_new.bin bl30
	rm -f zero
	./aml_encrypt_gxl --bl3enc --input bl30_new.bin --output bl30_new.bin.enc
	./aml_encrypt_gxl --bl3enc --input bl31.img --output bl31.img.enc
	./aml_encrypt_gxl --bl3enc --input u-boot.bin --output bl33.bin.enc
	./aml_encrypt_gxl --bootmk --output "$out/u-boot.gxl" \
		--bl2 bl2.n.bin.sig --bl30 bl30_new.bin.enc --bl31 bl31.img.enc --bl33 bl33.bin.enc
)

if [ ! -f "$out/u-boot.gxl.sd.bin" ]; then
	echo "aml_encrypt_gxl did not write u-boot.gxl.sd.bin" >&2
	exit 1
fi

bash "$root/scripts/check.sh"
echo "built $out/u-boot.gxl.sd.bin"

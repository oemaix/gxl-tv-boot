#!/usr/bin/env bash
# Write the uboot/ working tree back to the board patch.
set -euo pipefail

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
# GXL_TV_ROOT points the scripts at a fixture. scripts/test-prepare.sh sets it.
if [ -n "${GXL_TV_ROOT:-}" ]; then
	root=$(CDPATH= cd -- "$GXL_TV_ROOT" && pwd)
else
	root=$(CDPATH= cd -- "$here/.." && pwd)
fi
uboot="$root/uboot"
patchfile="$root/patches/0001-gxl-tv-board.patch"
pin="$root/uboot-pin.nix"
marker=.gxl-tv-upstream
tree="$here/uboot_tree.py"

need() {
	if ! command -v "$1" >/dev/null; then
		echo "missing tool: $1" >&2
		exit 1
	fi
}

pin_field() {
	python3 - "$pin" "$1" << 'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
match = re.search(rf'{re.escape(sys.argv[2])}\s*=\s*"([^"]+)"', text)
if not match:
    raise SystemExit(f"missing {sys.argv[2]} in uboot-pin.nix")
print(match.group(1))
PY
}

need python3
need git
need patch

rev=$(pin_field rev)

if [ ! -d "$uboot/.git" ]; then
	echo "uboot/ is not a prepared tree; run scripts/prepare-uboot.sh" >&2
	exit 1
fi

marker_field() {
	local key=$1
	local file="$uboot/$marker"
	[ -f "$file" ] || return 1
	awk -F= -v key="$key" '$1 == key { print $2; exit }' "$file"
}

kind=$(marker_field kind) || true
snap=$(marker_field snapshot) || true
head=$(git -c safe.directory='*' -C "$uboot" rev-parse HEAD)
if [ "$kind" != clone ] && [ "$kind" != snapshot ]; then
	echo "uboot/ has no prepared marker; run scripts/prepare-uboot.sh" >&2
	exit 1
fi
if [ "$(marker_field rev)" != "$rev" ]; then
	echo "uboot/ marker rev is not $rev" >&2
	exit 1
fi
if [ -z "$snap" ] || [ "$head" != "$snap" ]; then
	echo "uboot/ HEAD is $head" >&2
	echo "the patch base is ${snap:-unset}" >&2
	echo "committed edits are already in HEAD, so refresh would omit them" >&2
	exit 1
fi

extra=$(git -c safe.directory='*' -C "$uboot" ls-files --others --exclude-standard)
if [ -n "$extra" ]; then
	echo "uboot/ has untracked files; the patch cannot record them:" >&2
	echo "$extra" >&2
	exit 1
fi

tmp=$(mktemp)
git -c safe.directory='*' -C "$uboot" diff --no-color --src-prefix=a/ --dst-prefix=b/ HEAD > "$tmp"
if [ ! -s "$tmp" ]; then
	rm -f "$tmp"
	echo "uboot/ matches the pinned commit; the patch would be empty" >&2
	exit 1
fi

if ! python3 "$tree" matches "$uboot" "$tmp" "$marker"; then
	rm -f "$tmp"
	exit 1
fi

mv "$tmp" "$patchfile"
echo "wrote $patchfile"

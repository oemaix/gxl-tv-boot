#!/usr/bin/env bash
# Prepare uboot/ from the pinned upstream commit and apply the board patch.
# uboot/ is a working tree. The saved board change is the patch.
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
store_src=/nix/store/0ldnk9rknh8fm8p2r3xy720yxxq0chy7-source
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

owner=$(pin_field owner)
repo=$(pin_field repo)
tag=$(pin_field tag)
rev=$(pin_field rev)
hash=$(pin_field hash)
url="https://github.com/${owner}/${repo}.git"

git_uboot() {
	git -c safe.directory='*' -C "$uboot" "$@"
}

marker_field() {
	local key=$1
	local file="$uboot/$marker"
	[ -f "$file" ] || return 1
	awk -F= -v key="$key" '$1 == key { print $2; exit }' "$file"
}

pin_matches() {
	local kind head snap
	[ -d "$uboot/.git" ] || return 1
	kind=$(marker_field kind) || return 1
	[ "$(marker_field rev)" = "$rev" ] || return 1
	head=$(git_uboot rev-parse HEAD)
	case "$kind" in
	clone)
		[ "$head" = "$rev" ]
		;;
	snapshot)
		snap=$(marker_field snapshot) || return 1
		[ "$head" = "$snap" ]
		;;
	*)
		return 1
		;;
	esac
}

write_marker() {
	local kind=$1
	local snapshot=$2
	cat > "$uboot/$marker" << EOF
kind=$kind
rev=$rev
tag=$tag
snapshot=$snapshot
EOF
}

source_hash() {
	python3 "$tree" nar "$1"
}

tree_state() {
	python3 "$tree" state "$uboot" "$patchfile" "$marker"
}

apply_patch() {
	patch -p1 --batch --directory "$uboot" < "$patchfile"
}

snapshot_source() {
	local src=$1
	local staged
	staged=$(mktemp -d)
	python3 "$tree" copy "$src" "$staged"
	chmod -R u+w "$staged"
	rm -rf "$uboot"
	mkdir -p "$(dirname -- "$uboot")"
	mv "$staged" "$uboot"
	git_uboot init -q
	# The release tree contains files that U-Boot's .gitignore would skip.
	git_uboot add -f -A
	git_uboot -c user.name=gxl-tv-boot -c user.email=noreply@gxl-tv-boot \
		-c commit.gpgsign=false commit -q -m "upstream $tag $rev"
	write_marker snapshot "$(git_uboot rev-parse HEAD)"
}

clone_source() {
	rm -rf "$uboot"
	git -c safe.directory='*' clone --depth 1 --branch "$tag" --single-branch "$url" "$uboot"
	local head
	head=$(git_uboot rev-parse HEAD)
	if [ "$head" != "$rev" ]; then
		echo "cloned $tag is $head, pin is $rev" >&2
		exit 1
	fi
	write_marker clone "$rev"
}

store_matches() {
	local path=$1
	[ -d "$path" ] || return 1
	[ "$(source_hash "$path")" = "$hash" ]
}

require_pin_hash() {
	local path=$1
	local got
	got=$(source_hash "$path")
	if [ "$got" != "$hash" ]; then
		echo "source hash is $got" >&2
		echo "pin hash is $hash" >&2
		exit 1
	fi
}

obtain_source() {
	if [ -n "${UBOOT_SRC:-}" ]; then
		if [ ! -d "$UBOOT_SRC" ]; then
			echo "UBOOT_SRC is not a directory: $UBOOT_SRC" >&2
			exit 1
		fi
		require_pin_hash "$UBOOT_SRC"
		snapshot_source "$UBOOT_SRC"
		return
	fi
	if store_matches "$store_src"; then
		snapshot_source "$store_src"
		return
	fi
	clone_source
}

restore_source() {
	if pin_matches && [ "$(marker_field kind)" = clone ]; then
		git_uboot reset --hard "$rev"
		# Ignored files are not board edits. -x deletes them with the other extras.
		git_uboot clean -fdx
		write_marker clone "$rev"
		return
	fi
	obtain_source
}

if [ -e "$uboot" ] && [ ! -d "$uboot" ]; then
	echo "$uboot exists and is not a directory" >&2
	exit 1
fi

if [ -d "$uboot" ] && pin_matches; then
	state=$(tree_state)
	case "$state" in
	patched)
		echo "uboot/ is $tag with the board patch"
		exit 0
		;;
	clean)
		apply_patch
		echo "patched uboot/ from $tag"
		exit 0
		;;
	esac
fi

if [ -d "$uboot" ] && [ "${UBOOT_RESTORE:-}" != yes ]; then
	echo "uboot/ differs from $tag plus patches/0001-gxl-tv-board.patch" >&2
	echo "save the edits with scripts/refresh-patch.sh" >&2
	echo "or discard them with UBOOT_RESTORE=yes" >&2
	exit 1
fi

if [ -d "$uboot" ]; then
	restore_source
else
	obtain_source
fi
apply_patch
echo "prepared uboot/ from $tag $rev"

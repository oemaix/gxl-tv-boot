#!/usr/bin/env bash
# Exercise the pin, the dirty stop, refresh, and clone restore.
set -euo pipefail

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
repo=$(CDPATH= cd -- "$here/.." && pwd)

fail() {
	echo "fail: $*" >&2
	exit 1
}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

src=$work/src
mkdir -p "$src/sub"
printf 'hello\n' > "$src/hello.txt"
printf 'a\n' > "$src/sub/a.txt"
printf '.*\n*.swp\n' > "$src/.gitignore"
ln -s hello.txt "$src/link.txt"
printf '#!/bin/sh\n' > "$src/run.sh"
chmod 755 "$src/run.sh"

hash=$(python3 "$here/uboot_tree.py" nar "$src")
if command -v nix >/dev/null; then
	nixhash=$(nix hash path --mode nar --sri "$src")
	[ "$hash" = "$nixhash" ] || fail "nar $hash != nix $nixhash"
fi

realgit=$work/realgit
python3 "$here/uboot_tree.py" copy "$src" "$realgit"
git -C "$realgit" init -q
git -C "$realgit" add -A
git -C "$realgit" -c user.name=gxl-tv-boot -c user.email=noreply@gxl-tv-boot \
	-c commit.gpgsign=false commit -q -m src
printf 'secret\n' > "$realgit/.git/note.txt"
realhash=$(python3 "$here/uboot_tree.py" nar "$realgit")
[ "$realhash" = "$hash" ] || fail "a .git directory changed the hash"

root=$work/tree
mkdir -p "$root/patches"
cat > "$root/uboot-pin.nix" << EOF
{
  owner = "example";
  repo = "uboot";
  tag = "v0";
  rev = "0123456789abcdef0123456789abcdef01234567";
  hash = "$hash";
}
EOF
cat > "$root/patches/0001-gxl-tv-board.patch" << 'EOF'
diff --git a/hello.txt b/hello.txt
--- a/hello.txt
+++ b/hello.txt
@@ -1 +1 @@
-hello
+hello board
EOF
cp "$root/patches/0001-gxl-tv-board.patch" "$work/patch.orig"

run() {
	GXL_TV_ROOT="$root" "$@"
}

run env UBOOT_SRC="$src" bash "$here/prepare-uboot.sh" > "$work/out"
grep -q 'hello board' "$root/uboot/hello.txt" || fail "patch was not applied"
grep -q 'prepared uboot/' "$work/out" || fail "first prepare did not prepare"

run env UBOOT_SRC="$src" bash "$here/prepare-uboot.sh" > "$work/out"
grep -q 'with the board patch' "$work/out" || fail "second prepare did not keep the patch"

printf 'junk\n' > "$root/uboot/hello.txt.swp"
run env UBOOT_SRC="$src" bash "$here/prepare-uboot.sh" > "$work/out"
grep -q 'with the board patch' "$work/out" || fail "ignored swap file made the tree dirty"
rm -f "$root/uboot/hello.txt.swp"

printf 'hello board\nextra\n' > "$root/uboot/hello.txt"
if run env UBOOT_SRC="$src" bash "$here/prepare-uboot.sh" > "$work/out" 2> "$work/err"; then
	fail "dirty tree was accepted"
fi
grep -q 'refresh-patch.sh' "$work/err" || fail "dirty tree did not name refresh"
grep -q extra "$root/uboot/hello.txt" || fail "dirty tree was discarded"

printf 'b\n' > "$root/uboot/sub/a.txt"
git -c safe.directory='*' -C "$root/uboot" diff --no-color -- hello.txt > "$work/one.diff"
if python3 "$here/uboot_tree.py" matches "$root/uboot" "$work/one.diff" .gxl-tv-upstream \
	> "$work/out" 2> "$work/err"; then
	fail "partial diff reproduced the tree"
fi
grep -q 'does not reproduce' "$work/err" || fail "partial diff had no reproduce error"
printf 'a\n' > "$root/uboot/sub/a.txt"

run bash "$here/refresh-patch.sh" > "$work/out"
grep -q extra "$root/patches/0001-gxl-tv-board.patch" || fail "refresh omitted the edit"
run env UBOOT_SRC="$src" bash "$here/prepare-uboot.sh" > "$work/out"
grep -q 'with the board patch' "$work/out" || fail "refreshed patch did not match the tree"

cp "$work/patch.orig" "$root/patches/0001-gxl-tv-board.patch"
rm -rf "$root/uboot"
run env UBOOT_SRC="$src" bash "$here/prepare-uboot.sh" > /dev/null

printf 'hello board\ncommitted\n' > "$root/uboot/hello.txt"
git -c safe.directory='*' -C "$root/uboot" add hello.txt
git -c safe.directory='*' -C "$root/uboot" \
	-c user.name=gxl-tv-boot -c user.email=noreply@gxl-tv-boot \
	-c commit.gpgsign=false commit -q -m edit
cp "$root/patches/0001-gxl-tv-board.patch" "$work/before-commit"
if run bash "$here/refresh-patch.sh" > "$work/out" 2> "$work/err"; then
	fail "refresh accepted a commit"
fi
grep -q 'would omit them' "$work/err" || fail "commit refresh did not explain the omission"
cmp "$work/before-commit" "$root/patches/0001-gxl-tv-board.patch" \
	|| fail "refresh changed the patch after a commit"

printf 'hello board\ncommitted\nuncommitted\n' > "$root/uboot/hello.txt"
if run bash "$here/refresh-patch.sh" > "$work/out" 2> "$work/err"; then
	fail "refresh accepted a partial commit"
fi
cmp "$work/before-commit" "$root/patches/0001-gxl-tv-board.patch" \
	|| fail "refresh changed the patch after a partial commit"

bad=$work/bad
mkdir -p "$bad"
printf 'no\n' > "$bad/hello.txt"
if run env UBOOT_RESTORE=yes UBOOT_SRC="$bad" bash "$here/prepare-uboot.sh" \
	> "$work/out" 2> "$work/err"; then
	fail "wrong UBOOT_SRC was accepted"
fi
grep -q 'pin hash' "$work/err" || fail "wrong UBOOT_SRC did not report the pin hash"
grep -q committed "$root/uboot/hello.txt" || fail "wrong UBOOT_SRC replaced the tree"

rm -rf "$root/uboot"
run env UBOOT_SRC="$realgit" bash "$here/prepare-uboot.sh" > "$work/out"
grep -q 'prepared uboot/' "$work/out" || fail "git checkout source was rejected"
test ! -e "$root/uboot/.git/note.txt" || fail "source .git was copied"

head=$(git -c safe.directory='*' -C "$root/uboot" rev-parse HEAD)
python3 - "$root/uboot-pin.nix" "$head" << 'PY'
import pathlib, sys
path, rev = sys.argv[1:]
file = pathlib.Path(path)
file.write_text(file.read_text().replace(
    "0123456789abcdef0123456789abcdef01234567", rev))
PY
cat > "$root/uboot/.gxl-tv-upstream" << EOF
kind=clone
rev=$head
tag=v0
snapshot=$head
EOF
printf 'hello board\ndirty\n' > "$root/uboot/hello.txt"
printf 'junk\n' > "$root/uboot/hello.txt.swp"
run env UBOOT_RESTORE=yes bash "$here/prepare-uboot.sh" > "$work/out"
test ! -e "$root/uboot/hello.txt.swp" || fail "clone restore left the ignored file"
grep -qx 'hello board' "$root/uboot/hello.txt" || fail "clone restore left the tracked edit"
grep -q 'prepared uboot/' "$work/out" || fail "clone restore did not prepare"

store=/nix/store/0ldnk9rknh8fm8p2r3xy720yxxq0chy7-source
if [ -d "$store" ]; then
	got=$(python3 "$here/uboot_tree.py" nar "$store")
	want=$(python3 - "$repo/uboot-pin.nix" << 'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
print(re.search(r'hash\s*=\s*"([^"]+)"', text).group(1))
PY
)
	[ "$got" = "$want" ] || fail "store nar $got != pin $want"
fi

echo "prepare checks ok"

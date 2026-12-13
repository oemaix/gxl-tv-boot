#!/usr/bin/env bash
# Fetch the pinned p212 firmware blobs. The blobs are not stored in git.
set -euo pipefail

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
dest="$root/firmware/p212"
commit=4369a138ca24c5ab932b8cbd1af4504570b709df
url="https://github.com/LibreELEC/amlogic-boot-fip/archive/${commit}.tar.gz"

declare -A want=(
	[bl2.bin]=6bc044afc011abddcb0187f5e7e76d46ecb6fcaf69f20e5b53c66802d23efba6
	[bl21.bin]=979be6e06e34cb48363201ed9e7294faf3629d75b66db57474bba6decb3906f4
	[acs.bin]=d83e5ab7391113292edf3012bc42a8eb6cf7065a8a9973ccfb54e9a62d8e9979
	[acs_tool.py]=c3e24f5f57f1df754b1f87f0afddefefa55516c2708409e50d669bb7ba5e39ae
	[bl30.bin]=3b5e0d2341483adfefc6c7eed1ae0a57a89e647027ca61bd2546cec55cb66920
	[bl301.bin]=19c61b9e16abaa90d74f0a692589a4b3e00f86609c620b0ff1cc904f0e6defb4
	[bl31.img]=8904dd8d05db1d8624ff386e8ce20e0f85d34658d71c18d665f4ed9cec656d3e
	[aml_encrypt_gxl]=a36c63ded9b390c88d79b3f4acbcd1c2eb3b7f060db8744cdb8ea0e3c7b58da1
	[blx_fix.sh]=7b58f6129c6492b85b9e2291098d97f9f8a78d51e841307e2f183f5c0779e466
)

hash_of() {
	if command -v sha256sum >/dev/null; then
		sha256sum "$1" | awk '{print $1}'
	else
		python3 -c 'import hashlib,sys; print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest())' "$1"
	fi
}

check_dir() {
	local dir=$1
	local quiet=${2:-}
	local name
	for name in "${!want[@]}"; do
		if [ ! -f "$dir/$name" ]; then
			if [ -z "$quiet" ]; then
				echo "missing $dir/$name" >&2
			fi
			return 1
		fi
		local got
		got=$(hash_of "$dir/$name")
		if [ "$got" != "${want[$name]}" ]; then
			if [ -z "$quiet" ]; then
				echo "$name hash $got, expected ${want[$name]}" >&2
			fi
			return 1
		fi
	done
}

if check_dir "$dest" quiet; then
	echo "firmware already present in $dest"
	exit 0
fi

mkdir -p "$dest"
src=${FIRMWARE_SRC:-}
if [ -n "$src" ]; then
	if [ -d "$src/p212" ]; then
		src="$src/p212"
	fi
	for name in "${!want[@]}"; do
		cp "$src/$name" "$dest/$name"
	done
else
	tmp=$(mktemp -d)
	trap 'rm -rf "$tmp"' EXIT
	curl -fsSL "$url" -o "$tmp/fip.tar.gz"
	tar -xzf "$tmp/fip.tar.gz" -C "$tmp"
	extracted=$(find "$tmp" -type d -name p212 | head -n 1)
	if [ -z "$extracted" ]; then
		echo "p212 directory missing from $url" >&2
		exit 1
	fi
	for name in "${!want[@]}"; do
		cp "$extracted/$name" "$dest/$name"
	done
fi

check_dir "$dest"
chmod u+x "$dest/aml_encrypt_gxl" "$dest/blx_fix.sh" "$dest/acs_tool.py"
echo "firmware ready in $dest"

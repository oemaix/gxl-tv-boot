#!/usr/bin/env python3
"""NAR hash and working-tree compare for the pinned U-Boot snapshot."""

import base64
import hashlib
import os
import shutil
import stat
import subprocess
import sys
import tarfile
import tempfile

MARKER_NAME = ".gxl-tv-upstream"


def _pad(size):
    return (8 - (size % 8)) % 8


class Nar:
    def __init__(self):
        self._hash = hashlib.sha256()

    def _str(self, data):
        if isinstance(data, str):
            data = data.encode()
        self._hash.update(len(data).to_bytes(8, "little"))
        self._hash.update(data)
        pad = _pad(len(data))
        if pad:
            self._hash.update(b"\0" * pad)

    def _skip(self, path, name, root):
        if name == ".git":
            return True
        return os.path.abspath(path) == os.path.abspath(root) and name == MARKER_NAME

    def _node(self, path, root):
        self._str("(")
        self._str("type")
        info = os.lstat(path)
        mode = info.st_mode
        if stat.S_ISLNK(mode):
            self._str("symlink")
            self._str("target")
            self._str(os.readlink(path))
        elif stat.S_ISREG(mode):
            self._str("regular")
            if mode & stat.S_IXUSR:
                self._str("executable")
                self._str("")
            self._str("contents")
            with open(path, "rb") as handle:
                self._str(handle.read())
        elif stat.S_ISDIR(mode):
            self._str("directory")
            names = sorted(os.listdir(path), key=lambda name: name.encode())
            for name in names:
                if self._skip(path, name, root):
                    continue
                self._str("entry")
                self._str("(")
                self._str("name")
                self._str(name)
                self._str("node")
                self._node(os.path.join(path, name), root)
                self._str(")")
        else:
            raise SystemExit(f"unsupported file type: {path}")
        self._str(")")

    def sri(self, path):
        self._str("nix-archive-1")
        self._node(path, path)
        return "sha256-" + base64.b64encode(self._hash.digest()).decode()


def nar_sri(path):
    return Nar().sri(path)


def copy_source(src, dest):
    src = os.path.abspath(src)

    def ignore(path, names):
        skipped = []
        for name in names:
            if name == ".git":
                skipped.append(name)
            elif os.path.abspath(path) == src and name == MARKER_NAME:
                skipped.append(name)
        return skipped

    os.makedirs(dest, exist_ok=True)
    shutil.copytree(src, dest, symlinks=True, ignore=ignore, dirs_exist_ok=True)


def _ignored_untracked(uboot):
    listed = subprocess.run(
        [
            "git",
            "-c",
            "safe.directory=*",
            "-C",
            uboot,
            "ls-files",
            "-o",
            "-i",
            "--exclude-standard",
            "-z",
        ],
        check=True,
        stdout=subprocess.PIPE,
    )
    return {item.decode() for item in listed.stdout.split(b"\0") if item}


def _files(root, skip):
    found = {}
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [name for name in dirnames if name != ".git"]
        for name in filenames:
            path = os.path.join(dirpath, name)
            rel = os.path.relpath(path, root)
            if rel in skip or (name == MARKER_NAME and dirpath == root):
                continue
            if os.path.islink(path):
                found[rel] = ("link", os.readlink(path))
            elif os.path.isfile(path):
                with open(path, "rb") as handle:
                    found[rel] = ("file", handle.read())
    return found


def _export_head(uboot, dest):
    archive = subprocess.run(
        ["git", "-c", "safe.directory=*", "-C", uboot, "archive", "--format=tar", "HEAD"],
        check=True,
        stdout=subprocess.PIPE,
    )
    with tempfile.NamedTemporaryFile() as handle:
        handle.write(archive.stdout)
        handle.flush()
        with tarfile.open(handle.name) as tar:
            tar.extractall(dest, filter="data")


def _apply(patchfile, dest):
    applied = subprocess.run(
        ["patch", "-p1", "--batch", "--directory", dest],
        stdin=open(patchfile, "rb"),
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
    )
    return applied.returncode == 0, applied.stdout.decode(errors="replace")


def _diff_paths(left, right):
    paths = []
    for rel in sorted(set(left) | set(right)):
        if left.get(rel) != right.get(rel):
            paths.append(rel)
    return paths


def cmd_state(uboot, patchfile, marker):
    del marker
    skip = _ignored_untracked(uboot)
    work = _files(uboot, skip)
    tmpdir = tempfile.mkdtemp(prefix="gxl-tv-uboot-")
    try:
        _export_head(uboot, tmpdir)
        if _files(tmpdir, set()) == work:
            print("clean")
            return
        applied, _output = _apply(patchfile, tmpdir)
        if applied and _files(tmpdir, set()) == work:
            print("patched")
            return
        print("dirty")
    finally:
        shutil.rmtree(tmpdir)


def cmd_matches(uboot, patchfile, marker):
    del marker
    skip = _ignored_untracked(uboot)
    work = _files(uboot, skip)
    tmpdir = tempfile.mkdtemp(prefix="gxl-tv-uboot-")
    try:
        _export_head(uboot, tmpdir)
        applied, output = _apply(patchfile, tmpdir)
        if not applied:
            sys.stderr.write("refreshed patch does not apply to the pinned commit\n")
            sys.stderr.write(output)
            raise SystemExit(1)
        got = _files(tmpdir, set())
        if got != work:
            sys.stderr.write("applying the diff does not reproduce uboot/\n")
            for rel in _diff_paths(got, work)[:20]:
                sys.stderr.write(f"  {rel}\n")
            raise SystemExit(1)
    finally:
        shutil.rmtree(tmpdir)


def main():
    if len(sys.argv) < 2:
        raise SystemExit("usage: uboot_tree.py nar|copy|state|matches ...")
    command = sys.argv[1]
    if command == "nar" and len(sys.argv) == 3:
        print(nar_sri(sys.argv[2]))
        return
    if command == "copy" and len(sys.argv) == 4:
        copy_source(sys.argv[2], sys.argv[3])
        return
    if command == "state" and len(sys.argv) == 5:
        cmd_state(sys.argv[2], sys.argv[3], sys.argv[4])
        return
    if command == "matches" and len(sys.argv) == 5:
        cmd_matches(sys.argv[2], sys.argv[3], sys.argv[4])
        return
    raise SystemExit("usage: uboot_tree.py nar|copy|state|matches ...")


if __name__ == "__main__":
    main()

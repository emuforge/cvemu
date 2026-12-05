#!/usr/bin/env bash
# Assembles cvemu's own OS7 (crates/cvemu-core/src/os7/os7.s) to os7.bin, 8 KB. It needs binutils
# for the Z80 (binutils-z80 in Debian). Building cvemu does not: os7.bin is committed, and is
# made again with this whenever os7.s changes.
set -euo pipefail
cd "$(dirname "$0")/../crates/cvemu-core/src/os7"
out=${1:-os7.bin}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
z80-unknown-coff-as -march=z80 -I . -o "$work/os7.o" os7.s
z80-unknown-coff-ld -Ttext=0 --oformat=binary -e 0 -o "$work/os7.bin" "$work/os7.o"
size=$(stat -c %s "$work/os7.bin")
if [[ $size != 8192 ]]; then
    echo "os7.bin is $size bytes, and not 8192" >&2
    exit 1
fi
cp "$work/os7.bin" "$out"
# Where each routine is, for cvemu-dev --patch (not committed).
z80-unknown-coff-nm -n "$work/os7.o" > "${TMPDIR:-/tmp}/cvemu-os7.map" 2>/dev/null || true
chmod 644 "$out"

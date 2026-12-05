#!/usr/bin/env bash
# Pictures of games with the OS7 of an earlier commit above, and with the OS7 that is built now
# below, at the same frames, with cvemu-dev's --plays: what a change to OS7 did to each game.
#
#   tools/os7-compare.sh FOLDER OUT [REV] -- "Game (USA)" "Other Game (Europe)" ...
#
# FOLDER has the games' zip files (read only), OUT gets one PNG a game, REV is the commit whose
# os7.bin is the earlier one (default HEAD). FRAMES (default 300,900,1800) says when. Needs
# ImageMagick (magick). The earlier OS7 goes in with --patch 0000=..., so both run the same core.
set -euo pipefail
cd "$(dirname "$0")/.."
folder=$1 out=$2
shift 2
rev=HEAD
if [[ ${1:-} != -- ]]; then rev=$1; shift; fi
[[ ${1:-} == -- ]] && shift
frames=${FRAMES:-300,900,1800}
dev=target/release/cvemu-dev
[[ -x $dev ]] || { echo "build cvemu-dev first: cargo build --release -p cvemu-dev" >&2; exit 1; }
mkdir -p "$out"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git show "$rev:crates/cvemu-core/src/os7/os7.bin" > "$work/old.bin"
old="0000=$(od -An -v -tx1 "$work/old.bin" | tr -d ' \n' | tr a-f A-F)"
for game in "$@"; do
    name=$(tr -c 'A-Za-z0-9\n' _ <<< "$game")
    "$dev" shot "$folder/$game.zip" --plays --at "$frames" --out "$work/$name-old" --patch "$old" > /dev/null
    "$dev" shot "$folder/$game.zip" --plays --at "$frames" --out "$work/$name-new" > /dev/null
    olds=() news=()
    for f in ${frames//,/ }; do
        olds+=("$work/$name-old-$f.ppm")
        news+=("$work/$name-new-$f.ppm")
    done
    magick "${olds[@]}" +append "$work/o.png"
    magick "${news[@]}" +append "$work/n.png"
    magick "$work/o.png" "$work/n.png" -append -gravity north -background gray20 -splice 0x18 \
        -fill white -pointsize 14 -annotate +0+2 "$game: $rev above, now below" "$out/$name.png"
    echo "$out/$name.png"
done

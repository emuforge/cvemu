#!/usr/bin/env bash
# For OS7 work: runs every retail game in FOLDER for FRAMES frames with cvemu-dev's scripted
# buttons (and the --patch PATCH, if given), and says how many draw a picture (3 or more colours,
# and over 2% of the dots not the background: tools/score.py). The list goes to OUT/scores.txt and
# a small picture of each to OUT/shots/, with contact sheets of 48 in OUT/ (ImageMagick).
# It only reads the games. Usage: tools/pictures.sh FOLDER OUT [FRAMES] [PATCH]
set -u
folder=$1; out=$2; frames=${3:-900}; patch=${4:-}
here=$(cd "$(dirname "$0")" && pwd)
dev="$here/../target/release/cvemu-dev"
[ -x "$dev" ] || { echo "build cvemu-dev first: cargo build --release -p cvemu-dev" >&2; exit 2; }
rm -rf "$out"; mkdir -p "$out/shots"
args=(--plays); [ -n "$patch" ] && args+=(--patch "$patch")
ls "$folder" | grep '\.zip$' | grep -v '^\[BIOS' | grep -v '(Proto\|(Beta\|(Demo' | while read -r f; do
  name=$(printf '%s' "${f%.zip}" | sed 's/ (.*//' | cut -c1-22 | tr -c 'A-Za-z0-9' '_')
  rm -f "$out/x-$frames.ppm"
  timeout 60 "$dev" shot "$folder/$f" --at "$frames" "${args[@]}" --out "$out/x" >/dev/null 2>&1
  echo "$(python3 -I "$here/score.py" "$out/x-$frames.ppm") ${f%.zip}"
  [ -f "$out/x-$frames.ppm" ] && magick "$out/x-$frames.ppm" -scale 50% "$out/shots/$name.png"
done > "$out/scores.txt"
rm -f "$out/x-$frames.ppm"
(cd "$out/shots" && ls ./*.png | split -l 48 - list. && for l in list.*; do
  magick montage -label '%t' -pointsize 9 $(cat "$l") -tile 8x6 -geometry +2+2 -background '#333' -fill white "../sheet-${l#list.}.png"
  rm "$l"; done)
echo "$(grep -c '^yes' "$out/scores.txt") of $(wc -l < "$out/scores.txt") draw a picture"

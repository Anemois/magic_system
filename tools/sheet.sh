#!/bin/bash
# tools/sheet.sh name width columns frame frame ...
n=$1; w=$2; c=$3; shift 3
o=${SHOTS:-/tmp/shots_$(basename "$(cd "$(dirname "$0")/.." && pwd)")}; t=$(mktemp -d); i=0
for f in "$@"; do cp "$o/$n/f$(printf %08d $f).png" "$t/$(printf %03d $i).png"; i=$((i+1)); done
ffmpeg -loglevel error -y -framerate 1 -i "$t/%03d.png" -vf "scale=$w:-1,tile=${c}x$(( (i + c - 1) / c )):padding=4" -frames:v 1 "$o/$n.jpg"
echo "$o/$n.jpg"

#!/bin/bash
# tools/lab.sh name WxH frames_a_second how_many -- see tests/look_lab.gd for what it can show
cd "$(dirname "$0")/.." && export XDG_DATA_HOME=/tmp/godot_$(pwd | md5sum | cut -c1-8)
n=$1; r=$2; f=$3; q=$4; shift 4
o=${SHOTS:-/tmp/shots_$(basename "$(pwd)")}/$n; rm -r "$o" 2>/dev/null; mkdir -p "$o"
export VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json
flock /tmp/render.lock xvfb-run -a -s "-screen 0 1920x1080x24" godot -s tests/look_lab.gd --path . --rendering-driver vulkan --audio-driver Dummy --resolution $r --write-movie "$o/f.png" --fixed-fps $f --quit-after $q -- "$@" > "$o.log" 2>&1
grep -E "ERROR|SCRIPT|SHADER|error" "$o.log" | sort | uniq -c | head -20
echo "$(ls "$o" | grep -c png) frames in $o"

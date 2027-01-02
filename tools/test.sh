#!/bin/bash
# tools/test.sh rules laws duel forms match game
cd "$(dirname "$0")/.." && export XDG_DATA_HOME=/tmp/godot_$(pwd | md5sum | cut -c1-8)
for t in "$@"; do
	timeout 295 godot --headless -s tests/test_$t.gd > /tmp/test_$$.txt 2>&1
	grep -E "^FAIL|SCRIPT ERROR" /tmp/test_$$.txt
	echo "$t: $(grep -E 'works?$|pass$|hold$|^FAILED' /tmp/test_$$.txt | tail -1)"
done
rm -f /tmp/test_$$.txt

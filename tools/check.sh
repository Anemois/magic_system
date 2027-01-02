#!/bin/bash
# Finds scripts that do not compile.
cd "$(dirname "$0")/.." && export XDG_DATA_HOME=/tmp/godot_$(pwd | md5sum | cut -c1-8)
timeout 200 godot --headless --import 2>&1 | grep -E "ERROR|Parse" | head
timeout 60 godot --headless -s tests/load_all.gd 2>&1 | grep -E "BAD|ERROR|Error" | head -20
echo checked

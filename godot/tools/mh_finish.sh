#!/bin/zsh
# Godot side of a MetaHuman: import its textures, mark the normal maps (DirectX green, so flipped), bake the face.
# Usage: tools/mh_finish.sh soldier condemned ...
cd "$(dirname "$0")/.."
G="${GODOT:-godot}"
$G --headless --import --path . >/dev/null 2>&1
setopt nullglob
for k in "$@"; do
  for f in assets/metahuman/$k/dcc/*/Maps/*Normal*.png.import; do
    sed -i '' 's/^compress\/normal_map=0/compress\/normal_map=1/; s/^process\/normal_map_invert_y=false/process\/normal_map_invert_y=true/' "$f"
  done
done
$G --headless --import --path . >/dev/null 2>&1
for k in "$@"; do
  $G --headless --path . -s tools/mh_bake.gd -- --key=$k 2>&1 | grep -E "baking|saved|ERROR|SCRIPT" | cut -c1-200
done
$G --headless --import --path . >/dev/null 2>&1

#!/bin/zsh
# Plays scenes of the showcase video small and off-screen (480x270, Low) and writes down everything that moves in
# them, frame by frame (scripts/motion_trace.gd), for tools/motion_smooth.py to judge:
#
#   tools/trace_scenes.sh                   every scene  ->  video/trace/SCENE.trace
#   tools/trace_scenes.sh tour verdict      only these
#   python3 tools/motion_smooth.py video/trace
#
# The scenes play exactly as they do when recorded (the movie writer keeps their timing), only the picture is small
# and thrown away. OUT=dir puts the traces elsewhere. TRACE_ARGS=--tracefooting also writes down what everyone
# stands on as it is seen (then: python3 tools/footing.py video/trace). Like make_video.sh it uses a temporary override.cfg for the size.
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
SCENES=(open tour prep straps battery gears steer verdict town boat)
OUT=${OUT:-video/trace}
mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd)
PICK=("$@"); [[ ${#PICK} -eq 0 ]] && PICK=($SCENES)
cat > "$OUT/prefs.cfg" <<EOP
[player]
quality=0
sound=1
voice=1
fullscreen=0
large_text=0
steady_camera=0
sensitivity=1
EOP
trap 'rm -f override.cfg' EXIT
trap 'rm -f override.cfg; pkill -P $$; exit 1' INT TERM
printf '[display]\nwindow/size/window_width_override=480\nwindow/size/window_height_override=270\n' > override.cfg
for s in $PICK; do
	rm -f "$OUT/$s.trace"
	"$GODOT" --path . --position 6000,4000 --write-movie "$OUT/$s.avi" --fixed-fps 30 --quit-after 6000 -- \
		--film=$s --filmfps=30 --quality=0 --prefs="$OUT/prefs.cfg" --trace="$OUT/$s.trace" ${=TRACE_ARGS} > "$OUT/$s.log" 2>&1
	rm -f "$OUT/$s.avi" "$OUT/$s.wav"
	echo "$s: $(grep -c '^F ' "$OUT/$s.trace" 2>/dev/null) frames, $(grep -E 'SCRIPT ERROR|GAVE UP' "$OUT/$s.log" | sort | uniq -c | head -3)"
done

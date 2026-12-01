#!/bin/zsh
# Records the showcase video: each scene of scripts/film.gd is played by the game and written with Godot's movie
# writer, off-screen, then trimmed to the scene proper, encoded and joined.
#
#   tools/make_video.sh final               every scene at 1920x1080, 30 fps, Ultra  ->  video/penal_colony_showcase.mp4
#   tools/make_video.sh preview             every scene small and quick (960x540, 15 fps, Medium), to check the staging
#   tools/make_video.sh final gears boat    only these scenes again (the others are kept), then join
#   tools/make_video.sh join                join the scenes already recorded
#
# OUT=dir overrides where the scene files go; FILM_ARGS adds arguments for the game (FILM_ARGS=--filmaa=msaa records
# with 4x multisampling and no temporal smoothing: sharper moving faces, but speckled hair); PREVIEW_FPS changes the
# preview's frame rate. The window opens off-screen (--position 6000,4000) and closes itself.
# The movie writer takes its picture size from the project settings, not from --resolution, so the size is set in a
# temporary override.cfg, removed again when the script ends.
cd "$(dirname "$0")/.."
zmodload zsh/mathfunc
GODOT="${GODOT:-godot}"
SCENES=(open tour prep straps battery gears steer verdict town boat)
MODE=${1:-preview}; shift
case $MODE in
	final)   W=1920; H=1080; FPS=30; Q=3; CRF=17 ;;
	preview) W=960;  H=540;  FPS=${PREVIEW_FPS:-15}; Q=1; CRF=24 ;;
	join)    W=1920; H=1080; FPS=30; Q=3; CRF=17 ;;
	*) echo "usage: $0 preview|final|join [scene ...]"; exit 1 ;;
esac
[[ $MODE == join ]] && JOIN_ONLY=1 && MODE=${JOINMODE:-final}
[[ -n $JOIN_ONLY && $MODE == preview ]] && FPS=${PREVIEW_FPS:-15}
OUT=${OUT:-video/$MODE}
mkdir -p "$OUT"
OUT=$(cd "$OUT" && pwd)
PICK=("$@"); [[ ${#PICK} -eq 0 ]] && PICK=($SCENES)

cat > "$OUT/prefs.cfg" <<EOF
[player]
quality=$Q
sound=1
voice=1
fullscreen=0
large_text=0
steady_camera=0
sensitivity=1
EOF

if [[ -z $JOIN_ONLY ]]; then
	trap 'rm -f override.cfg' EXIT
	trap 'rm -f override.cfg; pkill -P $$; exit 1' INT TERM
	printf '[display]\nwindow/size/window_width_override=%d\nwindow/size/window_height_override=%d\n' $W $H > override.cfg
	for s in $PICK; do
		echo "== $s"
		rm -f "$OUT/$s.avi" "$OUT/$s.voice.wav" "$OUT/$s.world.wav" "$OUT/$s.world.orig.wav" "$OUT/$s.air.wav"
		"$GODOT" --path . --position 6000,4000 --write-movie "$OUT/$s.avi" --fixed-fps $FPS --quit-after $(( FPS * 200 )) -- \
			--film=$s --filmfps=$FPS --filmstems="$OUT/$s" --quality=$Q --prefs="$OUT/prefs.cfg" ${=FILM_ARGS} > "$OUT/$s.log" 2>&1
		grep -E "^\[film\]|SCRIPT ERROR|Parse Error|movie length" "$OUT/$s.log"
		if grep -q "GAVE UP" "$OUT/$s.log"; then echo "!! $s gave up part-way (see $OUT/$s.log)"; rm -f "$OUT/$s.avi" "$OUT/$s.voice.wav" "$OUT/$s.world.wav" "$OUT/$s.world.orig.wav" "$OUT/$s.air.wav"; continue; fi
		a=$(grep -m1 "^\[film\] start frame" "$OUT/$s.log" | awk '{print $4}')
		b=$(grep -m1 "^\[film\] end frame" "$OUT/$s.log" | awk '{print $4}')
		if [[ -z $a || -z $b ]]; then echo "!! $s did not run to its end (see $OUT/$s.log)"; rm -f "$OUT/$s.avi" "$OUT/$s.voice.wav" "$OUT/$s.world.wav" "$OUT/$s.world.orig.wav" "$OUT/$s.air.wav"; continue; fi
		t0=$(printf '%.3f' $(( a * 1.0 / FPS ))); t1=$(printf '%.3f' $(( (b + 4) * 1.0 / FPS )))
		len=$(printf '%.3f' $(( t1 - t0 )))
		ffmpeg -hide_banner -loglevel error -y -ss $t0 -to $t1 -i "$OUT/$s.avi" \
			-vf "format=yuv420p" -c:v libx264 -preset slow -crf $CRF -r $FPS \
			-af "afade=t=in:st=0:d=0.5,afade=t=out:st=$(printf '%.3f' $(( len - 0.7 ))):d=0.7" -c:a aac -b:a 192k -ar 48000 \
			-movflags +faststart "$OUT/$s.mp4" && rm -f "$OUT/$s.avi"
		echo "   $s: $len s"
	done
fi

: > "$OUT/list.txt"
NAME=penal_colony_showcase; [[ $MODE == preview ]] && NAME=preview
# scenes.txt: when each scene starts in the joined video (for laying music under it)
typeset -A WHAT
WHAT=(open "Title; the walk down; the Officer; the cane chair" tour "The Bed, the Harrow and the sentence; the drawings (the castle)"
	prep "The case and the sentence; the old days; lend me your hands" straps "The straps: a wrist, J. K., the neck strap tears, the chain"
	battery "The battery crate: the slip for K., the Bed wakes" gears "The Designer: apple core, Odradek, the cogs turn"
	steer "The brass wheel; Twelve hours. It begins now." verdict "The verdict; the jacket; he lies down; the cogs fall; the spike"
	town "Leaving with the two men; the teahouse; the tomb" boat "The pier, the boat, the end card")
t=0.0
# The sound in three parts (the Officer's voice; the machine and other effects; the wind, insects and harbour), each as
# long as the joined video, for mixing again
# with music: only when every scene has both.
STEMS=1; : > "$OUT/voice.txt"; : > "$OUT/world.txt"; : > "$OUT/air.txt"
printf '%s\n\n' "In the Penal Colony: The Apparatus. Showcase video, scene by scene (start time, length)." > "$OUT/../${NAME}_scenes.txt"
# cues.txt: when each moment of the plot falls in the joined video (seconds, scene, what), from the "[film] cue" lines
# of the scenes' logs. The score and the sound mix are laid out against it (tools/make_score.py).
CUES="$OUT/../${NAME}_cues.txt"; : > "$CUES"
for s in $SCENES; do
	[[ -f "$OUT/$s.mp4" ]] || continue
	echo "file '$OUT/$s.mp4'" >> "$OUT/list.txt"
	d=$(ffmpeg -hide_banner -i "$OUT/$s.mp4" 2>&1 | grep Duration | sed -E 's/.*Duration: ([0-9]+):([0-9]+):([0-9.]+).*/\1 \2 \3/' | awk '{print $1*3600+$2*60+$3}')
	printf '%.3f\t%s\tscene\n' $t $s >> "$CUES"
	a=$(grep -m1 "^\[film\] start frame" "$OUT/$s.log" | awk '{print $4}')
	grep "^\[film\] cue " "$OUT/$s.log" | awk -v a=${a:-0} -v fps=$FPS -v t=$t -v s=$s \
		'{ tt = t + ($3 - a) / fps; if (tt < t) tt = t; w = $4; for (i = 5; i <= NF; i++) w = w " " $i; printf "%.3f\t%s\t%s\n", tt, s, w }' >> "$CUES"
	for k in voice world air; do
		if [[ -f "$OUT/$s.$k.wav" ]]; then
			# the same fades as the scene's own sound track, and exactly the scene's length
			ffmpeg -hide_banner -loglevel error -y -i "$OUT/$s.$k.wav" \
				-af "afade=t=in:st=0:d=0.5,afade=t=out:st=$(printf '%.3f' $(( d - 0.7 - 4.0 / FPS ))):d=0.7,apad" -t $d \
				-ar 48000 -ac 2 -c:a pcm_s16le "$OUT/$s.$k.cut.wav" && echo "file '$OUT/$s.$k.cut.wav'" >> "$OUT/$k.txt"
		else STEMS=0; fi
	done
	printf '%d:%04.1f  %5.1f s  %-8s %s\n' $(( int(t / 60) )) $(( t - 60 * int(t / 60) )) $d $s "${WHAT[$s]}" >> "$OUT/../${NAME}_scenes.txt"
	t=$(( t + d ))
done
printf '%d:%04.1f  end\n' $(( int(t / 60) )) $(( t - 60 * int(t / 60) )) >> "$OUT/../${NAME}_scenes.txt"
printf '%.3f\tend\tend\n' $t >> "$CUES"
ffmpeg -hide_banner -loglevel error -y -f concat -safe 0 -i "$OUT/list.txt" -c copy -movflags +faststart "$OUT/../$NAME.mp4" \
	&& echo "joined -> $OUT/../$NAME.mp4" \
	&& ffmpeg -hide_banner -i "$OUT/../$NAME.mp4" 2>&1 | grep Duration
if [[ $STEMS == 1 ]]; then
	for k in voice world air; do
		ffmpeg -hide_banner -loglevel error -y -f concat -safe 0 -i "$OUT/$k.txt" -c copy "$OUT/../${NAME}_$k.wav" && echo "sound, $k only -> $OUT/../${NAME}_$k.wav"
	done
fi
rm -f "$OUT"/*.cut.wav(N)
cat "$OUT/../${NAME}_scenes.txt"

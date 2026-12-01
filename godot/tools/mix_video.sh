#!/bin/zsh
# Lays the score and the story-following sound mix under the joined showcase video.
#
#   tools/mix_video.sh                 video/penal_colony_showcase.mp4, with its _voice/_world/_air.wav and _cues.txt
#                                      (all written by tools/make_video.sh)  ->  video/penal_colony_showcase_music.mp4
#   MUSIC=track.mp3 tools/mix_video.sh   a recording in place of the built score (MUSIC_DB=-12 sets its level)
#   OUT=video/draft.mp4 tools/mix_video.sh   written somewhere else (the delivered video is left as it is)
#   RECORDED=0 tools/mix_video.sh        the built score throughout (no quintet, no sonata)
#
#   PHASE2=piano tools/mix_video.sh      the piano piece throughout (nothing under anyone else's rights)
#   PHASE2=sonata tools/mix_video.sh     Prokofiev's own sonata from the refusal to the end
#
# The music of a ten-scene video: the string quintet of tools/strings.py under the explanation and the ritual, cut off
# at the visitor's refusal; then the piano piece of tools/piano.py, written to the scene, except (PHASE2=mixed, the
# default) from the Officer's lying down to the machine's death, where the recording of Prokofiev's Precipitato in
# video/music/prokofiev plays, cut by tools/soundtrack.py.
#
# The picture is copied, not encoded again. The sound is tools/make_score.py's mix, brought to LUFS (default -17, near the
# usual level for video on the web) by one fixed gain, with a limiter for the peaks: nothing rides the level.
cd "$(dirname "$0")/.."
NAME=${NAME:-penal_colony_showcase}; B="video/$NAME"
OUT=${OUT:-${B}_music.mp4}
for f in "$B.mp4" "${B}_cues.txt" "${B}_voice.wav" "${B}_world.wav" "${B}_air.wav"; do
	[[ -f $f ]] || { echo "missing $f (record with tools/make_video.sh final first)"; exit 1; }
done
python3 tools/make_score.py "$B" || exit 1
I=$(ffmpeg -hide_banner -nostats -i "${B}_mix.wav" -af ebur128 -f null - 2>&1 | awk '/Integrated loudness:/ {f = 1} f && $1 == "I:" {print $2; exit}')
[[ -n $I ]] || { echo "could not measure the mix"; exit 1; }
zmodload zsh/mathfunc
G=$(printf '%.1f' $(( ${LUFS:--17} - I )))
echo "mix is at $I LUFS: gain $G dB"
ffmpeg -hide_banner -loglevel error -y -i "$B.mp4" -i "${B}_mix.wav" -map 0:v -map 1:a -c:v copy \
	-af "volume=${G}dB,alimiter=limit=0.89:attack=5:release=80:level=false" -c:a aac -b:a 224k -ar 48000 \
	-movflags +faststart "$OUT" && echo "-> $OUT" \
	&& ffmpeg -hide_banner -i "$OUT" 2>&1 | grep -E "Duration|Audio"

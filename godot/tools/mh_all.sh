#!/bin/zsh
# Build MetaHumans one at a time in Unreal (offscreen, no window), then convert their hair cards.
# Usage: tools/mh_all.sh condemned w1 ...   (jobs are defined below)
G="$(cd "$(dirname "$0")/.." && pwd)"
P="${UNREAL_PROJECT:-$G/unreal_metahuman}"
UE="${UNREAL_EDITOR:-/Users/Shared/Epic Games/UE_5.8/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor}"
typeset -A JOBS
JOBS[soldier]='{"key": "soldier", "name": "Soldier", "preset": "Lorenzo", "skin_uv": [0.04, 0.03], "grooms": {"Hair": "WI_Hair_S_BrushCut", "Eyebrows": "WI_Eyebrows_M_Thick", "Beard": "WI_Beard_S_Stubble"}}'
JOBS[condemned]='{"key": "condemned", "name": "Condemned", "preset": "Kelvin", "skin_uv": [0.03, 0.02], "grooms": {"Hair": "WI_Hair_S_Messy", "Eyebrows": "WI_Eyebrows_M_Unruly", "Beard": "WI_Beard_M_Stubble"}}'
JOBS[w1]='{"key": "w1", "name": "Boatman", "preset": "Mateo", "skin_uv": [0.02, 0.04], "grooms": {"Hair": "WI_Hair_S_BaldingStubble", "Eyebrows": "WI_Eyebrows_M_Dense", "Beard": "WI_Beard_S_Stubble"}}'
JOBS[w2]='{"key": "w2", "name": "Docker", "preset": "Victor", "skin_uv": [0.05, 0.03], "grooms": {"Hair": "WI_Hair_S_Casual", "Eyebrows": "WI_Eyebrows_M_Full", "Beard": "WI_Beard_S_Full"}}'
JOBS[w3]='{"key": "w3", "name": "Worker", "preset": "Jorge", "skin_uv": [0.03, 0.03], "grooms": {"Hair": "WI_Hair_S_Messy", "Eyebrows": "WI_Eyebrows_M_Natural", "Beard": "WI_Goatee_M_Pointed"}}'
# each character takes two fresh Unreal sessions (build, then export) so neither runs out of GPU memory
# arguments: keys, key:export to redo only the exports, key:dcc to retry only the texture export
for arg in "$@"; do
  k=${arg%%:*}; phases=(build export); [[ "$arg" == *:export ]] && phases=(export); [[ "$arg" == *:dcc ]] && phases=()
  name=$(python3 -c "import json,sys; print(json.loads(sys.argv[1])['name'])" "$JOBS[$k]")
  for ph in $phases; do
    python3 -c "import json,sys; j=json.loads(sys.argv[1]); j['phase']=sys.argv[2]; json.dump(j, open(sys.argv[3], 'w'))" "$JOBS[$k]" "$ph" "$P/mh_job.json"
    name=$(python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['name'])" "$P/mh_job.json")
    echo "=== $k ($name) $ph $(date +%H:%M:%S)"
    "$UE" "$P/PenalMH.uproject" -ExecutePythonScript="$P/Content/Python/mh_char.py" -RenderOffscreen -nosplash -unattended -nocrashreports -stdout > "$P/$name.$ph.log" 2>&1
    grep -E "Fatal error|OutOfMemory" "$P/$name.$ph.log" | head -2
  done
  # the texture export can run out of GPU memory after a build: retry it on its own
  for try in 1 2; do
    ls "$G/assets/metahuman/$k/dcc/"*/Maps/Head_Basecolor.png >/dev/null 2>&1 && break
    python3 -c "import json,sys; j=json.loads(sys.argv[1]); j['phase']='dcc'; json.dump(j, open(sys.argv[2], 'w'))" "$JOBS[$k]" "$P/mh_job.json"
    echo "=== $k dcc retry $try $(date +%H:%M:%S)"
    "$UE" "$P/PenalMH.uproject" -ExecutePythonScript="$P/Content/Python/mh_char.py" -RenderOffscreen -nosplash -unattended -nocrashreports -stdout > "$P/$name.dcc.log" 2>&1
    grep -E "Fatal error|OutOfMemory" "$P/$name.dcc.log" | head -2
  done
  python3 -c "import json,sys; d=json.load(open(sys.argv[1])); print({k: (str(v)[:80]) for k, v in d.items() if k.endswith('_err') or k in ('rig_s','tex_s','build_s','bake','cards','done')})" "$P/$name.json"
  python3 "$G/tools/mh_cards.py" "$G/assets/metahuman/$k/cards"
done
echo "=== all done $(date +%H:%M:%S)"

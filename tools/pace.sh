#!/bin/bash
# LANEBREAK round 11 (spec 11 MAIN 1 step 1): the 5 full takes of a standard bot match, headless, nice 12, at most
# PACE_JOBS (default 3) at a time, then tools/pace_sheet.py -> <out dir>/pace_sheet.md + pace_sheet.jpg.
# usage: tools/pace.sh <game dir> <out dir> [extra pace_sheet args, e.g. --before <log>]
# Each take: --demo --demo-end=2700 (45 game minutes cap; the demo stops 8 s after [end]) at --fixed-fps 30.
set -u
G="${1:?game dir}"; O="${2:?out dir}"; shift 2
mkdir -p "$O"
JOBS="${PACE_JOBS:-3}"
REV="${PACE_REV:-$(git -C "$G" rev-parse --short HEAD 2>/dev/null || echo "?")}"
TAKES=(
  "vess_s20261205|--hero=vess --seed=20261205"
  "sable_s20261205|--hero=sable --seed=20261205"
  "idle_s20261205|--demo-idle --seed=20261205"
  "vess_s7|--hero=vess --seed=7"
  "sable_s11|--hero=sable --seed=11"
)
run_take() {
  local name="$1" args="$2"
  local log="$O/$name.log"
  echo "# take $name rev $REV args $args start $(date '+%F %T')" > "$log"
  XDG_DATA_HOME="$O/.xdg_$name" timeout "${PACE_WALL:-14400}" nice -n 12 godot --headless --audio-driver Dummy --path "$G" \
    --fixed-fps 30 -- --demo --demo-end=2700 $args >> "$log" 2>&1
  echo "exit $? end $(date '+%F %T')" >> "$log"
  rm -rf "$O/.xdg_$name"
}
for t in "${TAKES[@]}"; do
  while [ "$(jobs -rp | wc -l)" -ge "$JOBS" ]; do sleep 15; done
  run_take "${t%%|*}" "${t#*|}" &
  sleep 5
done
wait
python3 "$G/tools/pace_sheet.py" "$O" "$@" > "$O/pace_sheet.txt" 2>&1
echo "pace.sh done $(date '+%F %T')"

#!/usr/bin/env bash
# Determinism test (NET-READY, spec 9 SIDE A 1 item 5): the same seeded 90 s demo twice, as two separate headless
# processes with their own XDG_DATA_HOME, then the nine "[statehash] t=10..90" lines (and the "[netids]" line) must match.
# usage: tools/dettest.sh <game dir> [--statediff]     (GODOT=<binary> to override; LB_DETTEST_OUT=<dir> keeps logs)
# Prints "DETTEST PASS" (exit 0) or "DETTEST FAIL first differing t=<s>" (exit 1); --statediff adds the first 10
# entities whose fields differ (kind + field).
set -u
DIR="${1:?usage: dettest.sh <game dir> [--statediff]}"
DIFF=0; [ "${2:-}" = "--statediff" ] && DIFF=1
GODOT="${GODOT:-$(command -v godot || echo /usr/local/bin/godot)}"
OUT="${LB_DETTEST_OUT:-$(mktemp -d /tmp/dettest.XXXXXX)}"
mkdir -p "$OUT"
for k in 1 2; do
  mkdir -p "$OUT/xdg$k" "$OUT/state$k"
  if [ $DIFF = 1 ]; then SD="$OUT/state$k"; else SD=""; fi
  XDG_DATA_HOME="$OUT/xdg$k" LB_STATEDIFF="$SD" timeout 600 "$GODOT" --headless --audio-driver Dummy --path "$DIR" \
      --fixed-fps 60 -- --demo --seed=7 --demo-end=90 --statehash > "$OUT/run$k.log" 2>&1 &
  eval "PID$k=$!"
done
wait $PID1; RC1=$?
wait $PID2; RC2=$?
E1=$(tr -d '\000' < "$OUT/run1.log" | grep -c "SCRIPT ERROR"); E2=$(tr -d '\000' < "$OUT/run2.log" | grep -c "SCRIPT ERROR")
tr -d '\000' < "$OUT/run1.log" | grep -a "^\[statehash\]\|^\[netids\]" > "$OUT/hash1.txt"
tr -d '\000' < "$OUT/run2.log" | grep -a "^\[statehash\]\|^\[netids\]" > "$OUT/hash2.txt"
N1=$(grep -c "^\[statehash\]" "$OUT/hash1.txt"); N2=$(grep -c "^\[statehash\]" "$OUT/hash2.txt")
echo "dettest: run1 exit $RC1, $E1 SCRIPT ERROR, $N1 statehash lines | run2 exit $RC2, $E2 SCRIPT ERROR, $N2 statehash lines | logs $OUT"
paste -d'#' "$OUT/hash1.txt" "$OUT/hash2.txt" | sed 's/#/   ||   /'
if [ $RC1 -ne 0 ] || [ $RC2 -ne 0 ] || [ "$E1" -ne 0 ] || [ "$E2" -ne 0 ] || [ "$N1" -lt 9 ] || [ "$N2" -lt 9 ]; then
  echo "DETTEST FAIL (exit codes / script errors / fewer than 9 statehash lines)"; exit 1
fi
if cmp -s "$OUT/hash1.txt" "$OUT/hash2.txt"; then echo "DETTEST PASS"; exit 0; fi
FIRST=$(diff <(grep "^\[statehash\]" "$OUT/hash1.txt") <(grep "^\[statehash\]" "$OUT/hash2.txt") | grep -m1 "^<" | sed -E 's/.*t=([0-9]+).*/\1/')
[ -z "$FIRST" ] && FIRST="netids line"
echo "DETTEST FAIL first differing t=$FIRST"
if [ $DIFF = 1 ] && [ "$FIRST" != "netids line" ]; then
  F=$(printf "state_%03d.txt" "$FIRST")
  python3 - "$OUT/state1/$F" "$OUT/state2/$F" <<'PY'
import sys
def load(p):
    d = {}
    for ln in open(p).read().splitlines():
        parts = ln.split('|')
        key = parts[0] if parts[0] != '-' else '-' + '|'.join(parts[1:3])
        d.setdefault(key, []).append(parts)
    return d
a, b = load(sys.argv[1]), load(sys.argv[2])
names = ['id', 'kind', 'team', 'pos', 'hp', 'alive', 'shards']
shown = 0
for k in sorted(set(a) | set(b), key=str):
    if a.get(k) == b.get(k): continue
    pa, pb = (a.get(k) or [[]])[0], (b.get(k) or [[]])[0]
    if not pa or not pb:
        print('  statediff %s: only in run %d' % (k, 1 if pa else 2)); shown += 1
    else:
        fields = [names[i] if i < len(names) else 'f%d' % i for i in range(max(len(pa), len(pb))) if (pa[i:i+1] != pb[i:i+1])]
        kind = pa[1] if len(pa) > 1 else '?'
        print('  statediff %s (%s): %s   run1 %s | run2 %s' % (k, kind, ','.join(fields), '|'.join(pa), '|'.join(pb))); shown += 1
    if shown >= 10: break
PY
fi
exit 1

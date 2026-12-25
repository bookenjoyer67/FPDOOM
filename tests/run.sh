#!/usr/bin/env bash
# Run static checks and the full offline test suite for Flightpath Doom.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
cd "$root"

export WOWDOOM_ADDONS="$root"
export FPD_ROOT="$root"
LUAJIT="${LUAJIT:-luajit}"
LUAC="${LUAC:-luac5.1}"

if ! command -v "$LUAJIT" >/dev/null 2>&1; then
	echo "luajit is required to run the tests" >&2
	exit 1
fi

echo "== Lua 5.1 syntax checks =="
count=0
while IFS= read -r -d '' f; do
	"$LUAC" -p "$f"
	count=$((count + 1))
done < <(find FlightpathDoom/src FlightpathDoom/data FlightpathDoom/tests \
	FlightpathDoom_E1 FlightpathDoom_E2 FlightpathDoom_E3 FlightpathDoom_E4 \
	-name '*.lua' -print0 | sort -z)
"$LUAC" -p FlightpathDoom/src/main.lua
echo "  $count Lua files OK"

echo "== Manifest checks =="
python3 - <<'PY'
from pathlib import Path
import sys
root = Path.cwd()
addons = [root / "FlightpathDoom"] + [root / f"FlightpathDoom_E{e}" for e in (1, 2, 3, 4)]
for addon in addons:
    toc = addon / f"{addon.name}.toc"
    assert toc.is_file(), f"missing {toc}"
    entries = [l.strip() for l in toc.read_text(encoding="utf-8").splitlines()
               if l.strip() and not l.lstrip().startswith("#")]
    for entry in entries:
        rel = Path(entry.replace("\\", "/"))
        assert (addon / rel).is_file(), f"{toc.name}: missing {entry}"
    print(f"  {toc.name}: {len(entries)} entries OK")
for e in (1, 2, 3, 4):
    maps = sorted((root / f"FlightpathDoom_E{e}").glob(f"E{e}M*.lua"))
    assert len(maps) == 9, f"episode {e}: expected 9 maps, found {len(maps)}"
print("  36 episode maps present")
for required in ("LICENSE.txt", "FREEDOOM-COPYING.txt", "FREEDOOM-CREDITS.txt",
                 "FREEDOOM-CREDITS-MUSIC.txt", "NOTICE.md", "README.md"):
    assert (root / "FlightpathDoom" / required).is_file(), f"missing {required}"
print("  licence and notice files present")
music = list((root / "FlightpathDoom" / "music").glob("*.ogg"))
assert len(music) == 38, f"expected 38 music tracks, found {len(music)}"
need_music = {f"d_e{e}m{m}" for e in (1, 2, 3, 4) for m in range(1, 10)} | {"d_inter", "d_victor"}
assert {p.stem for p in music} == need_music, "music folder does not match the 36 map + intermission + victory set"
print("  38 music tracks present")
PY

echo "== Offline tests =="
failed=0
for f in "$here"/test_*.lua; do
	name="$(basename "$f" .lua)"
	if out="$("$LUAJIT" "$f" 2>&1)"; then
		if printf '%s\n' "$out" | tail -n 1 | grep -q 'ALL OK'; then
			echo "  PASS $name"
		else
			echo "  FAIL $name (no ALL OK marker)"
			printf '%s\n' "$out" | tail -n 20
			failed=1
		fi
	else
		echo "  FAIL $name"
		printf '%s\n' "$out" | grep -E 'FAIL|luajit:|stack traceback' | head -n 8
		printf '%s\n' "$out" | tail -n 5
		failed=1
	fi
done
if [ "$failed" -ne 0 ]; then
	echo "Test suite FAILED" >&2
	exit 1
fi
echo "All checks passed."

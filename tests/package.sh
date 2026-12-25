#!/usr/bin/env bash
# Build dist/FlightpathDoom-<version>.zip containing the runtime addon folders.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
version="$(sed -n 's/^## Version: //p' "$root/FlightpathDoom/FlightpathDoom.toc" | tr -d '\r')"
out="$root/dist/FlightpathDoom-${version}.zip"
stage="$(mktemp -d "${TMPDIR:-/tmp}/flightpath-doom-package.XXXXXX")"
trap 'rm -rf "$stage"' EXIT

mkdir -p "$root/dist"
cp -a "$root/FlightpathDoom" "$stage/FlightpathDoom"
rm -rf "$stage/FlightpathDoom/tests"
for e in 1 2 3 4; do
	cp -a "$root/FlightpathDoom_E$e" "$stage/FlightpathDoom_E$e"
done
# Never ship editor/OS junk if it appears later.
find "$stage" \( -name '.DS_Store' -o -name '*~' -o -name '*.log' \) -delete

rm -f "$out"
(cd "$stage" && zip -qr -9 "$out" FlightpathDoom FlightpathDoom_E1 FlightpathDoom_E2 FlightpathDoom_E3 FlightpathDoom_E4)

echo "Built $out"
unzip -l "$out" | tail -n 2
# Sanity checks on the archive contents. Read the listing once: piping unzip
# into grep -q under pipefail can report SIGPIPE as a failed check.
listing="$(unzip -Z1 "$out")"
if grep -q '^FlightpathDoom/tests/' <<<"$listing"; then
	echo "ERROR: tests leaked into the package" >&2
	exit 1
fi
for need in \
	FlightpathDoom/FlightpathDoom.toc \
	FlightpathDoom/src/main.lua \
	FlightpathDoom/src/core.lua \
	FlightpathDoom/data/info.lua \
	FlightpathDoom/tex/icon.tga \
	FlightpathDoom/snd/pistol.ogg \
	FlightpathDoom/LICENSE.txt \
	FlightpathDoom/FREEDOOM-COPYING.txt \
	FlightpathDoom/FREEDOOM-CREDITS.txt \
	FlightpathDoom/FREEDOOM-CREDITS-MUSIC.txt \
	FlightpathDoom/music/d_e1m1.ogg \
	FlightpathDoom/music/d_e4m9.ogg \
	FlightpathDoom/music/d_inter.ogg \
	FlightpathDoom/music/d_victor.ogg \
	FlightpathDoom/NOTICE.md \
	FlightpathDoom/README.md \
	FlightpathDoom_E1/FlightpathDoom_E1.toc \
	FlightpathDoom_E1/E1M1.lua \
	FlightpathDoom_E4/FlightpathDoom_E4.toc \
	FlightpathDoom_E4/E4M9.lua; do
	if ! grep -qxF "$need" <<<"$listing"; then
		echo "ERROR: package is missing $need" >&2
		exit 1
	fi
done
map_count="$(grep -cE '^FlightpathDoom_E[1-4]/E[1-4]M[1-9]\.lua$' <<<"$listing")"
if [ "$map_count" -ne 36 ]; then
	echo "ERROR: expected 36 map files, found $map_count" >&2
	exit 1
fi
music_count="$(grep -cE '^FlightpathDoom/music/d_(e[1-4]m[1-9]|inter|victor)\.ogg$' <<<"$listing")"
if [ "$music_count" -ne 38 ]; then
	echo "ERROR: expected 38 music tracks, found $music_count" >&2
	exit 1
fi
echo "Package sanity checks passed ($map_count maps, $music_count music tracks)."

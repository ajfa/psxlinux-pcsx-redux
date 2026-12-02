#!/bin/bash
# Unattended boot test on Windows (Git Bash): PCSX-Redux with no window and no sound boots the
# kernel from out/, the shell is driven over the serial port and the answers are checked.
#   PCSX_REDUX  folder of a PCSX-Redux build (pcsx-redux.main); its pcsx.json must be pack/pcsx.json
# Usage: test/run-headless.sh   (exit 0 = PASS)
set -e
REPO=$(cd "$(dirname "$0")/.." && pwd)
EMU=${PCSX_REDUX:?set PCSX_REDUX to the PCSX-Redux folder}
cmp -s "$REPO/pack/pcsx.json" "$EMU/pcsx.json" || { echo "copy pack/pcsx.json to $EMU first"; exit 2; }
T=$(mktemp -d)
cp "$REPO/out/card1.mcd" "$REPO/out/card2.mcd" "$T/"
( cd "$EMU" && SDL_AUDIODRIVER=dummy timeout 240 ./pcsx-redux.main -no-ui -run \
    -memcard1 "$(cygpath -w "$T/card1.mcd")" -memcard2 "$(cygpath -w "$T/card2.mcd")" \
    -loadexe "$(cygpath -w "$REPO/out/kernel.exe")" > "$T/emu.log" 2>&1 & )
python "$REPO/test/serial.py" 6699 220 "$T/serial.txt" \
  '160:\r' '163:uname -a\r' '172:cat /proc/cpuinfo\r' '185:free\r' '195:mkdir /x\r'
tr -d '\r' < "$T/serial.txt" > "$T/s.txt"
ok=1
for want in 'BusyBox v0.60.3' 'Built-in shell (msh)' 'mipsnommu' 'PlayStation PSX' 'Mem:' 'Read-only file system'; do
  if grep -q "$want" "$T/s.txt"; then echo "ok    $want"; else echo "MISS  $want"; ok=0; fi
done
grep -q 'Audio: driver dummy' "$T/emu.log" || echo "warning: audio was not the dummy driver"
echo "serial log: $T/s.txt"
[ $ok = 1 ] && echo PASS || { echo FAIL; exit 1; }

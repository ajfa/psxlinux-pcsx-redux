#!/bin/bash
# Assemble the Windows pack (out/psxlinux-pcsx-redux-pack.zip) from out/kernel.exe, out/card1.mcd,
# out/card2.mcd and the PCSX-Redux build it was tested with. Run after build.sh.
set -e
REPO=$(cd "$(dirname "$0")/.." && pwd)
OUT=$REPO/out
W=${PSXLINUX_WORK:-$HOME/psxlinux-work}
mkdir -p "$W/dl"
PCSX=pcsx-redux-nightly-33392.20261202.22-x64.zip
URL=https://distrib.app/storage/assets/f29/963/add/78d2251b331fd8d94a8cd146cb96de436ca068dc97abaca789963ec/$PCSX
[ -f "$W/dl/$PCSX" ] || curl -fsSL -o "$W/dl/$PCSX" "$URL"
echo "75c04706474826c51b4811e78f3ef0a603a7115d85fd37732ea5076d82fd10d8  $W/dl/$PCSX" | sha256sum -c --quiet
python3 - "$REPO" "$OUT" "$W/dl/$PCSX" <<'PY'
import sys, zipfile, os, io
repo, out, pcsx = sys.argv[1:4]
top = 'PSXLinux'
dst = os.path.join(out, 'psxlinux-pcsx-redux-pack.zip')

def text(name, enc):
    t = open(os.path.join(repo, 'pack', name), encoding='utf-8').read().replace('\r\n', '\n')
    return t.replace('\n', '\r\n').encode(enc)

cards = io.BytesIO()
with zipfile.ZipFile(cards, 'w', zipfile.ZIP_DEFLATED) as c:
    for n in ('card1.mcd', 'card2.mcd'):
        c.write(os.path.join(out, n), n)
with zipfile.ZipFile(dst, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
    z.writestr(f'{top}/start.bat', text('start.bat', 'ascii'))
    z.writestr(f'{top}/start.ps1', text('start.ps1', 'utf-8-sig'))
    z.writestr(f'{top}/terminal.ps1', text('terminal.ps1', 'utf-8-sig'))
    z.writestr(f'{top}/README.txt', text('README.txt', 'utf-8'))
    z.writestr(f'{top}/cards.zip', cards.getvalue())
    for n in ('kernel.exe', 'card1.mcd', 'card2.mcd'):
        z.write(os.path.join(out, n), f'{top}/psxlinux/{n}')
    with zipfile.ZipFile(pcsx) as p:
        for info in p.infolist():
            if not info.is_dir():
                z.writestr(f'{top}/pcsx-redux/{info.filename}', p.read(info))
    z.write(os.path.join(repo, 'pack', 'pcsx.json'), f'{top}/pcsx-redux/pcsx.json')
print(dst, os.path.getsize(dst))
PY

#!/bin/bash
# Build PSXLinux for PCSX-Redux from the original sources: out/kernel.exe, out/card1.mcd and
# out/card2.mcd. Tested on Ubuntu 22.04 x86-64 (WSL). Needs: gcc, make, git, curl, python3,
# bzip2, xz-utils, e2fsprogs, patch, and 32-bit libc (libc6:i386) for the Runix compiler.
#   PSXLINUX_WORK  work directory, on a Linux file system (default: ~/psxlinux-work). The Runix
#                  cpp is a 32-bit binary and cannot stat files on /mnt/c (EOVERFLOW).
#   JOBS           parallel make jobs for binutils and the kernel (default: 2)
set -e
export TZ=UTC    # the kernel and BusyBox record the build date
REPO=$(cd "$(dirname "$0")" && pwd)
W=${PSXLINUX_WORK:-$HOME/psxlinux-work}
JOBS=${JOBS:-2}
OUT=$REPO/out
mkdir -p "$W/dl" "$OUT"
log() { echo "== $*"; }

fetch() {  # url sha256 file
  [ -f "$W/dl/$3" ] || curl -fsSL -o "$W/dl/$3" "$1"
  echo "$2  $W/dl/$3" | sha256sum -c --quiet
}

# --- sources
fetch https://uclibc.org/downloads/old-releases/uClibc-0.9.11.tar.bz2 \
  5449c313336e46f5352e277543705103b9b36e492d29a93763cdbf47afd6d65a uClibc-0.9.11.tar.bz2
fetch https://busybox.net/downloads/busybox-0.60.3.tar.bz2 \
  689274548b9f714f0155fbe43a74530c6f1bd6e1e825ef06f7e90f837c675226 busybox-0.60.3.tar.bz2
fetch https://ftp.gnu.org/gnu/binutils/binutils-2.38.tar.xz \
  e316477a914f567eccc34d5d29785b8b0f5a10208d36bbacedcc39048ecfe024 binutils-2.38.tar.xz
KREV=fc1d6c36f0d16466f8dcea86ad0998c4009de1bb
if [ ! -d "$W/PS1Linux" ]; then
  log "PSXLinux kernel tree (CodeAsm/PS1Linux $KREV)"
  git -c core.autocrlf=false clone -q https://github.com/CodeAsm/PS1Linux "$W/PS1Linux"
  git -C "$W/PS1Linux" checkout -q $KREV
fi

# --- Runix toolchain (egcs 1.1.2, binutils 2.9.5) in a private prefix, not in /usr/local
T=$W/runix/usr/local
if [ ! -x "$T/bin/mipsel-linux-gcc" ]; then
  log "Runix toolchain"
  mkdir -p "$W/runix"
  tar xzf "$W/PS1Linux/tools/mipsel-linux-cross-i586.tar.gz" -C "$W/runix"
fi
GCCLIB=$T/lib/gcc-lib/mipsel-linux/egcs-2.91.66
# only the cross gcc may see GCC_EXEC_PREFIX/COMPILER_PATH, or the host gcc breaks
wrapper() {  # dir as-dir
  printf '#!/bin/sh\nGCC_EXEC_PREFIX=%s/lib/gcc-lib/ COMPILER_PATH=%s exec %s/bin/mipsel-linux-gcc -B%s/ "$@"\n' \
    "$T" "$2" "$T" "$2" > "$1/mipsel-linux-gcc"
  chmod +x "$1/mipsel-linux-gcc"
}
KB=$W/bin-kernel
mkdir -p "$KB"
for f in "$T"/bin/mipsel-linux-*; do [ "${f##*/}" = mipsel-linux-gcc ] || ln -sf "$f" "$KB/"; done
wrapper "$KB" "$T/mipsel-linux/bin"

# --- binutils 2.38 for userland: the old as writes symbol tables a modern ld rejects, and the
#     old ld leaves the GOT empty in a static PIC link
B=$W/binutils
if [ ! -x "$B/bin/mipsel-linux-gnu-ld" ]; then
  log "binutils 2.38"
  tar xJf "$W/dl/binutils-2.38.tar.xz" -C "$W"
  mkdir -p "$W/build-binutils" && cd "$W/build-binutils"
  ../binutils-2.38/configure --target=mipsel-linux-gnu --prefix="$B" --disable-nls --disable-werror \
    --disable-gdb --disable-gdbserver --disable-sim --disable-gprofng > "$W/binutils.log" 2>&1
  make -j"$JOBS" MAKEINFO=true >> "$W/binutils.log" 2>&1
  make MAKEINFO=true install >> "$W/binutils.log" 2>&1
fi
UB=$W/bin-user
AS=$W/as-new
mkdir -p "$UB" "$AS"
for h in ar as ld nm objcopy objdump ranlib readelf size strip strings; do
  ln -sf "$B/bin/mipsel-linux-gnu-$h" "$UB/mipsel-linux-$h"
  ln -sf "$B/bin/mipsel-linux-gnu-$h" "$AS/$h"
done
wrapper "$UB" "$AS"
export PSX_BINUTILS=$B/bin/mipsel-linux-gnu-

# --- libgcc from the Runix toolchain, fixed for the modern ld
if [ ! -f "$W/libgcc-psx.a" ]; then
  log "libgcc"
  rm -rf "$W/libgcc" && mkdir -p "$W/libgcc" && cd "$W/libgcc"
  "$T/bin/mipsel-linux-ar" x "$GCCLIB/libgcc.a"
  python3 "$REPO/tools/fix-symtab.py" *.o > /dev/null
  for f in *.o; do "$B/bin/mipsel-linux-gnu-objcopy" -R .mdebug -R .comment -R .note "$f"; done
  "$B/bin/mipsel-linux-gnu-ar" rcs "$W/libgcc-psx.a" *.o
fi

# --- kernel tree with the PSXLinux patches (headers are needed by uClibc)
K=$W/PS1Linux/linux
cd "$W/PS1Linux"
if [ ! -f "$W/.kernel-patched" ]; then
  log "kernel patches"
  for p in "$REPO"/kernel/patches/*.patch; do patch -p1 -s < "$p"; done
  touch "$W/.kernel-patched"
fi
cd "$K"
cp "$REPO/kernel/config-psxlinux" .config
yes "" | PATH=$KB:$PATH make oldconfig > /dev/null 2>&1 || true
# config.in unsets CONFIG_PC_KEYB before asking for it, so oldconfig always drops it; without it
# pc_keyb.o (always built on mipsnommu) does not link
sed -i 's/^# CONFIG_PC_KEYB is not set/CONFIG_PC_KEYB=y/' .config
sed -i 's/^#undef  *CONFIG_PC_KEYB$/#define CONFIG_PC_KEYB 1/' include/linux/autoconf.h
grep -q '^#define CONFIG_PC_KEYB 1' include/linux/autoconf.h
log "kernel"
PATH=$KB:$PATH make dep > "$W/kernel.log" 2>&1
PATH=$KB:$PATH make -j"$JOBS" >> "$W/kernel.log" 2>&1
gcc -O2 -o "$W/elf2psx" "$W/PS1Linux/tools/elf2psx/elf2psx.c"
"$W/elf2psx" -p linux "$OUT/kernel.exe" > /dev/null

# --- uClibc 0.9.11 (built against the kernel headers above)
U=$W/uclibc
if [ ! -f "$U/lib/libc.a" ]; then
  log "uClibc 0.9.11"
  rm -rf "$W/uClibc-0.9.11" && tar xjf "$W/dl/uClibc-0.9.11.tar.bz2" -C "$W"
  cd "$W/uClibc-0.9.11"
  patch -p1 -s < "$REPO/uclibc/uclibc-0.9.11-psxlinux.patch"
  sed -e "s#@KERNEL@#$K#" -e "s#@PREFIX@#$U#" "$REPO/uclibc/Config" > Config
  PATH=$UB:$PATH make GCCINCDIR="$GCCLIB/include" > "$W/uclibc.log" 2>&1
  PATH=$UB:$PATH make GCCINCDIR="$GCCLIB/include" install >> "$W/uclibc.log" 2>&1
fi

# --- BusyBox 0.60.3, two profiles
log "BusyBox 0.60.3"
rm -rf "$W/busybox-0.60.3" && tar xjf "$W/dl/busybox-0.60.3.tar.bz2" -C "$W"
cd "$W/busybox-0.60.3"
patch -p1 -s < "$REPO/busybox/busybox-0.60.3-psxlinux.patch"
cp Config.h Config.h.stock
for prof in base sh; do
  python3 "$REPO/tools/busybox-config.py" $prof Config.h.stock Config.h
  make clean > /dev/null 2>&1 || true
  FLAGS=(CROSS=mipsel-linux- "CROSS_CFLAGS=-nostdinc -I$U/include -I$GCCLIB/include -fPIC" OPTIMIZATION=-Os DOSTATIC=false)
  PATH=$UB:$PATH make "${FLAGS[@]}" LIBRARIES=-lc -k busybox > "$W/busybox-$prof.log" 2>&1 || true
  OBJS=$(PATH=$UB:$PATH make "${FLAGS[@]}" -n busybox 2>/dev/null | grep -- '-o busybox ' | tr ' ' '\n' | grep -E '\.(o|a)$')
  python3 "$REPO/tools/psx-ld.py" -o "$W/busybox-$prof.flt" \
    "$U/lib/crt0.o" $OBJS "$U/lib/libc.a" "$W/libgcc-psx.a" "$U/lib/libc.a"
done

# --- root file system on two cards
log "root file system"
bash "$REPO/tools/mkrootfs.sh" "$W/busybox-base.flt" "$W/busybox-sh.flt" "$OUT/card1.mcd" "$OUT/card2.mcd"
ls -l "$OUT"

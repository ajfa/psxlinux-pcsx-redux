#!/bin/bash
# Build the PSXLinux root file system and split it across two memory cards (/dev/bul0, 254 KB):
#   /bin/busybox = init + utilities (every command is a hard link: no inodes spent)
#   /bin/sh      = msh
# Usage: mkrootfs.sh <busybox-base.flt> <busybox-sh.flt> <card1.mcd> <card2.mcd>
set -e
REPO=$(cd "$(dirname "$0")/.." && pwd)
R=$(mktemp -d)
IMG=$(mktemp)
trap 'rm -rf "$R" "$IMG"' EXIT
mkdir -p "$R/bin" "$R/sbin" "$R/etc"
cp "$1" "$R/bin/busybox"
cp "$2" "$R/bin/sh"
chmod 755 "$R/bin/busybox" "$R/bin/sh"
for a in ls cat echo mount umount ps uname free mkdir rmdir rm pwd dmesg sync true false sleep kill uptime ln; do
  ln "$R/bin/busybox" "$R/bin/$a"
done
for a in init halt reboot poweroff; do
  ln "$R/bin/busybox" "$R/sbin/$a"
done
cp "$REPO/rootfs/inittab" "$REPO/rootfs/motd" "$R/etc/"
rm -f "$IMG"
# 254 blocks of 1 KB: 127 per card (1016 frames of 128 bytes = 1024 minus the 8 of the header)
mke2fs -q -t ext2 -b 1024 -I 128 -N 64 -m 0 -O none -L psxroot -d "$R" "$IMG" 254
debugfs -w "$IMG" >/dev/null 2>&1 <<'EOF'
mkdir dev
mkdir proc
mkdir tmp
cd dev
mknod console c 5 1
mknod tty c 5 0
mknod tty0 c 4 0
mknod tty1 c 4 1
mknod ttyS0 c 4 64
mknod null c 1 3
mknod zero c 1 5
mknod mem c 1 1
mknod kmem c 1 2
mknod bu0 b 207 0
mknod bu1 b 207 1
mknod bul0 b 208 0
EOF
# everything root:root (mke2fs -d keeps the uid/gid of whoever builds)
( echo "sif / uid 0"; echo "sif / gid 0"
  cd "$R" && find . -mindepth 1 | sed 's#^\.##' | while read -r f; do echo "sif $f uid 0"; echo "sif $f gid 0"; done
  for f in /dev /proc /tmp /lost+found; do echo "sif $f uid 0"; echo "sif $f gid 0"; done
) | debugfs -w -f - "$IMG" >/dev/null 2>&1
e2fsck -fn "$IMG" >/dev/null
python3 "$REPO/tools/mcd-split.py" "$IMG" "$3" "$4"

#!/usr/bin/env python3
"""Write a BusyBox 0.60.3 Config.h for one PSXLinux profile from the stock one: every applet and
BB_FEATURE_* off, then the profile's on. A 2 MB PlayStation loads each program into one kmalloc
block of at most 128 KB, so BusyBox is split in two: 'base' (init and the utilities) and 'sh'
(msh, the only 0.60.3 shell that uses vfork).
Usage: busybox-config.py <base|sh> <stock Config.h> <output Config.h>"""
import re, sys

PROFILES = {
    'base': ('INIT LS CAT ECHO MOUNT UMOUNT PS UNAME FREE MKDIR RMDIR RM PWD DMESG SYNC TRUE_FALSE '
             'SLEEP KILL HALT REBOOT POWEROFF UPTIME LN',
             'USE_INITTAB LS_FILETYPES LS_SORTFILES'),
    'sh': ('MSH', 'SH_IS_MSH'),
}
if len(sys.argv) != 4 or sys.argv[1] not in PROFILES:
    sys.exit(__doc__)
profile, src, dst = sys.argv[1:4]
applets, features = (x.split() for x in PROFILES[profile])
s = open(src).read()
s = re.sub(r'(?m)^(#define BB_[A-Z0-9_]+.*)$', r'//\1', s)
for name in [f'BB_{a}' for a in applets] + [f'BB_FEATURE_{f}' for f in features]:
    if len(re.findall(rf'(?m)^//(#define {name}\b)', s)) != 1:
        sys.exit(f'{name}: not found exactly once')
    s = re.sub(rf'(?m)^//(#define {name}\b)', r'\1', s)
open(dst, 'w').write(s)
print(f'{profile}: {len(applets)} applets, {len(features)} features')

#!/usr/bin/env python3
"""Split an ext2 image across PSXLinux memory cards (128 KB .mcd each).

Each card: frame 0 holds the Runix bu_first_block_t header (id 0x1234, size in 128-byte frames,
serial, card number 0, 1, ...); frames 1-7 are unused; data starts at frame 8. With
CONFIG_PSX_LARGE_CARD the kernel joins the cards in card-number order as /dev/bul0.
Usage: mcd-split.py <ext2 image> <card0.mcd> [card1.mcd]"""
import struct, sys

FRAME, FRAMES, HEADER = 128, 1024, 8
PER_CARD = (FRAMES - HEADER) * FRAME
if len(sys.argv) < 3:
    sys.exit(__doc__)
ext2 = open(sys.argv[1], 'rb').read()
cards = sys.argv[2:]
if len(ext2) > PER_CARD * len(cards):
    sys.exit(f'the ext2 image is {len(ext2)} bytes and {PER_CARD * len(cards)} fit')
for n, path in enumerate(cards):
    mcd = bytearray(FRAMES * FRAME)
    struct.pack_into('<IIII', mcd, 0, 0x1234, FRAMES, 1, n)
    part = ext2[n * PER_CARD:(n + 1) * PER_CARD]
    mcd[HEADER * FRAME:HEADER * FRAME + len(part)] = part
    open(path, 'wb').write(mcd)
    print(f'{path}: card {n}, {len(part)} bytes of ext2')

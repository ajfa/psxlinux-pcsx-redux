#!/usr/bin/env python3
"""Make ELF32 little-endian objects from the Runix as (binutils 2.9.5) acceptable to a modern ld.

That assembler leaves .symtab's sh_info (index of the first non-local symbol) too low. When the
locals are already contiguous at the start, sh_info is fixed; otherwise the table is reordered,
locals first, and the symbol indices in REL/RELA sections are renumbered.
Usage: fix-symtab.py object.o [...]"""
import struct, sys

SHT_SYMTAB, SHT_REL, SHT_RELA = 2, 9, 4


def fix(path):
    d = bytearray(open(path, 'rb').read())
    if d[:4] != b'\x7fELF' or d[4] != 1 or d[5] != 1:
        return 'not ELF32 LE'
    shoff, = struct.unpack_from('<I', d, 0x20)
    shentsize, shnum = struct.unpack_from('<HH', d, 0x2e)
    secs = [(shoff + i * shentsize,) + struct.unpack_from('<IIIIIIIIII', d, shoff + i * shentsize)
            for i in range(shnum)]
    done = []
    for idx, (o, _, typ, _, _, off, size, link, info, _, ent) in enumerate(secs):
        if typ != SHT_SYMTAB:
            continue
        n = size // ent
        syms = [bytes(d[off + i * ent: off + (i + 1) * ent]) for i in range(n)]
        local = [(s[12] >> 4) == 0 for s in syms]
        first_global = next((i for i in range(n) if not local[i]), n)
        if all(local[:first_global]) and not any(local[first_global:]):
            if info != first_global:
                struct.pack_into('<I', d, o + 0x1c, first_global)
                done.append(f'sh_info {info}->{first_global}')
            continue
        order = [i for i in range(n) if local[i]] + [i for i in range(n) if not local[i]]
        new = {old: k for k, old in enumerate(order)}
        for k, old in enumerate(order):
            d[off + k * ent: off + (k + 1) * ent] = syms[old]
        struct.pack_into('<I', d, o + 0x1c, sum(local))
        for _, _, t2, _, _, off2, size2, link2, _, _, ent2 in secs:
            if t2 in (SHT_REL, SHT_RELA) and link2 == idx:
                for r in range(size2 // ent2):
                    p = off2 + r * ent2 + 4
                    rinfo, = struct.unpack_from('<I', d, p)
                    struct.pack_into('<I', d, p, (new[rinfo >> 8] << 8) | (rinfo & 0xff))
        done.append(f'reordered ({sum(local)} locals)')
    if done:
        open(path, 'wb').write(d)
    return ', '.join(done) or 'unchanged'


for p in sys.argv[1:]:
    print(p, fix(p))

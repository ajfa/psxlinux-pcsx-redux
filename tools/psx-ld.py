#!/usr/bin/env python3
"""Link PIC (-mabicalls) objects into a PSXLinux flat executable (bFLT rev 2, Runix binfmt_flat).

The Runix loader maps the whole file contiguously (header, text, data) and adds the load base to
each relocation. In PIC code the only absolute addresses are 32-bit words (GOT entries and
pointers in data or constant tables). The program is linked twice, at base 0 and at base DELTA:
every word that differs by exactly DELTA is a FLAT_RELOC_TYPE_32 relocation relative to the text
start. Any other difference means non-PIC code and aborts the link.

Usage: psx-ld.py -o output [-s stack] [-m map.elf] objects and libraries (as for ld)
The binutils prefix comes from $PSX_BINUTILS (default: mipsel-linux-gnu-)."""
import os, struct, subprocess, sys, tempfile

DELTA = 0x100000
BU = os.environ.get('PSX_BINUTILS', 'mipsel-linux-gnu-')
LD, OBJCOPY, NM = BU + 'ld', BU + 'objcopy', BU + 'nm'

SCRIPT = """
OUTPUT_FORMAT("elf32-tradlittlemips")
OUTPUT_ARCH(mips)
ENTRY(__start)
SECTIONS
{
  . = %(base)#x;
  .text : { _ftext = . ; *(.text) *(.text.*) *(.stub) *(.gnu.warning) *(.init) *(.fini) }
  .rodata : { *(.rodata) *(.rodata.*) *(.rodata1) }
  . = ALIGN(16);
  .data : { _fdata = . ; *(.data) *(.data.*) *(.data1) *(.ctors) *(.dtors) }
  . = ALIGN(16);
  _gp = . + 0x7ff0;
  .got : { *(.got.plt) *(.got) }
  .sdata : { *(.sdata) *(.sdata.*) }
  .lit8 : { *(.lit8) }
  .lit4 : { *(.lit4) }
  . = ALIGN(16);
  _edata = . ;
  edata = . ;
  .sbss : { __bss_start = . ; *(.sbss) *(.scommon) }
  .bss : { *(.bss) *(COMMON) }
  . = ALIGN(16);
  _end = . ;
  end = . ;
  /DISCARD/ : { *(.reginfo) *(.mdebug) *(.comment) *(.note) *(.pdr) *(.MIPS.options) *(.gptab.*) *(.rel.dyn) *(.interp) *(.dynamic) *(.dynsym) *(.dynstr) *(.hash) }
}
"""


def link(base, args, tmp):
    script = os.path.join(tmp, f's{base:x}.ld')
    elf = os.path.join(tmp, f'e{base:x}.elf')
    binf = os.path.join(tmp, f'b{base:x}.bin')
    open(script, 'w').write(SCRIPT % {'base': base})
    r = subprocess.run([LD, '-static', '-T', script, '-o', elf] + args, capture_output=True, text=True)
    if r.returncode:
        sys.exit('ld failed:\n' + r.stdout + r.stderr)
    subprocess.run([OBJCOPY, '-O', 'binary', '-R', '.sbss', '-R', '.bss', elf, binf], check=True)
    syms = {}
    for line in subprocess.run([NM, elf], capture_output=True, text=True, check=True).stdout.split('\n'):
        p = line.split()
        if len(p) == 3:
            syms[p[2]] = int(p[0], 16)
    return elf, open(binf, 'rb').read(), syms


def main():
    a = sys.argv[1:]
    out, stack, mapfile, rest = None, 8192, None, []
    i = 0
    while i < len(a):
        if a[i] == '-o':
            out = a[i + 1]; i += 2
        elif a[i] == '-s':
            stack = int(a[i + 1], 0); i += 2
        elif a[i] == '-m':
            mapfile = a[i + 1]; i += 2
        else:
            rest.append(a[i]); i += 1
    if not out:
        sys.exit(__doc__)
    with tempfile.TemporaryDirectory() as tmp:
        elf0, img0, s0 = link(0, rest, tmp)
        _, img1, _ = link(DELTA, rest, tmp)
        if mapfile:
            subprocess.run(['cp', elf0, mapfile], check=True)
    edata, end, entry, fdata = s0['_edata'], s0['_end'], s0['__start'], s0['_fdata']
    img0 = img0.ljust(edata, b'\0')
    img1 = img1.ljust(edata, b'\0')
    if len(img0) != edata or len(img1) != edata:
        sys.exit(f'unexpected image size: {len(img0)} {len(img1)} edata={edata:#x}')
    relocs, bad = [], []
    for off in range(0, edata, 4):
        w0, = struct.unpack_from('<I', img0, off)
        w1, = struct.unpack_from('<I', img1, off)
        if w0 == w1:
            continue
        if (w1 - w0) & 0xffffffff == DELTA and off <= 0x7fffff:
            relocs.append(off)
        else:
            bad.append((off, w0, w1))
    if bad:
        for off, w0, w1 in bad[:20]:
            print(f'  {off:#08x}: {w0:#010x} / {w1:#010x}', file=sys.stderr)
        sys.exit(f'{len(bad)} words change without being pointers: non-PIC code')
    HDR = 64
    hdr = struct.pack('<4sIIIIIIIIII20s', b'bFLT', 2, entry, HDR, HDR + fdata, HDR + edata, HDR + end,
                      stack, HDR + edata, len(relocs), 0x01000000, b'')
    with open(out, 'wb') as f:
        f.write(hdr + img0 + b''.join(struct.pack('<I', r) for r in relocs))
    os.chmod(out, 0o755)
    print(f'{out}: text+data {edata} B, bss {end - edata} B, stack {stack} B, {len(relocs)} relocations')


main()

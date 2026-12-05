# PSXLinux on PCSX-Redux

**PSXLinux**, the uClinux 2.4 port that Runix (Blokman Trading) released for the original
PlayStation in 2001, running on an emulated 2 MB console up to a **BusyBox** shell: root file
system on the two memory cards joined into one disk, uClibc 0.9.11 and BusyBox 0.60.3 (April 2002)
built with Runix's own egcs 1.1.2, and the shell on the serial port.

![The kernel booting on the PlayStation's GPU console](docs/boot.png)

Runix published the kernel but never the root file system or the tool to make one, and the
kernel had never run a user program: as released it cannot read its own memory card in an
emulator, its serial driver loses input, uClibc 0.9.11 talks to it with the wrong system call
numbers, and the 1999 linker leaves every program's GOT empty. This repository holds the fixes, a
flat executable linker for PIC code, the scripts that build everything from the original sources,
and an unattended boot test. The [release](https://github.com/ajfa/psxlinux-pcsx-redux/releases)
is a Windows pack with PCSX-Redux: unzip and run `start.bat`.

```
PSXLinux (Runix, uClinux 2.4) on a 2 MB Sony PlayStation
uClibc 0.9.11 + BusyBox 0.60.3, root on two joined memory cards

Starting pid 11, console /dev/ttyS0: '/bin/sh'

BusyBox v0.60.3 (2026.12.02-23:16+0000) Built-in shell (msh)
Enter 'help' for a list of built-in commands.

# uname -a
Linux (none) 2.4.0.0pre0 #2 Wed Dec 2 23:16:47 UTC 2026 mipsnommu unknown
# cat /proc/cpuinfo
cpu                     : MIPS
cpu model               : R3000 V0.2
system type             : PlayStation PSX
BogoMIPS                : 16.38
...
# free
              total         used         free       shared      buffers
  Mem:         1100          892          208            0           16
 Swap:            0            0            0
Total:         1100          892          208
# mkdir /x
mkdir: Cannot create directory `/x': Read-only file system
```

## What was wrong

**Kernel** (`kernel/patches`, against [CodeAsm/PS1Linux](https://github.com/CodeAsm/PS1Linux)
`fc1d6c3`, which carries Runix's beta 1 tree and toolchain):

| # | Fix | Symptom without it |
|---|-----|--------------------|
| 1 | `bu.c`: mark `BU_WAIT` before the byte goes out, check it with interrupts off | the card's ACK interrupt arrives first and is lost: `card in slot 1 not found` |
| 2 | `serial_psx.c`: drain the receive FIFO only while STAT says so, from a 10 ms poll and from the IRQ | PCSX-Redux rarely raises the receive IRQ in raw TCP mode; the stock handler read DATA blindly and doubled every byte |
| 3 | command line: `root=/dev/bul0`, `CONSOLE=/dev/ttyS0` | BusyBox does not fit one card; `/dev/console` is the GPU console, so init's messages vanish |
| 4 | FPU emulator banner at `KERN_DEBUG` | it lands on top of the first prompt |
| 5 | fixed build user and host | the build machine's names end up in `/proc/version` |

`config.in` unsets `CONFIG_PC_KEYB` before asking for it, so `make oldconfig` always drops it and
the kernel no longer links; `build.sh` puts it back.

**uClibc 0.9.11** (`uclibc/uclibc-0.9.11-psxlinux.patch`):

- the Makefile links `include/asm` to `asm-mips` for mipsel whatever `HAS_MMU` says, so every
  system call used the o32 numbers (4000 and up) instead of Runix's (`__NR_Linux` = 0) and failed
  with `EBADF` or `ENOTDIR`;
- syscall 90 is the i386 `old_mmap` in Runix, one pointer to the six arguments: `mmap` returned
  `EBADF` and `malloc` failed;
- `vfork` was `return fork ();`, and there is no `fork` without an MMU: now a leaf with syscall 190;
- the egcs `cpp` truncates 64-bit constants in `#if` on a 32-bit host and decided `long long` was
  `long`; those tests are resolved for 32-bit mipsel;
- `crti.o`/`crtn.o` are empty: `initfini.pl` produces assembler that the toolchain rejects, and the
  MIPS `crt0` does not call `_init`.

**BusyBox 0.60.3** (`busybox/busybox-0.60.3-psxlinux.patch`): init's `run()` uses `fork`, now
`vfork`; and with `vfork` the SIGCHLD handler reaps the child before `waitfor()` waits for it, which
then looped on `ECHILD` forever.

**Toolchain.** egcs 1.1.2 compiles everything, but its binutils 2.9.5 cannot finish the job: `ld`
leaves the GOT zeroed in a static PIC link, and `as` writes a `.symtab` `sh_info` that a modern
`ld` rejects. Userland is assembled and linked with binutils 2.38; the egcs `libgcc.a` objects are
repaired with `tools/fix-symtab.py`.

**Executables.** Runix's `binfmt_flat` loads the file contiguously and relocates 32-bit words and
HI16/LO16 pairs, but a shared `%hi` breaks its pairing, so everything is built PIC. With no
`--emit-relocs` in 2.9.5, `tools/psx-ld.py` links each program at two bases and takes the words
that move as the relocations; anything else that moves aborts the link.

**Memory.** Each program is loaded into one `kmalloc` block, 128 KB at most. BusyBox is built
twice: `/bin/busybox` with init and 22 applets (113.6 KB loaded) and `/bin/sh`, msh (115.4 KB),
the only 0.60.3 shell that uses `vfork`. The commands are hard links, so they cost no inodes on a
254 KB disk. With the shell running about 200 KB stay free.

**PCSX-Redux.** `pack/pcsx.json` turns on the SIO1 TCP server in raw mode and clears
`FirstChanceException`, or the debugger pauses on the Coprocessor Unusable exceptions that the
kernel's FPU emulator handles. `-cli` is safe mode and ignores `pcsx.json`: tests use `-no-ui`.

## Building

On x86-64 Linux (tested on Ubuntu 22.04 under WSL) with gcc, make, git, curl, python3, bzip2,
xz-utils, e2fsprogs, patch and the 32-bit libc (`libc6:i386`) for Runix's compiler:

```
./build.sh              # out/kernel.exe, out/card1.mcd, out/card2.mcd
tools/make-pack.sh      # out/psxlinux-pcsx-redux-pack.zip, with PCSX-Redux 33392.20261202.22
```

`build.sh` downloads uClibc, BusyBox and binutils (checked by SHA-256) and clones the kernel tree
at a fixed commit. `PSXLINUX_WORK` sets the work directory, which must be on a Linux file system:
the 32-bit `cpp` cannot read files on `/mnt/c`. `JOBS` sets the make parallelism.

## Running

The release pack runs as is. With another PCSX-Redux: put `pack/pcsx.json` next to it and start
it with `-run -loadexe kernel.exe -memcard1 card1.mcd -memcard2 card2.mcd`, then connect a raw
terminal to port 6699 (`pack/terminal.ps1` on Windows). The prompt takes about two minutes:
every program is read from the memory card 128 bytes at a time. The GPU console shows the kernel's
messages; the shell is on the serial port, as Runix set it up.

## Testing

`test/run-headless.sh` (Git Bash on Windows, `PCSX_REDUX` set to the emulator folder) boots
`out/` with no window and no sound, types `uname`, `cat /proc/cpuinfo`, `free` and `mkdir` over the
serial port and checks the answers.

## Where to look

- [CodeAsm/PS1Linux](https://github.com/CodeAsm/PS1Linux): the kernel tree, Runix's toolchain,
  and [the write-up](https://codeasm.com/games/playstation/linux/2024/10/22/Run-Runix.html) on
  what was missing.
- [runix-archive](https://code.google.com/archive/p/runix-archive/downloads): Runix's alpha 2 and
  beta 1 kernels, cross tools and the 2001 howto.
- [embarquech/PSXLinux](https://github.com/embarquech/PSXLinux) and
  [arkwise/blackroolinux](https://github.com/arkwise/blackroolinux): two 2026 revivals on real
  hardware, the second with a photo of the GPU console on a television.
- [PCSX-Redux](https://github.com/grumpycoders/pcsx-redux), its SIO1 server in
  `src/core/sio1.cc`.

Runix's `psx-mcard` 0.8.2, with its example root image, is lost; the memory card format here was
read from `bu.c`.

## License

GPL-3.0-or-later (`LICENSE`), except the kernel and BusyBox patches (GPL-2.0, like the code they
change) and the uClibc patch (LGPL-2.0-or-later, like uClibc); see `NOTICE.md`.

## AI assistance

Written with the help of Claude (Anthropic).

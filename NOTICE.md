# Licenses

| Path | License |
|------|---------|
| `kernel/patches/`, `kernel/config-psxlinux` | GPL-2.0-only, like the PSXLinux kernel (Runix, based on Linux and uClinux) |
| `busybox/` | GPL-2.0, like BusyBox |
| `uclibc/` | LGPL-2.0-or-later, like uClibc |
| everything else | GPL-3.0-or-later (`LICENSE`) |

The release pack contains, unmodified:

- the PSXLinux kernel built from the CodeAsm/PS1Linux tree at
  `fc1d6c36f0d16466f8dcea86ad0998c4009de1bb` with `kernel/patches` (GPL-2.0-only);
- uClibc 0.9.11 (LGPL) and BusyBox 0.60.3 (GPL-2.0) built with the patches here, inside the memory
  card images;
- PCSX-Redux nightly 33392.20261202.22 (GPL-2.0), from
  https://github.com/grumpycoders/pcsx-redux at `b50d9b471ec55096dcd73610e7648921c2b47420`, and
  the OpenBIOS it ships.

The source for all of it is the upstream code named above plus this repository: `build.sh` and
`tools/make-pack.sh` rebuild the pack from it.

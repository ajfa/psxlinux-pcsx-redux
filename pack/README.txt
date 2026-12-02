PSXLINUX ON A SONY PLAYSTATION (RUNIX, uCLINUX 2.4)
===================================================

Linux 2.4 for the original PlayStation (MIPS R3000 at 33 MHz, 2 MB of RAM, no MMU), ported in
2000-2001 by Runix (Blokman Trading). This pack runs it in PCSX-Redux with a small system of the
period:
  Kernel:   PSXLinux 2.4.0 beta (Runix), with fixes to the memory card driver, the serial port
            driver and the boot command line.
  System:   uClibc 0.9.11 and BusyBox 0.60.3 (April 2002), built with Runix's egcs 1.1.2.
  Root:     BOTH memory cards joined into one 254 KB ext2 disk (slot 1 and slot 2), read only.
  Emulator: PCSX-Redux (pcsx-redux.consoledev.net) with its free OpenBIOS.
Nothing is installed. Everything is in this folder.

STARTING
1. Double click start.bat.
2. TWO windows open:
   - PCSX-Redux, the PlayStation: its screen shows the kernel's boot messages;
   - the black console "PSXLinux - serial console": the terminal on the PlayStation's serial
     port. YOU TYPE HERE.
3. The prompt takes ABOUT TWO MINUTES: everything is read from the memory cards, 128 bytes at a
   time, as on the real console. It has not hung.
4. The serial console shows:
     PSXLinux (Runix, uClinux 2.4) on a 2 MB Sony PlayStation
     ...
     BusyBox v0.60.3 Built-in shell (msh)
     #
   Click on the serial console to type.

WHAT TO DO
Commands: ls cat echo mount umount ps uname free mkdir rmdir rm pwd dmesg sync sleep kill uptime
          ln true false halt reboot poweroff
Try:      uname -a           (Linux 2.4.0 mipsnommu)
          cat /proc/cpuinfo  (PlayStation PSX, MIPS R3000)
          free               (about 200 KB free with the shell running)
          ps
          ls -l /bin
msh has no line editing or history; Backspace deletes. Each command takes a few seconds to start:
it is loaded whole from the memory card.
The root file system is READ ONLY: mkdir, rm and the like answer "Read-only file system". That is
on purpose, so closing the windows at any time never damages the cards.

STOPPING
Close the PCSX-Redux window and the serial console. Type  poweroff  first to watch it halt.

MESSAGES THAT LOOK WRONG BUT ARE NOT
- On the PlayStation screen: "initialize_kbd: Keyboard failed self test". The kernel looks for
  the USB keyboard of Runix's expansion board, which a PlayStation does not have. Typing goes
  through the serial port.
- "Another PCSX-Redux is using the serial port": close the other PCSX-Redux.

RESTORING THE CARDS
cards.zip holds clean copies of psxlinux\card1.mcd and psxlinux\card2.mcd.

CONTENTS
  start.bat, start.ps1      the launcher
  terminal.ps1              the serial console (connects to PCSX-Redux on port 6699)
  pcsx-redux\               the emulator; pcsx.json turns on its serial port over TCP
  psxlinux\kernel.exe       the PSXLinux kernel as a PlayStation executable
  psxlinux\card1.mcd        memory card for slot 1 (first half of the disk)
  psxlinux\card2.mcd        memory card for slot 2 (second half)
  cards.zip                 clean copies of both cards

Source, patches and build scripts: https://github.com/ajfa/psxlinux-pcsx-redux

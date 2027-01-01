Sun-3
=====

This configuration builds a root filesystem for the Sun-3 workstations
(68020 with a 68881 FPU and the Sun MMU, e.g. the Sun-3/60). It does
not build a kernel or a bootloader: build the kernel separately with
CONFIG_SUN3=y.

The 224 MB user address space
-----------------------------

The Sun MMU gives each context 256 MB of virtual address space and the
kernel occupies the top 32 MB of it, so on a Sun-3 the kernel's
TASK_SIZE is 0x0E000000 and user space is only 224 MB. This cannot be
raised.

The default m68k link address for executables is 0x80000000, so an
ordinary fixed-address (ET_EXEC) m68k executable cannot be loaded on a
Sun-3 at all: execve() fails. Most Debian m68k binaries are of this
kind.

Position-independent executables (PIE), shared libraries and the
dynamic loader are placed by the kernel instead, starting at
ELF_ET_DYN_BASE, so they load fine. This configuration therefore builds
every executable as PIE (BR2_PIC_PIE, which the toolchain wrapper turns
into -fPIE/-pie), links everything dynamically, and runs
board/sun/sun3/post-build.sh, which fails the build if any ELF file in
the target has a PT_LOAD segment that cannot be mapped below
0x0E000000 (or is not aligned for the Sun-3's 8 KiB pages). It can also
be run by hand on any directory:

  board/sun/sun3/post-build.sh output/target

Kernel requirement
------------------

Mainline Linux sets ELF_ET_DYN_BASE to 0x0D800000 for the Sun-3, which
leaves only 8 MB for a PIE, its interpreter and the brk; programs fail
with "elf segment ... requested but the memory is mapped already". Use
a kernel that lowers it (to 0x04000000, in
arch/m68k/include/asm/elf.h).

Console
-------

The getty is started on "console", i.e. whatever the kernel's console
is: hvc0 when the kernel uses the PROM console, or a serial port.

Build
-----

  $ make sun3_defconfig
  $ make

Result
------

  output/images/rootfs.cpio.gz  - initramfs
  output/images/rootfs.ext4     - root filesystem image

Log in as root, no password.

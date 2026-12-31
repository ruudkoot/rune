/* The oldest glibc a VM built here runs on (docs/plans/lifting-limits.md,
   M9). A program linked against a newer glibc than the one it runs on asks
   for the newest version of every symbol it uses, and glibc 2.38 gave some
   new ones: VMs built on a 2.38 system would refuse to start on 2.34 (RHEL 9,
   where the air-gap kit runs: docs/testing.md, *The air-gap kit*) for those
   symbols alone. So the VMs ask for the older ones, and what rune --native
   links an executable with does as well (docs/native.md):
   - fmod's older version computes the same exact remainder;
   - strtol and the scanfs of 2.38 are C23's, which take 0b1 for a number where
     the base is left open, and which a file that defines _GNU_SOURCE
     (sys_posix.c) is given whatever -std says; the VMs leave no base open.
   The older versions are the oldest of the machine: 2.2.5 on x86-64, 2.0 on a
   32-bit x86, whose fmod has no other, 2.17 on AArch64; and 2.7 on both x86s
   for the scanfs of C99. A build that wants the newest says
   -DRUNE_NEWEST_GLIBC. value.h
   includes this after a header of the C library, so that __GLIBC__ is known,
   and with it every file of the runtime but those of the system layer, of
   which sys_posix.c does itself: so every use of them is bound. */
#ifndef RUNE_GLIBC_FLOOR_H
#define RUNE_GLIBC_FLOOR_H
#if defined(__GLIBC__) && !defined(RUNE_NEWEST_GLIBC)
#if defined(__x86_64__)
__asm__(".symver fmod,fmod@GLIBC_2.2.5");
__asm__(".symver __isoc23_strtol,strtol@GLIBC_2.2.5");
__asm__(".symver __isoc23_sscanf,__isoc99_sscanf@GLIBC_2.7");
__asm__(".symver __isoc23_fscanf,__isoc99_fscanf@GLIBC_2.7");
#elif defined(__i386__)
__asm__(".symver __isoc23_strtol,strtol@GLIBC_2.0");
__asm__(".symver __isoc23_sscanf,__isoc99_sscanf@GLIBC_2.7");
__asm__(".symver __isoc23_fscanf,__isoc99_fscanf@GLIBC_2.7");
#elif defined(__aarch64__)
__asm__(".symver fmod,fmod@GLIBC_2.17");
__asm__(".symver __isoc23_strtol,strtol@GLIBC_2.17");
__asm__(".symver __isoc23_sscanf,__isoc99_sscanf@GLIBC_2.17");
__asm__(".symver __isoc23_fscanf,__isoc99_fscanf@GLIBC_2.17");
#endif
#endif
#endif

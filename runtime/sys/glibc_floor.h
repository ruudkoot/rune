/* The oldest glibc a VM built here runs on (docs/plans/lifting-limits.md,
   M9). A program linked against a newer glibc than the one it runs on asks
   for the newest version of every symbol it uses, and glibc 2.38 gave fmod a
   new one: VMs built on a 2.38 system would refuse to start on 2.34 (RHEL 9,
   where the air-gap kit runs: docs/testing.md, *The air-gap kit*) for that
   symbol alone. The older version computes the same exact remainder, so the
   VMs ask for it. Only on x86-64 glibc, where the older version is 2.2.5; a
   build that wants the newest says -DRUNE_NEWEST_GLIBC. value.h includes this
   after a header of the C library, so that __GLIBC__ is known; every file of
   the runtime includes value.h, and so binds every use of fmod. */
#ifndef RUNE_GLIBC_FLOOR_H
#define RUNE_GLIBC_FLOOR_H
#if defined(__GLIBC__) && defined(__x86_64__) && !defined(RUNE_NEWEST_GLIBC)
__asm__(".symver fmod,fmod@GLIBC_2.2.5");
#endif
#endif

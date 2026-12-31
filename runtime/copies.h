/* runevm --copies N: a program run N times at once, in N VMs of one process
   (runtime/copies.c). */
#ifndef RUNE_COPIES_H
#define RUNE_COPIES_H
#include "vm.h"

typedef struct Copies {
    size_t n;                 /* how many, at least 1 */
    const char *in;           /* each one's standard input, a file each opens; NULL: empty */
    const char *out;          /* copy I's standard output is the file OUT.I; NULL: the process's */
    /* one run from the command line to the program's end, on the thread it
       is called on: makes a VM, gives it the host, says host->ready and
       runs it. It returns only where no VM came to run: a status, the
       reason told. */
    int (*run)(VMHost *host, void *launch);
    void *launch;
} Copies;

/* The process's exit status: the copies' where they are alike -- the same
   status and counts -- and 2, with what differs, where they are not. */
int copies_run(const Copies *o);
#endif

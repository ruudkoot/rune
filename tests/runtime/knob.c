/* bin/runevm-knob: the register VM whose workers are held up, at random by a
   seed (RUNE_KNOB), at the places of the protocols between them -- of the
   scheduler's queues and its sleep (runtime/scheduler.h), of the stop
   (runtime/world.h), and of a fiber that parks and is woken
   (runtime/parking.h): what is a few instructions there lasts as long as a
   turn of the system's now and then, so that another worker comes between.
   A seed does not make a run that can be had again, only another one
   (docs/testing.md, The tiers of tests for workers). */
#define _POSIX_C_SOURCE 200809L   /* nanosleep */
#include "scheduler.h"
#include "world.h"

#include <stdlib.h>
#include <time.h>

static uint32_t seed = 1, threads;   /* threads: atomic */
static __thread uint32_t drawn;

__attribute__((constructor)) static void seeded(void) {
    const char *s = getenv("RUNE_KNOB");
    if (s && *s) seed = (uint32_t)strtoul(s, NULL, 10);
}

/* a sleep, a turn given away, some instructions, or nothing for the most part */
static void held(void) {
    if (!drawn) drawn = (seed * 2654435761u + __atomic_add_fetch(&threads, 1, __ATOMIC_RELAXED) * 40503u) | 1;
    drawn ^= drawn << 13; drawn ^= drawn >> 17; drawn ^= drawn << 5;
    uint32_t r = drawn >> 8;
    if (r % 256 == 0) nanosleep(&(struct timespec){0, 20000 + (long)(r >> 8) % 100000}, NULL);
    else if (r % 32 == 1) sys_thread_rests();
    else if (r % 8 == 2) for (volatile int i = (int)(r >> 8 & 1023); i > 0; i--) ;
}

void sched_at(Sched *s, int me, int place) { (void)s; (void)me; (void)place; held(); }
/* (at the other two the worker has a lock that all of them want) */
void world_at(VM *vm, int place) { (void)vm; if (place != AT_SLEEPS && place != AT_WAITS) held(); }
void parking_at(void) { held(); }

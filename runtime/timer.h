/* Timers: a heap of the times at which something is to happen, the earliest
   first (docs/runtime.md, Operations that wait). A heap has one owner, the
   thread that sets, clears and takes its timers. A Timer lies in what it is
   for -- an operation's record, a fiber -- which keeps it where it is until
   it is taken or cleared. */
#ifndef RUNE_TIMER_H
#define RUNE_TIMER_H

#include <stdint.h>

/* a time that never comes: later than any that sys_clock_ns gives */
#define TIME_NEVER INT64_MAX

typedef struct Timer Timer;
struct Timer {
    int64_t at;       /* when, on sys_clock_ns's clock */
    Timer *next;      /* for whoever took it */
    uint32_t place;   /* where it is in the heap, from 1; 0: it is not set */
    uint32_t turn;    /* two of one time come in the order they were set */
    int what;         /* 0: its user's; the others are io.c's */
};

typedef struct { int64_t at; Timer *timer; } TimerEntry;
typedef struct { TimerEntry *entries; uint32_t n, cap, turn; } TimerHeap;   /* begins as zeros */

/* room for one timer more, which timer_set then has: 0, or -1 */
int timer_room(TimerHeap *h);
/* sets t for the time, or moves it there: 0, or -1 where there is no memory
   for one timer more, which leaves t as it was */
int timer_set(TimerHeap *h, Timer *t, int64_t at);
/* takes t out, if it is in */
void timer_clear(TimerHeap *h, Timer *t);
/* the earliest time in the heap, or TIME_NEVER */
static inline int64_t timer_first(const TimerHeap *h) { return h->n ? h->entries[0].at : TIME_NEVER; }
/* takes out the earliest timer, where its time is not after now, or NULL */
Timer *timer_take(TimerHeap *h, int64_t now);
/* gives back the heap's memory; its timers are the caller's */
void timer_heap_free(TimerHeap *h);

#endif

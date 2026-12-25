/* The heap of timers (timer.h): binary, in an array, each entry with its
   time beside it, so that an entry is moved without a look at the timers it
   passes. A timer knows its entry's place, which is what taking one out of
   the middle needs. */
#include "timer.h"

#include <stdlib.h>

static int before(const TimerEntry *a, const TimerEntry *b) {
    if (a->at != b->at) return a->at < b->at;
    return (int32_t)(a->timer->turn - b->timer->turn) < 0;
}

/* e belongs at i or nearer the first */
static void up(TimerHeap *h, uint32_t i, TimerEntry e) {
    while (i > 0) {
        uint32_t parent = (i - 1) / 2;
        if (!before(&e, &h->entries[parent])) break;
        h->entries[i] = h->entries[parent];
        h->entries[i].timer->place = i + 1;
        i = parent;
    }
    h->entries[i] = e;
    e.timer->place = i + 1;
}

/* e belongs at i or further down */
static void down(TimerHeap *h, uint32_t i, TimerEntry e) {
    for (;;) {
        uint32_t child = 2 * i + 1;
        if (child >= h->n) break;
        if (child + 1 < h->n && before(&h->entries[child + 1], &h->entries[child])) child++;
        if (!before(&h->entries[child], &e)) break;
        h->entries[i] = h->entries[child];
        h->entries[i].timer->place = i + 1;
        i = child;
    }
    h->entries[i] = e;
    e.timer->place = i + 1;
}

static void place(TimerHeap *h, uint32_t i, TimerEntry e) {
    if (i > 0 && before(&e, &h->entries[(i - 1) / 2])) up(h, i, e); else down(h, i, e);
}

int timer_room(TimerHeap *h) {
    if (h->n < h->cap) return 0;
    if (h->cap >= (uint32_t)1 << 27) return -1;
    uint32_t cap = h->cap ? h->cap * 2 : 16;
    TimerEntry *more = realloc(h->entries, cap * sizeof *more);
    if (!more) return -1;
    h->entries = more;
    h->cap = cap;
    return 0;
}
int timer_set(TimerHeap *h, Timer *t, int64_t at) {
    if (!t->place && timer_room(h) != 0) return -1;
    TimerEntry e = { at, t };
    t->at = at;
    t->turn = h->turn++;
    if (t->place) place(h, t->place - 1, e);
    else up(h, h->n++, e);
    return 0;
}

void timer_clear(TimerHeap *h, Timer *t) {
    if (!t->place) return;
    uint32_t i = t->place - 1;
    t->place = 0;
    TimerEntry last = h->entries[--h->n];
    if (i < h->n) place(h, i, last);
}

Timer *timer_take(TimerHeap *h, int64_t now) {
    if (!h->n || h->entries[0].at > now) return NULL;
    Timer *t = h->entries[0].timer;
    timer_clear(h, t);
    return t;
}

void timer_heap_free(TimerHeap *h) {
    free(h->entries);
    h->entries = NULL;
    h->n = h->cap = 0;
}

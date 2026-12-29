/* The scheduler's queues and its idle protocol (scheduler.h). The order of the
   accesses is what makes this file right, so each says why it has the order
   it has; GenMC holds the file as it stands to the memory models of C11 and
   below (tests/concurrency/genmc), the models Park.tla and Ring.tla hold the
   protocol, and tests/runtime/scheduler_test.c runs both. */
#include "scheduler.h"
#include "sys/sys.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if defined(__GNUC__)
#define LOAD(p, order) __atomic_load_n((p), __ATOMIC_##order)
#define STORE(p, v, order) __atomic_store_n((p), (v), __ATOMIC_##order)
#define SWAP(p, v) __atomic_exchange_n((p), (v), __ATOMIC_ACQ_REL)
#define EXCHANGED(p, v) __atomic_exchange_n((p), (v), __ATOMIC_ACQ_REL)
#define ADD(p, v) __atomic_add_fetch((p), (v), __ATOMIC_SEQ_CST)
#define EXCHANGE(p, was, v) __atomic_compare_exchange_n((p), (was), (v), 0, __ATOMIC_SEQ_CST, __ATOMIC_RELAXED)
#define FENCE() __atomic_thread_fence(__ATOMIC_SEQ_CST)
#else
/* a compiler without the words: such a build has one worker */
#define LOAD(p, order) (*(p))
#define STORE(p, v, order) ((void)(*(p) = (v)))
static SchedTask *swapped(SchedTask **p, SchedTask *v) { SchedTask *was = *p; *p = v; return was; }
#define SWAP(p, v) swapped((p), (v))
static int exchanged(int *p, int v) { int was = *p; *p = v; return was; }
#define EXCHANGED(p, v) exchanged((p), (v))
#define ADD(p, v) (*(p) += (v))
#define EXCHANGE(p, was, v) (*(p) == *(was) ? (*(p) = (v), 1) : (*(was) = *(p), 0))
#define FENCE() ((void)0)
#endif

#if defined(__x86_64__) || defined(__i386__)
#define RELAX() __builtin_ia32_pause()
#elif defined(__aarch64__)
#define RELAX() __asm__ volatile ("yield")
#else
#define RELAX() ((void)0)
#endif

/* what a switch of fibers does each time */
#if defined(__GNUC__)
#define ALWAYS inline __attribute__((always_inline))
#define NEVER __attribute__((noinline))
#else
#define ALWAYS inline
#define NEVER
#endif

#ifdef RUNE_PLACES
#define AT(s, me, place) sched_at((s), (me), SCHED_##place)
#else
#define AT(s, me, place) ((void)0)
#endif

/* ---- the numbers: those of the runtimes that were read. SLOT_ROW from 1 to 8
   and SCHED_LONG from 16 to 64 change the counts of ten loads at 4 and at 16
   workers, but not in a direction that the loads have in common */
#ifndef SCHED_ROOM
#define SCHED_ROOM 256           /* tasks in a queue of a worker's, a power of two */
#endif
#define SLOT_ROW 3               /* tasks from the slot one after another, before the other queues have a turn */
#define JUSTICE 61               /* every so many tasks a worker begins once with LATER, and once with the injection queue */
#ifndef SCHED_LONG
#define SCHED_LONG 32            /* from a deque with more than this a thief takes half, else one */
#endif
#define TRIES 4                  /* at one victim, where another thief was faster */
/* those of the watch, which are options (SchedRule): what is measured on one machine */
#ifndef SCHED_WATCH
#define SCHED_WATCH 50000
#endif
#ifndef SCHED_WATCH_MOST
#define SCHED_WATCH_MOST 400000
#endif
#ifndef SCHED_YOUNG
#define SCHED_YOUNG 5000
#endif
#ifndef SCHED_LOOKS
#define SCHED_LOOKS 10
#endif
#define APART 128                /* bytes: two lines, which a processor may fetch together */

/* ---- the state */
enum { READY, LATER, QUEUES };   /* the two queues of a worker's own: the deque, and first in first out */
enum { FREE, HELD, READY_NOW };  /* SchedTask.state */

/* Where a queue of SCHED_ROOM places begins and ends. Both only grow, but for
   `bottom` within `take`; they go on from 0 where a size_t ends, so that a
   length is their difference as a signed number */
typedef struct {
    size_t top;                  /* the oldest: what thieves take */
    size_t bottom;               /* past the newest: where the owner puts */
} Ends;

typedef struct {
    /* what others read of a worker, one line of memory: a probe costs no more */
    Ends ends[QUEUES];
    SchedTask *slot;
    uint32_t fills;              /* how often it was filled: who sees the same number twice sees the same task */
    char apart[APART - (2 * QUEUES + 1) * sizeof(size_t) - sizeof(uint32_t)];
    SchedTask *room[QUEUES][SCHED_ROOM];
    /* the owner's */
    int searching;               /* it is counted in the word as a searcher */
    int called;                  /* a wake took it from its sleep, and it has found nothing yet */
    int between;                 /* sched_next gave NULL: it runs no task, and asks again before it does */
    int owed;                    /* what became ready meanwhile was put in a queue of its own, and nobody was told */
    unsigned turn, row, overs;   /* the tasks it has had, how many of the last were the slot's, and the times that were over */
    uint32_t random;
    uint32_t done;               /* what the others had done by its last search (`search`), and how many searches in a row found that unchanged */
    int quiet;
    uint32_t seen[SCHED_MOST];   /* the fills of each other's slot at the first look of a search, where it had a task */
    SchedCounts counts;          /* written by the owner */
    /* under the idle lock */
    int64_t until;               /* asleep: what it sleeps until, or an earlier time that a message was sent for */
    int told;                    /* awake: something was left where it hears it (sched_tell) */
} Own;
/* one after another, each from the beginning of a line */
typedef union { Own own; char size[(sizeof(Own) + APART - 1) / APART * APART]; } Place;

/* The word: how many search and how many sleep, in one, so that who
   registers as a sleeper leaves the searchers in the same instant; and
   whether one of the sleepers watches (`rest`) */
#define SEARCHER ((uint32_t)1)
#define SLEEPER ((uint32_t)1 << 16)
#define WATCHER ((uint32_t)1 << 15)
#define SEARCHERS(w) ((int)((w) & (WATCHER - 1)))
#define SLEEPERS(w) ((int)((w) >> 16))

struct Sched {
    /* read by whoever makes a task ready, written as workers begin and end to search and to sleep */
    uint32_t word;
    uint32_t asleep[SCHED_MOST / 32];   /* one bit a worker: it is registered as a sleeper, and its queues are empty */
    int over;
    int watcher;                 /* the sleeper that watches, or -1 (under the idle lock) */
    char apart[APART];
    int64_t pace;                /* for how long the next that watches sleeps: twice as long each time, until a search finds something */
    /* the idle lock: `asleep`, the sleepers' half of the word and WATCHER, `watcher`, `over`, and a worker's `until` and `told` */
    SysLock *idle;
    /* the injection queue: read without its lock for whether it is empty */
    size_t ninjected;
    SysLock *inject;
    SchedTask *first, *last;
    char apart2[APART];
    /* never written while the workers run */
    SchedCalls calls;
    void *of;
    int n;
    int live;                    /* the workers there are: 1 before the others are started (sched_lives), and in the child of a fork */
    SchedRule rule;
    int nsteps;
    short steps[SCHED_MOST];     /* the numbers below n that share no divisor with it: a search visits every worker in steps of one */
    void *block;
    Place *places;
    SchedCounts outside;         /* of threads that are no workers; each count under the lock it is made under */
};

static Own *own(Sched *s, int k) { return &s->places[k].own; }

/* a count that one thread at a time writes, and any may read */
#define COUNT(counts, what, k) STORE(&(counts)->what, LOAD(&(counts)->what, RELAXED) + (size_t)(k), RELAXED)
static SchedCounts *counts_of(Sched *s, int from) { return from < 0 ? &s->outside : &s->places[from].own.counts; }

static int asleep(Sched *s, int k) { return LOAD(&s->asleep[k / 32], RELAXED) >> (k % 32) & 1; }
static void mark(Sched *s, int k, int sleeps) {   /* under the idle lock */
    uint32_t bit = (uint32_t)1 << (k % 32), was = LOAD(&s->asleep[k / 32], RELAXED);
    STORE(&s->asleep[k / 32], sleeps ? was | bit : was & ~bit, RELAXED);
}

/* under the idle lock: what the word has of k beside that it sleeps; and k sleeps no more, once the word says so */
static uint32_t watcher(const Sched *s, int k) { return k == s->watcher ? WATCHER : 0; }
static void gets_up(Sched *s, int k) {
    mark(s, k, 0);
    if (k == s->watcher) s->watcher = -1;
}

enum { NOTHING, SLOT, MORE };    /* what is told of: a task in a slot, or one that is anywhere else */
static ALWAYS void notify(Sched *s, int from, int what);

/* ---- a queue of a worker's own (Chase and Lev 2005; in C11 by Le, Pop,
   Cohen and Zappa Nardelli 2013, here with EVERY store to `bottom` a release
   store: as published, `take` lowers it by a relaxed one, and a thief that
   reads that value may read a place before the task was put there (S4 of
   tests/concurrency/mutants.tsv: the model of C11 allows it, and no
   processor of ours has shown it). It costs nothing on x86.

   The two queues are one structure. READY is the deque, whose owner takes
   the newest (`take`); from LATER everybody takes the oldest, the owner too
   (`steal`). */
static size_t length(Own *o, int q) {
    size_t top = LOAD(&o->ends[q].top, RELAXED), bottom = LOAD(&o->ends[q].bottom, RELAXED);
    return (ptrdiff_t)(bottom - top) > 0 ? bottom - top : 0;
}

/* the owner: 0: it is full */
static int push(Own *o, int q, SchedTask *t) {
    size_t bottom = LOAD(&o->ends[q].bottom, RELAXED);
    size_t top = LOAD(&o->ends[q].top, ACQUIRE);   /* after the thief that raised it has read its place, which is written anew */
    if (bottom - top >= SCHED_ROOM) return 0;
    STORE(&o->room[q][bottom % SCHED_ROOM], t, RELAXED);
    STORE(&o->ends[q].bottom, bottom + 1, RELEASE);   /* who sees the new end sees the place, and the task */
    return 1;
}

/* the owner takes the newest of READY */
static SchedTask *take(Sched *s, Own *o, int me) {
    Ends *e = &o->ends[READY];
    size_t bottom = LOAD(&e->bottom, RELAXED);
    size_t top = LOAD(&e->top, RELAXED);
    if (bottom == top) return NULL;                /* only thieves raise `top`: empty is empty */
    STORE(&e->bottom, --bottom, RELEASE);
    FENCE();   /* this end written, then the other read; a thief does it the other way round, so that not both miss the other */
    AT(s, me, AT_TAKE);
    top = LOAD(&e->top, RELAXED);
    SchedTask *t = NULL;
    if ((ptrdiff_t)(bottom - top) >= 0) {
        t = LOAD(&o->room[READY][bottom % SCHED_ROOM], RELAXED);
        if (bottom != top) return t;               /* another is left: no thief comes this far */
        AT(s, me, AT_LAST);
        if (!EXCHANGE(&e->top, &top, top + 1)) t = NULL;   /* the last: the thieves are after it too, and one gets it */
    }
    STORE(&e->bottom, bottom + 1, RELEASE);
    (void)s; (void)me;
    return t;
}

/* Anybody takes the oldest. NULL: there is none, or, with *lost, another was faster */
static SchedTask *steal(Sched *s, Own *o, int me, int q, int *lost) {
    size_t top = LOAD(&o->ends[q].top, ACQUIRE);
    FENCE();
    size_t bottom = LOAD(&o->ends[q].bottom, ACQUIRE);   /* with the store of `push`: the place, and the task */
    *lost = 0;
    if ((ptrdiff_t)(bottom - top) <= 0) return NULL;
    SchedTask *t = LOAD(&o->room[q][top % SCHED_ROOM], RELAXED);
    AT(s, me, AT_STEAL);
    if (!EXCHANGE(&o->ends[q].top, &top, top + 1)) { *lost = 1; return NULL; }
    (void)s; (void)me;
    return t;
}
/* the same by the owner, who wants one if there is one */
static SchedTask *oldest(Sched *s, Own *o, int me, int q) {
    int lost;
    SchedTask *t;
    if (!length(o, q)) return NULL;   /* (`top` never falls: where it is the end it is that until the owner puts) */
    do t = steal(s, o, me, q, &lost); while (!t && lost);
    return t;
}

/* ---- the slot: its owner alone fills it, and whoever wants the task takes it by an exchange */
static ALWAYS SchedTask *fill(Own *o, SchedTask *t) {   /* what it held */
    STORE(&o->fills, o->fills + 1, RELAXED);       /* (a thief that sees the new count with the old task takes that one a little early: no more) */
    if (LOAD(&o->slot, RELAXED)) return SWAP(&o->slot, t);
    STORE(&o->slot, t, RELEASE);                   /* empty, it stays so until the owner fills it */
    return NULL;
}
static SchedTask *unfill(Own *o) { return LOAD(&o->slot, RELAXED) ? SWAP(&o->slot, NULL) : NULL; }

/* whether another worker would find a task here */
static int any(Own *o) { return length(o, READY) || length(o, LATER) ? MORE : LOAD(&o->slot, RELAXED) ? SLOT : NOTHING; }

/* ---- the injection queue */
static void inject(Sched *s, int from, SchedTask *first, SchedTask *last, size_t n) {
    sys_lock_take(s->inject);
    last->next = NULL;
    if (s->last) s->last->next = first; else s->first = first;
    s->last = last;
    STORE(&s->ninjected, s->ninjected + n, RELAXED);
    COUNT(counts_of(s, from), injected, n);
    sys_lock_give(s->inject);
}

/* A queue of the worker's own is full: the older half of it is everybody's.
   A deque that grew would ask for memory where a task is made ready, which
   cannot fail, and would keep an old array until no thief reads it; and who
   has more than SCHED_ROOM tasks waiting has work for all. One lock for
   half a queue of tasks.
     It is told of here, and not by who tells of the task that the queue was
   full for: a worker that hears its context tells of nothing before it has
   its next task, and then of what is in its own queues (`run`). While the
   half was on its way others may have emptied those, looked for the last time
   and gone to sleep, and nobody would know of it */
static void spill(Sched *s, int me, int q) {
    SchedTask *first = NULL, *last = NULL, *t;
    size_t n = 0;
    while (n < SCHED_ROOM / 2 && (t = oldest(s, own(s, me), me, q))) {
        if (last) last->next = t; else first = t;
        last = t;
        n++;
    }
    if (!n) return;
    AT(s, me, AT_SPILL);
    COUNT(&s->places[me].own.counts, spilled, n);
    inject(s, me, first, last, n);
    notify(s, me, MORE);
}
/* Whoever puts notifies afterwards, once for all it has put (or `owed` says
   that it will): a task that is on its way from one queue to another is in
   none, and who looks everywhere for the last time may miss it */
static void put(Sched *s, int me, int q, SchedTask *t) {
    AT(s, me, AT_PUT);
    while (!push(own(s, me), q, t)) spill(s, me, q);
}

/* ---- waking (D18): a task is in a queue, and there has to be a worker that
   comes by. One that searches will: it finds this task, or it finds another
   and wakes the next searcher (`run`), or it finds none, registers as a
   sleeper and looks everywhere once more (`rest`). So a sleeper is woken only
   where nobody searches, and it is counted as a searcher from here on, so
   that a hundred tasks made ready at once wake one worker, which wakes the
   next when it has found one.
     The fence is Dekker's: here the task, then the word; in `rest` the word,
   then the queues. It is a fence and a plain read, and no write of a word
   that every worker writes: with nobody asleep a task made ready costs the
   other workers nothing (D23).
     A task in a slot is its worker's next, mostly in less time than another
   takes to wake: two fibers that wait for each other would wake one at each
   turn, for nothing. So where one of the sleepers watches it is left to that
   one, which comes by without a message (`rest`). A task anywhere else is
   work for another at once. */
static ALWAYS int watched(uint32_t w, int what) { return w & WATCHER && what == SLOT; }
static void wake_one(Sched *s, int from, int what);
static ALWAYS void notify(Sched *s, int from, int what) {
    FENCE();
    AT(s, from, AT_NOTIFY);
    uint32_t w = LOAD(&s->word, RELAXED);
    if (!SEARCHERS(w) && SLEEPERS(w) && !watched(w, what)) wake_one(s, from, what);
}
static void wake_one(Sched *s, int from, int what) {
    uint32_t w;
    int to = -1;
    sys_lock_take(s->idle);
    w = LOAD(&s->word, RELAXED);
    while (!SEARCHERS(w) && SLEEPERS(w) && !watched(w, what)) {
        /* the lowest number: so the workers that a small load needs are the same ones */
        int k = 0;
        while (!asleep(s, k)) k++;
        if (EXCHANGE(&s->word, &w, w - SLEEPER + SEARCHER - watcher(s, k))) {
            to = k;
            gets_up(s, k);
            COUNT(counts_of(s, from), wakes, 1);
            break;
        }
    }
    sys_lock_give(s->idle);
    if (to < 0) return;
    AT(s, from, AT_WAKE);
    s->calls.wake(s->of, from, to);
}

/* ---- what is ready at the worker's own place, and in the injection queue */
/* The injection queue's oldest: one to run, and with it this worker's share
   of the others, `most` at most, for its own deque */
static SchedTask *uninject(Sched *s, int me, size_t most) {
    if (!LOAD(&s->ninjected, RELAXED)) return NULL;
    Own *o = own(s, me);
    SchedTask *some[SCHED_ROOM / 2];
    size_t n, room = SCHED_ROOM - length(o, READY);
    sys_lock_take(s->inject);
    n = s->ninjected / (size_t)s->live + 1;
    if (n > most) n = most;
    if (n > room) n = room ? room : 1;
    if (n > s->ninjected) n = s->ninjected;
    for (size_t i = 0; i < n; i++) { some[i] = s->first; s->first = s->first->next; }
    if (!s->first) s->last = NULL;
    STORE(&s->ninjected, s->ninjected - n, RELAXED);
    sys_lock_give(s->inject);
    if (!n) return NULL;
    /* the newest is taken first there: so they run in the order they came in */
    for (size_t i = n; i > 1; i--) put(s, me, READY, some[i - 1]);
    if (n > 1) notify(s, me, MORE);
    return some[0];
}

/* The slot, the deque, LATER, the injection queue. But the slot not for ever:
   two tasks that wake each other would keep everything else waiting. And the
   two queues that come last come first once in JUSTICE tasks.
     The oldest of the deque waits as long as the newer ones make others. It
   has its turn by the clock, when a task's time is `over`, and never by the
   count of tasks: a program that forks and joins has few tasks ready at once
   because its workers finish the newest first, and each of the oldest that
   is begun before that adds a whole branch to them. With one in JUSTICE a
   tree of four million small tasks on one worker had 14,383 ready at once,
   and 20 without. */
static SchedTask *own_next(Sched *s, int me, int over) {
    Own *o = own(s, me);
    SchedTask *t = NULL;
    enum { NONE, OLDEST, BEHIND, INJECTED } first = NONE;
    if (over) first = OLDEST + o->overs++ % 3;
    else if (o->turn % JUSTICE == JUSTICE / 3) first = INJECTED;
    else if (o->turn % JUSTICE == JUSTICE / 2) first = BEHIND;
    o->turn++;
    if (first == OLDEST) t = oldest(s, o, me, READY);
    else if (first == BEHIND) t = oldest(s, o, me, LATER);
    else if (first == INJECTED) t = uninject(s, me, 1);
    if (!t && o->row < SLOT_ROW && (t = unfill(o))) {
        o->row++;
        COUNT(&o->counts, slots, 1);
        return t;
    }
    o->row = 0;
    if (!t) t = take(s, o, me);
    if (!t) t = oldest(s, o, me, LATER);
    if (!t) t = uninject(s, me, SCHED_ROOM / 2);
    if (!t && (t = unfill(o))) COUNT(&o->counts, slots, 1);
    return t;
}

/* ---- the search */
/* More than half of those that do not sleep need not search */
static int may_search(Sched *s) {
    uint32_t w = LOAD(&s->word, RELAXED);
    while (2 * SEARCHERS(w) < s->live - SLEEPERS(w))
        if (EXCHANGE(&s->word, &w, w + SEARCHER)) return 1;
    return 0;
}

/* One task of the victim's, and half of its deque where that is long. What
   is taken beside the one is put in the thief's own deque and nobody is
   told: the thief is counted as a searcher still, and wakes the next */
static SchedTask *rob(Sched *s, int me, Own *v, int slot) {
    Own *o = own(s, me);
    SchedTask *t = NULL, *more;
    int lost = 1;
    size_t n = 1;
    for (int i = 0; i < TRIES && lost && !t; i++) t = steal(s, v, me, READY, &lost);
    if (t) {
        size_t half = (length(v, READY) + 1) / 2;
        if (half > SCHED_ROOM / 2) half = SCHED_ROOM / 2;
        if (half > SCHED_LONG / 2)
            for (; n < half && (more = steal(s, v, me, READY, &lost)); n++) put(s, me, READY, more);
    } else {
        lost = 1;
        for (int i = 0; i < TRIES && lost && !t; i++) t = steal(s, v, me, LATER, &lost);
        if (t) COUNT(&o->counts, behind, 1);
        else if (slot && (t = unfill(v))) COUNT(&o->counts, unslotted, 1);
    }
    if (t) { COUNT(&o->counts, steals, 1); COUNT(&o->counts, stolen, n); }
    return t;
}

static void pauses(int64_t ns) {
    int64_t until = sys_clock_ns() + ns;
    do for (int i = 0; i < 32; i++) RELAX(); while (sys_clock_ns() < until);
}
/* Every other worker, in an order drawn anew, and the injection queue
   again. A worker that sleeps has nothing, which its bit says: its memory is
   not looked at.
     What is in a slot is left alone at first: its worker is about to run it,
   where it is at nothing long. Where nothing else is found the search waits
   for `young` and looks once more, and takes a task that has been in its slot
   for all of that time. So a search passes over none that was there before it
   began.
     On its way it adds up how often a slot was filled and a queue put to: by
   that a worker that watches sees whether the others are at anything */
static SchedTask *search(Sched *s, int me) {
    Own *o = own(s, me);
    SchedTask *t;
    if (s->live > 1) {
        o->random ^= o->random << 13; o->random ^= o->random >> 17; o->random ^= o->random << 5;
        int first = (int)(o->random % (unsigned)s->n), step = s->steps[(o->random >> 16) % (unsigned)s->nsteps];
        int slots = 0;
        for (int again = 0; again < 2; again++) {
            uint32_t done = 0;
            for (int i = 0, k = first; i < s->n; i++, k = (k + step) % s->n) {
                if (k == me || asleep(s, k)) continue;
                Own *v = own(s, k);
                COUNT(&o->counts, probes, 1);
                uint32_t fills = LOAD(&v->fills, RELAXED);
                done += fills + (uint32_t)LOAD(&v->ends[READY].bottom, RELAXED) + (uint32_t)LOAD(&v->ends[LATER].bottom, RELAXED);
                t = rob(s, me, v, !s->rule.young || (again && o->seen[k] == fills));
                if (t && s->calls.stole) s->calls.stole(s->of, me, k, t);
                if (t) return t;
                int full = LOAD(&v->slot, RELAXED) != NULL;
                o->seen[k] = full ? fills : fills - 1;
                slots += full;
            }
            if (!again) { o->quiet = done == o->done ? o->quiet + 1 : 0; o->done = done; }
            if (!slots) break;
            if (again) break;
            AT(s, me, AT_YOUNG);
            pauses(s->rule.young);
        }
    }
    return uninject(s, me, SCHED_ROOM / 2);
}

/* ---- the sleep */
/* the same look by a worker that is registered, which takes nothing */
static int look(Sched *s, int me) {
    int found = NOTHING;
    if (LOAD(&s->ninjected, RELAXED)) return MORE;
    for (int k = 0; s->live > 1 && k < s->n; k++) {
        if (k == me || asleep(s, k)) continue;
        COUNT(&s->places[me].own.counts, looks, 1);
        int is = any(own(s, k));
        if (is == MORE) return MORE;
        if (is) found = is;
    }
    return found;
}

/* Under the idle lock: whether the worker is still registered. One that is
   not was taken off by who sends it a message, and is counted as a searcher */
static int still_asleep(Sched *s, int me) {
    if (asleep(s, me)) return 1;
    own(s, me)->searching = own(s, me)->called = 1;
    return 0;
}

/* It is back from its sleep. Its bit says that its queues are empty: it is
   taken away before the worker hears what came. And the worker may have been
   taken off meanwhile, whatever woke it: then it is a searcher, and the
   message is still to come. One that watched is one from here on, whatever
   woke it: it looks for what was left to it. (In one step: who fills a slot
   between two would wake another for nothing) */
static void is_up(Sched *s, int me) {
    Own *o = own(s, me);
    sys_lock_take(s->idle);
    o->told = 0;
    if (still_asleep(s, me)) {
        o->searching = s->watcher == me;
        ADD(&s->word, (o->searching ? SEARCHER : 0) - watcher(s, me) - SLEEPER);
        gets_up(s, me);
    }
    sys_lock_give(s->idle);
}

/* Nothing is ready: the worker registers as a sleeper, looks once more, and
   sleeps. 1: there is something, and it searches again; 0: it is to hear its
   context.
     EVERY worker looks once more, not the last searcher alone: one that was
   not allowed to search registers too, and who then makes a task ready may
   have read the word before it did ("allcheck" of Park.tla; Tokio's rule,
   the last searcher alone, strands a task there).
     ONE OF THE SLEEPERS WATCHES, where another worker is at work: it sleeps
   for so long at most, and then searches, as if it had been woken. As long as
   there is one, the word says so, a task in a slot is told to nobody and the
   last look passes over those: this one comes for it. So such a task waits
   beside a sleeping worker for no longer than the watcher's sleep, a search's
   `young`, and what the system takes to end a sleep. While nothing is found
   it sleeps twice as long each time, up to `most`: a program whose fibers
   only ever wait for each other keeps it for nothing. And where the others
   have made nothing ready for `looks` searches they are at something long, or
   at nothing: the worker goes to sleep without a watch, and what is put in a
   slot after that wakes one again. */
static int rest(Sched *s, int me, int64_t until) {
    Own *o = own(s, me);
    AT(s, me, AT_REST);
    sys_lock_take(s->idle);
    if (s->over || o->told) {
        o->told = 0;
        sys_lock_give(s->idle);
        return 0;
    }
    uint32_t w = LOAD(&s->word, RELAXED);
    if (s->rule.watch && s->watcher < 0 && o->quiet < s->rule.looks && SLEEPERS(w) + 1 < s->live) {
        int64_t pace = LOAD(&s->pace, RELAXED), then = sys_clock_ns() + pace;
        STORE(&s->pace, 2 * pace < s->rule.most ? 2 * pace : s->rule.most, RELAXED);
        if (then < until) until = then;
        s->watcher = me;
    }
    o->until = until;
    mark(s, me, 1);
    w = ADD(&s->word, (o->searching ? SLEEPER - SEARCHER : SLEEPER) + watcher(s, me));
    o->searching = 0;
    sys_lock_give(s->idle);
    if (o->called) COUNT(&o->counts, futile, 1);
    o->called = 0;
    FENCE();   /* the word, then the queues: the other half of the fence in `notify` */
    AT(s, me, AT_LOOK);
    if (look(s, me) > (w & WATCHER ? SLOT : NOTHING)) {
        /* Somebody has to come for it. Who searches will, or looks once more after this. Where nobody does it is
           this worker, which needs no message */
        sys_lock_take(s->idle);
        if (still_asleep(s, me)) {
            w = LOAD(&s->word, RELAXED);
            while (!SEARCHERS(w))
                if (EXCHANGE(&s->word, &w, w - SLEEPER + SEARCHER - watcher(s, me))) {
                    gets_up(s, me);
                    o->searching = 1;
                    break;
                }
        }
        sys_lock_give(s->idle);
        if (o->searching) return 1;
    }
    AT(s, me, AT_SLEEP);
    COUNT(&o->counts, parks, 1);
    s->calls.sleep(s->of, me, until, SLEEPERS(w) == s->live);
    AT(s, me, AT_WOKE);
    is_up(s, me);
    return 0;
}

/* The worker has a task. The last who searched wakes the next, if any sleeps
   and there is anything for it: whoever made a task ready while it searched
   woke nobody. It looks for that after it has left the searchers, and not
   before: what is put anywhere after its look finds nobody who searches. (To
   wake the next without a look costs a wake for nothing at each turn of a
   program that has work for one more, and no more.) And one that heard
   of several between two tasks, and has taken one, says that there are more:
   those that are in its own queues still. What a thief has of them is the
   thief's to tell of, and what went to the injection queue was told of there
   (`spill`) */
void sched_aside(Sched *s, int me) {
    Own *o = own(s, me);
    int owed = o->owed ? any(o) : NOTHING;
    AT(s, me, AT_FOUND);
    o->between = o->owed = o->called = 0;
    o->quiet = 0;
    if (o->searching) {
        o->searching = 0;
        uint32_t w = ADD(&s->word, 0 - SEARCHER);
        if (!SEARCHERS(w) && SLEEPERS(w)) {
            FENCE();   /* the word, then the queues, as in `rest` */
            AT(s, me, AT_HANDS);
            owed = any(o);
            if (owed != MORE) { int is = look(s, me); if (is > owed) owed = is; }
        }
    }
    if (owed) notify(s, me, owed);
}
static SchedTask *run(Sched *s, int me, SchedTask *t) {
    sched_aside(s, me);
    STORE(&t->state, HELD, RELAXED);
    COUNT(&own(s, me)->counts, runs, 1);
    return t;
}

/* ---- the calls */
void sched_holds(SchedTask *t) { STORE(&t->state, HELD, RELAXED); }
void sched_lets(SchedTask *t) { STORE(&t->state, FREE, RELEASE); }

/* The state of a task. READY is said by who wakes it, FREE by the worker that
   had it, each by one exchange of the word, and the second of the two puts it
   in a queue: so no task is in one while a worker still has it. A task that
   is made ready while it is READY has two that believe that it is theirs to
   wake: nothing that follows could be right */
static ALWAYS int may_queue(SchedTask *t) {
    if (LOAD(&t->state, ACQUIRE) == FREE) { STORE(&t->state, READY_NOW, RELAXED); return 1; }   /* its worker has let go: nobody but the caller says anything of it from there on */
    int was = EXCHANGED(&t->state, READY_NOW);
    if (was == READY_NOW) { fprintf(stderr, "rune: a task was made ready twice\n"); abort(); }
    return was == FREE;
}
/* a task is in a queue of the worker's own */
static ALWAYS void tell(Sched *s, int me, int what) { if (own(s, me)->between) own(s, me)->owed = 1; else notify(s, me, what); }
static ALWAYS void slot(Sched *s, int me, SchedTask *t) {
    AT(s, me, AT_PUT);
    SchedTask *was = fill(own(s, me), t);
    if (was) put(s, me, READY, was);
    tell(s, me, was ? MORE : SLOT);
}

void sched_ready(Sched *s, int me, SchedTask *t) { if (may_queue(t)) slot(s, me, t); }

void sched_behind(Sched *s, int me, SchedTask *t) {
    if (!may_queue(t)) return;
    put(s, me, LATER, t);
    tell(s, me, MORE);
}

void sched_inject(Sched *s, int from, SchedTask *t) {
    if (!may_queue(t)) return;
    AT(s, from, AT_PUT);
    inject(s, from, t, t, 1);
    notify(s, from, MORE);
}

void sched_yields(Sched *s, int me, SchedTask *t) {
    STORE(&t->state, READY_NOW, RELAXED);              /* it waits for nothing: nobody else has a word on it */
    put(s, me, LATER, t);
    notify(s, me, MORE);
}

void sched_leaves(Sched *s, int me, SchedTask *t) {
    AT(s, me, AT_LEAVE);
    if (EXCHANGED(&t->state, FREE) == HELD) return;
    STORE(&t->state, READY_NOW, RELAXED);              /* it was woken meanwhile, and will not be again before it has run */
    slot(s, me, t);
}

SchedTask *sched_other(Sched *s, int me, int over) {
    SchedTask *t = own_next(s, me, over);
    return t ? run(s, me, t) : NULL;
}

static NEVER SchedTask *any_next(Sched *s, int me, int64_t until);
SchedTask *sched_next(Sched *s, int me, int64_t until) {
    Own *o = own(s, me);
    /* what it mostly is, in few steps: the slot's, where nothing else has its turn (own_next) and nothing is to be told (sched_aside) */
    SchedTask *mine;
    if (o->row < SLOT_ROW && !(o->searching | o->between | o->owed | o->called) && o->turn % JUSTICE != JUSTICE / 3 && o->turn % JUSTICE != JUSTICE / 2
        && !LOAD(&s->over, RELAXED) && (mine = unfill(o))) {
        o->turn++;
        o->row++;
        STORE(&mine->state, HELD, RELAXED);
        COUNT(&o->counts, slots, 1);
        COUNT(&o->counts, runs, 1);
        return mine;
    }
    return any_next(s, me, until);
}
static SchedTask *any_next(Sched *s, int me, int64_t until) {
    Own *o = own(s, me);
    while (!LOAD(&s->over, RELAXED)) {
        SchedTask *t = own_next(s, me, 0);
        if (!t) {
            if (!o->searching) o->searching = may_search(s);
            if (o->searching) {
                t = search(s, me);
                if (t && LOAD(&s->pace, RELAXED) != s->rule.watch) STORE(&s->pace, s->rule.watch, RELAXED);
            }
        }
        if (t) return run(s, me, t);
        int again = rest(s, me, until);
        FENCE();   /* the word, which counts it no more as asleep, then what the caller looks at: `sched_asleep` has the other half */
        if (!again) break;
    }
    o->between = 1;
    return NULL;
}

void sched_tell(Sched *s, int from, int to, int64_t at) {
    Own *o = own(s, to);
    int send = 0;
    sys_lock_take(s->idle);
    if (!asleep(s, to)) o->told = 1;
    else if (at < o->until) { o->until = at; send = 1; }
    sys_lock_give(s->idle);
    if (send) s->calls.wake(s->of, from, to);
}

void sched_over(Sched *s, int from) {
    uint32_t sleeps[SCHED_MOST / 32];
    sys_lock_take(s->idle);
    STORE(&s->over, 1, RELAXED);
    for (int i = 0; i < SCHED_MOST / 32; i++) sleeps[i] = LOAD(&s->asleep[i], RELAXED);
    sys_lock_give(s->idle);
    for (int k = 0; k < s->n; k++)
        if (sleeps[k / 32] >> (k % 32) & 1) s->calls.wake(s->of, from, k);
}

/* as a thief of all, one after another, and then as who had a full queue (spill) */
void sched_frees(Sched *s, int from, int of) {
    Own *o = own(s, of);
    SchedTask *first = NULL, *last = NULL, *t;
    size_t n = 0;
    while ((t = oldest(s, o, from, READY)) || (t = unfill(o)) || (t = oldest(s, o, from, LATER))) {
        if (last) last->next = t; else first = t;
        last = t;
        n++;
    }
    if (!n) return;
    inject(s, from, first, last, n);
    notify(s, from, MORE);
}

int sched_asleep(const Sched *s) {
    FENCE();   /* what the caller has said, then the word */
    return SLEEPERS(LOAD(&s->word, RELAXED)) == s->live;
}
int sched_but_one(const Sched *s) { return SLEEPERS(LOAD(&s->word, RELAXED)) == s->live - 1; }

int sched_sleepers(const Sched *s) { return (int)SLEEPERS(LOAD(&s->word, RELAXED)); }

void sched_each(Sched *s, void (*each)(void *of, SchedTask *t), void *of) {
    for (SchedTask *t = s->first, *next; t; t = next) { next = t->next; each(of, t); }
    for (int k = 0; k < s->n; k++) {
        Own *o = own(s, k);
        if (o->slot) each(of, o->slot);
        for (int q = 0; q < QUEUES; q++)
            for (size_t i = o->ends[q].top; i != o->ends[q].bottom; i++) each(of, o->room[q][i % SCHED_ROOM]);
    }
}

void sched_counts(const Sched *s, SchedCounts *sum) {
    memset(sum, 0, sizeof *sum);
    for (int k = -1; k < s->n; k++) {
        const SchedCounts *c = k < 0 ? &s->outside : &s->places[k].own.counts;
#define SUM(what) sum->what += LOAD(&c->what, RELAXED)
        SUM(runs); SUM(slots); SUM(steals); SUM(stolen); SUM(behind); SUM(unslotted);
        SUM(probes); SUM(looks); SUM(parks); SUM(wakes); SUM(futile); SUM(injected); SUM(spilled);
#undef SUM
    }
}

/* ---- its beginning and its end */
/* one worker is there, which is at nothing, and nothing is ready */
static void begin(Sched *s) {
    s->live = 1;
    s->word = 0;
    memset(s->asleep, 0, sizeof s->asleep);
    s->first = s->last = NULL;
    s->ninjected = 0;
    s->over = 0;
    s->watcher = -1;
    s->pace = s->rule.watch;
    for (int k = 0; k < s->n; k++) {
        Own *o = own(s, k);
        memset(o->ends, 0, sizeof o->ends);
        o->slot = NULL;
        o->quiet = 0;
        o->searching = o->called = o->between = o->owed = o->told = 0;
        o->turn = o->row = o->overs = 0;
    }
}

Sched *sched_new(int n, const SchedCalls *calls, void *of) {
    if (n < 1 || n > SCHED_MOST) return NULL;
    Sched *s = calloc(1, sizeof *s);
    if (!s) return NULL;
    s->n = n;
    s->rule = sched_rules();
    s->calls = *calls;
    s->of = of;
    s->idle = sys_lock_new();
    s->inject = sys_lock_new();
    s->block = calloc((size_t)n + 1, sizeof(Place));
    if (!s->idle || !s->inject || !s->block) { sched_free(s); return NULL; }
    s->places = (Place *)(((uintptr_t)s->block + APART - 1) / APART * APART);
    for (int k = 1; k <= n; k++) {
        int a = k, b = n;
        while (b) { int c = a % b; a = b; b = c; }
        if (a == 1) s->steps[s->nsteps++] = (short)k;
    }
    for (int k = 0; k < n; k++) own(s, k)->random = 2463534242u + 2654435761u * (uint32_t)k;
    for (int k = 0; k < n; k++) if (!own(s, k)->random) own(s, k)->random = 1;
    begin(s);
    return s;
}

SchedRule sched_rules(void) { return (SchedRule){SCHED_WATCH, SCHED_WATCH_MOST, SCHED_YOUNG, SCHED_LOOKS}; }
void sched_rule(Sched *s, const SchedRule *r) {
    s->rule = *r;
    if (s->rule.most < s->rule.watch) s->rule.most = s->rule.watch;
    if (!s->rule.watch) s->rule.young = 0;   /* (who finds a task in a slot at its last look, and may not take it yet, would look again and again) */
    s->pace = s->rule.watch;
}
void sched_lives(Sched *s, int n) { s->live = n; }

void sched_free(Sched *s) {
    if (!s) return;
    sys_lock_free(s->idle);
    sys_lock_free(s->inject);
    free(s->block);
    free(s);
}

/* A thread that is no worker may have had a lock as the process was forked,
   which nobody gives back here: they are made anew, and the old ones left */
void sched_alone(Sched *s) {
    SysLock *idle = sys_lock_new(), *lock = sys_lock_new();
    if (idle) s->idle = idle;
    if (lock) s->inject = lock;
    begin(s);
}

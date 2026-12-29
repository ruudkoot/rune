/* The scheduler's queues and its wake under the memory models of C11 and of
   what lies below it, by GenMC (docs/testing.md, GenMC): runtime/scheduler.c as
   it stands, included, with every execution of a few steps of two or three
   threads that a model allows. SCENARIO chooses the steps; the table is
   tests/concurrency/genmc/scenarios.tsv.

   A task has a field that is written just before it is made ready, by a
   relaxed store, and whoever gets the task reads it: a value that is not the
   one written means that the task was seen before what was put in it. No task
   may be got twice, and at the end each is got or still in a queue. Where a
   worker goes to sleep, no task may be left that nobody comes for. */
#include <assert.h>
#include <pthread.h>
#include <stdlib.h>
#define calloc(n, size) malloc((n) * (size))   /* GenMC has no calloc; the state here is static */
#define __builtin_ia32_pause() ((void)0)       /* ... nor this */

/* small, so that a queue is full and its places are used again */
#ifndef SCHED_ROOM
#define SCHED_ROOM 4
#endif
#define SCHED_LONG 1
#include "scheduler.c"

struct SysLock { pthread_mutex_t m; };
static struct SysLock locks[2];
void sys_lock_take(SysLock *l) { pthread_mutex_lock(&l->m); }
void sys_lock_give(SysLock *l) { pthread_mutex_unlock(&l->m); }
SysLock *sys_lock_new(void) { return NULL; }
void sys_lock_free(SysLock *l) { (void)l; }

typedef struct { SchedTask task; int value, got; } Item;
static Item items[4];
static Sched s;
static Place places[3];
static int slept[3], message[3];
int64_t sys_clock_ns(void) { return 0; }

static SchedTask *made(int i) { STORE(&items[i].value, 42, RELAXED); return &items[i].task; }
static void got(SchedTask *t) {
    if (!t) return;
    Item *i = (Item *)t;
    assert(LOAD(&i->value, RELAXED) == 42);
    assert(__atomic_fetch_add(&i->got, 1, __ATOMIC_RELAXED) == 0);
}

/* A sleep is the thread's end: whoever would wake it leaves a message, and one that watches comes by itself for what is
   in a slot, and for nothing else. Or it is over at once, for no reason */
static void sleeps(void *of, int me, int64_t until, int alone) {
    (void)of; (void)alone;
#if SCENARIO != 11
    STORE(&slept[me], until != INT64_MAX ? SLOT : MORE, RELAXED);
    pthread_exit(NULL);
#else
    (void)until;
#endif
}
static void wakes(void *of, int from, int to) { (void)of; (void)from; STORE(&message[to], 1, RELAXED); }

/* one of those that sleep watches; a task is taken out of a slot where a search sees it there twice */
static const SchedRule on = {1, 1, -1, 1};
static void begins(int n) {
    pthread_mutex_init(&locks[0].m, NULL);
    pthread_mutex_init(&locks[1].m, NULL);
    s.idle = &locks[0];
    s.inject = &locks[1];
    s.n = s.live = n;
    s.nsteps = 1;
    s.watcher = -1;
    s.steps[0] = 1;
    s.places = places;
    s.calls.sleep = sleeps;
    s.calls.wake = wakes;
    for (int k = 0; k < n; k++) own(&s, k)->random = 1;
}
static int slots(void) {
    int n = 0;
    for (int k = 0; k < s.n; k++) n += own(&s, k)->slot != NULL;
    return n;
}
static int left(void) {
    int n = (int)s.ninjected;
    for (int k = 0; k < s.n; k++) n += (int)length(own(&s, k), READY) + (int)length(own(&s, k), LATER);
    return n;
}
/* All threads have ended: so many tasks were made. A worker of `idle` that sleeps for good while one of them waits is what
   the wake is there against, unless another has a message and comes for it; and one in a slot is not left alone where
   one watches */
static void ends(int made, int idle) {
    int n = 0, watch = 0, sleep = 0, come = 0;
    for (int i = 0; i < 4; i++) n += items[i].got;
    assert(n + left() + slots() == made);
    for (int k = 0; k < idle; k++) {
        if (slept[k] && message[k]) come = 1;
        else if (slept[k]) { sleep = 1; watch |= slept[k] == SLOT; }
    }
    if (sleep && !come) assert(!left() && (watch || !slots()));
}

#if SCENARIO == 1 || SCENARIO == 2 || SCENARIO == 3 || SCENARIO == 4
#if SCENARIO == 4
#define QUEUE LATER
#else
#define QUEUE READY
#endif
static void *thief(void *tries) {
    for (int i = 0; i < (int)(intptr_t)tries; i++) { int lost; got(steal(&s, own(&s, 0), 1, QUEUE, &lost)); }
    return NULL;
}
int main(void) {
    pthread_t a, b;
    begins(1);
#if SCENARIO == 1      /* the last of the deque: its owner and two thieves */
    pthread_create(&a, NULL, thief, (void *)1);
    pthread_create(&b, NULL, thief, (void *)1);
    put(&s, 0, READY, made(0));
    put(&s, 0, READY, made(1));
    got(take(&s, own(&s, 0), 0));
    got(take(&s, own(&s, 0), 0));
    pthread_join(b, NULL);
#elif SCENARIO == 2    /* a full deque (SCHED_ROOM 2): the older half goes to the injection queue */
    (void)b;
    pthread_create(&a, NULL, thief, (void *)2);
    put(&s, 0, READY, made(0));
    put(&s, 0, READY, made(1));
    put(&s, 0, READY, made(2));
    got(take(&s, own(&s, 0), 0));
#elif SCENARIO == 3    /* the end that `take` lowers, read by a thief */
    (void)b;
    pthread_create(&a, NULL, thief, (void *)2);
    put(&s, 0, READY, made(0));
    put(&s, 0, READY, made(1));
    got(take(&s, own(&s, 0), 0));
#else                  /* LATER, whose places are used again (SCHED_ROOM 2) */
    (void)b;
    pthread_create(&a, NULL, thief, (void *)2);
    put(&s, 0, LATER, made(0));
    put(&s, 0, LATER, made(1));
    got(oldest(&s, own(&s, 0), 0, LATER));
    put(&s, 0, LATER, made(2));
#endif
    pthread_join(a, NULL);
    ends(SCENARIO == 2 || SCENARIO == 4 ? 3 : 2, 0);
    return 0;
}

#elif SCENARIO == 5    /* the slot, filled twice, its owner and a thief of slot and deque */
static void *thief(void *none) { (void)none; got(rob(&s, 1, own(&s, 0), 1)); return NULL; }
int main(void) {
    pthread_t a;
    begins(2);
    pthread_create(&a, NULL, thief, NULL);
    sched_ready(&s, 0, made(0));
    sched_ready(&s, 0, made(1));
    got(unfill(own(&s, 0)));
    pthread_join(a, NULL);
    ends(2, 0);
    return 0;
}

#elif SCENARIO == 6    /* a task made ready while the only other worker goes to sleep */
static void *idles(void *none) { (void)none; if (rest(&s, 1, INT64_MAX)) got(search(&s, 1)); return NULL; }
int main(void) {
    pthread_t a;
    begins(2);
    pthread_create(&a, NULL, idles, NULL);
    sched_ready(&s, 0, made(0));
    pthread_join(a, NULL);
    ends(1, 2);
    return 0;
}

#elif SCENARIO == 7    /* ... while a third searches, finds another task, and hands on */
static void *idles(void *none) { (void)none; if (rest(&s, 1, INT64_MAX)) got(search(&s, 1)); return NULL; }
static void *finds(void *none) { (void)none; got(run(&s, 2, made(1))); return NULL; }
int main(void) {
    pthread_t a, b;
    begins(3);
    own(&s, 2)->searching = 1;
    s.word = SEARCHER;
    pthread_create(&a, NULL, idles, NULL);
    pthread_create(&b, NULL, finds, NULL);
    sched_ready(&s, 0, made(0));
    pthread_join(a, NULL);
    pthread_join(b, NULL);
    ends(2, 3);
    return 0;
}

#elif SCENARIO == 8    /* two tasks of the injection queue taken at once, one of them for the taker's own deque */
static void *idles(void *none) { (void)none; if (rest(&s, 1, INT64_MAX)) got(search(&s, 1)); return NULL; }
int main(void) {
    pthread_t a;
    begins(2);
    s.first = made(0);
    s.first->next = s.last = made(1);
    s.ninjected = 2;
    pthread_create(&a, NULL, idles, NULL);
    got(uninject(&s, 0, SCHED_ROOM / 2));
    pthread_join(a, NULL);
    ends(2, 2);
    return 0;
}

#elif SCENARIO == 9    /* a task that waits is made ready while its worker lets go of it, and a third takes it */
static void *wakes_it(void *none) { (void)none; STORE(&items[1].value, 42, RELAXED); sched_ready(&s, 1, &items[0].task); return NULL; }
static void *thief(void *none) {
    (void)none;
    SchedTask *t = rob(&s, 2, own(&s, 0), 1);
    if (!t) t = rob(&s, 2, own(&s, 1), 1);
    if (t) { got(t); assert(LOAD(&items[1].value, RELAXED) == 42); }   /* what its last worker kept of it, and what it was woken with */
    return NULL;
}
int main(void) {
    pthread_t a, b;
    begins(3);
    items[0].task.state = HELD;
    pthread_create(&a, NULL, wakes_it, NULL);
    pthread_create(&b, NULL, thief, NULL);
    STORE(&items[0].value, 42, RELAXED);
    sched_leaves(&s, 0, &items[0].task);
    pthread_join(a, NULL);
    pthread_join(b, NULL);
    ends(1, 0);
    return 0;
}

#elif SCENARIO == 10   /* a worker that hears its context has a full queue (SCHED_ROOM 2), and another empties it and goes to sleep */
static void *idles(void *none) {
    int lost;
    (void)none;
    got(steal(&s, own(&s, 0), 1, LATER, &lost));
    rest(&s, 1, INT64_MAX);      /* it sleeps, or it has seen a task and is awake */
    return NULL;
}
int main(void) {
    pthread_t a;
    begins(2);
    own(&s, 0)->between = 1;
    sched_behind(&s, 0, made(0));
    sched_behind(&s, 0, made(1));
    pthread_create(&a, NULL, idles, NULL);
    sched_behind(&s, 0, made(2));
    SchedTask *t = own_next(&s, 0, 0);
    if (t) got(run(&s, 0, t));
    pthread_join(a, NULL);
    ends(3, 2);
    return 0;
}

#elif SCENARIO == 11   /* who watches the workers is to rest while all sleep; of two the one does, and the other comes back, or finds a task */
static int rests, all_sleep;
static void *watches(void *none) { (void)none; STORE(&rests, 1, RELAXED); all_sleep = sched_asleep(&s); return NULL; }
static void *injects(void *none) { (void)none; sched_inject(&s, -1, made(0)); return NULL; }
int main(void) {
    pthread_t a, b;
    begins(2);
    mark(&s, 0, 1);
    s.word = SLEEPER;
    pthread_create(&a, NULL, watches, NULL);
    pthread_create(&b, NULL, injects, NULL);
    SchedTask *t = sched_next(&s, 1, INT64_MAX);
    int wakes_it = LOAD(&rests, RELAXED);
    got(t);
    pthread_join(a, NULL);
    pthread_join(b, NULL);
    assert(!all_sleep || wakes_it);
    ends(1, 0);
    return 0;
}

#elif SCENARIO == 12   /* the watch of one is over while a task is put in a slot and another goes to sleep: one of the two watches then, or comes for the task */
static void *looks_again(void *none) {
    (void)none;
    is_up(&s, 1);
    SchedTask *t = search(&s, 1);
    if (t) got(run(&s, 1, t)); else if (rest(&s, 1, INT64_MAX)) got(search(&s, 1));
    return NULL;
}
static void *idles(void *none) { (void)none; if (rest(&s, 2, INT64_MAX)) got(search(&s, 2)); return NULL; }
int main(void) {
    pthread_t a, b;
    begins(3);
    sched_rule(&s, &on);
    mark(&s, 1, 1);
    s.watcher = 1;
    s.word = SLEEPER + WATCHER;
    pthread_create(&a, NULL, looks_again, NULL);
    pthread_create(&b, NULL, idles, NULL);
    sched_ready(&s, 0, made(0));
    pthread_join(a, NULL);
    pthread_join(b, NULL);
    ends(1, 3);
    return 0;
}
#else
#error "which SCENARIO?"
#endif

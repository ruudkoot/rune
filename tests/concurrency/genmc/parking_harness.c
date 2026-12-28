/* Parking and waking a fiber among several workers under the memory models of
   C11 and of what lies below it, by GenMC (docs/testing.md, GenMC):
   runtime/parking.h as it stands, with every execution of a few threads that a
   model allows. SCENARIO chooses who does what; the table is
   tests/concurrency/genmc/scenarios.tsv.

   One fiber, which has up to two waits, one after another. FIRST is the worker
   that runs it; when it has parked and somebody has made it ready, SECOND
   takes it out of the queue and runs it on. The task's word and the queue are
   those of runtime/scheduler.c, cut down to the exchange that decides who puts
   the task in a queue; what a fiber does around parking.h is what runtime/fiber.c
   does (parks_among, waited, cut_among). What a word of parking.h guards is not
   atomic here, so that GenMC tells of a race for it. What is asserted beside
   that is at `ends`. */
#include <assert.h>
#include <pthread.h>
#include <stddef.h>

typedef struct Wait { void *fiber; } Wait;
typedef struct {
    Wait *wait;
    unsigned char permit;
    unsigned char pending;
    unsigned char interrupt_mask;
    /* guarded */
    int value;                   /* Fiber.value */
    int again;                   /* Fiber.again: the fiber's before it says that it parks, then who ends its wait has it */
    int context;                 /* what its worker saves of it: written as it leaves, read by who runs it on */
    int task;                    /* SchedTask.state */
    int queued;                  /* it is in a queue: with release, and taken with acquire */
    int runs;                    /* the worker that runs it, or 0 */
} Fiber;
typedef Fiber ParkingFiber;
typedef Wait *ParkingWait;
typedef int ParkingCx;
#define PARKING_NOWHERE NULL
#define PARKING_IS(w) ((w) != NULL)
#define PARKING_KINDS 1
#define PARKING_PAUSE() ((void)0)
static int ended(Wait *w);
#define PARKING_ENDS(cx, w) ((void)(cx), ended(w))
#include "parking.h"

#define GET(p) __atomic_load_n((p), __ATOMIC_RELAXED)
#define PUT(p, v) __atomic_store_n((p), (v), __ATOMIC_RELAXED)

enum { FREE, HELD, READY };
enum { WAITS = 1, CUT = 2 };     /* again */
static Fiber f;
static Wait waits[2];
static int asked[3];             /* a worker's poll is to look */
/* what became of it, each written by one thread at a time */
static int got[2], cut[2], late[2], left[2], said[2][2], at, ran_on[2];
static int born;                 /* the second wait is there for others to see */

static int ended(Wait *w) { return __atomic_exchange_n(&w->fiber, NULL, __ATOMIC_ACQ_REL) != NULL; }

/* ---- the scheduler, as far as it matters */
static void queue(void) { __atomic_store_n(&f.queued, 1, __ATOMIC_RELEASE); }
static void ready(void) {
    int was = __atomic_exchange_n(&f.task, READY, __ATOMIC_ACQ_REL);
    assert(was != READY);        /* made ready twice */
    if (was == FREE) queue();
}
static void leaves(void) {
    f.context = 1;
    PUT(&f.runs, 0);
    if (__atomic_exchange_n(&f.task, FREE, __ATOMIC_ACQ_REL) != HELD) queue();
}

/* ---- the others */
static void gives(int k, int by) {
    if (!ended(&waits[k])) return;
    PUT(&said[k][by], 1);
    f.value = 10 * (k + 1) + by;
    if (parking_gives(&f)) ready();
}
static void interrupts(void) {
    if (parking_cuts(8, &f, 1)) { f.again |= CUT; ready(); return; }
    int k = GET(&f.runs);
    if (k) __atomic_store_n(&asked[k], 1, __ATOMIC_RELEASE);
}
/* the time until which it waits has come, in the context of the worker that it left */
static void comes(void) { if (parking_stops(7, &f, 0)) ready(); }

/* ---- the fiber */
static void takes(int k) { PUT(&got[k], f.value); f.value = 0; parking_rests(&f); }
static void raises(int k) { PUT(&cut[k], 1); PUT(&f.pending, 0); parking_rests(&f); }
/* at its wait k: 1, it goes on; 0, it is parked, and its worker has let go of it */
static int parks(int k, int me) {
    f.again = WAITS;
    int r = parking_parks(me, &f);
    if (r == PARKING_GIVEN) { f.again = 0; takes(k); return 1; }
    if (r == PARKING_NONE) { f.again = 0; raises(k); return 1; }
    PUT(&at, k + 1);
    leaves();
    return 0;
}
/* a worker has taken it out of the queue */
static int runs_on(int k, int me) {
    if (!__atomic_load_n(&f.queued, __ATOMIC_ACQUIRE)) return 0;
    PUT(&f.queued, 0);
    assert(__atomic_exchange_n(&ran_on[k], 1, __ATOMIC_RELAXED) == 0);
    assert(f.context == 1);            /* saved before anybody runs it on */
    f.context = 0;
    PUT(&at, 0);
    PUT(&f.task, HELD);
    PUT(&f.runs, me);
    PARKING_FENCE();                   /* who runs it, then `pending`: the other half is in parking_cuts */
    int asks = GET(&f.pending);
    int again = f.again;
    f.again = 0;
    assert(again & WAITS);
    if (parking_has(&f)) { assert(!(again & CUT)); takes(k); }
    else if (again & CUT) { assert(GET(&f.pending) && !f.interrupt_mask); raises(k); }
    else { PUT(&late[k], 1); parking_rests(&f); }
    if (asks && GET(&f.pending)) PUT(&asked[me], 1);   /* its next poll raises it */
    return 1;
}
/* it gives up its wait 0 and makes another */
static void gives_up(int k, int me) { if (parking_ended(me, &f)) { assert(f.value); f.value = 0; } parking_rests(&f); PUT(&left[k], 1); }
static void again(int me) {
    if (GET(&got[0]) == 0 && GET(&cut[0]) == 0) gives_up(0, me);
    assert(f.permit == PARKING_NONE);
    waits[1].fiber = &f;
    parking_begins(&f, &waits[1]);
    __atomic_store_n(&born, 1, __ATOMIC_RELEASE);
}
static void begins(void) {
    waits[0].fiber = &f;
    f.wait = &waits[0];
    f.task = HELD;
    f.runs = 1;
}

/* All have done what they do. Of those who gave a value for a wait one at most was told that it was taken, and that value
   was got, unless the fiber had left the wait before it could take it, or is in a queue to do so; nobody got a value or
   raised an interrupt that was not there. A fiber that is parked waits for something that can still come, and an
   interrupt that is pending is one that somebody will look for */
static void ends(int n) {
    int parked = f.task == FREE;
    for (int k = 0; k < n; k++) {
        assert(said[k][0] + said[k][1] <= 1);
        int given = said[k][0] ? 10 * (k + 1) : said[k][1] ? 10 * (k + 1) + 1 : 0;
        if (got[k]) assert(got[k] == given);
        assert(!!got[k] + cut[k] + late[k] <= 1);
        if (cut[k] || late[k]) assert(!given);
        if (given) assert(got[k] || left[k] || (f.queued && at == k + 1));
    }
    if (parked && !f.queued) {
        assert(at && waits[at - 1].fiber);
        assert(!f.pending || f.interrupt_mask);
    }
    if (f.task == READY) assert(f.queued);     /* made ready, and not waiting for that */
    if (f.pending && !parked && !f.queued) assert(asked[f.runs]);
}
#define THREAD(name, what) static void *name(void *none) { (void)none; what; return NULL; }
THREAD(gives_0, gives(0, 0))
THREAD(gives_0_too, gives(0, 1))
THREAD(interrupted, interrupts())
THREAD(second, runs_on(0, 2))

#if SCENARIO == 1      /* two give a value for one wait, at which the fiber parks */
static void first(void) { parks(0, 1); }
#define OTHERS {second, gives_0, gives_0_too}
#define WAITED 1
#elif SCENARIO == 2    /* one gives a value, and one interrupts */
static void first(void) { parks(0, 1); }
#define OTHERS {second, gives_0, interrupted}
#define WAITED 1
#elif SCENARIO == 3    /* a value comes for a wait that the fiber gives up for another, at which it parks and is given one */
static void first(void) { again(1); parks(1, 1); }
THREAD(second_1, runs_on(1, 2))
THREAD(gives_1, if (__atomic_load_n(&born, __ATOMIC_ACQUIRE)) gives(1, 1))
#define OTHERS {second_1, gives_0, gives_1}
#define WAITED 2
#elif SCENARIO == 4    /* the fiber comes back from one wait and parks at another, while it is interrupted */
static void first(void) { parks(0, 1); }
THREAD(second_again, if (runs_on(0, 2) && !GET(&f.pending)) { again(2); parks(1, 2); })
#define OTHERS {second_again, gives_0, interrupted}
#define WAITED 2
#elif SCENARIO == 5    /* it leaves its wait and ends, and its place becomes another fiber's, while a value is given */
static void first(void) { gives_up(0, 1); f.value = 99; }
#define OTHERS {gives_0, interrupted}
#define WAITED 1
#elif SCENARIO == 6    /* an interrupt that is not to end its wait */
static void first(void) { parks(0, 1); }
#define OTHERS {second, gives_0, interrupted}
#define WAITED 1
#define MASKED 1
#elif SCENARIO == 7    /* an interrupt alone: nobody gives a value */
static void first(void) { parks(0, 1); }
#define OTHERS {second, interrupted}
#define WAITED 1
#elif SCENARIO == 8    /* the fiber comes back from one wait, makes another and gives that up too, while it is interrupted */
static void first(void) { parks(0, 1); }
THREAD(second_leaves, if (runs_on(0, 2)) { again(2); gives_up(1, 2); assert(f.permit == PARKING_NONE); })
#define OTHERS {second_leaves, gives_0, interrupted}
#define WAITED 2
#elif SCENARIO == 9    /* an interrupt is pending as the fiber parks: it ends its wait itself, makes another, and gives that up, while it is interrupted again */
#define PENDING 1
static void first(void) { if (parks(0, 1)) { again(1); gives_up(1, 1); assert(f.permit == PARKING_NONE); } }
#define OTHERS {interrupted}
#define WAITED 2
#elif SCENARIO == 10   /* it waits until a time, which comes in the context of the worker that it left, while a value is given and it is interrupted */
static void first(void) { if (!parks(0, 1)) comes(); }
#define OTHERS {second, gives_0, interrupted}
#define WAITED 1
#elif SCENARIO == 11   /* the same, masked, and it goes on to another wait, which that time is not to end: whose it was is told (Worker.dead) before that */
static void first(void) { if (!parks(0, 1) && !__atomic_exchange_n(&asked[0], 1, __ATOMIC_ACQ_REL)) { comes(); __atomic_store_n(&asked[0], 2, __ATOMIC_RELEASE); } }
THREAD(second_after, if (runs_on(0, 2) && (__atomic_load_n(&asked[0], __ATOMIC_ACQUIRE) == 2 || __atomic_exchange_n(&asked[0], 1, __ATOMIC_ACQ_REL) != 1)) { again(2); parks(1, 2); })
#define OTHERS {second_after, gives_0, interrupted}
#define WAITED 2
#define MASKED 1
#elif SCENARIO == 12   /* interrupted as it parks, it ends that wait itself, and parks at its next, which that interrupt is not to end */
static void first(void) { if (parks(0, 1)) { again(1); parks(1, 1); } }
THREAD(second_any, if (__atomic_load_n(&f.queued, __ATOMIC_ACQUIRE)) runs_on(GET(&at) - 1, 2))
#define OTHERS {second_any, interrupted}
#define WAITED 2
#else
#error "which SCENARIO?"
#endif

int main(void) {
    static void *(*const others[])(void *) = OTHERS;
    enum { N = sizeof others / sizeof *others };
    pthread_t t[N];
    begins();
#ifdef PENDING
    f.pending = 1;
#endif
#ifdef MASKED
    f.interrupt_mask = 1;
#endif
    for (int i = 0; i < N; i++) pthread_create(&t[i], NULL, others[i], NULL);
    first();
    for (int i = 0; i < N; i++) pthread_join(t[i], NULL);
#if SCENARIO == 5
    assert(f.value == 99 && f.permit == PARKING_NONE && f.task == HELD);
#endif
    ends(WAITED);
    return 0;
}

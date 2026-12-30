/* Which task a worker runs next, where several workers share the work: the
   queues, the search for work and the sleep of who finds none
   (docs/runtime.md, The scheduler's queues;
   docs/plans/concurrent-runtime/concurrent-runtime.md, D16 to D19 and D23).

   A module of its own: it knows no VM, no heap and no value. A task is a
   SchedTask in something of the caller's, a worker is a number from 0, and
   how a worker sleeps and is woken are functions of the caller's. A
   program of ONE worker does not come here: it keeps the plain queue of
   runtime/fiber.c, its order and its counts.

   A worker has, each its own and all to be stolen from:
     a SLOT for the task that was made ready last, which runs next;
     a DEQUE for what the slot held before: its owner takes the newest;
     a queue LATER, first in, first out, for a task that gave up its turn and
     for what was heard of from outside: behind what is ready.
   And there is one INJECTION QUEUE for all, under a lock, for what no worker
   made ready, and for the older half of a queue of a worker's that is full.
   Whoever puts a task anywhere sees to it that a worker is awake to take it
   (scheduler.c, notify), wherever it is put: what lies in a queue behind a task
   that computes for ever is another worker's to run.

   What a worker calls it calls for itself: `me` is the caller. `from` is the
   caller too, where any thread may call: a worker's number, or -1.

   (The file is not sched.h: runtime/ is on the include path, where the
   system's <pthread.h> would find it in place of its own.)

   The rule by which workers sleep and are woken is that of the models
   tests/concurrency/models/Park.tla ("allcheck", with a watch) and Ring.tla. */
#ifndef RUNE_SCHEDULER_H
#define RUNE_SCHEDULER_H

#include <stddef.h>
#include <stdint.h>

#define SCHED_MOST 256           /* workers */

/* What a task has of the scheduler's; all zeros for one that is new, and
   again where a task that has ended is made another. A task
   is READY in a queue, HELD by the worker that runs it, or neither.
     WHO TAKES A TASK MAY RUN IT AT ONCE, before the call that made it ready
   has returned. So a task that waits for something is made known to who will
   wake it, then put away -- its context saved, its worker off its stack --
   and then the worker lets go of it (sched_leaves). It may be woken before
   that: it is in no queue then, and is put in one as its worker lets go. */
typedef struct SchedTask SchedTask;
struct SchedTask {
    SchedTask *next;             /* in the injection queue */
    int state;                   /* the scheduler's: made ready twice, a task ends the process */
};

typedef struct {
    /* Worker `me`, the caller, has nothing to do: it sleeps until a message
       comes, or `until` is there, or something of its own context wants it
       (an operation is over). It may come back for no reason. A MESSAGE SENT
       BEFORE THE SLEEP BEGINS ENDS IT: it is kept. `alone`: every worker
       sleeps and no task waits, so that nothing goes on but by what comes
       from outside. The caller holds nothing of the scheduler's here, and
       the others may do anything meanwhile: `alone` was so as the last of
       them went to sleep, and is a reason to look closer, not a proof */
    void (*sleep)(void *of, int me, int64_t until, int alone);
    /* a message to worker `to`, which sleeps or is about to */
    void (*wake)(void *of, int from, int to);
    /* For who writes down what happens, or NULL: `me` has taken t from worker
       `of_whom`, and with it perhaps others, and runs it next */
    void (*stole)(void *of, int me, int of_whom, SchedTask *t);
} SchedCalls;

/* How a worker that sleeps finds a task that is in another's slot
   (scheduler.c, `rest`). Nanoseconds, but `looks` */
typedef struct {
    int64_t watch;               /* one of those that sleep looks for work after so long, while another worker is at work; 0: none
                                    does, and a task in a slot wakes a worker at once */
    int64_t most;                /* ... and after twice as long each time that it finds nothing, up to so long */
    int looks;                   /* after so many looks at which nobody had made anything ready none watches */
} SchedRule;

typedef struct Sched Sched;

/* Room for n workers, of which one is there, awake with nothing to do; `of` is
   what the calls get. NULL where memory is short: nothing else here asks
   for any */
Sched *sched_new(int n, const SchedCalls *calls, void *of);
/* There are n from here on, no more than there is room for. The one there is
   says so before it starts the others. Until then it is `alone` whenever it
   sleeps */
void sched_lives(Sched *s, int n);
/* before that: other numbers than those of sched_rules, which it has else */
void sched_rule(Sched *s, const SchedRule *r);
SchedRule sched_rules(void);
void sched_free(Sched *s);

/* ---- a task is ready */
/* made, or woken, by the task that `me` runs: it is the next */
void sched_ready(Sched *s, int me, SchedTask *t);
/* the worker has heard that what it waited for came: behind what is ready */
void sched_behind(Sched *s, int me, SchedTask *t);
/* from any thread */
void sched_inject(Sched *s, int from, SchedTask *t);

/* It runs, on a worker that did not get it by sched_next: the task that a
   program begins with. Whoever makes it ready before its worker lets go of it
   finds it so */
void sched_holds(SchedTask *t);

/* ---- and one that `me` had runs no more, and is put away */
/* it gave up its turn to another (sched_other): it is ready, behind the rest */
void sched_yields(Sched *s, int me, SchedTask *t);
/* it waits, for who knows of it to make it ready */
void sched_leaves(Sched *s, int me, SchedTask *t);
/* The same before anybody can have been told to wake it: who does so sees it
   let go of. sched_holds takes that back, where it was not told after all */
static inline void sched_lets(SchedTask *t) {
#if defined(__GNUC__)
    __atomic_store_n(&t->state, 0, __ATOMIC_RELEASE);
#else
    t->state = 0;
#endif
}

/* ---- what to run */
/* The next task of a worker that has none. NULL: it has slept, or was about
   to when it was told of something (sched_tell), or all is over. The caller
   then hears what its context has for it, says what became ready
   (sched_behind), and asks again before it runs anything. `until`: the first
   time that its context has, INT64_MAX where there is none */
SchedTask *sched_next(Sched *s, int me, int64_t until);
/* What that mostly gives, in few steps: the task in the worker's own slot,
   where it is that one's turn and there is nothing to be told or taken back.
   NULL: sched_next says. A worker does not sleep in here */
SchedTask *sched_slot(Sched *s, int me);
/* The task to run in place of one that would give up its turn: one of this
   worker's own, or of the injection queue. NULL: there is none, and it goes
   on. Otherwise the caller puts it away and then calls sched_yields.
     `over`: it does not say so itself, but its time is over. Then what waits
   longest comes first: the oldest of the deque, of LATER and of the injection
   queue, in turn. Nothing else brings the oldest of the deque to a worker
   that always has a newer one, so a caller with a clock says so each time
   that a quantum has gone by */
SchedTask *sched_other(Sched *s, int me, int over);

/* `me`, which sched_next gave NULL, runs something that this module does not
   know. What it heard before is told now, and it searches no more, as where
   sched_next gives it a task */
void sched_aside(Sched *s, int me);

/* Another thread has left something where worker `to` hears it, and it is due
   at `at` (INT64_MIN: at once). A worker that sleeps for longer gets a
   message, and one that is awake hears its context once more before it
   sleeps. It is said after the thing was left there */
void sched_tell(Sched *s, int from, int to, int64_t at);

/* ---- the rest */
/* Every task that is ready, while no worker is at anything but its sleep and
   nobody injects any: the world is stopped */
void sched_each(Sched *s, void (*each)(void *of, SchedTask *t), void *of);
/* Worker `of` runs no task for a while, though it does not sleep, and may not
   know of it: what waits in its queues is everybody's from here on. Said by
   any thread, at any time, as a worker might search there */
void sched_frees(Sched *s, int from, int of);
/* For good: whoever sleeps is woken, and sched_next gives NULL ever after */
void sched_over(Sched *s, int from);
/* In the child of a fork, which has the calling worker's thread and no
   other: nothing is ready, and the caller is the only worker, whatever its
   number, until it says otherwise (sched_lives) */
void sched_alone(Sched *s);
/* Whether every worker sleeps and none has a message on its way: for a thread
   that watches the workers, and is to rest while there is nothing to watch.
   It first says that it rests, by an atomic store, then asks, and rests if it
   is so. And a worker looks at what was said each time that sched_next has
   given it anything, NULL too, and wakes who rests. So one of the two sees the
   other. The worker does not look where its `sleep` ends: it counts as one
   that sleeps until after that, and where its last look before the sleep finds
   a task it counted as one and has not slept */
int sched_asleep(const Sched *s);
/* ... all but one, which is at work: the caller */
int sched_but_one(const Sched *s);
/* how many sleep, as it is read: for a count */
int sched_sleepers(const Sched *s);

/* What was done, by all workers together, for who measures; exact while they
   all stand still. A count goes on from 0 where a size_t ends */
typedef struct {
    size_t runs;                 /* tasks given to a worker */
    size_t slots;                /* of them out of its own slot */
    size_t steals, stolen;       /* searches that found a task at another worker's, and the tasks they took */
    size_t behind, unslotted;    /* of the searches: out of its LATER, and out of its slot */
    size_t probes;               /* workers whose queues a search looked at */
    size_t looks;                /* ... and a last look before a sleep */
    size_t parks;                /* sleeps */
    size_t wakes;                /* workers taken from their sleep to search */
    size_t futile;               /* of them, those that found nothing */
    size_t injected, spilled;    /* tasks put in the injection queue, and how many of them by a queue that was full */
} SchedCounts;
void sched_counts(const Sched *s, SchedCounts *sum);

/* The places a test holds a worker at (RUNE_PLACES; tests/runtime/scheduler_test.c).
   `me` is -1 for a thread that is none */
enum {
    SCHED_AT_PUT,                /* a task is to be put in a queue */
    SCHED_AT_SPILL,              /* the older half of a full queue is in none: not in the injection queue yet */
    SCHED_AT_NOTIFY,             /* it is there; the word is not read yet */
    SCHED_AT_WAKE,               /* a sleeper is chosen, and has no message yet */
    SCHED_AT_TAKE,               /* the deque's end is lowered; the other end is not read yet */
    SCHED_AT_LAST,               /* the owner has seen that the task is the last, and has not taken it */
    SCHED_AT_STEAL,              /* a thief has read what it will take, and has not taken it */
    SCHED_AT_FOUND,              /* a searcher has a task and is still counted */
    SCHED_AT_HANDS,              /* it was the last, is counted no more, and has not looked whether there is anything for the next */
    SCHED_AT_REST,               /* nothing found; not registered yet */
    SCHED_AT_LOOK,               /* registered; the last look is to come */
    SCHED_AT_SLEEP,              /* before the sleep */
    SCHED_AT_WOKE,               /* after it, still registered or not */
    SCHED_AT_LEAVE,              /* a task is put away, and its worker has not let go of it */
    SCHED_AT__PLACES
};
#ifdef RUNE_PLACES
void sched_at(Sched *s, int me, int place);
#endif

#endif

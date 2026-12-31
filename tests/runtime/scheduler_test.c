/* A test of the scheduler's queues and its idle protocol (runtime/scheduler.c),
   in C, with tasks that are functions here and workers that are threads.

     scheduler_test order      what one thread sees of it: who runs next, and what a queue gives away
     scheduler_test queues     a worker's queues and their thieves, each task got once
     scheduler_test park [N]   the counterexamples of the models tests/concurrency/models/Park.tla and Ring.tla, one for each
                           rule that they leave out, each as a schedule that comes about every time; with one of the
                           sleepers that watches, and with none
     scheduler_test once N     N workers and thousands of tasks that make, wake, yield and wait for one another
     scheduler_test knob SEED  few tasks and three workers that are held up at random at the places of the protocol
     scheduler_test            all of it, with 2, 4 and 8 workers

   scheduler.c is compiled into this file with its places (RUNE_PLACES): sched_at
   below holds a worker there until the others are where the schedule has
   them. What a worker waits for is always something another does, never a
   time: that for which one watches is over when nothing else can happen
   (`stranded`), or when the schedule says so. That a task is STRANDED is seen
   the moment it is: a task is in a queue, a worker sleeps with no message, and
   every other sleeps too or is in a task that ends only when others have run,
   and none watches, or the task is not in a slot. What nobody foresaw ends the
   test after a minute in which nothing happens.

   Exit status 0 where all holds; a FAIL line and 1 where something does not. */
#define RUNE_PLACES 1
#include "scheduler.c"
#include <time.h>

#define MOST 32                  /* workers */
#define A 0
#define B 1
#define C 2

typedef struct Task Task;
struct Task {
    SchedTask task;              /* the first field: the scheduler's word for a task is the test's */
    void (*does)(int me, Task *t);
    Task *next;                  /* in an inbox */
    int running;                 /* somebody runs it: atomic */
    int ran, turns;              /* how often it has run, and is to: its runner's */
    int waiter;                  /* the worker whose task ends no sooner than this one, or -1 */
    int over;                    /* ... and that this one has: under the lock */
};

/* ---- the workers, as the test sees them: all of it under one lock */
static SysLock *lock;
static SysCond *changed;
typedef struct {
    SysCond *cond;
    int asleep;                  /* in its sleep */
    int still;                   /* in a task that ends only when others have run */
    int message, messages;       /* one waits for it; how many it was ever sent */
    int completed;               /* something of its own context woke it */
    int rung;                    /* it came back, and who watches the workers rested */
    Task *inbox;
    int64_t until;               /* what its sleep was given */
    int watches;                 /* ... which is a time of the scheduler's own */
    int64_t due, known;          /* the first time it was given by another, and what it knows of */
    int came[SCHED_AT__PLACES];
    uint32_t random;             /* its own */
} Seat;
static Seat seats[MOST + 1], *const seat = seats + 1;   /* seat[-1]: the thread that is no worker */
static struct {
    int number;                  /* the schedule's; 0: none */
    int n;
    int gone;                    /* it is over, well or not: nobody waits for anything any more */
    int busy;                    /* a thread that is no worker is at something */
    int ready, ran, want;        /* steps of the schedule; the tasks that ran, and how many are to */
    int ended;                   /* sched_over has returned */
    int alones;
    int rests;                   /* who watches the workers rests: atomic */
} now;
static Sched *s;
static int fails, knob, steps;
static const char *part_name = "";

#define SEE(p) __atomic_load_n((p), __ATOMIC_SEQ_CST)
#define SAY(p, v) __atomic_store_n((p), (v), __ATOMIC_SEQ_CST)
#define ONE_MORE(p) __atomic_add_fetch((p), 1, __ATOMIC_SEQ_CST)
#define NOTE(e) do { sys_lock_take(lock); e; sys_cond_signal(changed, 1); sys_lock_give(lock); ONE_MORE(&steps); } while (0)
#define UNTIL(e) do { sys_lock_take(lock); while (!(e) && !now.gone) sys_cond_wait(changed, lock); sys_lock_give(lock); } while (0)

static void all_go(void) {       /* under the lock */
    SAY(&now.gone, 1);
    sys_cond_signal(changed, 1);
    for (int k = 0; k < now.n; k++) sys_cond_signal(seat[k].cond, 1);
}
static void failed(const char *what) {   /* under the lock */
    if (now.gone && fails) return;
    printf("FAIL %s (%s %d)\n", what, part_name, now.number);
    fflush(stdout);
    fails++;
    all_go();
}
static void fail(const char *what) { sys_lock_take(lock); failed(what); sys_lock_give(lock); }
static uint32_t draw(int me) {
    uint32_t x = seat[me].random;
    x ^= x << 13; x ^= x >> 17; x ^= x << 5;
    return seat[me].random = x;
}

/* A task waits and nobody will come for it. Looked at whenever a worker
   becomes still: all are, so that nothing moves while this reads */
static int left(void) {          /* NOTHING, a SLOT's or MORE */
    int what = LOAD(&s->ninjected, RELAXED) ? MORE : NOTHING;
    for (int k = 0; k < now.n; k++) {
        int is = seat[k].inbox && seat[k].asleep ? MORE : any(own(s, k));
        if (is > what) what = is;
    }
    return what;
}
static int at_rest(int k) { return seat[k].asleep && !seat[k].message && !seat[k].completed; }
static void back(int k) { seat[k].completed = 1; sys_cond_signal(seat[k].cond, 1); }   /* its sleep ends by itself */
static void stranded(void) {
    int asleep = 0, watches = -1;
    if (now.busy || now.gone) return;
    for (int k = 0; k < now.n; k++)
        if (at_rest(k)) { asleep++; if (seat[k].watches) watches = k; } else if (!seat[k].still) return;
    if (!asleep) return;
    int what = left();
    if (what == MORE) failed("a task waits, a worker sleeps, and nobody comes");
    else if (watches >= 0) back(watches);
    else if (what) failed("a task waits in a slot, a worker sleeps, and nobody comes");
}

/* ---- what the scheduler calls */
static void sleeps(void *of, int me, int64_t until, int alone) {
    Seat *k = &seat[me];
    (void)of;
    sys_lock_take(lock);
    if (alone) now.alones++;
    k->until = until;
    k->watches = until < k->known;
    if (now.number >= 0 && !(knob && k->watches && draw(me) % 4 == 0)) {
        k->asleep = 1;
        if (!k->message && !k->completed) {
            if (until > k->due) failed("a worker sleeps past a time that it was given");
            if (now.ended) failed("a worker sleeps when all is over");
            stranded();
        }
        sys_cond_signal(changed, 1);
        while (!k->message && !k->completed && !now.gone) sys_cond_wait(k->cond, lock);
        k->asleep = k->message = k->completed = 0;
    }
    sys_lock_give(lock);
    ONE_MORE(&steps);
}
static void wakes(void *of, int from, int to) {
    (void)of; (void)from;
    sys_lock_take(lock);
    seat[to].message = 1;
    seat[to].messages++;
    sys_cond_signal(seat[to].cond, 1);
    sys_cond_signal(changed, 1);
    sys_lock_give(lock);
}
static const SchedCalls calls = {sleeps, wakes, NULL};

/* what its context has for a worker, heard between two tasks */
static void hears(int me) {
    sys_lock_take(lock);
    Task *t = seat[me].inbox, *next, *first = NULL;
    seat[me].inbox = NULL;
    seat[me].known = seat[me].due;
    sys_lock_give(lock);
    for (; t; t = next) { next = t->next; t->next = first; first = t; }   /* in the order they came */
    for (t = first; t; t = next) { next = t->next; sched_behind(s, me, &t->task); }
}
/* n operations of the worker's own are over, at once: one that is over after the worker has heard its context is not
   heard of before its next task ends, which is as it should be */
static void completes(int to, Task *t, int n) {
    sys_lock_take(lock);
    for (; n > 0; n--, t++) { t->next = seat[to].inbox; seat[to].inbox = t; }
    seat[to].completed = 1;
    sys_cond_signal(seat[to].cond, 1);
    sys_lock_give(lock);
}

/* ---- threads */
/* as the runtime asks: the worker's own slot first (runtime/fiber.c, next_at_once) */
static SchedTask *given(int me, int64_t until) { SchedTask *t = sched_slot(s, me); return t ? t : sched_next(s, me, until); }
static void (*scripts[MOST])(int me);
#define ONE_FIRST 18             /* the schedule that begins with one worker */
static void worker(SysThread *self, void *arg) {
    int me = (int)(intptr_t)arg;
    (void)self;
    if (scripts[me]) scripts[me](me);
    while (!SEE(&now.gone)) {
        SchedTask *t = given(me, seat[me].known);
        if (SEE(&now.rests)) NOTE(seat[me].rung++);
        if (t) ((Task *)t)->does(me, (Task *)t);
        else if (SEE(&now.ended)) break;
        else hears(me);
    }
}
/* one watches, for so long that only the test ends it; or none, and a slot's task wakes a worker as any other */
static const SchedRule on = {1000000000000, 4000000000000, 3}, off = {0, 0, 0};
static int one_watches;
static void begin_part(int number, int n) {
    memset(&now, 0, sizeof now);
    now.number = number;
    now.n = n;
    memset(scripts, 0, sizeof scripts);
    for (int k = -1; k < MOST; k++) {
        SysCond *c = seat[k].cond;
        uint32_t r = seat[k].random;
        memset(&seat[k], 0, sizeof seat[k]);
        seat[k].cond = c;
        seat[k].random = r;
        seat[k].due = seat[k].known = INT64_MAX;
    }
    s = sched_new(n, &calls, NULL);
    if (!s) { fail("no scheduler"); exit(1); }
    sched_rule(s, one_watches ? &on : &off);
    if (number != ONE_FIRST) sched_lives(s, n);
}
static void run_part(void (*outside)(void)) {
    SysThread *t[MOST];
    for (int k = 0; k < now.n; k++)
        if (!(t[k] = sys_thread_start(worker, (void *)(intptr_t)k, (size_t)1 << 20))) { fail("no thread"); exit(1); }
    if (outside) outside();
    for (int k = 0; k < now.n; k++) sys_thread_join(t[k]);
}

/* ==== park: the schedules. A is the worker whose task makes others ready and
   then computes for ever; B, or B and C, are to come for them */
static Task t[4];
static int came(int me, int place) { return seat[me].came[place]; }

/* the task ends only when all have run, which is the end of the schedule */
static void computes(int me) {
    sys_lock_take(lock);
    seat[me].still = 1;
    sys_cond_signal(changed, 1);
    stranded();
    while (!now.gone) sys_cond_wait(changed, lock);
    seat[me].still = 0;
    sys_lock_give(lock);
}
static void meets(int me, Task *task) {
    (void)task;
    NOTE(if (++now.ran == now.want) all_go());
    computes(me);
}
static void nothing(int me, Task *task) { (void)me; (void)task; }

/* 1. B has looked everywhere, and A makes a task ready before B says that it sleeps: B counts as one that searches, so
   A wakes nobody, and B has to look once more */
static void last_look(int me) { UNTIL(came(B, SCHED_AT_REST)); sched_ready(s, me, &t[0].task); NOTE(now.ready = 1); computes(me); }

/* 2. The same with a B that never searched, since A does and two are not to: whoever searches last is not who has to
   look once more, but everybody (Tokio's rule: Park, tokio-2w) */
static void two_makes(int me, Task *task) { (void)task; sched_ready(s, me, &t[1].task); NOTE(now.ready = 3); computes(me); }
static void two_b(int me) { (void)me; UNTIL(now.ready == 1 && came(A, SCHED_AT_WOKE)); }
static void two_outside(void) {
    UNTIL(at_rest(A));
    sched_inject(s, -1, &t[2].task);                    /* wakes A; B takes it */
    NOTE(now.ready = 1);
    UNTIL(came(B, SCHED_AT_REST));
    sched_inject(s, -1, &t[0].task);
    NOTE((now.ready = 2, now.busy = 0));
}

/* 3. B sleeps, and a task in A's slot wakes it */
static void wakes_one(int me) { UNTIL(at_rest(B)); sched_ready(s, me, &t[0].task); computes(me); }

/* 4. A's task gives up its turn to one that computes for ever: it is B's now, who sleeps and has to be woken, and who
   has to find it in A's LATER */
static void yields(int me) {
    UNTIL(at_rest(B));
    sched_ready(s, me, &t[1].task);
    SchedTask *other = sched_other(s, me, 0);
    if (other != &t[1].task) fail("the slot's task is not the next");
    NOTE(now.ready = 1);
    UNTIL(at_rest(B) && came(B, SCHED_AT_SLEEP) == 2);
    sched_yields(s, me, &t[0].task);
    computes(me);
}

/* 5. Two tasks while B and C sleep. The second wakes nobody, since B is on its way: B has to wake C */
static void hands_on(int me) {
    UNTIL(at_rest(B) && at_rest(C));
    sched_ready(s, me, &t[0].task);
    sched_ready(s, me, &t[1].task);
    NOTE(now.ready = 1);
    computes(me);
}

/* 6. The look for a sleeper comes after the task is in its place: B is held until A is about to put it there, and A
   until B sleeps */
static void puts_first(int me) { UNTIL(came(B, SCHED_AT_REST)); sched_ready(s, me, &t[0].task); computes(me); }

/* 7. B is about to sleep, and has its message before it does */
static void message_first(int me) { UNTIL(came(B, SCHED_AT_SLEEP)); sched_ready(s, me, &t[0].task); NOTE(now.ready = 1); computes(me); }

/* 8. B's own context wakes it, with two tasks: it takes itself off the sleepers before it hears of them, and when it has
   taken the one, C has to come for the other */
static void two_complete(int me) { UNTIL(at_rest(B) && at_rest(C)); completes(B, &t[0], 2); computes(me); }

/* 9. A takes B off the sleepers, and before its message comes B's own context wakes it: B is a searcher all the same,
   and when it has found something else to do it has to wake C */
static void both_ways(int me) { UNTIL(at_rest(B) && at_rest(C)); sched_behind(s, me, &t[0].task); computes(me); }

/* 10. A takes two tasks from the injection queue at once, B looks while the second is on its way to A's deque, and A has
   to say that it is there */
static void takes_two(int me) { (void)me; UNTIL(now.ready); }
static void takes_two_outside(void) {
    UNTIL(at_rest(B));
    sched_inject(s, -1, &t[0].task);
    sched_inject(s, -1, &t[1].task);
    NOTE((now.ready = 1, now.busy = 0));
}

/* 11. B is about to sleep without end, and is given a time */
static void gives(int me, int64_t at) {
    sys_lock_take(lock);
    if (at < seat[B].due) seat[B].due = at;
    sys_lock_give(lock);
    sched_tell(s, me, B, at);
}
static void done_if(int well, const char *what) { sys_lock_take(lock); if (!well) failed(what); all_go(); sys_lock_give(lock); }
static void told(int me) {
    UNTIL(came(B, SCHED_AT_REST));
    gives(me, 5);
    NOTE(now.ready = 1);
    UNTIL(at_rest(B));
    done_if(seat[B].until == 5, "a worker that was told of a time does not sleep until it");
}
/* 12. B sleeps, and is given a time: a message comes where it is an earlier one, and only there */
static void sooner(int me) {
    UNTIL(at_rest(B));
    gives(me, 5);
    if (seat[B].messages != 1) fail("no message for a time earlier than the one a worker sleeps until");
    UNTIL(at_rest(B) && seat[B].until == 5);
    gives(me, 9);
    if (seat[B].messages != 1) fail("a message for a time later than the one a worker sleeps until");
    gives(me, 3);
    if (seat[B].messages != 2) fail("no message for a time earlier than the one a worker sleeps until");
    UNTIL(at_rest(B) && seat[B].until == 3);
    done_if(1, "");
}

/* 13. B is about to sleep, and all is over */
static void is_over(int me) { UNTIL(came(B, SCHED_AT_REST)); sched_over(s, me); NOTE((SAY(&now.ended, 1), now.ready = 1)); }

/* 14. Nothing is ready anywhere: the last to sleep is told so, and it alone */
static void all_asleep(void) { UNTIL(at_rest(A) && at_rest(B)); done_if(now.alones == 1, "not one worker is told that all of them sleep"); }

/* 15. The last task of the deque: a thief has read it before its owner lowers the end, and takes it after the owner has
   seen that it is the last */
static int lasts;
static void last_owner(int me) {
    UNTIL(came(B, SCHED_AT_STEAL));
    if (take(s, own(s, A), me)) NOTE(lasts++);
    UNTIL(now.ready == 2);
    done_if(lasts == 1, "the last task of a deque is got twice, or not at all");
}
static void last_thief(int me) {
    int lost;
    SchedTask *got = steal(s, own(s, A), me, READY, &lost);
    NOTE((lasts += got != NULL, now.ready = 1));
    NOTE(now.ready = 2);
    UNTIL(0);
}

/* 16. A task that waits is woken by B before A, whose task it was, has let go of it */
static int let_go;
static void leaves(int me) {
    sched_ready(s, me, &t[0].task);
    if (given(me, INT64_MAX) != &t[0].task) fail("another task than the one that is ready");
    NOTE(now.ready = 1);
    UNTIL(at_rest(B));                                  /* B has made it ready, has looked for a task, and sleeps */
    NOTE(let_go = 1);
    sched_leaves(s, me, &t[0].task);
}
static void wakes_early(int me) { UNTIL(now.ready); sched_ready(s, me, &t[0].task); }
static void is_let_go(int me, Task *task) {
    sys_lock_take(lock);
    int well = let_go;
    sys_lock_give(lock);
    if (!well) fail("a task runs that its last worker has not let go of");
    meets(me, task);
}

/* 17. A hears of one task more than its queue has room for. While the older half is on its way to the injection queue B
   takes all the others, looks once more and sleeps. A then takes the last, which computes for ever: B has to be told of
   the half */
static Task lot[SCHED_ROOM + 1];
static void counts(int me, Task *task) { (void)me; (void)task; NOTE(if (++now.ran == now.want) all_go()); }
static void fills(int me) {
    (void)me;
    UNTIL(at_rest(A));
    completes(A, lot, SCHED_ROOM + 1);
    UNTIL(came(A, SCHED_AT_SPILL));
}

/* 18. One worker is there until it has started the others, and is told that it is alone as often as it sleeps. B is held
   as if it had no thread yet */
static void starts(int me, Task *task) { (void)me; (void)task; sched_lives(s, 2); NOTE(now.ready = 1); }
static void not_there(int me) { (void)me; UNTIL(now.ready); }
static void one_first(void) {
    UNTIL(at_rest(A));
    if (now.alones != 1) fail("the only worker there is sleeps, and is not told that it is alone");
    sched_inject(s, -1, &t[0].task);
    UNTIL(now.ready && at_rest(A) && at_rest(B));
    done_if(now.alones == 2, "not one worker is told that all of them sleep, once there are two");
}

/* 19. Who watches the workers rests while all of them sleep. A comes back by itself, and counts as asleep until its sleep
   has ended: it finds afterwards that somebody rests. Then it has a message, and has not moved: it is awake */
static int all_sleep(void) { SAY(&now.rests, 1); return sched_asleep(s); }
static void comes_back(void) {
    UNTIL(at_rest(A) && at_rest(B));
    if (sched_sleepers(s) != 2) fail("two workers sleep, and they are not counted as two");
    completes(A, &t[0], 1);
    UNTIL(came(A, SCHED_AT_WOKE));
    int rests = all_sleep();
    NOTE(now.ready = 1);
    UNTIL(now.ran == 1 && at_rest(A));
    if (rests && !seat[A].rung) fail("a worker is back, and who rests while all sleep is not told");
    SAY(&now.rests, 0);
    sched_inject(s, -1, &t[1].task);
    if (all_sleep()) fail("a worker that has a message counts as one that sleeps");
    if (sched_sleepers(s) > 1) fail("a worker that has a message is counted among those that sleep");
    NOTE(now.ready = 2);
    UNTIL(now.ran == 2);
    done_if(1, "");
}

/* 20. The same with a worker that does not sleep at all: B counts as asleep already as it looks for the last time, and
   finds a task, of which nobody has told yet. (It wakes A then, which is back as well: too late) */
static void finds_late(void) {
    UNTIL(came(B, SCHED_AT_LOOK) && at_rest(A));
    int rests = all_sleep();
    may_queue(&t[0].task);
    inject(s, -1, &t[0].task, &t[0].task, 1);           /* sched_inject, but for its last step */
    NOTE(now.ready = 1);
    UNTIL(now.ran);
    done_if(rests && seat[B].rung, "a worker has found a task by its last look, and who rests while all sleep is not told");
}

/* 21. B has found the one task there was, and A has another while B leaves those that search: B has to look whether there
   is any for C after it has left them, since A wakes nobody before that */
static void looks_late(int me) {
    UNTIL(at_rest(B) && at_rest(C));
    sched_behind(s, me, &t[0].task);
    UNTIL(came(B, SCHED_AT_HANDS));
    sched_behind(s, me, &t[1].task);
    NOTE(now.ready = 1);
    computes(me);
}

/* 22. B watches, and C sleeps. What A has in its slot it tells nobody of, and B comes for it when its time is over; what
   it has anywhere else wakes B at once */
static void comes_by(int me) {
    UNTIL(at_rest(B) && at_rest(C));
    if (!seat[B].watches || seat[C].watches) fail("of two that sleep not the first watches, and it alone");
    sched_ready(s, me, &t[0].task);
    if (seat[B].messages || seat[C].messages) fail("a message for a task in a slot, where one watches");
    computes(me);
}
static void at_once(int me) {
    UNTIL(at_rest(B) && at_rest(C));
    sched_behind(s, me, &t[0].task);
    if (seat[B].messages != 1) fail("no message for a task that is not in a slot, where one watches");
    computes(me);
}

/* 24. B watches, C sleeps, and A wakes B: nobody watches from there on, and C has to be told of a task in a slot */
static void watched_no_more(int me) {
    UNTIL(at_rest(B) && at_rest(C));
    sched_behind(s, me, &t[0].task);
    UNTIL(seat[B].still);
    sched_ready(s, me, &t[1].task);
    computes(me);
}
/* 25. The same where something of B's own wakes it */
static void watches_no_more(int me) {
    UNTIL(at_rest(B) && at_rest(C));
    completes(B, &t[0], 1);
    UNTIL(seat[B].still);
    sched_ready(s, me, &t[1].task);
    computes(me);
}
static void second(int me) { (void)me; UNTIL(at_rest(B)); }

enum { BOTH, WATCHED, UNWATCHED };
typedef struct {
    int n, want;
    void (*a)(int me), (*b)(int me);
    void (*outside)(void);
    int rule;                    /* whether it is run where one of those that sleep watches, and where none does */
    void (*c)(int me);
} Schedule;
static const Schedule schedules[] = {
    {2, 1, last_look, NULL, NULL, BOTH, NULL},
    {2, 1, NULL, two_b, two_outside, BOTH, NULL},
    {2, 1, wakes_one, NULL, NULL, BOTH, NULL},
    {2, 1, yields, NULL, NULL, UNWATCHED, NULL},
    {3, 2, hands_on, NULL, NULL, BOTH, NULL},
    {2, 1, puts_first, NULL, NULL, BOTH, NULL},
    {2, 1, message_first, NULL, NULL, BOTH, NULL},
    {3, 2, two_complete, NULL, NULL, BOTH, NULL},
    {3, 2, both_ways, NULL, NULL, BOTH, NULL},
    {2, 2, takes_two, NULL, takes_two_outside, BOTH, NULL},
    {2, 0, told, NULL, NULL, BOTH, NULL},
    {2, 0, sooner, NULL, NULL, BOTH, NULL},
    {2, 0, is_over, NULL, NULL, BOTH, NULL},
    {2, 0, NULL, NULL, all_asleep, BOTH, NULL},
    {2, 0, last_owner, last_thief, NULL, BOTH, NULL},
    {2, 1, leaves, wakes_early, NULL, BOTH, NULL},
    {2, SCHED_ROOM + 1, NULL, fills, NULL, BOTH, NULL},
    {2, 0, NULL, not_there, one_first, BOTH, NULL},
    {2, 0, NULL, NULL, comes_back, BOTH, NULL},
    {2, 0, NULL, NULL, finds_late, BOTH, NULL},
    {3, 2, looks_late, NULL, NULL, BOTH, NULL},
    {3, 1, comes_by, NULL, NULL, WATCHED, second},
    {3, 1, at_once, NULL, NULL, WATCHED, second},
    {3, 2, watched_no_more, NULL, NULL, WATCHED, second},
    {3, 2, watches_no_more, NULL, NULL, WATCHED, second}
};

static void hold(int me, int place) {
    int first = came(me, place) == 1;
    switch (now.number) {
    case 1: if (me == B && place == SCHED_AT_REST && first) UNTIL(now.ready); break;
    case 2:
        if (me == A && place == SCHED_AT_WOKE && first) UNTIL(now.ready >= 2);
        if (me == B && place == SCHED_AT_REST && first) UNTIL(now.ready >= 3);
        break;
    case 4: if (me == B && place == SCHED_AT_WOKE && first) UNTIL(now.ready); break;
    case 5: if (me == B && place == SCHED_AT_WOKE && first) UNTIL(now.ready); break;
    case 6:
        if (me == A && place == SCHED_AT_PUT && first) UNTIL(at_rest(B));
        if (me == B && place == SCHED_AT_REST && first) UNTIL(came(A, SCHED_AT_PUT));
        break;
    case 7: if (me == B && place == SCHED_AT_SLEEP && first) UNTIL(now.ready); break;
    case 9: if (me == A && place == SCHED_AT_WAKE && first) { completes(B, &t[1], 1); UNTIL(now.ran); } break;
    case 10:
        if (me == B && place == SCHED_AT_WOKE && first) UNTIL(now.ready >= 2);
        if (me == A && place == SCHED_AT_PUT && first) { NOTE(now.ready = 2); UNTIL(at_rest(B)); }
        break;
    case 11: case 13: if (me == B && place == SCHED_AT_REST && first) UNTIL(now.ready); break;
    case 15:
        if (me == B && place == SCHED_AT_STEAL) UNTIL(came(A, SCHED_AT_LAST));
        if (me == A && place == SCHED_AT_LAST) UNTIL(now.ready);
        break;
    case 17: if (me == A && place == SCHED_AT_SPILL && first) UNTIL(at_rest(B)); break;
    case 19: if (me == A && place == SCHED_AT_WOKE) UNTIL(now.ready >= came(A, place)); break;
    case 20: if (me == B && place == SCHED_AT_LOOK && first) UNTIL(now.ready); break;
    case 21: if (me == B && place == SCHED_AT_HANDS && first) UNTIL(now.ready); break;
    }
}

/* held up for a while, or not */
#ifdef _WIN32
#define SLEEPS_EACH 1024         /* the shortest sleep of Windows is a turn of its clock, 1 to 16 ms */
#else
#define SLEEPS_EACH 32
#endif
static void perturbs(int me) {
    uint32_t r = draw(me);
    if (r % SLEEPS_EACH == 0) sys_time_sleep(1);
    else if (r % 4 == 0) for (volatile int i = (int)(r >> 8 & 2047); i > 0; i--) ;
}
static int looks, lost_lasts;
void sched_at(Sched *of, int me, int place) {
    (void)of;
    if (place == SCHED_AT_LOOK) ONE_MORE(&looks);
    if (knob) perturbs(me);
    if (now.number <= 0 || me < 0) return;
    NOTE(seat[me].came[place]++);
    if (place == SCHED_AT_LOOK && came(me, place) > 1000) {
        fail("a worker looks for ever for a task that it cannot take");
        _Exit(1);                                       /* nothing ends such a worker */
    }
    hold(me, place);
}

static void park(int only) {       /* one of the schedules, or 0: all of them */
    part_name = "schedule";
    for (int i = 0; i < (int)(sizeof schedules / sizeof *schedules) && !fails; i++) {
        const Schedule *k = &schedules[i];
        if (k->rule == (one_watches ? UNWATCHED : WATCHED) || (only && only != i + 1)) continue;
        begin_part(i + 1, k->n);
        now.want = k->want;
        now.busy = k->outside != NULL;
        memset(t, 0, sizeof t);
        for (int j = 0; j < 4; j++) t[j].does = meets;
        scripts[A] = k->a;
        scripts[B] = k->b;
        scripts[C] = k->c;
        if (i + 1 == 2) { t[0].does = two_makes; t[2].does = nothing; }
        if (i + 1 == 16) { let_go = 0; t[0].does = is_let_go; }
        if (i + 1 == ONE_FIRST) t[0].does = starts;
        if (i + 1 == 19 || i + 1 == 20) t[0].does = t[1].does = counts;
        if (i + 1 == 15) { lasts = 0; push(own(s, A), READY, &t[0].task); }
        if (i + 1 == 17) {
            memset(lot, 0, sizeof lot);
            for (int j = 0; j < SCHED_ROOM; j++) lot[j].does = counts;
            lot[SCHED_ROOM].does = meets;
        }
        run_part(k->outside);
        sched_free(s);
    }
    printf("park: %d schedules, %s\n", (int)(sizeof schedules / sizeof *schedules), one_watches ? "with one that watches" : "with none");
}

/* ==== order: one thread, which calls for every worker */
#define EXPECT(what, e) do { if (!(e)) { now.gone = 0; fail(what); } } while (0)
#define MANY 1000
static Task many[MANY];
static void mark_task(void *of, SchedTask *task) { ++*(int *)of; ((Task *)task)->ran++; }
static SchedTask *next(int me) { return given(me, INT64_MAX); }
static SchedCounts counted(void) { SchedCounts c; sched_counts(s, &c); return c; }
static void begin_order(int n) { begin_part(-1, n); memset(many, 0, sizeof many); }
/* B looks for a task, and there is none: how many times `watch` it sleeps at most, or 0: without a time of its own */
static int watches_for(void) {
    int64_t from = sys_clock_ns();
    EXPECT("a task where there is none", !next(B));
    return seat[B].watches ? (int)((seat[B].until - from) / on.watch) : 0;
}
static void busy(void) { sched_ready(s, A, &many[0].task); EXPECT("its worker's next", next(A) == &many[0].task); memset(many, 0, sizeof *many); }

static void order(void) {
    part_name = "order";
    one_watches = 0;
    begin_order(2);
    for (int i = 0; i < 3; i++) sched_ready(s, A, &many[i].task);
    sched_behind(s, A, &many[3].task);
    sched_behind(s, A, &many[4].task);
    sched_inject(s, -1, &many[5].task);
    static const int in[] = {2, 1, 0, 3, 4, 5};
    for (int i = 0; i < 6; i++) EXPECT("the slot, the deque's newest, LATER's oldest, the injection queue", next(A) == &many[in[i]].task);
    EXPECT("a task where there is none", !next(A) && !sched_other(s, A, 0) && !sched_other(s, A, 1));
    EXPECT("a task left", !left() && counted().runs == 6 && counted().parks == 1);
    sched_free(s);

    /* the task that a program begins with, made ready before its worker lets go of it */
    begin_order(2);
    sched_holds(&many[0].task);
    sched_ready(s, B, &many[0].task);
    EXPECT("a task that its worker has from the beginning is in a queue", !left() && !next(B));
    sched_leaves(s, A, &many[0].task);
    EXPECT("a task that was made ready meanwhile is its worker's next", next(A) == &many[0].task);
    sched_free(s);

    /* two that wake each other, and a third */
    begin_order(1);
    sched_ready(s, A, &many[2].task);
    sched_ready(s, A, &many[0].task);
    int turns = 0;
    SchedTask *got;
    while ((got = next(A)) != &many[2].task && ++turns < 100) {
        sched_ready(s, A, got == &many[0].task ? &many[1].task : &many[0].task);
        sched_leaves(s, A, got);
    }
    EXPECT("the slot keeps the deque waiting", turns == SLOT_ROW);
    sched_free(s);

    /* the same two, asked for in the slot alone: one after another for ever, and three where another is ready anywhere */
    for (int where = 0; where < 4; where++) {
        begin_order(1);
        if (where == 1) { sched_ready(s, A, &many[2].task); sched_ready(s, A, &many[3].task); EXPECT("the slot", next(A) == &many[3].task); }
        if (where == 2) sched_behind(s, A, &many[2].task);
        if (where == 3) sched_inject(s, -1, &many[2].task);
        sched_ready(s, A, &many[0].task);
        for (turns = 0; turns < 3 * JUSTICE && (got = sched_slot(s, A)); turns++) {
            sched_ready(s, A, got == &many[0].task ? &many[1].task : &many[0].task);
            sched_leaves(s, A, got);
        }
        EXPECT("the slot is not all there is", where == 0 ? turns == 3 * JUSTICE : where == 1 ? turns == SLOT_ROW - 1 : turns == SLOT_ROW);
        EXPECT("nor what comes next", where == 0 || next(A) == &many[2].task);
        sched_free(s);
    }
    /* what became ready while the worker heard is told of as it has a task: not the slot's alone */
    begin_order(2);
    EXPECT("a task where there is none", !next(A));
    sched_ready(s, A, &many[0].task);
    EXPECT("the slot, before the others are told", !sched_slot(s, A) && next(A) == &many[0].task);
    sched_free(s);

    /* one that is the oldest everywhere, while each that runs makes two */
    begin_order(1);
    sched_ready(s, A, &many[0].task);
    sched_ready(s, A, &many[3].task);
    sched_ready(s, A, &many[4].task);
    sched_behind(s, A, &many[1].task);
    sched_inject(s, -1, &many[2].task);
    int made = 5, seen = 0;
    for (turns = 0; turns < JUSTICE; turns++) {
        got = next(A);
        seen += got == &many[0].task ? 100 : got == &many[1].task || got == &many[2].task;
        for (int i = 0; i < 2; i++) sched_ready(s, A, &many[made++].task);
    }
    EXPECT("a queue waits for more than a round of turns, or the oldest of the deque comes before a time is over", seen == 2);
    EXPECT("the oldest of the deque, when a time is over", sched_other(s, A, 1) == &many[0].task);
    sched_free(s);

    /* the oldest of all three, one after another, each time that a time is over */
    begin_order(1);
    for (int i = 0; i < 9; i++) sched_ready(s, A, &many[i].task);
    for (int i = 10; i < 19; i++) sched_behind(s, A, &many[i].task);
    for (int i = 20; i < 29; i++) sched_inject(s, -1, &many[i].task);
    static const int waited[] = {0, 10, 20, 1, 11, 21};
    for (int i = 0; i < 6; i++) EXPECT("what waits longest, as a time is over", sched_other(s, A, 1) == &many[waited[i]].task);
    sched_free(s);

    /* each task makes two, twelve deep, the newest first: few are ready at once */
    begin_order(1);
    int depth[64] = {12}, now_ready = 1, most = 0, ran = 0;
    for (sched_ready(s, A, &many[0].task); (got = next(A)); ran++) {
        int i = (int)((Task *)got - many), deep = depth[i];
        now_ready--;
        memset(got, 0, sizeof *got);                    /* it has ended, and is another's from here on */
        depth[i] = 0;
        for (int k = 0; k < 2 && deep > 1; k++) {
            int j = 0;
            while (j < 63 && depth[j]) j++;
            depth[j] = deep - 1;
            now_ready++;
            sched_ready(s, A, &many[j].task);
        }
        if (now_ready > most) most = now_ready;
    }
    EXPECT("each task of a tree runs", ran == (1 << 12) - 1);
    EXPECT("a program that forks and joins has many tasks ready at once", most <= 2 * 12);
    sched_free(s);

    /* a deque that is full, and every task seen by sched_each */
    begin_order(4);
    for (int i = 0; i < MANY - 10; i++) sched_ready(s, A, &many[i].task);
    for (int i = MANY - 10; i < MANY; i++) sched_behind(s, B, &many[i].task);
    int n = 0;
    sched_each(s, mark_task, &n);
    for (int i = 0; i < MANY; i++) EXPECT("sched_each shows each task once", many[i].ran == 1);
    EXPECT("sched_each shows as many as there are", n == MANY);
    EXPECT("half a deque at a time goes to the injection queue", counted().spilled >= MANY - 10 - SCHED_ROOM && counted().spilled % (SCHED_ROOM / 2) == 0);
    for (n = 0; (got = next(n % 4)); n++) ((Task *)got)->ran++;
    for (int i = 0; i < MANY; i++) EXPECT("each task runs once", many[i].ran == 2);
    sched_free(s);

    /* what a thief takes: one of a few, half of many */
    begin_order(2);
    for (int i = 0; i < 20; i++) sched_ready(s, A, &many[i].task);
    EXPECT("a thief takes the oldest", next(B) == &many[0].task);
    EXPECT("a thief takes one of a few", counted().stolen == 1 && !any(own(s, B)));
    for (int i = 20; i < 121; i++) sched_ready(s, A, &many[i].task);
    EXPECT("a thief takes the oldest of many", next(B) == &many[1].task);
    EXPECT("a thief takes half of many", counted().stolen == 1 + 59 && length(own(s, B), READY) == 58);
    sched_free(s);

    /* the injection queue: a worker's share, in the order it came */
    begin_order(4);
    for (int i = 0; i < 100; i++) sched_inject(s, -1, &many[i].task);
    for (int i = 0; i < 10; i++) EXPECT("injected tasks run in the order they came", next(A) == &many[i].task);
    EXPECT("a worker takes its share of the injection queue", s->ninjected == 100 - 26);
    /* and an injected one is not looked for at a worker that sleeps */
    for (int i = 0; i < 90; i++) next(A);
    size_t probes = counted().probes;
    mark(s, C, 1);
    ADD(&s->word, SLEEPER);
    EXPECT("nothing is left", !next(B));
    EXPECT("a worker that sleeps is not looked at", counted().probes == probes + 2);
    sched_free(s);

    /* one that runs nothing for long: what waits there is everybody's, and it
       has what comes to it later */
    begin_order(3);
    for (int i = 0; i < 5; i++) sched_ready(s, A, &many[i].task);
    for (int i = 5; i < 8; i++) sched_behind(s, A, &many[i].task);
    sched_ready(s, B, &many[8].task);
    sched_frees(s, B, A);
    EXPECT("something is left at a worker that runs nothing", !any(own(s, A)) && s->ninjected == 8 && any(own(s, B)));
    sched_ready(s, A, &many[9].task);
    EXPECT("it finds what came since", next(A) == &many[9].task);
    EXPECT("another's own comes first", next(B) == &many[8].task);
    for (int i = 0; i < 8; i++) EXPECT("what waited is there once, in the order it came", next(C) == &many[i].task);
    sched_frees(s, B, A);
    EXPECT("nothing is left", !left() && !next(A));
    sched_free(s);

    /* the child of a fork */
    begin_order(3);
    for (int i = 0; i < 600; i++) sched_ready(s, i % 3, &many[i].task);
    SysLock *parents[] = {s->idle, s->inject};   /* (which a child leaves) */
    sched_alone(s);
    for (int i = 0; i < 2; i++) sys_lock_free(parents[i]);
    n = 0;
    sched_each(s, mark_task, &n);
    EXPECT("nothing is ready in the child of a fork", n == 0 && !next(C) && now.alones == 1);
    memset(many, 0, sizeof many);
    sched_ready(s, C, &many[0].task);
    EXPECT("its worker goes on", next(C) == &many[0].task);
    EXPECT("it is alone as often as it sleeps", !next(C) && now.alones == 2);
    sched_lives(s, 3);
    EXPECT("and not once it has others", !next(C) && now.alones == 2);
    sched_free(s);

    /* one that watches */
    one_watches = 1;
    begin_order(3);
    EXPECT("the first watch is of another length than it is given", watches_for() == 1);
    EXPECT("the second is not twice as long", watches_for() == 2);
    EXPECT("nobody has done anything at three looks, and it still watches", watches_for() == 0 && watches_for() == 0);
    busy();
    EXPECT("somebody has, and it does not watch again, twice as long", watches_for() == 4);
    busy();
    EXPECT("a watch is longer than the longest, or it has given up", watches_for() == 4);
    sched_ready(s, A, &many[1].task);
    EXPECT("a task that stays in a slot is taken", next(B) == &many[1].task);
    EXPECT("a watch is not short again after a search that found something", watches_for() == 1);
    busy();
    mark(s, A, 1);
    ADD(&s->word, SLEEPER);
    EXPECT("another is awake, and none watches", watches_for() == 2);
    mark(s, C, 1);
    ADD(&s->word, SLEEPER);
    EXPECT("the last who sleeps watches", watches_for() == 0);
    sched_free(s);
    one_watches = 0;

    EXPECT("a scheduler of no workers, or of too many", !sched_new(0, &calls, NULL) && !sched_new(SCHED_MOST + 1, &calls, NULL));
    s = sched_new(SCHED_MOST, &calls, NULL);
    EXPECT("a scheduler of as many workers as there may be", s != NULL);
    sched_free(s);
    printf("order: done\n");
}

/* ==== queues: one owner and its thieves, without the scheduler above them */
#define THIEVES 3
static int items, taken, keep_out;
static Task *pool;
static void obtains(SchedTask *task) {
    if (!task) return;
    ((Task *)task)->ran++;                              /* two that got it at once are a race that the sanitizer sees */
    if (ONE_MORE(&((Task *)task)->running) != 1) fail("a task is got twice");
    ONE_MORE(&taken);
    ONE_MORE(&steps);
}
static void owns(int me) {
    Own *o = own(s, me);
    for (int i = 0; !SEE(&now.gone) && SEE(&taken) < items;) {
        uint32_t r = draw(me) >> 4;
        if (i < items && r % 2) {
            SchedTask *task = &pool[i++].task;
            switch (r >> 1 & 7) {
            case 0: case 1: put(s, me, LATER, task); break;
            case 2: if ((task = fill(o, task))) put(s, me, READY, task); break;
            case 3: {   /* many at once; and now and then as many as there is room for, before a thief is let near, and one more */
                int q = r >> 8 & 1 ? READY : LATER, full = (r >> 9 & 15) == 0;
                put(s, me, q, task);
                if (full) SAY(&keep_out, 1);
                for (int k = 40; (full ? length(o, q) < SCHED_ROOM : k > 0) && i < items; k--) put(s, me, q, &pool[i++].task);
                SAY(&keep_out, 0);
                if (i < items) put(s, me, q, &pool[i++].task);
                break;
            }
            default: put(s, me, READY, task);
            }
        } else if ((r >> 1 & 7) == 0) obtains(oldest(s, o, me, LATER));
        else if ((r >> 1 & 7) == 1) obtains(unfill(o));
        else {
            int one = length(o, READY) == 1;
            SchedTask *task = take(s, o, me);
            if (one && !task) lost_lasts++;
            obtains(task);
        }
    }
    NOTE(all_go());
}
static void robs(int me) {
    Own *o = own(s, A);
    int lost;
    while (!SEE(&now.gone)) {
        uint32_t r = draw(me) >> 4 & 15;
        if (SEE(&keep_out)) continue;
        if (r == 0) obtains(uninject(s, me, 1));
        else if (r == 1) obtains(unfill(o));
        else obtains(steal(s, o, me, r < 5 ? LATER : READY, &lost));
    }
}
static void queues(void) {
    part_name = "queues";
    items = 40000;
    pool = calloc((size_t)items, sizeof *pool);
    size_t spilled = 0;
    knob = 1;
    clock_t began = clock();
    int rounds = 0;
    lost_lasts = 0;
    for (; !fails && (rounds < 5 || lost_lasts < 100 || !spilled); rounds++) {
        if (clock() - began > 60 * CLOCKS_PER_SEC) { now.gone = 0; fail("in a minute no hundred times a thief was faster at the last task, or no queue was full"); break; }
        begin_part(0, 1 + THIEVES);
        memset(pool, 0, (size_t)items * sizeof *pool);
        taken = 0;
        scripts[A] = owns;
        for (int k = 1; k <= THIEVES; k++) scripts[k] = robs;
        run_part(NULL);
        for (int i = 0; i < items && !fails; i++) if (pool[i].ran != 1) { now.gone = 0; fail("a task is lost"); }
        spilled += counted().spilled;
        sched_free(s);
    }
    knob = 0;
    free(pool);
    printf("queues: %d rounds of %d tasks, %d times a thief was faster at the last, %lu spilled\n", rounds, items, lost_lasts, (unsigned long)spilled);
}

/* ==== once: the whole of it */
static int goal, created, finished, waiting, readied, outside_over;
static Task *outbox;             /* for the thread that is no worker */
static int waits_often;

static void turns(int me, Task *task);
static Task *creates(int me) {
    int i = ONE_MORE(&created) - 1;
    if (i >= goal) return NULL;
    pool[i].does = turns;
    pool[i].turns = 1 + (int)(draw(me) >> 5 & 3);
    pool[i].waiter = -1;
    return &pool[i];
}
static void again(int me, Task *task) { ONE_MORE(&readied); sched_ready(s, me, &task->task); }

/* a task made that another worker has to run: this one is in a task that ends no sooner */
static void waits(int me) {
    if (ONE_MORE(&waiting) >= now.n) { __atomic_sub_fetch(&waiting, 1, __ATOMIC_SEQ_CST); return; }
    Task *child = creates(me);
    if (child) {
        child->turns = 1;
        child->waiter = me;
        again(me, child);
        sys_lock_take(lock);
        seat[me].still = 1;
        if (!child->over) stranded();
        while (!child->over && !now.gone) sys_cond_wait(seat[me].cond, lock);
        seat[me].still = 0;
        sys_lock_give(lock);
    }
    __atomic_sub_fetch(&waiting, 1, __ATOMIC_SEQ_CST);
}

static void turns(int me, Task *task) {
    while (!SEE(&now.gone)) {
        if (__atomic_exchange_n(&task->running, 1, __ATOMIC_SEQ_CST)) { fail("a task runs twice at once"); return; }
        ONE_MORE(&steps);
        int last = ++task->ran == task->turns;
        uint32_t r = draw(me) >> 3;
        for (volatile int i = (int)(r & 255); i > 0; i--) ;
        r >>= 8;
        if (last) {
            /* as long as there are to be more it makes one at least, and now and then more than a deque holds */
            int more = r % 256 == 0 ? SCHED_ROOM + 60 : 1 + (r % 8 == 0);
            for (Task *c; more-- > 0 && (c = creates(me)); ) again(me, c);
            if (task->waiter >= 0) {
                sys_lock_take(lock);
                task->over = 1;
                sys_cond_signal(seat[task->waiter].cond, 1);
                sys_lock_give(lock);
            }
            if (ONE_MORE(&finished) == goal) { sched_over(s, me); NOTE(SAY(&now.ended, 1)); }
            return;
        }
        int does = (int)(r % 8);
        if (waits_often && does < 5) does = 7;
        if (does == 7) waits(me);
        SchedTask *other;
        switch (does) {
        case 0: case 1: case 2:
            if (!(other = sched_other(s, me, (int)(r >> 3 & 1)))) break;
            ONE_MORE(&readied);
            SAY(&task->running, 0);
            sched_yields(s, me, &task->task);
            task = (Task *)other;
            continue;
        case 3:
            SAY(&task->running, 0);
            sched_leaves(s, me, &task->task);
            again(me, task);
            return;
        case 4:   /* it waits: who is to wake it knows of it, and may do so, before its worker has let go of it */
            sys_lock_take(lock);
            task->next = outbox;
            outbox = task;
            now.busy = 1;
            sys_cond_signal(seat[-1].cond, 1);
            sys_lock_give(lock);
            perturbs(me);
            SAY(&task->running, 0);
            sched_leaves(s, me, &task->task);
            return;
        case 5: {   /* another's context has it, which is told or wakes by itself */
            int to = (int)((r >> 8) % (unsigned)now.n);
            ONE_MORE(&readied);
            if (r >> 4 & 1) completes(to, task, 1);
            else {
                sys_lock_take(lock);
                task->next = seat[to].inbox;
                seat[to].inbox = task;
                sys_lock_give(lock);
                sched_tell(s, me, to, INT64_MIN);
            }
            perturbs(me);
            SAY(&task->running, 0);
            sched_leaves(s, me, &task->task);
            return;
        }
        default: ;
        }
        SAY(&task->running, 0);                         /* it goes on */
    }
}
static void injector(SysThread *self, void *arg) {
    (void)self; (void)arg;
    sys_lock_take(lock);
    while (!outside_over) {
        Task *task = outbox;
        if (!task) { now.busy = 0; stranded(); sys_cond_wait(seat[-1].cond, lock); continue; }
        outbox = task->next;
        sys_lock_give(lock);
        ONE_MORE(&readied);
        sched_inject(s, -1, &task->task);
        sys_lock_take(lock);
    }
    sys_lock_give(lock);
}

static void add(SchedCounts *sum) {
    SchedCounts c = counted();
    size_t *to = (size_t *)sum, *from = (size_t *)&c;
    for (size_t i = 0; i < sizeof c / sizeof *to; i++) to[i] += from[i];
}
static void one_round(int n, SchedCounts *sum) {
    begin_part(0, n);
    memset(pool, 0, (size_t)goal * sizeof *pool);
    created = finished = waiting = readied = outside_over = 0;
    outbox = NULL;
    now.busy = 1;
    SysThread *outside = sys_thread_start(injector, NULL, (size_t)1 << 20);
    for (int i = 0; i < 4; i++) { Task *task = creates(-1); ONE_MORE(&readied); sched_inject(s, -1, &task->task); }
    run_part(NULL);
    sys_lock_take(lock);
    outside_over = 1;
    sys_cond_signal(seat[-1].cond, 1);
    sys_lock_give(lock);
    sys_thread_join(outside);
    if (!fails) {
        for (int i = 0; i < goal; i++) if (pool[i].ran != pool[i].turns && !fails) { now.gone = 0; fail("a task was made ready and did not run"); }
        now.gone = 0;
        if (left()) fail("a task is left");
        if (counted().runs != (size_t)readied) fail("the scheduler counts other runs than there were");
    }
    add(sum);
    sched_free(s);
}
static void tell_counts(const char *what, int n, int rounds, const SchedCounts *c) {
    printf("%s %d: %d rounds, %lu runs, %lu steals (%lu tasks; %lu out of LATER, %lu out of a slot), %lu probes, %lu looks, %lu parks, "
           "%lu wakes, %lu for nothing, %lu injected, %lu spilled\n", what, n, rounds, (unsigned long)c->runs, (unsigned long)c->steals,
           (unsigned long)c->stolen, (unsigned long)c->behind, (unsigned long)c->unslotted, (unsigned long)c->probes, (unsigned long)c->looks,
           (unsigned long)c->parks, (unsigned long)c->wakes, (unsigned long)c->futile, (unsigned long)c->injected, (unsigned long)c->spilled);
}

/* until each way of a task to another worker was seen, and for ten rounds */
static void once(int n) {
    SchedCounts c;
    int rounds = 0;
    part_name = "once";
    memset(&c, 0, sizeof c);
    goal = 4000;
    pool = calloc((size_t)goal, sizeof *pool);
    clock_t began = clock();
    for (; !fails && (rounds < 10 || !c.steals || c.stolen == c.steals || !c.behind || !c.unslotted || !c.spilled || !c.wakes); rounds++) {
        if (clock() - began > 60 * CLOCKS_PER_SEC) {
            now.gone = 0;
            tell_counts("once", n, rounds, &c);
            fail("in a minute not every way of a task to another worker was seen");
            break;
        }
        knob = rounds % 2;
        one_watches = rounds / 2 % 2;
        one_round(n, &c);
    }
    knob = 0;
    free(pool);
    tell_counts("once", n, rounds, &c);
}

/* until a last look before a sleep has found a task fifty times: what a worker that does not look strands */
static void knobs(uint32_t seed) {
    SchedCounts c;
    int rounds = 0;
    part_name = "knob";
    memset(&c, 0, sizeof c);
    goal = 60;
    pool = calloc((size_t)goal, sizeof *pool);
    for (int k = -1; k < MOST; k++) seat[k].random = seed * 2654435761u + 77u * (uint32_t)(k + 2) + 1;
    knob = waits_often = 1;
    looks = 0;
    clock_t began = clock();
    for (; !fails && (rounds < 300 || looks - (int)c.parks < 50); rounds++) {
        if (clock() - began > 60 * CLOCKS_PER_SEC) { now.gone = 0; fail("in a minute no fifty last looks found a task"); break; }
        one_watches = rounds % 2;
        one_round(3, &c);
    }
    knob = waits_often = 0;
    free(pool);
    tell_counts("knob", 3, rounds, &c);
    printf("knob: %d last looks found a task\n", looks - (int)c.parks);
}

/* nothing happens any more: said after a minute, in place of a test that hangs */
static int done;
static void watch(SysThread *self, void *arg) {
    int was = -1, minute = 0;
    (void)self; (void)arg;
    while (!SEE(&done)) {
        sys_time_sleep(100000);
        int is = SEE(&steps);
        minute = is == was ? minute + 1 : 0;
        was = is;
        if (minute < 600) continue;
        printf("FAIL nothing happens any more (%s %d)\n", part_name, now.number);
        fflush(stdout);
        _Exit(1);
    }
}

int main(int argc, char **argv) {
    lock = sys_lock_new();
    changed = sys_cond_new();
    for (int k = -1; k < MOST; k++) { seat[k].cond = sys_cond_new(); seat[k].random = 1000003u * (uint32_t)(k + 2); }
    SysThread *watcher = sys_thread_start(watch, NULL, (size_t)1 << 20);
    if (!lock || !changed || !watcher) { printf("scheduler_test: this system has no threads\n"); return 0; }
    const char *what = argc > 1 ? argv[1] : "all";
    int all = !strcmp(what, "all");
    if (all || !strcmp(what, "order")) order();
    for (one_watches = 0; one_watches < 2; one_watches++) if (!fails && (all || !strcmp(what, "park"))) park(argc > 2 ? atoi(argv[2]) : 0);
    if (!fails && (all || !strcmp(what, "queues"))) queues();
    if (!fails && (all || !strcmp(what, "knob"))) knobs(argc > 2 ? (uint32_t)atoi(argv[2]) : 1);
    for (int n = 2; n <= 8 && all && !fails; n *= 2) once(n);
    if (!strcmp(what, "once")) once(argc > 2 ? atoi(argv[2]) : 4);
    SAY(&done, 1);
    sys_thread_join(watcher);
    printf(fails ? "scheduler_test: %d failed\n" : "scheduler_test: all passed\n", fails);
    return fails != 0;
}

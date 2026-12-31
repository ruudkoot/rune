/* A test of the stop of several workers (runtime/world.h), in C: its five
   rules, each held by the schedule that a model found where the rule is left
   out (tests/concurrency/models/Stop.tla, the seeds check_then_set,
   safe_no_recheck, loser_spins, ack_before_clear and hs_no_claim), what
   world_go says of who calls it, that an interrupt of the user's which
   two find is raised once, and that the stops of --gc-stress let the others
   run between them; then threads that stop one another as
   fast as they can; and what a worker is that has loaded a unit, or forked,
   or that finds the program ended, or ends it because C has no memory.

   world.c is compiled with its places (RUNE_PLACES), and fiber.c with those of
   parking.h but in the build of ThreadSanitizer: world_at and parking_at below hold a
   worker there until the others are where the schedule has them, so that a
   schedule comes about every time, whatever the machine does meanwhile. What
   a worker waits for is always something another does, never a time. A rule
   that is not kept is seen by what goes wrong, two at once or nobody at all;
   a stop that never comes ends the test at the end of a minute.

   Exit status 0 where all holds; a FAIL line and 1 where something does not. */
#include "fiber.h"
#include "scheduler.h"
#include "world.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if RUNE_WORKERS
#define WORKERS 4
static VM *vms[WORKERS];
static int fails;

/* ---- what the schedules say of one another, under one lock */
static SysLock *lock;
static SysCond *changed;
static struct {
    int number;                      /* the schedule's; 0: none, and no worker is held anywhere */
    int came[2][AT__PLACES];         /* how often each of the two came to each place */
    VM *stopped;                     /* who has the world, as it says itself */
    int ran, turned, given, over;    /* the first went on after what it waited for; and other steps of theirs */
} now;
#define NOTE(e) do { sys_lock_take(lock); e; sys_cond_signal(changed, 1); sys_lock_give(lock); } while (0)
#define UNTIL(e) do { sys_lock_take(lock); while (!(e)) sys_cond_wait(changed, lock); sys_lock_give(lock); } while (0)
enum { ENDED = 100 };                /* the last schedule, from which a worker does not come back */
#define A vms[0]                     /* the worker that is stopped, whose fiber is the program's first */
#define B vms[1]                     /* the one that stops it */

static void fail(const char *what) {
    printf("FAIL %s (schedule %d)\n", what, now.number);
    fflush(stdout);
    fails++;
}
/* the worker does something of the program's */
static void runs(VM *vm) {
    sys_lock_take(lock);
    if (now.stopped && now.stopped != vm) fail("a worker runs while another has the world stopped");
    sys_lock_give(lock);
}

/* (the places of the queues, which are the same switch's, are scheduler_test.c's) */
void sched_at(Sched *s, int me, int place) { (void)s; (void)me; (void)place; }
void parking_at(void) {   /* 8: B has found the interrupt, and is held until A has raised it or waits for the lock */
    if (now.number == 8) { NOTE(now.given = 1); UNTIL(now.ran || now.came[0][AT_LOCKS]); }
}
void world_at(VM *vm, int place) {
    if (!now.number) return;
    int me = vm == B;
    NOTE(now.came[me][place]++);
    switch (now.number) {
    case 1:   /* A is held between its two steps back, until B has stopped the world or has seen that it cannot */
        if (vm == A && place == AT_INSIDE && now.came[0][place] == 1) UNTIL(now.stopped == B || now.came[1][AT_WAITS]);
        break;
    case 2:   /* A has heard that a stop is over, and is held until the next one stands */
        if (vm == A && place == AT_AGAIN && now.came[0][place] == 1) UNTIL(now.stopped == B && now.turned);
        break;
    case 4:   /* A comes back from a stop, and is held until the next one waits for it */
        if (vm == A && place == AT_BACK && now.came[0][place] == 1) UNTIL(now.turned && now.came[1][AT_WAITS] == 2);
        break;
    case 5:   /* B has let the world go, and is held until A has run */
        if (vm == B && place == AT_WENT) UNTIL(now.ran);
        break;
    case 6:   /* B has let the world go, and is held until A's stop waits for it */
        if (vm == B && place == AT_WENT) UNTIL(now.came[0][AT_WAITS]);
        break;
    case 9:   /* A has heard that a stop is over, and is held until B stops the world again, or waits for A to be inside */
        if (vm == A && place == AT_AGAIN && now.came[0][place] == 1) UNTIL(now.stopped == B || now.came[1][AT_SEES]);
        break;
    case ENDED:   /* A has found that the program ended, and is held until B's next stop waits for it */
        if (vm == A && place == AT_RETIRES) UNTIL(now.turned && now.came[1][AT_WAITS]);
        break;
    }
}

/* the stopped world, for as long as `e` takes to come */
static void stop_until_asleep(VM *vm, int sleeps) {
    if (!world_stop(vm)) { fail("nobody else stops the world, and it was stopped by another"); return; }
    NOTE(now.stopped = vm);
    UNTIL(now.ran || now.came[0][AT_SLEEPS] >= sleeps);
    NOTE(now.stopped = NULL);
    world_go(vm);
}
/* the program's own steps of A, until B is done */
static void polls(VM *vm) {
    for (;;) {
        sys_lock_take(lock);
        int over = now.over;
        sys_lock_give(lock);
        if (over) return;
        if (vm_asked(vm) & INTERRUPT_STOP) world_safepoint(vm);
        runs(vm);
        sys_time_sleep(1);
    }
}

/* 1. A comes back from a call of the system's as B stops the world. */
static void back_a(void) { world_outside(A); NOTE(now.turned = 1); world_inside(A); runs(A); NOTE(now.ran = 1); polls(A); }
static void back_b(void) { UNTIL(now.came[0][AT_INSIDE]); stop_until_asleep(B, 1); NOTE(now.over = 1); }

/* 2. A sleeps at its safepoint through a stop, and the next one stands before it has looked again. */
static void again_a(void) {
    while (!(vm_asked(A) & INTERRUPT_STOP)) sys_time_sleep(1);
    world_safepoint(A);
    runs(A);
    NOTE(now.ran = 1);
    polls(A);
}
static void again_b(void) {
    stop_until_asleep(B, 1);
    UNTIL(now.came[0][AT_AGAIN]);
    if (!world_stop(B)) fail("nobody else stops the world, and it was stopped by another");
    NOTE((now.stopped = B, now.turned = 1));
    UNTIL(now.ran || now.came[0][AT_SLEEPS] >= 2);
    NOTE(now.stopped = NULL);
    world_go(B);
    NOTE(now.over = 1);
}

/* 3. Both want to stop the world. B came first and waits for A. */
static void loser_a(void) {
    UNTIL(now.came[1][AT_WAITS]);
    if (world_stop(A)) fail("two have stopped the world at once");
    runs(A);
    NOTE(now.ran = 1);
    polls(A);
}
static void loser_b(void) { stop_until_asleep(B, 1); NOTE(now.over = 1); }

/* 4. The next stop asks A as it comes back from the last. */
static void ack_a(void) {
    while (!(vm_asked(A) & INTERRUPT_STOP)) sys_time_sleep(1);
    world_safepoint(A);
    if (!(vm_asked(A) & INTERRUPT_STOP)) fail("a stop waits for a worker whose polls do not say so");
    world_safepoint(A);
    runs(A);
    NOTE(now.ran = 1);
    polls(A);
}
static void ack_b(void) {
    stop_until_asleep(B, 1);
    UNTIL(now.came[0][AT_BACK]);
    /* (A may have said that it is outside before B looked, which then did not wait) */
    NOTE((now.turned = 1, now.came[1][AT_WAITS] = 1));
    stop_until_asleep(B, 2);
    NOTE(now.over = 1);
}

/* 5. A runs before B is out of world_go. */
static void behalf_a(void) {
    while (!(vm_asked(A) & INTERRUPT_STOP)) sys_time_sleep(1);
    world_safepoint(A);
    uint32_t sp = A->sp;
    A->stack[A->sp++] = mk_imm(5);
    NOTE(now.ran = 1);
    UNTIL(now.over);
    if (A->sp != sp + 1) fail("what a worker did after the stop is undone by who stopped it");
    A->sp = sp;
}
static void behalf_b(void) { stop_until_asleep(B, 1); NOTE(now.over = 1); }

/* 6. A wants to stop the world as B lets it go: B comes out of world_go first,
   for it may hold what it made under its own stop and has put nowhere. */
static void went_a(void) {
    while (!(vm_asked(A) & INTERRUPT_STOP)) sys_time_sleep(1);
    world_safepoint(A);
    if (!world_stop(A)) fail("nobody else stops the world, and it was stopped by another");
    NOTE(now.turned = 1);
    world_go(A);
    NOTE(now.over = 1);
}
static void went_b(void) {
    stop_until_asleep(B, 1);
    NOTE(if (now.turned) fail("a stop came before world_go had given the last one's worker back"));
    polls(B);
}

/* 7. B puts another program in the place of this one (Runtime.restore,
   vm_become), and A comes out of its context meanwhile: what a worker reads
   before it waits is its own, and nothing of the program's. */
static void other_a(void) {
    world_to_context(A);
    NOTE(now.turned = 1);
    UNTIL(now.stopped == B);
    world_from_context(A);
    runs(A);
    NOTE(now.ran = 1);
    polls(A);
}
static void other_b(void) {
    UNTIL(now.turned);
    if (!world_stop(B)) fail("nobody else stops the world, and it was stopped by another");
    World *w = B->shared->world;
    B->shared->world = NULL;
    NOTE(now.stopped = B);
    UNTIL(now.ran || now.came[0][AT_SLEEPS]);
    B->shared->world = w;
    NOTE(now.stopped = NULL);
    world_go(B);
    NOTE(now.over = 1);
}

/* 8. The user's interrupt is for A's fiber, and A finds it at a poll and B at
   another (fiber_interrupt_given), which leaves it waiting for that fiber: it is raised, and waits no more. */
static void raised_a(void) {
    A->interrupt_exn = vm_string_from(A, "Interrupt", 9);
    fiber_tells(&A->shared->sched.catches, A->fiber);
    vm_interrupt_bits(A, 0, 1);
    if (!vm_interrupted(A)) fail("a poll does not find the user's interrupt");
    NOTE(now.turned = 1);
    UNTIL(now.given);
    uint32_t sp = A->sp;
    vm_push_handler(A, 0);
    if (!vm_interrupt(A) || A->sp != sp + 1) fail("the user's interrupt is not raised");
    A->sp = sp;
    NOTE(now.ran = 1);
    UNTIL(now.over);
    if (vm_asked(A) & 1 || fiber_pending(A->fiber) & PENDING_USER) fail("the user's interrupt is raised in its fiber, and waits for it still");
    fiber_tells(&A->shared->sched.catches, NULL);
}
static void raised_b(void) {
    UNTIL(now.turned);
    fiber_interrupt_given(B);
    NOTE((now.given = 1, now.over = 1));
}

/* 9. Under --gc-stress B stops the world again as A is on its way from the end
   of the last stop: A comes inside first, and may run. */
static void seen_a(void) {
    while (!(vm_asked(A) & INTERRUPT_STOP)) sys_time_sleep(1);
    world_safepoint(A);
    runs(A);
    NOTE(now.ran = 1);
    polls(A);
}
static void seen_b(void) {
    B->gc_stress = 1u << 30;   /* (no collection of its own comes by then) */
    stop_until_asleep(B, 1);
    UNTIL(now.came[0][AT_AGAIN]);
    if (!world_stop(B)) fail("nobody else stops the world, and it was stopped by another");
    NOTE((now.stopped = B, now.turned = now.came[0][AT_INSIDE] >= 2));   /* (it was there once before it slept) */
    if (!now.turned) fail("a stop of --gc-stress comes before who waited for the end of the last could run");
    UNTIL(now.ran || now.came[0][AT_SLEEPS] >= 2);
    NOTE(now.stopped = NULL);
    world_go(B);
    B->gc_stress = 0;
    NOTE(now.over = 1);
}

static void (*const schedules[][2])(void) = {
    {back_a, back_b}, {again_a, again_b}, {loser_a, loser_b}, {ack_a, ack_b}, {behalf_a, behalf_b}, {went_a, went_b}, {other_a, other_b},
    {raised_a, raised_b}, {seen_a, seen_b}};

static void part(SysThread *self, void *arg) { (void)self; (*(void (*const *)(void))arg)(); }
static void both(int k) {
    memset(&now, 0, sizeof now);
    now.number = k + 1;
    /* (a worker that a stop asked and that slept in another way has its word still, which its next poll takes off) */
    vm_interrupt_bits(A, INTERRUPT_STOP, 0);
    vm_interrupt_bits(B, INTERRUPT_STOP, 0);
    SysThread *a = sys_thread_start(part, (void *)&schedules[k][0], (size_t)1 << 20);
    SysThread *b = sys_thread_start(part, (void *)&schedules[k][1], (size_t)1 << 20);
    if (!a || !b) { fail("no thread"); exit(1); }
    sys_thread_join(a);
    sys_thread_join(b);
    now.number = 0;
}

/* ---- all of them at once: each stops the world, goes out of it and comes
   back, and takes the scheduler's lock, and what each does is of one thing at a time */
#define ROUNDS 20000
static int steps;   /* what is done so far, for who watches */
static int holder, inside[WORKERS];
static uint64_t under_stop, under_lock, won;
static void hammer(SysThread *self, void *arg) {
    VM *vm = arg;
    int me = vm->own->number;
    uint32_t seed = 77u + (uint32_t)me;
    uint64_t mine = 0;
    (void)self;
    world_inside(vm);
    for (int i = 0; i < ROUNDS; i++) {
        if (i % 100 == 0) __atomic_fetch_add(&steps, 1, __ATOMIC_SEQ_CST);
        __atomic_store_n(&inside[me], 1, __ATOMIC_SEQ_CST);
        if (__atomic_load_n(&holder, __ATOMIC_SEQ_CST)) { sys_lock_take(lock); fail("a worker runs in a world that is stopped"); sys_lock_give(lock); }
        __atomic_store_n(&inside[me], 0, __ATOMIC_SEQ_CST);
        seed = seed * 1103515245u + 12345u;
        switch (seed >> 16 & 7) {
        case 0:
            if (!world_stop(vm)) break;
            __atomic_store_n(&holder, me + 1, __ATOMIC_SEQ_CST);
            for (int k = 0; k < WORKERS; k++)
                if (__atomic_load_n(&inside[k], __ATOMIC_SEQ_CST)) { sys_lock_take(lock); fail("the world is stopped and a worker runs"); sys_lock_give(lock); }
            under_stop++;
            __atomic_store_n(&holder, 0, __ATOMIC_SEQ_CST);
            world_go(vm);
            mine++;
            break;
        case 1: world_outside(vm); sys_time_sleep(1); world_inside(vm); break;
        case 2: case 3: world_take(vm); under_lock++; world_give(vm); break;
        case 4:   /* a stop by who has the lock, as the end of a program is */
            world_take(vm);
            world_stopped(vm);
            under_lock++;
            under_stop++;
            world_go(vm);
            world_give(vm);
            mine++;
            break;
        default: if (vm_asked(vm) & INTERRUPT_STOP) world_safepoint(vm);
        }
    }
    world_take(vm);
    won += mine;
    world_give(vm);
    world_outside(vm);
}

/* A limit armed once and passed by all of them at once, again and again: it is
   one's. The first of the workers arms it while the others wait for that */
static int armed, passed, took;
/* until *p is n: looked at closely, for who comes late races nobody, and
   with the processor given up now and then, where there are few */
static void until(int *p, int n) {
    for (int i = 1; __atomic_load_n(p, __ATOMIC_SEQ_CST) < n; i++) if (i % 4096 == 0) sys_time_sleep(0);
}
static void passes(SysThread *self, void *arg) {
    VM *vm = arg;
    int first = vm->own->number == 0;
    (void)self;
    for (int i = 1; i <= ROUNDS; i++) {
        if (first) {
            __atomic_store_n(&vm->limit_armed, 1 << LIMIT_STACK, __ATOMIC_SEQ_CST);
            __atomic_store_n(&armed, i, __ATOMIC_SEQ_CST);
        } else until(&armed, i);
        if (vm_limit_taken(vm, LIMIT_STACK)) __atomic_fetch_add(&took, 1, __ATOMIC_SEQ_CST);
        __atomic_fetch_add(&passed, 1, __ATOMIC_SEQ_CST);
        if (!first) continue;
        until(&passed, i * WORKERS);
        if (i % 100 == 0) __atomic_fetch_add(&steps, 1, __ATOMIC_SEQ_CST);
        if (__atomic_load_n(&took, __ATOMIC_SEQ_CST) != i) { fail("a limit that was armed once is not one worker's"); _Exit(1); }
    }
}

/* What C holds of the heap is one table of all of them, which grows as each
   puts there what it holds: a place is one worker's until it gives it back */
enum { HELD = 8 };
static int holding;
static void holds(SysThread *self, void *arg) {
    VM *vm = arg;
    size_t h[HELD];
    (void)self;
    __atomic_fetch_add(&holding, 1, __ATOMIC_SEQ_CST);
    until(&holding, WORKERS);
    for (int i = 0; i < 4 * ROUNDS; i++) {
        if (i % 100 == 0) __atomic_fetch_add(&steps, 1, __ATOMIC_SEQ_CST);
        for (int k = 0; k < HELD; k++) h[k] = vm_handle_new(vm, mk_imm(vm->own->number));
        for (int k = 0; k < HELD; k++) {
            if (val_imm(vm_handle_get(vm, h[k])) != vm->own->number) { fail("a handle is two workers'"); _Exit(1); }
            vm_handle_set(vm, h[k], mk_unit());
            vm_handle_free(vm, h[k]);
        }
    }
}

/* The code of a program that several workers run stays where it is as units
   are loaded, since a loop reads on in it after a stop (loader.c,
   program_code_stays): here with a block behind it, so that it moves where
   it is malloc's */
enum { UNITS = 40 };
static void stays(VM *vm) {
    static uint8_t unit[20000];
    Program *p = &vm->prog;
    char why[256] = "";
    uint8_t one[64];
    uint32_t nlocals, each = return_function_code(one, &nlocals), len = 0;   /* (of either instruction set) */
    for (; len + each <= sizeof unit; len += each) memcpy(unit + len, one, each);
    if (program_add_function(vm, "first", unit, len, nlocals, 1, why, sizeof why)) { fail(why); return; }
    void *behind = malloc(len);
    if (!program_code_stays(p)) { fail("no range for the program's code"); return; }
    const uint8_t *was = p->code;
    for (uint32_t i = 1; i < UNITS; i++)
        if (program_add_function(vm, "more", unit, len, nlocals, 1, why, sizeof why) != i) { fail(why); return; }
    if (p->code != was) fail("the program's code moved as a unit was loaded");
    for (size_t i = 0; i < UNITS; i++) if (memcmp(p->code + i * len, unit, len)) { fail("the program's code is another after a unit was loaded"); break; }
    free(behind);
}

/* The child of a fork has one worker, the one that forked, and that is its
   first; and an interrupt of the user's that had come and that nobody had
   heard yet is that worker's to hear of. The others are outside, whatever they
   had said: one that came back from C as the fork was made had just said that it
   is inside, and nobody is there to say more. (No process is made: what is asked
   is what world_forked leaves, once no worker's thread runs any more.) */
static void forked(VM *vm, VM *forks) {
    VM *back = vms[3];
    __atomic_store_n(&back->own->outside, 0, __ATOMIC_SEQ_CST);
    vm->shared->sched.catches = vm->fiber;
    if (sys_interrupt_catch(&vm->interrupt, &vm->stack_room, &vm->alloc_limit, NULL, NULL) != 0) { fail("no interrupt of the user's to catch"); return; }
    vm_interrupt_bits(vm, 0, 1);
    world_forked(forks);
    int n = 0;
    FOR_WORKERS(forks, k) n++;
    if (forks->shared->workers != forks || forks->own->number != 0 || n != WORKERS) fail("the worker that forked is not the child's first");
    FOR_WORKERS(forks, k)
        if (k != forks && !__atomic_load_n(&k->own->outside, __ATOMIC_SEQ_CST)) fail("a stop in the child of a fork waits for a worker that is not there");
    if (!(vm_asked(forks) & 1)) fail("an interrupt that had come before a fork is lost in the child");
    if (vm_asked(vm) & 1) fail("an interrupt is heard twice in the child of a fork");
    sys_interrupt_leave(&forks->interrupt);
    forks->shared->sched.catches = NULL;
}

/* The program ends, and who ends it stops the world again, for what the files
   hold, as another worker finds that it has ended: that one tells the stop that it
   is outside. It is there until the process is gone, and its thread with it. */
static void leaves(SysThread *self, void *arg) {
    (void)self; (void)arg;
    while (!(vm_asked(A) & INTERRUPT_STOP)) sys_time_sleep(1);
    world_safepoint(A);
    fail("a worker comes back to a program that has ended");
}
static void ended(void) {
    memset(&now, 0, sizeof now);
    now.number = ENDED;
    vm_interrupt_bits(A, INTERRUPT_STOP, 0);
    world_inside(A);
    if (!sys_thread_start(leaves, NULL, (size_t)1 << 20)) { fail("no thread"); return; }
    world_inside(B);
    world_ends(B);
    UNTIL(now.came[0][AT_RETIRES]);
    NOTE((now.came[1][AT_WAITS] = 0, now.turned = 1));
    world_stopped(B);
    world_go(B);
}

/* A program that ends because the table of handles cannot grow: who finds that
   stops the world without the table's lock, for which another waits as it
   looks one up. The table is one that says it is full, and so large that no
   machine doubles it. It is the test's last part: the process ends in it. */
const char *__tsan_default_options(void);   /* (ThreadSanitizer's, which would end the program there itself) */
const char *__tsan_default_options(void) { return "allocator_may_return_null=1"; }
static int over(void);
static void refused(VMHost *host, VM *vm, int status, int ended_) {
    (void)host; (void)vm; (void)ended_;
    if (status != 2) fail("a program that has no memory ends with another status");
    exit(over());
}
static void looks_up(SysThread *self, void *arg) {
    VM *vm = arg;
    (void)self;
    while (!(vm_asked(vm) & INTERRUPT_STOP)) sys_time_sleep(1);
    (void)vm_handle_get(vm, SIZE_MAX);
    world_safepoint(vm);
    fail("a worker comes back to a program that has no memory");
}
static void no_room(void) {
    static VMHost host = {NULL, refused};
    VM *vm = vm_new();
    if (!vm) { fail("no second VM"); return; }
    vm_init(vm, (size_t)1 << 20);
    const char *why = world_make(vm, 2, NULL);
    if (why) { fail(why); return; }
    VM *other = NULL;
    FOR_WORKERS(vm, k) if (k != vm) other = k;
    vm->shared->host = &host;
    vm->shared->handles_free = 0;
    vm->shared->nhandles = vm->shared->handles_cap = SIZE_MAX / 4 / sizeof(Value);
    world_inside(vm);
    world_inside(other);
    if (!sys_thread_start(looks_up, other, (size_t)1 << 20)) { fail("no thread"); return; }
    (void)vm_handle_new(vm, mk_unit());
    fail("a table of handles of half of what can be addressed");
}

/* a stop that never comes: said after a minute in which nothing goes on, in
   place of a test that hangs (threads that wait for one another in turn take their time where
   there are many others) */
static int done;
static void watch(SysThread *self, void *arg) {
    (void)self; (void)arg;
    for (int i = 0, seen = 0, now_; i < 600; i++) {
        if (__atomic_load_n(&done, __ATOMIC_SEQ_CST)) return;
        if ((now_ = __atomic_load_n(&steps, __ATOMIC_SEQ_CST)) != seen) { seen = now_; i = 0; }
        sys_time_sleep(100000);
    }
    printf("FAIL a stop that never comes (schedule %d)\n", now.number);
    fflush(stdout);
    _Exit(1);
}

static SysThread *watcher;
static int over(void) {
    __atomic_store_n(&done, 1, __ATOMIC_SEQ_CST);
    sys_thread_join(watcher);
    printf(fails ? "stop_test: %d failed\n" : "stop_test: all passed\n", fails);
    return fails != 0;
}

int main(void) {
    lock = sys_lock_new();
    changed = sys_cond_new();
    VM *vm = vm_new();
    if (!vm || !lock || !changed) return 2;
    vm_init(vm, (size_t)1 << 20);
    vm_grow_stack(vm, 64);
    const char *why = world_make(vm, WORKERS, NULL);
    if (why) { printf("FAIL %s\n", why); return 1; }
    int n = 0;
    FOR_WORKERS(vm, k) vms[n++] = k;
    watcher = sys_thread_start(watch, NULL, (size_t)1 << 20);
    for (int k = 0; k < (int)(sizeof schedules / sizeof *schedules); k++) both(k);
    int taken = 0;
    if (!fails) {
        SysThread *t[WORKERS];
        for (int i = 0; i < WORKERS; i++) t[i] = sys_thread_start(hammer, vms[i], (size_t)1 << 20);
        for (int i = 0; i < WORKERS; i++) sys_thread_join(t[i]);
        /* (eight schedules, four of them of two stops) */
        if (under_stop != won) fail("a stop was counted twice, or two were at once");
        uint64_t stops = 0;
        FOR_WORKERS(vm, k) stops += k->own->stops;
        if (stops != won + 12) fail("the workers' counts of their stops are others");
        taken = won > 0 && under_lock > 0;
        if (!taken) fail("nobody stopped the world");
        for (int i = 0; i < WORKERS; i++) t[i] = sys_thread_start(passes, vms[i], (size_t)1 << 20);
        for (int i = 0; i < WORKERS; i++) sys_thread_join(t[i]);
        for (int i = 0; i < WORKERS; i++) t[i] = sys_thread_start(holds, vms[i], (size_t)1 << 20);
        for (int i = 0; i < WORKERS; i++) sys_thread_join(t[i]);
        stays(vm);
        forked(vm, vms[2]);
        ended();
        no_room();
    }
    return over();
}
#else
int main(void) { printf("stop_test: this build runs one worker\n"); return 0; }
#endif

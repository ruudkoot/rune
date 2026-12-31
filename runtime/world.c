/* The workers of a program that has several (world.h): the stop, its five
   rules, and the scheduler's lock. */
#include "world.h"
#include "topology.h"
#include "foreign.h"
#include "io_ops.h"
#include "events.h"
#include "gc/gc.h"
#include <stdlib.h>
#include <string.h>

#if RUNE_WORKERS
#define LOOK(place) __atomic_load_n(&(place), __ATOMIC_SEQ_CST)
#define TELL(place, v) __atomic_store_n(&(place), (v), __ATOMIC_SEQ_CST)

/* a worker's stack of the system's: of a loop of the interpreter and the C
   under it, which nests no deeper than a callback does; a callback's own
   programs are C's to know, so it is what a thread has by default */
#define WORKER_STACK ((size_t)8 << 20)

/* ---- the stop ---- */

/* The worker is outside from here on; who stops the world, and may be
   asleep until it is, told. */
static void leave(VM *vm) {
    World *w = vm->own->world;
    if (vm->events && !LOOK(vm->own->outside) && LOOK(w->request) && LOOK(w->stopper) != vm) EVENT(vm, EV_STOP_ANSWERS, 0, 0);
    TELL(vm->own->outside, 1);
    if (LOOK(w->request)) {
        sys_lock_take(w->door);
        sys_cond_signal(w->stopped, 0);
        sys_lock_give(w->door);
    }
}
/* How long a worker waits awake for the end of a stop before it sleeps, in
   nanoseconds: a thread that sleeps is on its way for longer than most stops
   last, and than a minor collection that it could help with (docs/runtime.md,
   Workers). */
#ifndef STOP_AWAKE
#define STOP_AWAKE 50000
#endif
static void waits_awake(World *w) {
    sys_lock_give(w->door);
    int64_t until = sys_clock_ns() + STOP_AWAKE;
    for (unsigned n = 1; LOOK(w->request) && !LOOK(w->invited); n++) {
        if (n % 64) continue;
        if (sys_clock_ns() > until) break;
        sys_thread_rests();
    }
    sys_lock_take(w->door);
}
/* Let in to help who stopped the world (world_invites). The worker is outside
   all the while: what it does is done for that one, who lets the world go only
   once it is over (world_dismisses), and it has nothing of a fiber's in hand. */
static void helps(VM *vm) {
    World *w = vm->own->world;
    int invitation = w->invitation, number = ++w->came;
    TELL(w->invited, w->invited - 1);
    __atomic_fetch_add(&w->helping, 1, __ATOMIC_RELAXED);
    sys_lock_give(w->door);
    vm->own->collects = COLLECTS_TOO;
    w->helps(vm, number);
    vm->own->collects = COLLECTS_NOT;
    __atomic_fetch_sub(&w->helping, 1, __ATOMIC_RELEASE);
    sys_lock_take(w->door);
    if (w->invitation == invitation) TELL(w->invited, 0);   /* (there is nothing left to do for one who comes now) */
}
/* The same of a worker that sleeps in its context for want of work, which was
   asked (world_asks), or has been: it stays outside and in its context, and
   the scheduler, which has it among those who sleep, hears nothing of it. */
static void lends(VM *vm) {
    World *w = vm->own->world;
    sys_lock_take(w->door);
    if (w->invited && LOOK(w->request)) helps(vm);
    sys_lock_give(w->door);
}
/* A lone worker's thread is its fiber's and does nothing for the others; and
   once the program has ended nobody does, retired or about to be: who ends it
   waits for none of them. */
static int may_help(const VM *vm) { return !vm->own->lone && !vm->own->retired && !LOOK(vm->own->world->ended); }
/* with the door, until the stop is over */
static void sleeps(VM *vm) {
    World *w = vm->own->world;
    int awake = 1;
    TELL(vm->own->waits, 1);
    while (LOOK(w->request)) {
        int may = may_help(vm);
        if (may && w->invited) { helps(vm); awake = 1; continue; }
        w->at_gate += may;
        if (awake) waits_awake(w); else sys_cond_wait(w->go, w->door);
        w->at_gate -= may;
        awake = 0;
    }
}
/* ... and inside again, once no stop stands but one of its own.
   Rule 1: the request is asked after the worker has said that it is inside.
   The other way round (`check_then_set`) a stop that begins between the two
   takes it for outside, and both go on.
   Rule 2: who waited here for the end of a stop comes round to the same
   question, since another may stand by now (`safe_no_recheck`). */
static void pass(VM *vm) {
    World *w = vm->own->world;
    for (;;) {
        TELL(vm->own->outside, 0);
        AT(vm, AT_INSIDE);
        if (!LOOK(w->request) || LOOK(w->stopper) == vm) {
            /* (its context is its own again, and nobody knows what it will have) */
            if (__atomic_load_n(&vm->own->looked, __ATOMIC_RELAXED)) TELL(vm->own->looked, 0);
            if (__atomic_load_n(&vm->own->waits, __ATOMIC_RELAXED)) TELL(vm->own->waits, 0);
            return;
        }
        TELL(vm->own->outside, 1);
        sys_lock_take(w->door);
        sys_cond_signal(w->stopped, 0);
        AT(vm, AT_SLEEPS);
        sleeps(vm);
        sys_lock_give(w->door);
        AT(vm, AT_AGAIN);
    }
}
/* --gc-stress N: while a worker is in C, and before it has the scheduler's
   lock or has stopped the world, another's collection may move every object,
   which seldom comes just then. So the worker makes one itself as it goes,
   each Nth time, as it does before each Nth allocation: an address of the
   heap that is read in C, or kept for afterwards, is wrong then without any
   luck (docs/runtime.md, In C). Not within a stop of its own, which may be a
   collection, nor where it runs no fiber. */
static void stressed(VM *vm) {
    Worker *own = vm->own;
    if (!vm->gc_stress || own->stressed || own->heap_held || !world_works(vm) || LOOK(vm->own->world->stopper) == vm || ++own->went % vm->gc_stress) return;
    int why = sys_errno();
    own->stressed = 1;
    heap_stressed(vm);
    own->stressed = 0;
    sys_set_errno(why);
}
/* the same, but that a worker does not come back to a program that has ended */
static void gate(VM *vm) {
    pass(vm);
    if (LOOK(vm->own->world->ended) && vm->own->world->ender != vm && !vm->own->retired) world_retires(vm);
}
/* the interrupts that other workers have put into the fiber that runs here */
static void cuts_heard(VM *vm) { if (fiber_pending(vm->fiber)) fiber_polls(vm); }

/* Rule 4: the worker takes the request off its own word before it says that
   it is outside. After it has come back (`ack_before_clear`) it could take
   off the next stop's, which it would not hear of before its nursery is full. */
void world_safepoint(VM *vm) {
    vm_interrupt_bits(vm, INTERRUPT_STOP, 0);
    leave(vm);
    gate(vm);
    AT(vm, AT_BACK);
    cuts_heard(vm);
}

/* All at one look. When each was seen first is noted on the way, by the clock
   after it was, since the next may answer while this one is looked at: `asked`
   is when they were asked, 0 at the first look, which asks no clock of those
   that it finds outside. */
static int all_outside(VM *vm, int64_t asked) {
    int all = 1;
    FOR_WORKERS(vm, k) {
        Worker *own = k->own;
        if (k == vm) continue;
        if (!LOOK(own->outside)) { all = 0; continue; }
        if (own->seen) continue;
        own->seen = 1;
        if (!asked && !vm->events) continue;
        int64_t now = sys_clock_ns();
        EVENT_AT(vm, EV_STOP_SEES, now, (uint64_t)own->number, 0);
        if (!asked) continue;
        own->awaited++;
        own->answered_ns += now - asked;
        if (now - asked > own->slowest_ns) own->slowest_ns = now - asked;
    }
    return all;
}
/* a poll of k's made to come to world_safepoint, as vm_ask_turn has it */
static void ask(VM *k) {
    __atomic_fetch_or(&k->interrupt, INTERRUPT_STOP, __ATOMIC_SEQ_CST);
    __atomic_store_n(&k->stack_room, 0, __ATOMIC_SEQ_CST);
}
/* Under --gc-stress one stop comes some allocations after another, and a thread
   that was woken is on its way for longer than those take: those who waited
   for the end of the last would find the next one standing before they had run
   at all, time after time, and what they do would not come to its end. So who
   is to stop the world sees them inside first, unless another stops it; and
   not for long, a millisecond, since one may have no processor. (The tests
   that hold a worker at a place let it take a minute: what they wait for is
   no time.) */
#ifdef RUNE_PLACES
#define STOP_SEES ((int64_t)60000000000)
#else
#define STOP_SEES 1000000
#endif
static void sees_inside(VM *vm) {
    int64_t until = 0;
    FOR_WORKERS(vm, k)
        while (k != vm && LOOK(k->own->waits) && !LOOK(vm->shared->world->request)) {
            int64_t now = sys_clock_ns();
            if (!until) until = now + STOP_SEES;
            if (now > until) return;
            AT(vm, AT_SEES);
            sys_thread_rests();
        }
}
int world_stop(VM *vm) {
    World *w = vm->shared->world;
    if (!w) return 1;
    if (LOOK(w->stopper) == vm) { w->depth++; return 1; }
    if (vm->gc_stress) sees_inside(vm);
    /* Rule 3: outside before it asks for the door, so that a stop that came
       first need not wait for it (`loser_spins`) */
    leave(vm);
    sys_lock_take(w->door);
    if (LOOK(w->request)) {
        AT(vm, AT_SLEEPS);
        sleeps(vm);
        sys_lock_give(w->door);
        gate(vm);
        cuts_heard(vm);
        return 0;
    }
    int64_t from = sys_clock_ns();
    EVENT_AT(vm, EV_STOP_ASKS, from, 0, 0);
    TELL(w->stopper, vm);
    TELL(w->request, 1);
    FOR_WORKERS(vm, k) if (k != vm) { k->own->seen = 0; ask(k); }
    for (int64_t asked = 0; !all_outside(vm, asked); asked = from) { AT(vm, AT_WAITS); sys_cond_wait(w->stopped, w->door); }
    sys_lock_give(w->door);
    TELL(vm->own->outside, 0);
    w->depth = 1;
    w->stopped_at = sys_clock_ns();
    EVENT_AT(vm, EV_STOP_STANDS, w->stopped_at, 0, 0);
    Worker *own = vm->own;
    own->stops++;
    own->waited_ns += w->stopped_at - from;
    if (w->stopped_at - from > own->longest_ns) own->longest_ns = w->stopped_at - from;
    /* The fibers that the others run, for whoever goes through the stacks:
       each one's context in its struct, as it is for one that waits, and it
       on the list of those that a minor collection takes.
       Rule 5: that and what world_go does are done while the request stands
       (`hs_no_claim`): the worker is where it is until then. */
    FOR_WORKERS(vm, k)
        if (k != vm && world_works(k)) {
            fiber_save(k, k->fiber);
            fiber_touch(vm, k->fiber);
        }
    return 1;
}
void world_stopped(VM *vm) {
    if (vm->shared->world) stressed(vm);   /* (as if another had been first) */
    while (!world_stop(vm)) { }
}

void world_fence(VM *vm) {
    if (sys_fence_others()) return;
    world_stopped(vm);
    world_go(vm);
}

void world_go(VM *vm) {
    World *w = vm->shared->world;
    if (!w || --w->depth > 0) return;
    FOR_WORKERS(vm, k)
        if (k != vm) {
            if (world_works(k)) fiber_load(k, k->fiber);
            k->seen = k->fiber->seen ? k->fiber->seen : &vm->shared->sched.unseen;
            vm_room_again(k);
        }
    int64_t now = sys_clock_ns();
    EVENT_AT(vm, EV_STOP_ENDS, now, 0, 0);
    vm->own->stopped_ns += now - w->stopped_at;
    sys_lock_take(w->door);
    TELL(w->stopper, NULL);
    TELL(w->request, 0);
    sys_cond_signal(w->go, 1);
    sys_lock_give(w->door);
    /* The worker is inside as it was all along: no gate here. What it made
       under its stop may be in no root yet -- a large object that has no
       header (alloc_among) -- and the next stop, which may stand by now,
       waits until its next poll. */
    AT(vm, AT_WENT);
}

/* ---- the others let in ---- */
int world_invites(VM *vm, int most, void (*helps)(VM *vm, int number)) {
    World *w = vm->shared->world;
    if (LOOK(w->ended)) return 0;
    sys_lock_take(w->door);
    w->invitation++;
    w->helps = helps;
    w->came = 0;
    TELL(w->invited, most);
    int there = w->at_gate < most ? w->at_gate : most;
    if (there) sys_cond_signal(w->go, 1);
    sys_lock_give(w->door);
    return there;
}
int world_may_come(const VM *vm) {
    const World *w = vm->shared->world;
    if (LOOK(w->ended) || !w->started) return 0;
    FOR_WORKERS(vm, k) if (k != vm && !k->own->lone && LOOK(k->own->in_context) != IN_CONTEXT_RESTS) return 1;
    return 0;
}
static void starts_early(VM *vm, int most);
int world_asks(VM *vm, int most, int *sure) {
    World *w = vm->shared->world;
    int asked = 0;
    *sure = 0;
    if (LOOK(w->ended)) return 0;
    if (!w->started) {
        starts_early(vm, most);
        sys_lock_take(w->door);
        sys_cond_signal(w->lend, 1);
        sys_lock_give(w->door);
        return *sure = w->early < most ? w->early : most;
    }
    FOR_WORKERS(vm, k) {
        if (asked >= most) break;
        if (k == vm || k->own->lone || LOOK(k->own->in_context) != IN_CONTEXT_RESTS) continue;
        io_ask(k->io, vm->io);
        asked++;
        *sure += !k->own->held;   /* (one that a message wakes just now takes the scheduler's lock back first, which this one may have) */
    }
    AT(vm, AT_ASKS);
    return asked;
}
void world_marks(VM *vm, int most) {
    World *w = vm->shared->world;
    TELL(w->marks, most > 0);
    if (!w->started || LOOK(w->ended)) return;
    FOR_WORKERS(vm, k) {
        if (most <= 0) break;
        if (k == vm || k->own->lone || LOOK(k->own->in_context) != IN_CONTEXT_RESTS) continue;
        io_ask(k->io, vm->io);
        most--;
    }
}
int world_dismisses(VM *vm) {
    World *w = vm->shared->world;
    sys_lock_take(w->door);
    TELL(w->invited, 0);
    int came = w->came;
    sys_lock_give(w->door);
    while (__atomic_load_n(&w->helping, __ATOMIC_ACQUIRE)) sys_thread_rests();   /* (each is about to be) */
    return came;
}

/* ---- the scheduler's lock ---- */

static void sched_taken(VM *vm) {
    leave(vm);
    AT(vm, AT_LOCKS);
    sys_lock_take(vm->own->world->sched);
    gate(vm);
}
void world_take(VM *vm) {
    if (vm->own->held) { vm->own->held++; return; }
    stressed(vm);   /* (as if who had it had collected) */
    vm->own->held = 1;
    sched_taken(vm);
    cuts_heard(vm);
}
void world_give(VM *vm) {
    if (--vm->own->held > 0) return;
    sys_lock_give(vm->own->world->sched);
    if (vm->own->late) world_retires(vm);
}
void world_tables_take(VM *vm) { sys_lock_take(vm->shared->world->tables); }
void world_tables_give(VM *vm) { sys_lock_give(vm->shared->world->tables); }
void world_heap_take(VM *vm) {
    sys_lock_take(vm->shared->world->heap);
    vm->own->heap_held = 1;
}
void world_heap_give(VM *vm) {
    vm->own->heap_held = 0;
    sys_lock_give(vm->shared->world->heap);
}

void world_foreign_take(VM *vm) {
    Worker *own = vm->own;
    if (own->foreign++ || (LOOK(own->world->ended) && own->world->ender == vm)) return;   /* (whoever has it as the program ends has it for good) */
    TELL(own->calls, vm->fiber);
    IN_C_LONG(vm, sys_lock_take(own->world->foreign));
    TELL(own->calls, NULL);
    foreign_owned(vm->shared->foreign);
    vm->shared->foreign_by = vm;
}
void world_foreign_give(VM *vm) {
    Worker *own = vm->own;
    if (--own->foreign == 0 && !(LOOK(own->world->ended) && own->world->ender == vm)) sys_lock_give(own->world->foreign);
}

int world_calls(VM *vm, const Fiber *f) {
    FOR_WORKERS(vm, k) if (LOOK(k->own->calls) == f) return 1;
    return 0;
}

static inline int gives(const VM *vm) { return vm->own->held != 0; }
void world_outside(VM *vm) {
    stressed(vm);
    if (gives(vm)) sys_lock_give(vm->own->world->sched);
    leave(vm);
}
void world_inside(VM *vm) {
    int why = sys_errno();
    if (gives(vm)) sys_lock_take(vm->own->world->sched);
    gate(vm);
    cuts_heard(vm);
    sys_set_errno(why);
}

void world_to_context(VM *vm) {
    TELL(vm->own->in_context, 1);   /* (before it is outside, or who has stopped the world would not know) */
    world_outside(vm);
}
void world_from_context(VM *vm) {
    TELL(vm->own->in_context, 0);
    leave(vm);                      /* (who waits for that told, before the lock is asked for, which it may have) */
    world_inside(vm);
}
/* Only where being asked is all that there was does the worker sleep again,
   by the same time. What else came ends the sleep, and it helps at the gate it
   comes to then. Nobody asks but who has stopped the world, and one that is
   seen asleep: once it is inside again, its word is nobody's but its own. */
int world_rests(VM *vm, int64_t until) {
    int marks = 0;
    TELL(vm->own->in_context, IN_CONTEXT_RESTS);
    world_outside(vm);
    while (!marks && (AT(vm, AT_RESTS), io_wait(vm->io, until)) == IO_ASKED) {
        lends(vm);
        marks = LOOK(vm->own->world->marks);
    }
    world_from_context(vm);
    io_unasked(vm->io);
    return marks;
}
void world_aside(VM *vm) {
    stressed(vm);
    leave(vm);
}
void world_back(VM *vm) {
    int why = sys_errno();
    gate(vm);
    sys_set_errno(why);
}
int world_mine(const VM *vm) { return LOOK(vm->own->world->stopper) == vm; }
/* the worker inside again, in the middle of what it does to a file */
static void goes_on(VM *vm) {
    Worker *own = vm->own;
    pass(vm);
    if (LOOK(own->world->ended) && own->world->ender != vm && !own->retired) own->late = 1;
    cuts_heard(vm);
}
void world_file_back(VM *vm) { if (gives(vm)) sys_lock_take(vm->own->world->sched); }
void world_file_over(VM *vm) {
    World *w = vm->own->world;
    if (w->filing) sys_cond_signal(w->filed, 1);
    goes_on(vm);
}
void world_file_waits(VM *vm) {
    World *w = vm->own->world;
    int why = sys_errno();
    stressed(vm);
    leave(vm);
    w->filing++;
    sys_cond_wait(w->filed, w->sched);
    w->filing--;
    goes_on(vm);
    sys_set_errno(why);
}
int world_called_back(VM *vm) {
    if (!worlds(vm) || !LOOK(vm->own->outside)) return 0;
    world_back(vm);
    return 1;
}

/* ---- the workers ---- */

void world_heard(VM *vm) {
    if (vm->own->world->hears) FOR_WORKERS(vm, k) if (k->own->hears) io_wake(k->io, vm->io);
}
VM *world_running(const VM *vm, const Fiber *f) {
    if (!worlds(vm)) return vm->fiber == f ? vm->shared->workers : NULL;
    FOR_WORKERS(vm, k) if (__atomic_load_n(&k->fiber, __ATOMIC_RELAXED) == f || k->own->left == f) return k;
    return NULL;
}
void world_nobody(VM *vm) {
    world_runs(vm, &vm->own->nobody);
    fiber_load(vm, vm->fiber);
    vm->seen = &vm->shared->sched.unseen;
}

/* ---- the watchdog ---- */

static __thread VM *here;   /* the worker that the thread is, for a signal's handler */
#define MISSED 2
/* In the worker's thread, by a signal: as nobody is at its context but, it
   may be, who hears for it with the world stopped */
static void alerted(void) {
    VM *vm = here;
    if (vm && LOOK(vm->own->outside) && !LOOK(vm->own->in_context) && vm->io) io_alerted(vm->io);
}
static void alert(VM *k) { if (sys_alert(k->own->me, alerted)) __atomic_fetch_add(&k->own->alerted, 1, __ATOMIC_RELAXED); }
static int rests_no_more(VM *k) { int rests = 2; return __atomic_compare_exchange_n(&k->own->rests, &rests, 3, 0, __ATOMIC_SEQ_CST, __ATOMIC_SEQ_CST); }
void world_looks(VM *k, int user) {
    ask(k);
    if (user && rests_no_more(k)) alert(k);
}
/* (the thread that waits holds its signals back for a moment before, and then another has this one) */
void world_interrupted(VM *first) { if (rests_no_more(first) && here != first && first->own->me) alert(first); }
static int away(const VM *k) { return LOOK(k->own->outside) && !LOOK(k->own->in_context); }
void world_watch(VM *vm) {
    World *w = vm->shared->world;
    int wanted = 0;
    sys_lock_take(w->lists);   /* (so that no context goes meanwhile: world_over) */
    FOR_WORKERS(vm, k) {
        Worker *own = k->own;
        if (!(vm_asked(k) & INTERRUPT_TURN) || LOOK(own->over)) { own->missed = 0; continue; }
        if (own->missed < MISSED) own->missed++;
        if (own->missed < MISSED || !away(k)) continue;
        if (LOOK(own->looked)) {
            Io *io = __atomic_load_n(&k->io, __ATOMIC_SEQ_CST);
            int comes = io ? io_comes(io) : 0;   /* (none: none of its fibers has waited for anything) */
            if (comes & IO_WOKEN) alert(k);
            if (!comes && !__atomic_load_n(&own->ncut, __ATOMIC_RELAXED) && !__atomic_load_n(&own->dead, __ATOMIC_RELAXED) &&
                LOOK(own->comes) > sys_clock_ns()) continue;
        }
        TELL(own->stuck, 1);
        wanted = 1;
    }
    if (wanted) TELL(w->watch, 1);
    /* (one that runs finds it as it answers, and one that sleeps is woken: nobody else, where all are away) */
    FOR_WORKERS(vm, k) vm_ask_turn(k);
    if (wanted)
        FOR_WORKERS(vm, k) {
            Io *io = LOOK(k->own->in_context) ? __atomic_load_n(&k->io, __ATOMIC_SEQ_CST) : NULL;
            if (io) { io_wake(io, NULL); break; }
        }
    sys_lock_give(w->lists);
}
void world_watched(VM *vm) {
    World *w = vm->own->world;
    if (!__atomic_exchange_n(&w->watch, 0, __ATOMIC_SEQ_CST)) return;
    world_take(vm);
    world_stopped(vm);
    FOR_WORKERS(vm, k) {
        Worker *own = k->own;
        if (!LOOK(own->stuck)) continue;
        TELL(own->stuck, 0);
        if (k == vm || !away(k)) continue;
        int64_t comes = TIME_NEVER;
        if (!own->lone) sched_frees(w->queues, vm->own->lone ? -1 : vm->own->number, own->number);
        size_t n = k->io ? fiber_hears_for(vm, k, &comes) : 0;
        vm->own->heard_for++;
        vm->own->brought += n;
        TELL(own->comes, comes);
        TELL(own->looked, 1);
        EVENT(vm, EV_HEARS, (uint64_t)own->number, n);
    }
    world_go(vm);
    world_heard(vm);
    world_give(vm);
}

/* (a set that the system takes no more, since what the program may use has changed, is let be) */
static void stays(const VM *vm) {
    const World *w = vm->own->world;
    if (w->sets && !vm->own->lone) (void)sys_thread_stays(w->sets + (size_t)vm->own->number * w->words, w->words);
}
/* Until the program's first spawn: a thread that a large collection has begun
   helps with those, and has no fiber, no context and no signal to hear. */
static void waits_to_begin(VM *vm) {
    World *w = vm->own->world;
    sys_lock_take(w->door);
    while (!w->begun) {
        if (w->invited && LOOK(w->request) && may_help(vm)) helps(vm);
        else sys_cond_wait(w->lend, w->door);
    }
    sys_lock_give(w->door);
}
/* the thread of every worker but the first. It holds no signal back that the
   first does not, or the programs that it starts would (posix_spawn) */
static void worker(SysThread *self, void *arg) {
    VM *vm = arg;
    here = vm;
    stays(vm);
    vm->own->me = sys_thread_me();
    waits_to_begin(vm);
    vm_rounding(vm, vm->rounding);   /* (what the program has set since the thread began) */
    sys_thread_hears(self);
    world_take(vm);
    fiber_worker(vm);
    world_give(vm);
    vm_exit(vm, vm->shared->world->loop(vm));
}

static VM *worker_new(VM *first, int number) {
    VM *vm = calloc(1, sizeof *vm);
    Worker *own = calloc(1, sizeof *own);
    if (!vm || !own) { free(vm); free(own); return NULL; }
    vm->shared = first->shared;
    vm->own = own;
    own->number = number;
    own->outside = 1;
    own->nobody.state = FIBER_RUNS;
    own->nobody.object = own->nobody.local = own->nobody.value = own->nobody.wait = mk_unit();
    world_runs(vm, &own->nobody);
    vm->seen = &vm->shared->sched.unseen;
    vm->rounding = first->rounding;
    vm->slice_end = UINT64_MAX;
    vm->turns = INT64_MAX;
    vm->gc_stress = first->gc_stress;
    for (int i = 0; i < VM_RETS; i++) vm->rets[i] = mk_unit();
    return vm;
}

const char *world_make(VM *vm, int n, int (*loop)(VM *vm)) {
    World *w = calloc(1, sizeof *w);
    if (!w || n > WORKERS_MOST) return "out of memory";
    w->by_number = calloc((size_t)n + LONES_MOST, sizeof *w->by_number);
    w->queues = sched_new(n, &fiber_calls, w);
    if (!w->by_number || !w->queues) return "out of memory";
    sched_holds(&vm->fiber->task);
    w->n = n;
    w->loop = loop;
    w->door = sys_lock_new();
    w->sched = sys_lock_new();
    w->foreign = sys_lock_new();
    w->heap = sys_lock_new();
    w->tables = sys_lock_new();
    w->lists = sys_lock_new();
    w->stopped = sys_cond_new();
    w->go = sys_cond_new();
    w->filed = sys_cond_new();
    w->lend = sys_cond_new();
    w->collectors = collectors_new(n);
    vm->own = calloc(1, sizeof *vm->own);
    if (!w->collectors) return "out of memory";
    if (!vm->own || !w->door || !w->sched || !w->foreign || !w->heap || !w->tables || !w->lists || !w->stopped || !w->go || !w->filed || !w->lend) return "the system gives no threads";
    vm->own->nobody = (Fiber){.object = mk_unit(), .local = mk_unit(), .value = mk_unit(), .wait = mk_unit()};
    VM *last = vm;
    for (int i = 1; i < n; i++) {
        last->next_worker = worker_new(vm, i);
        if (!(last = last->next_worker)) return "out of memory";
    }
    vm->shared->world = w;
    FOR_WORKERS(vm, k) {
        k->own->world = w;
        w->by_number[k->own->number] = k;
    }
    vm_view(vm);
    return NULL;
}
const char *world_bind(VM *vm, int kind) {
    World *w = vm->shared->world;
    if (sys_thread_stays(NULL, 0) != 0) return "this system holds no thread to a part of the machine";
    Topology t;
    topo_read(&t, TOPO_ALL);
    TopoSet *sets = topo_room(&t, (size_t)w->n * sizeof *sets);
    const char *why = topo_spread(&t, kind, w->n, sets) == 0 ? NULL : "this machine is not divided so";
    if (!why && !(w->sets = malloc((size_t)w->n * t.words * sizeof *w->sets))) why = "out of memory";
    if (!why) for (int i = 0; i < w->n; i++) memcpy(w->sets + (size_t)i * t.words, sets[i], t.words * sizeof *w->sets);
    w->words = t.words;
    topo_free(&t);
    return why;
}
/* what is done in the program's one thread before there is another */
static void readied(VM *vm) {
    World *w = vm->shared->world;
    if (w->readied) return;
    w->readied = 1;
    here = vm->shared->workers;
    stays(here);
    sys_fence_others_asked();
    here->own->me = sys_thread_me();
}
/* A program that has spawned nothing has large collections too: the first of
   them begins the others' threads, as many as it may let in. Where the system
   gives none, the collection does without, and the first spawn asks again. */
static void starts_early(VM *vm, int most) {
    World *w = vm->shared->world;
    if (w->early_asked) return;
    w->early_asked = 1;
    readied(vm);
    for (VM *k = vm->shared->workers->next_worker; k && w->early < most; k = k->next_worker) {
        if (k->own->lone) continue;
        if (!(k->own->thread = sys_thread_start(worker, k, WORKER_STACK))) return;
        w->early++;
    }
}
void world_start(VM *vm) {
    World *w = vm->shared->world;
    if (w->started) return;
    w->started = 1;
    readied(vm);
    if (!program_code_stays(&vm->prog)) vm_limit(vm, "the system has no range of addresses for the program's code (--workers)");
    vm_view(vm);
    vm_isa_workers(vm);
    sched_lives(w->queues, w->n);   /* (before there is another that reads it) */
    FOR_WORKERS(vm, k) {
        if (k != vm->shared->workers && !k->own->lone) k->rounding = vm->rounding;
        k->turns = FIBER_LOOK;   /* whatever its fibers wait for: at that turn a worker looks for the user's interrupt too (next_at_once) */
    }
    sys_lock_take(w->door);
    w->begun = 1;
    sys_cond_signal(w->lend, 1);
    sys_lock_give(w->door);
    FOR_WORKERS(vm, k) {
        if (k == vm->shared->workers || k->own->lone || k->own->thread) continue;
        k->own->thread = sys_thread_start(worker, k, WORKER_STACK);
        if (!k->own->thread) vm_limit(vm, "the system gives no thread for a worker (--workers)");
    }
}

/* ---- a worker of one fiber's own ---- */
VM *world_lone(VM *vm) {
    World *w = vm->own->world;
    VM *k = NULL, *last = vm;
    FOR_WORKERS(vm, o) {
        if (!k && o->own->lone && LOOK(o->own->over)) k = o;
        last = o;
    }
    if (!k && w->lones < LONES_MOST && (k = worker_new(vm->shared->workers, w->n + w->lones))) {
        k->own->world = w;
        k->own->lone = 1;
        TELL(k->own->over, 1);
        world_stopped(vm);
        /* what the others have had since the program began, or its last collection */
        w->by_number[w->n + w->lones++] = k;
        if (vm->shared->events_file) events_worker(k);
        __atomic_store_n(&last->next_worker, k, __ATOMIC_RELEASE);
        nursery_view(k);
        vm_view(vm);
        vm_isa_workers(vm);
        world_go(vm);
    }
    if (!k) return NULL;
    Worker *own = k->own;
    own->ends = own->retired = own->late = own->hearing = own->held = 0;
    k->rounding = vm->rounding;
    sys_lock_take(w->lists);   /* (the monitor's: world_watch) */
    own->missed = own->stuck = own->looked = 0;
    TELL(own->over, 0);
    sys_lock_give(w->lists);
    own->thread = sys_thread_start(worker, k, WORKER_STACK);
    if (own->thread) return k;
    TELL(own->over, 1);
    return NULL;
}
void world_over(VM *vm) {
    Worker *own = vm->own;
    SysThread *thread = own->thread;
    Io *io = vm->io;
    own->thread = NULL;
    vm->landing = NULL;   /* (compiled code may have called what does not come back here, and the next one's fiber leaves from elsewhere) */
    world_nobody(vm);
    sys_lock_take(own->world->lists);
    __atomic_store_n(&vm->io, NULL, __ATOMIC_SEQ_CST);
    sys_lock_give(own->world->lists);
    TELL(own->in_context, 1);
    while (own->held) world_give(vm);
    leave(vm);
    io_free(io);   /* (which others may wait for, to close what this one has used) */
    TELL(own->in_context, 0);
    leave(vm);
    TELL(own->over, 1);   /* the VM is the next one's from here on */
    for (;;) sys_thread_ends(thread);
}

/* ---- what else needs the others still ---- */
void world_quiet(VM *vm) {
    World *w = vm->shared->world;
    if (!w) return;
    sys_lock_take(w->door);
    FOR_WORKERS(vm, k) {
        if (k == vm) continue;
        while (LOOK(k->own->in_context)) {
            Io *io = __atomic_load_n(&k->io, __ATOMIC_SEQ_CST);   /* (none: it is on its way out for good) */
            if (io) io_wake(io, vm->io);
            sys_cond_wait(w->stopped, w->door);
        }
    }
    sys_lock_give(w->door);
}
void world_forked(VM *vm) {
    World *w = vm->shared->world;
    if (!w) return;
    /* the locks as they were for the parent's threads, none of which is here:
       new ones, but for what this one has, which stays its own */
    w->door = sys_lock_new();
    if (!vm->own->held) w->sched = sys_lock_new();
    if (!vm->own->foreign) w->foreign = sys_lock_new();
    w->heap = sys_lock_new();
    w->tables = sys_lock_new();
    w->lists = sys_lock_new();
    w->stopped = sys_cond_new();
    w->go = sys_cond_new();
    w->filed = sys_cond_new();
    w->lend = sys_cond_new();
    w->begun = w->early = w->early_asked = w->readied = 0;
    w->filing = w->hears = w->watch = w->awake = w->at_gate = 0;
    files_alone(vm);
    if (!w->door || !w->sched || !w->foreign || !w->heap || !w->tables || !w->lists || !w->stopped || !w->go || !w->filed || !w->lend) vm_fatal(vm, "workers: not to be had in the child of a fork");
    VM *was = vm->shared->workers, **last = &vm->shared->workers;
    int n = 1, catches = vm != was && vm->shared->sched.catches;
    /* the user's interrupt is the first worker's to hear of
       (rt_interrupt_catch), and one that has come and was not heard yet is
       the child's too, as its parent's */
    int came = catches && was->interrupt & 1;
    for (VM *k = was, *next; k; k = next) {
        next = k->next_worker;
        if (k == vm) continue;
        Worker *own = k->own;
        *last = k;
        last = &k->next_worker;
        /* there are as many workers as there were: where the one that is here was a lone one, the last of the others
           is that now, with nobody to run */
        if (!own->lone && n < w->n) own->number = n++;
        else if (!own->lone) { own->lone = 1; own->number = vm->own->number; }
        own->over = own->lone;
        own->ends = own->awake = 0;
        own->bound = own->mine = NULL;
        own->hearing = own->retired = own->hears = own->rests = own->in_context = 0;
        own->missed = own->stuck = own->looked = 0;
        own->held = own->heap_held = own->foreign = own->keeps = own->late = 0;
        own->ncut = own->ndead = 0;
        own->dead = NULL;
        own->calls = NULL;
        if (own->thread) sys_thread_forget(own->thread);
        own->thread = NULL;
        /* whatever it said as the fork was made: one that comes back from C says that it is inside before it looks (pass) */
        TELL(own->outside, 1);
        k->io = NULL;
        k->interrupt = 0;
        k->landing = NULL;   /* (it may have slept in what native code called, which nobody comes back to here) */
        world_nobody(k);
    }
    *last = NULL;
    vm->next_worker = vm->shared->workers;
    vm->shared->workers = vm;
    vm->own->number = vm->own->lone = vm->own->ends = vm->own->awake = 0;
    vm->own->bound = vm->own->mine = NULL;
    if (bound_place(vm->fiber->bound) == 2) vm->fiber->bound = BOUND_OWN(0);   /* (this thread is the only one) */
    if (vm->own->thread) sys_thread_forget(vm->own->thread);
    vm->own->thread = NULL;
    w->started = 0;
    if (w->sets) (void)sys_thread_stays(NULL, 0);   /* (until there are others again) */
    FOR_WORKERS(vm, k) w->by_number[k->own->number] = k;
    sched_alone(w->queues);
    if (catches) {
        sys_interrupt_leave(&was->interrupt);
        (void)sys_interrupt_catch(&vm->interrupt, &vm->stack_room, &vm->alloc_limit, fiber_interrupted, vm);
        if (came) vm_interrupt_bits(vm, 0, 1);
    }
}

void world_report(const VM *vm, FILE *out) {
    Worker all = {0};
    int n = 0;
    FOR_WORKERS(vm, k) {
        const Worker *own = k->own;
        n += !own->lone;
        all.stops += own->stops;
        all.waited_ns += own->waited_ns;
        all.stopped_ns += own->stopped_ns;
        if (own->longest_ns > all.longest_ns) all.longest_ns = own->longest_ns;
        all.heard_for += own->heard_for;
        all.brought += own->brought;
        all.alerted += LOOK(own->alerted);   /* (who watches may be at it still) */
    }
    fprintf(out, "runevm: %d workers: %llu stops, %lld ns until all stood, %lld ns at most, %lld ns stopped\n", n, (unsigned long long)all.stops,
            (long long)all.waited_ns, (long long)all.longest_ns, (long long)all.stopped_ns);
    FOR_WORKERS(vm, k) {
        const Worker *own = k->own;
        fprintf(out, "runevm: worker %d: %llu instructions, %llu bytes; %llu stops, %lld ns until all stood, %lld ns at most, %lld ns stopped; "
                "waited for %llu times, %lld ns, %lld ns at most\n", own->number, (unsigned long long)k->instructions,
                (unsigned long long)k->bytes_allocated, (unsigned long long)own->stops, (long long)own->waited_ns, (long long)own->longest_ns,
                (long long)own->stopped_ns, (unsigned long long)own->awaited, (long long)own->answered_ns, (long long)own->slowest_ns);
    }
    SchedCounts c;
    sched_counts(vm->shared->world->queues, &c);
    fprintf(out, "runevm: the workers were given %zu fibers, %zu of them right after they were made ready; %zu searches found one at another worker's, and took %zu; "
            "%zu looks at another's queues, %zu sleeps, %zu wakes, %zu of them for nothing\n",
            c.runs, c.slots, c.steals, c.stolen, c.probes + c.looks, c.parks, c.wakes, c.futile);
    collectors_report(vm->shared->world->collectors, out);
    fprintf(out, "runevm: one heard for another %llu times, and brought %llu operations and times; %llu signals\n", (unsigned long long)all.heard_for,
            (unsigned long long)all.brought, (unsigned long long)all.alerted);
}

/* ---- the end ---- */

/* The program's end began in another worker. This one runs no fiber any
   more; what its context still brings -- the last writes to the files -- is
   heard of, for whoever ends the program waits for it (files_last). */
void world_retires(VM *vm) {
    Worker *own = vm->own;
    if (own->heap_held) world_heap_give(vm);
    int held = own->held != 0;
    own->held = 1;
    own->retired = 1;
    AT(vm, AT_RETIRES);
    if (!held) { leave(vm); sys_lock_take(vm->shared->world->sched); pass(vm); }   /* (who ends the program may wait for it, in a stop) */
    if (vm->fiber != &own->nobody) {
        fiber_save(vm, vm->fiber);
        fiber_touch(vm, vm->fiber);
        own->left = vm->fiber;
    }
    world_nobody(vm);
    for (;;) fiber_serves(vm);
}
void world_ends(VM *vm) {
    World *w = vm->shared->world;
    if (!w || (LOOK(w->ended) && w->ender == vm)) return;
    if (vm->own->heap_held) world_heap_give(vm);
    if (vm->own->collects) {   /* in the middle of a minor collection, which nobody ends: first the others out of it */
        vm->own->collects = COLLECTS_NOT;
        collectors_leave(w->collectors);
        (void)world_dismisses(vm);
    }
    if (LOOK(w->stopper) != vm) {
        world_take(vm);   /* (nobody ends it twice; and it is never given back) */
        world_stopped(vm);
    }
    w->ender = vm;
    TELL(w->ended, 1);
    w->depth = 1;
    world_go(vm);
    if (!vm->own->held++) sched_taken(vm);
}

#else
/* a build that has no workers: main.c refuses more than one */
const char *world_make(VM *vm, int n, int (*loop)(VM *vm)) { (void)vm; (void)n; (void)loop; return "this build of runevm runs one worker"; }
const char *world_bind(VM *vm, int kind) { (void)vm; (void)kind; return "this build of runevm runs one worker"; }
void world_start(VM *vm) { (void)vm; }
int world_stop(VM *vm) { (void)vm; return 1; }
void world_stopped(VM *vm) { (void)vm; }
void world_go(VM *vm) { (void)vm; }
void world_fence(VM *vm) { (void)vm; }
void world_ends(VM *vm) { (void)vm; }
int world_invites(VM *vm, int most, void (*helps)(VM *vm, int number)) { (void)vm; (void)most; (void)helps; return 0; }
int world_asks(VM *vm, int most, int *sure) { (void)vm; (void)most; *sure = 0; return 0; }
int world_may_come(const VM *vm) { (void)vm; return 0; }
int world_dismisses(VM *vm) { (void)vm; return 0; }
void world_marks(VM *vm, int most) { (void)vm; (void)most; }
int world_rests(VM *vm, int64_t until) { (void)vm; (void)until; return 0; }
void world_retires(VM *vm) { for (;;) vm_exit(vm, 2); }
VM *world_lone(VM *vm) { (void)vm; return NULL; }
void world_over(VM *vm) { for (;;) vm_exit(vm, 2); }
void world_safepoint(VM *vm) { (void)vm; }
void world_outside(VM *vm) { (void)vm; }
void world_inside(VM *vm) { (void)vm; }
void world_to_context(VM *vm) { (void)vm; }
void world_from_context(VM *vm) { (void)vm; }
void world_aside(VM *vm) { (void)vm; }
void world_back(VM *vm) { (void)vm; }
void world_file_back(VM *vm) { (void)vm; }
void world_file_over(VM *vm) { (void)vm; }
void world_file_waits(VM *vm) { (void)vm; }
int world_mine(const VM *vm) { (void)vm; return 1; }
int world_called_back(VM *vm) { (void)vm; return 0; }
void world_quiet(VM *vm) { (void)vm; }
void world_forked(VM *vm) { (void)vm; }
void world_take(VM *vm) { (void)vm; }
void world_give(VM *vm) { (void)vm; }
void world_foreign_take(VM *vm) { (void)vm; }
void world_foreign_give(VM *vm) { (void)vm; }
int world_calls(VM *vm, const Fiber *f) { (void)vm; (void)f; return 0; }
void world_heap_take(VM *vm) { (void)vm; }
void world_tables_take(VM *vm) { (void)vm; }
void world_tables_give(VM *vm) { (void)vm; }
void world_heap_give(VM *vm) { (void)vm; }
void world_heard(VM *vm) { (void)vm; }
VM *world_running(const VM *vm, const Fiber *f) { return vm->fiber == f ? vm->shared->workers : NULL; }
void world_looks(VM *k, int user) { (void)k; (void)user; }
void world_interrupted(VM *first) { (void)first; }
void world_watch(VM *vm) { (void)vm; }
void world_watched(VM *vm) { (void)vm; }
void world_nobody(VM *vm) { (void)vm; }
void world_report(const VM *vm, FILE *out) { (void)vm; (void)out; }
#endif

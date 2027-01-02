/* Fibers and their scheduler (fiber.h; docs/runtime.md, Fibers;
   docs/plans/concurrent-runtime/concurrent-runtime.md, M7).

   A switch is a primitive's, called by PRIMPUSH: what it would leave for
   the RESULT after it is on the fiber's stack when its context is saved --
   a yield's unit at once, a park's value where fiber_wait_unpark gives it
   -- so that to run a fiber again is to load its context and go on at that
   RESULT (PRIM_SWITCHED). A fiber that was never run waits at the first
   instruction of <fiber start>, which calls its closure and then
   fiber_end.

   One run queue, first in first out, or of several workers one each and
   those of scheduler.h; a fiber runs until it parks, yields,
   ends, forces a suspension that another evaluates (below, Suspensions) or
   asks for something outside the program that is not there yet.
   Nothing else switches: not a call or a jump back, no allocation, no
   return, and nothing inside a foreign callback, whose C frames lie on the
   worker's own stack.

   What comes from outside the program -- the end of an operation, a time --
   comes through the worker's context (io_ops.h, VM.io), which is looked at
   where no fiber is ready (idle) and, while others run, now and then.

   Of several workers (world.h, M16) each runs most of what is here with the
   scheduler's lock, from its beginning to its end: so they are one after
   another, as the fibers of one worker are, and only what a worker has to
   itself is told apart: its context, whose owner alone calls it, so that
   what another wants of it is left for that one to do (op_cut, time_over),
   and the fiber it runs, whose stack is in its VM: an interrupt for that one
   is put into the fiber, and its worker looks there (fiber_cut).
     Without it go a park, what gives a value to one and a yield (Waits among
   several workers, below), a spawn after the first and the end of a fiber for
   which nothing but its worker has a use, and the way from one fiber to the next. There
   nothing is held that another could wait for, and what is another's to
   write -- the state of a fiber that may be woken, what waits in it -- is
   read and written by atomic accesses. */
#include "fiber.h"
#include "world.h"
#include "events.h"
#include "gc/gc.h"
#include "io_ops.h"
#include <errno.h>
#include <fenv.h>
#include <stdlib.h>
#include <string.h>

/* the values of a fiber's first stack, which grows by doubling as any
   does; the longest stack and the most handlers that an ended fiber's
   struct keeps for the next */
#ifndef FIBER_STACK
#define FIBER_STACK 64
#endif
#define FIBER_STACK_KEPT 256
#define FIBER_HANDLERS_KEPT 16

/* Whether this VM runs fibers (D2, D3): the register VM's loop and JIT do,
   and native code that was made for them (rune --native, of a program that
   can spawn one: docs/native.md, Fibers); the stack VM and any other native
   code do not, nor a 32-bit VM, a big-endian one or one without a system
   under it, which have one fiber, the first. */
int vm_fibers(const VM *vm) {
#if UINTPTR_MAX > UINT32_MAX && (!defined(__BYTE_ORDER__) || __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__)
    return isa_fibers && vm->shared->native_code != NATIVE_CODE_PLAIN;
#else
    (void)vm;
    return 0;
#endif
}

/* what a switch does each time */
#if defined(__GNUC__)
#define ALWAYS inline __attribute__((always_inline))
#else
#define ALWAYS inline
#endif

/* ---- the lists ---- */
void fiber_list(VM *vm, FiberList *l, Fiber *f) {
    if (l->n == l->cap) {
        size_t cap = l->cap ? 2 * l->cap : 64;
        Fiber **of = realloc(l->of, cap * sizeof *of);
        if (!of) vm_no_memory(vm, "fibers");
        l->of = of;
        l->cap = cap;
    }
    l->of[l->n++] = f;
}
void fiber_touched(VM *vm, Fiber *f) {
#if defined(__GNUC__)
    if (vm->own) {
        if (__atomic_exchange_n(&f->touched, 1, __ATOMIC_RELAXED)) return;   /* (on another worker's by now) */
    } else
#endif
    f->touched = 1;
    fiber_list(vm, fibers_touched(vm), f);
}
FiberCounts fibers_counted(const VM *vm) {
    FiberCounts all = vm->shared->sched.n;
    if (!vm->own) return all;
    FOR_WORKERS(vm, k) {
        const FiberCounts *n = &k->own->n;
#if defined(__GNUC__)
#define ADDED(what) all.what += __atomic_load_n(&n->what, __ATOMIC_RELAXED)
#else
#define ADDED(what) all.what += n->what
#endif
        ADDED(created); ADDED(ended); ADDED(switches); ADDED(waits); ADDED(preempted); ADDED(put_off); ADDED(late); ADDED(live); ADDED(nwaiting); ADDED(nlined);
#undef ADDED
    }
    return all;
}
/* Fiber.state and Fiber.again, which are written by whoever has the fiber: its
   worker, or who has ended its wait. Another may ask meanwhile (fiber_cut,
   fiber_asks_again) */
static inline int state_of(const Fiber *f) {
#if defined(__GNUC__)
    return __atomic_load_n(&f->state, __ATOMIC_RELAXED);
#else
    return f->state;
#endif
}
static inline void goes(Fiber *f, int state) {
#if defined(__GNUC__)
    __atomic_store_n(&f->state, (uint8_t)state, __ATOMIC_RELAXED);
#else
    f->state = (uint8_t)state;
#endif
}
/* one of a fiber's values that another gives it, which one that marks for a cycle may be reading (gc/fibers.c, walked) */
static inline void value_put(Value *at, Value v) {
#if defined(__GNUC__)
    __atomic_store_n(at, v, __ATOMIC_RELEASE);
#else
    *at = v;
#endif
}
static inline unsigned again_of(const Fiber *f) {
#if defined(__GNUC__)
    return __atomic_load_n(&f->again, __ATOMIC_RELAXED);
#else
    return f->again;
#endif
}
static inline void comes_to(Fiber *f, unsigned again) {
#if defined(__GNUC__)
    __atomic_store_n(&f->again, (uint16_t)again, __ATOMIC_RELAXED);
#else
    f->again = (uint16_t)again;
#endif
}
static inline Fiber *fiber_of(SchedTask *t) { return (Fiber *)(void *)((char *)t - offsetof(Fiber, task)); }
/* ---- the fibers of one thread (fiber.h, BOUND_MAIN) ----
   Such a fiber, made ready by whoever it is, goes into its worker's own list,
   which that worker alone takes from: so it may be there before the worker
   has let go of it, as it runs nothing else before that. A worker of the
   scheduler's looks at its list each time that it is to run another fiber,
   before it asks for one of the queues'; but after a bound fiber has run it
   asks there first, so that two that wake each other keep nobody waiting. */
static void ready_bound(VM *vm, Fiber *f) {
#if defined(__GNUC__)
    World *w = vm->own->world;
    VM *to = w->by_number[bound_number(f->bound)];
    Worker *own = to->own;
    f->queue = __atomic_load_n(&own->bound, __ATOMIC_RELAXED);
    while (!__atomic_compare_exchange_n(&own->bound, &f->queue, f, 0, __ATOMIC_SEQ_CST, __ATOMIC_RELAXED)) { }
    if (to == vm) return;
    if (own->lone) {
        /* (one that has none yet has made it before it looks at the list again) */
        Io *io = __atomic_load_n(&to->io, __ATOMIC_SEQ_CST);
        if (io) io_wake(io, vm->io);
        return;
    }
    if (world_works(to)) vm_ask_turn(to);
    sched_tell(w->queues, vm->own->lone ? -1 : vm->own->number, own->number, INT64_MIN);
#else
    (void)vm; (void)f;
#endif
}
static inline int has_bound(Worker *own) {
#if defined(__GNUC__)
    return own->mine || __atomic_load_n(&own->bound, __ATOMIC_RELAXED);
#else
    return own->mine != NULL;
#endif
}
/* the worker's next of them, NULL for none */
static Fiber *next_bound(Worker *own) {
#if defined(__GNUC__)
    if (!own->mine && __atomic_load_n(&own->bound, __ATOMIC_SEQ_CST))
        for (Fiber *f = __atomic_exchange_n(&own->bound, NULL, __ATOMIC_SEQ_CST), *more; f; f = more) {
            more = f->queue;
            f->queue = own->mine;
            own->mine = f;
        }
#endif
    Fiber *f = own->mine;
    if (f) own->mine = f->queue;
    return f;
}
void fiber_bound_each(const VM *vm, void (*each)(void *of, SchedTask *t), void *of) {
    FOR_WORKERS(vm, k) {
        for (Fiber *f = k->own->bound; f; f = f->queue) each(of, &f->task);
        for (Fiber *f = k->own->mine; f; f = f->queue) each(of, &f->task);
    }
}
/* f is none any more: a worker that is there for it alone is to end */
static void bound_over(VM *vm, Fiber *f) {
    VM *of = worlds(vm) && bound_place(f->bound) == 2 ? vm->own->world->by_number[bound_number(f->bound)] : NULL;
    f->bound = 0;
    if (!of || !of->own->lone || of->own->over) return;
#if defined(__GNUC__)
    __atomic_store_n(&of->own->ends, 1, __ATOMIC_SEQ_CST);
#endif
    if (of->io) io_wake(of->io, vm->io);
}
/* f made ready by the fiber that runs, whose next one it is; or by what came
   to the worker's context, behind those that are ready. runs: the program's
   code does so, which is neither of the two others */
static ALWAYS void ready_among(VM *vm, Fiber *f, int runs) {
    const Worker *own = vm->own;
    Sched *q = own->world->queues;
    if (!runs && own->retired) return;   /* (the program has ended, and it runs no more) */
    if (vm->gc.marking && fiber_due(vm, f)) gc_fiber_later(vm, f);   /* (should it not run before the cycle that marks ends, which then finds it neither parked nor marked) */
    if (f->bound) ready_bound(vm, f);
    else if (own->lone) sched_inject(q, -1, &f->task);
    else if (!runs && own->hearing) sched_behind(q, own->number, &f->task); else sched_ready(q, own->number, &f->task);
}
static ALWAYS void is_ready(VM *vm, Fiber *f) {
    goes(f, FIBER_READY);
    EVENT(vm, EV_READY, f->serial, 0);   /* (before another worker can have it) */
}
/* of the program's one worker: in line wherever it is, since each wake is one, and what several do is a call */
static ALWAYS void ready_alone(VM *vm, Fiber *f) {
    Fibers *s = &vm->shared->sched;
    is_ready(vm, f);
    f->queue = NULL;
    if (s->tail) s->tail->queue = f; else s->head = f;
    s->tail = f;
    s->nready++;
}
#if defined(__GNUC__)
__attribute__((noinline))
#endif
static void ready_of_several(VM *vm, Fiber *f) {
    is_ready(vm, f);
    ready_among(vm, f, 0);
}
static ALWAYS void ready(VM *vm, Fiber *f) { if (worlds(vm)) ready_of_several(vm, f); else ready_alone(vm, f); }
static inline int submits(VM *vm, IoOp *op) {
    EVENT(vm, EV_SUBMITS, (uint64_t)op->kind, 0);
    return io_submit(vm->io, op);
}
/* the fiber that ran, whose context is saved and which waits for what its
   state says, noted; nothing of a worker that had none, or of one that ended */
static inline void left(VM *vm, const Fiber *f) {
    if (vm->events && f->state != FIBER_RUNS && f->state != FIBER_ENDED) EVENT(vm, EV_LEAVES, f->serial, f->state);
}
/* the running fiber, whose context is saved, in the state it is given, behind
   those that are ready: it gave up its turn. (In line for the program's one
   worker, as `ready` is) */
#if defined(__GNUC__)
__attribute__((noinline))
#endif
static void behind_of_several(VM *vm, Fiber *me, int state) {
    goes(me, state);
    EVENT(vm, EV_READY, me->serial, 0);
    left(vm, me);
    world_runs(vm, &vm->own->nobody);   /* (another worker may have it from the next line on) */
    if (me->bound) ready_bound(vm, me); else sched_yields(vm->own->world->queues, vm->own->number, &me->task);
}
static ALWAYS void behind(VM *vm, Fiber *me, int state) {
    if (worlds(vm)) { behind_of_several(vm, me, state); return; }
    ready_alone(vm, me);
    me->state = (uint8_t)state;
    left(vm, me);
}
static inline Fiber *next_ready(Fibers *s) {
    Fiber *f = s->head;
    if (f) {
        s->head = f->queue;
        if (!s->head) s->tail = NULL;
        s->nready--;
    }
    return f;
}
/* the fiber for which the running one would give up its turn, by itself or
   since its time is over; NULL: there is none */
static Fiber *other_among(VM *vm, int over) {
    Worker *own = vm->own;
    Fiber *f = NULL;
    if (own->lone) return next_bound(own);
    if (!vm->fiber->bound && has_bound(own)) f = next_bound(own);
    if (f) return f;
    SchedTask *t = sched_other(own->world->queues, own->number, over);
    return t ? fiber_of(t) : has_bound(own) ? next_bound(own) : NULL;
}
static inline Fiber *other_ready(VM *vm, int over) {
    return worlds(vm) ? other_among(vm, over) : next_ready(&vm->shared->sched);
}

typedef Fiber ParkingFiber;
typedef VM *ParkingCx;
typedef Value ParkingWait;
typedef Obj *ParkingName;
typedef Value ParkingSays;
#define PARKING_NOWHERE mk_unit()
#define PARKING_IS(w) val_is_ptr(w)
#define PARKING_KINDS PENDING_INTERRUPT
#define PARKING_PAUSE() sys_thread_rests()
#define PARKING_GONE FIBER_GONE
#define PARKING_HELD FIBER_HELD
#define PARKING_WORD(vm, f) fiber_word(vm, f)
#define PARKING_FIBER(vm, w) fiber_by(vm, w)
#define PARKING_NAME(o) obj_field_atomic(o, 0)
#define PARKING_NAMES(vm, o, w) ((void)obj_exchange_field(vm, o, 0, w))
#define PARKING_RENAMES(vm, o, was, w) obj_swap_field(vm, o, 0, was, w)
static inline Fiber *wait_won(VM *vm, Value w) { return fiber_by(vm, obj_exchange_field(vm, val_ptr(w), 0, FIBER_GONE)); }
#define PARKING_ENDS(vm, w) (wait_won((vm), (w)) != NULL)
#include "parking.h"

/* the value that its wait was given, taken */
static Value taken(Fiber *me) {
    Value v = me->value;
    me->value = mk_unit();
    parking_rests(me);
    return v;
}
/* ---- the switch ---- */
/* what the polls read of the fiber made the one that runs: its mask, what
   is pending in it, and an interrupt that waits */
#if defined(__GNUC__)
__attribute__((noinline, cold))
#endif
static void polls_again(VM *vm) {
    vm_interrupt_bits(vm, INTERRUPT_PENDING, vm_pending_bit(vm));
    if (vm_asked(vm)) vm_poll_soon(vm);
    vm_alloc_limit(vm);
}
void fiber_polls(VM *vm) { if (vm_asked(vm) | fiber_pending(vm->fiber)) polls_again(vm); }
/* the same as the fiber begins a turn: of the one before, put off or not,
   nothing is left */
#if defined(__GNUC__)
__attribute__((noinline, cold))
#endif
static void polls_anew(VM *vm) {
    if (fiber_pending(vm->fiber) & (PENDING_TURN | PENDING_LATE)) fiber_pends_not(vm->fiber, PENDING_TURN | PENDING_LATE);
    polls_again(vm);
}
static int comes_back(VM *vm);
/* f, whose context is whole, made the fiber that runs; the one that ran has
   saved its own, or ended. quick: for compiled code of one of several workers
   (fiber_parks), so that much is known here and not asked: no slices, no raw
   area, no events, and the slack of its room */
static ALWAYS void fiber_on_as(VM *vm, Fiber *f, int quick) {
    int many = quick || worlds(vm);
    if (many && vm->gc.marking && fiber_due(vm, f)) gc_fiber_shade(vm, f);   /* (its stack as it was when the cycle began: gc/cycle.c) */
    fiber_load(vm, f);
    goes(f, FIBER_RUNS);
    world_runs(vm, f);
    vm->seen = f->seen ? f->seen : &vm->shared->sched.unseen;
    /* what compiled code said of the frame that ran is of no frame here */
    vm->top_frame = NULL;
    vm->verify_frame = NULL;
    if (!quick && vm->raw) vm->raw_delta = (uintptr_t)vm->raw - (uintptr_t)vm->stack;
    if (f->rounding != vm->rounding) vm_rounding(vm, f->rounding);
    vm_room_set(vm, quick ? vm_room_of(vm, vm->stack_clean, ROOM_SLACK) : vm_room(vm, vm->stack_clean));
#if defined(__GNUC__)
    __atomic_thread_fence(__ATOMIC_SEQ_CST);   /* (an interrupt's handler makes it 0: vm_clean_stack. And who interrupts f has put that into it before it looks who runs it: fiber_cut) */
#endif
    if (!many) { fiber_slice(vm); vm->shared->sched.polled = 0; }
    if (vm_asked(vm) | fiber_pending(f)) polls_anew(vm);
    FIBER_COUNT_IN(many ? &vm->own->n : &vm->shared->sched.n, switches, 1);
    if (!quick) EVENT(vm, EV_RUNS, f->serial, 0);
}
static void fiber_on(VM *vm, Fiber *f) { fiber_on_as(vm, f, 0); }
static ALWAYS int fiber_run_as(VM *vm, Fiber *f, int quick) {
    fiber_on_as(vm, f, quick);
    if (f->again == WAIT_PARKS && (quick || worlds(vm)) && parking_has(f)) {   /* (as `waited`) */
        comes_to(f, 0);
        vm_push(vm, taken(f));
        return PRIM_SWITCHED;
    }
    return f->again ? comes_back(vm) : PRIM_SWITCHED;
}
static int fiber_run(VM *vm, Fiber *f) { return fiber_run_as(vm, f, 0); }
/* the running fiber's context saved, and the fiber on the list of those
   that ran (D40); from here on it may be made runnable. Where native code
   called the C that leaves, it goes on there (VM.landing), and its frame
   waits at that place's pc, by which the collector knows what is live */
static void hold_thunks(VM *vm);
static inline void fiber_leaves_at(VM *vm, Fiber *f, const void *landing) {
    fiber_save(vm, f);
    f->at = landing;
    f->rounding = vm->rounding;
    fiber_touch(vm, f);
}
static inline void fiber_leaves(VM *vm, Fiber *f) {
    if (vm->prog.reruns && !worlds(vm)) hold_thunks(vm);   /* (of several workers each is held from its ENTER on) */
    if (vm->landing) vm->pc = vm->landing_pc;
    fiber_leaves_at(vm, f, vm->landing);
}

/* No fiber is ready, the one that ran waits or has ended, and none waits for
   anything outside the program, nor for the user's interrupt (user_may_wake),
   so the program would wait for ever: the end
   of the run, told of the first fiber's wait, which is what every program
   comes back to -- a fiber that nothing can wake is garbage, and only the
   first is never collected (D13). */
VM_NORETURN static void deadlock(VM *vm) {
    Fiber *first = vm->shared->sched.first;
    if (vm->fiber != first && first->frames_active) {
        fiber_load(vm, first);
        world_runs(vm, first);   /* (the heap may be checked before this is told: world_ends) */
    }
    vm->top_frame = NULL;
    vm_fatal(vm, "deadlock: no fiber can run");
}

/* ---- what comes from outside the program ---- */
/* The worker with this context to look there at its next poll (fiber_asked):
   another closes a descriptor that this one uses. Where it sleeps it is woken
   by what it was sent */
static void io_asks(void *first, Io *io) {
    VM *of = io_owner(io);
    if (worlds((VM *)first) && of) vm_ask_turn(of);
}
/* The worker waits, in its context, until others let go of a descriptor, one
   of which may be in C for as long as it likes: the watchdog finds that, and
   this may be the worker that it tells */
static void io_waits_on(void *first, Io *io) {
    VM *vm = io_owner(io);
    if (!worlds((VM *)first) || !vm || !world_watches(vm)) return;
    world_from_context(vm);
    world_watched(vm);
    world_to_context(vm);
}
/* The worker's context, made when it is first asked for: by a fiber that
   waits, or as the VM starts, where --io= names a backend. NULL, with errno,
   where it is not to be had */
static Io *io_made(VM *vm) {
    VMShared *all = vm->shared;
    if (!all->io_hub) {
        IoHubOptions o = {all->io_name, 0, io_asks, all->workers, io_waits_on, 0};
        all->io_hub = io_hub_new(&o);
        if (!all->io_hub) return NULL;
    }
    Io *io = io_new(all->io_hub, &vm->interrupt);
    if (io) io_belongs(io, vm);
#if defined(__GNUC__)
    __atomic_store_n(&vm->io, io, __ATOMIC_SEQ_CST);   /* (an interrupt's handler reads it) */
#else
    vm->io = io;
#endif
    return io;
}
Io *vm_io(VM *vm) {
    if (vm->io || !worlds(vm)) return vm->io ? vm->io : io_made(vm);
    world_take(vm);   /* (the hub is all workers') */
    Io *io = io_made(vm);
    int why = sys_errno();
    world_give(vm);
    sys_set_errno(why);
    return io;
}
static void group_lost(Fiber *f);
static inline void *word_by(Value v);
/* op, over or never begun, whose answer nobody is to have; or NULL */
static void call_dropped(IoOp *op) {
    if (op && op->drop) op->drop(op->result, op->data, op->room);
    io_op_free(op);
}
/* whether f is to call its primitive again, with the word of what it waited for
   on its stack still. (Of several workers another may have it already, which
   stands at the scheduler's lock: comes_back) */
static int took_none(const Fiber *f) { return (f->state == FIBER_READY || f->state == FIBER_RUNS) && again_prim(f->again); }
void fiber_io_release(VM *vm) {
    Io *io = vm->io;
    for (Fiber *f = vm->shared->fibers; f; f = f->next) {
        FiberLine *l = f->lined ? word_by(f->stack[f->sp - 1]) : NULL;
        if (!l || !l->lock) continue;   /* (a file's is the file's) */
        for (Fiber *g = l->first; g; g = g->queue) { g->state = FIBER_PARKED; g->lined = 0; }
        free(l);
    }
    files_ops_end(vm);
    for (Fiber *f = vm->shared->fibers; f; f = f->next) {
        group_lost(f);
        if (took_none(f)) call_dropped(word_by(f->stack[f->sp - 1]));   /* (over, and nobody took it) */
    }
    vm->io = NULL;
    io_free(io);
    if (vm->shared->io_hub && !io_hub_busy(vm->shared->io_hub)) io_hub_free(vm->shared->io_hub);
    vm->shared->io_hub = NULL;
}
Io *fiber_io(VM *vm) {
    Io *io = vm_io(vm);
    if (!io) {
        char said[SYS_ERROR_MSG];
        sys_error_msg(sys_errno(), said, sizeof said);
        fprintf(stderr, "runevm: operations that wait: %s\n", said);
        vm_exit(vm, 1);
    }
    return io;
}
int fiber_close_known(VM *vm, int h, int with, int64_t *result) {
    if (!worlds(vm)) return vm->io != NULL && io_close_now(vm->io, h, with, result);
    if (!vm->shared->io_hub) return 0;
    /* those that have used it need the scheduler's lock to let go of it */
    Io *io = fiber_io(vm);
    world_to_context(vm);
    int known = io_close_now(io, h, with, result);
    world_from_context(vm);
    return known;
}
int fiber_close_fd(VM *vm, int fd) {
    int64_t r;
    if (!fiber_close_known(vm, fd, -1, &r)) {
        int k;
        IN_C_LONG(vm, k = sys_close_fd(fd));   /* (the last of a socket that lingers waits) */
        return k;
    }
    if (r >= 0) return (int)r;
    sys_set_errno((int)-r);
    return -1;
}
/* The user's interrupt, as its handler tells of it (sys_interrupt_catch): a
   worker that sleeps in its context wakes, and one whose fiber waits in place
   knows what ended that */
void fiber_interrupted(void *vm) {
#if defined(__GNUC__)
    Io *io = __atomic_load_n(&((VM *)vm)->io, __ATOMIC_SEQ_CST);
    if (((VM *)vm)->own) world_interrupted(vm);
#else
    Io *io = ((VM *)vm)->io;
#endif
    if (io) io_wake(io, NULL);
}

/* one more thing that comes from outside, for which the context is looked at
   within FIBER_LOOK turns: with none of them no switch counts to an end */
static inline void one_waits(VM *vm) {
    FIBER_COUNT(vm, nwaiting, 1);
    if (vm->turns > FIBER_LOOK) vm->turns = FIBER_LOOK;
}

/* What a fiber waits by is the word on top of its stack: the operation's
   record or the time's, as an immediate, which no collection looks into */
static inline Value by_word(const void *p) { return (Value)(uintptr_t)p | 1; }
static inline void *word_by(Value v) { return (void *)(uintptr_t)(v - 1); }
/* a time a fiber waits for, or the program's alarm */
typedef struct FiberTime {
    Timer timer;
    Fiber *fiber;            /* NULL: an alarm's */
    int parks;               /* it ends a park, among several workers (parks_among) */
    VM *of;                  /* the worker it is set with; NULL: nobody waits for it any more (time_off) */
    struct FiberTime *next;  /* of those that are free, or that one worker is to take back */
} FiberTime;
static inline FiberTime **times_free(VM *vm) { return vm->own ? &vm->own->times : &vm->shared->sched.times; }
static FiberTime *time_new(VM *vm, Fiber *f) {
    FiberTime **free_ = times_free(vm), *t = *free_;
    if (t) *free_ = t->next;
    else if (!(t = calloc(1, sizeof *t))) vm_no_memory(vm, "timers");
    t->fiber = f;
    t->parks = 0;
    t->of = vm;
    return t;
}
static void time_free(VM *vm, FiberTime *t) {
    FiberTime **free_ = times_free(vm);
    t->next = *free_;
    *free_ = t;
}
/* nobody waits for t any more. One that is set with another worker's context
   is that one's to take back, which it does when it next looks there
   (theirs_done), be it once the time has come: woken for it only where many
   have gathered */
#define TIMES_LEFT 256
static void time_off(VM *vm, FiberTime *t) {
    VM *of = t->of;
    if (of == vm) {
        if (vm->io) io_timer_clear(vm->io, &t->timer);   /* (nothing where it has come; and none in the child of a fork, which may have no context) */
        time_free(vm, t);
        return;
    }
    t->of = NULL;
    t->next = of->own->dead;
    __atomic_store_n(&of->own->dead, t, __ATOMIC_RELAXED);
    if (++of->own->ndead == TIMES_LEFT) io_wake(of->io, vm->io);
}

/* in the child of a fork: t set with nobody's context, if it was with another's */
static void time_mine(VM *vm, FiberTime *t) {
    if (t->of == vm) return;
    t->of = vm;
    memset(&t->timer, 0, sizeof t->timer);
}

/* The running fiber, in the state it is given, waits for the time `at`, or
   for what comes before; its context saved, and the time's word on it */
static void waits_for_time(VM *vm, int state, int64_t at) {
    Fiber *me = vm->fiber;
    FiberTime *t = time_new(vm, me);
    vm_push(vm, by_word(t));
    fiber_leaves(vm, me);
    goes(me, state);
    me->timed = 1;
    one_waits(vm);
    if (io_timer_set(fiber_io(vm), &t->timer, at) != 0) vm_no_memory(vm, "timers");
}
/* the time that f waits for has come, or is taken back */
static void time_over(VM *vm, Fiber *f) {
    if (cycle_marks(vm)) gc_fiber_shade(vm, f);
    time_off(vm, word_by(f->stack[--f->sp]));
    FIBER_COUNT(vm, nwaiting, -1);
    f->timed = 0;
}
/* f, parked until a time, is parked no more: v is what fiber_wait_until
   gives it */
static void until_over(VM *vm, Fiber *f, int v) {
    time_over(vm, f);
    f->stack[f->sp++] = mk_bool(v);
    ready(vm, f);
}

/* A fiber that stands in a line has its mark on its stack, and on top the
   line's word. */
static inline uint64_t line_mark(const Fiber *f) { return (uint64_t)val_imm(f->stack[f->sp - 2]); }
/* f, which was taken out of its line, is ready */
static void line_left(VM *vm, Fiber *f) {
    if (cycle_marks(vm)) gc_fiber_shade(vm, f);
    f->sp -= 2;
    f->lined = 0;
    FIBER_COUNT(vm, nlined, -1);
    if (f->again & AGAIN_PRIM) f->stack[f->sp++] = by_word(NULL);
    ready(vm, f);
}
/* the first of l waits no more */
static void line_first(VM *vm, FiberLine *l, int e) {
    Fiber *f = l->first;
    if (!(l->first = f->queue)) l->last = NULL;
    f->io_errno = e;
    line_left(vm, f);
}
void fiber_line_over(VM *vm, FiberLine *l, uint64_t mark, int e) {
    while (l->first && line_mark(l->first) <= mark) line_first(vm, l, e);
}
static void lock_unlined(VM *vm, FiberLine *l);
static void wait_over(VM *vm, Fiber *f);
void fiber_line_lost(VM *vm, FiberLine *l) {
    for (Fiber *f; (f = l->first);) {
        l->first = f->queue;
        wait_over(vm, f);
        f->state = FIBER_PARKED;
        f->again = f->lined = 0;
        FIBER_COUNT(vm, nlined, -1);
    }
    l->last = NULL;
    if (l->lock) lock_unlined(vm, l);
}
/* op to end, which another worker's context may have: that worker does it, at
   its next poll or where it sleeps (theirs_done). It takes no operation of
   its own before that, so that op is there until then */
static void op_cut(VM *vm, IoOp *op) {
    if (!worlds(vm) || op->io == vm->io) { io_cancel(vm->io, op); return; }
    VM *of = io_owner(op->io);
    Worker *w = of->own;
    if (w->ncut == w->cut_cap) {
        size_t cap = w->cut_cap ? 2 * w->cut_cap : 16;
        IoOp **c = realloc(w->cut, cap * sizeof *c);
        if (!c) vm_no_memory(vm, "operations that wait");
        w->cut = c;
        w->cut_cap = cap;
    }
    w->cut[w->ncut] = op;
    __atomic_store_n(&w->ncut, w->ncut + 1, __ATOMIC_RELAXED);
    vm_ask_turn(of);
    io_wake(of->io, vm->io);
}
/* what others left for the worker `of` to do with its context, which is the
   caller's: before he takes anything from there */
static void theirs_done(VM *vm, VM *of) {
    Worker *w = of->own;
    for (size_t i = 0; i < w->ncut; i++) io_cancel(of->io, w->cut[i]);
    __atomic_store_n(&w->ncut, 0, __ATOMIC_RELAXED);
    for (FiberTime *t = w->dead, *n; t; t = n) {
        n = t->next;
        io_timer_clear(of->io, &t->timer);
        time_free(vm, t);
    }
    __atomic_store_n(&w->dead, NULL, __ATOMIC_RELAXED);
    w->ndead = 0;
}
/* whether there is anything of that, or anything over, for which the
   scheduler's lock is taken: most looks find nothing. What others leave after
   this was asked they tell of after that (vm_ask_turn, io_wake) */
static int hears_none(const VM *vm) {
    const Worker *w = vm->own;
    return !io_has(vm->io) && !__atomic_load_n(&w->ncut, __ATOMIC_RELAXED) && !__atomic_load_n(&w->dead, __ATOMIC_RELAXED);
}
/* The user's interrupt takes it out; but the last that waits for an
   operation once that is over, which is taken back, so that nothing is left
   under way for nobody */
static void line_cut(VM *vm, Fiber *f) {
    FiberLine *l = word_by(f->stack[f->sp - 1]);
    Fiber *before = NULL;
    if (l->op && l->first == f && l->last == f) {
        f->again |= AGAIN_CUT;
        op_cut(vm, l->op);
        return;
    }
    if (l->first == f) l->first = f->queue;
    else {
        for (before = l->first; before->queue != f; before = before->queue) { }
        before->queue = f->queue;
    }
    if (l->last == f) l->last = before;
    if (l->lock && !l->first) lock_unlined(vm, l);
    f->again = (uint16_t)((f->again & ~AGAIN_PRIM) | AGAIN_CUT);
    line_left(vm, f);
}

/* A fiber that waits for the first of several operations (fiber_waits_any)
   waits by a record that is never submitted, its group, whose data is their
   list. `who` of each is the group, its second bit set. Once one is over the
   others are cancelled, and when all are over the group is */
typedef struct {
    int left;                /* those that are not over */
    int over;                /* the first is */
    int n;
    IoOp *of[];              /* NULL: over */
} Group;
static Group *group_of(const IoOp *g) { return (Group *)(void *)g->data; }
static void group_over(VM *vm, IoOp *g) {
    Group *q = group_of(g);
    if (q->over) return;
    q->over = 1;
    for (int i = 0; i < q->n; i++) if (q->of[i]) op_cut(vm, q->of[i]);
}
/* op, one of the group's, is over */
static void group_heard(VM *vm, IoOp *g, IoOp *op) {
    group_of(g)->of[op->mode] = NULL;
    if (op->ended == IO_CLOSED) { g->result = -EBADF; g->mode = op->mode; }
    io_op_free(op);
    group_over(vm, g);
}
/* where the operations that f waits for are the context's, which goes */
static void group_lost(Fiber *f) {
    if (f->state != FIBER_ASKS || f->timed || f->lined) return;
    IoOp *op = word_by(f->stack[f->sp - 1]);
    if (op->how & IO_GROUP) io_op_free(op);
}
/* the interrupt cuts what a fiber waits for by op, which is heard of when it
   is over, and may have ended before */
static void asks_cut(VM *vm, IoOp *op) {
    if (!(op->how & IO_GROUP)) { op_cut(vm, op); return; }
    if (group_of(op)->over) return;
    op->ended = IO_CANCELLED;
    group_over(vm, op);
}

/* f waits for its suspension no more: out of the chain of those that do
   (fiber.h, fiber_waits_word), and the two words off its stack */
static void waits_no_more(VM *vm, Fiber *f) {
    Obj *o = val_ptr(f->stack[f->sp - 2]);
    Fiber *last = thunk_owner(obj_field(o, 0));
    if (last == f) obj_name(o, f->queue ? thunk_owned(f->queue) | THUNK_WAITS : fiber_waits_word(f));
    else {
        while (last->queue != f) last = last->queue;
        if (cycle_marks(vm)) gc_fiber_shade(vm, last);   /* (which else names f there) */
        last->queue = f->queue;
    }
    f->sp -= 2;
}
/* An interrupt for f, of a kind (Fiber.pending). Where f waits -- in a park, a
   yield, an operation, a sleep, a pause, or for another's suspension -- and
   does not mask it, that is over, and it is raised as f comes back. Else it is
   pending in f until it is to be raised (D11, D53), wherever that runs by then:
   the worker that has it now is told to look */
static int cut_among(VM *vm, Fiber *f, int kind);
static void fiber_cut(VM *vm, Fiber *f, int kind) {
    if (worlds(vm)) { if (cut_among(vm, f, kind)) return; } else fiber_pends(f, kind);
    if (f->state == FIBER_RUNS) {
        polls_again(vm);
        return;
    }
    if (f->state == FIBER_PAUSES) {
        /* what it waits for, which its mask keeps from being raised alone */
        if (!f->interrupt_mask) f->again = AGAIN_CUT;
        FIBER_COUNT(vm, nwaiting, -1);
        ready(vm, f);
        return;
    }
    if (f->interrupt_mask) return;
    if (f->state == FIBER_YIELDS) { f->again = AGAIN_CUT; return; }
    if (f->lined) { line_cut(vm, f); return; }
    if (f->state == FIBER_ASKS && !f->timed) {
        f->again |= AGAIN_CUT;
        asks_cut(vm, word_by(f->stack[f->sp - 1]));
        return;
    }
    if (f->state == FIBER_PARKED) {
        if (!fiber_wait_close(vm, val_ptr(f->wait))) return;   /* (another's to wake) */
        f->wait = mk_unit();
    } else if (f->state != FIBER_ASKS && f->state != FIBER_WAITS) return;
    if (cycle_marks(vm)) gc_fiber_shade(vm, f);
    if (f->state == FIBER_WAITS) waits_no_more(vm, f);
    if (f->timed) time_over(vm, f);
    f->again = AGAIN_CUT;
    ready(vm, f);
}
void fiber_interrupt_given(VM *vm) {
    int why = sys_errno();   /* (the running fiber's, which a poll keeps: what is taken back below is another's) */
    int among = worlds(vm);
    if (among) world_take(vm);
    if (!among || vm_asked(vm->shared->workers) & 1) {   /* (another worker may have found it meanwhile) */
        vm_interrupt_bits(vm->shared->workers, 1, 0);
        if (vm->shared->sched.catches) fiber_cut(vm, vm->shared->sched.catches, PENDING_USER);
    }
    if (among) world_give(vm);
    sys_set_errno(why);
}
/* whether one is to be raised in the running fiber in place of the wait that
   it comes to */
static inline int cut_first(const VM *vm) {
    return (fiber_pending(vm->fiber) & PENDING_INTERRUPT) && !vm->fiber->interrupt_mask;
}
const volatile int *fiber_rests(VM *vm, int begins) {
#if defined(__GNUC__)
    if (!vm->own) return vm->fiber->interrupt_mask ? NULL : &vm->interrupt;
    __atomic_store_n(&vm->own->rests, begins ? 2 : 0, __ATOMIC_SEQ_CST);
    if (begins && (cut_first(vm) || vm_interrupted(vm))) __atomic_store_n(&vm->own->rests, 3, __ATOMIC_SEQ_CST);
    return &vm->own->rests;
#else
    (void)vm; (void)begins;
    return NULL;
#endif
}
/* The fiber that the user's interrupt was for has ended: the next ends the
   program, as before one asked for it, and so does one that came and that it
   left waiting */
static void catches_no_more(VM *vm) {
    Fibers *s = &vm->shared->sched;
    int left = fiber_pending(s->catches) & PENDING_USER;
    VM *first = vm->shared->workers;
    fiber_tells(&s->catches, NULL);
    sys_interrupt_leave(&first->interrupt);
    if (!left && !(vm_asked(first) & 1)) return;
    vm_interrupt_bits(first, 1, 0);
    sys_interrupt_rings();
}
/* The alarm that a fiber set (fiber_alarm) interrupts it; where the program
   catches no interrupt, or the fiber has ended, it is the system's alarm,
   which ends the program unless that was started to ignore it */
static void alarm_rings(VM *vm) {
    Fibers *s = &vm->shared->sched;
    Fiber *f = s->alarm_of;
    time_free(vm, s->alarm);
    s->alarm = NULL;
    fiber_tells(&s->alarm_of, NULL);
    FIBER_COUNT(vm, nwaiting, -1);
    if (f && s->catches) fiber_cut(vm, f, PENDING_POLLS); else sys_alarm_rings();
}

/* what is over in the context: its fibers ready, in the order it ended */
static void time_comes(VM *vm, Fiber *f);
static size_t heard(VM *vm, Io *io) {
    Fibers *s = &vm->shared->sched;
    size_t n = 0;
    for (Timer *t; (t = io_due(io)); n++) {
        FiberTime *due = (FiberTime *)(void *)t;
        if (due == s->alarm) { alarm_rings(vm); continue; }
        Fiber *f = due->fiber;
        if (due->parks) { time_comes(vm, f); continue; }
        if (f->state == FIBER_PARKED) {
            if (!fiber_wait_close(vm, val_ptr(f->wait))) continue;   /* (another's to wake) */
            f->wait = mk_unit();
            until_over(vm, f, 0);
            continue;
        }
        time_over(vm, f);
        if (f->again) f->stack[f->sp++] = by_word(NULL);   /* (a sleep's is 0) */
        ready(vm, f);
    }
    for (IoOp *op; (op = io_take(io)); n++) {
        EVENT(vm, EV_COMPLETES, (uint64_t)op->kind, 0);
        if (op->who & 2) {
            IoOp *g = (IoOp *)(uintptr_t)(op->who - 2);
            group_heard(vm, g, op);
            if (--group_of(g)->left > 0) continue;
            op = g;
        }
        FIBER_COUNT(vm, nwaiting, -1);
        if (op->who & 1) file_heard(vm, (OpenFile *)(uintptr_t)(op->who - 1), op);
        else ready(vm, (Fiber *)(uintptr_t)op->who);
    }
    return n;
}
static void hear(VM *vm) {
    if (!worlds(vm)) { (void)heard(vm, vm->io); return; }
    if (world_watches(vm)) world_watched(vm);
    if (hears_none(vm)) return;
    world_take(vm);
    theirs_done(vm, vm);
    vm->own->hearing = 1;
    (void)heard(vm, vm->io);
    vm->own->hearing = 0;
    world_heard(vm);
    world_give(vm);
}
size_t fiber_hears_for(VM *vm, VM *k, int64_t *comes) {
    size_t n = 0;
    int was = vm->own->hearing;
    vm->own->hearing = 1;
    do {   /* (what is heard may give up more of the same: the others of a group, a time that is none any more) */
        theirs_done(vm, k);
        *comes = io_look_for(k->io);
        n += heard(vm, k->io);
    } while (k->own->ncut || k->own->dead);
    vm->own->hearing = was;
    return n;
}
void fiber_hears(VM *vm) {
    if (worlds(vm)) {
        /* what it waits for may come to another's context, whose owner tells */
        World *w = vm->own->world;
        vm->own->hears = 1;
        w->hears++;
        fiber_serves(vm);
        vm->own->hears = 0;
        w->hears--;
        return;
    }
    (void)io_wait(vm->io, TIME_NEVER);
    hear(vm);
}
void fiber_serves(VM *vm) {
    Io *io = fiber_io(vm);
    world_to_context(vm);
    (void)io_wait(io, TIME_NEVER);
    world_from_context(vm);
    hear(vm);
}
void fiber_hears_over(VM *vm) { while (vm->io && io_wait(vm->io, 0) & IO_OVER) hear(vm); }
/* the interrupt's bits, read after what the worker wrote before: the handler
   sets its bit and then reads vm->io (vm_io) */
static inline int interrupts(const VM *vm) {
#if defined(__GNUC__)
    return __atomic_load_n(&vm->interrupt, __ATOMIC_SEQ_CST);
#else
    return vm_asked(vm);
#endif
}
/* whether the user's interrupt would end what the fiber waits for that asked
   for it: a program at a prompt, say, whose evaluation waits for ever, is
   the user's to stop and no deadlock */
static inline int user_may_wake(const Fibers *s) {
#if defined(__GNUC__)
    return s->catches && !__atomic_load_n(&s->catches->interrupt_mask, __ATOMIC_RELAXED);
#else
    return s->catches && !s->catches->interrupt_mask;
#endif
}
static inline int nothing_comes(const VM *vm) {
    const Fibers *s = &vm->shared->sched;
    return !(vm->own ? fibers_counted(vm).nwaiting : s->n.nwaiting) && !user_may_wake(s);
}
/* ---- how a worker of several sleeps, and is woken (scheduler.h, SchedCalls) */
static void one_more(void *n, SchedTask *t) { (void)t; ++*(size_t *)n; }
/* the fibers that are ready, while the world is stopped */
static size_t ready_among_all(const VM *vm) {
    size_t n = 0;
    sched_each(vm->shared->world->queues, one_more, &n);
    fiber_bound_each(vm, one_more, &n);
    return n;
}
/* No fiber will ever run again: none does, none is ready, and nothing is to
   come from outside. What is asked of the others is so of them all at once
   while they stand still alone: before, a worker may have heard the last thing
   that was to come, and not have made its fiber ready yet. but: none but the
   running one, which waits in place for another. (The user's interrupt might
   end that one's wait, and gives nobody a value) */
static int all_over(VM *vm, int but) {
    world_stopped(vm);
    int over = (but ? !fibers_counted(vm).nwaiting : nothing_comes(vm)) && !ready_among_all(vm);
    FOR_WORKERS(vm, k) if (!(but && k == vm) && world_works(k)) over = 0;
    world_go(vm);
    return over;
}
/* Before a worker sleeps for want of work it marks what a cycle of the
   low-pause collector has left to mark (gc/beside.c), in parts so short that
   whoever wakes it meanwhile, for whom it sleeps already, waits no longer than
   for a thread that has to be woken. 1: something has come, or the time to
   which it was to sleep */
#define MARKS_AT_ONCE ((size_t)64 << 10)
static int marks_first(VM *vm, int64_t until) {
    while (vm->gc.marking) {
        if (vm_asked(vm) & INTERRUPT_STOP) world_safepoint(vm);   /* (so it may have been since it slept) */
        if (!cycle_beside(vm, MARKS_AT_ONCE, MARKS_AT_ONCE) && !(vm_asked(vm) & INTERRUPT_STOP)) return 0;
        if (io_wait(vm->io, 0) != IO_ELAPSED || io_now(vm->io) >= until) return 1;
    }
    return 0;
}
/* The worker has nothing to run until its context has something for it. alone:
   none of the scheduler's has. Where one runs a fiber still, or is about to,
   it sleeps all the same: that one asks this again as it goes to sleep, and a
   worker of one fiber's own asks it too, for the scheduler does not count
   that one (next_lone) */
static void rests(VM *vm, int64_t until, int alone) {
    if (alone) {
        world_take(vm);   /* (whom the user's interrupt is for, and whether that one masks it: it does not end meanwhile) */
        int nothing = nothing_comes(vm);
        world_give(vm);
        if (nothing && all_over(vm, 0)) deadlock(vm);
    }
    for (int marks = 1; marks;) {
        if (!vm->own->lone && marks_first(vm, until)) return;
        EVENT(vm, EV_SLEEPS, 0, 0);
        marks = world_rests(vm, until);
        EVENT(vm, EV_WAKES, 0, 0);
    }
}
static void sleeps(void *world, int me, int64_t until, int alone) {
    VM *vm = ((World *)world)->by_number[me];
    world_nobody(vm);   /* (the stack that the VM still has may be another's by the time it wakes) */
    rests(vm, until, alone);
}
static void wakes(void *world, int from, int to) {
    VM *const *by = ((World *)world)->by_number;
    io_wake(by[to]->io, from < 0 ? NULL : by[from]->io);   /* (from: -1, a worker that the scheduler does not know) */
}
static void stole(void *world, int me, int of_whom, SchedTask *t) {
    VM *vm = ((World *)world)->by_number[me];
    EVENT(vm, EV_STEALS, fiber_of(t)->serial, (uint64_t)of_whom);
}
const SchedCalls fiber_calls = {sleeps, wakes, stole};
static inline void turn(VM *vm);
/* a worker of one fiber's own is to run it, or has none to run */
static void lone_wakes(VM *vm, int awake) {
#if defined(__GNUC__)
    Fibers *s = &vm->shared->sched;
    if (vm->own->awake == awake) return;
    vm->own->awake = awake;
    __atomic_fetch_add(&vm->own->world->awake, awake ? 1 : -1, __ATOMIC_SEQ_CST);
    Monitor *m = fiber_monitor(s);
    if (awake && m) fiber_monitor_looks(m);
#else
    (void)vm; (void)awake;
#endif
}
/* The same of a worker that is there for one fiber: that one, once it is
   ready again, or the end of the worker. It says that it runs nothing before
   it asks whether the scheduler's sleep, and those are counted as asleep
   before they ask whether it runs anything (all_over): so the last of all to
   sleep finds that they all do. And while it runs one the monitor does not
   rest: it may stay in C for long */
static Fiber *next_lone(VM *vm) {
    Fibers *s = &vm->shared->sched;
    Worker *own = vm->own;
    world_nobody(vm);
    lone_wakes(vm, 0);
    (void)fiber_io(vm);
    Fiber *f;
    for (; !(f = next_bound(own)); hear(vm)) {
#if defined(__GNUC__)
        if (__atomic_load_n(&own->ends, __ATOMIC_SEQ_CST)) {
            world_take(vm);
            theirs_done(vm, vm);
            /* (what a file or the program's alarm has in this context comes first) */
            if (!io_in_flight(vm->io) && !io_has(vm->io) && !(s->alarm && s->alarm->of == vm)) world_over(vm);
            world_give(vm);
        }
#endif
        rests(vm, TIME_NEVER, sched_asleep(own->world->queues));
    }
    lone_wakes(vm, 1);
    return f;
}
/* The next fiber of one of several workers, whose own waits, or has ended.
   It is let go of here and nowhere before, so that who wakes it meanwhile puts
   it in no queue. From there on the stack that the VM still has may be another
   worker's: it has nobody's before it comes to where the world may be stopped,
   which every look at what is asked or heard of is */
#if defined(__GNUC__)
__attribute__((noinline))
#endif
static Fiber *next_among(VM *vm) {
    Fibers *s = &vm->shared->sched;
    Worker *own = vm->own;
    Sched *q = own->world->queues;
    Fiber *me = vm->fiber;
    int bound = me->bound;
    if (me != &own->nobody) {
        world_runs(vm, &own->nobody);
        if (!bound) sched_leaves(q, own->number, &me->task);
    }
    if (own->lone) return next_lone(vm);
    if (!vm->io) { world_nobody(vm); (void)fiber_io(vm); }   /* (in which it is woken: there before it is told to sleep) */
    if (vm->turns <= 1) world_nobody(vm);
    turn(vm);
    for (;;) {
        if (interrupts(vm->shared->workers) & 1) { world_nobody(vm); fiber_interrupt_given(vm); }
        SchedTask *t = NULL;
        if (has_bound(own)) {
            Fiber *f = NULL;
            if (!bound || !(t = sched_other(q, own->number, 0))) f = next_bound(own);
            if (f) { sched_aside(q, own->number); return f; }
        }
        bound = 0;
        if (!t) t = sched_next(q, own->number, TIME_NEVER);   /* (NULL too where one that is bound was made ready: sched_tell) */
        Monitor *m = fiber_monitor(s);
        if (m) fiber_monitor_looks(m);
        if (t) return fiber_of(t);
        world_nobody(vm);
        hear(vm);
    }
}
/* The same for a fiber that has parked, of which nothing is left to put away.
   Mostly the next is the one it woke, in the worker's own slot. That is asked
   first, but where the context has its turn, at which an interrupt is looked
   for too, or one is ready that is bound. (The monitor is for a worker to look
   at that may have slept.) */
static ALWAYS Fiber *next_at_once(VM *vm, Worker *own) {
    if (vm->turns > 1 && !has_bound(own)) {
        SchedTask *t = sched_slot(own->world->queues, own->number);
        if (t) { vm->turns--; return fiber_of(t); }
    }
    return next_among(vm);
}
/* the next fiber to run: the first that is ready or, where none is, that
   what the program waits for from outside makes so */
#if defined(__GNUC__)
__attribute__((noinline))
#endif
static Fiber *idle(VM *vm) {
    Fibers *s = &vm->shared->sched;
    for (Fiber *f;;) {
        /* nobody runs to find the user's interrupt at a poll. Asked before
           the sleep: one that came after the last poll has found no context
           to wake, or `look` has taken that it was woken. One that comes
           after the question finds the context, and ends the sleep */
        if (interrupts(vm) & 1) fiber_interrupt_given(vm);
        if ((f = next_ready(s))) return f;
        if (nothing_comes(vm)) deadlock(vm);
        if (!vm->io) { (void)fiber_io(vm); continue; }   /* (one that came before found nothing to wake) */
        Monitor *m = fiber_monitor(s);
        if (m) fiber_monitor_asleep(m);
        EVENT(vm, EV_SLEEPS, 0, 0);
        (void)io_wait(vm->io, TIME_NEVER);
        EVENT(vm, EV_WAKES, 0, 0);
        if (m) fiber_monitor_awake(m);
        hear(vm);
    }
}
/* while fibers are always ready: what is over outside is heard of too */
#if defined(__GNUC__)
__attribute__((noinline, cold))
#endif
static void look(VM *vm) {
    Fibers *s = &vm->shared->sched;
    int waits = worlds(vm) || s->n.nwaiting;   /* (a worker of several: others ask of its context, io_asks) */
    vm->turns = waits ? FIBER_LOOK : INT64_MAX;
    if (worlds(vm) && world_watches(vm)) world_watched(vm);
    if (!vm->io || !waits) return;
    (void)io_wait(vm->io, 0);
    hear(vm);
}
static inline void turn(VM *vm) { if (--vm->turns <= 0) look(vm); }
/* the fiber to run after the running one, whose context is saved, or which
   is over */
static inline Fiber *next_fiber(VM *vm) {
    left(vm, vm->fiber);
    if (worlds(vm)) return next_among(vm);
    turn(vm);
    Fiber *f = next_ready(&vm->shared->sched);
    return f ? f : idle(vm);
}
void fiber_worker(VM *vm) { (void)fiber_run(vm, next_fiber(vm)); }

/* f has raised as it came back: compiled code goes on with it at the handler
   that vm_raise popped, whose entry is still there, and not where it left --
   native code's handlers have no other place than that */
static inline void raised_at(VM *vm, Fiber *f) { f->at = vm->handlers[vm->hp].native; }
/* The running fiber has come back to a wait that is over (Fiber.again): the
   interrupt that cut it raised, or the primitive that it waits in called
   again, on the arguments it left on its stack, with the operation it waited
   for (fiber_answer). Where that has to wait once more, another fiber runs,
   and it is that one's turn here: a loop, since any number may do so in
   turn. PRIM_SWITCHED: the VM is where the fiber that runs goes on */
static void waited(VM *vm, Fiber *f, unsigned again);
static int comes_back_locked(VM *vm);
#if defined(__GNUC__)
__attribute__((noinline))
#endif
static int comes_back(VM *vm) {
    Fiber *f = vm->fiber;
    if (!worlds(vm)) return comes_back_locked(vm);
    if (f->again & AGAIN_WAIT) { waited(vm, f, f->again); return PRIM_SWITCHED; }
    /* The primitive is called with the scheduler's lock, as at first. It is
       taken before anything of the wait is, since that is a place where the
       world may be stopped, and the word on the fiber's stack is looked for
       there; and it is kept until the worker has let go of the fiber, should
       that wait once more: who then ends its wait changes its stack */
    world_take(vm);
    int r = comes_back_locked(vm);
    world_give(vm);
    return r;
}
static int comes_back_locked(VM *vm) {
    for (;;) {
        Fiber *f = vm->fiber;
        unsigned again = f->again;
        if (again & AGAIN_WAIT) { waited(vm, f, again); return PRIM_SWITCHED; }
        int prim = (int)(again & AGAIN_PRIM);
        IoOp *op = NULL;
        comes_to(f, 0);
        if (prim) {
            op = word_by(vm->stack[--vm->sp]);
            /* the operation came first, or some of it did: the interrupt
               is pending still (fiber_cut) */
            if (again & AGAIN_CUT && op && (op->ended != IO_CANCELLED || op->moved || op->how & IO_REST)) again &= ~(unsigned)AGAIN_CUT;
        }
        if (again & AGAIN_ERRNO) sys_set_errno(f->kept_errno);
        if (again & AGAIN_POLL) {
            uint32_t len = (uint32_t)val_imm(vm->stack[--vm->sp]);
            if (again & AGAIN_CUT) vm->pc += len;   /* (raised as a poll raises it, though the instruction is not begun again) */
        }
        if (again & AGAIN_CUT) {
            if (op && op->drop) op->drop(op->result, op->data, op->room);   /* (a call that was never made) */
            fiber_op_free(vm, op);
            vm_interrupt(vm);
            raised_at(vm, f);
            return PRIM_SWITCHED;
        }
        if (!prim) {
            /* Native code goes on past the poll that it left at, where the
               other engines begin that instruction again and so come to the
               poll again: what waits for the fiber by now is raised here */
            if (again & AGAIN_ERRNO && f->at && vm_interrupted(vm)) {
                vm_interrupt(vm);
                raised_at(vm, f);
            }
            return PRIM_SWITCHED;
        }
        vm->answer = op;
        vm->coming = 1;
        vm->landing = f->at;   /* (should it wait once more) */
        vm->landing_pc = vm->pc;
        int r = prim_table[prim - 1](vm);
        vm->landing = NULL;
        vm->coming = 0;
        if (r == 1) raised_at(vm, vm->fiber);   /* (f is no more in the child of a fork) */
        if (r != PRIM_WAITS) return PRIM_SWITCHED;
        fiber_on(vm, next_fiber(vm));
        if (!vm->fiber->again) return PRIM_SWITCHED;
    }
}

IoOp *fiber_op(VM *vm, int kind, int64_t room) {
    IoOp *op = io_op(fiber_io(vm), kind, room);
    if (!op) vm_no_memory(vm, "operations that wait");
    return op;
}
static void fiber_let_go(VM *vm, IoOp *op) { vm_let_go(vm, op->pin); op->pin = 0; }
void fiber_op_free(VM *vm, IoOp *op) {
    if (op) fiber_let_go(vm, op);
    io_op_keep(vm->io, op);
}
IoOp *fiber_answer(VM *vm) {
    IoOp *op = vm->answer;
    vm->answer = NULL;
    return op;
}
/* the running fiber, whose context is saved, waits in prim */
static int gives_way(VM *vm) {
    return vm->coming ? PRIM_WAITS : fiber_run(vm, next_fiber(vm));
}
int fiber_waits(VM *vm, int prim, IoOp *op) {
    Fiber *me = vm->fiber;
    if (cut_first(vm)) {
        op->result = -ECANCELED;           /* (nothing was asked, so its drop has nothing to undo) */
        if (op->how & IO_REST) return 0;   /* (some has gone, as the caller says; it is pending still) */
        if (op->drop) op->drop(op->result, op->data, op->room);
        fiber_op_free(vm, op);
        return vm_interrupt(vm);
    }
    op->who = (uint64_t)(uintptr_t)me;
    vm_push(vm, by_word(op));
    fiber_leaves(vm, me);
    comes_to(me, (unsigned)prim + 1);
    goes(me, FIBER_ASKS);
    one_waits(vm);
    if (!submits(vm, op)) return gives_way(vm);
    FIBER_COUNT(vm, nwaiting, -1);
    goes(me, FIBER_RUNS);
    comes_to(me, 0);
    vm->sp--;
    return 0;
}
int fiber_waits_any(VM *vm, int prim, const int *h, const int *events, int n, int64_t deadline) {
    Fiber *me = vm->fiber;
    if (cut_first(vm)) return vm_interrupt(vm);
    IoOp *g = fiber_op(vm, IO_POLL, (int64_t)(sizeof(Group) + (size_t)n * sizeof(IoOp *)));
    Group *q = group_of(g);
    g->how = IO_GROUP;
    g->deadline = deadline;
    g->who = (uint64_t)(uintptr_t)me;
    memset(q, 0, (size_t)g->room);
    vm_push(vm, by_word(g));
    fiber_leaves(vm, me);
    comes_to(me, (unsigned)prim + 1);
    goes(me, FIBER_ASKS);
    one_waits(vm);
    while (q->n < n && !q->over) {
        if (!events[q->n]) { q->n++; continue; }
        IoOp *op = fiber_op(vm, IO_POLL, 0);
        op->h = h[q->n];
        op->events = events[q->n];
        op->mode = q->n;
        op->how = IO_TRIED;
        op->who = (uint64_t)(uintptr_t)g | 2;
        if (q->left == 0) op->deadline = deadline;   /* (that of all) */
        q->of[q->n++] = op;
        if (!submits(vm, op)) { q->left++; continue; }
        group_heard(vm, g, op);
    }
    if (q->left) return gives_way(vm);
    FIBER_COUNT(vm, nwaiting, -1);
    goes(me, FIBER_RUNS);
    comes_to(me, 0);
    vm->sp--;
    io_op_free(g);
    return 0;
}
int fiber_fetches(VM *vm) { return !vm->shared->sliced && io_fetches(fiber_io(vm)); }
IoOp *fiber_fetch(VM *vm, int fd, int64_t at, int64_t n) {
    IoOp *op = fiber_op(vm, IO_READ, n < FETCH_MOST ? n : FETCH_MOST);
    op->h = fd;
    op->offset = at;
    op->how = IO_OR_READY;   /* (what is there is still to be read: io_gone) */
    return op;
}
/* `who` of a fiber's operation is the fiber; of a file's the file, its low
   bit set */
int fiber_file_submits(VM *vm, OpenFile *f, IoOp *op) {
    op->who = (uint64_t)(uintptr_t)f | 1;
    one_waits(vm);
    if (!submits(vm, op)) return 0;
    FIBER_COUNT(vm, nwaiting, -1);
    return 1;
}
/* the running fiber the last in l, to do `again` as it comes back */
static void lines_up(VM *vm, FiberLine *l, uint64_t mark, int again) {
    Fiber *me = vm->fiber;
    vm_push(vm, mk_imm((int64_t)mark));
    vm_push(vm, by_word(l));
    fiber_leaves(vm, me);
    comes_to(me, (unsigned)again);
    goes(me, FIBER_ASKS);
    me->lined = 1;
    FIBER_COUNT(vm, nlined, 1);
    me->queue = NULL;
    if (l->last) l->last->queue = me; else l->first = me;
    l->last = me;
}
int fiber_waits_in(VM *vm, int prim, FiberLine *l, uint64_t mark) {
    if (cut_first(vm)) {
        /* a line that was made for it alone is as line_cut leaves one */
        if (!l->first && l->op) op_cut(vm, l->op);
        if (!l->first && l->lock) lock_unlined(vm, l);
        return vm_interrupt(vm);
    }
    lines_up(vm, l, mark, prim + 1);
    return gives_way(vm);
}
/* the first of all fibers, before which another worker may put one (fiber_new) */
static inline Fiber *all_of(const VM *vm) {
#if defined(__GNUC__)
    return __atomic_load_n(&vm->shared->fibers, __ATOMIC_ACQUIRE);
#else
    return vm->shared->fibers;
#endif
}
void fiber_asks_again(VM *vm, int prim, size_t k, Value of, Value now) {
    Fibers *s = &vm->shared->sched;
    if (!s->pollers) return;
    world_stopped(vm);   /* (another worker's fiber may have been about to, and may be past it by now) */
    for (Fiber *f = s->n.nwaiting || s->nready || worlds(vm) ? all_of(vm) : NULL; f; f = f->next) {
        /* (one that waits in prim or is about to call it again: no other has it there, the running one neither) */
        if (again_of(f) != (unsigned)prim + 1 || f->stack[f->sp - 2 - k] != of) continue;
        f->stack[f->sp - 2 - k] = now;
        if (state_of(f) != FIBER_ASKS) continue;   /* (it was about to) */
        if (!f->timed) { asks_cut(vm, word_by(f->stack[f->sp - 1])); continue; }
        time_over(vm, f);
        f->stack[f->sp++] = by_word(NULL);
        ready(vm, f);
    }
    world_go(vm);
}
int fiber_waits_for(VM *vm, int prim, int64_t ns) {
    if (cut_first(vm)) return vm_interrupt(vm);
    waits_for_time(vm, FIBER_ASKS, sys_clock_ns() + ns);
    comes_to(vm->fiber, (unsigned)prim + 1);
    return gives_way(vm);
}

/* a primitive's result, for its RESULT, in place of its n arguments */
static inline int answer(VM *vm, size_t n, Value v) {
    vm->stack[vm->sp - n] = v;
    vm->sp -= n - 1;
    return 0;
}
/* the exception a primitive was given last, for what it refuses, raised in
   place of its n arguments */
static int refuse(VM *vm, size_t n) {
    Value e = vm->stack[vm->sp - 1];
    vm->sp -= n;
    return vm_raise(vm, e);
}
/* the same of a primitive that was given a tuple of them last: the ith */
static int refuse_as(VM *vm, size_t n, uint32_t i) {
    Value es = vm->stack[vm->sp - 1];
    if (!val_is_ptr(es) || obj_kind(val_ptr(es)) != K_TUPLE || obj_length(val_ptr(es)) <= i) vm_fatal(vm, "expected exceptions");
    vm->stack[vm->sp - 1] = obj_field(val_ptr(es), i);
    return refuse(vm, n);
}

/* ---- a fiber's life ---- */
/* the first use of a fiber primitive that names a fiber: from here on the
   collector asks after fibers */
static void fibers_begin(VM *vm) {
    Fibers *s = &vm->shared->sched;
    s->used = 1;
    s->bytes_due = FIBER_BYTES_LEAST;
}
/* the running fiber's object, which the first fiber has from when it asks */
static Obj *fiber_object(VM *vm, Fiber *f) {
    if (!val_is_ptr(f->object)) {
        if (!vm->shared->sched.used) fibers_begin(vm);
        Obj *o = vm_alloc_fields(vm, K_THUNK, THUNK_FIBER, 1);
        obj_fill_field(o, 0, fiber_word(vm, f));
        f->object = mk_ptr(o);
    }
    return val_ptr(f->object);
}

/* The structs that a worker of several has for its own next spawns: so many
   at a time from those that all have, and so many back where more end here
   than begin */
#define IDLE_MOVED 32
static void idle_drawn(VM *vm) {
    Fibers *s = &vm->shared->sched;
    Worker *own = vm->own;
    sys_lock_take(own->world->lists);
    for (Fiber *f; own->nidle < IDLE_MOVED && (f = s->idle); own->nidle++) {
        s->idle = f->queue;
        s->nidle--;
        f->queue = own->idle;
        own->idle = f;
    }
    sys_lock_give(own->world->lists);
}
static void idle_kept(VM *vm, Fiber *f) {
    Fibers *s = &vm->shared->sched;
    Worker *own = vm->own;
    if (!own) {
        f->queue = s->idle;
        s->idle = f;
        s->nidle++;
        return;
    }
    f->queue = own->idle;
    own->idle = f;
    if (++own->nidle < 2 * IDLE_MOVED) return;
    sys_lock_take(own->world->lists);
    for (; own->nidle > IDLE_MOVED; own->nidle--) {
        f = own->idle;
        own->idle = f->queue;
        f->queue = s->idle;
        s->idle = f;
        s->nidle++;
    }
    sys_lock_give(own->world->lists);
}
/* A fiber's serial. A worker of several takes so many at a time */
#define SERIALS 64
static uint64_t serial_new(VM *vm) {
    Fibers *s = &vm->shared->sched;
    Worker *own = vm->own;
    if (!own) return ++s->serials;
#if defined(__GNUC__)
    if (own->serial == own->serials_end) {
        own->serial = __atomic_fetch_add(&s->serials, SERIALS, __ATOMIC_RELAXED);
        own->serials_end = own->serial + SERIALS;
    }
#endif
    return ++own->serial;
}

/* A struct with a stack for a new fiber: an ended one's, or made. Fibers'
   memory is C's, so the heap does not fill as they are made: where they
   hold twice what those held that the last full collection left (and
   FIBER_BYTES_LEAST), one is made, which frees those that nothing can
   wake (D13), or a cycle, which does as well (cycle_for_fibers). The arguments of fiber_spawn are on the stack. */
static Fiber *fiber_new(VM *vm, size_t need) {
    Fibers *s = &vm->shared->sched;
    Worker *own = vm->own;
    Fiber **idle_ = own ? &own->idle : &s->idle, *f;
    if (own && !*idle_) idle_drawn(vm);
    if (!*idle_ && fibers_held(s) >= s->bytes_due) {
        cycle_for_fibers(vm);
        if (own) idle_drawn(vm);
    }
    if ((f = *idle_)) {
        *idle_ = f->queue;
        --*(own ? &own->nidle : &s->nidle);
        f->task = (SchedTask){NULL, 0};
        goes(f, FIBER_MADE);
    } else {
        f = calloc(1, sizeof *f);
        if (!f) vm_no_memory(vm, "fibers");
        f->state = FIBER_MADE;
#if defined(__GNUC__)
        if (own) {
            sys_lock_take(own->world->lists);
            f->next = vm->shared->fibers;
            __atomic_store_n(&vm->shared->fibers, f, __ATOMIC_RELEASE);
            sys_lock_give(own->world->lists);
        } else
#endif
        {
            f->next = vm->shared->fibers;
            vm->shared->fibers = f;
        }
        fibers_bytes(vm, sizeof *f);
    }
    if (f->stack_cap < need) {
        Value *v = realloc(f->stack, need * sizeof *v);
        if (!v) vm_no_memory(vm, "fibers");
        fibers_bytes(vm, (need - f->stack_cap) * sizeof *v);
        f->stack = v;
        f->stack_cap = (uint32_t)need;
    }
    return f;
}

void fiber_dropped(VM *vm, Fiber *f) {
    if (f->raw) fibers_bytes(vm, 0 - (f->stack_cap * sizeof *f->raw));
    if (f->stack_cap > FIBER_STACK_KEPT) {
        fibers_bytes(vm, 0 - (f->stack_cap * sizeof *f->stack));
        free(f->stack);
        f->stack = NULL;
        f->stack_cap = 0;
    }
    if (f->handlers_cap > FIBER_HANDLERS_KEPT) {
        fibers_bytes(vm, 0 - (f->handlers_cap * sizeof *f->handlers));
        free(f->handlers);
        f->handlers = NULL;
        f->handlers_cap = 0;
    }
    free(f->raw);
    f->raw = NULL;
    if (f->seen) { gc_seen_free(f->seen); free(f->seen); f->seen = NULL; }
    f->sp = f->stack_clean = f->fp = f->fp_low = f->hp = f->barrier_at = 0;
    f->raise_mark = 0;
    f->frames_active = 0;
    f->interrupt_mask = f->io_errno = 0;
    PARKING_STORE(&f->pending, 0, RELAXED);   /* (the worker that parked the fiber whose place it was may read it still) */
    f->stack_lent = f->permit = f->timed = f->lined = f->awaited = f->goes_under = 0;
    if (f->bound) bound_over(vm, f);
    comes_to(f, 0);   /* (fiber_asks_again looks at every fiber) */
    f->object = f->local = f->value = f->wait = mk_unit();
    f->state = FIBER_ENDED;
    FIBER_COUNT(vm, live, -1);
}

/* no worker has anything of the fibers' for itself any more, there being none
   but one: what they counted is the program's */
static void gathered(VM *vm) {
    Fibers *s = &vm->shared->sched;
    s->n = fibers_counted(vm);
    s->idle = NULL;
    s->nidle = s->touched.n = s->reached.n = vm->gc.ngray_fibers = 0;
    if (!vm->own) return;
    FOR_WORKERS(vm, k) {
        Worker *own = k->own;
        own->n = (FiberCounts){0};
        own->idle = NULL;
        own->nidle = own->touched.n = own->named.n = 0;
        own->serial = own->serials_end = 0;
    }
}
static void times_freed(FiberTime **all) {
    for (FiberTime *t = *all, *more; t; t = more) { more = t->next; free(t); }
    *all = NULL;
}
static void list_freed(FiberList *l) {
    free(l->of);
    *l = (FiberList){0};
}
void fibers_release(VM *vm) {
    Fibers *s = &vm->shared->sched;
    for (Fiber *f = vm->shared->fibers, *n; f; f = n) {
        n = f->next;
        if (f->timed) time_free(vm, word_by(f->stack[f->sp - 1]));   /* (which the end came before) */
        if (f->seen && f != s->first) { gc_seen_free(f->seen); free(f->seen); f->seen = NULL; }
        if (f != vm->fiber) { free(f->stack); free(f->handlers); free(f->raw); f->stack = NULL; f->handlers = NULL; f->raw = NULL; }
        if (f != s->first) free(f);
    }
    vm->shared->fibers = s->first;
    s->first->next = NULL;
    gathered(vm);
    times_freed(&s->times);
    list_freed(&s->touched);
    list_freed(&s->reached);
    if (vm->own) FOR_WORKERS(vm, k) { times_freed(&k->own->times); list_freed(&k->own->touched); }
    s->head = s->tail = NULL;
    s->nready = 0;
    world_runs(vm, s->first);
    vm->seen = &vm->shared->first_seen;   /* (heap_chunks_release frees what it holds) */
}

/* ---- suspensions (docs/ir.md, Suspensions; the roadmap's M10, D41 A, D42 a) ----

   A suspension under evaluation is its evaluator's: BLACKHOLE leaves the
   fiber's name in field 0 (value.h, thunk_owned), from the program's first
   spawn on (THUNKS_OWNED; before it there was one fiber, whose suspensions
   own_thunks gives it), or, of several workers, from its beginning. A force of it by its owner is a loop, as in a
   program of one fiber. By another it is a wait: the forcing fiber leaves
   the worker, and goes on at the RESULT after its ENTER with the value that
   the owner's UPDATE puts there. But where the owner itself waits for a
   suspension of the forcing fiber's, or for one whose owner does, and so on,
   that value could never come, whatever else runs: it is a loop of several
   fibers' (circle), and raises as one fiber's does, in the fiber whose
   force closes it, before it waits. Where a raise takes the owner out of the
   suspension's code, nobody evaluates it any more and nothing will update
   it: those that wait begin their ENTER again, which raises Loop in each,
   as it does in every fiber that forces it later (rule (a)).

   No comparison and swap, and no second look: on one worker a fiber gives
   way only where it leaves the VM, and no code does between its entry and
   its BLACKHOLE (RegVerify, lib/compiler/backend/regverify.sml), so that the
   claim is one step to every other fiber.

   Lazy ML's suspensions do not go under evaluation: their fiber runs one
   again where it forces it from inside (D57), and so does the fiber whose
   force closes a circle. Each that a fiber's frames
   run as it leaves the worker is held (THUNK_HELD), and another fiber that
   forces it waits as above; but where the owner left by a raise, whoever
   comes first runs it again, as a later force does in a program of one
   fiber. Whose it is, only a fiber that finds one held asks, of every
   stack. It names no evaluator, so where that one is parked for good and
   nothing holds it, a force before the next full collection waits, to the
   deadlock's message where no other fiber runs, and one after it, which has
   freed the evaluator, runs the code again.

   Nothing here keeps a fiber alive but the suspension: where a collection
   reaches it, it reaches its evaluator and those that wait
   (gc/fibers.c), so that a name in field 0 is of a fiber that is there.

   ---- Suspensions among several workers (the roadmap's M17) ----

   The same, but that a step of one worker is no longer one to the others.
   The rules, each of which the model has (tests/concurrency/models,
   Claim.tla); the states are value.h's.

   Whose it is: ENTER claims, by a compare-and-swap that puts THUNK_HELD
   beside the state of one that is free (obj_claim), after all that may have
   the instruction begin again. Who fails begins it again, and finds it held,
   which is no wait: the code of who has it reads what it captured, for a few
   instructions, and says BLACKHOLE, which leaves the fiber's name in field 0
   and then the state, held no more, so that whoever finds it under evaluation
   finds the name.

   Whoever waits has the scheduler's lock, and writes THUNK_WAITED beside the
   state before he looks at anything else of it, then has every other thread
   do a fence (world_fence), and then looks at the state again. UPDATE, and a
   raise that leaves the code, write THUNK_UPDATED for the state and then look
   for THUNK_WAITED (obj_settles). One of the two sees what the other wrote:
   either the waiter finds the suspension under evaluation no more, and begins
   his ENTER again; or its evaluator, that somebody may wait, and does the
   rest with the lock. So an evaluation that nobody waits for takes no lock and
   no locked instruction but its claim's; one that is waited for is changed by
   nobody who has not the lock, field 0 with it: the chain of the waiters, the
   test for a circle and the interrupts are one worker's (above).

   UPDATE writes the value, then the kind, and only then wakes, so that a force
   that finds the indirection finds what it holds.

   In a foreign callback no fiber can wait. Its worker does, in place, since
   the evaluator has another one, or comes to have it: the ENTER is begun
   again, and at each its poll, until there is a value, or a circle. One that
   comes to call C closes one: it waits for the call that the callback is in.
   And where every other worker sleeps and nothing is to come, nobody but this
   fiber can give the evaluator what it waits for: Loop, too; and where it is
   interrupted, which is raised once it is back from C (docs/ffi/callbacks.md),
   so that an evaluator that never ends is the user's to stop.

   Where a program's suspensions run again (Program's reruns), their UPDATE,
   their BLACKHOLE and a raise that leaves them take the lock always: whose a
   held one is, is asked of the stacks in a stop, and field 0 is its function,
   or the last that waits. A force of one that nobody runs, which a raise left,
   lets it free, to be claimed again. One's own, a circle's, or in a callback
   anybody's, runs again without a claim -- but not one whose code is about to
   say BLACKHOLE all the same, which such a program may have as well: that waits
   for the lock there (goes_under), or has not begun, since its call came to
   compile it (at_start), and is asked for again. */

/* those that wait for o, the last that came first (NULL: none), and field 0
   as it was before the first of them */
static Fiber *waiters(Obj *o) {
    Value w = obj_field(o, 0);
    if (!(w >> 63) || !(w & THUNK_WAITS)) return NULL;
    Fiber *last = thunk_owner(w);
    obj_name(o, fiber_waits_word(last));
    return last;
}
/* them made ready in the order they came: given what o became, v, or their
   ENTER of it begun again (NULL) */
static void woken(VM *vm, Fiber *last, const Value *v) {
    Fiber *f = NULL;
    while (last) {
        /* a cycle that marks takes a stack as it was when the cycle began, and with it who waits before that one */
        if (cycle_marks(vm)) gc_fiber_shade(vm, last);
        Fiber *n = last->queue; last->queue = f; f = last; last = n;
    }
    while (f) {
        Fiber *n = f->queue;
        f->sp--;
        if (v) f->stack[f->sp - 1] = *v;
        else { f->sp--; isa_fiber_again(vm, f, f->stack[f->sp]); }
        fiber_touch(vm, f);
        ready(vm, f);
        f = n;
    }
}
/* the running fiber waits for o, which owner evaluates, and another runs */
static int waits(VM *vm, Obj *o, Fiber *owner) {
    Fiber *me = vm->fiber;
    owner->awaited = 1;
    Value w = obj_field(o, 0);
    int others = w >> 63 && w & THUNK_WAITS;
    /* a cycle that marks takes what this one's name replaces in the word as
       it was when the cycle began: who had the suspension, or, of one that is
       held, its code, which its fiber runs in a frame that the cycle has not
       seen, for the globals it reads */
    if (cycle_marks(vm)) {
        if (thunk_owner(w)) gc_fiber_later(vm, thunk_owner(w));
        else gc_barrier_code(vm, o);
    }
    vm_push(vm, mk_ptr(o));
    vm_push(vm, others ? fiber_waits_word(thunk_owner(w)) : w);
    fiber_leaves(vm, me);
    goes(me, FIBER_WAITS);
    me->queue = others ? thunk_owner(w) : NULL;
    obj_name(o, thunk_owned(me) | THUNK_WAITS);
    FIBER_COUNT(vm, waits, 1);
    return fiber_run(vm, next_fiber(vm));
}

/* the first spawn: what the program's one fiber evaluates is its own */
static void own_thunks(VM *vm) {
    vm_view(vm);
    if (!(vm->view.thunks & THUNKS_OWNED)) return;
    if (vm->prog.reruns && worlds(vm)) hold_thunks(vm);
    FrameRef f;
    for (int more = vm_frame_top(vm, &f); more; more = vm_frame_down(vm, &f))
        if (f.closure && obj_kind(f.closure) == K_THUNK && thunk_state(obj_contag(f.closure)) == THUNK_BLACKHOLE)
            obj_name(f.closure, thunk_owned(vm->fiber));
}
/* the running fiber leaves the worker: lazy ML's suspensions that its
   frames run, held */
static void hold_thunks(VM *vm) {
    FrameRef f;
    for (int more = vm_frame_top(vm, &f); more; more = vm_frame_down(vm, &f))
        if (f.closure && obj_kind(f.closure) == K_THUNK && thunk_unevaluated(obj_contag(f.closure)))
            obj_set_contag(f.closure, obj_contag(f.closure) | THUNK_HELD);
}
/* whether a frame of the running fiber runs o */
static int runs(VM *vm, const Obj *o) {
    FrameRef f;
    for (int more = vm_frame_top(vm, &f); more; more = vm_frame_down(vm, &f))
        if (f.closure == o) return 1;
    return 0;
}
/* ... of which other one (NULL: of none) */
static Fiber *another_runs(VM *vm, const Obj *o) {
    FiberWalk w;
    Fiber *found = NULL;
    fiber_walk_begin(vm, &w);
    for (Fiber *f = vm->shared->fibers; f && !found; f = f->next) {
        if (f == w.runs || f->state >= FIBER_ENDED) continue;
        fiber_walk_in(vm, f);
        if (runs(vm, o)) found = f;
        fiber_walk_out(vm, f);
    }
    fiber_walk_end(vm, &w);
    return found;
}
/* Whether f, which evaluates what the running fiber is about to wait for,
   waits for the running fiber: for a suspension of its, or for one of a
   fiber that does. The walk ends, since no circle stands among those that
   wait: each was asked for as its last wait would have closed it. Without
   the first test n fibers that come to wait in a line, each for the one
   that came before it, would walk n * n / 2 steps.
   -1 where only frames say who runs what the last of them waits for, and
   the others go on beside this worker, whose frames nobody may read then:
   to be asked again in a stop.
   A callback's fiber is waited for by whoever waits to call C, too, and until
   it is back from there: what world_calls says of f stays so. */
static int circle(VM *vm, Fiber *f, int still) {
    int calls = vm->callback_depth && worlds(vm);
    if (!vm->fiber->awaited && !calls) return 0;
    while (f && f != vm->fiber) {
        if (state_of(f) != FIBER_WAITS) return calls && world_calls(vm, f);
        Fiber *owner = thunk_owner(fiber_waits_word(f));
        if (!owner) {   /* (a held one names nobody) */
            if (!still) return -1;
            const Obj *o = val_ptr(f->stack[f->sp - 2]);
            owner = runs(vm, o) ? vm->fiber : another_runs(vm, o);
        }
        f = owner;
    }
    return f != NULL;
}

void vm_blackhole_slow(VM *vm, Obj *o) {
    int owned = vm->view.thunks & THUNKS_OWNED, locks = owned && worlds(vm) && vm->prog.reruns;
    if (locks) {
        vm->fiber->goes_under = 1;
        vm_push(vm, mk_ptr(o));
        world_take(vm);
        o = val_ptr(vm_pop(vm));
        vm->fiber->goes_under = 0;
        woken(vm, waiters(o), NULL);   /* (who found it held; it has an owner to wait for now) */
    }
    gc_blackholes(vm, o);
    /* the owner first: another worker that finds the state finds that */
    if (owned) obj_name(o, thunk_owned(vm->fiber));
    obj_blackhole(o);
    if (locks) world_give(vm);
}
void vm_update_slow(VM *vm, Obj *o, Value v) {
    int owned = vm->view.thunks & THUNKS_OWNED, locks = 0;
#if UINTPTR_MAX > UINT32_MAX
    if (owned && among(vm)) {
        locks = (vm->prog.reruns || !obj_settles(o)) && worlds(vm);
        if (locks) {
            vm_push(vm, v);
            vm_push(vm, mk_ptr(o));
            world_take(vm);
            o = val_ptr(vm_pop(vm));
            v = vm_pop(vm);
        }
    }
#endif
    /* (lazy ML's may be an indirection already, whose field 0 is a value) */
    Fiber *last = owned && obj_kind(o) == K_THUNK ? waiters(o) : NULL;
    obj_ind_barriers(vm, o, v);
    /* (where somebody waits, or code runs again, it is under evaluation or held still, and a marker beside this worker would
       take the value for what stands there then: gc/together.h, first_read) */
    if (worlds(vm)) obj_set_contag(o, THUNK_UPDATED);
    SHARED_WRITE(&obj_fields(o)[0], v);
    AT(vm, AT_GIVES);
    obj_ind_kind(o);
    if (last) woken(vm, last, &v);
    if (locks) world_give(vm);
}
/* of those that the frames run above the one named id: some may be waited
   for, or run again (several workers), so that the rest is done with the lock */
static int left_alone(VM *vm, size_t id) {
#if UINTPTR_MAX > UINT32_MAX
    FrameRef f;
    for (int more = vm_frame_top(vm, &f); more && f.id > id; more = vm_frame_down(vm, &f)) {
        Obj *o = f.closure;
        if (!o || obj_kind(o) != K_THUNK) continue;
        if (vm->prog.reruns) return 0;
        if (thunk_state(obj_contag(o)) != THUNK_BLACKHOLE || obj_field(o, 0) == THUNK_NOBODY) continue;
        if (!obj_settles(o)) return 0;
        obj_name(o, THUNK_NOBODY);
        obj_blackhole(o);
    }
#else
    (void)vm; (void)id;
#endif
    return 1;
}
Value vm_thunks_left(VM *vm, size_t id, Value exn) {
    int among = worlds(vm);
    if (among) {
        if (left_alone(vm, id)) return exn;
        vm_push(vm, exn);
        world_take(vm);
        exn = vm_pop(vm);
    }
    FrameRef f;
    for (int more = vm_frame_top(vm, &f); more && f.id > id; more = vm_frame_down(vm, &f)) {
        Obj *o = f.closure;
        if (!o || obj_kind(o) != K_THUNK) continue;
        Fiber *last = waiters(o);
        if (thunk_state(obj_contag(o)) == THUNK_BLACKHOLE) obj_name(o, THUNK_NOBODY);
        if (last) woken(vm, last, NULL);
    }
    if (among) world_give(vm);
    return exn;
}
#if UINTPTR_MAX > UINT32_MAX
/* whether one waits for the running fiber's mask, which a callback has on: found by a poll already, or not yet */
static int interrupt_waits(VM *vm) {
    return fiber_pending(vm->fiber) & PENDING_INTERRUPT || (vm_asked(vm->shared->workers) & 1 && fiber_told(&vm->shared->sched.catches) == vm->fiber);
}
/* The running fiber waits in place: whether nobody else will ever run. (The
   workers of a fiber's own are not the scheduler's: next_lone) */
static int left_to_itself(VM *vm) {
    const Worker *own = vm->own;
    if (fibers_counted(vm).nwaiting || !(own->lone ? sched_asleep(own->world->queues) : sched_but_one(own->world->queues))) return 0;
    if (__atomic_load_n(&own->world->awake, __ATOMIC_SEQ_CST) > own->lone) return 0;
    return all_over(vm, 1);
}
/* the same of one worker among several, with the scheduler's lock and the
   suspension on the stack, which this takes off */
/* f, which another worker runs, stands at the first instruction of o's code,
   its frame made: a compile that stops the world, or --jit-stress, comes
   between the two (jit_tier_up, jit_stress). Whether that code says BLACKHOLE
   is not known before it has begun. Asked in a stop. */
static int at_start(VM *vm, const Fiber *f, const Obj *o) {
    VM *k = world_running(vm, f);
    FrameRef top;
    return k && vm_frame_top(k, &top) && top.closure == o && k->pc == vm->prog.funcs[top.func].code_offset;
}
static int enters_among(VM *vm) {
    Obj *o;
    unsigned c;
    for (;;) {
        Value v = vm->stack[vm->sp - 1];
        o = val_is_ptr(v) ? val_ptr(v) : NULL;
        if (!o || obj_kind_first(o) != K_THUNK) {
            if (o && obj_kind_first(o) == K_IND) vm->stack[vm->sp - 1] = obj_field(o, 0);
            return ENTER_VALUE;
        }
        c = obj_contag(o);
        if (vm->prog.reruns ? c & THUNK_HELD || thunk_state(c) == THUNK_BLACKHOLE : c == (THUNK_BLACKHOLE | THUNK_WAITED)) break;
        if (c != THUNK_BLACKHOLE) {
            /* free by now; or its code is about to say BLACKHOLE, or its value to be there */
            vm->sp--;
            return ENTER_AGAIN;
        }
        if (obj_awaited(o)) world_fence(vm);
    }
    vm->sp--;
    /* (by the state that was judged: read again it may be THUNK_UPDATED, for as long as its evaluator takes to see that one waits, obj_settles) */
    if (thunk_state(c) == THUNK_BLACKHOLE) {
        Value w = obj_field(o, 0);
        Fiber *owner = thunk_owner(w >> 63 && w & THUNK_WAITS ? fiber_waits_word(thunk_owner(w)) : w);
        int closes = !owner || owner == vm->fiber ? 1 : circle(vm, owner, 0);
        if (closes < 0) {
            vm_push(vm, mk_ptr(o));
            world_stopped(vm);
            closes = circle(vm, owner, 1);
            world_go(vm);
            o = val_ptr(vm_pop(vm));
        }
        if (closes) return vm_raise_loop(vm);
        if (cut_first(vm)) return vm_interrupt(vm);
        if (!vm->callback_depth) return waits(vm, o, owner);
        return interrupt_waits(vm) || left_to_itself(vm) ? vm_raise_loop(vm) : ENTER_AGAIN;
    }
    /* held, by code that runs again */
    vm_push(vm, mk_ptr(o));
    world_stopped(vm);
    o = val_ptr(vm_pop(vm));
    Fiber *f = runs(vm, o) ? vm->fiber : another_runs(vm, o);
    int others = f && f != vm->fiber;
    int waited = others && !vm->callback_depth && !circle(vm, f, 1), soon = others && vm->callback_depth && (f->goes_under || at_start(vm, f, o));
    world_go(vm);
    if (waited) return cut_first(vm) ? vm_interrupt(vm) : waits(vm, o, f);
    if (soon) return ENTER_AGAIN;
    woken(vm, waiters(o), NULL);
    if (!f) {
        obj_set_contag(o, (uint16_t)thunk_state(obj_contag(o)));
        return ENTER_AGAIN;
    }
    vm->enters = (uint32_t)val_imm(obj_field(o, 0));   /* (which may name one that waits again by the time it is read) */
    return ENTER_RUNS;
}
static int enter_among(VM *vm, Value v) {
    if (!(vm->view.thunks & THUNKS_OWNED)) vm_fatal(vm, "expected suspension");
    vm_push(vm, v);
    world_take(vm);
    int r = enters_among(vm);
    world_give(vm);
    if (r == ENTER_AGAIN) sys_thread_rests();   /* (that whoever is to do something may do it) */
    return r;
}
#endif
int vm_enter_slow(VM *vm, Value v) {
#if UINTPTR_MAX > UINT32_MAX
    if (worlds(vm) && vm->view.thunks & THUNKS_OWNED) return enter_among(vm, v);
#endif
    Obj *o = val_is_ptr(v) ? val_ptr(v) : NULL;
    if (!o || obj_kind(o) != K_THUNK) {
        /* a suspension when a FORCE found it, or when this ENTER began to
           wait: since then another fiber has evaluated it, and a collection
           may have given the register its value */
        if (!(vm->view.thunks & THUNKS_OWNED)) vm_fatal(vm, "expected suspension");
        vm_push(vm, o && obj_kind(o) == K_IND ? obj_field(o, 0) : v);
        return ENTER_VALUE;
    }
    if (thunk_state(obj_contag(o)) == THUNK_BLACKHOLE) {
        Value w = obj_field(o, 0);
        Fiber *owner = thunk_owner(w >> 63 && w & THUNK_WAITS ? fiber_waits_word(thunk_owner(w)) : w);
        /* a loop (D12), one that a raise left and one of several fibers
           among them; and inside a foreign callback, whose C frames are on
           the worker's stack, no fiber can wait (D15) */
        if (!owner || owner == vm->fiber || vm->callback_depth || circle(vm, owner, 1)) return vm_raise_loop(vm);
        return cut_first(vm) ? vm_interrupt(vm) : waits(vm, o, owner);
    }
    if (obj_contag(o) & THUNK_HELD) {
        Fiber *f = runs(vm, o) ? vm->fiber : another_runs(vm, o);
        if (f && f != vm->fiber && !vm->callback_depth && !circle(vm, f, 1)) return cut_first(vm) ? vm_interrupt(vm) : waits(vm, o, f);
        if (!f) obj_set_contag(o, obj_contag(o) & 255);
        /* its own, from inside, or a circle's; in a callback, where no
           fiber can wait; or nobody's, whose evaluator left it by a raise or
           was freed: run again, by the function that field 0 names once
           nobody waits. Those that did look again when this fiber leaves
           the worker. */
        woken(vm, waiters(o), NULL);
    }
    return ENTER_RUNS;
}

/* ---- the primitives (src/isa/prims.sml, fibers) ---- */
static inline int is_monitored(const Fibers *s) {
#if defined(__GNUC__)
    return __atomic_load_n(&s->monitored, __ATOMIC_RELAXED);
#else
    return s->monitored;
#endif
}
/* A fiber may leave the worker from here on, and there may be others: at the
   program's first spawn, or first fiber that is bound to a thread, and at the
   first after a fork, or the first alarm there (fiber_alarm), with the
   scheduler's lock */
static void begins(VM *vm) {
    Fibers *s = &vm->shared->sched;
    int first = worlds(vm) && !(s->bounded && is_monitored(s));
    if (first) world_take(vm);
    if (!s->used) fibers_begin(vm);
    if (!s->bounded) {
        /* a context is kept in 32 bits */
        s->bounded = 1;
        size_t most = (size_t)UINT32_MAX / 9 * 8 * sizeof(Value);   /* (and the reserve, an eighth of it: runtime.c) */
        if (vm->stack_cap > UINT32_MAX) vm_limit(vm, "a stack of more than 32 GiB in a program that spawns fibers");
        if (vm->shared->stack_limit > most) vm->shared->stack_limit = most;
        world_stopped(vm);   /* (once an image is restored the others are there, and may be marking for a cycle: gc/beside.c) */
        own_thunks(vm);
        world_go(vm);
        files_shared(vm);
        fiber_slice(vm);
        if (s->polls) vm_ask_turn(vm);
    }
    if (worlds(vm)) world_start(vm);   /* (once; and again in the child of a fork) */
    if (!is_monitored(s)) fiber_monitor_start(vm);
    if (first) world_give(vm);
}
/* fiber_spawn (f, e): a fiber that runs f, ready; e raised where the VM
   runs one fiber alone */
int fiber_spawn(VM *vm) {
    Fibers *s = &vm->shared->sched;
    if (!vm_fibers(vm)) return refuse(vm, 2);
    vm_expect_obj(vm, vm->stack[vm->sp - 2], K_CLOSURE, "closure for a fiber");
    size_t need;
    uint32_t start = isa_fiber_start(vm, &need);
    if (start == UINT32_MAX) vm_fatal(vm, "a fiber spawned in a program without <fiber start>");
    begins(vm);
    Fiber *f = fiber_new(vm, need > FIBER_STACK ? need : FIBER_STACK);
    /* (should this collect, the struct is no fiber's yet: FIBER_MADE) */
    Obj *o = vm_alloc_fields(vm, K_THUNK, THUNK_FIBER, 1);
    obj_fill_field(o, 0, fiber_word(vm, f));
    f->object = mk_ptr(o);
    f->rounding = vm->rounding;   /* its parent's (D54) */
    fiber_has_epoch(f, s->epoch); /* newer than the snapshot of a cycle that marks */
    isa_fiber_frame(vm, f, start, vm->stack[vm->sp - 2]);
    fiber_touch(vm, f);
    FIBER_COUNT(vm, live, 1);
    FIBER_COUNT(vm, created, 1);
    f->serial = serial_new(vm);
    EVENT(vm, EV_SPAWNS, f->serial, 0);
    ready(vm, f);
    return answer(vm, 2, mk_ptr(o));
}

Fiber *fiber_wait_close(VM *vm, Obj *w) {
    Fiber *f = fiber_named(vm, w);
    if (f) obj_set_field(vm, w, 0, FIBER_GONE);
    return f;
}
/* ---- Waits among several workers (parking.h, whose words these are) ----
   A fiber parks, and another gives it what it waits for, with no lock: each
   word that both know of is changed in one step, and a third, who interrupts,
   or the time that comes, is one more who may end the wait. Whoever does has
   the fiber from there on: it leaves in it what the fiber is to find -- the
   value, or that it is cut (Fiber.again) -- and makes it ready. The fiber's
   stack is nobody's but its own: it takes the value as it comes back
   (waited), where a program of one worker has it put there.
     Between two of these steps no worker comes to a place where the world may
   be stopped: a collection finds each of them done, or not begun. */
/* The running fiber's own wait is over: it begins another, or ends */
static void leaves_wait(VM *vm) {
    if (parking_ended(vm, vm->fiber)) vm->fiber->value = mk_unit();
    parking_rests(vm->fiber);
}
/* The running fiber parks at its wait, n arguments on its stack. Its worker
   lets go of it before it says that it is parked, and not after: so who wakes
   it finds it let go of, and neither has to exchange the word by which the
   two would else find out who was the last (sched_leaves). From where that is
   said it is another's, and nothing of it is read here. Where it does not park
   after all it runs on: meanwhile it was nobody's, and who asked who runs it
   found none (fiber_cut), so it looks what is pending. landing: where compiled
   code goes on with it, whose pc is the VM's (fiber_leaves) */
static ALWAYS int parks_at_once(VM *vm, Fiber *me, size_t n, const void *landing, int quick) {
    Worker *own = vm->own;
    int told = !quick && vm->events;
    uint64_t serial = told ? me->serial : 0;
    comes_to(me, WAIT_PARKS);
    goes(me, FIBER_PARKED);
    vm->sp -= n;
    fiber_leaves_at(vm, me, landing);
    world_runs(vm, &own->nobody);
    int64_t left_at = told ? event_now() : 0;   /* (before another says that it runs it) */
    sched_lets(&me->task);
    int r = parking_parks(vm, me);
    if (r == PARKING_PARKS) {
        if (told) EVENT_AT(vm, EV_LEAVES, left_at, serial, FIBER_PARKED);
        return fiber_run_as(vm, next_at_once(vm, own), quick);
    }
    sched_holds(&me->task);
    world_runs(vm, me);
    goes(me, FIBER_RUNS);
    comes_to(me, 0);
#if defined(__GNUC__)
    __atomic_thread_fence(__ATOMIC_SEQ_CST);   /* (as fiber_on) */
#endif
    fiber_polls(vm);
    if (r == PARKING_GIVEN) { vm->sp += n; return answer(vm, n, taken(me)); }
    parking_rests(me);
    return vm_interrupt(vm);
}
/* The running fiber parks at its wait, or waits there until `at`, the
   primitive's n arguments on its stack */
static int parks_among(VM *vm, size_t n, int kind, int64_t at) {
    Fiber *me = vm->fiber;
    if (kind == WAIT_PARKS && !me->bound) {
        if (vm->landing) vm->pc = vm->landing_pc;
        int r = parks_at_once(vm, me, n, vm->landing, 0);
        return r != PRIM_SWITCHED || vm_fibers(vm) ? r : 1;   /* (fiber_wait_park) */
    }
    if (kind == WAIT_UNTIL) (void)fiber_io(vm);   /* (before anybody can wake it: the world may be stopped there) */
    comes_to(me, (unsigned)kind);
    goes(me, FIBER_PARKED);
    int r = parking_parks(vm, me);
    if (r != PARKING_PARKS) {
        goes(me, FIBER_RUNS);
        comes_to(me, 0);
        if (r == PARKING_GIVEN) return answer(vm, n, kind == WAIT_UNTIL ? mk_bool(1) : taken(me));
        parking_rests(me);
        vm->sp -= n;
        return vm_interrupt(vm);
    }
    /* it may be ready from here on, and what it finds is not looked at again; but it runs nowhere before next_among */
    vm->sp -= n;
    if (kind == WAIT_UNTIL) {
        FiberTime *t = time_new(vm, me);
        t->parks = 1;
        vm_push(vm, by_word(t));
        me->timed = 1;
        one_waits(vm);
        if (io_timer_set(vm->io, &t->timer, at) != 0) vm_no_memory(vm, "timers");
    }
    fiber_leaves(vm, me);
    EVENT(vm, EV_LEAVES, me->serial, FIBER_PARKED);
    r = fiber_run(vm, next_among(vm));
    return vm_fibers(vm) ? r : 1;   /* (fiber_wait_park) */
}
/* f, which runs again, comes back to its park, or to its yield */
static void waited(VM *vm, Fiber *f, unsigned again) {
    unsigned kind = again & ~(unsigned)AGAIN_CUT;
    int cut = (again & AGAIN_CUT) != 0;
    if (f->timed) {
        /* its time is taken back, be it over, before it can have another wait:
           with the worker's context that it was set with, or left for that one
           to do, under the lock by which that one hears */
        FiberTime *t = word_by(vm->stack[vm->sp - 1]);
        int theirs = t->of != vm;
        if (theirs) world_take(vm);
        vm->sp--;
        f->timed = 0;
        FIBER_COUNT(vm, nwaiting, -1);
        time_off(vm, t);
        if (theirs) world_give(vm);
    }
    comes_to(f, 0);
    if (kind == WAIT_YIELDS) cut = cut_first(vm);
    else if (parking_has(f)) { vm_push(vm, kind == WAIT_UNTIL ? mk_bool(1) : taken(f)); return; }
    else {
        parking_rests(f);
        if (!cut) vm_push(vm, mk_bool(0));
    }
    if (!cut) return;
    vm_interrupt(vm);
    raised_at(vm, f);
}
/* v given to the wait w: whether it was not over */
static inline int gives_among(VM *vm, Value w, Value v) {
    Fiber *f = wait_won(vm, w);
    if (!f) return 0;
    value_put(&f->value, v);
    fiber_touch(vm, f);
    if (parking_gives(f)) { is_ready(vm, f); ready_among(vm, f, 1); }
    return 1;
}
/* the time until which f waits has come, unless something else has come first: f takes it back itself (waited) */
static void time_comes(VM *vm, Fiber *f) { if (parking_stops(vm, f, 0)) ready(vm, f); }
/* fiber_cut's part of it: 0 where f waits for something that the scheduler's
   lock guards, which the caller has, so that no other changes that */
static int cut_among(VM *vm, Fiber *f, int kind) {
    int state = state_of(f);
    if (f == vm->fiber || state == FIBER_ASKS || state == FIBER_WAITS || state == FIBER_PAUSES) { fiber_pends(f, kind); return 0; }
    if (parking_cuts(vm, f, kind)) {
        comes_to(f, f->again | AGAIN_CUT);
        ready(vm, f);
        return 1;
    }
    /* it runs, or is to: it sees what is pending as it begins, or its worker is told */
    VM *k = world_running(vm, f);
    if (k) world_looks(k, kind == PENDING_USER);
    return 1;
}

/* the present wait of f over, if it has one, and what was given to it and
   not taken let go */
static void wait_over(VM *vm, Fiber *f) {
    if (!val_is_ptr(f->wait)) return;
    fiber_wait_close(vm, val_ptr(f->wait));
    f->wait = f->value = mk_unit();
    f->permit = 0;
}

/* The end of the program's first fiber, in the child of a fork that another
   made: the program's. What that is to do first is called where the closure
   was, and its return is the end */
static int first_ends(VM *vm, uint32_t start) {
    Fibers *s = &vm->shared->sched;
    Fiber *me = vm->fiber;
    if (!s->ends) vm_exit(vm, 0);
    Value ends = vm_handle_get(vm, s->ends - 1);
    fiber_ends(vm, mk_unit());
    fiber_save(vm, me);
    me->hp = me->barrier_at = 0;
    me->at = NULL;
    isa_fiber_frame(vm, me, start, ends);
    return fiber_run(vm, me);
}
/* The end of a fiber of several workers. Nobody but its worker has a use for
   it any more, but who interrupts it by its name (parking_over); the user, or
   an alarm that it set, and those are told with the scheduler's lock, as they
   ask with it. (That it is one of these two is its own doing alone, so that it
   knows without the lock where it is not.) */
static int ends_among(VM *vm, uint32_t start) {
    Fibers *s = &vm->shared->sched;
    Worker *own = vm->own;
    Fiber *me = vm->fiber;
    int first = me == s->first, asked = first || fiber_told(&s->alarm_of) == me || fiber_told(&s->catches) == me;
    if (asked) world_take(vm);   /* (before anything of it is over: the world may be stopped here) */
    if (first) {
        int r = first_ends(vm, start);
        world_give(vm);
        return r;
    }
    parking_over(vm, val_ptr(me->object), me);
    leaves_wait(vm);
    fiber_save(vm, me);   /* its stack and handlers may have moved */
    goes(me, FIBER_ENDED);
    if (asked) {
        if (s->alarm_of == me) fiber_tells(&s->alarm_of, NULL);
        if (s->catches == me) catches_no_more(vm);
        world_give(vm);
    }
    FIBER_COUNT(vm, ended, 1);
    EVENT(vm, EV_ENDS, me->serial, 0);
    /* the worker lets go of it before its place can be another fiber's, on another worker, and has none itself before it sleeps */
    world_runs(vm, &own->nobody);
    sched_leaves(own->world->queues, own->number, &me->task);
    world_nobody(vm);
    fiber_dropped(vm, me);
    idle_kept(vm, me);
    return fiber_run(vm, next_among(vm));
}
/* fiber_end v, <fiber start>'s: the closure has returned v, which nothing
   reads, and the fiber is over */
int fiber_end(VM *vm) {
    Fibers *s = &vm->shared->sched;
    Fiber *me = vm->fiber;
    size_t need;
    uint32_t start = isa_fiber_start(vm, &need);
    if (vm->func != start) vm_fatal(vm, "fiber_end outside <fiber start>");
    if (worlds(vm)) return ends_among(vm, start);
    if (me == s->first) return first_ends(vm, start);
    obj_set_field(vm, val_ptr(me->object), 0, FIBER_GONE);
    wait_over(vm, me);
    fiber_save(vm, me);   /* its stack and handlers may have moved */
    me->state = FIBER_ENDED;
    if (s->alarm_of == me) s->alarm_of = NULL;
    if (s->catches == me) catches_no_more(vm);
    FIBER_COUNT(vm, ended, 1);
    EVENT(vm, EV_ENDS, me->serial, 0);
    Fiber *f = next_fiber(vm);   /* (which may use the VM's context as it stands: gc_fiber_shade) */
    fiber_dropped(vm, me);
    idle_kept(vm, me);
    return fiber_run(vm, f);
}

/* The scheduler's lock first and then the stop, as everywhere (world.h) */
void fiber_alone(VM *vm, int alone) {
    Fibers *s = &vm->shared->sched;
    if (alone == s->alone) return;
    if (!worlds(vm)) s->alone = alone;
    else if (alone) {
        world_take(vm);
        world_stopped(vm);
        s->alone = 1;
    } else {
        s->alone = 0;
        world_go(vm);
        world_give(vm);
    }
}

/* The end of the running fiber's turn put off, of several workers: where it has
   its mask on, as whoever has a lock of the library's does for the few
   instructions of that, others that run beside it may wait for it. It ends at
   the first poll once the mask has gone, for which who takes that off asks
   (fiber_mask_goes), or at the next request, a quantum later, whatever the mask
   says then */
static int puts_off(VM *vm) {
    Fiber *me = vm->fiber;
    if (!worlds(vm)) return 0;
    int before = fiber_pending(me) & (PENDING_TURN | PENDING_LATE);
    if (before) fiber_pends_not(me, before);
    if (before & PENDING_LATE) FIBER_COUNT(vm, late, 1);
    if (before || !me->interrupt_mask) return 0;
    fiber_pends(me, PENDING_TURN);
    FIBER_COUNT(vm, put_off, 1);
    return 1;
}
void fiber_mask_goes(VM *vm) {
    fiber_pends_not(vm->fiber, PENDING_TURN);
    fiber_pends(vm->fiber, PENDING_LATE);
    vm_ask_turn(vm);
}
int fiber_turn(VM *vm, uint32_t len) {
    Fibers *s = &vm->shared->sched;
    fiber_slice(vm);
    if (s->alone) return 0;
    int stays = vm->callback_depth != 0;
    if (stays && !worlds(vm)) return 0;
    /* between a primitive that failed and the one that asks why there may be
       a poll, as at no other place where a fiber leaves the worker: what it
       is to be told is taken before the look at what is outside, whose calls
       fail for reasons of their own, and is there again if it goes on */
    int why = sys_errno();
    turn(vm);   /* (of several workers one looks in a callback too, for those that wait for it: io_asks) */
    Fiber *f = stays || puts_off(vm) ? NULL : other_ready(vm, 1), *me = vm->fiber;
    if (!f) { sys_set_errno(why); return 0; }
    if (len) {
        vm->pc -= len;
        vm->instructions--;
    }
    fiber_leaves(vm, me);
    me->kept_errno = why;
    comes_to(me, AGAIN_ERRNO);
    behind(vm, me, FIBER_READY);
    FIBER_COUNT(vm, preempted, 1);
    return fiber_run(vm, f);
}

void fiber_waits_soon(VM *vm) {
    fiber_pends(vm->fiber, PENDING_BEHIND);
    polls_again(vm);
}
/* The wait that a print left to this poll: the instruction taken back, as a
   turn takes it. While a callback of C's runs, nothing may leave the worker
   (D15), and the thread waits. 0: there is room by now */
static int waits_behind(VM *vm, uint32_t len, int e) {
    Fiber *me = vm->fiber;
    fiber_pends_not(me, PENDING_BEHIND);
    polls_again(vm);
    for (int i = 1; i <= 2; i++) {
        uint64_t mark;
        FiberLine *l = file_behind(vm, file_standard(vm, i), &mark);
        if (!l) continue;
        if (vm->callback_depth) { file_room(vm, file_standard(vm, i)); continue; }
        if (cut_first(vm)) { (void)vm_interrupt(vm); return 2; }
        vm->pc -= len;
        if (len) vm->instructions--;
        me->kept_errno = e;
        vm_push(vm, mk_imm((int64_t)len));
        lines_up(vm, l, mark, AGAIN_POLL | AGAIN_ERRNO);
        (void)fiber_run(vm, next_fiber(vm));
        return 1;
    }
    return 0;
}

/* Something is asked of this poll: what the fiber leaves its worker for
   there is decided here and nowhere else, whoever asked. A wait that a
   print left to it goes first; then the monitor's request (INTERRUPT_TURN),
   which is taken by it, and which another poll takes where the fiber waits.
   The monitor's come seldom, so what is over outside the program is asked
   after at each; a wait is counted as any other.

   Under --slice=N with native code nobody asks but this, once and for all:
   the request stands again after each, so that every poll comes here, and
   each Nth of a fiber's is a turn (fiber.h, Preemption). len: 0 for native
   code, which goes on where it says (VM.landing) and begins nothing again */
int fiber_asked(VM *vm, uint32_t len) {
    int e = sys_errno();   /* before anything here asks the system, for whoever goes on */
    if (fiber_pending(vm->fiber) & PENDING_BEHIND) {
        int r = waits_behind(vm, len, e);
        if (r) return r;
        sys_set_errno(e);
    }
    if (!(vm_asked(vm) & INTERRUPT_TURN)) return 0;
    vm_interrupt_bits(vm, INTERRUPT_TURN, 0);   /* taken, before the turn */
    Fibers *s = &vm->shared->sched;
    if (s->polls) {
        vm_ask_turn(vm);
        if (++s->polled < s->polls) return 0;
        s->polled = 0;
    } else vm->turns = 0;
    return fiber_turn(vm, len);
}

void fiber_ends(VM *vm, Value ends) {
    Fibers *s = &vm->shared->sched;
    if (s->ends) vm_handle_free(vm, s->ends - 1);
    s->ends = val_is_ptr(ends) ? vm_handle_new(vm, ends) + 1 : 0;
}

void fiber_keeps(VM *vm, Value v) {
    if (!vm->shared->sched.used) fibers_begin(vm);
    vm->fiber->value = v;
}
void fiber_ends_program(VM *vm) {
    Fibers *s = &vm->shared->sched;
    if (s->catches) fiber_tells(&s->catches, vm->fiber);
    s->over = 0;   /* (as after an end that another program came behind) */
    s->ender = NULL;
}
void fiber_ends_waits(VM *vm) {
    Fiber *me = vm->fiber;
    if (vm->shared->sched.ender != me) fiber_pends_not(me, PENDING_POLLS | PENDING_WAITS);
    vm->shared->sched.ender = me;
    fiber_masks(me, 0);
}
void fiber_ends_waited(VM *vm) {
    fiber_masks(vm->fiber, 1);
    vm_limit_mask(vm, 1);
    vm->shared->sched.over = 1;
    vm->shared->sched.ender = NULL;
}

/* fiber_self () */
int fiber_self(VM *vm) { return answer(vm, 1, mk_ptr(fiber_object(vm, vm->fiber))); }

/* fiber_interrupt (f, e): an interrupt for the fiber f, which raises e: one
   for the whole program, as rt_interrupt_catch's is. Nothing for one that is
   over, or that has nothing left to do but to end the program */
int fiber_interrupt(VM *vm) {
    Value w = vm->stack[vm->sp - 2];
    Obj *e = vm_expect_obj(vm, vm->stack[vm->sp - 1], K_EXN, "exception for an interrupt");
    if (!val_is_ptr(w) || !obj_is_fiber(val_ptr(w))) vm_fatal(vm, "expected a fiber");
    if (!vm->interrupt_exn) vm->interrupt_exn = e;
    int among = worlds(vm);   /* (then it may be about to end, on another) */
    Fiber *f = among ? parking_holds(vm, val_ptr(w)) : fiber_named(vm, val_ptr(w));
    if (f && f != vm->shared->sched.ender) fiber_cut(vm, f, f == vm->shared->sched.catches ? PENDING_POLLS : PENDING_WAITS);
    if (f && among) parking_lets(vm, val_ptr(w), f);
    return answer(vm, 2, mk_unit());
}

/* fiber_yield e: behind the fibers that are ready; e raised inside a
   foreign callback (D15), whether or not another is */
int fiber_yield(VM *vm) {
    if (vm->callback_depth) return refuse(vm, 1);
    turn(vm);
    if (cut_first(vm)) { vm->sp--; return vm_interrupt(vm); }
    Fiber *f = other_ready(vm, 0), *me = vm->fiber;
    answer(vm, 1, mk_unit());
    if (!f) return 0;
    fiber_leaves(vm, me);
    if (worlds(vm)) comes_to(me, WAIT_YIELDS);   /* (an interrupt that comes meanwhile is only put into it) */
    behind(vm, me, FIBER_YIELDS);
    return fiber_run(vm, f);
}

/* The running fiber's thread is `to`'s from here on, or, where that is NULL,
   any: it goes there, unless it is there already. The scheduler has what it
   gave to a worker until that is put away, and a bound fiber is none of its:
   so that is said here too */
static int binds_among(VM *vm, VM *to, int bound) {
    Fiber *me = vm->fiber;
    Worker *own = vm->own;
    Sched *q = own->world->queues;
    int was = me->bound;
    if (to == vm || (!to && !own->lone)) {
        me->bound = (uint16_t)bound;
        if (to) sched_leaves(q, own->number, &me->task); else sched_holds(&me->task);
        return 0;
    }
    fiber_leaves(vm, me);
    me->bound = (uint16_t)bound;
    goes(me, FIBER_READY);
    EVENT(vm, EV_READY, me->serial, 0);
    left(vm, me);
    world_runs(vm, &own->nobody);
    if (!was) sched_leaves(q, own->number, &me->task);
#if defined(__GNUC__)
    if (own->lone) __atomic_store_n(&own->ends, 1, __ATOMIC_RELAXED);   /* (its own to read) */
#endif
    if (to) ready_bound(vm, me); else sched_inject(q, own->lone ? -1 : own->number, &me->task);
    return fiber_run(vm, next_among(vm));
}
/* fiber_bind p: the running fiber bound to the process's first thread (1), to
   one of its own (2), or to none any more (0; fiber.h, BOUND_MAIN). What it
   was bound to, or where it stays as it was: ~1, bound to another; ~2, in a
   callback of C's, from which no fiber can go to another thread; ~3, the
   system gives no thread */
int fiber_bind(VM *vm) {
    Fiber *me = vm->fiber;
    int64_t want = val_int(vm->stack[vm->sp - 1]);
    int was = bound_place(me->bound), bound = want == 1 ? BOUND_MAIN : want == 2 ? BOUND_OWN(0) : 0;
    if (want == was) return answer(vm, 1, mk_int(was));
    if (want && was) return answer(vm, 1, mk_int(-1));
    if (vm->callback_depth) return answer(vm, 1, mk_int(-2));
    VM *to = want ? vm->shared->workers : NULL;
    if (worlds(vm) && want) {
        begins(vm);
        if (want == 2) {
            world_take(vm);
            to = world_lone(vm);
            world_give(vm);
            if (!to) return answer(vm, 1, mk_int(-3));
            bound = BOUND_OWN(to->own->number);
        }
    }
    (void)answer(vm, 1, mk_int(was));
    if (worlds(vm)) return binds_among(vm, to, bound);
    me->bound = (uint16_t)bound;
    return 0;
}

/* fiber_wait (): a new wait of the running fiber, whose present one it is
   from here on; the one before is over */
int fiber_wait(VM *vm) {
    Fiber *me = vm->fiber;
    if (!vm->shared->sched.used) fibers_begin(vm);
    Obj *o = vm_alloc_fields(vm, K_THUNK, THUNK_FIBER, 1);
    obj_fill_field(o, 0, fiber_word(vm, me));
    if (worlds(vm)) {
        if (val_is_ptr(me->wait)) leaves_wait(vm);   /* (else that is done: `taken`) */
        parking_begins(me, mk_ptr(o));
        return answer(vm, 1, mk_ptr(o));
    }
    wait_over(vm, me);
    me->wait = mk_ptr(o);
    return answer(vm, 1, me->wait);
}

/* fiber_wait_park (w, (e, e')): the value given to w, at once or, where
   none was yet, once a fiber_wait_unpark gives it, the others running until
   then. e raised where w is not the running fiber's present wait, e' where
   it would wait inside a foreign callback (D15). For compiled code there is fiber_parks as well (fiber.h) */
int fiber_parks(VM *vm, const void *landing) { return parks_at_once(vm, vm->fiber, 0, landing, 1); }
int fiber_wait_park(VM *vm) {
    Fiber *me = vm->fiber;
    Value w = vm->stack[vm->sp - 2];
    if (!val_is_ptr(w) || w != me->wait) return refuse_as(vm, 2, 0);
    if (worlds(vm)) {
        if (parking_has(me)) return answer(vm, 2, taken(me));
        return vm->callback_depth ? refuse_as(vm, 2, 1) : parks_among(vm, 2, WAIT_PARKS, 0);
    }
    if (me->permit) {
        Value v = me->value;
        me->value = me->wait = mk_unit();
        me->permit = 0;
        return answer(vm, 2, v);
    }
    if (vm->callback_depth) return refuse_as(vm, 2, 1);
    if (cut_first(vm)) { wait_over(vm, me); vm->sp -= 2; return vm_interrupt(vm); }
    vm->sp -= 2;   /* the value's place is where w was */
    fiber_leaves(vm, me);
    me->state = FIBER_PARKED;
    int r = fiber_run(vm, next_fiber(vm));
    return vm_fibers(vm) ? r : 1;   /* (the one fiber there is: what ends its wait is an interrupt, raised) */
}

/* fiber_wait_until (w, t, (e, e')): true where a value was given to w, or is
   before the clock of rt_clock_ns says t microseconds: it is the fiber's then, for the
   fiber_wait_park of w that takes it. false where t came first, and the wait
   is over. e and e' as fiber_wait_park raises them. A program that has no
   other fiber sleeps */
int fiber_wait_until(VM *vm) {
    Fiber *me = vm->fiber;
    Value w = vm->stack[vm->sp - 3];
    int64_t us = val_int(vm->stack[vm->sp - 2]), at = us < 0 ? 0 : us > TIME_NEVER / 1000 ? TIME_NEVER : 1000 * us;
    if (!val_is_ptr(w) || w != me->wait) return refuse_as(vm, 3, 0);
    int among = worlds(vm);
    if (among ? parking_has(me) : me->permit) return answer(vm, 3, mk_bool(1));
    if (cut_first(vm) && !vm->callback_depth) {
        if (!among) wait_over(vm, me);
        else if (parking_ended(vm, me)) return answer(vm, 3, mk_bool(1));   /* (it is pending still) */
        else parking_rests(me);
        vm->sp -= 3;
        return vm_interrupt(vm);
    }
    int64_t left = at - sys_clock_ns();
    if (left > 0) {
        if (vm->callback_depth) return refuse_as(vm, 3, 1);
        if (among && fiber_may_wait(vm)) return parks_among(vm, 3, WAIT_UNTIL, at);
        if (fiber_may_wait(vm)) {
            vm->sp -= 3;   /* the answer's place is where w was */
            waits_for_time(vm, FIBER_PARKED, at);
            return gives_way(vm);
        }
        IN_C_LONG(vm, sys_time_sleep((left + 999) / 1000));
    }
    if (!among) wait_over(vm, me);
    else if (parking_ended(vm, me)) return answer(vm, 3, mk_bool(1));
    else parking_rests(me);
    return answer(vm, 3, mk_bool(0));
}

/* time_sleep: the running fiber for so many microseconds, the others going
   on; where there is none, the program, whose wait the user's interrupt ends
   where it catches that, as it ends one of os_poll */
int fiber_sleep(VM *vm, int64_t microseconds) {
    if (microseconds > 0 && cut_first(vm)) { vm->sp--; return vm_interrupt(vm); }
    if (microseconds <= 0 || !fiber_may_wait(vm)) {
        if (microseconds > 0 && fiber_told(&vm->shared->sched.catches)) {
            int64_t begun = sys_clock_ns(), left = microseconds;
            int r = 0;
            while (left > 0 && (r >= 0 || sys_errno() == EINTR)) {
                IN_C_LONG(vm, r = sys_poll(NULL, NULL, 0, left, &vm->shared->workers->interrupt));
                if (r < 0 && sys_errno() == EINTR) {
                    fiber_interrupt_found(vm);
                    if (vm_interrupted(vm)) { vm->sp--; return vm_interrupt(vm); }
                }
                left = microseconds - (sys_clock_ns() - begun) / 1000;
            }
            microseconds = left;     /* what is left of it where the system has no such wait */
        }
        IN_C_LONG(vm, sys_time_sleep(microseconds));
        return answer(vm, 1, mk_unit());
    }
    int64_t now = sys_clock_ns();
    answer(vm, 1, mk_unit());
    waits_for_time(vm, FIBER_ASKS, microseconds > (TIME_NEVER - now) / 1000 ? TIME_NEVER : now + 1000 * microseconds);
    return gives_way(vm);
}

/* posix_pause: the running fiber until an interrupt is for it, the others
   going on (D52); where there is none, the program until a signal that it
   catches comes. The signals that end the program do so wherever it waits */
int fiber_pause(VM *vm) {
    if (cut_first(vm)) { vm->sp--; return vm_interrupt(vm); }
    if (!fiber_may_wait(vm)) {
        int r;
        const volatile int *flag = fiber_rests(vm, 1);
        IN_C_LONG(vm, r = sys_pause(flag));
        (void)fiber_rests(vm, 0);
        return answer(vm, 1, mk_int(r));
    }
    (void)fiber_io(vm);   /* (what the program waits by, in which that is heard of) */
    Fiber *me = vm->fiber;
    answer(vm, 1, mk_int(0));
    fiber_leaves(vm, me);
    goes(me, FIBER_PAUSES);
    one_waits(vm);
    return fiber_run(vm, next_fiber(vm));
}

/* posix_alarm: the program's one alarm, in so many seconds, 0 for none; the
   seconds the one before still had. The system's, until there are fibers;
   then the running one's, whom it interrupts (alarm_rings). In the child of a
   fork the monitor is there again for it (begins), as at a spawn: else nobody
   would ask its one fiber, while that computes, to look at the time */
int64_t fiber_alarm(VM *vm, int64_t seconds) {
    Fibers *s = &vm->shared->sched;
    if (!s->bounded) return sys_alarm((int)seconds);
    int64_t left = sys_alarm(0), now = sys_clock_ns();
    if (left < 0) return left;
    if (s->alarm) {
        left = s->alarm->timer.at > now ? (s->alarm->timer.at - now + 999999999) / 1000000000 : 1;
        time_off(vm, s->alarm);
        s->alarm = NULL;
        FIBER_COUNT(vm, nwaiting, -1);
        fiber_tells(&s->alarm_of, NULL);
    }
    if (seconds > 0) {
        if (!is_monitored(s)) begins(vm);
        s->alarm = time_new(vm, NULL);
        if (io_timer_set(fiber_io(vm), &s->alarm->timer, now + 1000000000 * seconds) != 0) vm_no_memory(vm, "timers");
        fiber_tells(&s->alarm_of, vm->fiber);
        one_waits(vm);
    }
    return left;
}

static ALWAYS void is_wait(VM *vm, Value w) { if (!val_is_ptr(w) || !obj_is_fiber(val_ptr(w))) vm_fatal(vm, "expected a fiber's wait"); }
/* fiber_wait_unpark (w, v): v given to the wait w -- to the park its fiber
   waits in, and the fiber made ready, or to the one it is to come to -- and
   true; false, and nothing done, where the wait is over */
#if defined(__GNUC__)
__attribute__((noinline))
#endif
static int unparks_among(VM *vm) {
    Value v = vm->stack[vm->sp - 1], w = vm->stack[vm->sp - 2];
    is_wait(vm, w);
    return answer(vm, 2, mk_bool(gives_among(vm, w, v)));
}
int fiber_wait_unpark(VM *vm) {
    if (worlds(vm)) return unparks_among(vm);
    Value v = vm->stack[vm->sp - 1], w = vm->stack[vm->sp - 2];
    is_wait(vm, w);
    Fiber *f = fiber_wait_close(vm, val_ptr(w));
    if (!f) return answer(vm, 2, mk_bool(0));
    if (f->state == FIBER_PARKED && !f->timed) {
        /* a cycle that marks takes a stack as it was when the cycle began */
        if (cycle_marks(vm)) gc_fiber_shade(vm, f);
        f->stack[f->sp++] = v;
        f->wait = mk_unit();
        fiber_touch(vm, f);
        ready_alone(vm, f);
    } else {
        f->permit = 1;
        f->value = v;
        if (f != vm->fiber) fiber_touch(vm, f);
        if (f->state == FIBER_PARKED) until_over(vm, f, 1);
    }
    return answer(vm, 2, mk_bool(1));
}

/* ---- the library's locks (lib/basis/runelock.sml; docs/runtime.md, The
   library's locks) ----
   A lock is a ref of the program's whose word is an immediate: LOCK_FREE; or
   the serial of the fiber that has it; or, for as long as others wait for it,
   their line, bit 2 set, which says whose it is. It is handed on, to the
   fiber that has waited longest, and never free while one waits. No wait of
   the program's is over by it, as one would be were it made of fiber_wait.
     Of several workers each changes the word by a compare-and-swap, and needs
   nothing else where nobody waits. The line is made, joined and left with the
   scheduler's lock, and nobody without it looks into one: who finds the word a
   line's takes that lock first. As long as the word is a line's, no other
   changes it. */
#define LOCK_FREE mk_imm(0)
static inline Value lock_word(const Fiber *f) { return mk_imm((int64_t)(f->serial + 1) * 4); }
static inline Value line_word(const FiberLine *l) { return (Value)(uintptr_t)l | 5; }
static inline FiberLine *lock_line(Value w) { return w & 4 ? (FiberLine *)(uintptr_t)(w - 5) : NULL; }
static Obj *lock_of(VM *vm, Value v) {
    if (!val_is_ptr(v) || obj_kind(val_ptr(v)) != K_REF) vm_fatal(vm, "expected a lock");
    return val_ptr(v);
}
/* the last of a lock's line has left it: the word is the owner's again */
static void lock_unlined(VM *vm, FiberLine *l) {
    obj_set_field(vm, val_ptr(vm_handle_get(vm, l->lock - 1)), 0, l->owner);
    vm_handle_free(vm, l->lock - 1);
    free(l);
}
/* nobody has it, or a fiber that is not here has: another of the parent's,
   in the child of a fork, or of the world that an image was made of */
static int lock_free(const VM *vm, Value w) {
    const Fibers *s = &vm->shared->sched;
    return w == LOCK_FREE || (!lock_line(w) && (uint64_t)val_imm(w) / 4 <= s->lone_below && w != mk_imm((int64_t)(s->lone + 1) * 4));
}
/* The lock o made the running fiber's, where it is free: whether it was */
static int lock_taken(VM *vm, Obj *o) {
    Value w, mine = lock_word(vm->fiber);
    if (!worlds(vm)) {
        if (!lock_free(vm, obj_field(o, 0))) return 0;
        obj_set_field(vm, o, 0, mine);
        return 1;
    }
    while (lock_free(vm, w = obj_field_atomic(o, 0))) if (obj_swap_field(vm, o, 0, w, mine)) return 1;
    return 0;
}
int fiber_lock_try(VM *vm) { return answer(vm, 1, mk_bool(lock_taken(vm, lock_of(vm, vm->stack[vm->sp - 1])))); }
/* The line of the lock on the stack, made where there is none yet: of several
   workers with the scheduler's lock, and NULL where its fiber gives the lock
   back at that moment */
static FiberLine *lined(VM *vm, Value w) {
    FiberLine *l = calloc(1, sizeof *l);
    if (!l) vm_no_memory(vm, "fibers");
    Obj *o = val_ptr(vm->stack[vm->sp - 2]);
    l->owner = w;
    l->lock = vm_handle_new(vm, mk_ptr(o)) + 1;
    if (!worlds(vm)) obj_set_field(vm, o, 0, line_word(l));
    else if (!obj_swap_field(vm, o, 0, w, line_word(l))) {
        vm_handle_free(vm, l->lock - 1);
        free(l);
        return NULL;
    }
    return l;
}
/* lock_take (r, (e, e')): the running fiber's once it returns; e raised
   where it is another's and no other can run, e' where it is its own */
static int lock_waits(VM *vm, int prim) {
    for (;;) {
        Obj *o = lock_of(vm, vm->stack[vm->sp - 2]);
        if (lock_taken(vm, o)) return answer(vm, 2, mk_unit());
        Value w = obj_field_atomic(o, 0);
        if (lock_free(vm, w)) continue;   /* (given back since) */
        FiberLine *l = lock_line(w);
        if ((l ? l->owner : w) == lock_word(vm->fiber)) return refuse_as(vm, 2, 1);
        if (!fiber_may_wait(vm)) return refuse_as(vm, 2, 0);
        if (l || (l = lined(vm, w))) return fiber_waits_in(vm, prim, l, 0);
    }
}
int fiber_lock_take(VM *vm, int prim) {
    if (fiber_came(vm)) return answer(vm, 2, mk_unit());   /* (it was handed on) */
    if (!worlds(vm)) return lock_waits(vm, prim);
    if (lock_taken(vm, lock_of(vm, vm->stack[vm->sp - 2]))) return answer(vm, 2, mk_unit());
    world_take(vm);
    int r = lock_waits(vm, prim);
    world_give(vm);
    return r;
}
/* the lock o, whose line it has, handed on */
static void lock_goes_on(VM *vm, Obj *o) {
    FiberLine *l = lock_line(obj_field(o, 0));
    l->owner = lock_word(l->first);
    line_first(vm, l, 0);
    if (!l->first) lock_unlined(vm, l);
}
int fiber_lock_give(VM *vm) {
    Obj *o = lock_of(vm, vm->stack[vm->sp - 1]);
    Value w;
    if (!worlds(vm)) {
        if (lock_line(obj_field(o, 0))) lock_goes_on(vm, o); else obj_set_field(vm, o, 0, LOCK_FREE);
        return answer(vm, 1, mk_unit());
    }
    while (!lock_line(w = obj_field_atomic(o, 0))) if (obj_swap_field(vm, o, 0, w, LOCK_FREE)) return answer(vm, 1, mk_unit());
    world_take(vm);
    o = lock_of(vm, vm->stack[vm->sp - 1]);   /* (the world may have been stopped) */
    if (lock_line(obj_field(o, 0))) lock_goes_on(vm, o);
    else (void)obj_exchange_field(vm, o, 0, LOCK_FREE);   /* (who waited was cut out of its line meanwhile) */
    world_give(vm);
    return answer(vm, 1, mk_unit());
}
void fiber_locks_alone(VM *vm, int alone) {
    for (Fiber *f = fibers_counted(vm).nlined ? vm->shared->fibers : NULL; f; f = f->next) {
        FiberLine *l = f->lined ? word_by(f->stack[f->sp - 1]) : NULL;
        if (l && l->lock) obj_set_field(vm, val_ptr(vm_handle_get(vm, l->lock - 1)), 0, alone ? l->owner : line_word(l));
    }
}

void fiber_alarm_given(VM *vm) {
    if (vm->shared->sched.alarm) sys_alarm((int)fiber_alarm(vm, 0));
}
int fiber_others(VM *vm) {
    if (vm->fiber != vm->shared->sched.first) return 1;
    if (fibers_counted(vm).live) vm_collect(vm);
    return fibers_counted(vm).live != 0;
}
static void stack_freed(VM *vm, Fiber *f) {
    if (f == vm->shared->sched.first) gc_seen_free(f->seen);
    else if (f->seen) { gc_seen_free(f->seen); free(f->seen); f->seen = NULL; }
    free(f->stack);
    free(f->handlers);
    free(f->raw);
}
/* The running fiber the only one, and the first, whose struct is the VM's.
   Of the others, none of which ended, nothing goes on: their names are of no
   fiber, their waits over, and what they evaluated is evaluated by nobody
   (rule (a) above), as if each had been taken out of it by a raise. Their
   memory is given back; what they alone held of the heap is garbage */
static void alone(VM *vm) {
    Fibers *s = &vm->shared->sched;
    Fiber *me = vm->fiber, *first = s->first;
    if (!s->used) return;
    if (s->catches && s->catches != me) {
        /* the user's interrupt was another's: here it ends the program */
        s->catches = NULL;
        sys_interrupt_leave(&vm->shared->workers->interrupt);
        vm_interrupt_bits(vm->shared->workers, 1, 0);
    }
    FrameRef r;
    FiberWalk w;
    /* those that waited for it among the others: field 0 as it was before */
    for (int more = vm_frame_top(vm, &r); more; more = vm_frame_down(vm, &r)) {
        if (!r.closure || obj_kind(r.closure) != K_THUNK) continue;
        (void)waiters(r.closure);
        if (thunk_state(obj_contag(r.closure)) == THUNK_BLACKHOLE && thunk_owner(obj_field(r.closure, 0)) == me) obj_name(r.closure, thunk_owned(first));
    }
    fiber_walk_begin(vm, &w);
    for (Fiber *f = vm->shared->fibers; f; f = f->next) {
        if (f == me || f->state >= FIBER_ENDED) continue;
        fiber_walk_in(vm, f);
        for (int more = vm_frame_top(vm, &r); more; more = vm_frame_down(vm, &r)) {
            if (!r.closure || obj_kind(r.closure) != K_THUNK) continue;
            (void)waiters(r.closure);
            /* (one whose code has not begun, or runs again, is anybody's) */
            if (thunk_state(obj_contag(r.closure)) == THUNK_BLACKHOLE) obj_name(r.closure, THUNK_NOBODY);
            else obj_set_contag(r.closure, (uint16_t)thunk_state(obj_contag(r.closure)));
        }
        fiber_walk_out(vm, f);
    }
    fiber_walk_end(vm, &w);
    for (Fiber *f = vm->shared->fibers, *n; f; f = n) {
        n = f->next;
        if (f == me) continue;
        if (f->state < FIBER_ENDED) {
            if (f->timed) time_over(vm, f);
            if (val_is_ptr(f->object)) obj_set_field(vm, val_ptr(f->object), 0, FIBER_GONE);
            wait_over(vm, f);
        }
        stack_freed(vm, f);
        if (f != first) free(f);
    }
    if (me != first) {
        if (val_is_ptr(me->object)) obj_set_field(vm, val_ptr(me->object), 0, FIBER_FIRST);
        if (val_is_ptr(me->wait) && fiber_named(vm, val_ptr(me->wait)) == me) obj_set_field(vm, val_ptr(me->wait), 0, FIBER_FIRST);   /* (else a value was given to it) */
        s->catches = s->catches ? first : NULL;
        StackSeen *seen = first->seen;
        memset(seen, 0, sizeof *seen);
        if (me->seen) { *seen = *me->seen; free(me->seen); }
        *first = *me;
        first->seen = vm->seen = seen;
        world_runs(vm, first);
        free(me);
    }
    first->next = first->queue = NULL;
    first->touched = 0;   /* (its `at` stays: a fork that waited goes on there) */
    vm->shared->fibers = first;
    gathered(vm);
    s->head = s->tail = NULL;
    s->nready = s->bytes = 0;
    s->n.nwaiting = s->n.nlined = s->n.live = 0;
    s->n.ended = s->n.created - s->collected;
    s->over = 0;   /* (another was at the end of the program, which goes on here) */
    s->ender = NULL;
}
void fiber_forked(VM *vm) {
    Fibers *s = &vm->shared->sched;
    IoHub *hub = vm->shared->io_hub;
    fiber_monitor_forked(vm);
    events_forget(vm);
    world_forked(vm);
    /* times that were set with the contexts of others, which go */
    if (s->alarm) time_mine(vm, s->alarm);
    for (Fiber *f = vm->shared->fibers; f; f = f->next) if (f->timed) time_mine(vm, word_by(f->stack[f->sp - 1]));
    if (s->alarm) { time_off(vm, s->alarm); s->alarm = NULL; s->alarm_of = NULL; }
    /* what the others wait by is the parent's: nothing brings it here */
    for (Fiber *f = vm->shared->fibers; f; f = f->next) {
        if (f->lined) fiber_line_lost(vm, word_by(f->stack[f->sp - 1]));
        else if ((f->state == FIBER_ASKS && !f->timed) || took_none(f)) {
            IoOp *op = word_by(f->stack[f->sp - 1]);   /* (NULL: a time, or a line) */
            if (op) fiber_let_go(vm, op);
            group_lost(f);
        }
    }
    if (hub) files_forked(vm);
    alone(vm);
    s->lone_below = s->serials + 1;
    s->lone = vm->fiber->serial;
    if (!hub) return;
    int r = io_fork_child(hub, vm->io);
    if (r < 0) { sys_set_errno(-r); vm->io = NULL; vm_fatal(vm, "operations that wait: not to be had in the child of a fork"); }
}

/* fiber_local (), fiber_local_set v: the running fiber's one value of its
   own, a root; unit until it is set */
int fiber_local(VM *vm) { return answer(vm, 1, vm->fiber->local ? vm->fiber->local : mk_unit()); }
int fiber_local_set(VM *vm) {
    if (!vm->shared->sched.used) fibers_begin(vm);
    vm->fiber->local = vm->stack[vm->sp - 1];
    return answer(vm, 1, mk_unit());
}

/* fiber_workers (): how many workers run fibers */
int fiber_workers(VM *vm) { return answer(vm, 1, mk_int(worlds(vm) ? vm->shared->world->n : 1)); }

/* fiber_stat k: what the runtime counts of them, for tests and measures */
int fiber_stat(VM *vm) {
    const Fibers *s = &vm->shared->sched;
    const FiberCounts all = fibers_counted(vm);
    uint64_t n;
    switch (val_int(vm->stack[vm->sp - 1])) {
    case 0: n = (uint64_t)all.live + 1; break;        /* those that have neither ended nor been collected, the first among them */
    case 1:                                /* those that would run: ready, or run by another worker */
        n = s->nready;
        if (!worlds(vm)) break;
        world_stopped(vm);
        n = ready_among_all(vm);
        FOR_WORKERS(vm, k) n += k != vm && world_works(k);
        world_go(vm);
        break;
    case 2: n = all.created; break;
    case 3: n = all.ended; break;
    case 4: n = s->collected; break;
    case 5: n = all.switches; break;
    case 6: n = fibers_held(s); break;          /* the C heap's bytes that all but the first hold */
    case 7:                                /* the structs there are */
        n = 0;
        for (const Fiber *f = vm->shared->fibers; f; f = f->next) n++;
        break;
    case 8: n = sizeof(Fiber); break;
    case 9: n = vm->stack_cap; break;      /* the values of the running fiber's stack */
    case 10: n = (uint64_t)all.nwaiting; break;       /* what the program waits for from outside: operations, times, an alarm */
    case 11: n = all.waits; break;          /* the times a fiber waited for a suspension */
    case 12: n = vm->shared->nheld; break; /* the objects that operations under way hold where they are */
    case 13: n = all.put_off; break;       /* the ends of a turn that were put off under a mask */
    case 14: n = all.late; break;          /* and those of them that came as the mask went */
    default: n = 0; break;
    }
    return answer(vm, 1, mk_int((int64_t)n));
}

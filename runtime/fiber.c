/* Fibers and their scheduler, on one worker (fiber.h; docs/runtime.md,
   Fibers; docs/plans/concurrent-runtime/concurrent-runtime.md, M7).

   A switch is a primitive's, called by PRIMPUSH: what it would leave for
   the RESULT after it is on the fiber's stack when its context is saved --
   a yield's unit at once, a park's value where fiber_unpark gives it -- so
   that to run a fiber again is to load its context and go on at that
   RESULT (PRIM_SWITCHED). A fiber that was never run waits at the first
   instruction of <fiber start>, which calls its closure and then
   fiber_end.

   One run queue, first in first out; a fiber runs until it parks, yields
   or ends. Nothing else switches: not a call or a jump back, no
   allocation, no return, and nothing inside a foreign callback, whose C
   frames lie on the worker's own stack. */
#include "fiber.h"
#include "gc/gc.h"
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

/* Whether this VM runs fibers (D2, D3): the register VM's loop and JIT do;
   the stack VM and native code do not, nor a 32-bit VM, a big-endian one or
   one without a system under it, which have one fiber, the first. */
int vm_fibers(const VM *vm) {
#if UINTPTR_MAX > UINT32_MAX && (!defined(__BYTE_ORDER__) || __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__)
    return isa_fibers && !vm->shared->jit.native && !vm->shared->linked;
#else
    (void)vm;
    return 0;
#endif
}

/* ---- the lists ---- */
void fiber_touched(VM *vm, Fiber *f) {
    Fibers *s = &vm->shared->sched;
    if (s->ntouched == s->touched_cap) {
        size_t cap = s->touched_cap ? 2 * s->touched_cap : 64;
        Fiber **t = realloc(s->touched, cap * sizeof *t);
        if (!t) vm_no_memory(vm, "fibers");
        s->touched = t;
        s->touched_cap = cap;
    }
    s->touched[s->ntouched++] = f;
    f->touched = 1;
}
static inline void ready(Fibers *s, Fiber *f) {
    f->state = FIBER_READY;
    f->queue = NULL;
    if (s->tail) s->tail->queue = f; else s->head = f;
    s->tail = f;
    s->nready++;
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

/* ---- the switch ---- */
/* what the polls read of the fiber made the one that runs: its mask, a
   limit pending in it, and an interrupt that waits */
#if defined(__GNUC__)
__attribute__((noinline, cold))
#endif
static void polls_again(VM *vm) {
    const Fiber *f = vm->fiber;
    vm_interrupt_bits(vm, INTERRUPT_LIMIT, f->limit_pending && !f->interrupt_mask ? INTERRUPT_LIMIT : 0);
    if (vm->interrupt) vm_poll_soon(vm);
    vm_alloc_limit(vm);
}
void fiber_polls(VM *vm) { if (vm->interrupt | vm->fiber->limit_pending) polls_again(vm); }
/* f, whose context is whole, made the fiber that runs; the one that ran has
   saved its own, or ended */
static int fiber_run(VM *vm, Fiber *f) {
    fiber_load(vm, f);
    f->state = FIBER_RUNS;
    vm->fiber = f;
    vm->seen = f->seen ? f->seen : &vm->shared->sched.unseen;
    /* what compiled code said of the frame that ran is of no frame here */
    vm->top_frame = NULL;
    vm->verify_frame = NULL;
    if (vm->raw) vm->raw_delta = (uintptr_t)vm->raw - (uintptr_t)vm->stack;
    if (f->rounding != vm->rounding) vm_rounding(vm, f->rounding);
    vm->stack_room = vm_room(vm, vm->stack_clean);
#if defined(__GNUC__)
    __atomic_thread_fence(__ATOMIC_SEQ_CST);   /* (an interrupt's handler makes it 0: vm_clean_stack) */
#endif
    if (vm->interrupt | f->limit_pending) polls_again(vm);
    vm->shared->sched.switches++;
    return PRIM_SWITCHED;
}
/* the running fiber's context saved, and the fiber on the list of those
   that ran (D40); from here on it may be made runnable */
static inline void fiber_leaves(VM *vm, Fiber *f) {
    fiber_save(vm, f);
    f->at = NULL;
    f->rounding = vm->rounding;
    fiber_touch(vm, f);
}

/* No fiber is ready, and the one that ran waits or has ended. Nothing
   outside the program wakes a fiber yet (timers and I/O: M11, M14), so
   the program would wait for ever: the end of the run, told of the first
   fiber's wait, which is what every program comes back to -- a fiber that
   nothing can wake is garbage, and only the first is never collected
   (D13). */
VM_NORETURN static void deadlock(VM *vm) {
    Fiber *first = vm->shared->sched.first;
    if (vm->fiber != first && first->frames_active) {
        fiber_load(vm, first);
        vm->fiber = first;
    }
    vm->top_frame = NULL;
    vm_fatal(vm, "deadlock: no fiber can run");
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
   collector asks after fibers, and no image is written or read (M9) */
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

/* A struct with a stack for a new fiber: an ended one's, or made. Fibers'
   memory is C's, so the heap does not fill as they are made: where they
   hold twice what they held after the last full collection (and
   FIBER_BYTES_LEAST), one is made, which frees those that nothing can
   wake (D13). The arguments of fiber_spawn are on the stack. */
static Fiber *fiber_new(VM *vm, size_t need) {
    Fibers *s = &vm->shared->sched;
    if (!s->idle && s->bytes >= s->bytes_due) vm_collect(vm);
    Fiber *f = s->idle;
    if (f) {
        s->idle = f->queue;
        s->nidle--;
        f->state = FIBER_MADE;
    } else {
        f = calloc(1, sizeof *f);
        if (!f) vm_no_memory(vm, "fibers");
        f->next = vm->shared->fibers;
        vm->shared->fibers = f;
        f->state = FIBER_MADE;
        s->bytes += sizeof *f;
    }
    if (f->stack_cap < need) {
        Value *v = realloc(f->stack, need * sizeof *v);
        if (!v) vm_no_memory(vm, "fibers");
        s->bytes += (need - f->stack_cap) * sizeof *v;
        f->stack = v;
        f->stack_cap = (uint32_t)need;
    }
    return f;
}

void fiber_dropped(VM *vm, Fiber *f) {
    Fibers *s = &vm->shared->sched;
    if (f->stack_cap > FIBER_STACK_KEPT) {
        s->bytes -= f->stack_cap * sizeof *f->stack;
        free(f->stack);
        f->stack = NULL;
        f->stack_cap = 0;
    }
    if (f->handlers_cap > FIBER_HANDLERS_KEPT) {
        s->bytes -= f->handlers_cap * sizeof *f->handlers;
        free(f->handlers);
        f->handlers = NULL;
        f->handlers_cap = 0;
    }
    free(f->raw);
    f->raw = NULL;
    if (f->seen) { free(f->seen->roots); free(f->seen->aside); free(f->seen); f->seen = NULL; }
    f->sp = f->stack_clean = f->fp = f->fp_low = f->hp = f->barrier_at = 0;
    f->raise_mark = 0;
    f->frames_active = 0;
    f->interrupt_mask = f->limit_pending = f->io_errno = 0;
    f->stack_lent = f->permit = 0;
    f->object = f->local = f->value = f->wait = mk_unit();
    f->state = FIBER_ENDED;
    f->queue = s->idle;
    s->idle = f;
    s->nidle++;
    s->live--;
}

void fibers_release(VM *vm) {
    Fibers *s = &vm->shared->sched;
    for (Fiber *f = vm->shared->fibers, *n; f; f = n) {
        n = f->next;
        if (f->seen && f != s->first) { free(f->seen->roots); free(f->seen->aside); free(f->seen); f->seen = NULL; }
        if (f != vm->fiber) { free(f->stack); free(f->handlers); free(f->raw); f->stack = NULL; f->handlers = NULL; f->raw = NULL; }
        if (f != s->first) free(f);
    }
    vm->shared->fibers = s->first;
    s->first->next = NULL;
    free(s->touched);
    free(s->reached);
    s->touched = s->reached = NULL;
    s->ntouched = s->touched_cap = s->nreached = s->reached_cap = 0;
    s->head = s->tail = s->idle = NULL;
    s->nready = s->nidle = 0;
    vm->fiber = s->first;
    vm->seen = &vm->shared->first_seen;   /* (heap_chunks_release frees what it holds) */
}

/* ---- the primitives (src/isa/prims.sml, fibers) ---- */
/* fiber_spawn (f, e): a fiber that runs f, ready; e raised where the VM
   runs one fiber alone */
int fiber_spawn(VM *vm) {
    Fibers *s = &vm->shared->sched;
    if (!vm_fibers(vm)) return refuse(vm, 2);
    vm_expect_obj(vm, vm->stack[vm->sp - 2], K_CLOSURE, "closure for a fiber");
    if (vm->prog.suspends) vm_fatal(vm, "a program with suspensions runs no fibers");   /* (M10) */
    if (!s->used) fibers_begin(vm);
    size_t need;
    uint32_t start = isa_fiber_start(vm, &need);
    if (start == UINT32_MAX) vm_fatal(vm, "a fiber spawned in a program without <fiber start>");
    if (!s->bounded) {
        /* a context is kept in 32 bits */
        s->bounded = 1;
        size_t most = (size_t)UINT32_MAX / 9 * 8 * sizeof(Value);   /* (and the reserve, an eighth of it: runtime.c) */
        if (vm->stack_cap > UINT32_MAX) vm_limit(vm, "a stack of more than 32 GiB in a program that spawns fibers");
        if (vm->shared->stack_limit > most) vm->shared->stack_limit = most;
    }
    Fiber *f = fiber_new(vm, need > FIBER_STACK ? need : FIBER_STACK);
    /* (should this collect, the struct is no fiber's yet: FIBER_MADE) */
    Obj *o = vm_alloc_fields(vm, K_THUNK, THUNK_FIBER, 1);
    obj_fill_field(o, 0, fiber_word(vm, f));
    f->object = mk_ptr(o);
    f->rounding = vm->rounding;   /* its parent's (D54) */
    f->epoch = s->epoch;          /* newer than the snapshot of a cycle that marks */
    isa_fiber_frame(vm, f, start, vm->stack[vm->sp - 2]);
    fiber_touch(vm, f);
    s->live++;
    s->created++;
    ready(s, f);
    return answer(vm, 2, mk_ptr(o));
}

Fiber *fiber_wait_close(VM *vm, Obj *w) {
    Fiber *f = fiber_named(vm, w);
    if (f) obj_set_field(vm, w, 0, FIBER_GONE);
    return f;
}
/* the present wait of f over, if it has one, and what was given to it and
   not taken let go */
static void wait_over(VM *vm, Fiber *f) {
    if (!val_is_ptr(f->wait)) return;
    fiber_wait_close(vm, val_ptr(f->wait));
    f->wait = f->value = mk_unit();
    f->permit = 0;
}

/* fiber_end v, <fiber start>'s: the closure has returned v, which nothing
   reads, and the fiber is over */
int fiber_end(VM *vm) {
    Fibers *s = &vm->shared->sched;
    Fiber *me = vm->fiber;
    size_t need;
    if (me == s->first || vm->func != isa_fiber_start(vm, &need)) vm_fatal(vm, "fiber_end outside <fiber start>");
    obj_set_field(vm, val_ptr(me->object), 0, FIBER_GONE);
    wait_over(vm, me);
    fiber_save(vm, me);   /* its stack and handlers may have moved */
    fiber_dropped(vm, me);
    s->ended++;
    Fiber *f = next_ready(s);
    if (!f) deadlock(vm);
    return fiber_run(vm, f);
}

/* fiber_self () */
int fiber_self(VM *vm) { return answer(vm, 1, mk_ptr(fiber_object(vm, vm->fiber))); }

/* fiber_yield e: behind the fibers that are ready; e raised inside a
   foreign callback (D15), whether or not another is */
int fiber_yield(VM *vm) {
    Fibers *s = &vm->shared->sched;
    if (vm->callback_depth) return refuse(vm, 1);
    Fiber *f = next_ready(s), *me = vm->fiber;
    answer(vm, 1, mk_unit());
    if (!f) return 0;
    fiber_leaves(vm, me);
    ready(s, me);
    return fiber_run(vm, f);
}

/* fiber_park e: the value a fiber_unpark gave the fiber or, where none has,
   gives it later, the others running until then; e raised where it would
   wait inside a foreign callback (D15) */
int fiber_park(VM *vm) {
    Fibers *s = &vm->shared->sched;
    Fiber *me = vm->fiber;
    if (me->permit) {
        Value v = me->value;
        me->value = mk_unit();
        me->permit = 0;
        return answer(vm, 1, v);
    }
    if (vm->callback_depth) return refuse(vm, 1);
    Fiber *f = next_ready(s);
    if (!f) deadlock(vm);
    vm->sp--;   /* the value's place is where e was */
    fiber_leaves(vm, me);
    me->state = FIBER_PARKED;
    return fiber_run(vm, f);
}

/* fiber_unpark (f, v): v given to f -- to the park it waits in, and the
   fiber made ready, or to its next -- and true; false, and nothing done,
   where a value waits for it already or it has ended */
int fiber_unpark(VM *vm) {
    Fibers *s = &vm->shared->sched;
    Value v = vm->stack[vm->sp - 1], name = vm->stack[vm->sp - 2];
    if (!val_is_ptr(name) || !obj_is_fiber(val_ptr(name))) vm_fatal(vm, "expected fiber");
    Fiber *f = fiber_named(vm, val_ptr(name));
    if (!f || f->permit) return answer(vm, 2, mk_bool(0));
    if (f->state == FIBER_PARKED) {
        /* a cycle that marks takes a stack as it was when the cycle began */
        if (vm->view.marking) gc_fiber_shade(vm, f);
        f->stack[f->sp++] = v;
        fiber_touch(vm, f);
        ready(s, f);
    } else {
        f->value = v;
        f->permit = 1;
        if (f != vm->fiber) fiber_touch(vm, f);
    }
    return answer(vm, 2, mk_bool(1));
}

/* fiber_wait (): a new wait of the running fiber, whose present one it is
   from here on; the one before is over */
int fiber_wait(VM *vm) {
    Fiber *me = vm->fiber;
    if (!vm->shared->sched.used) fibers_begin(vm);
    Obj *o = vm_alloc_fields(vm, K_THUNK, THUNK_FIBER, 1);
    obj_fill_field(o, 0, fiber_word(vm, me));
    wait_over(vm, me);
    me->wait = mk_ptr(o);
    return answer(vm, 1, me->wait);
}

/* fiber_wait_park (w, (e, e')): the value given to w, at once or, where
   none was yet, once a fiber_wait_unpark gives it, the others running until
   then. e raised where w is not the running fiber's present wait, e' where
   it would wait inside a foreign callback (D15) */
int fiber_wait_park(VM *vm) {
    Fibers *s = &vm->shared->sched;
    Fiber *me = vm->fiber;
    Value w = vm->stack[vm->sp - 2];
    if (!val_is_ptr(w) || w != me->wait) return refuse_as(vm, 2, 0);
    if (me->permit) {
        Value v = me->value;
        me->value = me->wait = mk_unit();
        me->permit = 0;
        return answer(vm, 2, v);
    }
    if (vm->callback_depth) return refuse_as(vm, 2, 1);
    Fiber *f = next_ready(s);
    if (!f) deadlock(vm);
    vm->sp -= 2;   /* the value's place is where w was */
    fiber_leaves(vm, me);
    me->state = FIBER_PARKED;
    return fiber_run(vm, f);
}

/* fiber_wait_unpark (w, v): v given to the wait w -- to the park its fiber
   waits in, and the fiber made ready, or to the one it is to come to -- and
   true; false, and nothing done, where the wait is over */
int fiber_wait_unpark(VM *vm) {
    Fibers *s = &vm->shared->sched;
    Value v = vm->stack[vm->sp - 1], w = vm->stack[vm->sp - 2];
    if (!val_is_ptr(w) || !obj_is_fiber(val_ptr(w))) vm_fatal(vm, "expected a fiber's wait");
    Fiber *f = fiber_wait_close(vm, val_ptr(w));
    if (!f) return answer(vm, 2, mk_bool(0));
    if (f->state == FIBER_PARKED) {
        /* a cycle that marks takes a stack as it was when the cycle began */
        if (vm->view.marking) gc_fiber_shade(vm, f);
        f->stack[f->sp++] = v;
        f->wait = mk_unit();
        fiber_touch(vm, f);
        ready(s, f);
    } else {
        f->permit = 1;
        f->value = v;
        if (f != vm->fiber) fiber_touch(vm, f);
    }
    return answer(vm, 2, mk_bool(1));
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
int fiber_workers(VM *vm) {
    int n = 0;
    FOR_WORKERS(vm, w) n++;
    return answer(vm, 1, mk_int(n));
}

/* fiber_stat k: what the runtime counts of them, for tests and measures */
int fiber_stat(VM *vm) {
    const Fibers *s = &vm->shared->sched;
    uint64_t n;
    switch (val_int(vm->stack[vm->sp - 1])) {
    case 0: n = s->live + 1; break;        /* those that have neither ended nor been collected, the first among them */
    case 1: n = s->nready; break;
    case 2: n = s->created; break;
    case 3: n = s->ended; break;
    case 4: n = s->collected; break;
    case 5: n = s->switches; break;
    case 6: n = s->bytes; break;           /* the C heap's bytes that all but the first hold */
    case 7:                                /* the structs there are */
        n = 0;
        for (const Fiber *f = vm->shared->fibers; f; f = f->next) n++;
        break;
    case 8: n = sizeof(Fiber); break;
    case 9: n = vm->stack_cap; break;      /* the values of the running fiber's stack */
    default: n = 0; break;
    }
    return answer(vm, 1, mk_int((int64_t)n));
}

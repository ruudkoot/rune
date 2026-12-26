/* Fibers (docs/plans/concurrent-runtime/concurrent-runtime.md, M7;
   docs/runtime.md, Fibers): the threads of a program, which the runtime
   schedules on its one worker. A fiber is a struct of the C heap (Fiber,
   vm.h) that owns a value stack, and an object of the program's heap that
   names it:

     a K_THUNK of state THUNK_FIBER and one field, an immediate: FIBER_FIRST
     for the fiber the program begins with, whose struct is the VM's; the
     address of the struct, its low bit set, for one that was spawned; and
     FIBER_GONE once that one ended.

   A wait of a fiber (fiber_wait) is an object of the same form, which
   names the fiber too, until a value is given to the wait, the fiber
   begins another or it ends: FIBER_GONE then (fiber_wait_close).

   No table keeps a fiber alive (D13): the collector's roots are the one
   that runs, those of the run queue and the first; of another, parked, the
   stack is taken where its object is reached, and one whose object is not
   is garbage, the stack and the struct freed (runtime/gc/fibers.c).

   The invariant of the switch (tests/concurrency/models/Suspend.pml):
   nothing makes a fiber runnable before its context is saved. */
#ifndef RUNE_FIBER_H
#define RUNE_FIBER_H

#include "vm.h"

/* A fiber is FIBER_PARKED in a park alone, where the value it waits for has
   its place on the fiber's stack, and who gives one puts it there. One that
   something else keeps from running is in a state of its own, whatever that
   is -- FIBER_WAITS, where it is a suspension's value, whose place is made
   as it comes: it may have begun a wait and handed it on before, and a value
   given to that meanwhile is kept with the fiber (value, permit), as for one
   that runs, until it parks. */
enum { FIBER_RUNS = 0,      /* the worker's (vm->fiber) */
       FIBER_READY,         /* in the run queue */
       FIBER_PARKED,        /* in its present wait (fiber_wait_park, fiber_wait_until) */
       FIBER_WAITS,         /* for a suspension another evaluates (vm_enter_slow) */
       FIBER_ASKS,          /* in an operation, or asleep: what it waits for comes from outside the program */
       FIBER_ENDED,         /* a struct with no fiber: kept for the next spawn */
       FIBER_MADE };        /* one taken for a spawn, which has no fiber yet */

#define FIBER_GONE mk_imm(0)
#define FIBER_FIRST mk_imm(1)
static inline Value fiber_word(const VM *vm, const Fiber *f) {
    return f == vm->shared->sched.first ? FIBER_FIRST : (Value)(uintptr_t)f | 1;
}
/* the fiber an object names, NULL where it has ended */
static inline Fiber *fiber_named(const VM *vm, const Obj *o) {
    Value w = obj_field(o, 0);
    return w == FIBER_GONE ? NULL : w == FIBER_FIRST ? vm->shared->sched.first : (Fiber *)(uintptr_t)(w - 1);
}
static inline int obj_is_fiber(const Obj *o) { return obj_kind(o) == K_THUNK && obj_contag(o) == THUNK_FIBER; }

/* The context of the fiber that runs written to f, and f's made the VM's:
   the fields of FIBER_RUNNING alone. fiber_run (fiber.c) makes the rest
   again; the walks of the stacks that wait (fibers.c, isa_regs.c) put back
   what they found. A stack of a program with fibers is no longer than 32
   bits count (fiber_spawn sees to it). */
static inline void fiber_save(const VM *vm, Fiber *f) {
#define X(type, kept, name) f->name = (kept)vm->name;
    FIBER_RUNNING(X)
#undef X
}
static inline void fiber_load(VM *vm, const Fiber *f) {
#define X(type, kept, name) vm->name = f->name;
    FIBER_RUNNING(X)
#undef X
}

/* A fiber that waits for a suspension has two values on its stack above its
   registers: the suspension, whose place is the value's when it comes, and
   the word that was in the suspension's field 0 when nobody waited for it
   (value.h, thunk_owned): who evaluates it, or lazy ML's function. Those
   that wait for the same one are a chain through Fiber.queue, the last that
   came first, which the suspension's field 0 names. */
static inline Value fiber_waits_word(const Fiber *f) { return f->stack[f->sp - 1]; }

/* The list of the fibers whose stacks a minor collection takes (D40), all
   of whose others hold nothing young: a fiber is put on it as it leaves the
   worker, as it is made and as it is given a value, and the collection
   empties it. The one that runs is taken without it. */
void fiber_touched(VM *vm, Fiber *f);
static inline void fiber_touch(VM *vm, Fiber *f) { if (!f->touched) fiber_touched(vm, f); }

/* the bytes of fibers' stacks and structs under which none asks for a
   collection (fiber.c, fiber_new; gc/fibers.c, gc_fibers_sweep) */
#define FIBER_BYTES_LEAST ((size_t)16 << 20)

/* ---- fibers that wait for what is outside the program ----
   A primitive that may have to wait is called by PRIMPUSH (the effect
   Switches of src/isa/isa.sml; prim_switches, generated), after which the
   frame that called may wait as one that made a call does: what is live in
   it there is what is live at the RESULT (register/live.c).

   It asks fiber_may_wait. Where that says no it waits in place, as it does
   in a program without fibers. Where it says yes it tries without waiting
   and, where that is not to be had yet, gives an operation (io_ops.h) to
   fiber_waits. 0: that is over already, and the primitive goes on with it.
   Anything else is what the primitive returns at once: its arguments stay
   on the fiber's stack, another fiber runs, and once the operation is over
   the primitive is called again, fiber_answer giving it the record, which
   is the primitive's to free. Nothing else of the first call is kept. It is
   not called again where the user's interrupt ended the operation before
   anything came of it: `drop`, if the record has one, gives back then what
   the primitive left in it. */
static inline int fiber_may_wait(const VM *vm) { return vm->shared->sched.bounded && !vm->callback_depth; }
/* a record for fiber_waits; the end of the run where there is no memory */
struct IoOp *fiber_op(VM *vm, int kind, int64_t room);
int fiber_waits(VM *vm, int prim, struct IoOp *op);
/* the same for something that nothing tells of: prim is called again in ns
   nanoseconds, without a record */
int fiber_waits_for(VM *vm, int prim, int64_t ns);
/* the operation the primitive waited for, or NULL where it is called for the
   first time. To be asked first of all */
struct IoOp *fiber_answer(VM *vm);
/* the same for what is not over when an operation is, but when enough of it
   is: the fiber stands in the line l until fiber_line_over says that `mark`
   was reached, or more, and prim is called again, without a record. The
   marks of a line do not fall. Each fiber is told in its io_errno how it
   went, by the e it is given, 0 for well */
int fiber_waits_in(VM *vm, int prim, FiberLine *l, uint64_t mark);
void fiber_line_over(VM *vm, FiberLine *l, uint64_t mark, int e);
/* in the child of a fork: nobody brings here what those in l wait for */
void fiber_line_lost(VM *vm, FiberLine *l);
/* a record whose data may lie in the heap (IoOp.pin) */
void fiber_op_free(VM *vm, struct IoOp *op);
/* prim waits until one of n descriptors, n > 0, is as is asked of it: the ith
   is h[i], for events[i] (NET_EV_READ, NET_EV_WRITE, NET_EV_PRI); or until
   `deadline`, which the record that it is called again with has too. What is
   so then it asks the system itself, but that where the record's result is
   -EBADF the one of the number `mode` was closed meanwhile, and its
   descriptor may be another's by now. 0: at least one is so by now, or its
   deadline has passed, and prim asks at once */
int fiber_waits_any(VM *vm, int prim, const int *h, const int *events, int n, int64_t deadline);
/* whether the primitive is called again, for those that have no record */
static inline int fiber_came(const VM *vm) { return vm->shared->sched.coming; }
/* An operation that is no fiber's but a file's: it is submitted, and once it
   is over file_heard is told. 1: it is over already, and nothing is told */
int fiber_file_submits(VM *vm, OpenFile *f, struct IoOp *op);
/* the thread waits, for something that may not wait as its fiber alone:
   until something has come from outside, which is seen to */
void fiber_hears(VM *vm);
/* Whether a read or a write of descriptor fd that would have to wait is one
   that its fiber waits for: not of a file or a directory, which wait for the
   disk alone and are read and written in place, nor where the program has
   asked the descriptor not to wait */
int fiber_fd_waits(VM *vm, int fd);
/* Fiber.again: the primitive, from 1; and that the user's interrupt is to be
   raised as the fiber comes back, or is to wait for it at its next poll */
enum { AGAIN_PRIM = 0x3FFF, AGAIN_POLL = 0x4000, AGAIN_CUT = 0x8000 };
/* so many turns pass between two looks at the context while fibers are ready */
#define FIBER_LOOK 61

/* the worker's context (VM.io), made if there is none. vm_io: NULL, and C's
   errno, where it is not to be had; fiber_io ends the run then */
struct Io *vm_io(VM *vm);
struct Io *fiber_io(VM *vm);
/* h closed where an operation that waits has used it, so that what waits on
   it ends, and no number is another's that the runtime still knows: 1, and
   the system's answer or -errno. 0: the caller's to close */
int fiber_close_known(VM *vm, int h, int64_t *result);
/* a descriptor closed, by that or by sys_close_fd, whose answer it gives:
   whatever closes one that the program may have named closes it here */
int fiber_close_fd(VM *vm, int fd);
/* in the child of a fork: what fibers waited for in the parent's operations
   nobody brings them here, and no alarm is set */
void fiber_forked(VM *vm);
/* and given back as the VM is released, but for a call that a helper is in */
void fiber_io_release(VM *vm);
/* the user's interrupt came: for its handler (sys_interrupt_catch) */
void fiber_interrupted(void *vm);
/* the bodies of time_sleep and posix_alarm */
int fiber_sleep(VM *vm, int64_t microseconds);
int64_t fiber_alarm(VM *vm, int64_t seconds);
/* the program is about to be replaced by another (posix_exec), whose alarm
   the system has to keep */
void fiber_alarm_given(VM *vm);

#ifdef RUNE_FIBER_TURNS
/* bin/runevm-turns, a VM for the tests alone: from the first spawn on a
   fiber gives the worker to the next that is ready at every second poll --
   a call, an ENTER, a jump back -- and goes on later from that instruction,
   len bytes long, begun again. So a program meets another's turn wherever
   there is a poll, where runevm's fibers give way where they ask to alone.
   0: it goes on. Compiled code leaves for the interpreter at each of its
   polls (INTERRUPT_TURN), whose own poll counts it and whose loop then does
   that instruction: a call's poll in the code begins the call again. */
int fiber_turn(VM *vm, uint32_t len);
#endif

/* the primitives' bodies, for prims.c */
int fiber_spawn(VM *vm);
int fiber_end(VM *vm);
int fiber_self(VM *vm);
int fiber_yield(VM *vm);
int fiber_local(VM *vm);
int fiber_local_set(VM *vm);
int fiber_workers(VM *vm);
int fiber_stat(VM *vm);
int fiber_wait(VM *vm);
int fiber_wait_park(VM *vm);
int fiber_wait_unpark(VM *vm);
int fiber_wait_until(VM *vm);
int fiber_lock_try(VM *vm);
int fiber_lock_take(VM *vm, int prim);
int fiber_lock_give(VM *vm);

/* The wait w over: the fiber that it was a wait of, or NULL where it was
   over already. Whatever ends a wait ends it here and has won it where a
   fiber comes back; nothing else writes the word */
Fiber *fiber_wait_close(VM *vm, Obj *w);

/* the stack of a fiber that ended or was found dead given back, and the
   struct kept for the next spawn or freed */
void fiber_dropped(VM *vm, Fiber *f);
/* after compiled code's own switch: what the polls read (fiber_run) */
void fiber_polls(VM *vm);
/* every fiber's memory, as the VM is released */
void fibers_release(VM *vm);

/* Each stack that waits, its context the VM's while fn runs, and then the
   running fiber's again (runtime/gc/fibers.c) */
typedef struct FiberWalk {
    Fiber *runs;
    uint64_t top_live;
    const void *top_frame, *verify_frame;
    struct CallbackScope *scope;
    int room;
} FiberWalk;
void fiber_walk_begin(VM *vm, FiberWalk *w);
void fiber_walk_in(VM *vm, Fiber *f);
void fiber_walk_out(VM *vm, Fiber *f);
void fiber_walk_end(VM *vm, const FiberWalk *w);

#endif

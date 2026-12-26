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
       FIBER_PARKED,        /* in its present wait (fiber_wait_park), or in fiber_park */
       FIBER_WAITS,         /* for a suspension another evaluates (vm_enter_slow) */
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

/* The primitives, called by PRIMPUSH, after which the frame that called
   may wait as one that made a call does (register/live.c): what is live in
   it there is what is live at their RESULT */
static inline int prim_switches(int prim) {
    return prim == PRIM_fiber_yield || prim == PRIM_fiber_park || prim == PRIM_fiber_wait_park;
}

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
int fiber_park(VM *vm);
int fiber_unpark(VM *vm);
int fiber_local(VM *vm);
int fiber_local_set(VM *vm);
int fiber_workers(VM *vm);
int fiber_stat(VM *vm);
int fiber_wait(VM *vm);
int fiber_wait_park(VM *vm);
int fiber_wait_unpark(VM *vm);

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

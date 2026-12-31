/* Fibers (docs/plans/concurrent-runtime/concurrent-runtime.md, M7;
   docs/runtime.md, Fibers): the threads of a program, which the runtime
   schedules on its worker, or on several (world.h). A fiber is a struct of the C heap (Fiber,
   vm.h) that owns a value stack, and an object of the program's heap that
   names it:

     a K_THUNK of state THUNK_FIBER and one field, an immediate: FIBER_FIRST
     for the fiber the program begins with, whose struct is the VM's; the
     address of the struct, its low bit set, for one that was spawned; and
     FIBER_GONE once that one ended.

   A wait of a fiber (fiber_wait) is an object of the same form, which
   names the fiber too, until a value is given to the wait, the fiber
   begins another or it ends: FIBER_GONE then (fiber_wait_close; of several
   workers, parking.h).

   No table keeps a fiber alive (D13): the collector's roots are the one
   that runs, those of the run queue and the first; of another, parked, the
   stack is taken where its object is reached, and one whose object is not
   is garbage, the stack and the struct freed (runtime/gc/fibers.c).

   The invariant of the switch (tests/concurrency/models/Suspend.pml):
   nothing makes a fiber runnable before its context is saved. Of several
   workers the scheduler keeps it: a fiber that is made ready while its worker
   has it is in no queue before that lets go of it (scheduler.h). */
#ifndef RUNE_FIBER_H
#define RUNE_FIBER_H

#include "vm.h"

/* A fiber is FIBER_PARKED in a park alone, where the value it waits for has
   its place on the fiber's stack, and who gives one puts it there. One that
   something else keeps from running is in a state of its own, whatever that
   is -- FIBER_WAITS, where it is a suspension's value, whose place is made
   as it comes: it may have begun a wait and handed it on before, and a value
   given to that meanwhile is kept with the fiber (value, permit), as for one
   that runs, until it parks. Of several workers it is kept so whatever the
   fiber does, whose stack is its own to write (parking.h). */
enum { FIBER_RUNS = 0,      /* the worker's (vm->fiber) */
       FIBER_READY,         /* in the run queue: made, or what it waited for came, or a poll ended its turn */
       FIBER_YIELDS,        /* in the run queue, from its yield, which an interrupt ends */
       FIBER_PARKED,        /* in its present wait (fiber_wait_park, fiber_wait_until) */
       FIBER_WAITS,         /* for a suspension another evaluates (vm_enter_slow) */
       FIBER_ASKS,          /* in an operation, or asleep: what it waits for comes from outside the program */
       FIBER_PAUSES,        /* until an interrupt comes for it, masked or not (fiber_pause) */
       FIBER_ENDED,         /* a struct with no fiber: kept for the next spawn */
       FIBER_MADE };        /* one taken for a spawn, which has no fiber yet */

#define FIBER_GONE mk_imm(0)
#define FIBER_FIRST mk_imm(1)
#define FIBER_HELD mk_imm(2)   /* another worker interrupts it at this moment (parking.h): no worker is stopped meanwhile */
static inline Value fiber_word(const VM *vm, const Fiber *f) {
    return f == vm->shared->sched.first ? FIBER_FIRST : (Value)(uintptr_t)f | 1;
}
static inline Fiber *fiber_by(const VM *vm, Value w) {
    return w == FIBER_GONE ? NULL : w == FIBER_FIRST ? vm->shared->sched.first : (Fiber *)(uintptr_t)(w - 1);
}
/* the fiber an object names, NULL where it has ended */
static inline Fiber *fiber_named(const VM *vm, const Obj *o) { return fiber_by(vm, obj_field(o, 0)); }
/* The cycle that marks has the fiber already, or needs not have it: whoever
   finds that it has comes after the walk of its stack. A marker beside the
   fibers may be asking meanwhile, by a name that it read before the fiber that
   had this struct ended (gc/beside.c) */
static inline void fiber_has_epoch(Fiber *f, uint32_t epoch) {
#if defined(__GNUC__)
    __atomic_store_n(&f->epoch, epoch, __ATOMIC_RELEASE);
#else
    f->epoch = epoch;
#endif
}
static inline int fiber_due(const VM *vm, const Fiber *f) {
#if defined(__GNUC__)
    return __atomic_load_n(&f->epoch, __ATOMIC_ACQUIRE) != vm->shared->sched.epoch;
#else
    return f->epoch != vm->shared->sched.epoch;
#endif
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

/* Fibers.bytes, which every worker's stack adds to where it grows */
static inline void fibers_bytes(VM *vm, size_t more) {
#if defined(__GNUC__)
    if (vm->shared->world) { (void)__atomic_fetch_add(&vm->shared->sched.bytes, more, __ATOMIC_RELAXED); return; }
#endif
    vm->shared->sched.bytes += more;
}
static inline size_t fibers_held(const Fibers *s) {
#if defined(__GNUC__)
    return __atomic_load_n(&s->bytes, __ATOMIC_RELAXED);
#else
    return s->bytes;
#endif
}

/* A FIBER OF ONE THREAD (Fiber.bound; Fiber.bound of the library; D15): the
   thread it runs on is the process's first, or one that is there for it and
   runs no other. Among several workers the first is worker 0's, and the
   other that of a worker of its own, which has a number beyond theirs
   (world_lone); in a program of one worker there is one thread, and this
   says what the program asked for and no more. A fiber that is bound is
   none of the scheduler's queues': its worker has a list of such (Worker.
   bound), so that nobody else takes it */
#define BOUND_MAIN 1
#define BOUND_OWN(number) (2 + (number))
static inline int bound_place(int bound) { return bound < 2 ? bound : 2; }   /* as fiber_bind has it */
static inline int bound_number(int bound) { return bound < 2 ? 0 : bound - 2; }
/* those that are ready, while the world is stopped (scheduler.h, sched_each) */
void fiber_bound_each(const VM *vm, void (*each)(void *of, SchedTask *t), void *of);

/* The list of the fibers whose stacks a minor collection takes (D40), all
   of whose others hold nothing young: a fiber is put on it as it leaves the
   worker, as it is made and as it is given a value, and the collection
   empties it. The one that runs is taken without it. */
void fiber_touched(VM *vm, Fiber *f);
void fiber_list(VM *vm, FiberList *l, Fiber *f);
static inline void fiber_touch(VM *vm, Fiber *f) {
#if defined(__GNUC__)
    if (__atomic_load_n(&f->touched, __ATOMIC_RELAXED)) return;
#else
    if (f->touched) return;
#endif
    fiber_touched(vm, f);
}

/* What is counted of the fibers, all workers' together: exact while none of
   them counts, as in a stop */
FiberCounts fibers_counted(const VM *vm);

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
   not called again where an interrupt ended the operation before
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
/* Those that wait in prim, for whom its argument k, counted from the last, is
   `of`: their waits are over, and it is called again with `now` in its place */
void fiber_asks_again(VM *vm, int prim, size_t k, Value of, Value now);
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
static inline int fiber_came(const VM *vm) { return vm->coming; }
/* An operation that is no fiber's but a file's: it is submitted, and once it
   is over file_heard is told. 1: it is over already, and nothing is told */
int fiber_file_submits(VM *vm, OpenFile *f, struct IoOp *op);
/* the thread waits, for something that may not wait as its fiber alone:
   until something has come from outside, which is seen to */
void fiber_hears(VM *vm);
/* a worker of several asleep in its context, others at work meanwhile, until
   something comes there: what has come seen to (world.h). And the first thing
   that such a worker does: the fiber that it is to run waited for, and made the
   one that runs. And how it sleeps and is woken, for the scheduler, whose
   `of` is the World */
void fiber_serves(VM *vm);
void fiber_worker(VM *vm);
extern const SchedCalls fiber_calls;
/* The running fiber ends the program in order (files_end): the user's interrupt
   is for it from here on, whoever asked for it last, since the end is what
   the user would wait for. And its last wait, for what the files were given,
   which that interrupt and the program's alarm end, though the fiber be
   masked, but no other fiber's, which comes too late; once it is over
   nothing interrupts the fiber any more */
void fiber_ends_program(VM *vm);
void fiber_ends_waits(VM *vm);
void fiber_ends_waited(VM *vm);
/* what is over by now, and what the files go on with by that, without a wait */
void fiber_hears_over(VM *vm);
/* what is over in the context of the worker k, which is in C and stays there:
   the world is stopped by the caller, who has the scheduler's lock, and what
   becomes ready is his. How much it was, and in *comes when the next of its times is */
size_t fiber_hears_for(VM *vm, VM *k, int64_t *comes);
/* Whether a read or a write of descriptor fd that would have to wait is one
   that its fiber waits for: not of a file or a directory, which wait for the
   disk alone and are read and written in place, nor where the program has
   asked the descriptor not to wait */
int fiber_fd_waits(VM *vm, int fd);
/* A read of a file for which the page cache has not all of the bytes would
   hold the worker until the disk has brought them. Where there is a ring
   that brings them (the roadmap's D30), the fiber gives it a read of the same
   place, and what that reads nobody looks at. Once it is over the bytes are
   cached, and the fiber reads them where the descriptor stands, as ever. So
   two who read by one descriptor get each other's bytes no more than in
   place, and a fiber that is interrupted meanwhile has taken nothing. Where
   the bytes are not cached even then, they are read in place.
     fiber_fetches: whether files are read so; not with another backend, nor
   under --slice, where no turn may hang on what is cached. Of what is no file
   (sys_desc_kind) nobody fetches anything: it would have been read.
   fiber_fetch: the operation, for n bytes from `at` on, or FETCH_MOST where
   those are more: of a file that is larger than what the system keeps the
   first would be gone again before they were read */
enum { FETCH_MOST = 1048576 };
int fiber_fetches(VM *vm);
struct IoOp *fiber_fetch(VM *vm, int fd, int64_t at, int64_t n);
/* print's wait, which adds no instruction to it and no test: what it was
   given is the file's, and where the file is then more than a buffer behind,
   the fiber waits for room at its next poll (fiber_asked) */
void fiber_waits_soon(VM *vm);
/* Fiber.again: the primitive, from 1; that the wait was a poll's, which had
   the VM take its instruction back; that C's errno is to be what it was
   (Fiber.kept_errno); and that an interrupt is raised as the fiber comes back.
   Of several workers a park and a yield are something to come back to as well
   (AGAIN_WAIT, and in the primitive's place which of them: a park, one until
   a time, a yield; waited, fiber.c) */
enum { AGAIN_PRIM = 0x0FFF, AGAIN_WAIT = 0x1000, AGAIN_POLL = 0x2000, AGAIN_ERRNO = 0x4000, AGAIN_CUT = 0x8000 };
static inline int again_prim(unsigned again) { return again & AGAIN_WAIT ? 0 : (int)(again & AGAIN_PRIM); }
/* whether what it comes back to is its present wait's end */
enum { WAIT_PARKS = AGAIN_WAIT, WAIT_UNTIL, WAIT_YIELDS };
static inline int again_parks(unsigned again) { again &= ~(unsigned)AGAIN_CUT; return again == WAIT_PARKS || again == WAIT_UNTIL; }
/* so many turns pass between two looks at the context while fibers are ready */
#define FIBER_LOOK 61

/* the worker's context (VM.io), made if there is none. vm_io: NULL, and C's
   errno, where it is not to be had; fiber_io ends the run then */
struct Io *vm_io(VM *vm);
struct Io *fiber_io(VM *vm);
/* h closed where an operation that waits has used it, so that what waits on
   it ends, and no number is another's that the runtime still knows: 1, and
   the system's answer or -errno. 0: the caller's to close */
int fiber_close_known(VM *vm, int h, int with, int64_t *result);
/* a descriptor closed, by that or by sys_close_fd, whose answer it gives:
   whatever closes one that the program may have named closes it here */
int fiber_close_fd(VM *vm, int fd);
/* in the child of a fork: the fiber that asked for it is the program's first
   there, and alone (D52), and no alarm is set. ends: what is to be called as
   that one ends, where it was spawned: what the program does at its end */
void fiber_forked(VM *vm);
void fiber_ends(VM *vm, Value ends);
/* v, the exception that ends a program of several workers, kept with the
   running fiber, where a collection finds it (Fiber.value) */
void fiber_keeps(VM *vm, Value v);
/* whether another fiber than the running one is there, which an image does not
   hold: the unreachable collected first */
int fiber_others(VM *vm);
/* and given back as the VM is released, but for a call that a helper is in */
void fiber_io_release(VM *vm);
/* the user's interrupt came: for its handler (sys_interrupt_catch) */
void fiber_interrupted(void *vm);
/* A wait in place that any signal ends begins, or is over: what it looks at
   (sys_poll's interrupt), which says that the user's interrupt has come for
   this fiber; for the only worker, that it has come, and NULL where the mask
   holds it */
const volatile int *fiber_rests(VM *vm, int begins);
/* and was found, by a poll or a wait of the running fiber that it ended:
   given to the fiber it is for, where that is another (D53) */
void fiber_interrupt_given(VM *vm);
static inline void fiber_interrupt_found(VM *vm) {
    const VM *first = vm->shared->workers;
    if ((vm_asked(first) & 1) && (fiber_told(&vm->shared->sched.catches) != vm->fiber || vm != first)) fiber_interrupt_given(vm);
}
/* the bodies of time_sleep, posix_pause and posix_alarm */
int fiber_sleep(VM *vm, int64_t microseconds);
int fiber_pause(VM *vm);
int64_t fiber_alarm(VM *vm, int64_t seconds);
/* the program is about to be replaced by another (posix_exec), whose alarm
   the system has to keep */
void fiber_alarm_given(VM *vm);

/* ---- preemption (D10) ----
   A poll -- of a call, an ENTER, a jump back -- may give the worker to the
   next fiber that is ready, the running one going behind them, to go on
   later from the poll's instruction, len bytes long, begun again (0 of
   native code made ahead of time, which goes on behind it). Nowhere
   else is a fiber taken from the worker: what a function returns besides its
   first result travels in globals from its RET to its caller's reads
   of them, and no poll falls between.
   1: another fiber runs, the VM where that one goes on. 0: the running one
   goes on, nobody else being ready, or C's frames of a callback being
   on the worker's stack (D15).

   A poll does so for one of two reasons. As a rule the monitor asks for it
   (monitor.c), each quantum of a clock, by a bit of VM.interrupt, which
   every poll reads as it is: nothing is added to what runs, and where a
   program switches is another place in every run.

   Under --slice=N, the deterministic schedule, a poll does so once the
   fiber has run N instructions since it was given the worker (VM.slice_end):
   the interpreter's loop for it asks at each (runtime/register/loop_words.h,
   SLICE_OVER), and compiled code asks as the instruction begins, where its
   count is exact, and leaves the instruction to that loop
   (runtime/register/jit/compile.c, SLOW_SLICE). So a program makes the same
   switches on every engine and in every run. But for a run with native code
   made ahead of time, which counts no instructions: there N polls are a
   slice (Fibers.polls), each asking for the next, the same ones in every
   run. */
int fiber_turn(VM *vm, uint32_t len);
void fiber_mask_goes(VM *vm);   /* the running fiber's mask goes, the end of whose turn was put off (PENDING_TURN) */
/* rt_alone: no other fiber runs until the same with 0: the world stopped,
   and no turn given. What is so already stays so */
void fiber_alone(VM *vm, int alone);
/* A poll of which something was asked: the same, for the monitor; and before
   it the wait that a print left to the fiber's next poll, whether another
   fiber is ready or not: 1 too, and 2 where an interrupt was raised in place
   of the wait. */
int fiber_asked(VM *vm, uint32_t len);
/* a slice begins with the instruction after `instructions` */
static inline void fiber_slice(VM *vm) {
    if (vm->shared->slice) vm->slice_end = vm->instructions + vm->shared->slice;
}
/* the least slice that lets a fiber on: at one instruction it would give way
   at the poll it came back to, for ever */
#define FIBER_SLICE_LEAST 2

/* the monitor started, where the program is to have one; and stopped, once
   it writes nothing more. In the child of a fork its thread is not there.
   The one worker is about to sleep, or is awake again: the monitor need not
   look meanwhile */
typedef struct Monitor Monitor;
void fiber_monitor_start(VM *vm);
void fiber_monitor_stop(VM *vm);
void fiber_monitor_forked(VM *vm);
void fiber_monitor_asleep(Monitor *m);
void fiber_monitor_awake(Monitor *m);
/* the same of several workers, for whom the monitor asks itself whether they
   all sleep (sched_asleep): called by each that sched_next has given anything,
   a fiber or NULL */
void fiber_monitor_looks(Monitor *m);
/* the monitor, NULL where there is none: whole where a worker finds it, though another's spawn starts it meanwhile, as the first one after a restore does */
static inline Monitor *fiber_monitor(const Fibers *s) {
#if defined(__GNUC__)
    return __atomic_load_n(&s->monitor, __ATOMIC_ACQUIRE);
#else
    return s->monitor;
#endif
}

/* the primitives' bodies, for prims.c */
int fiber_spawn(VM *vm);
int fiber_end(VM *vm);
int fiber_self(VM *vm);
int fiber_yield(VM *vm);
int fiber_local(VM *vm);
int fiber_local_set(VM *vm);
int fiber_workers(VM *vm);
int fiber_bind(VM *vm);
int fiber_stat(VM *vm);
int fiber_wait(VM *vm);
int fiber_wait_park(VM *vm);
int fiber_wait_unpark(VM *vm);
/* fiber_wait_park of one of several workers, for compiled code: whether the running fiber may park at the wait w at once, or
   the primitive has to say what is wrong, that the value is there or what happens (--events); and then that done, its wait not
   on the stack: the fiber goes on at `landing` (Fiber.at) */
static inline int fiber_may_park(const VM *vm, Value w) {
    const Fiber *me = vm->fiber;
#if defined(__GNUC__)
    int permit = __atomic_load_n(&me->permit, __ATOMIC_RELAXED);
#else
    int permit = me->permit;
#endif
    return w == me->wait && val_is_ptr(w) && !permit && !vm->callback_depth && !me->bound && !vm->events;
}
int fiber_parks(VM *vm, const void *landing);
int fiber_wait_until(VM *vm);
int fiber_interrupt(VM *vm);
int fiber_lock_try(VM *vm);
int fiber_lock_take(VM *vm, int prim);
int fiber_lock_give(VM *vm);
/* for the image that a child is made of: the words of the locks that others
   wait for say whose each is, as where nobody waits, and then, alone 0, are
   again what they were */
void fiber_locks_alone(VM *vm, int alone);

/* The wait w over: the fiber that it was a wait of, or NULL where it was
   over already. Whatever ends a wait ends it here and has won it where a
   fiber comes back; nothing else writes the word. (Of several workers that is
   one exchange, wait_won in fiber.c) */
Fiber *fiber_wait_close(VM *vm, Obj *w);

/* the stack of a fiber that ended or was found dead given back, its struct
   that of no fiber: for the next spawn, or to be freed */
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

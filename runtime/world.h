/* The workers of a program that has several (runevm --workers=N; docs/runtime.md,
   Workers; docs/plans/concurrent-runtime/concurrent-runtime.md, M16): N
   threads of the system, each with a VM of its own over the one VMShared,
   that run the fibers of one program over one heap.

   A program of one worker has no world (VMShared.world is NULL), and
   nothing here costs it more than that question where C comes by anyway:
   its loops are its own (register/interp.c), and so are its accesses
   (value.h, RUNE_ONE_WORKER).

   THE STOP. What needs the world still -- a collection, the program's end,
   an image, a fork -- stops it: world_stop, and world_go once it is done.
   A worker is outside (Worker.outside) where the others may do what they
   like with the heap and with its VM: at a safepoint, asleep with no fiber
   to run, waiting for a lock, or in a call of the system's. Everywhere else
   it is inside, and a stop waits until it comes to the next of those places,
   which is a poll, an allocation that its piece of the nursery has no room
   for, or a primitive that touches more than the heap.

   THE WATCHDOG. A worker that is outside for long and not in its context --
   in a call of foreign code, or waiting for one -- runs no fiber, hears nothing of what its
   fibers wait for, and does not know of it. The monitor finds that it left
   two requests for a turn standing, and another worker hears for it, with the world
   stopped (world_watch; fiber_hears_for).

   Two words are between a worker and who stops the world: the request, one
   for all, and `outside`, one a worker. Each side writes its own and then
   reads the other's, with a full barrier between (Dekker's), so that never
   do both go on. It is the model tests/concurrency/models/Stop.tla in its
   form `dekker`, whose five rules each hold a line of world.c:
     1. who comes back tests the request after it has said that it is inside;
     2. who waited at a safepoint comes back by that same test, since the
        next stop may have begun;
     3. who loses the race to stop the world is outside while it waits;
     4. a worker clears what asks its polls before it says that it is
        outside, never after;
     5. what is done for a worker while it is stopped -- its fiber's context
        saved and loaded, its room in the nursery taken -- is done while the
        request stands.

   THE QUEUES. Which fiber a worker runs next, and how one that has none
   sleeps and is woken, is scheduler.h's: each worker has queues of its own,
   and takes from the others' where they are empty.

   THE LOCKS beside it. The scheduler's (world_take) holds whoever touches
   what the fibers and the primitives of the system share -- the operations
   and the times, the lines, the files -- from its entry to its end, but for
   the calls in C that give it back. A spawn, a park, what wakes it, a yield,
   a turn and the end of a fiber do without (parking.h). Who waits for it is
   outside; who has it may be stopped with it, since who stops the world
   never asks for it then. Foreign code's (world_foreign_take) is taken before
   it where both are, and held for as long as the code of the program's own
   runs, callbacks and all. The heap's (heap_take) covers the large objects
   and the chunks, for a few instructions; who has it neither waits nor
   stops. So does who has that of the lists of fibers and of the handles
   (World.lists), with which no other is taken and nobody ends the program:
   that stops the world, and gives back the heap's alone (world_ends). And the
   JIT's (JitProgram.compiling), which nobody waits for: who has it compiles
   one function, takes no other lock and comes to no safepoint, so that
   nobody has it in a stop. */
#ifndef RUNE_WORLD_H
#define RUNE_WORLD_H

#include "vm.h"
#include "fiber.h"
#include "sys/sys.h"

/* Whether this build can have several: x86-64 with the system's threads
   (D4: a machine whose memory is weaker waits for what the models say of it) */
#ifndef RUNE_WORKERS
#if defined(__x86_64__) && defined(__GNUC__)
#define RUNE_WORKERS 1
#else
#define RUNE_WORKERS 0
#endif
#endif
#define WORKERS_MOST 256

/* What a worker among several has of its own, beside its VM */
typedef struct Worker {
    /* read by the others at any time, by atomic accesses */
    int outside;             /* a stop need not wait for it */
    int waits;               /* it waits for the end of a stop, or has not come inside again since */
    char apart[120];
    /* its own */
    struct World *world;     /* VMShared.world, which is another for a moment while an image takes the place of all that is shared:
                                for a worker that is outside */
    int number;              /* from 0, the program's first; of a worker of one fiber's own (`lone`) it is World.n or more */
    int lone;                /* the scheduler does not know it: it runs the one fiber that is bound to it (world_lone) */
    int held;                /* how many times it has taken the scheduler's lock */
    int heap_held;
    int foreign;             /* how many times it has taken foreign code's */
    int keeps;               /* it keeps the scheduler's while it writes a file, which it else gives back (runtime/files.c) */
    int late;                /* the program ended while it was in C with a file: it retires once it is done with that (world_give) */
    SysThread *thread;       /* NULL: the process's first */
    Fiber nobody;            /* the fiber it runs while it has none */
    /* the fibers that are bound to its thread and ready (fiber.h, BOUND_MAIN): as anybody puts them, the last first: atomic;
       and as it has taken them from there, in their order */
    Fiber *bound, *mine;
    int ends;                /* of a lone one: it is to end, its fiber having left it, or being none any more; and it has: atomic */
    int over;
    int awake;               /* ... and it runs its fiber (World.awake) */
    /* under the scheduler's lock */
    int hearing;             /* what becomes ready is what its context brought (hear, fiber.c): behind the fibers that are */
    int retired;             /* the program has ended (world_retires) */
    Fiber *left;             /* ... and the fiber that it ran then, which is there still, in the middle of what it did: a root */
    size_t went;             /* --gc-stress: how often it went into C or stopped the world; and whether it collects for that */
    int stressed;
    int hears;               /* its fiber waits in place for what another's context may bring (fiber_hears) */
    volatile int rests;      /* its fiber waits in place for what any signal ends (fiber_rests): 2, and 3 once the user's interrupt has come
                                for that fiber. Atomic */
    int in_context;          /* outside, and at work in its context (1), or asleep there for want of work (IN_CONTEXT_RESTS): atomic
                                (world_quiet, world_asks) */
    Fiber *calls;            /* its fiber, which waits for foreign code that another is in; NULL: it does not. Atomic (world_calls) */
    struct IoOp **cut;       /* operations in its context that others want ended (world_cut_op) */
    size_t ncut, cut_cap;    /* (their number atomic, as the next, for the worker's look at whether there is anything: hear) */
    struct FiberTime *dead;  /* times in its context that nobody waits for any more */
    size_t ndead;
    /* what a program of one worker has in Fibers */
    FiberCounts n;
    FiberList touched;       /* a fiber is on one worker's, by an exchange of Fiber.touched; all are gone through under a stop */
    Fiber *idle;
    size_t nidle;
    struct FiberTime *times;
    uint64_t serial, serials_end;   /* the serial it gave last, and the last of those it took */
    /* what --stats says (world_report). Its stops: how many, the time until all the others were outside, in all and at
       most, and the time from then to the end; written by it, in its stop. And the others' that waited for it: how many, and
       how long until it was outside, in all and at most; written by who stops the world, in its stop */
    uint64_t stops, awaited;
    int64_t waited_ns, longest_ns, stopped_ns, answered_ns, slowest_ns;
    int seen;                /* who stops the world has found it outside */
    /* the watchdog's (world_watch) */
    uint64_t me;             /* its thread, for a signal (sys_alert) */
    int missed;              /* for how many quanta it has not taken a turn: the monitor's */
    int stuck;               /* its context is to be heard by another: atomic, as the next two */
    int looked;              /* it was, since the worker was inside last; and when the first of its times comes: */
    int64_t comes;
    uint64_t heard_for, brought;   /* how often it heard for another, and what that brought: its own */
    uint64_t alerted;        /* the signals that were sent to it: the monitor's, and under a stop */
    /* the nursery's pieces that are its home, and how many were drawn there, by anybody (gc/nursery.c) */
    uint32_t home, homes, drawn;
    /* --gc-verify: its log (VM.log) as often as it was full since the last collection (gc/check.c, logs_kept) */
    Value *logged;
    size_t nlogged;
    /* the low-pause collector's, while a cycle marks (gc/cycle.c): its log as often as it was full since the last stop
       that read them; the fibers that it made ready, whose names it wrote over or which it came to as it marked; and the VM in
       which it walks the stack of one that does not run, with what a walk counts (gc/fibers.c, walked) */
    Value *handed;
    size_t nhanded, handed_cap;
    FiberList named;
    VM *looks;
    Walker *walks;
    struct Marker *marks;    /* what it marks for a cycle with (gc/beside.c) */
    int collects;            /* it takes part in a collection (gc/collectors.h): as the one that began it, or let in */
} Worker;
enum { COLLECTS_NOT, COLLECTS_FIRST, COLLECTS_TOO };
#define IN_CONTEXT_RESTS 2

typedef struct World {
    /* the stop's */
    int request;             /* the world is stopped, or is to be: atomic */
    char apart[124];
    VM *stopper;             /* who stops it, written while it has the door */
    int depth;               /* its stops, one inside another */
    int ended;               /* the program's end began, in the worker `ender`: atomic */
    VM *ender;
    SysLock *door;           /* of the two conditions: */
    SysCond *stopped, *go;   /* a worker went outside while a stop waited; a stop is over */
    /* the scheduler's */
    SysLock *sched;
    SysLock *foreign;
    SysLock *heap;
    SysLock *tables;         /* of the CAF tables' lists and pool, while several collectors take them (gc/caf.c): nothing is taken with it */
    SysLock *lists;          /* of VMShared.fibers, for who puts one there, of Fibers.idle and of the handles: for a few instructions, and nothing else is taken with it */
    SysCond *filed;          /* a file that a worker waits for is nobody's again (world_file_waits): with the scheduler's lock */
    int filing;              /* how many wait for that */
    struct Sched *queues;    /* (scheduler.h), in which a worker is its number */
    VM **by_number;          /* the lone ones too */
    int n;                   /* the workers, without the lone ones */
    int lones;               /* and how many of those there are, over or not */
    int awake;               /* ... and how many of them run a fiber: atomic */
    int hears;               /* how many of them wait in place for what may come to another's context (Worker.hears) */
    int (*loop)(VM *vm);     /* what runs the program in each (vm_loop) */
    int started;             /* the threads of all but the first run the program: from the first spawn on (world_start) */
    /* before that: the threads that a large collection has begun, which wait at `lend` until another wants them or the
       first spawn comes (world_asks); with the door */
    SysCond *lend;
    int begun;               /* the first spawn has come */
    int early;               /* how many of them there are, */
    int early_asked;         /* and whether they were asked for: once */
    int readied;             /* what goes before a second thread is done */
    int64_t stopped_at;      /* since when it is, by the clock */
    uint64_t *sets;          /* where each worker's thread stays, `words` words for each (world_bind); NULL: anywhere */
    size_t words;
    int watch;               /* that some worker is `stuck`: whoever comes by takes it back and hears for it. Atomic */
    /* a collection's (world_invites). With the door: */
    int at_gate;             /* the workers that wait there until the stop is over, and could be let in */
    int invited;             /* so many more are let in: atomic, for who looks without the door */
    int came;                /* and so many were */
    int invitation;          /* which one it is: they are counted */
    void (*helps)(VM *vm, int number);   /* what they are let in for */
    int helping;             /* of whom so many are not done yet: atomic */
    struct Collectors *collectors;   /* what those of a collection have between them (gc/collectors.h) */
    int marks;               /* a cycle marks, and who sleeps for want of work may be asked to (world_marks): atomic, written in a stop */
} World;

/* n workers for the program of vm, which has not begun, each of which runs it
   by `loop` (vm_loop): NULL, or why not */
const char *world_make(VM *vm, int n, int (*loop)(VM *vm));
/* Each stays in one group of a kind of the machine's (runtime/topology.h,
   topo_spread; D22), from its thread's start on, and the first from the
   program's first spawn on; not those that are made for one fiber. NULL, or
   why it cannot be */
const char *world_bind(VM *vm, int kind);
/* the others' threads started, at the program's first spawn */
void world_start(VM *vm);
/* A worker for one fiber alone, with a thread that was none's before: the
   scheduler gives it nothing and takes nothing from it. NULL: the system
   gives no thread, or there are LONES_MOST. With the scheduler's lock, in a
   world that has started; the world may be stopped here. It is told by
   Worker.ends that it is to end, and then calls world_over, when nothing is
   left in its context: its thread goes, and its VM waits for the next */
#define LONES_MOST 256
VM *world_lone(VM *vm);
VM_NORETURN void world_over(VM *vm);

/* The world stopped for the caller: 1. 0: another stopped it meanwhile, and
   it goes on again: whatever the caller found before may not be so any more.
   Within a stop of its own: 1, and world_go once more. With no world: 1 */
int world_stop(VM *vm);
/* the same, however often others come first */
void world_stopped(VM *vm);
/* the stop over, for all. The caller goes on: no other stop comes between it
   and its next poll or lock, so that it may hold what it made meanwhile */
void world_go(VM *vm);
/* Within a stop: at most so many of the workers that wait for its end are let
   in, to call helps(vm, number), each in its own thread and with a number of its own
   from 1 on. How many of them were there already, whose coming is only a
   matter of time. One is let in as it comes to the gate or wakes there, if the
   invitation still stands. Never let in are a worker that has retired, since the program has
   ended, or any other once it has; a lone one, whose thread is one fiber's; and
   whoever is in C, or asleep in its context, which does not come to the gate.
   world_asks wakes so many of the last, where they sleep for want of work: they
   come, and sleep again. Before the program's first spawn it is the threads of
   the workers to be that it wakes, begun for that the first time. How many
   were asked, and in *sure how many of them wait for no lock on the way.
   world_may_come: whether there is anybody who could come without it.
   world_dismisses takes the invitation back and returns once all those have
   left: how many they were */
int world_invites(VM *vm, int most, void (*helps)(VM *vm, int number));
int world_asks(VM *vm, int most, int *sure);
int world_may_come(const VM *vm);
int world_dismisses(VM *vm);
/* Within a stop, or at its end: whether there is anything to mark beside the
   fibers (gc/beside.c) once it is over, for so many of the workers that sleep
   for want of work, each of which is woken */
void world_marks(VM *vm, int most);
/* the program ends: nobody but the caller runs a fiber any more, and it has
   the scheduler's lock. What the files wait for still comes (fiber_hears) */
void world_ends(VM *vm);
/* the worker at a place where it may be stopped, its VM exact */
void world_safepoint(VM *vm);
/* The worker leaves the VM alone from here on: no value, no object, nothing
   of the VM read or written until world_inside. Whatever locks it had
   it has again then. */
void world_outside(VM *vm);
void world_inside(VM *vm);
/* the same around what it does in its context, asleep there or at work, of
   which world_quiet asks. And around a sleep for want of work, until its
   context has something, or the time has come: whoever asks for its thread
   meanwhile has it, and it sleeps on. 1: but it is woken to mark, and is to ask
   for the sleep again (world_marks) */
void world_to_context(VM *vm);
void world_from_context(VM *vm);
int world_rests(VM *vm, int64_t until);
/* The worker is in C for a while (D14 of the concurrent-runtime roadmap): a
   call of the system's that may wait for the disk, or arithmetic on numbers
   that were copied out of the heap. No stop waits for it, and it keeps the
   locks it has. As above it leaves the VM alone meanwhile. In a program of
   one worker nothing at all. */
void world_aside(VM *vm);
void world_back(VM *vm);
#define IN_C(vm, e) do { \
        if (worlds(vm)) { world_aside(vm); e; world_back(vm); } \
        else e; \
    } while (0)
/* the same for a wait whose end may be another fiber's doing, for which the
   worker gives back what it has: IN_C_LONG */
#define IN_C_LONG(vm, e) do { \
        if (worlds(vm)) { world_outside(vm); e; world_inside(vm); } \
        else e; \
    } while (0)
/* A file is read or written in C (runtime/files.c, IN_FILE): between
   world_outside and these two, of which the first takes the scheduler's lock
   again, so that who did it says so before anybody looks at the file, and the
   second is world_inside's rest. But that the worker goes on, though the program has ended meanwhile: what it was
   to do with the file is done to its end, and then it retires. */
void world_file_back(VM *vm);
void world_file_over(VM *vm);
/* until some file is nobody's again: the lock, which the caller has, given back
   for as long. The world may have been stopped, and any object moved */
void world_file_waits(VM *vm);
/* What sys_fence_others does, by a stop where the system has it not: every
   other worker has written what it wrote before it looks at what the caller
   wrote. An object may move */
void world_fence(VM *vm);
/* the world is stopped, by the caller */
int world_mine(const VM *vm);
/* in C, and called back: the worker comes to the program again. 1: it was in
   C, and goes back there with world_aside once that is done */
int world_called_back(VM *vm);
/* Within a stop: nobody is in its context either, asleep or at work, before
   this returns, as a fork needs it, which copies those too */
void world_quiet(VM *vm);
/* In the child of a fork, whose only thread is this worker's: the program's
   first worker from here on, the others with no fiber and no context, their
   threads started again with the next spawn */
void world_forked(VM *vm);
/* the scheduler's lock, which one worker may take several times over */
void world_take(VM *vm);
void world_give(VM *vm);
/* Foreign code's: the same, a place where the world may be stopped and an
   object moved. Who has the scheduler's and waits for this gives that back for
   as long. Nobody else calls foreign code, or touches what is known of it
   (VMShared.foreign), until it is given back, and this worker's thread is the
   owner of that */
void world_foreign_take(VM *vm);
void world_foreign_give(VM *vm);
/* whether f waits for that, and does nothing else until it has it. Told by who has it, of a fiber that another worker runs, it stays so */
int world_calls(VM *vm, const Fiber *f);
void world_heap_take(VM *vm);
void world_tables_take(VM *vm);
void world_tables_give(VM *vm);
void world_heap_give(VM *vm);
/* and in a worker that finds the program ended: it keeps to its context until
   the process is gone */
VM_NORETURN void world_retires(VM *vm);
/* --stats: the stops, of all the workers and of each, and what their queues did */
void world_report(const VM *vm, FILE *out);
/* something came to this worker's context: told to whoever waits in place */
void world_heard(VM *vm);
/* the worker that runs f, or did as the program ended; NULL for none */
VM *world_running(const VM *vm, const Fiber *f);
/* w to look at its next poll at what is pending in the fiber that it runs,
   where another worker has put an interrupt; the user's ends its wait in place
   too (fiber_rests) */
void world_looks(VM *w, int user);
/* and of the first worker's fiber, by the handler of that interrupt */
void world_interrupted(VM *first);
/* The monitor's, each quantum: every worker asked for a turn, and those that
   have not taken two and are in C looked after: where their contexts may have
   something, another worker is told (World.watch) */
void world_watch(VM *vm);
/* what that worker does, at its next look at its own context */
void world_watched(VM *vm);
static inline int world_watches(const VM *vm) {
#if defined(__GNUC__)
    return __atomic_load_n(&vm->shared->world->watch, __ATOMIC_RELAXED);
#else
    return vm->shared->world->watch;
#endif
}
/* the worker has no fiber from here on: another may have the one it ran */
void world_nobody(VM *vm);

/* The places of the stop where its test (tests/runtime/stop_test.c) holds a
   worker, so that a schedule that a model found is run every time and not
   once in many: nothing in a VM. At AT_SLEEPS and AT_WAITS the worker has the
   door, and the test may only take note of it. */
enum {
    AT_INSIDE,   /* a worker that comes back has said that it is inside, and has not looked at the request yet */
    AT_SLEEPS,   /* a stop stands, whose end the worker waits for from here */
    AT_AGAIN,    /* it heard of that, and has not looked again yet */
    AT_BACK,     /* it leaves its safepoint */
    AT_WAITS,    /* who stops the world found a worker inside, and waits */
    AT_WENT,     /* the stop is over, for all */
    AT_RETIRES,  /* a worker came inside, and found that the program has ended */
    AT_LOCKS,    /* it is to take the scheduler's lock */
    AT_RESTS,    /* it has nothing to do, and is to sleep in its context: outside already, and able to be asked */
    AT_ASKS,     /* who stopped the world has asked those who sleep so */
    AT_SEES,     /* who is to stop the world has found one that waited for the last stop's end not inside yet */
    /* and those of a collection by several (gc/collectors.h), whose vm is the one that the collector walks
       stacks in, with its worker's `own` */
    AT_JOINED,   /* one that was let in begins its part */
    AT_COPIED,   /* a collector has copied an object, and has not said where */
    AT_MARKS,    /* it has found an old one without a mark, and has not set it */
    AT_STEPS,    /* it is between two steps of gc/together.h */
    AT_PARTS,    /* one that marks for a cycle (gc/beside.c) goes on to an object, or to a part of one */
    AT_READS,    /* ... and has read the header of one, whose first word it is to read for a function or a fiber */
    AT_GIVES,    /* one that evaluated a suspension has written the value, and not yet that it is one (fiber.c) */
    AT__PLACES
};
#ifdef RUNE_PLACES
void world_at(VM *vm, int place);
#define AT(vm, place) world_at((vm), (place))
#else
#define AT(vm, place) ((void)0)
#endif

static inline int worlds(const VM *vm) { return vm->shared->world != NULL; }
/* ... or the build does what several workers need where there is one (RUNE_SHARES, vm.h) */
static inline int among(const VM *vm) { return RUNE_SHARES || worlds(vm); }

/* gc/collectors.c: what the collectors of a collection share, for at
   most so many; the options --gc-workers (0: as many as there are workers) and
   --gc-share (SIZE_MAX: as it is), --stats, and that all are to leave, since
   one ends the program */
struct Collectors *collectors_new(int most);
void collectors_are(struct Collectors *all, size_t most, size_t from);
void collectors_report(const struct Collectors *all, FILE *out);
void collectors_leave(struct Collectors *all);
/* Who takes part in a collection cannot go on, for want of memory or
   by a fault: `what` it is to say. The VM of who stopped the world, where the
   caller is that one, in whichever VM it is at work; a worker that was let in does not
   come back from here. */
enum { FAILS_MEMORY, FAILS_LIMIT, FAILS_FATAL };
VM *collector_fails(VM *vm, int why, const char *what);
static inline VM *world_fails(VM *vm, int why, const char *what) { return vm->own && vm->own->collects ? collector_fails(vm, why, what) : vm; }
/* the fiber that a worker runs from here on, of which another may ask (world_running), and what it names its suspensions by,
   which goes with it: whoever writes the one writes the other, but a walk over the stacks (runtime/gc/fibers.c), which puts the
   first back, and a switch in compiled code (emit.c, switch_to_next), which is one worker's, whose suspensions are named from
   the fiber itself */
static inline void world_runs(VM *vm, Fiber *f) {
    vm->names = thunk_owned(f);
#if defined(__GNUC__)
    __atomic_store_n(&vm->fiber, f, __ATOMIC_RELAXED);
#else
    vm->fiber = f;
#endif
}
/* whether the worker k, one of several, runs a fiber */
static inline int world_works(const VM *k) {
#if defined(__GNUC__)
    return __atomic_load_n(&k->fiber, __ATOMIC_RELAXED) != &k->own->nobody;
#else
    return k->fiber != &k->own->nobody;
#endif
}
/* ---- what a worker counts and keeps of the fibers: its own among several, and else the program's (Fibers) */
static inline FiberCounts *fibers_own(VM *vm) { return vm->own ? &vm->own->n : &vm->shared->sched.n; }
static inline FiberList *fibers_touched(VM *vm) { return vm->own ? &vm->own->touched : &vm->shared->sched.touched; }
/* k more of what it counts (FiberCounts): its own word, which others read for a sum at any time */
#if defined(__GNUC__)
#define FIBER_COUNT_IN(counts, what, k) do { \
        FiberCounts *own_ = (counts); \
        __atomic_store_n(&own_->what, own_->what + (k), __ATOMIC_RELAXED); \
    } while (0)
#else
#define FIBER_COUNT_IN(counts, what, k) ((void)((counts)->what += (k)))
#endif
#define FIBER_COUNT(vm, what, k) FIBER_COUNT_IN(fibers_own(vm), what, k)

/* the leaf's, for the collector's files */
static inline void heap_take(VM *vm) { if (worlds(vm)) world_heap_take(vm); }
static inline void heap_give(VM *vm) { if (worlds(vm)) world_heap_give(vm); }

#endif

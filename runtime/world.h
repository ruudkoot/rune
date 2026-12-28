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

   TWO LOCKS beside it. The scheduler's (world_take) is a scaffold: it holds
   whoever touches what the fibers and the primitives of the system share --
   the run queue, the waits, the files, the handles -- from its entry to its
   end, and the scheduler for workers (M15) takes its place. Who waits for it
   is outside; who has it may be stopped with it, since who stops the world
   never asks for it then. The heap's (heap_take) covers the large objects
   and the chunks, for a few instructions; who has it neither waits nor
   stops. */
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
    int cuts;                /* interrupts for the fiber it runs, of the kinds of Fiber.pending, from other workers */
    char apart[120];
    /* its own */
    struct World *world;     /* VMShared.world, which is another for a moment while an image takes the place of all that is shared:
                                for a worker that is outside */
    int number;              /* from 0, the program's first */
    int held;                /* how many times it has taken the scheduler's lock */
    int heap_held;
    SysThread *thread;       /* NULL: the process's first */
    Fiber nobody;            /* the fiber it runs while it has none */
    /* under the scheduler's lock */
    int idle;                /* asleep, or about to be, until a fiber is ready */
    int woken;               /* ... and told that one is */
    int retired;             /* the program has ended (world_retires) */
    size_t went;             /* --gc-stress: how often it went into C or stopped the world; and whether it collects for that */
    int stressed;
    int hears;               /* its fiber waits in place for what another's context may bring (fiber_hears) */
    int in_context;          /* outside, and at work in its context or asleep there: atomic (world_quiet) */
    struct IoOp **cut;       /* operations in its context that others want ended (world_cut_op) */
    size_t ncut, cut_cap;
    struct FiberTime *dead;  /* times in its context that nobody waits for any more */
    size_t ndead;
    /* what --stats says (world_report). Its stops: how many, the time until all the others were outside, in all and at
       most, and the time from then to the end; written by it, in its stop. And the others' that waited for it: how many, and
       how long until it was outside, in all and at most; written by who stops the world, in its stop */
    uint64_t stops, awaited;
    int64_t waited_ns, longest_ns, stopped_ns, answered_ns, slowest_ns;
    int seen;                /* who stops the world has found it outside */
    /* the nursery's pieces that are its home, and how many were drawn there, by anybody (gc/nursery.c) */
    uint32_t home, homes, drawn;
} Worker;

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
    SysLock *heap;
    int n;                   /* the workers */
    int (*loop)(VM *vm);     /* what runs the program in each (vm_loop) */
    int started;             /* the threads of all but the first run: from the first spawn on (world_start) */
    int nidle;               /* the workers that are idle, of those that run (world_runs) */
    int64_t stopped_at;      /* since when it is, by the clock */
} World;

/* how many workers run, of which any may bring a fiber that is ready: before
   the first spawn, and in a fork's child before its own, the one alone */
static inline int world_runs(const World *w) { return w->started ? w->n : 1; }

/* n workers for the program of vm, which has not begun, each of which runs it
   by `loop` (vm_loop): NULL, or why not */
const char *world_make(VM *vm, int n, int (*loop)(VM *vm));
/* the others' threads started, at the program's first spawn */
void world_start(VM *vm);

/* The world stopped for the caller: 1. 0: another stopped it meanwhile, and
   it goes on again: whatever the caller found before may not be so any more.
   Within a stop of its own: 1, and world_go once more. With no world: 1 */
int world_stop(VM *vm);
/* the same, however often others come first */
void world_stopped(VM *vm);
/* the stop over, for all. The caller goes on: no other stop comes between it
   and its next poll or lock, so that it may hold what it made meanwhile */
void world_go(VM *vm);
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
   which world_quiet asks */
void world_to_context(VM *vm);
void world_from_context(VM *vm);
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
void world_heap_take(VM *vm);
void world_heap_give(VM *vm);
/* and in a worker that finds the program ended: it keeps to its context until
   the process is gone */
VM_NORETURN void world_retires(VM *vm);
/* --stats: the stops, of all the workers and of each */
void world_report(const VM *vm, FILE *out);
/* a fiber was made ready: a worker that sleeps told, if there is one; and
   something came to this worker's context, for one that waits in place */
void world_ready(VM *vm);
void world_heard(VM *vm);
/* the worker with this context; the one that runs f, NULL for none */
VM *world_of_io(const VM *vm, const struct Io *io);
VM *world_running(const VM *vm, const Fiber *f);
/* an interrupt for the fiber that w runs */
void world_cut(VM *w, int kind);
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
    AT__PLACES
};
#ifdef RUNE_PLACES
void world_at(VM *vm, int place);
#define AT(vm, place) world_at((vm), (place))
#else
#define AT(vm, place) ((void)0)
#endif

static inline int worlds(const VM *vm) { return vm->shared->world != NULL; }
/* the leaf's, for the collector's files */
static inline void heap_take(VM *vm) { if (worlds(vm)) world_heap_take(vm); }
static inline void heap_give(VM *vm) { if (worlds(vm)) world_heap_give(vm); }

#endif

/* The trace of what the workers do (runevm --events FILE; docs/runtime.md,
   The events; D66 of the concurrent-runtime roadmap): each worker writes what
   happens in it, and when, into a buffer of its own, with no lock, and the
   program's end puts all of them into the file in the order of time. Without
   the option an event costs the question whether there is a buffer. */
#ifndef RUNE_EVENTS_H
#define RUNE_EVENTS_H

#include "vm.h"

/* The events: a name in the file, and what its two numbers say, "-" where
   there is none. A fiber is named by its serial, 0 for the program's first;
   a worker by its number. */
#define RUNE_EVENTS(X) \
    X(STOP_ASKS, "stop-asks", "-", "-")          /* this worker is to stop the world: the request stands */ \
    X(STOP_ANSWERS, "stop-answers", "-", "-")    /* a worker that found the request, before it is outside */ \
    X(STOP_SEES, "stop-sees", "worker", "-")     /* who asked has seen that the worker is outside */ \
    X(STOP_STANDS, "stop-stands", "-", "-")      /* all are */ \
    X(STOP_ENDS, "stop-ends", "-", "-") \
    X(COLLECTS, "collects", "-", "-")            /* a pass of the collector begins */ \
    X(COLLECTED, "collected", "pass", "bytes")   /* and is over: EVENT_MINOR and so on, and what the heap holds then */ \
    X(SPAWNS, "spawns", "fiber", "-") \
    X(RUNS, "runs", "fiber", "-")                /* the worker's fiber from here on */ \
    X(LEAVES, "leaves", "fiber", "state")        /* the one that it ran before, and what that does now (fiber.h) */ \
    X(READY, "ready", "fiber", "-")              /* a fiber may run again, or for the first time */ \
    X(STEALS, "steals", "fiber", "worker")       /* the worker takes it out of another's queues, to run it */ \
    X(ENDS, "ends", "fiber", "-") \
    X(SLEEPS, "sleeps", "-", "-")                /* the worker, which has no fiber */ \
    X(WAKES, "wakes", "-", "-") \
    X(HEARS, "hears", "worker", "number")        /* the worker has looked at the context of one that is in C for long, and how much was over there */ \
    X(SUBMITS, "submits", "operation", "-")      /* an operation of a kind of io.h given to the system */ \
    X(COMPLETES, "completes", "operation", "-")
enum {
#define X(id, name, a, b) EV_##id,
    RUNE_EVENTS(X)
#undef X
    EV__COUNT
};
enum { EVENT_MINOR, EVENT_FULL, EVENT_MARK };

/* a buffer for each worker of vm and the file at path, or 0, said why not */
int events_open(VM *vm, const char *path);
/* ... for a worker made after that */
void events_worker(VM *worker);
/* the file written and closed. The other workers may add still: what they
   have added by now is written */
void events_close(VM *vm);
/* no file any more, nor buffers: in the child of a fork, whose parent has them */
void events_forget(VM *vm);

void event_put(VM *vm, int kind, int64_t at, uint64_t a, uint64_t b);
int64_t event_now(void);
#define EVENT_AT(vm, kind, at, a, b) do { if ((vm)->events) event_put((vm), (kind), (at), (a), (b)); } while (0)
#define EVENT(vm, kind, a, b) do { if ((vm)->events) event_put((vm), (kind), event_now(), (a), (b)); } while (0)

#endif

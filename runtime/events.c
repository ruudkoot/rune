/* The trace of what the workers do (events.h). */
#include "events.h"
#include "fiber.h"
#include "world.h"
#include "io_ops.h"
#include "sys/sys.h"
#include <stdlib.h>
#include <string.h>

typedef struct Event {
    int64_t at;              /* sys_clock_ns */
    uint64_t a, b;
    int kind;
} Event;
#define CHUNK 4096
typedef struct EventChunk {
    struct EventChunk *next;
    Event of[CHUNK];
} EventChunk;
/* Written by its worker alone. `n` is told after the event is whole, so that
   the end may read what is there while the worker adds more. A buffer takes
   EVENTS_MOST events, and counts those that come after. */
#define EVENTS_MOST (UINT64_C(1) << 24)
typedef struct Events {
    EventChunk *first, *last;
    uint64_t n, dropped;
} Events;

#if defined(__GNUC__)
#define TELL_N(e, v) __atomic_store_n(&(e)->n, (v), __ATOMIC_RELEASE)
#define READ_N(e) __atomic_load_n(&(e)->n, __ATOMIC_ACQUIRE)
#define TELL_NEXT(c, v) __atomic_store_n(&(c)->next, (v), __ATOMIC_RELAXED)
#define READ_NEXT(c) __atomic_load_n(&(c)->next, __ATOMIC_RELAXED)
#define ADD_DROPPED(e) __atomic_fetch_add(&(e)->dropped, 1, __ATOMIC_RELAXED)
#define READ_DROPPED(e) __atomic_load_n(&(e)->dropped, __ATOMIC_RELAXED)
#else
#define TELL_N(e, v) ((e)->n = (v))
#define READ_N(e) ((e)->n)
#define TELL_NEXT(c, v) ((c)->next = (v))
#define READ_NEXT(c) ((c)->next)
#define ADD_DROPPED(e) ((e)->dropped++)
#define READ_DROPPED(e) ((e)->dropped)
#endif

int64_t event_now(void) { return sys_clock_ns(); }
void event_put(VM *vm, int kind, int64_t at, uint64_t a, uint64_t b) {
    Events *e = vm->events;
    uint64_t n = e->n;
    if (n == EVENTS_MOST) { ADD_DROPPED(e); return; }
    if (n % CHUNK == 0 && n) {
        EventChunk *c = malloc(sizeof *c);
        if (!c) { ADD_DROPPED(e); return; }
        c->next = NULL;
        TELL_NEXT(e->last, c);
        e->last = c;
    }
    e->last->of[n % CHUNK] = (Event){at, a, b, kind};
    TELL_N(e, n + 1);
}

static Events *buffer(void) {
    Events *e = calloc(1, sizeof *e);
    if (!e || !(e->first = e->last = malloc(sizeof *e->first))) { free(e); return NULL; }
    e->first->next = NULL;
    return e;
}
static void drop(Events *e) {
    if (!e) return;
    for (EventChunk *c = e->first, *next; c; c = next) { next = c->next; free(c); }
    free(e);
}
int events_open(VM *vm, const char *path) {
    VMShared *s = vm->shared;
    s->events_file = fopen(path, "w");
    if (!s->events_file) { fprintf(stderr, "runevm: --events %s: cannot open\n", path); return 0; }
    s->events_from = sys_clock_ns();
    FOR_WORKERS(vm, w) if (!(w->events = buffer())) { fprintf(stderr, "runevm: --events: out of memory\n"); return 0; }
    return 1;
}
void events_worker(VM *worker) {
    if (!(worker->events = buffer())) vm_no_memory(worker, "--events");
}
void events_forget(VM *vm) {
    FOR_WORKERS(vm, w) { drop(w->events); w->events = NULL; }
    vm->shared->events_file = NULL;   /* (the parent's, which writes it: not closed, for nothing of it was written) */
}

static const char *const names[EV__COUNT][3] = {
#define X(id, name, a, b) {name, a, b},
    RUNE_EVENTS(X)
#undef X
};
static const char *const passes[] = {[EVENT_MINOR] = "minor", [EVENT_FULL] = "full", [EVENT_MARK] = "mark"};
static const char *const states[] = {[FIBER_READY] = "ready", [FIBER_YIELDS] = "yields", [FIBER_PARKED] = "parked", [FIBER_WAITS] = "waits",
                                     [FIBER_ASKS] = "asks", [FIBER_PAUSES] = "pauses"};
static const char *const operations[] = {
    [IO_READ] = "read", [IO_WRITE] = "write", [IO_POLL] = "poll", [IO_RECV] = "recv", [IO_SEND] = "send", [IO_RECVFROM] = "recvfrom",
    [IO_SENDTO] = "sendto", [IO_RECVMSG] = "recvmsg", [IO_SENDMSG] = "sendmsg", [IO_ACCEPT] = "accept", [IO_CONNECT] = "connect",
    [IO_CLOSE] = "close", [IO_SYNC] = "sync", [IO_TRUNCATE] = "truncate", [IO_STAT] = "stat", [IO_OPEN] = "open", [IO_UNLINK] = "unlink",
    [IO_RMDIR] = "rmdir", [IO_MKDIR] = "mkdir", [IO_RENAME] = "rename", [IO_LINK] = "link", [IO_SYMLINK] = "symlink",
    [IO_CHILD] = "child", [IO_CALL] = "call"};
/* one of an event's two, as the file has it: a word where it is one of a few */
static void says(FILE *out, const char *what, uint64_t v) {
    const char *word = NULL;
#define OF(name, table) if (strcmp(what, name) == 0 && v < sizeof table / sizeof *table) word = table[v]
    if (what[0] == '-') return;
    OF("pass", passes);
    OF("state", states);
    OF("operation", operations);
#undef OF
    if (word) fprintf(out, " %s", word);
    else fprintf(out, " %llu", (unsigned long long)v);
}
/* a place in the events of a worker */
typedef struct Place { const EventChunk *c; uint64_t i, n; int worker; } Place;
static const Event *event_of(const Place *p) { return p->i < p->n ? &p->c->of[p->i % CHUNK] : NULL; }

void events_close(VM *vm) {
    FILE *out = vm->shared->events_file;
    if (!out) return;
    vm->shared->events_file = NULL;
    size_t n = 0, i = 0;
    uint64_t dropped = 0;
    FOR_WORKERS(vm, w) n++;
    Place *at = calloc(n, sizeof *at);
    if (!at) { fprintf(stderr, "runevm: --events: out of memory\n"); return; }
    FOR_WORKERS(vm, w) {
        at[i] = (Place){w->events->first, 0, READ_N(w->events), w->own ? w->own->number : 0};
        dropped += READ_DROPPED(w->events);
        i++;
    }
    fprintf(out, "# rune-events 1 workers=%zu dropped=%llu\n# ns worker event: ", n, (unsigned long long)dropped);
    for (int k = 0; k < EV__COUNT; k++) {
        fprintf(out, "%s%s", k ? ", " : "", names[k][0]);
        for (int j = 1; j < 3; j++) if (names[k][j][0] != '-') fprintf(out, " %s", names[k][j]);
    }
    fputc('\n', out);
    for (;;) {
        Place *first = NULL;
        for (i = 0; i < n; i++)
            if (event_of(&at[i]) && (!first || event_of(&at[i])->at < event_of(first)->at)) first = &at[i];
        if (!first) break;
        const Event *e = event_of(first);
        fprintf(out, "%lld %d %s", (long long)(e->at - vm->shared->events_from), first->worker, names[e->kind][0]);
        says(out, names[e->kind][1], e->a);
        says(out, names[e->kind][2], e->b);
        fputc('\n', out);
        if (++first->i % CHUNK == 0 && first->i < first->n) first->c = READ_NEXT(first->c);
    }
    free(at);
    fclose(out);
}

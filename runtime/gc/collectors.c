/* What the collectors of one collection do seldom (gc/collectors.h): one
   made, the others asked for, room had from the old space, a gift made; how
   one that cannot go on leaves; and what --stats says of them. */
#include "gc/collectors.h"

#ifdef COLLECT_MANY
/* ---- a wait of one for the others, and one that cannot go on ---- */

/* One that was let in cannot end the program, which is another's to stop, in
   the middle of a collection: it leaves word and its part of the collection,
   and who stopped the world, which finds that as it waits for the end, says
   so for it (vm_no_memory, vm_limit, vm_fatal). That one goes on with its
   own VM: the program ends in it, once the others have left (world_ends). */
VM *collector_fails(VM *vm, int why, const char *what) {
    World *w = vm->shared->world;
    Collectors *all = w->collectors;
    if (vm->own->heap_held) world_heap_give(vm);
    if (vm->own->collects == COLLECTS_FIRST) return w->stopper;
    if (!__atomic_exchange_n(&all->failed, 1, __ATOMIC_ACQ_REL)) {
        all->why = why;
        snprintf(all->what, sizeof all->what, "%s", what ? what : "");
        __atomic_store_n(&all->said_why, 1, __ATOMIC_RELEASE);
    }
    longjmp(vm->collector->out, 1);
}
void collectors_leave(Collectors *all) { __atomic_store_n(&all->failed, 1, __ATOMIC_RELEASE); }
#ifdef RUNE_PLACES
void collector_steps(void *collector) { AT(((Collector *)collector)->walks, AT_STEPS); }
#endif
int collector_awaits(void *collector, unsigned looks) {
    const Collector *c = collector;
    Collectors *all = c->all;
    if (looks % 64 != 63) return 0;
    sys_thread_rests();
    if (!__atomic_load_n(&all->failed, __ATOMIC_ACQUIRE)) return 0;
    if (c->number) return 1;
    while (!__atomic_load_n(&all->said_why, __ATOMIC_ACQUIRE)) sys_thread_rests();
    VM *vm = c->walks;
    if (all->why == FAILS_LIMIT) vm_limit(vm, all->what);
    if (all->why == FAILS_FATAL) vm_fatal(vm, "%s", all->what);
    vm_no_memory(vm, all->what[0] ? all->what : NULL);
}

/* ---- the old space ---- */

/* what was placed in h counted by its chunk, in which others may place too */
static void hole_counted(Collector *c, Hole *h) {
    if (h->cursor == h->from) return;
    size_t n = (size_t)(h->cursor - h->from);
    __atomic_fetch_add(&chunk_of(h->from)->used, n, __ATOMIC_RELAXED);
    c->closed += n;
    h->from = h->cursor;
}
/* one that takes size bytes, where the hole does not */
Hole *hole_next(VM *vm, Collector *c, size_t size) {
    Hole *h = size > IX_LINE ? &c->over : &c->hole;
    if (h == &c->over) {
        if (size <= hole_room(h)) return h;
        hole_counted(c, h);
        world_heap_take(vm);
        h->cursor = h->from = immix_free_block(vm, &h->limit);
        world_heap_give(vm);
        return h;
    }
    do {
        hole_counted(c, h);
        if (!c->block || !immix_hole(c->block, h->limit, &h->cursor, &h->limit)) {
            world_heap_take(vm);
            do c->block = immix_recycled(vm); while (c->block && !immix_hole(c->block, c->block, &h->cursor, &h->limit));
            if (!c->block) {
                h->cursor = immix_free_block(vm, &h->limit);
                c->block = (char *)((uintptr_t)h->cursor & ~(((uintptr_t)1 << IX_BLOCK_SHIFT) - 1));
            }
            world_heap_give(vm);
        }
        h->from = h->cursor;
    } while (size > hole_room(h));
    return h;
}
/* The same of a block of cells: the next one of class k, with free cells
   perhaps, since what a sweep counted free may be taken by now */
static void cells_counted(Collector *c, Cells *of) {
    if (!of->bytes) return;
    __atomic_fetch_add(&chunk_of(of->block)->used, of->bytes, __ATOMIC_RELAXED);
    if (c->black) __atomic_fetch_add(&chunk_of(of->block)->marked, of->bytes, __ATOMIC_RELAXED);
    c->closed += of->bytes;
    of->bytes = 0;
}
void cells_next(VM *vm, Collector *c, int k) {
    Cells *of = &c->cells[k];
    cells_counted(c, of);
    of->cells = of->next = 0;   /* (should there be no memory for another) */
    world_heap_take(vm);
    of->block = segfit_block(vm, k);
    world_heap_give(vm);
    of->size = vm->gc.sf_size[k];
    of->first = segfit_cells(of->block, of->size, &of->cells);
    c->classes |= (uint64_t)1 << k;
}
/* A collection is over: what c placed is counted. The blocks of who was let
   in go back to their classes, or each worker that ever helped would keep one
   of each, half empty, of 32 KiB; not those of a full one, after which the
   sweep lists all blocks anew */
static void cells_end(VM *vm, Collector *c, int kept) {
    for (uint64_t left = c->classes; left; left &= left - 1) {
        int k = __builtin_ctzll(left);
        Cells *of = &c->cells[k];
        cells_counted(c, of);
        if (kept) continue;
        if (of->next < of->cells) segfit_block_back(vm, k, of->block);
        *of = (Cells){0};
    }
    if (!kept) c->classes = 0;
}
void collectors_forget(VM *vm) {
    if (!worlds(vm)) return;
    Collectors *all = vm->shared->world->collectors;
    for (int i = 0; i < all->most; i++) {
        Collector *c = all->of[i];
        if (!c) continue;
        c->hole = c->over = (Hole){0};
        c->block = NULL;
        if (c->cells) memset(c->cells, 0, SF_CLASSES * sizeof *c->cells);
        c->classes = 0;
    }
}
void queue_grows(VM *vm, Collector *c) {
    if (c->oldest >= c->queue_cap / 2 && c->oldest) {
        memmove(c->queue, c->queue + c->oldest, (c->nqueue - c->oldest) * sizeof *c->queue);
        c->nqueue -= c->oldest;
        c->oldest = 0;
        return;
    }
    size_t cap = c->queue_cap ? 2 * c->queue_cap : 1024;
    char *room = malloc(cap * sizeof(Obj *) + 2 * APART);
    if (!room) vm_no_memory(vm, NULL);
    if (c->queue) {
        memcpy(room + APART, c->queue, c->nqueue * sizeof(Obj *));
        free((char *)c->queue - APART);
    }
    c->queue = (Obj **)(void *)(room + APART);
    c->queue_cap = cap;
}
Obj *promote_large(VM *vm, Collector *c, Obj *o, size_t size, int why) {
    world_heap_take(vm);
    uint64_t was = forward_read(header(o));
    Obj *n;
    if (forward_is(was)) n = forward_to(was);
    else {
        const Obj h = header_of(was);
        n = los_alloc(vm, size, obj_has_fields(&h));
        *n = header_kept(vm, h, size);
        memcpy(OBJ_BYTES(n), OBJ_BYTES(o), size - sizeof(Obj));
        if (why != COPY_MINOR) (void)CLAIMS(los_marks(n), 1);
        forward_tell(header(o), n);
        counted(c, &h, size, why);
        queued(vm, c, n);   /* (whoever scans it asks whether it has fields) */
    }
    world_heap_give(vm);
    return n;
}

/* ---- the others ---- */

/* The others asked for: from here on the one that began is not alone, its
   copies are swapped into their objects' headers and its marks set by an
   atomic or. */
void collectors_invite(VM *vm, Collector *c, void (*helps)(VM *, int), size_t done) {
    Collectors *all = c->all;
    SharedCounts *said = &all->said[all->kind];
    int want = all->between.most - 1, sure = 0;
    const size_t from = WAKES_FROM * all->from;
    /* (under --gc-stress they wait for a sleeper each sixteenth time, since each takes a thread's waking) */
    const int wakes = done >= from || all->likely >= from || (all->always && all->collection % 16 == 0);
    c->invite_at = wakes || all->always || want < 1 ? SIZE_MAX : from;
    if (want < 1) return;
    if (!c->alone) {   /* (the gate was told before) */
        said->woken += (uint64_t)world_asks(vm, want - __atomic_load_n(&all->came, __ATOMIC_RELAXED), &sure);
        return;
    }
    if (!wakes && !world_may_come(vm)) return;
    for (int i = 1; i <= want; i++) {
        Collector *o = all->of[i];
        o->nqueue = o->oldest = 0;
        o->closed = o->old_boxes = o->copied = o->evacuated = 0;
        o->los_min = c->los_min;
        o->black = c->black;
        o->invite_at = SIZE_MAX;
        memset(&o->counts, 0, sizeof o->counts);
    }
    c->alone = 0;
    __atomic_store_n(&all->came, 0, __ATOMIC_RELAXED);
    __atomic_store_n(&all->came_at, 0, __ATOMIC_RELAXED);
    said->asleep += (uint64_t)sched_sleepers(vm->shared->world->queues);
    all->asked_at = sys_clock_ns();
    int certain = world_invites(vm, want, helps);
    if (wakes) said->woken += (uint64_t)world_asks(vm, want - certain, &sure);
    certain += sure;
    /* (for a test: whoever sleeps at the gate, or was woken, is here before there is anything to do) */
    for (unsigned n = 0; all->always && __atomic_load_n(&all->came, __ATOMIC_ACQUIRE) < certain; n++) (void)collector_awaits(c, n);
}
int collector_joins(Collector *c) {
    Collectors *all = c->all;
    if (!together_joins(&all->between, c->number, &c->gift)) return 0;
    if (c->joined != all->collection) {
        int64_t none = 0;
        c->joined = all->collection;
        if (!__atomic_load_n(&all->came_at, __ATOMIC_RELAXED)) (void)__atomic_compare_exchange_n(&all->came_at, &none, sys_clock_ns(), 0, __ATOMIC_RELAXED, __ATOMIC_RELAXED);
        __atomic_fetch_add(&all->came, 1, __ATOMIC_RELEASE);
    }
    return 1;
}
/* the older half of what it has still to scan, for one that has nothing */
void collector_gives(Collector *c) {
    size_t n = (c->nqueue - c->oldest) / 2;
    if (!n) return;
    if (n > GIFT_MOST) n = GIFT_MOST;
    memcpy(c->gift.of, c->queue + c->oldest, n * sizeof *c->queue);
    c->gift.n = (uint32_t)n;
    c->oldest += n;
    c->given++;
    together_gives(&c->gift);
}
/* The VM that a collector walks stacks in: what the shared part's are is as
   its worker has them, whose cache of the landings it has met (jit.h) it uses
   meanwhile; of a fiber it is nobody's */
void walks_begin(Collector *c, const VM *vm) {
    VM *w = c->walks;
    w->shared = vm->shared;
    w->view = vm->view;
    w->own = vm->own;
    w->fiber = &vm->own->nobody;
    w->jit_own = vm->jit_own;
    w->collector = c;
    w->walker = c->all->kind == SAID_FULL ? &c->walker : NULL;
}
void walks_end(Collector *c, VM *vm) { vm->jit_own = c->walks->jit_own; }

/* ---- a collection, its begin and its end ---- */

typedef struct CollectorRoom { char before[APART]; Collector c; char between[APART]; VM walks; char after[APART]; } CollectorRoom;
static Collector *collector_new(Collectors *all, int number) {
    CollectorRoom *room = calloc(1, sizeof *room);
    if (!room) return NULL;
    Collector *c = &room->c;
    c->all = all;
    c->number = number;
    c->walks = &room->walks;
    return c;
}
int collectors_begin(VM *vm, int kind, size_t likely) {
    Collectors *all = vm->shared->world->collectors;
    int most = 0;
    while (most < all->most && (all->of[most] || (all->of[most] = collector_new(all, most)))) {
        Collector *c = all->of[most];
        if (vm->gc.old_kind == OLD_SEGFIT && !c->cells && !(c->cells = calloc(SF_CLASSES, sizeof *c->cells))) break;
        most++;
    }
    if (!most) return 0;
    Collector *c = all->of[0];
    c->nqueue = c->oldest = 0;
    c->closed = c->old_boxes = c->copied = c->evacuated = 0;
    memset(&c->counts, 0, sizeof c->counts);
    c->los_min = vm->gc.los_min;
    c->black = vm->gc.marking != 0;
    c->alone = 1;
    all->kind = kind;
    all->collection++;
    all->always = vm->gc_stress || !all->from;
    all->likely = likely;
    c->invite_at = all->always || likely >= all->from ? 0 : all->from;
    all->runs = vm->fiber;
    return most;
}
void collectors_end(VM *vm, int most) {
    GcState *g = &vm->gc;
    Collectors *all = vm->shared->world->collectors;
    const Collector *c = all->of[0];
    SharedCounts *said = &all->said[all->kind];
    int let_in = c->alone ? 0 : world_dismisses(vm), joined = c->alone ? 0 : all->came;
    size_t bytes = 0;
    uint64_t *sum = (uint64_t *)(void *)&vm->gc_counts;
    for (int i = 0; i < (c->alone ? 1 : most); i++) {
        Collector *o = all->of[i];
        hole_counted(o, &o->hole);
        hole_counted(o, &o->over);
        if (o->cells) cells_end(vm, o, i == 0 || all->kind == SAID_FULL);
        g->closed += o->closed;
        if (all->kind == SAID_MINOR) {
            g->old_boxes += o->old_boxes;
            if (g->marking) g->cycle_boxes += o->old_boxes;
        }
        else {
            g->to_boxes += o->old_boxes;
            g->to_used += o->copied;
            g->ix_evacuated += o->evacuated;
        }
        const uint64_t *of = (const uint64_t *)(const void *)&o->counts;
        for (size_t k = 0; k < sizeof o->counts / sizeof *of; k++) sum[k] += of[k];
        size_t did = all->kind == SAID_MINOR ? o->counts.promoted : o->closed;
        bytes += did;
        if (i) said->theirs += did;
        said->lost += o->lost;
        said->gifts += o->given;
        o->lost = o->given = 0;
    }
    said->collections++;
    if (c->alone) return;
    said->asked++;
    said->joined += (uint64_t)joined;
    said->late += (uint64_t)(let_in - joined);
    if (joined) {
        int64_t took = all->came_at - all->asked_at;
        said->together++;
        said->bytes += bytes;
        said->came_ns += took;
        if (took > said->latest_ns) said->latest_ns = took;
    }
}

/* what a collection copies or marks before the others are worth their waking (docs/runtime.md, Workers) */
#define SHARE_FROM ((size_t)128 << 10)
Collectors *collectors_new(int most) {
    Collectors *all = calloc(1, sizeof *all);
    if (all) { all->most = most; all->from = SHARE_FROM; }
    return all;
}
void collectors_are(Collectors *all, size_t most, size_t from) {
    if (most && most < (size_t)all->most) all->most = (int)most;
    if (from != SIZE_MAX) all->from = from;
}
static void said_of(const SharedCounts *s, const char *what, const char *did, const char *twice, FILE *out) {
    fprintf(out, "runevm: %llu %s collections by the workers: others were asked to %llu and came to %llu, %llu in all, and %llu too late, while %llu slept for want of work, %llu of whom were woken; "
            "the first came after %lld ns, %lld ns at most; they %s %llu of %llu bytes there; %llu gifts, %llu %s for nothing\n",
            (unsigned long long)s->collections, what, (unsigned long long)s->asked, (unsigned long long)s->together, (unsigned long long)s->joined, (unsigned long long)s->late,
            (unsigned long long)s->asleep, (unsigned long long)s->woken, (long long)(s->together ? s->came_ns / (int64_t)s->together : 0), (long long)s->latest_ns, did,
            (unsigned long long)s->theirs, (unsigned long long)s->bytes, (unsigned long long)s->gifts, (unsigned long long)s->lost, twice);
}
void collectors_report(const Collectors *all, FILE *out) {
    said_of(&all->said[SAID_MINOR], "minor", "copied", "copies", out);
    said_of(&all->said[SAID_FULL], "full", "marked", "copies and marks", out);
}
#else
/* a build that has no workers, or the census's, whose objects have a header of two words and which runs one */
void collectors_forget(VM *vm) { (void)vm; }
Collectors *collectors_new(int most) { (void)most; return NULL; }
void collectors_are(Collectors *all, size_t most, size_t from) { (void)all; (void)most; (void)from; }
void collectors_report(const Collectors *all, FILE *out) { (void)all; (void)out; }
void collectors_leave(Collectors *all) { (void)all; }
VM *collector_fails(VM *vm, int why, const char *what) { (void)why; (void)what; return vm; }
#endif

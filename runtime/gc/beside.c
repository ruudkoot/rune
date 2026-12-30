/* What a cycle of the low-pause collector (cycle.c) has left where it has to
   end, marked by several workers in the stop (docs/runtime.md, A cycle among
   several; the concurrent-runtime roadmap's M18, D37): the heap has reached its
   size before the cycle came to its end, or the program asks for a full
   collection. Those who wait for the stop's end mark with the one that began it.

   THE POOL. What is still to be scanned is in GcState.gray, with the rest of
   long objects in gray_parts, under the heap's lock. A worker that marks takes
   the last few of them, keeps what they reach for itself, gives the older half
   of it back where it has much or the pool has nothing, and is done when the
   pool is empty and nobody has any more in hand.

   The marks are gc/together.h's, a test and then an atomic or; a large object
   and, with the tables of caf.c, a function's group and a global are who
   claims them. The stack of a fiber that a marker reaches is not walked here:
   it is named to the one that stopped the world (Worker.named; fibers.c), who
   takes it once the pool is empty, and then there may be more to do. */
#include "gc/collectors.h"

#ifdef COLLECT_MANY
#define TAKES 256              /* so many objects are taken from the pool at a time */
#define KEEPS 1024             /* a worker that has more to scan gives half of it back; and any that has two, where the pool is empty */
#define FIELDS_AT_ONCE 512

/* what a worker that marks has of its own */
struct Marker {
    Obj **gray;                /* what it has still to scan: [oldest, n), of which it takes the last and gives away the oldest */
    size_t n, oldest, cap;
    GrayPart part;             /* the rest of a long object; .of NULL: none */
    size_t marked, boxes;      /* since it took from the pool: GcState's cycle_marked and cycle_boxes */
    Tally tallies[TALLIES];    /* bytes marked in a chunk that Chunk.marked has not yet */
#ifdef RUNE_PLACES
    const Obj *at;
#endif
};
#ifdef RUNE_PLACES
const Obj *cycle_at(const VM *vm) { return vm->own->marks->at; }
#define AT_FOUND(vm, m, o) do { (m)->at = (o); AT((vm), AT_MARKS); } while (0)
#else
#define AT_FOUND(vm, m, o) ((void)0)
#endif

static void grows(VM *vm, Obj ***of, size_t *cap) {
    size_t want = *cap ? 2 * *cap : 2 * KEEPS;
    Obj **m = realloc(*of, want * sizeof *m);
    if (!m) vm_no_memory(vm, NULL);
    *of = m;
    *cap = want;
}

/* ---- the pool ---- */

int cycle_gray(const VM *vm) {
    return __atomic_load_n(&vm->gc.ngray, __ATOMIC_RELAXED) || __atomic_load_n(&vm->gc.ngray_parts, __ATOMIC_RELAXED);
}
/* n objects put there, and p, where it is one, with the heap's lock. 0: there is no room, and none to be had */
static int gives(VM *vm, Obj *const *of, size_t n, const GrayPart *p) {
    GcState *g = &vm->gc;
    if (g->ngray + n > g->gray_cap) {
        size_t cap = g->gray_cap ? 2 * g->gray_cap : 2 * KEEPS;
        while (cap < g->ngray + n) cap *= 2;
        Obj **m = realloc(g->gray, cap * sizeof *m);
        if (!m) return 0;
        g->gray = m;
        g->gray_cap = cap;
    }
    if (p && p->of) {
        if (g->ngray_parts == g->gray_parts_cap) {
            size_t cap = g->gray_parts_cap ? 2 * g->gray_parts_cap : 16;
            GrayPart *m = realloc(g->gray_parts, cap * sizeof *m);
            if (!m) return 0;
            g->gray_parts = m;
            g->gray_parts_cap = cap;
        }
        g->gray_parts[g->ngray_parts] = *p;
        __atomic_store_n(&g->ngray_parts, g->ngray_parts + 1, __ATOMIC_RELAXED);
    }
    if (n) memcpy(g->gray + g->ngray, of, n * sizeof *of);
    __atomic_store_n(&g->ngray, g->ngray + n, __ATOMIC_RELAXED);
    return 1;
}
static void gives_older(VM *vm, struct Marker *m) {
    size_t n = (m->n - m->oldest) / 2;
    world_heap_take(vm);
    int room = gives(vm, m->gray + m->oldest, n, NULL);
    world_heap_give(vm);
    if (!room) vm_no_memory(vm, NULL);
    m->oldest += n;
}
/* some of what is there; with the heap's lock, m's own having room for it */
static int takes(VM *vm, struct Marker *m) {
    GcState *g = &vm->gc;
    if (g->ngray_parts) {
        m->part = g->gray_parts[g->ngray_parts - 1];
        __atomic_store_n(&g->ngray_parts, g->ngray_parts - 1, __ATOMIC_RELAXED);
        return 1;
    }
    size_t n = g->ngray < TAKES ? g->ngray : TAKES;
    if (!n) return 0;
    memcpy(m->gray, g->gray + g->ngray - n, n * sizeof *m->gray);
    __atomic_store_n(&g->ngray, g->ngray - n, __ATOMIC_RELAXED);
    m->n = n;
    m->oldest = 0;
    return 1;
}
/* what the one that stopped the world has left of a long object that it began, put there too */
static void gives_part(VM *vm) {
    GcState *g = &vm->gc;
    if (!g->gray_part) return;
    const GrayPart p = {g->gray_part, g->gray_at, obj_scanned_fields_huge(g->gray_part)};
    if (!gives(vm, NULL, 0, &p)) vm_no_memory(vm, NULL);
    g->gray_part = NULL;
}

/* ---- an object reached ---- */

static void tally_told(Tally *t, Chunk *k) {
    if (t->bytes) __atomic_fetch_add(&t->of->marked, t->bytes, __ATOMIC_RELAXED);
    t->of = k;
    t->bytes = 0;
}
/* a value found in an old object, in a global or in one's snapshot, which was read once */
static inline void found(VM *vm, struct Marker *m, Value v) {
    if (!val_is_ptr(v) || heap_is_young(vm, val_ptr(v))) return;
    Obj *o = val_ptr(v);
    Chunk *c = chunk_of(o);
    size_t size;
    Obj h;
    if (c->kind == CHUNK_LOS) {
        AT_FOUND(vm, m, o);
        if (!CLAIMS(los_marks(o), 1)) return;
        h = header_of(forward_read(header(o)));
        size = obj_size_huge(o);
    } else {
        size_t off = (size_t)((char *)o - (char *)c);
        uint64_t *w = &chunk_cmarks(c)[off >> 9], bit = (uint64_t)1 << (off >> 3 & 63);
        if (mark_there(w, bit)) return;
        AT_FOUND(vm, m, o);
        if (!mark_sets(w, bit)) return;
        h = header_of(forward_read(header(o)));
        size = obj_size(&h);
        Tally *t = &m->tallies[((uintptr_t)c / CHUNK_SIZE) % TALLIES];
        if (t->of != c) tally_told(t, c);
        t->bytes += size;
        if (obj_kind(&h) == K_REAL || obj_kind(&h) == K_BOX) m->boxes += size;
    }
    m->marked += size;
    if (!obj_has_fields(&h)) return;
    if (m->n == m->cap) grows(vm, &m->gray, &m->cap);
    m->gray[m->n++] = o;
}
static void found_at(VM *vm, Value *v) { found(vm, vm->own->marks, SLOT_READ(v)); }

/* an object taken: how many of its fields hold values, by its header as it
   was read. Of one whose code may run the function's table is taken, and of
   one that names a fiber, that fiber is named */
static uint64_t looked_at(VM *vm, Obj *o, int cafs) {
    const Obj h = header_of(forward_read(header(o)));
    if (cafs && caf_runs(&h)) caf_word(vm, SLOT_READ(&obj_fields(o)[0]), found_at);
    if (obj_kind(&h) != K_THUNK) return obj_kind(&h) < K_THUNK && obj_len(&h) == LEN_ESCAPE ? obj_length(o) : obj_scanned_fields(&h);
    if (vm->shared->sched.used && gc_names_fiber(&h)) {
        const Value name = SLOT_READ(&obj_fields(o)[0]);
        if (!val_is_ptr(name)) gc_fiber_by(vm, h.contag, name);
    }
    return obj_scanned_fields(&h);
}

/* ---- the marking ---- */

static struct Marker *marker(VM *vm) {
    Worker *w = vm->own;
    if (!w->marks && !(w->marks = calloc(1, sizeof *w->marks))) vm_no_memory(vm, NULL);
    if (!w->walks && !(w->walks = calloc(1, sizeof *w->walks))) vm_no_memory(vm, NULL);
    if (!w->marks->cap) grows(vm, &w->marks->gray, &w->marks->cap);
    return w->marks;
}
/* what is in the pool and what it leads to, until that is empty. 0: it was */
static int marks_some(VM *vm) {
    GcState *g = &vm->gc;
    if (!cycle_gray(vm)) return 0;
    struct Marker *m = marker(vm);
    const int cafs = g->cycle_cafs;
    world_heap_take(vm);
    int any = takes(vm, m);
    __atomic_store_n(&g->nbeside, g->nbeside + any, __ATOMIC_RELAXED);
    world_heap_give(vm);
    if (!any) return 0;
    vm->walker = vm->own->walks;
    for (;;) {
        if (m->n == m->oldest && !m->part.of) {
            world_heap_take(vm);
            any = takes(vm, m);
            world_heap_give(vm);
            if (!any) break;
        }
        AT(vm, AT_PARTS);
        GrayPart p = m->part;
        if (p.of) m->part.of = NULL;
        else {
            p.of = m->gray[--m->n];
            p.at = 0;
            p.end = looked_at(vm, p.of, cafs);
        }
        const uint64_t to = p.end - p.at > FIELDS_AT_ONCE ? p.at + FIELDS_AT_ONCE : p.end;
        Value *f = obj_fields(p.of);
        for (uint64_t i = p.at; i < to; i++) found(vm, m, SLOT_READ(&f[i]));
        if (to < p.end) m->part = (GrayPart){p.of, to, p.end};
        const size_t has = m->n - m->oldest;
        if (has > KEEPS || (has > 1 && !cycle_gray(vm))) gives_older(vm, m);
    }
    vm->walker = NULL;
    for (int i = 0; i < TALLIES; i++) tally_told(&m->tallies[i], NULL);
    world_heap_take(vm);
    __atomic_store_n(&g->nbeside, g->nbeside - 1, __ATOMIC_RELAXED);
    g->cycle_marked += m->marked;
    g->cycle_boxes += m->boxes;
    world_heap_give(vm);
    m->marked = m->boxes = 0;
    return 1;
}
/* Until nothing is left in the pool nor in anybody's hands, who may give some
   of it back. (It is not asked for in one look: one that goes too soon is
   missed, and who stopped the world looks again once all are gone) */
static void until_none(VM *vm) {
    for (unsigned n = 1; ; n++) {
        if (marks_some(vm)) { n = 0; continue; }
        if (!cycle_gray(vm) && !__atomic_load_n(&vm->gc.nbeside, __ATOMIC_RELAXED)) return;
        if (n % 64 != 0) continue;
        sys_thread_rests();
        if (__atomic_load_n(&vm->shared->world->collectors->failed, __ATOMIC_ACQUIRE)) return;
    }
}
static void helps(VM *vm, int number) {
    Collector *c = vm->shared->world->collectors->of[number];
    if (!c) return;   /* (none was made for want of memory) */
    vm->collector = c;
    if (!setjmp(c->out)) until_none(vm);
    vm->collector = NULL;
}
void cycle_rest(VM *vm) {
    Collectors *all = vm->shared->world->collectors;
    gives_part(vm);
    vm->own->collects = COLLECTS_FIRST;
    while (cycle_gray(vm)) {
        if (all->most > 1) (void)world_invites(vm, all->most - 1, helps);
        until_none(vm);
        if (all->most > 1) (void)world_dismisses(vm);
        if (__atomic_load_n(&all->failed, __ATOMIC_ACQUIRE)) (void)collector_awaits(all->of[0], 63);   /* (which ends the program) */
    }
    vm->own->collects = COLLECTS_NOT;
}
#else
int cycle_gray(const VM *vm) { return vm->gc.ngray || vm->gc.ngray_parts; }
void cycle_rest(VM *vm) { (void)vm; }
#endif

/* The marking of a cycle of the low-pause collector (cycle.c) by the workers
   of a program that has several, beside each other and beside the fibers that
   run (docs/runtime.md, A cycle among several; the concurrent-runtime
   roadmap's M18, D37, D38). A cycle begins and ends in the stop of a minor
   collection; between two stops the workers mark what it has found, in parts.

   THE POOL. What is still to be scanned is in GcState.gray, with the rest of
   long objects in gray_parts and the fibers whose stacks are to be walked in
   gray_fibers, under the heap's lock. A worker that marks takes
   the last few of them, keeps what they reach for itself, gives the older half
   of it back where it has much or the pool has nothing, and all that it has
   left when it leaves off: after its part, when nothing is left, or when a stop
   is asked for, which it looks for between two objects and between two parts of
   a long one. So whenever the world stands still everything that is left is in
   the pool. There is no search for the end while the workers run, which would
   have to know of what each of them holds; the stop looks into the pool.

   WHO MARKS. A worker that has nothing to do, before it sleeps, until the pool
   is empty or something comes for it (fiber.c, rests), and one that sleeps is
   woken for it where a stop finds more in the pool than those awake will take
   (cycle_wakes). And a worker that runs fibers, as it comes for another piece
   of the nursery (heap.c, alloc_among): as many bytes as the cycle's pace asks
   for those it has allocated (cycle.c), so that the cycle is at its end before
   the old space is full where nobody is idle. Where it is full all the same, or
   a full collection is asked for, the stop is not over before all is marked:
   then those who wait for its end mark too (cycle_rest), until the pool is empty
   and nobody has any more in hand.

   WHAT RUNS MEANWHILE. An object of the old space stays where it is while a
   cycle marks, and so does whatever is in it but for what fibers write there: a
   cell, an element of an array, a suspension that goes under evaluation or is
   updated (looked_at). A marker reads a field once: what it finds is
   what was there at the cycle's begin, or something newer. What was there and
   is written over is in the log of who wrote (gc_shade_old), before the store,
   and what is newer is not the snapshot's to keep: young, and left out here, or
   promoted or made since, and marked where it was placed. No object is freed
   and none is promoted but in a stop.

   The marks are gc/together.h's, a test and then an atomic or; a large object
   and, with the tables of caf.c, a function's group and a global are who
   claims them. A fiber whose name a marker comes to is the next that it takes
   (Worker.named): it claims the stack, and leaves it where another marker has
   it, or the worker that ran it since (fibers.c). Those that a worker names as
   it wakes them go to the pool in the next stop. */
#include "gc/collectors.h"

#ifdef COLLECT_MANY
#define TAKES 256              /* so many objects are taken from the pool at a time */
#define TAKES_FIBERS 16        /* or so many fibers */
#define KEEPS 1024             /* a worker that has more to scan gives half of it back; and any that has two, where the pool is empty */
#define FIELDS_AT_ONCE 512
#define FIELD_WORK 8           /* cycle.c's: the work of a field, and of an object marked, in bytes of a field */
#define OBJECT_WORK 64

/* what a worker that marks has of its own */
struct Marker {
    Obj **gray;                /* what it has still to scan: [oldest, n), of which it takes the last and gives away the oldest */
    size_t n, oldest, cap;
    GrayPart part;             /* the rest of a long object; .of NULL: none */
    size_t marked, boxes;      /* since it took from the pool: GcState's cycle_marked and cycle_boxes */
    size_t stacks;             /* and the bytes of the stacks that it walked, which are its work as well */
    uint64_t objects;
    size_t did;                /* the bytes it marked in the last part */
    size_t owes;               /* and those that its worker is to mark still for what it has allocated, */
    uint64_t of;               /* in the cycle before which so many have ended */
    Tally tallies[TALLIES];    /* bytes marked in a chunk that Chunk.marked has not yet */
#ifdef RUNE_PLACES
    const Obj *at;
#endif
};
#ifdef RUNE_PLACES
const Obj *cycle_at(const VM *vm) { return vm->own->marks->at; }
#define AT_ONE(vm, m, o, place) do { (m)->at = (o); AT((vm), (place)); } while (0)
#else
#define AT_ONE(vm, m, o, place) ((void)0)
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
    return __atomic_load_n(&vm->gc.ngray, __ATOMIC_RELAXED) || __atomic_load_n(&vm->gc.ngray_parts, __ATOMIC_RELAXED)
        || __atomic_load_n(&vm->gc.ngray_fibers, __ATOMIC_RELAXED);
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
/* the same of the fibers of a list, which is empty then */
static int gives_fibers(VM *vm, FiberList *l) {
    GcState *g = &vm->gc;
    if (!l->n) return 1;
    if (g->ngray_fibers + l->n > g->gray_fibers_cap) {
        size_t cap = g->gray_fibers_cap ? 2 * g->gray_fibers_cap : 64;
        while (cap < g->ngray_fibers + l->n) cap *= 2;
        Fiber **m = realloc(g->gray_fibers, cap * sizeof *m);
        if (!m) return 0;
        g->gray_fibers = m;
        g->gray_fibers_cap = cap;
    }
    memcpy(g->gray_fibers + g->ngray_fibers, l->of, l->n * sizeof *l->of);
    __atomic_store_n(&g->ngray_fibers, g->ngray_fibers + l->n, __ATOMIC_RELAXED);
    l->n = 0;
    return 1;
}
void cycle_fibers(VM *vm) {
    world_heap_take(vm);
    int room = 1;
    FOR_WORKERS(vm, k) room = room && gives_fibers(vm, &k->own->named);
    world_heap_give(vm);
    if (!room) vm_no_memory(vm, NULL);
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
    if (g->ngray_fibers) {
        FiberList *l = &vm->own->named;
        while (g->ngray_fibers && l->n < TAKES_FIBERS) {
            fiber_list(vm, l, g->gray_fibers[g->ngray_fibers - 1]);
            __atomic_store_n(&g->ngray_fibers, g->ngray_fibers - 1, __ATOMIC_RELAXED);
        }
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
        AT_ONE(vm, m, o, AT_MARKS);
        if (!CLAIMS(los_marks(o), 1)) return;
        h = header_of(forward_read(header(o)));
        size = obj_size_huge(o);
    } else {
        size_t off = (size_t)((char *)o - (char *)c);
        uint64_t *w = &chunk_cmarks(c)[off >> 9], bit = (uint64_t)1 << (off >> 3 & 63);
        if (mark_there(w, bit)) return;
        AT_ONE(vm, m, o, AT_MARKS);
        if (!mark_sets(w, bit)) return;
        h = header_of(forward_read(header(o)));
        size = obj_size(&h);
        Tally *t = &m->tallies[((uintptr_t)c / CHUNK_SIZE) % TALLIES];
        if (t->of != c) tally_told(t, c);
        t->bytes += size;
        if (obj_kind(&h) == K_REAL || obj_kind(&h) == K_BOX) m->boxes += size;
    }
    m->marked += size;
    m->objects++;
    if (!obj_has_fields(&h)) return;
    if (m->n == m->cap) grows(vm, &m->gray, &m->cap);
    m->gray[m->n++] = o;
}
static void found_at(VM *vm, Value *v) { found(vm, vm->own->marks, SLOT_READ(v)); }
static void found_code(VM *vm, Value word) { caf_word(vm, word, found_at); }

/* An object taken: how many of its fields hold values. Of one whose code may
   run the function's table is taken, and of one that names a fiber, that fiber
   is named. Both are in its first word, and a suspension may go under evaluation,
   be updated or be left by a raise as this looks at it (together.h,
   first_read). Where it is another by the time that this has read the word
   there is nothing to be made up for: what the suspension held is in a log
   by then (gc_blackholes), and who evaluates it runs, whose stack the cycle has or
   takes from him. In THUNK_UPDATED, which no stop ever finds, it holds
   nothing that is to be taken: a value, or the name of who runs -- but
   where THUNK_WAITED is beside that, its evaluator has only asked whether
   anybody waits (obj_settles), and is to find that somebody does. Then the word
   names the last who does, as before and after, and nothing else may: the
   evaluator, who sees to them with the scheduler's lock, may come by that lock in
   the next cycle.

   The orders. All loads here are acquire. What each is paired with is a store
   that is release in C, as every store is on x86-64, where alone there are
   several workers; compiled code has the same stores in the same order.
     The header, before the word. With the state that a BLACKHOLE stores after
   the name (vm_blackhole_slow; ms_own_claimed, masm.c), or a raise after its
   own (left_alone): the word is that name then, and not the index that was
   there. With K_IND, which an UPDATE stores last (obj_ind_kind in
   vm_update_slow; UPDATE in emit.c): the first field, read below, is the value.
   Nothing hangs on a claim (obj_claim, ms_claim), which leaves the word, nor on
   who comes to wait (obj_awaited, waits), who finds a name there and leaves one.
     The word, before the header's second look. With who stored it (obj_name, and
   an UPDATE's value): the header is then no older than what he had stored in it
   before, which is the claim or THUNK_UPDATED (obj_settles, ms_settles). This
   one keeps the two looks apart; the second is acquire because it is the first
   of the next round. And with who puts back a fiber's name that he had taken out
   (parking.h: FIBER_HELD), for what is read of the fiber.
     A field. With the store that put a value there, behind the barrier (vm.h;
   ms_store_field and ms_set_field, masm.c): an object that was made since the
   last stop is as its maker left it, whose header `found` reads.
     An array that becomes a vector (obj_freeze) has another kind and nothing else,
   and either is scanned alike, so that no order matters there; and what a
   suspension held is in a log, which none but its worker reads before a stop. */
static uint64_t looked_at(VM *vm, Obj *o, int cafs) {
    for (uint64_t was = forward_read(header(o)); ; ) {
        const Obj h = header_of(was);
        const int names = obj_kind(&h) == K_THUNK && (gc_names_fiber(&h) || h.contag == (THUNK_WAITED | THUNK_UPDATED)), code = cafs && caf_runs(&h);
        if (names || code) {
            Value first;
            AT_ONE(vm, vm->own->marks, o, AT_READS);
            if (!first_read(header(o), &was, &obj_fields(o)[0], &first)) continue;
            if (h.contag == THUNK_FIBER && first == FIBER_HELD) { sys_thread_rests(); continue; }   /* (another has the fiber for a few instructions, and does not stop in them) */
            if (names) gc_fiber_by(vm, h.contag, first);
            if (code) caf_word(vm, first, found_at);
        }
        return obj_kind(&h) < K_THUNK && obj_len(&h) == LEN_ESCAPE ? obj_length(o) : obj_scanned_fields(&h);
    }
}

/* ---- the marking ---- */

static struct Marker *marker(VM *vm) {
    Worker *w = vm->own;
    if (!w->marks && !(w->marks = calloc(1, sizeof *w->marks))) vm_no_memory(vm, NULL);
    if (!w->walks && !(w->walks = calloc(1, sizeof *w->walks))) vm_no_memory(vm, NULL);
    if (!w->marks->cap) grows(vm, &w->marks->gray, &w->marks->cap);
    return w->marks;
}
size_t cycle_beside(VM *vm, size_t want, size_t most) {
    GcState *g = &vm->gc;
    if (!cycle_gray(vm)) return 0;
    struct Marker *m = marker(vm);
    FiberList *fibers = &vm->own->named;
    const int cafs = g->cycle_cafs, in_stop = vm->own->collects != COLLECTS_NOT;
    size_t work = 0;
    world_heap_take(vm);
    int any = g->nbeside < vm->shared->world->collectors->most && (fibers->n || takes(vm, m));
    __atomic_store_n(&g->nbeside, g->nbeside + any, __ATOMIC_RELAXED);
    world_heap_give(vm);
    if (!any) return 0;
    vm->walker = vm->own->walks;
    while (m->marked + m->stacks < want && work < most && (in_stop || !(vm_asked(vm) & INTERRUPT_STOP))) {
        if (m->n == m->oldest && !m->part.of && !fibers->n) {
            world_heap_take(vm);
            any = takes(vm, m);
            world_heap_give(vm);
            if (!any) break;
        }
        AT(vm, AT_PARTS);
        uint64_t objects = m->objects;
        if (fibers->n) {
            const size_t slots = gc_fiber_walked(vm, fibers->of[--fibers->n], found_at, found_code);
            if (slots) m->stacks += slots * sizeof(Value) + sizeof(Fiber);
            work += slots * FIELD_WORK + (size_t)(m->objects - objects + 1) * OBJECT_WORK;
            continue;
        }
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
        work += (size_t)(to - p.at) * FIELD_WORK + (size_t)(m->objects - objects) * OBJECT_WORK;
        if (to < p.end) m->part = (GrayPart){p.of, to, p.end};
        const size_t has = m->n - m->oldest;
        if (has > KEEPS || (has > 1 && !cycle_gray(vm))) gives_older(vm, m);
    }
    vm->walker = NULL;
    for (int i = 0; i < TALLIES; i++) tally_told(&m->tallies[i], NULL);
    world_heap_take(vm);
    int room = gives(vm, m->gray + m->oldest, m->n - m->oldest, &m->part) && gives_fibers(vm, fibers);
    __atomic_store_n(&g->nbeside, g->nbeside - 1, __ATOMIC_RELAXED);
    __atomic_store_n(&g->cycle_marked, g->cycle_marked + m->marked, __ATOMIC_RELAXED);
    __atomic_store_n(&g->cycle_walked, g->cycle_walked + m->stacks, __ATOMIC_RELAXED);
    m->did = m->marked + m->stacks;
    g->cycle_boxes += m->boxes;
    if (!in_stop) { g->beside += m->marked; g->parts++; }
    world_heap_give(vm);
    if (!room) vm_no_memory(vm, NULL);
    m->n = m->oldest = 0;
    m->part.of = NULL;
    m->marked = m->boxes = m->stacks = 0;
    m->objects = 0;
    return work;
}
/* A worker's part for what it has allocated: so many bytes more, and those that
   it has not got to before, since a stop was asked for, others had all there
   was or the work of one part came to its end. */
void cycle_owes(VM *vm, size_t bytes, size_t most) {
    struct Marker *m = marker(vm);
    if (m->of != vm->gc.cycles) { m->of = vm->gc.cycles; m->owes = 0; }
    m->owes = m->owes + bytes > CYCLE_OWED ? CYCLE_OWED : m->owes + bytes;
    m->did = 0;
    (void)cycle_beside(vm, m->owes, most);
    m->owes -= m->did < m->owes ? m->did : m->owes;
}
/* In the stop, at the end of what a minor collection does: as many of those
   who sleep for want of work are woken as there is work for in the pool. They
   come inside once the stop is over (world_rests) */
void cycle_wakes(VM *vm) {
    if (vm->gc.marking) gives_part(vm);
    size_t packets = vm->gc.marking ? vm->gc.ngray_parts + (vm->gc.ngray_fibers + TAKES_FIBERS - 1) / TAKES_FIBERS + (vm->gc.ngray + TAKES - 1) / TAKES : 0;
    world_marks(vm, packets > WORKERS_MOST ? WORKERS_MOST : (int)packets);
}

/* ---- in the stop, to the end ---- */

/* Until nothing is left in the pool nor in anybody's hands, who may give some
   of it back. (It is not asked for in one look: one that goes too soon is
   missed, and who stopped the world looks again once all are gone) */
static void until_none(VM *vm) {
    for (unsigned n = 1; ; n++) {
        if (cycle_beside(vm, SIZE_MAX, SIZE_MAX)) { n = 0; continue; }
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
int cycle_gray(const VM *vm) { return vm->gc.ngray || vm->gc.ngray_parts || vm->gc.ngray_fibers; }
void cycle_fibers(VM *vm) { (void)vm; }
size_t cycle_beside(VM *vm, size_t want, size_t most) { (void)vm; (void)want; (void)most; return 0; }
void cycle_owes(VM *vm, size_t bytes, size_t most) { (void)vm; (void)bytes; (void)most; }
void cycle_wakes(VM *vm) { (void)vm; }
void cycle_rest(VM *vm) { (void)vm; }
#endif

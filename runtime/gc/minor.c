/* The nursery and the minor collection (docs/plans/garbage-collector-v2.md,
   M3; D2, D6). The nursery (nursery.c) is the room of the workers' allocs;
   a minor collection copies every object of it that is reached into the old space -- the heap's last chunk
   and those after it, or the large-object space for a large one -- and
   empties it. What reaches the nursery from the old space is in the cards
   the barrier marked (gc_write) and in the large objects made since the
   last minor collection, whose fill has no barrier (gc.born). */
#include "gc/gc.h"
#include "fiber.h"
#include "world.h"
#include "sys/sys.h"
#include <string.h>

void gc_write(Obj *o, Value *f) { gc_remember(o, f); }

void gc_queue_grow(VM *vm) {
    size_t cap = vm->gc.queue_cap ? 2 * vm->gc.queue_cap : 64;
    Obj **q = realloc(vm->gc.queue, cap * sizeof *q);
    if (!q) vm_no_memory(vm, NULL);
    vm->gc.queue = q;
    vm->gc.queue_cap = cap;
}

void gc_queue_huge(VM *vm, Obj *o) {
    if (vm->gc_nhuge == vm->gc_huge_cap) {
        size_t cap = vm->gc_huge_cap ? 2 * vm->gc_huge_cap : 16;
        Obj **q = realloc(vm->gc_huge, cap * sizeof *q);
        if (!q) vm_no_memory(vm, NULL);
        vm->gc_huge = q;
        vm->gc_huge_cap = cap;
    }
    vm->gc_huge[vm->gc_nhuge++] = o;
}

void gc_born(VM *vm, Obj *o) {
    if (vm->gc.nborn == vm->gc.born_cap) {
        size_t cap = vm->gc.born_cap ? 2 * vm->gc.born_cap : 64;
        Obj **b = realloc(vm->gc.born, cap * sizeof *b);
        if (!b) vm_no_memory(vm, NULL);
        vm->gc.born = b;
        vm->gc.born_cap = cap;
    }
    vm->gc.born[vm->gc.nborn++] = o;
}

/* ---- the minor collection ---- */

/* An object copied: the common sizes as moves the compiler knows, as
   copy.c's copy_obj */
static inline void copy_small(Obj *n, const Obj *o, size_t size) {
    switch (size) {
    case OBJ_SIZE_FIELDS(1): memcpy(n, o, OBJ_SIZE_FIELDS(1)); break;
    case OBJ_SIZE_FIELDS(2): memcpy(n, o, OBJ_SIZE_FIELDS(2)); break;
    case OBJ_SIZE_FIELDS(3): memcpy(n, o, OBJ_SIZE_FIELDS(3)); break;
    case OBJ_SIZE_FIELDS(4): memcpy(n, o, OBJ_SIZE_FIELDS(4)); break;
    case OBJ_SIZE_FIELDS(5): memcpy(n, o, OBJ_SIZE_FIELDS(5)); break;
    case OBJ_SIZE_FIELDS(6): memcpy(n, o, OBJ_SIZE_FIELDS(6)); break;
    default: memcpy(n, o, size); break;
    }
}

/* A young object reached: its copy in the old space, made once */
static Obj *promote(VM *vm, Obj *o) {
    if (obj_forwarded(o)) return obj_forwarding(o);
    GcState *g = &vm->gc;
    GcCounts *count = &vm->gc_counts;
    count->objects++;
    size_t size = obj_size(o);
    Obj *n;
    if (size >= g->los_min) {
        /* a large object made in the nursery (by compiled code, which knows
           no large-object space) goes there now, and is scanned with the
           objects promoted */
        n = los_alloc(vm, size, obj_has_fields(o));
        memcpy(n, o, size);
        gc_queue(vm, n);
    } else if (g->old_kind == OLD_IMMIX) {
        /* bumped into a hole of the old space, and scanned from the queue,
           the last promoted first: approximately depth first, so that an
           object's fields are promoted near it (D11, M7: the bootstrap's
           task-clock 0.91 of the breadth-first order of a scan in place) */
        n = immix_place_fast(vm, size);
        copy_small(n, o, size);
        if (obj_has_fields(n)) gc_queue(vm, n);
    } else if (g->old_kind == OLD_SEGFIT) {
        /* a cell of its class, scanned from the queue */
        n = segfit_place_fast(vm, size);
        copy_small(n, o, size);
        if (g->marking) cycle_black(vm, n, size);   /* newer than the cycle's snapshot (cycle.c) */
        if (obj_has_fields(n)) gc_queue(vm, n);
    } else if (g->old_kind != OLD_COPY) {
        /* placed where the old space has room, and scanned from the queue */
        n = old_place(vm, size);
        memcpy(n, o, size);
        if (obj_has_fields(n)) gc_queue(vm, n);
    } else {
        Chunk *to = g->last;
        if (size > chunk_room(to) - to->used) {
            to = chunk_take(vm, 0, CHUNK_OLD, 1);
            chunk_append(vm, to);
        }
        n = (Obj *)(chunk_payload(to) + to->used);
        copy_small(n, o, size);
        chunk_note(to, to->used, size);
        to->used += size;
        g->closed += size;
    }
    if (obj_kind(o) == K_REAL || obj_kind(o) == K_BOX) g->old_boxes += size;
#ifdef RUNE_GC_BITS
    {
        int age = obj_gc_bits(n) & OBJ_GC_AGE;
        if (age != OBJ_GC_AGE) age += OBJ_GC_AGE_ONE;
        obj_set_gc_bits(n, age | ((size & 8) ? OBJ_GC_REMEMBERED : 0) | ((vm->shared->gc_count & 1) ? OBJ_GC_PINNED : 0));
    }
#endif
    count->promoted += size;
    obj_forward(o, n);
    return n;
}

/* A field's promotion: what it holds, where young, copied out of the
   nursery; a young indirection or selector shortcut first (D18; D17's C:
   gc_shortcut_walk, gc.h), entered only for a suspension or an
   indirection, one comparison, out of line -- through the guard and past
   the pin where the program has lazy ML's suspensions (guard: Program's
   reruns), which no program of SML or Haskell has. In line where the scan
   of an object runs it field by field (scan_object, scan_range), which
   asks reruns once an object and runs a loop of each; out of line
   (promote_value) elsewhere, as the C compiler chose before M26. With the
   guard in line it chose otherwise, and every program paid a call a field
   (+1.3% instructions on SML's queens). The comparison costs SML's
   collections about 2% of their instructions, and a whole run 0.01%
   (D17's C, measured). */
#if defined(__GNUC__)
__attribute__((always_inline))
#endif
static inline int promote_field(VM *vm, Value *v, int guard) {
    if (!val_is_ptr(*v) || !heap_is_young(vm, val_ptr(*v))) return 0;
    if (obj_kind(val_ptr(*v)) >= K_THUNK) {
        gc_shortcut_walk(vm, v, 1, 1, guard);
        if (!val_is_ptr(*v) || !heap_is_young(vm, val_ptr(*v))) return 0;
    }
    *v = mk_ptr(promote(vm, val_ptr(*v)));
    return 1;
}
#if defined(__GNUC__)
__attribute__((noinline))
#endif
static int promote_value(VM *vm, Value *v) { return promote_field(vm, v, vm->prog.reruns); }
/* a global written since the last minor collection (gc.h, MINOR_ROOTS) */
static void promote_global(VM *vm, Value *v) {
    vm->gc_counts.other_roots++;
    (void)promote_value(vm, v);
}

static void promote_obj(VM *vm, Obj **o) {
    if (*o && heap_is_young(vm, *o)) *o = promote(vm, *o);
}
static void promote_root(VM *vm, Value *v) { (void)promote_value(vm, v); }

#define COUNTS(vm) (&(vm)->gc_counts)
#define CARD_COVERS chunk_object_covering
#define CARD_NEXT chunk_bits_next
#include "gc/minor_body.h"

/* The fibers' part of the roots (fibers.c): the running one's values, and
   the values and the stacks, from each one's watermark up, of those that
   ran, were given a value or were made since the last minor collection;
   no other holds anything young */
static void minor_touched(VM *vm, const Fiber *runs, FiberList *l) {
    for (size_t i = 0; i < l->n; i++) minor_fiber(vm, runs, l->of[i]);
    l->n = 0;
}
static void minor_fibers(VM *vm) {
    Fibers *s = &vm->shared->sched;
    gc_fiber_values(vm, vm->fiber, promote_root);
    if (!vm->own && !s->touched.n) return;
    FiberWalk w;
    fiber_walk_begin(vm, &w);
    if (!vm->own) minor_touched(vm, w.runs, &s->touched);
    else FOR_WORKERS(vm, k) minor_touched(vm, w.runs, &k->own->touched);   /* (whoever let it go has it on its own) */
    fiber_walk_end(vm, &w);
}

/* A chunk's dirty cards. The barrier's summary first: a chunk none of whose
   cards it marked is not looked at, whatever its size (gc.h) */
static void scan_dirty(VM *vm, Chunk *c) {
    if (!c->dirty_any) return;
    c->dirty_any = 0;
    scan_blocks(vm, c, 0, c->size >> GC_BLOCK_SHIFT);
}

/* a born object's fields (a large object's), which may be of the length
   escape (value.h): out of line, so that minor_into stays as it was */
#if defined(__GNUC__)
__attribute__((noinline))
#endif
static void scan_huge(VM *vm, Obj *o, uint64_t n) {
    Value *f = obj_fields(o);
    if (vm->prog.reruns) for (uint64_t i = 0; i < n; i++) promote_field(vm, &f[i], 1);
    else for (uint64_t i = 0; i < n; i++) promote_field(vm, &f[i], 0);
}

/* everything that is reached copied out of the nursery, by one collector */
static void minor_copy(VM *vm) {
    GcState *g = &vm->gc;
    Chunk *start = g->last;
    size_t start_at = start->used;
    g->nqueue = 0;
    size_t low = vm_frames_low(vm);
    if (low > vm_frame_id(vm)) low = vm_frame_id(vm);
    gc_pin_running(vm, 0);
    minor_stack(vm, low);
#define PROMOTE_ROOT_VALUE(v) (vm->gc_counts.other_roots++, promote_value(vm, (v)))
#define PROMOTE_ROOT_OBJ(o) (vm->gc_counts.other_roots++, promote_obj(vm, (o)))
    if (vm->prog.suspends) caf_note_written(vm);   /* the CAFs counted (caf.c), before the marks below are cleared */
    MINOR_ROOTS(vm, PROMOTE_ROOT_VALUE, PROMOTE_ROOT_OBJ, promote_global, low);
#undef PROMOTE_ROOT_VALUE
#undef PROMOTE_ROOT_OBJ
    if (vm->shared->sched.used) minor_fibers(vm);
    for (Chunk *c = g->first; c; c = c->next) scan_dirty(vm, c);
    for (Chunk *c = g->los; c; c = c->next) scan_dirty(vm, c);
    for (size_t i = 0; i < g->nborn; i++) {
        vm->gc_counts.remembered++;
        /* a born object may be a huge one's, of the length escape */
        uint64_t n = obj_has_fields(g->born[i]) ? obj_scanned_fields_huge(g->born[i]) : 0;
        vm->gc_counts.fields += n;
        if (n) scan_huge(vm, g->born[i], n);
    }
    g->nborn = 0;
    /* Cheney's scan of what was promoted: the copying old space from where
       it ended, and the large objects that were made of young ones, until
       neither has more; a non-moving space's from the queue, last first */
    Chunk *c = g->old_kind == OLD_COPY ? start : NULL;
    size_t at = start_at;
    for (;;) {
        while (c) {
            while (at < c->used) {
                Obj *o = (Obj *)(chunk_payload(c) + at);
                scan_object(vm, o);
                at += obj_size(o);
            }
            if (!c->next) break;
            c = c->next;
            at = 0;
        }
        if (!g->nqueue) break;
        scan_object(vm, g->queue[--g->nqueue]);
    }
}

static void minor_into(VM *vm) {
    GcState *g = &vm->gc;
    if (!worlds(vm) || !minor_many(vm)) minor_copy(vm);
    /* --gc-verify: the nursery's old copies made garbage, so that a pointer
       to one left anywhere -- a home of compiled code not loaded again
       after the collection (performance M7) -- is no object's at once, and
       not one that reads as before until the nursery fills again */
    if (vm->shared->gc_verify) {
        nursery_settle(vm);
        for (size_t k = 0; k < g->npieces; k++) memset(piece_at(vm, k), 0xdb, g->pieces[k].used);
    }
    nursery_emptied(vm);
    vm_frames_mark_low(vm, vm_frame_id(vm));
    vm->shared->gc_count++;
    g->minors++;
    g->promoted += vm->gc_counts.promoted;
    g->promoted_last = vm->gc_counts.promoted;
    g->fulls_chosen = 0;
    vm->shared->copied += vm->gc_counts.promoted;
    if (heap_used(vm) > vm->max_live) vm->max_live = heap_used(vm);
}

/* A minor collection, as --gc-log and --gc-verify see it (copy.c, collect_pass) */
void minor_pass(VM *vm) {
    if (vm->shared->gc_verify) heap_verify(vm, "before");
    PassMark m;
    log_pass_begin(vm, &m);
    memset(&vm->gc_counts, 0, sizeof vm->gc_counts);
    if (worlds(vm) && vm->gc.marking) { cycle_hears(vm); memset(&vm->gc_counts, 0, sizeof vm->gc_counts); }
    minor_into(vm);
    int64_t pause = sys_clock_ns() - m.t0;
    vm->gc_ns += pause;
    log_pass_end(vm, &m, "minor", pause);
    if (vm->shared->gc_verify) heap_verify(vm, "after");
}

/* A minor collection, a vm_gc call of its own (log.c's vmgc), and the low-
   pause collector's cycle begun or marked a slice of in the same pause */
void collect_minor(VM *vm) {
    vm->gc_calls++;
    minor_pass(vm);
    cycle_step(vm);
    gc_stressed_errno(vm);
}

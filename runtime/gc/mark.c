/* The frame of the non-moving old spaces (docs/plans/garbage-collector-v2.md,
   M4): chunks whose objects stay where they are placed, and the full
   collection that marks them. A chunk's bits (gc.h) are set where an
   object is placed -- promoted by a minor collection, by a full one, or
   read from an image -- and a full collection clears them and sets them
   again for what it reaches, so that they are at once its marks, the
   starts of its objects and what a walk of it visits: a dead object or a
   hole is never parsed. Its own placement bumps through a chunk and takes a
   chunk again only when a full collection found nothing in it; the old
   spaces measured at the gate place into the holes of their chunks. */
#include "gc/gc.h"
#include "world.h"
#include "sys/sys.h"
#include <string.h>

/* ---- the bits ---- */

size_t chunk_bits_next(Chunk *c, size_t at) {
    size_t off = c->payload + at, end = c->payload + c->top;
    if (off >= end) return CHUNK_END;
    const uint64_t *bits = chunk_bits(c);
    size_t w = off >> 9, last = (end - 1) >> 9;
    uint64_t word = bits[w] & (~(uint64_t)0 << (off >> 3 & 63));
    for (;;) {
        if (word) {
            size_t found = ((w << 6) + (size_t)__builtin_ctzll(word)) << 3;
            return found < end ? found - c->payload : CHUNK_END;
        }
        if (++w > last) return CHUNK_END;
        word = bits[w];
    }
}

/* The object whose bytes hold payload offset at: the last bit at or before
   it, if that object reaches it. No object of these chunks is as large as
   a large one (8 KiB at most: 16 words of bits), so the search goes no
   further back. */
size_t chunk_object_covering(Chunk *c, size_t at) {
    size_t off = c->payload + at;
    const uint64_t *bits = chunk_bits(c);
    size_t w = off >> 9, lowest = c->payload >> 9;
    uint64_t word = bits[w] & (~(uint64_t)0 >> (63 - (off >> 3 & 63)));
    for (;;) {
        if (word) {
            size_t found = ((w << 6) + 63 - (size_t)__builtin_clzll(word)) << 3;
            return found + obj_size((Obj *)((char *)c + found)) > off ? found - c->payload : CHUNK_END;
        }
        if (w == lowest || (off >> 9) - w > 16) return CHUNK_END;
        word = bits[--w];
    }
}

static void bits_clear(Chunk *c) { memset(chunk_bits(c), 0, c->size >> 6); }

/* ---- placement ---- */

static Chunk *mark_chunk(VM *vm) {
    Chunk *c = chunk_take(vm, 0, CHUNK_MARK, 1);
    bits_clear(c);
    c->top = 0;
    chunk_append(vm, c);
    return c;
}

Obj *mark_place(VM *vm, size_t size) {
    Chunk *c = vm->gc.last;
    if (!c || c->kind != CHUNK_MARK || size > chunk_room(c) - c->top) c = mark_chunk(vm);
    size_t at = c->top;
    c->top += size;
    c->used += size;
    vm->gc.closed += size;
    chunk_bit_set(c, c->payload + at);
    return (Obj *)(chunk_payload(c) + at);
}

/* The place of an object put into the old space: by the old space's own
   placement (the frame's, mark_place, or a measured one's) */
Obj *old_place(VM *vm, size_t size) {
    switch (vm->gc.old_kind) {
    case OLD_IMMIX: return immix_place(vm, size);
    case OLD_SEGFIT: return segfit_place(vm, size);
    default: return mark_place(vm, size);
    }
}

/* The heap's chunks made non-moving where a nursery is made in front of a
   heap that has objects already (heap_init's, an image's first): their
   objects lie side by side, and each gets its bit. */
void mark_adopt(VM *vm) {
    for (Chunk *c = vm->gc.first; c; c = c->next) {
        if (c->kind == CHUNK_MARK) continue;
        /* a huge chunk has no bits: a run is made only where there is no
           nursery, and the objects heap_init and an image's first make,
           before one, are small */
        if (c->huge) vm_fatal(vm, "a huge chunk in front of a nursery");
        bits_clear(c);
        c->kind = CHUNK_MARK;
        c->top = c->used;
        for (size_t at = 0; at < c->used; at += obj_size((Obj *)(chunk_payload(c) + at)))
            chunk_bit_set(c, c->payload + at);
    }
    if (vm->gc.old_kind == OLD_IMMIX) immix_adopted(vm);
    if (vm->gc.old_kind == OLD_SEGFIT) segfit_adopted(vm);
}

/* ---- the full collection ---- */

static Obj *mark_obj(VM *vm, Obj *o) {
    if (heap_is_young(vm, o)) {
        /* a young object reached: promoted, as a minor collection would */
        if (obj_forwarded(o)) return obj_forwarding(o);
        GcState *g = &vm->gc;
        GcCounts *count = &vm->gc_counts;
        size_t size = obj_size(o);
        Obj *n;
        if (size >= g->los_min) {
            n = los_alloc(vm, size, obj_has_fields(o));
            memcpy(n, o, size);
            los_mark(vm, n);
        } else {
            n = old_place(vm, size);
            memcpy(n, o, size);
            if (obj_has_fields(n)) gc_queue(vm, n);
        }
        if (obj_kind(o) == K_REAL || obj_kind(o) == K_BOX) g->to_boxes += size;
        count->objects++;
        g->to_used += size;
        obj_forward(o, n);
        return n;
    }
    Chunk *c = chunk_of(o);
    if (c->kind == CHUNK_LOS) { los_mark(vm, o); return o; }
    size_t off = (size_t)((char *)o - (char *)c);
    if (!chunk_bit(c, off)) {
        if (obj_forwarded(o)) return obj_forwarding(o);   /* evacuated already (immix.c) */
        GcState *g = &vm->gc;
        GcCounts *count = &vm->gc_counts;
        size_t size = obj_size(o);
        if (g->old_kind == OLD_IMMIX) {
            Obj *n = immix_marked(vm, c, o, size);
            if (n != o) {
                /* evacuated: placed, its bit set, to be scanned there */
                if (obj_kind(n) == K_REAL || obj_kind(n) == K_BOX) g->to_boxes += size;
                count->objects++;
                g->to_used += size;
                if (obj_has_fields(n)) gc_queue(vm, n);
                return n;
            }
        }
        chunk_bit_set(c, off);
        c->used += size;
        g->closed += size;
        if (obj_kind(o) == K_REAL || obj_kind(o) == K_BOX) g->to_boxes += size;
        count->objects++;
        if (obj_has_fields(o)) gc_queue(vm, o);
    }
    return o;
}

/* A field's mark, an indirection or selector shortcut first (D18; D17's
   C: gc_shortcut_walk, gc.h; one thread, so no race with the program),
   entered only for a suspension or an indirection, through the guard and
   past the pin where the program has lazy ML's suspensions (guard). In
   line where the queue's objects are scanned field by field, a loop of
   each guard, out of line (mark_value) for the roots, as minor.c's
   promote_field is. */
#if defined(__GNUC__)
__attribute__((always_inline))
#endif
static inline void mark_field(VM *vm, Value *v, int guard) {
    if (!val_is_ptr(*v)) return;
    if (obj_kind(val_ptr(*v)) >= K_THUNK) {
        gc_shortcut_walk(vm, v, 1, 0, guard);
        if (!val_is_ptr(*v)) return;
    }
    *v = mk_ptr(mark_obj(vm, val_ptr(*v)));
}
#if defined(__GNUC__)
__attribute__((noinline))
#endif
static void mark_value(VM *vm, Value *v) { mark_field(vm, v, vm->prog.reruns); }
#define MARK_VALUE(v) (vm->gc_counts.other_roots++, mark_value(vm, (v)))
#define MARK_OBJ(o) (vm->gc_counts.other_roots++, *(o) = mark_obj(vm, *(o)))
static void mark_objp(VM *vm, Obj **o) { vm->gc_counts.other_roots++; *o = mark_obj(vm, *o); }

/* The marking where the program keeps its globals by CAF tables (caf.c):
   each object whose code may run taking its function's table, and the
   frames' closures taken last, a reference that reaches one of them
   marked the frames' alone so far taking its function's table. */
static inline void caf_late_value(VM *vm, Value *v, int guard);
static void caf_late_global(VM *vm, Value *v) { caf_late_value(vm, v, vm->prog.reruns); }
static inline void caf_late_value(VM *vm, Value *v, int guard) {
    mark_field(vm, v, guard);
    if (val_is_ptr(*v)) {
        Obj *o = val_ptr(*v);
        if (caf_only_take(o) && caf_code_due(vm, o)) caf_code(vm, o, caf_late_global);
    }
}
/* The large objects of the length escape (value.h), from the huge queue,
   and what they reach, after the queue's loop has emptied the queue: as
   mark_with_tables_as's first loop (mode 0), its second (1), or
   mark_queue's (2). Out of line, called after the loop, so that the loops
   are compiled as they were (a call in them cost a register). */
static inline void mark_fields_of(VM *vm, Obj *o, uint64_t n, int mode, int guard) {
    if (mode == 0 && caf_runs(o) && caf_code_due(vm, o)) caf_code(vm, o, mark_value);
    if (mode == 1 && caf_runs(o) && !caf_only_has(o) && caf_code_due(vm, o)) caf_code(vm, o, caf_late_global);
    Value *f = obj_fields(o);
    for (uint64_t i = 0; i < n; i++)
        if (mode == 1) caf_late_value(vm, &f[i], guard); else mark_field(vm, &f[i], guard);
}
#if defined(__GNUC__)
__attribute__((noinline, cold))
#endif
static void mark_huge(VM *vm, int mode, int guard) {
    GcState *g = &vm->gc;
    while (vm->gc_nhuge) {
        Obj *o = vm->gc_huge[--vm->gc_nhuge];
        mark_fields_of(vm, o, obj_scanned_fields_huge(o), mode, guard);
        while (g->nqueue) {
            o = g->queue[--g->nqueue];
            mark_fields_of(vm, o, obj_scanned_fields(o), mode, guard);
        }
    }
}
#if defined(__GNUC__)
__attribute__((always_inline))
#endif
static inline void mark_with_tables_as(VM *vm, int guard) {
    GcState *g = &vm->gc;
    do {
        while (g->nqueue) {
            Obj *o = g->queue[--g->nqueue];
            if (caf_runs(o) && caf_code_due(vm, o)) caf_code(vm, o, mark_value);
            Value *f = obj_fields(o);
            uint32_t n = obj_scanned_fields(o);
            for (uint32_t i = 0; i < n; i++) mark_field(vm, &f[i], guard);
        }
        if (vm->gc_nhuge) mark_huge(vm, 0, guard);   /* large objects of the length escape */
    } while (gc_fibers_scan(vm, mark_value, 1, CAFS_LAST));
    while (caf_late(vm, mark_value, mark_objp)) do {
        while (g->nqueue) {
            Obj *o = g->queue[--g->nqueue];
            if (caf_runs(o) && !caf_only_has(o) && caf_code_due(vm, o)) caf_code(vm, o, caf_late_global);
            Value *f = obj_fields(o);
            uint32_t n = obj_scanned_fields(o);
            for (uint32_t i = 0; i < n; i++) caf_late_value(vm, &f[i], guard);
        }
        if (vm->gc_nhuge) mark_huge(vm, 1, guard);   /* of the length escape */
    } while (gc_fibers_scan(vm, caf_late_global, 1, CAFS_LAST));
    caf_end(vm);
}

/* a loop of its own for each guard, as mark_queue's (reruns: lazy ML's) */
static void mark_with_tables(VM *vm) {
    if (vm->prog.reruns) mark_with_tables_as(vm, 1);
    else mark_with_tables_as(vm, 0);
}

/* The marking of a program whose globals are roots, every one: the queue's
   objects and what they reach. Out of line, so that the C compiler's
   registers are the loop's alone. */
static inline void mark_queue_as(VM *vm, int guard) {
    GcState *g = &vm->gc;
    while (g->nqueue) {
        Obj *o = g->queue[--g->nqueue];
        Value *f = obj_fields(o);
        uint32_t n = obj_scanned_fields(o);   /* every field; of an indirection, the first */
        for (uint32_t i = 0; i < n; i++) mark_field(vm, &f[i], guard);
    }
    if (vm->gc_nhuge) mark_huge(vm, 2, guard);   /* of the length escape */
}
#if defined(__GNUC__)
__attribute__((noinline))
#endif
static void mark_queue(VM *vm) {
    if (vm->prog.reruns) mark_queue_as(vm, 1);
    else mark_queue_as(vm, 0);
}

/* Whether a full collection compacts the old space: where --heap-limit is
   set and the old space's chunks pass it by a quarter -- what lives in it
   spread over a quarter more than the limit -- or at every full collection
   under --gc-compact, to test it (D4). Not where they pass it by less: a
   heap at its limit holds that much, holes or no, and its holes are
   promotion's to fill, where a slide of a heap of gigabytes is a pause of
   seconds (Rune compiling MLton under a limit of 5 GiB compacted at every
   full collection near it, 18 s each; M7). */
static int at_limit(const VM *vm) {
    if (vm->gc.compact_always) return 1;
    if (!vm->shared->heap_limit) return 0;
    size_t footprint = 0;
    for (const Chunk *c = vm->gc.first; c; c = c->next) footprint += c->size;
    return footprint - footprint / 5 > vm->shared->heap_limit;   /* footprint > limit * 5/4, wrapping nowhere */
}

/* The frame's sweep: a chunk with nothing marked in it given back (but
   the one it places into, which starts again from its payload) */
static void mark_sweep(VM *vm) {
    GcState *g = &vm->gc;
    Chunk **at = &g->first, *last = NULL;
    while (*at) {
        Chunk *c = *at;
        if (!c->used) {
            if (c != g->last) {
                *at = c->next;
                chunk_give(vm, c);
                continue;
            }
            c->top = 0;
        }
        last = c;
        at = &c->next;
    }
    g->last = last;
}

/* everything that is reached marked, by one collector */
static void mark_one(VM *vm) {
    gc_pin_running(vm, 1);
    gc_fibers_begin(vm);
    if (caf_begin(vm)) {
        /* a program with suspensions: a global kept only where live code
           reaches it (caf.c), the frames' closures last */
        caf_frames(vm, mark_value, 1, 0);
        gc_stack_roots(vm, mark_value);   /* the frames caf_frames walked, their closures set aside */
        caf_frames_forget(vm);
        caf_roots(vm, mark_value, mark_objp);   /* (the stack VM's frames' closures set aside too) */
        caf_back(vm);
        if (vm->shared->sched.used) gc_fibers_roots(vm, mark_value);
        mark_with_tables(vm);
        gc_fibers_sweep(vm, 1);
    } else {
        gc_stack_roots(vm, mark_value);
        OTHER_ROOTS(vm, MARK_VALUE, MARK_OBJ);
        if (vm->shared->sched.used) gc_fibers_roots(vm, mark_value);
        do mark_queue(vm); while (gc_fibers_scan(vm, mark_value, 1, CAFS_NONE));
        gc_fibers_sweep(vm, 1);
    }
}

/* Every object reached marked, every young one promoted; then the old
   space swept by its own sweep, the large objects not reached freed, and
   the cards cleared: nothing young is left. */
void mark_full(VM *vm) {
    GcState *g = &vm->gc;
    g->closed = 0;
    g->to_used = 0;
    g->to_boxes = 0;
    g->nqueue = 0;
    if (g->old_kind == OLD_IMMIX) immix_full_begin(vm, !worlds(vm));   /* (what several do in place of evacuating: mark_many.c) */
    if (g->old_kind == OLD_SEGFIT) segfit_full_begin(vm);
    for (Chunk *c = g->first; c; c = c->next) {
        bits_clear(c);
        c->used = 0;
    }
    if (!worlds(vm) || !mark_many(vm)) mark_one(vm);

    switch (g->old_kind) {
    case OLD_IMMIX:
        if (at_limit(vm)) {
            /* at the limit: slid down, its lines and blocks made again (D4) */
            compact_old(vm);
            g->ix_in_full = 0;
            immix_adopted(vm);
        } else immix_sweep(vm);
        break;
    case OLD_SEGFIT:
        if (at_limit(vm)) {
            /* at the limit: slid down into blocks of no class, which empty
               as their objects die (D4) */
            compact_old(vm);
            g->sf_in_full = 0;
            segfit_adopted(vm);
        } else segfit_sweep(vm, 0);
        break;
    case OLD_COMPACT: compact_old(vm); break;
    default: mark_sweep(vm); break;
    }
    for (Chunk *c = g->first; c; c = c->next) chunk_cards_clear(c);
    los_sweep(vm);
    alloc_emptied(vm);
    g->nborn = 0;
    g->old_boxes = g->to_boxes;
    vm_frames_mark_low(vm, vm_frame_id(vm));
    g->fulls++;
    vm->shared->gc_count++;
    vm->shared->copied += g->to_used;
    if (heap_used(vm) > vm->max_live) vm->max_live = heap_used(vm);
}

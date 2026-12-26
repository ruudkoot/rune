/* The nursery and the minor collection (docs/plans/garbage-collector-v2.md,
   M3; D2, D6). The nursery is alloc's room; a minor collection copies every
   object of it that is reached into the old space -- the heap's last chunk
   and those after it, or the large-object space for a large one -- and
   empties it. What reaches the nursery from the old space is in the cards
   the barrier marked (gc_write) and in the large objects made since the
   last minor collection, whose fill has no barrier (gc.born). */
#include "gc/gc.h"
#include "fiber.h"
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

/* The nursery of bytes (at least 4 KiB; 0: none), and the size from which an
   object goes to the large-object space: 8 KiB (D5), or a quarter of a
   smaller nursery. From a heap with none, the objects already made are
   old: their chunk is closed, and its crossing map made. */
void nursery_start(VM *vm, size_t bytes) {
    bytes &= ~(size_t)7;
    if (bytes && bytes < 4096) bytes = 4096;
    if (vm->gc.nursery) {
        sys_mem_release(vm->gc.nursery, vm->gc.nursery->size);
        vm->gc.nursery = NULL;
    } else if (vm->gc.last) {
        /* alloc was the room of the last chunk: what it filled is the chunk's */
        vm->gc.last->used = vm->alloc.used;
        if (bytes) {
            vm->gc.closed += vm->alloc.used;
            vm->gc.old_boxes += vm->young_boxes;
            vm->young_boxes = 0;
            if (vm->gc.old_kind != OLD_COPY) mark_adopt(vm);
            else
                for (Chunk *k = vm->gc.first; k; k = k->next)   /* (a huge run's object needs none: scan_card) */
                    for (size_t at = 0; !k->huge && at < k->used; at += obj_size((Obj *)(chunk_payload(k) + at)))
                        chunk_note(k, at, obj_size((Obj *)(chunk_payload(k) + at)));
        }
    }
    vm->gc.nursery_size = bytes;
    if (!bytes) vm->gc.old_kind = OLD_COPY;   /* a non-moving old space is behind a nursery alone */
    vm->gc.los_min = bytes / 4 < 8192 ? bytes / 4 : 8192;
    if (bytes) {
        Chunk *c = chunk_take(vm, bytes > CHUNK_ROOM ? bytes : 0, CHUNK_NURSERY, 0);   /* (no tables: nothing in it is old) */
        vm->gc.nursery = c;
        vm->alloc.used = 0;
    }
    alloc_view(vm);
    vm_view(vm);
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

/* The stack, as the full collection takes it (copy.c, stack_roots): the
   registers of a waiting frame as far as they are live, a dead one that
   holds a pointer made unit -- from the frame of the watermark up (D9),
   its header too where it has one (FrameRef.head: a tail call writes the
   closure there): the frames below it have not run since the last minor
   collection, which left nothing young in them. The stack's summary
   (copy.c, gc_stack_roots) made again of what it decodes, where the
   summary has the slots below: where no frame below the watermark has run
   since it was made; else the frames below the watermark are the lowest
   that ran since, for the summary as for the next minor collection. Not
   before the run's first full collection (or cycle of the low-pause
   collector): a run that makes none would pay for a summary nothing reads
   (merge, of the 32 benchmarks, 1.5% of its instructions), and the walk
   that makes none tests nothing for it (record, a constant of each copy
   of the loop). */
#if defined(__GNUC__)
__attribute__((always_inline))
#endif
static inline size_t minor_frames(VM *vm, const FrameRef *fr, size_t nf, size_t at, size_t rec, int record) {
    uint64_t *bits = vm->seen->roots;
    size_t live = 0;
#define MINOR_VISIT(vm_, v_) (live++, promote_value((vm_), (v_)), record ? gc_stack_bit((vm_), (v_), rec) : (void)0)
    for (size_t k = 0; k + 1 < nf; k++) {
        const FrameRef *f = &fr[k];
        size_t end = fr[k + 1].base < vm->sp ? fr[k + 1].base : vm->sp;
        uint32_t n;
        uint64_t regs = vm_frame_slots(vm, f, f + 1, &n);
        if (n > 64) vm_frame_far(vm, f, f + 1, n, end);
        GC_BELOW_FRAME(vm, f, at, end, MINOR_VISIT);
        for (uint32_t r = 0; r < n && at < end; r++, at++) {
            if (r >= 64 || ((regs >> r) & 1)) {
                live++;
                promote_value(vm, &vm->stack[at]);
                if (record) bits[at >> 6] |= (uint64_t)1 << (at & 63);   /* (a waiting frame's registers: below rec) */
            } else if (val_is_ptr(vm->stack[at])) vm->stack[at] = mk_unit();
        }
    }
    if (nf) vm->gc_counts.frames += nf - 1;
    if (nf && vm_frame_top_live(vm, &fr[nf - 1])) {
        /* the frame that runs, where compiled code said what of it is live
           (VM.top_live, M6): as a frame that waits */
        const FrameRef *f = &fr[nf - 1];
        uint32_t n = vm_compiled_slots(&vm->prog.funcs[f->func]);
        if (n > 64) vm_top_far(vm, f, n);
        GC_BELOW_FRAME(vm, f, at, vm->sp, MINOR_VISIT);
        for (uint32_t r = 0; r < n && at < vm->sp; r++, at++) {
            if (r >= 64 || ((vm->top_live >> r) & 1)) { live++; promote_value(vm, &vm->stack[at]); }   /* (above rec: no bits) */
            else if (val_is_ptr(vm->stack[at])) vm->stack[at] = mk_unit();
        }
    }
    for (; at < vm->sp; at++) MINOR_VISIT(vm, &vm->stack[at]);
#undef MINOR_VISIT
    return live;
}
/* the two copies, each a function of its own: inlined into minor_pass,
   whose registers the loop then shared, the copy that makes no summary
   cost merge 1.0% more than the walk of before it, where alone it costs
   0.2% */
#if defined(__GNUC__)
__attribute__((noinline))
#endif
static size_t minor_frames_bare(VM *vm, const FrameRef *fr, size_t nf, size_t at) { return minor_frames(vm, fr, nf, at, 0, 0); }
#if defined(__GNUC__)
__attribute__((noinline))
#endif
static size_t minor_frames_kept(VM *vm, const FrameRef *fr, size_t nf, size_t at, size_t rec) { return minor_frames(vm, fr, nf, at, rec, 1); }
static void minor_stack(VM *vm, size_t low) {
    FrameRef *fr = NULL;
    size_t nf = vm_frames_from(vm, low, &fr);   /* the frames from the watermark's up (native-frames.md, M3) */
    size_t at = nf && low ? fr[0].head : 0, live = 0, from = at, rec = 0;
    if (!vm->shared->frame_live) {
        vm->seen->valid = 0;   /* every slot a root: no summary */
        for (; at < vm->sp; at++) { live++; promote_value(vm, &vm->stack[at]); }
    } else {
        if ((vm->gc.fulls || vm->gc.cycles) && low <= vm->seen->low && from <= vm->seen->valid)
            rec = gc_stack_record(vm, fr, nf, from);
        live = rec ? minor_frames_kept(vm, fr, nf, at, rec) : minor_frames_bare(vm, fr, nf, at);
    }
    if (!rec && low < vm->seen->low) vm->seen->low = low;
    vm_clean_stack(vm);   /* the stack's clean part, above sp (gc_stack_roots, M6) */
    if (rec) {
        caf_record(vm, fr, nf, from, rec);
        gc_stack_recorded(vm, rec);
    }
    vm->gc_counts.slots += vm->sp - from;
    vm->gc_counts.live_slots += live;
}

/* The fibers' part of the roots (fibers.c): the running one's values, and
   the values and the stacks, from each one's watermark up, of those that
   ran, were given a value or were made since the last minor collection;
   no other holds anything young */
static void promote_root(VM *vm, Value *v) { (void)promote_value(vm, v); }
static void minor_fibers(VM *vm) {
    Fibers *s = &vm->shared->sched;
    gc_fiber_values(vm, vm->fiber, promote_root);
    if (!s->ntouched) return;
    FiberWalk w;
    fiber_walk_begin(vm, &w);
    for (size_t i = 0; i < s->ntouched; i++) {
        Fiber *f = s->touched[i];
        f->touched = 0;
        if (f == w.runs || f->state >= FIBER_ENDED) continue;
        gc_fiber_values(vm, f, promote_root);
        fiber_walk_in(vm, f);
        size_t low = vm_frames_low(vm);
        minor_stack(vm, low < vm_frame_id(vm) ? low : vm_frame_id(vm));
        vm_frames_mark_low(vm, vm_frame_id(vm));
        fiber_walk_out(vm, f);
    }
    s->ntouched = 0;
    fiber_walk_end(vm, &w);
}

/* The fields of o that lie in [lo, hi), promoted: from the first in the
   card, not from the object's first (a large array has many cards) */
#if defined(__GNUC__)
__attribute__((always_inline))   /* a copy in each of the two below, as scan_range alone was */
#endif
static inline int scan_fields_in(VM *vm, Obj *o, size_t n, const char *lo, const char *hi) {
    GcCounts *count = &vm->gc_counts;
    Value *f = obj_fields(o);
    size_t first = (const char *)f < lo ? (size_t)(lo - (const char *)f) / sizeof(Value) : 0;
    size_t end = (const char *)(f + n) > hi ? (size_t)(hi - (const char *)f) / sizeof(Value) : n;
    int young = 0;
    if (vm->prog.reruns)
        for (size_t i = first; i < end; i++) {
            count->fields++;
            young |= promote_field(vm, &f[i], 1);
        }
    else
        for (size_t i = first; i < end; i++) {
            count->fields++;
            young |= promote_field(vm, &f[i], 0);
        }
    return young;
}
static int scan_range(VM *vm, Obj *o, const char *lo, const char *hi) {
    return obj_has_fields(o) ? scan_fields_in(vm, o, obj_scanned_fields(o), lo, hi) : 0;
}
/* ... of a huge chunk's one object, which may be of the length escape (value.h) */
static int scan_range_huge(VM *vm, Obj *o, const char *lo, const char *hi) {
    return obj_has_fields(o) ? scan_fields_in(vm, o, obj_scanned_fields_huge(o), lo, hi) : 0;
}

/* A dirty card: the objects of it, from the one that covers its first byte
   (the crossing map, or the unit map of a large object's chunk), their
   fields in it promoted */
static void scan_card(VM *vm, Chunk *c, size_t k) {
    size_t lo = k << GC_CARD_SHIFT, hi = lo + ((size_t)1 << GC_CARD_SHIFT);
    if (hi <= c->payload) return;
    const char *base = (const char *)c;
    int young = 0;
    if (c->huge) {
        /* a huge chunk's one object, at its payload: a run's, or a large
           object's (a huge chunk of the large-object space whose object is
           freed is given back at once, los_sweep) */
        young = scan_range_huge(vm, (Obj *)chunk_payload(c), base + lo, base + hi);
    } else if (c->kind == CHUNK_LOS) {
        size_t u = (lo - c->payload) >> GC_UNIT_SHIFT;
        uint16_t start = chunk_units(c)[u];
        if (start != LOS_FREE) young = scan_range(vm, (Obj *)(chunk_payload(c) + ((size_t)start << GC_UNIT_SHIFT)), base + lo, base + hi);
    } else if (c->kind == CHUNK_MARK) {
        /* the objects of the card from the bits: the one that covers its
           first byte, and those that begin in it */
        size_t at = chunk_object_covering(c, lo - c->payload);
        if (at == CHUNK_END) at = chunk_bits_next(c, lo - c->payload);
        for (; at != CHUNK_END && c->payload + at < hi; at = chunk_bits_next(c, at + obj_size((Obj *)(chunk_payload(c) + at))))
            young |= scan_range(vm, (Obj *)(chunk_payload(c) + at), base + lo, base + hi);
    } else {
        size_t end = c->payload + c->used;
        size_t at = lo - ((size_t)chunk_cross(c)[k] << 3);
        while (at < hi && at < end) {
            Obj *o = (Obj *)(void *)(base + at);
            young |= scan_range(vm, o, base + lo, base + hi);
            at += obj_size(o);
        }
    }
    vm->gc_counts.cards_young += (uint64_t)young;
}

/* The dirty blocks of a chunk, and their dirty cards, cleared as they are
   scanned: no young object is left after a minor collection to need them */
static void scan_dirty(VM *vm, Chunk *c) {
    /* the barrier's summary: a chunk none of whose cards it marked is not
       looked at, whatever its size (gc.h) */
    if (!c->dirty_any) return;
    c->dirty_any = 0;
    GcCounts *count = &vm->gc_counts;
    uint8_t *dirty = chunk_dirty(c), *cards = chunk_cards(c);
    size_t blocks = c->size >> GC_BLOCK_SHIFT, per = (size_t)1 << (GC_BLOCK_SHIFT - GC_CARD_SHIFT);
    for (size_t b = 0; b < blocks; b++) {
        /* eight dirty bytes at a time where they are clear: a minor
           collection visits every chunk's, and most are */
        if (!(b & 7) && blocks - b >= 8) {
            uint64_t eight;
            memcpy(&eight, dirty + b, 8);
            if (!eight) { b += 7; continue; }
        }
        if (!dirty[b]) continue;
        dirty[b] = 0;
        count->cards_scanned += per;
        for (size_t k = b * per; k < (b + 1) * per; k++) {
            if (!cards[k]) continue;
            cards[k] = 0;
            count->cards_dirty++;
            scan_card(vm, c, k);
        }
    }
}

static void scan_object(VM *vm, Obj *o) {
    if (!obj_has_fields(o)) return;
    Value *f = obj_fields(o);
    uint32_t n = obj_scanned_fields(o);
    if (vm->prog.reruns) for (uint32_t i = 0; i < n; i++) promote_field(vm, &f[i], 1);
    else for (uint32_t i = 0; i < n; i++) promote_field(vm, &f[i], 0);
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

static void minor_into(VM *vm) {
    GcState *g = &vm->gc;
    Chunk *start = g->last;
    size_t start_at = start->used;
    g->nqueue = 0;
    size_t low = vm_frames_low(vm);
    if (low > vm_frame_id(vm)) low = vm_frame_id(vm);
    gc_pin_running(vm, low);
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
    /* --gc-verify: the nursery's old copies made garbage, so that a pointer
       to one left anywhere -- a home of compiled code not loaded again
       after the collection (performance M7) -- is no object's at once, and
       not one that reads as before until the nursery fills again */
    if (vm->shared->gc_verify) FOR_WORKERS(vm, w) memset(w->alloc.from, 0xdb, w->alloc.used);
    alloc_emptied(vm);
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
}

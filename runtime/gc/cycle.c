/* The low-pause collector's cycle (docs/plans/garbage-collector-v2.md, D7,
   M6): the segregated old space (segfit.c) and the large objects marked
   incrementally, from a snapshot of what is reachable when the cycle
   begins, in short slices between the program's allocations, so that no
   pause marks the whole heap.

   A cycle begins in the pause of a minor collection, the nursery empty,
   where the old space has filled half of the room the last collection
   left (CYCLE_BEGIN8): the roots -- the whole stack, the globals and the
   rest of OTHER_ROOTS -- are marked, and each object they reach that has
   fields is gray, to be scanned. A chunk's marks of the cycle are a bit
   for every 8 bytes in the room of the line bytes (gc.h, chunk_cmarks),
   apart from its bits, which say where objects lie and which placement
   reads, so that the program and promotion go on while it marks; a large
   object's mark is the large-object space's.

   Then, while it marks, alloc's room ends at a slice point every
   CYCLE_EVERY bytes of the nursery, and the allocation that reaches one
   marks a slice in a pause of its own (cycle_slice): gray objects taken and
   the objects their fields reach marked, as many bytes as the cycle's pace
   asks for the bytes allocated since the last, at most CYCLE_SLICE of
   work. The pace, made again at every minor collection, is CYCLE_PACE
   times what marks what is left of the old space as promotion, at the
   survival of that collection, fills what is left of the heap's room --
   bytes, never time, so that the schedule is the same in every run. A
   slice that runs out of work before its bytes brings the next sooner.

   What the snapshot reaches stays reached: while the cycle marks, the
   barrier marks the value a store overwrites in an object that is not
   young (gc_shade_old, vm.h's gc_barrier: before the store, in every
   engine), and an object promoted or a large object made is marked where
   it is placed (cycle_black, allocated black). What is newer than the
   snapshot is not the snapshot's, so a store into it needs nothing; and a
   young object is never marked, what the snapshot reaches being reached
   through old ones, the cycle having begun with an empty nursery.

   When nothing is gray, the cycle ends in the next minor collection's
   pause: each chunk's marks become its bits -- what was not marked is free
   -- its blocks sorted by the count of their objects the cycle marked
   (segfit_sweep), the chunks left empty pooled, to go back to the system a
   few at each pause after (pool_trim), and the large objects not marked
   freed. Where the heap reaches its size before that, the collection that
   would be a full one ends the cycle instead, all that is gray marked at
   once (cycle_complete, vm_gc), and is a full one only where that leaves
   too little room.

   OF SEVERAL WORKERS the gray objects are marked between two stops by the
   workers themselves, beside each other and the fibers that run (beside.c),
   and there are no slices. The cycle begins and ends as it does here, in the
   stop of a minor collection. What the barrier would mark each worker logs
   (VM.log), with the numbers of the functions whose code the barrier for code
   would take. A stack that waits is walked by one of those who mark, or logged
   by the worker that is to run its fiber, before it does (fibers.c,
   gc_fiber_shade). The logs are read in the next stop, before a minor
   collection copies (cycle_hears): a young object in one is newer than the
   snapshot, and after the copying nobody could say which it was. Where little
   is left the stop marks it and ends the cycle (CYCLE_LAST), and where the
   cycle has to end all mark what it has left, in that stop. */
#include "gc/gc.h"
#include "world.h"
#include "sys/sys.h"
#include <string.h>

#ifndef CYCLE_EVERY
#define CYCLE_EVERY ((size_t)128 << 10)       /* the bytes allocated between two slices */
#endif
#ifndef CYCLE_PACE
#define CYCLE_PACE 1.5                        /* the margin over marking in step with promotion */
#endif
#ifndef CYCLE_SLICE_LEAST
#define CYCLE_SLICE_LEAST ((size_t)16 << 10)  /* the least a slice marks */
#endif
#define CYCLE_EVERY_LEAST ((size_t)8 << 10)   /* the least, where slices fall behind */
#define CYCLE_STRESS_EVERY ((size_t)64)       /* under --gc-stress-cycles */
#ifndef CYCLE_BEGIN8
#define CYCLE_BEGIN8 4                        /* a cycle begins where the old space has filled this many eighths of the room the last collection left */
#endif
#ifndef CYCLE_SLICE
#define CYCLE_SLICE ((size_t)1 << 20)         /* the most a slice marks */
#endif
#ifndef CYCLE_LAST
#define CYCLE_LAST 256                        /* so few objects left to scan, and a stop of several workers marks them, */
#endif
#define CYCLE_LAST_BYTES ((size_t)64 << 10)   /* or what they reach, up to so much */
#ifndef CYCLE_PAYS
#define CYCLE_PAYS ((size_t)4 << 20)          /* the most work one of several workers does at a time, for a piece of the nursery */
#endif
#define CYCLE_STRESS_SLICE ((size_t)256)      /* a slice's budget under --gc-stress-cycles */
#define CYCLE_TRIM 2                          /* the chunks a pause gives back to the system, of those a cycle's end left in the pool */
#define CYCLE_PART 1024                       /* an object of more fields is scanned a part at a time */
#define CYCLE_FIELD_WORK 8                    /* the work of a field scanned, in bytes of a field */
#define CYCLE_OBJECT_WORK 64                  /* the work of an object marked */

static void push_gray(VM *vm, Obj *o) {
    GcState *g = &vm->gc;
    if (g->ngray == g->gray_cap) {
        size_t cap = g->gray_cap ? 2 * g->gray_cap : 256;
        Obj **m = realloc(g->gray, cap * sizeof *m);
        if (!m) vm_no_memory(vm, NULL);
        g->gray = m;
        g->gray_cap = cap;
    }
    g->gray[g->ngray++] = o;
}

/* An object of the old space or a large one, reached: marked, and gray
   where it has fields to scan */
static void shade(VM *vm, Obj *o) {
    Chunk *c = chunk_of(o);
    GcState *g = &vm->gc;
    size_t size;
    if (c->kind == CHUNK_LOS) {
        uint8_t *m = &chunk_marks(c)[(size_t)((char *)o - chunk_payload(c)) >> GC_UNIT_SHIFT];
        if (*m) return;
        *m = 1;
        size = obj_size_huge(o);
    } else {
        size_t off = (size_t)((char *)o - (char *)c);
        uint64_t *w = &chunk_cmarks(c)[off >> 9], bit = (uint64_t)1 << (off >> 3 & 63);
        if (*w & bit) return;
        *w |= bit;
        chunk_sfblocks(c)[off >> SF_BLOCK_SHIFT].marked++;
        size = obj_size(o);
        c->marked += size;
        if (obj_kind(o) == K_REAL || obj_kind(o) == K_BOX) g->cycle_boxes += size;
    }
    g->cycle_marked += size;
    vm->gc_counts.objects++;
    if (obj_has_fields(o)) push_gray(vm, o);
}

static void shade_value(VM *vm, Value *v) {
    if (val_is_ptr(*v) && !heap_is_young(vm, val_ptr(*v))) shade(vm, val_ptr(*v));
}
void gc_shade_root(VM *vm, Value *v) { shade_value(vm, v); }
static void shade_obj(VM *vm, Obj **o) {
    if (*o && !heap_is_young(vm, *o)) shade(vm, *o);
}

/* THE BARRIER's part while a cycle marks (vm.h, gc_barrier): the value a
   store into o overwrites, where o is not young and the value is an old
   object. Of several workers, in the log of the one that stores, whatever
   object it is: compiled code does the same itself while the log has room
   (jit/masm.c, logs), and the order of the two tests is its. */
void gc_shade_old(VM *vm, Obj *o, Value old) {
    if (!val_is_ptr(old) || heap_is_young(vm, o)) return;
    if (vm->view.marking & MARKING_LOGS) gc_log(vm, old);
    if (!worlds(vm) && cycle_marks(vm) && !heap_is_young(vm, val_ptr(old))) shade(vm, val_ptr(old));
}
/* a full log put by for the next stop, where a cycle marks */
static void log_full(VM *vm) {
    Worker *w = vm->own;
    if (w && vm->shared->gc_verify) logs_kept(vm);
    if (w && vm->gc.marking) {
        if (w->nhanded + LOG_WORDS > w->handed_cap) {
            size_t cap = w->handed_cap ? 2 * w->handed_cap : 4 * LOG_WORDS;
            Value *to = realloc(w->handed, cap * sizeof *to);
            if (!to) vm_no_memory(vm, NULL);
            w->handed = to;
            w->handed_cap = cap;
        }
        memcpy(w->handed + w->nhanded, vm->log, sizeof vm->log);
        w->nhanded += LOG_WORDS;
    }
    vm->log_used = 0;
}
void gc_log(VM *vm, Value v) {
    if (vm->log_used == LOG_WORDS) log_full(vm);
    vm->log[vm->log_used++] = v;
}

/* THE BARRIER's part for code (vm.h, gc_barrier_code), where the cycle
   keeps its globals by the CAF tables: a suspension not yet evaluated that
   goes under evaluation or is updated, its function's table taken. One of
   the nursery is newer than the snapshot, its code taken where the code
   that made it was. */
void gc_shade_code(VM *vm, Obj *o) {
    if (heap_is_young(vm, o) || !caf_runs(o)) return;
    if (!worlds(vm)) { caf_code(vm, o, shade_value); return; }
    const Value word = SHARED_READ(&obj_fields(o)[0]);
    if (val_is_imm(word)) gc_log(vm, word);
}

/* Gray objects scanned until want bytes more are marked, or the work of
   the scan reaches most: CYCLE_FIELD_WORK for each field scanned and
   CYCLE_OBJECT_WORK for each object marked (an object marked is a header
   read, a miss of the cache where its fields are not: a large array of
   leaves marks many bytes for little time). An object of many fields (a
   large array) is scanned CYCLE_PART fields at a time, where it stopped
   kept apart (gray_part, gray_at) and taken up first, so that a slice
   stays near its bounds. */
#if defined(__GNUC__)
__attribute__((always_inline))
#endif
static inline size_t mark_some_as(VM *vm, size_t want, size_t most, int cafs, int held) {
    GcState *g = &vm->gc;
    GcCounts *count = &vm->gc_counts;
    size_t done = 0, marked0 = g->cycle_marked;
    uint64_t objects0 = count->objects;
    while (g->cycle_marked - marked0 < want && done < most) {
        Obj *o;
        uint64_t i = 0;
        if (g->gray_part) { o = g->gray_part; i = g->gray_at; g->gray_part = NULL; }
        else if (g->ngray) o = g->gray[--g->ngray];
        else if (g->ngray_parts) { o = g->gray_parts[--g->ngray_parts].of; i = g->gray_parts[g->ngray_parts].at; }   /* (beside.c's) */
        else break;
        /* where the cycle keeps its globals by the CAF tables, an object
           whose code may run takes its function's table (caf.c) */
        if (cafs && i == 0 && caf_runs(o) && caf_code_due(vm, o)) caf_code(vm, o, shade_value);
        Value *f = obj_fields(o);
        uint64_t n = obj_scanned_fields_huge(o);   /* of one made an indirection since, the first (of any length: value.h) */
        if (i >= n || held) {
            /* a fiber's object, or a suspension that names one: its stack,
               whole, taken as the object's fields are (fibers.c) */
            if (obj_kind(o) == K_THUNK && gc_names_fiber(o)) {
                gc_fiber_reached(vm, o);
                done += gc_fibers_scan(vm, shade_value, 0, cafs ? CAFS_NOW : CAFS_NONE) * CYCLE_FIELD_WORK;
            }
            if (i >= n) continue;
        }
        uint64_t end = n - i > CYCLE_PART ? i + CYCLE_PART : n;
        for (uint64_t k = i; k < end; k++) shade_value(vm, &f[k]);
        count->fields += end - i;
        done += (size_t)(end - i) * CYCLE_FIELD_WORK + (size_t)(count->objects - objects0) * CYCLE_OBJECT_WORK;
        objects0 = count->objects;
        if (end < n) { g->gray_part = o; g->gray_at = end; }
    }
    return done;
}
/* a loop of its own where the cycle keeps its globals by the CAF tables,
   so that one that does not tests nothing more; and one where lazy ML's
   suspensions, which are followed as they are held, may name a fiber */
static size_t mark_some(VM *vm, size_t want, size_t most) {
    if (vm->prog.reruns && vm->shared->sched.used) return mark_some_as(vm, want, most, vm->gc.cycle_cafs, 1);
    return vm->gc.cycle_cafs ? mark_some_as(vm, want, most, 1, 0) : mark_some_as(vm, want, most, 0, 0);
}

/* what the workers have logged since the last stop that asked, marked: an
   old object as if it had been reached, and the table of a function */
static void heard(VM *vm, const Value *of, size_t n) {
    for (size_t i = 0; i < n; i++) {
        Value v = of[i];
        if (val_is_ptr(v)) shade_value(vm, &v);
        else if (vm->gc.cycle_cafs) caf_word(vm, v, shade_value);
    }
}
static void logs_empty(VM *vm) { FOR_WORKERS(vm, k) k->log_used = k->own->nhanded = 0; }
void cycle_hears(VM *vm) {
    FOR_WORKERS(vm, k) {
        heard(vm, k->own->handed, k->own->nhanded);
        heard(vm, k->log, k->log_used);
    }
    logs_empty(vm);
    cycle_fibers(vm);
}
static int gray_left(const VM *vm) { return vm->gc.ngray || vm->gc.gray_part || vm->gc.ngray_parts || vm->gc.ngray_fibers; }

/* the bytes the program has allocated since it began, the boxes among them */
static uint64_t allocated_ever(const VM *vm) { Totals made = vm_totals(vm); return made.bytes + made.box_bytes; }

/* The cycle begun: the roots marked (the nursery is empty) */
static void cycle_begin(VM *vm) {
    vm->gc.marking = 1;
    vm_view(vm);
    vm->gc.cycle_marked = 0;
    vm->gc.cycle_boxes = 0;
    vm->gc.cycle_work = USED_STOCK(vm);
    if (worlds(vm)) vm->gc.cycle_work += fibers_held(&vm->shared->sched);   /* (whose stacks are walked with it) */
    vm->gc.cycle_walked = 0;
    vm->gc.cycle_alloc = allocated_ever(vm);
    vm->gc.gray_part = NULL;
    if (worlds(vm)) logs_empty(vm);
    for (Chunk *c = vm->gc.first; c; c = c->next) c->marked = 0;
    /* a program with suspensions: a global kept only where live code
       reaches it (caf.c), as it is and as it was now, the frames' tables
       taken now and their closures with the stack */
    gc_fibers_begin(vm);
    vm->gc.cycle_cafs = caf_cycle_begin(vm, shade_value);
    if (worlds(vm)) vm_view(vm);   /* (which says so to compiled code: MARKING_CYCLE) */
    gc_stack_roots(vm, shade_value);
    caf_frames_forget(vm);
    if (vm->gc.cycle_cafs) caf_roots(vm, shade_value, shade_obj);
    else {
#define SHADE_VALUE(v) (vm->gc_counts.other_roots++, shade_value(vm, (v)))
#define SHADE_OBJ(o) (vm->gc_counts.other_roots++, shade_obj(vm, (o)))
        OTHER_ROOTS(vm, SHADE_VALUE, SHADE_OBJ);
#undef SHADE_VALUE
#undef SHADE_OBJ
    }
    /* the stacks of the fibers that are ready with the running one's, or of
       several workers those that run alone; one that waits where its object
       is reached or before it is written (fibers.c) */
    if (vm->shared->sched.used) {
        gc_fibers_roots(vm, shade_value);
        if (worlds(vm)) cycle_fibers(vm);
        (void)gc_fibers_scan(vm, shade_value, 0, vm->gc.cycle_cafs ? CAFS_NOW : CAFS_NONE);
    }
}

/* The cycle ended, nothing gray and the nursery empty: the marks become
   the bits, the old ones cleared to be the next cycle's marks; the blocks
   counted and the empty chunks given back (segfit.c); the large objects
   not marked freed */
static void cycle_finish(VM *vm) {
    if (vm->shared->gc_verify) snapshot_holds(vm);
    if (vm->gc.cycle_cafs) { caf_end(vm); vm->gc.cycle_cafs = 0; }   /* a global no live code reached let go */
    gc_fibers_sweep(vm, 0);   /* and a parked fiber nothing reached */
    for (Chunk *c = vm->gc.first; c; c = c->next) {
        uint32_t t = c->bits_at;
        c->bits_at = c->lines_at;
        c->lines_at = t;
        memset(chunk_cmarks(c), 0, c->size >> 6);
        c->used = c->marked;
        c->marked = 0;
    }
    segfit_sweep(vm, worlds(vm) ? SWEEP_CYCLE : SWEEP_COUNTED);
    size_t closed = 0;
    for (Chunk *c = vm->gc.first; c; c = c->next) closed += c->used;
    vm->gc.closed = closed;
    los_sweep(vm);
    vm->gc.old_boxes = vm->gc.cycle_boxes;
    vm->gc.marking = 0;
    vm_view(vm);
    if (!worlds(vm)) {
        vm->alloc.size = vm->alloc_room;   /* no slice point (slice_point) */
        vm_alloc_limit(vm);
    }
    vm->gc.cycles++;
    vm->shared->gc_count++;
    if (heap_used(vm) > vm->max_live) vm->max_live = heap_used(vm);
}

/* What promotion may yet put into the old space before the heap's size is
   reached and a full collection comes: the heap's size less what it holds,
   and less the nursery, whose bytes it counts when the nursery is full */
static size_t cycle_room(const VM *vm) {
    size_t used = USED_STOCK(vm) + vm->gc.nursery_size;
    return vm->gc.size > used ? vm->gc.size - used : 0;
}

/* Where the next slice is: CYCLE_EVERY bytes more of the nursery, at most
   its end. While a cycle marks, alloc's room (vm.h, AllocState) ends there,
   so that the allocation that reaches it takes the slow path, which marks
   the slice (heap.c, alloc_young; cycle_slice); its room is still
   alloc_room bytes, and nothing young lies past alloc.used. */
static void slice_point(VM *vm) {
    if (worlds(vm)) return;   /* (a slice is marked in a stop) */
    size_t every = vm->gc.stress_cycles && vm->gc_stress ? CYCLE_STRESS_EVERY : vm->gc.slice_every;
    size_t room = vm->alloc_room - vm->alloc.used;
    vm->alloc.size = vm->gc.marking && gray_left(vm) && every < room ? vm->alloc.used + every : vm->alloc_room;
    vm_alloc_limit(vm);
    vm->slice_from = vm->alloc.used;
}

/* What a cycle has still to mark, at most: garbage is counted too. Others may be marking (beside.c) */
static size_t cycle_left(const VM *vm) {
#if RUNE_WORKERS
    const size_t marked = __atomic_load_n(&vm->gc.cycle_marked, __ATOMIC_RELAXED) + __atomic_load_n(&vm->gc.cycle_walked, __ATOMIC_RELAXED);
#else
    const size_t marked = vm->gc.cycle_marked;
#endif
    return vm->gc.cycle_work > marked ? vm->gc.cycle_work - marked : 0;
}
/* Its pace, with so much left to mark, after a minor collection that promoted so much of what was allocated before it */
static void cycle_paced(VM *vm, size_t left, size_t promoted, size_t allocated) {
    const size_t room = cycle_room(vm);
    double survival = allocated ? (double)promoted / (double)allocated : 1.0;
    if (survival < 0.01) survival = 0.01;
    vm->gc.cycle_rate = room ? CYCLE_PACE * (double)left * survival / (double)room : 1e9;
    vm->gc.cycle_due = left;
}

/* After a minor collection (collect_minor), in its pause: where the low-
   pause collector has no cycle and the old space has filled CYCLE_BEGIN8
   eighths of the room the last collection left (or --gc-stress-cycles),
   one begun; where one marks and nothing is left gray, its end; and where
   it marks, the pace of its slices made again from what this minor
   collection promoted: CYCLE_PACE times what marks what is left as the
   promotion that the bytes allocated make at this survival fills what is
   left of the heap's room. A pass of the log of its own, in the minor
   collection's vm_gc call, so that the two are one pause. */
void cycle_step(VM *vm) {
    int stress = vm->gc.stress_cycles && vm->gc_stress;
    if (vm->gc.old_kind != OLD_SEGFIT || !vm->gc.nursery) return;
    pool_trim(vm, CYCLE_TRIM);
    uint64_t now = allocated_ever(vm);
    size_t allocated = (size_t)(now - vm->gc.cycle_alloc), promoted = vm->gc_counts.promoted;
    vm->gc.cycle_alloc = now;
    const char *kind = NULL;
    if (!vm->gc.marking) {
        /* of several workers what the nursery needs is no room for promotion: it is large, and half of the rest may be less */
        size_t top = !worlds(vm) ? vm->gc.size : vm->gc.size > vm->gc.nursery_size ? vm->gc.size - vm->gc.nursery_size : 0;
        size_t base = vm->live_last < top ? vm->live_last : top;
        if (stress || vm->gc.cycle_wanted || USED_STOCK(vm) >= base + (top - base) / 8 * CYCLE_BEGIN8) kind = "mark-begin";
    } else if (!gray_left(vm)) kind = "mark-end";
    else if (stress) kind = "mark";   /* a slice in the minor collection's pause too, so that a cycle ends however few bytes lie between */
    else if (worlds(vm) && vm->gc.ngray <= CYCLE_LAST && !vm->gc.ngray_parts && !vm->gc.ngray_fibers) kind = "mark";   /* and of several workers the little that is left */
    if (vm->gc.marking) cycle_paced(vm, cycle_left(vm), promoted, allocated);
    if (!kind) {
        slice_point(vm);
        if (worlds(vm)) cycle_wakes(vm);
        return;
    }
    PassMark m;
    log_pass_begin(vm, &m);
    memset(&vm->gc_counts, 0, sizeof vm->gc_counts);
    size_t marked0 = vm->gc.marking ? vm->gc.cycle_marked : 0;
    int begins = strcmp(kind, "mark-begin") == 0;
    if (begins) vm->gc.slice_every = CYCLE_EVERY;
    if (strcmp(kind, "mark") == 0) {
        const size_t most = stress ? CYCLE_STRESS_SLICE : CYCLE_LAST_BYTES;
        mark_some(vm, most, most);
        vm->gc.slices++;
        if (!stress && !gray_left(vm)) {   /* the cycle's end in this stop, and not in the next */
            cycle_finish(vm);
            gc_after_cycle(vm);
            kind = "mark-end";
        }
    } else if (begins) {
        cycle_begin(vm);
        if (vm->shared->gc_verify) snapshot_taken(vm);
        cycle_paced(vm, vm->gc.cycle_work, promoted, allocated);
    } else {
        cycle_finish(vm);
        gc_after_cycle(vm);
    }
    slice_point(vm);
    if (worlds(vm)) cycle_wakes(vm);
    vm->gc.to_used = vm->gc.cycle_marked - marked0;   /* the log's: what this pass marked */
    int64_t pause = sys_clock_ns() - m.t0;
    vm->gc_ns += pause;
    log_pass_end(vm, &m, kind, pause);
    if (vm->shared->gc_verify) heap_verify(vm, "after");
}

/* At a slice point (heap.c, alloc_young): a pause of its own, between two
   minor collections, that marks the cycle's pace times the bytes allocated
   since the last, at least CYCLE_SLICE_LEAST and at most CYCLE_SLICE (a
   few hundred bytes under --gc-stress-cycles). Young objects are not
   marked: what the snapshot reaches it reaches through old ones. Where
   nothing is left gray the cycle ends at the next minor collection, whose
   pause finds the nursery empty. */
void cycle_slice(VM *vm) {
    vm->gc_calls++;
    PassMark m;
    log_pass_begin(vm, &m);
    memset(&vm->gc_counts, 0, sizeof vm->gc_counts);
    size_t marked0 = vm->gc.cycle_marked;
    pool_trim(vm, CYCLE_TRIM);
    if (vm->gc.stress_cycles && vm->gc_stress) mark_some(vm, CYCLE_STRESS_SLICE, CYCLE_STRESS_SLICE);
    else {
        /* where the slice's work ran out before its bytes, the next comes
           sooner -- pauses as long, more of them -- and where it had work
           to spare, later again */
        double want = vm->gc.cycle_rate * (double)(vm->alloc.used - vm->slice_from);
        size_t w = want > (double)SIZE_MAX / 2 ? SIZE_MAX / 2 : want < (double)CYCLE_SLICE_LEAST ? CYCLE_SLICE_LEAST : (size_t)want;
        size_t done = mark_some(vm, w, CYCLE_SLICE);
        if (vm->gc.cycle_marked - marked0 < w && gray_left(vm)) {
            if (vm->gc.slice_every / 2 >= CYCLE_EVERY_LEAST) vm->gc.slice_every /= 2;
        } else if (done < CYCLE_SLICE / 2 && vm->gc.slice_every < CYCLE_EVERY) vm->gc.slice_every *= 2;
    }
    vm->gc.slices++;
    slice_point(vm);
    vm->gc.to_used = vm->gc.cycle_marked - marked0;
    int64_t pause = sys_clock_ns() - m.t0;
    vm->gc_ns += pause;
    log_pass_end(vm, &m, "mark", pause);
    /* not checked under --gc-verify: a slice marks, and changes nothing
       heap_check reads (the minor collections and the cycle's end are) */
}

/* What a worker of several marks for the bytes that it has allocated since it
   did so last, a piece of the nursery: by the same pace, beside the others.
   What it does not get to stays its debt (beside.c, cycle_owes) */
void cycle_pays(VM *vm, size_t bytes) {
    if (vm->gc.stress_cycles && vm->gc_stress) { (void)cycle_beside(vm, CYCLE_STRESS_SLICE, CYCLE_STRESS_SLICE); return; }
    /* (the pace was made in the last stop, and others may have marked much of what was left then) */
    const size_t left = cycle_left(vm);
    double want = vm->gc.cycle_rate * (double)bytes;
    if (left < vm->gc.cycle_due) want *= (double)left / (double)vm->gc.cycle_due;
    cycle_owes(vm, want > (double)CYCLE_OWED ? CYCLE_OWED : want < (double)CYCLE_SLICE_LEAST ? CYCLE_SLICE_LEAST : (size_t)want, CYCLE_PAYS);
}

/* A full collection, but in a program of several workers a cycle. It is begun
   here, and its end lets go of the fibers that nothing names (gc_fibers_sweep);
   where they come to hold half as much again before that, it is ended here, by
   all of them. The heap may have filled little in between, so that nobody
   marked who runs fibers; then all do now, as they would for a full one. */
void cycle_for_fibers(VM *vm) {
    if (!worlds(vm) || vm->gc.old_kind != OLD_SEGFIT || !vm->gc.nursery) { vm_collect(vm); return; }
    Fibers *s = &vm->shared->sched;
    world_stopped(vm);
    if (fibers_held(s) < s->bytes_due) { world_go(vm); return; }   /* (another was here first) */
    if (vm->gc.marking && gray_left(vm)) vm_gc(vm, 0);
    else {
        const int begins = vm->gc.cycle_wanted = !vm->gc.marking;
        collect_minor(vm);
        vm->gc.cycle_wanted = 0;
        if (begins) s->bytes_due += s->bytes_due / 2;
    }
    world_go(vm);
}

/* Where a cycle marks: the nursery promoted, every gray object marked at
   once and the cycle ended -- vm_gc's, where the heap reaches its size
   before the cycle ends, or a full collection is asked for; 1 where there
   was a cycle */
int cycle_complete(VM *vm) {
    if (!vm->gc.marking) return 0;
    minor_pass(vm);
    PassMark m;
    log_pass_begin(vm, &m);
    memset(&vm->gc_counts, 0, sizeof vm->gc_counts);
    size_t marked0 = vm->gc.cycle_marked;
    if (!worlds(vm)) while (gray_left(vm)) mark_some(vm, SIZE_MAX, SIZE_MAX);
    else cycle_rest(vm);
    vm->gc.to_used = vm->gc.cycle_marked - marked0;
    cycle_finish(vm);
    int64_t pause = sys_clock_ns() - m.t0;
    vm->gc_ns += pause;
    log_pass_end(vm, &m, "mark-all", pause);
    if (vm->shared->gc_verify) heap_verify(vm, "after");
    return 1;
}

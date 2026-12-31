/* --gc-verify: the heap checked before and after every pass of the
   collector, so that one that breaks it is caught at the collection that
   did (make test-heap runs tests/lang so). What holds of the heap: each
   chunk of the old space parses, object by object, to exactly the bytes it
   holds -- a non-moving one by its bits -- and so do the nursery and the
   large-object space; every header
   names a kind of today and none is a forwarding one; the boxes in it are
   the bytes heap_boxes counts; the chunks hold what the heap says it
   holds; every pointer in a field, on the stack or among the other roots
   is to the start of an object of the heap; and every field of an old
   object that holds a pointer into the nursery is in a card the barrier
   marked, in a block marked dirty, or in a large object made since the
   last minor collection (D6); no slot or frame below the stack's
   watermark holds a young pointer (D9), nor does any slot of a fiber that
   the next minor collection would not take; the fiber that a suspension
   under evaluation names is there (value.h, thunk_owned), and those that
   wait for one are a chain from it (fiber.h); the VM's copies of the shared
   part are what they copy (vm.h, View); and of several workers every pointer that
   was taken out of an old object since the last collection is in one's log
   (logs_hold). heap_check says what does not hold, or NULL
   (tests/runtime/heap_test.c breaks a heap to see it); a collection under
   --gc-verify stops on it. */
#include "gc/gc.h"
#include "fiber.h"
#include "world.h"
#include <string.h>

typedef struct Check {
    VM *vm;
    Chunk **chunks;      /* the old space's and the large objects', by address, to find a pointer's among */
    size_t n;
    uint8_t *starts;     /* a bit for every 8 bytes of the old space's run (heap_number): an object begins there */
    uint8_t *young;      /* the same for the nursery */
    const char *failed;  /* the first thing found not to hold */
    const void *at;
} Check;

static void check_fail(Check *c, const char *what, const void *at) {
    if (!c->failed) { c->failed = what; c->at = at; }
}

static int by_address(const void *a, const void *b) {
    uintptr_t x = (uintptr_t)*(Chunk *const *)a, y = (uintptr_t)*(Chunk *const *)b;
    return x < y ? -1 : x > y;
}

/* the heap's chunk p is in, or NULL */
static Chunk *chunk_in(const Check *c, const void *p) {
    Chunk *want = chunk_of(p);
    size_t lo = 0, hi = c->n;
    while (lo < hi) {
        size_t mid = lo + (hi - lo) / 2;
        if ((uintptr_t)c->chunks[mid] < (uintptr_t)want) lo = mid + 1; else hi = mid;
    }
    return lo < c->n && c->chunks[lo] == want ? want : NULL;
}

static void set_bit(uint8_t *bits, uint64_t at) { bits[at / 64] |= (uint8_t)(1u << (at / 8 % 8)); }
static int bit(const uint8_t *bits, uint64_t at) { return bits[at / 64] >> (at / 8 % 8) & 1; }

static void check_ptr(Check *c, const void *p, const char *what) {
    if (!p || c->failed) return;
    VM *vm = c->vm;
    if (heap_is_young(vm, p)) {
        uintptr_t at = (uintptr_t)((const char *)p - vm->view.young_from);
        if (at % 8 != 0 || !bit(c->young, at)) check_fail(c, what, p);   /* (no bit past what a worker's alloc holds) */
        return;
    }
    Chunk *k = chunk_in(c, p);
    uintptr_t in = k ? (uintptr_t)((const char *)p - chunk_payload(k)) : 0;
    if (!k || (const char *)p < chunk_payload(k) || in % 8 != 0) { check_fail(c, what, p); return; }
    if (k->kind == CHUNK_MARK) {
        if (in >= k->top || !chunk_bit(k, k->payload + in)) check_fail(c, what, p);
        return;
    }
    if (k->kind == CHUNK_LOS) {
        size_t u = in >> GC_UNIT_SHIFT;
        if (in % ((size_t)1 << GC_UNIT_SHIFT) != 0 || u >= los_units(k) || chunk_units(k)[u] != u)
            check_fail(c, what, p);
        return;
    }
    if (in >= chunk_used(vm, k) || !bit(c->starts, k->base + in)) check_fail(c, what, p);
}

static void check_value(Check *c, const Value *v, const char *what) {
    if (val_is_ptr(*v)) check_ptr(c, val_ptr(*v), what);
}

/* the fiber that a suspension names (value.h, thunk_owned): one that has
   neither ended nor been freed, and where it is the last that waits, one
   that does */
static void check_owner(Check *c, const Obj *o) {
    if (obj_kind(o) != K_THUNK || !gc_names_fiber(o) || obj_contag(o) == THUNK_FIBER) return;
    Value w = obj_field(o, 0);
    const Fiber *named = thunk_owner(w), *f = c->vm->shared->fibers;
    if (!named) return;
    while (f && f != named) f = f->next;
    if (!f || f->state >= FIBER_ENDED) check_fail(c, "a suspension that names no fiber", o);
    else if (w & THUNK_WAITS && f->state != FIBER_WAITS) check_fail(c, "a suspension whose waiter does not wait", o);
}

/* an old object's fields: each a pointer to an object, and one into the
   nursery remembered (born: the object is a large one made since the last
   minor collection) */
static void check_old(Check *c, Obj *o, int born) {
    if (!obj_has_fields(o)) return;
    check_owner(c, o);
    Value *f = obj_fields(o);
    Chunk *k = chunk_of(o);
    for (uint64_t i = 0; i < obj_scanned_fields_huge(o) && !c->failed; i++) {
        check_value(c, &f[i], "a field that is no object's");
        if (!born && val_is_ptr(f[i]) && heap_is_young(c->vm, val_ptr(f[i]))) {
            uintptr_t at = (uintptr_t)((char *)&f[i] - (char *)k);
            if (!chunk_cards(k)[at >> GC_CARD_SHIFT] || !chunk_dirty(k)[at >> GC_BLOCK_SHIFT] || !k->dirty_any)
                check_fail(c, "an old object's field that holds a young pointer, not remembered", &f[i]);
        }
    }
}

/* the objects of [from, from + used), each a header of a kind, in the bits */
static size_t check_parse(Check *c, char *from, size_t used, uint8_t *bits, uint64_t base) {
    size_t boxes = 0;
    for (size_t at = 0; at < used && !c->failed; ) {
        Obj *o = (Obj *)(from + at);
        size_t size = 0;
        if (used - at < OBJ_HEADER_SIZE) check_fail(c, "a header cut off at the end of a chunk", o);
        else if (obj_kind(o) < K_TUPLE || obj_kind(o) > K_LAST || obj_kind(o) == K_FORWARD) check_fail(c, "a header of no kind", o);
        else if ((size = obj_size_huge(o)) < OBJ_HEADER_SIZE || size > used - at) check_fail(c, "an object past the end of its chunk", o);
        else {
            if (obj_kind(o) == K_REAL || obj_kind(o) == K_BOX) boxes += size;
            set_bit(bits, base + at);
            at += size;
        }
    }
    return boxes;
}

/* a non-moving chunk's objects, where its bits say: each a header of a
   kind, within the chunk's top and before the next object; what they hold
   is what the chunk says it holds */
static size_t check_marked(Check *c, Chunk *k) {
    size_t boxes = 0, held = 0;
    for (size_t at = chunk_bits_next(k, 0); at != CHUNK_END && !c->failed; ) {
        Obj *o = (Obj *)(chunk_payload(k) + at);
        size_t size, next;
        if (obj_kind(o) < K_TUPLE || obj_kind(o) > K_LAST || obj_kind(o) == K_FORWARD) { check_fail(c, "a header of no kind", o); break; }
        size = obj_size_huge(o);
        next = chunk_bits_next(k, at + 8);
        if (size < OBJ_HEADER_SIZE || at + size > k->top || (next != CHUNK_END && at + size > next)) { check_fail(c, "an object past the next one's start", o); break; }
        if (obj_kind(o) == K_REAL || obj_kind(o) == K_BOX) boxes += size;
        held += size;
        at = next;
    }
    if (!c->failed && held != k->used) check_fail(c, "a chunk holds other than it counts", k);
    return boxes;
}

static int is_born(const VM *vm, const Obj *o) {
    for (size_t i = 0; i < vm->gc.nborn; i++) if (vm->gc.born[i] == o) return 1;
    return 0;
}

/* the stack that is the VM's: the running fiber's, or a waiting one's in
   its place (fiber_walk_in), quiet where no minor collection is to take it */
static void check_stack(Check *c, int quiet) {
    VM *vm = c->vm;
    for (size_t i = 0; i < vm->sp && !c->failed; i++) {
        check_value(c, &vm->stack[i], "a slot of the stack that is no object's");
        if (quiet && val_is_ptr(vm->stack[i]) && heap_is_young(vm, val_ptr(vm->stack[i])))
            check_fail(c, "a fiber that no minor collection would take, whose stack holds a young pointer", &vm->stack[i]);
    }
    /* below the stack's watermark (minor.c), nothing young: a pop of a frame
       that did not lower it would leave a frame unscanned */
    if (vm->gc.nursery && vm->frames_active && !c->failed) {
        size_t low = vm_frames_low(vm), top = vm_frame_id(vm);
        if (low > top) check_fail(c, "the stack's watermark above the frame that runs", NULL);
        FrameRef w;
        size_t below = low && low <= top && vm_frame_find(vm, low, &w) ? w.head : 0;
        for (size_t i = 0; i < below && i < vm->sp && !c->failed; i++)
            if (val_is_ptr(vm->stack[i]) && heap_is_young(vm, val_ptr(vm->stack[i])))
                check_fail(c, "a slot below the stack's watermark that holds a young pointer", &vm->stack[i]);
        FrameRef *fr;
        size_t nf = vm_frames_from(vm, 0, &fr);
        for (size_t k = 0; k < nf && fr[k].id < low && !c->failed; k++)
            if (fr[k].closure_root && *fr[k].closure_root && heap_is_young(vm, *fr[k].closure_root))
                check_fail(c, "a frame below the stack's watermark whose closure is young", fr[k].closure_root);
    }
    if (vm->frames_active && !c->failed) {
        const char *why = c->failed ? NULL : vm_frames_check(vm);   /* runtime/register's barrier at it (native-frames.md, M5) */
        if (why) check_fail(c, why, NULL);
        why = c->failed ? NULL : gc_stack_check(vm);   /* the stack's summary (copy.c) */
        if (why) check_fail(c, why, NULL);
    }
}

/* every fiber's values and the stacks that wait, those off the list of the
   touched (fiber_touch) holding nothing young; the object of each its own;
   and those that wait for a suspension as fiber.h says */
static void check_fibers(Check *c) {
    VM *vm = c->vm;
    FiberWalk w;
    fiber_walk_begin(vm, &w);
    for (Fiber *f = vm->shared->fibers; f && !c->failed; f = f->next) {
        if (f->state >= FIBER_ENDED) continue;
        int quiet = f != w.runs && !f->touched;
        const Value *vs[4] = { &f->object, &f->local, &f->value, &f->wait };
        for (int k = 0; k < 4; k++) {
            check_value(c, vs[k], "a fiber's value that is no object's");
            if (quiet && val_is_ptr(*vs[k]) && heap_is_young(vm, val_ptr(*vs[k])))
                check_fail(c, "a fiber that no minor collection would take, whose value is young", vs[k]);
        }
        if (!c->failed && val_is_ptr(f->object) && (!obj_is_fiber(val_ptr(f->object)) || fiber_named(vm, val_ptr(f->object)) != f))
            check_fail(c, "a fiber's object that is not its", &f->object);
        /* (a wait that was given its value is over, and its fiber has yet to take that; so is one, among several workers,
           whose fiber is ready and has yet to come back to it) */
        int over = f->permit == 1 || (again_parks(f->again) && f->state != FIBER_PARKED);
        if (!c->failed && val_is_ptr(f->wait)
            && (!obj_is_fiber(val_ptr(f->wait)) || fiber_named(vm, val_ptr(f->wait)) != (over ? NULL : f)))
            check_fail(c, "a fiber's wait that is not its", &f->wait);
        if (f == w.runs || c->failed) continue;
        if (f->state == FIBER_WAITS) {
            /* the suspension it waits for, or what a collection made of a
               selector since; its word; and the one that came before it */
            const Fiber *q = f->queue;
            if (f->sp < 2 || !val_is_imm(fiber_waits_word(f)) || (q && q->state != FIBER_WAITS))
                check_fail(c, "a fiber that waits for a suspension and does not say so", f);
        }
        fiber_walk_in(vm, f);
        check_stack(c, quiet && vm->gc.nursery);
        fiber_walk_out(vm, f);
    }
    fiber_walk_end(vm, &w);
}

const char *heap_check(VM *vm, const void **at) {
    Check c = { vm, NULL, 0, NULL, NULL, NULL, NULL };
    heap_number(vm);
    uint64_t total = 0, closed = 0, los = 0;
    for (Chunk *k = heap_first(vm); k; k = k->next) {
        c.n++;
        total += chunk_used(vm, k);
        if (k != vm->gc.last || vm->gc.nursery) closed += k->used;
    }
    for (Chunk *k = vm->gc.los; k; k = k->next) c.n++;
    c.chunks = malloc((c.n ? c.n : 1) * sizeof *c.chunks);
    c.starts = calloc(total / 64 + 1, 1);
    c.young = calloc(vm->view.young_size / 64 + 1, 1);
    if (!c.chunks || !c.starts || !c.young) vm_no_memory(vm, NULL);
    c.n = 0;
    for (Chunk *k = heap_first(vm); k; k = k->next) c.chunks[c.n++] = k;
    for (Chunk *k = vm->gc.los; k; k = k->next) c.chunks[c.n++] = k;
    qsort(c.chunks, c.n, sizeof *c.chunks, by_address);
    if (vm_view_stale(vm)) check_fail(&c, "the VM's copies of the shared part not what they copy", NULL);
    if (closed != vm->gc.closed) check_fail(&c, "the chunks hold other than the heap counts", NULL);
    /* the workers' allocs: each a piece of the nursery of its own, one that
       was drawn -- or, with none, the room of the last chunk */
    nursery_settle(vm);
    size_t left = vm->gc.nursery ? vm->gc.left_used : 0;
    FOR_WORKERS(vm, w) {
        if (among(vm) && w->names != thunk_owned(w->fiber)) check_fail(&c, "a worker that names its suspensions by another fiber than it runs", w->fiber);
        if (vm->gc.nursery && !w->piece) {
            if (w->alloc.from || w->alloc.size || w->alloc.used || w->alloc_room) check_fail(&c, "an alloc that is no piece of the nursery", w->alloc.from);
            continue;
        }
        size_t k = w->piece - (size_t)1;
        if (vm->gc.nursery ? !piece_drawn(vm, k) || w->alloc.from != piece_at(vm, k)
                             || w->alloc_room != (k + 1 < vm->gc.npieces ? vm->gc.piece : vm->gc.nursery_size - k * vm->gc.piece)
                             || w->alloc.size > w->alloc_room || (w->alloc.size != w->alloc_room && !vm->gc.marking)
                           : w->alloc.from != chunk_payload(vm->gc.last) || w->alloc.size > chunk_room(vm->gc.last))
            check_fail(&c, "alloc is not the room it should be", w->alloc.from);
        if (w->alloc.used > w->alloc.size) check_fail(&c, "alloc holds more than its room", w->alloc.from);
        for (VM *o = w->next_worker; o && vm->gc.nursery; o = o->next_worker)
            if (o->piece == w->piece) check_fail(&c, "a piece of the nursery that two workers have", w->alloc.from);
        if (vm->gc.nursery) left += w->alloc.used;
    }
    if (vm->gc.nursery) {
        for (size_t k = 0; k < vm->gc.npieces; k++) left -= vm->gc.pieces[k].used;
        if (left) check_fail(&c, "the pieces of the nursery hold other than the heap counts", NULL);
    }

    size_t boxes = 0;
    for (Chunk *k = heap_first(vm); k && !c.failed; k = k->next)
        boxes += k->kind == CHUNK_MARK ? check_marked(&c, k) : check_parse(&c, chunk_payload(k), chunk_used(vm, k), c.starts, k->base);
    for (Obj *o = los_first(vm); o && !c.failed; o = los_next(vm, o)) {
        if (obj_kind(o) < K_TUPLE || obj_kind(o) > K_LAST || obj_kind(o) == K_FORWARD) check_fail(&c, "a large object of no kind", o);
        else los += obj_size_huge(o);
    }
    if (!c.failed && los != vm->gc.los_bytes) check_fail(&c, "large objects other than the space counts", NULL);
    if (vm->gc.nursery)
        for (size_t k = 0; k < vm->gc.npieces && !c.failed; k++)
            boxes += check_parse(&c, piece_at(vm, k), vm->gc.pieces[k].used, c.young, k * vm->gc.piece);
    if (!c.failed && boxes != heap_boxes(vm)) check_fail(&c, "boxes not as heap_boxes counts them", NULL);

    for (Chunk *k = heap_first(vm); k && !c.failed; k = k->next)
        for (size_t a = chunk_object(vm, k, 0); a != CHUNK_END && !c.failed; ) {
            Obj *o = (Obj *)(chunk_payload(k) + a);
            if (vm->gc.nursery) check_old(&c, o, 0);
            else if (obj_has_fields(o)) {
                check_owner(&c, o);
                const Value *f = obj_fields(o);
                for (uint64_t i = 0; i < obj_scanned_fields_huge(o); i++) check_value(&c, &f[i], "a field that is no object's");
            }
            a = chunk_object(vm, k, a + obj_size_huge(o));
        }
    for (Obj *o = los_first(vm); o && !c.failed; o = los_next(vm, o)) check_old(&c, o, is_born(vm, o));
    for (Obj *o = c.failed ? NULL : young_first(vm); o && !c.failed; o = young_next(vm, o))
        if (obj_has_fields(o)) {
            check_owner(&c, o);
            const Value *f = obj_fields(o);
            for (uint64_t i = 0; i < obj_scanned_fields_huge(o); i++) check_value(&c, &f[i], "a field that is no object's");
        }
    check_stack(&c, 0);
    if (vm->shared->sched.used && !c.failed) check_fibers(&c);
    /* compiled code's limit of allocation where alloc's room ends (vm.h, vm_alloc_limit; native-frames.md, M8),
       or 0 where an interrupt made it so (D30 B), whose handler may run on another thread. Of several workers it is
       the first one's, and any of them takes it (fiber_interrupt_given): the 0 is there then until its own allocation
       makes it again, which is right all the while, for it only asks */
#if defined(__GNUC__)
    uintptr_t limit = __atomic_load_n(&vm->alloc_limit, __ATOMIC_ACQUIRE);
#else
    uintptr_t limit = vm->alloc_limit;
#endif
    if (!c.failed && limit != (vm->gc_stress || !vm->alloc.from ? 0 : (uintptr_t)(vm->alloc.from + vm->alloc.size)) && !(limit == 0 && (vm_asked(vm) || (worlds(vm) && vm == vm->shared->workers))))
        check_fail(&c, "the limit of compiled code's allocation not where the allocation's room ends", NULL);
#define CHECK_VALUE(v) check_value(&c, (v), "a root that is no object's")
#define CHECK_OBJ(o) check_ptr(&c, *(o), "a root that is no object")
    if (!c.failed) OTHER_ROOTS(vm, CHECK_VALUE, CHECK_OBJ);
#undef CHECK_VALUE
#undef CHECK_OBJ
    free(c.chunks);
    free(c.starts);
    free(c.young);
    if (at) *at = c.at;
    return c.failed;
}

/* What of the VM's own memory [at, at + length) overlaps, or NULL: a chunk
   of the heap (the old space's, the nursery's, the large objects', the
   pool's), the value stack, the frames, the handlers, the globals or the
   handles. The raw-address family asks it
   of each access under --gc-verify and in the sanitiser builds
   (runtime/address_prim.h; docs/ffi/addresses.md, What can go wrong, 2);
   at + length - 1 does not wrap (address_at checks it first). */
static int overlaps(uintptr_t at, uint64_t length, const void *base, uint64_t size) {
    uintptr_t from = (uintptr_t)base;
    return base && size && at <= from + (size - 1) && from <= at + (length - 1);
}
const char *heap_overlap(const VM *vm, uintptr_t at, uint64_t length) {
    if (!length) return NULL;
    for (const Chunk *c = vm->gc.first; c; c = c->next)
        if (overlaps(at, length, c, c->size)) return "a chunk of the heap";
    if (vm->gc.nursery && overlaps(at, length, vm->gc.nursery, vm->gc.nursery->size)) return "the nursery";
    for (const Chunk *c = vm->gc.los; c; c = c->next)
        if (overlaps(at, length, c, c->size)) return "a chunk of the large objects";
    for (const Chunk *c = vm->gc.pool; c; c = c->next)
        if (overlaps(at, length, c, c->size)) return "a chunk of the heap's pool";
    if (overlaps(at, length, vm->stack, (uint64_t)vm->stack_cap * sizeof(Value))) return "the value stack";
    for (const Fiber *f = vm->shared->fibers; f; f = f->next)
        if (f != vm->fiber && overlaps(at, length, f->stack, (uint64_t)f->stack_cap * sizeof(Value))) return "a waiting fiber's value stack";
    if (overlaps(at, length, vm->frames, (uint64_t)vm->frames_cap * sizeof(Frame))) return "the frames";
    if (overlaps(at, length, vm->handlers, (uint64_t)vm->handlers_cap * sizeof(Handler))) return "the handlers";
    if (overlaps(at, length, vm->shared->globals, (uint64_t)vm->prog.nglobals * sizeof(Value))) return "the globals";
    if (overlaps(at, length, vm->shared->handles, (uint64_t)vm->shared->handles_cap * sizeof(Value))) return "the handles";
    return NULL;
}

/* ---- The logs of several workers (cycle.c, gc_shade_old, MARKING_LOGS),
   which nobody reads yet but this: what each old object held as a collection
   ended, against what it holds as the next begins. ---- */
typedef struct { Obj *o; uint64_t n, at; } SeenObj;   /* its n fields are values[at] and on */
struct LogsSeen {
    SeenObj *objs;
    size_t nobjs, objs_cap;
    Value *values;           /* first those of the objects, then the logs' as they are read */
    size_t nvalues, values_cap;
};
static void seen_value(VM *vm, struct LogsSeen *s, Value v) {
    if (s->nvalues == s->values_cap) {
        size_t cap = s->values_cap ? 2 * s->values_cap : 4096;
        Value *to = realloc(s->values, cap * sizeof *to);
        if (!to) vm_no_memory(vm, NULL);
        s->values = to;
        s->values_cap = cap;
    }
    s->values[s->nvalues++] = v;
}
static void seen_object(VM *vm, struct LogsSeen *s, Obj *o) {
    if (!obj_has_fields(o)) return;
    uint64_t n = obj_scanned_fields_huge(o), i = 0;
    while (i < n && !val_is_ptr(obj_field(o, i))) i++;
    if (i == n) return;
    if (s->nobjs == s->objs_cap) {
        size_t cap = s->objs_cap ? 2 * s->objs_cap : 1024;
        SeenObj *to = realloc(s->objs, cap * sizeof *to);
        if (!to) vm_no_memory(vm, NULL);
        s->objs = to;
        s->objs_cap = cap;
    }
    s->objs[s->nobjs++] = (SeenObj){ o, n, s->nvalues };
    for (i = 0; i < n; i++) seen_value(vm, s, obj_field(o, i));
}
/* as a collection ends: the logs are empty from here on */
static void logs_begin(VM *vm) {
    struct LogsSeen *s = vm->shared->logs_seen;
    if (!s && !(s = vm->shared->logs_seen = calloc(1, sizeof *s))) vm_no_memory(vm, NULL);
    s->nobjs = s->nvalues = 0;
    FOR_WORKERS(vm, w) { w->log_used = 0; w->own->nlogged = 0; }
    for (Chunk *k = heap_first(vm); k; k = k->next)
        for (size_t a = chunk_object(vm, k, 0); a != CHUNK_END; ) {
            Obj *o = (Obj *)(chunk_payload(k) + a);
            seen_object(vm, s, o);
            a = chunk_object(vm, k, a + obj_size_huge(o));
        }
    for (Obj *o = los_first(vm); o; o = los_next(vm, o)) seen_object(vm, s, o);
}
/* a log that is full, kept beside it for that (gc_shade_old) */
void logs_kept(VM *vm) {
    Worker *w = vm->own;
    Value *to = realloc(w->logged, (w->nlogged + LOG_WORDS) * sizeof *to);
    if (!to) vm_no_memory(vm, NULL);
    w->logged = to;
    memcpy(w->logged + w->nlogged, vm->log, sizeof vm->log);
    w->nlogged += LOG_WORDS;
}
static int by_word(const void *a, const void *b) {
    Value x = *(const Value *)a, y = *(const Value *)b;
    return x < y ? -1 : x > y;
}
/* as one begins: NULL, or what does not hold. A suspension that has gone
   under evaluation since, or was updated, has let go what it captured, though its fields
   may be there as they were */
static const char *logs_hold(VM *vm, const void **at) {
    struct LogsSeen *s = vm->shared->logs_seen;
    if (!s) return NULL;   /* (none has ended yet, or none since the equal were made one) */
    size_t from = s->nvalues;
    FOR_WORKERS(vm, w) {
        for (size_t i = 0; i < w->own->nlogged; i++) seen_value(vm, s, w->own->logged[i]);
        for (size_t i = 0; i < w->log_used; i++) seen_value(vm, s, w->log[i]);
    }
    if (s->nvalues > from) qsort(s->values + from, s->nvalues - from, sizeof *s->values, by_word);
    for (size_t k = 0; k < s->nobjs; k++) {
        SeenObj *e = &s->objs[k];
        uint64_t still = obj_scanned_fields_huge(e->o);
        for (uint64_t i = 0; i < e->n; i++) {
            Value was = s->values[e->at + i];
            if (!val_is_ptr(was) || (i < still && obj_field(e->o, i) == was)) continue;
            if (bsearch(&was, s->values + from, s->nvalues - from, sizeof was, by_word)) continue;
            *at = &obj_fields(e->o)[i];
            return "a pointer taken out of an old object, and in no worker's log";
        }
    }
    s->nvalues = from;
    return NULL;
}
/* ---- The snapshot of the low-pause collector's cycle (cycle.c): what the
   objects that its begin has marked lead to, through fields alone, each of
   which has to have the cycle's mark as it ends, whatever the program has
   written over since. Not of a program with suspensions, whose collections
   pass over some of them (gc.h, the shortcuts), nor what a fiber's stack
   leads to that was no root. ---- */
struct Snapshot { Obj **of; size_t n, cap; uint8_t *there; };
static int cycle_marked(const Obj *o) {
    Chunk *k = chunk_of(o);
    if (k->kind == CHUNK_LOS) return *los_marks(o) != 0;
    size_t off = (size_t)((const char *)o - (char *)k);
    return (int)(chunk_cmarks(k)[off >> 9] >> (off >> 3 & 63) & 1);
}
static void snapshot_of(VM *vm, struct Snapshot *s, Obj *o) {
    uint64_t at = heap_offset_of(vm, o);
    if (bit(s->there, at)) return;
    set_bit(s->there, at);
    if (s->n == s->cap) {
        size_t cap = s->cap ? 2 * s->cap : 1024;
        Obj **to = realloc(s->of, cap * sizeof *to);
        if (!to) vm_no_memory(vm, NULL);
        s->of = to;
        s->cap = cap;
    }
    s->of[s->n++] = o;
}
void snapshot_taken(VM *vm) {
    if (vm->prog.suspends) return;
    struct Snapshot *s = vm->shared->snapshot;
    if (!s && !(s = vm->shared->snapshot = calloc(1, sizeof *s))) vm_no_memory(vm, NULL);
    s->n = 0;
    heap_number(vm);
    uint64_t total = 0;
    for (Chunk *k = heap_first(vm); k; k = k->next) total += chunk_used(vm, k);
    for (Obj *o = los_first(vm); o; o = los_next(vm, o)) total += obj_size_huge(o);
    if (!(s->there = calloc((size_t)(total / 64 + 1), 1))) vm_no_memory(vm, NULL);
    for (Chunk *k = heap_first(vm); k; k = k->next)
        for (size_t a = chunk_object(vm, k, 0); a != CHUNK_END; ) {
            Obj *o = (Obj *)(chunk_payload(k) + a);
            if (cycle_marked(o)) snapshot_of(vm, s, o);
            a = chunk_object(vm, k, a + obj_size_huge(o));
        }
    for (Obj *o = los_first(vm); o; o = los_next(vm, o)) if (cycle_marked(o)) snapshot_of(vm, s, o);
    for (size_t i = 0; i < s->n; i++) {
        Obj *o = s->of[i];
        uint64_t n = obj_has_fields(o) ? obj_scanned_fields_huge(o) : 0;
        for (uint64_t k = 0; k < n; k++) if (val_is_ptr(obj_field(o, k))) snapshot_of(vm, s, val_ptr(obj_field(o, k)));
    }
    free(s->there);
    s->there = NULL;
}
void snapshot_holds(VM *vm) {
    struct Snapshot *s = vm->shared->snapshot;
    for (size_t i = 0; s && i < s->n; i++)
        if (!cycle_marked(s->of[i])) {
            fprintf(stderr, "runevm: --gc-verify: end of cycle %llu: an object that its begin reached is not marked (%p)\n", (unsigned long long)vm->gc.cycles + 1, (void *)s->of[i]);
            vm_stop(vm, 2);
        }
    if (s) s->n = 0;
}
void snapshot_release(VM *vm) {
    struct Snapshot *s = vm->shared->snapshot;
    if (!s) return;
    free(s->of);
    free(s);
    vm->shared->snapshot = NULL;
}
void logs_release(VM *vm) {
    struct LogsSeen *s = vm->shared->logs_seen;
    if (!s) return;
    free(s->objs);
    free(s->values);
    free(s);
    vm->shared->logs_seen = NULL;
}

void heap_verify(VM *vm, const char *when) {
    const void *at;
    int ends = strcmp(when, "after") == 0;
    const char *failed = heap_check(vm, &at);
    if (!failed && worlds(vm) && !ends) failed = logs_hold(vm, &at);
    if (!failed) {
        if (worlds(vm) && ends) logs_begin(vm);
        return;
    }
    fprintf(stderr, "runevm: --gc-verify: %s collection %zu: %s (%p)\n", when, vm->shared->gc_count + 1, failed, at);
    vm_stop(vm, 2);
}

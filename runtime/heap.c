/* The heap as the VM sees it: objects allocated, the boxes of the
   representation, and what C holds across a collection. The collector,
   and the chunks the heap is made of, are runtime/gc/. */
#include "gc/gc.h"
#include "world.h"
#include "sys/sys.h"
#include <string.h>


/* what the word cannot hold, as a small raw object (runtime/value.h) */
static Value alloc_box(VM *vm, int kind, uint64_t bits) {
    Obj *o = vm_alloc(vm, (uint8_t)kind, 0, 1, 8);
    memcpy(obj_bytes(o), &bits, 8);
    return mk_ptr(o);
}
Value mk_real(VM *vm, double d) {
    Value v;
    if (mk_real_imm(d, &v)) return v;
    int k = real_box_of(real_bits(d));
    if (k >= 0 && vm->shared->real_boxes[k]) return mk_ptr(vm->shared->real_boxes[k]);
    return alloc_box(vm, K_REAL, real_bits(d));
}
/* the VM's boxes of zero, the infinities and NaN (value.h): made as the VM
   starts, so that every engine has them at the same place in its heap; with
   every real boxed (RUNE_REAL_BOXED, the switch that measures boxing) none */
static void real_boxes_make(VM *vm) {
#ifdef RUNE_REAL_BOXED
    (void)vm;
#else
    static const uint64_t bits[REAL_BOXES] = REAL_BOX_BITS;
    /* before the program: no collection is due (--gc-stress counts from its
       first allocation), and --stats counts the boxes the program makes */
    size_t stress = vm->gc_stress;
    vm->gc_stress = 0;
    for (int k = 0; k < REAL_BOXES; k++) vm->shared->real_boxes[k] = val_ptr(alloc_box(vm, K_REAL, bits[k]));
    vm->gc_stress = stress;
    vm_alloc_limit(vm);
    vm->boxes_allocated = 0;
    vm->box_bytes_allocated = 0;
#endif
}
Value mk_int_vm(VM *vm, int64_t i) {
    if (int_fits(i)) return mk_imm(i);
#ifdef RUNE_INT64
    return alloc_box(vm, K_BOX, (uint64_t)i);
#else
    vm_fatal(vm, "an int beyond 63 bits: %lld", (long long)i);
    return mk_unit();
#endif
}
Value mk_box_vm(VM *vm, uint64_t bits) { return alloc_box(vm, K_BOX, bits); }
Value mk_int64_vm(VM *vm, int64_t i) { return int_fits(i) ? mk_imm(i) : alloc_box(vm, K_BOX, (uint64_t)i); }
Value mk_word64_vm(VM *vm, uint64_t w) { return word_fits(w) ? mk_imm((int64_t)w) : alloc_box(vm, K_BOX, w); }
Value mk_word_vm(VM *vm, uint64_t w) {
    if (word_fits(w)) return mk_imm((int64_t)w);
#ifdef RUNE_INT64
    return alloc_box(vm, K_BOX, w);
#else
    (void)vm;
    return mk_imm((int64_t)(w & ((UINT64_C(1) << 63) - 1)));
#endif
}

#ifdef RUNE_BARRIER_CARDS
uint8_t *rune_cards;   /* the measuring barrier's table (value.h): written, never read */
/* the table, made once for the process, and where compiled code of this VM
   finds it: a VM that an image became has not been through heap_init */
void heap_cards(VM *vm) {
    if (!rune_cards) rune_cards = calloc(CARD_COUNT, 1);
    if (!rune_cards) { fprintf(stderr, "runevm: cannot allocate the cards\n"); vm_stop(vm, 2); }
    vm->shared->jit_cards = rune_cards;
}
#endif

void heap_init(VM *vm, size_t size) {
    if (vm->shared->heap_limit && size > vm->shared->heap_limit) size = vm->shared->heap_limit;
    vm->gc.first = vm->gc.last = vm->gc.pool = NULL;
    vm->gc.pooled = 0;
    vm->gc.closed = 0;
    vm->gc.size = size;
    chunk_append(vm, chunk_take(vm, 0, CHUNK_OLD, 1));
    alloc_view(vm);
#ifdef RUNE_CENSUS
    vm->census_used_stock = 0;
#endif
    if (!vm->shared->heap_fill) vm->shared->heap_fill = 50;
    vm->shared->gc_count = 0;
    vm->live_last = 0;
    vm->live_before = 0;
    vm->gc_user_us = 0;
    vm->gc_sys_us = 0;
    vm->gc_longest_us = 0;
    vm->gc_calls = 0;
    vm->gc_ns = 0;
    vm->gc_longest_ns = 0;
    vm->bytes_allocated = 0;
    vm->objects_allocated = 0;
    vm->boxes_allocated = 0;
    vm->box_bytes_allocated = 0;
    vm->gc.old_boxes = 0;
    vm->young_boxes = 0;
    vm->shared->copied = 0;
    vm->max_live = 0;
#ifdef RUNE_BARRIER_CARDS
    heap_cards(vm);
#endif
    real_boxes_make(vm);
}

/* The slow path of every allocation (the fast paths of the JIT and of
   native code bump alloc in line, and come here where it has no room):
   a collection where the heap's size would be passed, as when the heap was
   one semispace of that size, or where --gc-stress or the census asks;
   then the object in the room of the last chunk, or, where the chunk is
   full, in the next (runtime/gc/chunk.c, alloc_next). */
/* With a nursery: a large object straight into the large-object space,
   after a full collection where the heap's size would be passed; any other
   in the nursery, after a minor collection where it is full -- or a full
   one, where what the nursery holds could take the old space past its
   size or where it is the cheaper (full_cheaper) -- and wherever
   --gc-stress asks for one. */
/* (may_fail: a request's, vm_try_alloc: NULL where the full collection
   leaves no room under --heap-limit, or the large object's chunk cannot be
   had, nothing changed but what the collection did) */
static int full_for(VM *vm, size_t needed, int may_fail) {
    if (may_fail) return vm_gc_try(vm, needed);
    vm_gc(vm, needed);
    return 1;
}
#define FULL_BESIDE ((size_t)128 << 10)
/* The throughput collector's nursery filled is collected by a full
   collection, not a minor one, where the full one costs less: while the
   last minor one promoted more than the last full one left live and took
   of the stack. A minor collection copies what it promotes; a full one
   marks what lives, at the same cost for a byte, and takes every root of
   the stack, where a minor one takes those above the watermark alone. A
   root counts as a word: at tier 2 it cost what 2 bytes marked do where it
   held an int, and 11 where it held a pointer. A lazy program's thunks,
   promoted and then updated, keep alive in a minor collection's eyes what
   of the nursery they point to, dead or not, where a full collection finds
   it dead: nofib's imaginary_exp3_8 at tier 2 promoted 1.6 MB a minor
   collection where a full one left 88 KB live, and ran in 2.1 times the
   instructions of full collections alone.
   What a minor collection would promote now, only one tells. So one is
   tried again once the full ones chosen since the last have cost what
   marking eight nurseries of live data does, of which the trial, which
   promotes a nursery at most, costs an eighth at most: a program that makes
   its data, keeps it, and then makes garbage alone would mark the data at
   every nursery for ever (the ir-and-optimization roadmap's M10).
   Among several workers, who all stop for it, a full one has to be the
   cheaper by FULL_BESIDE, since it also clears marks and looks at every
   block, however little it marks. The figure was tried, and is not derived
   from anything: over ten programs at 2, 4 and 8 workers, by the geometric
   mean, the time stopped was 4 to 12% less than without it. To choose none
   at all, or to count three quarters of what is promoted, came within some
   3% of that, too near to say which of the three is best.
   Before the first full collection nothing is known of what lives, and
   the nursery is collected by minor collections. The low-pause collector,
   whose full collections are its long pauses, never chooses one.
   Out of line: in line, it made every allocation that comes to C dearer,
   up to 0.13% of a program's instructions at tier 2 (vliw). */
#if defined(__GNUC__)
__attribute__((noinline))
#endif
static int full_cheaper(VM *vm) {
    size_t full = vm->live_last + gc_root_bytes(vm);
    if (vm->gc.old_kind == OLD_SEGFIT || !vm->gc.fulls || vm->gc.promoted_last <= full) return 0;
    if (worlds(vm) && vm->gc.promoted_last - full <= FULL_BESIDE) return 0;
    if ((uint64_t)vm->gc.fulls_chosen * full >= 8 * (uint64_t)vm->gc.nursery_size) return 0;
    vm->gc.fulls_chosen++;
    return 1;
}
/* The same in a worker among several (world.h), where its piece of the
   nursery has no room, for a large object, or where a collection is asked
   for. Another's piece left in the pool is the next; a large object is taken
   under the heap's lock. What is due then is due to all: the world is
   stopped, and what was so before is asked again, since who waits for the
   world may find that another collected meanwhile. An allocation is thus a
   place where the worker may be stopped; no fiber gives way in it, and no
   interrupt is raised. */
static size_t large_room(const VM *vm) {
    size_t used = vm->gc.closed + vm->gc.los_bytes + nursery_drawn(vm);
    return used < vm->gc.size ? vm->gc.size - used : 0;
}
#if defined(__GNUC__)
__attribute__((noinline))
#endif
static Obj *alloc_among(VM *vm, size_t size, int stress, int minor, int fields, int may_fail) {
    /* a piece is full: the worker's part of what a cycle marks meanwhile (gc/beside.c), once for each */
    if (vm->gc.marking && !stress && size > vm->alloc.size - vm->alloc.used) cycle_pays(vm, vm->alloc.used);
    for (;;) {
        int big = size >= vm->gc.los_min;   /* (a stop may have cut the nursery anew) */
        if (!stress && !minor) {
            if (big) {
                heap_take(vm);
                Obj *o = STOCK(size) <= large_room(vm) ? los_try(vm, size, fields) : NULL;
                heap_give(vm);
                if (o) return o;
            } else if (size <= vm->alloc.size - vm->alloc.used || nursery_draw(vm)) {
                Obj *o = (Obj *)(vm->alloc.from + vm->alloc.used);
                vm->alloc.used += size;
                return o;
            }
        }
        if (!world_stop(vm)) continue;
        int room = 1;
        if (minor) collect_minor(vm);
        else if (big) {
            if (stress || USED_STOCK(vm) > vm->gc.size || STOCK(size) > vm->gc.size - USED_STOCK(vm)) room = full_for(vm, STOCK(size), may_fail);
            Obj *o = !room ? NULL : may_fail ? los_try(vm, size, fields) : los_alloc(vm, size, fields);
            world_go(vm);
            return o;
        } else if (stress || !nursery_draw(vm)) {
            if (USED_STOCK(vm) > vm->gc.size || (stress && vm->gc.stress_full) || (!stress && full_cheaper(vm))) room = full_for(vm, 0, may_fail);
            else collect_minor(vm);
        }
        world_go(vm);
        if (!room) return NULL;
        stress = minor = 0;
    }
}
static Obj *alloc_young(VM *vm, size_t size, int stress, int fields, int may_fail) {
    /* --gc-stress-cycles: the collection --gc-stress makes a minor one,
       which begins the low-pause collector's cycle or marks a slice of it */
    int minor = stress && vm->gc.stress_cycles;
    if (minor) stress = 0;
    if (size >= vm->gc.los_min) {
        if (worlds(vm)) return alloc_among(vm, size, stress, minor, fields, may_fail);
        if (minor) collect_minor(vm);
        if (stress || USED_STOCK(vm) > vm->gc.size || STOCK(size) > vm->gc.size - USED_STOCK(vm))
            if (!full_for(vm, STOCK(size), may_fail)) return NULL;
        return may_fail ? los_try(vm, size, fields) : los_alloc(vm, size, fields);
    }
    if (minor || stress || size > vm->alloc.size - vm->alloc.used) {
        if (worlds(vm)) return alloc_among(vm, size, stress, minor, 0, may_fail);
        /* the worker's piece of the nursery full, and another left in the
           pool (nursery.c); alloc's room is then all of a piece, which holds
           any object that comes here (nursery_cut) */
        if (!minor && !stress && vm->alloc.size == vm->alloc_room && nursery_draw(vm)) ;
        /* a slice point of the low-pause collector's cycle, where the object
           fits the nursery: a slice of the cycle's marking (cycle.c) */
        else if (!minor && !stress && vm->alloc.size < vm->alloc_room && size <= vm->alloc_room - vm->alloc.used) cycle_slice(vm);
        else if (USED_STOCK(vm) > vm->gc.size || (stress && vm->gc.stress_full) || (!stress && !minor && full_cheaper(vm))) {
            if (!full_for(vm, 0, may_fail)) return NULL;
        }
        else collect_minor(vm);
        /* the next slice point nearer than the object's end: moved past it,
           within the piece */
        if (size > vm->alloc.size - vm->alloc.used) {
            if (size > vm->alloc_room - vm->alloc.used) vm_fatal(vm, "an object of %zu bytes past the end of its piece of the nursery", size);
            vm->alloc.size = vm->alloc.used + size;
            vm_alloc_limit(vm);
        }
    }
    Obj *o = (Obj *)(vm->alloc.from + vm->alloc.used);
    vm->alloc.used += size;
    return o;
}

/* what the heap takes before a collection where there is no nursery: nothing
   once it holds more than its size, as after a limit's exception */
static size_t heap_room(const VM *vm) {
    size_t used = USED_STOCK(vm);
    return used < vm->gc.size ? vm->gc.size - used : 0;
}

/* An allocation that its room does not hold, or that a collection comes with.
   C's errno is what it was after it: a primitive that failed answers with an
   object -- the empty string, for a read -- and is asked for its reason
   afterwards (sys_errno), and what a collection asks of the system can leave
   one of its own there, where it succeeds too: glibc's malloc leaves ENOMEM
   where the heap's end cannot be moved and a mapping is made in its place, and
   a system that refuses large pages says so.
   Out of line, and what it answers is large where it is not young: an
   address of the caller's for that would cost every allocation of every
   program the compiler's guard of its frame. */
#if defined(__GNUC__)
__attribute__((noinline))
#endif
static Obj *made_room(VM *vm, size_t size, int stress, uint8_t kind, int may_fail) {
    int why = sys_errno(), fields = kind_has_fields(kind);
    Obj *o = NULL;
    if (vm->gc.nursery) o = alloc_young(vm, size, stress, fields, may_fail);
    else if (!(STOCK(size) > heap_room(vm) || stress || CENSUS_FORCED()) || full_for(vm, STOCK(size), may_fail)) {
        if (size <= vm->alloc.size - vm->alloc.used) {
            o = (Obj *)(vm->alloc.from + vm->alloc.used);
            vm->alloc.used += size;
        } else o = alloc_next(vm, size, fields, may_fail);
    }
    sys_set_errno(why);
    return o;
}

/* (remember: a large object with fields is scanned whole by the next minor
   collection, its fill having no barrier, minor.c's born; 0 where the
   caller fills it with no young pointer, vm_try_array) */
/* (len: the header's, below LEN_ESCAPE; a request of a longer object gives
   its length after, long_length, value.h's escape) */
static Obj *allocate(VM *vm, uint8_t kind, uint16_t contag, uint32_t len, size_t payload_bytes, int remember, int may_fail) {
    size_t size = obj_alloc_size(payload_bytes);
    CENSUS_FLUSH();
    int stress = vm->gc_stress && (vm->objects_allocated + vm->boxes_allocated) % vm->gc_stress == 0, large = 0;
    Obj *o;
    if (!stress && size <= vm->alloc.size - vm->alloc.used
        && (vm->gc.nursery ? size < vm->gc.los_min : STOCK(size) <= heap_room(vm) && !CENSUS_FORCED())) {
        o = (Obj *)(vm->alloc.from + vm->alloc.used);
        vm->alloc.used += size;
    } else {
        o = made_room(vm, size, stress, kind, may_fail);
        if (!o) return NULL;
        large = vm->gc.nursery && !heap_is_young(vm, o);
    }
    ADD_STOCK(vm, size);
    if (kind == K_REAL || kind == K_BOX) { vm->box_bytes_allocated += STOCK(size); vm->boxes_allocated++; vm->young_boxes += size; }
    else { vm->bytes_allocated += STOCK(size); vm->objects_allocated++; }
#if LEN_ESCAPE != UINT32_C(0xFFFFFFFF)
    /* the escape's test VMs (value.h): a length of 2^21 or more takes the
       escape whoever asks for it; in every other VM no length the header
       holds is LEN_ESCAPE, and a longer one is a request's (try_long) */
    if (len >= LEN_ESCAPE) obj_init_long(o, kind, contag, len);
    else
#endif
    obj_init(o, kind, contag, len);
    if (large) {
        heap_take(vm);
        vm->gc.large_objects++;
        vm->gc.large_bytes += size;
        if (remember && obj_has_fields(o)) gc_born(vm, o);
        heap_give(vm);
    }
    if (len < LEN_ESCAPE) CENSUS_ALLOC(vm, o, size);   /* (a longer one's when it has its length, long_length) */
    return o;
}

Obj *vm_alloc(VM *vm, uint8_t kind, uint16_t contag, uint32_t len, size_t payload_bytes) {
    return allocate(vm, kind, contag, len, payload_bytes, 1, 0);
}

void heap_nursery(VM *vm, size_t bytes) { vm->gc.nursery_min = bytes; nursery_start(vm, bytes); }
void heap_nursery_empty(VM *vm) { collect_minor(vm); }

/* A request (the lifting-limits roadmap's allocation contract, M3): first
   refused by its size alone -- a length past the longest object's
   (LONGEST, gc.h), bytes past a size_t, an object larger than any chunk
   holds (chunk_size_for), before
   anything is done -- then by the allocation itself, where the collection
   it makes leaves no room under --heap-limit, or the system will not map
   its chunk: NULL then, with the heap as that collection left it and no
   count moved. A collection's own failures (a table it grows, a chunk it
   copies into) still end the run, as they do for vm_alloc. */
static size_t request_size(uint8_t kind, uint64_t len) {
    if (len > (uint64_t)LONGEST(1)) return SIZE_MAX;   /* so that no product below wraps */
    size_t size = obj_alloc_size(obj_payload_bytes_long(kind, len));
    return size == SIZE_MAX || !chunk_size_for(size, kind_has_fields(kind)) ? SIZE_MAX : size;
}
/* ... of a length of the header's: no product wraps */
static size_t request_size32(uint8_t kind, uint32_t len) {
    size_t size = obj_alloc_size(obj_payload_bytes(kind, len));
    return size == SIZE_MAX || !chunk_size_for(size, kind_has_fields(kind)) ? SIZE_MAX : size;
}

/* a fresh object's header of a length of the escape (value.h), out of line:
   the object is a huge chunk's, alone in it; nothing collects before */
#if defined(__GNUC__)
__attribute__((noinline, cold))
#endif
static void long_length(VM *vm, Obj *o, uint64_t len) {
    obj_init_long(o, obj_kind(o), obj_contag(o), len);
    CENSUS_ALLOC(vm, o, obj_size_huge(o));
    (void)vm;
}

/* a request of a length of the escape, out of line, so that every other
   request is the 32-bit one it was */
#if defined(__GNUC__)
__attribute__((noinline, cold))
#endif
static Obj *try_long(VM *vm, uint8_t kind, uint16_t contag, uint64_t len) {
    if (request_size(kind, len) == SIZE_MAX) return NULL;
    Obj *o = allocate(vm, kind, contag, LEN_ESCAPE, obj_payload_bytes_long(kind, len), 1, 1);
    if (!o) return NULL;
    long_length(vm, o, len);
    if (obj_has_fields(o)) {
        Value *f = obj_fields(o);
        for (uint64_t i = 0; i < len; i++) f[i] = mk_unit();
    }
    return o;
}

Obj *vm_try_alloc(VM *vm, uint8_t kind, uint16_t contag, uint64_t len) {
    if (len >= LEN_ESCAPE) return try_long(vm, kind, contag, len);
    if (request_size32(kind, (uint32_t)len) == SIZE_MAX) return NULL;
    Obj *o = allocate(vm, kind, contag, (uint32_t)len, obj_payload_bytes(kind, (uint32_t)len), 1, 1);
    if (o && obj_has_fields(o)) {
        Value *f = obj_fields(o);
        for (uint32_t i = 0; i < (uint32_t)len; i++) f[i] = mk_unit();
    }
    return o;
}

/* the collection of --gc-stress alone, for no allocation (world.c) */
void heap_stressed(VM *vm) {
    world_stopped(vm);
    if (!vm->gc.nursery || vm->gc.stress_full) (void)full_for(vm, 0, 1); else collect_minor(vm);
    world_go(vm);
}

int vm_try_room(VM *vm, uint8_t kind, uint64_t len) {
    size_t size = request_size(kind, len);
    if (size == SIZE_MAX) return 0;
    if (vm->gc.nursery && size < vm->gc.los_min) return 1;   /* the nursery's: a minor collection makes room */
    world_stopped(vm);   /* (what the heap holds is known where nobody allocates) */
    int room = USED_STOCK(vm) > vm->gc.size || STOCK(size) > vm->gc.size - USED_STOCK(vm) ? vm_gc_try(vm, STOCK(size)) : 1;
    world_go(vm);
    return room;
}

Obj *vm_alloc_fields(VM *vm, uint8_t kind, uint16_t contag, uint32_t nfields) {
    Obj *o = vm_alloc(vm, kind, contag, nfields, obj_payload_bytes(kind, nfields));
    Value *f = obj_fields(o);
    for (uint32_t i = 0; i < nfields; i++) f[i] = mk_unit();
    return o;
}

Obj *vm_try_array(VM *vm, uint64_t n, size_t slot) {
    if (request_size(K_ARRAY, n) == SIZE_MAX) return NULL;
    /* a value that is old, or no pointer, stays so through the collections
       the allocation makes: the array then holds no young pointer, and the
       next minor collection need not scan it (the lifting-limits roadmap's
       D4: 100M fields, 167 ms, at a 0.8 GB array's first minor) */
    Value v = vm->stack[slot];
    int young = val_is_ptr(v) && heap_is_young(vm, val_ptr(v));
    Obj *a = allocate(vm, K_ARRAY, 0, n < LEN_ESCAPE ? (uint32_t)n : LEN_ESCAPE, obj_payload_bytes_long(K_ARRAY, n), young, 1);
    if (!a) return NULL;
    if (n >= LEN_ESCAPE) long_length(vm, a, n);
    v = vm->stack[slot];   /* where a collection moved it */
    Value *f = obj_fields(a);
    for (uint64_t i = 0; i < n; i++) f[i] = v;
    return a;
}

Obj *vm_alloc_string(VM *vm, uint32_t len) {
    return vm_alloc(vm, K_STRING, 0, len, len);
}

Obj *vm_string_from(VM *vm, const char *s, uint32_t len) {
    Obj *o = vm_alloc_string(vm, len);
    if (len) memcpy(obj_bytes(o), s, len);
    return o;
}

/* ---- the handles: what C holds across a collection (vm.h) ---- */
/* Several workers have one table, which grows: a lock for as long as one is
   looked up. The collector, which goes through them all, has the world
   stopped, and nobody is stopped with the lock; so whoever finds no room
   ends the program, which stops the world, after giving it back */
static inline void handles_take(const VM *vm) { if (vm->shared->world) sys_lock_take(vm->shared->world->lists); }
static inline void handles_give(const VM *vm) { if (vm->shared->world) sys_lock_give(vm->shared->world->lists); }
/* a place in the table for v, or 0: C has no memory for a larger one */
static int handle_put(VM *vm, Value v, size_t *h) {
    if (vm->shared->handles_free) {
        *h = vm->shared->handles_free - 1;
        vm->shared->handles_free = (size_t)val_imm(vm->shared->handles[*h]);
        vm->shared->handles[*h] = v;
        return 1;
    }
    if (vm->shared->nhandles == vm->shared->handles_cap) {
        size_t cap = vm->shared->handles_cap ? vm->shared->handles_cap * 2 : 16;
        Value *t = realloc(vm->shared->handles, cap * sizeof *t);
        if (!t) return 0;
        vm->shared->handles = t; vm->shared->handles_cap = cap;
    }
    *h = vm->shared->nhandles++;
    vm->shared->handles[*h] = v;
    return 1;
}
size_t vm_handle_new(VM *vm, Value v) {
    size_t h;
    handles_take(vm);
    int put = handle_put(vm, v, &h);
    handles_give(vm);
    if (!put) vm_no_memory(vm, NULL);
    return h;
}
Value vm_handle_get(const VM *vm, size_t h) {
    handles_take(vm);
    Value v = h < vm->shared->nhandles ? vm->shared->handles[h] : mk_unit();
    handles_give(vm);
    return v;
}
void vm_handle_set(VM *vm, size_t h, Value v) {
    handles_take(vm);
    if (h < vm->shared->nhandles) vm->shared->handles[h] = v;
    handles_give(vm);
}
void vm_handle_free(VM *vm, size_t h) {
    handles_take(vm);
    if (h < vm->shared->nhandles) {
        vm->shared->handles[h] = mk_imm((int64_t)vm->shared->handles_free);
        vm->shared->handles_free = h + 1;
    }
    handles_give(vm);
}

/* the array of bytes or of reals a handle names, or NULL */
static Obj *raw_array(const VM *vm, size_t h) {
    Value v = vm_handle_get(vm, h);
    if (!val_is_ptr(v) || !val_ptr(v)) return NULL;
    Obj *o = val_ptr(v);
    return obj_kind(o) == K_BYTES || obj_kind(o) == K_REALS ? o : NULL;
}
/* whether o is in the large-object space, where nothing moves */
static int in_place(const VM *vm, const Obj *o) {
    return vm->gc.nursery && !heap_is_young(vm, o) && chunk_of(o)->kind == CHUNK_LOS;
}
void *vm_pin(VM *vm, size_t h, size_t *bytes) {
    Obj *o = raw_array(vm, h);
    if (!o) return NULL;
    size_t n = obj_payload_bytes_long(obj_kind(o), obj_length(o));
    if (in_place(vm, o)) {
        /* a large object never moves: C has the object itself (D17) */
        if (bytes) *bytes = n;
        return obj_bytes(o);
    }
    void *copy = malloc(n ? n : 1);
    if (!copy) return NULL;
    memcpy(copy, obj_bytes(o), n);
    if (bytes) *bytes = n;
    return copy;
}
void vm_unpin(VM *vm, size_t h, void *copy) {
    Obj *o = raw_array(vm, h);
    if (o && copy == (void *)obj_bytes(o) && in_place(vm, o)) return;   /* pinned in place */
    if (o && copy) memcpy(obj_bytes(o), copy, obj_payload_bytes_long(obj_kind(o), obj_length(o)));
    free(copy);
}

size_t vm_hold(VM *vm, Obj *o) {
    if (!in_place(vm, o)) return 0;
    vm->shared->nheld++;
    return vm_handle_new(vm, mk_ptr(o)) + 1;
}
void vm_let_go(VM *vm, size_t held) {
    if (!held) return;
    vm->shared->nheld--;
    vm_handle_free(vm, held - 1);
}

/* Wadler's rule at a force (the haskell98 roadmap's D17, C; D17's count):
   v, a selector whose tuple is evaluated, is what the collector would make
   of it (gc_shortcut_walk, gc.h) -- that tuple's field, through a chain of
   such selectors, under M26's guard where the program has lazy ML's
   suspensions (a field that is a suspension or an indirection is not
   taken, nor any of a tuple behind an indirection, which may be written
   again: the selector is entered, and keeps the value it had first), a
   cycle stopped by Brent's method -- and v itself where it is no such
   selector. FORCE takes it before it would ENTER a selector (each
   engine: the register loop, the JIT's FORCE, the stack loop), so that a
   selector the collector reduced costs what one it did not costs: a
   selector's code runs only where its tuple is not evaluated, which no
   collection can have reduced. Before, a reduced selector was an ENTER and
   its code the program did not run, and since the engines collect at
   different points (tier 2's boxes of reals fill the nursery otherwise),
   --count differed between --jit=off and tier 2
   (hs/jit/lib.complex.realpart_literal). A program with both selectors and
   lazy ML's suspensions, which no front end makes, still counts otherwise
   where a collection came between. Nothing is allocated or written. */
Value vm_selected(const VM *vm, Value v) {
    int guard = vm->prog.reruns;
    uint64_t power = 1, lam = 0;
    Value tortoise = v;
    while (val_is_ptr(v)) {
        Obj *o = val_ptr(v);
        if (obj_kind_first(o) != K_THUNK || !thunk_is_selector(obj_contag(o))) break;
        Value to;
        if (!gc_select(o, &to, guard)) break;
        if (guard && val_is_ptr(to) && (obj_kind_first(val_ptr(to)) == K_THUNK || obj_kind_first(val_ptr(to)) == K_IND)) break;
        v = to;
        if (v == tortoise) break;   /* a cycle: its code, run, raises Loop */
        if (++lam == power) { tortoise = v; power <<= 1; lam = 0; }
    }
    return v;
}

/* runtime/gc: the collector, over a heap of chunks (docs/runtime.md, *The
   heap*; docs/plans/garbage-collector-v2.md, M2 and M3). What the files of
   this folder share with each other, with the heap's allocation
   (runtime/heap.c) and with images (runtime/image.c); the rest of the
   runtime knows the heap by vm.h alone. */
#ifndef RUNE_GC_H
#define RUNE_GC_H

#include "vm.h"
#include "sys/sys.h"
#include <errno.h>

/* The census VM (runtime/census/census.h) carries an id word in every header, 8 bytes
   more per object: the sizes the stock VM counts and collects by are kept
   apart (STOCK, USED_STOCK), so that --count prints the stock numbers and
   a collection happens where the stock VM's would. */
#ifdef RUNE_CENSUS
#define STOCK(size) ((size) - 8)
#define USED_STOCK(vm) ((vm)->census_used_stock)
#define ADD_STOCK(vm, size) ((vm)->census_used_stock += STOCK(size))
#else
#define STOCK(size) (size)
#define USED_STOCK(vm) heap_used(vm)
#define ADD_STOCK(vm, size) ((void)0)
#endif

/* A chunk: CHUNK_SIZE bytes aligned to CHUNK_SIZE, its header and tables
   first and its objects after them, from its payload; or a huge chunk, a
   mapping of its own for a nursery or for one object of more than half a
   chunk. An object begins in the first CHUNK_SIZE bytes of its chunk (but
   in a nursery's), so the chunk of any pointer to an object is the pointer
   masked (chunk_of), with no table. A chunk aligned to 2 MiB is one that a
   huge page can back (D10, D11).

   The tables, at offsets from the chunk that its size gives:
   - the cards (D6), a byte for every 512 bytes of the chunk, by the
     offset from the chunk, at cards_at (GC_CARDS but in a huge chunk): 1
     where a field there was given a pointer into the nursery since the
     last minor collection;
   - the dirty bytes, one for every 32 KiB, at dirty_at: 1 where one of
     its cards is, so that a minor collection visits only those; and in the
     header, dirty_any, 1 where any is, so that it visits no chunk where
     none is, whatever the chunk's size;
   - the crossing map, for an old chunk, an entry for every card: the
     words back from the card's first byte to the start of the object that
     covers it (objects of an old chunk are smaller than los_min, so an
     entry of 16 bits holds it);
   - the units of the large-object space (los.c), one for every 4 KiB: the
     unit its object begins at, or LOS_FREE; and a mark for every unit;
   - the bits of a chunk of a non-moving old space (mark.c), one for every
     8 bytes: 1 where an object begins that may be live -- set where one is
     placed, cleared by a full collection, which sets them again for what it
     reaches -- so that they are its marks, its objects' starts and what a
     walk of it visits.
   Every chunk of CHUNK_SIZE has them all, so that one goes from the pool to
   any use; the bits are cleared by their user alone, so that a chunk of
   another use never touches their pages.

   A huge chunk (the lifting-limits roadmap's D4) has nothing in front of
   its object whose size grows with it, so that the object's header is in
   the first CHUNK_SIZE bytes at any size: its first HUGE_PAYLOAD bytes hold
   the header, a unit map of one entry and its mark (los.c), and the object
   follows; after it, for an object with fields alone, its cards and its
   dirty bytes, at 64-bit offsets the header holds, so that the barrier
   reaches them as it reaches a shared chunk's. A string, a byte array or a
   real array has no tables at all, and a nursery none: nothing marks a
   card there. No chunk of another use is huge, nor goes to the pool. */
#define CHUNK_SIZE ((size_t)2 << 20)
#define GC_CARD_SHIFT 9
#define GC_BLOCK_SHIFT 15
#define GC_UNIT_SHIFT 12
#define GC_CARDS ((size_t)128)
/* the mark-region old space (immix.c): lines of 64 bytes in blocks of 32 KiB */
#define IX_LINE_SHIFT 6
#define IX_BLOCK_SHIFT 15
#define IX_LINE ((size_t)1 << IX_LINE_SHIFT)
/* the segregated old space (segfit.c): blocks of 32 KiB, each of cells of one size */
#define SF_BLOCK_SHIFT 15
enum { CHUNK_OLD, CHUNK_LOS, CHUNK_NURSERY, CHUNK_MARK };
struct Chunk {
    uint64_t dirty_at;   /* the dirty bytes' offset from the chunk: first, for compiled code's barrier (masm.c) */
    uint64_t cards_at;   /* the cards': GC_CARDS, or after a huge chunk's object; the barrier's too */
    uint64_t len64;      /* a huge chunk's object's length, where its header's saturates (LEN_ESCAPE, value.h):
                            at CHUNK_LEN64_AT, which value.h, the JIT and native code read */
    Chunk *next;     /* in the heap's list, the large-object space's, or the pool */
    size_t size;     /* the bytes of the mapping: CHUNK_SIZE, or a huge chunk's, a multiple of 64 KiB */
    size_t used;     /* the bytes of objects in it (the last chunk's is alloc.used while alloc fills it) */
    uint64_t base;   /* an image's: the offset of its first object (runtime/image.c) */
    uint32_t payload;    /* the payload's */
    uint32_t cross_at, units_at, marks_at, bits_at;
    uint32_t lines_at, blocks_at;   /* the non-moving spaces': a byte a line (immix.c), a descriptor a block (immix.c, segfit.c) */
    uint8_t kind;
    uint8_t dirty_any;   /* the barrier's summary: 1 where a card was marked since the cards were last cleared */
    uint8_t huge;        /* one object's after a header page (above), a mapping of its own; and the nursery's */
    uint8_t slot;        /* its memory a slot of the heap's range, or slots of it side by side (nursery.c); 0: a mapping of its own */
    size_t units_free;   /* a large-object chunk's free units */
    size_t top;          /* a non-moving chunk's: where the next object goes, from the payload (used is what it holds) */
    uint32_t *lines;     /* a non-moving chunk's, while an image is written: the offset from base of the first object at or after each 64 bytes (heap_number) */
    size_t marked;       /* while a cycle of the low-pause collector marks: the bytes of its objects marked (cycle.c) */
    size_t capacity;     /* the payload's bytes */
};
typedef char chunk_header_fits[sizeof(Chunk) <= GC_CARDS ? 1 : -1];

/* The tables of a chunk of CHUNK_SIZE, in front of its payload */
#define CHUNK_TABLES(size) (GC_CARDS + ((size) >> GC_CARD_SHIFT) + ((size) >> GC_BLOCK_SHIFT) \
                            + 2 * ((size) >> GC_CARD_SHIFT) + 3 * ((size) >> GC_UNIT_SHIFT) + 8 + ((size) >> 6) \
                            + ((size) >> IX_LINE_SHIFT) + 8 * ((size) >> IX_BLOCK_SHIFT))
#define CHUNK_PAYLOAD(size) ((CHUNK_TABLES(size) + 4095) & ~(size_t)4095)
/* the largest object a chunk holds; one larger gets a huge chunk of its own */
#define CHUNK_ROOM (CHUNK_SIZE - CHUNK_PAYLOAD(CHUNK_SIZE))
/* A huge chunk's header page, its object's offset, and where in the page its
   one-entry unit map and its mark are (los.c) */
#define HUGE_PAYLOAD ((size_t)4096)
#define HUGE_UNITS_AT ((uint32_t)GC_CARDS)
#define HUGE_MARKS_AT ((uint32_t)GC_CARDS + 8)
/* The largest object, its header included, that a huge chunk holds: on a
   32-bit machine 0x7fff0000 bytes, 2^31 less 64 KiB, so that a pointer's
   difference within it is a ptrdiff_t (the lifting-limits roadmap's D7);
   on a 64-bit one half the address space. A request for more is refused
   (chunk_size_for, vm_try_alloc). */
#define HUGE_MOST (SIZE_MAX > UINT32_MAX ? SIZE_MAX / 2 : (size_t)0x7fff0000)
/* The most an object takes with its header, which the longest objects are
   computed from: on a 64-bit machine half of a user address space of 47
   bits, x86-64's (2^46 bytes; the lifting-limits roadmap's D5, M6), where a
   length past 2^32 - 1 takes the escape (value.h); on a 32-bit one
   HUGE_MOST. A kernel of fewer bits (a 39-bit aarch64's) refuses the
   mapping of more, and the request raises Size (vm_try_alloc). */
#define OBJ_MOST (SIZE_MAX > UINT32_MAX ? (uint64_t)1 << 46 : (uint64_t)HUGE_MOST)
/* The longest object the heap makes of elements of e bytes each, as a length
   (D5 B): what OBJ_MOST holds with the header. On a 64-bit machine
   70,368,744,177,656 bytes (LONGEST_BYTES: a string, a byte array) and
   8,796,093,022,207 elements of 8 bytes (LONGEST_WORDS: an array, a vector,
   an array of reals); on a 32-bit one 2,147,418,104 bytes and 268,427,263
   elements. The primitives check these (runtime/prims.c), and the Basis's
   maxLen and maxSize are these (rt_max_length), so that the two agree. A
   shorter request may still be refused: under --heap-limit, or a mapping the
   system will not give (Size, vm_try_alloc). */
#define LONGEST(e) ((int64_t)(((uint64_t)OBJ_MOST - sizeof(Obj)) / (e)))
#define LONGEST_BYTES LONGEST(1)
#define LONGEST_WORDS LONGEST(8)
_Static_assert(offsetof(Chunk, len64) == CHUNK_LEN64_AT, "value.h reads an escaped object's length at CHUNK_LEN64_AT");
_Static_assert(CHUNK_SIZE == OBJ_CHUNK_MASK + 1, "value.h masks an object to its chunk as chunk_of does");
_Static_assert((uint64_t)LEN_ESCAPE > CHUNK_ROOM, "an object of LEN_ESCAPE bytes is larger than a chunk holds: it has a huge chunk of its own, and the copier meets it where an object does not fit (value.h, copy.c)");
typedef char chunk_huge_header_fits[sizeof(Chunk) <= HUGE_UNITS_AT && HUGE_MARKS_AT + 1 <= HUGE_PAYLOAD ? 1 : -1];
/* A shared chunk's unit map never holds LOS_FREE as a unit's number, nor
   does a huge chunk's, of one unit */
typedef char chunk_units_fit[(CHUNK_ROOM >> GC_UNIT_SHIFT) < 0xFFFFu ? 1 : -1];
/* An object of a shared chunk is shorter than the longest length a header
   holds: an object whose length takes all of its 32 bits is only ever a
   huge chunk's, alone in it (value.h) */
typedef char chunk_shared_short[CHUNK_ROOM < UINT32_MAX ? 1 : -1];
/* the units of the large-object space's chunk c: a huge chunk's one */
static inline size_t los_units(const Chunk *c) { return c->huge ? 1 : c->capacity >> GC_UNIT_SHIFT; }
static inline Chunk *chunk_of(const void *p) { return (Chunk *)((uintptr_t)p & ~(uintptr_t)(CHUNK_SIZE - 1)); }
static inline char *chunk_payload(Chunk *c) { return (char *)c + c->payload; }
static inline size_t chunk_room(const Chunk *c) { return c->capacity; }
static inline uint8_t *chunk_cards(Chunk *c) { return (uint8_t *)c + c->cards_at; }
static inline uint8_t *chunk_dirty(Chunk *c) { return (uint8_t *)c + c->dirty_at; }
static inline uint16_t *chunk_cross(Chunk *c) { return (uint16_t *)(void *)((char *)c + c->cross_at); }
static inline uint16_t *chunk_units(Chunk *c) { return (uint16_t *)(void *)((char *)c + c->units_at); }
static inline uint8_t *chunk_marks(Chunk *c) { return (uint8_t *)c + c->marks_at; }
static inline uint64_t *chunk_bits(Chunk *c) { return (uint64_t *)(void *)((char *)c + c->bits_at); }
/* the bit of the object at offset at from c (not from its payload) */
static inline int chunk_bit(Chunk *c, size_t at) { return (int)(chunk_bits(c)[at >> 9] >> (at >> 3 & 63) & 1); }
static inline void chunk_bit_set(Chunk *c, size_t at) { chunk_bits(c)[at >> 9] |= (uint64_t)1 << (at >> 3 & 63); }

/* chunk.c: chunks from the system and back; the heap's list */
/* A chunk whose payload holds bytes, empty, its tables clear: of CHUNK_SIZE
   for bytes of at most CHUNK_ROOM / 2, else a huge one of its own, with a
   card table where fields (an object with fields: an array, a vector, a
   record), none else; chunk_try's NULL where none can be had (too large, or
   not mapped), and nothing taken */
Chunk *chunk_take(VM *vm, size_t bytes, int kind, int fields);
Chunk *chunk_try(VM *vm, size_t bytes, int kind, int fields);
size_t chunk_size_for(size_t bytes, int fields);   /* the size of the chunk an object of bytes takes; 0: none can hold it */
void chunk_give(VM *vm, Chunk *c);          /* to the pool, or back to the system */
void chunk_release(VM *vm, Chunk *c);       /* back to the system (nursery.c) */
Chunk *slot_take(VM *vm);                   /* memory for one from the heap's range, zero; NULL: there is none */
void ranges_release(VM *vm);                /* the heap's range given back, at the VM's end */
void chunk_give_later(VM *vm, Chunk *c);    /* to the pool, to go back to the system in pool_trim */
void pool_trim(VM *vm, size_t most);        /* at most that many chunks the pool holds past what it keeps given back */
void chunk_append(VM *vm, Chunk *c);        /* last in the heap's list */
void heap_chunks_release(VM *vm);           /* every chunk the VM has, at its end */
/* alloc made again the room the fast paths bump into (vm.h, AllocState):
   that of the worker's piece of the nursery, or, with none, the heap's last chunk's, as far as the
   heap's size allows */
void alloc_view(VM *vm);
void alloc_emptied(VM *vm);   /* a collection over: nothing in any worker's alloc */
/* with no nursery: the heap's last chunk is full; the next, or a run of its
   own for an object larger than a chunk; the object's place, or NULL and
   nothing changed where may_fail and the run cannot be had (vm_try_alloc) */
Obj *alloc_next(VM *vm, size_t size, int fields, int may_fail);
/* an object of size bytes placed at offset at of an old chunk: its cards'
   entries in the crossing map (inline: every object a collection copies) */
static inline void chunk_note(Chunk *c, size_t at, size_t size) {
    size_t start = c->payload + at, end = start + size;
    size_t k = (start + ((size_t)1 << GC_CARD_SHIFT) - 1) >> GC_CARD_SHIFT;
    uint16_t *cross = (uint16_t *)(void *)((char *)c + c->cross_at);
    for (; (k << GC_CARD_SHIFT) < end; k++) cross[k] = (uint16_t)(((k << GC_CARD_SHIFT) - start) >> 3);
}

/* Walking the old space, object by object, chunk by chunk in the list's order:
   for (Chunk *c = heap_first(vm); c; c = c->next)
       for (size_t at = chunk_object(vm, c, 0); at != CHUNK_END; at = chunk_object(vm, c, at + obj_size(o))) ...
   where at is from the chunk's payload: a copied chunk's objects lie side by
   side, a non-moving one's where its bits say. */
static inline Chunk *heap_first(const VM *vm) { return vm->gc.first; }
static inline size_t chunk_used(const VM *vm, const Chunk *c) {
    return c == vm->gc.last && !vm->gc.nursery ? vm->alloc.used : c->used;
}
#define CHUNK_END SIZE_MAX
size_t chunk_bits_next(Chunk *c, size_t at);   /* mark.c: the first bit at or after payload offset at, or CHUNK_END */
static inline size_t chunk_object(const VM *vm, Chunk *c, size_t at) {
    if (c->kind == CHUNK_MARK) return chunk_bits_next(c, at);
    return at < chunk_used(vm, c) ? at : CHUNK_END;
}
/* the extent of a chunk's objects, from its payload: what a copied one
   holds, a non-moving one's top */
static inline size_t chunk_extent(const VM *vm, const Chunk *c) { return c->kind == CHUNK_MARK ? c->top : chunk_used(vm, c); }

/* The nursery (nursery.c, minor.c; D2): one region of nursery_size bytes,
   cut into pieces, of which a worker's alloc is the room of one; its objects are copied into the old space by a minor
   collection, every one that is reached (promotion at the first survival).
   The old space is the heap's chunks, which a full collection copies
   (copy.c), and the large-object space (los.c), which it marks. */
void nursery_start(VM *vm, size_t bytes);   /* the nursery made, of bytes; 0: none */
int nursery_draw(VM *vm);                   /* the worker's alloc another piece; 0: none is left, and a collection is due */
size_t nursery_drawn(const VM *vm);         /* the bytes of the pieces drawn */
void nursery_emptied(VM *vm);               /* a collection over: every piece in the pool again */
void nursery_view(VM *vm);                  /* alloc the room of the worker's piece */
char *piece_at(const VM *vm, size_t k);     /* where piece k begins */
int piece_drawn(const VM *vm, size_t k);    /* whether a worker has drawn it */
/* its objects, piece by piece: with every worker stopped */
void nursery_settle(VM *vm);                /* what each piece holds in GcState.pieces, a worker's own too */
Obj *young_first(VM *vm);
Obj *young_next(VM *vm, Obj *o);
/* an image's offsets of them (chunk.c, heap_number) */
void nursery_number(VM *vm, uint64_t base);
uint64_t nursery_offset_of(const VM *vm, const void *p);
void collect_minor(VM *vm);
/* A collection that --gc-stress asks for leaves an errno, as what any asks of
   the system may, so that who fails to keep it is found (heap.c, made_room) */
static inline void gc_stressed_errno(const VM *vm) { if (vm->gc_stress) sys_set_errno(ENOMEM); }
void gc_queue_grow(VM *vm);
/* an old object whose fields a collection is to scan */
static inline void gc_queue(VM *vm, Obj *o) {
    GcState *g = &vm->gc;
    if (g->nqueue == g->queue_cap) gc_queue_grow(vm);
    g->queue[g->nqueue++] = o;
}
void gc_queue_huge(VM *vm, Obj *o);         /* ... one of the length escape (value.h): the huge queue, which a full collection's
                                               scan takes when the queue is empty, so that the queue's objects are counted by
                                               their headers alone */
/* an indirection (K_IND) is shortcut where a minor collection copies it or
   a full one marks it -- the field that pointed to it given what it holds
   -- along a chain of at most IND_HOPS of them (D18); the copier of
   --nursery 0 copies it as it is, and the low-pause collector's cycle marks
   it as it is. Where a function of the program says UPDATE and not
   BLACKHOLE (Program's reruns: lazy ML's suspensions), not one a frame
   runs, nor one whose value is a suspension or an indirection
   (ind_may_shortcut, runtime/value.h; D57, M26). */
#define IND_HOPS 16
/* the indirections and the selectors that frames run as their closures
   pinned (PAD_RUNNING), before a collection that shortcuts: where the program reruns, a lazy ML
   suspension's code may outlive its own update (copy.c). Every frame's of
   every stack (full), or those of the stacks that a minor collection takes,
   from their watermarks up. */
void gc_pin_running(VM *vm, int full);
void gc_born(VM *vm, Obj *o);               /* a large object with fields, made: scanned whole by the next minor */
/* Wadler's rule (the haskell98 roadmap's D17, C): a selector o (K_THUNK,
   contag THUNK_SELECTOR + i, runtime/value.h) whose first capture, the
   tuple, is evaluated -- a constructor of tag 0, or an indirection to one
   -- gives that tuple's field i, into *to. A tuple not yet a constructor (a
   suspension, or one a moving collection has copied already) gives
   nothing, and the selector is copied or marked as it is. Nor does an
   indirection where guard (Program's reruns): a suspension that runs may
   have written it, from inside, and write it again, and which one runs is
   not known here -- a minor collection pins those of the frames above the
   watermark alone (gc_pin_running), and a FORCE has nobody who asked. The field that points to it is given the tuple where
   the shortcut below may do that, and the selector its field from then on.
   A unit that is linked may set reruns in a program that had none
   (Runtime.link): what a selector was given before that is right, since
   until then nothing wrote an indirection twice. */
static inline int gc_select(Obj *o, Value *to, int guard) {
    if (obj_len(o) < 2) return 0;
    Value p = obj_fields(o)[1];
    if (!val_is_ptr(p)) return 0;
    Obj *t = val_ptr(p);
    if (obj_kind_first(t) == K_IND) {   /* (FORCE asks this too, beside other workers: vm_selected) */
        if (guard) return 0;
        p = obj_field(t, 0);
        if (!val_is_ptr(p)) return 0;
        t = val_ptr(p);
    }
    uint32_t i = (uint32_t)(thunk_state(obj_contag(o)) - THUNK_SELECTOR);
    if (obj_kind_first(t) != K_CON || t->contag != 0 || i >= obj_len(t)) return 0;   /* (or a suspension, which another evaluates) */
    *to = obj_fields(t)[i];
    return 1;
}
/* a full collection, or a cycle, has reached a fiber's object, or a
   suspension that names one (value.h, thunk_owned), its evaluator or the
   last that waits: the fiber's stack is to be taken (fibers.c; with the
   rest of its functions, below) */
void gc_fiber_later(VM *vm, Fiber *f);
size_t gc_fiber_walked(VM *vm, Fiber *f, void (*visit)(VM *, Value *), void (*code)(VM *, Value));
void gc_fiber_reached(VM *vm, const Obj *o);
void gc_fiber_by(VM *vm, uint16_t contag, Value name);   /* the same by its contag and its field 0 */
static inline int gc_names_fiber(const Obj *o) {
    return thunk_state(o->contag) == THUNK_BLACKHOLE || o->contag == THUNK_FIBER || o->contag & THUNK_HELD;
}
/* The shortcut of the field *v, which points to a suspension or an
   indirection (the last two kinds: each collector tests that first, one
   comparison, which is all a field of SML's, never one of them, pays):
   through at most IND_HOPS indirections (D18; where inds: --nursery 0's
   copier copies one as it is) and through selectors whose tuple is
   evaluated (D17's C) as far as their chain goes, as GHC's collector does
   (selector_chain), a cycle of them stopped by Brent's method; where young,
   through the nursery's objects alone (a minor collection). Where guard
   (Program's reruns: lazy ML's suspensions), an indirection only where it
   may be (ind_may_shortcut), and a selector only to a field that is no
   suspension or indirection, looked at through its forwarding pointer: a
   field that held the outer of an 'a susp susp must not come to hold the
   inner (M26); and a selector that a frame runs stays one, for the UPDATE
   that its code comes to. So does one that a fiber holds, whoever runs it or
   left it: C has it on the stack as a suspension while it waits for the
   scheduler's lock or for a stop (fiber.c, enters_among, vm_update_slow).
   Out of line, out of the way of the scan. */
#if defined(__GNUC__)
__attribute__((noinline, unused))
#endif
static void gc_shortcut_walk(VM *vm, Value *v, int inds, int young, int guard) {
    int hops = 0;
    uint64_t power = 1, lam = 0;
    Value tortoise = *v;
    while (val_is_ptr(*v)) {
        Obj *o = val_ptr(*v);
        if (young && !heap_is_young(vm, o)) return;
        int k = obj_kind(o);
        Value to;
        if (k == K_IND) {
            if (!inds || hops >= IND_HOPS || (guard && !ind_may_shortcut(*v))) return;
            to = obj_fields(o)[0];
            hops++;
        } else {
            if (k != K_THUNK) return;
            if (!young && gc_names_fiber(o)) gc_fiber_reached(vm, o);
            if (!thunk_is_free_selector(o->contag) || (guard && obj_pad_has(o, PAD_RUNNING)) || !gc_select(o, &to, guard)) return;
            if (guard && val_is_ptr(to)) {
                const Obj *t = val_ptr(to);
                if (obj_forwarded(t)) t = obj_forwarding(t);
                if (obj_kind(t) == K_THUNK || obj_kind(t) == K_IND) return;
            }
        }
        *v = to;
        if (*v == tortoise) return;
        if (++lam == power) { tortoise = *v; power <<= 1; lam = 0; }
    }
}
/* the card of field f of the old object o, its block's dirty byte (D6) and
   its chunk's summary. Several workers may mark one card: each writes the
   same byte, and only a collection, which no worker runs beside, clears it. */
static inline void gc_remember(Obj *o, Value *f) {
    Chunk *c = chunk_of(o);
    uintptr_t at = (uintptr_t)((char *)f - (char *)c);
    SHARED_WRITE(&chunk_cards(c)[at >> GC_CARD_SHIFT], 1);
    SHARED_WRITE(&chunk_dirty(c)[at >> GC_BLOCK_SHIFT], 1);
    SHARED_WRITE(&c->dirty_any, 1);
}
/* a chunk's cards and dirty bytes cleared, where its summary says any is
   set, and the summary: no young object is left to need one (a full
   collection's end, chunk.c) */
void chunk_cards_clear(Chunk *c);

/* los.c: the large-object space (D5): objects of los_min bytes or more, in
   runs of 4 KiB units of its chunks (a huge chunk of its own for one of more
   than half a chunk), never moved; marked by a full collection, which
   frees the runs it did not mark. One with fields made since the last
   minor collection is remembered whole, its fill having no barrier. */
#define LOS_FREE 0xFFFFu
Obj *los_alloc(VM *vm, size_t size, int fields);   /* the place of an object of size bytes (fields: it has, chunk_take) */
Obj *los_try(VM *vm, size_t size, int fields);     /* the same, NULL and nothing changed where its chunk cannot be had */
void los_mark(VM *vm, Obj *o);              /* a full collection reached it: marked, its fields to scan */
uint8_t *los_marks(const Obj *o);           /* where its mark is, for several that mark */
void los_sweep(VM *vm);                     /* after a full collection: the runs not marked freed */
void los_release(VM *vm);
/* walking the large objects: los_first gives the first, los_next the one
   after o, NULL at the end */
Obj *los_first(VM *vm);
Obj *los_next(VM *vm, Obj *o);

/* Images (runtime/image.c): the heap is written as one run of objects in
   the old space's order, then the large objects, then the nursery's, a
   pointer as the offset of its object in that run; heap_number gives each
   chunk and large object its base, heap_offset_of is a pointer's offset.
   Read back, heap_read_take gives the place for the next object of the
   run (all of them old), and heap_relocate turns offsets into pointers. */
void heap_number(VM *vm);
void heap_numbered(VM *vm);
uint64_t heap_offset_of(VM *vm, const void *p);
int heap_read_begin(VM *vm, size_t size, size_t used);
Obj *heap_read_take(VM *vm, size_t bytes, int fields);

/* copy.c: the copier: with no nursery the collector; with one, the full
   collection of the old space and the nursery */
void collect_pass(VM *vm, size_t new_size);
/* the value stack as roots, each slot that is one visited: a waiting
   frame's registers as far as they are live, a dead one that holds a
   pointer made unit (copy.c) */
void gc_stack_roots(VM *vm, void (*visit)(VM *, Value *));
/* fibers.c: the fibers (runtime/fiber.h). A full collection, and a cycle:
   none reached yet, before its first root (gc_fibers_begin); those it takes
   whatever reaches them (gc_fibers_roots); an object of one reached (gc_fiber_reached);
   and the stacks and values of those reached and not yet taken, each
   pointer visited (gc_fibers_scan: how many slots, 0 where none was left;
   nothing_young: their watermarks set at their tops; cafs: what the CAF
   tables take of a stack, where the collection keeps the globals by them),
   as often as what they reach reaches more. gc_fiber_shade is a cycle's of one stack about
   to be written or to run, gc_fiber_later of one that is only to be taken before the cycle's end,
   which of several workers is any time before that, by whoever marks: gc_fiber_walked, how many
   slots, 0 where another has it (visit: each pointer; code: the function of each frame);
   gc_fibers_each every fiber's where the objects moved,
   gc_fibers_sweep the end: those not reached freed. gc_fiber_values is one
   fiber's values that are not on its stack. */
void gc_fibers_begin(VM *vm);
void gc_fibers_roots(VM *vm, void (*visit)(VM *, Value *));
enum { CAFS_NONE = 0, CAFS_LAST, CAFS_NOW };   /* no tables; the frames' closures last (caf_late), or with the stack */
size_t gc_fibers_scan(VM *vm, void (*visit)(VM *, Value *), int nothing_young, int cafs);
void gc_fiber_shade(VM *vm, Fiber *f);
void gc_fibers_each(VM *vm, void (*visit)(VM *, Value *));
void gc_fibers_sweep(VM *vm, int full);
void gc_fiber_values(VM *vm, Fiber *f, void (*visit)(VM *, Value *));
/* one that is reached and not taken yet, in a VM that is another's or that
   holds no fiber: its values and its stack; how many slots that has */
size_t gc_fiber_take(VM *vm, Fiber *f, void (*visit)(VM *, Value *), int nothing_young, int cafs);
/* mark_many.c: one that is reached for the first time, of several that mark */
void mark_many_fiber(VM *vm, Fiber *f);
void gc_shade_root(VM *vm, Value *v);         /* cycle.c: a root of the cycle's snapshot */
/* the bytes of the slots of every stack that the last full collection found roots */
static inline size_t gc_root_bytes(const VM *vm) { return vm->seen->root_bytes + vm->shared->sched.root_slots * sizeof(Value); }
/* The stack's summary (vm.h, VM.seen; copy.c). The frames a
   walk of the whole stack decodes, in vm_frames_from's buffer: those from
   the lowest that has run since the summary was made, where it describes
   the slots below them, at most bound of them (*from: where their slots
   begin, the slots below being the summary's); else every frame (*from
   0). */
size_t gc_stack_frames(VM *vm, FrameRef **out, size_t *from, size_t bound);
/* whether the stack's summary is to describe its slots [0, rec), below the
   frame that runs, the struct and the room made: rec, or 0 where there is
   no memory or a fiber's stack is too short for one to pay; and what a
   summary holds given back, the struct as a new one */
size_t gc_stack_seen(VM *vm, size_t rec);
void gc_seen_free(StackSeen *s);
/* The summary made again by a walk that decodes the frames fr[0, nf),
   whose slots begin at from, the summary's being below (gc_stack_roots,
   minor.c's minor_stack): the slots it is to describe, [0, rec), below the
   frame that runs, their bits from from cleared (0: none -- no memory,
   or a fiber's stack too short for one to pay, which has none yet);
   each slot the walk visits given its bit (gc_stack_bit); and, once the
   walk is done, the summary's from then on (gc_stack_recorded), the
   frames that have run since none. caf_record makes the CAF tables' part
   (caf.c). */
size_t gc_stack_record(VM *vm, const FrameRef *fr, size_t nf, size_t from);
static inline void gc_stack_bit(VM *vm, const Value *v, size_t rec) {
    size_t i = (size_t)(v - vm->stack);
    if (i < rec) vm->seen->roots[i >> 6] |= (uint64_t)1 << (i & 63);
}
static inline void gc_stack_recorded(VM *vm, size_t rec) {
    vm->seen->valid = rec;
    vm->seen->low = vm_frame_id(vm);
}
void caf_record(VM *vm, const FrameRef *f, size_t n, size_t from, size_t rec);
size_t caf_aside_made(VM *vm);
/* --gc-verify (check.c): what is wrong with the summary, the frames below
   the lowest that has run decoded again, or NULL */
const char *gc_stack_check(VM *vm);
/* the bits [lo, hi) of b cleared */
static inline void gc_bits_clear(uint64_t *b, size_t lo, size_t hi) {
    if (lo >= hi) return;
    for (; lo < hi && (lo & 63); lo++) b[lo >> 6] &= ~((uint64_t)1 << (lo & 63));
    if (hi - lo >= 64) {
        size_t w = (hi - lo) >> 6;
        memset(b + (lo >> 6), 0, w * sizeof *b);
        lo += w << 6;
    }
    for (; lo < hi; lo++) b[lo >> 6] &= ~((uint64_t)1 << (lo & 63));
}

/* The old space (vm->gc.old_kind; docs/plans/garbage-collector-v2.md, M4):
   OLD_COPY, chunks that a full collection copies (copy.c), or OLD_MARK,
   chunks whose objects stay where they are placed and which a full
   collection marks (mark.c): the frame of the non-moving old spaces, whose
   own placement here bumps and reuses a chunk only when it is empty. */
Obj *old_place(VM *vm, size_t size);          /* a promoted object's place in a non-moving old space, its bit set */
Obj *mark_place(VM *vm, size_t size);         /* the frame's own placement */
void mark_full(VM *vm);                       /* the full collection of a non-moving old space, the nursery and the large objects */
size_t chunk_object_covering(Chunk *c, size_t at);   /* the object whose bytes hold payload offset at, from the bits, or CHUNK_END */
void mark_adopt(VM *vm);                      /* the heap's chunks made non-moving, their objects given their bits */

/* immix.c: the mark-region old space (--old-space immix; M4 A) */
typedef struct IxBlock { uint16_t free, live; uint8_t candidate, pad[3]; } IxBlock;   /* its free and live lines at the last count; to be evacuated */
static inline uint8_t *chunk_lines(Chunk *c) { return (uint8_t *)c + c->lines_at; }
static inline IxBlock *chunk_blocks(Chunk *c) { return (IxBlock *)(void *)((char *)c + c->blocks_at); }
Obj *immix_place(VM *vm, size_t size);
void immix_adopted(VM *vm);                   /* after mark_adopt: lines, and the blocks free */
void immix_full_begin(VM *vm);     /* before a full collection marks: the candidates, the lines cleared */
Obj *immix_marked(VM *vm, Chunk *c, Obj *o, size_t size);   /* an object the marker reached: its lines, or its copy where its block is evacuated */
void immix_sweep(VM *vm);
/* the holes, for several collectors, each of which has its own
   (collectors.c): the next block with free lines (NULL: there is none), a
   free block's first line and its end, both of them the caller's from then
   on; and the next run of free lines of a block at or after from (0: none) */
char *immix_recycled(VM *vm);
char *immix_free_block(VM *vm, char **limit);
int immix_hole(char *block, const char *from, char **cursor, char **limit);
/* an object's lines marked: its first and its last, and any between */
static inline void ix_lines_mark(Chunk *c, size_t off, size_t size) {
    uint8_t *lines = chunk_lines(c);
    size_t l = off >> IX_LINE_SHIFT, last = (off + size - 1) >> IX_LINE_SHIFT;
    lines[l] = 1;
    lines[last] = 1;
    for (l++; l < last; l++) lines[l] = 1;
}
/* immix_place's fast path, in line: a bump in the hole it fills */
static inline Obj *immix_place_fast(VM *vm, size_t size) {
    GcState *g = &vm->gc;
    char *p = g->ix_cursor;
    if (!p || size > (size_t)(g->ix_limit - p)) return immix_place(vm, size);
    g->ix_cursor = p + size;
    Chunk *c = chunk_of(p);
    size_t off = (size_t)(p - (char *)c);
    chunk_bit_set(c, off);
    ix_lines_mark(c, off, size);
    c->used += size;
    g->closed += size;
    return (Obj *)p;
}
/* segfit.c: the segregated old space (--old-space segfit; M4 B) */
typedef struct SfBlock { uint8_t cls, pad; uint16_t free, marked; } SfBlock;   /* its class (0: free, or not the space's), its free cells at the last sweep, its objects a cycle marked (cycle.c) */
static inline SfBlock *chunk_sfblocks(Chunk *c) { return (SfBlock *)(void *)((char *)c + c->blocks_at); }
Obj *segfit_place(VM *vm, size_t size);
/* for each of several collectors (collectors.c), which has a block of each class to itself: the next block, one
   given back that has free cells, and a block's first cell and how many there are of that size */
char *segfit_block(VM *vm, int k);
void segfit_block_back(VM *vm, int k, char *block);
char *segfit_cells(char *block, uint32_t size, uint32_t *cells);
Obj *segfit_bump(VM *vm, size_t size);        /* an object read from an image, in blocks of no class */
void segfit_adopted(VM *vm);
void segfit_full_begin(VM *vm);
/* after a full collection, or a cycle, whose marks are the bits by now: each block's objects are the count of
   those that it has, or, of several workers, its bits counted again */
enum { SWEEP_FULL, SWEEP_COUNTED, SWEEP_CYCLE };
void segfit_sweep(VM *vm, int counted);
/* compact.c: the mark-compact old space (--old-space compact), placed by
   mark_place and slid down by every full collection after its marking */
void compact_old(VM *vm);
/* cycle.c: the low-pause collector's incremental cycle (D7, M6). A chunk's
   marks of the cycle, a bit for every 8 bytes as its bits, are in the room
   of the line bytes, which the segregated space does not use and which
   take as many bytes (size / 64); at the cycle's end the two are swapped. */
static inline uint64_t *chunk_cmarks(Chunk *c) { return (uint64_t *)(void *)((char *)c + c->lines_at); }
/* an object placed while a cycle marks: marked (allocated black) */
static inline void cycle_black(VM *vm, Obj *o, size_t size) {
    Chunk *c = chunk_of(o);
    size_t off = (size_t)((char *)o - (char *)c);
    chunk_cmarks(c)[off >> 9] |= (uint64_t)1 << (off >> 3 & 63);
    chunk_sfblocks(c)[off >> SF_BLOCK_SHIFT].marked++;
    c->marked += size;
    if (obj_kind(o) == K_REAL || obj_kind(o) == K_BOX) vm->gc.cycle_boxes += size;
}
/* the same of a copy that one of several collectors placed in a block of its own, whose bytes it counts with the others there
   (collectors.h). The marks of a block are counted at the cycle's end (SWEEP_CYCLE) and not as they are made: the numbers of ten
   blocks share a line of the processor's cache, and blocks side by side are of several collectors. The or
   is a plain one, here and above: both are a minor collection's, in its stop, and a worker that marks beside the others with an
   atomic one (beside.c) is inside the world until it has set its last mark, so that no stop has begun before */
static inline void cycle_blackens(Chunk *c, size_t off) { chunk_cmarks(c)[off >> 9] |= (uint64_t)1 << (off >> 3 & 63); }
void cycle_hears(VM *vm);        /* before a minor collection copies: what the workers' logs hold, marked where a cycle marks */
void cycle_step(VM *vm);         /* after a minor collection: a cycle begun or ended, its pace made again */
void cycle_slice(VM *vm);        /* at a slice point, alloc's room ending before the nursery's (heap.c) */
/* beside.c, of several workers: whether a cycle has anything left to scan; and in the stop, all of that marked by whoever
   waits for its end, with the one that stopped the world */
int cycle_gray(const VM *vm);
void cycle_fibers(VM *vm);       /* the fibers that the workers have named put with what is left */
void cycle_rest(VM *vm);
/* ... and some of it by a worker beside the others, until so many bytes are marked, the work comes to `most`, nothing is
   left in the pool or a stop is asked for: the work it did; what one is to mark so for the bytes that it has allocated
   (cycle.c); and in a stop, whoever sleeps woken for it */
size_t cycle_beside(VM *vm, size_t want, size_t most);
void cycle_pays(VM *vm, size_t bytes);
void cycle_for_fibers(VM *vm);   /* the fibers hold so much that those which nothing names are to be let go: by a cycle's end or a full collection */
#define CYCLE_OWED ((size_t)16 << 20)   /* the most that a worker may owe */
void cycle_owes(VM *vm, size_t bytes, size_t most);
void cycle_wakes(VM *vm);
#ifdef RUNE_PLACES
const Obj *cycle_at(const VM *vm);   /* what one that marks is at, at AT_MARKS, for a test */
#endif
int cycle_complete(VM *vm);      /* the cycle marked to its end and finished, the nursery promoted first; 1 where one was marking */
/* minor_many.c: the part of a minor collection that several workers may do,
   in a program that has them; 0: nothing is done, and it is minor.c's. And
   the holes of the collectors forgotten (collectors.c), whose blocks are listed anew or gone */
int minor_many(VM *vm);
void collectors_forget(VM *vm);
/* mark_many.c: the marking of a full collection by several workers, from its
   roots to the fibers that nothing reaches, once its marks are clear; 0:
   nothing is done, and it is mark.c's */
int mark_many(VM *vm);
/* What a full collection keeps while it lasts: by one, the program's; by
   several, each its own (vm.h, Walker) */
static inline GcRun *walker_run(const VM *vm) { return vm->walker ? &vm->walker->run : &vm->gc_run; }
static inline GcCounts *walker_counts(const VM *vm) { return vm->walker ? &vm->walker->counts : &vm->gc_counts; }
static inline StackSeen *walker_unseen(const VM *vm) { return vm->walker ? &vm->walker->unseen : &vm->shared->sched.unseen; }
void minor_pass(VM *vm);         /* minor.c: a minor collection, logged, in a vm_gc call of its own or another's */
void gc_after_cycle(VM *vm);     /* copy.c: after a cycle's end, the heap's size and the nursery's, as after a full collection */

/* segfit_place's fast path, in line: the next cell of the class's block, where it is free */
static inline Obj *segfit_place_fast(VM *vm, size_t size) {
    GcState *g = &vm->gc;
    SfClass *cl = &g->sf[g->sf_class_of[size >> 3]];
    if (cl->block && cl->next < cl->cells) {
        char *cell = cl->first + (size_t)cl->next * cl->size;
        Chunk *c = chunk_of(cell);
        size_t off = (size_t)(cell - (char *)c);
        if (!chunk_bit(c, off)) {
            cl->next++;
            chunk_bit_set(c, off);
            c->used += size;
            g->closed += size;
            return (Obj *)cell;
        }
    }
    return segfit_place(vm, size);
}

/* check.c: --gc-verify */
void heap_verify(VM *vm, const char *when);
void snapshot_taken(VM *vm);     /* a cycle has begun: what it is to mark at least, for --gc-verify; and whether it has, as it ends (check.c) */
void snapshot_holds(VM *vm);
void snapshot_release(VM *vm);   /* let go, as a program may end while a cycle marks */
void logs_kept(VM *vm);          /* a worker's log that is full, for heap_verify, before it begins again (cycle.c, gc_shade_old) */
void logs_release(VM *vm);       /* what heap_verify saw as the last one ended, let go */

/* log.c: --gc-log, one line for a pass */
typedef struct PassMark {
    uint64_t bytes, objects, instrs, boxes, box_bytes;
    size_t used_before;
    int64_t t0, cpu0;
} PassMark;
void log_pass_begin(VM *vm, PassMark *m);
void log_pass_end(VM *vm, const PassMark *m, const char *kind, int64_t pause);

/* The roots, listed once, for the collector, the check and a heap that
   moved (heap_relocate): the value stack, and these. V takes the address of
   a value, O of a pointer to an object that is there. A minor collection
   takes the frames' closures from the stack's watermark up (OTHER_ROOTS_FROM):
   those below it have not changed since the last. */
#define OTHER_ROOTS(vm, V, O) OTHER_ROOTS_FROM(vm, V, O, 0)

/* caf.c: CAF tables (the haskell98 roadmap's D19, B): in a program with
   suspensions a full collection keeps a global only where code that may
   still run reads it, as GHC's static reference tables have it. Each
   collector: caf_begin (0: every global a root, as OTHER_ROOTS has them);
   caf_frames, with the stack's roots after it; caf_back, and caf_roots for
   OTHER_ROOTS; caf_code for each object marked whose code may run
   (caf_runs, caf_code_due); then the frames' closures (caf_late), each
   marked the frames' alone (caf_only_add), taking its function's table
   where a later reference reaches it (caf_only_take); caf_end. In a
   program of more fibers, the frames and closures of each stack that the
   collection reaches so (gc_fibers_scan), those reached by a closure taken
   last too: until neither a stack nor a closure is left. caf_func is a
   function's table by its index. */
typedef struct CafTables CafTables;
typedef struct CafAside { Value *slot; Obj **root; Value was; } CafAside;
typedef struct CafBelow { Value *stack; StackSeen *seen; size_t below; } CafBelow;   /* a stack whose closures below a slot are set aside by its summary's bits */
int caf_begin(VM *vm);
void caf_frames(VM *vm, void (*visit)(VM *, Value *), int defer, int waits);
void caf_frames_forget(VM *vm);
int caf_frames_reuse(VM *vm, FrameRef **out, size_t *n, size_t *from, size_t *below);
const char *caf_stack_check(VM *vm, const FrameRef *f, size_t n, size_t from);
void caf_back(VM *vm);
int caf_late(VM *vm, void (*visit)(VM *, Value *), void (*visit_obj)(VM *, Obj **));
int caf_late_of(VM *vm, GcRun *run, void (*visit)(VM *, Value *), void (*visit_obj)(VM *, Obj **));   /* what another collector set aside */
void caf_end_of(VM *vm, GcRun *run);
void caf_func(VM *vm, int64_t f, void (*visit)(VM *, Value *));
void caf_roots(VM *vm, void (*visit)(VM *, Value *), void (*visit_obj)(VM *, Obj **));
void caf_code(VM *vm, Obj *o, void (*visit)(VM *, Value *));
void caf_word(VM *vm, Value word, void (*visit)(VM *, Value *));   /* the same of the object's first word, which a worker has logged */
void caf_end(VM *vm);
int caf_cycle_begin(VM *vm, void (*shade)(VM *, Value *));
void caf_note(VM *vm, uint32_t g);
void caf_note_written(VM *vm);
void caf_stats(VM *vm, FILE *out);
/* what may run: a closure, or a suspension not yet evaluated */
static inline int caf_runs(const Obj *o) {
    return obj_kind(o) == K_CLOSURE || (obj_kind(o) == K_THUNK && thunk_unevaluated(SHARED_READ(&o->contag)));   /* (another worker may say meanwhile that it waits) */
}
/* a closure the frames alone hold so far in a collection: a mark of the
   collector's (value.h, PAD_CAF_ONLY), set and taken within the collection
   (caf_end takes what is left) */
static inline void caf_only_add(Obj *o) { obj_pad_add(o, PAD_CAF_ONLY); }
static inline int caf_only_has(const Obj *o) { return obj_pad_has(o, PAD_CAF_ONLY); }
static inline int caf_only_take(Obj *o) { if (!caf_only_has(o)) return 0; obj_pad_take(o, PAD_CAF_ONLY); return 1; }
/* what caf_code reads first, in the collector's loop: whether an object's
   function's table is still to be taken in this collection (a group that
   reaches no global never is) */
static inline int caf_code_due(const VM *vm, const Obj *o) {
    const CafFast *fast = &vm->gc_run.caf_fast;
    Value fv = OBJ_FIELDS(o)[0];
    if (!val_is_imm(fv)) return 0;
    int64_t fid = val_int(fv);
    if (fid <= CLOSURE_NARY(0)) fid = CLOSURE_NARY(fid);   /* a closure of more than one parameter (value.h), as caf_code */
    if (fid < 0 || (uint64_t)fid >= fast->nfuncs) return 0;
    return fast->sccepoch[fast->scc[fid]] < fast->epoch;
}
/* each instruction set's walk of a function's code from pc, and from every
   handler it installs: each global it reads, each function it calls by
   name or makes a closure of; -1 where it cannot. The room is kept from
   one walk to the next. */
int isa_caf_walk(const Program *p, CafRoom *room, uint32_t fi, uint32_t pc, void (*global)(void *, uint32_t),
                 void (*callee)(void *, uint32_t), void *ctx);

/* The stack below a frame's registers, from at up to where they begin
   (gc_stack_roots, minor.c's minor_stack): the slots below its header,
   visited; and of a header (runtime/register's: FrameRef.closure_slot,
   docs/plans/native-frames.md, M4) only the closure, visited where the
   frame reads one and else made unit. Its other words are immediates --
   the info word, the return word, a caller's base -- but for a stale one
   (FrameRef.stale_slot), made unit where it is a pointer. */
#define GC_BELOW_FRAME(vm, f, at, end, VISIT) \
    do { \
        if ((f)->closure_slot && !(f)->closure) *(f)->closure_slot = mk_unit(); \
        if ((f)->stale_slot && val_is_ptr(*(f)->stale_slot)) *(f)->stale_slot = mk_unit(); \
        size_t below_ = (f)->closure_slot ? (f)->head : (f)->base; \
        for (; (at) < below_ && (at) < (end); (at)++) VISIT((vm), &(vm)->stack[(at)]); \
        if ((f)->closure_slot && (at) == below_ && (f)->base <= (end)) { \
            if ((f)->closure) VISIT((vm), (f)->closure_slot); \
            (at) = (f)->base; \
        } \
    } while (0)

/* The roots a minor collection takes (minor.c): the stack's from its
   watermark, as OTHER_ROOTS_FROM; and of the globals only those written
   since the last minor collection, and of the constants only those made
   since. A global SETGLOBAL wrote is marked 1 in global_set, in every
   engine (the interpreters, the JIT, native code); this takes it and
   marks it 2, its value being old once the collection is over, as long as
   nothing writes it again; and a constant is never written. So a program
   of many globals -- a session of the REPL -- does not pay for all of them
   at every minor collection (docs/runtime.md, The roots). The marks are
   looked at eight at a time: 1 is the one with its low bit set. */
static inline void minor_globals(VM *vm, void (*take)(VM *, Value *)) {
    uint8_t *set = vm->shared->global_set;
    uint32_t n = vm->prog.nglobals, i = 0;
    for (; i + 8 <= n; i += 8) {
        uint64_t w;
        memcpy(&w, set + i, 8);
        if (!(w & 0x0101010101010101ull)) continue;
        for (uint32_t k = i; k < i + 8; k++)
            if (set[k] == 1) { take(vm, &vm->shared->globals[k]); set[k] = 2; }
    }
    for (; i < n; i++)
        if (set[i] == 1) { take(vm, &vm->shared->globals[i]); set[i] = 2; }
}
#define MINOR_ROOTS(vm, V, O, take_global, frame0) \
    do { \
        minor_globals((vm), (take_global)); \
        for (uint32_t i_ = (vm)->consts_minor; i_ < (vm)->prog.nconsts; i_++) V(&(vm)->prog.consts[i_]); \
        (vm)->consts_minor = (vm)->prog.nconsts; \
        if (!isa_frame_header) { /* (runtime/register's closures are in the stack: native-frames.md, M4) */ \
          FrameRef *f_; size_t n_ = vm_frames_from((vm), (frame0), &f_); \
          for (size_t i_ = 0; i_ < n_; i_++) \
              if (f_[i_].closure_root && *f_[i_].closure_root) O(f_[i_].closure_root); } \
        for (int i_ = 0; i_ < NUM_BUILTIN_EXNS; i_++) { \
            if ((vm)->shared->builtin_exns[i_]) O(&(vm)->shared->builtin_exns[i_]); \
            if ((vm)->builtin_packets[i_]) O(&(vm)->builtin_packets[i_]); } \
        for (int i_ = 0; i_ < REAL_BOXES; i_++) \
            if ((vm)->shared->real_boxes[i_]) O(&(vm)->shared->real_boxes[i_]); \
        if ((vm)->interrupt_exn) O(&(vm)->interrupt_exn); \
        for (int i_ = 0; i_ < 2; i_++) \
            if ((vm)->limit_exn[i_]) O(&(vm)->limit_exn[i_]); \
        if ((vm)->loop_exn) O(&(vm)->loop_exn); \
        for (size_t i_ = 0; i_ < (vm)->shared->nhandles; i_++) V(&(vm)->shared->handles[i_]); \
        FOR_WORKERS((vm), w_) for (int i_ = 0; i_ < VM_RETS; i_++) V(&w_->rets[i_]); \
    } while (0)
#define OTHER_ROOTS_FROM(vm, V, O, frame0) \
    do { \
        for (uint32_t g_ = 0; g_ < (vm)->prog.nglobals; g_++) V(&(vm)->shared->globals[g_]); \
        OTHER_ROOTS_BUT_GLOBALS(vm, V, O, frame0); \
    } while (0)
/* the roots but the globals: a full collection that keeps a global only
   where live code reaches it (caf.c, caf_roots) */
#define OTHER_ROOTS_BUT_GLOBALS(vm, V, O, frame0) \
    do { \
        for (uint32_t i_ = 0; i_ < (vm)->prog.nconsts; i_++) V(&(vm)->prog.consts[i_]); \
        if (!isa_frame_header) { /* (runtime/register's closures are in the stack: native-frames.md, M4) */ \
          FrameRef *f_; size_t n_ = vm_frames_from((vm), (frame0), &f_); \
          for (size_t i_ = 0; i_ < n_; i_++) \
              if (f_[i_].closure_root && *f_[i_].closure_root) O(f_[i_].closure_root); } \
        for (int i_ = 0; i_ < NUM_BUILTIN_EXNS; i_++) { \
            if ((vm)->shared->builtin_exns[i_]) O(&(vm)->shared->builtin_exns[i_]); \
            if ((vm)->builtin_packets[i_]) O(&(vm)->builtin_packets[i_]); } \
        for (int i_ = 0; i_ < REAL_BOXES; i_++) \
            if ((vm)->shared->real_boxes[i_]) O(&(vm)->shared->real_boxes[i_]); \
        if ((vm)->interrupt_exn) O(&(vm)->interrupt_exn); \
        for (int i_ = 0; i_ < 2; i_++) \
            if ((vm)->limit_exn[i_]) O(&(vm)->limit_exn[i_]); \
        if ((vm)->loop_exn) O(&(vm)->loop_exn); \
        for (size_t i_ = 0; i_ < (vm)->shared->nhandles; i_++) V(&(vm)->shared->handles[i_]); \
        FOR_WORKERS((vm), w_) for (int i_ = 0; i_ < VM_RETS; i_++) V(&w_->rets[i_]); \
    } while (0)

#endif

/* What the collectors of one collection have, where several workers do it
   (docs/runtime.md, Workers): of the nursery alone (minor_many.c), or of the
   whole heap (mark_many.c). Who stops the world begins it, alone, and lets in
   workers that wait for the stop's end once it is worth their waking
   (collectors_invite); each is a collector then, until nothing is left. What
   none of them copies or marks twice, gives away twice or leaves behind is
   gc/together.h's. Here is how an object is copied while others copy too, and
   collectors.c has what is seldom done.

   What each has of its own is a Collector: the VM that a stack is walked in,
   the objects it has still to scan, its counts, and where it places its copies
   in the old space: a hole and an overflow block (immix.c), or a block of each
   size class (segfit.c), whose bits and lines it alone writes, since no
   object lies in two blocks. Blocks, chunks and large objects are had from
   the space under the heap's lock. An object that has been copied stays as
   it is but for its first word (together.h), so that anybody may look at one
   that another has copied.

   WHO READS A COPY. The copy of an object is written by its collector alone, until
   it has scanned it. Another reads it, and so needs what was written before
   the word, the field or the bit by which it came to it, in four places:
     1. behind the word in the object's header: kind_beyond, of what a suspension of lazy ML gives;
     2. behind a field of an old object, or of a copy, that another has promoted
        already: selected (through an indirection in the old space, or a
        tuple there) and kind_beyond;
     3. behind the bit of an object that begins in a dirty card (minor_many.c's card_next, card_covers);
     4. behind a gift.
   Each of them is a load with acquire of what is stored with release. */
#ifndef RUNE_GC_COLLECTORS_H
#define RUNE_GC_COLLECTORS_H
#include "gc/gc.h"
#include "fiber.h"
#include "world.h"
#include "scheduler.h"
#include "sys/sys.h"
#include <setjmp.h>
#include <string.h>

typedef struct Collector Collector;
typedef struct Collectors Collectors;
#if RUNE_WORKERS && !defined(RUNE_CENSUS)
#define COLLECT_MANY 1
int collector_awaits(void *collector, unsigned looks);
#define TOGETHER_PAUSE collector_awaits
#ifdef RUNE_PLACES
void collector_steps(void *collector);
#define TOGETHER_STEP collector_steps
#endif
#include "gc/together.h"
_Static_assert(FORWARD_KIND == K_FORWARD && K_THUNK > K_FORWARD && K_IND > K_FORWARD, "a forwarding is a kind of its own, and no suspension's");
_Static_assert(sizeof(Obj) == sizeof(uint64_t) && offsetof(Obj, kind) == 0, "an object's header is one word, whose low byte is its kind");
_Static_assert(TOGETHER_MOST >= WORKERS_MOST, "a number for every worker");

/* A piece of the roots of a minor collection: the fibers [from, to) of a list, the dirty blocks
   [from, to) of a chunk, or the fields [from, to) of a large object made since
   the last minor collection */
enum { PIECE_FIBERS, PIECE_CARDS, PIECE_BORN };
typedef struct RootPiece {
    int kind;
    void *of;
    uint64_t from, to;
} RootPiece;

/* Room that copies are placed in, one after another: [cursor, limit), of
   which the chunk does not count yet what is from `from` to the cursor */
typedef struct Hole { char *cursor, *limit, *from; } Hole;

/* A block of one size class of the segregated space (segfit.c), in whose free
   cells copies are placed: the next cell to look at, and the bytes placed that
   the chunk does not count yet. A cell is free where its bit is clear */
typedef struct Cells {
    char *block, *first;
    uint32_t next, cells, size;
    size_t bytes;
} Cells;
_Static_assert(SF_CLASSES <= 64, "a bit for each class (Collector.classes)");

/* What is still to scan is mostly an object. In a collection of the whole heap
   it may be the stack of a fiber, or a part of a long object, which the low
   bits of the word say */
#define ENTRY_FIBER 1
#define ENTRY_PART 2
#define ENTRY_BITS 7
typedef struct Part { Obj *of; uint64_t from, to; } Part;   /* its fields [from, to) */
#define PARTS_EACH 256

/* what a collector marked in a chunk and the chunk does not count yet */
typedef struct Tally { Chunk *of; size_t bytes; } Tally;
#define TALLIES 64

/* What a collector reads or writes for each object lies this far from anything
   that another does: two lines, which a processor may fetch together. Where
   they shared one, two collectors did in the time of one. */
#define APART 128
struct Collector {
    /* A copy goes into the hole where that has room; else one of more than a
       line into the overflow block, and any other into the next hole. Both are
       kept from one collection to the next (collectors_forget) */
    Hole hole, over;
    char *block;             /* the hole's */
    Cells *cells;            /* in the segregated space, a block of each class (SF_CLASSES of them); NULL in the other */
    uint64_t classes;        /* those of which it has one, by a bit each */
    size_t los_min;
    int black;               /* a cycle marks, and what is copied has its mark too (cycle.c) */
    int alone;               /* no other has been let in: nobody else copies, or has anything to give */
    int number;              /* 0: who stopped the world */
    size_t invite_at;        /* so many bytes done: others are asked for (of who stopped the world; SIZE_MAX: no more) */
    Obj **queue;             /* what it has still to scan: [oldest, nqueue), of which it takes the last and gives away the oldest */
    size_t nqueue, oldest, queue_cap;
    size_t closed, old_boxes;    /* what GcState counts by these names */
    size_t copied;           /* the bytes that it copied, in a collection of the whole heap */
    size_t evacuated;        /* ... and of them those that were old */
    GcCounts counts;
    uint64_t lost;           /* the objects that it copied or marked after another had, and the gifts that it made: --stats */
    uint64_t given;
    struct Collectors *all;
    uint64_t joined;         /* the last collection that it was let in to and joined (Collectors.collection) */
    VM *walks;               /* the VM that it walks the fibers' stacks in, which is no worker's: who runs a fiber is asked of theirs (world_running) */
    Part **parts;            /* its parts of long objects, PARTS_EACH in each block: nparts of them are in use, until the collection is over */
    size_t nparts, part_blocks;
    jmp_buf out;             /* of one that was let in: where it leaves, should it fail (collector_fails) */
    Walker walker;           /* (vm.h; of a collection of the whole heap) */
    Tally tallies[TALLIES];  /* by the chunk's number */
#ifdef RUNE_PLACES
    const Obj *at;           /* the object that it is at, at AT_COPIED and AT_MARKS, for a test */
#endif
    char apart[APART];
    Gift gift;
};
/* What --stats says of them, of each kind of collection */
typedef struct SharedCounts {
    uint64_t collections, asked, together;   /* the collections; those for which others were asked; and those in which any joined */
    uint64_t joined, late;   /* those who joined, in all; and those who came when all was done */
    uint64_t asleep, woken;  /* the workers that slept for want of work when others were asked for, in all; and those that were woken for it */
    uint64_t bytes, theirs;  /* what those copied, or marked too, in which any joined, and what of it who joined did */
    uint64_t gifts, lost;
    int64_t came_ns, latest_ns;  /* from the asking until the first had joined, in all and at most */
} SharedCounts;
enum { SAID_MINOR, SAID_FULL, SAID_KINDS };
struct Collectors {
    Together between;
    Collector *of[TOGETHER_MOST];   /* by number; made when so many are wanted */
    int most;                /* --gc-workers: as many at most */
    size_t from;             /* --gc-share: a collection that copies, or marks, so many bytes is worth the others' waking */
    int always;              /* they are asked in any case, and awaited: a test's */
    size_t likely;           /* the bytes that this collection is likely to do */
    int kind;                /* the collection's (SAID_), */
    uint64_t collection;     /* and which one it is: they are counted */
    int mode;                /* mark_many.c's: what is done with an object; written before a round begins */
    const Fiber *runs;       /* the fiber of who stopped the world, whose stack is not among the pieces */
    RootPiece *pieces;
    size_t npieces, pieces_cap;
    int came;                /* those who joined, each once: atomic */
    int64_t asked_at;        /* when the others were asked for, and when the first came: atomic */
    int64_t came_at;
    SharedCounts said[SAID_KINDS];
    int failed;              /* one cannot go on, and all are to leave: atomic; and then what who stopped the world is to say of it */
    int said_why;            /* (atomic: the next two are written) */
    int why;
    char what[200];
};

/* ---- collectors.c ---- */
/* A collection begun, of a kind, that is likely to copy or mark so many bytes:
   how many collectors it may have (0: none), of whom the first has nothing to
   scan yet and nothing counted */
int collectors_begin(VM *vm, int kind, size_t likely);
/* and over: the others gone, and what each has counted added to what the heap and --stats have */
void collectors_end(VM *vm, int most);
/* The others asked for, each to call helps with its number, by the first, once
   it has done so much: those who wait for the stop's end, from --gc-share on;
   and from WAKES_FROM times as much on those who sleep, too, for whom the
   first stays alone until then where no other could come */
#define WAKES_FROM 8
void collectors_invite(VM *vm, Collector *c, void (*helps)(VM *, int), size_t done);
int collector_joins(Collector *c);   /* one that was let in takes part from here on: 0, nothing is left */
void collector_gives(Collector *c);
void walks_begin(Collector *c, const VM *vm);
void walks_end(Collector *c, VM *vm);
Hole *hole_next(VM *vm, Collector *c, size_t size);
void cells_next(VM *vm, Collector *c, int k);
/* whether several collect this old space at all: the two that programs are given (--gc) */
static inline int collects_many(const VM *vm) { return vm->gc.old_kind == OLD_IMMIX || vm->gc.old_kind == OLD_SEGFIT; }
void queue_grows(VM *vm, Collector *c);

#ifdef RUNE_PLACES
#define AT_OBJECT(vm, c, place, o) do { (c)->at = (o); AT((vm), (place)); } while (0)
#else
#define AT_OBJECT(vm, c, place, o) ((void)0)
#endif
static inline ForwardHeader *header(Obj *o) { return (ForwardHeader *)(void *)o; }
static inline Obj header_of(uint64_t word) {
    Obj h;
    memcpy(&h, &word, sizeof h);
    return h;
}
static inline size_t hole_room(const Hole *h) { return (size_t)(h->limit - h->cursor); }
static inline void queued(VM *vm, Collector *c, Obj *o) {
    if (c->nqueue == c->queue_cap) queue_grows(vm, c);
    c->queue[c->nqueue++] = o;
}
/* between two objects, or two parts of a long one, and so many bytes done: whether anybody is wanted, or wants anything */
static inline void looks(VM *vm, Collector *c, size_t done, void (*helps)(VM *, int)) {
    if (done >= c->invite_at) collectors_invite(vm, c, helps, done);
    if (!c->alone && together_wants(&c->all->between, &c->gift)) collector_gives(c);
}

/* ---- an object copied ---- */

/* why it is: out of the nursery, in a minor collection or in one of the whole
   heap, which marks it too; or, in that, out of a block of the old space that is to be empty (immix.c) */
enum { COPY_MINOR, COPY_YOUNG, COPY_OLD };
/* the header that a copy of an object of size bytes has: the object's own */
static inline Obj header_kept(const VM *vm, Obj h, size_t size) {
#ifdef RUNE_GC_BITS
    int age = obj_gc_bits(&h) & OBJ_GC_AGE;
    if (age != OBJ_GC_AGE) age += OBJ_GC_AGE_ONE;
    obj_set_gc_bits(&h, age | ((size & 8) ? OBJ_GC_REMEMBERED : 0) | ((vm->shared->gc_count & 1) ? OBJ_GC_PINNED : 0));
#else
    (void)vm; (void)size;
#endif
    return h;
}
static inline void counted(Collector *c, const Obj *h, size_t size, int why) {
    c->counts.objects++;
    if (why == COPY_MINOR) c->counts.promoted += size;
    else c->copied += size;
    if (why == COPY_OLD) c->evacuated += size;
    if (obj_kind(h) == K_REAL || obj_kind(h) == K_BOX) c->old_boxes += size;
}
/* A large object made in the nursery (by compiled code, which knows no
   large-object space): under the lock its place is asked for with, where it is
   looked at again, so that nobody copies it for nothing */
Obj *promote_large(VM *vm, Collector *c, Obj *o, size_t size, int why);
static inline void fields_copied(Obj *n, Obj *o, size_t size) {
    switch (size) {
    case OBJ_SIZE_FIELDS(1): memcpy(OBJ_BYTES(n), OBJ_BYTES(o), OBJ_SIZE_FIELDS(1) - sizeof(Obj)); break;
    case OBJ_SIZE_FIELDS(2): memcpy(OBJ_BYTES(n), OBJ_BYTES(o), OBJ_SIZE_FIELDS(2) - sizeof(Obj)); break;
    case OBJ_SIZE_FIELDS(3): memcpy(OBJ_BYTES(n), OBJ_BYTES(o), OBJ_SIZE_FIELDS(3) - sizeof(Obj)); break;
    case OBJ_SIZE_FIELDS(4): memcpy(OBJ_BYTES(n), OBJ_BYTES(o), OBJ_SIZE_FIELDS(4) - sizeof(Obj)); break;
    case OBJ_SIZE_FIELDS(5): memcpy(OBJ_BYTES(n), OBJ_BYTES(o), OBJ_SIZE_FIELDS(5) - sizeof(Obj)); break;
    case OBJ_SIZE_FIELDS(6): memcpy(OBJ_BYTES(n), OBJ_BYTES(o), OBJ_SIZE_FIELDS(6) - sizeof(Obj)); break;
    default: memcpy(OBJ_BYTES(n), OBJ_BYTES(o), size - sizeof(Obj)); break;
    }
}
/* an object's lines, as ix_lines_mark has them, which others mark too */
static inline void lines_marked(Chunk *k, size_t off, size_t size) {
    uint8_t *lines = chunk_lines(k);
    size_t l = off >> IX_LINE_SHIFT, last = (off + size - 1) >> IX_LINE_SHIFT;
    __atomic_store_n(&lines[l], 1, __ATOMIC_RELAXED);
    __atomic_store_n(&lines[last], 1, __ATOMIC_RELAXED);
    for (l++; l < last; l++) __atomic_store_n(&lines[l], 1, __ATOMIC_RELAXED);
}
/* the next free cell of a class, which is taken: nobody else places in the block */
static inline char *cell_free(VM *vm, Collector *c, Cells *of, int class) {
    for (;;) {
        while (of->next < of->cells) {
            char *cell = of->first + (size_t)of->next++ * of->size;
            Chunk *k = chunk_of(cell);
            if (!chunk_bit(k, (size_t)(cell - (char *)k))) return cell;
        }
        cells_next(vm, c, class);
    }
}
/* o, whose header was `was` and is no forwarding: where its copy is. The copy
   is whole before the object says where it is; if another collector's is
   there by then, this one never was, and its room is the next one's */
static inline Obj *copied(VM *vm, Collector *c, Obj *o, uint64_t was, int why) {
    const Obj h = header_of(was);
    size_t size = obj_size(&h);
    if (why != COPY_OLD && size >= c->los_min) return promote_large(vm, c, o, size, why);
    Hole *in = NULL;
    Cells *cell = NULL;
    char *p;
    if (c->cells) {
        const int class = vm->gc.sf_class_of[size >> 3];
        cell = &c->cells[class];
        p = cell_free(vm, c, cell, class);
    } else {
        in = size <= hole_room(&c->hole) ? &c->hole : hole_next(vm, c, size);
        p = in->cursor;
        in->cursor = p + size;
    }
    Obj *n = (Obj *)(void *)p;
    Chunk *k = chunk_of(p);
    size_t off = (size_t)(p - (char *)k);
    uint64_t *word = &chunk_bits(k)[off >> 9], bit = (uint64_t)1 << (off >> 3 & 63);
#ifdef RUNE_PLACES
    if (why != COPY_MINOR && begins_read(word) >= bit) vm_fatal(vm, "a copy is placed before what has its mark: the block was not free (forward_marked)");
#endif
    *n = why == COPY_OLD ? h : header_kept(vm, h, size);
    fields_copied(n, o, size);
    AT_OBJECT(vm, c, AT_COPIED, o);
    if (c->alone) { begins_mark(word, bit); forward_tell(header(o), n); }
    else if (!(why == COPY_MINOR ? forward_swap(header(o), &was, n) : forward_marked(header(o), &was, n, word, bit))) {
        if (cell) cell->next--; else in->cursor = p;
        c->lost++;
        return forward_to(was);
    }
    if (cell) {
        cell->bytes += size;
        if (c->black) cycle_blackens(k, off);
    } else ix_lines_mark(k, off, size);
    if (why == COPY_MINOR && !c->alone) begins_mark(word, bit);   /* (by which who scans a card of the block finds it from here on) */
    counted(c, &h, size, why);
    if (obj_has_fields(&h)) queued(vm, c, n);
    return n;
}

/* ---- the shortcuts ----
   Those of gc_shortcut_walk (gc.h, with what guards them), of a value, whose
   objects' headers others change meanwhile, and past fields that others
   store into; in a minor collection (young) through the nursery's objects alone. Which of them are found
   depends on who comes first: a tuple that has been copied gives a selector
   nothing. */
static inline int kind_beyond(Value w) {
    uint64_t h = forward_read(header(val_ptr(w)));
    if (forward_is(h)) h = forward_read(header(forward_to(h)));
    const Obj o = header_of(h);
    return obj_kind(&o);
}
static inline int may_shortcut(Obj *o, const Obj *h) {
    if (obj_pad_has(h, PAD_RUNNING)) return 0;
    Value w = SLOT_READ(&obj_fields(o)[0]);
    if (!val_is_ptr(w)) return 1;
    int k = kind_beyond(w);
    return k != K_THUNK && k != K_IND;
}
/* gc_select of gc.h, an indirection where guard with it */
static inline int selected(Obj *o, const Obj *h, Value *to, int guard) {
    if (obj_len(h) < 2) return 0;
    Value p = SLOT_READ(&obj_fields(o)[1]);
    if (!val_is_ptr(p)) return 0;
    Obj *t = val_ptr(p);
    Obj of = header_of(forward_read(header(t)));
    if (obj_kind(&of) == K_IND) {
        if (guard) return 0;
        p = SLOT_READ(&obj_fields(t)[0]);
        if (!val_is_ptr(p)) return 0;
        t = val_ptr(p);
        of = header_of(forward_read(header(t)));
    }
    uint32_t i = (uint32_t)((obj_contag(h) & 255) - THUNK_SELECTOR);
    if (obj_kind(&of) != K_CON || obj_contag(&of) != 0 || i >= obj_len(&of)) return 0;
    *to = SLOT_READ(&obj_fields(t)[i]);
    return 1;
}
__attribute__((always_inline))
static inline Value shortcut_of(VM *vm, Value v, int guard, int young) {
    int hops = 0;
    uint64_t power = 1, lam = 0;
    Value tortoise = v;
    while (val_is_ptr(v)) {
        Obj *o = val_ptr(v);
        if (young && !heap_is_young(vm, o)) return v;
        const Obj h = header_of(forward_read(header(o)));
        Value to;
        if (obj_kind(&h) == K_IND) {
            if (hops >= IND_HOPS || (guard && !may_shortcut(o, &h))) return v;
            to = SLOT_READ(&obj_fields(o)[0]);
            hops++;
        } else {
            if (obj_kind(&h) != K_THUNK) return v;
            if (!young && gc_names_fiber(&h)) gc_fiber_by(vm, h.contag, obj_field(o, 0));
            if (!thunk_is_free_selector(obj_contag(&h)) || !selected(o, &h, &to, guard)) return v;   /* (one that a frame runs is held: several workers) */
            if (guard && val_is_ptr(to)) {
                int k = kind_beyond(to);
                if (k == K_THUNK || k == K_IND) return v;
            }
        }
        v = to;
        if (v == tortoise) return v;
        if (++lam == power) { tortoise = v; power <<= 1; lam = 0; }
    }
    return v;
}
#endif
#endif

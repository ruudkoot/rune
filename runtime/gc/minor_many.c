/* The minor collection of a program with several workers
   (docs/runtime.md, Workers; the concurrent-runtime roadmap's M17, D39). Who
   stops the world begins it, alone, and lets in workers that wait for the
   stop's end once it is worth their waking (invites): each of them is a
   collector then, as the one that began, until nothing is left. What none of
   them copies twice, gives away twice or leaves behind is gc/together.h's;
   the walks over stacks, cards and objects are gc/minor_body.h's, as one
   collector's are (minor.c), and here is how an object is promoted while
   others promote too.

   What each has of its own is a Collector: the VM that a stack is walked in,
   the objects it has still to scan, its counts, and a hole and an overflow
   block of the old space (immix.c), whose bits and lines it alone writes, since no
   object lies in two blocks. Blocks, chunks and large objects are had from
   the space under the heap's lock. The nursery's objects stay as they are but
   for their first word (together.h), so that anybody may look at one that
   another has copied.

   WHO READS A COPY. The copy of an object is written by its collector alone, until
   it has scanned it. Another reads it, and so needs what was written before
   the word, the field or the bit by which it came to it, in four places:
     1. behind the word in the object's header: kind_beyond, of what a suspension of lazy ML gives;
     2. behind a field of an old object, or of a copy, that another has promoted
        already: selected (through an indirection in the old space, or a
        tuple there) and kind_beyond;
     3. behind the bit of an object that begins in a dirty card (card_next, card_covers);
     4. behind a gift.
   Each of them is a load with acquire of what is stored with release.

   Only the mark-region old space (OLD_IMMIX), which is the default, is
   collected so: the others have one place where the next object goes, and
   with them, as with one worker, minor.c is the whole collection. What stays
   with who stopped the world: the pins of lazy ML's indirections, the notes
   of the globals that are CAFs, the stack it was running, the globals,
   constants and handles; and before and after, the check, the log, and the
   nursery emptied. */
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
static int awaits(void *collector, unsigned looks);
#define TOGETHER_PAUSE awaits
#ifdef RUNE_PLACES
static void steps(void *collector);
#define TOGETHER_STEP steps
#endif
#include "gc/together.h"
_Static_assert(FORWARD_KIND == K_FORWARD && K_THUNK > K_FORWARD && K_IND > K_FORWARD, "a forwarding is a kind of its own, and no suspension's");
_Static_assert(sizeof(Obj) == sizeof(uint64_t) && offsetof(Obj, kind) == 0, "an object's header is one word, whose low byte is its kind");
_Static_assert(TOGETHER_MOST >= WORKERS_MOST, "a number for every worker");

/* A piece of the roots: the fibers [from, to) of a list, the dirty blocks
   [from, to) of a chunk, or the fields [from, to) of a large object made since
   the last minor collection */
enum { PIECE_FIBERS, PIECE_CARDS, PIECE_BORN };
typedef struct RootPiece {
    int kind;
    void *of;
    uint64_t from, to;
} RootPiece;
#define FIBERS_EACH 16                              /* at most: of few, one (each may be all that there is to a collection) */
#define BLOCKS_EACH (CHUNK_SIZE >> GC_BLOCK_SHIFT)   /* a chunk's; of a huge one as many bytes */
#define FIELDS_EACH 4096

/* Room that copies are placed in, one after another: [cursor, limit), of
   which the chunk does not count yet what is from `from` to the cursor */
typedef struct Hole { char *cursor, *limit, *from; } Hole;

/* What a collector reads or writes for each object lies this far from anything
   that another does: two lines, which a processor may fetch together. Where
   they shared one, two collectors did in the time of one. */
#define APART 128
struct Collector {
    /* A copy goes into the hole where that has room; else one of more than a
       line into the overflow block, and any other into the next hole. Both are
       kept from one collection to the next (minor_many_forget) */
    Hole hole, over;
    char *block;             /* the hole's */
    size_t los_min;
    int alone;               /* no other has been let in: nobody else copies, or has anything to give */
    int number;              /* 0: who stopped the world */
    size_t invite_at;        /* alone, and so many bytes copied: the others are asked for */
    Obj **queue;             /* what it has still to scan: [oldest, nqueue), of which it takes the last and gives away the oldest */
    size_t nqueue, oldest, queue_cap;
    size_t closed, old_boxes;    /* what GcState counts by these names */
    GcCounts counts;
    uint64_t lost;           /* the objects that it copied after another had, and the gifts that it made: --stats */
    uint64_t given;
    struct Collectors *all;
    VM *walks;               /* the VM that it walks the fibers' stacks in, which is no worker's: who runs a fiber is asked of theirs (world_running) */
    jmp_buf out;             /* of one that was let in: where it leaves, should it fail (collector_fails) */
    char apart[APART];
    Gift gift;
};
typedef struct CollectorRoom { char before[APART]; Collector c; char between[APART]; VM walks; char after[APART]; } CollectorRoom;
/* What --stats says of them */
typedef struct SharedCounts {
    uint64_t collections, asked, together;   /* minor collections; those for which others were asked; and those in which any joined */
    uint64_t joined, late;   /* those who joined, in all; and those who came when all was done */
    uint64_t asleep;         /* the workers that slept for want of work when others were asked for, in all */
    uint64_t bytes, promoted;    /* what those copied in which any joined, and what of it who joined did */
    uint64_t gifts, lost;
    int64_t came_ns, latest_ns;  /* from the asking until the first had joined, in all and at most */
} SharedCounts;
struct Collectors {
    Together between;
    Collector *of[TOGETHER_MOST];   /* by number; made when so many are wanted */
    int most;                /* --gc-workers: as many at most */
    size_t from;             /* --gc-share: a collection that copies so many bytes is worth the others' waking */
    int always;              /* they are asked in any case, and awaited: a test's */
    const Fiber *runs;       /* the fiber of who stopped the world, whose stack is not among the pieces */
    RootPiece *pieces;
    size_t npieces, pieces_cap;
    int64_t asked_at;        /* when the others were asked for, and when the first came: atomic */
    int64_t came_at;
    SharedCounts said;
    int failed;              /* one cannot go on, and all are to leave: atomic; and then what who stopped the world is to say of it */
    int said_why;            /* (atomic: the next two are written) */
    int why;
    char what[200];
};

static inline ForwardHeader *header(Obj *o) { return (ForwardHeader *)(void *)o; }
static inline Obj header_of(uint64_t word) {
    Obj h;
    memcpy(&h, &word, sizeof h);
    return h;
}

/* ---- a wait of one for the others, and one that cannot go on ---- */

/* One that was let in cannot end the program, which is another's to stop, in
   the middle of a collection: it leaves word and its part of the collection,
   and who stopped the world, which finds that as it waits for the end, says
   so for it (vm_no_memory, vm_limit, vm_fatal). That one goes on with its
   own VM: the program ends in it, once the others have left (world_ends). */
VM *collector_fails(VM *vm, int why, const char *what) {
    World *w = vm->shared->world;
    Collectors *all = w->collectors;
    if (vm->own->heap_held) world_heap_give(vm);
    if (vm->own->collects == COLLECTS_FIRST) return w->stopper;
    if (!__atomic_exchange_n(&all->failed, 1, __ATOMIC_ACQ_REL)) {
        all->why = why;
        snprintf(all->what, sizeof all->what, "%s", what ? what : "");
        __atomic_store_n(&all->said_why, 1, __ATOMIC_RELEASE);
    }
    longjmp(vm->collector->out, 1);
}
void collectors_leave(Collectors *all) { __atomic_store_n(&all->failed, 1, __ATOMIC_RELEASE); }
#ifdef RUNE_PLACES
static void steps(void *collector) { AT(((Collector *)collector)->walks, AT_STEPS); }
#endif
static int awaits(void *collector, unsigned looks) {
    const Collector *c = collector;
    Collectors *all = c->all;
    if (looks % 64 != 63) return 0;
    sys_thread_rests();
    if (!__atomic_load_n(&all->failed, __ATOMIC_ACQUIRE)) return 0;
    if (c->number) return 1;
    while (!__atomic_load_n(&all->said_why, __ATOMIC_ACQUIRE)) sys_thread_rests();
    VM *vm = c->walks;
    if (all->why == FAILS_LIMIT) vm_limit(vm, all->what);
    if (all->why == FAILS_FATAL) vm_fatal(vm, "%s", all->what);
    vm_no_memory(vm, all->what[0] ? all->what : NULL);
}

/* ---- the old space ---- */

/* what was placed in h counted by its chunk, in which others may place too */
static void hole_counted(Collector *c, Hole *h) {
    if (h->cursor == h->from) return;
    size_t n = (size_t)(h->cursor - h->from);
    __atomic_fetch_add(&chunk_of(h->from)->used, n, __ATOMIC_RELAXED);
    c->closed += n;
    h->from = h->cursor;
}
static inline size_t hole_room(const Hole *h) { return (size_t)(h->limit - h->cursor); }
/* one that takes size bytes, where the hole does not */
__attribute__((noinline))
static Hole *hole_next(VM *vm, Collector *c, size_t size) {
    Hole *h = size > IX_LINE ? &c->over : &c->hole;
    if (h == &c->over) {
        if (size <= hole_room(h)) return h;
        hole_counted(c, h);
        world_heap_take(vm);
        h->cursor = h->from = immix_free_block(vm, &h->limit);
        world_heap_give(vm);
        return h;
    }
    do {
        hole_counted(c, h);
        if (!c->block || !immix_hole(c->block, h->limit, &h->cursor, &h->limit)) {
            world_heap_take(vm);
            do c->block = immix_recycled(vm); while (c->block && !immix_hole(c->block, c->block, &h->cursor, &h->limit));
            if (!c->block) {
                h->cursor = immix_free_block(vm, &h->limit);
                c->block = (char *)((uintptr_t)h->cursor & ~(((uintptr_t)1 << IX_BLOCK_SHIFT) - 1));
            }
            world_heap_give(vm);
        }
        h->from = h->cursor;
    } while (size > hole_room(h));
    return h;
}
/* The object at p is whole, and is no other's: its lines, and its bit, by
   which who scans a card of the block finds it from here on */
static inline void placed(const char *p, size_t size) {
    Chunk *k = chunk_of(p);
    size_t off = (size_t)(p - (char *)k);
    ix_lines_mark(k, off, size);
    begins_mark(&chunk_bits(k)[off >> 9], (uint64_t)1 << (off >> 3 & 63));
}
static size_t card_next(Chunk *c, size_t at) {
    size_t off = c->payload + at, end = c->payload + c->top;
    if (off >= end) return CHUNK_END;
    const uint64_t *bits = chunk_bits(c);
    size_t w = off >> 9, last = (end - 1) >> 9;
    uint64_t word = begins_read(&bits[w]) & (~(uint64_t)0 << (off >> 3 & 63));
    while (!word) {
        if (++w > last) return CHUNK_END;
        word = begins_read(&bits[w]);
    }
    size_t found = ((w << 6) + (size_t)__builtin_ctzll(word)) << 3;
    return found < end ? found - c->payload : CHUNK_END;
}
static size_t card_covers(Chunk *c, size_t at) {
    size_t off = c->payload + at;
    const uint64_t *bits = chunk_bits(c);
    size_t w = off >> 9, lowest = c->payload >> 9;
    uint64_t word = begins_read(&bits[w]) & (~(uint64_t)0 >> (63 - (off >> 3 & 63)));
    while (!word) {
        if (w == lowest || (off >> 9) - w > 16) return CHUNK_END;
        word = begins_read(&bits[--w]);
    }
    size_t found = ((w << 6) + 63 - (size_t)__builtin_clzll(word)) << 3;
    return found + obj_size((Obj *)(void *)((char *)c + found)) > off ? found - c->payload : CHUNK_END;
}

/* ---- an object promoted ---- */

__attribute__((noinline))
static void queue_grows(VM *vm, Collector *c) {
    if (c->oldest >= c->queue_cap / 2 && c->oldest) {
        memmove(c->queue, c->queue + c->oldest, (c->nqueue - c->oldest) * sizeof *c->queue);
        c->nqueue -= c->oldest;
        c->oldest = 0;
        return;
    }
    size_t cap = c->queue_cap ? 2 * c->queue_cap : 1024;
    char *room = malloc(cap * sizeof(Obj *) + 2 * APART);
    if (!room) vm_no_memory(vm, NULL);
    if (c->queue) {
        memcpy(room + APART, c->queue, c->nqueue * sizeof(Obj *));
        free((char *)c->queue - APART);
    }
    c->queue = (Obj **)(void *)(room + APART);
    c->queue_cap = cap;
}
static inline void queued(VM *vm, Collector *c, Obj *o) {
    if (c->nqueue == c->queue_cap) queue_grows(vm, c);
    c->queue[c->nqueue++] = o;
}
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
static inline void counted(Collector *c, const Obj *h, size_t size) {
    c->counts.objects++;
    c->counts.promoted += size;
    if (obj_kind(h) == K_REAL || obj_kind(h) == K_BOX) c->old_boxes += size;
}
/* A large object made in the nursery (by compiled code, which knows no
   large-object space): under the lock its place is asked for with, where it is
   looked at again, so that nobody copies it for nothing */
__attribute__((noinline))
static Obj *promote_large(VM *vm, Collector *c, Obj *o, size_t size) {
    world_heap_take(vm);
    uint64_t was = forward_read(header(o));
    Obj *n;
    if (forward_is(was)) n = forward_to(was);
    else {
        const Obj h = header_of(was);
        n = los_alloc(vm, size, obj_has_fields(&h));
        *n = header_kept(vm, h, size);
        memcpy(OBJ_BYTES(n), OBJ_BYTES(o), size - sizeof(Obj));
        forward_tell(header(o), n);
        counted(c, &h, size);
        queued(vm, c, n);   /* (scan_object asks whether it has fields) */
    }
    world_heap_give(vm);
    return n;
}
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
/* A young object reached: its copy in the old space. The copy is whole before
   the object says where it is; if another collector's is there by then, this
   one never was, and its room is the next one's */
static Obj *promote(VM *vm, Obj *o) {
    Collector *c = vm->collector;
    uint64_t was = forward_read(header(o));
    if (forward_is(was)) return forward_to(was);
    const Obj h = header_of(was);
    size_t size = obj_size(&h);
    if (size >= c->los_min) return promote_large(vm, c, o, size);
    Hole *in = size <= hole_room(&c->hole) ? &c->hole : hole_next(vm, c, size);
    char *p = in->cursor;
    in->cursor = p + size;
    Obj *n = (Obj *)(void *)p;
    *n = header_kept(vm, h, size);
    fields_copied(n, o, size);
    AT(vm, AT_COPIED);
    if (c->alone) forward_tell(header(o), n);
    else if (!forward_swap(header(o), &was, n)) {
        in->cursor = p;
        c->lost++;
        return forward_to(was);
    }
    placed(p, size);
    counted(c, &h, size);
    if (obj_has_fields(&h)) queued(vm, c, n);
    return n;
}

/* The shortcuts of gc_shortcut_walk (gc.h, with what guards them), of a value
   and through the nursery's objects alone, whose headers others change
   meanwhile, and past fields that others promote. Which of them are found
   depends on who comes first: a tuple that has been copied gives a selector
   nothing. */
static int kind_beyond(Value w) {
    uint64_t h = forward_read(header(val_ptr(w)));
    if (forward_is(h)) h = forward_read(header(forward_to(h)));
    const Obj o = header_of(h);
    return obj_kind(&o);
}
static int may_shortcut(Obj *o, const Obj *h) {
    if (obj_pad_has(h, PAD_RUNNING)) return 0;
    Value w = SLOT_READ(&obj_fields(o)[0]);
    if (!val_is_ptr(w)) return 1;
    int k = kind_beyond(w);
    return k != K_THUNK && k != K_IND;
}
static int selected(Obj *o, const Obj *h, Value *to) {
    if (obj_len(h) < 2) return 0;
    Value p = SLOT_READ(&obj_fields(o)[1]);
    if (!val_is_ptr(p)) return 0;
    Obj *t = val_ptr(p);
    Obj of = header_of(forward_read(header(t)));
    if (obj_kind(&of) == K_IND) {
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
__attribute__((noinline))
static Value shortcut(VM *vm, Value v, int guard) {
    int hops = 0;
    uint64_t power = 1, lam = 0;
    Value tortoise = v;
    while (val_is_ptr(v)) {
        Obj *o = val_ptr(v);
        if (!heap_is_young(vm, o)) return v;
        const Obj h = header_of(forward_read(header(o)));
        Value to;
        if (obj_kind(&h) == K_IND) {
            if (hops >= IND_HOPS || (guard && !may_shortcut(o, &h))) return v;
            to = SLOT_READ(&obj_fields(o)[0]);
            hops++;
        } else {
            if (obj_kind(&h) != K_THUNK || !thunk_is_selector(obj_contag(&h)) || !selected(o, &h, &to)) return v;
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

__attribute__((always_inline))
static inline int promote_field(VM *vm, Value *v, int guard) {
    Value was = SLOT_READ(v);
    if (!val_is_ptr(was) || !heap_is_young(vm, val_ptr(was))) return 0;
    const Obj h = header_of(forward_read(header(val_ptr(was))));
    if (obj_kind(&h) >= K_THUNK) {
        was = shortcut(vm, was, guard);
        if (!val_is_ptr(was) || !heap_is_young(vm, val_ptr(was))) { SLOT_WRITE(v, was); return 0; }
    }
    SLOT_WRITE(v, mk_ptr(promote(vm, val_ptr(was))));
    return 1;
}
__attribute__((noinline))
static int promote_value(VM *vm, Value *v) { return promote_field(vm, v, vm->prog.reruns); }
static void promote_root(VM *vm, Value *v) { (void)promote_value(vm, v); }
static void promote_global(VM *vm, Value *v) {
    vm->collector->counts.other_roots++;
    (void)promote_value(vm, v);
}
static void promote_obj(VM *vm, Obj **o) {
    if (*o && heap_is_young(vm, *o)) *o = promote(vm, *o);
}

#define COUNTS(vm) (&(vm)->collector->counts)
#define CARD_COVERS card_covers
#define CARD_NEXT card_next
#include "gc/minor_body.h"

/* ---- what each collector does ---- */

static void helps(VM *vm, int number);
/* The others asked for: from here on the one that began is not alone, and
   its copies are swapped into their objects' headers. */
__attribute__((noinline))
static void invites(VM *vm, Collector *c) {
    Collectors *all = c->all;
    int want = all->between.most - 1;
    c->invite_at = SIZE_MAX;
    if (want < 1) return;
    for (int i = 1; i <= want; i++) {
        Collector *o = all->of[i];
        o->nqueue = o->oldest = 0;
        o->closed = o->old_boxes = 0;
        o->los_min = c->los_min;
        memset(&o->counts, 0, sizeof o->counts);
    }
    c->alone = 0;
    __atomic_store_n(&all->came_at, 0, __ATOMIC_RELAXED);
    all->said.asleep += (uint64_t)sched_sleepers(vm->shared->world->queues);
    all->asked_at = sys_clock_ns();
    int certain = world_invites(vm, want, helps);
    /* (for a test: whoever sleeps at the gate is here before there is anything to do) */
    for (unsigned n = 0; all->always && __atomic_load_n(&all->between.joined, __ATOMIC_ACQUIRE) <= certain; n++) (void)awaits(c, n);
}
/* the older half of what it has still to scan, for one that has nothing */
__attribute__((noinline))
static void gives(Collector *c) {
    size_t n = (c->nqueue - c->oldest) / 2;
    if (!n) return;
    if (n > GIFT_MOST) n = GIFT_MOST;
    memcpy(c->gift.of, c->queue + c->oldest, n * sizeof *c->queue);
    c->gift.n = (uint32_t)n;
    c->oldest += n;
    c->given++;
    together_gives(&c->gift);
}
/* between two objects, or two parts of a long one: whether anybody is wanted, or wants anything */
static inline void looks(VM *vm, Collector *c) {
    if (c->alone) { if (c->counts.promoted >= c->invite_at) invites(vm, c); }
    else if (together_wants(&c->all->between, &c->gift)) gives(c);
}
#define FIELDS_AT_ONCE 512
static void scan_part(VM *vm, Collector *c, Obj *o, uint64_t from, uint64_t to) {
    Value *f = obj_fields(o);
    while (from < to) {
        uint64_t end = to - from > FIELDS_AT_ONCE ? from + FIELDS_AT_ONCE : to;
        if (vm->prog.reruns) for (; from < end; from++) promote_field(vm, &f[from], 1);
        else for (; from < end; from++) promote_field(vm, &f[from], 0);
        looks(vm, c);
    }
}
static void scan_queued(VM *vm, Collector *c) {
    while (c->nqueue > c->oldest) {
        looks(vm, c);
        if (c->nqueue == c->oldest) break;
        Obj *o = c->queue[--c->nqueue];
        if (obj_len(o) <= FIELDS_AT_ONCE) scan_object(vm, o);
        else if (obj_has_fields(o)) scan_part(vm, c, o, 0, obj_scanned_fields(o));
    }
    c->nqueue = c->oldest = 0;
}
static void scan_piece(VM *vm, Collector *c, const RootPiece *p) {
    if (p->kind == PIECE_FIBERS) {
        const FiberList *l = p->of;
        for (uint64_t i = p->from; i < p->to; i++) {
            minor_fiber(vm, c->all->runs, l->of[i]);
            scan_queued(vm, c);
        }
    } else if (p->kind == PIECE_CARDS) scan_blocks(vm, p->of, p->from, p->to);
    else scan_part(vm, c, p->of, p->from, p->to);
}
/* until nobody has anything left: what it finds itself first, the last found
   first (minor.c says why), then the next piece, then what another gives */
static void collects(VM *vm, Collector *c) {
    Collectors *all = c->all;
    for (;;) {
        scan_queued(vm, c);
        size_t i = together_piece(&all->between);
        if (i < all->npieces) { scan_piece(vm, c, &all->pieces[i]); continue; }
        Gift *g = together_more(&all->between, c->number, c);
        if (!g) return;
        for (uint32_t k = 0; k < g->n; k++) queued(vm, c, g->of[k]);
        together_took(g);
    }
}
/* The VM that a collector walks stacks in: what the shared part's are is as
   its worker has them, whose cache of the landings it has met (jit.h) it uses
   meanwhile; of a fiber it is nobody's */
static void walks_begin(Collector *c, const VM *vm) {
    VM *w = c->walks;
    w->shared = vm->shared;
    w->view = vm->view;
    w->own = vm->own;
    w->fiber = &vm->own->nobody;
    w->jit_own = vm->jit_own;
    w->collector = c;
}
static void walks_end(Collector *c, VM *vm) { vm->jit_own = c->walks->jit_own; }
/* a worker that was let in, in its own thread (world.c) */
static void helps(VM *vm, int number) {
    Collectors *all = vm->shared->world->collectors;
    Collector *c = all->of[number];
    if (!together_joins(&all->between, number, &c->gift)) return;
    int64_t none = 0;
    if (!__atomic_load_n(&all->came_at, __ATOMIC_RELAXED)) (void)__atomic_compare_exchange_n(&all->came_at, &none, sys_clock_ns(), 0, __ATOMIC_RELAXED, __ATOMIC_RELAXED);
    walks_begin(c, vm);
    if (!setjmp(c->out)) { AT(c->walks, AT_JOINED); collects(c->walks, c); }
    walks_end(c, vm);
}

/* ---- the collection ---- */

static Collector *collector_new(Collectors *all, int number) {
    CollectorRoom *room = calloc(1, sizeof *room);
    if (!room) return NULL;
    Collector *c = &room->c;
    c->all = all;
    c->number = number;
    c->walks = &room->walks;
    return c;
}
static void piece(VM *vm, Collectors *all, int kind, void *of, uint64_t from, uint64_t to) {
    if (all->npieces == all->pieces_cap) {
        size_t cap = all->pieces_cap ? 2 * all->pieces_cap : 256;
        RootPiece *p = realloc(all->pieces, cap * sizeof *p);
        if (!p) vm_no_memory(vm, NULL);
        all->pieces = p;
        all->pieces_cap = cap;
    }
    all->pieces[all->npieces++] = (RootPiece){kind, of, from, to};
}
static void pieces(VM *vm, Collectors *all, int kind, void *of, uint64_t n, uint64_t each) {
    for (uint64_t at = 0; at < n; at += each) piece(vm, all, kind, of, at, n - at > each ? at + each : n);
}
/* The rest of the roots: the fibers that ran, each on the list of the worker that let it go; the
   chunks with dirty cards, by the barrier's summary; and the large objects
   made since the last minor collection. */
static void cut(VM *vm, Collectors *all, Collector *c, int most) {
    GcState *g = &vm->gc;
    all->npieces = 0;
    uint64_t touched = 0;
    FOR_WORKERS(vm, k) touched += k->own->touched.n;
    uint64_t each = touched / (8 * (uint64_t)most);
    each = each < 1 ? 1 : each > FIBERS_EACH ? FIBERS_EACH : each;
    FOR_WORKERS(vm, k) pieces(vm, all, PIECE_FIBERS, &k->own->touched, k->own->touched.n, each);
    for (int los = 0; los < 2; los++)
        for (Chunk *k = los ? g->los : g->first; k; k = k->next) {
            if (!k->dirty_any) continue;
            k->dirty_any = 0;
            pieces(vm, all, PIECE_CARDS, k, k->size >> GC_BLOCK_SHIFT, BLOCKS_EACH);
        }
    for (size_t i = 0; i < g->nborn; i++) {
        uint64_t n = obj_has_fields(g->born[i]) ? obj_scanned_fields_huge(g->born[i]) : 0;
        c->counts.remembered++;
        c->counts.fields += n;
        pieces(vm, all, PIECE_BORN, g->born[i], n, FIELDS_EACH);
    }
}

int minor_many(VM *vm) {
    Collectors *all = vm->shared->world->collectors;
    GcState *g = &vm->gc;
    if (g->old_kind != OLD_IMMIX) return 0;
    int most = 0;
    while (most < all->most && (all->of[most] || (all->of[most] = collector_new(all, most)))) most++;
    if (!most) return 0;
    Collector *c = all->of[0];
    c->nqueue = c->oldest = 0;
    c->closed = c->old_boxes = 0;
    memset(&c->counts, 0, sizeof c->counts);
    c->los_min = g->los_min;
    c->alone = 1;
    all->always = vm->gc_stress || !all->from;
    c->invite_at = all->always || g->promoted_last >= all->from ? 0 : all->from;
    all->runs = vm->fiber;

    /* what is this one's to do: its stack, and what every fiber has in common */
    vm->own->collects = COLLECTS_FIRST;
    vm->collector = c;
    size_t low = vm_frames_low(vm);
    if (low > vm_frame_id(vm)) low = vm_frame_id(vm);
    gc_pin_running(vm, 0);
    minor_stack(vm, low);
    if (vm->prog.suspends) caf_note_written(vm);   /* (before the marks of the globals are cleared) */
#define PROMOTE_ROOT_VALUE(v) (c->counts.other_roots++, promote_value(vm, (v)))
#define PROMOTE_ROOT_OBJ(o) (c->counts.other_roots++, promote_obj(vm, (o)))
    MINOR_ROOTS(vm, PROMOTE_ROOT_VALUE, PROMOTE_ROOT_OBJ, promote_global, low);
#undef PROMOTE_ROOT_VALUE
#undef PROMOTE_ROOT_OBJ
    gc_fiber_values(vm, vm->fiber, promote_root);
    vm->collector = NULL;

    cut(vm, all, c, most);
    together_begin(&all->between, all->npieces, most, &c->gift);
    walks_begin(c, vm);
    if (!c->invite_at) invites(vm, c);
    collects(c->walks, c);
    walks_end(c, vm);

    int let_in = c->alone ? 0 : world_dismisses(vm), joined = all->between.joined - 1;
    vm->own->collects = COLLECTS_NOT;
    FOR_WORKERS(vm, k) k->own->touched.n = 0;
    g->nborn = 0;
    SharedCounts *said = &all->said;
    uint64_t *sum = (uint64_t *)(void *)&vm->gc_counts;
    for (int i = 0; i < (c->alone ? 1 : most); i++) {
        Collector *o = all->of[i];
        hole_counted(o, &o->hole);
        hole_counted(o, &o->over);
        g->closed += o->closed;
        g->old_boxes += o->old_boxes;
        const uint64_t *of = (const uint64_t *)(const void *)&o->counts;
        for (size_t k = 0; k < sizeof o->counts / sizeof *of; k++) sum[k] += of[k];
        said->lost += o->lost;
        said->gifts += o->given;
        if (i) said->promoted += o->counts.promoted;
        o->lost = o->given = 0;
    }
    said->collections++;
    if (c->alone) return 1;
    said->asked++;
    said->joined += (uint64_t)joined;
    said->late += (uint64_t)(let_in - joined);
    if (joined) {
        int64_t took = all->came_at - all->asked_at;
        said->together++;
        said->bytes += vm->gc_counts.promoted;
        said->came_ns += took;
        if (took > said->latest_ns) said->latest_ns = took;
    }
    return 1;
}
void minor_many_forget(VM *vm) {
    if (!worlds(vm)) return;
    Collectors *all = vm->shared->world->collectors;
    for (int i = 0; i < all->most; i++) {
        Collector *c = all->of[i];
        if (!c) continue;
        c->hole = c->over = (Hole){0};
        c->block = NULL;
    }
}
/* what a collection copies before the others are worth their waking (docs/runtime.md, Workers) */
#define SHARE_FROM ((size_t)128 << 10)
Collectors *collectors_new(int most) {
    Collectors *all = calloc(1, sizeof *all);
    if (all) { all->most = most; all->from = SHARE_FROM; }
    return all;
}
void collectors_are(Collectors *all, size_t most, size_t from) {
    if (most && most < (size_t)all->most) all->most = (int)most;
    if (from != SIZE_MAX) all->from = from;
}
void collectors_report(const Collectors *all, FILE *out) {
    const SharedCounts *s = &all->said;
    fprintf(out, "runevm: %llu minor collections by the workers: others were asked to %llu and came to %llu, %llu in all, and %llu too late, while %llu slept for want of work; "
            "the first came after %lld ns, %lld ns at most; they copied %llu of %llu bytes there; %llu gifts, %llu copies for nothing\n",
            (unsigned long long)s->collections, (unsigned long long)s->asked, (unsigned long long)s->together, (unsigned long long)s->joined, (unsigned long long)s->late,
            (unsigned long long)s->asleep, (long long)(s->together ? s->came_ns / (int64_t)s->together : 0), (long long)s->latest_ns,
            (unsigned long long)s->promoted, (unsigned long long)s->bytes, (unsigned long long)s->gifts, (unsigned long long)s->lost);
}
#else
/* a build that has no workers, or the census's, whose objects have a header of two words and which runs one */
int minor_many(VM *vm) { (void)vm; return 0; }
void minor_many_forget(VM *vm) { (void)vm; }
Collectors *collectors_new(int most) { (void)most; return NULL; }
void collectors_are(Collectors *all, size_t most, size_t from) { (void)all; (void)most; (void)from; }
void collectors_report(const Collectors *all, FILE *out) { (void)all; (void)out; }
void collectors_leave(Collectors *all) { (void)all; }
VM *collector_fails(VM *vm, int why, const char *what) { (void)why; (void)what; return vm; }
#endif

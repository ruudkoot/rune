/* The heap's address space, and the nursery that the workers draw from
   (the concurrent-runtime roadmap's M16; D32, D44).

   THE RANGE. The heap's chunks of CHUNK_SIZE are slots of ranges of address
   space, reserved before any of it is memory: a chunk is committed as it is
   taken and decommitted, not unmapped, as it goes back to the system, so
   that its address stays the heap's and no other thread's mapping comes
   between. The first range is RANGE_FIRST bytes, and each after it twice
   the one before. Where the system has none to give (an address space of 32
   bits, a limit on it, sys_none.c) a chunk is a mapping of its own, as a
   huge one (gc.h) always is.

   THE POOL. The nursery is one run of slots, so that whether an object is
   young is one compare in every engine (heap_is_young), and is cut into
   pieces. A worker's alloc is one piece, and where it is full the worker
   draws another; only where none is left is a collection due, whoever
   filled what. Each piece is at home with a worker, which draws its own
   first and another's after: after a collection a worker gets the memory it
   had, which is in its caches and near its processor. One worker's nursery
   is one piece, and collections come where they came. */
#include "gc/gc.h"
#include "world.h"
#include "sys/sys.h"
#include <string.h>

/* ---- the range ---- */

#define RANGE_FIRST ((size_t)1 << 30)

/* slots of the range side by side, never used before; NULL: none to be had */
static char *slots_new(VM *vm, size_t n) {
    if (sizeof(void *) < 8) return NULL;
    GcState *g = &vm->gc;
    HeapRange *r = g->nranges ? &g->ranges[g->nranges - 1] : NULL;
    if (!r || r->taken + n > r->slots) {
        if (g->nranges == HEAP_RANGES) return NULL;
        size_t size = r ? 2 * r->slots * CHUNK_SIZE : RANGE_FIRST;
        while (size / CHUNK_SIZE < n) size *= 2;
        char *base = sys_range_reserve(size, CHUNK_SIZE);
        if (!base) return NULL;
        /* (what the last range had left is not used: less than a nursery) */
        r = &g->ranges[g->nranges++];
        r->base = base;
        r->slots = size / CHUNK_SIZE;
        r->taken = 0;
    }
    char *at = r->base + r->taken * CHUNK_SIZE;
    r->taken += n;
    return at;
}

/* a slot that is no memory now, for slot_take; one that the list has no
   room for is never used again */
static void slot_free(VM *vm, char *at) {
    GcState *g = &vm->gc;
    if (g->nslots == g->slots_cap) {
        size_t cap = g->slots_cap ? 2 * g->slots_cap : 64;
        char **s = realloc(g->slots, cap * sizeof *s);
        if (!s) return;
        g->slots = s;
        g->slots_cap = cap;
    }
    g->slots[g->nslots++] = at;
}

Chunk *slot_take(VM *vm) {
    GcState *g = &vm->gc;
    char *at = g->nslots ? g->slots[--g->nslots] : slots_new(vm, 1);
    if (!at) return NULL;
    if (!sys_range_commit(at, CHUNK_SIZE)) { slot_free(vm, at); return NULL; }
    if (g->huge_pages) sys_mem_huge(at, CHUNK_SIZE);
    return (Chunk *)at;
}

void chunk_release(VM *vm, Chunk *c) {
    if (!c->slot) { sys_mem_release(c, c->size); return; }
    if (sys_range_decommit(c, CHUNK_SIZE)) slot_free(vm, (char *)c);
}

void ranges_release(VM *vm) {
    GcState *g = &vm->gc;
    for (unsigned i = 0; i < g->nranges; i++) sys_range_release(g->ranges[i].base, g->ranges[i].slots * CHUNK_SIZE);
    g->nranges = 0;
    free(g->slots);
    g->slots = NULL;
    g->nslots = g->slots_cap = 0;
}

/* ---- the nursery's memory ---- */

/* what a nursery made smaller keeps beside what it has */
#define NURSERY_KEPT ((size_t)8 << 20)

/* the memory of a nursery of bytes: its run of slots committed so far, and
   past what it keeps given back; 0: the system will not */
static int nursery_commit(VM *vm, size_t bytes) {
    GcState *g = &vm->gc;
    size_t grain = g->huge_pages ? CHUNK_SIZE : (size_t)64 << 10;
    size_t want = (HUGE_PAYLOAD + bytes + grain - 1) & ~(grain - 1), have = g->nursery->size;
    char *base = (char *)g->nursery;
    if (want > have) {
        if (!sys_range_commit(base + have, want - have)) return 0;
        if (g->huge_pages) sys_mem_huge(base + have, want - have);
        g->nursery->size = want;
    } else if (have - want > NURSERY_KEPT) {
        /* (memory that is not taken back is the nursery's still, where it is written before it is read) */
        if (sys_range_decommit(base + want + NURSERY_KEPT, have - want - NURSERY_KEPT)) g->nursery->size = want + NURSERY_KEPT;
    }
    return 1;
}

static void nursery_free(VM *vm) {
    GcState *g = &vm->gc;
    if (g->nursery_slots) {
        char *base = (char *)g->nursery;
        if (sys_range_decommit(base, g->nursery->size)) for (size_t i = g->nursery_slots; i-- > 0; ) slot_free(vm, base + i * CHUNK_SIZE);
        g->nursery_slots = 0;
    } else sys_mem_release(g->nursery, g->nursery->size);
    g->nursery = NULL;
}

/* a nursery's run of slots, with room for bytes and for as many as it may
   come to have; or a mapping of its own, of bytes alone */
static void nursery_make(VM *vm, size_t bytes) {
    GcState *g = &vm->gc;
    size_t most = g->nursery_max > bytes ? g->nursery_max : bytes;
    size_t slots = (HUGE_PAYLOAD + most + CHUNK_SIZE - 1) / CHUNK_SIZE;
    char *base = most < SIZE_MAX / 2 ? slots_new(vm, slots) : NULL;
    if (base && sys_range_commit(base, (size_t)64 << 10)) {
        Chunk *c = (Chunk *)base;
        c->size = (size_t)64 << 10;
        c->huge = 1;
        c->slot = 1;
        c->kind = CHUNK_NURSERY;
        c->payload = (uint32_t)HUGE_PAYLOAD;   /* (no tables: nothing in it is old) */
        c->capacity = slots * CHUNK_SIZE - HUGE_PAYLOAD;
        if (g->huge_pages) sys_mem_huge(base, (size_t)64 << 10);
        g->nursery = c;
        g->nursery_slots = slots;
        return;
    }
    g->nursery = chunk_take(vm, bytes > CHUNK_ROOM / 2 ? bytes : CHUNK_ROOM / 2 + 1, CHUNK_NURSERY, 0);
    g->nursery_slots = 0;
}

/* ---- the pool ---- */

#define PIECE_LEAST ((size_t)32 << 10)

/* The nursery cut into pieces, all of one size but the last, and each
   worker given its home: the pieces side by side that it draws first */
static void nursery_cut(VM *vm) {
    GcState *g = &vm->gc;
    size_t bytes = g->nursery_size, piece = bytes;
    /* a piece asked for (--nursery-piece): never under 4 KiB; the low-pause
       collector's slices are paced over a nursery of one, of one worker (cycle.c) */
    if (g->piece_want && (g->old_kind != OLD_SEGFIT || worlds(vm))) piece = g->piece_want < 4096 ? 4096 : g->piece_want & ~(size_t)7;
    else if (worlds(vm)) {
        /* of several workers: a sixteenth of what is one worker's share */
        piece = bytes / (size_t)vm->shared->world->n / 16 & ~(size_t)4095;
        if (piece < PIECE_LEAST) piece = PIECE_LEAST;
    }
    if (piece > bytes) piece = bytes;
    /* the size from which an object goes to the large-object space: 8 KiB
       (D5), or a quarter of a smaller piece. An empty piece has room for any
       object that comes to it, the last one too (alloc_young): what is left
       at the end and could be too little is the piece's before it */
    g->los_min = piece / 4 < 8192 ? piece / 4 : 8192;
    size_t n = (bytes + piece - 1) / piece;
    if (n > 1 && bytes - (n - 1) * piece < g->los_min) n--;
    if (n > g->pieces_cap) {
        free(g->pieces);
        g->pieces_cap = 0;
        if (!(g->pieces = malloc(n * sizeof *g->pieces))) vm_no_memory(vm, NULL);
        g->pieces_cap = n;
    }
    memset(g->pieces, 0, n * sizeof *g->pieces);
    g->npieces = (uint32_t)n;
    g->piece = piece;
    g->next_piece = 0;
    g->left_used = 0;
    FOR_WORKERS(vm, w) {
        w->piece = 0;
        if (!worlds(vm)) continue;
        Worker *own = w->own;
        size_t among = (size_t)vm->shared->world->n, i = (size_t)own->number;
        own->home = own->homes = own->drawn = 0;
        if (own->lone) continue;   /* (it draws at the others') */
        own->home = (uint32_t)(n * i / among);
        own->homes = (uint32_t)(n * (i + 1) / among) - own->home;
    }
}

char *piece_at(const VM *vm, size_t k) { return chunk_payload(vm->gc.nursery) + k * vm->gc.piece; }
static size_t piece_room(const VM *vm, size_t k) {
    return k + 1 < vm->gc.npieces ? vm->gc.piece : vm->gc.nursery_size - k * vm->gc.piece;
}

/* alloc the room of the worker's piece, where it has one */
void nursery_view(VM *vm) {
    if (vm->piece) {
        vm->alloc.from = piece_at(vm, vm->piece - 1);
        vm->alloc.size = vm->alloc_room = piece_room(vm, vm->piece - 1);
    } else {
        vm->alloc.from = NULL;
        vm->alloc.size = vm->alloc.used = vm->alloc_room = 0;
    }
    vm_alloc_limit(vm);
}

/* the next piece of the pool, from 1; 0: none is left. Of several workers
   each draws at its home and then at the others', the number of those drawn
   at one being all that they have between them */
static uint32_t piece_next(VM *vm) {
    GcState *g = &vm->gc;
    if (!worlds(vm)) return g->next_piece < g->npieces ? ++g->next_piece : 0;
#if RUNE_WORKERS
    VM *of = vm;
    do {
        Worker *home = of->own;
        if (__atomic_load_n(&home->drawn, __ATOMIC_RELAXED) < home->homes) {
            uint32_t k = __atomic_fetch_add(&home->drawn, 1, __ATOMIC_RELAXED);
            if (k < home->homes) return home->home + k + 1;
        }
        of = of->next_worker ? of->next_worker : vm->shared->workers;
    } while (of != vm);
#endif
    return 0;
}
/* whether piece k, from 0, was drawn since the pool was last emptied: of
   several workers next_piece says nothing, and each home counts its own */
int piece_drawn(const VM *vm, size_t k) {
#if RUNE_WORKERS
    if (worlds(vm)) {
        FOR_WORKERS(vm, w)
            if (k - w->own->home < w->own->homes) return k - w->own->home < __atomic_load_n(&w->own->drawn, __ATOMIC_RELAXED);
        return 0;
    }
#endif
    return k < vm->gc.next_piece;
}

/* the bytes of the pieces drawn by now, more than what is in them */
size_t nursery_drawn(const VM *vm) {
    size_t n = 0;
#if RUNE_WORKERS
    FOR_WORKERS(vm, w) {
        uint32_t drawn = __atomic_load_n(&w->own->drawn, __ATOMIC_RELAXED);
        n += drawn < w->own->homes ? drawn : w->own->homes;
    }
#endif
    return n * vm->gc.piece;
}

/* The worker's alloc the next piece of the pool: 0, and alloc as it was,
   where none is left */
int nursery_draw(VM *vm) {
    GcState *g = &vm->gc;
    uint32_t next = piece_next(vm);
    if (!next) return 0;
    if (vm->piece) {
        g->pieces[vm->piece - 1].used = vm->alloc.used;
#if RUNE_WORKERS
        if (worlds(vm)) (void)__atomic_fetch_add(&g->left_used, vm->alloc.used, __ATOMIC_RELAXED);
        else
#endif
        g->left_used += vm->alloc.used;
    }
    vm->piece = next;
    vm->alloc.used = 0;
    nursery_view(vm);
    return 1;
}

/* A collection over, or a nursery made: every piece in the pool, empty */
void nursery_emptied(VM *vm) {
    GcState *g = &vm->gc;
    if (vm->gc_stress) {   /* (what still reads an object where it was finds nothing that looks like one) */
        nursery_settle(vm);
        for (size_t k = 0; k < g->npieces; k++) memset(piece_at(vm, k), 0xDA, g->pieces[k].used);
    }
    if (g->npieces > 1) memset(g->pieces, 0, g->npieces * sizeof *g->pieces);
    g->next_piece = 0;
    g->left_used = 0;
    FOR_WORKERS(vm, w) {
        w->piece = 0;
        w->young_boxes = 0;
        if (worlds(vm)) w->own->drawn = 0;
        nursery_view(w);
    }
    nursery_draw(vm);
}

/* The nursery of bytes (at least 4 KiB; 0: none). From a heap with none, the
   objects already made are old: their chunk is closed, and its crossing map
   made. */
void nursery_start(VM *vm, size_t bytes) {
    GcState *g = &vm->gc;
    bytes &= ~(size_t)7;
    if (bytes && bytes < 4096) bytes = 4096;
    if (g->nursery) {
        if (!bytes || bytes > g->nursery->capacity) nursery_free(vm);
    } else if (g->last) {
        /* alloc was the room of the last chunk: what it filled is the chunk's */
        g->last->used = vm->alloc.used;
        if (bytes) {
            g->closed += vm->alloc.used;
            g->old_boxes += vm->young_boxes;
            vm->young_boxes = 0;
            if (g->old_kind != OLD_COPY) mark_adopt(vm);
            else
                for (Chunk *k = g->first; k; k = k->next)   /* (a huge run's object needs none: scan_card) */
                    for (size_t at = 0; !k->huge && at < k->used; at += obj_size((Obj *)(chunk_payload(k) + at)))
                        chunk_note(k, at, obj_size((Obj *)(chunk_payload(k) + at)));
        }
    }
    g->nursery_size = bytes;
    if (!bytes) {
        g->old_kind = OLD_COPY;   /* a non-moving old space is behind a nursery alone */
        g->los_min = 0;
        alloc_view(vm);
    } else {
        if (!g->nursery) nursery_make(vm, bytes);
        if (g->nursery_slots && !nursery_commit(vm, bytes)) vm_no_memory(vm, NULL);
        nursery_cut(vm);
        nursery_emptied(vm);
    }
    vm_view(vm);
}

/* ---- its objects, one after another ---- */

/* what every piece holds, written down: a worker's own is in its alloc */
void nursery_settle(VM *vm) {
    if (vm->gc.nursery) FOR_WORKERS(vm, w) if (w->piece) vm->gc.pieces[w->piece - 1].used = w->alloc.used;
}

static Obj *young_from(VM *vm, size_t k) {
    for (; k < vm->gc.npieces; k++) if (vm->gc.pieces[k].used) return (Obj *)piece_at(vm, k);
    return NULL;
}
Obj *young_first(VM *vm) {
    if (!vm->gc.nursery) return NULL;
    nursery_settle(vm);
    return young_from(vm, 0);
}
Obj *young_next(VM *vm, Obj *o) {
    size_t k = (size_t)((char *)o - piece_at(vm, 0)) / vm->gc.piece;
    if (k >= vm->gc.npieces) k = vm->gc.npieces - 1;   /* the last is longer than a piece */
    char *next = (char *)o + obj_size_huge(o);
    if (next < piece_at(vm, k) + vm->gc.pieces[k].used) return (Obj *)next;
    return young_from(vm, k + 1);
}

/* an image's: the offset of the first object of each piece, the first
   piece's being base; and of an object */
void nursery_number(VM *vm, uint64_t base) {
    if (!vm->gc.nursery) return;
    nursery_settle(vm);
    for (size_t k = 0; k < vm->gc.npieces; k++) {
        vm->gc.pieces[k].base = base;
        base += vm->gc.pieces[k].used;
    }
}
uint64_t nursery_offset_of(const VM *vm, const void *p) {
    size_t at = (size_t)((const char *)p - piece_at(vm, 0)), k = at / vm->gc.piece;
    if (k >= vm->gc.npieces) k = vm->gc.npieces - 1;
    return vm->gc.pieces[k].base + (at - k * vm->gc.piece);
}

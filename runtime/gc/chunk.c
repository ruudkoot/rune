/* The heap's chunks (runtime/gc/gc.h): taken from the system aligned to
   their size, given back to a pool that the next collection takes from (so
   that its pages are not faulted in again, as the semispace kept between
   collections once did), and listed in the order they were filled. */
#include "gc/gc.h"
#include "world.h"
#include "sys/sys.h"
#include <string.h>

/* A chunk of CHUNK_SIZE, its tables in front of its payload (gc.h), for
   its first use: the system's memory is zero, so its tables are clear */
static void chunk_layout(Chunk *c) {
    c->size = CHUNK_SIZE;
    c->huge = 0;
    c->dirty_any = 0;
    c->payload = (uint32_t)CHUNK_PAYLOAD(CHUNK_SIZE);
    c->capacity = CHUNK_ROOM;
    c->cards_at = GC_CARDS;
    c->dirty_at = GC_CARDS + (CHUNK_SIZE >> GC_CARD_SHIFT);
    c->cross_at = (uint32_t)(c->dirty_at + (CHUNK_SIZE >> GC_BLOCK_SHIFT));
    c->units_at = (uint32_t)(c->cross_at + 2 * (CHUNK_SIZE >> GC_CARD_SHIFT));
    c->marks_at = (uint32_t)(c->units_at + 2 * (CHUNK_SIZE >> GC_UNIT_SHIFT));
    c->bits_at = (uint32_t)((c->marks_at + (CHUNK_SIZE >> GC_UNIT_SHIFT) + 7) & ~(size_t)7);
    c->lines_at = (uint32_t)(c->bits_at + (CHUNK_SIZE >> 6));
    c->blocks_at = (uint32_t)(c->lines_at + (CHUNK_SIZE >> IX_LINE_SHIFT));
}

/* A huge chunk's tables after its object, 4 KiB-rounded: a card for every
   512 bytes of the mapping and a dirty byte for every 32 KiB, where its
   object has fields; none where it has not */
static size_t huge_tables(size_t size, int fields) {
    return fields ? ((size >> GC_CARD_SHIFT) + (size >> GC_BLOCK_SHIFT) + 4095) & ~(size_t)4095 : 0;
}

/* The size of the chunk an object of bytes is put in: CHUNK_SIZE, or, for
   one of more than half a chunk, a huge chunk of its own (gc.h), as large
   as its header page, the object and its tables need, by 64 KiB (Windows'
   granule), aligned as a chunk is so that its pointer masks to it -- an
   object of more than half a chunk would leave the rest of a whole one
   unused (D5). 0 where it is larger than HUGE_MOST, which no chunk holds.
   Worked out from the size alone, so that a request can be refused before
   anything is done (vm_try_alloc). */
size_t chunk_size_for(size_t bytes, int fields) {
    if (bytes <= CHUNK_ROOM / 2) return CHUNK_SIZE;
    if (bytes > HUGE_MOST) return 0;
    const size_t grain = (size_t)64 << 10;
    size_t least = HUGE_PAYLOAD + ((bytes + 4095) & ~(size_t)4095);
    /* the tables take 65 parts in 32768 of the whole, and their rounding;
       from a little above that, so that the search is a step or two */
    size_t size = (least + (fields ? least / 503 + 4096 : 0) + grain - 1) & ~(grain - 1);
    while (least + huge_tables(size, fields) > size) size += grain;
    return size;
}

/* A huge chunk of size bytes, for its first use: its header page, with a
   unit map of one entry and its mark (los.c); its object's room; and after
   it, where fields, its cards and dirty bytes */
static void huge_layout(Chunk *c, size_t size, int fields) {
    c->size = size;
    c->huge = 1;
    c->dirty_any = 0;
    c->payload = (uint32_t)HUGE_PAYLOAD;
    c->capacity = size - HUGE_PAYLOAD - huge_tables(size, fields);
    /* no barrier marks a card of a chunk whose object has no fields, nor of
       a nursery: its tables' offsets are never read */
    c->cards_at = fields ? HUGE_PAYLOAD + c->capacity : 0;
    c->dirty_at = fields ? c->cards_at + (size >> GC_CARD_SHIFT) : 0;
    c->units_at = HUGE_UNITS_AT;
    c->marks_at = HUGE_MARKS_AT;
    c->cross_at = c->bits_at = c->lines_at = c->blocks_at = 0;
}

/* chunk_take's, NULL where there is none: an object too large for any
   chunk, or a mapping the system refuses -- nothing taken from the pool,
   nothing mapped (a request's, vm_try_alloc) */
Chunk *chunk_try(VM *vm, size_t bytes, int kind, int fields) {
    Chunk *c;
    if (bytes <= CHUNK_ROOM / 2 && vm->gc.pool) {
        c = vm->gc.pool;
        vm->gc.pool = c->next;
        vm->gc.pooled--;
        /* the tables of its last use cleared: the cards, the dirty bytes,
           the crossing map, the units and their marks (the bits are their
           user's, mark.c) */
        memset((char *)c + GC_CARDS, 0, c->bits_at - GC_CARDS);
        c->dirty_any = 0;
    } else {
        size_t size = chunk_size_for(bytes, fields);
        if (!size) return NULL;
        int slot = bytes <= CHUNK_ROOM / 2 && (c = slot_take(vm)) != NULL;
        if (!slot) {
            c = sys_mem_reserve(size, CHUNK_SIZE, vm->gc.hint);
            if (!c) return NULL;
            vm->gc.hint = (char *)c + ((size + CHUNK_SIZE - 1) & ~(size_t)(CHUNK_SIZE - 1));   /* (a huge chunk's size may be of no whole ones) */
            if (vm->gc.huge_pages) sys_mem_huge(c, size);
        }
        if (bytes <= CHUNK_ROOM / 2) chunk_layout(c);
        else huge_layout(c, size, fields);
        c->slot = (uint8_t)slot;
    }
    /* A copying-space run holds one object: its room no more, so that no
       other header is put after it, past the first CHUNK_SIZE bytes. */
    if (kind == CHUNK_OLD && c->huge) c->capacity = bytes;
    c->next = NULL;
    c->used = 0;
    c->base = 0;
    c->kind = (uint8_t)kind;
    c->units_free = 0;
    return c;
}

Chunk *chunk_take(VM *vm, size_t bytes, int kind, int fields) {
    Chunk *c = chunk_try(vm, bytes, kind, fields);
    if (!c) vm_no_memory(vm, NULL);
    return c;
}

/* After a full collection, which leaves no young object, or as a pool's
   chunk is taken: the cards and dirty bytes cleared where the summary says
   any is set -- a huge chunk's of its dirty blocks alone, so that the work
   does not grow with its object */
void chunk_cards_clear(Chunk *c) {
    if (!c->dirty_any) return;
    c->dirty_any = 0;
    uint8_t *dirty = chunk_dirty(c), *cards = chunk_cards(c);
    size_t blocks = c->size >> GC_BLOCK_SHIFT, per = (size_t)1 << (GC_BLOCK_SHIFT - GC_CARD_SHIFT);
    if (!c->huge) {
        memset(cards, 0, c->size >> GC_CARD_SHIFT);
        memset(dirty, 0, blocks);
        return;
    }
    for (size_t b = 0; b < blocks; b++) {
        /* eight dirty bytes at a time where they are clear, as scan_dirty */
        if (!(b & 7) && blocks - b >= 8) {
            uint64_t eight;
            memcpy(&eight, dirty + b, 8);
            if (!eight) { b += 7; continue; }
        }
        if (!dirty[b]) continue;
        dirty[b] = 0;
        memset(cards + b * per, 0, per);
    }
}

/* What the pool keeps: a copying old space a heap's worth for its next
   copy; a non-moving one, which never copies the heap, a few (D10) -- the
   low-pause collector as many as promotion may fill before the heap's size
   is reached, whose pages a minor collection would otherwise make again in
   its pause (cycle.c) */
static size_t pool_keep(const VM *vm) {
    if (vm->gc.old_kind == OLD_COPY || !vm->gc.nursery) return vm->gc.size / CHUNK_SIZE;
    if (vm->gc.old_kind == OLD_SEGFIT && vm->gc.size > heap_used(vm) + 4 * CHUNK_SIZE) return (vm->gc.size - heap_used(vm)) / CHUNK_SIZE;
    return 4;
}

/* A pool of chunks, as many as pool_keep says and one more: what the
   semispace kept between collections held. A huge chunk goes back to the
   system, being of a size and a layout the next may not want -- whatever its
   size, CHUNK_SIZE too. */
void chunk_give(VM *vm, Chunk *c) {
    if (vm->gc_stress && !c->huge) memset(chunk_payload(c), 0xDA, chunk_extent(vm, c));   /* (as nursery_emptied does) */
    free(c->lines);
    c->lines = NULL;
    if (!c->huge && vm->gc.pooled <= pool_keep(vm)) {
        c->next = vm->gc.pool;
        vm->gc.pool = c;
        vm->gc.pooled++;
    } else chunk_release(vm, c);
}

/* The same into the pool whatever it holds, to go back to the system a few
   at a time (pool_trim): the low-pause collector's cycle ends with many
   chunks empty, and giving each back is a call to the system that would
   lengthen that pause by hundreds of them (cycle.c) */
void chunk_give_later(VM *vm, Chunk *c) {
    if (c->huge) { chunk_give(vm, c); return; }
    free(c->lines);
    c->lines = NULL;
    c->next = vm->gc.pool;
    vm->gc.pool = c;
    vm->gc.pooled++;
}
void pool_trim(VM *vm, size_t most) {
    size_t keep = pool_keep(vm);
    for (; most && vm->gc.pooled > keep + 1; most--) {
        Chunk *c = vm->gc.pool;
        vm->gc.pool = c->next;
        vm->gc.pooled--;
        chunk_release(vm, c);
    }
}

void chunk_append(VM *vm, Chunk *c) {
    if (vm->gc.last) vm->gc.last->next = c;
    else vm->gc.first = c;
    vm->gc.last = c;
}

void heap_chunks_release(VM *vm) {
    logs_release(vm);
    snapshot_release(vm);
    /* (a slot goes with its range) */
    for (Chunk *c = vm->gc.first, *n; c; c = n) { n = c->next; free(c->lines); if (!c->slot) sys_mem_release(c, c->size); }
    for (Chunk *c = vm->gc.pool, *n; c; c = n) { n = c->next; if (!c->slot) sys_mem_release(c, c->size); }
    los_release(vm);
    if (vm->gc.nursery && !vm->gc.nursery_slots) sys_mem_release(vm->gc.nursery, vm->gc.nursery->size);
    ranges_release(vm);
    vm->gc.first = vm->gc.last = vm->gc.pool = vm->gc.nursery = NULL;
    vm->gc.nursery_slots = 0;
    free(vm->gc.pieces);
    vm->gc.pieces = NULL;
    vm->gc.pieces_cap = vm->gc.npieces = vm->gc.next_piece = 0;
    vm->gc.left_used = 0;
    FOR_WORKERS(vm, w) w->piece = 0;
    vm->gc.pooled = 0;
    free(vm->gc.born);
    free(vm->gc.queue);
    free(vm->gc.gray);   /* the low-pause collector's cycle's (cycle.c) */
    vm->gc.gray = NULL;
    vm->gc.gray_part = NULL;
    vm->gc.ngray = vm->gc.gray_cap = 0;
    free(vm->gc.gray_parts);
    vm->gc.gray_parts = NULL;
    vm->gc.ngray_parts = vm->gc.gray_parts_cap = 0;
    free(vm->gc.gray_fibers);
    vm->gc.gray_fibers = NULL;
    vm->gc.ngray_fibers = vm->gc.gray_fibers_cap = 0;
    vm->gc.marking = 0;
    free(vm->gc.segs);
    free(vm->gc.begins);
    vm->gc.begins = NULL;
    gc_seen_free(vm->seen);   /* the stack's summary (copy.c; the first fiber's: fibers_release) */
    vm->gc.born = vm->gc.queue = NULL;
    free(vm->gc_huge);
    vm->gc_huge = NULL;
    vm->gc_nhuge = vm->gc_huge_cap = 0;
    free(vm->eq_tails);   /* equality's (runtime.c) */
    vm->eq_tails = NULL;
    vm->eq_ntails = vm->eq_tails_cap = 0;
    vm->gc.segs = NULL;
    vm->gc.nborn = vm->gc.born_cap = vm->gc.nqueue = vm->gc.queue_cap = vm->gc.nsegs = vm->gc.segs_cap = 0;
    /* the mark-region space's lists of blocks (immix.c) */
    free(vm->gc.ix_recycle);
    free(vm->gc.ix_free);
    vm->gc.ix_recycle = vm->gc.ix_free = NULL;
    vm->gc.ix_nrecycle = vm->gc.ix_recycle_cap = vm->gc.ix_recycle_at = vm->gc.ix_nfree = vm->gc.ix_free_cap = 0;
    vm->gc.ix_cursor = vm->gc.ix_limit = vm->gc.ix_block = vm->gc.ix_ocursor = vm->gc.ix_olimit = NULL;
    /* the segregated space's lists of blocks and its classes (segfit.c) */
    for (int k = 0; k < SF_CLASSES; k++) {
        free(vm->gc.sf[k].list);
        vm->gc.sf[k].list = NULL;
        vm->gc.sf[k].block = NULL;
        vm->gc.sf[k].n = vm->gc.sf[k].cap = vm->gc.sf[k].at = 0;
    }
    free(vm->gc.sf_free);
    free(vm->gc.sf_class_of);
    vm->gc.sf_free = NULL;
    vm->gc.sf_class_of = NULL;
    vm->gc.sf_nfree = vm->gc.sf_free_cap = 0;
    vm->gc.sf_bump = vm->gc.sf_bump_limit = NULL;
    vm->alloc.from = NULL;
    vm->alloc.size = vm->alloc.used = vm->alloc_room = 0;
    vm_alloc_limit(vm);
    vm_view(vm);
}

/* The fast paths bump alloc.used against alloc.size. With a nursery, the
   room of the worker's piece of it. With none, the room of the last chunk, and no more than the heap's
   size leaves for it, so that where a collection is due they leave for the
   slow path as they did when the heap was one semispace of that size
   (runtime/heap.c, vm_alloc). The census VM counts the heap's size by the
   stock sizes, which alloc does not hold: it interprets alone, and
   vm_alloc asks it of every allocation. */
void alloc_view(VM *vm) {
    if (vm->gc.nursery) { nursery_view(vm); return; }
    Chunk *c = vm->gc.last;
    vm->alloc.from = chunk_payload(c);
    vm->alloc.used = c->used;
    size_t room = chunk_room(c);
#ifndef RUNE_CENSUS
    size_t left = vm->gc.size > vm->gc.closed ? vm->gc.size - vm->gc.closed : 0;
    if (left < room) room = left < c->used ? c->used : left;
#endif
    vm->alloc.size = vm->alloc_room = room;
    vm_alloc_limit(vm);
}

void alloc_emptied(VM *vm) {
    if (vm->gc.nursery) nursery_emptied(vm);
    else FOR_WORKERS(vm, w) w->alloc.used = w->young_boxes = 0;
}

void heap_view(const VM *vm, View *view) {
    view->young_from = vm->gc.nursery ? chunk_payload(vm->gc.nursery) : NULL;
    view->young_size = vm->gc.nursery ? vm->gc.nursery_size : 0;
    view->marking = (vm->gc.marking && (!worlds(vm) || vm->gc.cycle_cafs) ? MARKING_CYCLE : 0) | (among(vm) ? MARKING_LOGS : 0);
}

Obj *alloc_next(VM *vm, size_t size, int fields, int may_fail) {
    /* the chunks first, so that a refusal (vm_try_alloc's) changes nothing */
    Chunk *run = NULL;
    if (size > CHUNK_ROOM) {
        run = may_fail ? chunk_try(vm, size, CHUNK_OLD, fields) : chunk_take(vm, size, CHUNK_OLD, fields);
        if (!run) return NULL;
    }
    Chunk *next = may_fail ? chunk_try(vm, 0, CHUNK_OLD, 1) : chunk_take(vm, 0, CHUNK_OLD, 1);
    if (!next) {
        if (run) chunk_give(vm, run);
        return NULL;
    }
    vm->gc.last->used = vm->alloc.used;
    vm->gc.closed += vm->alloc.used;
    if (run) {
        /* a run of its own, closed as soon as it holds the object, and a
           chunk after it for the objects that follow */
        run->used = size;
        chunk_append(vm, run);
        vm->gc.closed += size;
        chunk_append(vm, next);
        alloc_view(vm);
        return (Obj *)chunk_payload(run);
    }
    chunk_append(vm, next);
    alloc_view(vm);
    Obj *o = (Obj *)vm->alloc.from;
    vm->alloc.used = size;
    return o;
}


/* ---- images (runtime/image.c) ---- */

/* The run of objects an image holds: the old space's chunks in their order,
   then the large objects, then the nursery's; a chunk's base is its first
   object's offset, a large object's chunk's its first object's. */
/* a non-moving chunk's lines: for each 64 bytes, the offset from the
   chunk's base of the first object that begins there or after, so that
   heap_offset_of walks the bits of one line */
static void number_lines(VM *vm, Chunk *c) {
    size_t nlines = c->size >> 6, next = 0;
    if (!c->lines && !(c->lines = malloc(nlines * sizeof *c->lines))) vm_no_memory(vm, NULL);
    uint32_t off = 0;
    for (size_t at = chunk_bits_next(c, 0); at != CHUNK_END; ) {
        size_t size = obj_size((Obj *)(chunk_payload(c) + at));
        for (size_t line = (c->payload + at) >> 6; next <= line; next++) c->lines[next] = off;
        off += (uint32_t)size;
        at = chunk_bits_next(c, at + size);
    }
    for (; next < nlines; next++) c->lines[next] = off;
}

void heap_number(VM *vm) {
    uint64_t base = 0;
    for (Chunk *c = heap_first(vm); c; c = c->next) {
        c->base = base;
        base += chunk_used(vm, c);
        if (c->kind == CHUNK_MARK) number_lines(vm, c);
    }
    Chunk *last_los = NULL;
    for (Obj *o = los_first(vm); o; o = los_next(vm, o)) {
        if (chunk_of(o) != last_los) { last_los = chunk_of(o); last_los->base = base; }
        base += obj_size_huge(o);
    }
    nursery_number(vm, base);
}

/* the image is written: the lines given back */
void heap_numbered(VM *vm) {
    for (Chunk *c = vm->gc.first; c; c = c->next) {
        free(c->lines);
        c->lines = NULL;
    }
}

uint64_t heap_offset_of(VM *vm, const void *p) {
    if (heap_is_young(vm, p)) return nursery_offset_of(vm, p);
    Chunk *c = chunk_of(p);
    if (c->kind == CHUNK_MARK) {
        /* its line's first object's offset, and the objects of the line before it */
        size_t off = (size_t)((const char *)p - (const char *)c);
        uint64_t at = c->base + c->lines[off >> 6];
        for (size_t o = chunk_bits_next(c, (off & ~(size_t)63) - c->payload); o != CHUNK_END && c->payload + o < off; ) {
            size_t size = obj_size((Obj *)(chunk_payload(c) + o));
            at += size;
            o = chunk_bits_next(c, o + size);
        }
        return at;
    }
    if (c->kind != CHUNK_LOS) return c->base + (uint64_t)((const char *)p - chunk_payload(c));
    /* a large object: its chunk's base and the objects that begin before it in the chunk */
    uint64_t at = c->base;
    const uint16_t *units = chunk_units(c);
    size_t u = (size_t)((const char *)p - chunk_payload(c)) >> GC_UNIT_SHIFT;
    for (size_t v = 0; v < u; v++)
        if (units[v] == v) at += obj_size_huge((Obj *)(chunk_payload(c) + (v << GC_UNIT_SHIFT)));
    return at;
}

/* Read back: the heap of the image's size, empty, for a run of `used` bytes,
   with the nursery the VM was given (vm->gc.nursery_size, set before); 0
   where there is no memory for it */
int heap_read_begin(VM *vm, size_t size, size_t used) {
    size_t nursery = vm->gc.nursery_size;
    heap_chunks_release(vm);
    vm->gc.begins = calloc(used / 64 + 1, 1);
    if (!vm->gc.begins) return 0;
    vm->gc.size = size;
    vm->gc.closed = 0;
    vm->gc.los_bytes = 0;
    vm_frames_mark_low(vm, 0);   /* the frames read after it are scanned whole by the first minor collection */
    chunk_append(vm, chunk_take(vm, 0, CHUNK_OLD, 1));
    nursery_start(vm, nursery);
    vm->alloc.used = 0;
    return 1;
}

/* the place the run continues at, for heap_relocate: base is the offset
   of the next object read, at its place */
static void read_segment(VM *vm, uint64_t base, char *at) {
    if (vm->gc.nsegs == vm->gc.segs_cap) {
        size_t cap = vm->gc.segs_cap ? 2 * vm->gc.segs_cap : 64;
        HeapSeg *s = realloc(vm->gc.segs, cap * sizeof *s);
        if (!s) vm_no_memory(vm, NULL);
        vm->gc.segs = s;
        vm->gc.segs_cap = cap;
    }
    vm->gc.segs[vm->gc.nsegs].base = base;
    vm->gc.segs[vm->gc.nsegs].at = at;
    vm->gc.segs[vm->gc.nsegs].len = 0;
    vm->gc.nsegs++;
}

/* The next object of the image's run, of bytes, all of them old, with
   fields or not: after the last, or in a chunk of its own where it does not
   fit, or, where there is a nursery, in the large-object space when it is
   large. Each takes its segment of the run. */
Obj *heap_read_take(VM *vm, size_t bytes, int fields) {
    HeapSeg *s = vm->gc.nsegs ? &vm->gc.segs[vm->gc.nsegs - 1] : NULL;
    uint64_t base = s ? s->base + s->len : 0;
    Obj *o;
    vm->gc.begins[(size_t)(base >> 6)] |= (uint8_t)(1u << (base >> 3 & 7));
    if (vm->gc.nursery && bytes >= vm->gc.los_min) {
        o = los_alloc(vm, bytes, fields);
        read_segment(vm, base, (char *)o);
    } else if (vm->gc.old_kind != OLD_COPY) {
        o = vm->gc.old_kind == OLD_SEGFIT ? segfit_bump(vm, bytes) : old_place(vm, bytes);
        if (!s || s->at + s->len != (char *)o) read_segment(vm, base, (char *)o);
    } else {
        Chunk *c = vm->gc.last;
        if (bytes > chunk_room(c) - c->used) {
            if (!vm->gc.nursery) vm->gc.closed += c->used;
            c = chunk_take(vm, bytes > CHUNK_ROOM ? bytes : 0, CHUNK_OLD, fields);
            chunk_append(vm, c);
            if (bytes > CHUNK_ROOM) {
                /* a run holds one object: the next goes into a chunk after it */
                c->used = bytes;
                vm->gc.closed += bytes;
                chunk_append(vm, chunk_take(vm, 0, CHUNK_OLD, 1));
                read_segment(vm, base, chunk_payload(c));
                vm->gc.segs[vm->gc.nsegs - 1].len = bytes;
                return (Obj *)chunk_payload(c);
            }
        }
        o = (Obj *)(chunk_payload(c) + c->used);
        if (!s || s->at + s->len != (char *)o) read_segment(vm, base, (char *)o);
        if (vm->gc.nursery) {
            /* with a nursery every chunk of the old space is closed, the last too */
            chunk_note(c, c->used, bytes);
            vm->gc.closed += bytes;
        }
        c->used += bytes;
    }
    vm->gc.segs[vm->gc.nsegs - 1].len += bytes;
    return o;
}

/* ---- relocation, for an image of the VM (runtime/image.c) ---- */

/* The heap and every root were read with each pointer the offset of its
   object in the image's run, plus old_base (so that none is 0): each is
   turned into where that object is now, found among the segments of the
   run by their bases. A pointer to no object's beginning makes the image
   unsound (0). */
typedef struct Reloc {
    VM *vm;
    uint64_t total;      /* the bytes of the run */
    uintptr_t old_base;
} Reloc;

static Obj *relocate_obj(Reloc *r, Obj *o) {
    uint64_t at = (uint64_t)((uintptr_t)o - r->old_base);
    HeapSeg *segs = r->vm->gc.segs;
    size_t n = r->vm->gc.nsegs;
    if ((uintptr_t)o < r->old_base || at >= r->total || !n || (at & 7) || !(r->vm->gc.begins[(size_t)(at >> 6)] >> (at >> 3 & 7) & 1)) {
        r->vm->gc.reloc_ok = 0;
        return NULL;
    }
    size_t lo = 0, hi = n;
    while (hi - lo > 1) {
        size_t mid = lo + (hi - lo) / 2;
        if (segs[mid].base <= at) lo = mid; else hi = mid;
    }
    if (at - segs[lo].base >= segs[lo].len) { r->vm->gc.reloc_ok = 0; return NULL; }
    return (Obj *)(segs[lo].at + (size_t)(at - segs[lo].base));
}

static void relocate_value(Reloc *r, Value *v) {
    if (val_is_ptr(*v)) *v = mk_ptr(relocate_obj(r, val_ptr(*v)));
}

static int points_to(Value v, int kind) { return val_is_ptr(v) && obj_kind(val_ptr(v)) == kind; }
/* Whether an object, its fields placed, is one that the code of every
   engine may take it for by its kind alone: a closure's and a suspension's
   first field a function of the program; what a partial application holds
   and what it still wants as many as its closure's parameters, which are no
   more than its function's locals; an exception's constructor and that
   one's name what they are said to be, and no indirection to another. What
   type a field is otherwise is the program's affair, as the operands of its
   instructions are (docs/bytecode.md, What is trusted). */
static int object_sound(const VM *vm, const Obj *o) {
    const Program *p = &vm->prog;
    const Value *f = obj_fields_c(o);
    switch (obj_kind(o)) {
    case K_CLOSURE: {
        if (!val_is_imm(f[0])) return 0;
        int64_t w = val_imm(f[0]);
        if (w >= 0) return w < (int64_t)p->nfuncs && obj_contag(o) <= 1;
        if (w == -1) {   /* a partial application, in both instruction sets */
            if (obj_len(o) < 3 || obj_contag(o) < 1 || !points_to(f[1], K_CLOSURE)) return 0;
            const Obj *c = val_ptr(f[1]);
            const Value of = obj_fields_c(c)[0];
            return val_is_imm(of) && val_imm(of) != -1
                   && (uint64_t)obj_contag(o) + obj_len(o) - 2 == (obj_contag(c) ? obj_contag(c) : 1u);
        }
        int64_t fi = CLOSURE_NARY(w);
        return fi < (int64_t)p->nfuncs && obj_contag(o) >= 2 && obj_contag(o) <= p->funcs[fi].nlocals;
    }
    case K_THUNK:
        return !thunk_unevaluated(obj_contag(o)) || (val_is_imm(f[0]) && val_imm(f[0]) >= 0 && val_imm(f[0]) < (int64_t)p->nfuncs);
    case K_IND: return !points_to(f[0], K_IND);
    case K_EXN: return points_to(f[0], K_EXNCON);
    case K_EXNCON: return points_to(f[0], K_STRING);
    default: return 1;
    }
}

/* the fields of one object, which must be one */
static int relocate_fields(Reloc *r, Obj *o, size_t room) {
    if (room < OBJ_HEADER_SIZE || obj_kind(o) < K_TUPLE || obj_kind(o) > K_LAST || obj_kind(o) == K_FORWARD) return 0;
    size_t size = obj_size_huge(o);
    if (size > room) return 0;
    if (obj_has_fields(o)) {
        Value *f = obj_fields(o);
        for (uint64_t i = 0, n = obj_length(o); i < n; i++) relocate_value(r, &f[i]);
        return r->vm->gc.reloc_ok && object_sound(r->vm, o);
    }
    return 1;
}

int heap_relocate(VM *vm, uintptr_t old_base) {
    Reloc r = { vm, 0, old_base };
    if (vm->gc.nsegs) r.total = vm->gc.segs[vm->gc.nsegs - 1].base + vm->gc.segs[vm->gc.nsegs - 1].len;
    vm->gc.reloc_ok = 1;
    for (size_t k = 0; k < vm->gc.nsegs && vm->gc.reloc_ok; k++) {
        HeapSeg *s = &vm->gc.segs[k];
        for (size_t at = 0; vm->gc.reloc_ok && at < s->len; ) {
            Obj *o = (Obj *)(s->at + at);
            if (!relocate_fields(&r, o, s->len - at)) return 0;
            at += obj_size_huge(o);
        }
    }
    /* every slot of the stack, dead registers too: they are values still */
    for (size_t i = 0; i < vm->sp; i++) relocate_value(&r, &vm->stack[i]);
#define RELOCATE_VALUE(v) relocate_value(&r, (v))
#define RELOCATE_OBJ(o) (*(o) = relocate_obj(&r, *(o)))
    OTHER_ROOTS(vm, RELOCATE_VALUE, RELOCATE_OBJ);
    /* the one fiber's own (gc_fiber_values) */
    Fiber *f = vm->fiber;
    RELOCATE_VALUE(&f->object); RELOCATE_VALUE(&f->local); RELOCATE_VALUE(&f->value); RELOCATE_VALUE(&f->wait);
#undef RELOCATE_VALUE
#undef RELOCATE_OBJ
    free(vm->gc.segs);
    free(vm->gc.begins);
    vm->gc.segs = NULL;
    vm->gc.begins = NULL;
    vm->gc.nsegs = vm->gc.segs_cap = 0;
    return vm->gc.reloc_ok;
}

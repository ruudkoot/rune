/* The heap's chunks (runtime/gc/gc.h): taken from the system aligned to
   their size, given back to a pool that the next collection takes from (so
   that its pages are not faulted in again, as the semispace kept between
   collections once did), and listed in the order they were filled. */
#include "gc/gc.h"
#include "sys/sys.h"
#include <string.h>

static void out_of_memory(void) {
    fprintf(stderr, "runevm: out of memory\n");
    exit(2);
}

/* Object ownership is recovered by masking its header to CHUNK_SIZE.
   Tables proportional to a very large mapping must not push that header
   into a later chunk. Keep the barrier's cards and dirty bytes in front;
   put the other tables after the usable payload in those mappings. The
   barrier's fixed card offset and dirty_at stay the same. */
/* (0 where the front tables would pass the first CHUNK_SIZE bytes: no
   chunk of that size can be laid out, chunk_size_for) */
static size_t payload_start(size_t size) {
    if (CHUNK_PAYLOAD(size) < CHUNK_SIZE) return CHUNK_PAYLOAD(size);
    size_t prefix = (GC_CARDS + (size >> GC_CARD_SHIFT) + (size >> GC_BLOCK_SHIFT) + 4095) & ~(size_t)4095;
    return prefix < CHUNK_SIZE ? prefix : 0;
}

/* (0 where a chunk of that size has no room: its prefix does not fit, or
   its tables at the end leave none) */
static size_t payload_room(size_t size) {
    size_t prefix = payload_start(size);
    if (!prefix) return 0;
    if (CHUNK_PAYLOAD(size) < CHUNK_SIZE) return size - prefix;
    /* Eight bytes cover the alignment before the object-start bitmap. */
    size_t tail = 2 * (size >> GC_CARD_SHIFT) + 3 * (size >> GC_UNIT_SHIFT) + 8
                + 2 * (size >> 6) + 8 * (size >> IX_BLOCK_SHIFT);
    if (tail > size || ((size - tail) & ~(size_t)4095) < prefix) return 0;
    return ((size - tail) & ~(size_t)4095) - prefix;
}

/* The size of the chunk an object of bytes is put in: CHUNK_SIZE, or, for
   one of more than half a chunk, a mapping of its own as large as it and
   its tables need, by 64 KiB (Windows' granule), aligned as a chunk is so
   that its pointer masks to it -- an object of more than half a chunk would
   leave the rest of a whole one unused (D5). 0 where no chunk can hold it:
   its tables would pass the first CHUNK_SIZE bytes, which a header's
   address is masked to (chunk_of), or a table's offset 32 bits (Chunk) --
   the largest object, 1,014,845,440 bytes with its header on every width.
   Worked out from the size alone, so that a request can be refused before
   anything is done (vm_try_alloc). */
size_t chunk_size_for(size_t bytes) {
    if (bytes <= CHUNK_ROOM / 2) return CHUNK_SIZE;
    const size_t grain = (size_t)64 << 10;
    if (bytes > SIZE_MAX / 2) return 0;
    size_t size = (bytes + CHUNK_PAYLOAD(CHUNK_SIZE) + grain - 1) & ~(grain - 1);
    while (payload_room(size) < bytes) {
        if (!payload_start(size) || size > UINT32_MAX - grain) return 0;
        size += grain;
    }
    return size > UINT32_MAX ? 0 : size;
}

/* the header and tables of a chunk of size bytes, for its first use (the
   system's memory is zero, so its tables are clear); a size chunk_size_for
   gave */
static void chunk_layout(Chunk *c, size_t size) {
    c->size = size;
    c->payload = (uint32_t)payload_start(size);
    c->capacity = payload_room(size);
    c->dirty_at = (uint32_t)(GC_CARDS + (size >> GC_CARD_SHIFT));
    c->cross_at = (uint32_t)(CHUNK_PAYLOAD(size) < CHUNK_SIZE
        ? c->dirty_at + (size >> GC_BLOCK_SHIFT) : c->payload + c->capacity);
    c->units_at = (uint32_t)(c->cross_at + 2 * (size >> GC_CARD_SHIFT));
    c->marks_at = (uint32_t)(c->units_at + 2 * (size >> GC_UNIT_SHIFT));
    c->bits_at = (uint32_t)((c->marks_at + (size >> GC_UNIT_SHIFT) + 7) & ~(size_t)7);
    c->lines_at = (uint32_t)(c->bits_at + (size >> 6));
    c->blocks_at = (uint32_t)(c->lines_at + (size >> IX_LINE_SHIFT));
}

/* chunk_take's, NULL where there is none: an object too large for any
   chunk, or a mapping the system refuses -- nothing taken from the pool,
   nothing mapped (a request's, vm_try_alloc) */
Chunk *chunk_try(VM *vm, size_t bytes, int kind) {
    Chunk *c;
    if (bytes <= CHUNK_ROOM / 2 && vm->gc.pool) {
        c = vm->gc.pool;
        vm->gc.pool = c->next;
        vm->gc.pooled--;
        /* the tables of its last use cleared: the cards, the dirty bytes,
           the crossing map, the units and their marks (the bits are their
           user's, mark.c) */
        memset((char *)c + GC_CARDS, 0, c->bits_at - GC_CARDS);
    } else {
        size_t size = chunk_size_for(bytes);
        if (!size) return NULL;
        c = sys_mem_reserve(size, CHUNK_SIZE, vm->gc.hint);
        if (!c) return NULL;
        vm->gc.hint = (char *)c + size;
        chunk_layout(c, size);
    }
    /* A copying-space run holds one object. Its alignment slack must not
       accept another header beyond the first CHUNK_SIZE bytes. */
    if (kind == CHUNK_OLD && bytes > CHUNK_ROOM) c->capacity = bytes;
    c->next = NULL;
    c->used = 0;
    c->base = 0;
    c->kind = (uint32_t)kind;
    c->units_free = 0;
    return c;
}

Chunk *chunk_take(VM *vm, size_t bytes, int kind) {
    Chunk *c = chunk_try(vm, bytes, kind);
    if (!c) out_of_memory();
    return c;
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
   semispace kept between collections held. A run of chunks goes back to
   the system, being of a size the next may not want. */
void chunk_give(VM *vm, Chunk *c) {
    free(c->lines);
    c->lines = NULL;
    if (c->size == CHUNK_SIZE && vm->gc.pooled <= pool_keep(vm)) {
        c->next = vm->gc.pool;
        vm->gc.pool = c;
        vm->gc.pooled++;
    } else sys_mem_release(c, c->size);
}

/* The same into the pool whatever it holds, to go back to the system a few
   at a time (pool_trim): the low-pause collector's cycle ends with many
   chunks empty, and giving each back is a call to the system that would
   lengthen that pause by hundreds of them (cycle.c) */
void chunk_give_later(VM *vm, Chunk *c) {
    if (c->size != CHUNK_SIZE) { chunk_give(vm, c); return; }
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
        sys_mem_release(c, c->size);
    }
}

void chunk_append(VM *vm, Chunk *c) {
    if (vm->gc.last) vm->gc.last->next = c;
    else vm->gc.first = c;
    vm->gc.last = c;
}

void heap_chunks_release(VM *vm) {
    for (Chunk *c = vm->gc.first, *n; c; c = n) { n = c->next; free(c->lines); sys_mem_release(c, c->size); }
    for (Chunk *c = vm->gc.pool, *n; c; c = n) { n = c->next; sys_mem_release(c, c->size); }
    los_release(vm);
    if (vm->gc.nursery) sys_mem_release(vm->gc.nursery, vm->gc.nursery->size);
    vm->gc.first = vm->gc.last = vm->gc.pool = vm->gc.nursery = NULL;
    vm->gc.pooled = 0;
    free(vm->gc.born);
    free(vm->gc.queue);
    free(vm->gc.gray);   /* the low-pause collector's cycle's (cycle.c) */
    vm->gc.gray = NULL;
    vm->gc.gray_part = NULL;
    vm->gc.ngray = vm->gc.gray_cap = 0;
    vm->gc.marking = 0;
    free(vm->gc.segs);
    free(vm->gc.stack_roots);   /* the stack's summary (copy.c) */
    free(vm->gc.stack_aside);
    vm->gc.stack_roots = vm->gc.stack_aside = NULL;
    vm->gc.stack_words = vm->gc.stack_valid = vm->gc.stack_aside_valid = vm->gc.stack_low = 0;
    vm->gc.born = vm->gc.queue = NULL;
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
    vm->alloc.size = vm->alloc.used = 0;
    vm_alloc_limit(vm);
}

/* The fast paths bump alloc.used against alloc.size. With a nursery, its
   room. With none, the room of the last chunk, and no more than the heap's
   size leaves for it, so that where a collection is due they leave for the
   slow path as they did when the heap was one semispace of that size
   (runtime/heap.c, vm_alloc). The census VM counts the heap's size by the
   stock sizes, which alloc does not hold: it interprets alone, and
   vm_alloc asks it of every allocation. */
void alloc_view(VM *vm) {
    if (vm->gc.nursery) {
        vm->alloc.from = chunk_payload(vm->gc.nursery);
        vm->alloc.size = vm->gc.nursery_size;
        vm_alloc_limit(vm);
        return;
    }
    Chunk *c = vm->gc.last;
    vm->alloc.from = chunk_payload(c);
    vm->alloc.used = c->used;
    size_t room = chunk_room(c);
#ifndef RUNE_CENSUS
    size_t left = vm->gc.size > vm->gc.closed ? vm->gc.size - vm->gc.closed : 0;
    if (left < room) room = left < c->used ? c->used : left;
#endif
    vm->alloc.size = room;
    vm_alloc_limit(vm);
}

Obj *alloc_next(VM *vm, size_t size, int may_fail) {
    /* the run first, so that a refusal (vm_try_alloc's) changes nothing */
    Chunk *run = NULL;
    if (size > CHUNK_ROOM) {
        run = may_fail ? chunk_try(vm, size, CHUNK_OLD) : chunk_take(vm, size, CHUNK_OLD);
        if (!run) return NULL;
    }
    vm->gc.last->used = vm->alloc.used;
    vm->gc.closed += vm->alloc.used;
    if (run) {
        /* a run of its own, closed as soon as it holds the object, and a
           chunk after it for the objects that follow */
        run->used = size;
        chunk_append(vm, run);
        vm->gc.closed += size;
        chunk_append(vm, chunk_take(vm, 0, CHUNK_OLD));
        alloc_view(vm);
        return (Obj *)chunk_payload(run);
    }
    chunk_append(vm, chunk_take(vm, 0, CHUNK_OLD));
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
static void number_lines(Chunk *c) {
    size_t nlines = c->size >> 6, next = 0;
    if (!c->lines && !(c->lines = malloc(nlines * sizeof *c->lines))) out_of_memory();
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
        if (c->kind == CHUNK_MARK) number_lines(c);
    }
    Chunk *last_los = NULL;
    for (Obj *o = los_first(vm); o; o = los_next(vm, o)) {
        if (chunk_of(o) != last_los) { last_los = chunk_of(o); last_los->base = base; }
        base += obj_size(o);
    }
    if (vm->gc.nursery) vm->gc.nursery->base = base;
}

uint64_t heap_offset_of(VM *vm, const void *p) {
    if (gc_in_nursery(vm, p)) return vm->gc.nursery->base + (uint64_t)((const char *)p - vm->alloc.from);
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
        if (units[v] == v) at += obj_size((Obj *)(chunk_payload(c) + (v << GC_UNIT_SHIFT)));
    return at;
}

/* Read back: the heap of the image's size, empty, with the nursery the VM
   was given (vm->gc.nursery_size, set before) */
void heap_read_begin(VM *vm, size_t size) {
    size_t nursery = vm->gc.nursery_size;
    heap_chunks_release(vm);
    vm->gc.size = size;
    vm->gc.closed = 0;
    vm->gc.los_bytes = 0;
    vm_frames_mark_low(vm, 0);   /* the frames read after it are scanned whole by the first minor collection */
    chunk_append(vm, chunk_take(vm, 0, CHUNK_OLD));
    nursery_start(vm, nursery);
    vm->alloc.used = 0;
}

/* the place the run continues at, for heap_relocate: base is the offset
   of the next object read, at its place */
static void read_segment(VM *vm, uint64_t base, char *at) {
    if (vm->gc.nsegs == vm->gc.segs_cap) {
        size_t cap = vm->gc.segs_cap ? 2 * vm->gc.segs_cap : 64;
        HeapSeg *s = realloc(vm->gc.segs, cap * sizeof *s);
        if (!s) out_of_memory();
        vm->gc.segs = s;
        vm->gc.segs_cap = cap;
    }
    vm->gc.segs[vm->gc.nsegs].base = base;
    vm->gc.segs[vm->gc.nsegs].at = at;
    vm->gc.segs[vm->gc.nsegs].len = 0;
    vm->gc.nsegs++;
}

/* The next object of the image's run, of bytes, all of them old: after the
   last, or in a chunk of its own where it does not fit, or, where there is
   a nursery, in the large-object space when it is large. Each takes its
   segment of the run. */
Obj *heap_read_take(VM *vm, size_t bytes) {
    HeapSeg *s = vm->gc.nsegs ? &vm->gc.segs[vm->gc.nsegs - 1] : NULL;
    uint64_t base = s ? s->base + s->len : 0;
    Obj *o;
    if (vm->gc.nursery && bytes >= vm->gc.los_min) {
        o = los_alloc(vm, bytes);
        read_segment(vm, base, (char *)o);
    } else if (vm->gc.old_kind != OLD_COPY) {
        o = vm->gc.old_kind == OLD_SEGFIT ? segfit_bump(vm, bytes) : old_place(vm, bytes);
        if (!s || s->at + s->len != (char *)o) read_segment(vm, base, (char *)o);
    } else {
        Chunk *c = vm->gc.last;
        if (bytes > chunk_room(c) - c->used) {
            if (!vm->gc.nursery) vm->gc.closed += c->used;
            c = chunk_take(vm, bytes > CHUNK_ROOM ? bytes : 0, CHUNK_OLD);
            chunk_append(vm, c);
            if (bytes > CHUNK_ROOM) {
                /* a run holds one object: the next goes into a chunk after it */
                c->used = bytes;
                vm->gc.closed += bytes;
                chunk_append(vm, chunk_take(vm, 0, CHUNK_OLD));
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
   run by their bases. A pointer past the run makes the image unsound (0). */
typedef struct Reloc {
    VM *vm;
    uint64_t total;      /* the bytes of the run */
    uintptr_t old_base;
} Reloc;

static Obj *relocate_obj(Reloc *r, Obj *o) {
    uint64_t at = (uint64_t)((uintptr_t)o - r->old_base);
    HeapSeg *segs = r->vm->gc.segs;
    size_t n = r->vm->gc.nsegs;
    if ((uintptr_t)o < r->old_base || at >= r->total || !n) { r->vm->gc.reloc_ok = 0; return NULL; }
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

/* the fields of one object, which must be one */
static int relocate_fields(Reloc *r, Obj *o, size_t room) {
    if (room < OBJ_HEADER_SIZE || obj_kind(o) < K_TUPLE || obj_kind(o) > K_LAST || obj_kind(o) == K_FORWARD) return 0;
    size_t size = obj_size(o);
    if (size > room) return 0;
    if (obj_has_fields(o)) {
        Value *f = obj_fields(o);
        for (uint32_t i = 0; i < obj_len(o); i++) relocate_value(r, &f[i]);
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
            at += obj_size(o);
        }
    }
    /* every slot of the stack, dead registers too: they are values still */
    for (size_t i = 0; i < vm->sp; i++) relocate_value(&r, &vm->stack[i]);
#define RELOCATE_VALUE(v) relocate_value(&r, (v))
#define RELOCATE_OBJ(o) (*(o) = relocate_obj(&r, *(o)))
    OTHER_ROOTS(vm, RELOCATE_VALUE, RELOCATE_OBJ);
#undef RELOCATE_VALUE
#undef RELOCATE_OBJ
    free(vm->gc.segs);
    vm->gc.segs = NULL;
    vm->gc.nsegs = vm->gc.segs_cap = 0;
    return vm->gc.reloc_ok;
}

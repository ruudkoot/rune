/* The minor collection of a program with several workers
   (docs/runtime.md, Workers; the concurrent-runtime roadmap's M17, D39),
   done by the collectors of gc/collectors.h. The walks over stacks, cards and
   objects are gc/minor_body.h's, as one collector's are (minor.c).

   The mark-region old space (OLD_IMMIX), which is the default, and the
   segregated one (OLD_SEGFIT), --gc low-pause's, are collected so: the others
   have one place where the next object goes, and with them, as with one
   worker, minor.c is the whole collection. What stays
   with who stopped the world: the pins of lazy ML's indirections, the notes
   of the globals that are CAFs, the stack it was running, the globals,
   constants and handles; and before and after, the check, the log, and the
   nursery emptied. */
#include "gc/collectors.h"

#ifdef COLLECT_MANY
#define FIBERS_EACH 16                              /* at most: of few, one (each may be all that there is to a collection) */
#define BLOCKS_EACH (CHUNK_SIZE >> GC_BLOCK_SHIFT)   /* a chunk's; of a huge one as many bytes */
#define FIELDS_EACH 4096

/* ---- the objects of a card, by their bits, which others set meanwhile ---- */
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

/* A young object reached: its copy in the old space */
static Obj *promote(VM *vm, Obj *o) {
    uint64_t was = forward_read(header(o));
    return forward_is(was) ? forward_to(was) : copied(vm, vm->collector, o, was, COPY_MINOR);
}
__attribute__((noinline))
static Value shortcut(VM *vm, Value v, int guard) { return shortcut_of(vm, v, guard, 1); }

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
#define FIELDS_AT_ONCE 512
static void scan_part(VM *vm, Collector *c, Obj *o, uint64_t from, uint64_t to) {
    Value *f = obj_fields(o);
    while (from < to) {
        uint64_t end = to - from > FIELDS_AT_ONCE ? from + FIELDS_AT_ONCE : to;
        if (vm->prog.reruns) for (; from < end; from++) promote_field(vm, &f[from], 1);
        else for (; from < end; from++) promote_field(vm, &f[from], 0);
        looks(vm, c, c->counts.promoted, helps);
    }
}
static void scan_queued(VM *vm, Collector *c) {
    while (c->nqueue > c->oldest) {
        looks(vm, c, c->counts.promoted, helps);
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
/* a worker that was let in, in its own thread (world.c) */
static void helps(VM *vm, int number) {
    Collector *c = vm->shared->world->collectors->of[number];
    if (!collector_joins(c)) return;
    walks_begin(c, vm);
    if (!setjmp(c->out)) { AT(c->walks, AT_JOINED); collects(c->walks, c); }
    walks_end(c, vm);
}

/* ---- the collection ---- */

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
    if (!collects_many(vm)) return 0;
    int most = collectors_begin(vm, SAID_MINOR, g->promoted_last);
    if (!most) return 0;
    Collector *c = all->of[0];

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
    if (!c->invite_at) collectors_invite(vm, c, helps, 0);
    collects(c->walks, c);
    walks_end(c, vm);

    collectors_end(vm, most);
    vm->own->collects = COLLECTS_NOT;
    FOR_WORKERS(vm, k) k->own->touched.n = 0;
    g->nborn = 0;
    return 1;
}
#else
int minor_many(VM *vm) { (void)vm; return 0; }
#endif

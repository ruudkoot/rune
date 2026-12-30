/* The marking of a full collection of a program with several workers
   (docs/runtime.md, Workers; the concurrent-runtime roadmap's M18, D36, D39),
   done by the collectors of gc/collectors.h, inside the stop. It is mark.c's
   in what it reaches and in what becomes of it: a young object is copied into
   the old space, an old one marked where it is, or copied too where its
   block is one of the sparsest, which are to be empty (immix.c), and a
   program with suspensions keeps a global only where live code reaches it
   (caf.c).

   Who does what: an old object is the collector's whose atomic or set its bit
   (mark_sets), a large one, a global, a function's table and a fiber's stack
   the one's whose exchange found it unclaimed (CLAIMS), and one that is
   copied the one's whose copy is its copy (copied). What each of them has found it scans
   itself, the last first, and gives the older half away where another has
   nothing. A stack that has not been walked is among it, and so is a part of
   a long object, so that neither waits for one collector.

   ONE ALONE. An atomic or costs what twenty other instructions do, a fifth
   to a quarter of all that marking an object takes. So while no other has
   been let in (Collector.alone) the bit is set by a plain store. The others
   are asked for before anything is marked where the last full collection
   left as much as --gc-share says, and else once so much has been marked and
   copied; from then on every mark is an atomic one.

   ROUNDS. With the tables of caf.c the closures of the frames that wait are
   taken last, all of them after everything else (caf_late): so there is a
   first round, whose end every collector comes to, and then one for the
   closures, and another where those reached a stack that has some.

   What stays with who stopped the world: the pins of lazy ML's indirections,
   the choice of the blocks that are to be empty, the marks cleared before and
   the sweeps after, the stack that it was running, the globals of a program
   without suspensions, constants and handles, and what comes between two
   rounds. */
#include "gc/collectors.h"

#ifdef COLLECT_MANY
/* what is done with an object: nothing more; or, where the globals are
   reached by the tables, its function's table taken where its code may run,
   before (MODE_TABLES) and after (MODE_LATE) the frames' closures */
enum { MODE_PLAIN, MODE_TABLES, MODE_LATE };

/* ---- an object reached ---- */

/* so many bytes marked in chunk k, in which others mark too */
__attribute__((noinline))
static void tally_counted(Tally *t, Chunk *k) {
    if (t->bytes) __atomic_fetch_add(&t->of->used, t->bytes, __ATOMIC_RELAXED);
    t->of = k;
    t->bytes = 0;
}
static inline void tallied(Collector *c, Chunk *k, size_t size) {
    Tally *t = &c->tallies[((uintptr_t)k / CHUNK_SIZE) % TALLIES];
    if (t->of != k) tally_counted(t, k);
    t->bytes += size;
}
static void large_reached(VM *vm, Collector *c, Obj *o) {
    if (CLAIMS(los_marks(o), 1) && obj_has_fields(o)) queued(vm, c, o);
}
/* o, whose header was `was`: where it is from here on. An old object of a
   block that is to be empty (Immix's alone) is copied as a young one is. Its own mark is
   never set, so whoever comes to it again finds by its header where it went;
   its fields stay as they were, for who copies it too and is late */
static inline Obj *reached(VM *vm, Collector *c, Obj *o, uint64_t was) {
    if (heap_is_young(vm, o)) return forward_is(was) ? forward_to(was) : copied(vm, c, o, was, COPY_YOUNG);
    Chunk *k = chunk_of(o);
    if (k->kind == CHUNK_LOS) { large_reached(vm, c, o); return o; }
    size_t off = (size_t)((char *)o - (char *)k);
    uint64_t *word = &chunk_bits(k)[off >> 9], bit = (uint64_t)1 << (off >> 3 & 63);
    if (mark_there(word, bit)) return o;
    if (!c->cells && chunk_blocks(k)[off >> IX_BLOCK_SHIFT].candidate) return forward_is(was) ? forward_to(was) : copied(vm, c, o, was, COPY_OLD);
    AT_OBJECT(vm, c, AT_MARKS, o);
    if (!(c->alone ? mark_alone(word, bit) : mark_sets(word, bit))) { c->lost++; return o; }
    const Obj h = header_of(was);
    size_t size = obj_size(&h);
    if (!c->cells) lines_marked(k, off, size);
    tallied(c, k, size);
    c->closed += size;
    c->counts.objects++;
    if (obj_kind(&h) == K_REAL || obj_kind(&h) == K_BOX) c->old_boxes += size;
    if (obj_has_fields(&h)) queued(vm, c, o);
    return o;
}
__attribute__((noinline))
static Value shortcut(VM *vm, Value v, int guard) { return shortcut_of(vm, v, guard, 0); }

__attribute__((always_inline))
static inline void mark_field(VM *vm, Collector *c, Value *v, int guard) {
    const Value was = SLOT_READ(v);
    if (!val_is_ptr(was)) return;
    Value is = was;
    uint64_t word = forward_read(header(val_ptr(was)));
    const Obj h = header_of(word);
    if (obj_kind(&h) >= K_THUNK) {
        is = shortcut(vm, was, guard);
        if (!val_is_ptr(is)) { SLOT_WRITE(v, is); return; }
        word = forward_read(header(val_ptr(is)));
    }
    is = mk_ptr(reached(vm, c, val_ptr(is), word));
    if (is != was) SLOT_WRITE(v, is);
}
__attribute__((noinline))
static void mark_value(VM *vm, Value *v) { mark_field(vm, vm->collector, v, vm->prog.reruns); }

/* ---- the frames' closures, once they are marked ----
   (caf.c; mark.c, caf_late_value.) A reference that reaches one of them
   takes its function's table, which else its frames' tables stand for. Every
   closure has its mark before the round begins in which it is asked for, and
   one collector takes it. */
static inline int code_due(const VM *vm, const Obj *o) {
    const CafFast *fast = &vm->gc_run.caf_fast;
    Value fv = OBJ_FIELDS(o)[0];
    if (!val_is_imm(fv)) return 0;
    int64_t fid = val_int(fv);
    if (fid <= CLOSURE_NARY(0)) fid = CLOSURE_NARY(fid);
    if (fid < 0 || (uint64_t)fid >= fast->nfuncs) return 0;
    return __atomic_load_n(&fast->sccepoch[fast->scc[fid]], __ATOMIC_RELAXED) < fast->epoch;
}
static void late_value(VM *vm, Value *v);
static inline void late_field(VM *vm, Collector *c, Value *v, int guard) {
    mark_field(vm, c, v, guard);
    const Value is = SLOT_READ(v);
    if (val_is_ptr(is) && obj_pad_taken(val_ptr(is), PAD_CAF_ONLY) && code_due(vm, val_ptr(is))) caf_code(vm, val_ptr(is), late_value);
}
__attribute__((noinline))
static void late_value(VM *vm, Value *v) { late_field(vm, vm->collector, v, vm->prog.reruns); }

/* ---- what each collector does ---- */

static void helps(VM *vm, int number);
static inline void looks_on(VM *vm, Collector *c) { looks(vm, c, c->closed + c->copied, helps); }
/* the same of the roots, of which there may be many before anything is scanned */
static void mark_root(VM *vm, Value *v) { mark_value(vm, v); looks_on(vm, vm->collector); }
static void late_root(VM *vm, Value *v) { late_value(vm, v); looks_on(vm, vm->collector); }

void mark_many_fiber(VM *vm, Fiber *f) {
    if (CLAIMS(&f->epoch, vm->shared->sched.epoch)) queued(vm, vm->collector, (Obj *)(void *)((char *)f + ENTRY_FIBER));
}

#define FIELDS_AT_ONCE 512
#define FIELDS_EACH 4096   /* a part's, at most, where others may have the rest */
static void part_queued(VM *vm, Collector *c, Obj *o, uint64_t from, uint64_t to) {
    if (c->nparts == c->part_blocks * PARTS_EACH) {
        Part **blocks = realloc(c->parts, (c->part_blocks + 1) * sizeof *blocks);
        if (blocks) c->parts = blocks;
        if (!blocks || !(blocks[c->part_blocks] = malloc(PARTS_EACH * sizeof(Part)))) vm_no_memory(vm, NULL);
        c->part_blocks++;
    }
    Part *p = &c->parts[c->nparts / PARTS_EACH][c->nparts % PARTS_EACH];
    c->nparts++;
    *p = (Part){o, from, to};
    queued(vm, c, (Obj *)(void *)((char *)p + ENTRY_PART));
}
__attribute__((always_inline))
static inline void mark_fields(VM *vm, Collector *c, Value *f, uint64_t n, int mode, int guard) {
    for (uint64_t i = 0; i < n; i++)
        if (mode == MODE_LATE) late_field(vm, c, &f[i], guard); else mark_field(vm, c, &f[i], guard);
}
__attribute__((always_inline))
static inline void scan_part(VM *vm, Collector *c, Obj *o, uint64_t from, uint64_t to, int mode, int guard) {
    Value *f = obj_fields(o);
    while (from < to) {
        while (!c->alone && to - from > FIELDS_EACH) {
            uint64_t half = from + (to - from) / 2;
            part_queued(vm, c, o, half, to);
            to = half;
        }
        uint64_t n = to - from > FIELDS_AT_ONCE ? FIELDS_AT_ONCE : to - from;
        mark_fields(vm, c, f + from, n, mode, guard);
        from += n;
        looks_on(vm, c);
    }
}
/* until it has nothing left itself: a loop of its own for each mode and guard */
__attribute__((always_inline))
static inline void scan_queued(VM *vm, Collector *c, int mode, int guard) {
    while (c->nqueue > c->oldest) {
        looks_on(vm, c);
        if (c->nqueue == c->oldest) break;
        char *at = (char *)c->queue[--c->nqueue];
        unsigned is = (unsigned)((uintptr_t)at & ENTRY_BITS);
        if (is == ENTRY_FIBER) {
            (void)gc_fiber_take(vm, (Fiber *)(void *)(at - ENTRY_FIBER), mode == MODE_LATE ? late_root : mark_root, 1, mode == MODE_PLAIN ? CAFS_NONE : CAFS_LAST);
            continue;
        }
        if (is == ENTRY_PART) {
            const Part p = *(const Part *)(const void *)(at - ENTRY_PART);
            scan_part(vm, c, p.of, p.from, p.to, mode, guard);
            continue;
        }
        Obj *o = (Obj *)(void *)at;
        if (mode != MODE_PLAIN && caf_runs(o) && !(mode == MODE_LATE && obj_pad_there(o, PAD_CAF_ONLY)) && code_due(vm, o))
            caf_code(vm, o, mode == MODE_LATE ? late_value : mark_value);
        if (obj_len(o) <= FIELDS_AT_ONCE) mark_fields(vm, c, obj_fields(o), obj_scanned_fields(o), mode, guard);
        else if (obj_has_fields(o)) scan_part(vm, c, o, 0, obj_scanned_fields_huge(o), mode, guard);   /* (of the length escape too) */
    }
    c->nqueue = c->oldest = 0;
}
#define SCANS(name, mode, guard) __attribute__((noinline)) static void name(VM *vm, Collector *c) { scan_queued(vm, c, mode, guard); }
SCANS(scan_plain, MODE_PLAIN, 0)
SCANS(scan_plain_guard, MODE_PLAIN, 1)
SCANS(scan_tables, MODE_TABLES, 0)
SCANS(scan_tables_guard, MODE_TABLES, 1)
SCANS(scan_late, MODE_LATE, 0)
SCANS(scan_late_guard, MODE_LATE, 1)

/* a round: until nobody has anything left */
static void collects(VM *vm, Collector *c) {
    static void (*const scans[][2])(VM *, Collector *) = {
        [MODE_PLAIN] = {scan_plain, scan_plain_guard}, [MODE_TABLES] = {scan_tables, scan_tables_guard}, [MODE_LATE] = {scan_late, scan_late_guard}};
    void (*scan)(VM *, Collector *) = scans[c->all->mode][vm->prog.reruns != 0];
    for (;;) {
        scan(vm, c);
        Gift *g = together_more(&c->all->between, c->number, c);
        if (!g) return;
        for (uint32_t k = 0; k < g->n; k++) queued(vm, c, g->of[k]);
        together_took(g);
    }
}
/* a worker that was let in, in its own thread (world.c). One that comes
   between two rounds, or finds one over, waits for the next */
static void helps_on(VM *w, Collector *c) {
    Together *t = &c->all->between;
    int round;
    do {
        round = together_round(t);
        if (round == TOGETHER_OVER) return;
        if (!collector_joins(c)) continue;
        AT(w, AT_JOINED);
        collects(w, c);
        together_arrives(t);
    } while (together_waits(t, round, c));
}
static void helps(VM *vm, int number) {
    Collector *c = vm->shared->world->collectors->of[number];
    walks_begin(c, vm);
    if (!setjmp(c->out)) helps_on(c->walks, c);
    walks_end(c, vm);
}

/* ---- the marking ---- */

static void root_value(VM *vm, Value *v) { vm->collector->counts.other_roots++; mark_root(vm, v); }
static void root_obj(VM *vm, Obj **o) {
    Value v = mk_ptr(*o);
    root_value(vm, &v);
    *o = val_ptr(v);
}
/* the roots, in the VM of who stopped the world: what it runs is in it */
static void roots(VM *vm, int tables) {
    if (tables) {
        caf_frames(vm, mark_root, 1, 0);
        gc_stack_roots(vm, mark_root);   /* the frames caf_frames walked, their closures set aside */
        caf_frames_forget(vm);
        caf_roots(vm, mark_root, root_obj);
        caf_back(vm);
    } else {
        gc_stack_roots(vm, mark_root);
#define ROOT_VALUE(v) root_value(vm, (v))
#define ROOT_OBJ(o) root_obj(vm, (o))
        OTHER_ROOTS(vm, ROOT_VALUE, ROOT_OBJ);
#undef ROOT_VALUE
#undef ROOT_OBJ
    }
    if (vm->shared->sched.used) gc_fibers_roots(vm, mark_root);
}
/* what a collector kept for itself added to the program's */
static void told(VM *vm, Collector *c) {
    Walker *w = &c->walker;
    for (int i = 0; i < TALLIES; i++) tally_counted(&c->tallies[i], NULL);
    c->nparts = 0;
    uint64_t *sum = (uint64_t *)(void *)&vm->gc_counts;
    const uint64_t *of = (const uint64_t *)(const void *)&w->counts;
    for (size_t k = 0; k < sizeof w->counts / sizeof *of; k++) sum[k] += of[k];
    memset(&w->counts, 0, sizeof w->counts);
    vm->shared->sched.root_slots += w->root_slots;
    vm->shared->sched.all_slots += w->all_slots;
    w->root_slots = w->all_slots = 0;
}

int mark_many(VM *vm) {
    if (!collects_many(vm)) return 0;
    Collectors *all = vm->shared->world->collectors;
    int most = collectors_begin(vm, SAID_FULL, vm->live_last);
    if (!most) return 0;
    Collector *c = all->of[0];
    Together *t = &all->between;
    gc_pin_running(vm, 1);
    gc_fibers_begin(vm);
    int tables = caf_begin(vm);

    vm->own->collects = COLLECTS_FIRST;
    all->mode = tables ? MODE_TABLES : MODE_PLAIN;
    together_first(t);
    together_begin(t, 0, most, &c->gift);
    walks_begin(c, vm);
    if (!c->invite_at) collectors_invite(vm, c, helps, 0);

    StackSeen *unseen = &vm->shared->sched.unseen;
    vm->collector = c;
    vm->walker = &c->walker;
    if (vm->seen == unseen) vm->seen = &c->walker.unseen;
    roots(vm, tables);
    if (vm->seen == &c->walker.unseen) { unseen->root_bytes = vm->seen->root_bytes; vm->seen = unseen; }
    vm->collector = NULL;
    vm->walker = NULL;
    c->walks->jit_own = vm->jit_own;

    VM *w = c->walks;
    collects(w, c);
    while (tables) {
        if (!c->alone) (void)together_awaits(t, c);
        int n = c->alone ? 1 : most, any = 0;
        for (int i = 0; i < n; i++) any |= caf_late_of(w, &all->of[i]->walker.run, mark_value, root_obj);
        if (!any) break;
        all->mode = MODE_LATE;
        together_begin(t, 0, most, &c->gift);
        together_next(t);
        collects(w, c);
    }
    together_over(t);
    walks_end(c, vm);

    int n = c->alone ? 1 : most;
    collectors_end(vm, most);
    vm->own->collects = COLLECTS_NOT;
    for (int i = 0; i < n; i++) {
        told(vm, all->of[i]);
        if (tables) caf_end_of(vm, &all->of[i]->walker.run);
    }
    if (tables) caf_end(vm);
    gc_fibers_sweep(vm, 1);
    return 1;
}
#else
int mark_many(VM *vm) { (void)vm; return 0; }
void mark_many_fiber(VM *vm, Fiber *f) { (void)vm; (void)f; }
#endif

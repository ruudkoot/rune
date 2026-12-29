/* What a minor collection does with a stack, a card and an object, written
   once for the two ways in which one is done: by one collector (minor.c) and
   by several (minor_many.c; docs/runtime.md, Workers). Each includes this
   file and so has functions of its own, as register/interp.c and many_loop.c
   have loops of their own: a program with one worker runs the instructions
   that it would run if there were no other way. Before that it defines
     promote_value(vm, v), promote_root(vm, v)   a value promoted, out of line
     promote_field(vm, v, guard)                 the same in line, for the loops over fields
     COUNTS(vm)                                  where this collector counts
     CARD_COVERS(c, at), CARD_NEXT(c, at)        chunk_object_covering and chunk_bits_next (gc.h)
   vm is the VM in which this collector walks the stacks. */

/* The stack, as the full collection takes it (copy.c, stack_roots): the
   registers of a waiting frame as far as they are live, a dead one that
   holds a pointer made unit -- from the frame of the watermark up (D9),
   its header too where it has one (FrameRef.head: a tail call writes the
   closure there): the frames below it have not run since the last minor
   collection, which left nothing young in them. The stack's summary
   (copy.c, gc_stack_roots) made again of what it decodes, where the
   summary has the slots below: where no frame below the watermark has run
   since it was made; else the frames below the watermark are the lowest
   that ran since, for the summary as for the next minor collection. Not
   before the run's first full collection (or cycle of the low-pause
   collector): a run that makes none would pay for a summary nothing reads
   (merge, of the 32 benchmarks, 1.5% of its instructions), and the walk
   that makes none tests nothing for it (record, a constant of each copy
   of the loop). */
#if defined(__GNUC__)
__attribute__((always_inline))
#endif
static inline size_t minor_frames(VM *vm, const FrameRef *fr, size_t nf, size_t at, size_t rec, int record) {
    uint64_t *bits = vm->seen->roots;
    size_t live = 0;
#define MINOR_VISIT(vm_, v_) (live++, promote_value((vm_), (v_)), record ? gc_stack_bit((vm_), (v_), rec) : (void)0)
    for (size_t k = 0; k + 1 < nf; k++) {
        const FrameRef *f = &fr[k];
        size_t end = fr[k + 1].base < vm->sp ? fr[k + 1].base : vm->sp;
        uint32_t n;
        uint64_t regs = vm_frame_slots(vm, f, f + 1, &n);
        if (n > 64) vm_frame_far(vm, f, f + 1, n, end);
        GC_BELOW_FRAME(vm, f, at, end, MINOR_VISIT);
        for (uint32_t r = 0; r < n && at < end; r++, at++) {
            if (r >= 64 || ((regs >> r) & 1)) {
                live++;
                promote_value(vm, &vm->stack[at]);
                if (record) bits[at >> 6] |= (uint64_t)1 << (at & 63);   /* (a waiting frame's registers: below rec) */
            } else if (val_is_ptr(vm->stack[at])) vm->stack[at] = mk_unit();
        }
    }
    if (nf) COUNTS(vm)->frames += nf - 1;
    if (nf && vm_frame_top_live(vm, &fr[nf - 1])) {
        /* the frame that runs, where compiled code said what of it is live
           (VM.top_live, M6): as a frame that waits */
        const FrameRef *f = &fr[nf - 1];
        uint32_t n = vm_compiled_slots(&vm->prog.funcs[f->func]);
        if (n > 64) vm_top_far(vm, f, n);
        GC_BELOW_FRAME(vm, f, at, vm->sp, MINOR_VISIT);
        for (uint32_t r = 0; r < n && at < vm->sp; r++, at++) {
            if (r >= 64 || ((vm->top_live >> r) & 1)) { live++; promote_value(vm, &vm->stack[at]); }   /* (above rec: no bits) */
            else if (val_is_ptr(vm->stack[at])) vm->stack[at] = mk_unit();
        }
    }
    for (; at < vm->sp; at++) MINOR_VISIT(vm, &vm->stack[at]);
#undef MINOR_VISIT
    return live;
}
/* the two copies, each a function of its own: inlined into minor_pass,
   whose registers the loop then shared, the copy that makes no summary
   cost merge 1.0% more than the walk of before it, where alone it costs
   0.2% */
#if defined(__GNUC__)
__attribute__((noinline))
#endif
static size_t minor_frames_bare(VM *vm, const FrameRef *fr, size_t nf, size_t at) { return minor_frames(vm, fr, nf, at, 0, 0); }
#if defined(__GNUC__)
__attribute__((noinline))
#endif
static size_t minor_frames_kept(VM *vm, const FrameRef *fr, size_t nf, size_t at, size_t rec) { return minor_frames(vm, fr, nf, at, rec, 1); }
static void minor_stack(VM *vm, size_t low) {
    FrameRef *fr = NULL;
    size_t nf = vm_frames_from(vm, low, &fr);   /* the frames from the watermark's up (native-frames.md, M3) */
    size_t at = nf && low ? fr[0].head : 0, live = 0, from = at, rec = 0;
    if (!vm->shared->frame_live) {
        if (vm->seen->valid) vm->seen->valid = 0;   /* every slot a root: no summary */
        for (; at < vm->sp; at++) { live++; promote_value(vm, &vm->stack[at]); }
    } else {
        if ((vm->gc.fulls || vm->gc.cycles) && low <= vm->seen->low && from <= vm->seen->valid)
            rec = gc_stack_record(vm, fr, nf, from);
        live = rec ? minor_frames_kept(vm, fr, nf, at, rec) : minor_frames_bare(vm, fr, nf, at);
    }
    if (!rec && low < vm->seen->low && vm->seen != &vm->shared->sched.unseen) vm->seen->low = low;   /* (that one is no stack's, and several may read it) */
    vm_clean_stack(vm);   /* the stack's clean part, above sp (gc_stack_roots, M6) */
    if (rec) {
        caf_record(vm, fr, nf, from, rec);
        gc_stack_recorded(vm, rec);
    }
    COUNTS(vm)->slots += vm->sp - from;
    COUNTS(vm)->live_slots += live;
}

/* A fiber that ran, was given a value or was made since the last minor
   collection, but for the one that runs where the collection is (runs): its
   values, and its stack from its watermark up */
static inline void minor_fiber(VM *vm, const Fiber *runs, Fiber *f) {
    f->touched = 0;
    if (f == runs || f->state >= FIBER_ENDED) return;
    gc_fiber_values(vm, f, promote_root);
    fiber_walk_in(vm, f);
    size_t low = vm_frames_low(vm);
    minor_stack(vm, low < vm_frame_id(vm) ? low : vm_frame_id(vm));
    vm_frames_mark_low(vm, vm_frame_id(vm));
    fiber_walk_out(vm, f);
}

/* The fields of o that lie in [lo, hi), promoted: from the first in the
   card, not from the object's first (a large array has many cards) */
#if defined(__GNUC__)
__attribute__((always_inline))   /* a copy in each of the two below, as scan_range alone was */
#endif
static inline int scan_fields_in(VM *vm, Obj *o, size_t n, const char *lo, const char *hi) {
    GcCounts *count = COUNTS(vm);
    Value *f = obj_fields(o);
    size_t first = (const char *)f < lo ? (size_t)(lo - (const char *)f) / sizeof(Value) : 0;
    size_t end = (const char *)(f + n) > hi ? (size_t)(hi - (const char *)f) / sizeof(Value) : n;
    int young = 0;
    if (vm->prog.reruns)
        for (size_t i = first; i < end; i++) {
            count->fields++;
            young |= promote_field(vm, &f[i], 1);
        }
    else
        for (size_t i = first; i < end; i++) {
            count->fields++;
            young |= promote_field(vm, &f[i], 0);
        }
    return young;
}
static int scan_range(VM *vm, Obj *o, const char *lo, const char *hi) {
    return obj_has_fields(o) ? scan_fields_in(vm, o, obj_scanned_fields(o), lo, hi) : 0;
}
/* ... of a huge chunk's one object, which may be of the length escape (value.h) */
static int scan_range_huge(VM *vm, Obj *o, const char *lo, const char *hi) {
    return obj_has_fields(o) ? scan_fields_in(vm, o, obj_scanned_fields_huge(o), lo, hi) : 0;
}

/* A dirty card: the objects of it, from the one that covers its first byte
   (the crossing map, or the unit map of a large object's chunk), their
   fields in it promoted */
static void scan_card(VM *vm, Chunk *c, size_t k) {
    size_t lo = k << GC_CARD_SHIFT, hi = lo + ((size_t)1 << GC_CARD_SHIFT);
    if (hi <= c->payload) return;
    const char *base = (const char *)c;
    int young = 0;
    if (c->huge) {
        /* a huge chunk's one object, at its payload: a run's, or a large
           object's (a huge chunk of the large-object space whose object is
           freed is given back at once, los_sweep) */
        young = scan_range_huge(vm, (Obj *)chunk_payload(c), base + lo, base + hi);
    } else if (c->kind == CHUNK_LOS) {
        size_t u = (lo - c->payload) >> GC_UNIT_SHIFT;
        uint16_t start = chunk_units(c)[u];
        if (start != LOS_FREE) young = scan_range(vm, (Obj *)(chunk_payload(c) + ((size_t)start << GC_UNIT_SHIFT)), base + lo, base + hi);
    } else if (c->kind == CHUNK_MARK) {
        /* the objects of the card from the bits: the one that covers its
           first byte, and those that begin in it */
        size_t at = CARD_COVERS(c, lo - c->payload);
        if (at == CHUNK_END) at = CARD_NEXT(c, lo - c->payload);
        for (; at != CHUNK_END && c->payload + at < hi; at = CARD_NEXT(c, at + obj_size((Obj *)(chunk_payload(c) + at))))
            young |= scan_range(vm, (Obj *)(chunk_payload(c) + at), base + lo, base + hi);
    } else {
        size_t end = c->payload + c->used;
        size_t at = lo - ((size_t)chunk_cross(c)[k] << 3);
        while (at < hi && at < end) {
            Obj *o = (Obj *)(void *)(base + at);
            young |= scan_range(vm, o, base + lo, base + hi);
            at += obj_size(o);
        }
    }
    COUNTS(vm)->cards_young += (uint64_t)young;
}

/* The dirty blocks [b, to) of a chunk, and their dirty cards, cleared as they
   are scanned: no young object is left after a minor collection to need them */
static inline void scan_blocks(VM *vm, Chunk *c, size_t b, size_t to) {
    GcCounts *count = COUNTS(vm);
    uint8_t *dirty = chunk_dirty(c), *cards = chunk_cards(c);
    size_t per = (size_t)1 << (GC_BLOCK_SHIFT - GC_CARD_SHIFT);
    for (; b < to; b++) {
        /* eight dirty bytes at a time where they are clear: a minor
           collection visits every chunk's, and most are */
        if (!(b & 7) && to - b >= 8) {
            uint64_t eight;
            memcpy(&eight, dirty + b, 8);
            if (!eight) { b += 7; continue; }
        }
        if (!dirty[b]) continue;
        dirty[b] = 0;
        count->cards_scanned += per;
        for (size_t k = b * per; k < (b + 1) * per; k++) {
            if (!cards[k]) continue;
            cards[k] = 0;
            count->cards_dirty++;
            scan_card(vm, c, k);
        }
    }
}

static void scan_object(VM *vm, Obj *o) {
    if (!obj_has_fields(o)) return;
    Value *f = obj_fields(o);
    uint32_t n = obj_scanned_fields(o);
    if (vm->prog.reruns) for (uint32_t i = 0; i < n; i++) promote_field(vm, &f[i], 1);
    else for (uint32_t i = 0; i < n; i++) promote_field(vm, &f[i], 0);
}

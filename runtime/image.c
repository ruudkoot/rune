/* fork by a second VM, for a system that has no fork (Windows) and for
   `runevm --emulate-fork`. The parent writes its whole state, the image, to
   a VM it has started as `runevm --resume TOKEN` (runtime/sys/sys.h,
   sys_fork_start), and that VM carries on in the dispatch loop with fork
   returning 0, as a child the kernel had copied would. The two are the
   same runevm, so the state goes as it lies in memory, and the child moves
   the pointers to where its own heap is (heap_relocate).

   The image holds everything the collector knows as a root, the heap
   itself, the program (not read again from its file, which the program may
   have moved away from), the counters and flags, the arguments, the
   rounding mode, and each file of the core by its descriptor and mode. The
   system layer hands on the descriptors themselves before the image.

   Nothing is written as it lies in memory. Writing a field at a time looks
   like the slower way and was not when it was chosen, under the 16-byte
   value (a tag, padding, then eight bytes of payload, which went into an
   image as nine, so a heap of list cells was carried in about two thirds of
   the bytes, and the pipe saved more than the encoding cost; a value is one
   word in memory since docs/plans/heap-layout.md's M5 and still nine bytes
   here, which no longer saves any). Measured then, over 40 forks at
   64 MB live, three runs each: writing the structs took 224, 222 and 296 ms
   a fork, and this takes 200, 205 and 210. That only holds because the
   encoder writes into the stream's own buffer; a first version called stdio
   once a field and was 44% slower for each MB of live heap.

   A fork this way costs about 30 ms and 3 to 4 ms for each MB of live heap,
   most of the fixed part being the start of a process. The child checks the
   program it is given as the loader checks a .rbc, which costs about 3 us for
   each KB of code -- 14 us for a small program, 1.5 ms for bin/rune.rbc, the
   largest in the tree -- and is not worth a way to turn off (docs/building.md).

   Every number is little-endian and
   as many bytes wide as the format says, never as many as the machine has,
   and a pointer into the heap is written as its distance from the start of
   the heap. So an image written by one VM is read by another of a different
   width: `bin/runevm` writes one and `bin/runevm32.exe` resumes it. What a
   `Value` and an `Obj` are is the same on every VM already (docs/runtime.md),
   so the heap is rebuilt object by object at the same offsets, and the
   distances stay true; heap_relocate then turns each of them into a pointer
   and refuses an image whose heap is not sound. */
#include "gc/gc.h"
#include "intinf.h"
#include "foreign.h"
#include "sys/sys.h"
#include "fiber.h"
#include "world.h"
#include <fenv.h>
#include <errno.h>

/* The format of an image, and the instruction set of the program in it
   (src/isa): a VM refuses the image of another. Each VM's instruction set
   says it (runtime/stack/isa_stack.c, runtime/register/isa_regs.c), as
   "runevm image F isa X": format 17 since an equality budget of 0 means
   none (docs/plans/lifting-limits.md, D1), where format 16 wrote 1000000
   for an image saved without one, and since --stack-size is kept; format
   18 since a file's stream keeps its buffer in the heap, which goes with
   the file, as the function of rt_uncaught after the files. */
#define IMAGE_MAGIC isa_image_magic
/* the format a magic says, or -1 where it is no runevm's */
static int image_format(const char *magic, size_t n) {
    static const char prefix[] = "runevm image ";
    size_t i = sizeof prefix - 1;
    if (n < i || memcmp(magic, prefix, i) != 0) return -1;
    int format = 0, digits = 0;
    for (; i < n && magic[i] >= '0' && magic[i] <= '9' && digits < 6; i++, digits++) format = format * 10 + (magic[i] - '0');
    return digits && i < n && magic[i] == ' ' ? format : -1;
}

/* What a world that starts again from an image should do: a fork gives 0 to
   the child, a save gives `Restored` to the program that wrote it. */
#define IMAGE_FORK 0
#define IMAGE_SAVE 1

/* A buffer either way: the heap is written and read a field at a time, and a
   call to stdio for each of them would cost more than the encoding does. */
typedef struct Stream {
    FILE *f;
    int ok;
    size_t n, pos;              /* bytes in buf; where reading has got to */
    uint64_t rest;              /* of what is read, the bytes not yet in buf, or UINT64_MAX where the system does not say */
    uint8_t buf[1 << 16];
} Stream;

/* --- writing --- */

static void wflush(Stream *s) {
    if (s->ok && s->n > 0 && fwrite(s->buf, 1, s->n, s->f) != s->n) s->ok = 0;
    s->n = 0;
}

static void put(Stream *s, const void *p, size_t n) {
    if (!s->ok || n == 0) return;
    if (n > sizeof s->buf - s->n) wflush(s);
    if (n > sizeof s->buf) {
        if (s->ok && fwrite(p, 1, n, s->f) != n) s->ok = 0;
        return;
    }
    memcpy(s->buf + s->n, p, n);
    s->n += n;
}

/* Room for the widest thing written in one go, so that the heap -- which is
   nearly all of an image -- is encoded straight into the buffer. */
static uint8_t *room(Stream *s, size_t n) {
    if (!s->ok) return NULL;
    if (n > sizeof s->buf - s->n) wflush(s);
    if (!s->ok) return NULL;
    uint8_t *at = s->buf + s->n;
    s->n += n;
    return at;
}

static void put_u8(Stream *s, uint8_t v) {
    uint8_t *b = room(s, 1);
    if (b) b[0] = v;
}

static void put_u16(Stream *s, uint16_t v) {
    uint8_t *b = room(s, 2);
    if (b) { b[0] = (uint8_t)v; b[1] = (uint8_t)(v >> 8); }
}

static void put_u32(Stream *s, uint32_t v) {
    uint8_t *b = room(s, 4);
    if (b) for (int i = 0; i < 4; i++) b[i] = (uint8_t)(v >> (8 * i));
}

static void put_u64(Stream *s, uint64_t v) {
    uint8_t *b = room(s, 8);
    if (b) for (int i = 0; i < 8; i++) b[i] = (uint8_t)(v >> (8 * i));
}

/* where a heap object is in the heap's run of objects (heap_number); NONE for none */
#define OFF_NONE UINT64_MAX

static void put_obj(Stream *s, const Obj *o, VM *vm) {
    put_u64(s, o ? heap_offset_of(vm, o) : OFF_NONE);
}

static void put_value(Stream *s, Value v, VM *vm) {
    /* an immediate as its bits; anything in the heap, a box too, as its offset */
    int ptr = !val_is_imm(v);
    uint64_t w = ptr ? (val_ptr(v) ? heap_offset_of(vm, val_ptr(v)) : OFF_NONE) : val_bits(v);
    uint8_t *b = room(s, 9);
    if (!b) return;
    b[0] = ptr ? T_PTR : T_INT;
    for (int i = 0; i < 8; i++) b[i + 1] = (uint8_t)(w >> (8 * i));
}

static void put_string(Stream *s, const char *text) {
    uint64_t n = strlen(text);
    put_u64(s, n);
    put(s, text, (size_t)n);
}

/* A field that the collector does not follow (value.h, obj_scanned_fields),
   as the world that is read has it, which has one fiber, the one that runs
   here. A fiber's object and a wait name that one, or none (fiber.h); of any
   other object such a field is dead, and may point to what is gone: an
   indirection's but the first, and those of a suspension under evaluation,
   whose evaluator the first spawn names again where it is there (fiber.c,
   own_thunks) */
static Value unscanned_field(VM *vm, const Obj *o) {
    if (obj_is_fiber(o)) return fiber_named(vm, o) == vm->fiber ? FIBER_FIRST : FIBER_GONE;
    return mk_unit();
}
/* and what stands beside a suspension's state says of the others: that one of
   them runs it, or waits for it. A fiber's object is written by its state too,
   which is that of a suspension in the middle of its update: an image has none
   of those (get_heap) */
static uint16_t kept_contag(const Obj *o) {
    return (uint16_t)(obj_kind(o) == K_THUNK ? thunk_state(obj_contag(o)) : obj_contag(o));
}

/* An object of the heap's run (heap_number), whose offsets the pointers
   are: a header of its own width, then the fields, or the bytes of a
   string. */
static void put_object(Stream *s, Obj *o, VM *vm) {
        /* an object of the length escape (value.h) is not written: an
           image's header has 32 bits of length (refused before, has_escaped) */
        if (obj_len(o) == LEN_ESCAPE) { s->ok = 0; return; }
        put_u8(s, obj_kind(o));
        put_u16(s, kept_contag(o));
        put_u32(s, obj_len(o));
        if (obj_kind(o) == K_REAL || obj_kind(o) == K_BOX) {
            /* a box: its 64 bits as a number, whichever end the machine has first */
            uint64_t bits; memcpy(&bits, obj_bytes(o), 8);
            put_u64(s, bits);
        } else if (obj_kind(o) == K_REALS) {
            /* reals side by side: each as a box's 64 bits */
            for (uint32_t i = 0; i < obj_len(o); i++) {
                uint64_t bits; memcpy(&bits, obj_bytes(o) + 8 * (size_t)i, 8);
                put_u64(s, bits);
            }
        } else if (!obj_has_fields(o)) {
            put(s, obj_bytes(o), obj_payload_bytes(obj_kind(o), obj_len(o)));
        } else {
            Value *f = obj_fields(o);
            uint32_t live = obj_scanned_fields(o);
            for (uint32_t i = 0; i < obj_len(o); i++) put_value(s, i < live ? f[i] : unscanned_field(vm, o), vm);
        }
}

/* the old space's chunks in their order, then the large objects, then the
   nursery's, as heap_number counts them */
static void put_heap(Stream *s, VM *vm) {
    for (Chunk *c = heap_first(vm); c && s->ok; c = c->next)
        for (size_t at = chunk_object(vm, c, 0); s->ok && at != CHUNK_END; at = chunk_object(vm, c, at + obj_size((Obj *)(chunk_payload(c) + at))))
            put_object(s, (Obj *)(chunk_payload(c) + at), vm);
    for (Obj *o = los_first(vm); o && s->ok; o = los_next(vm, o)) put_object(s, o, vm);
    for (Obj *o = young_first(vm); o && s->ok; o = young_next(vm, o)) put_object(s, o, vm);
}

/* What the fiber that runs has beside its stack, and what the program has of
   fibers, of which it is the only one in the world that is read: format 19,
   the concurrent-runtime roadmap's M9 */
enum { ONE_USED = 1,        /* there is an object that names it (Fibers.used) */
       ONE_CATCHES = 2,     /* the user's interrupt is for it (Fibers.catches) */
       ONE_PERMIT = 4,      /* a value was given to its wait (Fiber.permit) */
       ONE_CUT = 8,         /* a Fiber.interrupt of it waits, for its next wait, */
       ONE_CUT_POLLS = 16,  /* or for its next poll too */
       ONE__ALL = 31 };
static void put_fiber(Stream *s, VM *vm) {
    const Fibers *all = &vm->shared->sched;
    const Fiber *f = vm->fiber;
    put_u32(s, (uint32_t)((all->used ? ONE_USED : 0) | (all->catches == f ? ONE_CATCHES : 0) | (f->permit ? ONE_PERMIT : 0)
                          | (f->pending & PENDING_WAITS ? ONE_CUT : 0) | (f->pending & PENDING_POLLS ? ONE_CUT_POLLS : 0)));
    put_value(s, val_is_ptr(f->object) ? f->object : mk_unit(), vm);
    put_value(s, f->local ? f->local : mk_unit(), vm);
    put_value(s, val_is_ptr(f->wait) ? f->wait : mk_unit(), vm);
    put_value(s, f->permit ? f->value : mk_unit(), vm);
    put_value(s, all->ends ? vm_handle_get(vm, all->ends - 1) : mk_unit(), vm);
    put_u64(s, all->serials);   /* by which a lock names who has it (fiber.c, The locks) */
    put_u64(s, f->serial);
}

/* What the command line says of a run, and not of its limits, its program or
   its files: every world of the process has it, whatever began it
   (vm_run_options), and so has the child of an emulated fork, whose own
   command line says nothing. All are numbers. (Not --processors, which is of
   one process, nor what the JIT writes to a file.) */
#define RUN_OPTIONS(X) \
    X(shared->checked) X(shared->gc_verify) X(shared->check_bytecode) X(shared->caf_mode) \
    X(shared->sliced) X(shared->slice) X(shared->quantum) \
    X(gc.nursery_size) X(gc.nursery_min) X(gc.nursery_max) X(gc.piece_want) X(gc.huge_pages) X(gc.old_kind) \
    X(gc.compact_always) X(gc.stress_cycles) X(gc.stress_full) X(gc.heap_stack) \
    X(shared->jit.mode) X(shared->jit.stats) X(shared->jit.profile) X(shared->jit.calls) X(shared->jit.work) \
    X(shared->jit.stress) X(shared->jit.tier) X(shared->jit.deopt_stress) X(shared->jit.region) X(shared->jit.returns)
/* and these, which an image of either kind says of the world that wrote it */
#define RUN_REPORTS(X) \
    X(shared->trace) X(shared->stats) X(shared->count) X(shared->emulate_fork) X(shared->heap_fill) X(gc_stress)

void vm_run_options(VM *vm, const VM *from) {
#define X(field) vm->field = from->field;
    RUN_OPTIONS(X)
    RUN_REPORTS(X)
#undef X
    vm->shared->heap_limit = from->shared->heap_limit;
    vm->shared->equality_work = from->shared->equality_work;
    vm->shared->stack_limit = from->shared->stack_limit;
    vm->shared->intinf_max_bits = from->shared->intinf_max_bits;
    vm->shared->intinf_gmp_memory = from->shared->intinf_gmp_memory;
    vm->shared->intinf_mode = from->shared->intinf_mode;
    vm->shared->intinf_stats = from->shared->intinf_stats;
    vm->shared->processors = from->shared->processors;
    vm->shared->jit = from->shared->jit;
}

static void write_image(VM *vm, Stream *s, int kind) {
    const Program *p = &vm->prog;
    put(s, IMAGE_MAGIC, ISA_IMAGE_MAGIC_SIZE);
    /* what the world should do when it starts again (IMAGE_FORK, IMAGE_SAVE) */
    put_u32(s, (uint32_t)kind);
    /* Escaped but expired SML wrappers may still contain old numeric IDs.
       A fresh restoring process must never allocate those IDs again. */
    put_u64(s, foreign_identity_floor());

    put_u32(s, (uint32_t)vm->shared->trace);
    put_u32(s, (uint32_t)vm->shared->stats);
    put_u32(s, (uint32_t)vm->shared->count);
    put_u32(s, (uint32_t)vm->shared->emulate_fork);
    put_u32(s, (uint32_t)fegetround());
    put_u32(s, (uint32_t)vm->shared->heap_fill);
    /* A fork inherits policy. A saved world deliberately leaves selection
       to its restoring VM; only canonical values and budgets persist. */
    put_u32(s, kind == IMAGE_FORK ? (uint32_t)vm->shared->intinf_mode : INTINF_AUTO);
    put_u32(s, kind == IMAGE_FORK ? (uint32_t)vm->shared->intinf_stats : 0);
    put_u64(s, (uint64_t)vm->shared->heap_limit);
    put_u64(s, (uint64_t)vm->shared->equality_work);   /* 0: none */
    put_u64(s, (uint64_t)vm_intinf_max_bits(vm));
    put_u64(s, (uint64_t)vm_intinf_gmp_memory(vm));
    put_u64(s, (uint64_t)(vm->shared->stack_limit == STACK_LIMIT_DEFAULT ? 0 : vm->shared->stack_limit));   /* 0: the default */
    put_u64(s, (uint64_t)vm->gc_stress);
    put_u64(s, (uint64_t)vm->shared->gc_count);
    put_u64(s, (uint64_t)vm->gc_user_us);
    put_u64(s, (uint64_t)vm->gc_sys_us);
    Totals made = vm_totals(vm);
    put_u64(s, made.bytes);
    put_u64(s, made.objects);
    put_u64(s, made.instructions);
    put_u32(s, vm->pc);
    put_u32(s, (uint32_t)vm->fiber->io_errno);
#define X(field) put_u64(s, (uint64_t)vm->field);
    if (kind == IMAGE_FORK) { RUN_OPTIONS(X) }
#undef X

    put_string(s, vm->progname);
    put_u32(s, (uint32_t)vm->shared->argc);
    for (int i = 0; i < vm->shared->argc; i++) put_string(s, vm->shared->argv[i]);

    /* the heap first, so that what follows can be written as offsets into it */
    heap_number(vm);
    put_u64(s, (uint64_t)vm->gc.size);
    put_u64(s, (uint64_t)heap_used(vm));
    put_heap(s, vm);

    /* a constant: what the bytecode said it is, the value as this VM has
       it, and its 64 bits as the bytecode has them -- the number, the bits
       of the real -- for a reader that knows nothing of how a value is
       laid out; a string's is its offset, as the value's */
    put_u32(s, p->nconsts);
    for (uint32_t i = 0; i < p->nconsts; i++) {
        Value v = p->consts[i];
        uint64_t plain = 0;
        switch (p->const_kinds[i]) {
        case CONST_INT: plain = (uint64_t)val_int(v); break;
        case CONST_WORD: plain = val_word(v); break;
        case CONST_INT64: plain = (uint64_t)val_int64(v); break;
        case CONST_WORD64: plain = val_word64(v); break;
        case CONST_REAL: plain = real_bits(val_real(v)); break;
        case CONST_CHAR: plain = (uint64_t)val_char(v); break;
        default: plain = val_ptr(v) ? heap_offset_of(vm, val_ptr(v)) : OFF_NONE; break;
        }
        put_u8(s, p->const_kinds[i]);
        put_value(s, v, vm);
        put_u64(s, plain);
    }
    put_u32(s, p->nglobals);
    put_u32(s, p->nfuncs);
    for (uint32_t i = 0; i < p->nfuncs; i++) {
        put_u32(s, p->funcs[i].code_offset);
        put_u32(s, p->funcs[i].code_end);
        put_u32(s, p->funcs[i].nlocals);
        put_string(s, p->funcs[i].name);
    }
    put_u32(s, p->code_len);
    put(s, p->code, p->code_len);
    put_u32(s, p->nfiles);
    for (uint32_t i = 0; i < p->nfiles; i++) put_string(s, p->files[i]);
    put_u32(s, p->nlines);
    for (uint32_t i = 0; i < p->nlines; i++) {
        put_u32(s, p->lines[i].pc);
        put_u32(s, p->lines[i].file);
        put_u32(s, p->lines[i].line);
        put_u32(s, p->lines[i].col);
        put_u32(s, p->lines[i].inl);
    }
    put_u32(s, p->ninlines);
    for (uint32_t i = 0; i < p->ninlines; i++) {
        put_string(s, p->inlines[i].name);
        put_u32(s, p->inlines[i].file);
        put_u32(s, p->inlines[i].line);
        put_u32(s, p->inlines[i].col);
        put_u32(s, p->inlines[i].parent);
    }
    /* the representations section, as the file has it */
    {
        uint32_t nmeta = p->nfuncs && p->funcs[0].has_meta ? p->nfuncs : 0;
        put_u32(s, nmeta);
        for (uint32_t i = 0; i < nmeta; i++) {
            const Function *fn = &p->funcs[i];
            put_u32(s, fn->arity);
            put_u32(s, fn->nlocals);
            put(s, fn->reps, fn->nlocals);
            put_u32(s, fn->nblocks);
            for (uint32_t b = 0; b < fn->nblocks; b++) {
                put_u32(s, fn->blocks[b].pc);
                put_u32(s, fn->blocks[b].nparams);
                for (uint32_t k = 0; k < fn->blocks[b].nparams; k++) put_u32(s, fn->blocks[b].params[k]);
            }
            put_u32(s, fn->nloops);
            for (uint32_t k = 0; k < fn->nloops; k++) put_u32(s, fn->loops[k]);
        }
    }
    /* the units loaded into the program (runtime/loader.c, load_unit_mem):
       the compiles they came from, what they export, and the function their
       top levels go to; the table of hashes is made again */
    put_u32(s, vm->nunit_sessions);
    for (uint32_t i = 0; i < vm->nunit_sessions; i++) put_string(s, vm->unit_sessions[i]);
    put_u32(s, vm->nunit_exports);
    for (uint32_t i = 0; i < vm->nunit_exports; i++) {
        put_u32(s, vm->unit_exports[i].session);
        put_u32(s, (uint32_t)vm->unit_exports[i].stamp);
        put_u32(s, vm->unit_exports[i].kind);
        put_u32(s, vm->unit_exports[i].index);
    }
    put_u32(s, vm->unit_return);

    for (uint32_t i = 0; i < p->nglobals; i++) put_value(s, vm->shared->globals[i], vm);
    put(s, vm->shared->global_set, p->nglobals);
    for (int i = 0; i < NUM_BUILTIN_EXNS; i++) put_obj(s, vm->shared->builtin_exns[i], vm);
    for (int i = 0; i < REAL_BOXES; i++) put_obj(s, vm->shared->real_boxes[i], vm);
    /* the interrupt's exception and its mask (VM.interrupt): the world that
       starts again catches it again where its fiber did (interrupt_again) */
    put_u32(s, (uint32_t)vm->fiber->interrupt_mask);
    put_obj(s, vm->interrupt_exn, vm);
    put_fiber(s, vm);
    /* the limits the program catches (VMShared.limit_exn, docs/runtime.md, Limits
       a program catches): armed, pending and the stack's reserve lent, the
       soft heap limit, the two exceptions; format 17, added by M7 */
    put_u32(s, (uint32_t)(vm->limit_armed | (vm->fiber->pending & PENDING_LIMITS) << 2 | vm->fiber->stack_lent << 4));
    put_u64(s, (uint64_t)vm->shared->heap_soft);
    put_obj(s, vm->limit_exn[LIMIT_STACK], vm);
    put_obj(s, vm->limit_exn[LIMIT_HEAP], vm);
    {
        /* The stack, the frames and the handlers as the runtime walks them
           (vm.h; native-frames.md, M3), in the layout of every instruction
           set: without the words of a frame's header that some keep in the
           stack below its base (from FrameRef.head; native-frames.md, M4)
           -- a frame's base and a handler's stack pointer less the header
           words below them -- and a handler's frame by its index, the top
           level's 0. An image of one engine is read by every other of its
           instruction set, and by those before the header. */
        FrameRef *fr;
        size_t nf = vm->frames_active ? vm_frames_from(vm, 0, &fr) : 0;
        size_t words = 0;   /* of the headers of all the frames */
        for (size_t k = 0; k < nf; k++) words += fr[k].base - fr[k].head;
        put_u64(s, (uint64_t)(vm->sp - words));
        for (size_t i = 0, k = 0; i < vm->sp;) {
            if (k < nf && i == fr[k].head) { i = fr[k].base; k++; continue; }
            put_value(s, vm->stack[i++], vm);
        }
        put_u32(s, (uint32_t)vm->frames_active);
        put_u64(s, (uint64_t)(nf ? nf - 1 : 0));
        words = 0;
        for (size_t i = 0; i < nf; i++) {
            words += fr[i].base - fr[i].head;
            put_u32(s, fr[i].func);
            put_u32(s, fr[i].ret_pc);
            put_u64(s, (uint64_t)(fr[i].base - words));
            put_obj(s, fr[i].closure, vm);
        }
        put_u64(s, (uint64_t)vm->hp);
        /* a handler's frame by its id, the frames' rising (and the handlers'
           with them), and the header words below that frame's base */
        size_t k = 0, below = nf ? fr[0].base - fr[0].head : 0;
        for (size_t i = 0; i < vm->hp; i++) {
            size_t id = vm->handlers[i].fp;
            if (nf && fr[k].id > id) { k = 0; below = fr[0].base - fr[0].head; }
            while (k + 1 < nf && fr[k + 1].id <= id) { k++; below += fr[k].base - fr[k].head; }
            put_u32(s, vm->handlers[i].pc);
            put_u64(s, (uint64_t)(vm->handlers[i].sp - below));
            put_u64(s, (uint64_t)(nf ? k : id));
        }
    }

    /* Each file by its descriptor, -1 for a closed slot: handles are never
       used again, so the slots go too. A fork's child has the descriptors
       themselves, from the system layer; a saved image is read by a process
       that has none of them, so the path and the position go too and the
       file is opened again where it was left. */
    put_u64(s, (uint64_t)vm->shared->nfiles);
    for (size_t i = 0; i < vm->shared->nfiles; i++) {
        OpenFile *f = vm_file(vm, i);
        put_u32(s, (uint32_t)f->fd);
        put_u8(s, f->mode);
        if (kind == IMAGE_SAVE) {
            put_string(s, f->path ? f->path : "");
            put_u64(s, (uint64_t)(f->path ? file_tell(vm, f) : -1));
        }
        /* the buffer in the heap of the stream on it (file_buffer), empty now */
        put_value(s, f->buffer ? vm_handle_get(vm, f->buffer - 1) : mk_unit(), vm);
        put_value(s, f->buffer ? vm_handle_get(vm, f->waiting - 1) : mk_unit(), vm);
        put_value(s, f->buffer ? vm_handle_get(vm, f->room - 1) : mk_unit(), vm);
    }
    put_value(s, vm->shared->uncaught ? vm_handle_get(vm, vm->shared->uncaught - 1) : mk_unit(), vm);
    heap_numbered(vm);
    put(s, IMAGE_MAGIC, ISA_IMAGE_MAGIC_SIZE);
    wflush(s);
}

/* Called by posix_fork before it pops its argument, and once files_first has
   written what the files held, so that the child does not write it again.
   Each input that can seek has its descriptor put where the program stopped
   reading, which the child reads on from. What a pipe has buffered cannot
   follow. A child that dies before it has read the image is still a child,
   whose status says so: the pid comes back all the same. */
/* Whether the heap holds an object of the length escape (value.h), which
   no image holds: its length is past an image's 32 bits (the lifting-limits
   roadmap's M6). Only a huge chunk's one object can be. */
static int has_escaped(VM *vm) {
    for (Chunk *c = heap_first(vm); c; c = c->next)
        if (c->huge && c->used && obj_len((Obj *)chunk_payload(c)) == LEN_ESCAPE) return 1;
    for (Obj *o = los_first(vm); o; o = los_next(vm, o))
        if (obj_len(o) == LEN_ESCAPE) return 1;
    return 0;
}
/* A run with native code (runevm --native, runtime/register/jit/aot.c, or a
   native executable's) is not one an image holds: its frames are laid out
   by lib/native, not as the bytecode's, which a restored world takes them
   up as. Refused as live foreign memory is, EBUSY. A child has the fiber
   that runs, and no other (fiber_forked); a program saves itself only
   where that is the only one (D52). */
int64_t vm_fork(VM *vm) {
    if (foreign_live(vm->shared->foreign) || vm->addresses_used || vm->shared->jit.native || vm->shared->linked) { vm->fiber->io_errno = EBUSY; sys_set_errno(EBUSY); return -1; }
    if (has_escaped(vm)) { vm->fiber->io_errno = EOVERFLOW; sys_set_errno(EOVERFLOW); return -1; }
    files_give_back(vm);
    fflush(NULL);
    SysFork child;
    FILE *out = sys_fork_start(&child);
    if (!out) return -1;
    Stream s = { out, 1, 0, 0, 0, {0} };
    fiber_locks_alone(vm, 1);
    write_image(vm, &s, IMAGE_FORK);
    fiber_locks_alone(vm, 0);
    return sys_fork_finish(&child, out);
}

/* Runtime.save: the whole VM in a file of its own, for a process that will
   read it later and carry on from here. Unlike a fork, nothing is inherited:
   what the system layer holds -- sockets, directory streams, a pipe -- is not
   in the image, and the files that are come back by their path. */
int vm_save(VM *vm, const char *path) {
    if (foreign_live(vm->shared->foreign) || vm->addresses_used || fiber_others(vm) || vm->shared->jit.native || vm->shared->linked) { vm->fiber->io_errno = EBUSY; sys_set_errno(EBUSY); return 0; }
    /* an object past an image's 32 bits of length: OS.SysErr, "Value too
       large", before the file is made */
    if (has_escaped(vm)) { vm->fiber->io_errno = EOVERFLOW; return 0; }
    FILE *f = sys_fopen(path, "wb");
    if (!f) { vm->fiber->io_errno = errno; return 0; }
    files_flush(vm);
    files_give_back(vm);
    Stream *s = malloc(sizeof(Stream));
    if (!s) { fclose(f); vm->fiber->io_errno = ENOMEM; return 0; }
    s->f = f;
    s->ok = 1;
    s->n = 0;
    s->pos = 0;
    write_image(vm, s, IMAGE_SAVE);
    int ok = s->ok;
    free(s);
    if (fclose(f) != 0) ok = 0;
    if (!ok) vm->fiber->io_errno = errno;
    return ok;
}

/* --- reading --- */

static void get(Stream *s, void *p, size_t n) {
    uint8_t *d = p;
    while (s->ok && n > 0) {
        if (s->pos >= s->n) {
            s->pos = 0;
            s->n = fread(s->buf, 1, sizeof s->buf, s->f);
            if (s->n == 0) { s->ok = 0; return; }
            if (s->rest != UINT64_MAX) s->rest -= s->rest < s->n ? s->rest : s->n;
        }
        size_t take = s->n - s->pos;
        if (take > n) take = n;
        memcpy(d, s->buf + s->pos, take);
        s->pos += take;
        d += take;
        n -= take;
    }
}

/* How many bytes a file has from where it is read, UINT64_MAX where the
   system does not say (a pipe, or more than a long holds). */
static uint64_t bytes_left(FILE *f) {
    long at = ftell(f), end = -1;
    if (at < 0) return UINT64_MAX;
    if (fseek(f, 0, SEEK_END) == 0) end = ftell(f);
    if (fseek(f, at, SEEK_SET) != 0 || end < at) return UINT64_MAX;
    return (uint64_t)(end - at);
}

/* Whether n things may follow that have `bytes` bytes each at the least in
   the image and `size` in memory: a count that the image cannot bear out
   makes no table of its size. */
static int counted(const Stream *s, uint64_t n, size_t bytes, size_t size) {
    if (!s->ok || n >= SIZE_MAX / size) return 0;
    return s->rest == UINT64_MAX || n <= (s->rest + (s->n - s->pos)) / bytes;
}

/* The next n bytes where they are already in the buffer, else NULL and the
   caller reads them the slow way. */
static const uint8_t *have(Stream *s, size_t n) {
    if (!s->ok || s->n - s->pos < n) return NULL;
    const uint8_t *at = s->buf + s->pos;
    s->pos += n;
    return at;
}

static uint8_t get_u8(Stream *s) {
    const uint8_t *b = have(s, 1);
    if (b) return b[0];
    uint8_t v = 0;
    get(s, &v, 1);
    return v;
}

static uint16_t get_u16(Stream *s) {
    uint8_t tmp[2] = { 0, 0 };
    const uint8_t *b = have(s, 2);
    if (!b) { get(s, tmp, 2); b = tmp; }
    return (uint16_t)((uint16_t)b[0] | ((uint16_t)b[1] << 8));
}

static uint32_t get_u32(Stream *s) {
    uint8_t tmp[4] = { 0, 0, 0, 0 };
    const uint8_t *b = have(s, 4);
    uint32_t v = 0;
    if (!b) { get(s, tmp, 4); b = tmp; }
    for (int i = 3; i >= 0; i--) v = (v << 8) | b[i];
    return v;
}

static uint64_t get_u64(Stream *s) {
    uint8_t tmp[8] = { 0, 0, 0, 0, 0, 0, 0, 0 };
    const uint8_t *b = have(s, 8);
    uint64_t v = 0;
    if (!b) { get(s, tmp, 8); b = tmp; }
    for (int i = 7; i >= 0; i--) v = (v << 8) | b[i];
    return v;
}

/* An offset is kept where the pointer will go, one more than it is: the
   first object of the heap is at 0, which as a pointer is no object, and was
   lost so (M9 of docs/plans/codegen.md found it). heap_relocate, told of the
   one, turns every one of them into a pointer, and refuses the image if any
   is not of an object. None is where there may be none (get_obj). */
static Obj *get_obj(Stream *s) {
    uint64_t w = get_u64(s);
    if (w == OFF_NONE) return NULL;
    if ((w & 7) || w > UINTPTR_MAX - 2) { s->ok = 0; return NULL; }
    /* the offset plus 2 until heap_relocate: never an address (8-aligned) and, under the word, still a pointer (even) */
    return (Obj *)(uintptr_t)(w + 2);
}

static Value get_value(Stream *s) {
    const uint8_t *b = have(s, 9);
    uint64_t w = 0;
    int tag;
    if (b) {
        tag = b[0];
        for (int i = 8; i >= 1; i--) w = (w << 8) | b[i];
    } else {
        tag = get_u8(s);
        w = get_u64(s);
    }
    if (tag == T_PTR) {   /* (a value is never no object) */
        if ((w & 7) || w > UINTPTR_MAX - 2) s->ok = 0;
        return mk_ptr((Obj *)(uintptr_t)(w + 2));
    }
    if (tag != T_INT || !val_is_imm(w)) { s->ok = 0; return mk_unit(); }
    return mk_tagged(tag, w);
}

/* The heap, rebuilt into chunks of this VM's as the run of objects it was
   written as (runtime/gc/chunk.c, heap_read_take), so that the offsets the
   rest of the image holds stay true: heap_relocate turns them into
   pointers. */
static int get_heap(Stream *s, VM *vm, size_t used) {
    size_t scan = 0;
    vm->gc.old_boxes = 0;   /* every object read is old */
    while (scan < used) {
        if (used - scan < OBJ_HEADER_SIZE) return 0;
        int kind = get_u8(s);
        uint16_t contag = get_u16(s);
        uint32_t len = get_u32(s);
        /* the byte is a kind and nothing else */
        if (!s->ok || kind < K_TUPLE || kind > K_LAST || kind == K_FORWARD) return 0;
        if (len >= LEN_ESCAPE || !kind_takes_length(kind, len)) return 0;   /* the escape's, which no image holds (has_escaped) */
        if (kind == K_THUNK && contag > UINT8_MAX) return 0;                /* (kept_contag) */
        if (kind == K_THUNK && contag == THUNK_UPDATED) contag = THUNK_FIBER;
        /* (its size where a size_t may not hold it, on a machine of 32 bits) */
        if (obj_payload_bytes_long(kind, len) > used - scan) return 0;
        size_t size = obj_size_of(kind, len);
        if (size > used - scan) return 0;
        Obj *o = heap_read_take(vm, size, kind_has_fields(kind));
        obj_init(o, kind, contag, len);
        if (obj_kind(o) == K_REAL || obj_kind(o) == K_BOX) {
            uint64_t bits = get_u64(s);
            memcpy(obj_bytes(o), &bits, 8);
            vm->gc.old_boxes += size;
        } else if (obj_kind(o) == K_REALS) {
            for (uint32_t i = 0; i < obj_len(o); i++) {
                uint64_t bits = get_u64(s);
                memcpy(obj_bytes(o) + 8 * (size_t)i, &bits, 8);
            }
        } else if (!obj_has_fields(o)) {
            get(s, obj_bytes(o), obj_payload_bytes(obj_kind(o), obj_len(o)));
        } else {
            Value *f = obj_fields(o);
            for (uint32_t i = 0; i < obj_len(o); i++) f[i] = get_value(s);
            /* a fiber's object names the one there is, or none, and what the
               collector does not follow besides is unit: no address
               (unscanned_field) */
            if (kind >= K_THUNK) {
                if (obj_is_fiber(o)) { if (len != 1 || (f[0] != FIBER_FIRST && f[0] != FIBER_GONE)) return 0; }
                else for (uint32_t i = obj_scanned_fields(o); i < len; i++) if (f[i] != mk_unit()) return 0;
            }
        }
        scan += size;
    }
    alloc_view(vm);
    return s->ok;
}

/* n bytes read into new memory; NULL (and the stream no longer ok) when
   there is no such memory */
static void *get_new(Stream *s, size_t n) {
    if (!s->ok) return NULL;
    void *p = malloc(n > 0 ? n : 1);
    if (!p) { s->ok = 0; return NULL; }
    get(s, p, n);
    return p;
}

static char *get_string(Stream *s) {
    uint64_t n = get_u64(s);
    if (!counted(s, n, 1, 1)) { s->ok = 0; return NULL; }
    char *text = malloc((size_t)n + 1);
    if (!text) { s->ok = 0; return NULL; }
    get(s, text, (size_t)n);
    text[n] = 0;
    return text;
}

static int failed(Stream *s, char *err, size_t errlen, const char *msg) {
    if (s->f) fclose(s->f);
    snprintf(err, errlen, "%s", msg);
    return 0;
}

/* put_fiber's; 0 where it is not sound, and what it names is looked at once
   the heap is whole (fiber_sound) */
static int get_fiber(Stream *s, VM *vm) {
    Fibers *all = &vm->shared->sched;
    Fiber *f = vm->fiber;
    uint32_t is = get_u32(s);
    f->object = get_value(s);
    f->local = get_value(s);
    f->wait = get_value(s);
    f->value = get_value(s);
    Value ends = get_value(s);
    all->serials = get_u64(s);
    f->serial = all->lone = get_u64(s);
    if (!s->ok || is > ONE__ALL || f->serial > all->serials || all->serials >= UINT64_MAX / 8) return 0;
    all->lone_below = all->serials + 1;
    all->used = (is & ONE_USED) != 0;
    all->catches = is & ONE_CATCHES ? f : NULL;
    f->permit = (is & ONE_PERMIT) != 0;
    f->pending = (uint16_t)((is & ONE_CUT ? PENDING_WAITS : 0) | (is & ONE_CUT_POLLS ? PENDING_POLLS : 0));
    fiber_ends(vm, ends);
    return 1;
}

/* What the image says the fiber is by, waits in and does at its end is that,
   or unit, where there is none. A wait is an object like a fiber's own, and
   names no fiber once it is over */
static int fiber_sound(VM *vm) {
    const Fiber *f = vm->fiber;
    const Value named[2] = { f->object, f->wait };
    for (int i = 0; i < 2; i++) {
        if (named[i] == mk_unit()) continue;
        if (!val_is_ptr(named[i]) || !val_ptr(named[i]) || !obj_is_fiber(val_ptr(named[i]))) return 0;
        if (i == 0 && obj_field(val_ptr(named[i]), 0) != FIBER_FIRST) return 0;
    }
    if (!vm->shared->sched.ends) return 1;
    const Obj *ends = val_ptr(vm_handle_get(vm, vm->shared->sched.ends - 1));
    return ends && obj_kind(ends) == K_CLOSURE;
}

static int is_kind(Value v, int kind) { return val_is_ptr(v) && obj_kind(val_ptr(v)) == kind; }
/* What the VM itself reads of the roots, once the heap is whole: a constant
   is of the kind that the bytecode gave it, and an exception, a box and a
   stream's buffer are those. */
static int roots_sound(VM *vm) {
    const Program *p = &vm->prog;
    for (uint32_t i = 0; i < p->nconsts; i++) {
        Value v = p->consts[i];
        int ok;
        switch (p->const_kinds[i]) {
        case CONST_STRING: ok = is_kind(v, K_STRING); break;
        case CONST_REAL: ok = val_is_imm(v) || is_kind(v, K_REAL); break;
        case CONST_CHAR: ok = val_is_imm(v); break;
        default: ok = val_is_num64(v); break;
        }
        if (!ok) return 0;
    }
    for (int i = 0; i < NUM_BUILTIN_EXNS; i++)
        if (!vm->shared->builtin_exns[i] || obj_kind(vm->shared->builtin_exns[i]) != K_EXNCON) return 0;
    for (int i = 0; i < REAL_BOXES; i++)
        if (vm->shared->real_boxes[i] && obj_kind(vm->shared->real_boxes[i]) != K_REAL) return 0;
    if (vm->interrupt_exn && obj_kind(vm->interrupt_exn) != K_EXN) return 0;
    for (int i = 0; i < 2; i++) if (vm->limit_exn[i] && obj_kind(vm->limit_exn[i]) != K_EXN) return 0;
    for (size_t i = 0; i < vm->shared->nfiles; i++) {
        const OpenFile *f = vm_file(vm, i);
        if (f->buffer && (!is_kind(vm_handle_get(vm, f->buffer - 1), K_BYTES) || !is_kind(vm_handle_get(vm, f->waiting - 1), K_REF)
                          || !is_kind(vm_handle_get(vm, f->room - 1), K_REF))) return 0;
    }
    return 1;
}

static int read_image(VM *vm, FILE *in, int want, uint64_t *foreign_floor, char *err, size_t errlen) {
    Stream s = { in, 1, 0, 0, UINT64_MAX, {0} };
    if (!s.f) return failed(&s, err, errlen, "no image to resume from");
    s.rest = bytes_left(in);
    Program *p = &vm->prog;

    char magic[ISA_IMAGE_MAGIC_SIZE];
    get(&s, magic, sizeof magic);
    if (!s.ok || memcmp(magic, IMAGE_MAGIC, sizeof magic) != 0) {
        /* an image of an older or newer runevm says so: saved again by
           this one, it is read */
        int got = s.ok ? image_format(magic, sizeof magic) : -1, have = image_format(IMAGE_MAGIC, sizeof magic);
        if (got >= 0 && got != have) {
            char why[128];
            snprintf(why, sizeof why, "an image of format %d, which this runevm (format %d) does not read: save it again", got, have);
            return failed(&s, err, errlen, why);
        }
        return failed(&s, err, errlen, "not an image of this runevm");
    }
    int kind = (int)get_u32(&s);
    if (!s.ok || kind != want)
        return failed(&s, err, errlen,
                      want == IMAGE_FORK ? "the image was not made by fork"
                                         : "the image was not made by Runtime.save");

    uint64_t floor = get_u64(&s);
    if (!s.ok || !floor)
        return failed(&s, err, errlen, "bad foreign identity floor in the image");

    /* what a run is to report, and how it collects: of a child what its
       parent's was; a saved world's is the command line's that restores it,
       or the process's it is restored in (vm_run_options) */
    int child = kind == IMAGE_FORK;
    uint32_t trace = get_u32(&s), stats = get_u32(&s), count = get_u32(&s), emulate_fork = get_u32(&s);
    fesetround((int)get_u32(&s));
    vm->rounding = vm_rounding_now();
    uint32_t heap_fill = get_u32(&s);
    if (s.ok && (heap_fill < 1 || heap_fill > 100))
        return failed(&s, err, errlen, "the image is not sound");
    if (child) {
        vm->shared->trace = (int)trace;
        vm->shared->stats = (int)stats;
        vm->shared->count = (int)count;
        vm->shared->emulate_fork = (int)emulate_fork;
        vm->shared->heap_fill = heap_fill;
    }
    uint32_t intinf_mode = get_u32(&s), intinf_stats = get_u32(&s);
    if (!s.ok || intinf_mode > INTINF_GMP || intinf_stats > 1)
        return failed(&s, err, errlen, "bad IntInf policy in the image");
    if (kind == IMAGE_FORK) {
        vm->shared->intinf_mode = (int)intinf_mode;
        vm->shared->intinf_stats = (int)intinf_stats;
        if (!vm_intinf_configure(vm))
            return failed(&s, err, errlen, "requested GMP backend unavailable in resumed VM");
    }
    uint64_t heap_limit = get_u64(&s), equality_work = get_u64(&s);
    if (!s.ok || heap_limit > SIZE_MAX || (heap_limit && heap_limit < 4096) || equality_work > SIZE_MAX)
        return failed(&s, err, errlen, "bad resource limits in the image");
    /* A child inherits the limits; a restore cannot relax a limit supplied
       by this process. Zero denotes an unlimited heap, or no equality
       budget, in the image and in the caller alike. */
    if (heap_limit && (!vm->shared->heap_limit || heap_limit < vm->shared->heap_limit)) vm->shared->heap_limit = (size_t)heap_limit;
    if (equality_work && (!vm->shared->equality_work || equality_work < vm->shared->equality_work)) vm->shared->equality_work = (size_t)equality_work;
    uint64_t intinf_bits = get_u64(&s), intinf_memory = get_u64(&s);
    if (!s.ok || intinf_bits < 64 || intinf_bits > INTINF_MAX_BITS || intinf_memory == 0)
        return failed(&s, err, errlen, "bad IntInf limits in the image");
    if (intinf_bits < vm_intinf_max_bits(vm)) vm->shared->intinf_max_bits = (size_t)intinf_bits;
    /* A saved 64-bit cap may exceed this machine's size_t. Taking the
       smaller current cap first makes the narrowing conversion safe. */
    if (intinf_memory < vm_intinf_gmp_memory(vm)) vm->shared->intinf_gmp_memory = (size_t)intinf_memory;
    /* --stack-size as the heap limit: the smaller of the image's and this
       process's, 0 in either the default, read before the image's stack is
       made */
    uint64_t stack_limit = get_u64(&s);
    if (!s.ok || stack_limit > SIZE_MAX || (stack_limit && stack_limit < 65536))
        return failed(&s, err, errlen, "bad stack limit in the image");
    if (stack_limit && (!vm->shared->stack_limit || stack_limit < vm->shared->stack_limit)) vm->shared->stack_limit = (size_t)stack_limit;
    if (!vm->shared->stack_limit) vm->shared->stack_limit = STACK_LIMIT_DEFAULT;
    uint64_t gc_stress = get_u64(&s);
    if (child) vm->gc_stress = (size_t)gc_stress;
    vm_alloc_limit(vm);
    vm->shared->gc_count = (size_t)get_u64(&s);
    vm->gc_user_us = (int64_t)get_u64(&s);
    vm->gc_sys_us = (int64_t)get_u64(&s);
    vm->bytes_allocated = get_u64(&s);
    vm->objects_allocated = get_u64(&s);
    vm->instructions = get_u64(&s);
    vm->pc = get_u32(&s);
    vm->fiber->io_errno = (int)get_u32(&s);
#define X(field) vm->field = get_u64(&s);
    if (child) { RUN_OPTIONS(X) }
#undef X
    vm_view(vm);

    vm->owns_args = 1;
    vm->progname = get_string(&s);
    vm->shared->argc = (int)get_u32(&s);
    if (!s.ok || vm->shared->argc < 0 || !counted(&s, (uint64_t)vm->shared->argc, 8, sizeof(char *)))
        return failed(&s, err, errlen, "the image is cut short");
    vm->shared->argv = calloc(vm->shared->argc > 0 ? (size_t)vm->shared->argc : 1, sizeof(char *));
    if (!vm->shared->argv) return failed(&s, err, errlen, "out of memory");
    for (int i = 0; i < vm->shared->argc; i++) vm->shared->argv[i] = get_string(&s);

    /* the heap, before what points into it */
    uint64_t heap_size = get_u64(&s);
    uint64_t heap_used = get_u64(&s);
    /* (an object has 7 bytes of header here and 8 there, and the least 16) */
    if (heap_used > SIZE_MAX || heap_size > SIZE_MAX || !counted(&s, heap_used / 3, 1, 1))
        return failed(&s, err, errlen, "the image is cut short");
    size_t size = (size_t)heap_size, used = (size_t)heap_used;
    /* what a nursery held may take the bytes in use past the heap's size
       (runtime/gc/minor.c): the heap read holds them all */
    if (used > size) size = used;
    if (vm->gc.size > size) size = vm->gc.size;   /* --heap-size (main.c) */
    if (vm->shared->heap_limit) {
        if (used > vm->shared->heap_limit) return failed(&s, err, errlen, "heap limit exceeded");
        if (size > vm->shared->heap_limit) size = vm->shared->heap_limit;
    }
    if (!heap_read_begin(vm, size, used)) return failed(&s, err, errlen, "out of memory");
    if (!get_heap(&s, vm, used)) return failed(&s, err, errlen, "the heap of the image is not sound");

    p->nconsts = get_u32(&s);
    if (!counted(&s, p->nconsts, 18, sizeof(Value))) return failed(&s, err, errlen, "the image is cut short");
    p->consts = calloc(p->nconsts > 0 ? p->nconsts : 1, sizeof(Value));
    p->const_kinds = calloc(p->nconsts > 0 ? p->nconsts : 1, 1);
    if (!p->consts || !p->const_kinds) return failed(&s, err, errlen, "out of memory");
    for (uint32_t i = 0; i < p->nconsts; i++) {
        p->const_kinds[i] = get_u8(&s);
        p->consts[i] = get_value(&s);
        (void)get_u64(&s);   /* the bits as the bytecode has them: for another reader */
        if (p->const_kinds[i] >= CONST__COUNT) return failed(&s, err, errlen, "the image is cut short");
    }
    p->nglobals = get_u32(&s);
    p->nfuncs = get_u32(&s);
    if (!counted(&s, p->nfuncs, 20, sizeof(Function)) || !counted(&s, p->nglobals, 9, sizeof(Value))) return failed(&s, err, errlen, "the image is cut short");
    p->funcs = calloc(p->nfuncs > 0 ? p->nfuncs : 1, sizeof(Function));
    if (!p->funcs) return failed(&s, err, errlen, "out of memory");
    for (uint32_t i = 0; i < p->nfuncs && s.ok; i++) {
        p->funcs[i].code_offset = get_u32(&s);
        p->funcs[i].code_end = get_u32(&s);
        p->funcs[i].nlocals = get_u32(&s);
        p->funcs[i].name = get_string(&s);
    }
    p->code_len = get_u32(&s);
    if (!counted(&s, p->code_len, 1, 1)) return failed(&s, err, errlen, "the image is cut short");
    p->code = get_new(&s, p->code_len);
    p->nfiles = get_u32(&s);
    if (!counted(&s, p->nfiles, 8, sizeof(char *))) return failed(&s, err, errlen, "the image is cut short");
    p->files = calloc(p->nfiles > 0 ? p->nfiles : 1, sizeof(char *));
    if (!p->files) return failed(&s, err, errlen, "out of memory");
    for (uint32_t i = 0; i < p->nfiles && s.ok; i++) p->files[i] = get_string(&s);
    p->nlines = get_u32(&s);
    if (!counted(&s, p->nlines, 20, sizeof(LineEntry))) return failed(&s, err, errlen, "the image is cut short");
    p->lines = calloc(p->nlines > 0 ? p->nlines : 1, sizeof(LineEntry));
    if (!p->lines) return failed(&s, err, errlen, "out of memory");
    for (uint32_t i = 0; i < p->nlines && s.ok; i++) {
        p->lines[i].pc = get_u32(&s);
        p->lines[i].file = get_u32(&s);
        p->lines[i].line = get_u32(&s);
        p->lines[i].col = get_u32(&s);
        p->lines[i].inl = get_u32(&s);
    }
    p->ninlines = get_u32(&s);
    if (!counted(&s, p->ninlines, 24, sizeof(Inlined))) return failed(&s, err, errlen, "the image is cut short");
    p->inlines = calloc(p->ninlines > 0 ? p->ninlines : 1, sizeof(Inlined));
    if (!p->inlines) return failed(&s, err, errlen, "out of memory");
    for (uint32_t i = 0; i < p->ninlines && s.ok; i++) {
        p->inlines[i].name = get_string(&s);
        p->inlines[i].file = get_u32(&s);
        p->inlines[i].line = get_u32(&s);
        p->inlines[i].col = get_u32(&s);
        p->inlines[i].parent = get_u32(&s);
        /* an image is untrusted input: a frame names a file and a frame
           before it (vm_print_trace follows the chain) */
        if (s.ok && ((p->inlines[i].line != 0 && p->inlines[i].file >= p->nfiles) ||
                     (p->inlines[i].line == 0 && p->inlines[i].file != 0) || p->inlines[i].parent > i))
            return failed(&s, err, errlen, "a bad table of inlined functions");
    }
    /* the representations section */
    {
        uint32_t nmeta = get_u32(&s);
        if (!s.ok || (nmeta != 0 && nmeta != p->nfuncs)) return failed(&s, err, errlen, "the image is cut short");
        for (uint32_t i = 0; i < nmeta && s.ok; i++) {
            Function *fn = &p->funcs[i];
            fn->has_meta = 1;
            fn->arity = get_u32(&s);
            uint32_t nregs = get_u32(&s);
            if (nregs != fn->nlocals || !counted(&s, nregs, 1, 1)) return failed(&s, err, errlen, "the image is cut short");
            fn->reps = get_new(&s, nregs);
            fn->nblocks = get_u32(&s);
            if (!counted(&s, fn->nblocks, 8, sizeof(MetaBlock))) return failed(&s, err, errlen, "the image is cut short");
            fn->blocks = calloc(fn->nblocks ? fn->nblocks : 1, sizeof(MetaBlock));
            if (!fn->blocks) return failed(&s, err, errlen, "out of memory");
            for (uint32_t b = 0; b < fn->nblocks && s.ok; b++) {
                fn->blocks[b].pc = get_u32(&s);
                fn->blocks[b].nparams = get_u32(&s);
                if (!counted(&s, fn->blocks[b].nparams, 4, sizeof(uint32_t))) return failed(&s, err, errlen, "the image is cut short");
                fn->blocks[b].params = calloc(fn->blocks[b].nparams ? fn->blocks[b].nparams : 1, sizeof(uint32_t));
                if (!fn->blocks[b].params) return failed(&s, err, errlen, "out of memory");
                for (uint32_t k = 0; k < fn->blocks[b].nparams; k++) fn->blocks[b].params[k] = get_u32(&s);
            }
            fn->nloops = get_u32(&s);
            if (!counted(&s, fn->nloops, 4, sizeof(uint32_t))) return failed(&s, err, errlen, "the image is cut short");
            fn->loops = calloc(fn->nloops ? fn->nloops : 1, sizeof(uint32_t));
            if (!fn->loops) return failed(&s, err, errlen, "out of memory");
            for (uint32_t k = 0; k < fn->nloops; k++) fn->loops[k] = get_u32(&s);
        }
    }
    /* the units loaded */
    {
        uint32_t nsessions = get_u32(&s);
        if (!counted(&s, nsessions, 8, sizeof(char *))) return failed(&s, err, errlen, "the image is cut short");
        vm->unit_sessions = calloc(nsessions ? nsessions : 1, sizeof(char *));
        if (!vm->unit_sessions) return failed(&s, err, errlen, "out of memory");
        for (uint32_t i = 0; i < nsessions && s.ok; i++) { vm->unit_sessions[i] = get_string(&s); vm->nunit_sessions = i + 1; }
        uint32_t nexports = get_u32(&s);
        if (!counted(&s, nexports, 16, sizeof(UnitExport))) return failed(&s, err, errlen, "the image is cut short");
        vm->unit_exports = calloc(nexports ? nexports : 1, sizeof(UnitExport));
        if (!vm->unit_exports) return failed(&s, err, errlen, "out of memory");
        vm->unit_exports_cap = nexports;
        for (uint32_t i = 0; i < nexports && s.ok; i++) {
            UnitExport *x = &vm->unit_exports[i];
            x->session = get_u32(&s);
            x->stamp = (int32_t)get_u32(&s);
            x->kind = get_u32(&s);
            x->index = get_u32(&s);
            if (s.ok && (x->session >= vm->nunit_sessions || x->kind > 1
                         || x->index >= (x->kind == 0 ? p->nfuncs : p->nglobals)))
                return failed(&s, err, errlen, "a bad table of the units' exports");
        }
        vm->nunit_exports = nexports;
        vm->unit_return = get_u32(&s);
        if (s.ok && vm->unit_return != UINT32_MAX && vm->unit_return >= p->nfuncs)
            return failed(&s, err, errlen, "a bad table of the units' exports");
        if (s.ok && !unit_exports_rehash(vm)) return failed(&s, err, errlen, "out of memory");
    }
    program_epoch(vm);
    /* as the loader has it (loader.c): the positions in their order */
    for (uint32_t i = 0; i < p->nlines && s.ok; i++) {
        const LineEntry *e = &p->lines[i];
        if (e->pc >= p->code_len || (i > 0 && e->pc < e[-1].pc) || e->file >= p->nfiles || e->line < 1 || e->line > INT32_MAX
            || e->col < 1 || e->col > INT32_MAX || e->inl > p->ninlines)
            return failed(&s, err, errlen, "a bad line table");
    }

    if (!counted(&s, p->nglobals, 10, sizeof(Value))) return failed(&s, err, errlen, "the image is cut short");
    vm->shared->globals = calloc(p->nglobals > 0 ? p->nglobals : 1, sizeof(Value));
    vm->shared->global_set = calloc(p->nglobals > 0 ? p->nglobals : 1, 1);
    if (!vm->shared->globals || !vm->shared->global_set) return failed(&s, err, errlen, "out of memory");
    for (uint32_t i = 0; i < p->nglobals; i++) vm->shared->globals[i] = get_value(&s);
    get(&s, vm->shared->global_set, p->nglobals);
    /* every global set is taken at the next minor collection, wherever the
       heap's objects were put (runtime/gc/gc.h, MINOR_ROOTS) */
    for (uint32_t i = 0; i < p->nglobals; i++) if (vm->shared->global_set[i]) vm->shared->global_set[i] = 1;
    vm->consts_minor = 0;
    for (int i = 0; i < NUM_BUILTIN_EXNS; i++) vm->shared->builtin_exns[i] = get_obj(&s);
    for (int i = 0; i < REAL_BOXES; i++) vm->shared->real_boxes[i] = get_obj(&s);
    vm->fiber->interrupt_mask = get_u32(&s) != 0;
    vm->interrupt_exn = get_obj(&s);
    if (!get_fiber(&s, vm)) return failed(&s, err, errlen, "a bad fiber in the image");
    uint32_t limits = get_u32(&s);
    uint64_t heap_soft = get_u64(&s);
    if (!s.ok || limits > 31 || heap_soft > SIZE_MAX) return failed(&s, err, errlen, "bad limits in the image");
    vm->limit_armed = (int)(limits & 3);
    fiber_pends(vm->fiber, limits >> 2 & PENDING_LIMITS);
    vm->fiber->stack_lent = (int)(limits >> 4 & 1);
    vm->shared->heap_soft = (size_t)heap_soft;
    vm->limit_exn[LIMIT_STACK] = get_obj(&s);
    vm->limit_exn[LIMIT_HEAP] = get_obj(&s);
    vm->loop_exn = NULL;   /* (vm.h) made again at the next loop */
    for (int i = 0; i < VM_RETS; i++) vm->rets[i] = mk_unit();   /* (vm.h) no RESULTX waits across an image */
    for (int i = 0; i < NUM_BUILTIN_EXNS; i++) vm->builtin_packets[i] = NULL;   /* (vm.h) made again once the heap is whole */

    uint64_t sp = get_u64(&s);
    if (!counted(&s, sp, 9, sizeof(Value))) return failed(&s, err, errlen, "the image is cut short");
    vm_grow_stack(vm, (size_t)sp + 1);
    vm->sp = (size_t)sp;
    for (size_t i = 0; i < vm->sp; i++) vm->stack[i] = get_value(&s);
    vm->stack_clean = vm->sp;   /* nothing above it claimed (vm.h, M6) */
    vm_room_set(vm, vm_room(vm, vm->sp));

    /* the frames, the top level's first, which the instruction set makes
       its own once the handlers are read too (vm_frames_install;
       native-frames.md, M3) */
    int frames_active = (int)get_u32(&s);
    uint64_t top = get_u64(&s);
    FrameRecord *records = NULL;
    size_t nrecords = 0;
    if (frames_active) {
        if (top == UINT64_MAX || !counted(&s, top + 1, 24, sizeof(FrameRecord))) return failed(&s, err, errlen, "the image is cut short");
        nrecords = (size_t)top + 1;
        records = malloc(nrecords * sizeof *records);
        if (!records) return failed(&s, err, errlen, "out of memory");
        for (size_t i = 0; i < nrecords && s.ok; i++) {
            records[i].func = get_u32(&s);
            records[i].ret_pc = get_u32(&s);
            records[i].base = (size_t)get_u64(&s);
            records[i].closure = get_obj(&s);
        }
    }
    uint64_t hp = get_u64(&s);
    if (!counted(&s, hp, 20, sizeof(Handler))) { free(records); return failed(&s, err, errlen, "the image is cut short"); }
    vm->hp = (size_t)hp;
    vm->handlers_cap = vm->hp < 64 ? 64 : vm->hp;
    vm->handlers = malloc(vm->handlers_cap * sizeof(Handler));
    if (!vm->handlers) return failed(&s, err, errlen, "out of memory");
    for (size_t i = 0; i < vm->hp && s.ok; i++) {
        vm->handlers[i].pc = get_u32(&s);
        vm->handlers[i].sp = (size_t)get_u64(&s);
        vm->handlers[i].fp = (size_t)get_u64(&s);
        vm->handlers[i].native = NULL;
    }
    {
        const char *why = NULL;
        int installed = vm_frames_install(vm, records, nrecords, &why);
        free(records);
        if (!installed) return failed(&s, err, errlen, why);
    }

    uint64_t nfiles = get_u64(&s);
    if (!s.ok || nfiles < 3) return failed(&s, err, errlen, "the image is cut short");
    for (uint64_t k = 0; k < nfiles && s.ok; k++) {
        size_t i;
        OpenFile *f = vm_file_new(vm, &i);
        if (!f) return failed(&s, err, errlen, "out of memory");
        if (i < 3) f->fd = (int)i;
        int fd = (int)get_u32(&s);
        f->mode = get_u8(&s);
        if (f->mode > 3) return failed(&s, err, errlen, "a bad file in the image");
        if (kind == IMAGE_FORK) {
            /* the descriptors came with the child */
            if (i >= 3 && s.ok) f->fd = fd;
        } else {
            /* nothing was inherited: open the file again where it was left.
               A file written to is not emptied, and one written to alone is
               not asked to be readable. */
            char *path = get_string(&s);
            int64_t at = (int64_t)get_u64(&s);
            if (!s.ok) { free(path); break; }
            if (i >= 3 && path && path[0]) {
                f->fd = sys_open_file(path, f->mode == 1 ? SYS_OPEN_REWRITE : f->mode == 3 ? SYS_OPEN_UPDATE : f->mode);
                if (f->fd < 0) {
                    free(path);
                    return failed(&s, err, errlen, "a file the image was saved with cannot be opened again");
                }
                if (at >= 0 && f->mode != 2) (void)sys_lseek_fd(f->fd, at, SEEK_SET);
                f->path = path;
            } else {
                free(path);
            }
        }
        Value buffer = get_value(&s), waiting = get_value(&s), room = get_value(&s);
        if (val_is_ptr(buffer) && val_is_ptr(waiting) && val_is_ptr(room)) file_buffer(vm, f, buffer, waiting, room);
    }
    Value uncaught = get_value(&s);
    if (val_is_ptr(uncaught)) vm->shared->uncaught = vm_handle_new(vm, uncaught) + 1;
    get(&s, magic, sizeof magic);
    if (!s.ok || memcmp(magic, IMAGE_MAGIC, sizeof magic) != 0 || !p->code)
        return failed(&s, err, errlen, "the image is cut short");
    fclose(s.f);
    /* every pointer is a distance from the start of the heap, and one more:
       moving them by where the heap is now both places them and checks that
       they are in it */
    if (!heap_relocate(vm, 2)) {
        snprintf(err, errlen, "the heap of the image is not sound");
        return 0;
    }
    if (!roots_sound(vm)) {
        snprintf(err, errlen, "the heap of the image is not sound");
        return 0;
    }
    if (!fiber_sound(vm)) {
        snprintf(err, errlen, "a bad fiber in the image");
        return 0;
    }
    /* (what an uncaught exception leaves to be run: vm_last_words) */
    if (vm->shared->uncaught && obj_kind(val_ptr(vm_handle_get(vm, vm->shared->uncaught - 1))) != K_CLOSURE) {
        snprintf(err, errlen, "a bad function in the image");
        return 0;
    }
    /* An image carries code, and since Runtime.restore it comes from a file
       like any other: it is checked as a .rbc is, and then the places this
       world is stopped at are checked to be instructions of it. */
    {
        uint8_t *starts = validate_program(p, err, errlen);
        if (!starts) return 0;
        int ok = vm->pc < p->code_len && starts[vm->pc];
        if (ok && vm->frames_active) {
            FrameRef *fr;
            size_t nf = vm_frames_from(vm, 0, &fr);
            if (!nf) ok = 0;
            for (size_t i = 0; ok && i < nf; i++)
                ok = fr[i].func < p->nfuncs
                     && fr[i].base <= vm->sp
                     && (i == 0 || (fr[i].ret_pc < p->code_len && starts[fr[i].ret_pc]))
                     && (!fr[i].closure || obj_kind(fr[i].closure) == K_CLOSURE
                         /* a suspension's code runs with it as its closure, which may have its value since */
                         || obj_kind(fr[i].closure) == K_THUNK || obj_kind(fr[i].closure) == K_IND);
        }
        for (size_t i = 0; ok && i < vm->hp; i++)
            ok = vm->handlers[i].pc < p->code_len && starts[vm->handlers[i].pc]
                 && vm->handlers[i].sp <= vm->sp
                 && (!vm->frames_active || vm->handlers[i].fp <= vm_frame_id(vm));
        free(starts);
        if (!ok) {
            snprintf(err, errlen, "the image stopped somewhere its program does not go");
            return 0;
        }
    }
    /* The image was written inside the primitive that made it, whose
       argument is still on the stack. What replaces it is what that call
       gives back in the world that starts again: 0 for the child of a fork,
       and 1 -- `Restored` -- for the program that saved itself. */
    if (vm->sp == 0) { snprintf(err, errlen, "the image has nothing on its stack"); return 0; }
    if (kind == IMAGE_FORK) fiber_ends(vm, vm->stack[vm->sp - 1]);
    vm->sp--;
    vm_push(vm, mk_int(kind == IMAGE_FORK ? 0 : 1));
    vm_view(vm);
    vm_builtin_packets(vm);   /* the world whole: what raises a built-in exception made (vm.h) */
    *foreign_floor = floor;
    return 1;
}

/* The world of an image in its place: the user's interrupt caught again
   where it caught it, at the flag of the VM that runs it now (an image
   read into a world of its own is moved, vm_become), with none waiting;
   and given back to the system where it did not */
static void interrupt_again(VM *vm) {
    vm_interrupt_bits(vm, ~0, vm_pending_bit(vm));   /* what was pending at the save (vm_limit_passed, Fiber.pending) */
    /* the calls' poll (vm.h, M6), and native code's allocations' (D30 B);
       of the program's first worker */
    VM *first = vm->shared->workers;
    if (first != vm) vm_interrupt_bits(first, 1, 0);
    if (vm->shared->sched.catches) sys_interrupt_catch(&first->interrupt, &first->stack_room, &first->alloc_limit, fiber_interrupted, first);
    else sys_interrupt_leave(&first->interrupt);
}

int vm_resume(VM *vm, const char *token, char *err, size_t errlen) {
    uint64_t floor;
    if (!read_image(vm, sys_resume(token), IMAGE_FORK, &floor, err, errlen)) return 0;
    (void)foreign_restore_identity_floor(floor);
    interrupt_again(vm);
    return 1;
}

int vm_restore(VM *vm, const char *path, char *err, size_t errlen) {
    uint64_t floor;
    if (!read_image(vm, sys_fopen(path, "rb"), IMAGE_SAVE, &floor, err, errlen)) return 0;
    (void)foreign_restore_identity_floor(floor);
    interrupt_again(vm);
    return 1;
}

/* Runtime.restore: this world becomes the one in the file, bytecode and all,
   so what runs afterwards may be another program. The image is read into a
   world of its own and only moved over once it is whole: a file that is not
   an image, or is cut short, leaves this world running and able to raise.
   The world that was here is let go -- its files closed, its heap and its
   program freed -- which is what a program that restores in a loop needs. */
int vm_become(VM *vm, const char *path) {
    if (foreign_live(vm->shared->foreign) || vm->addresses_used || vm->fiber->bound || fiber_others(vm)) { vm->fiber->io_errno = EBUSY; sys_set_errno(EBUSY); return 0; }
    VM *next = vm_new();
    uint64_t floor;
    char err[256];
    if (!next) { vm->fiber->io_errno = ENOMEM; return 0; }
    vm_run_options(next, vm);
    if (vm->shared->stack_limit == STACK_LIMIT_DEFAULT) next->shared->stack_limit = 0;   /* the default the image's to set */
    /* (its CAF tables are made afresh, from the image's code: runtime/gc/caf.c) */
    next->shared->io_name = vm->shared->io_name;
    if (!vm->shared->slice) next->shared->slice = vm->shared->sched.polls;   /* (nat_load) */
    files_flush(vm);
    if (!read_image(next, sys_fopen(path, "rb"), IMAGE_SAVE, &floor, err, sizeof err)) {
        vm_release(next);
        free(next);
        vm->fiber->io_errno = EINVAL;
        return 0;
    }
    /* the JIT's options are this process's, not the image's (runtime/register),
       and so are the collector's log and its check (runtime/gc/); but the
       native code that it was given for its program is not this one's: with
       none, this world may be saved, and debugged, as any */
    next->shared->jit.native = next->shared->jit.native_rbc = NULL;
    next->callback_loop = vm->callback_loop; /* process-local engine entry */
    /* and what tells the collector which registers of a frame that waits are
       live, which a loop gives as it is entered, and this one goes on
       (register/interp.c, vm_loop): without it all of them are, as they are
       to a debugger, which goes with this world (debug.c, dbg_set_on) */
    const struct Debugger *dbg = vm->shared->dbg;
    next->shared->frame_live = dbg && dbg->on ? dbg->frame_live : vm->shared->frame_live;
    next->shared->frame_more = vm->shared->frame_more;
    /* and so is runtime/register's return trampoline, where the frames of
       the image return when compiled code runs them (M6) */
    next->shared->ret_tramp = vm->shared->ret_tramp;
    next->shared->ret_word = vm->shared->ret_word;   /* (native-frames.md, M4) */
    next->shared->barrier_stub = vm->shared->barrier_stub;   /* (M5) */
#ifdef RUNE_BARRIER_CARDS
    heap_cards(next);   /* compiled code goes on in this world with no vm_loop entered, which gives a VM its table */
#endif
    vm_frames_to_interpreter(next);
    /* the JIT's state goes on, its code for the program before let go when
       it is next asked for (jit_make), which the epoch tells it */
    next->shared->jit_program = vm->shared->jit_program;
    next->prog_epoch += vm->prog_epoch;
    next->apply = vm->apply;
    next->shared->host = vm->shared->host;
    next->shared->gc_log = vm->shared->gc_log;
    next->gc_log_t0 = vm->gc_log_t0;
    next->events = vm->events;
    next->shared->events_file = vm->shared->events_file;
    next->shared->events_from = vm->shared->events_from;
    JitOwn own = vm->jit_own;   /* and the worker's part of it, which is not to go with this world */
    memset(&vm->jit_own, 0, sizeof own);
    /* the context of operations that wait too: the process's, in which
       nothing waits, no other fiber being there, once the alarm is the
       system's again, as it is until the first spawn */
    fiber_alarm_given(vm);
    struct Io *io = vm->io;
    struct IoHub *io_hub = vm->shared->io_hub;
    vm->io = NULL;
    vm->shared->io_hub = NULL;
    /* and the workers, which stand still and have no fiber */
    struct World *world = vm->shared->world;
    struct Worker *worker = vm->own;
    VM *first = vm->shared->workers, *after = vm->next_worker;
    /* Nothing of this world is read again, so it goes before the other takes
       its place; the path was copied out of the heap by the caller. */
    if (vm_release(vm)) {
        vm->jit_own = own;
        vm->io = io;
        vm->shared->io_hub = io_hub;
        vm->fiber->io_errno = foreign_error(vm->shared->foreign)->error_number;
        sys_set_errno(vm->fiber->io_errno);
        vm_destroy(next);
        return 0;
    }
    (void)foreign_restore_identity_floor(floor);
    /* what the three structs hold, into this VM's three */
    VMShared *shared = vm->shared;
    Fiber *fiber = vm->fiber;
    *shared = *next->shared;
    *fiber = *next->fiber;
    *vm = *next;
    free(next);
    vm->jit_own = own;
    vm->shared = shared;
    shared->io_hub = io_hub;
    vm->io = io;
    world_runs(vm, fiber);
    vm->own = worker;
    shared->fibers = shared->sched.first = fiber;   /* (the world of an image has one) */
    if (shared->sched.catches) shared->sched.catches = fiber;
    fiber->seen = vm->seen = &shared->first_seen;
    shared->workers = vm;
    vm->next_worker = NULL;
    vm_view(vm);
    if (shared->barrier_stub) vm_frames_mark_low(vm, vm->fp_low);   /* the barrier where the frames were read without one */
    if (world) {
        collect_minor(vm);   /* what was made as the image was read, by one worker as yet */
        shared->workers = first;
        shared->world = world;
        collectors_forget(vm);   /* (blocks of the heap that went) */
        sched_holds(&fiber->task);
        vm->next_worker = after;
        FOR_WORKERS(vm, k) if (k != vm) for (int i = 0; i < VM_RETS; i++) k->rets[i] = mk_unit();   /* (roots, of the heap that went) */
        if (!program_code_stays(&vm->prog)) vm_limit(vm, "the system has no range of addresses for the program's code");
        vm_view(vm);
        vm_isa_workers(vm);
        nursery_start(vm, vm->gc.nursery_size);
    }
    interrupt_again(vm);
    return 1;
}

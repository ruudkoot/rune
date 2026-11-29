/* The runtime: what a VM does besides dispatching instructions. The frames
   and handlers, raising, the trace of a failure, structural equality, how a
   program begins and how a run ends. runevm-stack is interp.c and main.c on top
   of it, heap.c, loader.c, prims.c, image.c and a system layer, and so is a
   program that runeopt made (docs/native.md). */
#include "gc/gc.h"
#include "sys/sys.h"
#include "intinf.h"
#include "foreign.h"
#include <stdarg.h>

/* Where a frame is stopped: the instruction being executed in the innermost
   one, and the call it is waiting on in every other. A pc points past the
   instruction it is in, so one byte back is inside it, and an entry of the
   line table never begins in the middle of an instruction. */
static uint32_t frame_pc(const FrameRef *f) {
    return f->pc > 0 ? f->pc - 1 : 0;
}

/* The frames, innermost first, under a message that has already been
   printed. A frame whose position the program does not carry -- there is
   none for a file compiled before M5, and none for the outermost frame of a
   resumed image -- is named without one. Where the code a frame is stopped
   in was inlined from other functions, each is a frame of its own, at the
   place the next called it from (the line table, docs/bytecode.md). */
void vm_print_trace(VM *vm, FILE *out) {
    const Program *p = &vm->prog;
    FrameRef fr;
    for (int more = vm_frame_top(vm, &fr); more; more = vm_frame_down(vm, &fr)) {
        uint32_t f = fr.func;
        const char *name = f < p->nfuncs ? p->funcs[f].name : "?";
        const LineEntry *e = line_at(p, frame_pc(&fr));
        if (e && e->file < p->nfiles) {
            TraceFrame fs[64];
            uint32_t n = trace_frames(p, e, name, fs, 64);
            for (uint32_t j = 0; j < n; j++)
                fprintf(out, "  in %s at %s:%u:%u\n", fs[j].name, p->files[fs[j].file], fs[j].line, fs[j].col);
        } else
            fprintf(out, "  in %s\n", name);
    }
}

void vm_fatal(VM *vm, const char *fmt, ...) {
    /* a fatal error met in telling of one -- frames found broken by the
       walk that names the function and prints the trace -- is told
       alone, without the frames */
    static int telling;
    int first = !telling++;
    va_list ap;
    fflush(stdout);
    FrameRef top;
    int named = first && vm_frame_top(vm, &top) && top.func < vm->prog.nfuncs;
    fprintf(stderr, "runevm: fatal error at pc %u", vm->pc);
    if (named) fprintf(stderr, " in %s", vm->prog.funcs[top.func].name);
    fprintf(stderr, ": ");
    va_start(ap, fmt);
    vfprintf(stderr, fmt, ap);
    va_end(ap);
    fprintf(stderr, "\n");
    if (first) vm_print_trace(vm, stderr);
    exit(2);
}

/* A stack that would exceed --stack-size: a recursion without end, most
   likely, which is stopped here rather than at the machine's memory. The
   limit bounds the bytes of the stack's three arrays together -- its
   values, and the frames and handlers beside them (runevm-stack's and
   runeopt's frames; runevm's are in the values) -- not each. A VM made
   without vm_init (one an image is read into) has the default. */
#define STACK_LIMIT_DEFAULT ((size_t)1 << 30)   /* 1 GiB: 134 million values, the frames and handlers among them */
static size_t stack_limit(const VM *vm) { return vm->stack_limit ? vm->stack_limit : STACK_LIMIT_DEFAULT; }
static size_t stack_bytes(const VM *vm) {
    return vm->stack_cap * sizeof(Value) + vm->frames_cap * sizeof(Frame) + vm->handlers_cap * sizeof(Handler);
}
/* The capacity one of the three may grow to, from cap, of elements of size
   bytes, to hold need of them: doubled from cap (first where it has none)
   until it holds them, and no further than the limit leaves beside the
   other two; 0 where even need is past it, a stack overflow */
static size_t stack_grown(const VM *vm, size_t cap, size_t first, size_t need, size_t size) {
    size_t ncap = cap ? cap : first;
    while (ncap < need) ncap *= 2;
    size_t others = stack_bytes(vm) - cap * size, limit = stack_limit(vm);
    if (others > limit || need > (limit - others) / size) return 0;
    size_t most = (limit - others) / size;
    return ncap < most ? ncap : most;
}
void vm_limit(VM *vm, const char *message) {
    fflush(stdout);
    fprintf(stderr, "runevm: %s\n", message);
    vm_print_trace(vm, stderr);
    exit(2);
}
static void stack_overflow(VM *vm) {
    fprintf(stderr, "runevm: stack overflow: the stack would exceed %zu bytes (--stack-size N raises the limit)\n", stack_limit(vm));
    exit(2);
}

void vm_grow_stack(VM *vm, size_t need) {
    if (need <= vm->stack_cap) return;
    size_t ncap = stack_grown(vm, vm->stack_cap, 1024, need, sizeof(Value));
    if (!ncap) stack_overflow(vm);
    Value *ns = realloc(vm->stack, ncap * sizeof(Value));
    if (!ns) { fprintf(stderr, "runevm: out of memory (stack)\n"); exit(2); }
    vm->stack = ns;
    vm->stack_cap = ncap;
    if (vm->stack_room) vm->stack_room = vm_room(vm, vm->stack_clean);   /* where the clean part ends now */
}

void vm_grow_frames(VM *vm) {
    size_t ncap = stack_grown(vm, vm->frames_cap, 256, vm->frames_cap + 1, sizeof(Frame));
    if (!ncap) stack_overflow(vm);
    Frame *nf = realloc(vm->frames, ncap * sizeof(Frame));
    if (!nf) { fprintf(stderr, "runevm: out of memory (frames)\n"); exit(2); }
    vm->frames = nf;
    vm->frames_cap = ncap;
}

/* The stack's clean part is the calls' poll too (vm.h): an interrupt that
   comes as it is written (the system's handler makes it 0) is seen after
   it, the flag read again once the write is done */
static void clean_written(VM *vm) {
#if defined(__GNUC__)
    __atomic_thread_fence(__ATOMIC_SEQ_CST);
#endif
    if (vm->interrupt) vm_poll_soon(vm);
}
void vm_poll_soon(VM *vm) {
    if (!(vm->interrupt & 2) && vm->interrupt_mask) return;   /* held by the mask, which raises it as it goes */
    vm->stack_room = 0;
}
void vm_claim_stack(VM *vm, size_t need) {
    vm_grow_stack(vm, need);
    size_t to = need + CLEAN_AHEAD < vm->stack_cap ? need + CLEAN_AHEAD : vm->stack_cap;
    if (to <= vm->stack_clean) {   /* claimed already, but for an interrupt's 0 */
        vm->stack_room = vm_room(vm, vm->stack_clean);
        clean_written(vm);
        return;
    }
    /* from the clean part's end, which an interrupt may have made 0 */
    for (size_t k = vm->stack_clean > vm->sp ? vm->stack_clean : vm->sp; k < to; k++) vm->stack[k] = mk_unit();
    vm->stack_clean = to;
    vm->stack_room = vm_room(vm, to);
    clean_written(vm);
}
void vm_clean_stack(VM *vm) {
    size_t to = vm->sp + CLEAN_AHEAD < vm->stack_clean ? vm->sp + CLEAN_AHEAD : vm->stack_clean;
    for (size_t k = vm->sp; k < to; k++) vm->stack[k] = mk_unit();
    if (to > vm->sp) {
        vm->stack_clean = to;
        if (vm->stack_room) vm->stack_room = vm_room(vm, to);
        clean_written(vm);
    }
}

void vm_push_handler(VM *vm, uint32_t pc) {
    if (vm->hp >= vm->handlers_cap) {
        size_t ncap = stack_grown(vm, vm->handlers_cap, 64, vm->handlers_cap + 1, sizeof(Handler));
        if (!ncap) stack_overflow(vm);
        Handler *nh = realloc(vm->handlers, ncap * sizeof(Handler));
        if (!nh) { fprintf(stderr, "runevm: out of memory (handlers)\n"); exit(2); }
        vm->handlers = nh;
        vm->handlers_cap = ncap;
    }
    vm->handlers[vm->hp].pc = pc;
    vm->handlers[vm->hp].sp = vm->sp;
    vm->handlers[vm->hp].fp = vm_frame_id(vm);
    vm->handlers[vm->hp].func = vm->func;   /* runtime/register's; nothing's in runevm-stack */
    vm->handlers[vm->hp].native = NULL;
    vm->hp++;
}

/* A list cell is one object, the constructor :: (TAG_CONS, 1) of the two
   fields of its argument, head and tail -- a constructor whose argument is a
   tuple is made of its fields (lib/compiler/backend/rep.sml; middle-end M11). */
void vm_cons(VM *vm) {
    Obj *cell = vm_alloc_fields(vm, K_CON, TAG_CONS, 2);
    obj_fill_field(cell, 0, vm->stack[vm->sp - 1]);
    obj_fill_field(cell, 1, vm->stack[vm->sp - 2]);
    vm->sp -= 2;
    vm_push(vm, mk_ptr(cell));
}

/* --- structural equality --- */
int values_equal(VM *vm, Value a, Value b) {
    typedef struct { Obj *x, *y; uint32_t next; } Pending;
    Pending local[32], *pending = local;
    size_t count = 0, capacity = 32, steps = 0;
    size_t limit = vm->equality_work ? vm->equality_work : 1000000;
    int equal = 0;
    for (;;) {
        if (steps == limit) {
            if (pending != local) free(pending);
            vm_limit(vm, "equality work limit exceeded");
        }
        steps++;
        if (val_tag(a) != val_tag(b)) break;
        switch (val_tag(a)) {
        case T_UNIT: goto matched;
        case T_INT: case T_CHAR: case T_CON0:
            if (!val_same_imm(a, b)) goto done;
            goto matched;
        case T_WORD:
            if (val_word(a) != val_word(b)) goto done;
            goto matched;
        case T_REAL:
            if (val_real(a) != val_real(b)) goto done;
            goto matched;
        case T_PTR: {
            Obj *x = val_ptr(a), *y = val_ptr(b);
            if (x == y) goto matched;
            if (obj_kind(x) != obj_kind(y)) goto done;
            switch (obj_kind(x)) {
            case K_STRING:
                if (obj_len(x) != obj_len(y) || memcmp(obj_bytes(x), obj_bytes(y), obj_len(x)) != 0) goto done;
                goto matched;
            case K_REF: case K_ARRAY: case K_BYTES: case K_REALS: case K_CLOSURE: case K_EXNCON:
                goto done;
            case K_CON:
                if (obj_contag(x) != obj_contag(y)) goto done;
                /* fall through */
            case K_TUPLE: case K_EXN:
                if (obj_len(x) != obj_len(y)) goto done;
                if (obj_len(x) == 0) goto matched;
                if (obj_len(x) > 1) {
                    if (count == 65536) {
                        if (pending != local) free(pending);
                        vm_limit(vm, "equality exceeds 65536 pending comparisons");
                    }
                    if (count == capacity) {
                        size_t cap = capacity * 2;
                        Pending *grown = malloc(cap * sizeof(Pending));
                        if (!grown) {
                            if (pending != local) free(pending);
                            vm_fatal(vm, "out of memory comparing values");
                        }
                        memcpy(grown, pending, count * sizeof(Pending));
                        if (pending != local) free(pending);
                        pending = grown;
                        capacity = cap;
                    }
                    pending[count++] = (Pending){ x, y, 1 };
                }
                a = obj_field(x, 0);
                b = obj_field(y, 0);
                continue;
            default: goto done;
            }
        }
        default: goto done;
        }
matched:
        if (count == 0) { equal = 1; break; }
        Pending *p = &pending[count - 1];
        a = obj_field(p->x, p->next);
        b = obj_field(p->y, p->next);
        p->next++;
        if (p->next == obj_len(p->x)) count--;
    }
done:
    if (pending != local) free(pending);
    return equal;
}

/* --- exceptions --- */
static void print_exn_payload(FILE *out, Value v) {
    if (val_same_imm(v, mk_unit())) return;   /* under the word, unit and 0 are one immediate */
    switch (val_tag(v)) {
    case T_UNIT: break;
    case T_INT: fprintf(out, " %lld", (long long)val_imm(v)); break;
    case T_WORD: fprintf(out, " 0wx%llX", (unsigned long long)val_word(v)); break;
    case T_REAL: fprintf(out, " %g", val_real(v)); break;
    case T_CHAR: fprintf(out, " #\"%c\"", (int)val_imm(v)); break;
    case T_PTR:
        if (obj_kind(val_ptr(v)) == K_STRING) fprintf(out, " \"%.*s\"", (int)obj_len(val_ptr(v)), obj_bytes(val_ptr(v)));
        else fprintf(out, " <value>");
        break;
    default: fprintf(out, " <value>");
    }
}

int vm_raise(VM *vm, Value exn) {
    /* the debugger's stop at a raise, before anything unwinds (runtime/debug.c) */
    if (vm->dbg && vm->dbg->raise_mode && dbg_raise(vm, exn)) return 1;
    if (vm->hp == 0) {
        fflush(stdout);
        fprintf(stderr, "runevm: uncaught exception ");
        if (val_is(exn, T_PTR) && obj_kind(val_ptr(exn)) == K_EXN) {
            Value con = obj_field(val_ptr(exn), 0);
            if (val_is(con, T_PTR) && obj_kind(val_ptr(con)) == K_EXNCON) {
                Value name = obj_field(val_ptr(con), 0);
                if (val_is(name, T_PTR) && obj_kind(val_ptr(name)) == K_STRING)
                    fprintf(stderr, "%.*s", (int)obj_len(val_ptr(name)), obj_bytes(val_ptr(name)));
            }
            print_exn_payload(stderr, obj_field(val_ptr(exn), 1));
        } else {
            fprintf(stderr, "<invalid exception value>");
        }
        fprintf(stderr, "\n");
        vm_print_trace(vm, stderr);
        vm_exit(vm, 1);
    }
    /* a raise that leaves the code the REPL runs: its frames kept */
    if (vm->raise_mark && vm->hp == vm->raise_mark && vm->frames_active) {
        size_t base = vm->handlers[vm->hp - 1].fp;
        vm->raise_n = 0;
        FrameRef fr;
        for (int more = vm_frame_top(vm, &fr); more && fr.id > base && vm->raise_n < 64; more = vm_frame_down(vm, &fr)) {
            vm->raise_frames[vm->raise_n].func = fr.func;
            vm->raise_frames[vm->raise_n].pc = fr.pc;
            vm->raise_n++;
        }
    }
    Handler h = vm->handlers[--vm->hp];
    vm_frame_unwind(vm, h.fp, h.func);
    CENSUS_UNWIND(vm);
    vm->sp = h.sp;
    vm_push(vm, exn);
    vm->pc = h.pc;
    return 1;
}

/* The built-in exceptions' packets (VM.builtin_packets), counted as the
   constructors are: eight objects of 24 bytes as a program begins, which
   each raise of one no longer makes. */
void vm_builtin_packets(VM *vm) {
    CENSUS_RUNTIME_BEGIN();
    for (int i = 0; i < NUM_BUILTIN_EXNS; i++) {
        if (vm->builtin_packets[i]) continue;
        Obj *e = vm_alloc_fields(vm, K_EXN, 0, 2);
        obj_fill_field(e, 0, mk_ptr(vm->builtin_exns[i]));
        obj_fill_field(e, 1, mk_unit());
        vm->builtin_packets[i] = e;
    }
    CENSUS_RUNTIME_END();
}

int vm_raise_builtin(VM *vm, int k) {
    return vm_raise(vm, mk_ptr(vm->builtin_packets[k]));
}

/* ENTER of a suspension under evaluation: Loop raised (vm.h, loop_exn) */
int vm_raise_loop(VM *vm) {
    CENSUS_RUNTIME_BEGIN();
    if (!vm->loop_exn) {
        Obj *name = vm_string_from(vm, "Loop", 4);
        vm_push(vm, mk_ptr(name));
        Obj *con = vm_alloc_fields(vm, K_EXNCON, 0, 1);
        obj_fill_field(con, 0, vm_pop(vm));
        vm->loop_exn = con;
    }
    Obj *e = vm_alloc_fields(vm, K_EXN, 0, 2);
    obj_fill_field(e, 0, mk_ptr(vm->loop_exn));
    obj_fill_field(e, 1, mk_unit());
    CENSUS_RUNTIME_END();
    return vm_raise(vm, mk_ptr(e));
}

/* The user's interrupt, taken at a poll where vm_interrupted (D11): the
   flag cleared and the exception rt_interrupt_catch gave raised, as RAISE
   raises it, from the instruction the VM is at. The flag is set by no
   handler but the one installed with the exception, so there is one. */
int vm_interrupt(VM *vm) {
    vm->interrupt = vm->dbg && vm->dbg->on ? 2 : 0;   /* the debugger's bit stays */
    if (!vm->interrupt_exn) vm_fatal(vm, "an interrupt with no exception to raise");
    return vm_raise(vm, mk_ptr(vm->interrupt_exn));
}

/* A program begins: the builtin exception constructors, then a frame for
   function 0 applied to unit, at its first instruction. What vm_run does
   before its loop, and what a program runeopt made does before its code. */
void vm_start(VM *vm) {
    Program *p = &vm->prog;

    /* builtin exception constructors */
    static const char *const builtin_names[NUM_BUILTIN_EXNS] =
        { "Match", "Bind", "Overflow", "Div", "Subscript", "Size", "Chr", "Domain" };
    for (int i = 0; i < NUM_BUILTIN_EXNS; i++) {
        Obj *name = vm_string_from(vm, builtin_names[i], (uint32_t)strlen(builtin_names[i]));
        vm_push(vm, mk_ptr(name));
        Obj *con = vm_alloc_fields(vm, K_EXNCON, 0, 1);
        obj_fill_field(con, 0, vm_pop(vm));
        vm->builtin_exns[i] = con;
    }
    vm_builtin_packets(vm);

    /* toplevel frame: function 0 applied to unit */
    vm_frame_top_level(vm);
    vm->pc = p->funcs[0].code_offset;
}

/* Set by a program runeopt made (runtime/native/native.c): whether the world of an image
   runs the program it carries, which Runtime.restore asks (vm_become). */
int (*vm_same_program)(const VM *world) = NULL;

/* A VM about to load a program: the three standard files, and a heap whose
   semispace is `heap` bytes. */
void vm_init(VM *vm, size_t heap) {
    vm->files_cap = 8;
    vm->files = calloc(vm->files_cap, sizeof(FILE *));
    vm->file_modes = calloc(vm->files_cap, 1);
    vm->file_paths = calloc(vm->files_cap, sizeof(char *));
    vm->files[0] = stdin; vm->files[1] = stdout; vm->files[2] = stderr;
    vm->file_modes[1] = vm->file_modes[2] = 1;
    vm->nfiles = 3;
    if (!vm->stack_limit) vm->stack_limit = STACK_LIMIT_DEFAULT;
    vm->unit_return = UINT32_MAX;
    vm->apply_stubs = NULL;
    vm->apply_kmax = vm->apply_rmax = 0;
    vm->apply_return = UINT32_MAX;
    vm->apply_nfuncs = 0;
    heap_init(vm, heap);
}

/* Also for a VM that an image was read into only in part (vm_resume). */
int vm_release(VM *vm) {
    if (foreign_destroy(vm->foreign)) return -1;
    vm->foreign = NULL;
    dbg_free(vm);
    program_free_meta(&vm->prog);
    for (uint32_t i = 0; vm->prog.funcs && i < vm->prog.nfuncs; i++) free(vm->prog.funcs[i].name);
    free(vm->prog.funcs);
    free(vm->prog.consts);
    free(vm->prog.const_kinds);
    free(vm->prog.code);
    for (uint32_t i = 0; vm->prog.files && i < vm->prog.nfiles; i++) free(vm->prog.files[i]);
    free(vm->prog.files);
    free(vm->prog.lines);
    for (uint32_t i = 0; vm->prog.inlines && i < vm->prog.ninlines; i++) free(vm->prog.inlines[i].name);
    free(vm->prog.inlines);
    caf_free(vm);
    free(vm->globals);
    free(vm->global_set);
    for (uint32_t i = 0; i < vm->nunit_sessions; i++) free(vm->unit_sessions[i]);
    free(vm->unit_sessions);
    free(vm->unit_exports);
    free(vm->unit_table);
    free(vm->apply_stubs);
    free(vm->stack);
    free(vm->frames);
    free(vm->frame_buf);
    free(vm->handlers);
    free(vm->handles);
    heap_chunks_release(vm);
    for (size_t i = 3; i < vm->nfiles; i++) if (vm->files[i]) fclose(vm->files[i]);
    for (size_t i = 0; vm->file_paths && i < vm->nfiles; i++) free(vm->file_paths[i]);
    free(vm->files);
    free(vm->file_modes);
    free(vm->file_paths);
    if (vm->owns_args) {
        for (int i = 0; vm->argv && i < vm->argc; i++) free(vm->argv[i]);
        free(vm->argv);
        free((char *)vm->progname);
    }
    return 0;
}

int vm_destroy(VM *vm) {
    if (vm_release(vm)) return -1;
    free(vm);
    return 0;
}

void vm_exit(VM *vm, int status) {
    fflush(stdout);
    CENSUS_EXIT(vm);
    if (vm->intinf_stats) vm_intinf_report(vm, stderr);
    if (vm->count)
        fprintf(stderr, "runevm: count: %llu instructions, %llu bytes, %llu objects\n",
                (unsigned long long)vm->instructions, (unsigned long long)vm->bytes_allocated,
                (unsigned long long)vm->objects_allocated);
    if (vm->stats)
        fprintf(stderr, "runevm: %zu collections, %llu bytes allocated, semispace %zu bytes, %zu live, "
                "copied %llu, max live %zu, gc %lld us, longest %lld us\n",
                vm->gc_count, (unsigned long long)vm->bytes_allocated, vm->gc.size, heap_used(vm),
                (unsigned long long)vm->copied, vm->max_live, (long long)(vm->gc_user_us + vm->gc_sys_us),
                (long long)vm->gc_longest_us);
    if (vm->stats && vm->caf) caf_stats(vm, stderr);
    if (vm->stats && vm->gc.nursery)   /* the nursery's (runtime/gc/minor.c) */
        fprintf(stderr, "runevm: nursery %zu bytes: %llu minor and %llu full collections, promoted %llu, "
                "large objects %llu (%llu bytes), %zu bytes of them live\n",
                vm->gc.nursery_size, (unsigned long long)vm->gc.minors, (unsigned long long)vm->gc.fulls,
                (unsigned long long)vm->gc.promoted, (unsigned long long)vm->gc.large_objects,
                (unsigned long long)vm->gc.large_bytes, vm->gc.los_bytes);
    if (vm->stats && vm->gc.cycles + vm->gc.slices)   /* the low-pause collector's (runtime/gc/cycle.c) */
        fprintf(stderr, "runevm: %llu cycles of incremental marking, in %llu slices\n",
                (unsigned long long)vm->gc.cycles, (unsigned long long)vm->gc.slices);
    if (vm->stats && vm->boxes_allocated)   /* the representation's own, which --count leaves out (vm.h) */
        fprintf(stderr, "runevm: %llu boxes, %llu bytes\n",
                (unsigned long long)vm->boxes_allocated, (unsigned long long)vm->box_bytes_allocated);
    /* for measuring the collector: the process's peaks, and the
       collector's time on the monotonic clock (docs/runtime.md) */
    const char *memstat = sys_getenv("RUNE_MEMSTAT");
    if (vm->stats && memstat && strcmp(memstat, "1") == 0) {
        uint64_t resident, peak_resident, peak_virtual;
        sys_mem_usage(&resident, &peak_resident, &peak_virtual);
        fprintf(stderr, "runevm: memstat: VmPeak %llu kB, VmHWM %llu kB, gc %lld ns, longest %lld ns\n",
                (unsigned long long)(peak_virtual / 1024), (unsigned long long)(peak_resident / 1024),
                (long long)vm->gc_ns, (long long)vm->gc_longest_ns);
    }
    heap_log_close(vm);
    fflush(stderr);
    if (vm_destroy(vm)) foreign_abandon(vm->foreign);
    exit(status);
}

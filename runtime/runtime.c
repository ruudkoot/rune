/* The runtime: what a VM does besides dispatching instructions. The frames
   and handlers, raising, the trace of a failure, structural equality, how a
   program begins and how a run ends. runevm-stack is interp.c and main.c on top
   of it, heap.c, loader.c, prims.c, image.c and a system layer. */
#include "gc/gc.h"
#include "fiber.h"
#include "world.h"
#include "events.h"
#include "io_ops.h"
#include "sys/sys.h"
#include "intinf.h"
#include "foreign.h"
#include "callback.h"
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
        const LineEntry *e = line_in(p, f, frame_pc(&fr));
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
    va_list ap;
    if (vm->own && vm->own->collects) {   /* (in a collection by several: told in who stopped the world for it) */
        char what[200];
        va_start(ap, fmt);
        vsnprintf(what, sizeof what, fmt, ap);
        va_end(ap);
        vm = world_fails(vm, FAILS_FATAL, what);
    }
    int first = !vm->telling++;
    world_ends(vm);
    files_flush_standard(vm);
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
    vm_stop(vm, 2);
}

void vm_stop(VM *vm, int status) {
    world_ends(vm);
    vm_isa_report(vm);
    files_last(vm);
    events_close(vm);
    if (vm->shared->host) vm->shared->host->over(vm->shared->host, vm, status, 0);
    exit(status);
}
void vm_no_memory(VM *vm, const char *what) {
    vm = world_fails(vm, FAILS_MEMORY, what);
    world_ends(vm);
    files_forget_heap(vm);
    fprintf(stderr, "runevm: out of memory%s%s%s\n", what ? " (" : "", what ? what : "", what ? ")" : "");
    vm_stop(vm, 2);
}

/* A stack that would exceed --stack-size: a recursion without end, most
   likely, which is stopped here rather than at the machine's memory. The
   limit bounds the bytes of the stack's three arrays together -- its
   values, and the frames and handlers beside them (runevm-stack's
   frames; runevm's are in the values) -- not each. A VM made
   without vm_init (one an image is read into) has the default. */
#define STACK_LIMIT_DEFAULT ((size_t)1 << 30)   /* 1 GiB: 134 million values, the frames and handlers among them */
static size_t stack_limit(const VM *vm) { return vm->shared->stack_limit ? vm->shared->stack_limit : STACK_LIMIT_DEFAULT; }
/* The reserve a stack that passed its limit has while the program's
   exception for it is pending and handled (Fiber.stack_lent): an eighth of
   the limit, at least 256 KiB; and the bound with it */
static size_t stack_reserve(const VM *vm) {
    size_t r = stack_limit(vm) / 8;
    return r < ((size_t)256 << 10) ? (size_t)256 << 10 : r;
}
static size_t stack_bound(const VM *vm) {
    size_t limit = stack_limit(vm), more = vm->fiber->stack_lent ? stack_reserve(vm) : 0;
    return more < SIZE_MAX - limit ? limit + more : SIZE_MAX;
}
static size_t stack_bytes(const VM *vm) {
    return vm->stack_cap * sizeof(Value) + vm->frames_cap * sizeof(Frame) + vm->handlers_cap * sizeof(Handler);
}
/* The capacity one of the three may grow to, from cap, of elements of size
   bytes, to hold need of them: doubled from cap (first where it has none)
   until it holds them, and no further than the limit leaves beside the
   other two; 0 where even need is past it, a stack overflow */
static size_t stack_grown(const VM *vm, size_t cap, size_t first, size_t need, size_t size) {
    size_t others = stack_bytes(vm) - cap * size, limit = stack_bound(vm);
    if (others > limit || need > (limit - others) / size) return 0;
    size_t most = (limit - others) / size, ncap = cap ? cap : first;
    while (ncap < need) ncap = ncap <= most / 2 ? 2 * ncap : most;
    return ncap < most ? ncap : most;
}
void vm_limit(VM *vm, const char *message) {
    vm = world_fails(vm, FAILS_LIMIT, message);
    world_ends(vm);
    files_flush_standard(vm);
    fprintf(stderr, "runevm: %s\n", message);
    vm_print_trace(vm, stderr);
    vm_stop(vm, 2);
}
static void stack_overflow(VM *vm) {
    world_ends(vm);
    if (vm->fiber->stack_lent)
        fprintf(stderr, "runevm: stack overflow: the stack would exceed %zu bytes and the reserve of %zu lent to its handler "
                "(--stack-size N raises the limit)\n", stack_limit(vm), stack_bound(vm) - stack_limit(vm));
    else
        fprintf(stderr, "runevm: stack overflow: the stack would exceed %zu bytes (--stack-size N raises the limit)\n", stack_limit(vm));
    vm_stop(vm, 2);
}
/* The capacity for need elements (stack_grown); where that passes the
   limit and the program armed the stack's limit (rt_limit_stack), its
   exception pending for the next call's poll and the reserve lent, in
   which what passed the limit finishes and the handler runs (Fiber.stack_lent;
   docs/runtime.md, Limits a program catches); else, or past the reserve
   too, the end of the run as before. */
static size_t stack_capacity(VM *vm, size_t cap, size_t first, size_t need, size_t size) {
    size_t ncap = stack_grown(vm, cap, first, need, size);
    if (!ncap && !vm->fiber->stack_lent && vm_limit_passed(vm, LIMIT_STACK)) {
        vm->fiber->stack_lent = 1;
        ncap = stack_grown(vm, cap, first, need, size);
    }
    if (!ncap) stack_overflow(vm);
    return ncap;
}

/* an array of the running fiber's stack that took had bytes takes has: the
   spawned fibers' memory is counted (Fibers.bytes, fiber_new) */
static void stack_counted(VM *vm, size_t had, size_t has) {
    if (vm->fiber != vm->shared->sched.first) fibers_bytes(vm, has - had);
}
/* The raw area as long as the stack, of which it was made at had values,
   its words where they were; and its distance from the stack, which is that
   of their addresses as numbers */
static void raw_area(VM *vm, size_t had) {
    uint64_t *r = realloc(vm->raw, vm->stack_cap * sizeof *r);
    if (r) vm->raw = r;
    else if (vm->stack_cap > had) vm_no_memory(vm, "stack");
    vm->raw_delta = (uintptr_t)vm->raw - (uintptr_t)vm->stack;
    stack_counted(vm, had * sizeof *r, vm->stack_cap * sizeof *r);
}
void vm_raw_area(VM *vm) { raw_area(vm, 0); }

static void clean_written(VM *vm);
void vm_grow_stack(VM *vm, size_t need) {
    if (need <= vm->stack_cap) return;
    size_t had = vm->stack_cap;
    size_t ncap = stack_capacity(vm, vm->stack_cap, 1024, need, sizeof(Value));
    NativeSafepoints said;   /* what compiled code said is live is of a frame by its address (VM.top_frame) */
    vm_safepoints_save(vm, &said);
    Value *ns = realloc(vm->stack, ncap * sizeof(Value));
    if (!ns) vm_no_memory(vm, "stack");
    vm->stack = ns;
    vm_safepoints_restore(vm, &said);
    vm->stack_cap = ncap;
    stack_counted(vm, had * sizeof(Value), ncap * sizeof(Value));
    if (vm_room_left(vm)) { vm_room_set(vm, vm_room(vm, vm->stack_clean)); clean_written(vm); }   /* where the clean part ends now */
    if (vm->raw) raw_area(vm, had);
}

void vm_grow_frames(VM *vm) {
    size_t ncap = stack_capacity(vm, vm->frames_cap, 256, vm->frames_cap + 1, sizeof(Frame));
    Frame *nf = realloc(vm->frames, ncap * sizeof(Frame));
    if (!nf) vm_no_memory(vm, "frames");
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
    if (vm_asked(vm)) vm_poll_soon(vm);
}
void vm_room_again(VM *vm) {
    vm_room_set(vm, vm_room(vm, vm->stack_clean));
    clean_written(vm);
}
void vm_poll_soon(VM *vm) {
    /* the user's that the mask holds, which raises it as it goes */
    if (vm_asked(vm) == 1 && vm->fiber->interrupt_mask && fiber_told(&vm->shared->sched.catches) == vm->fiber) return;
    vm_room_set(vm, 0);
}
/* what the interrupt's handler does with its bit (sys_interrupt_catch): the
   request first, then the word that compiled code's calls compare with,
   which the worker, where it writes that, writes before it reads the
   request again (clean_written). A 0 that comes late, the request taken
   already, costs the next call a look and no more */
void vm_ask_turn(VM *vm) {
#if defined(__GNUC__)
    __atomic_fetch_or(&vm->interrupt, INTERRUPT_TURN, __ATOMIC_SEQ_CST);
    __atomic_store_n(&vm->stack_room, 0, __ATOMIC_SEQ_CST);
#else
    (void)vm;
#endif
}

void vm_interrupt_bits(VM *vm, int clear, int set) {
#if defined(__GNUC__)
    __atomic_fetch_and(&vm->interrupt, ~clear, __ATOMIC_SEQ_CST);
    __atomic_fetch_or(&vm->interrupt, set, __ATOMIC_SEQ_CST);
#else
    vm->interrupt = (vm->interrupt & ~clear) | set;
#endif
}

/* --- the limits a program catches (vm.h, VMShared.limit_exn; docs/runtime.md,
   Limits a program catches; the lifting-limits roadmap's M7) --- */
/* limit k disarmed: whether it was armed, and so this worker's to raise. In
   one step, since the stacks of two workers may pass theirs at once, and a
   limit is armed for one of them */
int vm_limit_taken(VM *vm, int k) {
    int bit = 1 << k;
#if defined(__GNUC__)
    return (__atomic_fetch_and(&vm->limit_armed, ~bit, __ATOMIC_SEQ_CST) & bit) != 0;
#else
    int was = vm->limit_armed;
    vm->limit_armed = was & ~bit;
    return (was & bit) != 0;
#endif
}
/* limit k passed: where the program armed it, disarmed and its exception
   pending, the polls of calls looking at it from now on unless the mask
   holds it. 0 where it was not armed */
int vm_limit_passed(VM *vm, int k) {
    if (!vm_limit_taken(vm, k)) return 0;
    fiber_pends(vm->fiber, 1 << k);
    if (!vm->fiber->interrupt_mask) {
        vm_interrupt_bits(vm, 0, INTERRUPT_PENDING);
        vm_room_set(vm, 0);   /* compiled code's calls see it at their room checks (vm.h, M6) */
    }
    return 1;
}
/* the largest frame a function of the program makes, its registers or
   locals and its deepest stack, with a header's words */
static size_t largest_frame(const VM *vm) {
    size_t most = 0;
    for (uint32_t i = 0; i < vm->prog.nfuncs; i++) {
        size_t f = (size_t)vm->prog.funcs[i].nlocals + vm->prog.funcs[i].maxstack;
        if (f > most) most = f;
        if (vm->prog.funcs[i].native_slots > most) most = vm->prog.funcs[i].native_slots;
    }
    return most + 8;
}
/* an array of the stack made of cap elements of size bytes, at least
   first, where it holds more and is not in use past that: the reserve's
   memory given back */
static void *stack_shrunk(void *a, size_t *capp, size_t used, size_t first, size_t size) {
    size_t cap = used < first ? first : used;
    if (cap >= *capp) return a;
    void *n = realloc(a, cap * size);
    if (!n) return a;   /* kept as it is: it is no larger than before */
    *capp = cap;
    return n;
}
/* The stack's reserve given back (Fiber.stack_lent) where what is in use --
   the values to the running frame's end (its registers or locals and its
   deepest stack: sp alone may lag behind a frame compiled code runs) and
   the largest frame of the program past it; the frames; the handlers, and
   the one a raise has just popped, whose native code the loop reads after
   it (RAISED, handler_native) -- is below the limit again: the three
   arrays made no larger than that, so that the next to pass the limit is
   seen there, where they grow again. */
static void stack_give_back(VM *vm) {
    if (!vm->fiber->stack_lent) return;
    size_t end = vm->sp;
    if (vm->frames_active) {
        /* the running frame: runevm-stack's record, runtime/register's base */
        size_t base = vm->frames_cap ? vm->frames[vm->fp].base : vm->fp;
        uint32_t f = vm->frames_cap ? vm->frames[vm->fp].func : vm->func;
        if (f < vm->prog.nfuncs) {
            size_t top = base + vm->prog.funcs[f].nlocals + vm->prog.funcs[f].maxstack;
            if (top > end) end = top;
            if (base + vm->prog.funcs[f].native_slots > end) end = base + vm->prog.funcs[f].native_slots;
        }
    }
    size_t values = end + largest_frame(vm) + vm_slack(vm);
    size_t frames = vm->frames_cap ? (vm->frames_active ? vm->fp + 1 : 0) : 0;
    size_t handlers = vm->hp + 1;
    size_t limit = stack_limit(vm);
    if (values > limit / sizeof(Value) || frames > limit / sizeof(Frame) || handlers > limit / sizeof(Handler)
        || (uint64_t)values * sizeof(Value) + (uint64_t)frames * sizeof(Frame) + (uint64_t)handlers * sizeof(Handler) > limit) return;
    size_t had = vm->stack_cap;
    NativeSafepoints said;
    vm_safepoints_save(vm, &said);
    vm->stack = stack_shrunk(vm->stack, &vm->stack_cap, values, 1024, sizeof(Value));
    if (vm->stack_clean > vm->stack_cap) vm->stack_clean = vm->stack_cap;
    if (vm_room_left(vm)) { vm_room_set(vm, vm_room(vm, vm->stack_clean)); clean_written(vm); }   /* the stack may have moved */
    if (vm->raw) raw_area(vm, had);
    if (vm->frames_cap) vm->frames = stack_shrunk(vm->frames, &vm->frames_cap, frames, 256, sizeof(Frame));
    size_t handlers_had = vm->handlers_cap;
    if (vm->handlers_cap) vm->handlers = stack_shrunk(vm->handlers, &vm->handlers_cap, handlers, 64, sizeof(Handler));
    vm_safepoints_restore(vm, &said);
    stack_counted(vm, had * sizeof(Value) + handlers_had * sizeof(Handler), vm->stack_cap * sizeof(Value) + vm->handlers_cap * sizeof(Handler));
    vm->fiber->stack_lent = stack_bytes(vm) > limit;   /* (an array realloc would not shrink) */
}
/* The pending limit's exception raised at a call's poll (vm_limit_due), as
   RAISE raises it: the stack's first; the stack's reserve given back where
   the raise lands below the limit */
int vm_limit_raise(VM *vm) {
    int k = (fiber_pending(vm->fiber) & (1 << LIMIT_STACK)) ? LIMIT_STACK : LIMIT_HEAP;
    fiber_pends_not(vm->fiber, 1 << k);
    if (!vm_pending_bit(vm)) vm_interrupt_bits(vm, INTERRUPT_PENDING, 0);
    Obj *e = vm->limit_exn[k];
    if (!e) vm_fatal(vm, "a limit's exception with none to raise");
    int r = vm_raise(vm, mk_ptr(e));
    if (k == LIMIT_STACK) stack_give_back(vm);
    return r;
}
/* the program's call (rt_limit_stack, rt_limit_heap): limit k armed with
   exn, once; the stack's reserve given back where it can be */
void vm_limit_rearm(VM *vm, int k, Obj *exn) {
    vm->limit_exn[k] = exn;
    vm->limit_armed |= 1 << k;
    if (k == LIMIT_STACK) stack_give_back(vm);
    else {
        /* the heap's size brought back to the soft limit, or to what it
           holds where that is more, so that the next full collection comes
           there rather than where the heap grew to past the limit before
           (runtime/gc/copy.c, grown): its size is the threshold of a
           collection, and the copier's room, never less than what it holds */
        size_t at = USED_STOCK(vm) > vm->shared->heap_soft ? USED_STOCK(vm) : vm->shared->heap_soft;
        if (vm->gc.size > at) vm->gc.size = at;
    }
}
/* the mask set (rt_interrupt_mask): what is pending no longer makes the
   polls slow while it holds it, and does again once it goes */
void vm_limit_mask(VM *vm, int masked) {
    if (masked) vm_interrupt_bits(vm, INTERRUPT_PENDING, 0);
    else if (vm_pending_bit(vm)) { vm_interrupt_bits(vm, 0, INTERRUPT_PENDING); vm_room_set(vm, 0); }
}
/* v and what follows it, up to end, made unit: four at a time, which the
   C compiler does in two stores of 16 bytes */
static void units(Value *v, const Value *end) {
    for (; end - v >= 4; v += 4) v[0] = v[1] = v[2] = v[3] = mk_unit();
    for (; v < end; v++) *v = mk_unit();
}
void vm_claim_stack(VM *vm, size_t need) {
    vm_grow_stack(vm, need);
    size_t to = need + CLEAN_AHEAD < vm->stack_cap ? need + CLEAN_AHEAD : vm->stack_cap;
    if (to <= vm->stack_clean) {   /* claimed already, but for an interrupt's 0 */
        vm_room_set(vm, vm_room(vm, vm->stack_clean));
        clean_written(vm);
        return;
    }
    /* from the clean part's end, which an interrupt may have made 0 */
    units(vm->stack + (vm->stack_clean > vm->sp ? vm->stack_clean : vm->sp), vm->stack + to);
    vm->stack_clean = to;
    vm_room_set(vm, vm_room(vm, to));
    clean_written(vm);
}
void vm_stack_ahead(VM *vm, size_t need) {
    if (need > vm->stack_cap && 2 * need * sizeof(Value) > stack_limit(vm) / 4) return;
    vm_claim_stack(vm, need);
}
void vm_clean_stack(VM *vm) {
    size_t to = vm->sp + CLEAN_AHEAD < vm->stack_clean ? vm->sp + CLEAN_AHEAD : vm->stack_clean;
    units(vm->stack + vm->sp, vm->stack + to);
    if (to > vm->sp) {
        vm->stack_clean = to;
        if (vm_room_left(vm)) vm_room_set(vm, vm_room(vm, to));
        clean_written(vm);
    }
}

void vm_push_handler(VM *vm, uint32_t pc) {
    if (vm->hp >= vm->handlers_cap) {
        /* (few in a spawned fiber, of which there may be a million) */
        size_t first = vm->fiber == vm->shared->sched.first ? 64 : 4;
        size_t ncap = stack_capacity(vm, vm->handlers_cap, first, vm->handlers_cap + 1, sizeof(Handler));
        Handler *nh = realloc(vm->handlers, ncap * sizeof(Handler));
        if (!nh) vm_no_memory(vm, "handlers");
        stack_counted(vm, vm->handlers_cap * sizeof(Handler), ncap * sizeof(Handler));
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
/* `=` where the program cannot decide it in line (docs/bytecode.md,
   poly_eq): a walk of the two values in step, depth first. Of a pair of
   objects whose fields it compares, the first fields are next and the pair
   waits on a worklist (`pending`) for the others, so that a list's tail, or
   a chain through last fields, costs no entry. It ends: what it follows is
   immutable and so acyclic -- a cycle passes through a ref, an array or a
   closure, which compare by address -- and it follows nothing else (a
   suspension or an indirection is equal to itself alone). It has no budget
   unless --equality-work gives one (VMShared.equality_work, 0 for none). The
   worklist grows as the values nest in their first fields (a list built by
   snoc, a left-nested application), on the C heap, outside --heap-limit; a
   worklist or a table that cannot grow ends the run as a limit (vm_limit),
   not as a VM in the wrong.

   A tree takes the walk time in its size, but values that share take it
   time in their size as trees, which may be exponential in their size in
   the heap (Node (t, t), n deep: 2^n pairs). So past its first EQ_PLAIN
   steps the walk remembers the pairs of objects it compares, as Adams and
   Dybvig's union-find (Efficient nondestructive equality checking for trees
   and graphs, ICFP 2008; Chez Scheme's equal?): the two objects of a pair
   whose fields it is to compare are made one class, and a pair already of
   one class is taken as equal and not walked again. A lookup costs more
   than a step, so the walk alternates: EQ_MERGES merges remembered, then
   EQ_FAST steps that remember nothing, and again; a pair found of one class
   begins the merges again. Chez draws the second stretch at random; a fixed
   schedule keeps the work, and --count, the same from run to run. The steps
   that remember nothing are at most EQ_FAST for every EQ_MERGES merges, and
   the merges at most the objects reached, so a comparison takes time about
   linear in the objects of its values in the heap; it also ends on a cyclic
   value, which only an unsafe cast can make.

   The answer is the plain walk's. A pair the walk reaches, it reaches by
   one path in both values, so a pair that differs is a difference, and
   false is right whatever was skipped; union-find only ever skips. Where
   the answer is true, take the equivalence that every pair whose fields
   the walk compared generates, merged or not: each pair in it was compared
   field by field, or is in a class with pairs that were (a skipped pair's
   class is made of merged pairs, and a merged pair is compared), and each
   field pair of a compared pair matched -- as immediates, as strings, by
   identity -- or is in the equivalence itself. Matching in kind,
   constructor and length is transitive, so the equivalence is a
   bisimulation; on acyclic values bisimilar is equal, by induction on
   their height, and the two values are in it.

   Every EQ_POLL steps the walk reads the user's interrupt: where the
   program asked for it to be raised (Runtime.catchInterrupt) and the mask
   does not hold it, the walk gives up, -1, and the primitive raises it
   (p_poly_eq; compiled code calls the primitive for it, jit/emit.c), as a
   read from a terminal that the interrupt cut short does. Nothing here
   allocates on the heap, so no collection moves an object while the table
   keys on its address (docs/plans/lifting-limits.md, D1). */
#define EQ_PLAIN ((size_t)1 << 20)   /* steps before the walk remembers: every comparison of E1's workloads ends in them */
#define EQ_MERGES 20                 /* merges remembered in a stretch */
#define EQ_FAST 4000                 /* steps that remember nothing between those stretches */
#define EQ_POLL ((size_t)1 << 16)    /* steps between reads of the user's interrupt; EQ_PLAIN is a multiple */
_Static_assert(EQ_PLAIN % EQ_POLL == 0, "the plain walk ends at a step it reads the interrupt at");

typedef struct { Obj *key; uint32_t node; } EqSlot;
typedef struct { uint32_t parent, size; } EqNode;
/* the classes of the objects remembered: an object's node by its address
   (open addressing, at most half full), and the nodes as a forest */
typedef struct {
    EqSlot *slots; size_t mask, used;
    EqNode *nodes; size_t nnodes, nodecap;
    int merges;   /* merges left before the next stretch that remembers nothing */
} EqClasses;
static size_t eq_hash(const Obj *o, size_t mask) {
    uint64_t h = (uint64_t)(uintptr_t)o * 0x9E3779B97F4A7C15ull;
    return (size_t)(h >> 29) & mask;
}
static void eq_free(EqClasses *c) { if (c->slots) { free(c->slots); free(c->nodes); } }   /* the nodes come after the slots */
/* the slot of o, empty where o has none */
static EqSlot *eq_slot(EqClasses *c, const Obj *o) {
    size_t i = eq_hash(o, c->mask);
    while (c->slots[i].key && c->slots[i].key != o) i = (i + 1) & c->mask;
    return &c->slots[i];
}
static int eq_grow(EqClasses *c) {
    size_t cap = c->slots ? 2 * (c->mask + 1) : 1024;
    EqSlot *old = c->slots, *grown = cap <= SIZE_MAX / sizeof(EqSlot) ? calloc(cap, sizeof(EqSlot)) : NULL;
    if (!grown) return 0;
    size_t oldcap = old ? c->mask + 1 : 0;
    c->slots = grown;
    c->mask = cap - 1;
    for (size_t i = 0; i < oldcap; i++)
        if (old[i].key) *eq_slot(c, old[i].key) = old[i];
    free(old);
    return 1;
}
static uint32_t eq_new_node(EqClasses *c, int *ok) {
    if (c->nnodes == c->nodecap) {
        size_t cap = c->nodecap ? 2 * c->nodecap : 1024;
        EqNode *grown = cap <= UINT32_MAX ? realloc(c->nodes, cap * sizeof(EqNode)) : NULL;
        if (!grown) { *ok = 0; return 0; }
        c->nodes = grown;
        c->nodecap = cap;
    }
    uint32_t n = (uint32_t)c->nnodes++;
    c->nodes[n] = (EqNode){ n, 1 };
    return n;
}
/* the root of n's class, the path to it split on the way */
static uint32_t eq_find(EqClasses *c, uint32_t n) {
    while (c->nodes[n].parent != n) {
        uint32_t next = c->nodes[n].parent;
        c->nodes[n].parent = c->nodes[next].parent;
        n = next;
    }
    return n;
}
/* the node of o; where o has none, made one of the class whose root is
   join, or of a class of its own where join is UINT32_MAX: *fresh says
   which */
static uint32_t eq_node_of(EqClasses *c, Obj *o, uint32_t join, int *fresh, int *ok) {
    if (2 * (c->used + 1) > c->mask + 1 && !eq_grow(c)) { *ok = 0; return 0; }
    EqSlot *s = eq_slot(c, o);
    if (s->key) { *fresh = 0; return s->node; }
    *fresh = 1;
    uint32_t n = join != UINT32_MAX ? join : eq_new_node(c, ok);
    if (!*ok) return 0;
    if (join != UINT32_MAX) c->nodes[join].size++;
    s->key = o;
    s->node = n;
    c->used++;
    return n;
}
/* whether x and y were of one class already (1), or are made one now (0) */
static int eq_same(EqClasses *c, Obj *x, Obj *y, int *ok) {
    int fx, fy;
    uint32_t nx = eq_node_of(c, x, UINT32_MAX, &fx, ok);
    if (!*ok) return 0;
    uint32_t rx = eq_find(c, nx);
    uint32_t ny = eq_node_of(c, y, rx, &fy, ok);
    if (!*ok || fy) return 0;   /* y joined x's class */
    uint32_t ry = eq_find(c, ny);
    if (rx == ry) return !fx;
    if (c->nodes[rx].size < c->nodes[ry].size) { uint32_t t = rx; rx = ry; ry = t; }
    c->nodes[ry].parent = rx;
    c->nodes[rx].size += c->nodes[ry].size;
    return 0;
}

/* a pair waiting for its fields after the first, and the index of its
   next: 32 bits, as the header's length is (obj_len, obj_field), which it
   never passes. A pair of the length escape (value.h) waits as any pair
   for its fields below LEN_ESCAPE, and for the rest as a tail of VM's
   eq_tails, which the walk takes when nothing else waits (eq_tail), so that
   the one walk compares every field and the plain step pays nothing for
   the escape (64-bit indices would cost it four instructions a comparison,
   1.2% of a benchmark that compares much: the lifting-limits roadmap's
   defect 12, M6). */
typedef struct { Obj *x, *y; uint32_t next; } EqPending;
typedef struct EqTail { Obj *x, *y; uint64_t next, end; } EqTail;
/* the worklist doubled, or NULL where it cannot be */
static EqPending *eq_grown(EqPending *pending, EqPending *local, size_t count, size_t capacity) {
    size_t cap = capacity * 2;
    EqPending *grown = cap <= SIZE_MAX / sizeof(EqPending) ? malloc(cap * sizeof(EqPending)) : NULL;
    if (!grown) return NULL;
    memcpy(grown, pending, count * sizeof(EqPending));
    if (pending != local) free(pending);
    return grown;
}
static void eq_stop(VM *vm, EqPending *pending, EqPending *local, EqClasses *classes, const char *message) {
    if (pending != local) free(pending);
    if (classes) eq_free(classes);
    vm_limit(vm, message);
}
/* Two tuples of the length escape, whose fields below LEN_ESCAPE the walk
   compares as any pair's: 0 where their lengths differ; else the rest of
   their fields, where there is a rest (a length of LEN_ESCAPE exactly has
   none), a tail of the VM's eq_tails, and 1; 2 where that cannot grow. */
#if defined(__GNUC__)
__attribute__((noinline, cold))
#endif
static int eq_tail(VM *vm, Obj *x, Obj *y) {
    uint64_t n = obj_length(x);
    if (n != obj_length(y)) return 0;
    if (n == LEN_ESCAPE) return 1;
    if (vm->eq_ntails == vm->eq_tails_cap) {
        size_t cap = vm->eq_tails_cap ? 2 * vm->eq_tails_cap : 8;
        EqTail *grown = realloc(vm->eq_tails, cap * sizeof(EqTail));
        if (!grown) return 2;
        vm->eq_tails = grown;
        vm->eq_tails_cap = cap;
    }
    vm->eq_tails[vm->eq_ntails++] = (EqTail){ x, y, LEN_ESCAPE, n };
    return 1;
}
/* two strings of the length escape, their first LEN_ESCAPE bytes equal */
#if defined(__GNUC__)
__attribute__((noinline, cold))
#endif
static int eq_long_bytes(const Obj *x, const Obj *y) {
    uint64_t n = obj_length(x);
    return n == obj_length(y) && memcmp(obj_bytes_c(x) + LEN_ESCAPE, obj_bytes_c(y) + LEN_ESCAPE, n - LEN_ESCAPE) == 0;
}
#define EQ_WORK_LIMIT "equality work limit exceeded"
#define EQ_NESTED "out of memory for the worklist of an equality (values nested too deep)"
#define EQ_SHARED "out of memory for the table of an equality (values that share too much)"
/* the step at which the walk next stops to look: its next read of the
   interrupt, or the cap where that comes first */
static size_t eq_next_stop(size_t steps, size_t limit) {
    return steps < limit && limit - steps > EQ_POLL ? steps + EQ_POLL : limit;
}

/* The walk past its first EQ_PLAIN steps, from where it stopped (a and b
   next, the worklist as it was): values_equal's loop, but that at a pair of
   objects whose fields it is to compare it asks the schedule, and, where
   the schedule remembers, the classes. Out of line, so that the plain walk
   keeps its registers (E2: inlined, it cost a benchmark 0.555%). */
#if defined(__GNUC__)
__attribute__((noinline))
#endif
static int eq_remembering(VM *vm, Value a, Value b, EqPending *pending, EqPending *local, size_t count,
                          size_t capacity, size_t steps, size_t limit) {
    EqClasses classes = { 0 };
    size_t turn = steps;   /* the step at which the schedule is next asked: remembering from here */
    size_t stop = eq_next_stop(steps, limit);
    classes.merges = EQ_MERGES;
    int equal = 0;
    for (;;) {
        if (steps == stop) {
            if (steps == limit) eq_stop(vm, pending, local, &classes, EQ_WORK_LIMIT);
            if (vm_interrupted(vm)) { equal = -1; goto done; }
            stop = eq_next_stop(steps, limit);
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
                if (obj_len(x) == LEN_ESCAPE && !eq_long_bytes(x, y)) goto done;
                goto matched;
            case K_REF: case K_ARRAY: case K_BYTES: case K_REALS: case K_CLOSURE: case K_EXNCON:
                goto done;
            case K_CON:
                if (obj_contag(x) != obj_contag(y)) goto done;
                /* fall through */
            case K_TUPLE: case K_EXN:
                if (obj_len(x) != obj_len(y)) goto done;
                if (obj_len(x) == 0) goto matched;
                if (steps >= turn) {   /* remembering: a stretch of EQ_MERGES merges */
                    int ok = 1, same = eq_same(&classes, x, y, &ok);
                    if (!ok) eq_stop(vm, pending, local, &classes, EQ_SHARED);
                    if (same) { classes.merges = EQ_MERGES; goto matched; }
                    if (--classes.merges == 0) { classes.merges = EQ_MERGES; turn = steps + EQ_FAST; }
                    else turn = steps;
                }
                /* more than one field, and fewer than the escape's: one test;
                   the escape's pairs wait the same, with a tail (eq_tail) */
                if ((uint32_t)(obj_len(x) - 2) >= LEN_ESCAPE - 2) {
                    if (obj_len(x) != LEN_ESCAPE) goto first;
                    int tail = eq_tail(vm, x, y);
                    if (tail == 0) goto done;
                    if (tail == 2) eq_stop(vm, pending, local, &classes, EQ_NESTED);
                }
                {
                    if (count == capacity) {
                        EqPending *grown = eq_grown(pending, local, count, capacity);
                        if (!grown) eq_stop(vm, pending, local, &classes, EQ_NESTED);
                        pending = grown;
                        capacity *= 2;
                    }
                    pending[count++] = (EqPending){ x, y, 1 };
                }
            first:
                a = obj_field(x, 0);
                b = obj_field(y, 0);
                continue;
            default: goto done;
            }
        }
        default: goto done;
        }
matched:
        if (count == 0) {
            if (vm->eq_ntails == 0) { equal = 1; break; }
            EqTail *t = &vm->eq_tails[vm->eq_ntails - 1];   /* a field past LEN_ESCAPE (eq_tail) */
            a = obj_field(t->x, t->next);
            b = obj_field(t->y, t->next);
            if (++t->next == t->end) vm->eq_ntails--;
            continue;
        }
        EqPending *p = &pending[count - 1];
        a = obj_field(p->x, p->next);
        b = obj_field(p->y, p->next);
        p->next++;
        if (p->next == obj_len(p->x)) count--;
    }
done:
    if (pending != local) free(pending);
    eq_free(&classes);
    return equal;
}
int values_equal(VM *vm, Value a, Value b) {
    EqPending local[32], *pending = local;
    vm->eq_ntails = 0;   /* what a walk a limit stopped left */
    size_t count = 0, capacity = 32;
    size_t limit = vm->shared->equality_work ? vm->shared->equality_work : SIZE_MAX;
    /* the step at which the walk next stops to look, and the steps left
       until then: one register counts down, so that a step costs what it
       did with a budget */
    size_t mark = eq_next_stop(0, limit), left = mark;
    int equal = 0;
    for (;;) {
        if (left == 0) {
            if (mark == limit) eq_stop(vm, pending, local, NULL, EQ_WORK_LIMIT);
            if (vm_interrupted(vm)) { equal = -1; goto done; }
            if (mark == EQ_PLAIN) return eq_remembering(vm, a, b, pending, local, count, capacity, mark, limit);
            size_t next = eq_next_stop(mark, limit);
            left = next - mark;
            mark = next;
        }
        left--;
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
                if (obj_len(x) == LEN_ESCAPE && !eq_long_bytes(x, y)) goto done;
                goto matched;
            case K_REF: case K_ARRAY: case K_BYTES: case K_REALS: case K_CLOSURE: case K_EXNCON:
                goto done;
            case K_CON:
                if (obj_contag(x) != obj_contag(y)) goto done;
                /* fall through */
            case K_TUPLE: case K_EXN:
                if (obj_len(x) != obj_len(y)) goto done;
                /* two fields or more and fewer than the escape's: one test; else
                   none, one, or the escape's, whose pairs wait the same with a
                   tail (eq_tail) */
                if ((uint32_t)(obj_len(x) - 2) >= LEN_ESCAPE - 2) {
                    if (obj_len(x) == 0) goto matched;
                    if (obj_len(x) == 1) goto first;
                    int tail = eq_tail(vm, x, y);
                    if (tail == 0) goto done;
                    if (tail == 2) eq_stop(vm, pending, local, NULL, EQ_NESTED);
                }
                {
                    if (count == capacity) {
                        EqPending *grown = eq_grown(pending, local, count, capacity);
                        if (!grown) eq_stop(vm, pending, local, NULL, EQ_NESTED);
                        pending = grown;
                        capacity *= 2;
                    }
                    pending[count++] = (EqPending){ x, y, 1 };
                }
            first:
                a = obj_field(x, 0);
                b = obj_field(y, 0);
                continue;
            default: goto done;
            }
        }
        default: goto done;
        }
matched:
        if (count == 0) {
            if (vm->eq_ntails == 0) { equal = 1; break; }
            EqTail *t = &vm->eq_tails[vm->eq_ntails - 1];   /* a field past LEN_ESCAPE (eq_tail) */
            a = obj_field(t->x, t->next);
            b = obj_field(t->y, t->next);
            if (++t->next == t->end) vm->eq_ntails--;
            continue;
        }
        EqPending *p = &pending[count - 1];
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
/* every byte of a string, a 0 among them, and of any length */
void vm_print_string(FILE *out, Obj *s) { fwrite(obj_bytes(s), 1, obj_length(s), out); }

static void print_exn_payload(FILE *out, Value v) {
    if (val_same_imm(v, mk_unit())) return;   /* under the word, unit and 0 are one immediate */
    switch (val_tag(v)) {
    case T_UNIT: break;
    case T_INT: fprintf(out, " %lld", (long long)val_int64(v)); break;   /* (or the box of one of 64 bits) */
    case T_WORD: fprintf(out, " 0wx%llX", (unsigned long long)val_word(v)); break;
    case T_REAL: fprintf(out, " %g", val_real(v)); break;
    case T_CHAR: fprintf(out, " #\"%c\"", (int)val_imm(v)); break;
    case T_PTR:
        if (obj_kind(val_ptr(v)) == K_STRING) { fputs(" \"", out); vm_print_string(out, val_ptr(v)); fputc('"', out); }
        else fprintf(out, " <value>");
        break;
    default: fprintf(out, " <value>");
    }
}

int vm_raise(VM *vm, Value exn) {
    /* the debugger's stop at a raise, before anything unwinds (runtime/debug.c) */
    if (vm->view.dbg && vm->view.dbg->raise_mode && dbg_raise(vm, exn)) return 1;
    /* A handler below a foreign callback's delimiter belongs to the frames
       parked under native code: a raise never unwinds into them, and the
       program ends as at an uncaught exception (docs/ffi/callbacks.md). */
    int escapes = vm->callback_scope && vm->hp <= vm->callback_scope->hp;
    if (vm->hp == 0 || escapes) {
        int among = worlds(vm);
        if (among) fiber_keeps(vm, exn);   /* (another may collect before the world has stopped, and any while the output goes) */
        world_ends(vm);
        files_flush_standard(vm);
        if (among) exn = vm->fiber->value;
        fprintf(stderr, "runevm: uncaught exception ");
        if (val_is(exn, T_PTR) && obj_kind(val_ptr(exn)) == K_EXN) {
            Value con = obj_field(val_ptr(exn), 0);
            if (val_is(con, T_PTR) && obj_kind(val_ptr(con)) == K_EXNCON) {
                Value name = obj_field(val_ptr(con), 0);
                if (val_is(name, T_PTR) && obj_kind(val_ptr(name)) == K_STRING) vm_print_string(stderr, val_ptr(name));
            }
            print_exn_payload(stderr, obj_field(val_ptr(exn), 1));
        } else {
            fprintf(stderr, "<invalid exception value>");
        }
        fprintf(stderr, escapes ? " in a foreign callback\n" : "\n");
        vm_print_trace(vm, stderr);
        vm_last_words(vm);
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
    if (vm->view.thunks & THUNKS_OWNED) exn = vm_thunks_left(vm, vm->handlers[vm->hp - 1].fp, exn);
    Handler h = vm->handlers[--vm->hp];
    vm_frame_unwind(vm, h.fp, h.func);
    CENSUS_UNWIND(vm);
    if (vm->view.dbg && vm->view.dbg->in_hook) dbg_unwound(vm);
    vm->sp = h.sp;
    vm_push(vm, exn);
    vm->pc = h.pc;
    return 1;
}

/* The built-in exceptions' packets (VMShared.builtin_packets), counted as the
   constructors are: eight objects of 24 bytes as a program begins, which
   each raise of one no longer makes. */
void vm_builtin_packets(VM *vm) {
    CENSUS_RUNTIME_BEGIN();
    for (int i = 0; i < NUM_BUILTIN_EXNS; i++) {
        if (vm->builtin_packets[i]) continue;
        Obj *e = vm_alloc_fields(vm, K_EXN, 0, 2);
        obj_fill_field(e, 0, mk_ptr(vm->shared->builtin_exns[i]));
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

/* An interrupt raised in the running fiber, at a poll where vm_interrupted
   (D11) or where it was to wait (runtime/fiber.c): whatever interrupts wait
   for it over, and the exception that the program gave for them raised, as
   RAISE raises it, from the instruction the VM is at. None is told before
   there is an exception, which is given with what asks for them. */
int vm_interrupt(VM *vm) {
    /* (another worker that finds the user's gives it to this fiber, as one
       that waits for it, with the scheduler's lock: not once it is raised) */
    int among = worlds(vm);
    if (among) world_take(vm);
    fiber_pends_not(vm->fiber, PENDING_INTERRUPT);
    /* the debugger's bit stays, a pending limit's (vm_limit_passed), the
       monitor's, another worker's and what is for another fiber */
    vm_interrupt_bits(vm, ~(INTERRUPT_TURN | INTERRUPT_STOP | (fiber_told(&vm->shared->sched.catches) == vm->fiber ? 0 : 1)), (vm->shared->dbg && vm->shared->dbg->on ? 2 : 0) | vm_pending_bit(vm));
    if (among) world_give(vm);
    vm_alloc_limit(vm);   /* the allocations' limit, which the interrupt made 0 (D30 B) */
    if (!vm->interrupt_exn) vm_fatal(vm, "an interrupt with no exception to raise");
    return vm_raise(vm, mk_ptr(vm->interrupt_exn));
}

/* A program begins: the builtin exception constructors, then a frame for
   function 0 applied to unit, at its first instruction. What vm_run does
   before its loop. */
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
        vm->shared->builtin_exns[i] = con;
    }
    vm_builtin_packets(vm);

    /* toplevel frame: function 0 applied to unit */
    vm_frame_top_level(vm);
    vm->pc = p->funcs[0].code_offset;
}

VM *vm_new(void) {
    struct { VM vm; VMShared shared; Fiber fiber; } *made = calloc(1, sizeof *made);
    if (!made) return NULL;
    VM *vm = &made->vm;
    vm->shared = &made->shared;
    world_runs(vm, &made->fiber);
    vm->shared->workers = vm;
    vm->shared->fibers = vm->shared->sched.first = vm->fiber;
    vm->fiber->seen = vm->seen = &vm->shared->first_seen;
    vm->slice_end = UINT64_MAX;
    vm->turns = INT64_MAX;
    vm->shared->quantum = FIBER_QUANTUM;
    vm->shared->ret_word = 1;   /* an immediate, until the JIT's region has the interpreter's return stub */
    vm_view(vm);
    return vm;
}

/* What a View is to hold. Whoever changes a thing that it is made of has every worker's made again (vm_view), the world stopped
   where there is one. For young_thunks those are: the nursery made, resized or emptied for good (gc/nursery.c), a cycle of the
   low-pause collector begun and ended (gc/cycle.c), the workers made (world.c, world_make), the first spawn (fiber.c,
   own_thunks), a unit that brings the first suspension or the first that runs again (loader.c) and an image restored (image.c). */
static void view_make(const VM *vm, View *v) {
    const VMShared *s = vm->shared;
    v->globals = s->globals;
    v->global_set = s->global_set;
    v->consts = vm->prog.consts;
    v->funcs = vm->prog.funcs;
    v->nfuncs = vm->prog.nfuncs;
    v->code = vm->prog.code;
    v->jit_calls = s->jit_calls;
    v->ret_word = s->ret_word;
    v->barrier_stub = s->barrier_stub;
    v->dbg = s->dbg;
    v->checked = s->checked;
    heap_view(vm, v);
    v->thunks = (v->marking ? THUNKS_MARKING : 0) | ((s->sched.bounded || among(vm)) && vm->prog.suspends ? THUNKS_OWNED : 0)
        | (among(vm) && vm->prog.reruns ? THUNKS_RERUNS : 0);
    v->young_thunks = among(vm) && v->thunks == (THUNKS_OWNED | THUNKS_MARKING) && v->marking == MARKING_LOGS ? v->young_size : 0;
}
void vm_view(VM *vm) { FOR_WORKERS(vm, w) view_make(w, &w->view); }
int vm_view_stale(const VM *vm) {
    View v;
    memset(&v, 0, sizeof v);
    view_make(vm, &v);
    FOR_WORKERS(vm, w)
        if (memcmp(&v, &w->view, offsetof(View, thunks) + sizeof v.thunks) != 0) return 1;
    return 0;
}

Totals vm_totals(const VM *vm) {
    Totals t = {0, 0, 0, 0, 0, 0};
    FOR_WORKERS(vm, w) {
        t.instructions += w->instructions;
        t.bytes += w->bytes_allocated;
        t.objects += w->objects_allocated;
        t.boxes += w->boxes_allocated;
        t.box_bytes += w->box_bytes_allocated;
        t.barrier_runs += w->barrier_runs;
    }
    return t;
}

/* A VM about to load a program: the three standard files, and a heap that
   holds `heap` bytes of objects before its first full collection. */
void vm_init(VM *vm, size_t heap) {
    if (!files_make(vm)) vm_no_memory(vm, NULL);
    if (!vm->shared->stack_limit) vm->shared->stack_limit = STACK_LIMIT_DEFAULT;
    vm->unit_return = UINT32_MAX;
    vm->apply_stubs = NULL;
    vm->apply_kmax = vm->apply_rmax = 0;
    vm->apply_return = UINT32_MAX;
    vm->apply_nfuncs = 0;
    for (int i = 0; i < VM_RETS; i++) vm->rets[i] = mk_unit();
    heap_init(vm, heap);
}

/* Also for a VM that an image was read into only in part (vm_resume). */
int vm_release(VM *vm) {
    if (vm->shared->world) foreign_owned(vm->shared->foreign);
    if (foreign_destroy(vm->shared->foreign)) return -1;
    vm->shared->foreign = NULL;
    fiber_monitor_stop(vm);
    fiber_io_release(vm);
    dbg_free(vm);
    program_free_meta(&vm->prog);
    for (uint32_t i = 0; vm->prog.funcs && i < vm->prog.nfuncs; i++) free(vm->prog.funcs[i].name);
    free(vm->prog.funcs);
    free(vm->prog.consts);
    free(vm->prog.const_kinds);
    program_code_free(&vm->prog);
    for (uint32_t i = 0; vm->prog.files && i < vm->prog.nfiles; i++) free(vm->prog.files[i]);
    free(vm->prog.files);
    free(vm->prog.lines);
    for (uint32_t i = 0; vm->prog.inlines && i < vm->prog.ninlines; i++) free(vm->prog.inlines[i].name);
    free(vm->prog.inlines);
    caf_free(vm);
    free(vm->shared->globals);
    free(vm->shared->global_set);
    for (uint32_t i = 0; i < vm->nunit_sessions; i++) free(vm->unit_sessions[i]);
    free(vm->unit_sessions);
    free(vm->unit_exports);
    free(vm->unit_table);
    free(vm->apply_stubs);
    fibers_release(vm);
    free(vm->stack);
    free(vm->raw);
    free(vm->frames);
    free(vm->frame_buf);
    vm_isa_worker_release(vm);
    free(vm->handlers);
    free(vm->shared->handles);
    heap_chunks_release(vm);
    sys_shm_free(&vm->shared->shm);
    files_release(vm);
    if (vm->owns_args) {
        for (int i = 0; vm->shared->argv && i < vm->shared->argc; i++) free(vm->shared->argv[i]);
        free(vm->shared->argv);
        free((char *)vm->progname);
    }
    return 0;
}

int vm_destroy(VM *vm) {
    if (vm->interrupt_exn) sys_interrupt_leave(&vm->interrupt);   /* an interrupt writes the VM no more */
    if (vm_release(vm)) return -1;
    free(vm);
    return 0;
}

void vm_exit(VM *vm, int status) {
    world_ends(vm);
    files_last(vm);
    CENSUS_EXIT(vm);
#ifdef RUNE_PCCOV
    pccov_flush();
#endif
    events_close(vm);
    if (vm->shared->intinf_stats) vm_intinf_report(vm, stderr);
    Totals made = vm_totals(vm);
    if (vm->shared->count)
        fprintf(stderr, "runevm: count: %llu instructions, %llu bytes, %llu objects\n",
                (unsigned long long)made.instructions, (unsigned long long)made.bytes,
                (unsigned long long)made.objects);
    /* the schedule's, where it is the same for every run too */
    if (vm->shared->count && vm->shared->sliced && vm->shared->sched.bounded) {
        const FiberCounts fibers = fibers_counted(vm);
        fprintf(stderr, "runevm: fibers: %llu made, %llu switches, %llu at the end of a slice\n",
                (unsigned long long)fibers.created, (unsigned long long)fibers.switches, (unsigned long long)fibers.preempted);
    }
    if (vm->shared->stats)
        fprintf(stderr, "runevm: %zu collections, %llu bytes allocated, semispace %zu bytes, %zu live, "
                "copied %llu, max live %zu, gc %lld us, longest %lld us\n",
                vm->shared->gc_count, (unsigned long long)made.bytes, vm->gc.size, heap_used(vm),
                (unsigned long long)vm->shared->copied, vm->max_live, (long long)(vm->gc_user_us + vm->gc_sys_us),
                (long long)vm->gc_longest_us);
    if (vm->shared->stats && vm->shared->caf) caf_stats(vm, stderr);
    if (vm->shared->stats && vm->gc.nursery)   /* the nursery's (runtime/gc/minor.c) */
        fprintf(stderr, "runevm: nursery %zu bytes: %llu minor and %llu full collections, promoted %llu, "
                "large objects %llu (%llu bytes), %zu bytes of them live\n",
                vm->gc.nursery_size, (unsigned long long)vm->gc.minors, (unsigned long long)vm->gc.fulls,
                (unsigned long long)vm->gc.promoted, (unsigned long long)vm->gc.large_objects,
                (unsigned long long)vm->gc.large_bytes, vm->gc.los_bytes);
    if (vm->shared->stats && vm->gc.cycles + vm->gc.slices)   /* the low-pause collector's (runtime/gc/cycle.c) */
        fprintf(stderr, "runevm: %llu cycles of incremental marking, in %llu slices\n",
                (unsigned long long)vm->gc.cycles, (unsigned long long)vm->gc.slices);
    if (vm->shared->stats && vm->gc.parts)   /* ... and by the workers beside each other (runtime/gc/beside.c) */
        fprintf(stderr, "runevm: %llu bytes marked beside the fibers, in %llu parts\n", (unsigned long long)vm->gc.beside, (unsigned long long)vm->gc.parts);
    if (vm->shared->stats && worlds(vm)) world_report(vm, stderr);
    if (vm->shared->stats && vm->io)
        fprintf(stderr, "runevm: operations that wait: %s\n", io_backend(vm->io));
    if (vm->shared->stats && made.boxes)   /* the representation's own, which --count leaves out (vm.h) */
        fprintf(stderr, "runevm: %llu boxes, %llu bytes\n",
                (unsigned long long)made.boxes, (unsigned long long)made.box_bytes);
    /* for measuring the collector: the process's peaks, and the
       collector's time on the monotonic clock (docs/runtime.md) */
    char *memstat = sys_getenv("RUNE_MEMSTAT");
    if (vm->shared->stats && memstat && strcmp(memstat, "1") == 0) {
        uint64_t resident, peak_resident, peak_virtual;
        sys_mem_usage(&resident, &peak_resident, &peak_virtual);
        fprintf(stderr, "runevm: memstat: VmPeak %llu kB, VmHWM %llu kB, gc %lld ns, longest %lld ns\n",
                (unsigned long long)(peak_virtual / 1024), (unsigned long long)(peak_resident / 1024),
                (long long)vm->gc_ns, (long long)vm->gc_longest_ns);
    }
    free(memstat);
    heap_log_close(vm);
    vm_isa_report(vm);
    fflush(stderr);
    if (vm->shared->host) vm->shared->host->over(vm->shared->host, vm, status, 1);
    /* the process's end takes what outlives the VM (vm_isa_release), for
       nothing; the leak checker finds it here */
    struct JitProgram *volatile left = vm->shared->jit_program;
    (void)left;
    if (worlds(vm)) exit(status);   /* (the other workers' threads are there until the process is not) */
    if (vm_destroy(vm)) foreign_abandon(vm->shared->foreign);
    exit(status);
}

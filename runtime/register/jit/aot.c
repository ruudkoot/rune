/* aot.c: native code the compiler made ahead of time (lib/native,
   `rune --native`; docs/plans/performance/ir-and-optimization.md, M13),
   loaded into the JIT's region when the program's tables are first made
   (jit_program), so that it runs with the runtime, the frames, the
   collector and the helpers that tier 2 has (D35 A).

   `runevm --native` names the image beside the program (P.nat for P.rbc),
   `--native=FILE` another: its code, with the slots of the helpers it
   calls and the bits of the real constants it loads still to fill, and per
   function its entries, frame, room and landings with what is live at
   each. The image is refused where it was made for another build of the
   VM (its layout's key, native_layout.h) or another program (the bytes of
   the .rbc, hashed). Every function the image has is its code from then
   on, at tier 3: the interpreter and tier 2 call it as they call tier 2's
   code (its arguments in the frame's first slots, at the code's start);
   its own calls to its own functions pass them in registers (D29 B), and
   the results past the first too, where every caller is its own (the
   image's flag 1; the return barrier keeps them, masm.c). A
   function the image lacks -- one the back end refused -- stays with the
   JIT. A native executable (rune --native -o PROG) carries the same table
   linked into it (VMShared.linked, LinkedProgram): its code is where it was
   linked, in the executable's text, and the slots its code reads are
   in its bss, filled here; nothing is copied. Included by jit.c on x86-64
   and AArch64 (M21): the VM's layout is the same on both, so that the key
   does not tell their images apart, and the image's flag 4 does; and on
   x86-64 for Linux and for Windows (M20), whose code calls C by another
   convention: flag 2. An image for another target than this VM's is
   refused. */
#include "register/jit/compile.h"
#include "register/jit/native_layout.h"
#include "register/live.h"
#include "fiber.h"
#include "world.h"
#include "sys/sys.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* the helpers: what the code's slots hold */
static void nat_h_fatal(VM *vm, int64_t code) {
    static const char *what[] = { "?", "a call of no function", "a global not yet set", "?", "?",
                                  "a primitive's result neither value nor raise" };
    fprintf(stderr, "runevm: native code (function %u, %s): %s\n", vm->func,
            vm->func < vm->prog.nfuncs ? vm->prog.funcs[vm->func].name : "?",
            code >= 0 && code < 6 ? what[code] : "?");
    vm_stop(vm, 70);
}
static Value nat_h_mkreal(VM *vm, uint64_t bits) { return mk_real(vm, real_of_bits(bits)); }
/* the box of a 64-bit number whose bits no immediate holds, and Overflow
   (the third of VMShared.builtin_packets) raised of one, as the primitives do:
   1, raised */
static Value nat_h_mkint64(VM *vm, int64_t bits) { return mk_int64_vm(vm, bits); }
static Value nat_h_mkword64(VM *vm, uint64_t bits) { return mk_word64_vm(vm, bits); }
static int nat_h_overflow(VM *vm) { return vm_raise_builtin(vm, 2); }
/* a store the code's barrier left to C: while the low-pause collector marks */
static void nat_h_store(VM *vm, Value objv, int64_t index, Value v) { obj_set_field(vm, val_ptr(objv), (uint64_t)index, v); }

/* the general path of a call through a closure (reg_apply's cases,
   isa_regs.c), for native code whose check of the closure failed: the
   closure at the callee's base cbo (from the frame's) less 2, its n
   arguments from cbo on. A partial application's own arguments go in
   front; a call of fewer than its arity makes a partial application, put
   at the callee's base, and gives 0; one of more goes to <apply K R>, the
   closure its first register. Else the frame is made ready (room claimed,
   the rest of its registers unit) and the function's word (2f + 1) given,
   which the code puts in r11 (the interpreter's entry reads it) and jumps
   to the function's entry by. With tail the closure and the arguments are
   above the caller's frame as well, which they are moved down onto once
   nothing more is allocated -- its return word kept, so that a tail call
   through the general path runs in constant stack -- and a partial
   application is left where the first argument was. */
static uint64_t nat_h_apply(VM *vm, int64_t cbo, int64_t nt) {
    size_t cb = vm->fp + (size_t)cbo, old_sp = vm->sp;
    uint32_t n = (uint32_t)(nt >> 1), target;
    int tail = (int)(nt & 1);
    const CallInfo *calls = (const CallInfo *)vm->shared->jit_calls;
    /* a new frame's header words Values while C runs (the code writes the return word after), the arguments roots */
    vm->stack[cb - 1] = mk_unit(); vm->stack[cb - 3] = mk_unit();
    vm->sp = cb + n;
    for (;;) {
        Value fv = vm->stack[cb - 2];
        if (!val_is(fv, T_PTR) || obj_kind(val_ptr(fv)) != K_CLOSURE) vm_fatal(vm, "expected closure in call");
        Obj *c = val_ptr(fv);
        int64_t fidx = val_imm(obj_field(c, 0));
        if (fidx == REG_PAP) {
            uint32_t s = obj_len(c) - 2;
            if (cb + n + s + 1 > vm->stack_cap) { vm_grow_stack(vm, cb + n + s + 1); c = val_ptr(vm->stack[cb - 2]); }
            memmove(vm->stack + cb + s, vm->stack + cb, (size_t)n * sizeof(Value));
            for (uint32_t i = 0; i < s; i++) vm->stack[cb + i] = obj_field(c, 2 + i);
            vm->stack[cb - 2] = obj_field(c, 1);
            n += s;
            vm->sp = cb + n;
            continue;
        }
        if (fidx <= CLOSURE_NARY(0)) fidx = CLOSURE_NARY(fidx);
        if (fidx < 0 || (uint64_t)fidx >= vm->prog.nfuncs) vm_fatal(vm, "bad function index");
        uint32_t arity = obj_contag(c) ? obj_contag(c) : 1;
        if (n == arity) { target = (uint32_t)fidx; break; }
        if (n < arity) {
            Obj *pap = vm_alloc_fields(vm, K_CLOSURE, (uint16_t)(arity - n), n + 2);
            obj_fill_field(pap, 0, mk_int(REG_PAP));
            for (uint32_t i = 0; i <= n; i++) obj_fill_field(pap, 1 + i, vm->stack[cb - 2 + (i ? 1 + i : 0)]);
            vm->stack[cb] = mk_ptr(pap);
            vm->sp = old_sp;
            return 0;
        }
        uint32_t k = arity, r = n - arity;
        uint32_t stub = k <= vm->apply_kmax && r <= vm->apply_rmax && vm->apply_stubs ? vm->apply_stubs[(size_t)(k - 1) * vm->apply_rmax + (r - 1)] : UINT32_MAX;
        if (stub == UINT32_MAX) vm_fatal(vm, "a closure of %u parameters given %u arguments, and no <apply %u %u>", k, n, k, r);
        if (cb + n + 2 > vm->stack_cap) vm_grow_stack(vm, cb + n + 2);
        memmove(vm->stack + cb + 1, vm->stack + cb, (size_t)n * sizeof(Value));
        vm->stack[cb] = vm->stack[cb - 2];
        vm->stack[cb - 2] = mk_unit();
        n += 1;
        vm->sp = cb + n;
        target = stub;
        break;
    }
    /* (which may lie below the stack's start, by less than the slack: as a number) */
    uintptr_t at = (uintptr_t)vm->stack + (cb + calls[target].need) * sizeof(Value) - vm_slack(vm) * sizeof(Value);
    if (at > vm_room_left(vm)) {
        /* a limit passed just now, by this call's own arguments: raised at
           the callee's poll, and the frame has room for its unit below */
        if (vm_limit_due(vm)) vm_claim_stack(vm, cb + calls[target].need);
        else jit_h_grow(vm, (const Value *)at);
    }
    size_t to = cb;
    if (tail) {
        /* the callee's frame moved down onto the caller's, its return word
           kept, now that nothing more is allocated; its closure first,
           which more arguments than the caller has slots are moved over */
        to = vm->fp;
        vm->stack[to - 2] = vm->stack[cb - 2];
        memmove(vm->stack + to, vm->stack + cb, (size_t)n * sizeof(Value));
    }
    /* (one whose arity the section gives, native or not, reads no register it has not written) */
    if (!vm->prog.funcs[target].has_meta)
        for (uint32_t i = n; i < vm->prog.funcs[target].nlocals; i++) vm->stack[to + i] = mk_unit();
    vm->sp = old_sp;
    return 2 * (uint64_t)target + 1;
}

/* a poll that found the flag set (D30 A): back where the code goes on
   (the debugger's flag, or the mask), else the interrupt raised as the VM
   raises it (vm_interrupt; docs/runtime.md): the handler's native code to
   go on at, or 1 for the interpreter. At an entry, a limit the program
   catches is raised first, as a call's poll does (jit_h_call_interrupt). */
static const void *nat_h_poll(VM *vm, int64_t entry) {
    const void *r = entry ? jit_h_call_interrupt(vm) : jit_h_interrupt(vm);
    if (r == JIT_LEAVE || r == JIT_BACK) return JIT_BACK;
    return r ? r : JIT_LEAVE;
}

/* The room that native code asks for, claimed as jit_h_grow claims it. At
   a function's entry the code says that the stack ends at the arguments,
   so that every slot of the frame past the clean part is made unit, which
   would be left as an earlier frame left it were the stack's end past it;
   then it ends past the frame, as it does wherever its code syncs. Where
   nothing was claimed (a limit that waits) it is left at the arguments,
   and the poll raises. */
static void nat_claim(VM *vm, const Value *at) {
    jit_h_grow(vm, at);
    size_t top = vm->fp + vm_compiled_slots(&vm->prog.funcs[vm->func]);
    if (vm->sp < top && top <= vm->stack_clean) vm->sp = top;
}

/* the room of a call claimed, at a function's entry and where a frame is
   made for the VM's protocol, then the call's poll, as tier 2's room check
   takes it (compile.c, SLOW_GROW): the answer nat_h_poll's. The code goes
   on past its check, never back to it: the room's limit stays 0 while an
   interrupt waits that the poll leaves (vm_poll_soon). The address is
   native code's, its slack (vm_slack) before what it wants. */
static const void *nat_h_growp(VM *vm, const Value *at) {
    nat_claim(vm, at);
    return vm_asked(vm) ? nat_h_poll(vm, 1) : JIT_BACK;
}

/* ---- native code made for fibers (NAT_FIBERS; docs/native.md, Fibers) ----
   Its calls into C that may give the worker to another fiber say where it
   goes on with the one that made them: at, a landing, which is told what is
   live there, by its pc. What C leaves the fiber there with is what the
   code would find where the call came back: the frame, and the values that
   the code put above it. The answer is nat_h_poll's, and goes for the fiber
   that runs then: JIT_BACK the same, on where the call was made; else the
   place, a landing or a handler of its code or the JIT's, or JIT_LEAVE, the
   interpreter. */
static inline void nat_leaves(VM *vm, const void *at, uint32_t pc) { vm->landing = at; vm->landing_pc = pc; }
static inline const void *nat_goes_on(const VM *vm) { return vm->fiber->at ? vm->fiber->at : JIT_LEAVE; }
/* a primitive that may do so, its arguments pushed */
static const void *nat_h_switch(VM *vm, int64_t prim, const void *at, uint32_t pc) {
    const void *native = vm->hp ? vm->handlers[vm->hp - 1].native : NULL;
    nat_leaves(vm, at, pc);
    int r = worlds(vm) ? reg_prim_many(vm, (int)prim) : prim_table[prim](vm);
    vm->landing = NULL;
    if (r == 0) return JIT_BACK;
    if (r == 1) return native ? native : JIT_LEAVE;
    if (r != PRIM_SWITCHED) nat_h_fatal(vm, 5);
    return nat_goes_on(vm);
}
/* A poll, which takes what it finds in the order of the interpreter's
   (reg_poll_slow), but that a limit that waits is raised before a turn or a
   wait: the code goes on past the check of the room, which is not claimed
   then (jit_h_grow). errno is what it was before the poll, which may lie between
   a primitive that failed and the one that asks why. A worker among several
   stops here first where another asks for it, and has the scheduler's lock
   for what it raises or leaves as the interpreter's poll has it
   (many_loop.c, reg_poll_many). */
static const void *nat_polls(VM *vm, int64_t entry, const void *at, uint32_t pc) {
    const void *native = vm->hp ? vm->handlers[vm->hp - 1].native : NULL;
    fiber_interrupt_found(vm);
    if (entry && vm_limit_due(vm)) { vm_limit_raise(vm); return native ? native : JIT_LEAVE; }
    if ((vm_asked(vm) & INTERRUPT_TURN) || (fiber_pending(vm->fiber) & PENDING_BEHIND)) {
        nat_leaves(vm, at, pc);
        int r = fiber_asked(vm, 0);
        vm->landing = NULL;
        if (r == 2) return native ? native : JIT_LEAVE;
        if (r) return nat_goes_on(vm);
    }
    if (!vm_interrupted(vm)) return JIT_BACK;
    vm_interrupt(vm);
    return native ? native : JIT_LEAVE;
}
static const void *nat_h_pollf(VM *vm, int64_t entry, const void *at, uint32_t pc) {
    if (!worlds(vm)) return nat_polls(vm, entry, at, pc);
    if (jit_stops(vm)) return JIT_BACK;
    int locks = fiber_pending(vm->fiber) & (PENDING_BEHIND | PENDING_LIMITS);
    if (locks) world_take(vm);
    const void *r = nat_polls(vm, entry, at, pc);
    if (locks) world_give(vm);
    return r;
}
static const void *nat_h_growf(VM *vm, const Value *want, const void *at, uint32_t pc) {
    int why = sys_errno();
    nat_claim(vm, want);
    sys_set_errno(why);
    return vm_asked(vm) ? nat_h_pollf(vm, 1, at, pc) : JIT_BACK;
}

/* nat_h_apply after the call's poll: a call through the general path may
   enter no function (a partial application), and a limit that waits is
   raised before the room is claimed, which jit_h_grow leaves to the poll.
   nat_h_apply's answer, a function's word (odd) or 0, or twice where the
   poll goes (nat_h_poll). A worker among several may stop there for
   another's collection: what the code has put above its frame, the closure
   and the arguments, are roots for as long. */
static uint64_t nat_h_applyp(VM *vm, int64_t cbo, int64_t nt) {
    if (vm_asked(vm)) {
        size_t cb = vm->fp + (size_t)cbo, old_sp = vm->sp;
        vm->stack[cb - 1] = mk_unit(); vm->stack[cb - 3] = mk_unit();
        vm->sp = cb + (size_t)(nt >> 1);
        const void *go = nat_h_poll(vm, 1);
        if (go != JIT_BACK) return 2 * (uint64_t)(uintptr_t)go;
        vm->sp = old_sp;
    }
    return nat_h_apply(vm, cbo, nt);
}

/* an allocation's slow path, its limit a poll (D30 B): the interrupt that
   made the limit 0 taken first, as nat_h_poll takes it, then the object
   made: its address, or twice where the poll goes and one, which no
   object's address is. Code made for fibers has jit_h_alloc for it */
static uint64_t nat_h_allocp(VM *vm, int kind, int contag, uint32_t n) {
    if (vm_asked(vm)) {
        const void *go = nat_h_poll(vm, 0);
        if (go != JIT_BACK) return 2 * (uint64_t)(uintptr_t)go + 1;
    }
    return (uint64_t)(uintptr_t)jit_h_alloc(vm, kind, contag, n);
}

/* Runtime.link's primitive: where the program grew (PRIM_NEW_WORLD, the
   result pushed) the JIT's tables are made to hold the new functions, as
   the loop has them made (NEW_PROGRAM), and the code goes on with the
   result */
static int nat_h_link(VM *vm) {
    int r = worlds(vm) ? reg_prim_many(vm, PRIM_rt_link) : prim_table[PRIM_rt_link](vm);
    if (r != PRIM_NEW_WORLD) return r;
    jit_program(vm);
    return 0;
}

/* a primitive's C as a worker among several calls it (reg_prim_many): the
   code's slot for the primitive holds this one then, for the code says to
   none of them which it is */
#define X(p) static int nat_many_##p(VM *vm) { return reg_prim_many(vm, PRIM_##p); }
RUNE_SYSTEM_PRIMS(X)
#undef X
/* (no table: its words would be moved as every program starts) */
static int (*nat_many(int prim))(VM *) {
    switch (prim) {
#define X(p) case PRIM_##p: return nat_many_##p;
    RUNE_SYSTEM_PRIMS(X)
#undef X
    default: return prim_table[prim];
    }
}

static uint32_t rd32(const uint8_t *p) { return (uint32_t)p[0] | (uint32_t)p[1] << 8 | (uint32_t)p[2] << 16 | (uint32_t)p[3] << 24; }
static uint64_t rd64(const uint8_t *p) { return (uint64_t)rd32(p) | (uint64_t)rd32(p + 4) << 32; }
static void wr64(uint8_t *p, uint64_t v) { for (int i = 0; i < 8; i++) p[i] = (uint8_t)(v >> (8 * i)); }

#define FN(f) do { memcpy(&at, &f, 8); return at; } while (0)
static uint64_t helper_of(VM *vm, JitProgram *jit, const char *name) {
    uint64_t at;
    if (strcmp(name, "growp") == 0) { const void *(*f)(VM *, const Value *) = nat_h_growp; FN(f); }
    if (strcmp(name, "pushh") == 0) { void (*f)(VM *, int32_t, const void *) = jit_h_push_handler; FN(f); }
    if (strcmp(name, "raise") == 0) { const void *(*f)(VM *, int32_t) = jit_h_raise; FN(f); }
    if (strcmp(name, "fatal") == 0) { void (*f)(VM *, int64_t) = nat_h_fatal; FN(f); }
    if (strcmp(name, "store") == 0) { void (*f)(VM *, Value, int64_t, Value) = nat_h_store; FN(f); }
    if (strcmp(name, "growf") == 0) { const void *(*f)(VM *, const Value *, const void *, uint32_t) = nat_h_growf; FN(f); }
    if (strcmp(name, "pollf") == 0) { const void *(*f)(VM *, int64_t, const void *, uint32_t) = nat_h_pollf; FN(f); }
    if (strcmp(name, "switch") == 0) { const void *(*f)(VM *, int64_t, const void *, uint32_t) = nat_h_switch; FN(f); }
    if (strcmp(name, "alloc") == 0) { Obj *(*f)(VM *, int, int, uint32_t) = jit_h_alloc; FN(f); }
    if (strcmp(name, "raws") == 0) { void (*f)(VM *) = vm_raw_area; FN(f); }
    if (strcmp(name, "applyp") == 0) { uint64_t (*f)(VM *, int64_t, int64_t) = nat_h_applyp; FN(f); }
    if (strcmp(name, "mkreal") == 0) { Value (*f)(VM *, uint64_t) = nat_h_mkreal; FN(f); }
    if (strcmp(name, "mkint64") == 0) { Value (*f)(VM *, int64_t) = nat_h_mkint64; FN(f); }
    if (strcmp(name, "mkword64") == 0) { Value (*f)(VM *, uint64_t) = nat_h_mkword64; FN(f); }
    if (strcmp(name, "overflow") == 0) { int (*f)(VM *) = nat_h_overflow; FN(f); }
    if (strcmp(name, "poll") == 0) { const void *(*f)(VM *, int64_t) = nat_h_poll; FN(f); }
    if (strcmp(name, "allocp") == 0) { uint64_t (*f)(VM *, int, int, uint32_t) = nat_h_allocp; FN(f); }
    /* a function of the C library on reals, called with its arguments in
       xmm0 and xmm1 and nothing of the VM (which is in the first integer
       argument's register, which it does not read): all the primitive does (prims.c, p_real_sin and the others) */
    static const struct { const char *name; double (*f1)(double); double (*f2)(double, double); } libm[] = {
        { "exp", exp, NULL }, { "log", log, NULL }, { "sin", sin, NULL }, { "cos", cos, NULL }, { "tan", tan, NULL },
        { "atan", atan, NULL }, { "sinh", sinh, NULL }, { "cosh", cosh, NULL }, { "tanh", tanh, NULL },
        { "atan2", NULL, atan2 }, { "pow", NULL, pow },
    };
    for (size_t i = 0; i < sizeof libm / sizeof libm[0]; i++)
        if (strcmp(name, libm[i].name) == 0) {
            if (libm[i].f1) { double (*f)(double) = libm[i].f1; FN(f); }
            double (*f)(double, double) = libm[i].f2; FN(f);
        }
    if (strcmp(name, "leave") == 0) return (uint64_t)(uintptr_t)jit->leave_at;
    if (name[0] == 'P') {
        char *end;
        long k = strtol(name + 1, &end, 10);
        if (*end || k < 0 || k >= PRIM__COUNT) return 0;
        if (k == PRIM_rt_link) { int (*f)(VM *) = nat_h_link; FN(f); }
        int (*f)(VM *) = worlds(vm) && !reg_prim_alone((int)k) ? nat_many((int)k) : prim_table[k]; FN(f);
    }
    return 0;
}

/* the bytes of a file, whole; NULL where it cannot be read */
static uint8_t *nat_read(const char *path, size_t *len) {
    FILE *fp = sys_fopen(path, "rb");
    if (!fp) return NULL;
    uint8_t *b = vm_read_file(fp, len);
    fclose(fp);
    return b;
}
/* the program an image is of: a hash of its .rbc's bytes in 30 bits, three
   bytes at a time, as the compiler works it out with an int of 31 bits
   (NativeImage.hash, lib/native) */
static uint32_t nat_mix(uint32_t h, uint32_t w) { h = ((h ^ w) * 0x2C1B3C6Du) & 0x3FFFFFFFu; return h ^ h >> 15; }
static uint32_t nat_hash(const uint8_t *b, size_t n) {
    uint32_t h = 0x011C9DC5u;
    size_t i = 0;
    for (; n - i > 2; i += 3) h = nat_mix(h, (uint32_t)b[i] | (uint32_t)b[i + 1] << 8 | (uint32_t)b[i + 2] << 16);
    for (; i < n; i++) h = nat_mix(h, b[i]);
    return h;
}

static void nat_refuse(VM *vm, const char *path, const char *why) {
    fprintf(stderr, "runevm: --native: %s: %s\n", path, why);
    vm_stop(vm, 2);
}
/* the table's next n bytes, at *p, which it has or is refused */
static const uint8_t *nat_take(VM *vm, const char *path, const uint8_t **p, const uint8_t *end, uint64_t n) {
    const uint8_t *at = *p;
    if (n > (uint64_t)(end - at)) nat_refuse(vm, path, "cut short");
    *p = at + (size_t)n;
    return at;
}

/* the image's layout (lib/native/native_image.sml): a header of eleven
   words -- "RNAT", the version, the layout's key, the program's hash and
   size, its functions, the image's functions, the code's bytes, the
   helpers, the reals and a flag word -- then the helpers (the offset of
   each one's slot, its name's length and name), the reals (the offset of
   each one's bits and its constant), the functions (id, start, size,
   register entry, frame, room, landings and each landing's offset, pc and
   mask) and the code. A function whose frame has more than 64 slots has
   after its landings how many syncs it has and how many sets of slots past
   the 64th, those, each how many of its words, of 64 slots, are not 0 and
   of each of these its number, from 0, and the word, the set of each
   landing, and of each sync its pc and its set, by which the collector
   finds what is live past the 64th in the frame that runs (vm_top_far;
   the first 64's word is VM.top_live). The functions are in the order of
   their code, and a function's landings in theirs. The table is held to its
   own bytes and to the program: a damaged file is refused. The code is the
   machine's, and what it does no check says (docs/bytecode.md, What is
   trusted). */
enum { NAT_VERSION = 4, NAT_HEADER = 44, NAT_AARCH64 = 4, NAT_RAW = 8, NAT_FIBERS = 16, NAT_FRAME_MOST = 1 << 24, NAT_ALIGN = JIT_TARGET == 2 ? 4096 : 16 };

/* the words a mask of a frame of so many slots has past its first */
static uint32_t nat_words(uint32_t frame) { return frame > 64 ? (frame - 1) / 64 : 0; }

void nat_load(VM *vm, JitProgram *jit) {
    const LinkedProgram *lp = vm->shared->linked;
    const char *path = lp ? (vm->progname ? vm->progname : "the executable") : vm->shared->jit.native;
    if (!path) return;
    if (vm_room_left(vm)) vm_room_again(vm);   /* of an image's world, made before anything said that native code runs it (vm_slack) */
    char derived[4096];
    if (!lp && !*path) {
        /* beside the program: P.nat for P.rbc, else the program's name and .nat */
        const char *rbc = vm->shared->jit.native_rbc ? vm->shared->jit.native_rbc : "";
        size_t n = strlen(rbc);
        if (n >= 4 && strcmp(rbc + n - 4, ".rbc") == 0) n -= 4;
        if (n + 5 > sizeof derived) nat_refuse(vm, rbc, "a name too long");
        memcpy(derived, rbc, n);
        memcpy(derived + n, ".nat", 5);
        path = derived;
    }
    size_t len = 0, rlen = 0;
    /* an executable's table, linked with its program, or the image's file */
    const uint8_t *f = lp ? LINKED_AT(lp, table) : nat_read(path, &len);
    if (lp) len = (size_t)lp->table_size;
    if (!f) nat_refuse(vm, path, "cannot read it");
    if (len < NAT_HEADER || memcmp(f, "RNAT", 4) || rd32(f + 4) != NAT_VERSION) nat_refuse(vm, path, "not an image of native code of this version");
    if (rd32(f + 8) != native_layout_key()) nat_refuse(vm, path, "made for another build of the VM (its layout's key)");
    if (((rd32(f + 40) & 2) != 0) != JIT_WIN) nat_refuse(vm, path, JIT_WIN ? "made for Linux" : "made for Windows");
    if (!lp) {
        uint8_t *rbc = vm->shared->jit.native_rbc ? nat_read(vm->shared->jit.native_rbc, &rlen) : NULL;
        if (!rbc || rd32(f + 16) != (uint32_t)rlen || rd32(f + 12) != nat_hash(rbc, rlen)) nat_refuse(vm, path, "made of another program");
        free(rbc);
    }
    uint32_t nprog = rd32(f + 20), nnat = rd32(f + 24), ncode = rd32(f + 28), nhelp = rd32(f + 32), nreal = rd32(f + 36);
    uint32_t flags = rd32(f + 40);
    if (!!(flags & NAT_AARCH64) != (JIT_TARGET == 2)) nat_refuse(vm, path, "made for another machine");
    /* (more where the loader has added some after the program's own) */
    if (nprog > vm->prog.nfuncs) nat_refuse(vm, path, "of a program of more functions");
    if (JIT_CALLS_RET(vm)) nat_refuse(vm, path, "not under --jit-returns=call");
    if (!jit->code_mem && !jit_region_init(vm, jit)) nat_refuse(vm, path, "no code region");
    const uint8_t *p = f + NAT_HEADER, *end = f + len;
    const uint8_t *helpers = p;
#define TAKE(n) nat_take(vm, path, &p, end, (n))
    for (uint32_t i = 0; i < nhelp; i++) TAKE(rd32(TAKE(8) + 4));
    const uint8_t *reals = TAKE(8 * (uint64_t)nreal);
    const uint8_t *funcs = p;
    for (uint32_t i = 0; i < nnat; i++) {
        const uint8_t *head = TAKE(28);
        uint64_t nlands = rd32(head + 24);
        TAKE(16 * nlands);
        if (nat_words(rd32(head + 16))) {
            const uint8_t *far = TAKE(8);
            uint64_t nsyncs = rd32(far), nsets = rd32(far + 4);
            for (uint64_t k = 0; k < nsets; k++) TAKE(12 * (uint64_t)rd32(TAKE(4)));
            TAKE(4 * nlands + 8 * nsyncs);
        }
    }
#undef TAKE
    const uint8_t *code = p;
    /* the code after the table in an image; in an executable, linked */
    if ((size_t)(end - code) != (lp ? 0 : ncode)) nat_refuse(vm, path, "its sizes do not add up");
    size_t size = ((size_t)ncode + 15) & ~(size_t)15;
    /* AArch64's code names a slot by the page it is in, told from the
       code's beginning, which is therefore a page's */
    if (!lp && NAT_ALIGN > 16) jit->code_used = (jit->code_used + NAT_ALIGN - 1) & ~(size_t)(NAT_ALIGN - 1);
    if (!lp && jit->code_used + size + ((size_t)1 << 20) > jit->code_top) nat_refuse(vm, path, "no room in the code region");
    uint8_t *at = lp ? (uint8_t *)(uintptr_t)LINKED_AT(lp, code) : jit->code_mem + jit->code_used;
    /* a slot of the code: in the image's code, filled before that is
       written into the region, or the executable's bss, whose text nothing
       writes */
    uint8_t *slots = lp ? (uint8_t *)(uintptr_t)LINKED_AT(lp, slots) : (uint8_t *)(uintptr_t)code;
    size_t slot_base = lp ? (size_t)lp->slot_base : 0;
    if (slot_base > ncode) nat_refuse(vm, path, "its sizes do not add up");
#define SLOT(off) (slots + ((off) - slot_base))
#define SLOT_THERE(off) (ncode >= 8 && (off) <= ncode - 8 && (off) >= slot_base)
    p = helpers;
    for (uint32_t i = 0; i < nhelp; i++) {
        uint32_t off = rd32(p), n = rd32(p + 4);
        char name[64];
        if (n >= sizeof name || !SLOT_THERE(off)) nat_refuse(vm, path, "a helper out of range");
        memcpy(name, p + 8, n); name[n] = 0;
        uint64_t v = helper_of(vm, jit, name);
        if (!v) { fprintf(stderr, "runevm: --native: %s: no helper %s\n", path, name); vm_stop(vm, 2); }
        wr64(SLOT(off), v);
        p += 8 + n;
    }
    for (uint32_t i = 0; i < nreal; i++) {
        uint32_t off = rd32(reals + 8 * i), ix = rd32(reals + 8 * i + 4);
        if (ix >= vm->prog.nconsts || vm->prog.const_kinds[ix] != CONST_REAL || !SLOT_THERE(off)) nat_refuse(vm, path, "a real constant out of range");
        double d = val_real(vm->prog.consts[ix]);
        uint64_t bits; memcpy(&bits, &d, 8);
        wr64(SLOT(off), bits);
    }
#undef SLOT
#undef SLOT_THERE
    if (!lp) {
        if (!jit_code_write(vm, jit, jit->code_used, code, ncode)) nat_refuse(vm, path, "cannot write the code region");
        jit->code_used += size;
    }
    p = funcs;
    uint32_t skipped = 0, placed = 0;   /* where the code of the function before ends */
    for (uint32_t i = 0; i < nnat; i++) {
        uint32_t fid = rd32(p), start = rd32(p + 4), fsize = rd32(p + 8), frame = rd32(p + 16);
        uint32_t need = rd32(p + 20), nlands = rd32(p + 24);
        uint32_t words = nat_words(frame), nsyncs = 0, nsets = 0;
        const uint8_t *lp = p + 28, *numbers = NULL;
        uint64_t *sets = NULL;
        if (fid >= nprog || start > ncode || fsize > ncode - start) nat_refuse(vm, path, "a function out of range");
        if (start < placed || vm->prog.funcs[fid].native_slots) nat_refuse(vm, path, "a function out of its order");
        placed = start + fsize;
        /* (Function.native_slots says whether a function is native; a frame
           has the registers of the bytecode's at the most, and what the
           back end keeps beside them) */
        if (!frame || frame > NAT_FRAME_MOST || need < frame || need - frame > NAT_FRAME_MOST) nat_refuse(vm, path, "a frame of no size");
        p += 28 + 16 * (size_t)nlands;
        if (words) {
            nsyncs = rd32(p); nsets = rd32(p + 4); p += 8;
            sets = calloc((size_t)nsets * words + 1, sizeof *sets);
            if (!sets) vm_no_memory(vm, "native");
            for (uint32_t k = 0; k < nsets; k++) {
                uint32_t n = rd32(p);
                for (p += 4; n; n--, p += 12) {
                    if (rd32(p) >= words) nat_refuse(vm, path, "a slot out of range");
                    sets[(size_t)k * words + rd32(p)] = rd64(p + 4);
                }
            }
            numbers = p;
            p += 4 * (size_t)nlands + 8 * (size_t)nsyncs;
        }
        CodeObject *co = &jit->codes[fid];
        Function *fn = &vm->prog.funcs[fid];
        /* the top level (function 0), whose frame vm_frame_top_level made
           before the image was loaded: entered at its start, where the
           interpreter would begin it (vm_loop's look for code at the pc it
           is handed), with its frame made the native code's, what it grows
           by unit. Anywhere else -- the program begun -- it stays the
           interpreter's. */
        int top = 0;
        if (fid == 0) {
            if (vm->func == 0 && vm->fp == REG_HEADER && vm->pc == fn->code_offset && vm->sp == REG_HEADER + fn->nlocals) {
                vm_grow_stack(vm, (size_t)REG_HEADER + frame + 1);
                for (uint32_t k = fn->nlocals; k < frame; k++) vm->stack[REG_HEADER + k] = mk_unit();
                vm->sp = REG_HEADER + frame;
                top = 1;
            } else { free(sets); skipped++; continue; }
        }
        uint32_t *land_offs = malloc((nlands ? nlands : 1) * sizeof *land_offs);
        uint32_t *land_pcs = malloc((nlands ? nlands : 1) * sizeof *land_pcs);
        size_t rows = (size_t)nlands + nsyncs;
        uint32_t *pcs = malloc((rows ? rows : 1) * sizeof *pcs);
        uint64_t *masks = malloc((rows ? rows : 1) * sizeof *masks);
        uint32_t *set_of = malloc((rows ? rows : 1) * sizeof *set_of);
        if (!land_offs || !land_pcs || !pcs || !masks || !set_of) vm_no_memory(vm, "native");
        for (uint32_t k = 0; k < nlands; k++) {
            land_offs[k] = rd32(lp + 16 * k);
            land_pcs[k] = pcs[k] = rd32(lp + 16 * k + 4);
            masks[k] = rd64(lp + 16 * k + 8);
            /* (jit_landing_info halves them) */
            if (land_offs[k] >= fsize || (k && land_offs[k] < land_offs[k - 1])) nat_refuse(vm, path, "a landing out of range");
        }
        if (words) {
            const uint8_t *s = numbers + 4 * (size_t)nlands;
            for (uint32_t k = 0; k < nlands; k++) set_of[k] = rd32(numbers + 4 * (size_t)k);
            for (uint32_t k = 0; k < nsyncs; k++) {
                pcs[nlands + k] = rd32(s + 8 * (size_t)k);
                masks[nlands + k] = ~(uint64_t)0;   /* (VM.top_live says) */
                set_of[nlands + k] = rd32(s + 8 * (size_t)k + 4);
            }
            for (size_t k = 0; k < rows; k++) if (set_of[k] >= nsets) nat_refuse(vm, path, "a set out of range");
        }
        free(co->osr_pcs); free(co->osr_offs);
        co->osr_pcs = NULL; co->osr_offs = NULL;
        co->nosr = 0;
        if (top) {
            co->osr_pcs = malloc(sizeof *co->osr_pcs);
            co->osr_offs = malloc(sizeof *co->osr_offs);
            if (!co->osr_pcs || !co->osr_offs) vm_no_memory(vm, "native");
            co->osr_pcs[0] = fn->code_offset;
            co->osr_offs[0] = 0;
            co->nosr = 1;
        }
        co->reg_entry = -1;
        co->nparams = 0;
        co->tier = 3;
        co->size = fsize;
        co->code = at + start;
        jit_code_placed(vm, jit, fid, co->code, fsize, nlands, land_offs, land_pcs);
        co->entry = co->code;
        jit->calls[fid].entry = co->code;
        jit->calls[fid].need = need;
        fn->native_slots = frame;   /* what the frames' walk and the collector know a frame of this code by */
        /* nothing for a call to fill: native code reads no slot of its
           frame it has not written (and the collector finds each slot a
           value: the stack's clean part, and a dead one made unit) */
        if (jit->fill_from) jit->fill_from[fid] = fn->nlocals;
        reg_frame_live_set(vm, fid, (uint32_t)rows, pcs, masks, set_of, nsets, sets);
        free(pcs); free(masks); free(set_of); free(sets);
        if (vm->shared->jit.perf_map) jit_perf_map(vm, jit, fid);
    }
    /* flag 1: some functions give results past the first in registers to
       their callers' native code (D29 B), which a frame the interpreter
       began would not read: refused where the program has begun */
    if (skipped && (flags & 1)) nat_refuse(vm, path, "results in registers, and the program begun");
    /* flag 16: made for fibers. No instruction is counted, so that a slice
       of --slice=N is N polls */
    vm->shared->native_code = flags & NAT_FIBERS ? NATIVE_CODE_FIBERS : NATIVE_CODE_PLAIN;
    if (vm->shared->slice) {
        vm->shared->sched.polls = vm->shared->slice;
        vm->shared->slice = 0;
        vm->slice_end = UINT64_MAX;
    }
    if (vm_room_left(vm)) vm_room_again(vm);   /* (vm_slack) */
    /* flag 8: some keep reals in raw slots (D27 B), beside the stack: the
       first fiber's area, where another makes its own as it first enters such
       a function */
    if (flags & NAT_RAW) vm_raw_area(vm);
    if (getenv("RUNE_NATIVE_STATS"))
        fprintf(stderr, "runevm: %s: %u functions, %u bytes of code%s%s\n", path, nnat - skipped, ncode,
                lp ? ", linked" : "", skipped ? " (not the top level: begun)" : "");
    if (!lp) free((uint8_t *)(uintptr_t)f);
}

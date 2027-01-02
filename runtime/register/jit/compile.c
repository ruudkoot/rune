/* Tier 1 of runtime/register's JIT (compile.h). */
#include "compile.h"
#include "register/fastprim.h"
#include "sys/sys.h"
#include "register/jit_emit.h"
#include "register/live.h"
#include "fiber.h"
#include "world.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* ---- the helpers ---- */

static const char *const fatal_text[] = {
    "expected tuple", "expected constructor with argument", "expected constructor with fields", "expected closure",
    "expected exception",
    "global %d read before initialization", "environment slot %d out of range", "SELF outside a closure",
    "tuple index %d out of range", "DECON of a constructor of tag %d where %d is wanted", "CONTAG on non-constructor",
    "MKEXN on non-constructor", "JUMPIF on non-bool", "JUMPIFNOT on non-bool", "JUMPIFNOTTAG on non-constructor",
    "SWITCH on non-constructor", "FIELD of a constructor of tag %d where %d is wanted", "constructor field %d out of range",
    "POPHANDLER with no handler", "RAISE of non-exception", "expected closure in call", "bad function index",
    "a primitive that changes the world in PRIM",
    "--gc-verify/--gc-stress: the home of register %d is not what its slot holds",
    "expected suspension", "<<loop>>: a suspension forced while it is evaluated", "BLACKHOLE outside a suspension",
    "UPDATE outside a suspension", "SWITCHINT on non-int", "SWITCHWORD on non-word"
};

void jit_h_fatal(VM *vm, int what, int32_t a, int32_t b) {
    vm_fatal(vm, fatal_text[what], (int)a, (int)b);
}
/* the fatal error numbered k (jit_fatal), from the stub, with the value
   rcx held: its message and its trace read the pc and the frames -- the
   stub told the VM the frame's base, and the record its function -- and
   the frames below are exact in the stack */
void jit_h_fatal_at(VM *vm, uint32_t k, int64_t value) {
    const JitFatalSite *f = &JIT_SEES(jit_program(vm)->fatals)[k];
    vm->pc = f->pc;
    vm->func = f->func;   /* the stub told the VM the frame (native-frames.md, M4) */
    vm_fatal(vm, fatal_text[f->what], f->value ? (int)value : (int)f->a, (int)f->b);
}
/* a fatal error's record, its number; UINT32_MAX where there is no memory */
static uint32_t fatal_record(JitProgram *jit, uint32_t func, uint32_t pc, int32_t what, int32_t a, int32_t b, int value) {
    if (jit->nfatals == jit->fatals_cap) {
        uint32_t cap = jit->fatals_cap ? jit->fatals_cap * 2 : 1024;
        JitFatalSite *all = jit_grown(jit, jit->fatals, (size_t)jit->nfatals * sizeof *all, (size_t)cap * sizeof *all);
        if (!all) return UINT32_MAX;
        JIT_SHOWS(jit->fatals, all);   /* (another worker's code may be asking for one that it has) */
        jit->fatals_cap = cap;
    }
    JitFatalSite *f = &jit->fatals[jit->nfatals];
    f->pc = pc; f->func = func; f->what = what; f->a = a; f->b = b; f->value = value;
    return jit->nfatals++;
}

/* PRIM p d args: the common case in the loop's way (fastprim.h), or the
   primitive itself with its arguments pushed. 0 when done; else what the
   driver is to do, the machine unwound to a handler. */
/* The registers of a function a call need not fill with unit: those
   written -- and not read -- before the first instruction at which a
   collection could see them or control could arrive from elsewhere. The
   walk is the function's entry prefix in order, stopped at the first
   instruction that may allocate or raise (rop_raises, or one of the
   allocating ones), calls, branches, jumps or is a target; a register
   read there before it is written needs the fill (unit is what the loop
   would read). The answer is the lowest register needing it: the calls
   fill from there up, since the compiler numbers registers by first use
   (lib/compiler/backend/regs.sml), which keeps the answer tight. */
uint32_t jit_fill_from(VM *vm, JitProgram *jit, uint32_t f) {
    if (jit->fill_from[f] != UINT32_MAX) return jit->fill_from[f];
    const Program *p = &vm->prog;
    const Function *fn = &p->funcs[f];
    const uint8_t *code = p->code;
    uint32_t nlocals = fn->nlocals;
    /* the targets of jumps within the function: where control arrives */
    uint8_t *target = calloc(fn->code_end - fn->code_offset + 1, 1);
    uint32_t lowest = nlocals;   /* nothing needs the fill, so far */
    if (!target) { jit->fill_from[f] = 0; return 0; }
    for (uint32_t pc = fn->code_offset; pc < fn->code_end; ) {
        uint8_t op = code[pc];
        uint32_t l = rop_length(code + pc);
        for (int k = 0; k < rop_nfixed[op]; k++)
            if (rop_kinds[op][k] == RK_LABEL || rop_kinds[op][k] == RK_HANDLER_LABEL) {
                int32_t t = read_i32(code + pc + 1 + 4 * k);
                if (t >= (int32_t)fn->code_offset && (uint32_t)t < fn->code_end) target[t - fn->code_offset] = 1;
            }
        if (rop_flow[op] == FLOW_SWITCH) {
            uint32_t n = (uint32_t)read_i32(code + pc + 5);
            for (uint32_t k = 0; k < n; k++) {
                int32_t t = read_i32(code + pc + l + 5 * k + 1);
                if (t >= (int32_t)fn->code_offset && (uint32_t)t < fn->code_end) target[t - fn->code_offset] = 1;
            }
            if (pc + l + 5 * n < fn->code_end) target[pc + l + 5 * n - fn->code_offset] = 1;
            pc += l + 5 * n;
        } else pc += l;
    }
    uint64_t written = 0;   /* registers 0..63; a function with more is filled whole */
    if (nlocals > 64) { free(target); jit->fill_from[f] = 0; return 0; }
    for (uint32_t pc = fn->code_offset; pc < fn->code_end; ) {
        if (pc != fn->code_offset && target[pc - fn->code_offset]) break;
        uint8_t op = code[pc];
        uint32_t l = rop_length(code + pc);
        /* what it reads: every register operand but the destination, and
           the list's registers */
        int dest = rop_dest[op];
        for (int k = 0; k < rop_nfixed[op]; k++)
            if (rop_kinds[op][k] == RK_REGISTER && k != dest) {
                uint32_t r = (uint32_t)read_i32(code + pc + 1 + 4 * k);
                if (r < nlocals && !(written & ((uint64_t)1 << r)) && r < lowest) lowest = r;
            }
        if (rop_list_at[op] >= 0 && !rop_list_prim[op]) {
            uint32_t n = (uint32_t)read_i32(code + pc + 1 + 4 * rop_list_at[op]);
            const uint8_t *L = code + pc + 1 + 4 * rop_nfixed[op];
            for (uint32_t i = 0; i < n; i++) {
                uint32_t r = (uint32_t)read_i32(L + 4 * i);
                if (r < nlocals && !(written & ((uint64_t)1 << r)) && r < lowest) lowest = r;
            }
        } else if (rop_list_at[op] >= 0) {
            /* a primitive's arguments: as many as its arity */
            int prim = read_i32(code + pc + 1 + 4 * rop_list_at[op]);
            uint32_t n = prim_arity[prim];
            const uint8_t *L = code + pc + 1 + 4 * rop_nfixed[op];
            for (uint32_t i = 0; i < n; i++) {
                uint32_t r = (uint32_t)read_i32(L + 4 * i);
                if (r < nlocals && !(written & ((uint64_t)1 << r)) && r < lowest) lowest = r;
            }
        }
        /* a point a collection can happen, a call, a raise, or a branch:
           the rest of the registers must be unit for it */
        int flow = rop_flow[op];
        if (rop_raises[op] || flow != FLOW_NEXT || op == ROP_TUPLE || op == ROP_CLOSURE || op == ROP_CON
            || op == ROP_CONN || op == ROP_NEWEXN || op == ROP_MKEXN || op == ROP_PUSHHANDLER) break;
        if (dest >= 0) {
            uint32_t r = (uint32_t)read_i32(code + pc + 1 + 4 * dest);
            if (r < nlocals) written |= (uint64_t)1 << r;
        }
        pc += l;
    }
    /* the lowest register not written before the stop, or read before */
    for (uint32_t r = 0; r < nlocals && r < lowest; r++)
        if (!(written & ((uint64_t)1 << r))) { lowest = r; break; }
    free(target);
    jit->fill_from[f] = lowest;
    return lowest;
}

void jit_landing_here(Jit *j, uint32_t pc) {
    if (j->nlands == j->lands_cap) {
        uint32_t cap = j->lands_cap ? 2 * j->lands_cap : 16;
        uint32_t *o = realloc(j->land_offs, cap * sizeof *o);
        if (!o) { j->m.a.failed = 1; return; }
        j->land_offs = o;
        uint32_t *q = realloc(j->land_pcs, cap * sizeof *q);
        if (!q) { j->m.a.failed = 1; return; }
        j->land_pcs = q;
        j->lands_cap = cap;
    }
    j->land_offs[j->nlands] = (uint32_t)j->m.a.n;
    j->land_pcs[j->nlands] = pc;
    j->nlands++;
}

/* code shared by the functions' code (item 24: jit/emit.c, apply_shared),
   n bytes that refer to nothing outside themselves by address: placed
   from the region's top down, below what was placed before; NULL where the
   region has no room past its functions and a megabyte for more */
const void *jit_place_shared(VM *vm, JitProgram *jit, const uint8_t *code, size_t n) {
    size_t size = (n + 15) & ~(size_t)15;
    if (!jit->code_mem || jit->code_top < jit->code_used + size + ((size_t)1 << 20)) return NULL;
    size_t at = jit->code_top - size;
    if (!jit_code_write(vm, jit, at, code, n)) return NULL;
    jit->code_top = at;
    return jit->code_mem + at;
}
Site *jit_site(Jit *j, int kind, uint32_t pc) {
    if (!j->sites || j->nsites >= j->sites_cap) return NULL;
    Site *s = &j->sites[j->nsites++];
    s->kind = (uint32_t)kind;
    s->pc = pc;
    s->f0 = s->f1 = UINT32_MAX;
    s->n0 = s->n1 = s->other = 0;
    return s;
}

/* D15 C (SLOW_APPLY): a call through a closure, at vm->pc, that the code
   does not make in line -- of a closure of another arity, or a partial
   application -- made by the interpreter's general path (reg_apply,
   isa_regs.c): the frame it makes, or the value the RESULT after it takes
   from the stack, given to the interpreter. The closure and the arguments
   are read by their registers' places, since a push may move the stack. */
static const void *handler_native(VM *vm);
static int after_raise(VM *vm, const void *native);
/* the limit that is due (vm_limit_due) raised, and where the raise lands: 0
   where it is no more, by the time that a worker of several has the
   scheduler's lock, which the program's limits want */
static int limit_raised(VM *vm, const void **native) {
    int among = worlds(vm), due = 1;
    if (among) { world_take(vm); due = vm_limit_due(vm); }
    if (due) { *native = handler_native(vm); vm_limit_raise(vm); }
    if (among) world_give(vm);
    return due;
}
static int jit_h_apply(VM *vm) {
    /* the call's poll, which the interpreter's call makes before its general
       path and which compiled code makes at the room it claims (jit_h_grow):
       a partial application whose room is short, as an interrupt makes it,
       comes here. The pc past the call, as there, for the trace of what is
       raised; back at its start, and the call uncounted, where the
       interpreter's poll is to take it (JIT_LEAVE) */
    uint32_t pc = vm->pc, ret_pc = pc + rop_length(vm->prog.code + pc);
    vm->pc = ret_pc;
    if (vm_asked(vm) || vm_limit_due(vm)) {
        const void *on = jit_h_call_interrupt(vm);
        if (on == JIT_LEAVE) { vm->pc = pc; vm->instructions--; return RUN_STAY; }
        if (on != JIT_BACK) return after_raise(vm, on);
    }
    if (!vm_room_left(vm)) vm_room_again(vm);   /* what was asked made it 0, which would send every such call here */
    const uint8_t *at = vm->prog.code + pc;
    uint8_t op = at[0];
    int tail = op == ROP_TAILCALL || op == ROP_TAILCALLN;
    size_t fp = vm->fp;
    uint32_t n = op == ROP_CALL || op == ROP_TAILCALL ? 1 : (uint32_t)read_i32(at + 5);
    vm_push(vm, vm->stack[fp + (size_t)read_i32(at + 1)]);
    if (n == 1 && (op == ROP_CALL || op == ROP_TAILCALL)) vm_push(vm, vm->stack[fp + (size_t)read_i32(at + 5)]);
    else for (uint32_t i = 0; i < n; i++) vm_push(vm, vm->stack[fp + (size_t)read_i32(at + 9 + 4 * i)]);
    JitProgram *jit = jit_program(vm);
    int r = reg_apply(vm, n, tail, ret_pc);
    /* a frame made, or one replaced at its base by a tail call, or the slot of
       the RESULT's register written (below): --gc-verify's comparison of
       the homes C kept with their slots, after this, is not to be made */
    vm->verify_gc = (size_t)-1;
    if (r == REG_APPLY_ENTERED) {
        /* the function entered: into its code where it has some, else the interpreter */
        const void *entry = jit_code(&jit->codes[vm->func]);
        if (entry) { vm->jit_own.at = entry; return RUN_NATIVE; }
        return RUN_INTERP;
    }
    /* a value, a partial application, for the RESULT after the call: put in
       its register here, and on in this function's code after it, where a
       run begins (the RESULT after a call is passed over, compile.c's
       phantom), else in the interpreter at the RESULT, which takes it */
    const uint8_t *code = vm->prog.code;
    if (code[ret_pc] == ROP_RESULT) {
        const void *on = jit_osr(&jit->codes[vm->func], ret_pc + 5);
        if (on) {
            Value v = vm->stack[--vm->sp];
            vm->stack[vm->fp + (size_t)read_i32(code + ret_pc + 1)] = v;
            vm->pc = ret_pc + 5;
            vm->instructions++;   /* the RESULT, passed over here, which the interpreter runs */
            vm->jit_own.at = on;
            return RUN_NATIVE;
        }
    }
    vm->pc = ret_pc;
    return RUN_INTERP;
}

/* A primitive's C, from compiled code: as the loop of one worker calls it, and
   (many) as that of a worker among several does (many_loop.c), a stop perhaps
   on the way in: before and after it nothing of the heap is in a register */
static inline int prim_called(VM *vm, int prim, int many) {
    return many && worlds(vm) ? reg_prim_many(vm, prim) : prim_table[prim](vm);
}
#if defined(__GNUC__)
__attribute__((always_inline))
#endif
static inline int h_prim(VM *vm, int prim, int32_t d, uint32_t at, int many) {
    const uint8_t *L = vm->prog.code + at;
    if (vm->jit_own.counts) vm->jit_own.counts[JIT_PRIMS + prim]++;   /* --jit-stats */
    Value *base = vm->stack + vm->fp;
    uint32_t n = prim_arity[prim];
    if (prim_fast(vm, prim, n, base, L, &base[d])) return 0;
    for (uint32_t i = 0; i < n; i++) {
        Value v = vm->stack[vm->fp + (size_t)read_i32(L + 4 * i)];
        vm_push(vm, v);
    }
    const void *native = vm->hp ? vm->handlers[vm->hp - 1].native : NULL;
    int r = prim_called(vm, prim, many);
    if (r == 1) { if (native) { vm->jit_own.at = native; return RUN_NATIVE; } return RUN_INTERP; }
    if (r >= PRIM_NEW_WORLD) vm_fatal(vm, "a primitive that changes the world or the fiber in PRIM");
    Value v = vm_pop(vm);
    vm->stack[vm->fp + (size_t)d] = v;
    return 0;
}
int jit_h_prim(VM *vm, int prim, int32_t d, uint32_t at) { return h_prim(vm, prim, d, at, 0); }
int jit_h_prim_many(VM *vm, int prim, int32_t d, uint32_t at) { return h_prim(vm, prim, d, at, 1); }
/* and one that emit_PRIM calls, its arguments pushed */
int jit_h_prim_call(VM *vm, int prim) { return prim_called(vm, prim, 1); }

/* SETENV c e v while the low-pause collector's cycle marks: the store,
   through the barrier (emit.c, emit_SETENV) */
void jit_h_setenv(VM *vm, int32_t c, int32_t e, int32_t v) {
    Value *base = vm->stack + vm->fp;
    obj_set_field(vm, val_ptr(base[c]), (uint32_t)e + 1, base[v]);
}

/* BLACKHOLE and UPDATE v while the low-pause collector's cycle marks, or
   where fibers wait for the suspension: the one that runs, the frame's
   closure, under evaluation or an indirection to register v, in C, which
   shades what it lets go (emit.c, emit_BLACKHOLE) and wakes those that
   wait (runtime/fiber.c) */
static Obj *running_suspension(VM *vm) {
    FrameRef f;
    if (!vm_frame_top(vm, &f)) vm_fatal(vm, "a suspension's code with no frame");
    return val_ptr(*f.closure_slot);
}
static void thunk_in_c(VM *vm) { if (vm->jit_own.counts) vm->jit_own.counts[JIT_THUNKS_C]++; }   /* --jit-stats */
void jit_h_blackhole(VM *vm) {
    thunk_in_c(vm);
    vm_blackhole(vm, running_suspension(vm));
}
void jit_h_update(VM *vm, int32_t v) {
    thunk_in_c(vm);
    vm_update(vm, running_suspension(vm), vm->stack[vm->fp + (size_t)v]);
}

/* FORCE of a selector (emit.c, emit_FORCE; D17's count): what register r,
   synced, is to be given -- the field the collector would give it where
   its tuple is evaluated (vm_selected) -- which the code writes to the
   register's home itself, a home C keeps being left as it was by the
   reload (ms_reload) */
Value jit_h_select(VM *vm, int32_t r) { return vm_selected(vm, vm->stack[vm->fp + (size_t)r]); }
/* the same of the word v, where the program does not rerun: vm_selected
   then reads the heap alone, allocating nothing, raising nothing and
   moving nothing, so that the code calls it with nothing synced */
Value jit_h_selected(VM *vm, Value v) { return vm_selected(vm, v); }

Obj *jit_h_alloc(VM *vm, int kind, int contag, uint32_t n) {
    Obj *o = vm_alloc_fields(vm, (uint8_t)kind, (uint16_t)contag, n);
    /* the limit an interrupt made 0 made again once no poll is due: the
       mask holds the interrupt, or a poll has taken it (D30 B) */
    if (!vm->alloc_limit) vm_alloc_limit(vm);
    return o;
}

/* compiled code's RET into a caller that is not compiled code, through
   the return trampoline (VMShared.ret_tramp, M6), with the value and the frame
   that returns (VM.fp, the stub's): the frame popped as its header says
   -- the top level's too, which has no caller (native-frames.md, M4) --
   and on as the loop's RET goes on (src/isa/regs.sml): the watermark
   lowered to the caller, the value into the register of the caller's
   RESULT, or onto the stack; what the driver is to do next (the
   interpreter, which goes on in the caller's code where it has some,
   vm_loop) */
int jit_h_return(VM *vm, uint64_t value) {
    Value v = (Value)value;
    size_t b = vm->fp, head = b - REG_HEADER, cb;
    Value info = vm->stack[b - 3];   /* the return word is the interpreter's: the stub is where it goes */
    uint32_t back = reg_info_pc(info), cf = reg_info_func(info);
    switch (reg_info_kind(info)) {
    case REG_INFO_BOTTOM: vm->sp = b; vm->pc = back; vm_push(vm, v); return RUN_HALT;   /* the header stays whole, as the loop's RET leaves it */
    case REG_INFO_EXPLICIT: head--; cb = (size_t)val_imm(vm->stack[head]); break;
    default: cb = head - vm->prog.funcs[cf].nlocals; break;
    }
    vm->sp = head;
    vm->fp = cb;
    vm->func = cf;
    reg_frames_lower(vm, vm->fp);
    const uint8_t *code = vm->prog.code;
    if (code[back] == ROP_RESULT) {
        vm->stack[vm->fp + (size_t)read_i32(code + back + 1)] = v;
        vm->pc = back + 5;
    } else {
        vm_push(vm, v);
        vm->pc = back;
    }
    return RUN_INTERP;
}

/* a RET of the frame at the stack's watermark, through its barrier's
   stub (masm.h, ms_emit_barrier; native-frames.md, M5): the watermark
   lowered and the barrier moved to the caller, and where the frame's own
   return word goes */
const void *jit_h_barrier(VM *vm, const Value *regs) {
    if ((size_t)(regs - vm->stack) != vm->barrier_at) vm_fatal(vm, "a return through the barrier of another frame");
    Value w = reg_barrier_pass(vm);
    return (const void *)(uintptr_t)(w - JIT_RET_BIAS);
}

/* ---- the helpers of the calls, the handlers and PRIMPUSH (M5) ---- */

/* compiled code's call into a function that has no code, through the
   table of calls (JitProgram.call_interp, M6): the frame made, its header
   and registers (the stub told the VM its base and function); the
   interpreter to run it from its first instruction */
int jit_h_enter_interp(VM *vm) {
    const Function *fn = &vm->prog.funcs[vm->func];
    vm->pc = fn->code_offset;
    vm->sp = vm->fp + fn->nlocals;
    JitProgram *jit = vm->shared->jit_program;
    CodeObject *co = &jit->codes[vm->func];
    if (jit->stress && co->entry) {
        /* --jit-stress, under which the table sends the calls of a function
           that has code here too, to be counted (jit_compile_tier) */
        if (++vm->jit_own.stress_count % jit->stress == 0) {
            vm->top_frame = NULL;   /* (what was said last is of another frame, and a stop may collect) */
            jit_stress(vm, jit, vm->func);
        } else { vm->jit_own.at = co->entry; return RUN_NATIVE; }
    }
    return RUN_INTERP;
}

/* room claimed in the stack's clean part as far past at as VM.stack_room lies
   before that part's end (vm_slack), at the address in the stack as it is
   that a room check compared with it (M6; native-frames.md, M4): so the check
   is met from here on, which a call that begins again after this
   (SLOW_GROW_RAX) comes back to. Without native code that is the frame's need
   itself, as the interpreter's ROOM claims it (ms_room_compared), so that the
   stack passes its limit at the same call compiled and interpreted
   (lifting-limits M7). Nothing claimed where a limit the
   program catches waits to be raised: the call's poll after this raises
   it, where the interpreter's poll before its room does (vm_limit_due). */
void jit_h_grow(VM *vm, const Value *at) {
    if (vm_limit_due(vm)) { vm_limit_mask(vm, 0); return; }   /* (the flag's bit set, which the poll after looks at) */
    /* (at may be below the stack's start, by less than the slack: as numbers) */
    size_t slack = vm_slack(vm);
    intptr_t k = (intptr_t)((uintptr_t)at - (uintptr_t)vm->stack) / (intptr_t)sizeof(Value) + (intptr_t)slack;
    vm_claim_stack(vm, k > 0 ? (size_t)k : 0);
    /* and as far past the frame's base, which is all that the check of a
       frame within the slack compares (ms_room): where the stack ends sooner,
       as a fiber's short one does, each call would come here. No further,
       since a fiber's stack is as large as this makes it; and far from the
       limit alone */
    if (vm->stack_clean < vm->fp + slack) vm_stack_ahead(vm, vm->fp + slack);
}

/* the handler a raise would land in, before the raise pops it: its native
   address, or NULL where it is the interpreter's */
static const void *handler_native(VM *vm) {
    return vm->hp ? vm->handlers[vm->hp - 1].native : NULL;
}
/* what the driver is to do after a raise: into the handler's native code,
   or the interpreter */
static int after_raise(VM *vm, const void *native) {
    if (native) { vm->jit_own.at = native; return RUN_NATIVE; }
    return RUN_INTERP;
}

/* PUSHHANDLER o, the handler's native code at native */
void jit_h_push_handler(VM *vm, int32_t pc, const void *native) {
    if (vm->jit_own.counts) vm->jit_own.counts[JIT_PUSHES_C]++;   /* --jit-stats */
    vm_push_handler(vm, (uint32_t)pc);
    vm->handlers[vm->hp - 1].native = native;
}
/* RAISE s: the handler's native code to go on at, or NULL for the
   interpreter; an uncaught exception ends the program in vm_raise */
const void *jit_h_raise(VM *vm, int32_t s) {
    if (vm->jit_own.counts) vm->jit_own.counts[JIT_RAISES_C]++;   /* --jit-stats */
    Value v = vm->stack[vm->fp + (size_t)s];
    const void *native = handler_native(vm);
    vm_raise(vm, v);
    return native;
}
/* A poll at which a worker among several may be stopped, and another's
   collection move every object: the code synced, and reloads for JIT_BACK.
   1 where nothing else was asked (many_loop.c, reg_poll_many) */
int jit_stops(VM *vm) {
    if (!(vm_asked(vm) & INTERRUPT_STOP)) return 0;
    world_safepoint(vm);
    return !vm_asked(vm);
}
/* what a poll found in the interrupt's flag (SLOW_INTERRUPT): JIT_LEAVE
   where the debugger wants the debug loop (runtime/debug.c) or the monitor
   asks for a turn, which the interpreter's poll takes, JIT_BACK
   where the mask holds the user's interrupt, else the interrupt raised as
   jit_h_raise raises */
const void *jit_h_interrupt(VM *vm) {
    if (jit_stops(vm)) return JIT_BACK;
    if (vm_poll_leaves(vm)) return JIT_LEAVE;
    if (!vm_interrupted(vm)) return JIT_BACK;
    const void *native = handler_native(vm);
    vm_interrupt(vm);
    return native;
}
/* the same at a call's poll (its room check's slow path, SLOW_GROW), which
   raises a limit the program catches first, as the interpreter's call
   does; a jump back's poll does not (vm.h, INTERRUPT_PENDING) */
const void *jit_h_call_interrupt(VM *vm) {
    if (jit_stops(vm)) return JIT_BACK;
    if (vm_poll_leaves(vm)) return JIT_LEAVE;
    const void *native;
    if (vm_limit_due(vm) && limit_raised(vm, &native)) return native;
    return jit_h_interrupt(vm);
}
/* PRIMPUSH p args: the result left on the stack for RESULT; 0 when done,
   else what the driver is to do -- after a raise, or where the primitive
   has made the program another (Runtime.restore), which the interpreter
   takes up at its RESULT */
#if defined(__GNUC__)
__attribute__((noinline, cold))
#endif
static int64_t jit_h_string_order_long(const Obj *a, const Obj *b) {
    uint64_t la = obj_length(a), lb = obj_length(b), n = la < lb ? la : lb;
    int c = memcmp(obj_bytes_c(a) + LEN_ESCAPE, obj_bytes_c(b) + LEN_ESCAPE, n - LEN_ESCAPE);
    if (c != 0) return c < 0 ? 0 : 2;
    if (la == lb) return 1;
    return la < lb ? 0 : 2;
}
int64_t jit_h_string_order(VM *vm, const Obj *a, const Obj *b) {
    (void)vm;
    /* by the headers' lengths: a bound below each length, so that their
       bytes up to the shorter's compare as they are; where the two are the
       escape's (value.h) their lengths and tails are read (str_cmp) */
    uint32_t n = obj_len(a) < obj_len(b) ? obj_len(a) : obj_len(b);
    int c = n ? memcmp(obj_bytes_c(a), obj_bytes_c(b), n) : 0;
    if (c != 0) return c < 0 ? 0 : 2;
    if (obj_len(a) == obj_len(b)) return obj_len(a) == LEN_ESCAPE ? jit_h_string_order_long(a, b) : 1;
    return obj_len(a) < obj_len(b) ? 0 : 2;
}
int64_t jit_h_values_equal(VM *vm, const Value *x, const Value *y) { return values_equal(vm, *x, *y); }
/* a real of tier 2 that has no immediate, boxed into its register's slot
   (masm.c, ms_emit_box_real): the allocation may collect, and the VM's
   stack pointer says what of the frame is there */
void jit_h_box_real(VM *vm, int32_t slot, uint64_t bits) {
    double d;
    memcpy(&d, &bits, sizeof d);
    size_t base = vm->fp;
    /* the box of the last write-back, where the register has not changed:
       a real that stays in its home across many safepoints is boxed once */
    Value old = vm->stack[base + (size_t)slot];
    if (val_is_ptr(old) && obj_kind(val_ptr(old)) == K_REAL && box_bits(old) == bits) return;
    Value v = mk_real(vm, d);
    vm->stack[base + (size_t)slot] = v;
}

/* the same for a number past 63 bits -- an Int64.int, a Word64.word, or
   under RUNE_INT64 an int or a word: its home holds the bits, its slot the
   box */
void jit_h_box_num(VM *vm, int32_t slot, uint64_t bits) {
    size_t base = vm->fp;
    Value old = vm->stack[base + (size_t)slot];
    if (val_is_ptr(old) && obj_kind(val_ptr(old)) == K_BOX && box_bits(old) == bits) return;
    Value v = mk_box_vm(vm, bits);
    vm->stack[base + (size_t)slot] = v;
}

/* after a switch in line (emit.c, switch_to_next), where the driver is to
   go on: the fiber waits in no compiled code, or a poll found something */
int jit_h_switched(VM *vm) {
    fiber_polls(vm);
    return RUN_INTERP;
}
#if defined(__GNUC__)
__attribute__((always_inline))
#endif
static inline int h_primpush(VM *vm, int prim, uint32_t at, int many) {
    const uint8_t *L = vm->prog.code + at;
    uint32_t n = prim_arity[prim];
    for (uint32_t i = 0; i < n; i++) {
        Value v = vm->stack[vm->fp + (size_t)read_i32(L + 4 * i)];
        vm_push(vm, v);
    }
    const void *native = handler_native(vm);
    int r = prim_called(vm, prim, many);
    if (r == 1) return after_raise(vm, native);
    if (r == PRIM_SWITCHED && vm->fiber->at) { vm->jit_own.at = vm->fiber->at; return RUN_NATIVE; }   /* the other fiber left in compiled code */
    if (r >= PRIM_NEW_WORLD) return RUN_INTERP;   /* the VM is another program's, or another fiber's: the driver's to go on with */
    return 0;
}
int jit_h_primpush(VM *vm, int prim, uint32_t at) { return h_primpush(vm, prim, at, 0); }
int jit_h_primpush_many(VM *vm, int prim, uint32_t at) { return h_primpush(vm, prim, at, 1); }
/* of a worker among several, where what gives it to another fiber says in what code that goes on */
int jit_h_primpush_goes(VM *vm, int prim, uint32_t at, const void *landing) {
    vm->landing = landing;
    vm->landing_pc = vm->pc;
    int r = h_primpush(vm, prim, at, !reg_prim_alone(prim));
    vm->landing = NULL;
    return r;
}
int jit_h_parks(VM *vm, int prim, uint32_t at, const void *landing) {
    if (!fiber_may_park(vm, vm->stack[vm->fp + (size_t)read_i32(vm->prog.code + at)])) return jit_h_primpush_goes(vm, prim, at, landing);
    int r = fiber_parks(vm, landing);
    if (!r) return 0;
    return after_raise(vm, r == PRIM_SWITCHED ? vm->fiber->at : vm->handlers[vm->hp].native);   /* (a handler's, which the raise has popped, is still there) */
}

/* Whether tier 2's code takes its arguments in registers (native-frames.md,
   M6), and where: at its first instruction's label, past the entry's
   landing, the parameters live there in their homes -- each a home of
   words, its value's word as the slot would hold it -- or in their slots
   where they have none; a parameter it never reads is passed nowhere. Not
   where a parameter's home is raw (a real's, a number's 64 bits: its
   slot holds a word or a box the caller does not make), nor where the
   function reads at its entry a register no argument gives. */
static void param_homes(Jit *j) {
    j->nparams = 0;
    const Function *fn = &j->vm->prog.funcs[j->f];
    if (j->tier != 2 || !j->landings || !j->live_in || !fn->has_meta || fn->arity > 64 || fn->arity > fn->nlocals) return;
    uint64_t live = j->live_in[0];
    for (uint32_t r = fn->arity; r < fn->nlocals && r < 64; r++) if ((live >> r) & 1) return;
    for (uint32_t i = 0; i < fn->arity; i++) {
        if (!((live >> i) & 1)) { j->param_home[i] = REG_ARG_DEAD; continue; }
        const Home *h = ms_home(&j->m, (int32_t)i);
        if (!h) { j->param_home[i] = REG_ARG_SLOT; continue; }
        if (h->kind != HOME_GPR || !ms_word_home(&j->m, (int32_t)i)) return;
        j->param_home[i] = (int8_t)h->reg;
    }
    j->nparams = fn->arity;   /* (0 where it has none: no argument to give) */
}

/* ---- the context ---- */

/* the scan of a function (below): what the analysis of tier 2 walks */
typedef struct Scan {
    uint8_t *start;     /* 1 where an instruction begins */
    uint8_t *target;    /* where a jump lands, or a call returns: how control comes there */
    uint8_t *ends;      /* 1 where the instruction ends a run */
    uint8_t *phantom;   /* 1 at a RESULT after a call: the callee's RET does it, and it is passed over (M5) */
    uint32_t *owed;     /* tier 2: the instructions before one that are counted with its run (leaves_count); NULL: every run counts its own */
} Scan;
/* from one branch before it and from nowhere else, from the landing of the
   call before it alone, or in any other way: the first is entered by no code
   but this function's, and has no landing */
enum { BY_BRANCH = 1, BY_RETURN, BY_ANY };

AsmLabel *jit_label(Jit *j, uint32_t pc) { return &j->labels[j->label_of[pc - j->from]]; }
AsmLabel *jit_landing(Jit *j, uint32_t pc) { return j->landings ? &j->landings[j->label_of[pc - j->from]] : jit_label(j, pc); }

#if JIT_TARGET
/* ---- tier 2: what is live where, and the homes (M9) ---- */

/* What is live where is runtime/register/live.c's, which the collector asks
   too: live_in[at] is the registers live at the entry of the instruction at
   from + at. */
static int liveness(Jit *j, const Scan *sc) {
    j->live_in = reg_liveness(&j->vm->prog, j->from, j->to, sc->start, NULL);
    return j->live_in != NULL;
}

/* The homes: the registers of a representation a machine register can hold
   -- an int, a word, a char, a nullary constructor in one of the target's
   general homes (asm.h: registers the emitters never use as scratch while
   a home is live), a real in one of its homes for reals -- the most used
   first, a use inside a loop counting for eight, and one that is raw in
   its home (a number of 64 bits, which a slot holds encoded or boxed) for
   four more.

   A home is not free: where its register is live across a call of a
   function it is written to its slot before and loaded again after, a
   store and a load where each use saved one or the other -- and for a
   raw home an encoding and a decoding, some fifteen instructions where a
   use saved six or seven. So a register has a home only where its uses
   outweigh the calls it is live across, twice over for a word and six
   times for a raw one (HOME_CALL, HOME_CALL_RAW, in tenths of a use;
   measured: docs/plans/performance-64bit.md), a call in a loop counting
   for eight as a use does. What leaves the function from within a loop's
   code counts once, being run once (run_leaves).

   A real's home is worth its conversions, not its uses (real_gain): the
   home holds the double and the slot the word, and only arithmetic makes
   and reads the double, where a field taken or stored, an argument, a
   result is the word. So a home saves a conversion where the double is
   made or read, and costs one where the word is. A real only passed on,
   from a tuple to a call, went through two in a home where in its slot it
   is loaded and stored: nucleic, whose transforms of twelve reals
   reworkers passes as twelve arguments, ran 14% fewer instructions with
   those in their slots (ir-and-optimization M8).

   Two registers have one home where they are never live together: each
   register is given the first home that none of those it interferes with
   has. They interfere where both are live at the entry of an instruction,
   and where one is defined by an instruction at whose entry the other is
   live (what is live at its exit and not at its entry is what it
   defines). So the register an instruction defines never has the home of
   one it reads, though that one may die there: an emitter may write the
   one before it has read the other, and the homes to load after a call
   into C in the middle of an instruction, those live at its entry and
   the one it defines, are all different (masm.c, ms_reload). */
enum { HOME_CALL = 20, HOME_CALL_RAW = 60 };
/* the instructions x86-64 runs to put the double of a register in its slot
   as a word, and to take it from there, where it is no box (masm.c,
   encode_real, decode_real) */
enum { REAL_TO_SLOT = 7, REAL_FROM_SLOT = 8 };
/* What a home would save at the instruction at pc, for each register were it
   a real's, less what it would cost, times times, added to gain: with one, a
   double made or read is a move and a word made or wanted a conversion;
   without, the double is the conversion and the word a load or a store. */
static void real_gain(const Program *p, uint32_t pc, uint32_t n, int64_t times, int64_t *gain) {
    const uint8_t *code = p->code;
    uint8_t op = code[pc];
    uint64_t uses, def;
    reg_uses_defs(p, pc, &uses, &def);
    int32_t prim = op == ROP_PRIM ? read_i32(code + pc + 1) : -1;
    int made = 2 - REAL_FROM_SLOT;   /* the word, which is in a machine's register already */
    if (op == ROP_MOVE || op == ROP_CONST) { made = 1; uses = 0; }   /* converted neither way */
    if (prim >= 0) {
        if (jit_prim_double(prim, -1)) made = REAL_TO_SLOT - 1;
        const uint8_t *L = code + pc + 1 + 4 * rop_nfixed[op];
        for (int k = 0; k < prim_arity[prim]; k++) {
            int32_t r = read_i32(L + 4 * k);
            if (r >= 0 && (uint32_t)r < n) gain[r] += times * (jit_prim_double(prim, k) ? REAL_FROM_SLOT - 1 : -REAL_TO_SLOT);
        }
        uses = 0;
    }
    for (uint32_t r = 0; r < n; r++) {
        if ((def >> r) & 1) gain[r] += times * made;
        if ((uses >> r) & 1) gain[r] -= times * REAL_TO_SLOT;
    }
}
/* Whether the instructions from pc on, to the next that jumps, end by
   leaving the function -- a return, a tail call, a raise: they are run once,
   whatever loop their place in the code is in. *past: the pc after them. */
static int run_leaves(const uint8_t *code, uint32_t pc, uint32_t to, uint32_t *past) {
    int flow = FLOW_NEXT;
    while (pc < to && (flow == FLOW_NEXT || flow == FLOW_CALL)) {
        flow = rop_flow[code[pc]];
        uint32_t l = rop_length(code + pc);
        if (flow == FLOW_SWITCH) l += 5 * (uint32_t)read_i32(code + pc + 5);
        pc += l;
    }
    *past = pc;
    return flow == FLOW_RETURN || flow == FLOW_TAILCALL || flow == FLOW_RAISE || flow == FLOW_HALT;
}
static int choose_homes(Jit *j) {
    const Program *p = &j->vm->prog;
    const Function *fn = &p->funcs[j->f];
    const uint8_t *code = p->code;
    uint32_t n = fn->nlocals;
    if (fn->has_meta && n > 64) j->jit->homes_too_large++;
    if (!fn->has_meta || n > 64) return 0;
    uint32_t *weight = calloc(n, sizeof *weight);
    uint32_t *calls = calloc(n, sizeof *calls);   /* the calls each is live across, weighted as the uses are */
    Home *homes = calloc(n, sizeof *homes);
    uint64_t *meets = calloc(n, sizeof *meets);   /* the registers each interferes with */
    int64_t *gain = calloc(n, sizeof *gain);   /* what a home would save of each, were it a real's */
    /* each loop: from its head to the last jump back to it */
    uint32_t *last = calloc(fn->nloops ? fn->nloops : 1, sizeof *last);
    if (!weight || !calls || !homes || !meets || !gain || !last) {
        free(weight); free(calls); free(homes); free(meets); free(gain); free(last);
        return 0;
    }
    for (uint32_t k = 0; k < fn->nloops; k++) last[k] = fn->loops[k];
    for (uint32_t q = j->from; q < j->to; ) {
        uint32_t l = rop_length(code + q);
        if (code[q] == ROP_JUMP)
            for (uint32_t k = 0; k < fn->nloops; k++)
                if ((uint32_t)read_i32(code + q + 1) == fn->loops[k]) last[k] = q;
        if (rop_flow[code[q]] == FLOW_SWITCH) l += 5 * (uint32_t)read_i32(code + q + 5);
        q += l;
    }
    for (uint32_t r = 0; r < fn->arity && r < n; r++) gain[r] = -REAL_FROM_SLOT;   /* a parameter's, loaded at the entry */
    int reals = memchr(fn->reps, REP_REAL, n) != NULL;
    uint32_t past = j->from;
    int leaves = 0;
    for (uint32_t pc = j->from; pc < j->to; ) {
        uint8_t op = code[pc];
        uint32_t l = rop_length(code + pc);
        int in_loop = 0;
        if (fn->nloops && pc >= past) leaves = run_leaves(code, pc, j->to, &past);
        for (uint32_t k = 0; k < fn->nloops && !leaves; k++)
            if (pc >= fn->loops[k] && pc <= last[k]) in_loop = 1;
        uint64_t uses, def;
        reg_uses_defs(p, pc, &uses, &def);
        for (uint32_t r = 0; r < n; r++)
            if (((uses | def) >> r) & 1) weight[r] += in_loop ? 8 : 1;
        if (reals) real_gain(p, pc, n, in_loop ? 8 : 1, gain);
        uint64_t in = j->live_in[pc - j->from];
        for (uint32_t r = 0; r < n; r++) {
            if ((in >> r) & 1) meets[r] |= in | def;
            if ((def >> r) & 1) meets[r] |= in;
        }
        if (rop_flow[op] == FLOW_CALL && pc + l < j->to) {
            uint64_t after = j->live_in[pc + l - j->from];   /* at the RESULT the call returns to */
            for (uint32_t r = 0; r < n; r++)
                if ((after >> r) & 1) {   /* written back, and loaded again */
                    calls[r] += in_loop ? 8 : 1;
                    gain[r] -= (in_loop ? 8 : 1) * (REAL_TO_SLOT + REAL_FROM_SLOT);
                }
        }
        if (rop_flow[op] == FLOW_SWITCH) l += 5 * (uint32_t)read_i32(code + pc + 5);
        pc += l;
    }
    free(last);
    int given = 0;
    uint64_t seen = 0;   /* the registers decided: a home, or none */
    uint8_t wants[64] = { 0 }, number[64] = { 0 };   /* the kind of home each decided register wants (HOME_SLOT: none), and its number */
    for (;;) {
        uint32_t best = UINT32_MAX;
        uint64_t best_weight = 0;
        for (uint32_t r = 0; r < n; r++) {
            if (((seen >> r) & 1) || weight[r] == 0) continue;
            int rep = fn->reps[r];
            int raw = rep == REP_INT64 || rep == REP_WORD64;   /* the 64-bit types: the 64 bits, raw (masm.c) */
            int gpr = raw || rep == REP_INT || rep == REP_WORD || rep == REP_CHAR || rep == REP_CON0
                      || rep == REP_PTR || rep == REP_CON || rep == REP_ANY;   /* a word of any kind (M7) */
            int xmm = MS_REAL_HOMES && rep == REP_REAL;   /* a real is a word in its slot until masm.h gives it a home */
            if (!gpr && !xmm) { seen |= (uint64_t)1 << r; continue; }
            if (xmm ? gain[r] <= 0 : (uint64_t)weight[r] * 10 <= (uint64_t)calls[r] * (raw ? HOME_CALL_RAW : HOME_CALL)) { seen |= (uint64_t)1 << r; continue; }
            uint64_t w = (uint64_t)weight[r] * (raw ? 4 : 1);
            if (best == UINT32_MAX || w > best_weight) { best = r; best_weight = w; }
        }
        if (best == UINT32_MAX) break;
        seen |= (uint64_t)1 << best;
        int rep = fn->reps[best];
        int kind = rep == REP_REAL ? HOME_XMM : HOME_GPR;
        int nhomes = kind == HOME_XMM ? AS_NHOMES_F : AS_NHOMES_G;
        /* The numbers of the homes of its kind that those it interferes
           with have. A register that gets none is numbered on all the
           same, past the homes there are (wants): the numbers below are
           given as they would be without it, and --jit-stats can say
           what any number of homes would hold. */
        uint64_t taken = 0;
        for (uint32_t r = 0; r < n; r++)
            if (r != best && ((meets[best] >> r) & 1) && wants[r] == kind) taken |= (uint64_t)1 << number[r];
        int k = 0;
        while (k < 63 && ((taken >> k) & 1)) k++;
        wants[best] = (uint8_t)kind;
        number[best] = (uint8_t)k;
        j->jit->homes_wanted[kind == HOME_XMM]++;
        j->jit->homes_weight[kind == HOME_XMM][k < 31 ? k : 31] += weight[best];
        if (k >= nhomes) continue;   /* none left where it is live: its slot */
        j->jit->homes_given[kind == HOME_XMM]++;
        homes[best].kind = (uint8_t)kind;
        homes[best].tag = (uint8_t)k;   /* the home's number, until every register has its own */
        given++;
    }
    for (uint32_t r = 0; r < n; r++) {
        if (homes[r].kind == HOME_SLOT) continue;
        int rep = fn->reps[r], k = homes[r].tag;
        if (homes[r].kind == HOME_XMM) { homes[r].reg = (uint8_t)as_home_f(JIT_WIN, k); homes[r].tag = T_REAL; }
        else {
            homes[r].reg = (uint8_t)as_home_g(JIT_WIN, k);
            homes[r].tag = (uint8_t)(rep == REP_INT ? T_INT : rep == REP_WORD ? T_WORD : rep == REP_CHAR ? T_CHAR
                                     : rep == REP_INT64 ? T_INT64 : rep == REP_WORD64 ? T_WORD64
                                     : rep == REP_CON0 ? T_CON0 : T_PTR);   /* T_PTR: any word, a pointer's too (masm.h) */
        }
    }
    free(weight); free(calls); free(meets); free(gain);
    if (!given) { free(homes); return 0; }
    j->homes = homes;
    return 1;
}
/* the homes live at the entry of pc loaded from their slots */
static void land(Jit *j, uint32_t pc) {
    ms_reload_homes(&j->m, pc);
}
#endif

AsmLabel *jit_fatal(Jit *j, int what, int32_t a, int32_t b, int rcx_arg) {
    Slow *s = ms_slow(&j->m, SLOW_FATAL, j->next);
    if (!s) return NULL;
    s->a = what; s->b = a; s->c = b; s->d = rcx_arg;
    return &s->here;
}
#if JIT_TARGET
/* the masm's check of the homes under --gc-verify (ms_reload, M7) */
static AsmLabel *home_fails(Masm *m, uint32_t r) { return jit_fatal((Jit *)m, FATAL_HOME_SLOT, (int32_t)r, 0, 0); }
#endif

AsmLabel *jit_alloc_slow(Jit *j, int kind, int contag, uint32_t n, int fill, int32_t d, int32_t a, int32_t b, const uint8_t *L) {
    Slow *s = ms_slow(&j->m, SLOW_ALLOC, j->next);
    if (!s) return NULL;
    s->a = kind; s->b = contag; s->n = n; s->c = fill; s->d = d; s->e = a; s->g = b; s->L = L;
    return &s->here;
}

void jit_fill(Jit *j, int kind, int fill, uint32_t n, int32_t d, int32_t a, int32_t b, const uint8_t *L) {
    Masm *m = &j->m;
    (void)kind;
    switch (fill) {
    case FILL_LIST:
        for (uint32_t i = 0; i < n; i++) ms_store_field(m, R_S0, i, read_i32(L + 4 * i));
        break;
    case FILL_ONE:
        ms_store_field(m, R_S0, 0, a);
        break;
    case FILL_CLOSURE:
        /* field 0 is the function's index, then the n - 1 it captures */
        ms_store_field_imm(m, R_S0, 0, T_INT, a);
        for (uint32_t i = 0; i + 1 < n; i++) ms_store_field(m, R_S0, i + 1, read_i32(L + 4 * i));
        break;
    case FILL_NEWEXN:
        /* field 0 is the constant a, the name */
        as_ld64(&m->a, R_S1, VMR, (int32_t)offsetof(VM, view.consts));
        ms_field_from_nth(m, R_S0, 0, R_S1, (uint32_t)a);
        break;
    case FILL_SUSP: {
        /* field 0 is that of the closure in a, its function: a suspension of
           a closure that captures nothing (prims.c, p_thunk_make), the
           closure read after the allocation, which may have moved it */
        uint32_t nfields = m->nfields;
        ms_load_bits(m, R_S1, a);
        m->nfields = nfields;   /* the fresh object in rax is still the one being filled */
        ms_field_from_field(m, R_S0, 0, R_S1, 0);
        break;
    }
    case FILL_MKEXN: {
        /* the constructor in a, which must be one, and the payload in b: the
           test after the allocation, as the interpreter's */
        AsmLabel *bad = jit_fatal(j, FATAL_MKEXN, 0, 0, 0);
        uint32_t nfields = m->nfields;
        ms_load_obj_tested(m, R_S1, a, K_EXNCON, bad);
        m->nfields = nfields;   /* the fresh object in rax is still the one being filled */
        ms_store_field(m, R_S0, 0, a);
        ms_store_field(m, R_S0, 1, b);
        break;
    }
    }
    ms_set_reg(m, d, T_PTR, R_S0);
}

void jit_unsupported(Jit *j) { j->unsupported = 1; }

/* the slow paths, after the function's code; a copy of the record, since
   a fill may add a slow path of its own and move the array */
/* an instruction begun: the masm told its pc and the register it defines */
static void begin(Jit *j, uint32_t pc) {
    uint64_t uses;
    ms_begin(&j->m, pc);
    reg_uses_defs(&j->vm->prog, pc, &uses, &j->m.cur_def);
}
/* The interrupt's flag set at a poll (jit_h_interrupt): back where the
   code goes on while the mask holds the user's interrupt; the instruction
   left to the debug loop, the VM exact at its start and its run's
   instructions from it uncounted, where the debugger wants that; else the
   interrupt raised from the instruction, the VM exact, as RAISE raises it,
   and on in the handler's code where it has some, else in the
   interpreter. A jump back polls so (SLOW_INTERRUPT), and a call at its
   room check's slow path (M6), with jit_h_call_interrupt, which raises a
   limit the program catches too (lifting-limits M7). */
static void emit_poll(Masm *m, const Slow *s, uint32_t uncounted, MsHelper helper) {
    ms_sync(m, s->pc, 0);
    ms_call(m, helper);
    AsmLabel other, leave, hand;
    as_label_init(&other); as_label_init(&leave); as_label_init(&hand);
    as_cmp_ri(&m->a, R_S0, (int32_t)(intptr_t)JIT_BACK);
    as_jcc(&m->a, CC_NE, &other);
    ms_reload(m);
    as_jmp(&m->a, (AsmLabel *)&s->back);
    as_bind(&m->a, &other);
    as_cmp_ri(&m->a, R_S0, (int32_t)(intptr_t)JIT_LEAVE);
    as_jcc(&m->a, CC_E, &leave);
    ms_reload_frame(m);   /* raised: the frame is the handler's */
    as_test_rr(&m->a, R_S0, R_S0);
    as_jcc(&m->a, CC_E, &hand);
    as_ld64(&m->a, COUNTR, VMR, (int32_t)offsetof(VM, instructions));   /* the count the sync gave (D9 B) */
    as_jmp_r(&m->a, R_S0);
    as_bind(&m->a, &hand);
    ms_handback(m, RUN_INTERP);
    as_bind(&m->a, &leave);
    as_st32i(&m->a, VMR, (int32_t)offsetof(VM, pc), (int32_t)s->cur);
    as_lea(&m->a, R_S1, COUNTR, -1, 1, -(int32_t)uncounted);
    as_st64(&m->a, VMR, (int32_t)offsetof(VM, instructions), R_S1);
    ms_handback(m, RUN_STAY);
}
static void emit_slow(Masm *m, Slow *sp) {
    Jit *j = (Jit *)m;   /* the Masm is the first member */
    Slow s = *sp;
    begin(j, s.cur);
    if (s.kind == SLOW_BOXREAL || s.kind == SLOW_BOXNUM) {
        ms_emit_box(m, sp);
    } else if (s.kind == SLOW_FATAL) {
        /* An error a typed program cannot make, in ten bytes: the number
           of its record in rax, and on to the stub of the region, which
           tells jit_h_fatal_at. Its message and trace read the pc, which
           the record has, and the frames, which are exact: nothing is
           written back. (Each wrote every live home back and called
           C itself: a fifth of the compiler's code compiled, measured in
           docs/plans/performance-64bit.md.) rcx, a value the message may
           want, is where the check left it. */
        uint32_t k = fatal_record(j->jit, j->f, s.pc, s.a, s.b, s.c, s.d);
        if (k == UINT32_MAX) { m->a.failed = 1; return; }
        as_mov_ri(&m->a, R_S0, k);
        as_jmp_to(&m->a, j->jit->fatal_at);
    } else if (s.kind == SLOW_ALLOC) {
        ms_alloc_undo(m, s.a, s.n);   /* the bump the fast path made (M8) */
        ms_sync(m, s.pc, 0);
        as_mov_ri(&m->a, ms_arg(m, 1), s.a);
        as_mov_ri(&m->a, ms_arg(m, 2), s.b);
        as_mov_ri(&m->a, ms_arg(m, 3), (int64_t)s.n);
        ms_call(m, (MsHelper)jit_h_alloc);
        ms_reload(m);
        m->nfields = s.n;   /* the helper made an object of s.n fields, in rax */
        uint32_t saved_next = j->next;
        j->next = s.pc;
        jit_fill(j, s.a, s.c, s.n, s.d, s.e, s.g, s.L);
        j->next = saved_next;
        as_jmp(&m->a, &s.back);
    } else if (s.kind == SLOW_GROW || s.kind == SLOW_GROW_RAX) {
        /* room for n values above the frame's base (in rax: then the
           instruction over again, since the call clobbered what it had
           found), claimed in the stack's clean part (VM.stack_clean, M6),
           and the code's view of the stack taken again; then the poll of
           the call, which the clean part is too (vm.h): the interrupt's
           flag looked at */
        int32_t at = (int32_t)offsetof(VM, jit_gspill) + 8 * (R_S6 & 31);   /* no home's: kept there across the sync, which writes the homes back, by C where one is a number to box */
        if (s.kind == SLOW_GROW_RAX) as_st64(&m->a, VMR, at, R_S0);
        ms_sync(m, s.pc, 0);
        if (s.kind == SLOW_GROW_RAX) as_ld64(&m->a, ms_arg(m, 1), VMR, at);
        else ms_room_compared(m, ms_arg(m, 1), s.n);
        ms_call(m, (MsHelper)jit_h_grow);
        ms_reload(m);
        as_cmp32_mi(&m->a, VMR, (int32_t)offsetof(VM, interrupt), 0);
        as_jcc(&m->a, CC_E, &s.back);
        emit_poll(m, &s, (uint32_t)s.d, (MsHelper)jit_h_call_interrupt);
    } else if (s.kind == SLOW_TAKEN) {
        /* the way taken of a branch counted (--jit-profile), then on to
           its target */
        as_mov_ri(&m->a, R_S6, (int64_t)(intptr_t)((const char *)s.L + offsetof(Site, n0)));
        as_add_mi(&m->a, R_S6, 0, 1);
        as_jmp(&m->a, jit_label(j, (uint32_t)s.a));
    } else if (s.kind == SLOW_SETENV) {
        /* the store in C, through the barrier, while a cycle marks; then on */
        ms_sync(m, s.pc, 0);
        as_mov_ri(&m->a, ms_arg(m, 1), s.a);
        as_mov_ri(&m->a, ms_arg(m, 2), s.b);
        as_mov_ri(&m->a, ms_arg(m, 3), s.c);
        ms_call(m, (MsHelper)jit_h_setenv);
        ms_reload(m);
        as_jmp(&m->a, &s.back);
    } else if (s.kind == SLOW_THUNK) {
        /* BLACKHOLE (a = -1) or UPDATE a while a cycle marks, or an UPDATE
           that others wait for, in C; then on */
        ms_sync(m, s.pc, 0);
        if (s.a >= 0) { as_mov_ri(&m->a, ms_arg(m, 1), s.a); ms_call(m, (MsHelper)jit_h_update); }
        else ms_call(m, (MsHelper)jit_h_blackhole);
        ms_reload(m);
        as_jmp(&m->a, &s.back);
    } else if (s.kind == SLOW_SELECT) {
        /* FORCE of a selector: its field where its tuple is evaluated,
           given to register a, and back to test it, in rax: where the
           program does not rerun (s.b), by the select stub (masm.h,
           ms_emit_select), which takes the step in code and calls C only
           for a chain, keeping the homes itself, so that the code here is
           a call; else in C (jit_h_select), synced */
        if (s.b) {
            as_call_to(&m->a, m->select);
            ms_set_bits(m, s.a, R_S0);
            as_jmp(&m->a, &s.back);
        } else {
            ms_sync(m, s.pc, 0);
            as_mov_ri(&m->a, ms_arg(m, 1), s.a);
            ms_call(m, (MsHelper)jit_h_select);
            ms_reload(m);
            ms_set_bits(m, s.a, R_S0);
            as_jmp(&m->a, &s.back);
        }
    } else if (s.kind == SLOW_OWNED) {
        /* BLACKHOLE (a = -1) or UPDATE a where a fiber was spawned, the
           suspension in rax: in C, by the slow path s.b, where a cycle
           marks too, and for UPDATE where someone waits */
        Slow *t = m->slow[s.b];
        AsmLabel *c = &t->here;
        as_cmp32_mi(&m->a, VMR, (int32_t)offsetof(VM, view.thunks), THUNKS_OWNED);
        as_jcc(&m->a, CC_NE, c);
        if (s.a < 0) { ms_own_thunk(m, R_S0, R_S1, R_S2); as_jmp(&m->a, &t->back); }
        else { ms_if_waited(m, R_S0, R_S1, c); as_jmp(&m->a, &s.back); }
    } else if (s.kind == SLOW_OLD) {
        /* BLACKHOLE (a = -1) or UPDATE a among several workers, the suspension
           in rax and the value's word in register c, where it is not of
           the nursery: what it captured logged, and back for the rest; or the
           update with its barrier. By the slow path s.b, in C, where more is asked than that
           (ms_need_owned_thunks), or the log has no room. */
        Slow *t = m->slow[s.b];
        ms_need_owned_thunks(m, &t->here);
        if (s.a < 0) ms_log_captures(m, R_S0, &t->here);
        else {
            ms_settles(m, R_S0, &t->here);
            ms_set_field_reg(m, R_S0, 0, s.c, s.d);
            ms_set_kind(m, R_S0, K_IND, R_S1);
        }
        as_jmp(&m->a, &s.back);
    } else if (s.kind == SLOW_ENTER) {
        /* ENTER of what is no unevaluated suspension, or of a selector
           (emit.c, suspension_to_enter), which goes on; anything else is
           the interpreter's, from the instruction's start */
        AsmLabel leave; as_label_init(&leave);
        ms_jump_if_immediate(m, s.a, &leave);
        ms_if_free_selector(m, s.a, R_S3, &s.back);
        as_bind(&m->a, &leave);
        ms_exit(m, s.cur, s.ahead + 1, RUN_STAY);
    } else if (s.kind == SLOW_CLAIM) {
        /* ENTER's claim (emit.c, call_object) of a selector, which goes on,
           or of a suspension that another worker has had since this one found
           it free: the interpreter's, from the instruction's start */
        ms_claim_selector(m, s.a, R_S3, &s.back);
        ms_exit(m, s.cur, s.ahead + 1, RUN_STAY);
    } else if (s.kind == SLOW_SLICE) {
        /* the fiber's slice is over (runtime/fiber.h, fiber_turn): the
           instruction the interpreter's from its start, whose poll finds it
           so too */
        ms_exit(m, s.cur, s.ahead + 1, RUN_STAY);
    } else if (s.kind == SLOW_APPLY) {
        /* D15 C: the call from its start in C (jit_h_apply), and on in the
           interpreter, at the callee or at the RESULT */
        ms_sync(m, (uint32_t)s.a, 0);
        ms_call(m, (MsHelper)jit_h_apply);
        /* no reload: the VM may be in the callee's frame, whose slots are
           not this function's homes, and the code is left */
        ms_handback_rax(m);
    } else if (s.kind == SLOW_INTERRUPT) {
        emit_poll(m, &s, s.n, (MsHelper)jit_h_interrupt);
    } else if (s.kind == SLOW_DEOPT) {
        /* --deopt-stress: the Nth boundary reached: the count begun again,
           the exit counted, and out to the interpreter at s.pc, s.n
           instructions of the run left */
        as_st64i(&m->a, VMR, (int32_t)offsetof(VM, jit_own.deopt_count), 0);
        as_add_mi(&m->a, VMR, (int32_t)offsetof(VM, jit_own.deopts), 1);
        ms_exit(m, s.pc, s.n, RUN_INTERP);
    } else if (s.kind == SLOW_PRIM) {
        /* a primitive done in line, in a case that is the helper's (M7):
           back where the code went on, or, after a raise, the VM handed
           back with what the driver is to do */
        ms_sync(m, s.pc, 0);
        as_mov_ri(&m->a, ms_arg(m, 1), s.a);
        as_mov_ri(&m->a, ms_arg(m, 2), s.b);
        as_mov_ri(&m->a, ms_arg(m, 3), (int64_t)((const uint8_t *)s.L - j->vm->prog.code));
        ms_call(m, m->shares ? (MsHelper)jit_h_prim_many : (MsHelper)jit_h_prim);
        as_test_rr(&m->a, R_S0, R_S0);
        AsmLabel hand; as_label_init(&hand);
        as_jcc(&m->a, CC_NE, &hand);
        ms_reload(m);   /* (a raise has left the frame) */
        /* a comparison's bool back into the flags, as the fast path leaves
           it, for the branch fused onto it (s.c) */
        if (s.c) ms_test_false(m, s.b);
        as_jmp(&m->a, &s.back);
        as_bind(&m->a, &hand);
        ms_handback_rax(m);
    }
}

/* ---- the scan ---- */

/* the instructions tier 1 compiles: every one, since M5 */
static int supported(uint8_t op) { (void)op; return 1; }

/* a label for each of n targets, and the 0th (Jit.labels) */
static AsmLabel *labels_new(uint32_t n) {
    AsmLabel *l = malloc(((size_t)n + 1) * sizeof *l);
    if (l) for (uint32_t k = 0; k <= n; k++) as_label_init(&l[k]);
    return l;
}
static void reached(Jit *j, Scan *sc, uint32_t pc, uint8_t how) {
    uint8_t *t = &sc->target[pc - j->from];
    *t = *t ? BY_ANY : how;
}
/* the code of a function: each instruction's start, whether it begins a
   run (is a target, or follows an instruction that ends one) and how long
   its run is; 0 where an instruction is not supported, or no compiler's
   code goes where this does. A SWITCH's table
   of JUMPs is data, never run, and not instructions here. */
static int scan(Jit *j, Scan *sc) {
    const uint8_t *code = j->vm->prog.code;
    uint32_t len = j->to - j->from;
    sc->start = calloc(len + 1, 1); sc->target = calloc(len + 1, 1); sc->ends = calloc(len + 1, 1);
    sc->phantom = calloc(len + 1, 1);
    if (!sc->start || !sc->target || !sc->ends || !sc->phantom) return 0;
    sc->target[0] = BY_ANY;
    uint32_t pc = j->from;
    int falls = 0;   /* the instruction before goes on to this one */
    while (pc < j->to) {
        uint8_t op = code[pc];
        if (!supported(op)) return 0;
        if (falls && sc->target[pc - j->from]) sc->target[pc - j->from] = BY_ANY;
        falls = (rop_flow[op] == FLOW_NEXT || rop_flow[op] == FLOW_BRANCH) && !sc->phantom[pc - j->from];
        sc->start[pc - j->from] = 1;
        uint32_t l = rop_length(code + pc);
        /* a run ends where control goes elsewhere, not where it may (a
           raise): a sync in its middle tells the VM the count less the
           rest of the run (Masm.ahead; performance M6, D9 B) */
        if (rop_flow[op] != FLOW_NEXT) sc->ends[pc - j->from] = 1;
        if ((op == ROP_CALL || op == ROP_CALLK || op == ROP_ENTER || op == ROP_CALLN) && pc + l < j->to && code[pc + l] == ROP_RESULT) {
            sc->phantom[pc + l - j->from] = 1;
            if (pc + l + 5 < j->to) reached(j, sc, pc + l + 5, BY_RETURN);
        }
        /* the RESULT after a PRIMPUSH: where an image resumes (M6) */
        if (op == ROP_PRIMPUSH && pc + l < j->to && code[pc + l] == ROP_RESULT) reached(j, sc, pc + l, BY_ANY);
        /* the sites of the profile (M8) */
        if (op == ROP_CALL || op == ROP_ENTER || op == ROP_TAILCALL || op == ROP_CALLN || op == ROP_TAILCALLN || op == ROP_JUMPIF || op == ROP_JUMPIFNOT
            || (op == ROP_JUMP && (uint32_t)read_i32(code + pc + 1) <= pc)) j->sites_cap++;
        for (int k = 0; k < rop_nfixed[op]; k++)
            if (rop_kinds[op][k] == RK_LABEL || rop_kinds[op][k] == RK_HANDLER_LABEL) {
                uint32_t to = (uint32_t)read_i32(code + pc + 1 + 4 * k);
                reached(j, sc, to, rop_flow[op] == FLOW_BRANCH && to > pc ? BY_BRANCH : BY_ANY);
            }
        if (rop_flow[op] == FLOW_SWITCH) {
            uint32_t n = (uint32_t)read_i32(code + pc + 5);
            uint32_t table = pc + l;
            for (uint32_t k = 0; k < n; k++) reached(j, sc, (uint32_t)read_i32(code + table + 5 * k + 1), BY_ANY);
            reached(j, sc, table + 5 * n, BY_ANY);
            pc = table + 5 * n;
            continue;
        }
        pc += l;
    }
    uint32_t n = 0;
    for (uint32_t i = 0; i <= len; i++) if (sc->target[i]) {
        if (sc->phantom[i]) return 0;   /* a jump to a RESULT that is passed over, for which there is no code */
        n++;
    }
    j->label_of = calloc((size_t)len + 1, sizeof *j->label_of);
    j->targets = malloc(((size_t)n + 1) * sizeof *j->targets);
    j->labels = labels_new(n);
    if (!j->label_of || !j->targets || !j->labels) return 0;
    for (uint32_t i = 0; i <= len; i++) if (sc->target[i]) { j->targets[++j->ntargets] = i; j->label_of[i] = j->ntargets; }
    return 1;
}

/* ---- the compiler ---- */

#if JIT_TARGET
/* The registers known to hold a constant after the instruction at I, of
   op (tier 2, functors-units M1; Jit.known): none after one that may not
   go on to the next, a call or a branch; else the register it defines
   forgotten, and remembered with its constant where it is an INT's, a
   CONST's of a number -- an immediate, or a box of 64 bits, which no
   collection changes -- or a MOVE's of a known register. An instruction
   writes no register but the one it defines (rop_dest), and the walk is
   emptied where control arrives from elsewhere (emit_function), so what
   it knows holds on every path. Up to eight are known, the oldest
   forgotten first: forgetting is always safe. */
static void known_after(Jit *j, const uint8_t *I, uint8_t op) {
    if (op >= ROP__COUNT || rop_flow[op] != FLOW_NEXT) { j->nknown = 0; return; }
    int k = rop_dest[op];
    if (k < 0) return;
    int32_t d = read_i32(I + 1 + 4 * k);
    int have = 0, imm = 1;
    uint64_t w = 0;
    if (op == ROP_INT) { have = 1; w = (uint64_t)mk_int(read_i32(I + 5)); }
    else if (op == ROP_CONST) {
        uint32_t b = (uint32_t)read_i32(I + 5);
        if (b < j->vm->prog.nconsts) {
            Value v = j->vm->prog.consts[b];
            if (val_is_imm(v)) { have = 1; w = (uint64_t)v; }
            else if (val_is_num64(v)) { have = 1; imm = 0; w = box_bits(v); }
        }
    } else if (op == ROP_MOVE) {
        int32_t s = read_i32(I + 5);
        for (int i = 0; i < j->nknown; i++)
            if (j->known[i].reg == s) { have = 1; imm = j->known[i].imm; w = j->known[i].word; }
    }
    for (int i = 0; i < j->nknown; i++)
        if (j->known[i].reg == d) { j->known[i] = j->known[--j->nknown]; break; }
    if (!have) return;
    if (j->nknown == (int)(sizeof j->known / sizeof j->known[0])) {
        memmove(&j->known[0], &j->known[1], (size_t)(j->nknown - 1) * sizeof j->known[0]);
        j->nknown--;
    }
    j->known[j->nknown].reg = d;
    j->known[j->nknown].imm = imm;
    j->known[j->nknown].word = w;
    j->nknown++;
}
/* the instructions that poll: the calls, ENTER and a JUMP back (POLL and
   POLL_BACK in the bodies of src/isa/regs.sml) */
static int polls(uint8_t op, const uint8_t *I, uint32_t pc) {
    return rop_flow[op] == FLOW_CALL || rop_flow[op] == FLOW_TAILCALL || (op == ROP_JUMP && (uint32_t)read_i32(I + 1) <= pc);
}
/* The k instructions of a run that a branch at pc ends, counted where the
   branch leads and not here, if both places are reached from it alone: one
   addition for two, each place's with its own run's. Until then the VM's
   count is COUNTR and what is owed, which Masm.ahead says, below zero, to a
   sync or an exit between. What polls ends its run and is no branch, so that
   COUNTR is exact at every poll. */
static int leaves_count(Jit *j, Scan *sc, uint32_t pc, uint32_t k) {
    const uint8_t *I = j->vm->prog.code + pc;
    if (!sc->owed || rop_flow[*I] != FLOW_BRANCH) return 0;
    uint32_t next = pc + rop_length(I) - j->from;
    if (sc->target[next]) return 0;
    for (int i = 0; i < rop_nfixed[*I]; i++)
        if (rop_kinds[*I][i] == RK_LABEL && sc->target[(uint32_t)read_i32(I + 1 + 4 * i) - j->from] != BY_BRANCH) return 0;
    for (int i = 0; i < rop_nfixed[*I]; i++)
        if (rop_kinds[*I][i] == RK_LABEL) sc->owed[(uint32_t)read_i32(I + 1 + 4 * i) - j->from] = k;
    sc->owed[next] = k;
    return 1;
}
static int emit_function(Jit *j, Scan *sc) {
    const uint8_t *code = j->vm->prog.code;
    int sliced = j->vm->shared->slice != 0;
    Masm *m = &j->m;
    uint32_t pc = j->from;
    int in_run = 0;
    uint32_t owed = 0;       /* what the run leaves to where its branch leads, itself and what was left to it, or 0 */
    uint32_t run_left = 0;   /* the instructions of the run after this one, for an exit (M11) */
    while (pc < j->to && !j->unsupported && !m->a.failed) {
        uint32_t at = pc - j->from;
        if (!sc->start[at]) { pc++; continue; }
        if (sc->phantom[at]) { pc += rop_length(code + pc); in_run = 0; j->nknown = 0; continue; }
        if (sc->target[at]) {
            as_bind(&m->a, jit_label(j, pc));
            in_run = 0;
            j->nknown = 0;
            if (sc->target[at] != BY_RETURN) m->slots = 0;
        }
        ms_mark_pc(m, pc);
        if (!in_run) {
            /* the run's length: to the next end, or the next target */
            uint32_t k = 0, q = pc, end = pc;
            while (q < j->to) {
                uint32_t qa = q - j->from;
                if (sc->start[qa]) {
                    if (q != pc && (sc->target[qa] || sc->phantom[qa])) break;
                    k++;
                    end = q;
                    if (sc->ends[qa]) break;
                }
                q++;
            }
            run_left = k;
            if (sc->owed) k += sc->owed[at];
            owed = leaves_count(j, sc, end, k) ? k : 0;
            if (!owed) ms_count(m, k);
            in_run = 1;
        }
        if (run_left) run_left--;
        uint8_t op = code[pc];
        uint32_t l = rop_length(code + pc);
        j->next = pc + l;
        begin(j, pc);
        /* the flags of a comparison hold to the next instruction, unless
           control can arrive there from elsewhere (M7) */
        j->flags_prev = sc->target[at] ? -1 : j->flags_for;
        j->cc_prev = j->cc_for;
        j->flags_for = -1;
        j->cc_for = -1;
        /* a poll (D11), as the interpreter's POLL: at a jump back, before
           it does anything, a test of the user's interrupt, which a slow
           path raises (SLOW_INTERRUPT); no branch here takes the flags of
           a comparison. A call polls at its room check (M6: the stack's
           clean part, which an interrupt makes 0; emit.c, room) */
        m->ahead = run_left - owed;   /* the run after this instruction, counted already (D9 B) */
        /* the end of the fiber's slice (runevm --slice=N), before the
           instruction does anything: here and not at a call's room check,
           which one of a closure of another arity does not come to. The
           count is what the interpreter's is at its poll, since what polls
           ends its run */
        if (sliced && polls(op, code + pc, pc)) {
            Slow *s = ms_slow(m, SLOW_SLICE, j->next);
            if (s) {
                ms_role(m, MR_POLL);
                as_cmp_rm(&m->a, COUNTR, VMR, (int32_t)offsetof(VM, slice_end));
                as_jcc(&m->a, CC_AE, &s->here);
                ms_role(m, MR_BODY);
            }
        }
        if (op == ROP_JUMP && (uint32_t)read_i32(code + pc + 1) <= pc) {
            Slow *s = ms_slow(m, SLOW_INTERRUPT, j->next);
            if (s) {
                s->n = run_left + 1;   /* this instruction and the rest of its run, for a leave */
                ms_role(m, MR_POLL);
                as_cmp32_mi(&m->a, VMR, (int32_t)offsetof(VM, interrupt), 0);
                as_jcc(&m->a, CC_NE, &s->here);
                as_bind(&m->a, &s->back);
                ms_role(m, MR_BODY);
            }
        }
        switch (op) {
#include "register/jit_cases.h"
        default: j->unsupported = 1;
        }
        if (j->tier == 2) known_after(j, code + pc, op);
        m->slots &= ~m->cur_def;
        if (sc->ends[at]) in_run = 0;
        /* --deopt-stress=N (M11): after an instruction whose effects are
           complete and whose successor is the next (not a branch, a call,
           a return, a raise, nor a PRIMPUSH, whose RESULT is the
           interpreter's to take from the stack), and not between a
           comparison and the branch fused onto it (the flags), the
           Nth boundary leaves for the interpreter */
        if (j->jit->deopt_stress && !j->unsupported && rop_flow[op] == FLOW_NEXT && op != ROP_PRIMPUSH && j->flags_for < 0) {
            Slow *s = ms_slow(m, SLOW_DEOPT, j->next);
            if (s) {
                s->n = m->ahead;
                as_add_mi(&m->a, VMR, (int32_t)offsetof(VM, jit_own.deopt_count), 1);
                as_cmp_mi(&m->a, VMR, (int32_t)offsetof(VM, jit_own.deopt_count), (int32_t)j->jit->deopt_stress);
                as_jcc(&m->a, CC_AE, &s->here);
            }
        }
        if (rop_flow[op] == FLOW_SWITCH) {
            uint32_t n = (uint32_t)read_i32(code + pc + 5);
            pc += l + 5 * n;
        } else pc += l;
    }
    return !j->unsupported && !m->a.failed;
}
#endif

/* The helpers compiled code calls besides the primitives: each has a
   trampoline (jit_region_init). One that is not here is called the long
   way (ms_call). */
static const MsHelper helpers[] = {
    (MsHelper)jit_h_prim, (MsHelper)jit_h_alloc, (MsHelper)jit_h_return, (MsHelper)jit_h_grow, (MsHelper)jit_h_switched,
    (MsHelper)jit_h_push_handler, (MsHelper)jit_h_raise, (MsHelper)jit_h_string_order, (MsHelper)jit_h_values_equal,
    (MsHelper)jit_h_box_real, (MsHelper)jit_h_box_num, (MsHelper)jit_h_primpush, (MsHelper)jit_h_called, (MsHelper)jit_h_enter_interp,
    (MsHelper)jit_h_selected, (MsHelper)jit_h_prim_many, (MsHelper)jit_h_primpush_many, (MsHelper)jit_h_primpush_goes, (MsHelper)jit_h_parks, (MsHelper)jit_h_prim_call,
    (MsHelper)jit_h_interrupt, (MsHelper)jit_h_call_interrupt, (MsHelper)jit_h_apply, (MsHelper)jit_h_setenv, (MsHelper)jit_h_blackhole,
    (MsHelper)jit_h_update, (MsHelper)jit_h_select
};
/* The region: the stubs that enter and leave compiled code, the stub of
   its fatal errors, and a trampoline for every call into C it makes
   (as_trampoline), all at its start, where a function anywhere in its
   64 MB reaches them by a direct jump or call; then the functions. */
int jit_region_init(VM *vm, JitProgram *jit) {
#if JIT_TARGET
    if (jit->code_mem) return 1;
    if (jit->full) return 0;   /* refused before */
    size_t cap = (size_t)64 << 20;
    /* a native executable's own, in its bss, where its native code and
       the JIT's reach each other (LinkedProgram); else the system's */
    const LinkedProgram *lp = vm->shared->linked;
    uint8_t *own = lp && lp->region_size >= cap && (uintptr_t)LINKED_AT(lp, region) % sys_code_page() == 0
                 ? (uint8_t *)(uintptr_t)LINKED_AT(lp, region) : NULL;
    if (!jit_region_map(vm, jit, cap, own)) { jit->full = 1; return 0; }
    uint8_t *mem = jit->code_mem;
    Asm a; as_init(&a);
    size_t enter_at = 0;
    ms_emit_enter(&a, JIT_WIN);
    size_t leave_at = a.n;
    AsmLabel leave; as_label_init(&leave);
    as_bind(&a, &leave);
    ms_emit_leave(&a, JIT_WIN);
    size_t fatal_at = a.n;
    ms_emit_fatal(&a, JIT_WIN, (MsHelper)jit_h_fatal_at);
    as_ret_align(&a);   /* a return word (native-frames.md, M4) */
    size_t ret_at = a.n;
    ms_emit_ret_tramp(&a, JIT_WIN, (MsHelper)jit_h_return, &leave);
    size_t call_interp_at = a.n;
    ms_emit_call_interp(&a, JIT_WIN, (MsHelper)jit_h_enter_interp, &leave, JIT_CALLS_RET(vm));
    as_ret_align(&a);   /* a return word too (native-frames.md, M5) */
    size_t barrier_at = a.n;
    ms_emit_barrier(&a, JIT_WIN, (MsHelper)jit_h_barrier);
    size_t select_at = a.n;
    ms_emit_select(&a, JIT_WIN, (MsHelper)jit_h_selected);
    /* every primitive's C, the helpers, and the C library's functions
       that primitives on reals are (jit_libm_of) */
    uint32_t nhelpers = (uint32_t)(sizeof helpers / sizeof helpers[0]), n = 2 * PRIM__COUNT + nhelpers, size = 16;
    while (size < 2 * n) size *= 2;
    uint64_t *from = calloc(size, sizeof *from);
    const void **to = calloc(size, sizeof *to);
    if (!from || !to) a.failed = 1;
    for (uint32_t k = 0; k < n && !a.failed; k++) {
        MsHelper h = k < PRIM__COUNT ? (MsHelper)prim_table[k]
                   : k < 2 * PRIM__COUNT ? jit_libm_of((int32_t)(k - PRIM__COUNT))
                   : helpers[k - 2 * PRIM__COUNT];
        uint64_t at;
        memcpy(&at, &h, sizeof at);
        if (!at) continue;   /* (0 marks a free entry) */
        uint32_t i = ms_tramp_slot(at, size - 1);
        while (from[i] && from[i] != at) i = (i + 1) & (size - 1);
        if (from[i]) continue;   /* one function for two primitives */
        from[i] = at;
        to[i] = mem + as_trampoline(&a, JIT_WIN, at);
    }
    /* nothing names the region until the stubs are there to run */
    if (a.failed || a.n > cap || !jit_code_write(vm, jit, 0, a.buf, a.n)) {
        as_free(&a); free(from); free(to);
        jit_region_free(jit);
        jit->region = JIT_REGION_NONE;
        jit->full = 1;
        return 0;
    }
    jit->code_used = (a.n + 15) & ~(size_t)15;
    jit->enter_at = mem + enter_at;
    jit->leave_at = mem + leave_at;
    jit->fatal_at = mem + fatal_at;
    /* compiled code's RET goes where a frame's return word says, which for
       a frame not pushed by compiled code -- every one there is so far --
       is here (M6; native-frames.md, M4) */
    jit->ret_tramp = mem + ret_at;
    /* and the stack's watermark is kept by the barrier from here on (M5) */
    jit->barrier = mem + barrier_at;
    jit->select = mem + select_at;
    jit_stubs_everywhere(vm, jit);
    /* and a call to a function with no code goes here (M6) */
    jit->call_interp = mem + call_interp_at;
    for (uint32_t i = 0; jit->calls && i < jit->nfuncs; i++)
        if (!jit->calls[i].entry) jit->calls[i].entry = jit->call_interp;
    jit->tramp_from = from;
    jit->tramp_to = to;
    jit->tramp_mask = size - 1;
    as_free(&a);
    return 1;
#else
    (void)vm; (void)jit;
    return 0;
#endif
}

int jit_compile(VM *vm, JitProgram *jit, uint32_t f) { return jit_compile_tier(vm, jit, f, 1); }

int jit_compile_tier(VM *vm, JitProgram *jit, uint32_t f, int tier) {
#if JIT_TARGET
    if (!jit->code_mem && !jit_region_init(vm, jit)) return 0;
    Program *p = &vm->prog;
    Function *fn = &p->funcs[f];
    Jit j;
    memset(&j, 0, sizeof j);
    ms_init(&j.m, fn->nlocals, fn->maxstack, JIT_WIN, jit->leave_at);
    j.m.func = f;
    j.m.shares = jit->shares;
    j.m.alloc_reg = 1;   /* the allocation pointer in a register (native-frames.md, M8) */
    j.m.verify = vm->shared->gc_verify || vm->gc_stress;   /* the homes checked against their slots (ms_reload, M7) */
    j.m.home_fails = home_fails;
    MsMarks marks = { NULL, 0, 0 };
    if (vm->shared->jit.dump) j.m.marks = &marks;   /* the roles of the code, for --jit-dump (performance M1) */
#ifdef RUNE_JIT_CONV
    j.m.conv_code = vm->prog.code;
    j.m.conv_prim_op = ROP_PRIM;
#endif
    j.m.box_num = (MsHelper)jit_h_box_num;   /* at either tier: a result past 63 bits on its way to a slot */
    j.m.select = jit->select;
    j.vm = vm; j.jit = jit; j.f = f;
    j.flags_for = j.flags_prev = -1;
    j.cc_for = j.cc_prev = -1;
    j.tier = tier;
    j.callret = JIT_CALLS_RET(vm);
    as_label_init(&j.call_entry);
    as_label_init(&j.reg_call_entry);
    /* where the code will be placed: a known call jumps to its callee's
       code by a rel32 from there */
    j.m.a.base = (uintptr_t)(jit->code_mem + jit->code_used);
    j.m.placed = 1;
    j.m.tramp_from = jit->tramp_from;
    j.m.tramp_to = jit->tramp_to;
    j.m.tramp_mask = jit->tramp_mask;
    j.from = fn->code_offset; j.to = fn->code_end;
    uint32_t len = j.to - j.from;
    Scan sc = { NULL, NULL, NULL, NULL, NULL };
    int ok = scan(&j, &sc);
    j.target = sc.target;
    if (ok && vm->shared->jit.profile && j.sites_cap) {
        j.sites = calloc(j.sites_cap, sizeof(Site));
        if (!j.sites) ok = 0;
    }
    /* the entry: no unit into the registers (M6). A caller claims the
       callee's frame in the stack's clean part (VM.stack_clean), whose
       slots hold unit or values written since the last collection, roots
       as they are; one without an arity in the section has its callers
       fill for it (M10) */
    as_label_init(&j.entry);
    /* Under --jit-returns=call (native-frames.md, M7) the code begins with
       a call's entry: the parameters' homes loaded from their slots, then
       -- where a call with its arguments in registers comes in (M6) -- the
       return address stored as the frame's return word, and on at the
       first instruction; the driver's entry, which has no return address
       to store, loads the homes after the code and jumps there. */
    as_bind(&j.m.a, j.callret ? &j.call_entry : &j.entry);
    /* tier 2: the representations trusted for the shapes of values (M10),
       and the homes, where the function has registers a machine register
       can hold */
    if (ok && tier == 2) {
        if (!fn->has_meta) j.tier = 1;
        else j.m.reps = fn->reps;
        if (fn->has_meta && liveness(&j, &sc) && choose_homes(&j)) {
            sc.owed = calloc((size_t)len + 1, sizeof *sc.owed);
            if (sc.owed) j.landings = labels_new(j.ntargets);
            if (!j.landings) ok = 0;
            else {
                j.m.homes = j.homes;
                for (uint32_t i = 0; i < len; i++)
                    if (sc.start[i] && p->code[j.from + i] == ROP_PUSHHANDLER) j.m.has_handlers = 1;
                j.m.box_real = (MsHelper)jit_h_box_real;
                j.m.live = j.live_in;
                j.m.from = j.from;
                /* the entry: the parameters' homes loaded */
                if (!j.callret) as_bind(&j.m.a, jit_landing(&j, j.from));
                ms_role(&j.m, MR_LAND);
                land(&j, j.from);
                ms_role(&j.m, MR_BODY);
                /* the register entry (M6): the first instruction's label, past
                   the loads (under --jit-returns=call, past the store of the
                   return address after them) */
                param_homes(&j);
            }
        } else { free(j.live_in); j.live_in = NULL; }
    }
    if (j.callret) {
        as_bind(&j.m.a, &j.reg_call_entry);
        ms_role(&j.m, MR_FRAME);
        as_pop_ret(&j.m.a, BASER, -(int32_t)sizeof(Value));
        ms_role(&j.m, MR_BODY);
        if (!j.landings) as_bind(&j.m.a, &j.entry);   /* nothing to load: the driver's entry is here */
    }
    /* at both tiers: what is live at each instruction, for a collection
       that comes while the frame runs (VM.top_live, M6) */
    uint64_t *sync_live = j.live_in;
    if (ok && !sync_live) sync_live = reg_liveness(&j.vm->prog, j.from, j.to, sc.start, NULL);
    j.m.sync_live = sync_live;
    j.m.from = j.from;
    ok = ok && emit_function(&j, &sc);
    if (ok) {
        ms_emit_slow_paths(&j.m, emit_slow);
        ok = !j.m.a.failed;
    }
    /* tier 2: the landings of the other targets, after the code: the
       homes live there loaded, then on to the instruction */
    j.m.ahead = 0;
    if (ok && j.landings) {
        for (uint32_t k = 2; k <= j.ntargets; k++)   /* (the first is the entry) */
            if (sc.target[j.targets[k]] > BY_BRANCH && j.labels[k].at >= 0) {
                uint32_t pc = j.from + j.targets[k];
                as_bind(&j.m.a, &j.landings[k]);
                ms_begin(&j.m, pc);
                ms_role(&j.m, MR_LAND);
                ms_mark_pc(&j.m, pc);
                land(&j, pc);
                as_jmp(&j.m.a, &j.labels[k]);
            }
        ok = !j.m.a.failed;
    }
    /* under --jit-returns=call, the driver's entry where there are homes
       to load (M7): the entry's landing, which jit_osr gives for the first
       instruction too */
    if (ok && j.callret && j.landings) {
        as_bind(&j.m.a, &j.entry);
        as_bind(&j.m.a, jit_landing(&j, j.from));
        ms_begin(&j.m, j.from);
        ms_role(&j.m, MR_LAND);
        ms_mark_pc(&j.m, j.from);
        land(&j, j.from);
        as_jmp(&j.m.a, jit_label(&j, j.from));
        ok = !j.m.a.failed;
    }
    if (ok) {
        /* a jump to nowhere, or a handler there */
        for (uint32_t k = 0; k <= j.ntargets && ok; k++) if (as_dangling(&j.labels[k]) || (j.landings && as_dangling(&j.landings[k]))) ok = 0;
    }
    if (ok) {
        size_t size = (j.m.a.n + 15) & ~(size_t)15;
        if (jit->code_used + size > jit->code_top) ok = 0;
        else {
            uint8_t *at = jit->code_mem + jit->code_used;
            if (!jit_code_write(vm, jit, jit->code_used, j.m.a.buf, j.m.a.n)) ok = 0;
            else {
                jit->code_used += size;
                /* the table of pc to address: every target bound (M6), at
                   tier 2 those that have a landing */
                uint8_t least = j.landings ? BY_RETURN : BY_BRANCH;
                uint32_t nosr = 0;
                for (uint32_t k = 1; k <= j.ntargets; k++) if (sc.target[j.targets[k]] >= least && j.labels[k].at >= 0) nosr++;
                CodeObject *co = &jit->codes[f];
                free(co->osr_pcs); free(co->osr_offs);
                co->osr_pcs = malloc((nosr ? nosr : 1) * sizeof *co->osr_pcs);
                co->osr_offs = malloc((nosr ? nosr : 1) * sizeof *co->osr_offs);
                co->nosr = 0;
                /* tier 2 is entered at its landings, which load the homes */
                if (co->osr_pcs && co->osr_offs)
                    for (uint32_t k = 1; k <= j.ntargets; k++)
                        if (sc.target[j.targets[k]] >= least && j.labels[k].at >= 0) {
                            co->osr_pcs[co->nosr] = j.from + j.targets[k];
                            co->osr_offs[co->nosr] = (uint32_t)(j.landings ? &j.landings[k] : &j.labels[k])->at;
                            co->nosr++;
                        }
                free(co->sites);
                co->sites = j.sites; co->nsites = j.nsites;
                j.sites = NULL;
                /* its arguments in registers (M6) */
                free(co->param_home);
                co->param_home = NULL;
                co->nparams = 0;
                co->reg_entry = -1;
                const AsmLabel *first = jit_label(&j, j.from);
                if (j.nparams && first->at >= 0 && (co->param_home = malloc(j.nparams))) {
                    memcpy(co->param_home, j.param_home, j.nparams);
                    co->nparams = j.nparams;
                    co->reg_entry = (int32_t)first->at;
                    co->reg_call = j.callret ? (int32_t)j.reg_call_entry.at : co->reg_entry;
                }
                jit_code_placed(vm, jit, f, at, j.m.a.n, j.nlands, j.land_offs, j.land_pcs);
                j.land_offs = j.land_pcs = NULL;
                co->tier = (uint32_t)j.tier;
                co->size = (uint32_t)j.m.a.n;
                co->code = at;
                JIT_SHOWS(co->entry, at + j.entry.at);   /* published last */
                if (!jit->stress) JIT_SHOWS(jit->calls[f].entry, at);   /* where calls go (M6): the code's start, a call's entry under --jit-returns=call (M7); under --jit-stress by the driver, which counts them (jit_h_enter_interp) */
                jit->compiled++;
                if (j.tier == 2) jit->compiled_opt++;
                if (j.m.marks) jit_dump_function(&j, at);
            }
        }
    }
    free(j.label_of); free(j.targets); free(j.labels); free(j.landings);
    if (sync_live != j.live_in) free(sync_live);
    free(j.live_in); free(j.homes);
    free(j.sites);
    free(j.land_offs); free(j.land_pcs);
    free(sc.start); free(sc.target); free(sc.ends); free(sc.phantom); free(sc.owed);
    free(marks.at);
    ms_free(&j.m);
    return ok;
#else
    (void)vm; (void)jit; (void)f; (void)tier;
    return 0;
#endif
}

/* What is live where in a function of the register bytecode: one analysis,
   for tier 2's homes (jit/compile.c writes back what is live at a safepoint)
   and for the collector's roots (runtime/heap.c: a register that is dead
   where its frame waits for a call is no root). It reads the code and the
   instruction set's tables and nothing else, so every VM of the register
   bytecode has it, with or without a JIT. Registers past the 64th are not
   in an answer: who asks takes them for live. */
#include "live.h"
#include "regvm.h"

#include <stdio.h>
#include <stdlib.h>

/* The registers an instruction reads and the one it writes, as the tables
   say; a primitive's arguments as many as its arity. */
void reg_uses_defs(const Program *p, uint32_t pc, uint64_t *uses, uint64_t *def) {
    const uint8_t *code = p->code;
    uint8_t op = code[pc];
    *uses = 0; *def = 0;
    int dest = rop_dest[op];
    for (int k = 0; k < rop_nfixed[op]; k++)
        if (rop_kinds[op][k] == RK_REGISTER) {
            int32_t r = read_i32(code + pc + 1 + 4 * k);
            if (r >= 0 && r < 64) { if (k == dest) *def |= (uint64_t)1 << r; else *uses |= (uint64_t)1 << r; }
        }
    if (rop_list_at[op] >= 0) {
        uint32_t n;
        if (rop_list_prim[op]) {
            int prim = read_i32(code + pc + 1 + 4 * rop_list_at[op]);
            n = prim >= 0 && prim < PRIM__COUNT ? prim_arity[prim] : 0;
        } else n = (uint32_t)read_i32(code + pc + 1 + 4 * rop_list_at[op]);
        const uint8_t *L = code + pc + 1 + 4 * rop_nfixed[op];
        for (uint32_t i = 0; i < n; i++) {
            int32_t r = read_i32(L + 4 * i);
            if (r >= 0 && r < 64) *uses |= (uint64_t)1 << r;
        }
    }
}


static uint32_t length_at(const uint8_t *code, uint32_t pc) {
    uint32_t l = rop_length(code + pc);   /* before the table of a SWITCH is passed over */
    if (rop_flow[code[pc]] == FLOW_SWITCH) l += 5 * (uint32_t)read_i32(code + pc + 5);
    return l;
}

/* The innermost handler of the function's own that is installed at the
   entry of each instruction, IN_AT and the offset from FROM of its
   PUSHHANDLER: where a raise there lands, in the instruction or in what it
   calls. IN_NONE where none of them is, and a raise leaves the function;
   IN_ANY where the ways to the instruction have not the same one, which
   the compiler's code never has (RegVerify), or none leads there. By a
   walk forwards to a fixed point: PUSHHANDLER installs one over what was
   installed, which is what is left at the handler's own label and after
   its POPHANDLER. One word an instruction, at its offset, the caller's to
   free; NULL where there is no memory. */
enum { IN_UNSEEN, IN_NONE, IN_ANY, IN_AT };
static int inner_meet(uint32_t *at, uint32_t s) {
    if (*at == s || *at == IN_ANY) return 0;
    *at = *at == IN_UNSEEN ? s : (uint32_t)IN_ANY;
    return 1;
}
static uint32_t *inner_handlers(const Program *p, uint32_t from, uint32_t to, const uint32_t *starts, uint32_t nstarts) {
    const uint8_t *code = p->code;
    uint32_t *inner = calloc((size_t)(to - from) + 1, sizeof *inner);
    if (!inner) return NULL;
    inner[0] = IN_NONE;
    int changed = 1;
    while (changed) {
        changed = 0;
        for (uint32_t k = 0; k < nstarts; k++) {
            uint32_t at = starts[k], pc = from + at, s = inner[at], after = s;
            if (s == IN_UNSEEN) continue;
            uint8_t op = code[pc];
            int flow = rop_flow[op];
            if (rop_handlers[op] == 1) after = IN_AT + at;
            else if (rop_handlers[op] == 2) after = s >= IN_AT ? inner[s - IN_AT] : (uint32_t)IN_ANY;
            for (int q = 0; q < rop_nfixed[op]; q++)
                if (rop_kinds[op][q] == RK_LABEL || rop_kinds[op][q] == RK_HANDLER_LABEL) {
                    int32_t t = read_i32(code + pc + 1 + 4 * q);
                    if (t >= (int32_t)from && (uint32_t)t < to)
                        changed |= inner_meet(&inner[(uint32_t)t - from], rop_kinds[op][q] == RK_LABEL ? after : s);
                }
            if (flow == FLOW_SWITCH) {
                uint32_t l = rop_length(code + pc), n = (uint32_t)read_i32(code + pc + 5);
                for (uint32_t e = 0; e < n; e++) {
                    int32_t t = read_i32(code + pc + l + 5 * e + 1);
                    if (t >= (int32_t)from && (uint32_t)t < to) changed |= inner_meet(&inner[(uint32_t)t - from], after);
                }
            }
            if (flow == FLOW_NEXT || flow == FLOW_BRANCH || flow == FLOW_CALL || flow == FLOW_SWITCH) {
                uint32_t nx = pc + length_at(code, pc);   /* past the table of a SWITCH */
                if (nx < to) changed |= inner_meet(&inner[nx - from], after);
            }
        }
    }
    for (uint32_t k = 0; k < nstarts; k++) if (inner[starts[k]] == IN_UNSEEN) inner[starts[k]] = IN_ANY;
    return inner;
}

/* what the handler of the PUSHHANDLER at from + at needs at its entry, as
   far as LIVE has it */
static uint64_t handler_needs(const uint8_t *code, uint32_t from, uint32_t to, const uint64_t *live, uint32_t at) {
    int32_t h = read_i32(code + from + at + 1);
    return h >= (int32_t)from && (uint32_t)h < to ? live[(uint32_t)h - from] : 0;
}

/* live_in[at]: the registers live at the entry of the instruction at
   from + at, by the usual backward walk to a fixed point; one word more
   than the code has bytes, the caller's to free, NULL where there is no
   memory. START says where an instruction begins (a byte each, as tier 2's
   scan has it), or is NULL and the code is walked. An instruction that may
   raise has among its successors the handler a raise there lands in, the
   innermost installed (inner_handlers), and no other of the function's: a
   function that what it calls is inlined into has many, one after another,
   and what an earlier one needed keeps nothing alive once it is popped.
   RAISED, where it is not NULL, has a word for each of live_in's and gets
   what the handler of a raise at each instruction needs at its entry: of a
   frame that waits for a call, what is live beside what the return needs. */
uint64_t *reg_liveness(const Program *p, uint32_t from, uint32_t to, const uint8_t *start, uint64_t *raised) {
    const uint8_t *code = p->code;
    uint32_t len = to - from;
    uint64_t *live = calloc((size_t)len + 1, sizeof *live);
    uint32_t *starts = malloc(((size_t)len + 1) * sizeof *starts);
    if (!live || !starts) { free(live); free(starts); return NULL; }
    uint32_t nstarts = 0;
    if (start) { for (uint32_t at = 0; at < len; at++) if (start[at]) starts[nstarts++] = at; }
    else for (uint32_t pc = from; pc < to; pc += length_at(code, pc)) starts[nstarts++] = pc - from;
    /* a function that installs no handler has no raise that stays in it */
    uint32_t *inner = NULL;
    int handlers = 0;
    for (uint32_t k = 0; k < nstarts && !handlers; k++) handlers = rop_handlers[code[from + starts[k]]] == 1;
    if (handlers && !(inner = inner_handlers(p, from, to, starts, nstarts))) { free(live); free(starts); return NULL; }
    int changed = 1;
    while (changed) {
        changed = 0;
        /* what any handler needs, for where it is not known which (IN_ANY) */
        uint64_t any = 0;
        for (uint32_t k = 0; k < nstarts && inner; k++)
            if (rop_handlers[code[from + starts[k]]] == 1) any |= handler_needs(code, from, to, live, starts[k]);
        /* backwards over the instructions */
        for (uint32_t k = nstarts; k-- > 0; ) {
            uint32_t at = starts[k], pc = from + at;
            uint8_t op = code[pc];
            uint32_t l = rop_length(code + pc);
            uint64_t out = 0;
            int flow = rop_flow[op];
            /* the successors */
            if (flow == FLOW_NEXT || flow == FLOW_BRANCH || flow == FLOW_CALL) {
                uint32_t nx = pc + l;
                if (rop_flow[op] == FLOW_SWITCH) nx += 5 * (uint32_t)read_i32(code + pc + 5);
                if (nx < to) out |= live[nx - from];
            }
            for (int q = 0; q < rop_nfixed[op]; q++)
                if (rop_kinds[op][q] == RK_LABEL || rop_kinds[op][q] == RK_HANDLER_LABEL) {
                    int32_t t = read_i32(code + pc + 1 + 4 * q);
                    if (t >= (int32_t)from && (uint32_t)t < to) out |= live[(uint32_t)t - from];
                }
            if (flow == FLOW_SWITCH) {
                uint32_t n = (uint32_t)read_i32(code + pc + 5);
                for (uint32_t e = 0; e < n; e++) {
                    int32_t t = read_i32(code + pc + l + 5 * e + 1);
                    if (t >= (int32_t)from && (uint32_t)t < to) out |= live[(uint32_t)t - from];
                }
                uint32_t past = pc + l + 5 * n;
                if (past < to) out |= live[past - from];
            }
            uint64_t uses, def;
            reg_uses_defs(p, pc, &uses, &def);
            uint64_t in = uses | (out & ~def);
            /* a raise, in the instruction or in what it calls, happens
               before the instruction defines anything: what its handler
               needs is live at its entry -- at a jump back too, where the
               user's interrupt is raised (POLL) */
            if (inner && (rop_raises[op] || flow == FLOW_CALL || flow == FLOW_TAILCALL
                          || (op == ROP_JUMP && (uint32_t)read_i32(code + pc + 1) < pc + l))) {
                uint64_t needs = inner[at] == IN_ANY ? any
                                 : inner[at] == IN_NONE ? 0 : handler_needs(code, from, to, live, inner[at] - IN_AT);
                in |= needs;
                if (raised) raised[at] = needs;
            }
            if (in != live[at]) { live[at] = in; changed = 1; }
        }
    }
    free(starts); free(inner);
    return live;
}

/* The slot of a function's table of return points (Function.live_pc,
   live_at) for RET_PC: from a hash of it, the next until the slot holds it
   or is empty (LIVE_EMPTY). A table has a power of two of slots, at least
   twice its points, so the walk is short; it is 1.3 to 1.6 times faster
   than a binary search over them (docs/plans/garbage-collector-v2.md, D9,
   H8), at every waiting frame a collection asks about. */
#define LIVE_EMPTY UINT32_MAX
static uint32_t live_slot(const uint32_t *pcs, uint32_t mask, uint32_t ret_pc) {
    uint32_t h = ret_pc * 2654435761u;
    uint32_t i = (h ^ h >> 16) & mask;
    while (pcs[i] != ret_pc && pcs[i] != LIVE_EMPTY) i = (i + 1) & mask;
    return i;
}

/* The registers of FUNC that are live while a frame of it waits for the
   call that returns to RET_PC: what is live at the instruction the call
   returns to, and what the innermost handler of the function's installed
   at the call needs, since the callee may raise into it. The function's
   return points and their answers are made the first time one of its
   frames is asked about (Function.live_pc, live_at, a table by RET_PC's
   hash) and go with the program. Every register where the answer is not
   known: a pc that is no return point of the function, no memory. */
uint64_t reg_frame_live(VM *vm, uint32_t func, uint32_t ret_pc) {
    Program *p = &vm->prog;
    if (func >= p->nfuncs) return ~(uint64_t)0;
    Function *fn = &p->funcs[func];
    if (!fn->live_made) {
        fn->live_made = 1;
        uint32_t from = fn->code_offset, to = fn->code_end, n = 0;
        for (uint32_t pc = from; pc < to; pc += length_at(p->code, pc))
            if (rop_flow[p->code[pc]] == FLOW_CALL) n++;
        uint64_t *raised = n ? calloc((size_t)(to - from) + 1, sizeof *raised) : NULL;
        uint64_t *live = raised ? reg_liveness(p, from, to, NULL, raised) : NULL;
        uint32_t size = 2;
        while (size < 2 * n) size *= 2;
        uint32_t *pcs = n ? malloc(size * sizeof *pcs) : NULL;
        uint64_t *at = n ? malloc(size * sizeof *at) : NULL;
        if (live && pcs && at) {
            for (uint32_t i = 0; i < size; i++) pcs[i] = LIVE_EMPTY;
            for (uint32_t pc = from; pc < to; ) {
                uint32_t nx = pc + length_at(p->code, pc);
                if (rop_flow[p->code[pc]] == FLOW_CALL && nx < to) {
                    uint32_t i = live_slot(pcs, size - 1, nx);
                    pcs[i] = nx;
                    at[i] = live[nx - from] | raised[pc - from];
                }
                pc = nx;
            }
            fn->nlive = size; fn->live_pc = pcs; fn->live_at = at;
        } else { free(pcs); free(at); }
        free(live); free(raised);
    }
    if (!fn->nlive) return ~(uint64_t)0;
    uint32_t i = live_slot(fn->live_pc, fn->nlive - 1, ret_pc);
    return fn->live_pc[i] == ret_pc ? fn->live_at[i] : ~(uint64_t)0;
}

/* the table of a function whose code was made elsewhere (lib/native's,
   jit/aot.c): its return points and what is live at each, made now, so
   that the collector never works one out from the bytecode */
void reg_frame_live_set(VM *vm, uint32_t func, uint32_t n, const uint32_t *pcs, const uint64_t *masks) {
    Function *fn = &vm->prog.funcs[func];
    free(fn->live_pc); free(fn->live_at);
    uint32_t size = 2;
    while (size < 2 * n) size *= 2;
    uint32_t *t = malloc(size * sizeof *t);
    uint64_t *at = malloc(size * sizeof *at);
    if (!t || !at) { fprintf(stderr, "runevm: out of memory (live)\n"); exit(2); }
    for (uint32_t i = 0; i < size; i++) t[i] = LIVE_EMPTY;
    for (uint32_t k = 0; k < n; k++) {
        uint32_t i = live_slot(t, size - 1, pcs[k]);
        t[i] = pcs[k];
        at[i] = masks[k];
    }
    fn->live_made = 1;
    fn->nlive = size; fn->live_pc = t; fn->live_at = at;
}

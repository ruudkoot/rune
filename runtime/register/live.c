/* What is live where in a function of the register bytecode: one analysis,
   for tier 2's homes (jit/compile.c writes back what is live at a safepoint)
   and for the collector's roots (runtime/heap.c: a register that is dead
   where its frame waits for a call is no root). It reads the code and the
   instruction set's tables and nothing else, so every VM of the register
   bytecode has it, with or without a JIT. An answer is a word, of the
   first 64 registers: tier 2, which gives a function of more no homes,
   takes the others for live, and for the collector there is another
   analysis for those (far_liveness). */
#include "live.h"
#include "regvm.h"
#include "fiber.h"
#include "sys/sys.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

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
            uint64_t out = 0, on = 0;
            int flow = rop_flow[op];
            /* the successors; a branch that writes a register (FORCE) does
               so on the way to its label alone, so what the next
               instruction needs is live before it as it is */
            if (flow == FLOW_NEXT || flow == FLOW_BRANCH || flow == FLOW_CALL) {
                uint32_t nx = pc + l;
                if (nx < to) *(flow == FLOW_BRANCH ? &on : &out) |= live[nx - from];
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
            uint64_t in = uses | on | (out & ~def);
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

/* whether a frame waits after the instruction at pc: a call, or a
   primitive that gives the worker to another fiber (runtime/fiber.h) */
static inline int waits_after(const uint8_t *code, uint32_t pc) {
    return rop_flow[code[pc]] == FLOW_CALL || (code[pc] == ROP_PRIMPUSH && prim_switches(read_i32(code + pc + 1)));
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

/* ---- the registers from the 65th on ----
   Few functions have more than 64, but the top level of a program may have
   a thousand; so not the walk above once more for each 64, but one over
   blocks, whose sets are of as many words as it takes, and then one back
   through each block, which gives what is live at each call. */

/* the words of a function's sets past the first, 64 registers to each */
static uint32_t live_words(const Function *fn) {
    uint32_t n = vm_compiled_slots(fn);
    return n > 64 ? (n - 1) / 64 : 0;
}

/* Function.live_more: the sets that differ, WORDS words each, from the
   second word on, and after them which is each table slot's; the first word
   says where in the block those are. */
static uint64_t *more_block(uint32_t nlive, uint32_t words, uint32_t nsets, const uint64_t *sets) {
    size_t n = (size_t)nsets * words;
    uint64_t *more = calloc(1 + n + (nlive + 1) / 2, sizeof *more);
    if (!more) return NULL;
    more[0] = 1 + n;
    if (sets && n) memcpy(more + 1, sets, n * sizeof *sets);
    return more;
}
static uint32_t *more_rows(uint64_t *more) { return (uint32_t *)(void *)(more + more[0]); }

typedef struct FarSets { uint64_t *sets; uint32_t n, cap, words; uint32_t *hash, mask; } FarSets;
/* the number of a set among those that differ, or UINT32_MAX with no memory */
static uint32_t far_number(FarSets *s, const uint64_t *set) {
    uint64_t h = 0;
    for (uint32_t w = 0; w < s->words; w++) h = (h ^ set[w]) * 0x9E3779B97F4A7C15u;
    uint32_t i = (uint32_t)(h >> 32) & s->mask;
    for (; s->hash[i]; i = (i + 1) & s->mask)
        if (!memcmp(s->sets + (size_t)(s->hash[i] - 1) * s->words, set, s->words * sizeof *set)) return s->hash[i] - 1;
    if (s->n == s->cap) {
        uint32_t cap = s->cap ? 2 * s->cap : 16;
        uint64_t *grown = realloc(s->sets, (size_t)cap * s->words * sizeof *grown);
        if (!grown) return UINT32_MAX;
        s->sets = grown; s->cap = cap;
    }
    memcpy(s->sets + (size_t)s->n * s->words, set, s->words * sizeof *set);
    s->hash[i] = ++s->n;
    return s->n - 1;
}

/* the bit of register r in the sets, where it is one of theirs */
static inline void far_add(uint64_t *set, uint32_t r, uint32_t words) {
    if (r - 64 < 64 * words) set[(r - 64) >> 6] |= (uint64_t)1 << (r & 63);
}
/* and out of them the one the instruction at pc writes */
static void far_written(const uint8_t *code, uint32_t pc, uint64_t *set, uint64_t *defs, uint32_t words) {
    uint8_t op = code[pc];
    int dest = rop_dest[op];
    if (dest < 0 || dest >= rop_nfixed[op] || rop_kinds[op][dest] != RK_REGISTER) return;
    uint32_t r = (uint32_t)read_i32(code + pc + 1 + 4 * dest);
    if (r - 64 < 64 * words) set[(r - 64) >> 6] &= ~((uint64_t)1 << (r & 63));
    if (defs) far_add(defs, r, words);
}
/* SET, what is live after the instruction at pc, made what is before it but
   for a raise. What a branch writes it writes on the way to its label
   alone, and SET has that way's without it already (AROUND). */
static void far_before(const Program *p, uint32_t pc, uint64_t *set, uint64_t *defs, uint32_t words) {
    const uint8_t *code = p->code;
    uint8_t op = code[pc];
    int dest = rop_dest[op];
    if (rop_flow[op] != FLOW_BRANCH) far_written(code, pc, set, defs, words);
    for (int k = 0; k < rop_nfixed[op]; k++)
        if (k != dest && rop_kinds[op][k] == RK_REGISTER) far_add(set, (uint32_t)read_i32(code + pc + 1 + 4 * k), words);
    if (rop_list_at[op] >= 0) {
        uint32_t n = (uint32_t)read_i32(code + pc + 1 + 4 * rop_list_at[op]);
        if (rop_list_prim[op]) n = n < PRIM__COUNT ? (uint32_t)prim_arity[n] : 0;
        const uint8_t *L = code + pc + 1 + 4 * rop_nfixed[op];
        for (uint32_t i = 0; i < n; i++) far_add(set, (uint32_t)read_i32(L + 4 * i), words);
    }
}
static int may_raise(const uint8_t *code, uint32_t pc) {
    uint8_t op = code[pc];
    int flow = rop_flow[op];
    return rop_raises[op] || flow == FLOW_CALL || flow == FLOW_TAILCALL
           || (op == ROP_JUMP && (uint32_t)read_i32(code + pc + 1) < pc + rop_length(code + pc));
}

/* A block: its instructions, from FIRST to before END in STARTS, one
   innermost handler for all of them. Of its four sets: what it reads before
   it writes, what it writes, what it writes before the first instruction
   that may raise, and what is live at its entry. */
typedef struct FarBlock { uint32_t first, end, inner; int raises; } FarBlock;
enum { FAR_USE, FAR_DEF, FAR_RAISED, FAR_IN, FAR_SETS };

static uint64_t *far_liveness(const Program *p, const Function *fn, const uint32_t *pcs, uint32_t nlive) {
    const uint8_t *code = p->code;
    uint32_t from = fn->code_offset, to = fn->code_end, len = to - from, words = live_words(fn), nstarts = 0, nb = 0;
    uint32_t *starts = malloc(((size_t)len + 1) * sizeof *starts), *inner = NULL;
    uint32_t *block_of = calloc((size_t)len + 1, sizeof *block_of);   /* by the offset of a block's first instruction, its number and 1 */
    FarBlock *blocks = NULL;
    uint64_t *sets = NULL, *now = calloc((size_t)words * 2, sizeof *now), *more = NULL;
    uint32_t *numbers = calloc(nlive, sizeof *numbers);
    FarSets differ = {NULL, 0, 0, words, NULL, 0};
    if (!starts || !block_of || !now || !numbers) goto done;
    for (uint32_t pc = from; pc < to; pc += length_at(code, pc)) starts[nstarts++] = pc - from;
    if (!(inner = inner_handlers(p, from, to, starts, nstarts))) goto done;
#define BEGINS(t_) do { int32_t t = (t_); if (t >= (int32_t)from && (uint32_t)t < to) block_of[(uint32_t)t - from] = 1; } while (0)
    block_of[0] = 1;
    for (uint32_t k = 0; k < nstarts; k++) {
        uint32_t pc = from + starts[k];
        uint8_t op = code[pc];
        int flow = rop_flow[op];
        for (int q = 0; q < rop_nfixed[op]; q++)
            if (rop_kinds[op][q] == RK_LABEL || rop_kinds[op][q] == RK_HANDLER_LABEL) BEGINS(read_i32(code + pc + 1 + 4 * q));
        if (flow == FLOW_SWITCH) {
            uint32_t l = rop_length(code + pc), n = (uint32_t)read_i32(code + pc + 5);
            for (uint32_t e = 0; e < n; e++) BEGINS(read_i32(code + pc + l + 5 * e + 1));
        }
        if (k + 1 < nstarts && ((flow != FLOW_NEXT && flow != FLOW_CALL) || rop_handlers[op])) block_of[starts[k + 1]] = 1;
    }
#undef BEGINS
    for (uint32_t k = 0; k < nstarts; k++) nb += block_of[starts[k]];
    blocks = calloc(nb, sizeof *blocks);
    sets = calloc((size_t)nb * words * FAR_SETS, sizeof *sets);
    differ.mask = 63;
    while (differ.mask < 2 * nlive) differ.mask = 2 * differ.mask + 1;
    differ.hash = calloc((size_t)differ.mask + 1, sizeof *differ.hash);
    if (!blocks || !sets || !differ.hash) goto done;
#define SET(b_, s_) (sets + ((size_t)(b_) * FAR_SETS + (s_)) * words)
    for (uint32_t k = 0, b = 0; k < nstarts; k++)
        if (block_of[starts[k]]) {
            block_of[starts[k]] = ++b;
            blocks[b - 1].first = k; blocks[b - 1].inner = inner[starts[k]];
            if (b > 1) blocks[b - 2].end = k;
        }
    blocks[nb - 1].end = nstarts;
    for (uint32_t b = 0; b < nb; b++)
        for (uint32_t k = blocks[b].end; k-- > blocks[b].first; ) {
            uint32_t pc = from + starts[k];
            if (may_raise(code, pc)) {
                blocks[b].raises = 1;
                far_before(p, pc, SET(b, FAR_USE), SET(b, FAR_DEF), words);
                memset(SET(b, FAR_RAISED), 0, words * sizeof *sets);
            } else {
                far_before(p, pc, SET(b, FAR_USE), SET(b, FAR_DEF), words);
                far_before(p, pc, now, SET(b, FAR_RAISED), words);   /* (now: nobody's) */
            }
        }
    /* what is live after a block, and what the handler of a raise in it
       needs (all where it is not known which that is), a set each in now */
#define LIVE_AT(t_) do { int32_t t = (t_); if (t >= (int32_t)from && (uint32_t)t < to) { \
        const uint64_t *s = SET(block_of[(uint32_t)t - from] - 1, FAR_IN); for (uint32_t w = 0; w < words; w++) now[w] |= s[w]; } } while (0)
#define AROUND(b_) do { \
        uint32_t pc = from + starts[blocks[b_].end - 1], at_ = blocks[b_].inner; \
        uint8_t op = code[pc]; int flow = rop_flow[op]; \
        memset(now, 0, 2 * (size_t)words * sizeof *now); \
        for (int q = 0; q < rop_nfixed[op]; q++) \
            if (rop_kinds[op][q] == RK_LABEL || rop_kinds[op][q] == RK_HANDLER_LABEL) LIVE_AT(read_i32(code + pc + 1 + 4 * q)); \
        if (flow == FLOW_SWITCH) { \
            uint32_t l = rop_length(code + pc), n = (uint32_t)read_i32(code + pc + 5); \
            for (uint32_t e = 0; e < n; e++) LIVE_AT(read_i32(code + pc + l + 5 * e + 1)); \
        } \
        if (flow == FLOW_BRANCH) far_written(code, pc, now, NULL, words); \
        if (flow == FLOW_NEXT || flow == FLOW_BRANCH || flow == FLOW_CALL || flow == FLOW_SWITCH) LIVE_AT((int32_t)(pc + length_at(code, pc))); \
        if (at_ == IN_ANY) memset(now + words, 0xFF, words * sizeof *now); \
        else if (at_ >= IN_AT) { \
            int32_t h = read_i32(code + from + (at_ - IN_AT) + 1); \
            if (h >= (int32_t)from && (uint32_t)h < to) memcpy(now + words, SET(block_of[(uint32_t)h - from] - 1, FAR_IN), words * sizeof *now); \
        } } while (0)
    for (int changed = 1; changed; ) {
        changed = 0;
        for (uint32_t b = nb; b-- > 0; ) {
            AROUND(b);
            const uint64_t *use = SET(b, FAR_USE), *def = SET(b, FAR_DEF), *before = SET(b, FAR_RAISED);
            uint64_t *in = SET(b, FAR_IN);
            for (uint32_t w = 0; w < words; w++) {
                uint64_t x = use[w] | (now[w] & ~def[w]) | (blocks[b].raises ? now[words + w] & ~before[w] : 0);
                if (x != in[w]) { in[w] = x; changed = 1; }
            }
        }
    }
    for (uint32_t b = 0; b < nb; b++) {
        AROUND(b);
        for (uint32_t k = blocks[b].end; k-- > blocks[b].first; ) {
            uint32_t pc = from + starts[k], nx = pc + length_at(code, pc);
            int raises = may_raise(code, pc);
            if (waits_after(code, pc) && nx < to) {
                /* what the return needs, and beside it what a raise does */
                for (uint32_t w = 0; w < words; w++) now[w] |= now[words + w];
                uint32_t i = far_number(&differ, now);
                if (i == UINT32_MAX) goto done;
                numbers[live_slot(pcs, nlive - 1, nx)] = i;
            }
            far_before(p, pc, now, NULL, words);
            if (raises) for (uint32_t w = 0; w < words; w++) now[w] |= now[words + w];
        }
    }
#undef AROUND
#undef LIVE_AT
#undef SET
    if ((more = more_block(nlive, words, differ.n, differ.sets))) memcpy(more_rows(more), numbers, nlive * sizeof *numbers);
done:
    free(starts); free(inner); free(block_of); free(blocks); free(sets); free(now); free(numbers); free(differ.sets); free(differ.hash);
    return more;
}

/* The function's return points and what is live at each (reg_frame_live),
   made the first time one of its frames is asked about; apart from what
   looks in the table, which a collection does for every frame that waits.
   Several may ask at once -- the collectors of one minor collection, each of
   them walking a stack (gc/minor_many.c): the first makes it, and the others
   wait, since it does nothing else meanwhile, takes no lock but malloc's and
   comes to its end in any case: where there is no memory it says that the
   table is made as well, and it is an empty one, by which every register is
   live. Whoever finds it made finds all of it. */
enum { LIVE_NOT, LIVE_MADE, LIVE_BEGUN };   /* Function.live_made */
#if defined(__GNUC__)
#define LIVE_LOOK(fn) __atomic_load_n(&(fn)->live_made, __ATOMIC_ACQUIRE)
#define LIVE_TELL(fn, v) __atomic_store_n(&(fn)->live_made, (v), __ATOMIC_RELEASE)
static int live_claim(Function *fn) {
    int was = LIVE_NOT;
    return __atomic_compare_exchange_n(&fn->live_made, &was, LIVE_BEGUN, 0, __ATOMIC_ACQUIRE, __ATOMIC_ACQUIRE);
}
#else
#define LIVE_LOOK(fn) ((fn)->live_made)
#define LIVE_TELL(fn, v) ((void)((fn)->live_made = (v)))
static int live_claim(Function *fn) { return !fn->live_made; }
#endif
#if defined(__GNUC__)
__attribute__((noinline))
#endif
static void live_make(const Program *p, Function *fn) {
    if (!live_claim(fn)) {
        while (LIVE_LOOK(fn) != LIVE_MADE) sys_thread_rests();
        return;
    }
    uint32_t from = fn->code_offset, to = fn->code_end, n = 0;
    for (uint32_t pc = from; pc < to; pc += length_at(p->code, pc))
        if (waits_after(p->code, pc)) n++;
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
            if (waits_after(p->code, pc) && nx < to) {
                uint32_t i = live_slot(pcs, size - 1, nx);
                pcs[i] = nx;
                at[i] = live[nx - from] | raised[pc - from];
            }
            pc = nx;
        }
        fn->nlive = size; fn->live_pc = pcs; fn->live_at = at;
        if (live_words(fn)) fn->live_more = far_liveness(p, fn, pcs, size);
    } else { free(pcs); free(at); }
    free(live); free(raised);
    LIVE_TELL(fn, LIVE_MADE);
}

/* The registers of FUNC that are live while a frame of it waits for the
   call, or the switch to another fiber, that returns to RET_PC: what is live at the instruction the call
   returns to, and what the innermost handler of the function's installed
   at the call needs, since the callee may raise into it. The answers are in
   a table by RET_PC's hash (Function.live_pc, live_at), which goes with the
   program. Every register where the answer is not known: a pc that is no
   return point of the function, no memory. */
uint64_t reg_frame_live(VM *vm, uint32_t func, uint32_t ret_pc) {
    if (func >= vm->view.nfuncs) return ~(uint64_t)0;
    Function *fn = &vm->view.funcs[func];
    if (LIVE_LOOK(fn) != LIVE_MADE) live_make(&vm->prog, fn);
    if (!fn->nlive) return ~(uint64_t)0;
    uint32_t i = live_slot(fn->live_pc, fn->nlive - 1, ret_pc);
    return fn->live_pc[i] == ret_pc ? fn->live_at[i] : ~(uint64_t)0;
}
/* and those past the 64th, of a function that reg_frame_live was asked
   about or whose table was made elsewhere (below): their words, NULL where
   they are not known */
const uint64_t *reg_frame_more(VM *vm, uint32_t func, uint32_t ret_pc) {
    const Function *fn = func < vm->prog.nfuncs ? &vm->prog.funcs[func] : NULL;
    if (!fn || !fn->live_more) return NULL;
    uint32_t i = live_slot(fn->live_pc, fn->nlive - 1, ret_pc);
    return fn->live_pc[i] == ret_pc ? fn->live_more + 1 + (size_t)more_rows(fn->live_more)[i] * live_words(fn) : NULL;
}

/* the table of a function whose code was made elsewhere (lib/native's,
   jit/aot.c): its return points and what is live at each, made now, so
   that the collector never works one out from the bytecode */
void reg_frame_live_set(VM *vm, uint32_t func, uint32_t n, const uint32_t *pcs, const uint64_t *masks,
                        const uint32_t *rows, uint32_t nsets, const uint64_t *sets) {
    Function *fn = &vm->prog.funcs[func];
    uint32_t words = live_words(fn);
    free(fn->live_pc); free(fn->live_at); free(fn->live_more);
    fn->live_more = NULL;
    uint32_t size = 2;
    while (size < 2 * n) size *= 2;
    uint32_t *t = malloc(size * sizeof *t);
    uint64_t *at = malloc(size * sizeof *at);
    if (words) fn->live_more = more_block(size, words, nsets, sets);
    if (!t || !at || (words && !fn->live_more)) vm_no_memory(vm, "live");
    for (uint32_t i = 0; i < size; i++) t[i] = LIVE_EMPTY;
    for (uint32_t k = 0; k < n; k++) {
        uint32_t i = live_slot(t, size - 1, pcs[k]);
        t[i] = pcs[k];
        at[i] = masks[k];
        if (words) more_rows(fn->live_more)[i] = rows[k];
    }
    fn->live_made = LIVE_MADE;
    fn->nlive = size; fn->live_pc = t; fn->live_at = at;
}

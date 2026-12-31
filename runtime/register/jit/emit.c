/* The emitters of tier 1 (docs/plans/jit.md, M4): one per instruction of
   the register bytecode, doing what the instruction's case in runtime/register's
   loop does (src/isa/regs.sml), in the loop's frame, with every value in
   its slot, over the macro-assembler (masm.h). The generated jit_cases.h
   reads each instruction's operands and calls its emitter, and jit_emit.h
   has the prototypes, so an instruction without an emitter does not
   build. `next` is the pc after the instruction, which the VM's pc is made
   before any call into C; a run is counted where it begins (compile.c). */
#include "compile.h"
#include "register/jit_emit.h"
#include "fiber.h"

#include <math.h>

#define M (&j->m)
#define A (&j->m.a)

/* --jit-stats: one more of what (JitCount) counted by the worker that runs
   the code, r a scratch register of the emitter's */
static void tally(Jit *j, int what, int r) {
    if (!j->jit->stats) return;
    as_ld64(A, r, VMR, OFF(jit_own.counts));
    as_add_mi(A, r, 8 * what, 1);
}

void emit_HALT(Jit *j, uint32_t pc) {
    (void)pc;
    ms_sync(M, j->next, 0);
    ms_handback(M, RUN_HALT);
}
void emit_MOVE(Jit *j, uint32_t pc, int32_t a, int32_t b) { (void)pc; ms_move(M, a, b); }
void emit_INT(Jit *j, uint32_t pc, int32_t a, int32_t b) { (void)pc; ms_set(M, a, T_INT, b); }
void emit_CONST(Jit *j, uint32_t pc, int32_t a, int32_t b) {
    (void)pc;
#if !RUNE_VALUE_HDR
    /* a real constant into a home that holds the double: decoded here, once */
    if (ms_real_home(M, a) && j->vm && (uint32_t)b < j->vm->prog.nconsts) {
        ms_set_real_known(M, a, real_bits(val_real(j->vm->prog.consts[b])));
        return;
    }
    /* and a number of 64 bits into a home that holds its bits: a constant
       past 63 bits is a box, whose bits no collection changes */
    if (ms_num_home(M, a) && j->vm && (uint32_t)b < j->vm->prog.nconsts && val_is_num64(j->vm->prog.consts[b])) {
        int tag = ms_number(M, a);
        Value v = j->vm->prog.consts[b];
        ms_set(M, a, tag, tag == T_WORD || tag == T_WORD64 ? (int64_t)val_word64(v) : val_int64(v));
        return;
    }
#endif
    as_ld64(A, R_S0, VMR, OFF(view.consts));
    ms_load_nth(M, a, R_S0, (uint32_t)b);
}
void emit_UNIT(Jit *j, uint32_t pc, int32_t a) { (void)pc; ms_set(M, a, T_UNIT, 0); }
void emit_CON0(Jit *j, uint32_t pc, int32_t a, int32_t b) { (void)pc; ms_set(M, a, T_CON0, b); }
void emit_GLOBAL(Jit *j, uint32_t pc, int32_t a, int32_t b) {
    (void)pc;
    as_ld64(A, R_S0, VMR, OFF(view.global_set));
    as_cmp8_mi(A, R_S0, b, 0);
    as_jcc(A, CC_E, jit_fatal(j, FATAL_GLOBAL_UNSET, b, 0, 0));
    as_ld64(A, R_S0, VMR, OFF(view.globals));
    ms_load_nth(M, a, R_S0, (uint32_t)b);
}
void emit_SETGLOBAL(Jit *j, uint32_t pc, int32_t a, int32_t b) {
    (void)pc;
    ms_need_word(M, b);
    as_ld64(A, R_S0, VMR, OFF(view.globals));
    ms_store_nth(M, R_S0, (uint32_t)a, b);
    as_ld64(A, R_S0, VMR, OFF(view.global_set));
    as_st8i(A, R_S0, a, 1);
}
/* rax := the frame's closure, or the fatal error: the header's word, a
   closure where the frame was called through one and unit where it was
   not, since a frame whose function reads its closure is given unit by
   a known call (native-frames.md, M4) */
static void closure(Jit *j, int what) {
    as_ld64(A, R_S0, BASER, -2 * (int32_t)sizeof(Value));
    as_cmp_ri(A, R_S0, (int32_t)mk_unit());
    as_jcc(A, CC_E, jit_fatal(j, what, 0, 0, 0));
}
void emit_ENV(Jit *j, uint32_t pc, int32_t a, int32_t b) {
    (void)pc;
    closure(j, FATAL_ENV_RANGE);
    ms_need_len(M, R_S0, (uint32_t)b + 1, jit_fatal(j, FATAL_ENV_RANGE, b, 0, 0));
    ms_load_field(M, a, R_S0, (uint32_t)b + 1);
}
void emit_SELF(Jit *j, uint32_t pc, int32_t a) {
    (void)pc;
    closure(j, FATAL_SELF);
    ms_set_reg(M, a, T_PTR, R_S0);
}
/* ---- primitives in line (M7) ---- */

/* The common case of the primitives the loop does in line (fastprim.h),
   as code: exactly what prim_fast gives, and to the slow path -- the
   helper, which does the primitive as the loop would, and may raise --
   wherever prim_fast would answer 0: a tag that is not the one, an
   overflow, a divisor of 0 or -1, an index out of bounds, a real or a
   pointer under `=`. Every argument is read before the result is written,
   since the result's register may be one of them. */

/* the bool of the flags into d */
static void set_bool(Jit *j, int32_t d, int cc) {
    as_setcc(A, R_S0, cc);
    ms_set_reg(M, d, T_CON0, R_S0);
    ms_bool_flags(M, R_S0);   /* and back into the flags (ZF: false), for a branch fused onto it */
}
/* the condition that is cc's negation (the integer ones) */
static int cc_not(int cc) {
    switch (cc) {
    case CC_E: return CC_NE; case CC_NE: return CC_E;
    case CC_L: return CC_GE; case CC_GE: return CC_L; case CC_LE: return CC_G; case CC_G: return CC_LE;
    case CC_B: return CC_AE; case CC_AE: return CC_B; case CC_BE: return CC_A; case CC_A: return CC_BE;
    default: return -1;
    }
}
/* LESS, EQUAL or GREATER (0, 1, 2) of the flags into d: ge + g */
static void set_order(Jit *j, int32_t d, int cc_ge, int cc_g) {
    as_setcc(A, R_S0, cc_ge);
    as_setcc(A, R_S1, cc_g);
    as_add_rr(A, R_S0, R_S1);
    ms_set_reg(M, d, T_CON0, R_S0);
}
/* the two arguments, immediates of one tag, as their words in rax and rcx:
   what a comparison compares, and what the arithmetic of masm.h takes */
static void two(Jit *j, int32_t x, int32_t y, int tag, AsmLabel *slow) { ms_two_imm(M, x, y, tag, slow); }
/* Whether the bool a comparison makes in d goes to the branch right after
   it alone (M6, tier 2, where what is live is known): the branch on d,
   reached from the comparison only, and d dead after it either way. Then
   the branch takes the comparison's own flags, and no bool is made. */
static int bool_for_branch_only(Jit *j, int32_t d) {
    if (!j->live_in || !j->target || d < 0 || d >= 64) return 0;
    uint32_t nx = j->next;
    if (nx >= j->to || j->target[nx - j->from]) return 0;
    const uint8_t *code = j->vm->prog.code;
    if ((code[nx] != ROP_JUMPIF && code[nx] != ROP_JUMPIFNOT) || read_i32(code + nx + 1) != d) return 0;
    uint32_t taken = (uint32_t)read_i32(code + nx + 5), fall = nx + rop_length(code + nx);
    if (taken < j->from || taken >= j->to) return 0;
    uint64_t after = j->live_in[taken - j->from] | (fall < j->to ? j->live_in[fall - j->from] : 0);
    return !((after >> d) & 1);
}
/* Whether nothing reads d after the instruction (tier 2, where what is live
   is known) */
static int dead_after(const Jit *j, int32_t d) {
    return j->live_in && d >= 0 && d < 64 && j->next < j->to && !((j->live_in[j->next - j->from] >> d) & 1);
}
/* A comparison of two immediates of one tag into d, the bool in the flags
   for a branch fused onto it (M7): where the section vouches for both
   words in their homes and the bool goes to the branch alone, the words
   compared where they are and nothing more -- the branch reads cc (M6) */
static void compare(Jit *j, int32_t d, int32_t x, int32_t y, int tag, int cc, AsmLabel *slow) {
    if (cc_not(cc) >= 0 && ms_imm_trusted(M, x, tag) && ms_imm_trusted(M, y, tag) && bool_for_branch_only(j, d)) {
        ms_cmp_words(M, x, y);
        j->cc_for = cc;
        return;
    }
    two(j, x, y, tag, slow);
    as_cmp_rr(A, R_S0, R_S1);
    set_bool(j, d, cc);
}
/* the same as their payloads: what a division divides */
static void two_payloads(Jit *j, int32_t x, int32_t y, int tag, AsmLabel *slow) {
    ms_two_imm(M, x, y, tag, slow);
    ms_untag(M, R_S0, tag);
    ms_untag(M, R_S1, tag);
}
/* the two real arguments into xmm0 and xmm1 (or the other way round) */
static void two_real(Jit *j, int32_t x, int32_t y, AsmLabel *slow) {
    ms_load_real(M, F_S0, x, slow);
    ms_load_real(M, F_S1, y, slow);
}
static void set_real(Jit *j, int32_t d, AsmLabel *slow) { ms_set_real(M, d, F_S0, slow); }
/* The primitives that are a function of the C library on reals and
   nothing else (prims.c: p_real_sin and the like), which the code calls
   itself, without the VM (ms_call_pure); compile.c gives each a
   trampoline. NULL: not one. */
MsHelper jit_libm_of(int32_t p) {
    switch (p) {
    case PRIM_real_exp: return (MsHelper)exp;
    case PRIM_real_ln: return (MsHelper)log;
    case PRIM_real_sin: return (MsHelper)sin;
    case PRIM_real_cos: return (MsHelper)cos;
    case PRIM_real_tan: return (MsHelper)tan;
    case PRIM_real_atan: return (MsHelper)atan;
    case PRIM_real_sinh: return (MsHelper)sinh;
    case PRIM_real_cosh: return (MsHelper)cosh;
    case PRIM_real_tanh: return (MsHelper)tanh;
    case PRIM_real_atan2: return (MsHelper)atan2;
    case PRIM_real_pow: return (MsHelper)pow;
    default: return NULL;
    }
}
/* rcx := the index in y, checked against the length of the object in rax */
static void index_of(Jit *j, int32_t y, AsmLabel *slow) {
    ms_check_tag(M, y, T_INT, slow);
    ms_load_payload(M, R_S1, y);
    ms_load_len(M, R_S3, R_S0);
    as_cmp_rr(A, R_S1, R_S3);
    as_jcc(A, CC_AE, slow);   /* unsigned: a negative index is out too */
}
/* the length of the object of kind k in x, as an int, into d */
static void length_of(Jit *j, int32_t d, int32_t x, int k, AsmLabel *slow) {
    ms_load_obj(M, R_S0, x, k, slow);
    ms_load_length(M, R_S1, R_S0, slow);   /* a length of the escape (value.h): the primitive's */
    ms_set_payload(M, d, T_INT, R_S1, slow);
}
/* rax := the address of element rcx of the object in rax (16 bytes each) */
static void element(Jit *j) {
    ms_scale_index(M, R_S1);
    as_add_rr(A, R_S0, R_S1);
}
/* int_div and int_mod after cqo; idiv: the quotient in rax, the
   remainder in rdx, the divisor in rcx; floor where the signs differ */
static void floor_div(Jit *j, int mod) {
    AsmLabel done; as_label_init(&done);
    as_test_rr(A, R_S2, R_S2);
    as_jcc(A, CC_E, &done);
    as_mov_rr(A, R_S3, R_S2);
    as_xor_rr(A, R_S3, R_S1);
    as_test_rr(A, R_S3, R_S3);   /* the sign of the xor: the flags */
    as_jcc(A, CC_NS, &done);
    if (mod) as_add_rr(A, R_S2, R_S1); else as_sub_ri(A, R_S0, 1);
    as_bind(A, &done);
    as_label_free(&done);
}
/* ---- division by a constant (functors-units M1) ----
   Where tier 2 knows the divisor's register to hold a constant (compile.c,
   known_after), a division is the steps of its plan (divplan.h,
   ms_div_const) on the dividend's payload, or its 64 bits: no test of the
   divisor, no division, no branch. The dividend is tested as the general
   path tests it, and the result goes where that path puts it. The divisor
   0, and -1 of a signed division, have no plan and keep the general path,
   which raises Div for the first, and Overflow for the least int divided
   by the second. A dividend of an int or a word is 63 bits, but where the
   homes hold 64 (RUNE_INT64 with RUNE_RAW_HOMES: masm.c's RUNE_RAW_NUMS),
   and of an Int64.int or a Word64.word 64. Under --jit-stats the
   divisions of code are counted, by a constant and not. 1 where it is
   done here; 0 for the general path. */
#if defined(RUNE_INT64) && defined(RUNE_RAW_HOMES)
#define DIV_PAYLOAD_BITS 64
#else
#define DIV_PAYLOAD_BITS 63
#endif
static int div_const(Jit *j, int32_t p, int32_t d, int32_t x, int32_t y, AsmLabel *slow) {
    int op, sign = 1, tag = T_INT, num64 = 0;
    switch (p) {
    case PRIM_int_div: op = DIV_DIV; break;
    case PRIM_int_mod: op = DIV_MOD; break;
    case PRIM_int_quot: op = DIV_QUOT; break;
    case PRIM_int_rem: op = DIV_REM; break;
    case PRIM_word_div: op = DIV_DIV; sign = 0; tag = T_WORD; break;
    case PRIM_word_mod: op = DIV_MOD; sign = 0; tag = T_WORD; break;
    case PRIM_int64_div: op = DIV_DIV; tag = T_INT64; num64 = 1; break;
    case PRIM_int64_mod: op = DIV_MOD; tag = T_INT64; num64 = 1; break;
    case PRIM_int64_quot: op = DIV_QUOT; tag = T_INT64; num64 = 1; break;
    case PRIM_int64_rem: op = DIV_REM; tag = T_INT64; num64 = 1; break;
    case PRIM_word64_div: op = DIV_DIV; sign = 0; tag = T_WORD64; num64 = 1; break;
    case PRIM_word64_mod: op = DIV_MOD; sign = 0; tag = T_WORD64; num64 = 1; break;
    default: return 0;
    }
    DivPlan pl;
    int done = 0;
    for (int i = 0; i < j->nknown; i++)   /* none at tier 1, whose walk knows nothing */
        if (j->known[i].reg == y) {
            /* the divisor: an immediate's payload, signed or not, or a box's 64 bits */
            uint64_t w = j->known[i].word;
            uint64_t c = !j->known[i].imm ? w : sign ? (uint64_t)((int64_t)w >> 1) : w >> 1;
            done = div_plan(&pl, op, sign, c, num64 ? 64 : DIV_PAYLOAD_BITS);
            break;
        }
    tally(j, done ? JIT_DIV_CONST : JIT_DIV_VAR, R_S0);
    if (!done) return 0;
    if (num64) ms_one_num64(M, x, tag, slow);
    else { ms_one_imm(M, x, tag, slow); ms_untag(M, R_S0, tag); }
    ms_div_const(M, &pl);
    if (num64) ms_set_num64(M, d, tag, R_S0, slow);
    else ms_set_payload(M, d, tag, R_S0, slow);
    return 1;
}
/* `=` on two immediates: their words the same. A value in the heap is the
   helper's for poly_eq, which walks it, and the primitive's own C for
   imm_eq, which the compiler gives only what is never there (under
   RUNE_INT64 the box of an int past 63 bits). */
static void equal(Jit *j, int32_t d, int32_t x, int32_t y, int poly, AsmLabel *slow) {
    if (!(ms_number(M, x) && ms_number(M, x) == ms_number(M, y))) {
        ms_need_word(M, x);
        ms_need_word(M, y);
    }
    /* two values of one representation that is an immediate (tier 2,
       M10): the words alone */
    if (ms_immediate(M, x) && ms_immediate(M, y)) {
        if (ms_word_home(M, x) && ms_word_home(M, y) && bool_for_branch_only(j, d)) {   /* the branch takes the flags (compare) */
            ms_cmp_words(M, x, y);
            j->cc_for = CC_E;
            return;
        }
        ms_load_bits(M, R_S0, x);
        ms_cmp_bits(M, R_S0, y);
        set_bool(j, d, CC_E);
        return;
    }
    /* two numbers of 64 bits by the section (an Int64.int, a Word64.word;
       an int or a word where the VM keeps 64 bits): the bits, which two
       boxes of one number have and two words of them do not */
    if (ms_number(M, x) && ms_number(M, x) == ms_number(M, y)) {
        int tag = ms_number(M, x);   /* each as what it is: an int's payload is signed */
        if (tag == T_INT64 || tag == T_WORD64) ms_two_num64(M, x, y, tag, slow); else ms_two_imm(M, x, y, tag, slow);
        as_cmp_rr(A, R_S0, R_S1);
        set_bool(j, d, CC_E);
        return;
    }
    AsmLabel done, heap; as_label_init(&done); as_label_init(&heap);
    if (poly) tally(j, JIT_EQ_CALLS, R_S2);
    ms_two_words(M, x, y, poly ? &heap : slow);
    as_cmp_rr(A, R_S0, R_S1);
    set_bool(j, d, CC_E);
    if (poly) {
        /* one at least in the heap: decided in line where no walk is
           needed (ms_equal_heap, M5) -- identity, kinds, refs and arrays,
           boxes of numbers, strings -- else walked by values_equal, which
           may stop at a cap given it, and so needs the exact VM for the
           message and its trace; where the walk gave up for the user's
           interrupt (-1), the primitive's slow path, whose C walks again
           and raises it (runtime/runtime.c, values_equal) */
        AsmLabel yes, no, store, walk;
        as_label_init(&yes); as_label_init(&no); as_label_init(&store); as_label_init(&walk);
        as_jmp(A, &done);
        as_bind(A, &heap);
        ms_equal_heap(M, R_S0, R_S1, &yes, &no, &walk);
        as_bind(A, &yes);
        as_mov_ri(A, R_S0, 1);
        as_jmp(A, &store);
        as_bind(A, &no);
        as_mov_ri(A, R_S0, 0);
        as_bind(A, &store);
        ms_set_reg(M, d, T_CON0, R_S0);
        ms_bool_flags(M, R_S0);
        as_jmp(A, &done);
        as_bind(A, &walk);
        tally(j, JIT_EQ_WALKED, R_S2);
        ms_sync(M, j->next, 0);
        ms_slot_addr(M, ms_arg(M, 1), x);
        ms_slot_addr(M, ms_arg(M, 2), y);
        ms_call(M, (MsHelper)jit_h_values_equal);
        ms_reload(M);
        as_test_rr(A, R_S0, R_S0);
        as_jcc(A, CC_S, slow);
        ms_set_reg(M, d, T_CON0, R_S0);
        ms_bool_flags(M, R_S0);
        as_label_free(&yes); as_label_free(&no); as_label_free(&store); as_label_free(&walk);
    }
    as_bind(A, &done);
    as_label_free(&done); as_label_free(&heap);
}
/* ptr_eq: the identity of two values, the identity of their words -- but
   for two boxes of one number (p_ptr_eq, runtime/prims.c), which the
   helper does: the words' compare leaves its flags where the words are
   the same or x is no box */
static void identical(Jit *j, int32_t d, int32_t x, int32_t y, AsmLabel *slow) {
    AsmLabel same; as_label_init(&same);
    ms_need_word(M, x);
    ms_need_word(M, y);
    ms_load_bits(M, R_S0, x);
    ms_cmp_bits(M, R_S0, y);
    as_jcc(A, CC_E, &same);
    as_test_ri(A, R_S0, 1);
    as_jcc(A, CC_NE, &same);           /* an immediate: unequal, and the flags say so */
    ms_load_kind(M, R_S1, R_S0);
    as_cmp_ri(A, R_S1, K_BOX);
    as_jcc(A, CC_E, slow);             /* else unequal, and the flags say so */
    as_bind(A, &same);
    set_bool(j, d, CC_E);
    as_label_free(&same);
}
/* `=` of strings (string_eq, the compiler's `=` at string; performance M5):
   in line whatever their lengths -- the same string, else the lengths,
   then the bytes a word at a time (ms_string_equal) -- from scratch
   registers, so no home is clobbered and nothing is called; the bool in
   the flags too, for a branch fused onto it */
static void string_equal(Jit *j, int32_t d, int32_t x, int32_t y, AsmLabel *slow) {
    AsmLabel yes, no, done;
    as_label_init(&yes); as_label_init(&no); as_label_init(&done);
    ms_load_obj(M, R_S0, x, K_STRING, slow);
    ms_load_obj(M, R_S1, y, K_STRING, slow);
    as_cmp_rr(A, R_S0, R_S1);
    as_jcc(A, CC_E, &yes);
    ms_string_equal(M, R_S0, R_S1, &yes, &no, slow);
    as_bind(A, &yes);
    as_mov_ri(A, R_S0, 1);
    as_jmp(A, &done);
    as_bind(A, &no);
    as_mov_ri(A, R_S0, 0);
    as_bind(A, &done);
    ms_set_reg(M, d, T_CON0, R_S0);
    ms_bool_flags(M, R_S0);
    as_label_free(&yes); as_label_free(&no); as_label_free(&done);
}
/* the order of two strings (string_order, String.< and the others): in
   line where the shorter is at most 8 bytes (ms_string_order_short, M5),
   else the lean helper, which touches nothing of the VM: nothing synced,
   the homes C clobbers waiting in the VM's cells around it, the arguments
   from scratch registers, never from homes (the latent bug of E12: they
   were loaded from their homes into the arguments' registers, which are
   homes themselves). Either way the order as the flags of an unsigned
   compare, then as the primitive's result. */
static void string_compare(Jit *j, int32_t p, int32_t d, int32_t x, int32_t y, AsmLabel *slow) {
    AsmLabel longer, done; as_label_init(&longer); as_label_init(&done);
    ms_load_obj(M, R_S0, x, K_STRING, slow);
    ms_load_obj(M, R_S2, y, K_STRING, slow);
    ms_string_order_short(M, &longer);
    as_jmp(A, &done);
    as_bind(A, &longer);
    ms_save_volatile(M, j->next, d);
    as_mov_rr(A, ms_arg(M, 2), R_S2);   /* first: R_S2 is the first argument on Windows */
    as_mov_rr(A, ms_arg(M, 1), R_S0);
    ms_call(M, (MsHelper)jit_h_string_order);
    ms_restore_volatile(M, j->next, d);
    as_cmp_ri(A, R_S0, 1);              /* LESS, EQUAL, GREATER: 0, 1, 2 */
    as_bind(A, &done);
    switch (p) {
    case PRIM_string_order: set_order(j, d, CC_AE, CC_A); break;
    case PRIM_string_lt: set_bool(j, d, CC_B); break;
    case PRIM_string_le: set_bool(j, d, CC_BE); break;
    case PRIM_string_gt: set_bool(j, d, CC_A); break;
    default: set_bool(j, d, CC_AE); break;
    }
    as_label_free(&longer); as_label_free(&done);
}

static void alloc(Jit *j, int kind, int contag, uint32_t n, int fill, int32_t d, int32_t a, int32_t b, const uint8_t *L);
/* PRIM p d args in line, or 0 where p is not one done in line */
/* thunk_selector's mark in line (D17's C), as the loop has it (fastprim.h):
   slow is where an index that is no int goes, NULL where the section
   vouches for an int (ms_imm_trusted), which no code then tests */
static void mark_selector(Jit *j, int32_t d, int32_t x, int32_t y, int32_t z, AsmLabel *slow) {
    /* D17's C, as the loop has it (fastprim.h): the state THUNK_SELECTOR + i
       in R_S3, to slow where i is no int; then nothing, unless s is an
       unevaluated suspension of two fields or more whose first is t's
       word, when its contag's low byte becomes that state */
    AsmLabel done; as_label_init(&done);
    ms_need_word(M, x);
    ms_need_word(M, y);
    ms_one_imm(M, z, T_INT, slow);
    ms_untag(M, R_S0, T_INT);
    as_cmp_ri(A, R_S0, 256 - THUNK_SELECTOR);
    as_jcc(A, CC_AE, &done);          /* unsigned: a negative i too */
    as_mov_rr(A, R_S3, R_S0);
    as_add_ri(A, R_S3, THUNK_SELECTOR);
    ms_load_bits(M, R_S1, x);
    ms_jump_if_immediate(M, R_S1, &done);
    ms_load_kind(M, R_S2, R_S1);
    as_cmp_ri(A, R_S2, K_THUNK);
    as_jcc(A, CC_NE, &done);
    ms_load_contag(M, R_S2, R_S1);
    as_cmp_ri(A, R_S2, THUNK_UNEVALUATED);
    as_jcc(A, CC_NE, &done);
    ms_load_len(M, R_S2, R_S1);
    as_cmp_ri(A, R_S2, 2);
    as_jcc(A, CC_B, &done);
    ms_load_field_bits(M, R_S2, R_S1, 1);
    ms_cmp_bits(M, R_S2, y);
    as_jcc(A, CC_NE, &done);
    ms_set_selector(M, R_S1, R_S3);
    as_bind(A, &done);
    ms_set(M, d, T_UNIT, 0);
    as_label_free(&done);
}
/* Whether the code in line of primitive p, below, takes its argument k, a
   real, as the double (two_real, ms_load_real), and, for k < 0, whether it
   gives its result as one: what tier 2 asks before it gives a real a home
   (compile.c, real_gain). Anything else wants the real's word: a primitive
   called in C, or one that holds any value, a ref's or an array's. A
   primitive of reals added below is added here. */
int jit_prim_double(int32_t p, int k) {
    switch (p) {
    case PRIM_real_add: case PRIM_real_sub: case PRIM_real_mul: case PRIM_real_div: case PRIM_real_neg: case PRIM_real_sqrt:
    case PRIM_real_abs: case PRIM_real_exp: case PRIM_real_ln: case PRIM_real_sin: case PRIM_real_cos: case PRIM_real_tan:
    case PRIM_real_atan: case PRIM_real_sinh: case PRIM_real_cosh: case PRIM_real_tanh:
    case PRIM_real_atan2: case PRIM_real_pow: return 1;
    case PRIM_real_lt: case PRIM_real_le: case PRIM_real_gt: case PRIM_real_ge: case PRIM_real_eq:
    case PRIM_real_trunc: case PRIM_real_floor: case PRIM_real_ceil: return k >= 0;
    case PRIM_int_to_real: case PRIM_reals_sub: return k < 0;
    case PRIM_reals_update: return k == 2;
    default: return 0;
    }
}
static int prim_inline(Jit *j, int32_t p, int32_t d, const uint8_t *L, uint32_t n) {
    if (n == 0 || n > 4) return 0;
    int32_t x = read_i32(L), y = n > 1 ? read_i32(L + 4) : x, z = n > 2 ? read_i32(L + 8) : x, w = n > 3 ? read_i32(L + 12) : x;
    switch (p) {
    case PRIM_poly_eq: case PRIM_imm_eq: case PRIM_string_order: case PRIM_string_eq: case PRIM_ref_new:
    case PRIM_ptr_eq: case PRIM_string_lt: case PRIM_string_le: case PRIM_string_gt: case PRIM_string_ge:
    case PRIM_int_add: case PRIM_int_sub: case PRIM_int_mul: case PRIM_int_div: case PRIM_int_mod:
    case PRIM_int_quot: case PRIM_int_rem: case PRIM_int_neg: case PRIM_int_lt: case PRIM_int_le:
    case PRIM_int_gt: case PRIM_int_ge: case PRIM_int_order: case PRIM_int_to_char:
    case PRIM_int_quot_wrap: case PRIM_int_div_wrap:
#ifndef RUNE_INT64
    /* an int modulo its bits, and its bits: where an int keeps 64 bits
       (RUNE_INT64) the primitive's C does them */
    case PRIM_int_add_wrap: case PRIM_int_sub_wrap: case PRIM_int_mul_wrap: case PRIM_int_neg_wrap:
    case PRIM_int_andb: case PRIM_int_orb: case PRIM_int_xorb: case PRIM_int_notb:
    case PRIM_int_lsl: case PRIM_int_lsr: case PRIM_int_asr:
#endif
#if DIV_PAYLOAD_BITS == 63
    /* an int's code (below), whose result where an int's homes hold 64 bits
       is not a number of 63 or a large one's: the primitive's C does them */
    case PRIM_intinf_add: case PRIM_intinf_sub: case PRIM_intinf_mul: case PRIM_intinf_div: case PRIM_intinf_mod:
    case PRIM_intinf_quot: case PRIM_intinf_rem: case PRIM_intinf_neg: case PRIM_intinf_lt: case PRIM_intinf_le:
    case PRIM_intinf_gt: case PRIM_intinf_ge: case PRIM_intinf_order: case PRIM_intinf_from_int: case PRIM_intinf_to_int:
    case PRIM_intinf_to_int_wrap:
#endif
    case PRIM_word_add: case PRIM_word_sub: case PRIM_word_mul: case PRIM_word_div: case PRIM_word_mod:
    case PRIM_word_lt: case PRIM_word_le: case PRIM_word_gt: case PRIM_word_ge: case PRIM_word_order:
    case PRIM_word_andb: case PRIM_word_orb: case PRIM_word_xorb: case PRIM_word_notb:
    case PRIM_word_lsl: case PRIM_word_lsr: case PRIM_word_to_int: case PRIM_word_to_int_x: case PRIM_word_from_int:
    case PRIM_int64_add: case PRIM_int64_sub: case PRIM_int64_mul: case PRIM_int64_div: case PRIM_int64_mod:
    case PRIM_int64_quot: case PRIM_int64_rem: case PRIM_int64_neg: case PRIM_int64_lt: case PRIM_int64_le:
    case PRIM_int64_gt: case PRIM_int64_ge: case PRIM_int64_order:
    case PRIM_word64_add: case PRIM_word64_sub: case PRIM_word64_mul: case PRIM_word64_div: case PRIM_word64_mod:
    case PRIM_word64_lt: case PRIM_word64_le: case PRIM_word64_gt: case PRIM_word64_ge: case PRIM_word64_order:
    case PRIM_word64_andb: case PRIM_word64_orb: case PRIM_word64_xorb: case PRIM_word64_notb:
    case PRIM_word64_lsl: case PRIM_word64_lsr: case PRIM_word64_to_int64: case PRIM_word64_from_int64:
#ifndef RUNE_INT64
    /* between the 64 bits and an int's or a word's 63: where those are 64 too
       (RUNE_INT64) the primitive's C does them */
    case PRIM_int64_to_int: case PRIM_int64_from_int: case PRIM_word64_to_int: case PRIM_word64_to_int_x:
    case PRIM_word64_from_int: case PRIM_word64_to_word: case PRIM_word64_from_word: case PRIM_word64_from_word_x:
#endif
    case PRIM_real_add: case PRIM_real_sub: case PRIM_real_mul: case PRIM_real_div: case PRIM_real_neg: case PRIM_real_sqrt:
    case PRIM_real_lt: case PRIM_real_le: case PRIM_real_gt: case PRIM_real_ge: case PRIM_real_eq:
    case PRIM_char_ord: case PRIM_char_lt: case PRIM_char_le: case PRIM_char_gt: case PRIM_char_ge: case PRIM_char_order:
    case PRIM_string_size: case PRIM_string_sub: case PRIM_ref_get: case PRIM_ref_set:
    case PRIM_array_length: case PRIM_array_sub: case PRIM_array_update: case PRIM_vector_length: case PRIM_vector_sub:
    case PRIM_int_to_real: case PRIM_real_abs: case PRIM_real_trunc: case PRIM_real_floor: case PRIM_real_ceil:
    case PRIM_bytes_length: case PRIM_bytes_sub: case PRIM_bytes_update:
    case PRIM_reals_length: case PRIM_reals_sub: case PRIM_reals_update:
    case PRIM_real_exp: case PRIM_real_ln: case PRIM_real_sin: case PRIM_real_cos: case PRIM_real_tan:
    case PRIM_real_atan: case PRIM_real_sinh: case PRIM_real_cosh: case PRIM_real_tanh:
    case PRIM_real_atan2: case PRIM_real_pow:
    case PRIM_thunk_make: case PRIM_thunk_selector:
    case PRIM_atomic_get: case PRIM_atomic_set: case PRIM_atomic_exchange: case PRIM_atomic_ticket: case PRIM_atomic_swap:
    case PRIM_atomic_add: case PRIM_atomic_array_get: case PRIM_atomic_array_set: case PRIM_atomic_array_exchange:
    case PRIM_atomic_array_ticket: case PRIM_atomic_array_swap: case PRIM_rt_interrupt_mask:
        break;
    /* the value of a ticket is the ticket's word: no slow path */
    case PRIM_ticket_value: ms_move(M, d, x); return 1;
    default:
        return 0;
    }
    /* thunk_selector where tier 2's homes vouch for its index an int: no
       slow path, which no code would jump to (its stub was 165 bytes of
       x86-64 at every mark: gap 4's tuning) */
    if (p == PRIM_thunk_selector && n == 3 && ms_imm_trusted(M, z, T_INT)) { mark_selector(j, d, x, y, z, NULL); return 1; }
#ifndef RUNE_INT64
    /* the same for an int's sum or difference modulo its bits of ints in
       tier 2's homes, which cannot overflow (the haskell2010 roadmap's D21) */
    if ((p == PRIM_int_add_wrap || p == PRIM_int_sub_wrap) && n == 2
        && ms_imm_trusted(M, x, T_INT) && ms_imm_trusted(M, y, T_INT)) {
        ms_int_addsub_homes(M, p == PRIM_int_add_wrap ? MS_ADD : MS_SUB, d, x, y, NULL);
        return 1;
    }
#endif
    /* the slow path: the helper; its index, since nothing here adds another */
    Slow *s = ms_slow(M, SLOW_PRIM, j->next);
    if (!s) return 1;
    s->a = p; s->b = d; s->L = L;
    int which = M->nslow - 1;
    AsmLabel *slow = &M->slow[which]->here;
    /* IntInf.int (haskell98 M31): of two immediates, an int's operation,
       and so the int's code; the slow path, set above, is the IntInf.int's
       own primitive, which takes a large operand and makes a large result.
       Its registers are of no representation the section vouches for
       (ms_imm_trusted), so that code tests every tag. */
    switch (p) {
    case PRIM_intinf_add: p = PRIM_int_add; break;
    case PRIM_intinf_sub: p = PRIM_int_sub; break;
    case PRIM_intinf_mul: p = PRIM_int_mul; break;
    case PRIM_intinf_div: p = PRIM_int_div; break;
    case PRIM_intinf_mod: p = PRIM_int_mod; break;
    case PRIM_intinf_quot: p = PRIM_int_quot; break;
    case PRIM_intinf_rem: p = PRIM_int_rem; break;
    case PRIM_intinf_neg: p = PRIM_int_neg; break;
    case PRIM_intinf_lt: p = PRIM_int_lt; break;
    case PRIM_intinf_le: p = PRIM_int_le; break;
    case PRIM_intinf_gt: p = PRIM_int_gt; break;
    case PRIM_intinf_ge: p = PRIM_int_ge; break;
    case PRIM_intinf_order: p = PRIM_int_order; break;
    /* an int's quotient modulo its bits (the haskell2010 roadmap's D21), and
       an IntInf.int's low bits as an int: the checked one's code, whose slow
       path, at a divisor of ~1 or a large number, is the wrapping
       primitive's own (set above) */
    case PRIM_int_quot_wrap: p = PRIM_int_quot; break;
    case PRIM_int_div_wrap: p = PRIM_int_div; break;
    case PRIM_intinf_to_int_wrap: p = PRIM_intinf_to_int; break;
    default: break;
    }
    switch (p) {
    case PRIM_poly_eq: equal(j, d, x, y, 1, slow); break;
    case PRIM_imm_eq: equal(j, d, x, y, 0, slow); break;
    case PRIM_ptr_eq: identical(j, d, x, y, slow); break;
    case PRIM_string_order: case PRIM_string_lt: case PRIM_string_le: case PRIM_string_gt: case PRIM_string_ge:
        string_compare(j, p, d, x, y, slow);
        break;
    case PRIM_string_eq:
        string_equal(j, d, x, y, slow);
        break;
    case PRIM_ref_new:
        alloc(j, K_REF, 0, 1, FILL_ONE, d, x, 0, NULL);
        break;

    case PRIM_int_add: case PRIM_int_sub: {
        int op = p == PRIM_int_add ? MS_ADD : MS_SUB;
#ifndef RUNE_INT64
        /* tier 2's homes vouched for: the words where they are (M6) */
        if (ms_imm_trusted(M, x, T_INT) && ms_imm_trusted(M, y, T_INT)) { ms_int_addsub_homes(M, op, d, x, y, slow); break; }
#endif
        two(j, x, y, T_INT, slow); ms_int_arith(M, op, slow); ms_set_num(M, d, T_INT, R_S0, slow);
        break;
    }
    case PRIM_int_mul: two(j, x, y, T_INT, slow); ms_int_arith(M, MS_MUL, slow); ms_set_num(M, d, T_INT, R_S0, slow); break;
    case PRIM_int_div: case PRIM_int_mod: case PRIM_int_quot: case PRIM_int_rem:
        if (div_const(j, p, d, x, y, slow)) break;
        two_payloads(j, x, y, T_INT, slow);
        as_test_rr(A, R_S1, R_S1);
        as_jcc(A, CC_E, slow);
        as_cmp_ri(A, R_S1, -1);
        as_jcc(A, CC_E, slow);
        if (p == PRIM_int_mod) {
            /* by a power of two -- a hash table's size -- an and, where an
               idiv is tens of cycles: the floor's remainder by a positive
               power of two is the dividend's low bits, a negative one's
               too, and no negative divisor passes the test, a payload
               being 63 bits (native-frames.md, M2); of 64, the least int
               would */
            AsmLabel general, done; as_label_init(&general); as_label_init(&done);
#if DIV_PAYLOAD_BITS == 64
            as_test_rr(A, R_S1, R_S1);
            as_jcc(A, CC_S, &general);
#endif
            as_lea(A, R_S3, R_S1, -1, 1, -1);
            as_test_rr(A, R_S3, R_S1);
            as_jcc(A, CC_NE, &general);
            as_and_rr(A, R_S0, R_S3);
            as_jmp(A, &done);
            as_bind(A, &general);
            as_divmod(A, R_S1);
            floor_div(j, 1);
            as_mov_rr(A, R_S0, R_S2);   /* the remainder out of R_S2, which giving a slot its word uses */
            as_bind(A, &done);
            as_label_free(&general); as_label_free(&done);
            ms_set_payload(M, d, T_INT, R_S0, slow);
            break;
        }
        as_divmod(A, R_S1);
        /* the remainder out of R_S2, which giving a slot its word uses */
        if (p == PRIM_int_div) { floor_div(j, 0); ms_set_payload(M, d, T_INT, R_S0, slow); }
        else if (p == PRIM_int_quot) ms_set_payload(M, d, T_INT, R_S0, slow);
        else { as_mov_rr(A, R_S0, R_S2); ms_set_payload(M, d, T_INT, R_S0, slow); }
        break;
    case PRIM_int_neg: ms_one_imm(M, x, T_INT, slow); ms_int_neg(M, slow); ms_set_num(M, d, T_INT, R_S0, slow); break;
    case PRIM_int_lt: compare(j, d, x, y, T_INT, CC_L, slow); break;
    case PRIM_int_le: compare(j, d, x, y, T_INT, CC_LE, slow); break;
    case PRIM_int_gt: compare(j, d, x, y, T_INT, CC_G, slow); break;
    case PRIM_int_ge: compare(j, d, x, y, T_INT, CC_GE, slow); break;
    case PRIM_int_order: two(j, x, y, T_INT, slow); as_cmp_rr(A, R_S0, R_S1); set_order(j, d, CC_GE, CC_G); break;
    case PRIM_int_to_char: ms_one_imm(M, x, T_INT, slow); ms_int_to_char(M, slow); ms_set_num(M, d, T_CHAR, R_S0, slow); break;
#ifndef RUNE_INT64
    /* an int modulo its bits, and its bits (the haskell2010 roadmap's D21
       and D22): the checked ones' code with no test of overflow
       (ms_int_wrap_arith) */
    case PRIM_int_add_wrap: two(j, x, y, T_INT, slow); ms_int_wrap_arith(M, MS_ADD); ms_set_num(M, d, T_INT, R_S0, slow); break;
    case PRIM_int_sub_wrap: two(j, x, y, T_INT, slow); ms_int_wrap_arith(M, MS_SUB); ms_set_num(M, d, T_INT, R_S0, slow); break;
    case PRIM_int_mul_wrap: two(j, x, y, T_INT, slow); ms_int_wrap_arith(M, MS_MUL); ms_set_num(M, d, T_INT, R_S0, slow); break;
    case PRIM_int_andb: two(j, x, y, T_INT, slow); ms_int_wrap_arith(M, MS_AND); ms_set_num(M, d, T_INT, R_S0, slow); break;
    case PRIM_int_orb: two(j, x, y, T_INT, slow); ms_int_wrap_arith(M, MS_OR); ms_set_num(M, d, T_INT, R_S0, slow); break;
    case PRIM_int_xorb: two(j, x, y, T_INT, slow); ms_int_wrap_arith(M, MS_XOR); ms_set_num(M, d, T_INT, R_S0, slow); break;
    case PRIM_int_neg_wrap: ms_one_imm(M, x, T_INT, slow); ms_int_wrap_neg(M); ms_set_num(M, d, T_INT, R_S0, slow); break;
    case PRIM_int_notb: ms_one_imm(M, x, T_INT, slow); ms_int_not(M); ms_set_num(M, d, T_INT, R_S0, slow); break;
    /* a shift of the payloads, whose result's word keeps the low 63 bits: a
       count of 64 or more, which a negative one is unsigned, shifts every bit
       out, as one of 63 does; the logical shift shifts the int's bits read
       without a sign (as a word's payload), and the arithmetic one is a
       logical shift inside the sign's mask, which a count past the bits
       leaves every bit of */
    case PRIM_int_lsl: case PRIM_int_lsr: case PRIM_int_asr: {
        AsmLabel ok, done; as_label_init(&ok); as_label_init(&done);
        two(j, x, y, T_INT, slow);
        ms_untag(M, R_S0, p == PRIM_int_lsr ? T_WORD : T_INT);
        ms_untag(M, R_S1, T_INT);
        if (p == PRIM_int_asr) {
            as_mov_rr(A, R_S2, R_S0);
            as_sar_ri(A, R_S2, 63);
            as_xor_rr(A, R_S0, R_S2);
        }
        as_cmp_ri(A, R_S1, 64);
        as_jcc(A, CC_B, &ok);
        if (p == PRIM_int_asr) as_mov_ri(A, R_S1, 63);
        else { as_xor_rr(A, R_S0, R_S0); as_jmp(A, &done); }
        as_bind(A, &ok);
        if (p == PRIM_int_lsl) as_shl_rr(A, R_S0); else as_shr_rr(A, R_S0);
        if (p == PRIM_int_asr) as_xor_rr(A, R_S0, R_S2);
        as_bind(A, &done);
        ms_set_payload(M, d, T_INT, R_S0, slow);
        as_label_free(&ok); as_label_free(&done);
        break;
    }
#endif
    /* an immediate is the same word as an int and as an IntInf.int: under
       RUNE_INT64 ms_one_imm sends a box to the primitive */
    case PRIM_intinf_from_int: case PRIM_intinf_to_int: ms_one_imm(M, x, T_INT, slow); ms_set_num(M, d, T_INT, R_S0, slow); break;

    case PRIM_word_add: two(j, x, y, T_WORD, slow); ms_word_arith(M, MS_ADD, slow); ms_set_num(M, d, T_WORD, R_S0, slow); break;
    case PRIM_word_sub: two(j, x, y, T_WORD, slow); ms_word_arith(M, MS_SUB, slow); ms_set_num(M, d, T_WORD, R_S0, slow); break;
    case PRIM_word_mul: two(j, x, y, T_WORD, slow); ms_word_arith(M, MS_MUL, slow); ms_set_num(M, d, T_WORD, R_S0, slow); break;
    case PRIM_word_div: case PRIM_word_mod:
        if (div_const(j, p, d, x, y, slow)) break;
        two_payloads(j, x, y, T_WORD, slow);
        as_test_rr(A, R_S1, R_S1);
        as_jcc(A, CC_E, slow);
        as_udivmod(A, R_S1);
        if (p == PRIM_word_mod) as_mov_rr(A, R_S0, R_S2);
        ms_set_payload(M, d, T_WORD, R_S0, slow);
        break;
    case PRIM_word_lt: compare(j, d, x, y, T_WORD, CC_B, slow); break;
    case PRIM_word_le: compare(j, d, x, y, T_WORD, CC_BE, slow); break;
    case PRIM_word_gt: compare(j, d, x, y, T_WORD, CC_A, slow); break;
    case PRIM_word_ge: compare(j, d, x, y, T_WORD, CC_AE, slow); break;
    case PRIM_word_order: two(j, x, y, T_WORD, slow); as_cmp_rr(A, R_S0, R_S1); set_order(j, d, CC_AE, CC_A); break;
    case PRIM_word_andb: two(j, x, y, T_WORD, slow); ms_word_arith(M, MS_AND, slow); ms_set_num(M, d, T_WORD, R_S0, slow); break;
    case PRIM_word_orb: two(j, x, y, T_WORD, slow); ms_word_arith(M, MS_OR, slow); ms_set_num(M, d, T_WORD, R_S0, slow); break;
    case PRIM_word_xorb: two(j, x, y, T_WORD, slow); ms_word_arith(M, MS_XOR, slow); ms_set_num(M, d, T_WORD, R_S0, slow); break;
    case PRIM_word_notb: ms_one_imm(M, x, T_WORD, slow); ms_word_not(M, slow); ms_set_num(M, d, T_WORD, R_S0, slow); break;
    case PRIM_word_lsl: case PRIM_word_lsr: {
        /* a count of 64 or more gives 0, where the machine would take it mod 64 */
        AsmLabel ok, done; as_label_init(&ok); as_label_init(&done);
        two_payloads(j, x, y, T_WORD, slow);
        as_cmp_ri(A, R_S1, 64);
        as_jcc(A, CC_B, &ok);
        as_xor_rr(A, R_S0, R_S0);
        as_jmp(A, &done);
        as_bind(A, &ok);
        if (p == PRIM_word_lsl) as_shl_rr(A, R_S0); else as_shr_rr(A, R_S0);
        as_bind(A, &done);
        ms_set_payload(M, d, T_WORD, R_S0, slow);   /* a word of the word size, or the primitive's to box */
        as_label_free(&ok); as_label_free(&done);
        break;
    }
    case PRIM_word_to_int: ms_one_imm(M, x, T_WORD, slow); ms_word_to_int(M, 0, slow); ms_set_num(M, d, T_INT, R_S0, slow); break;
    case PRIM_word_to_int_x: ms_one_imm(M, x, T_WORD, slow); ms_word_to_int(M, 1, slow); ms_set_num(M, d, T_INT, R_S0, slow); break;
    case PRIM_word_from_int: ms_one_imm(M, x, T_INT, slow); ms_int_to_word(M, slow); ms_set_num(M, d, T_WORD, R_S0, slow); break;

    /* Int64.int and Word64.word: the arithmetic on the 64 bits themselves */
    case PRIM_int64_add: ms_two_num64(M, x, y, T_INT64, slow); ms_int64_arith(M, MS_ADD, slow); ms_set_num64(M, d, T_INT64, R_S0, slow); break;
    case PRIM_int64_sub: ms_two_num64(M, x, y, T_INT64, slow); ms_int64_arith(M, MS_SUB, slow); ms_set_num64(M, d, T_INT64, R_S0, slow); break;
    case PRIM_int64_mul: ms_two_num64(M, x, y, T_INT64, slow); ms_int64_arith(M, MS_MUL, slow); ms_set_num64(M, d, T_INT64, R_S0, slow); break;
    case PRIM_int64_div: case PRIM_int64_mod: case PRIM_int64_quot: case PRIM_int64_rem:
        if (div_const(j, p, d, x, y, slow)) break;
        ms_two_num64(M, x, y, T_INT64, slow);
        as_test_rr(A, R_S1, R_S1);
        as_jcc(A, CC_E, slow);
        as_cmp_ri(A, R_S1, -1);
        as_jcc(A, CC_E, slow);
        as_divmod(A, R_S1);
        if (p == PRIM_int64_div) floor_div(j, 0);
        else if (p == PRIM_int64_mod) { floor_div(j, 1); as_mov_rr(A, R_S0, R_S2); }
        else if (p == PRIM_int64_rem) as_mov_rr(A, R_S0, R_S2);
        ms_set_num64(M, d, T_INT64, R_S0, slow);
        break;
    case PRIM_int64_neg: ms_one_num64(M, x, T_INT64, slow); ms_int64_neg(M, slow); ms_set_num64(M, d, T_INT64, R_S0, slow); break;
    case PRIM_int64_lt: ms_two_num64(M, x, y, T_INT64, slow); as_cmp_rr(A, R_S0, R_S1); set_bool(j, d, CC_L); break;
    case PRIM_int64_le: ms_two_num64(M, x, y, T_INT64, slow); as_cmp_rr(A, R_S0, R_S1); set_bool(j, d, CC_LE); break;
    case PRIM_int64_gt: ms_two_num64(M, x, y, T_INT64, slow); as_cmp_rr(A, R_S0, R_S1); set_bool(j, d, CC_G); break;
    case PRIM_int64_ge: ms_two_num64(M, x, y, T_INT64, slow); as_cmp_rr(A, R_S0, R_S1); set_bool(j, d, CC_GE); break;
    case PRIM_int64_order: ms_two_num64(M, x, y, T_INT64, slow); as_cmp_rr(A, R_S0, R_S1); set_order(j, d, CC_GE, CC_G); break;

    case PRIM_word64_add: ms_two_num64(M, x, y, T_WORD64, slow); ms_word64_arith(M, MS_ADD); ms_set_num64(M, d, T_WORD64, R_S0, slow); break;
    case PRIM_word64_sub: ms_two_num64(M, x, y, T_WORD64, slow); ms_word64_arith(M, MS_SUB); ms_set_num64(M, d, T_WORD64, R_S0, slow); break;
    case PRIM_word64_mul: ms_two_num64(M, x, y, T_WORD64, slow); ms_word64_arith(M, MS_MUL); ms_set_num64(M, d, T_WORD64, R_S0, slow); break;
    case PRIM_word64_div: case PRIM_word64_mod:
        if (div_const(j, p, d, x, y, slow)) break;
        ms_two_num64(M, x, y, T_WORD64, slow);
        as_test_rr(A, R_S1, R_S1);
        as_jcc(A, CC_E, slow);
        as_udivmod(A, R_S1);
        if (p == PRIM_word64_mod) as_mov_rr(A, R_S0, R_S2);
        ms_set_num64(M, d, T_WORD64, R_S0, slow);
        break;
    case PRIM_word64_lt: ms_two_num64(M, x, y, T_WORD64, slow); as_cmp_rr(A, R_S0, R_S1); set_bool(j, d, CC_B); break;
    case PRIM_word64_le: ms_two_num64(M, x, y, T_WORD64, slow); as_cmp_rr(A, R_S0, R_S1); set_bool(j, d, CC_BE); break;
    case PRIM_word64_gt: ms_two_num64(M, x, y, T_WORD64, slow); as_cmp_rr(A, R_S0, R_S1); set_bool(j, d, CC_A); break;
    case PRIM_word64_ge: ms_two_num64(M, x, y, T_WORD64, slow); as_cmp_rr(A, R_S0, R_S1); set_bool(j, d, CC_AE); break;
    case PRIM_word64_order: ms_two_num64(M, x, y, T_WORD64, slow); as_cmp_rr(A, R_S0, R_S1); set_order(j, d, CC_AE, CC_A); break;
    case PRIM_word64_andb: ms_two_num64(M, x, y, T_WORD64, slow); ms_word64_arith(M, MS_AND); ms_set_num64(M, d, T_WORD64, R_S0, slow); break;
    case PRIM_word64_orb: ms_two_num64(M, x, y, T_WORD64, slow); ms_word64_arith(M, MS_OR); ms_set_num64(M, d, T_WORD64, R_S0, slow); break;
    case PRIM_word64_xorb: ms_two_num64(M, x, y, T_WORD64, slow); ms_word64_arith(M, MS_XOR); ms_set_num64(M, d, T_WORD64, R_S0, slow); break;
    case PRIM_word64_notb: ms_one_num64(M, x, T_WORD64, slow); ms_word64_not(M); ms_set_num64(M, d, T_WORD64, R_S0, slow); break;
    case PRIM_word64_lsl: case PRIM_word64_lsr: {
        /* the count is a word; 64 or more gives 0, where the machine would take it mod 64 */
        AsmLabel ok, done; as_label_init(&ok); as_label_init(&done);
        ms_one_num64(M, x, T_WORD64, slow);
        ms_shift_count(M, y, slow);
        as_cmp_ri(A, R_S1, 64);
        as_jcc(A, CC_B, &ok);
        as_xor_rr(A, R_S0, R_S0);
        as_jmp(A, &done);
        as_bind(A, &ok);
        if (p == PRIM_word64_lsl) as_shl_rr(A, R_S0); else as_shr_rr(A, R_S0);
        as_bind(A, &done);
        ms_set_num64(M, d, T_WORD64, R_S0, slow);
        as_label_free(&ok); as_label_free(&done);
        break;
    }
    /* the same 64 bits, read as the other type */
    case PRIM_word64_to_int64: ms_one_num64(M, x, T_WORD64, slow); ms_set_num64(M, d, T_INT64, R_S0, slow); break;
    case PRIM_word64_from_int64: ms_one_num64(M, x, T_INT64, slow); ms_set_num64(M, d, T_WORD64, R_S0, slow); break;
#ifndef RUNE_INT64
    case PRIM_int64_to_int: ms_one_num64(M, x, T_INT64, slow); ms_num64_as_int(M, slow); ms_set_num(M, d, T_INT, R_S0, slow); break;
    case PRIM_int64_from_int: ms_one_imm(M, x, T_INT, slow); ms_untag(M, R_S0, T_INT); ms_set_num64(M, d, T_INT64, R_S0, slow); break;
    case PRIM_word64_to_int: ms_one_num64(M, x, T_WORD64, slow); ms_word64_as_int(M, slow); ms_set_num(M, d, T_INT, R_S0, slow); break;
    case PRIM_word64_to_int_x: ms_one_num64(M, x, T_WORD64, slow); ms_num64_as_int(M, slow); ms_set_num(M, d, T_INT, R_S0, slow); break;
    case PRIM_word64_from_int: ms_one_imm(M, x, T_INT, slow); ms_untag(M, R_S0, T_INT); ms_set_num64(M, d, T_WORD64, R_S0, slow); break;
    case PRIM_word64_to_word: ms_one_num64(M, x, T_WORD64, slow); ms_word64_as_word(M); ms_set_num(M, d, T_WORD, R_S0, slow); break;
    case PRIM_word64_from_word: ms_one_imm(M, x, T_WORD, slow); ms_untag(M, R_S0, T_WORD); ms_set_num64(M, d, T_WORD64, R_S0, slow); break;
    /* the word's top bit, bit 62 of its 63, is bit 63 of its word: an arithmetic shift extends it */
    case PRIM_word64_from_word_x: ms_one_imm(M, x, T_WORD, slow); ms_untag(M, R_S0, T_INT); ms_set_num64(M, d, T_WORD64, R_S0, slow); break;
#endif

    case PRIM_real_add: two_real(j, x, y, slow); as_fadd(A, F_S0, F_S1); set_real(j, d, slow); break;
    case PRIM_real_sub: two_real(j, x, y, slow); as_fsub(A, F_S0, F_S1); set_real(j, d, slow); break;
    case PRIM_real_mul: two_real(j, x, y, slow); as_fmul(A, F_S0, F_S1); set_real(j, d, slow); break;
    case PRIM_real_div: two_real(j, x, y, slow); as_fdiv(A, F_S0, F_S1); set_real(j, d, slow); break;
    case PRIM_real_neg:
        ms_load_real(M, F_S0, x, slow);
        as_fmov_rf(A, R_S0, F_S0);
        as_mov_ri(A, R_S1, INT64_MIN);   /* the sign bit */
        as_xor_rr(A, R_S0, R_S1);
        as_fmov_fr(A, F_S0, R_S0);
        set_real(j, d, slow);
        break;
    case PRIM_real_abs:
        ms_load_real(M, F_S0, x, slow);
        as_fmov_rf(A, R_S0, F_S0);
        as_mov_ri(A, R_S1, INT64_MAX);   /* all but the sign bit */
        as_and_rr(A, R_S0, R_S1);
        as_fmov_fr(A, F_S0, R_S0);
        set_real(j, d, slow);
        break;
    /* An int as a real is one conversion, rounded as the mode says, which is
       what C's cast is (docs/plans/performance-64bit.md, the work after the
       heap layout, 1). */
    case PRIM_int_to_real:
        ms_check_tag(M, x, T_INT, slow);
        ms_load_payload(M, R_S0, x);
        as_cvt_i2f(A, F_S0, R_S0);
        set_real(j, d, slow);
        break;
    /* A real as an int, truncated, or its floor or ceiling: the truncation
       is one conversion, and the floor is one less where the truncation is
       above the real, the ceiling one more where it is below. What 63 bits
       do not hold -- a real too large, an infinity, and a NaN, which the
       conversion makes such a number or which leaves at once -- goes to the
       primitive, which raises Overflow or Domain. real_round stays there:
       it rounds a tie to even whatever the rounding mode is. */
    case PRIM_real_trunc: case PRIM_real_floor: case PRIM_real_ceil: {
        ms_load_real(M, F_S0, x, slow);
        as_cvt_f2i(A, R_S0, F_S0, slow);
        if (p != PRIM_real_trunc) {
            AsmLabel done; as_label_init(&done);
            as_cvt_i2f(A, F_S1, R_S0);   /* the truncation, as a real: exact, since a real that large is whole */
            if (p == PRIM_real_floor) { as_fcmp(A, F_S0, F_S1); as_jcc(A, CC_FAE, &done); as_sub_ri(A, R_S0, 1); }
            else { as_fcmp(A, F_S1, F_S0); as_jcc(A, CC_FAE, &done); as_add_ri(A, R_S0, 1); }
            as_bind(A, &done);
            as_label_free(&done);
        }
        as_mov_rr(A, R_S1, R_S0);
        as_add_rr(A, R_S1, R_S0);        /* twice the number: an overflow where 63 bits do not hold it */
        as_jcc(A, CC_O, slow);
        ms_set_payload(M, d, T_INT, R_S0, slow);
        break;
    }
    /* sin and the like: the C library's function, which is all the
       primitive does, called directly with the double, the live homes it
       would clobber kept around it as they are (no sync, no reload); a
       result with no immediate is the primitive's own slow path, which
       does the same from the slots */
    case PRIM_real_exp: case PRIM_real_ln: case PRIM_real_sin: case PRIM_real_cos: case PRIM_real_tan:
    case PRIM_real_atan: case PRIM_real_sinh: case PRIM_real_cosh: case PRIM_real_tanh:
        ms_load_real(M, F_S0, x, slow);
        ms_call_pure(M, jit_libm_of(p), j->next, d);
        set_real(j, d, slow);
        break;
    case PRIM_real_atan2: case PRIM_real_pow:
        two_real(j, x, y, slow);
        ms_call_pure(M, jit_libm_of(p), j->next, d);
        set_real(j, d, slow);
        break;
    case PRIM_real_sqrt:   /* sqrtsd is what sqrt gives, a NaN for a negative (M10) */
        ms_load_real(M, F_S0, x, slow);
        as_fsqrt(A, F_S0, F_S0);
        set_real(j, d, slow);
        break;
    /* a comparison with a NaN is false: CC_FA and CC_FAE are the target's
       conditions that read an unordered pair as false (asm.h); x < y is
       y > x */
    case PRIM_real_lt: two_real(j, y, x, slow); as_fcmp(A, F_S0, F_S1); set_bool(j, d, CC_FA); break;
    case PRIM_real_le: two_real(j, y, x, slow); as_fcmp(A, F_S0, F_S1); set_bool(j, d, CC_FAE); break;
    case PRIM_real_gt: two_real(j, x, y, slow); as_fcmp(A, F_S0, F_S1); set_bool(j, d, CC_FA); break;
    case PRIM_real_ge: two_real(j, x, y, slow); as_fcmp(A, F_S0, F_S1); set_bool(j, d, CC_FAE); break;
    case PRIM_real_eq:
        two_real(j, x, y, slow);
        as_fcmp(A, F_S0, F_S1);
        set_bool(j, d, CC_FE);   /* equal and ordered */
        break;

    case PRIM_char_ord: ms_one_imm(M, x, T_CHAR, slow); ms_set_num(M, d, T_INT, R_S0, slow); break;
    case PRIM_char_lt: compare(j, d, x, y, T_CHAR, CC_L, slow); break;
    case PRIM_char_le: compare(j, d, x, y, T_CHAR, CC_LE, slow); break;
    case PRIM_char_gt: compare(j, d, x, y, T_CHAR, CC_G, slow); break;
    case PRIM_char_ge: compare(j, d, x, y, T_CHAR, CC_GE, slow); break;
    case PRIM_char_order: two(j, x, y, T_CHAR, slow); as_cmp_rr(A, R_S0, R_S1); set_order(j, d, CC_GE, CC_G); break;

    case PRIM_string_size: length_of(j, d, x, K_STRING, slow); break;
    case PRIM_string_sub:
        ms_load_obj(M, R_S0, x, K_STRING, slow);
        index_of(j, y, slow);
        ms_string_byte(M, R_S1, R_S0, R_S1);
        ms_set_reg(M, d, T_CHAR, R_S1);
        break;
    case PRIM_ref_get: ms_load_obj(M, R_S0, x, K_REF, slow); ms_load_field(M, d, R_S0, 0); break;
    /* a suspension of a fresh closure (haskell98 M9b; E2's prototype had
       it in line): one that captures is made in place, its kind rewritten,
       the collector's bits kept (fastprim.h); one that captures nothing, of
       a length below 2, may be a constant the program shares, and the
       suspension is made beside it, of its function, as the primitive makes
       it (prims.c, p_thunk_make): an allocation in line, as ref_new's */
    case PRIM_thunk_make: {
        AsmLabel captures, done; as_label_init(&captures); as_label_init(&done);
        ms_load_obj(M, R_S0, x, K_CLOSURE, slow);
        ms_load_len(M, R_S1, R_S0);
        as_cmp_ri(A, R_S1, 2);
        as_jcc(A, CC_AE, &captures);
        alloc(j, K_THUNK, THUNK_UNEVALUATED, 1, FILL_SUSP, d, x, 0, NULL);
        as_jmp(A, &done);
        as_bind(A, &captures);
        ms_set_kind(M, R_S0, K_THUNK, R_S1);
        ms_set_reg(M, d, T_PTR, R_S0);
        as_bind(A, &done);
        as_label_free(&captures); as_label_free(&done);
        break;
    }
    case PRIM_thunk_selector: mark_selector(j, d, x, y, z, slow); break;
    case PRIM_ref_set:
        ms_need_word(M, y);
        ms_load_obj(M, R_S0, x, K_REF, slow);
        ms_need_unmarked(M, slow);
        ms_set_field(M, R_S0, 0, y);
        ms_set(M, d, T_UNIT, 0);
        break;
    case PRIM_array_length: length_of(j, d, x, K_ARRAY, slow); break;
    case PRIM_array_sub:
        ms_load_obj(M, R_S0, x, K_ARRAY, slow);
        index_of(j, y, slow);
        element(j);
        ms_load_field(M, d, R_S0, 0);
        break;
    case PRIM_array_update:
        ms_need_word(M, z);
        ms_load_obj(M, R_S0, x, K_ARRAY, slow);
        index_of(j, y, slow);
        ms_need_unmarked(M, slow);
        ms_set_element(M, R_S0, R_S1, z);
        ms_set(M, d, T_UNIT, 0);
        break;
    /* Cells that fibers share (Atomic; the concurrent-runtime roadmap's
       D49; fastprim.h): a ref's field and an array's element, each read or
       written in one step (masm.h, ms_exchange_field), a store through the
       barrier before it. The slow path, which does the primitive again from
       its start, is taken before the step alone. */
    case PRIM_atomic_get: case PRIM_atomic_ticket: ms_load_obj(M, R_S0, x, K_REF, slow); ms_load_field(M, d, R_S0, 0); break;
    case PRIM_atomic_set: case PRIM_atomic_exchange:
        ms_need_word(M, y);
        ms_load_obj(M, R_S0, x, K_REF, slow);
        ms_need_unmarked(M, slow);
        ms_exchange_field(M, R_S0, R_S0, y);
        if (p == PRIM_atomic_set) ms_set(M, d, T_UNIT, 0); else ms_set_bits(M, d, R_S2);
        break;
    case PRIM_atomic_swap:
        ms_need_word(M, y); ms_need_word(M, z);
        ms_load_obj(M, R_S1, x, K_REF, slow);
        ms_need_unmarked(M, slow);
        ms_swap_field(M, R_S1, R_S1, y, z);
        set_bool(j, d, CC_E);
        break;
    case PRIM_atomic_add:
        ms_need_word(M, y);
        ms_load_obj(M, R_S1, x, K_REF, slow);
        ms_load_bits(M, R_S3, y);
        if (!ms_imm_trusted(M, y, T_INT)) { as_test_ri(A, R_S3, 1); as_jcc(A, CC_E, slow); }
        ms_add_field(M, R_S1, R_S3, R_S0, R_S2, slow);
        ms_set_bits(M, d, R_S0);
        break;
    case PRIM_atomic_array_get: case PRIM_atomic_array_ticket:
        ms_load_obj(M, R_S0, x, K_ARRAY, slow);
        index_of(j, y, slow);
        element(j);
        ms_load_field(M, d, R_S0, 0);
        break;
    case PRIM_atomic_array_set: case PRIM_atomic_array_exchange:
        ms_need_word(M, z);
        ms_load_obj(M, R_S0, x, K_ARRAY, slow);
        index_of(j, y, slow);
        ms_need_unmarked(M, slow);
        ms_element_address(M, R_S1, R_S0, R_S1);
        ms_exchange_field(M, R_S0, R_S1, z);
        if (p == PRIM_atomic_array_set) ms_set(M, d, T_UNIT, 0); else ms_set_bits(M, d, R_S2);
        break;
    case PRIM_atomic_array_swap:
        ms_need_word(M, z); ms_need_word(M, w);
        ms_load_obj(M, R_S0, x, K_ARRAY, slow);
        index_of(j, y, slow);
        ms_need_unmarked(M, slow);
        ms_element_address(M, R_S1, R_S0, R_S1);
        ms_swap_field(M, R_S0, R_S1, z, w);
        set_bool(j, d, CC_E);
        break;
    /* the interrupt's mask, where no interrupt and no limit's exception
       waits (fastprim.h), nor, among several workers, the end of a turn that
       was put off until the mask goes: whatever is to be done as it goes is
       in one of these two words */
    case PRIM_rt_interrupt_mask:
        ms_check_tag(M, x, T_CON0, slow);
        if (M->shares) {   /* the user's is the first worker's, till that gives it to whoever asked for it */
            as_ld64(A, R_S0, VMR, OFF(shared));
            as_ld64(A, R_S0, R_S0, (int32_t)offsetof(VMShared, workers));
            as_cmp32_mi(A, R_S0, OFF(interrupt), 0);
            as_jcc(A, CC_NE, slow);
        }
        as_cmp32_mi(A, VMR, OFF(interrupt), 0);
        as_jcc(A, CC_NE, slow);
        ms_load_payload(M, R_S1, x);
        as_ld64(A, R_S2, VMR, OFF(fiber));
        as_cmp32_mi(A, R_S2, FIBER_OFF(pending), 0);
        as_jcc(A, CC_NE, slow);
        if (dead_after(j, d)) { as_st32(A, R_S2, FIBER_OFF(interrupt_mask), R_S1); break; }
        as_ld32(A, R_S0, R_S2, FIBER_OFF(interrupt_mask));   /* 0 or 1, the bool's own payload */
        as_st32(A, R_S2, FIBER_OFF(interrupt_mask), R_S1);
        ms_set_reg(M, d, T_CON0, R_S0);
        break;
    /* The arrays of bytes and of reals (heap-layout M8): an element is a
       byte, or the double itself, which goes to a home and comes from one
       with no word between. */
    case PRIM_bytes_length: length_of(j, d, x, K_BYTES, slow); break;
    case PRIM_bytes_sub:
        ms_load_obj(M, R_S0, x, K_BYTES, slow);
        index_of(j, y, slow);
        ms_string_byte(M, R_S1, R_S0, R_S1);
        ms_set_reg(M, d, T_CHAR, R_S1);
        break;
    case PRIM_bytes_update:
        ms_load_obj(M, R_S0, x, K_BYTES, slow);
        index_of(j, y, slow);
        ms_check_tag(M, z, T_CHAR, slow);
        ms_load_payload(M, R_S2, z);
        as_add_rr(A, R_S0, R_S1);
        as_st8(A, R_S0, (int32_t)sizeof(Obj), R_S2);
        ms_set(M, d, T_UNIT, 0);
        break;
    case PRIM_reals_length: length_of(j, d, x, K_REALS, slow); break;
    case PRIM_reals_sub:
        ms_load_obj(M, R_S0, x, K_REALS, slow);
        index_of(j, y, slow);
        element(j);
        as_fld(A, F_S0, R_S0, (int32_t)sizeof(Obj));
        set_real(j, d, slow);
        break;
    case PRIM_reals_update:
        ms_load_real(M, F_S0, z, slow);
        ms_load_obj(M, R_S0, x, K_REALS, slow);
        index_of(j, y, slow);
        element(j);
        as_fst(A, R_S0, (int32_t)sizeof(Obj), F_S0);
        ms_set(M, d, T_UNIT, 0);
        break;
    case PRIM_vector_length: length_of(j, d, x, K_TUPLE, slow); break;
    case PRIM_vector_sub:
        ms_load_obj(M, R_S0, x, K_TUPLE, slow);
        index_of(j, y, slow);
        element(j);
        ms_load_field(M, d, R_S0, 0);
        break;
    }
    as_bind(A, &M->slow[which]->back);
    /* a comparison leaves its bool in the flags, for the branch after
       (M7): said to the walk, and to its slow path */
    switch (p) {
    case PRIM_poly_eq: case PRIM_imm_eq: case PRIM_string_eq: case PRIM_ptr_eq:
    case PRIM_string_lt: case PRIM_string_le: case PRIM_string_gt: case PRIM_string_ge:
    case PRIM_int_lt: case PRIM_int_le: case PRIM_int_gt: case PRIM_int_ge:
    case PRIM_word_lt: case PRIM_word_le: case PRIM_word_gt: case PRIM_word_ge:
    case PRIM_real_lt: case PRIM_real_le: case PRIM_real_gt: case PRIM_real_ge: case PRIM_real_eq:
    case PRIM_char_lt: case PRIM_char_le: case PRIM_char_gt: case PRIM_char_ge:
    case PRIM_atomic_swap: case PRIM_atomic_array_swap:
        j->flags_for = d;
        M->slow[which]->c = 1;
        break;
    default: break;
    }
    return 1;
}

/* a primitive not done in line, called as the loop calls it (M7): its
   arguments pushed above the registers, the VM exact, the primitive's own
   C, and the result it left on the stack taken into d; after a raise, on
   in the handler's code where it has some (the handler a raise pops is
   still at hp), else the interpreter, which finds its code if any */
void emit_PRIM(Jit *j, uint32_t pc, int32_t a, int32_t b, const uint8_t *L, uint32_t n) {
    (void)pc;
    if (prim_inline(j, a, b, L, n)) return;
    AsmLabel raised, hand, done; as_label_init(&raised); as_label_init(&hand); as_label_init(&done);
    tally(j, JIT_PRIMS + a, R_S0);
    for (uint32_t i = 0; i < n; i++) ms_need_word(M, read_i32(L + 4 * i));   /* before anything is pushed */
    for (uint32_t i = 0; i < n; i++) ms_copy(M, (int32_t)(j->m.nlocals + i), read_i32(L + 4 * i));
    ms_sync(M, j->next, (int)n);
    if (M->shares && !reg_prim_alone(a)) {   /* of a worker among several, with what it needs (many_loop.c) */
        as_mov_ri(A, ms_arg(M, 1), a);
        ms_call(M, (MsHelper)jit_h_prim_call);
    } else ms_call(M, (MsHelper)prim_table[a]);
    as_cmp_ri(A, R_S0, 1);
    as_jcc(A, CC_E, &raised);
    ms_reload(M);
    if (a == PRIM_foreign || a == PRIM_address_call) {   /* a callback's instructions */
        as_ld64(A, COUNTR, VMR, OFF(instructions));
        if (M->ahead) as_add_ri(A, COUNTR, (int32_t)M->ahead);
    }
    as_test_rr(A, R_S0, R_S0);
    as_jcc(A, CC_NE, jit_fatal(j, FATAL_NEW_WORLD, 0, 0, 0));
    ms_copy(M, b, (int32_t)j->m.nlocals);
    as_jmp(A, &done);
    as_bind(A, &raised);
    ms_reload_frame(M);   /* the handler's */
    as_ld64(A, R_S1, VMR, OFF(hp));
    as_mov_ri(A, R_S0, (int64_t)sizeof(Handler));
    as_mul_rr(A, R_S1, R_S0);
    as_add_rm(A, R_S1, VMR, OFF(handlers));
    as_ld64(A, R_S0, R_S1, (int32_t)offsetof(Handler, native));
    as_test_rr(A, R_S0, R_S0);
    as_jcc(A, CC_E, &hand);
    as_ld64(A, COUNTR, VMR, OFF(instructions));   /* the count the sync gave, which the rest of the run is not in (D9 B) */
    as_jmp_r(A, R_S0);
    as_bind(A, &hand);
    ms_handback(M, RUN_INTERP);
    as_bind(A, &done);
    as_label_free(&raised); as_label_free(&hand); as_label_free(&done);
}

/* an object of n fields, fast in line or through the helper, then filled
   and stored into d */
static void alloc(Jit *j, int kind, int contag, uint32_t n, int fill, int32_t d, int32_t a, int32_t b, const uint8_t *L) {
    /* the words the fill stores, asked for before the object is there: a
       real that must be boxed is boxed by a helper that may collect */
    switch (fill) {
    case FILL_LIST: for (uint32_t i = 0; i < n; i++) ms_need_word(M, read_i32(L + 4 * i)); break;
    case FILL_ONE: ms_need_word(M, a); break;
    case FILL_CLOSURE: for (uint32_t i = 0; i + 1 < n; i++) ms_need_word(M, read_i32(L + 4 * i)); break;
    case FILL_MKEXN: ms_need_word(M, a); ms_need_word(M, b); break;
    case FILL_SUSP: ms_need_word(M, a); break;
    default: break;
    }
    AsmLabel *slow = jit_alloc_slow(j, kind, contag, n, fill, d, a, b, L);
    if (!slow) return;
    /* the slow path's index, not its address: the fill may add a slow path
       of its own, and ms_slow moves the array as it grows */
    int which = j->m.nslow - 1;
    ms_alloc(M, kind, contag, n, slow);
    jit_fill(j, kind, fill, n, d, a, b, L);
    as_bind(A, &j->m.slow[which]->back);
}
void emit_TUPLE(Jit *j, uint32_t pc, int32_t a, int32_t b, const uint8_t *L, uint32_t n) {
    (void)pc; (void)b;
    if (n == 0) { ms_set(M, a, T_UNIT, 0); return; }
    alloc(j, K_TUPLE, 0, n, FILL_LIST, a, 0, 0, L);
}
void emit_CLOSURE(Jit *j, uint32_t pc, int32_t a, int32_t b, int32_t c, const uint8_t *L, uint32_t n) {
    (void)pc; (void)c;
    alloc(j, K_CLOSURE, 0, n + 1, FILL_CLOSURE, a, b, 0, L);
}
/* D15 C: a closure of c parameters says c in its contag (src/isa/regs.sml) */
void emit_CLOSUREN(Jit *j, uint32_t pc, int32_t a, int32_t b, int32_t c, int32_t d, const uint8_t *L, uint32_t n) {
    (void)pc; (void)d;
    if (c < 2) { jit_unsupported(j); return; }
    alloc(j, K_CLOSURE, c, n + 1, FILL_CLOSURE, a, (int32_t)CLOSURE_NARY(b), 0, L);   /* field 0 no function (item 24) */
}
void emit_SELECT(Jit *j, uint32_t pc, int32_t a, int32_t b, int32_t c) {
    (void)pc;
    ms_load_obj(M, R_S0, c, K_TUPLE, jit_fatal(j, FATAL_EXPECT_TUPLE, 0, 0, 0));
    if (!ms_trusts(M, c, K_TUPLE)) {   /* the tuple has the field, by its type (tier 2, M10) */
        ms_need_len(M, R_S0, (uint32_t)b, jit_fatal(j, FATAL_TUPLE_INDEX, b, 0, 0));
    }
    ms_load_field(M, a, R_S0, (uint32_t)b);
}
void emit_CON(Jit *j, uint32_t pc, int32_t a, int32_t b, int32_t c) {
    (void)pc;
    alloc(j, K_CON, b, 1, FILL_ONE, a, c, 0, NULL);
}
/* --checked: the tag of the constructor in rax against t */
/* the constructor's tag tested where the VM runs under --checked (D14),
   which is the command line's, set before any code is made: compiled in
   there alone (native-frames.md, M2) */
static void checked_tag(Jit *j, int32_t t, int what) {
    if (!j->vm->shared->checked) return;
    ms_load_contag(M, R_S1, R_S0);
    as_cmp_ri(A, R_S1, t);
    /* the message names the tag found, which is in rcx */
    as_jcc(A, CC_NE, jit_fatal(j, what, 0, t, 1));
}
void emit_DECON(Jit *j, uint32_t pc, int32_t a, int32_t b, int32_t c) {
    (void)pc;
    ms_load_obj(M, R_S0, b, K_CON, jit_fatal(j, FATAL_EXPECT_CON, 0, 0, 0));
    checked_tag(j, c, FATAL_DECON_TAG);
    ms_load_field(M, a, R_S0, 0);
}
void emit_CONTAG(Jit *j, uint32_t pc, int32_t a, int32_t b) {
    (void)pc;
    ms_load_tag_of_con(M, R_S0, b, jit_fatal(j, FATAL_CONTAG, 0, 0, 0));
    ms_set_reg(M, a, T_INT, R_S0);
}
void emit_NEWEXN(Jit *j, uint32_t pc, int32_t a, int32_t b) {
    (void)pc;
    alloc(j, K_EXNCON, 0, 1, FILL_NEWEXN, a, b, 0, NULL);
}
void emit_BUILTINEXN(Jit *j, uint32_t pc, int32_t a, int32_t b) {
    (void)pc;
    as_ld64(A, R_S0, VMR, OFF(shared));
    as_ld64(A, R_S0, R_S0, SHARED_OFF(builtin_exns) + 8 * b);
    ms_set_reg(M, a, T_PTR, R_S0);
}
void emit_MKEXN(Jit *j, uint32_t pc, int32_t a, int32_t b, int32_t c) {
    (void)pc;
    alloc(j, K_EXN, 0, 2, FILL_MKEXN, a, b, c, NULL);
}
void emit_EXNCON(Jit *j, uint32_t pc, int32_t a, int32_t b) {
    (void)pc;
    ms_load_obj(M, R_S0, b, K_EXN, jit_fatal(j, FATAL_EXPECT_EXN, 0, 0, 0));
    ms_load_field(M, a, R_S0, 0);
}
void emit_EXNARG(Jit *j, uint32_t pc, int32_t a, int32_t b) {
    (void)pc;
    ms_load_obj(M, R_S0, b, K_EXN, jit_fatal(j, FATAL_EXPECT_EXN, 0, 0, 0));
    ms_load_field(M, a, R_S0, 1);
}
void emit_SETENV(Jit *j, uint32_t pc, int32_t a, int32_t b, int32_t c) {
    (void)pc;
    ms_need_word(M, c);
    ms_load_obj(M, R_S0, a, K_CLOSURE, jit_fatal(j, FATAL_EXPECT_CLOSURE, 0, 0, 0));
    ms_need_len(M, R_S0, (uint32_t)b + 1, jit_fatal(j, FATAL_ENV_RANGE, b, 0, 0));
    /* while the low-pause collector's cycle marks, the store in C, through
       the barrier (compile.c, SLOW_SETENV) */
    Slow *s = ms_slow(M, SLOW_SETENV, j->next);
    if (s) { s->a = a; s->b = b; s->c = c; ms_need_unmarked(M, &s->here); }
    ms_set_field(M, R_S0, (uint32_t)b + 1, c);
    if (s) as_bind(A, &s->back);
}
/* --jit-profile (M8): the count at s's field; add clobbers the flags, so
   after any branch on them */
static void count_site(Jit *j, Site *s, int field) {
    as_mov_ri(A, R_S6, (int64_t)(intptr_t)((char *)s + field));
    as_add_mi(A, R_S6, 0, 1);
}
void emit_JUMP(Jit *j, uint32_t pc, int32_t a) {
    /* a jump back is a loop's: counted under --jit-profile (M8) */
    if ((uint32_t)a <= pc) { Site *s = jit_site(j, SITE_LOOP, pc); if (s) count_site(j, s, (int)offsetof(Site, n0)); }
    as_jmp(A, jit_label(j, (uint32_t)a));
}
/* a branch, its two ways counted under --jit-profile: the way taken
   through a stub after the code (the flags of a fused comparison are
   live, so the count of the way not taken comes after the jump) */
static void branch(Jit *j, uint32_t pc, int32_t a, int32_t b, int cc, int what) {
    Site *s = jit_site(j, SITE_BRANCH, pc);
    if (s) {
        Slow *st = ms_slow(M, SLOW_TAKEN, j->next);
        if (!st) return;
        st->L = (const uint8_t *)s;
        st->a = b;
        int which = M->nslow - 1;
        if (j->flags_prev == a) as_jcc(A, j->cc_prev >= 0 ? (cc == CC_NE ? j->cc_prev : cc_not(j->cc_prev)) : cc, &M->slow[which]->here);
        else {
            ms_check_tag(M, a, T_CON0, jit_fatal(j, what, 0, 0, 0));
            ms_test_false(M, a);
            as_jcc(A, cc, &M->slow[which]->here);
        }
        count_site(j, s, (int)offsetof(Site, n1));
        return;
    }
    if (j->flags_prev == a) {   /* the bool's flags (ZF: false), or the comparison's own (cc_prev, M6) */
        as_jcc(A, j->cc_prev >= 0 ? (cc == CC_NE ? j->cc_prev : cc_not(j->cc_prev)) : cc, jit_label(j, (uint32_t)b));
        return;
    }
    ms_check_tag(M, a, T_CON0, jit_fatal(j, what, 0, 0, 0));
    ms_test_false(M, a);
    as_jcc(A, cc, jit_label(j, (uint32_t)b));
}
/* a branch on the bool a comparison just left in the flags (M7): no tag
   test, since the comparison made it, and no load */
void emit_JUMPIF(Jit *j, uint32_t pc, int32_t a, int32_t b) { branch(j, pc, a, b, CC_NE, FATAL_JUMPIF); }
void emit_JUMPIFNOT(Jit *j, uint32_t pc, int32_t a, int32_t b) { branch(j, pc, a, b, CC_E, FATAL_JUMPIFNOT); }
void emit_JUMPIFNOTTAG(Jit *j, uint32_t pc, int32_t a, int32_t b, int32_t c) {
    (void)pc;
    ms_jump_unless_tag(M, a, c, jit_label(j, (uint32_t)b), jit_fatal(j, FATAL_JUMPIFNOTTAG, 0, 0, 0));
}
/* A switch of few cases, at most SWITCH_FEW entries of its table of b
   that do not go where the rest does: told apart by comparisons, as native
   code tells them (select.sml, tableMin), one jump through a table being
   mispredicted more often. R_S0 is the entry's number, unsigned, past the
   table where it is b or more. The entries in order, each compared with;
   where one is the least the number may be, one comparison with the next
   number tells the two apart. What goes past the table runs what follows
   it, a JUMP to the rest perhaps, which counts one instruction, and what
   goes to the rest through the table does not run it. 0 where the entries
   are more. */
enum { SWITCH_FEW = 4 };
static int switch_few(Jit *j, uint32_t table, int32_t b) {
    const uint8_t *code = j->vm->prog.code;
    uint32_t past = table + 5 * (uint32_t)b;
    uint32_t rest = past < j->to && code[past] == ROP_JUMP ? (uint32_t)read_i32(code + past + 1) : past;
    int32_t key[SWITCH_FEW];
    uint32_t to[SWITCH_FEW];
    int n = 0, over = 0;
    /* where the table's holes go: to what follows it, or past that JUMP */
    int holes = 0;
    for (int32_t k = 0; k < b && !holes; k++) holes = (uint32_t)read_i32(code + table + 5 * (uint32_t)k + 1) == rest;
    if (!holes) rest = past;
    for (int32_t k = 0; k < b && !over; k++) {
        uint32_t t = (uint32_t)read_i32(code + table + 5 * (uint32_t)k + 1);
        if (t == rest) continue;
        if (n == SWITCH_FEW) over = 1; else { key[n] = k; to[n++] = t; }
    }
    if (over) return 0;
    int32_t low = 0;   /* the least the number may be, while the entries go on from 0 */
    for (int i = 0; i < n; i++) {
        if (key[i] == low && i + 1 < n && key[i + 1] == low + 1) {
            as_cmp_ri(A, R_S0, key[i + 1]);
            as_jcc(A, CC_B, jit_label(j, to[i]));
            as_jcc(A, CC_E, jit_label(j, to[i + 1]));
            low = key[++i] + 1;
        } else {
            as_cmp_ri(A, R_S0, key[i]);
            as_jcc(A, CC_E, jit_label(j, to[i]));
            if (key[i] == low) low++;
        }
    }
    if (rest != past) {
        as_cmp_ri(A, R_S0, b);
        as_jcc(A, CC_B, jit_label(j, rest));
    }
    as_jmp(A, jit_label(j, past));
    return 1;
}
/* the table of n JUMPs after the instruction is a table of offsets here:
   the tag's entry, from the table's start, added to it and jumped to */
void emit_SWITCH(Jit *j, uint32_t pc, int32_t a, int32_t b) {
    const uint8_t *code = j->vm->prog.code;
    uint32_t table = j->next;
    AsmLabel past, tbl; as_label_init(&past); as_label_init(&tbl);
    ms_load_tag_of_con(M, R_S0, a, jit_fatal(j, FATAL_SWITCH, 0, 0, 0));
    if (switch_few(j, table, b)) { as_label_free(&past); as_label_free(&tbl); return; }
    as_cmp_ri(A, R_S0, b);
    as_jcc(A, CC_AE, &past);   /* unsigned: a negative tag is past it too */
    as_lea_label(A, R_S1, &tbl);
    as_ld32sx(A, R_S2, R_S1, R_S0);
    as_add_rr(A, R_S1, R_S2);
    as_jmp_r(A, R_S1);
    as_bind(A, &tbl);
    size_t table_at = A->n;
    for (int32_t k = 0; k < b; k++) {
        size_t at = A->n;
        as_u32(A, 0);
        as_offset32_at(A, at, table_at, jit_label(j, (uint32_t)read_i32(code + table + 5 * (uint32_t)k + 1)));
    }
    as_bind(A, &past);
    as_jmp(A, jit_label(j, table + 5 * (uint32_t)b));
    as_label_free(&past); as_label_free(&tbl);
    (void)pc;
}
/* SWITCHINT (big-adts M9) and SWITCHWORD (F3): the int, char or word less
   the base c, through the table as SWITCH's; a value below c is past it,
   unsigned. A word's payload is read as an int's: one of 2^62 or more is
   negative there, and as far past the table, whose keys are below 2^30.
   With 64 bits kept (RUNE_INT64, D2 A) a value past 63 bits is a box, never
   in a table: past it, as the C engines go (F3; it was the fatal error). */
static void emit_switch_value(Jit *j, int32_t a, int32_t b, int32_t c, int tag, int fatal) {
    const uint8_t *code = j->vm->prog.code;
    uint32_t table = j->next;
    AsmLabel past, tbl; as_label_init(&past); as_label_init(&tbl);
#ifdef RUNE_INT64
    (void)fatal;
    ms_check_tag(M, a, tag, &past);
#else
    ms_check_tag(M, a, tag, jit_fatal(j, fatal, 0, 0, 0));
#endif
    ms_load_payload(M, R_S0, a);
    if (c != 0) as_sub_ri(A, R_S0, c);
#ifndef RUNE_INT64   /* (whose boxes go to past, bound below) */
    if (switch_few(j, table, b)) { as_label_free(&past); as_label_free(&tbl); return; }
#endif
    as_cmp_ri(A, R_S0, b);
    as_jcc(A, CC_AE, &past);
    as_lea_label(A, R_S1, &tbl);
    as_ld32sx(A, R_S2, R_S1, R_S0);
    as_add_rr(A, R_S1, R_S2);
    as_jmp_r(A, R_S1);
    as_bind(A, &tbl);
    size_t table_at = A->n;
    for (int32_t k = 0; k < b; k++) {
        size_t at = A->n;
        as_u32(A, 0);
        as_offset32_at(A, at, table_at, jit_label(j, (uint32_t)read_i32(code + table + 5 * (uint32_t)k + 1)));
    }
    as_bind(A, &past);
    as_jmp(A, jit_label(j, table + 5 * (uint32_t)b));
    as_label_free(&past); as_label_free(&tbl);
}
void emit_SWITCHINT(Jit *j, uint32_t pc, int32_t a, int32_t b, int32_t c) {
    (void)pc;
    emit_switch_value(j, a, b, c, T_INT, FATAL_SWITCHINT);
}
void emit_SWITCHWORD(Jit *j, uint32_t pc, int32_t a, int32_t b, int32_t c) {
    (void)pc;
    emit_switch_value(j, a, b, c, T_WORD, FATAL_SWITCHWORD);
}
void emit_CONN(Jit *j, uint32_t pc, int32_t a, int32_t b, int32_t c, const uint8_t *L, uint32_t n) {
    (void)pc; (void)c;
    alloc(j, K_CON, b, n, FILL_LIST, a, 0, 0, L);
}
void emit_FIELD(Jit *j, uint32_t pc, int32_t a, int32_t b, int32_t c, int32_t d) {
    (void)pc;
    ms_load_obj(M, R_S0, b, K_CON, jit_fatal(j, FATAL_EXPECT_CON_FIELDS, 0, 0, 0));
    checked_tag(j, c, FATAL_FIELD_TAG);
    if (!ms_trusts(M, b, K_CON)) {   /* the constructor has the field, by its type (tier 2, M10) */
        ms_need_len(M, R_S0, (uint32_t)d, jit_fatal(j, FATAL_FIELD_INDEX, d, 0, 0));
    }
    ms_load_field(M, a, R_S0, (uint32_t)d);
}
/* ---- calls, returns, handlers, PRIMPUSH (M5) ---- */

/* a frame's header, below its registers (vm.h, isa_frame_header;
   native-frames.md, M4): the word k below the registers that begin
   `above` values past this frame's base -- 1 the return word, 2 the
   closure, 3 the info word */
#define HEADER_AT(above, k) ((int32_t)sizeof(Value) * ((int32_t)(above) - (k)))

static void fill_unit(Jit *j, int base_reg, uint32_t fill_from, uint32_t nlocals);
/* a known call to a function f that has no code as this one is compiled:
   where the table of calls says (M6) -- its code, once it has some, or the
   stub that hands the frame to the interpreter, whose registers are the
   stack's clean part's, values every one (for a callee without an arity in
   the section the caller filled them: make_registers). The table in r, and
   the callee's word where the stub wants it (ms_emit_call_interp); the
   entry's offset in the table. The code stays as it is when f is compiled:
   nothing published is written (CallInfo). */
static int32_t table_entry(Jit *j, int r, uint32_t f) {
    as_ld64(A, r, VMR, OFF(view.jit_calls));
    as_mov_ri(A, R_S6, 2 * (int64_t)f + 1);
    return (int32_t)((size_t)f * sizeof(CallInfo) + offsetof(CallInfo, entry));
}
/* this function's code jumps straight into f's, and goes when that is invalidated */
static void depends(Jit *j, uint32_t f) {
    if (!jit_depend(j->jit, f, j->f)) j->m.a.failed = 1;
}
/* into the callee whose frame is on top and whose registers r14 now
   names: its code where it has some, else the interpreter, the VM made
   exact for it */
static void to_callee(Jit *j, uint32_t f) {
    /* straight into the callee's code where it has some (M7): a call to
       this very function to its entry's label, another's by a jump to
       its address, which makes this function go when that one is
       invalidated (depends) */
    if (f == j->f) { as_jmp(A, &j->entry); return; }   /* the entry: the fill, then the homes (M10) */
    const void *entry = j->jit->codes[f].entry;
    if (entry) {
        depends(j, f);
        as_jmp_to(A, entry);
        return;
    }
    /* under --jit-returns=call the table's entries store the return
       address as the frame's word (native-frames.md, M7): a jump there
       pushes the word first */
    if (j->callret) as_push_ret(A, BASER, HEADER_AT(0, 1));
    int32_t at = table_entry(j, R_S0, f);
    as_jmp_m(A, R_S0, at);
}
/* The same for a known call under --jit-returns=call (M7): a `call` into
   the callee's entry for calls, which stores the return address as the
   frame's return word -- its register entry's where the arguments are in
   registers (reg) -- or through the table of calls, whose entries do so
   too */
static void call_callee(Jit *j, uint32_t f, int reg) {
    if (f == j->f) { as_call_ret(A, reg ? &j->reg_call_entry : &j->call_entry); return; }
    const CodeObject *co = &j->jit->codes[f];
    if (co->entry) {
        depends(j, f);
        as_call_ret_to(A, co->code + (reg ? co->reg_call : 0));
        return;
    }
    int32_t at = table_entry(j, R_S0, f);
    as_ld64(A, R_S0, R_S0, at);
    as_call_ret_r(A, R_S0);
}
/* room on the stack for need values above the frame's base, in the
   stack's clean part (VM.stack_clean, M6), or the slow path that claims
   more: then the callee's registers need no unit, nor the closure of its
   header */
static void room(Jit *j, uint32_t need) {
    Slow *s = ms_slow(M, SLOW_GROW, j->next);
    if (!s) return;
    s->n = need;
    s->d = (int32_t)(j->m.ahead + 1);   /* the call's poll: this instruction and the rest of its run, for a leave */
    ms_room(M, need, &s->here);
    as_bind(A, &s->back);
}

/* the register of the RESULT at pc, if that is one: where a frame pushed
   by a call at that pc returns to (-1: none) */
static int32_t result_at(Jit *j, uint32_t pc) {
    const uint8_t *code = j->vm->prog.code;
    return pc < j->to && code[pc] == ROP_RESULT ? read_i32(code + pc + 1) : -1;
}
/* The header of a call's frame (native-frames.md, M4), past this frame's
   registers: the return word, the landing after's, from r; and the
   closure, from closure (a register; -1: unit, for a known callee that
   reads its closure -- one that does not is left the word as it was, a
   value of the stack's clean part, which the collector makes unit). The
   info word is the interpreter's to write, and the frame's own. */
static void call_header(Jit *j, int closure, int unit_closure, AsmLabel *after, int r) {
    uint32_t above = j->m.nlocals + MS_HEADER;
    if (closure >= 0) as_st64(A, BASER, HEADER_AT(above, 2), closure);
    else if (unit_closure) as_st64i(A, BASER, HEADER_AT(above, 2), (int32_t)mk_unit());
    if (j->callret) return;   /* the callee's entry stores the return address (M7) */
    as_ret_addr(A, r, after);
    as_st64(A, BASER, HEADER_AT(above, 1), r);
}
/* Where the callee's RET lands (M6), the frame's return word: in line,
   after the jump into the callee, at an odd address (as_ret_align). The
   callee left its value in R_S0 and r14 is still its own registers' base,
   which began past this frame's and the header: this frame's again (the
   stack's watermark is lowered by its return barrier, a callee at it
   having the barrier's stub for its return word: native-frames.md, M5),
   the homes needed after the call loaded from their slots (written
   back before it), and the value into the register of the RESULT, which
   every engine passes over. The landing's pc (that RESULT's) is the code
   object's to say for the frames' walk (jit_landing_here). */
static void call_landing(Jit *j, AsmLabel *l) {
    uint32_t after = j->next + 5;
    int32_t d = result_at(j, j->next);
    if (!j->callret) as_ret_align(A);   /* (a `call` is padded before it: M7) */
    as_bind(A, l);
    jit_landing_here(j, j->next);
    ms_role(M, MR_LAND);
    ms_begin(M, after);
    ms_frame_back(M);
    ms_reload_homes_but(M, after, d);
    ms_set_bits(M, d, R_S0);
    ms_role(M, MR_BODY);
}
/* unit into the registers of the function at base_reg from fill_from
   (M7: the ones the callee does not write before anything could see
   them; M10: the callee's own code does this at its entry where the
   section gives its arity, so a caller does it for a callee without one,
   and for the interpreter) */
static void fill_unit(Jit *j, int base_reg, uint32_t fill_from, uint32_t nlocals) {
    ms_fill_units(M, base_reg, fill_from, nlocals);
}
/* the registers of a callee, above this frame's: its n arguments from the
   list, the rest unit where the callee's code will not do it. They are
   addressed from this frame's base, and no register holds where they
   are: an argument may be in any home (asm.h) */
static void make_registers(Jit *j, uint32_t n, const uint8_t *L, uint32_t f, const Function *fn) {
    uint32_t above = j->m.nlocals + MS_HEADER;
    for (uint32_t i = 0; i < n; i++) ms_store_nth(M, BASER, above + i, read_i32(L + 4 * i));
    if (!fn->has_meta) {
        uint32_t fill_from = jit_fill_from(j->vm, j->jit, f);
        fill_unit(j, BASER, above + (fill_from < n ? n : fill_from), above + fn->nlocals);
    }
}

/* The arguments of a known call in registers (native-frames.md, M6): the
   callee's code takes them at its register entry, each parameter in its
   home (ph: jit.h, CodeObject.param_home), or in its slot, or not at all.
   The slots' first, read from where the arguments are; then the homes,
   as a parallel move -- each argument's word from its home of words or
   from its slot (a raw home's slot ms_need_word made current), the
   caller's homes being free once written back for the call, rax the one
   to break a cycle with. */
static void args_in_registers(Jit *j, uint32_t n, const uint8_t *L, const int8_t *ph) {
    uint32_t above = j->m.nlocals + MS_HEADER;
    for (uint32_t i = 0; i < n; i++)
        if (ph[i] == REG_ARG_SLOT) ms_store_nth(M, BASER, above + i, read_i32(L + 4 * i));
    int dst[64], src[64];   /* src: a machine register, or -1 for the slot of slot_of */
    int32_t slot_of[64];
    uint32_t k = 0;
    for (uint32_t i = 0; i < n; i++) {
        if (ph[i] < 0) continue;
        int32_t s = read_i32(L + 4 * i);
        const Home *h = ms_word_home(M, s);
        dst[k] = ph[i];
        src[k] = h ? h->reg : -1;
        slot_of[k] = s;
        k++;
    }
    while (k) {
        uint32_t pick = k;
        for (uint32_t x = 0; x < k && pick == k; x++) {
            int busy = 0;   /* is its destination a source still to be read? */
            for (uint32_t y = 0; y < k && !busy; y++) busy = y != x && src[y] == dst[x];
            if (!busy) pick = x;
        }
        if (pick == k) {
            /* a cycle: the destination of the first kept in rax, its readers told */
            int d = dst[0];
            as_mov_rr(A, R_S0, d);
            for (uint32_t y = 0; y < k; y++) if (src[y] == d) src[y] = R_S0;
            pick = 0;
        }
        if (src[pick] >= 0) { if (src[pick] != dst[pick]) as_mov_rr(A, dst[pick], src[pick]); }
        else ms_load_bits(M, dst[pick], slot_of[pick]);
        dst[pick] = dst[k - 1]; src[pick] = src[k - 1]; slot_of[pick] = slot_of[k - 1];
        k--;
    }
}
void emit_CALLK(Jit *j, uint32_t pc, int32_t a, int32_t b, const uint8_t *L, uint32_t n) {
    (void)pc; (void)b;
    const Function *fn = &j->vm->prog.funcs[a];
    if (result_at(j, j->next) < 0) { jit_unsupported(j); return; }   /* a call the compiler follows by RESULT, always */
    AsmLabel after; as_label_init(&after);   /* the landing (M6) */
    ms_role(M, MR_WB);
    ms_writeback_call(M, pc, j->next + 5, result_at(j, j->next));   /* the homes needed after it to their slots: the callee has the registers, and after loads them again (M9) */
    ms_role(M, MR_ARGS);
    for (uint32_t i = 0; i < n; i++) ms_need_word(M, read_i32(L + 4 * i));   /* an argument's word, before the frame is reserved (a box's slow path clobbers rax) */
    ms_role(M, MR_ROOM);
    room(j, j->m.nlocals + MS_HEADER + fn->nlocals + fn->maxstack);
    ms_role(M, MR_ARGS);
    /* the arguments in registers where the callee's code takes them so --
       this very function, or one compiled already (native-frames.md, M6) --
       else in the callee's slots */
    const int8_t *ph = NULL;
    const void *reg_entry = NULL;
    if ((uint32_t)a == j->f) { if (j->nparams == n && n) ph = j->param_home; }
    else {
        const CodeObject *co = &j->jit->codes[a];
        if (co->entry && co->param_home && co->nparams == n && n) {
            ph = co->param_home;
            reg_entry = (const char *)co->code + co->reg_entry;
        }
    }
    if (ph) args_in_registers(j, n, L, ph);
    else make_registers(j, n, L, (uint32_t)a, fn);
    ms_role(M, MR_FRAME);
    call_header(j, -1, fn->reads_closure, &after, R_S3);
    /* the callee's registers the code's: under --jit-returns=call so that
       the call after ends at an odd address, its return address a return
       word (M7) */
    if (j->callret) as_add_before_call(A, BASER, (int32_t)sizeof(Value) * (int32_t)(j->m.nlocals + MS_HEADER), as_call_len(-1));
    else as_add_ri(A, BASER, (int32_t)sizeof(Value) * (int32_t)(j->m.nlocals + MS_HEADER));
    ms_role(M, MR_JUMP);
    if (j->callret) call_callee(j, (uint32_t)a, ph != NULL);
    else if (!ph) to_callee(j, (uint32_t)a);
    else if (!reg_entry) as_jmp(A, &j->labels[0]);   /* itself, past its entry's landing */
    else {
        depends(j, (uint32_t)a);
        as_jmp_to(A, reg_entry);
    }
    call_landing(j, &after);
    as_label_free(&after);
}
void emit_TAILCALLK(Jit *j, uint32_t pc, int32_t a, int32_t b, const uint8_t *L, uint32_t n) {
    (void)pc; (void)b;
    const Function *fn = &j->vm->prog.funcs[a];
    uint32_t need = j->m.nlocals + n;
    if (fn->nlocals + fn->maxstack > need) need = fn->nlocals + fn->maxstack;
    ms_role(M, MR_ARGS);
    for (uint32_t i = 0; i < n; i++) ms_need_word(M, read_i32(L + 4 * i));
    ms_role(M, MR_ROOM);
    room(j, need);
    ms_role(M, MR_ARGS);
    /* the arguments in registers where the callee's code takes them so and
       wants none in its slots, a parallel move into its homes -- a loop of
       tail calls of itself, above all (native-frames.md, M6) */
    {
        const int8_t *ph = NULL;
        const void *reg_entry = NULL;
        if ((uint32_t)a == j->f) { if (j->nparams == n && n) ph = j->param_home; }
        else {
            const CodeObject *co = &j->jit->codes[a];
            if (co->entry && co->param_home && co->nparams == n && n) {
                ph = co->param_home;
                reg_entry = (const char *)co->code + co->reg_entry;
            }
        }
        for (uint32_t i = 0; ph && i < n; i++) if (ph[i] == REG_ARG_SLOT) ph = NULL;
        if (ph) {
            args_in_registers(j, n, L, ph);
            if (fn->reads_closure) {
                ms_role(M, MR_FRAME);
                as_st64i(A, BASER, HEADER_AT(0, 2), (int32_t)mk_unit());
            }
            ms_role(M, MR_JUMP);
            if (!reg_entry) as_jmp(A, &j->labels[0]);
            else {
                depends(j, (uint32_t)a);
                as_jmp_to(A, reg_entry);
            }
            ms_role(M, MR_BODY);
            return;
        }
    }
    /* the arguments into the slots that are the callee's registers: in
       place where no argument is read from a slot an earlier one has
       written, else above the frame first, then moved down (M6). A
       register in a home of words is read from its home, which the store
       leaves as it was; one in a raw home from its slot, which
       ms_need_word made its word -- as one with no home. An argument
       already in its place is stored only from a home of words. */
    int direct = 1;
    for (uint32_t i = 0; i < n && direct; i++)
        for (uint32_t k = i + 1; k < n; k++) {
            int32_t src = read_i32(L + 4 * k);
            if ((uint32_t)src == i && !ms_word_home(M, src)) { direct = 0; break; }
        }
    if (direct)
        for (uint32_t i = 0; i < n; i++) {
            int32_t src = read_i32(L + 4 * i);
            if ((uint32_t)src != i || ms_word_home(M, src)) ms_store_nth(M, BASER, i, src);
        }
    else {
        for (uint32_t i = 0; i < n; i++) ms_store_nth(M, BASER, j->m.nlocals + i, read_i32(L + 4 * i));
        for (uint32_t i = 0; i < n; i++) ms_nth_from_nth(M, BASER, i, j->m.nlocals + i);   /* the callee's registers, as many as it takes, not this function's homes */
    }
    if (!fn->has_meta) {
        uint32_t from = jit_fill_from(j->vm, j->jit, (uint32_t)a);
        fill_unit(j, BASER, from < n ? n : from, fn->nlocals);
    }
    /* the frame's header stays its caller's, but its closure: unit, for a
       callee that reads one (native-frames.md, M4) */
    if (fn->reads_closure) {
        ms_role(M, MR_FRAME);
        as_st64i(A, BASER, HEADER_AT(0, 2), (int32_t)mk_unit());
    }
    ms_role(M, MR_JUMP);
    to_callee(j, (uint32_t)a);
    ms_role(M, MR_BODY);
}
/* ---- calls through a closure, in line (M7) ---- */

/* A call through a closure, as the loop does it (src/isa/regs.sml, CALL
   and TAILCALL), in line: the closure checked, the function it names
   found, the room made (a slow path grows the stack and comes back to the
   start, since growing clobbers what was found; another grows the
   frames), the callee's registers made and the frame pushed (or, for a
   tail call, replaced), and the callee's entry, read from its code
   object, jumped to -- or, where it has none, the VM made exact for the
   interpreter and handed back. */

/* --jit-profile (M8): the function called through a closure at pc (r11)
   told to the site's helper, which touches nothing of the VM */
static void called(Jit *j, uint32_t pc) {
    Site *s = jit_site(j, SITE_CALL, pc);
    if (!s) return;
    /* what closure_function found (rcx, rdx, r11) kept across the call
       and across the homes' loading, which decodes through rdx: a push
       keeps the machine stack aligned (asm.h) */
    as_push(A, R_S1); as_push(A, R_S2); as_push(A, R_S6);
    as_call_room(A, M->win, 1);
    as_mov_ri(A, ms_arg(M, 1), (int64_t)(intptr_t)s);
    as_mov_rr(A, ms_arg(M, 2), R_S6);
    as_shr_ri(A, ms_arg(M, 2), 1);   /* the function's word (2f + 1) its number (M6) */
    ms_call(M, (MsHelper)jit_h_called);
    as_call_room(A, M->win, 0);
    ms_reload_clobbered(M, pc);   /* written back at the instruction's start (M9) */
    as_pop(A, R_S6); as_pop(A, R_S2); as_pop(A, R_S1);
}
/* obj := the suspension in register a, one whose code ENTER may run as it
   is: unevaluated, in one comparison of its header, or a selector, out of
   line (compile.c, SLOW_ENTER). Of anything else -- one under evaluation,
   lazy ML's that a fiber holds, a value -- the interpreter's ENTER says
   what it is to do (runtime/fiber.c, vm_enter_slow), and the code leaves
   for it. The label is where it asks again: of several workers, another
   may have changed what it is. */
static AsmLabel *suspension_to_enter(Jit *j, int32_t a, int obj) {
    Slow *s = ms_slow(M, SLOW_ENTER, j->next);
    if (!s) return NULL;
    s->a = obj;
    ms_load_bits(M, obj, a);
    ms_jump_if_immediate(M, obj, &s->here);
    ms_unless_unentered(M, obj, &s->here);
    as_bind(A, &s->back);
    return &s->here;
}
/* obj := the closure in register a; r11 := the index of its function,
   checked; rcx := that Function */
/* obj := the closure in register a; r11 := the word of its function
   (2f + 1), checked against the number of functions even where the section
   vouches for the closure: it costs next to nothing, and without it a wrong
   representation would choose the address a call jumps to (the linting
   roadmap's D8); rcx := the table of calls (CallInfo, M6), read from the
   VM, which a unit loaded grows and may move */
static void closure_function(Jit *j, int32_t a, int obj, int kind, AsmLabel *general, uint32_t n) {
    if (kind == K_THUNK) {
        /* (its evaluator's name in field 0 is no function's index) */
        AsmLabel *again = suspension_to_enter(j, a, obj);
        if (M->shares) general = again;
    } else ms_load_obj(M, obj, a, kind, jit_fatal(j, FATAL_CALL, 0, 0, 0));
    /* D15 C: a closure of another arity than the call gives, or a partial
       application, is the interpreter's general path's (SLOW_APPLY,
       reg_apply). A call of one argument tests no parameters (item 24):
       field 0 of a closure of more (CLOSURE_NARY) and of a partial application
       (REG_PAP) is negative, which the check of the index sends there. A
       call of n >= 2 tests the contag, n, then CLOSURE_NARY(f)'s word, -2 - w
       for the function's */
    if (general && n >= 2) {
        ms_load_contag(M, R_S6, obj);
        as_cmp_ri(A, R_S6, (int32_t)n);
        as_jcc(A, CC_NE, general);
    }
    ms_load_field_bits(M, R_S6, obj, 0);   /* field 0: the function, its word */
    if (general && n >= 2) {
        as_cmp_ri(A, R_S6, 2 * (int32_t)CLOSURE_NARY(0) + 1);
        as_jcc(A, CC_G, general);
        as_neg(A, R_S6);
        as_sub_ri(A, R_S6, 2);
    }
    as_ld32(A, R_S3, VMR, OFF(view.nfuncs));
    as_lea(A, R_S3, R_S3, R_S3, 1, 1);   /* the word of the number of functions */
    as_cmp_rr(A, R_S6, R_S3);
    /* unsigned: negative too, the general path's for a call of one */
    as_jcc(A, CC_AE, general && n == 1 ? general : jit_fatal(j, FATAL_FUNCTION, 0, 0, 0));
    as_ld64(A, R_S1, VMR, OFF(view.jit_calls));
}
/* the callee's entry from the table (rcx) by its function's word (r11) */
#if JIT_TARGET   /* (a VM with no JIT -- a 32-bit one -- has a smaller CallInfo and no code that reads it) */
_Static_assert(sizeof(CallInfo) == 16, "a function's word times 8 is its entry in the table of calls, and 8 more");
#endif
static void callee_entry(Jit *j, int r) { as_ld64x(A, r, R_S1, R_S6, 8, (int32_t)offsetof(CallInfo, entry) - 8); }
/* the slow path that grows the stack and starts the instruction over,
   made first: its back label is the instruction's start (after the run's
   count, which a restart must not add again), and nothing may be live
   across a restart */
static int grow_slow(Jit *j) {
    Slow *s = ms_slow(M, SLOW_GROW_RAX, j->next);
    if (!s) return -1;
    s->d = (int32_t)(j->m.ahead + 1);   /* the call's poll (room) */
    int which = M->nslow - 1;
    as_bind(A, &M->slow[which]->back);
    return which;
}
/* the room a frame of the Function in rcx needs at its base, which is
   above values over this frame's, or the slow path (which) that grows the
   stack, the need in rax */
static void room_dynamic(Jit *j, int which, uint32_t above) {
    as_ld64x(A, R_S3, R_S1, R_S6, 8, (int32_t)offsetof(CallInfo, need) - 8);   /* the table of calls (M6) */
    ms_room_dynamic(M, R_S3, above, &M->slow[which]->here);   /* the clean part (room, M6); the address in rax */
}
/* r8 := the callee's registers, for a fill (the program without every
   arity in the section), its number in r11 */
static void callee_nlocals(Jit *j) {
    as_mul_ri(A, R_S3, R_S6, (int32_t)sizeof(Function));
    as_add_rm(A, R_S3, VMR, OFF(view.funcs));
    as_ld32(A, R_S3, R_S3, (int32_t)offsetof(Function, nlocals));
}
/* unit into the callee's registers at r9 (its nlocals in r8, its index in
   r11) from the first it does not write before anything could see it
   (jit_fill_from, M7), and at least the second */
static void fill_unit_dynamic(Jit *j) {
    AsmLabel loop, done; as_label_init(&loop); as_label_init(&done);
    /* from the first register the callee does not write before anything
       could see it (jit_fill_from, M7), and at least the second */
    AsmLabel ok; as_label_init(&ok);
    as_mov_ri(A, R_S0, (int64_t)(intptr_t)&j->jit->fill_from);   /* the table, which a load grows */
    as_ld64(A, R_S0, R_S0, 0);
    as_lea(A, R_S0, R_S0, R_S6, 4, 0);
    as_ld32(A, R_S0, R_S0, 0);
    as_cmp_ri(A, R_S0, 1);
    as_jcc(A, CC_AE, &ok);
    as_mov_ri(A, R_S0, 1);
    as_bind(A, &ok);
    as_label_free(&ok);
    ms_scale_index(M, R_S0);
    as_add_rr(A, R_S0, R_S4);                    /* the first to fill */
    as_mov_rr(A, R_H2, R_S3);                    /* (rdx holds the frame's base) */
    ms_scale_index(M, R_H2);
    as_add_rr(A, R_H2, R_S4);                    /* past the last */
    as_bind(A, &loop);
    as_cmp_rr(A, R_S0, R_H2);
    as_jcc(A, CC_AE, &done);
    ms_unit_to(M, R_S0, 0);
    ms_next_value(M, R_S0);
    as_jmp(A, &loop);
    as_bind(A, &done);
    as_label_free(&loop); as_label_free(&done);
}
/* ---- D15 C tuned: the general path's common cases in compiled code ----
   A call through a closure that has not as many parameters as the call
   gives arguments, or through a partial application, was the general
   path's alone (SLOW_APPLY: reg_apply in C, and the code left twice, into
   the function entered and back through the return barrier). Three of its
   cases stay in compiled code, as GHC's stg_ap_* do, each after the call's
   own checks, out of the way of a call that finds the arity it wants:
   - a closure of more parameters than the call gives: a partial
     application made (a K_CLOSURE of n + 2 fields, field 0 REG_PAP, field 1
     the closure, then the arguments; its contag what it still wants), and
     the call's value -- in a tail call, the frame's;
   - a partial application that wants as many arguments as the call
     gives: its function entered with what it holds and then the call's
     arguments, as a call through the closure it holds -- in a tail call,
     in the frame's place;
   - a partial application that wants more arguments than the call gives:
     another made, of what it holds and the arguments (its size known when
     it runs: ms_alloc_dynamic);
   - a closure of one parameter given n >= 2: the program's <apply 1 n-1>
     entered as a known function, given the closure and the arguments,
     which calls it with the first and the result with the rest.
   Anything else -- the allocation's nursery full, a partial application
   given more than it wants, a closure of k >= 2 given more than k -- goes
   to C as before. Under --jit-returns=call (whose landing follows its call), for
   a program without every arity in the section, and with
   RUNE_JIT_APPLY_FAST=0 (the measurement before), none. */
static int apply_fast_on(Jit *j) { return j->jit->apply_fast && !j->callret && j->jit->all_meta; }
/* VM.apply.fast[k] += 1, where RUNE_APPLY_STATS asks */
static void apply_counted(const VM *vm, Asm *a, int k) {
    if (vm->apply.stats) as_add_mi(a, VMR, (int32_t)(OFF(apply.fast) + 8 * k), 1);
}
/* the word of the function of the closure in rdx into r11, checked as
   closure_function checks it (r8 clobbered); rcx := the table of calls.
   The closure is a partial application's, of more than one parameter:
   field 0 CLOSURE_NARY(f), whose word w gives f's as -2 - w (item 24) */
static void function_word(Jit *j) {
    ms_load_field_bits(M, R_S6, R_S2, 0);
    as_neg(A, R_S6);
    as_sub_ri(A, R_S6, 2);
    as_ld32(A, R_S3, VMR, OFF(view.nfuncs));
    as_lea(A, R_S3, R_S3, R_S3, 1, 1);
    as_cmp_rr(A, R_S6, R_S3);
    as_jcc(A, CC_AE, jit_fatal(j, FATAL_FUNCTION, 0, 0, 0));
    as_ld64(A, R_S1, VMR, OFF(view.jit_calls));
}
/* the partial application in rax made for the closure in rdx (of r8
   parameters) given the n arguments; to `fail` where the nursery has no
   room, the bump undone */
static void make_pap(Jit *j, uint32_t n, const int32_t *args, AsmLabel *general) {
    AsmLabel fail; as_label_init(&fail);
    ms_alloc(M, K_CLOSURE, 0, n + 2, &fail);   /* rax; rcx clobbered */
    as_sub_ri(A, R_S3, (int32_t)n);
    ms_set_kind_contag(M, R_S0, K_CLOSURE, R_S3);   /* its contag: what it still wants */
    ms_store_field_imm(M, R_S0, 0, T_INT, REG_PAP);
    ms_store_field_reg(M, R_S0, 1, R_S2);
    for (uint32_t i = 0; i < n; i++) ms_store_field(M, R_S0, 2 + i, args[i]);
    AsmLabel done; as_label_init(&done);
    as_jmp(A, &done);
    as_bind(A, &fail);
    ms_alloc_undo(M, K_CLOSURE, n + 2);
    as_jmp(A, general);
    as_bind(A, &done);
    as_label_free(&fail); as_label_free(&done);
}
/* the words from [rax] up to [r8] to [rcx] up (r11 clobbered) */
static void copy_words(Jit *j) { ms_copy_words(M, R_S0, R_S1, R_S3, R_S6); }
/* rax := a partial application of what the one in rdx holds and the n
   arguments, which it wants fewer of than it wants (its contag the less
   by n), or to general where the nursery has no room (rdx clobbered) */
static void more_pap(Jit *j, uint32_t n, const int32_t *args, AsmLabel *general) {
    ms_load_len(M, R_S6, R_S2);
    as_add_ri(A, R_S6, (int32_t)n);   /* its fields */
    as_mov_rr(A, R_S3, R_S6);
    ms_object_size(M, R_S3);
    ms_alloc_dynamic(M, K_CLOSURE, R_S6, R_S3, general);
    ms_load_contag(M, R_S3, R_S2);
    as_sub_ri(A, R_S3, (int32_t)n);
    ms_set_kind_contag(M, R_S0, K_CLOSURE, R_S3);
    ms_store_field_imm(M, R_S0, 0, T_INT, REG_PAP);
    ms_load_field_bits(M, R_S3, R_S2, 1);
    ms_store_field_reg(M, R_S0, 1, R_S3);
    as_sub_ri(A, R_S6, (int32_t)n + 2);
    ms_scale_index(M, R_S6);
    ms_field_address(M, R_S2, R_S2, 2);
    as_add_rr(A, R_S6, R_S2);
    ms_field_address(M, R_S1, R_S0, 2);
    ms_copy_words(M, R_S2, R_S1, R_S6, R_S3);
    for (uint32_t i = 0; i < n; i++) ms_store_value(M, R_S1, (int32_t)sizeof(Value) * (int32_t)i, args[i]);
}
/* rax := the first of what the partial application in register a holds,
   r8 := past its last */
static void pap_held(Jit *j, int32_t a) {
    ms_load_bits(M, R_S0, a);
    ms_load_len(M, R_S3, R_S0);
    as_sub_ri(A, R_S3, 2);
    ms_scale_index(M, R_S3);
    ms_field_address(M, R_S0, R_S0, 2);
    as_add_rr(A, R_S3, R_S0);
}
/* A call's cases, at odd (rdx the closure or partial application that the
   call's checks refused), before its landing, after: the frame pushed with
   after as its return word, or (a partial application made) the value in
   rax as a callee's return leaves it */
static void apply_fast(Jit *j, int32_t a, uint32_t n, const int32_t *args, AsmLabel *odd, AsmLabel *general,
                       AsmLabel *after, int grow) {
    uint32_t above = j->m.nlocals + MS_HEADER;
    uint32_t stub = n >= 2 ? reg_apply_stub(j->vm, 1, n - 1) : UINT32_MAX;
    AsmLabel pap, make, over, more; as_label_init(&pap); as_label_init(&make); as_label_init(&over); as_label_init(&more);
    ms_role(M, MR_CLOS);
    as_bind(A, odd);
    ms_load_field_bits(M, R_S6, R_S2, 0);
    as_cmp_ri(A, R_S6, 2 * REG_PAP + 1);   /* REG_PAP's word: a closure of more than one parameter holds CLOSURE_NARY(f), negative too */
    as_jcc(A, CC_E, &pap);
    ms_load_contag(M, R_S3, R_S2);   /* its parameters; 0 for one */
    if (stub != UINT32_MAX) { as_cmp_ri(A, R_S3, 0); as_jcc(A, CC_E, &over); }
    as_cmp_ri(A, R_S3, (int32_t)n);
    as_jcc(A, CC_A, &make);
    as_jmp(A, general);
    /* a partial application made: the call's value */
    as_bind(A, &make);
    apply_counted(j->vm, A, 0);
    make_pap(j, n, args, general);
    ms_count(M, 1);   /* the RESULT the interpreter runs after the general path's value, which the landing passes over */
    as_add_ri(A, BASER, (int32_t)sizeof(Value) * (int32_t)above);   /* as the landing finds a callee's base */
    as_jmp(A, after);
    /* a partial application entered: its closure called with what it
       holds, then the call's arguments */
    as_bind(A, &pap);
    ms_load_contag(M, R_S3, R_S2);
    as_cmp_ri(A, R_S3, (int32_t)n);
    as_jcc(A, CC_A, &more);
    as_jcc(A, CC_NE, general);
    apply_counted(j->vm, A, 1);
    ms_load_field_bits(M, R_S2, R_S2, 1);
    function_word(j);
    ms_role(M, MR_ROOM);
    room_dynamic(j, grow, above);
    ms_role(M, MR_ARGS);
    pap_held(j, a);
    as_lea(A, R_S1, BASER, -1, 1, (int32_t)sizeof(Value) * (int32_t)above);
    copy_words(j);
    for (uint32_t i = 0; i < n; i++) ms_store_nth(M, R_S1, i, args[i]);
    function_word(j);
    callee_entry(j, R_S5);
    ms_role(M, MR_FRAME);
    call_header(j, R_S2, 0, after, R_H2);
    as_add_ri(A, BASER, (int32_t)sizeof(Value) * (int32_t)above);
    ms_role(M, MR_JUMP);
    as_jmp_r(A, R_S5);
    /* a partial application given fewer than it wants: another, of what it
       holds and the arguments, the call's value */
    as_bind(A, &more);
    apply_counted(j->vm, A, 5);
    more_pap(j, n, args, general);
    ms_count(M, 1);
    as_add_ri(A, BASER, (int32_t)sizeof(Value) * (int32_t)above);
    as_jmp(A, after);
    /* a closure of one over-applied: its stub, a known function */
    if (stub != UINT32_MAX) {
        const Function *fn = &j->vm->prog.funcs[stub];
        as_bind(A, &over);
        apply_counted(j->vm, A, 3);
        ms_role(M, MR_ROOM);
        room(j, above + fn->nlocals + fn->maxstack);
        ms_role(M, MR_ARGS);
        ms_store_nth(M, BASER, above, a);
        for (uint32_t i = 0; i < n; i++) ms_store_nth(M, BASER, above + 1 + i, args[i]);
        ms_role(M, MR_FRAME);
        call_header(j, -1, fn->reads_closure, after, R_S3);
        as_add_ri(A, BASER, (int32_t)sizeof(Value) * (int32_t)above);
        ms_role(M, MR_JUMP);
        to_callee(j, stub);
    }
    as_label_free(&pap); as_label_free(&make); as_label_free(&over); as_label_free(&more);
}
/* A tail call's cases, at odd: in the frame's place, its return word
   kept; the arguments, for n >= 2, above the frame already (tail_object),
   and for one put there first */
static void apply_fast_tail(Jit *j, int32_t a, uint32_t n, const int32_t *args, AsmLabel *odd, AsmLabel *general, int grow) {
    uint32_t nl = j->m.nlocals;
    uint32_t stub = n >= 2 ? reg_apply_stub(j->vm, 1, n - 1) : UINT32_MAX;
    AsmLabel pap, make, over, more; as_label_init(&pap); as_label_init(&make); as_label_init(&over); as_label_init(&more);
    ms_role(M, MR_CLOS);
    as_bind(A, odd);
    ms_load_field_bits(M, R_S6, R_S2, 0);
    as_cmp_ri(A, R_S6, 2 * REG_PAP + 1);   /* REG_PAP's word: a closure of more than one parameter holds CLOSURE_NARY(f), negative too */
    as_jcc(A, CC_E, &pap);
    ms_load_contag(M, R_S3, R_S2);
    if (stub != UINT32_MAX) { as_cmp_ri(A, R_S3, 0); as_jcc(A, CC_E, &over); }
    as_cmp_ri(A, R_S3, (int32_t)n);
    as_jcc(A, CC_A, &make);
    as_jmp(A, general);
    /* a partial application made: the frame's value, returned */
    as_bind(A, &make);
    apply_counted(j->vm, A, 0);
    make_pap(j, n, args, general);
    ms_count(M, 1);   /* the RET of <apply return>, which the general path enters with it */
    ms_role(M, MR_RET);
    as_jmp_ret(A, BASER, HEADER_AT(0, 1));
    /* a partial application entered in the frame's place: what it holds,
       then the arguments, gathered above the frame -- [nlocals + n, ...),
       past the arguments' copies at [nlocals, nlocals + n) -- and moved
       down to the frame's base, lowest first */
    as_bind(A, &pap);
    ms_load_contag(M, R_S3, R_S2);
    as_cmp_ri(A, R_S3, (int32_t)n);
    as_jcc(A, CC_A, &more);
    as_jcc(A, CC_NE, general);
    apply_counted(j->vm, A, 2);
    ms_role(M, MR_ARGS);
    if (n == 1) ms_store_nth(M, BASER, nl, args[0]);
    ms_load_field_bits(M, R_S2, R_S2, 1);
    function_word(j);
    ms_role(M, MR_ROOM);
    room_dynamic(j, grow, nl + n);   /* the gathering's: the callee's room past the frame's and the copies */
    ms_role(M, MR_ARGS);
    pap_held(j, a);
    as_lea(A, R_S1, BASER, -1, 1, (int32_t)sizeof(Value) * (int32_t)(nl + n));
    copy_words(j);
    /* rcx past what it holds: the arguments after them, from their copies */
    for (uint32_t i = 0; i < n; i++) {
        as_ld64(A, R_S6, BASER, (int32_t)sizeof(Value) * (int32_t)(nl + i));
        as_st64(A, R_S1, (int32_t)sizeof(Value) * (int32_t)i, R_S6);
    }
    as_lea(A, R_S3, R_S1, -1, 1, (int32_t)sizeof(Value) * (int32_t)n);
    as_lea(A, R_S0, BASER, -1, 1, (int32_t)sizeof(Value) * (int32_t)(nl + n));
    as_mov_rr(A, R_S1, BASER);
    copy_words(j);
    function_word(j);
    callee_entry(j, R_S5);
    ms_role(M, MR_FRAME);
    as_st64(A, BASER, HEADER_AT(0, 2), R_S2);
    ms_role(M, MR_JUMP);
    as_jmp_r(A, R_S5);
    /* a partial application given fewer than it wants: another, returned */
    as_bind(A, &more);
    apply_counted(j->vm, A, 5);
    more_pap(j, n, args, general);
    ms_count(M, 1);
    ms_role(M, MR_RET);
    as_jmp_ret(A, BASER, HEADER_AT(0, 1));
    /* a closure of one over-applied: its stub in the frame's place, given
       the closure and the arguments, from their copies above the frame */
    if (stub != UINT32_MAX) {
        const Function *fn = &j->vm->prog.funcs[stub];
        uint32_t need = nl + n + 1;
        if (fn->nlocals + fn->maxstack > need) need = fn->nlocals + fn->maxstack;
        as_bind(A, &over);
        apply_counted(j->vm, A, 4);
        ms_role(M, MR_ARGS);
        ms_store_nth(M, BASER, nl + n, a);
        /* the room by the grow that makes the call again (grow_slow), as
           the partial application's: a claim makes the clean part unit from
           the frame's registers' end, where the copies are, when the
           room was given up (an interrupt, a leave for the interpreter) */
        ms_role(M, MR_ROOM);
        as_mov_ri(A, R_S3, (int64_t)need);
        ms_room_dynamic(M, R_S3, 0, &M->slow[grow]->here);
        ms_role(M, MR_ARGS);
        for (uint32_t i = 0; i < n; i++) ms_nth_from_nth(M, BASER, 1 + i, nl + i);
        ms_nth_from_nth(M, BASER, 0, nl + n);
        ms_role(M, MR_FRAME);
        if (fn->reads_closure) as_st64i(A, BASER, HEADER_AT(0, 2), (int32_t)mk_unit());
        ms_role(M, MR_JUMP);
        to_callee(j, stub);
    }
    as_label_free(&pap); as_label_free(&make); as_label_free(&over); as_label_free(&more);
}

/* ---- item 24: the general path's cases shared, out of line ----
   The cases above, made in line at every call through a closure, were
   most of each such call's code, and of the time a compile takes (the
   tiny programs of A0 under --jit=all: 1.5% to 5% of their run), for
   calls few of which ever find a closure of another arity. A call of n
   arguments, n up to VM_APPLY_ARGS, carries instead a hand-off
   (apply_hand) to code that every call of n arguments shares, and every
   tail call of n another (apply_shared: made when a call first wants it,
   and placed in the region's top): the arguments' words in
   VM.apply_args, and in r8 the address of the call's record, three
   32-bit words after its jump -- its landing's offset from the record
   (REC_AFTER), its general path's (SLOW_APPLY: REC_BACK), and its frame's
   registers and header in bytes (REC_ABOVE); a tail call's landing and
   frame unused. The shared code tests the closure the call's checks
   refused (rdx) with rax, rcx, rdx, r8 and r11 alone, which are no home,
   and where no case applies goes on at the call's general path with the
   frame, its homes and the count as the call left them; once a case has
   what it needs (a room, an allocation), the homes are free -- those
   wanted after the call were written back for it, and its landing loads
   them again -- and it is made as apply_fast and apply_fast_tail make it,
   the arguments read from VM.apply_args: a tail call's straight to the
   frame's base, since nothing is read from the frame's registers. A room
   short goes to the general path, which claims it and is the call's poll. */
#define APPLY_ARG(i) ((int32_t)(OFF(apply_args) + sizeof(Value) * (i)))
enum { REC_AFTER = 0, REC_BACK = 4, REC_ABOVE = 8 };
/* rd := the address of the record's (r8) entry at k */
static void shared_rec(Masm *m, int rd, int k) {
    as_ld32s(&m->a, rd, R_S3, k);
    as_add_rr(&m->a, rd, R_S3);
}
/* rd := the word of the function of the closure in c, of more than one
   parameter (CLOSURE_NARY: -2 - w); to bad where it is past the functions
   (tmp clobbered), unless bad is NULL */
static void shared_function_word(Masm *m, int rd, int c, int tmp, AsmLabel *bad) {
    ms_load_field_bits(m, rd, c, 0);
    as_neg(&m->a, rd);
    as_sub_ri(&m->a, rd, 2);
    if (!bad) return;
    as_ld32(&m->a, tmp, VMR, OFF(view.nfuncs));
    as_lea(&m->a, tmp, tmp, tmp, 1, 1);
    as_cmp_rr(&m->a, rd, tmp);
    as_jcc(&m->a, CC_AE, bad);
}
/* the room of the frame of the function whose word is in r11 (rax, r9
   clobbered), past the call's frame (r9 := REC_ABOVE's bytes) or at a
   tail call's base, else to back */
static void shared_room(Masm *m, int tail, AsmLabel *back) {
    as_ld64(&m->a, R_S0, VMR, OFF(view.jit_calls));
    as_ld64x(&m->a, R_S0, R_S0, R_S6, 8, (int32_t)offsetof(CallInfo, need) - 8);
    if (!tail) as_ld32s(&m->a, R_S1, R_S3, REC_ABOVE);
    ms_room_shared(m, R_S0, tail ? -1 : R_S1, back);
}
/* the room had: a call's frame made past its own, BASER its base (rcx
   the bytes), with the landing's return word (r8's record read last) */
static void shared_frame(Masm *m, int tail) {
    if (tail) return;
    as_add_rr(&m->a, BASER, R_S1);
    shared_rec(m, R_S1, REC_AFTER);
    if (JIT_RET_BIAS) as_add_ri(&m->a, R_S1, JIT_RET_BIAS);
    as_st64(&m->a, BASER, HEADER_AT(0, 1), R_S1);
}
/* the value in rax, a partial application made, the call's: on at its
   landing, BASER the callee's base as there, or a tail call's frame's,
   returned (r11 clobbered) */
static void shared_value(Masm *m, int tail) {
    ms_count(m, 1);   /* the RESULT the landing passes over, or <apply return>'s RET */
    if (tail) { as_jmp_ret(&m->a, BASER, HEADER_AT(0, 1)); return; }
    as_ld32s(&m->a, R_S6, R_S3, REC_ABOVE);
    as_add_rr(&m->a, BASER, R_S6);
    shared_rec(m, R_S6, REC_AFTER);
    as_jmp_r(&m->a, R_S6);
}
/* r11 the function's word: into its code, or the interpreter's stub, which
   reads r11 (ms_emit_call_interp) */
static void shared_enter(Masm *m) {
    as_ld64(&m->a, R_S3, VMR, OFF(view.jit_calls));
    as_ld64x(&m->a, R_S0, R_S3, R_S6, 8, (int32_t)offsetof(CallInfo, entry) - 8);
    as_jmp_r(&m->a, R_S0);
}
static void emit_apply_shared(VM *vm, Masm *m, uint32_t n, int tail) {
    Asm *a = &m->a;
    uint32_t stub = n >= 2 ? reg_apply_stub(vm, 1, n - 1) : UINT32_MAX;
    AsmLabel back, pap, make, more, over, fail;
    as_label_init(&back); as_label_init(&pap); as_label_init(&make); as_label_init(&more); as_label_init(&over); as_label_init(&fail);
    ms_load_field_bits(m, R_S6, R_S2, 0);
    as_cmp_ri(a, R_S6, 2 * REG_PAP + 1);   /* a partial application; a closure of more than one parameter holds CLOSURE_NARY(f) */
    as_jcc(a, CC_E, &pap);
    ms_load_contag(m, R_S1, R_S2);   /* its parameters; 0 for one */
    if (stub != UINT32_MAX) { as_cmp_ri(a, R_S1, 0); as_jcc(a, CC_E, &over); }
    as_cmp_ri(a, R_S1, (int32_t)n);
    as_jcc(a, CC_A, &make);
    /* the call's general path, as it left it */
    as_bind(a, &back);
    shared_rec(m, R_S6, REC_BACK);
    as_jmp_r(a, R_S6);
    /* a closure of more parameters: a partial application made, the call's value */
    as_bind(a, &make);
    apply_counted(vm, a, 0);
    ms_alloc(m, K_CLOSURE, 0, n + 2, &fail);   /* rax */
    as_sub_ri(a, R_S1, (int32_t)n);
    ms_set_kind_contag(m, R_S0, K_CLOSURE, R_S1);   /* what it still wants */
    ms_store_field_imm(m, R_S0, 0, T_INT, REG_PAP);
    ms_store_field_reg(m, R_S0, 1, R_S2);
    for (uint32_t i = 0; i < n; i++) {
        as_ld64(a, R_S6, VMR, APPLY_ARG(i));
        ms_store_field_reg(m, R_S0, 2 + i, R_S6);
    }
    shared_value(m, tail);
    as_bind(a, &fail);
    ms_alloc_undo(m, K_CLOSURE, n + 2);
    as_jmp(a, &back);
    /* a partial application that wants n: its closure's function entered
       with what it holds, then the arguments */
    as_bind(a, &pap);
    ms_load_contag(m, R_S1, R_S2);
    as_cmp_ri(a, R_S1, (int32_t)n);
    as_jcc(a, CC_A, &more);
    as_jcc(a, CC_NE, &back);
    apply_counted(vm, a, tail ? 2 : 1);
    ms_load_field_bits(m, R_S1, R_S2, 1);   /* the closure it holds, of more than one parameter */
    shared_function_word(m, R_S6, R_S1, R_S0, &back);
    shared_room(m, tail, &back);
    shared_frame(m, tail);
    ms_load_len(m, R_S3, R_S2);
    as_sub_ri(a, R_S3, 2);
    ms_scale_index(m, R_S3);
    ms_field_address(m, R_S0, R_S2, 2);
    as_add_rr(a, R_S3, R_S0);
    as_mov_rr(a, R_S1, BASER);
    ms_copy_words(m, R_S0, R_S1, R_S3, R_S6);   /* what it holds; rcx past it */
    for (uint32_t i = 0; i < n; i++) {
        as_ld64(a, R_S6, VMR, APPLY_ARG(i));
        ms_store_word_at(m, R_S1, i, R_S6);
    }
    ms_load_field_bits(m, R_S1, R_S2, 1);
    as_st64(a, BASER, HEADER_AT(0, 2), R_S1);   /* the frame's closure */
    shared_function_word(m, R_S6, R_S1, R_S0, NULL);
    shared_enter(m);
    /* a partial application given fewer than it wants: another, of what it
       holds and the arguments, the call's value; the homes free once it is
       made (r9 one) */
    as_bind(a, &more);
    apply_counted(vm, a, 5);
    ms_load_len(m, R_S6, R_S2);
    as_add_ri(a, R_S6, (int32_t)n);   /* its fields */
    as_mov_rr(a, R_S1, R_S6);
    ms_object_size(m, R_S1);
    ms_alloc_dynamic(m, K_CLOSURE, R_S6, R_S1, &back);   /* rax */
    ms_load_contag(m, R_S1, R_S2);
    as_sub_ri(a, R_S1, (int32_t)n);
    ms_set_kind_contag(m, R_S0, K_CLOSURE, R_S1);
    ms_store_field_imm(m, R_S0, 0, T_INT, REG_PAP);
    ms_load_field_bits(m, R_S1, R_S2, 1);
    ms_store_field_reg(m, R_S0, 1, R_S1);
    ms_load_len(m, R_S6, R_S2);
    as_sub_ri(a, R_S6, 2);
    ms_scale_index(m, R_S6);
    ms_field_address(m, R_S2, R_S2, 2);
    as_add_rr(a, R_S6, R_S2);
    ms_field_address(m, R_S1, R_S0, 2);
    ms_copy_words(m, R_S2, R_S1, R_S6, R_S4);   /* what it held; rcx past it */
    for (uint32_t i = 0; i < n; i++) {
        as_ld64(a, R_S4, VMR, APPLY_ARG(i));
        ms_store_word_at(m, R_S1, i, R_S4);
    }
    shared_value(m, tail);
    /* a closure of one given more: the program's <apply 1 n-1>, given the
       closure and the arguments */
    if (stub != UINT32_MAX) {
        as_bind(a, &over);
        apply_counted(vm, a, tail ? 4 : 3);
        as_mov_ri(a, R_S6, 2 * (int64_t)stub + 1);
        shared_room(m, tail, &back);
        shared_frame(m, tail);
        ms_store_word_at(m, BASER, 0, R_S2);
        for (uint32_t i = 0; i < n; i++) {
            as_ld64(a, R_S1, VMR, APPLY_ARG(i));
            ms_store_word_at(m, BASER, 1 + i, R_S1);
        }
        as_st64i(a, BASER, HEADER_AT(0, 2), (int32_t)mk_unit());   /* a known function's: none */
        shared_enter(m);
    }
    as_label_free(&back); as_label_free(&pap); as_label_free(&make); as_label_free(&more); as_label_free(&over); as_label_free(&fail);
}
/* the shared code of the calls of n arguments (tail: of the tail calls),
   made and placed when a call first wants it; NULL where it cannot be */
static const void *apply_shared(Jit *j, uint32_t n, int tail) {
    JitProgram *jit = j->jit;
    if (n < 1 || n > VM_APPLY_ARGS) return NULL;
    if (jit->apply_shared[tail][n]) return jit->apply_shared[tail][n];
    Masm m;
    memset(&m, 0, sizeof m);
    as_init(&m.a);
    m.win = j->m.win; m.nfields = UINT32_MAX;   /* (Windows's convention as the function's) */
    m.alloc_reg = 1;   /* as every function's code keeps it (compile.c) */
    emit_apply_shared(j->vm, &m, n, tail);
    const void *at = m.a.failed ? NULL : jit_place_shared(j->vm, jit, m.a.buf, m.a.n);
    as_free(&m.a);
    jit->apply_shared[tail][n] = at;
    return at;
}
/* a call's hand-off at odd (rdx the closure its checks refused) to the
   shared code, and its record: after, its landing, for a call that is
   not a tail call */
static void apply_hand(Jit *j, uint32_t n, const int32_t *args, AsmLabel *odd, AsmLabel *general, AsmLabel *after,
                       const void *shared) {
    AsmLabel rec; as_label_init(&rec);
    ms_role(M, MR_CLOS);
    as_bind(A, odd);
    ms_role(M, MR_ARGS);
    for (uint32_t i = 0; i < n; i++) ms_store_value(M, VMR, APPLY_ARG(i), args[i]);
    ms_role(M, MR_JUMP);
    as_lea_label(A, R_S3, &rec);
    as_jmp_to(A, shared);
    as_bind(A, &rec);
    size_t rec_at = A->n;
    as_u32(A, 0);
    if (after) as_offset32_at(A, rec_at + REC_AFTER, rec_at, after);
    as_u32(A, 0);
    as_offset32_at(A, rec_at + REC_BACK, rec_at, general);
    as_u32(A, after ? (uint32_t)sizeof(Value) * (j->m.nlocals + MS_HEADER) : 0);
    as_label_free(&rec);
}

/* A call through a closure reads a home last where it stores the
   argument, and until then keeps what it found in rax, rcx, rdx, r8 and
   r11 alone: every other general register may be a home (asm.h), and a
   slow path writes the homes back. After it they are free. ENTER is the
   same call of a suspension, of kind K_THUNK. */
static void call_object(Jit *j, uint32_t pc, int32_t a, uint32_t n, const int32_t *args, int kind) {
    AsmLabel *general = NULL, *gen_c = NULL;
    AsmLabel odd; as_label_init(&odd);
    int fast = kind == K_CLOSURE && apply_fast_on(j);
    if (kind == K_CLOSURE) {
        Slow *g = ms_slow(M, SLOW_APPLY, j->next);
        if (!g) { as_label_free(&odd); return; }
        g->a = (int32_t)pc;
        gen_c = &g->here;
        general = fast ? &odd : gen_c;
    }
    if (result_at(j, j->next) < 0) { jit_unsupported(j); as_label_free(&odd); return; }   /* a call the compiler follows by RESULT, always */
    AsmLabel after; as_label_init(&after);   /* the landing (M6) */
    /* before the restart label: the slots stay right across a restart (M9);
       under --jit-profile, every home live here, which the profile's helper
       loads again (called) */
    ms_role(M, MR_WB);
    if (j->jit->profile) ms_writeback(M, pc);
    else ms_writeback_call(M, pc, j->next + 5, result_at(j, j->next));
    ms_role(M, MR_ARGS);
    for (uint32_t i = 0; i < n; i++) ms_need_word(M, args[i]);
    int grow = grow_slow(j);
    if (grow < 0) { as_label_free(&after); as_label_free(&odd); return; }
    ms_role(M, MR_CLOS);
    closure_function(j, a, R_S2, kind, general, n);
    called(j, pc);
    ms_role(M, MR_ROOM);
    room_dynamic(j, grow, j->m.nlocals + MS_HEADER);
    if (kind == K_THUNK && M->shares) {
        /* the claim, after all that may have the instruction begin again
           (compile.c, SLOW_CLAIM, for a selector, and where another was first) */
        Slow *c = ms_slow(M, SLOW_CLAIM, j->next);
        if (c) { c->a = R_S2; ms_claim(M, R_S2, R_S3, &c->here); as_bind(A, &c->back); }
    }
    ms_role(M, MR_ARGS);
    /* the callee's registers above the frame and the header: register 0
       from register b (the last home read), the rest as the stack's clean
       part has them (M6) or unit where not every function has its arity
       in the section */
    for (uint32_t i = 0; i < n; i++) ms_store_nth(M, BASER, j->m.nlocals + MS_HEADER + i, args[i]);
    callee_entry(j, R_S5);
    /* r11 stays the function's word, which the stub of the interpreter
       wants (ms_emit_call_interp); the fill its number */
    if (!j->jit->all_meta) {
        as_shr_ri(A, R_S6, 1);
        as_lea(A, R_S4, BASER, -1, 1, (int32_t)sizeof(Value) * (int32_t)(j->m.nlocals + MS_HEADER));
        callee_nlocals(j);
        fill_unit_dynamic(j);
        as_lea(A, R_S6, R_S6, R_S6, 1, 1);
    }
    ms_role(M, MR_FRAME);
    /* the callee's frame's header (native-frames.md, M4): its closure,
       rdx, and its return word, the landing after */
    call_header(j, R_S2, 0, &after, R_H2);
    if (j->callret) as_add_before_call(A, BASER, (int32_t)sizeof(Value) * (int32_t)(j->m.nlocals + MS_HEADER), as_call_len(R_S5));
    else as_add_ri(A, BASER, (int32_t)sizeof(Value) * (int32_t)(j->m.nlocals + MS_HEADER));
    ms_role(M, MR_JUMP);
    if (j->callret) as_call_ret_r(A, R_S5);   /* (M7) */
    else as_jmp_r(A, R_S5);   /* its code, or the interpreter (the table of calls, M6) */
    if (fast) {
        const void *shared = apply_shared(j, n, 0);
        if (shared) apply_hand(j, n, args, &odd, gen_c, &after, shared);
        else apply_fast(j, a, n, args, &odd, gen_c, &after, grow);
    }
    call_landing(j, &after);
    as_label_free(&after);
    as_label_free(&odd);
}
void emit_CALL(Jit *j, uint32_t pc, int32_t a, int32_t b) { call_object(j, pc, a, 1, &b, K_CLOSURE); }
void emit_ENTER(Jit *j, uint32_t pc, int32_t a, int32_t b) { call_object(j, pc, a, 1, &b, K_THUNK); }
/* ---- suspensions (docs/ir.md, Suspensions) ----
   FORCE: a branch to o with the value, where register s holds no
   unevaluated suspension -- what an indirection holds, else s's word; on
   to the ENTER after it where it holds one. A value of any kind is tested
   whatever the section says: no representation is a suspension's alone.
   A selector (D17's C), its contag THUNK_SELECTOR or more, is given to C
   first (compile.c, SLOW_SELECT; vm_selected): where its tuple is
   evaluated, register s is given the field the collector would give it,
   which is tested again, so that a selector reduced by a collection or not
   counts the same (D17's count), as the interpreter's FORCE. Where the
   program does not rerun (s.b), a call that syncs nothing. */
void emit_FORCE(Jit *j, uint32_t pc, int32_t a, int32_t b, int32_t c) {
    (void)pc;
    AsmLabel have, thunk, enter; as_label_init(&have); as_label_init(&thunk); as_label_init(&enter);
    ms_need_word(M, b);
    ms_load_bits(M, R_S0, b);
    ms_jump_if_immediate(M, R_S0, &have);
    ms_load_kind(M, R_S1, R_S0);
    as_cmp_ri(A, R_S1, K_THUNK);
    as_jcc(A, CC_E, &thunk);
    as_cmp_ri(A, R_S1, K_IND);
    as_jcc(A, CC_NE, &have);
    ms_load_field_bits(M, R_S0, R_S0, 0);
    as_bind(A, &have);
    ms_set_bits(M, a, R_S0);
    as_jmp(A, jit_label(j, (uint32_t)c));
    as_bind(A, &thunk);
    Slow *s = ms_slow(M, SLOW_SELECT, j->next);
    if (s) {
        s->a = b;
        if (b < 64) M->slots &= ~((uint64_t)1 << b);   /* its home gets the field there, and its slot not */
        s->b = !j->vm->prog.reruns;
        ms_load_state(M, R_S1, R_S0);
        as_cmp_ri(A, R_S1, THUNK_SELECTOR);
        as_jcc(A, CC_AE, &s->here);
        as_jmp(A, &enter);
        /* back with what C gave in rax, register s written: tested again */
        as_bind(A, &s->back);
        ms_jump_if_immediate(M, R_S0, &have);
        ms_load_kind(M, R_S1, R_S0);
        as_cmp_ri(A, R_S1, K_THUNK);
        as_jcc(A, CC_E, &enter);
        as_cmp_ri(A, R_S1, K_IND);
        as_jcc(A, CC_NE, &have);
        ms_load_field_bits(M, R_S0, R_S0, 0);
        as_jmp(A, &have);
    }
    as_bind(A, &enter);
    as_label_free(&have); as_label_free(&thunk); as_label_free(&enter);
}
/* the running frame's closure into rax, which must be a suspension */
static void suspension(Jit *j, int what) {
    closure(j, what);
    ms_load_kind(M, R_S1, R_S0);
    as_cmp_ri(A, R_S1, K_THUNK);
    as_jcc(A, CC_NE, jit_fatal(j, what, 0, 0, 0));
}
/* UPDATE's: a suspension, or an indirection already -- lazy ML's, which a
   force from inside its own code updated first (D57, M26) */
static void suspension_or_ind(Jit *j, int what) {
    closure(j, what);
    ms_load_kind(M, R_S1, R_S0);
    AsmLabel ok;
    as_label_init(&ok);
    as_cmp_ri(A, R_S1, K_THUNK);
    as_jcc(A, CC_E, &ok);
    as_cmp_ri(A, R_S1, K_IND);
    as_jcc(A, CC_NE, jit_fatal(j, what, 0, 0, 0));
    as_bind(A, &ok);
    as_label_free(&ok);
}
/* BLACKHOLE and UPDATE: a write of the suspension's header, and UPDATE's
   of its first field through the barrier. Where the program has spawned a
   fiber (vm.h, THUNKS_OWNED) BLACKHOLE writes whose the suspension is too,
   and UPDATE looks whether anyone waits, both out of line here (compile.c,
   SLOW_OWNED); while the low-pause collector's cycle marks, and where
   someone waits, the whole in C (SLOW_THUNK), which shades what the
   suspension let go.
     Of several workers the first is in line, for suspensions have owners there
   from the beginning: BLACKHOLE of a suspension of the nursery, and UPDATE of
   one that nobody waits for (runtime/fiber.c, Suspensions among several
   workers). One comparison asks whether it is of the nursery and whether
   nothing else is to be done (View.young_thunks), and what is of the nursery has
   no barrier. Out of line, an old one's captures are logged and its value
   goes through the barrier (SLOW_OLD). C has the rest: a log that is full, one
   that somebody waits for, and all of both where suspensions run again, which take the lock.
     It is asked as the code runs: a worker goes on in code that was made
   before a unit brought the first that runs again. */
static AsmLabel *owned_thunk(Jit *j, int32_t a) {
    int c = M->nslow;
    Slow *s = ms_slow(M, SLOW_THUNK, j->next);
    if (!s) return NULL;
    s->a = a;
    Slow *o = ms_slow(M, SLOW_OWNED, j->next);
    if (!o) return NULL;
    o->a = a;
    o->b = c;
    ms_need_plain_thunks(M, &o->here);
    if (a >= 0) as_bind(A, &o->back);   /* UPDATE goes on with its stores */
    return &s->back;
}
/* Of several workers: the slow path of a suspension that is not of the
   nursery (SLOW_OLD), and that of C's behind it, its number the first's b.
   What one of the nursery lets go is not logged, as gc_shade_old logs nothing for an
   object there: a cycle begins with an empty nursery, so that whatever is in it was
   made since, and is no part of the snapshot that the log is kept for. Nor
   has its UPDATE a barrier: a minor collection scans what it finds of the nursery whole. */
static Slow *unless_young_thunk(Jit *j, int32_t a) {
    int c = M->nslow;
    Slow *s = ms_slow(M, SLOW_THUNK, j->next);
    if (!s) return NULL;
    s->a = a;
    Slow *o = ms_slow(M, SLOW_OLD, j->next);
    if (!o) return NULL;
    o->a = a;
    o->b = c;
    ms_need_young_thunk(M, R_S0, R_S1, &o->here);
    return o;
}
void emit_BLACKHOLE(Jit *j, uint32_t pc) {
    (void)pc;
    suspension(j, FATAL_BLACKHOLE);
    tally(j, JIT_THUNKS, R_S1);
    if (M->shares) {
        Slow *o = unless_young_thunk(j, -1);
        if (!o) return;
        as_bind(A, &o->back);
        ms_own_claimed(M, R_S0, R_S1);
        as_bind(A, &M->slow[o->b]->back);
        return;
    }
    AsmLabel *done = owned_thunk(j, -1);
    if (!done) return;
    ms_blackhole(M, R_S0);
    as_bind(A, done);
}
void emit_UPDATE(Jit *j, uint32_t pc, int32_t a) {
    (void)pc;
    ms_need_word(M, a);
    suspension_or_ind(j, FATAL_UPDATE);
    tally(j, JIT_THUNKS, R_S1);
    if (M->shares) {
        int imm, v = ms_word_in(M, a, R_S2, &imm);
        Slow *o = unless_young_thunk(j, a);
        if (!o) return;
        o->c = v;
        o->d = imm;
        AsmLabel *c = &M->slow[o->b]->here;
        ms_settles(M, R_S0, c);
        ms_store_field_reg(M, R_S0, 0, v);   /* (over the evaluator's name) */
        ms_set_kind(M, R_S0, K_IND, R_S1);
        as_bind(A, &o->back);
        as_bind(A, &M->slow[o->b]->back);
        return;
    }
    AsmLabel *done = owned_thunk(j, a);
    if (!done) return;
    ms_set_kind(M, R_S0, K_IND, R_S1);
    ms_set_field(M, R_S0, 0, a);
    as_bind(A, done);
}
static void tail_object(Jit *j, uint32_t pc, int32_t a, uint32_t n, const int32_t *args) {
    Slow *g = ms_slow(M, SLOW_APPLY, j->next);
    if (!g) return;
    g->a = (int32_t)pc;
    int fast = apply_fast_on(j);
    AsmLabel odd; as_label_init(&odd);
    AsmLabel *general = fast ? &odd : &g->here;
    /* the frame is replaced: of its homes only the argument is wanted, and
       under --jit-profile every one, which the profile's helper (called)
       loads again (M9) */
    ms_role(M, MR_ARGS);
    if (j->jit->profile) ms_writeback(M, pc);
    else for (uint32_t i = 0; i < n; i++) ms_need_word(M, args[i]);
    int grow = grow_slow(j);
    if (grow < 0) { as_label_free(&odd); return; }
    /* more than one argument: above the frame first, since they are read
       from its registers, which become the callee's (D15 C) */
    if (n > 1) for (uint32_t i = 0; i < n; i++) ms_store_nth(M, BASER, j->m.nlocals + i, args[i]);
    ms_role(M, MR_CLOS);
    closure_function(j, a, R_S2, K_CLOSURE, general, n);
    called(j, pc);
    ms_role(M, MR_ROOM);
    room_dynamic(j, grow, 0);
    ms_role(M, MR_ARGS);
    /* the callee's registers are this frame's, from its base: register 0
       from register b, the last home read */
    if (n == 1) ms_store_nth(M, BASER, 0, args[0]);
    else for (uint32_t i = 0; i < n; i++) ms_nth_from_nth(M, BASER, i, j->m.nlocals + i);
    callee_entry(j, R_S5);
    if (!j->jit->all_meta) {   /* (r11 the function's word again after, as in CALL) */
        as_shr_ri(A, R_S6, 1);
        as_mov_rr(A, R_S4, BASER);
        callee_nlocals(j);
        fill_unit_dynamic(j);
        as_lea(A, R_S6, R_S6, R_S6, 1, 1);
    }
    ms_role(M, MR_FRAME);
    /* the frame replaced: its header's closure; its return kept, and its
       caller (native-frames.md, M4) */
    as_st64(A, BASER, HEADER_AT(0, 2), R_S2);
    ms_role(M, MR_JUMP);
    if (j->callret) as_push_ret(A, BASER, HEADER_AT(0, 1));   /* the entry stores it again (M7) */
    as_jmp_r(A, R_S5);   /* its code, or the interpreter (the table of calls, M6) */
    if (fast) {
        const void *shared = apply_shared(j, n, 1);
        if (shared) apply_hand(j, n, args, &odd, &g->here, NULL, shared);
        else apply_fast_tail(j, a, n, args, &odd, &g->here, grow);
    }
    ms_role(M, MR_BODY);
    as_label_free(&odd);
}
void emit_TAILCALL(Jit *j, uint32_t pc, int32_t a, int32_t b) { tail_object(j, pc, a, 1, &b); }
/* after a CALL or CALLK a RESULT is the callee's RET's to do, and is passed
   over (compile.c, phantom); after a PRIMPUSH it takes what the primitive
   left on the stack, above the registers */
void emit_RESULT(Jit *j, uint32_t pc, int32_t a) {
    (void)pc;
    ms_copy(M, a, (int32_t)j->m.nlocals);
}
/* RET (M6): the value's word into R_S0 and on where the frame's return
   word says (native-frames.md, M4), with nothing tested: the landing of
   the caller's compiled call (call_landing), which takes the value, puts
   r14 back and lowers the watermark, or VMShared.ret_tramp for any other caller
   and for the top level (jit_h_return). */
void emit_RET(Jit *j, uint32_t pc, int32_t a) {
    (void)pc;
    ms_role(M, MR_RET);
    ms_need_word(M, a);
    ms_load_bits(M, R_S0, a);
    if (j->callret) as_ret_word(A, BASER, HEADER_AT(0, 1));   /* push and ret: predicted (M7) */
    else as_jmp_ret(A, BASER, HEADER_AT(0, 1));
    ms_role(M, MR_BODY);
}
/* RETN (mid-proposals M6): the values after the first into the VM's
   return area, at 1 to n - 1, where the caller's RESULTXs read them, and
   the first returned as RET returns it. Each word is made first, where a
   raw home's needs a box, which may collect (and clobbers rax). */
void emit_RETN(Jit *j, uint32_t pc, int32_t a, const uint8_t *L, uint32_t n) {
    (void)a;
    if (n < 2 || n > VM_RETS) { jit_unsupported(j); return; }
    ms_role(M, MR_RET);
    for (uint32_t i = 0; i < n; i++) ms_need_word(M, read_i32(L + 4 * i));
    for (uint32_t i = 1; i < n; i++) ms_store_value(M, VMR, OFF(rets) + (int32_t)(sizeof(Value) * i), read_i32(L + 4 * i));
    emit_RET(j, pc, read_i32(L));
}
/* RESULTX: place b of the return area into register a, as GLOBAL loads a
   global */
void emit_RESULTX(Jit *j, uint32_t pc, int32_t a, int32_t b) {
    (void)pc;
    if (b < 1 || b >= VM_RETS) { jit_unsupported(j); return; }
    ms_load_value(M, a, VMR, OFF(rets) + (int32_t)(sizeof(Value) * (uint32_t)b));
}
/* A switch of fibers in line (docs/plans/concurrent-runtime, D7): what
   fiber_yield and fiber_wait_park of runtime/fiber.c do, for the case that
   needs nothing of C. It is in two parts, so that a primitive that
   waits has only its own question to write:

     switch_begin    the homes written back, and the running fiber in FIBER_ME
                     and the shared part of the VM in FIBER_ALL. Nothing else
                     is done, so that the emitter may ask between the two what
                     its primitive asks first (a value kept for the fiber, whether
                     a wait is its present one), with R_S0, R_S2 and R_S3 for
                     scratch and the frame's registers where they were, and
                     leave for the helper or for the primitive's own end.
     switch_to_next  the switch itself, which does not come back: to `none`
                     where no other fiber is ready, and to `slow`, with nothing
                     done, where the turns until the scheduler looks at what
                     is over outside the program are over (VM.turns), one
                     of the two has to be told of a mode, a limit or an
                     interrupt, or the next of what it waited for
                     (Fiber.again), or the one that leaves is not on
                     the list of those that ran.

   One that parks (park 1) is then FIBER_PARKED, its stack ending where the
   value goes that makes it ready again, which who gives it puts there
   (fiber_wait_unpark); one that yields is behind those that are ready, its
   unit in place. Nothing of the frame is in a register then, and the frame that
   runs is another's: compiled code goes on at the landing that fiber left
   with (Fiber.at), the count and the allocation pointer staying in their
   registers, or, where it left without one, the driver does.

   A program whose suspensions run again (Program's reruns, lazy ML's) takes
   the helper's way always (emit_PRIMPUSH).

   None of it asks whether the worker is in a foreign callback, where both
   refuse: a callback's bytecode is interpreted to its end
   (vm_callback_loop), so that no compiled code runs in one. */
enum { FIBER_ME = R_S1, FIBER_ALL = R_S6 };
_Static_assert(offsetof(Fiber, pending) % 4 == 0 && offsetof(Fiber, again) == offsetof(Fiber, pending) + 2, "one comparison of 32 bits asks after both");
#define FIBER(field) ((int32_t)offsetof(Fiber, field))
#define SCHED(field) ((int32_t)offsetof(VMShared, sched.field))
/* a field of the VM's put into a fiber's struct, and one of a fiber's into
   the VM (FIBER_RUNNING), each in its size, as fiber_save and fiber_load
   move them */
static void field_saved(Jit *j, int fiber, int32_t to, size_t kept, int32_t from, size_t had) {
    if (had == 8) as_ld64(A, R_S0, VMR, from); else as_ld32(A, R_S0, VMR, from);
    if (kept == 8) as_st64(A, fiber, to, R_S0); else if (kept == 4) as_st32(A, fiber, to, R_S0); else as_st8(A, fiber, to, R_S0);
}
static void field_loaded(Jit *j, int fiber, int32_t from, size_t kept, int32_t to, size_t has) {
    if (kept == 8) as_ld64(A, R_S0, fiber, from); else if (kept == 4) as_ld32(A, R_S0, fiber, from); else as_ld8(A, R_S0, fiber, from);
    if (has == 8) as_st64(A, VMR, to, R_S0); else as_st32(A, VMR, to, R_S0);
}
/* those that say where the frame is, which compiled code knows and a landing
   does not read; those of native code alone; and what is the same of every
   fiber that ran or is ready */
static int not_moved(int32_t vm_field) {
    return vm_field == OFF(fp) || vm_field == OFF(sp) || vm_field == OFF(func) || vm_field == OFF(pc)
        || vm_field == OFF(raw) || vm_field == OFF(frames_active);
}
static void switch_begin(Jit *j) {
    ms_writeback(M, M->cur_pc);
    as_ld64(A, FIBER_ME, VMR, OFF(fiber));
    as_ld64(A, FIBER_ALL, VMR, OFF(shared));
}
static void switch_to_next(Jit *j, int park, AsmLabel *none, AsmLabel *slow) {
    const int me = FIBER_ME, next = R_S2, shared = FIBER_ALL;
    AsmLabel away, seen;
    as_label_init(&away); as_label_init(&seen);
    as_cmp32_mi(A, me, FIBER(pending), 0);   /* (an interrupt that ends the wait before it begins) */
    as_jcc(A, CC_NE, slow);
    as_cmp_mi(A, VMR, OFF(turns), 1);   /* (asked before the next is, so that one that yields alone looks too) */
    as_jcc(A, CC_LE, slow);
    as_ld64(A, next, shared, SCHED(head));
    as_test_rr(A, next, next);
    as_jcc(A, CC_E, none);
    as_cmp8_mi(A, me, FIBER(touched), 0);
    as_jcc(A, CC_E, slow);
    as_ld8(A, R_S3, next, FIBER(rounding));
    as_ld32(A, R_S0, VMR, OFF(rounding));
    as_cmp_rr(A, R_S0, R_S3);
    as_jcc(A, CC_NE, slow);
    as_cmp32_mi(A, VMR, OFF(interrupt), 0);
    as_jcc(A, CC_NE, slow);
    as_cmp32_mi(A, next, FIBER(pending), 0);   /* (and Fiber.again) */
    as_jcc(A, CC_NE, slow);
    as_add_mi(A, VMR, OFF(turns), -1);   /* (here and not above, since C counts it too: the looks fall where they do on every engine) */
    /* the context of the one that leaves, whole before anything makes it
       runnable */
    as_st8(A, me, FIBER(rounding), R_S3);
#define X(type, kept, name) if (!not_moved(OFF(name))) field_saved(j, me, FIBER(name), sizeof(kept), OFF(name), sizeof(type));
    FIBER_RUNNING(X)
#undef X
    ms_base_index(M, R_S0, 0);
    as_st32(A, me, FIBER(fp), R_S0);
    if (!park) ms_unit_to(M, BASER, (int32_t)sizeof(Value) * (int32_t)M->nlocals);
    as_add_ri(A, R_S0, (int32_t)M->nlocals + !park);   /* (a park's value is put there by who gives it) */
    as_st32(A, me, FIBER(sp), R_S0);
    as_st32i(A, me, FIBER(func), (int32_t)j->f);
    as_st32i(A, me, FIBER(pc), (int32_t)j->next);
    as_lea_label(A, R_S0, jit_landing(j, j->next));
    as_st64(A, me, FIBER(at), R_S0);
    /* the queue: the first of it taken, and one that yields put behind it */
    if (!park) {
        as_ld64(A, R_S0, shared, SCHED(tail));
        as_st64i(A, me, FIBER(queue), 0);
        as_st64(A, R_S0, FIBER(queue), me);
        as_st64(A, shared, SCHED(tail), me);
        as_st8i(A, me, FIBER(state), FIBER_YIELDS);
    } else as_st8i(A, me, FIBER(state), FIBER_PARKED);
    as_ld64(A, R_S3, next, FIBER(queue));
    as_st64(A, shared, SCHED(head), R_S3);
    if (park) {
        AsmLabel more; as_label_init(&more);
        as_add_mi(A, shared, SCHED(nready), -1);
        as_test_rr(A, R_S3, R_S3);
        as_jcc(A, CC_NE, &more);
        as_st64(A, shared, SCHED(tail), R_S3);
        as_bind(A, &more);
        as_label_free(&more);
    }
    as_add_mi(A, shared, SCHED(n.switches), 1);
    /* the other's context, the VM's */
    as_st8i(A, next, FIBER(state), FIBER_RUNS);
    as_st64(A, VMR, OFF(fiber), next);
#define X(type, kept, name) if (!not_moved(OFF(name))) field_loaded(j, next, FIBER(name), sizeof(kept), OFF(name), sizeof(type));
    FIBER_RUNNING(X)
#undef X
    if (j->vm->shared->slice) {   /* its slice begins (fiber_slice), the count exact where a PRIMPUSH ends its run */
        as_ld64(A, R_S0, shared, (int32_t)offsetof(VMShared, slice));
        as_add_rr(A, R_S0, COUNTR);
        as_st64(A, VMR, OFF(slice_end), R_S0);
    }
    as_ld64(A, R_S0, next, FIBER(seen));
    as_test_rr(A, R_S0, R_S0);
    as_jcc(A, CC_NE, &seen);
    as_lea(A, R_S0, shared, -1, 1, SCHED(unseen));
    as_bind(A, &seen);
    as_st64(A, VMR, OFF(seen), R_S0);
    as_st64i(A, VMR, OFF(top_frame), 0);
    as_st64i(A, VMR, OFF(verify_frame), 0);
    as_ld64(A, R_S3, VMR, OFF(stack));
    as_ld32(A, R_S0, next, FIBER(fp));
    as_lea(A, BASER, R_S3, R_S0, sizeof(Value), 0);
    as_ld64(A, R_S0, VMR, OFF(stack_clean));
    as_lea(A, R_S0, R_S3, R_S0, sizeof(Value), -(int32_t)(ROOM_SLACK * sizeof(Value)));
    as_xchg_mr(A, VMR, OFF(stack_room), R_S0);   /* (a fence: an interrupt's handler makes it 0, vm_clean_stack) */
    as_cmp32_mi(A, VMR, OFF(interrupt), 0);
    as_jcc(A, CC_NE, &away);
    as_ld64(A, R_S0, next, FIBER(at));
    as_test_rr(A, R_S0, R_S0);
    as_jcc(A, CC_E, &away);
    as_jmp_r(A, R_S0);
    /* the driver's to go on with */
    as_bind(A, &away);
    field_loaded(j, next, FIBER(fp), 4, OFF(fp), 8);
    field_loaded(j, next, FIBER(sp), 4, OFF(sp), 8);
    field_loaded(j, next, FIBER(func), 4, OFF(func), 4);
    field_loaded(j, next, FIBER(pc), 4, OFF(pc), 4);
    ms_store_counts(M);
    ms_call(M, (MsHelper)jit_h_switched);
    ms_handback_rax(M);
    as_label_free(&away); as_label_free(&seen);
}
/* fiber_yield: done, at done, where no other fiber is ready */
static void yield_in_line(Jit *j, AsmLabel *done, AsmLabel *slow) {
    AsmLabel alone; as_label_init(&alone);
    switch_begin(j);
    switch_to_next(j, 0, &alone, slow);
    as_bind(A, &alone);
    as_add_mi(A, VMR, OFF(turns), -1);
    ms_unit_to(M, BASER, (int32_t)sizeof(Value) * (int32_t)M->nlocals);
    as_jmp(A, done);
    as_label_free(&alone);
}
/* fiber_wait_park (w, e): the helper's where the wait in register w is not
   the running fiber's present one, which it refuses, where its value was
   given already, or where no fiber is ready and the program is at its end.
   (A wait is a pointer, and a fiber that has none has unit there.) */
static void wait_park_in_line(Jit *j, int32_t w, AsmLabel *slow) {
    switch_begin(j);
    as_ld64(A, R_S0, BASER, (int32_t)sizeof(Value) * w);
    as_cmp_rm(A, R_S0, FIBER_ME, FIBER(wait));
    as_jcc(A, CC_NE, slow);
    as_cmp8_mi(A, FIBER_ME, FIBER(permit), 0);
    as_jcc(A, CC_NE, slow);
    switch_to_next(j, 1, slow, slow);
}
void emit_PRIMPUSH(Jit *j, uint32_t pc, int32_t a, const uint8_t *L, uint32_t n) {
    (void)pc; (void)n;
    AsmLabel done, slow, back; as_label_init(&done); as_label_init(&slow); as_label_init(&back);
    int in_line = !M->shares         /* (there the queues are scheduler.h's) */
        && !j->vm->prog.reruns   /* (there a fiber that leaves holds what it evaluates: fiber.c, hold_thunks) */
        && !j->vm->shared->native_code   /* (and native code's have a raw area each, which a switch in line does not move) */
        && !j->vm->events;               /* (and C says what happens: --events) */
    if (in_line && a == PRIM_fiber_yield) yield_in_line(j, &done, &slow);
    else if (in_line && a == PRIM_fiber_wait_park) wait_park_in_line(j, read_i32(L), &slow);
    as_bind(A, &slow);
    ms_sync(M, j->next, 0);
    as_mov_ri(A, ms_arg(M, 1), a);
    as_mov_ri(A, ms_arg(M, 2), (int64_t)(L - j->vm->prog.code));
    int goes = M->shares && !j->vm->shared->native_code;
    if (goes) as_lea_label(A, ms_arg(M, 3), jit_landing(j, j->next));
    ms_call(M, goes ? (a == PRIM_fiber_wait_park ? (MsHelper)jit_h_parks : (MsHelper)jit_h_primpush_goes) : M->shares ? (MsHelper)jit_h_primpush_many : (MsHelper)jit_h_primpush);
    as_test_rr(A, R_S0, R_S0);
    as_jcc(A, CC_E, &back);
    if (goes) {   /* another fiber's compiled code, or a handler's: on there as the driver would (ms_emit_enter), and not by way of it */
        AsmLabel hand; as_label_init(&hand);
        as_cmp_ri(A, R_S0, RUN_NATIVE);
        as_jcc(A, CC_NE, &hand);
        ms_reload_frame(M);
        as_ld64(A, COUNTR, VMR, OFF(instructions));
        as_ld64(A, R_GO, VMR, OFF(jit_own.at));
        as_ld64(A, R_S0, VMR, OFF(ret_value));
        as_jmp_r(A, R_GO);
        as_bind(A, &hand);
        as_label_free(&hand);
    }
    ms_handback_rax(M);   /* the frame a handler's, another world's (Runtime.restore), or another fiber's: no home of this one's is to be loaded */
    as_bind(A, &back);
    ms_reload(M);
    as_bind(A, &done);
    as_label_free(&done); as_label_free(&slow); as_label_free(&back);
}
/* PUSHHANDLER in line where the table has room (M5): the handler written
   as vm_push_handler writes it -- its pc, the VM's stack pointer (the
   frame's registers' top), its frame, and the address of its code here --
   else the helper, which grows the table */
void emit_PUSHHANDLER(Jit *j, uint32_t pc, int32_t a) {
    AsmLabel full, pushed; as_label_init(&full); as_label_init(&pushed);
    tally(j, JIT_PUSHES, R_S0);
    as_ld64(A, R_S0, VMR, OFF(hp));
    as_cmp_rm(A, R_S0, VMR, OFF(handlers_cap));
    as_jcc(A, CC_AE, &full);
    as_mul_ri(A, R_S1, R_S0, (int32_t)sizeof(Handler));
    as_add_rm(A, R_S1, VMR, OFF(handlers));
    as_st32i(A, R_S1, (int32_t)offsetof(Handler, pc), a);
    as_st32i(A, R_S1, (int32_t)offsetof(Handler, func), (int32_t)j->f);
    ms_base_index(M, R_S2, 0);   /* the frame: its base (native-frames.md, M4) */
    as_st64(A, R_S1, (int32_t)offsetof(Handler, fp), R_S2);
    as_add_ri(A, R_S2, (int32_t)j->m.nlocals);
    as_st64(A, R_S1, (int32_t)offsetof(Handler, sp), R_S2);
    as_lea_label(A, R_S2, jit_landing(j, (uint32_t)a));
    as_st64(A, R_S1, (int32_t)offsetof(Handler, native), R_S2);
    as_add_ri(A, R_S0, 1);
    as_st64(A, VMR, OFF(hp), R_S0);
    as_jmp(A, &pushed);
    as_bind(A, &full);
    ms_sync(M, j->next, 0);
    as_mov_ri(A, ms_arg(M, 1), a);
    as_lea_label(A, ms_arg(M, 2), jit_landing(j, (uint32_t)a));
    ms_call(M, (MsHelper)jit_h_push_handler);
    ms_reload_clobbered(M, pc);   /* the stack did not move; the homes the call clobbered (M9) */
    as_bind(A, &pushed);
    as_label_free(&full); as_label_free(&pushed);
}
void emit_POPHANDLER(Jit *j, uint32_t pc) {
    (void)pc;
    as_cmp_mi(A, VMR, OFF(hp), 0);
    as_jcc(A, CC_E, jit_fatal(j, FATAL_POPHANDLER, 0, 0, 0));
    as_add_mi(A, VMR, OFF(hp), -1);
}
void emit_CATCH(Jit *j, uint32_t pc, int32_t a) {
    (void)pc;
    ms_copy(M, a, (int32_t)j->m.nlocals);
}
/* RAISE: in line where nothing but the unwinding is to be done (M5) --
   no debugger watching raises, no fibers in a program with suspensions
   (whose they are the helper looks up), a handler there, not the REPL's
   (whose raise records the frames it leaves: vm_raise), and its code compiled --
   as vm_raise unwinds: the handler popped, its frame the VM's (the
   watermark lowered to it), the exception pushed at its stack pointer,
   and on into its code, which loads the homes it needs from their slots
   (written back first where the handler may be this function's). Else
   the helper. */
void emit_RAISE(Jit *j, uint32_t pc, int32_t a) {
    (void)pc;
    AsmLabel hand; as_label_init(&hand);
    tally(j, JIT_RAISES, R_S0);
    /* the homes written back first: a raw one's word may be a box, whose
       helper clobbers rax */
    if (j->m.has_handlers) ms_writeback(M, M->cur_pc);
    ms_load_obj(M, R_S0, a, K_EXN, jit_fatal(j, FATAL_RAISE, 0, 0, 0));
    {
        AsmLabel slow, nodbg;
        as_label_init(&slow); as_label_init(&nodbg);
        as_ld64(A, R_S1, VMR, OFF(view.dbg));
        as_test_rr(A, R_S1, R_S1);
        as_jcc(A, CC_E, &nodbg);
        as_cmp32_mi(A, R_S1, (int32_t)offsetof(Debugger, raise_mode), 0);
        as_jcc(A, CC_NE, &slow);
        as_bind(A, &nodbg);
        if (j->vm->prog.suspends) {
            /* a program of several fibers: the suspensions whose code the
               raise leaves are to be let go (runtime/fiber.c, vm_thunks_left) */
            as_cmp32_mi(A, VMR, OFF(view.thunks), THUNKS_OWNED);
            as_jcc(A, CC_AE, &slow);
        }
        as_ld64(A, R_S1, VMR, OFF(hp));
        as_test_rr(A, R_S1, R_S1);
        as_jcc(A, CC_E, &slow);                       /* uncaught */
        as_cmp_rm(A, R_S1, VMR, OFF(raise_mark));
        as_jcc(A, CC_E, &slow);                       /* the REPL's handler */
        as_sub_ri(A, R_S1, 1);
        as_mul_ri(A, R_S2, R_S1, (int32_t)sizeof(Handler));
        as_add_rm(A, R_S2, VMR, OFF(handlers));
        as_ld64(A, R_S6, R_S2, (int32_t)offsetof(Handler, native));
        as_test_rr(A, R_S6, R_S6);
        as_jcc(A, CC_E, &slow);                       /* the interpreter's */
        as_ld64(A, R_S3, R_S2, (int32_t)offsetof(Handler, fp));
        as_cmp_rm(A, R_S3, VMR, OFF(fp_low));
        as_jcc(A, CC_B, &slow);                       /* below the stack's watermark: its barrier moves (native-frames.md, M5) */
        as_st64(A, VMR, OFF(hp), R_S1);
        as_st64(A, VMR, OFF(fp), R_S3);
        as_ld32(A, R_S1, R_S2, (int32_t)offsetof(Handler, func));
        as_st32(A, VMR, OFF(func), R_S1);
        /* the handler's frame's registers the code's (its base: native-frames.md, M4) */
        as_mov_rr(A, BASER, R_S3);
        ms_scale_index(M, BASER);
        as_add_rm(A, BASER, VMR, OFF(stack));
        /* the exception at its stack pointer, its code */
        as_ld64(A, R_S1, R_S2, (int32_t)offsetof(Handler, sp));
        ms_scale_index(M, R_S1);
        as_add_rm(A, R_S1, VMR, OFF(stack));
        as_st64(A, R_S1, 0, R_S0);
        as_jmp_r(A, R_S6);
        as_bind(A, &slow);
        as_label_free(&slow); as_label_free(&nodbg);
    }
    ms_sync(M, j->next, 0);
    as_mov_ri(A, ms_arg(M, 1), a);
    ms_call(M, (MsHelper)jit_h_raise);
    ms_reload_frame(M);
    as_test_rr(A, R_S0, R_S0);
    as_jcc(A, CC_E, &hand);
    as_ld64(A, COUNTR, VMR, OFF(instructions));   /* the count the sync gave (D9 B) */
    as_jmp_r(A, R_S0);
    as_bind(A, &hand);
    ms_handback(M, RUN_INTERP);
    as_label_free(&hand);
}

/* ---- D15 C: calls of n arguments through a closure ----
   In line where the closure has n parameters, as CALL is where it has
   one; any other, and a partial application, the general path's
   (SLOW_APPLY). Where not every function has its arity in the section, a
   callee's registers would be filled from the second (fill_unit_dynamic),
   which an argument is: left to the interpreter. */
static int call_args(Jit *j, const uint8_t *L, uint32_t n, int32_t *args) {
    if (n < 2 || n > 64 || !j->jit->all_meta) { jit_unsupported(j); return 0; }
    for (uint32_t i = 0; i < n; i++) args[i] = read_i32(L + 4 * i);
    return 1;
}
void emit_CALLN(Jit *j, uint32_t pc, int32_t a, int32_t b, const uint8_t *L, uint32_t n) {
    (void)b;
    int32_t args[64];
    if (call_args(j, L, n, args)) call_object(j, pc, a, n, args, K_CLOSURE);
}
void emit_TAILCALLN(Jit *j, uint32_t pc, int32_t a, int32_t b, const uint8_t *L, uint32_t n) {
    (void)b;
    int32_t args[64];
    if (call_args(j, L, n, args)) tail_object(j, pc, a, n, args);
}

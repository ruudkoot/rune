/* The portable assembler (asm.h) as calls of lib/native's neutral level
   (asm_sml.h). */
#include "asm.h"
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* x86-64's condition numbers (x64.h) as NATIVE_ASM's constructors */
static const char *const ccname[16] = { "Ov", "NoOv", "Below", "AboveEq", "Equal", "NotEqual", "BelowEq", "Above",
                                        "Sign", "NoSign", "Parity", "NoParity", "Less", "GreaterEq", "LessEq", "Greater" };

static void emit(Asm *a, const char *fmt, ...);
static void fail(Asm *a, const char *what) { a->failed = 1; emit(a, "(* cannot say: %s *)", what); }

/* a register: one the code keeps, by its role, or one the generator marked */
static char rbuf[8][40];
static int rn;
static const char *reg(Asm *a, int r) {
    if (r == R_VM) return "N.vm";
    if (r == R_BASEI) return "N.heap";
    if (r == R_BASER) return "N.base";
    for (int i = 0; i < a->nregs; i++) if (a->regs[i].reg == r) return a->regs[i].name;
    char *b = rbuf[rn++ & 7];
    snprintf(b, sizeof rbuf[0], "?r%d", r);
    fail(a, "a register the generator did not mark");
    return b;
}
static const char *freg(Asm *a, int f) {
    for (int i = 0; i < a->nfregs; i++) if (a->fregs[i].reg == f) return a->fregs[i].name;
    fail(a, "an xmm register the generator did not mark");
    return "?f";
}
static const char *label(Asm *a, AsmSmlLabel *l) {
    if (l->name) return l->name;
    if (!l->made[0]) snprintf(l->made, sizeof l->made, "l_%c", 'a' + (a->nlabels++ % 26));
    return l->made;
}
static const char *cond(Asm *a, int cc) {
    if (cc >= 0 && cc < 16) return ccname[cc];
    fail(a, "a floating-point condition");
    return "?cc";
}

static void emit(Asm *a, const char *fmt, ...) {
    char buf[256];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(buf, sizeof buf, fmt, ap);
    va_end(ap);
    if (a->n == a->cap) {
        int cap = a->cap ? 2 * a->cap : 64;
        char **l = realloc(a->lines, (size_t)cap * sizeof *l);
        if (!l) { a->failed = 1; return; }
        a->lines = l;
        a->cap = cap;
    }
    size_t len = strlen(buf) + 1;
    char *copy = malloc(len);
    if (!copy) { a->failed = 1; return; }
    memcpy(copy, buf, len);
    a->lines[a->n++] = copy;
}

void tx_reg(Asm *a, int r, const char *name) { if (a->nregs < 8) { a->regs[a->nregs].reg = r; a->regs[a->nregs++].name = name; } }
void sx_freg(Asm *a, int f, const char *name) { if (a->nfregs < 4) { a->fregs[a->nfregs].reg = f; a->fregs[a->nfregs++].name = name; } }
void sx_unmark(Asm *a) { a->nregs = 0; a->nfregs = 0; }
void tx_clear(Asm *a) { for (int i = 0; i < a->n; i++) free(a->lines[i]); a->n = 0; a->failed = 0; a->nlabels = 0; }
void tx_label_name(AsmSmlLabel *l, const char *name) { l->name = name; }

/* ---- asm.h ---- */
#define NO(what) fail(a, what)
void as_init(Asm *a) { memset(a, 0, sizeof *a); }
void as_free(Asm *a) { tx_clear(a); free(a->lines); a->lines = NULL; a->cap = 0; }
void as_label_init(AsmLabel *l) { memset(l, 0, sizeof *l); }
void as_label_free(AsmLabel *l) { (void)l; }
void as_bind(Asm *a, AsmLabel *l) { l->bound = 1; emit(a, "N.bind (a, %s)", label(a, l)); }
int as_bound(const AsmLabel *l) { return l->bound; }
int as_dangling(const AsmLabel *l) { (void)l; return 0; }
void as_u32(Asm *a, uint32_t v) { (void)v; NO("data"); }
void as_u64(Asm *a, uint64_t v) { (void)v; NO("data"); }
void as_offset32_at(Asm *a, size_t at, size_t table_at, AsmLabel *l) { (void)at; (void)table_at; (void)l; NO("a jump table"); }
size_t as_align4(Asm *a) { return (size_t)a->n; }

void as_mov_rr(Asm *a, int rd, int rs) { emit(a, "N.movRR (a, %s, %s)", reg(a, rd), reg(a, rs)); }
void as_mov_ri(Asm *a, int rd, int64_t v) { emit(a, "N.movRI (a, %s, %lld)", reg(a, rd), (long long)v); }
void as_ld64(Asm *a, int rd, int base, int32_t disp) { emit(a, "N.ld64 (a, %s, %s, %d)", reg(a, rd), reg(a, base), (int)disp); }
void as_ld32(Asm *a, int rd, int base, int32_t disp) { emit(a, "N.ld32 (a, %s, %s, %d)", reg(a, rd), reg(a, base), (int)disp); }
void as_ld32s(Asm *a, int rd, int base, int32_t disp) { emit(a, "N.ld32s (a, %s, %s, %d)", reg(a, rd), reg(a, base), (int)disp); }
void as_ld32sx(Asm *a, int rd, int base, int index) { (void)rd; (void)base; (void)index; NO("a table's entry"); }
void as_ld16(Asm *a, int rd, int base, int32_t disp) { emit(a, "N.ld16 (a, %s, %s, %d)", reg(a, rd), reg(a, base), (int)disp); }
void as_ld8(Asm *a, int rd, int base, int32_t disp) { emit(a, "N.ld8 (a, %s, %s, %d)", reg(a, rd), reg(a, base), (int)disp); }
void as_st64(Asm *a, int base, int32_t disp, int rs) { emit(a, "N.st64 (a, %s, %d, %s)", reg(a, base), (int)disp, reg(a, rs)); }
void as_st32(Asm *a, int base, int32_t disp, int rs) { emit(a, "N.st32 (a, %s, %d, %s)", reg(a, base), (int)disp, reg(a, rs)); }
void as_st16(Asm *a, int base, int32_t disp, int rs) { (void)base; (void)disp; (void)rs; NO("a store of 16 bits"); }
void as_st8(Asm *a, int base, int32_t disp, int rs) { emit(a, "N.st8 (a, %s, %d, %s)", reg(a, base), (int)disp, reg(a, rs)); }
void as_st64i(Asm *a, int base, int32_t disp, int32_t v) { emit(a, "N.st64i (a, %s, %d, %d)", reg(a, base), (int)disp, (int)v); }
/* (a word whose high half is not 0, as an object's header has its constructor tag there, by its halves: a parameter of the
   high one times 65536 would be past a 31-bit int) */
void as_st32i(Asm *a, int base, int32_t disp, int32_t v) {
    if (v >= 65536) emit(a, "N.st32h (a, %s, %d, %d, %d)", reg(a, base), (int)disp, (int)(v & 0xFFFF), (int)(v >> 16));
    else emit(a, "N.st32i (a, %s, %d, %d)", reg(a, base), (int)disp, (int)v);
}
void as_st8i(Asm *a, int base, int32_t disp, int v) { emit(a, "N.st8i (a, %s, %d, %d)", reg(a, base), (int)disp, v); }
void as_ld64x(Asm *a, int rd, int base, int index, int scale, int32_t disp) {
    emit(a, "N.ld64x (a, %s, %s, %s, %d, %d)", reg(a, rd), reg(a, base), reg(a, index), scale, (int)disp);
}
void as_lea(Asm *a, int rd, int base, int index, int scale, int32_t disp) {
    if (index < 0) emit(a, "N.lea (a, %s, %s, %d)", reg(a, rd), reg(a, base), (int)disp);
    else emit(a, "N.leax (a, %s, %s, %s, %d, %d)", reg(a, rd), reg(a, base), reg(a, index), scale, (int)disp);
}
void as_lea_label(Asm *a, int rd, AsmLabel *l) { emit(a, "N.leaLabel (a, %s, %s)", reg(a, rd), label(a, l)); }
void as_ld128(Asm *a, int f, int base, int32_t disp) { (void)f; (void)base; (void)disp; NO("a 16-byte move"); }
void as_st128(Asm *a, int base, int32_t disp, int f) { (void)f; (void)base; (void)disp; NO("a 16-byte move"); }
void as_ld128x(Asm *a, int f, int base, int index) { (void)f; (void)base; (void)index; NO("a 16-byte move"); }
void as_st128x(Asm *a, int base, int index, int f) { (void)f; (void)base; (void)index; NO("a 16-byte move"); }

#define RR(name, sml) void as_##name(Asm *a, int rd, int rs) { emit(a, "N." sml " (a, %s, %s)", reg(a, rd), reg(a, rs)); }
RR(add_rr, "addRR") RR(sub_rr, "subRR") RR(and_rr, "andRR") RR(or_rr, "orRR") RR(xor_rr, "xorRR")
RR(cmp_rr, "cmpRR") RR(test_rr, "testRR") RR(mul_rr, "mulRR")
#undef RR
#define RI(name, sml) void as_##name(Asm *a, int rd, int32_t v) { emit(a, "N." sml " (a, %s, %d)", reg(a, rd), (int)v); }
RI(add_ri, "addRI") RI(sub_ri, "subRI") RI(cmp_ri, "cmpRI") RI(and_ri, "andRI") RI(or_ri, "orRI") RI(test_ri, "testRI")
#undef RI
void as_test8_mi(Asm *a, int base, int32_t disp, int v) { emit(a, "N.test8MI (a, %s, %d, %d)", reg(a, base), (int)disp, v); }
void as_ror_ri(Asm *a, int r, int n) { emit(a, "N.rorRI (a, %s, %d)", reg(a, r), n); }
/* (the condition that says a carry is another of an addition on aarch64) */
void as_add_jc(Asm *a, int rd, int rs, AsmLabel *carry) { (void)rd; (void)rs; (void)carry; NO("a carry"); }
void as_sub_jb(Asm *a, int rd, int rs, AsmLabel *borrow) { as_sub_rr(a, rd, rs); as_jcc(a, CC_B, borrow); }
void as_mul_ri(Asm *a, int rd, int rs, int32_t v) { emit(a, "N.mulRI (a, %s, %s, %d)", reg(a, rd), reg(a, rs), (int)v); }
void as_mul_jo(Asm *a, int rd, int rs, AsmLabel *overflow) { emit(a, "N.mulJo (a, %s, %s, %s)", reg(a, rd), reg(a, rs), label(a, overflow)); }
void as_neg(Asm *a, int r) { emit(a, "N.neg (a, %s)", reg(a, r)); }
void as_not(Asm *a, int r) { emit(a, "N.notR (a, %s)", reg(a, r)); }
void as_bswap(Asm *a, int r) { (void)r; NO("bswap"); }
void as_shl_ri(Asm *a, int r, int n) { emit(a, "N.shlRI (a, %s, %d)", reg(a, r), n); }
void as_shr_ri(Asm *a, int r, int n) { emit(a, "N.shrRI (a, %s, %d)", reg(a, r), n); }
void as_sar_ri(Asm *a, int r, int n) { emit(a, "N.sarRI (a, %s, %d)", reg(a, r), n); }
/* the count's register is fixed (rcx), which an allocated register cannot promise */
void as_shl_rr(Asm *a, int r) { (void)r; NO("a shift by a register"); }
void as_shr_rr(Asm *a, int r) { (void)r; NO("a shift by a register"); }
void as_divmod(Asm *a, int divisor) { (void)divisor; NO("a division"); }
void as_udivmod(Asm *a, int divisor) { (void)divisor; NO("a division"); }
void as_smulhi(Asm *a, int r) { (void)r; NO("a high product"); }
void as_umulhi(Asm *a, int r) { (void)r; NO("a high product"); }
void as_add_mi(Asm *a, int base, int32_t disp, int32_t v) { emit(a, "N.addMI (a, %s, %d, %d)", reg(a, base), (int)disp, (int)v); }
void as_add_rm(Asm *a, int rd, int base, int32_t disp) { emit(a, "N.addRM (a, %s, %s, %d)", reg(a, rd), reg(a, base), (int)disp); }
void as_add_rm_to_mem(Asm *a, int base, int32_t disp, int rs) { emit(a, "N.addMR (a, %s, %d, %s)", reg(a, base), (int)disp, reg(a, rs)); }
void as_sub_rm(Asm *a, int rd, int base, int32_t disp) { emit(a, "N.subRM (a, %s, %s, %d)", reg(a, rd), reg(a, base), (int)disp); }
void as_cmp_rm(Asm *a, int r, int base, int32_t disp) { emit(a, "N.cmpRM (a, %s, %s, %d)", reg(a, r), reg(a, base), (int)disp); }
void as_xchg_mr(Asm *a, int base, int32_t disp, int r) { emit(a, "N.xchgMR (a, %s, %d, %s)", reg(a, base), (int)disp, reg(a, r)); }
void as_cas_mr(Asm *a, int base, int32_t disp, int r) { emit(a, "N.casMR (a, %s, %d, %s, %s)", reg(a, base), (int)disp, reg(a, R_S0), reg(a, r)); }
void as_cas16_mr(Asm *a, int base, int32_t disp, int r) { (void)base; (void)disp; (void)r; NO("a swap of 16 bits"); }
void as_cmp_mi(Asm *a, int base, int32_t disp, int32_t v) { emit(a, "N.cmpMI (a, %s, %d, %d)", reg(a, base), (int)disp, (int)v); }
void as_cmp8_mi(Asm *a, int base, int32_t disp, int v) { emit(a, "N.cmp8MI (a, %s, %d, %d)", reg(a, base), (int)disp, v); }
void as_cmp32_mi(Asm *a, int base, int32_t disp, int32_t v) { emit(a, "N.cmp32MI (a, %s, %d, %d)", reg(a, base), (int)disp, (int)v); }

void as_jmp(Asm *a, AsmLabel *l) { emit(a, "N.jmp (a, %s)", label(a, l)); }
void as_jcc(Asm *a, int cc, AsmLabel *l) { emit(a, "N.jcc (a, N.%s, %s)", cond(a, cc), label(a, l)); }
void as_jmp_r(Asm *a, int r) { emit(a, "N.jmpR (a, %s)", reg(a, r)); }
void as_jmp_to(Asm *a, const void *at) { (void)at; NO("a jump to an address"); }
void as_jmp_m(Asm *a, int base, int32_t disp) { emit(a, "N.jmpM (a, %s, %d)", reg(a, base), (int)disp); }
void as_call_to(Asm *a, const void *at) { (void)at; NO("a call of an address"); }
size_t as_trampoline(Asm *a, int win, uint64_t addr) { (void)win; (void)addr; NO("a trampoline"); return 0; }
void as_call_r(Asm *a, int r) { (void)r; NO("a call"); }
void as_ret_align(Asm *a) { (void)a; }
void as_ret_addr(Asm *a, int rd, AsmLabel *l) { as_lea_label(a, rd, l); }
void as_jmp_ret(Asm *a, int base, int32_t disp) { as_jmp_m(a, base, disp); }
int as_call_len(int r) { (void)r; return 0; }
void as_add_before_call(Asm *a, int rd, int32_t v, int call_len) { (void)call_len; as_add_ri(a, rd, v); }
void as_call_ret(Asm *a, AsmLabel *l) { (void)l; NO("a call"); }
void as_call_ret_to(Asm *a, const void *at) { (void)at; NO("a call of an address"); }
void as_call_ret_r(Asm *a, int r) { (void)r; NO("a call"); }
void as_pop_ret(Asm *a, int base, int32_t disp) { (void)base; (void)disp; NO("a return"); }
void as_push_ret(Asm *a, int base, int32_t disp) { (void)base; (void)disp; NO("a return"); }
void as_ret_word(Asm *a, int base, int32_t disp) { (void)base; (void)disp; NO("a return"); }
void as_ret(Asm *a) { NO("a return"); }
void as_trap(Asm *a) { emit(a, "N.trap a"); }
void as_setcc(Asm *a, int rd, int cc) { emit(a, "N.setcc (a, %s, N.%s)", reg(a, rd), cond(a, cc)); }
void as_push(Asm *a, int r) { (void)r; NO("a push"); }
void as_pop(Asm *a, int r) { (void)r; NO("a pop"); }
void as_call_room(Asm *a, int win, int make) { (void)win; (void)make; NO("a call's room"); }

void as_fld(Asm *a, int f, int base, int32_t disp) { emit(a, "N.fld (a, %s, %s, %d)", freg(a, f), reg(a, base), (int)disp); }
void as_fst(Asm *a, int base, int32_t disp, int f) { emit(a, "N.fst (a, %s, %d, %s)", reg(a, base), (int)disp, freg(a, f)); }
#define FF(name, sml) void as_##name(Asm *a, int fd, int fs) { emit(a, "N." sml " (a, %s, %s)", freg(a, fd), freg(a, fs)); }
FF(fmov, "fmov") FF(fadd, "fadd") FF(fsub, "fsub") FF(fmul, "fmul") FF(fdiv, "fdiv") FF(fsqrt, "fsqrt") FF(fcmp, "fcmp")
#undef FF
void as_fzero(Asm *a, int f) { emit(a, "N.fzero (a, %s)", freg(a, f)); }
void as_fmov_rf(Asm *a, int r, int f) { emit(a, "N.fmovRF (a, %s, %s)", reg(a, r), freg(a, f)); }
void as_fmov_fr(Asm *a, int f, int r) { emit(a, "N.fmovFR (a, %s, %s)", freg(a, f), reg(a, r)); }

void as_stub_enter(Asm *a, int win) { (void)win; NO("the enter stub"); }
void as_stub_leave(Asm *a, int win) { (void)win; NO("the leave stub"); }
int as_arg(int win, int i) { static const int sysv[4] = { RDI, RSI, RDX, RCX }, w[4] = { RCX, RDX, R8, R9 }; return win ? w[i] : sysv[i]; }
void as_call_c(Asm *a, int win, uint64_t addr) { (void)win; (void)addr; NO("a call into C"); }

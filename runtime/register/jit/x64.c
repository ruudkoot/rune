/* The x86-64 encoder of runtime/register's JIT (x64.h): the bytes of each
   instruction as the Intel manual gives them. A memory operand is
   [base + index*scale + disp], base and index registers; the encoder
   takes care of what the ModRM byte cannot say directly (rsp and r12 as a
   base need a SIB byte, rbp and r13 a displacement). */
#include "x64.h"

#include <stdlib.h>
#include <string.h>

void x64_init(X64 *a) { memset(a, 0, sizeof *a); }
void x64_free(X64 *a) { free(a->buf); free(a->refs); a->buf = NULL; a->refs = NULL; a->n = a->cap = 0; a->nrefs = a->refs_cap = 0; }
size_t x64_size(const X64 *a) { return a->n; }

/* room for n more bytes; 0 when there is none, and the encoder is failed */
static int grow(X64 *a, size_t n) {
    if (a->failed) return 0;
    size_t cap = a->cap ? a->cap : 4096;
    while (cap < a->n + n) cap *= 2;
    uint8_t *b = realloc(a->buf, cap);
    if (!b) { a->failed = 1; return 0; }
    a->buf = b;
    a->cap = cap;
    return 1;
}
static inline int room(X64 *a, size_t n) { return (!a->failed && a->n + n <= a->cap) || grow(a, n); }

/* bytes written at p, which has room for them: where the next goes */
static inline uint8_t *put8(uint8_t *p, int b) { p[0] = (uint8_t)b; return p + 1; }
static inline uint8_t *put32(uint8_t *p, uint32_t v) {
    p[0] = (uint8_t)v; p[1] = (uint8_t)(v >> 8); p[2] = (uint8_t)(v >> 16); p[3] = (uint8_t)(v >> 24);
    return p + 4;
}
static inline uint8_t *put64(uint8_t *p, uint64_t v) { return put32(put32(p, (uint32_t)v), (uint32_t)(v >> 32)); }

/* An instruction, room for the longest asked for once: `bytes` is where its
   last byte ends, an expression of p, where its first one goes. REL is one
   that ends in a rel32 to the label l. */
enum { LONGEST = 16 };   /* (15, by the manual) */
#define INS(a, bytes) do { if (room(a, LONGEST)) { uint8_t *p = (a)->buf + (a)->n; (a)->n = (size_t)((bytes) - (a)->buf); } } while (0)
#define REL(a, bytes, l) do { INS(a, bytes); rel32(a, l); } while (0)

void x64_byte(X64 *a, uint8_t b) { if (room(a, 1)) a->buf[a->n++] = b; }
void x64_u32(X64 *a, uint32_t v) { if (room(a, 4)) { put32(a->buf + a->n, v); a->n += 4; } }
void x64_u64(X64 *a, uint64_t v) { if (room(a, 8)) { put64(a->buf + a->n, v); a->n += 8; } }
void x64_u64_at(X64 *a, size_t at, uint64_t v) {
    if (at + 8 > a->n) { a->failed = 1; return; }
    put64(a->buf + at, v);
}

/* ---- labels ---- */
void x64_label_init(X64Label *l) { l->at = -1; l->refs = -1; }
int x64_bound(const X64Label *l) { return l->at >= 0; }
static void patch32(X64 *a, int32_t at, int32_t v) {
    if (a->failed) return;
    if (at < 0 || (size_t)at > a->n || a->n - (size_t)at < 4) { a->failed = 1; return; }
    put32(a->buf + at, (uint32_t)v);
}
void x64_bind(X64 *a, X64Label *l) {
    if (a->failed) return;
    l->at = (int32_t)a->n;
    for (int32_t i = l->refs; i >= 0; i = a->refs[i].next) {
        const X64Ref *r = &a->refs[i];
        patch32(a, r->at, l->at - (r->table >= 0 ? r->table : r->at + 4));
    }
    l->refs = -1;
}
/* the four bytes at `at` refer to l, which is not bound yet */
static void refer(X64 *a, X64Label *l, int32_t at, int32_t table) {
    if (a->nrefs == a->refs_cap) {
        int32_t cap = a->refs_cap ? a->refs_cap * 2 : 64;
        X64Ref *r = realloc(a->refs, (size_t)cap * sizeof *r);
        if (!r) { a->failed = 1; return; }
        a->refs = r;
        a->refs_cap = cap;
    }
    a->refs[a->nrefs] = (X64Ref){ at, table, l->refs };
    l->refs = a->nrefs++;
}
void x64_offset32_at(X64 *a, size_t at, size_t table_at, X64Label *l) {
    if (a->failed) return;
    if (l->at >= 0) patch32(a, (int32_t)at, l->at - (int32_t)table_at);
    else refer(a, l, (int32_t)at, (int32_t)table_at);
}
/* a rel32 to l, patched now or when l is bound, in the room asked for its instruction (REL) */
static void rel32(X64 *a, X64Label *l) {
    if (a->failed) return;
    if (l->at < 0) refer(a, l, (int32_t)a->n, -1);
    put32(a->buf + a->n, l->at >= 0 ? (uint32_t)(l->at - ((int32_t)a->n + 4)) : 0);
    a->n += 4;
}
/* and one to an address, where it is known where the code will be */
static void rel32_to(X64 *a, int op, const void *target) {
    int64_t rel = (int64_t)((uintptr_t)target - (a->base + a->n + 5));
    if (!a->base || rel < INT32_MIN || rel > INT32_MAX) { a->failed = 1; return; }
    INS(a, put32(put8(p, op), (uint32_t)(int32_t)rel));
}
void x64_jmp_to(X64 *a, const void *target) { rel32_to(a, 0xE9, target); }
void x64_call_to(X64 *a, const void *target) { rel32_to(a, 0xE8, target); }

/* ---- the prefix and the operand bytes ---- */
/* a REX where it has a bit, which byte registers above rbx need with none to mean their low byte */
static inline uint8_t *rex8(uint8_t *p, int w, int reg, int index, int base, int lowbyte) {
    int bits = w << 3 | ((reg >> 3) & 1) << 2 | (index >= 0 ? (index >> 3) & 1 : 0) << 1 | ((base >> 3) & 1);
    return bits || (lowbyte >= 4 && lowbyte < 8) ? put8(p, 0x40 | bits) : p;
}
static inline uint8_t *rex(uint8_t *p, int w, int reg, int index, int base) { return rex8(p, w, reg, index, base, 0); }
static inline uint8_t *modrm_rr(uint8_t *p, int reg, int rm) { return put8(p, 0xC0 | (reg & 7) << 3 | (rm & 7)); }
static uint8_t *modrm_mem(uint8_t *p, int reg, int base, int index, int scale, int32_t disp) {
    int mod;
    if (disp == 0 && (base & 7) != 5) mod = 0;
    else if (disp >= -128 && disp <= 127) mod = 1;
    else mod = 2;
    if (index >= 0 || (base & 7) == 4) {
        int ss = scale == 8 ? 3 : scale == 4 ? 2 : scale == 2 ? 1 : 0;
        int idx = index >= 0 ? index & 7 : 4;
        p = put8(put8(p, mod << 6 | (reg & 7) << 3 | 4), ss << 6 | idx << 3 | (base & 7));
    } else p = put8(p, mod << 6 | (reg & 7) << 3 | (base & 7));
    return mod == 1 ? put8(p, disp) : mod == 2 ? put32(p, (uint32_t)disp) : p;
}
/* one opcode byte (or two after 0x0F) with a register and a memory operand */
static inline uint8_t *opcode(uint8_t *p, int op, int op2) { return op2 >= 0 ? put8(put8(p, op), op2) : put8(p, op); }
static inline uint8_t *op_rm(uint8_t *p, int w, int op, int op2, int reg, int base, int index, int scale, int32_t disp) {
    return modrm_mem(opcode(rex(p, w, reg, index, base), op, op2), reg, base, index, scale, disp);
}
static inline uint8_t *op_rr(uint8_t *p, int w, int op, int op2, int reg, int rm) {
    return modrm_rr(opcode(rex(p, w, reg, -1, rm), op, op2), reg, rm);
}

/* ---- moves ---- */
void x64_mov_rr(X64 *a, int dst, int src) { INS(a, op_rr(p, 1, 0x89, -1, src, dst)); }
/* The shortest of three: what 32 bits hold unsigned is a move to the low
   half, which clears the high one (5 bytes, 6 for r8 on); what they hold
   signed is the 64-bit move of an immediate (7); the rest is the 64-bit
   immediate itself (10). None touches the flags. */
void x64_mov_ri(X64 *a, int dst, int64_t imm) {
    if (imm >= 0 && imm <= (int64_t)UINT32_MAX) INS(a, put32(put8(rex(p, 0, 0, -1, dst), 0xB8 + (dst & 7)), (uint32_t)imm));
    else if (imm >= INT32_MIN && imm <= INT32_MAX) INS(a, put32(op_rr(p, 1, 0xC7, -1, 0, dst), (uint32_t)(int32_t)imm));
    else INS(a, put64(put8(rex(p, 1, 0, -1, dst), 0xB8 + (dst & 7)), (uint64_t)imm));
}
void x64_mov_rm(X64 *a, int dst, int base, int32_t disp) { INS(a, op_rm(p, 1, 0x8B, -1, dst, base, -1, 1, disp)); }
void x64_mov_rmx(X64 *a, int dst, int base, int index, int scale, int32_t disp) { INS(a, op_rm(p, 1, 0x8B, -1, dst, base, index, scale, disp)); }
void x64_mov_mr(X64 *a, int base, int32_t disp, int src) { INS(a, op_rm(p, 1, 0x89, -1, src, base, -1, 1, disp)); }
void x64_mov_mi(X64 *a, int base, int32_t disp, int32_t imm) { INS(a, put32(op_rm(p, 1, 0xC7, -1, 0, base, -1, 1, disp), (uint32_t)imm)); }
void x64_mov32_mi(X64 *a, int base, int32_t disp, int32_t imm) { INS(a, put32(op_rm(p, 0, 0xC7, -1, 0, base, -1, 1, disp), (uint32_t)imm)); }
void x64_mov32_rm(X64 *a, int dst, int base, int32_t disp) { INS(a, op_rm(p, 0, 0x8B, -1, dst, base, -1, 1, disp)); }
void x64_mov32_mr(X64 *a, int base, int32_t disp, int src) { INS(a, op_rm(p, 0, 0x89, -1, src, base, -1, 1, disp)); }
void x64_mov16_mr(X64 *a, int base, int32_t disp, int src) { INS(a, op_rm(put8(p, 0x66), 0, 0x89, -1, src, base, -1, 1, disp)); }
void x64_movzx8_rm(X64 *a, int dst, int base, int32_t disp) { INS(a, op_rm(p, 1, 0x0F, 0xB6, dst, base, -1, 1, disp)); }
void x64_movzx16_rm(X64 *a, int dst, int base, int32_t disp) { INS(a, op_rm(p, 1, 0x0F, 0xB7, dst, base, -1, 1, disp)); }
void x64_mov8_mi(X64 *a, int base, int32_t disp, int imm8) { INS(a, put8(op_rm(p, 0, 0xC6, -1, 0, base, -1, 1, disp), imm8)); }
void x64_mov8_mr(X64 *a, int base, int32_t disp, int src) {
    INS(a, modrm_mem(put8(rex8(p, 0, src, -1, base, src), 0x88), src, base, -1, 1, disp));
}
void x64_movzx8_rr(X64 *a, int dst, int src) {
    INS(a, modrm_rr(put8(put8(rex8(p, 1, dst, -1, src, src), 0x0F), 0xB6), dst, src));
}
void x64_mov_rmi(X64 *a, int dst, int base, int index, int scale, int32_t disp) { INS(a, op_rm(p, 1, 0x8B, -1, dst, base, index, scale, disp)); }
void x64_lea(X64 *a, int dst, int base, int index, int scale, int32_t disp) { INS(a, op_rm(p, 1, 0x8D, -1, dst, base, index, scale, disp)); }
void x64_lea_rip(X64 *a, int dst, X64Label *l) {
    REL(a, put8(put8(rex(p, 1, dst, -1, 0), 0x8D), ((dst & 7) << 3) | 5), l);
}
void x64_movsxd_rmi(X64 *a, int dst, int base, int index, int scale, int32_t disp) { INS(a, op_rm(p, 1, 0x63, -1, dst, base, index, scale, disp)); }
void x64_movups_xm(X64 *a, int xmm, int base, int32_t disp) { INS(a, op_rm(p, 0, 0x0F, 0x10, xmm, base, -1, 1, disp)); }
void x64_movups_mx(X64 *a, int base, int32_t disp, int xmm) { INS(a, op_rm(p, 0, 0x0F, 0x11, xmm, base, -1, 1, disp)); }
void x64_movups_xmi(X64 *a, int xmm, int base, int index, int scale, int32_t disp) { INS(a, op_rm(p, 0, 0x0F, 0x10, xmm, base, index, scale, disp)); }
void x64_movups_mix(X64 *a, int base, int index, int scale, int32_t disp, int xmm) { INS(a, op_rm(p, 0, 0x0F, 0x11, xmm, base, index, scale, disp)); }

/* ---- arithmetic ---- */
void x64_add_rr(X64 *a, int dst, int src) { INS(a, op_rr(p, 1, 0x01, -1, src, dst)); }
void x64_sub_rr(X64 *a, int dst, int src) { INS(a, op_rr(p, 1, 0x29, -1, src, dst)); }
void x64_and_rr(X64 *a, int dst, int src) { INS(a, op_rr(p, 1, 0x21, -1, src, dst)); }
void x64_or_rr(X64 *a, int dst, int src) { INS(a, op_rr(p, 1, 0x09, -1, src, dst)); }
void x64_xor_rr(X64 *a, int dst, int src) { INS(a, op_rr(p, 1, 0x31, -1, src, dst)); }
void x64_cmp_rr(X64 *a, int a_, int b) { INS(a, op_rr(p, 1, 0x39, -1, b, a_)); }
void x64_test_rr(X64 *a, int a_, int b) { INS(a, op_rr(p, 1, 0x85, -1, b, a_)); }
static void alu_ri(X64 *a, int ext, int r, int32_t imm) {
    if (imm >= -128 && imm <= 127) INS(a, put8(op_rr(p, 1, 0x83, -1, ext, r), imm));
    else INS(a, put32(op_rr(p, 1, 0x81, -1, ext, r), (uint32_t)imm));
}
void x64_add_ri(X64 *a, int dst, int32_t imm) { alu_ri(a, 0, dst, imm); }
void x64_sub_ri(X64 *a, int dst, int32_t imm) { alu_ri(a, 5, dst, imm); }
void x64_and_ri(X64 *a, int dst, int32_t imm) { alu_ri(a, 4, dst, imm); }
void x64_cmp_ri(X64 *a, int r, int32_t imm) { alu_ri(a, 7, r, imm); }
void x64_or_ri(X64 *a, int dst, int32_t imm) { alu_ri(a, 1, dst, imm); }
/* A test of bits that the low byte has is a test of that byte, and one of
   bits the low half has a test of that half: the same flags (the sign is
   clear either way), in 2 to 4 bytes where the 64-bit test takes 7 -- and
   a tag's test, of bit 0, is the commonest instruction the code has. rax
   has forms of its own without the ModRM byte. */
void x64_test_ri(X64 *a, int r, int32_t imm) {
    if (imm >= 0 && imm <= 127) {
        if (r == RAX) { INS(a, put8(put8(p, 0xA8), imm)); return; }
        INS(a, put8(modrm_rr(put8(rex8(p, 0, 0, -1, r, r), 0xF6), 0, r), imm));
    } else if (imm >= 0) {
        if (r == RAX) { INS(a, put32(put8(p, 0xA9), (uint32_t)imm)); return; }
        INS(a, put32(op_rr(p, 0, 0xF7, -1, 0, r), (uint32_t)imm));
    } else INS(a, put32(op_rr(p, 1, 0xF7, -1, 0, r), (uint32_t)imm));
}
void x64_ror_ri(X64 *a, int r, int imm) { INS(a, put8(op_rr(p, 1, 0xC1, -1, 1, r), imm)); }
void x64_imul_rr(X64 *a, int dst, int src) { INS(a, op_rr(p, 1, 0x0F, 0xAF, dst, src)); }
void x64_imul_rri(X64 *a, int dst, int src, int32_t imm) {
    if (imm >= -128 && imm <= 127) INS(a, put8(op_rr(p, 1, 0x6B, -1, dst, src), imm));
    else INS(a, put32(op_rr(p, 1, 0x69, -1, dst, src), (uint32_t)imm));
}
void x64_neg_r(X64 *a, int r) { INS(a, op_rr(p, 1, 0xF7, -1, 3, r)); }
void x64_not_r(X64 *a, int r) { INS(a, op_rr(p, 1, 0xF7, -1, 2, r)); }
void x64_bswap_r(X64 *a, int r) { INS(a, put8(put8(put8(p, 0x48 | ((r >> 3) & 1)), 0x0F), 0xC8 + (r & 7))); }
void x64_shl_ri(X64 *a, int r, int imm) { INS(a, put8(op_rr(p, 1, 0xC1, -1, 4, r), imm)); }
void x64_shr_ri(X64 *a, int r, int imm) { INS(a, put8(op_rr(p, 1, 0xC1, -1, 5, r), imm)); }
void x64_sar_ri(X64 *a, int r, int imm) { INS(a, put8(op_rr(p, 1, 0xC1, -1, 7, r), imm)); }
void x64_shl_rcl(X64 *a, int r) { INS(a, op_rr(p, 1, 0xD3, -1, 4, r)); }
void x64_shr_rcl(X64 *a, int r) { INS(a, op_rr(p, 1, 0xD3, -1, 5, r)); }
void x64_cqo(X64 *a) { INS(a, put8(put8(p, 0x48), 0x99)); }
void x64_imul_r(X64 *a, int r) { INS(a, op_rr(p, 1, 0xF7, -1, 5, r)); }   /* REX.W F7 /5 */
void x64_mul_r(X64 *a, int r) { INS(a, op_rr(p, 1, 0xF7, -1, 4, r)); }    /* REX.W F7 /4 */
void x64_idiv_r(X64 *a, int r) { INS(a, op_rr(p, 1, 0xF7, -1, 7, r)); }
void x64_div_r(X64 *a, int r) { INS(a, op_rr(p, 1, 0xF7, -1, 6, r)); }
void x64_add_mi(X64 *a, int base, int32_t disp, int32_t imm) {
    if (imm >= -128 && imm <= 127) INS(a, put8(op_rm(p, 1, 0x83, -1, 0, base, -1, 1, disp), imm));
    else INS(a, put32(op_rm(p, 1, 0x81, -1, 0, base, -1, 1, disp), (uint32_t)imm));
}
void x64_add_mr(X64 *a, int base, int32_t disp, int src) { INS(a, op_rm(p, 1, 0x01, -1, src, base, -1, 1, disp)); }
void x64_add_rm(X64 *a, int dst, int base, int32_t disp) { INS(a, op_rm(p, 1, 0x03, -1, dst, base, -1, 1, disp)); }
void x64_sub_rm(X64 *a, int dst, int base, int32_t disp) { INS(a, op_rm(p, 1, 0x2B, -1, dst, base, -1, 1, disp)); }
void x64_sub_mr(X64 *a, int base, int32_t disp, int src) { INS(a, op_rm(p, 1, 0x29, -1, src, base, -1, 1, disp)); }
void x64_cmp_mr(X64 *a, int base, int32_t disp, int src) { INS(a, op_rm(p, 1, 0x39, -1, src, base, -1, 1, disp)); }
void x64_cmp_rm(X64 *a, int r, int base, int32_t disp) { INS(a, op_rm(p, 1, 0x3B, -1, r, base, -1, 1, disp)); }
void x64_xchg_mr(X64 *a, int base, int32_t disp, int r) { INS(a, op_rm(p, 1, 0x87, -1, r, base, -1, 1, disp)); }
void x64_lock_cmpxchg_mr(X64 *a, int base, int32_t disp, int r) { INS(a, op_rm(put8(p, 0xF0), 1, 0x0F, 0xB1, r, base, -1, 1, disp)); }
void x64_lock_cmpxchg16_mr(X64 *a, int base, int32_t disp, int r) { INS(a, op_rm(put8(put8(p, 0xF0), 0x66), 0, 0x0F, 0xB1, r, base, -1, 1, disp)); }
void x64_cmp_mi(X64 *a, int base, int32_t disp, int32_t imm) {
    if (imm >= -128 && imm <= 127) INS(a, put8(op_rm(p, 1, 0x83, -1, 7, base, -1, 1, disp), imm));
    else INS(a, put32(op_rm(p, 1, 0x81, -1, 7, base, -1, 1, disp), (uint32_t)imm));
}
void x64_cmp8_mi(X64 *a, int base, int32_t disp, int imm8) { INS(a, put8(op_rm(p, 0, 0x80, -1, 7, base, -1, 1, disp), imm8)); }
void x64_test8_mi(X64 *a, int base, int32_t disp, int imm8) { INS(a, put8(op_rm(p, 0, 0xF6, -1, 0, base, -1, 1, disp), imm8)); }
void x64_cmp32_mi(X64 *a, int base, int32_t disp, int32_t imm) { INS(a, put32(op_rm(p, 0, 0x81, -1, 7, base, -1, 1, disp), (uint32_t)imm)); }
void x64_setcc_r8(X64 *a, int cc, int r) {
    INS(a, modrm_rr(put8(put8(rex8(p, 0, 0, -1, r, r), 0x0F), 0x90 + cc), 0, r));
}

/* ---- SSE2 ---- */
static void sse_rm(X64 *a, int prefix, int op, int xmm, int base, int32_t disp) {
    INS(a, modrm_mem(put8(put8(rex(put8(p, prefix), 0, xmm, -1, base), 0x0F), op), xmm, base, -1, 1, disp));
}
static void sse_rr(X64 *a, int prefix, int op, int dst, int src) {
    INS(a, modrm_rr(put8(put8(rex(put8(p, prefix), 0, dst, -1, src), 0x0F), op), dst, src));
}
void x64_movsd_xm(X64 *a, int xmm, int base, int32_t disp) { sse_rm(a, 0xF2, 0x10, xmm, base, disp); }
void x64_movsd_mx(X64 *a, int base, int32_t disp, int xmm) { sse_rm(a, 0xF2, 0x11, xmm, base, disp); }
void x64_movsd_xx(X64 *a, int dst, int src) { sse_rr(a, 0xF2, 0x10, dst, src); }
/* the whole register, which depends on nothing (movsd between registers
   merges into its destination, a dependency on what it held: a chain
   through a loop's iterations, M10) */
void x64_movaps_xx(X64 *a, int dst, int src) {
    INS(a, modrm_rr(put8(put8(rex(p, 0, dst, -1, src), 0x0F), 0x28), dst, src));
}
void x64_addsd(X64 *a, int dst, int src) { sse_rr(a, 0xF2, 0x58, dst, src); }
void x64_sqrtsd(X64 *a, int dst, int src) { sse_rr(a, 0xF2, 0x51, dst, src); }
void x64_subsd(X64 *a, int dst, int src) { sse_rr(a, 0xF2, 0x5C, dst, src); }
void x64_mulsd(X64 *a, int dst, int src) { sse_rr(a, 0xF2, 0x59, dst, src); }
void x64_divsd(X64 *a, int dst, int src) { sse_rr(a, 0xF2, 0x5E, dst, src); }
void x64_ucomisd(X64 *a, int a_, int b) { sse_rr(a, 0x66, 0x2E, a_, b); }
void x64_xorpd(X64 *a, int dst, int src) { sse_rr(a, 0x66, 0x57, dst, src); }
/* cvtsi2sd xmm, r64 and cvttsd2si r64, xmm: an integer to a double, rounded
   as the mode says, and a double to an integer, truncated (0x8000000000000000
   for a NaN and for what 64 bits do not hold) */
void x64_cvtsi2sd(X64 *a, int xmm, int r) { INS(a, modrm_rr(put8(put8(rex(put8(p, 0xF2), 1, xmm, -1, r), 0x0F), 0x2A), xmm, r)); }
void x64_cvttsd2si(X64 *a, int r, int xmm) { INS(a, modrm_rr(put8(put8(rex(put8(p, 0xF2), 1, r, -1, xmm), 0x0F), 0x2C), r, xmm)); }
void x64_movq_rx(X64 *a, int r, int xmm) { INS(a, modrm_rr(put8(put8(rex(put8(p, 0x66), 1, xmm, -1, r), 0x0F), 0x7E), xmm, r)); }
void x64_movq_xr(X64 *a, int xmm, int r) { INS(a, modrm_rr(put8(put8(rex(put8(p, 0x66), 1, xmm, -1, r), 0x0F), 0x6E), xmm, r)); }

/* ---- control ---- */
void x64_jmp(X64 *a, X64Label *l) { REL(a, put8(p, 0xE9), l); }
void x64_jcc(X64 *a, int cc, X64Label *l) { REL(a, put8(put8(p, 0x0F), 0x80 + cc), l); }
void x64_jmp_r(X64 *a, int r) { INS(a, modrm_rr(put8(rex(p, 0, 0, -1, r), 0xFF), 4, r)); }
void x64_jmp_m(X64 *a, int base, int index, int scale, int32_t disp) { INS(a, op_rm(p, 0, 0xFF, -1, 4, base, index, scale, disp)); }
void x64_call_r(X64 *a, int r) { INS(a, modrm_rr(put8(rex(p, 0, 0, -1, r), 0xFF), 2, r)); }
void x64_call(X64 *a, X64Label *l) { REL(a, put8(p, 0xE8), l); }
void x64_push_m(X64 *a, int base, int32_t disp) { INS(a, op_rm(p, 0, 0xFF, -1, 6, base, -1, 1, disp)); }
void x64_pop_m(X64 *a, int base, int32_t disp) { INS(a, op_rm(p, 0, 0x8F, -1, 0, base, -1, 1, disp)); }
void x64_lea_disp(X64 *a, int rd, int base, int32_t disp, int sib) {
    int small = disp >= -128 && disp <= 127;
    if ((base & 7) == 4 || (base & 7) == 5) { a->failed = 1; return; }
    if (!room(a, LONGEST)) return;
    uint8_t *p = put8(put8(a->buf + a->n, 0x48 | (rd >= 8 ? 4 : 0) | (base >= 8 ? 1 : 0)), 0x8D);
    p = put8(p, (small ? 0x40 : 0x80) | (rd & 7) << 3 | (sib ? 4 : (base & 7)));
    if (sib) p = put8(p, 0x20 | (base & 7));   /* no index */
    a->n = (size_t)((small ? put8(p, disp) : put32(p, (uint32_t)disp)) - a->buf);
}
void x64_ret(X64 *a) { INS(a, put8(p, 0xC3)); }
void x64_push_r(X64 *a, int r) { INS(a, put8(rex(p, 0, 0, -1, r), 0x50 + (r & 7))); }
void x64_pop_r(X64 *a, int r) { INS(a, put8(rex(p, 0, 0, -1, r), 0x58 + (r & 7))); }
void x64_int3(X64 *a) { INS(a, put8(p, 0xCC)); }

/* An x86-64 encoder for the code runtime/register's JIT makes (docs/plans/jit.md,
   D3, M4): a buffer of bytes, labels bound and patched, and the
   instructions the macro-assembler (masm.h) is written in. Nothing here
   knows a Value or a VM. The System V and Windows conventions differ only
   in which registers a call into C takes and keeps, which masm.c knows. */
#ifndef RUNE_JIT_X64_H
#define RUNE_JIT_X64_H

#include <stddef.h>
#include <stdint.h>

enum X64Reg { RAX = 0, RCX, RDX, RBX, RSP, RBP, RSI, RDI, R8, R9, R10, R11, R12, R13, R14, R15 };
enum X64Xmm { XMM0 = 0, XMM1, XMM2, XMM3, XMM4, XMM5, XMM6, XMM7, XMM8, XMM9, XMM10, XMM11, XMM12, XMM13, XMM14, XMM15 };
/* the condition of a jcc or setcc: the low four bits of its opcode */
enum X64Cond { CC_O = 0, CC_NO, CC_B, CC_AE, CC_E, CC_NE, CC_BE, CC_A, CC_S, CC_NS, CC_P, CC_NP, CC_L, CC_GE, CC_LE, CC_G };

/* A label: where it is bound in the buffer, or -1; and, until it is, the
   last place that refers to it (X64.refs), or -1. It has no memory of its
   own to free. */
typedef struct X64Label { int32_t at, refs; } X64Label;
/* Four bytes at `at` that say where a label is, once it is bound: a rel32,
   from the byte after them, or an entry of the table at `table` (-1:
   none), from there; and the place that refers to the same label before
   this one, or -1. */
typedef struct X64Ref { int32_t at, table, next; } X64Ref;

typedef struct X64 {
    uintptr_t base;     /* where the code will be placed, for a jump to an address (0: unknown) */
    uint8_t *buf;
    size_t n, cap;
    X64Ref *refs;       /* the references to labels not bound when they were made */
    int32_t nrefs, refs_cap;
    int failed;         /* out of memory, or a label never bound: the code is not to be used */
} X64;

void x64_init(X64 *a);
void x64_free(X64 *a);
size_t x64_size(const X64 *a);
/* bytes that are no instruction: a table's, or what pads to an address */
void x64_byte(X64 *a, uint8_t b);
void x64_u32(X64 *a, uint32_t v);
void x64_u64(X64 *a, uint64_t v);

void x64_label_init(X64Label *l);
void x64_bind(X64 *a, X64Label *l);
int x64_bound(const X64Label *l);

/* moves */
void x64_mov_rr(X64 *a, int dst, int src);                      /* dst := src, 64 bits */
void x64_mov_ri(X64 *a, int dst, int64_t imm);                  /* dst := imm */
void x64_mov_rm(X64 *a, int dst, int base, int32_t disp);       /* dst := [base + disp], 64 bits */
void x64_mov_rmx(X64 *a, int dst, int base, int index, int scale, int32_t disp);   /* dst := [base + index * scale + disp] */
void x64_mov_mr(X64 *a, int base, int32_t disp, int src);       /* [base + disp] := src, 64 bits */
void x64_mov_mi(X64 *a, int base, int32_t disp, int32_t imm);   /* [base + disp] := imm, sign-extended to 64 bits */
void x64_mov32_mi(X64 *a, int base, int32_t disp, int32_t imm); /* [base + disp] := imm, 32 bits */
void x64_mov32_rm(X64 *a, int dst, int base, int32_t disp);     /* dst := [base + disp], 32 bits zero-extended */
void x64_mov32_mr(X64 *a, int base, int32_t disp, int src);     /* [base + disp] := src, 32 bits */
void x64_mov16_mr(X64 *a, int base, int32_t disp, int src);     /* [base + disp] := src, 16 bits */
void x64_movzx8_rm(X64 *a, int dst, int base, int32_t disp);    /* dst := byte [base + disp], zero-extended */
void x64_movzx16_rm(X64 *a, int dst, int base, int32_t disp);   /* dst := word [base + disp], zero-extended */
void x64_mov8_mi(X64 *a, int base, int32_t disp, int imm8);     /* byte [base + disp] := imm8 */
void x64_mov8_mr(X64 *a, int base, int32_t disp, int src);      /* byte [base + disp] := low byte of src (rax..rdx) */
void x64_movzx8_rr(X64 *a, int dst, int src);                   /* dst := low byte of src, zero-extended */
void x64_mov_rmi(X64 *a, int dst, int base, int index, int scale, int32_t disp);   /* dst := [base + index*scale + disp] */
void x64_lea(X64 *a, int dst, int base, int index, int scale, int32_t disp);       /* index -1: none */
void x64_lea_rip(X64 *a, int dst, X64Label *l);                                    /* dst := the address of l */
void x64_movsxd_rmi(X64 *a, int dst, int base, int index, int scale, int32_t disp);  /* dst := [base + index*scale + disp], 32 bits sign-extended */
/* 16 bytes at a time, unaligned, through an xmm register */
void x64_movups_xm(X64 *a, int xmm, int base, int32_t disp);
void x64_movups_mx(X64 *a, int base, int32_t disp, int xmm);
void x64_movups_xmi(X64 *a, int xmm, int base, int index, int scale, int32_t disp);
void x64_movups_mix(X64 *a, int base, int index, int scale, int32_t disp, int xmm);

/* arithmetic, 64 bits */
void x64_add_rr(X64 *a, int dst, int src);
void x64_sub_rr(X64 *a, int dst, int src);
void x64_and_rr(X64 *a, int dst, int src);
void x64_or_rr(X64 *a, int dst, int src);
void x64_xor_rr(X64 *a, int dst, int src);
void x64_cmp_rr(X64 *a, int a_, int b);
void x64_test_rr(X64 *a, int a_, int b);
void x64_add_ri(X64 *a, int dst, int32_t imm);
void x64_sub_ri(X64 *a, int dst, int32_t imm);
void x64_and_ri(X64 *a, int dst, int32_t imm);
void x64_cmp_ri(X64 *a, int r, int32_t imm);
void x64_or_ri(X64 *a, int dst, int32_t imm);
void x64_test_ri(X64 *a, int r, int32_t imm);                  /* the flags of r & imm */
void x64_ror_ri(X64 *a, int r, int imm);
void x64_test8_mi(X64 *a, int base, int32_t disp, int imm8);    /* the flags of byte [base + disp] & imm8 */
void x64_imul_rr(X64 *a, int dst, int src);
void x64_imul_rri(X64 *a, int dst, int src, int32_t imm);   /* dst := src * imm */
void x64_neg_r(X64 *a, int r);
void x64_not_r(X64 *a, int r);
void x64_bswap_r(X64 *a, int r);    /* the bytes of r in the other order */
void x64_shl_ri(X64 *a, int r, int imm);
void x64_shr_ri(X64 *a, int r, int imm);
void x64_sar_ri(X64 *a, int r, int imm);
void x64_shl_rcl(X64 *a, int r);     /* by cl */
void x64_shr_rcl(X64 *a, int r);
void x64_cqo(X64 *a);
/* the one-operand multiplications, rdx:rax := rax * r, signed and
   unsigned: the high half of a product (a division by a constant) */
void x64_imul_r(X64 *a, int r);
void x64_mul_r(X64 *a, int r);
void x64_idiv_r(X64 *a, int r);
void x64_div_r(X64 *a, int r);
void x64_add_mi(X64 *a, int base, int32_t disp, int32_t imm);   /* [base + disp] += imm, 64 bits */
void x64_add_mr(X64 *a, int base, int32_t disp, int src);
void x64_add_rm(X64 *a, int dst, int base, int32_t disp);       /* dst += [base + disp] */
void x64_sub_rm(X64 *a, int dst, int base, int32_t disp);       /* dst -= [base + disp] */
void x64_sub_mr(X64 *a, int base, int32_t disp, int src);
void x64_cmp_mr(X64 *a, int base, int32_t disp, int src);       /* [base + disp] against src */
void x64_cmp_rm(X64 *a, int r, int base, int32_t disp);         /* r against [base + disp] */
void x64_xchg_mr(X64 *a, int base, int32_t disp, int r);        /* r and [base + disp] exchanged, locked as it always is */
void x64_lock_cmpxchg_mr(X64 *a, int base, int32_t disp, int r);  /* [base + disp] := r where it is rax (ZF), else rax := [base + disp] */
void x64_lock_cmpxchg16_mr(X64 *a, int base, int32_t disp, int r);   /* the same of 16 bits, ax and r's low ones; the rest of rax stays */
void x64_cmp_mi(X64 *a, int base, int32_t disp, int32_t imm);   /* 64-bit compare with a sign-extended imm */
void x64_cmp8_mi(X64 *a, int base, int32_t disp, int imm8);     /* byte compare */
void x64_cmp32_mi(X64 *a, int base, int32_t disp, int32_t imm);
void x64_setcc_r8(X64 *a, int cc, int r);    /* the low byte of r (rax..rbx: no REX needed) */

/* SSE2 on doubles */
void x64_movsd_xm(X64 *a, int xmm, int base, int32_t disp);
void x64_movsd_mx(X64 *a, int base, int32_t disp, int xmm);
void x64_movsd_xx(X64 *a, int dst, int src);   /* dst := src, the low double */
void x64_addsd(X64 *a, int dst, int src);
void x64_sqrtsd(X64 *a, int dst, int src);
void x64_movaps_xx(X64 *a, int dst, int src);   /* dst := src, the whole register */
void x64_subsd(X64 *a, int dst, int src);
void x64_mulsd(X64 *a, int dst, int src);
void x64_divsd(X64 *a, int dst, int src);
void x64_ucomisd(X64 *a, int a_, int b);
void x64_xorpd(X64 *a, int dst, int src);
void x64_cvtsi2sd(X64 *a, int xmm, int r);                       /* xmm := (double) r, 64 bits */
void x64_cvttsd2si(X64 *a, int r, int xmm);                      /* r := the double truncated, 64 bits */
void x64_movq_rx(X64 *a, int r, int xmm);    /* r := the bits of xmm */
void x64_movq_xr(X64 *a, int xmm, int r);

/* control */
void x64_jmp(X64 *a, X64Label *l);
void x64_jcc(X64 *a, int cc, X64Label *l);
void x64_jmp_r(X64 *a, int r);
void x64_jmp_to(X64 *a, const void *target);   /* jmp rel32 to an address, from base + here; fails when out of reach */
void x64_call_to(X64 *a, const void *target);  /* call rel32 to an address, the same */
void x64_jmp_m(X64 *a, int base, int index, int scale, int32_t disp);   /* jmp [base + index*scale + disp] */
void x64_call_r(X64 *a, int r);
void x64_call(X64 *a, X64Label *l);                /* call rel32 to a label */
void x64_push_m(X64 *a, int base, int32_t disp);   /* push qword [base + disp] */
/* lea rd, [base + disp], with a SIB byte it needs not where sib (a byte
   longer: the length an emitter chooses); base not rsp, r12, rbp or r13 */
void x64_lea_disp(X64 *a, int rd, int base, int32_t disp, int sib);
void x64_pop_m(X64 *a, int base, int32_t disp);    /* pop qword [base + disp] */
void x64_ret(X64 *a);
void x64_push_r(X64 *a, int r);
void x64_pop_r(X64 *a, int r);
void x64_int3(X64 *a);
/* a table entry: the offset of l from the table's start at table_at, written
   now or when l is bound, 32 bits at at */
void x64_offset32_at(X64 *a, size_t at, size_t table_at, X64Label *l);
void x64_u64_at(X64 *a, size_t at, uint64_t v);

#endif

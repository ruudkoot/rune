/* A test of the JIT's encoder (runtime/register/jit/x64.h; make test-register-jit): the
   bytes of a few instructions against what the manual gives, and two
   functions written with it and run. */
#include "register/jit/x64.h"
#include "sys/sys.h"
#include <stdio.h>
#include <string.h>

static void *run(X64 *a) {
    void *m = sys_code_alloc(4096);
    memcpy(m, a->buf, a->n);
    sys_code_protect(m, 4096, 1);
    sys_code_flush(m, 4096);
    return m;
}
/* an object pointer is not a function pointer in ISO C: through memcpy */
typedef long (*Fn2)(long, long);
typedef void (*Cp)(void *, const void *);
static Fn2 as_fn2(void *p) { Fn2 f; memcpy(&f, &p, sizeof f); return f; }
static Cp as_cp(void *p) { Cp f; memcpy(&f, &p, sizeof f); return f; }
static int expect(const char *what, X64 *a, const char *hex) {
    char got[512]; got[0] = 0;
    for (size_t i = 0; i < a->n; i++) sprintf(got + strlen(got), "%02x", a->buf[i]);
    if (strcmp(got, hex) != 0) { printf("FAIL %s: %s, expected %s\n", what, got, hex); return 1; }
    return 0;
}
static int32_t word_at(const X64 *a, size_t at) {
    return (int32_t)((uint32_t)a->buf[at] | (uint32_t)a->buf[at + 1] << 8 | (uint32_t)a->buf[at + 2] << 16 | (uint32_t)a->buf[at + 3] << 24);
}
/* three labels referred to by turns, in jumps and in the entries of a
   table, 300 times in all, and bound one after another with references to
   the others between */
static int references(void) {
    enum { LABELS = 3, REFS = 300 };
    X64 a; X64Label l[LABELS];
    size_t at[REFS]; int fails = 0;
    x64_init(&a);
    for (int k = 0; k < LABELS; k++) x64_label_init(&l[k]);
    for (int i = 0; i < REFS; i++) {
        if (i >= REFS / 2 && i % 50 == 0 && (i - REFS / 2) / 50 < LABELS) x64_bind(&a, &l[(i - REFS / 2) / 50]);
        if (i % 2) { x64_jmp(&a, &l[i % LABELS]); at[i] = a.n - 4; }
        else { at[i] = a.n; x64_u32(&a, 0); x64_offset32_at(&a, at[i], 7, &l[i % LABELS]); }
    }
    for (int i = 0; i < REFS; i++) {
        int32_t from = i % 2 ? (int32_t)at[i] + 4 : 7, to = l[i % LABELS].at;
        if (word_at(&a, at[i]) != to - from) { printf("FAIL reference %d: %d, expected %d\n", i, word_at(&a, at[i]), to - from); fails++; }
    }
    if (a.failed) { printf("FAIL references: the encoder failed\n"); fails++; }
    x64_free(&a);
    return fails;
}
/* the longest instructions at each distance from the end of the buffer as
   it is first made: the same bytes as in an empty one */
static int at_the_end(void) {
    int fails = 0;
    for (int k = 0; k < 20; k++) {
        X64 a, b;
        x64_init(&a); x64_init(&b);
        for (int i = 0; i < 4096 - k; i++) x64_byte(&a, 0x90);
        size_t n = a.n;
        x64_mov_mi(&a, R12, 0x12345678, 0x789ABCD); x64_mov_mi(&b, R12, 0x12345678, 0x789ABCD);
        x64_lock_cmpxchg16_mr(&a, R12, 0x12345678, R9); x64_lock_cmpxchg16_mr(&b, R12, 0x12345678, R9);
        if (a.failed || a.n - n != b.n || memcmp(a.buf + n, b.buf, b.n) != 0) { printf("FAIL an instruction %d bytes before the buffer's end\n", k); fails++; }
        x64_free(&a); x64_free(&b);
    }
    return fails;
}
int main(void) {
    int fails = references() + at_the_end();
    X64 a;
    /* the bytes */
    x64_init(&a); x64_mov_rr(&a, RAX, R13); fails += expect("mov rax, r13", &a, "4c89e8"); x64_free(&a);
    x64_init(&a); x64_mov_rm(&a, RAX, R12, 8); fails += expect("mov rax, [r12+8]", &a, "498b442408"); x64_free(&a);
    x64_init(&a); x64_mov_rm(&a, RCX, R13, 0); fails += expect("mov rcx, [r13]", &a, "498b4d00"); x64_free(&a);
    x64_init(&a); x64_mov_mr(&a, RBP, 0x100, RAX); fails += expect("mov [rbp+256], rax", &a, "48898500010000"); x64_free(&a);
    x64_init(&a); x64_movups_xm(&a, XMM0, R13, 16); fails += expect("movups xmm0, [r13+16]", &a, "410f104510"); x64_free(&a);
    x64_init(&a); x64_movups_xmi(&a, XMM1, R13, RBP, 1, 32); fails += expect("movups xmm1, [r13+rbp+32]", &a, "410f104c2d20"); x64_free(&a);
    x64_init(&a); x64_mov_mi(&a, R13, 0, 1); fails += expect("mov qword [r13], 1", &a, "49c7450001000000"); x64_free(&a);
    x64_init(&a); x64_imul_rri(&a, RCX, R11, 72); fails += expect("imul rcx, r11, 72", &a, "496bcb48"); x64_free(&a);
    x64_init(&a); a.base = 0x10000; x64_call_to(&a, (const void *)(uintptr_t)0x10100); fails += expect("call rel32 (+0xfb)", &a, "e8fb000000"); x64_free(&a);
    x64_init(&a); a.base = 0x10100; x64_call_to(&a, (const void *)(uintptr_t)0x10000); fails += expect("call rel32 (-0x105)", &a, "e8fbfeffff"); x64_free(&a);
    x64_init(&a); x64_imul_rri(&a, RCX, R11, 720); fails += expect("imul rcx, r11, 720", &a, "4969cbd0020000"); x64_free(&a);
    /* the high half of a product, rdx:rax := rax * r (a division by a constant) */
    x64_init(&a); x64_imul_r(&a, RCX); fails += expect("imul rcx", &a, "48f7e9"); x64_free(&a);
    x64_init(&a); x64_mul_r(&a, RCX); fails += expect("mul rcx", &a, "48f7e1"); x64_free(&a);
    x64_init(&a); x64_imul_r(&a, R9); fails += expect("imul r9", &a, "49f7e9"); x64_free(&a);
    x64_init(&a); x64_mul_r(&a, R11); fails += expect("mul r11", &a, "49f7e3"); x64_free(&a);
    x64_init(&a); x64_mul_r(&a, R8); fails += expect("mul r8", &a, "49f7e0"); x64_free(&a);
    x64_init(&a); x64_movsd_xx(&a, XMM3, XMM9); fails += expect("movsd xmm3, xmm9", &a, "f2410f10d9"); x64_free(&a);
    x64_init(&a); x64_sqrtsd(&a, XMM0, XMM1); fails += expect("sqrtsd xmm0, xmm1", &a, "f20f51c1"); x64_free(&a);
    x64_init(&a); x64_cvtsi2sd(&a, XMM0, RAX); fails += expect("cvtsi2sd xmm0, rax", &a, "f2480f2ac0"); x64_free(&a);
    x64_init(&a); x64_cvtsi2sd(&a, XMM9, R10); fails += expect("cvtsi2sd xmm9, r10", &a, "f24d0f2aca"); x64_free(&a);
    x64_init(&a); x64_cvttsd2si(&a, RAX, XMM0); fails += expect("cvttsd2si rax, xmm0", &a, "f2480f2cc0"); x64_free(&a);
    x64_init(&a); x64_cvttsd2si(&a, R10, XMM9); fails += expect("cvttsd2si r10, xmm9", &a, "f24d0f2cd1"); x64_free(&a);
    x64_init(&a); x64_movaps_xx(&a, XMM3, XMM9); fails += expect("movaps xmm3, xmm9", &a, "410f28d9"); x64_free(&a);
    x64_init(&a); x64_movaps_xx(&a, XMM0, XMM2); fails += expect("movaps xmm0, xmm2", &a, "0f28c2"); x64_free(&a);
    x64_init(&a); x64_cmp8_mi(&a, RAX, 0, 6); fails += expect("cmp byte [rax], 6", &a, "803806"); x64_free(&a);
    /* what the tagged word tests, sets and rotates (docs/plans/heap-layout.md, M4) */
    x64_init(&a); x64_test_ri(&a, R9, 1); fails += expect("test r9b, 1", &a, "41f6c101"); x64_free(&a);
    x64_init(&a); x64_test_ri(&a, RAX, 1); fails += expect("test al, 1", &a, "a801"); x64_free(&a);
    x64_init(&a); x64_test_ri(&a, RBX, 1); fails += expect("test bl, 1", &a, "f6c301"); x64_free(&a);
    x64_init(&a); x64_test_ri(&a, RSI, 1); fails += expect("test sil, 1", &a, "40f6c601"); x64_free(&a);
    x64_init(&a); x64_test_ri(&a, RCX, 0x1000); fails += expect("test ecx, 4096", &a, "f7c100100000"); x64_free(&a);
    x64_init(&a); x64_test_ri(&a, RAX, 0x1000); fails += expect("test eax, 4096", &a, "a900100000"); x64_free(&a);
    x64_init(&a); x64_test_ri(&a, R9, -2); fails += expect("test r9, -2", &a, "49f7c1feffffff"); x64_free(&a);
    x64_init(&a); x64_mov_ri(&a, RAX, 7); fails += expect("mov eax, 7", &a, "b807000000"); x64_free(&a);
    x64_init(&a); x64_mov_ri(&a, R10, 7); fails += expect("mov r10d, 7", &a, "41ba07000000"); x64_free(&a);
    x64_init(&a); x64_mov_ri(&a, RBX, 0xFFFFFFFFLL); fails += expect("mov ebx, 0xffffffff", &a, "bbffffffff"); x64_free(&a);
    x64_init(&a); x64_mov_ri(&a, RAX, -1); fails += expect("mov rax, -1", &a, "48c7c0ffffffff"); x64_free(&a);
    x64_init(&a); x64_mov_ri(&a, R11, 0x123456789ALL); fails += expect("mov r11, 0x123456789a", &a, "49bb9a78563412000000"); x64_free(&a);
    x64_init(&a); x64_test8_mi(&a, R14, 8, 1); fails += expect("test byte [r14+8], 1", &a, "41f6460801"); x64_free(&a);
    x64_init(&a); x64_or_ri(&a, RAX, 1); fails += expect("or rax, 1", &a, "4883c801"); x64_free(&a);
    x64_init(&a); x64_ror_ri(&a, RDX, 12); fails += expect("ror rdx, 12", &a, "48c1ca0c"); x64_free(&a);
    x64_init(&a); x64_ror_ri(&a, RAX, 52); fails += expect("ror rax, 52", &a, "48c1c834"); x64_free(&a);
    x64_init(&a); x64_bswap_r(&a, RAX); fails += expect("bswap rax", &a, "480fc8"); x64_free(&a);
    x64_init(&a); x64_mov_rmx(&a, RAX, RCX, R11, 8, -8); fails += expect("mov rax, [rcx+r11*8-8]", &a, "4a8b44d9f8"); x64_free(&a);
    x64_init(&a); x64_mov_rmx(&a, R8, RCX, R11, 8, 0); fails += expect("mov r8, [rcx+r11*8]", &a, "4e8b04d9"); x64_free(&a);
    x64_init(&a); x64_bswap_r(&a, R11); fails += expect("bswap r11", &a, "490fcb"); x64_free(&a);
    x64_init(&a); x64_bswap_r(&a, RDX); fails += expect("bswap rdx", &a, "480fca"); x64_free(&a);
    x64_init(&a); x64_sub_rm(&a, RAX, R13, 0x10); fails += expect("sub rax, [r13+0x10]", &a, "492b4510"); x64_free(&a);
    /* a word that threads share: an exchange, which locks as it is, and a compare and exchange, which must be told to */
    x64_init(&a); x64_xchg_mr(&a, RCX, 8, RDX); fails += expect("xchg [rcx+8], rdx", &a, "48875108"); x64_free(&a);
    x64_init(&a); x64_xchg_mr(&a, R13, 0, R9); fails += expect("xchg [r13], r9", &a, "4d874d00"); x64_free(&a);
    x64_init(&a); x64_lock_cmpxchg_mr(&a, RCX, 8, RDX); fails += expect("lock cmpxchg [rcx+8], rdx", &a, "f0480fb15108"); x64_free(&a);
    x64_init(&a); x64_lock_cmpxchg_mr(&a, R9, 16, R8); fails += expect("lock cmpxchg [r9+16], r8", &a, "f04d0fb14110"); x64_free(&a);
    x64_init(&a); x64_lock_cmpxchg16_mr(&a, RDX, 2, R8); fails += expect("lock cmpxchg [rdx+2], r8w", &a, "f066440fb14202"); x64_free(&a);
    x64_init(&a); x64_mov16_mr(&a, RCX, 8, RDX); fails += expect("mov [rcx+8], dx", &a, "66895108"); x64_free(&a);
    x64_init(&a); x64_mov16_mr(&a, R9, 2, R8); fails += expect("mov [r9+2], r8w", &a, "6645894102"); x64_free(&a);
    x64_init(&a); x64_sub_rm(&a, R8, RBP, 8); fails += expect("sub r8, [rbp+8]", &a, "4c2b4508"); x64_free(&a);
    x64_init(&a); x64_add_ri(&a, R15, 3); fails += expect("add r15, 3", &a, "4983c703"); x64_free(&a);
    x64_init(&a); x64_lea(&a, RAX, R13, RBP, 1, 48); fails += expect("lea rax, [r13+rbp+48]", &a, "498d442d30"); x64_free(&a);
    x64_init(&a); x64_jmp_r(&a, R11); fails += expect("jmp r11", &a, "41ffe3"); x64_free(&a);
    x64_init(&a); x64_call_r(&a, RAX); fails += expect("call rax", &a, "ffd0"); x64_free(&a);
    x64_init(&a); x64_movsd_xm(&a, XMM0, R13, 8); fails += expect("movsd xmm0, [r13+8]", &a, "f2410f104508"); x64_free(&a);
    x64_init(&a); x64_mov8_mr(&a, RAX, 0, RSI); fails += expect("mov [rax], sil", &a, "408830"); x64_free(&a);
    x64_init(&a); x64_setcc_r8(&a, CC_L, RAX); fails += expect("setl al", &a, "0f9cc0"); x64_free(&a);
    x64_init(&a); x64_jmp_m(&a, RAX, RCX, 8, 0); fails += expect("jmp [rax+rcx*8]", &a, "ff24c8"); x64_free(&a);
    /* a function: rdi + rsi with a loop, and a label bound after its use */
    x64_init(&a);
    X64Label top, done; x64_label_init(&top); x64_label_init(&done);
    x64_mov_rr(&a, RAX, RDI);                 /* rax = a */
    x64_bind(&a, &top);
    x64_test_rr(&a, RSI, RSI);
    x64_jcc(&a, CC_E, &done);
    x64_add_ri(&a, RAX, 1);
    x64_sub_ri(&a, RSI, 1);
    x64_jmp(&a, &top);
    x64_bind(&a, &done);
    x64_ret(&a);
    Fn2 f = as_fn2(run(&a));
    if (f(40, 2) != 42) { printf("FAIL loop: %ld\n", f(40, 2)); fails++; }
    x64_free(&a);
    /* the high halves of products, signed and unsigned: rax := a, then
       imul or mul by b, and rdx returned */
    for (int sgn = 0; sgn < 2; sgn++) {
        x64_init(&a);
        x64_mov_rr(&a, RAX, RDI);
        if (sgn) x64_imul_r(&a, RSI); else x64_mul_r(&a, RSI);
        x64_mov_rr(&a, RAX, RDX);
        x64_ret(&a);
        Fn2 hi = as_fn2(run(&a));
        static const struct { unsigned long a, b, shi, uhi; } cases[] = {
            { 3, 5, 0, 0 },
            { 0xFFFFFFFFFFFFFFFFul, 2, 0xFFFFFFFFFFFFFFFFul, 1 },                      /* -1 * 2; (2^64 - 1) * 2 */
            { 0x8000000000000000ul, 0x8000000000000000ul, 0x4000000000000000ul, 0x4000000000000000ul },
            { 0x8000000000000001ul, 0x0000000100000000ul, 0xFFFFFFFF80000000ul, 0x0000000080000000ul },
            { 0x8000018000048001ul, 0x00000000DEADBEEFul, 0xFFFFFFFF90A921D6ul, 0x000000006F56E0C5ul },
        };
        for (size_t i = 0; i < sizeof cases / sizeof cases[0]; i++) {
            unsigned long want = sgn ? cases[i].shi : cases[i].uhi;
            unsigned long got = (unsigned long)hi((long)cases[i].a, (long)cases[i].b);
            if (got != want) { printf("FAIL %s high half %lx * %lx: %lx, expected %lx\n", sgn ? "imul" : "mul", cases[i].a, cases[i].b, got, want); fails++; }
        }
        x64_free(&a);
    }
    /* a 16-byte copy through xmm0 */
    x64_init(&a);
    x64_movups_xm(&a, XMM0, RSI, 0);
    x64_movups_mx(&a, RDI, 0, XMM0);
    x64_ret(&a);
    Cp cp = as_cp(run(&a));
    char src[16] = "0123456789abcde", dst[16] = {0};
    cp(dst, src);
    if (memcmp(src, dst, 16) != 0) { printf("FAIL copy\n"); fails++; }
    x64_free(&a);
    printf(fails ? "x64: %d failures\n" : "x64: ok\n", fails);
    return fails != 0;
}

/* runtime/register/jit/asm_sml.h -- the portable assembler (asm.h) rendered as
   SML: each operation a call of lib/native's neutral level (NATIVE_ASM,
   lib/native/native_asm_sig.sml), its registers by the names the
   generator gave them. Built with -DRUNE_ASM_SML, which makes asm.h use
   this backend, into bin/runenative-templates (templates.c): the
   macro-assembler's operations that the native back end uses, run once
   each against this backend, become the functions of
   lib/native/native_sequences.sml, so that the native code has the
   layout and the sequences the JIT has, without a copy by hand
   (docs/plans/performance/ir-and-optimization.md, M13, R32).

   What the text says by name rather than number: the registers the code
   keeps (vm, heap, base: R_VM, R_BASEI, R_BASER), the registers the
   generator marked (tx_reg, sx_freg: {name}, a parameter of the
   function), the labels it named ({name}, a parameter) and those an
   operation makes for itself (l_a, l_b ...: the function makes them). A
   register it did not mark, a frame slot, a call or a stub cannot be said:
   the function is not made. Every number is written as a number, which
   the generator fits to the function's parameters; the layout's numbers
   are those of the runtime the generator was built with, which the image
   carries the key of (native_layout.h). */
#ifndef RUNE_JIT_ASM_SML_H
#define RUNE_JIT_ASM_SML_H

#include <stddef.h>
#include <stdint.h>

typedef struct AsmSmlLabel {
    const char *name;   /* the generator's name for it, or NULL: made up when first used (l_a, l_b ...) */
    char made[16];
    int bound;
} AsmSmlLabel;

typedef struct AsmSml {
    char **lines;
    int n, cap;
    int failed;         /* something the text cannot say: the function is not to be made */
    int nlabels;        /* the labels made so far: l_a ... */
    struct { int reg; const char *name; } regs[8];
    int nregs;
    struct { int reg; const char *name; } fregs[4];
    int nfregs;
} AsmSml;

void tx_reg(AsmSml *a, int reg, const char *name);      /* the general register renders as {name} */
void sx_freg(AsmSml *a, int freg, const char *name);    /* the xmm register renders as {name} */
void sx_unmark(AsmSml *a);                              /* no register marked */
void tx_clear(AsmSml *a);                               /* the lines dropped; the marks kept */
void tx_label_name(AsmSmlLabel *l, const char *name);

#endif

/* Compiling a function of the register bytecode to machine code, tier 1
   of runtime/register's JIT (docs/plans/jit.md, M4): one instruction at a time, in
   the order of the bytecode, each doing what its case in the interpreter
   does, in the same frame, with every value in its slot. The
   emitters (emit.c) are written over the macro-assembler (masm.h); this is
   what runs them: the scan of a function, its labels and its runs, the
   slow paths, the helpers the code calls into, and where the code goes. */
#ifndef RUNE_JIT_COMPILE_H
#define RUNE_JIT_COMPILE_H

#include "masm.h"
#include "register/regvm.h"

/* the convention of the calls into C that code makes: Windows's or not */
#if defined(_WIN32)
#define JIT_WIN 1
#else
#define JIT_WIN 0
#endif

/* The context of a function being compiled. */
typedef struct Jit {
    Masm m;
    VM *vm;
    JitProgram *jit;
    uint32_t f;             /* the function */
    uint32_t next;          /* the pc after the instruction being emitted */
    /* the targets the scan found, numbered from 1 in the order of the code:
       targets[k] is where the kth begins, by pc - from, and label_of[pc - from]
       the number of the one there, or 0 */
    uint32_t *label_of, *targets;
    uint32_t ntargets;
    AsmLabel *labels;       /* one per target, bound where its instruction begins; and the 0th, of what is no target, which is never bound */
    uint32_t from, to;      /* the function's code */
    int unsupported;        /* an instruction tier 1 does not compile was met */
    /* a fused compare and branch (M7): the register whose bool the flags
       hold (ZF: it is false) after the instruction just emitted, or -1;
       and the same for the instruction before this one */
    int32_t flags_for, flags_prev;
    /* the condition of the flags where they are a comparison's own, its
       bool made for the branch alone and not into its register (M6), for
       the instruction just emitted and the one before; -1: the flags are
       the bool's (ZF: false) */
    int cc_for, cc_prev;
    /* tier 2 (functors-units M1): the registers known to hold a constant
       at the instruction being emitted -- set earlier in its run by an
       INT, a CONST of a number, or a MOVE of such a register, and written
       by nothing since -- each with the constant: an immediate's word, or
       the 64 bits of a box (imm 0). Emptied where control arrives from
       elsewhere and after an instruction that does not go on to the next
       (compile.c, known_after); a division by one reads it (emit.c,
       div_const). */
    struct { int32_t reg; int imm; uint64_t word; } known[8];
    int nknown;
    const uint8_t *target;  /* the scan's: 1 where control arrives from elsewhere, by pc - from */
    /* the profile's sites (--jit-profile, M8): as many as the scan counted
       calls through a closure, branches and jumps back, filled as the
       code is emitted */
    Site *sites;
    uint32_t nsites, sites_cap;
    /* tier 2 (M9): the homes of the registers (NULL at tier 1), which
       registers are live at the entry of each instruction (a bit per
       register, one word per byte of code), and the landings: where the
       code is entered from outside -- a call returning, a raise, the
       interpreter mid-way, the entry itself -- which load the homes live
       there and go on to the instruction's label; they are numbered as the
       labels are */
    AsmLabel entry;         /* the code's start: the fill of the registers with unit (M10), then the entry's landing */
    int tier;
    Home *homes;
    uint64_t *live_in;
    AsmLabel *landings;
    /* the landings of the calls (native-frames.md, M4): each one's offset
       in the code and the pc of the call's RESULT, in the order of the
       code (CodeObject.land_offs) */
    uint32_t *land_offs, *land_pcs;
    uint32_t nlands, lands_cap;
    /* this function's arguments in registers (native-frames.md, M6): per
       parameter its home, REG_ARG_SLOT or REG_ARG_DEAD (jit.h), where its
       code takes them so at its first instruction's label (nparams 0:
       not so) -- for its own calls of itself, and its code object */
    uint32_t nparams;
    int8_t param_home[64];
    /* --jit-returns=call (native-frames.md, M7): calls by `call`, returns
       by `ret`; the entries a call goes to, which store the return
       address as the frame's return word first -- the code's start, and
       the register entry's -- before the entry and the register entry
       that the driver and the jumps take */
    int callret;
    AsmLabel call_entry, reg_call_entry;
} Jit;
/* a landing of a call bound here, returning to the RESULT at pc */
void jit_landing_here(Jit *j, uint32_t pc);

/* what native code says on a fatal error: the message of the interpreter */
enum JitFatal {
    FATAL_EXPECT_TUPLE, FATAL_EXPECT_CON, FATAL_EXPECT_CON_FIELDS, FATAL_EXPECT_CLOSURE, FATAL_EXPECT_EXN,
    FATAL_GLOBAL_UNSET, FATAL_ENV_RANGE, FATAL_SELF, FATAL_TUPLE_INDEX, FATAL_DECON_TAG, FATAL_CONTAG,
    FATAL_MKEXN, FATAL_JUMPIF, FATAL_JUMPIFNOT, FATAL_JUMPIFNOTTAG, FATAL_SWITCH, FATAL_FIELD_TAG, FATAL_FIELD_INDEX,
    FATAL_POPHANDLER, FATAL_RAISE, FATAL_CALL, FATAL_FUNCTION, FATAL_NEW_WORLD, FATAL_HOME_SLOT,
    FATAL_ENTER, FATAL_LOOP, FATAL_BLACKHOLE, FATAL_UPDATE, FATAL_SWITCHINT, FATAL_SWITCHWORD
};

/* the label of the instruction at pc, for a jump */
AsmLabel *jit_label(Jit *j, uint32_t pc);
/* a fatal error at the instruction being emitted, out of line: the label to
   jump to; where the message wants a value found at run time, the code
   leaves it in rcx and says so with rcx_arg */
AsmLabel *jit_fatal(Jit *j, int what, int32_t a, int32_t b, int rcx_arg);
/* an allocation's slow path: the object of n fields made by the helper,
   then filled and stored by fill, as the fast path did */
enum { FILL_LIST, FILL_ONE, FILL_CLOSURE, FILL_NEWEXN, FILL_MKEXN, FILL_SUSP };
AsmLabel *jit_alloc_slow(Jit *j, int kind, int contag, uint32_t n, int fill, int32_t d, int32_t a, int32_t b, const uint8_t *L);
/* fill the object in rax as fill says, then R(d) := it */
void jit_fill(Jit *j, int kind, int fill, uint32_t n, int32_t d, int32_t a, int32_t b, const uint8_t *L);
/* an instruction tier 1 does not compile: the function stays interpreted */
void jit_unsupported(Jit *j);
/* code shared by the functions' code, placed in the region's top (item 24) */
const void *jit_place_shared(VM *vm, JitProgram *jit, const uint8_t *code, size_t n);
/* where the code is entered from outside at pc (tier 2: a landing that
   loads the homes; tier 1: the instruction's label) */
AsmLabel *jit_landing(Jit *j, uint32_t pc);
/* a site of the profile for the instruction at pc, or NULL without --jit-profile (M8) */
Site *jit_site(Jit *j, int kind, uint32_t pc);

/* the helpers native code calls */
/* the primitives' helpers are given where in the code their operands are,
   not their address: a unit loaded may move the code (jit.c, jit_grow) */
int jit_h_prim(VM *vm, int prim, int32_t d, uint32_t at);
int jit_h_prim_many(VM *vm, int prim, int32_t d, uint32_t at);   /* ... of a worker among several (reg_prim_many), as the next two */
int jit_h_prim_call(VM *vm, int prim);
int jit_stops(VM *vm);
int jit_h_primpush_many(VM *vm, int prim, uint32_t at);
int jit_h_primpush_goes(VM *vm, int prim, uint32_t at, const void *landing);
int jit_h_parks(VM *vm, int prim, uint32_t at, const void *landing);
int jit_prim_double(int32_t p, int k);   /* whether the code in line of p takes argument k, or gives its result (k < 0), as a double (emit.c) */
Obj *jit_h_alloc(VM *vm, int kind, int contag, uint32_t n);
void jit_h_setenv(VM *vm, int32_t c, int32_t e, int32_t v);
void jit_h_blackhole(VM *vm);
void jit_h_update(VM *vm, int32_t v);
Value jit_h_select(VM *vm, int32_t r);
int jit_h_return(VM *vm, uint64_t value);
const void *jit_h_barrier(VM *vm, const Value *regs);
int jit_h_enter_interp(VM *vm);
int jit_h_switched(VM *vm);
void jit_h_fatal(VM *vm, int what, int32_t a, int32_t b);
void jit_h_fatal_at(VM *vm, uint32_t k, int64_t value);
MsHelper jit_libm_of(int32_t prim);   /* emit.c: the C library's function a primitive on reals is, or NULL */
void jit_h_grow(VM *vm, const Value *at);
void jit_h_push_handler(VM *vm, int32_t pc, const void *native);
const void *jit_h_raise(VM *vm, int32_t s);
/* what jit_h_interrupt answers beside a handler's native code or NULL:
   the code goes on, or leaves for the debug loop at the instruction */
#define JIT_LEAVE ((const void *)1)
#define JIT_BACK ((const void *)2)
const void *jit_h_interrupt(VM *vm);
const void *jit_h_call_interrupt(VM *vm);   /* a call's: a limit the program catches too (vm_limit_due) */
int jit_h_primpush(VM *vm, int prim, uint32_t at);
/* helpers that touch no state of the VM (no allocation, no raise, nothing
   moved), so that the code calls them with nothing synced or reloaded
   (M7): the VM is their first argument all the same, unused */
int64_t jit_h_string_order(VM *vm, const Obj *a, const Obj *b);
Value jit_h_selected(VM *vm, Value v);   /* vm_selected of a program that does not rerun (D17's C) */
/* Needs the exact VM: a comparison can end the process at a cap given it.
   1 or 0, or -1 where it gave up for the user's interrupt (values_equal),
   which the code raises by the primitive's slow path (emit.c, equal). */
int64_t jit_h_values_equal(VM *vm, const Value *x, const Value *y);
void jit_h_box_real(VM *vm, int32_t slot, uint64_t bits);
void jit_h_box_num(VM *vm, int32_t slot, uint64_t bits);

/* --jit-dump: the code of the function just compiled, placed at at, and
   its parts, written (dump.c) */
void jit_dump_function(Jit *j, const uint8_t *at);

/* the compiler: 1 when function f now has an entry, 0 when it stays interpreted */
int jit_compile(VM *vm, JitProgram *jit, uint32_t f);
int jit_compile_tier(VM *vm, JitProgram *jit, uint32_t f, int tier);
/* the code region and its stubs, made once; 0 on failure */
int jit_region_init(VM *vm, JitProgram *jit);

#endif

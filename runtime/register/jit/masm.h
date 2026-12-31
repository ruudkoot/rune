/* The macro-assembler of runtime/register's JIT (docs/plans/jit.md, D3, M4): the
   operations the emitters of the instructions are written in, over the
   encoder (x64.h), and the conventions the code keeps. Everything an
   instruction does to a Value, a frame, the heap or the VM goes through
   here; the emitters (emit.c) say what, not how.

   The registers the code keeps, all preserved across a call into C by both
   conventions:
     r13  the VM (not r12, whose every memory operand is a byte longer)
     r14  the frame's registers: vm->stack + 8 * the frame's base
     r15  the count of instructions executed
     rbp  the allocation pointer, alloc.from + alloc.used (native-frames.md,
          M8: Masm.alloc_reg; performance M6 kept the frame's record in it)
   Register k of the frame is the word at
   [r14 + 8 k]. The frame's stack pointer is its base + nlocals, plus what
   a primitive's arguments push. The frame's header is below its
   registers (vm.h, isa_frame_header; native-frames.md, M4): [r14 - 8]
   the return word, [r14 - 16] the closure, [r14 - 24] the info word. A
   call's frame begins past this frame's registers, a header and the
   callee's registers, in the stack's clean part (VM.stack_clean); the
   call writes the return word -- its landing's -- and the closure, and its
   landing goes back by as much.
   rax, rcx, rdx, r8, r11 and xmm0, xmm1 are scratch; rbx, r12, rsi, rdi,
   r10 and r9 are tier 2's homes (asm.h), and scratch where there are
   none. The machine stack holds only the call into C in progress: the
   enter stub aligns it, and the code never pushes.

   "The VM is exact where C can look" (docs/native.md): SYNC writes the
   stack pointer, the pc and the count to the VM before any call into C,
   and RELOAD takes the stack, the frame and its registers back after one,
   since a call may move the stack, and a raise the frame. */
#ifndef RUNE_JIT_MASM_H
#define RUNE_JIT_MASM_H

#include "asm.h"
#include "divplan.h"
#include "vm.h"
#include "register/jit.h"

/* A field of the state by its offset (vm.h, The state, in three): of the VM,
   which the pinned register names; and of the shared part and of the fiber,
   from the pointers the VM has to them. */
#define OFF(field) ((int32_t)offsetof(VM, field))
#define SHARED_OFF(field) ((int32_t)offsetof(VMShared, field))
#define FIBER_OFF(field) ((int32_t)offsetof(Fiber, field))

enum { VMR = R_VM, BASEI = R_BASEI, BASER = R_BASER, COUNTR = R_COUNT };

/* A slow path, emitted after the function's code: where it begins, where
   it goes back to, and what it is. */
enum SlowKind { SLOW_FATAL, SLOW_ALLOC, SLOW_GROW, SLOW_PRIM, SLOW_GROW_RAX, SLOW_TAKEN, SLOW_DEOPT, SLOW_BOXREAL, SLOW_BOXNUM, SLOW_SETENV, SLOW_INTERRUPT, SLOW_THUNK, SLOW_OWNED, SLOW_ENTER, SLOW_APPLY, SLOW_SELECT, SLOW_SLICE, SLOW_CLAIM, SLOW_OLD };
/* the words of a frame's header below its registers (vm.h, isa_frame_header) */
#define MS_HEADER 3
typedef struct Slow {
    AsmLabel here;
    AsmLabel back;
    int kind;
    uint32_t pc;          /* the pc after the instruction, for SYNC */
    uint32_t cur;         /* the instruction's own pc: what is live at its entry is written back (tier 2) */
    uint32_t ahead;       /* the instructions of its run after it, counted already (Masm.ahead) */
    int32_t a, b, c, d, e, g;   /* what the kind needs */
    uint32_t n;
    const uint8_t *L;
} Slow;

/* Where a register's value lives while the function's code runs (tier 2,
   docs/plans/jit.md M9): in its slot, as tier 1 keeps every one, or in a
   machine register. A general one for a char or a nullary constructor
   holds the value's word as the slot would (docs/plans/heap-layout.md, M4:
   the tagged word), and so does an int's or a word's where they are 63
   bits (D2 B): writing it back is one store and arithmetic is done on the
   words. A home is written back to the slot at every safepoint (ms_sync)
   and loaded again after (ms_reload), so that C, the interpreter and an
   image see the slot, and the collector's roots are the slots as before.

   A pointer's register has a general home too (performance M7, D6 A), and
   so has one the section says may hold anything, or a constructor: the
   home's tag is T_PTR, and it holds the word as the slot would, whatever
   it is -- an object's address, an immediate, a box of a real or of a
   number of 64 bits. Its tag, kind and length are tested as a slot's are
   (where the section does not vouch for them), and since the collector
   moves what it points to, it is loaded again from its slot after every
   call into C that may collect (may_move), though C keeps its register. A
   real or a number of 64 bits moved into it from a raw home goes through
   its slot, boxed there where it has no immediate (ms_need_word). Under
   --gc-verify and --gc-stress the code checks after every call into C,
   where no collection ran, that the homes C kept -- the pointers' too,
   before they are loaded again -- agree with their slots (ms_reload).

   A raw home holds the value itself and not its word: a real's is an xmm
   register with the double, and with RUNE_RAW_HOMES, where the VM keeps
   ints and words of 64 bits (RUNE_INT64, D2 A), an int's or a word's
   general register holds the 64 bits, so that arithmetic between homes
   needs no test for a box (without the switch it holds the word, which
   may be a box's address). A raw home's slot holds a word and may be behind: the
   word is made when something needs it -- a safepoint, a store into the
   heap, a move to a register that has no such home -- by encoding the
   value, or, where it has no immediate, by a helper that boxes it. That
   helper may collect, so it is called only where a collection may happen:
   from a write-back, from ms_need_word, which an emitter calls at the
   start of an instruction that will store the register's word, and from
   ms_set_num, where a result goes to a slot. Within an instruction the
   masm remembers which slots it has brought up to date (cur_reals); a
   store of a raw home's word that finds its slot behind is an emitter's
   mistake, said at compile time. */
#define MS_REAL_HOMES 1
enum HomeKind { HOME_SLOT = 0, HOME_GPR, HOME_XMM };

/* --jit-dump (performance M1): what each part of a function's code is
   for, its role, as the code is made: a mark where an instruction of the
   bytecode begins, and one where the role changes, each at its offset in
   the function's code, which the dump writes beside the bytes (dump.c).
   So every machine instruction has a role -- that of the last mark at or
   before it -- and a bytecode instruction. MR_BODY is the instruction's
   own work; the others are what the protocol around it costs: the count
   of a run, the poll, the write-back of the homes at a call, a call's
   arguments, its room check, the header of its callee's frame
   (native-frames.md, M4; a record of the frames before), its jump; the
   fill of registers with unit, a landing that loads
   the homes, a return, the slow paths, the VM made exact for C and taken
   back, the closure a call goes through, a pointer loaded from its slot,
   a tag or kind test, an allocation in line. */
enum MsRole { MR_BODY, MR_COUNT, MR_POLL, MR_WB, MR_ARGS, MR_ROOM, MR_FRAMEROOM, MR_FRAME, MR_JUMP,
              MR_FILL, MR_LAND, MR_RET, MR_SLOW, MR_SYNC, MR_CLOS, MR_PTRLD, MR_TAG, MR_ALLOC, MR__COUNT };
extern const char *const ms_role_names[MR__COUNT];
typedef struct MsMark { uint32_t off; int32_t role; uint32_t pc; } MsMark;   /* role -1: the instruction at pc begins */
typedef struct MsMarks { MsMark *at; size_t n, cap; } MsMarks;
typedef struct Home {
    uint8_t kind;
    uint8_t reg;          /* the machine register */
    uint8_t tag;          /* the tag the value has: T_INT, T_WORD, T_CHAR, T_CON0, T_REAL; T_PTR any word (M7) */
} Home;

typedef struct Masm {
    Asm a;
    int win;              /* the Windows convention for calls into C */
    int shares;           /* the code is run by several workers at once (JitProgram.shares) */
    uint32_t func;        /* the function, which a sync tells the VM (VM.func) */
    /* the allocation pointer in R_BASEI (native-frames.md, M8): alloc's
       next byte, alloc.from + alloc.used, which a sync writes back (and
       the bytes allocated since with it) and a reload takes again; 0 for
       the text backend's templates, whose code keeps its frame there */
    int alloc_reg;
#ifdef RUNE_ALLOC_RUNS
    uint32_t run_seq, alloc_seq;   /* a measuring build's: the run being made, and the last that allocated (masm.c) */
#endif
    uint32_t nlocals;     /* the function's registers */
    uint32_t nslots;      /* the registers and what a primitive's arguments push: the frame's slots */
    uint32_t nfields;     /* the fields of the object ms_alloc last made, or UINT32_MAX where the object in hand is another's */
    const void *leave;    /* the leave stub: where the code hands the VM back */
    const void *select;   /* the select stub (ms_emit_select), in the region */
    int placed;           /* where the code will run is known (the Asm's base): the region's stubs and trampolines are in reach of a direct jump or call */
    int verify;           /* --gc-verify or --gc-stress: the homes checked against their slots after a call into C (ms_reload, M7) */
    AsmLabel *(*home_fails)(struct Masm *m, uint32_t r);   /* where register r's home and slot disagree: a fatal error (compile.c) */
    /* the trampolines of the calls into C (compile.c, jit_region_init):
       the helper's address to its trampoline's, by open addressing
       (ms_tramp_slot); NULL where there are none */
    const uint64_t *tramp_from;
    const void *const *tramp_to;
    uint32_t tramp_mask;
    Slow **slow;          /* the slow paths, each a record of its own: a label of one stays where it is as others are added */
    int nslow, slow_cap;
    /* tier 2: the homes, one per register (NULL: every value in its slot),
       and which registers are live after each pc of the function (a bit
       per register, from `from`; NULL: all), for what a safepoint writes
       back and loads again */
    const Home *homes;
    const uint64_t *live;
    uint32_t from;
    const uint64_t *sync_live;   /* at both tiers: the registers live at each pc's entry (from `from`), told the VM at a sync (VM.top_live, M6); NULL: none told */
    uint32_t sync_pc;     /* the pc of the last ms_sync, for the reload after */
    uint32_t cur_pc;      /* the pc of the instruction being emitted: what is live at its entry is written back */
    uint64_t cur_def;     /* the register it defines, as a bit (compile.c says, after ms_begin; 0: none): a helper may have written its slot */
    int has_handlers;     /* the function installs a handler: a call writes back every home live at it (ms_writeback_call) */
#ifdef RUNE_JIT_CONV
    const uint8_t *conv_code;   /* the program's code: the opcode at a pc, for the count of conversions (masm.c) */
    int conv_ctx;               /* 0 in an instruction's own work, 1 in a write-back, 2 in a reload of the homes */
    int conv_prim_op;           /* the opcode of PRIM, whose primitive is counted too */
#endif
    /* tier 2 (M10): the representations of the registers, trusted for the
       shape of a value -- a register the section says holds a pointer
       holds a pointer to an object of the kind the instruction expects,
       and a tuple or a constructor has the fields it names -- so that the
       tag, kind and length tests the loop and tier 1 make are left out;
       NULL: every value tested */
    const uint8_t *reps;
    /* the registers with a real's home whose slot holds the home's word:
       brought up to date in the code of the instruction being emitted, in
       a straight line from where it was done, and not written since */
    uint64_t cur_reals;
    /* the registers whose slot holds their home's word since the landing of
       a call loaded them from there: no call and no sync writes them back,
       until they are defined again or control may have come another way
       (compile.c, emit_function). A slow path, made when the code is done,
       knows of none */
    uint64_t slots;
    void (*box_real)(void);   /* the helper that boxes a real into a slot (compile.c, jit_h_box_real) */
    void (*box_num)(void);    /* and the one that boxes an int or a word of 64 bits (jit_h_box_num) */
    /* --jit-dump: the marks of the code's roles (NULL: none kept), and
       the role of the code being made */
    MsMarks *marks;
    int role;
    int in_slow;          /* the slow paths are being made: all of their code is of MR_SLOW */
    /* the instructions of the run after the one being made, which the
       run's count, added where it begins, has counted already: a run ends
       only where control goes elsewhere (performance M6, D9 B: counting
       per extended block), so a sync in its middle -- where C may raise,
       or read the count -- gives the VM the count less these. In a run
       that leaves its count to where its branch leads (compile.c,
       leaves_count) it is below zero, modulo 2^32: what is made already and
       counted by nobody */
    uint32_t ahead;
} Masm;
/* whether the shape of R(s) is trusted for an object of kind (REP_PTR; a
   constructor with fields for K_CON from a datatype with nullary ones too) */
int ms_trusts(const Masm *m, int32_t s, int kind);
/* whether R(s) is an immediate by the section: an int, a word, a char or a nullary constructor */
int ms_immediate(const Masm *m, int32_t s);
/* T_INT or T_WORD where R(s) is one by the section and the VM keeps 64 bits of them (else 0): compared by its bits, not by its word */
int ms_number(const Masm *m, int32_t s);

/* An emitter that names a register the frame has not, or a field the
   object has not, is a mistake of the VM's own, not of the program's: the
   operations here say so and stop (abort), on every machine, where the
   code it would have made faults only where the stray read leaves what is
   mapped. */
void ms_init(Masm *m, uint32_t nlocals, uint32_t maxstack, int win, const void *leave);
void ms_free(Masm *m);

/* the register the i-th argument of a call into C goes in (0: the VM) */
int ms_arg(const Masm *m, int i);

/* values in the frame's registers */
void ms_copy(Masm *m, int32_t d, int32_t s);                       /* R(d) := R(s) */
void ms_set(Masm *m, int32_t d, int tag, int64_t payload);         /* R(d) := a value of tag and payload */
void ms_set_reg(Masm *m, int32_t d, int tag, int r);               /* R(d) := the value of tag whose payload is in r; r is left holding its word */
void ms_set_bits(Masm *m, int32_t d, int r);                       /* R(d) := the word in r */
void ms_load_bits(Masm *m, int r, int32_t s);                      /* r := the word of R(s) */
void ms_load_payload(Masm *m, int r, int32_t s);                   /* r := the payload of the immediate in R(s), signed */
void ms_load_value(Masm *m, int32_t d, int base, int32_t disp);    /* R(d) := the Value at [base + disp] */
void ms_store_value(Masm *m, int base, int32_t disp, int32_t s);   /* [base + disp] := R(s) */
void ms_check_tag(Masm *m, int32_t s, int tag, AsmLabel *unless);  /* to unless where R(s) has another tag */
void ms_load_obj(Masm *m, int r, int32_t s, int kind, AsmLabel *unless);   /* r := the object R(s) points to, of that kind */
void ms_load_obj_tested(Masm *m, int r, int32_t s, int kind, AsmLabel *unless);   /* the same, tested whatever the section says: a program's own error to report */
void ms_load_tag_of_con(Masm *m, int r, int32_t s, AsmLabel *unless);      /* r := the tag of the constructor value in R(s) */
void ms_jump_unless_tag(Masm *m, int32_t s, int32_t c, AsmLabel *target, AsmLabel *unless);   /* JUMPIFNOTTAG: to target unless R(s) has tag c (native-frames.md, M2) */
/* the ones the emitters of M5 to M7 wrote against the slots directly,
   through here from M9, so that a register's home may be elsewhere */
void ms_value_to(Masm *m, int base, int32_t disp, int32_t s);      /* [base + disp] := R(s), as a Value (16 bytes) */
void ms_value_from(Masm *m, int32_t d, int base, int32_t disp);    /* R(d) := the Value at [base + disp] */
void ms_load_real(Masm *m, int xmm, int32_t s, AsmLabel *unless);  /* xmm := the real in R(s), an immediate decoded or a box read; to unless where it is neither; R_S2 and R_S3 clobbered */
void ms_set_real(Masm *m, int32_t d, int xmm, AsmLabel *slow);     /* R(d) := the real in xmm as an immediate; to slow where it has none (the box is a helper's to make); R_S2 and R_S3 clobbered */
void ms_cmp_bits(Masm *m, int r, int32_t s);                       /* flags := r against the word of R(s) */
void ms_cmp_words(Masm *m, int32_t x, int32_t y);                  /* flags := the word of R(x) against that of R(y), from their homes where they have them; R_S0 clobbered */
int ms_imm_trusted(const Masm *m, int32_t s, int tag);             /* R(s)'s word is an immediate of tag by the section, untested (tier 2's homes) */
void ms_test_false(Masm *m, int32_t s);                            /* flags: ZF where the bool in R(s) is false */
void ms_bool_flags(Masm *m, int r);                                /* flags: ZF where the bool whose word is in r is false */
void ms_load_xmm(Masm *m, int xmm, int32_t s);                     /* xmm := R(s), the value whole */
void ms_xmm_to(Masm *m, int base, int32_t disp, int xmm);          /* [base + disp] := the value ms_load_xmm put in xmm */
void ms_unit_to(Masm *m, int base, int32_t disp);                  /* [base + disp] := unit */
void ms_next_value(Masm *m, int r);                                /* r := r + the size of a value */

/* Ints, words, chars and nullary constructors as their words (the tagged
   word: 2n+1), in R_S0 and R_S1: arithmetic and comparison are done on
   the words, and R_S2 is clobbered. To slow where an operand is no
   immediate (under RUNE_INT64 an int or a word past 63 bits is a box) or
   the result is none: the primitive's own C does those. */
enum MsArith { MS_ADD, MS_SUB, MS_MUL, MS_AND, MS_OR, MS_XOR };
void ms_one_imm(Masm *m, int32_t x, int tag, AsmLabel *slow);              /* R_S0 := the word of R(x), an immediate */
void ms_two_imm(Masm *m, int32_t x, int32_t y, int tag, AsmLabel *slow);   /* R_S0, R_S1 := the words of R(x), R(y), immediates both */
void ms_two_words(Masm *m, int32_t x, int32_t y, AsmLabel *heap);          /* R_S0, R_S1 := the words of R(x), R(y), whatever they hold; to heap where either is no immediate */
void ms_int_arith(Masm *m, int op, AsmLabel *slow);                /* R_S0 := R_S0 op R_S1 (MS_ADD, MS_SUB, MS_MUL), to slow on overflow */
/* R(d) := R(x) op R(y) for MS_ADD and MS_SUB of ints whose words the
   section vouches for in their homes (ms_imm_trusted), to slow on overflow:
   x and y read where they are and d written there, R_S0 the one scratch
   (M6); x and y unchanged on the way to slow. With slow NULL, modulo the
   int's bits and no test (int_add_wrap, int_sub_wrap). */
void ms_int_addsub_homes(Masm *m, int op, int32_t d, int32_t x, int32_t y, AsmLabel *slow);
void ms_int_neg(Masm *m, AsmLabel *slow);                          /* R_S0 := ~R_S0, to slow on overflow */
#ifndef RUNE_INT64
/* An int modulo its bits, 63 of them (the haskell2010 roadmap's D21 and
   D22): R_S0 := R_S0 op R_S1 for MS_ADD, MS_SUB, MS_MUL, MS_AND, MS_OR and
   MS_XOR, with no test; the negation, and the complement. (Where an int
   keeps 64 bits, RUNE_INT64, the primitives' C does them.) */
void ms_int_wrap_arith(Masm *m, int op);
void ms_int_wrap_neg(Masm *m);
void ms_int_not(Masm *m);
#endif
void ms_int_to_char(Masm *m, AsmLabel *slow);                      /* the int in R_S0 as a char: to slow where it is not 0 to 255 */
void ms_word_arith(Masm *m, int op, AsmLabel *slow);               /* R_S0 := R_S0 op R_S1 for words: modulo the word size, or to slow where the result is no immediate */
void ms_word_not(Masm *m, AsmLabel *slow);                         /* R_S0 := notb R_S0 */
void ms_word_to_int(Masm *m, int x, AsmLabel *slow);               /* the word in R_S0 as an int: x for toIntX; to slow where it is none */
void ms_int_to_word(Masm *m, AsmLabel *slow);                      /* the int in R_S0 as a word */
/* The 64 bits of a number, for Int64.int and Word64.word (T_INT64, T_WORD64):
   the operands in R_S0 and R_S1 as their 64 bits, the result from them into
   its register, a raw home or a slot's word or box (masm.c) */
void ms_one_num64(Masm *m, int32_t x, int tag, AsmLabel *slow);
void ms_two_num64(Masm *m, int32_t x, int32_t y, int tag, AsmLabel *slow);
void ms_int64_arith(Masm *m, int op, AsmLabel *slow);              /* MS_ADD, MS_SUB, MS_MUL; to slow on overflow of 64 bits */
void ms_int64_neg(Masm *m, AsmLabel *slow);
void ms_word64_arith(Masm *m, int op);                             /* modulo 2^64 */
void ms_word64_not(Masm *m);
void ms_set_num64(Masm *m, int32_t d, int tag, int r, AsmLabel *slow);
void ms_shift_count(Masm *m, int32_t y, AsmLabel *slow);           /* R_S1 := the count in R(y), a word's payload */
/* A division by a constant (functors-units M1): R_S0 := the quotient or
   remainder of the payload or the 64 bits in R_S0 by the plan's divisor
   (divplan.h, div_plan), with no division and no branch; R_S1 to R_S3
   clobbered */
void ms_div_const(Masm *m, const DivPlan *p);
#ifndef RUNE_INT64
void ms_num64_as_int(Masm *m, AsmLabel *slow);                     /* R_S0's 64 bits := an int's word; to slow past 63 bits */
void ms_word64_as_int(Masm *m, AsmLabel *slow);                    /* the same, unsigned: to slow above an int's largest */
void ms_word64_as_word(Masm *m);                                   /* R_S0's 64 bits := a word's word, the low 63 */
#endif
void ms_untag(Masm *m, int r, int tag);                            /* r := the payload of the immediate word in r: unsigned for T_WORD */
void ms_set_num(Masm *m, int32_t d, int tag, int r, AsmLabel *slow);       /* R(d) := the int, word or char of tag that the arithmetic left in r, in its form; to slow where a slot wants a word it has none for; R_S2 clobbered */
void ms_set_payload(Masm *m, int32_t d, int tag, int r, AsmLabel *slow);   /* the same for a payload in r (a quotient, a length) */
void ms_set_word(Masm *m, int32_t d, int r, AsmLabel *slow);       /* R(d) := the word whose payload, 64 bits, is in r; to slow where it is no immediate */
/* tier 2: the homes live at pc written back to their slots, with their
   tags; and loaded again from the slots */
void ms_writeback(Masm *m, uint32_t pc);
void ms_reload_homes(Masm *m, uint32_t pc);
void ms_writeback_call(Masm *m, uint32_t pc, uint32_t after, int32_t result);   /* at a call of an SML function, the homes the frame needs after it (at after; result: the register it returns into, or -1) */
void ms_reload_clobbered(Masm *m, uint32_t pc);   /* after a call into C that touched no slot: the homes live at pc that C does not keep */
void ms_reload_homes_but(Masm *m, uint32_t pc, int32_t d);   /* the homes live at pc loaded again, but d's (a call's result, M6), and remembered as in their slots (Masm.slots) */
/* a call's landing (M6): r14 the caller's again, from the callee's, whose
   registers began past the caller's and a header */
void ms_frame_back(Masm *m);
/* the room for a frame (M6): to slow unless the stack's clean part holds
   need values past this frame's base (VM.stack_room, its end's address
   less ROOM_SLACK values: native-frames.md, M4). And the same for a need
   in values in r, past above, R_S0 := the address it compared, which the
   slow path claims ROOM_SLACK values past (jit_h_grow); and r := the
   address ms_room compared, for its slow path. */
void ms_room(Masm *m, uint32_t need, AsmLabel *slow);
void ms_room_dynamic(Masm *m, int r, uint32_t above, AsmLabel *slow);
void ms_room_shared(Masm *m, int r, int above, AsmLabel *slow);   /* the room past the bytes in register above (-1: none): item 24 */
void ms_room_compared(Masm *m, int r, uint32_t need);
/* r := the frame's base, an index into the stack, plus k */
void ms_base_index(Masm *m, int r, uint32_t k);
void ms_store_counts(Masm *m);   /* the count and the allocation pointer to the VM, as ms_sync has them there (R_S0 clobbered) */
/* VM.fp and VM.func := the frame's, VM.sp := its base plus k (R_S0 clobbered) */
void ms_store_fp(Masm *m, uint32_t k);
/* r := the address k values past the frame's registers' start, past its
   slots too (the room a call wants) */
void ms_slot_end(Masm *m, int r, uint32_t k);
/* the instruction at pc begins: what the masm remembers of the last is forgotten */
void ms_begin(Masm *m, uint32_t pc);
/* R(s)'s word will be stored by this instruction: where s is a real in its
   home, its slot brought up to date now, at the instruction's start, where
   the helper that boxes may collect (nothing pushed, nothing kept in a
   scratch register) */
void ms_need_word(Masm *m, int32_t s);
void ms_move(Masm *m, int32_t d, int32_t s);                       /* the instruction MOVE: ms_need_word where it is wanted, then ms_copy */
void ms_emit_box(Masm *m, Slow *s);                                /* the slow path of a real, or of an int or a word of 64 bits, with no immediate (SLOW_BOXREAL, SLOW_BOXNUM) */
/* the home of register s where it holds the value's word, as a slot does:
   NULL for a slot and for a raw home (a real's, an int's or word's 64 bits) */
const Home *ms_word_home(const Masm *m, int32_t s);
/* the home of register s, or NULL where it is its slot */
static inline const Home *ms_home(const Masm *m, int32_t s) {
    return m->homes && (uint32_t)s < m->nlocals && m->homes[s].kind != HOME_SLOT ? &m->homes[s] : NULL;
}

/* the VM */
void ms_sync(Masm *m, uint32_t pc, int pushed);
void ms_reload(Masm *m);
/* the same of the frame's own registers alone, r14 and the allocation
   pointer, and no home: after a helper that has left the function's frame
   -- a raise, for the handler's code --, whose slots are not this
   function's homes. A path on which the code is left to the driver
   (ms_handback) wants not even these. */
void ms_reload_frame(Masm *m);
/* a helper the code calls into: any function, cast to this type */
typedef void (*MsHelper)(void);
/* where a helper's address is looked for first in a table of trampolines of mask + 1 entries */
static inline uint32_t ms_tramp_slot(uint64_t at, uint32_t mask) { return (uint32_t)(((at >> 4) * 0x9E3779B97F4A7C15u) >> 40) & mask; }
void ms_call(Masm *m, MsHelper helper);                            /* the VM as argument 0, the others set already */
/* a call into C that touches nothing of the VM, with nothing synced or
   reloaded (M7) -- but the homes (tier 2), which C and the arguments'
   registers clobber: the emitter writes them back (ms_writeback) before
   it sets the arguments, and this loads them again after */
void ms_call_lean(Masm *m, MsHelper helper);
void ms_call_pure(Masm *m, MsHelper f, uint32_t after, int32_t d);  /* f of the C library on reals in F_S0 (and F_S1), its result in F_S0: the homes live here or at after that C clobbers kept around it raw, d's not where the result alone goes there */
/* the homes live at the instruction's start or at after that a call into C
   would clobber -- d's not where it is live at after alone, the result goes
   there -- waiting in the VM's
   cells as they are around a call of a helper that touches nothing of the
   VM (ms_call_pure's, and the lean helpers' of M5): saved before its
   arguments are set, which may be homes, and loaded again after */
void ms_save_volatile(Masm *m, uint32_t after, int32_t d);
void ms_restore_volatile(Masm *m, uint32_t after, int32_t d);
void ms_count(Masm *m, uint32_t k);
void ms_handback(Masm *m, int code);                               /* the VM handed back with that answer */
/* the code left at the boundary after an instruction, for the interpreter
   to go on at pc (M11, OSR exit): the homes live there written back, the
   VM made exact, and the count less the `remaining` instructions of the
   run counted at its start that the interpreter will count itself; code,
   what the driver is told: RUN_INTERP or RUN_STAY */
void ms_exit(Masm *m, uint32_t pc, uint32_t remaining, int code);
void ms_handback_rax(Masm *m);                                     /* with the answer in rax */

/* the heap: rax := an object of n fields, or to slow where it would not
   fit or --gc-stress asks; the header written, the counts kept. With the
   allocation pointer in a register (Masm.alloc_reg; native-frames.md,
   M8) a bump of it and a compare with VM.alloc_limit, the bytes counted
   from its progress at the next sync, the object here; the slow path
   takes the bump back first (ms_alloc_undo). */
void ms_alloc(Masm *m, int kind, int contag, uint32_t n, AsmLabel *slow);
void ms_alloc_undo(Masm *m, int kind, uint32_t n);
/* the same for an object of fields whose number is in register len and
   whose size (sizeof(Obj) and a word a field) in register size, neither
   R_S0 nor R_S1 nor kept by it, its contag 0; to slow with the bump undone
   (D15 C tuned: a partial application of another's held values) */
void ms_alloc_dynamic(Masm *m, int kind, int len, int size, AsmLabel *slow);
/* What a partial application's cases in compiled code do to one (D15 C, emit.c
   apply_fast): field i of the new object in obj := machine register r;
   rd := the address of field i; r, a number of fields, := the size of an
   object of them; the new object's kind and its contag from r (r
   clobbered); the words from [src] up to [end] to [dst] up, tmp clobbered
   (a new object's fields, a frame's slots: no barrier) */
void ms_store_field_reg(Masm *m, int obj, uint32_t i, int r);
void ms_field_address(Masm *m, int rd, int obj, uint32_t i);
void ms_store_word_at(Masm *m, int at, uint32_t i, int r);   /* [at + i values] := r (item 24) */
void ms_object_size(Masm *m, int r);
void ms_set_kind_contag(Masm *m, int obj, int kind, int r);
void ms_copy_words(Masm *m, int src, int dst, int end, int tmp);
void ms_store_field(Masm *m, int obj, uint32_t i, int32_t s);       /* field i of the object in obj := R(s) */
void ms_log_reg(Masm *m, int obj, int at, uint32_t i, int r, int r2, AsmLabel *slow);   /* native code's log of field i of what is at `at` in the object in obj, which a store is about to overwrite; r and r2 clobbered (r2 may be at) */
void ms_need_unmarked(Masm *m, AsmLabel *slow);                     /* to slow while the low-pause collector's cycle marks (the barrier's flag; before a store), or where the worker's log has no room */
void ms_set_dead_field(Masm *m, int obj, uint32_t i, int32_t s);    /* ms_set_field where what the field held was no pointer: nothing to log */
void ms_set_field(Masm *m, int obj, uint32_t i, int32_t s);         /* a store into an object that exists, through the barrier: field i of the object in obj := R(s); obj is not kept; R_S2, R_S3 and R_S6 clobbered */
void ms_set_element(Masm *m, int obj, int index, int32_t s);        /* the same for element index (a register, its payload) of the array in obj := R(s); neither is kept; R_S2, R_S3 and R_S6 clobbered */
/* the native back end's (M13 of the ir-and-optimization roadmap): the
   value in register r, which the barrier tests there, imm where it is an
   immediate whatever it holds (no barrier); index left holding the
   element's address; R_S2, R_S3 and R_S6 clobbered */
void ms_set_field_reg(Masm *m, int obj, uint32_t i, int r, int imm);
/* the register that has R(s)'s word, for that: its home, or r, which it is loaded into; and into *imm, whether it is an immediate whatever it is */
int ms_word_in(Masm *m, int32_t s, int r, int *imm);
void ms_set_element_reg(Masm *m, int obj, int index, int r, int imm);
/* A field that fibers share (value.h, obj_exchange_field and the others;
   the concurrent-runtime roadmap's D46 to D49): field 0 at `at`, the
   object's own register or its element's address (ms_element_address), of
   the object in obj, in one step each, through the barrier, which here
   comes before the store, so that the last instruction is the operation
   and its flags stand. A slow path is taken before them (ms_need_unmarked),
   never after. ms_exchange_field: R_S2 := the word held, the field := R(s).
   ms_swap_field: the field := R(s) where it holds R(t)'s word, CC_E whether
   it did; at is not R_S0, which is clobbered. Both clobber R_S2, R_S3 and
   R_S6. ms_add_field: the field, a ref's int, := its sum with the int whose
   word is in n, o := what it was; to slow, nothing stored, where it holds
   no immediate or the sum has none; t clobbered, o R_S0. The _reg forms
   are the native back end's, the value stored in r and imm as above, the
   word compared in R_S0. A load that is one of these operations is
   ms_load_field's: one of a whole word (asm.h, as_xchg_mr). */
void ms_exchange_field(Masm *m, int obj, int at, int32_t s);
void ms_swap_field(Masm *m, int obj, int at, int32_t t, int32_t s);
void ms_exchange_field_reg(Masm *m, int obj, int at, int r, int imm);
void ms_swap_field_reg(Masm *m, int obj, int at, int r, int imm);
void ms_add_field(Masm *m, int obj, int n, int o, int t, AsmLabel *slow);
void ms_element_address(Masm *m, int rd, int obj, int index);       /* rd := where element index (a payload) of the array in obj is field 0 */
void ms_encode_real(Masm *m, int xmm, AsmLabel *fail);              /* R_S2 := the word of the real in xmm; to fail where it is neither an immediate nor zero (a box to make); R_S3 clobbered */
void ms_decode_real(Masm *m, int xmm, AsmLabel *unless);            /* xmm := the real of the word in R_S2 (unless NULL: trusted); R_S2 and R_S3 clobbered */
void ms_tag_of_con_reg(Masm *m, int r);                             /* r := the tag of the constructor value in r */
void ms_load_field(Masm *m, int32_t d, int obj, uint32_t i);        /* R(d) := field i of the object in obj (a program's object: its length tested by the caller) */
void ms_load_len(Masm *m, int r, int obj);                          /* r := the length of the object in obj (fields, or bytes of a string) */
void ms_load_length(Masm *m, int r, int obj, AsmLabel *escape);     /* the same of an array, a vector or a string that may be long (value.h, LEN_ESCAPE): to escape where the header does not say its length */
void ms_check_len(Masm *m, int obj, uint32_t n, AsmLabel *unless);  /* to unless where the object in obj has not exactly n fields */
void ms_load_contag(Masm *m, int r, int obj);                       /* r := the constructor tag of the object in obj */
void ms_need_len(Masm *m, int obj, uint32_t n, AsmLabel *unless);   /* to unless where the object in obj has not more than n fields (an index n is out) */
void ms_store_field_imm(Masm *m, int obj, uint32_t i, int tag, int32_t payload);   /* field i of the object in obj := the immediate value */
void ms_load_field_payload(Masm *m, int r, int obj, uint32_t i);    /* r := the payload of field i of the object in obj */
void ms_load_field_bits(Masm *m, int r, int obj, uint32_t i);       /* r := the word of field i of the object in obj */
void ms_element(Masm *m, int obj, int index);                       /* obj := the address of element index of the object in obj (a vector or an array), index clobbered */
void ms_string_byte(Masm *m, int r, int obj, int index);            /* r := byte index of the string in obj; obj clobbered */
void ms_load_element(Masm *m, int r, int obj, int index);           /* r := element index (a payload) of the vector or array in obj */
void ms_check_index(Masm *m, int obj, int index, int t, AsmLabel *unless);  /* to unless where the payload index is not below the object's length; t clobbered */
/* `=` and the order of strings in line (docs/plans/performance.md, M5;
   D7 A), as values_equal and str_cmp have them (runtime/runtime.c,
   runtime/prims.c): */
/* `=` of two words in a and b of which one at least is a pointer (the
   and of their low bits clear): to yes or no where it is decided without
   walking them -- an immediate against a pointer, a pointer against
   itself, two objects of different kinds, two refs or arrays (identity),
   two boxes of numbers (their bits), two strings (their bytes, any length,
   word by word) -- and to walk where only values_equal can say (a tuple,
   a constructor, an exception, a real's box against itself: a NaN). a
   and b are kept on the way to walk, not to yes or no; R_S2, R_S3 and
   R_S6 are clobbered, and on a string's way R_S1 */
void ms_equal_heap(Masm *m, int a, int b, AsmLabel *yes, AsmLabel *no, AsmLabel *walk);
/* `=` of the strings at a and b (R_S0 and R_S1, clobbered): to yes or no;
   their lengths, then their bytes a word at a time, any length; R_S2,
   R_S3 and R_S6 are clobbered too (what ms_equal_heap does with two
   strings, and string_eq's emitter, M5) */
void ms_string_equal(Masm *m, int a, int b, AsmLabel *yes, AsmLabel *no, AsmLabel *escape);   /* escape: lengths of 2^31 or more, the escape's among them (value.h, LEN_ESCAPE) */
/* the order of the strings at R_S0 and R_S2, as the flags of an unsigned
   compare -- below LESS, equal EQUAL, above GREATER -- where the shorter
   is at most 8 bytes: its bytes against as many of the other's, a word of
   each with its bytes in the other order (big-endian, so that the compare
   of words is that of bytes) and the rest shifted out, then the lengths.
   To longer, R_S0 and R_S2 kept, where both are longer. R_S1, R_S3 and
   R_S6 are clobbered. */
void ms_string_order_short(Masm *m, AsmLabel *longer);
/* r := the kind of the object in obj (its header's first byte) */
void ms_load_kind(Masm *m, int r, int obj);
/* suspensions (value.h, K_THUNK and K_IND) */
void ms_jump_if_immediate(Masm *m, int r, AsmLabel *to);            /* to `to` where the word in r is an immediate, no object */
void ms_set_kind(Masm *m, int obj, int kind, int r);                 /* the object in obj of that kind, the bits beside the kind kept (obj_become_thunk, obj_become_ind); r clobbered */
void ms_blackhole(Masm *m, int obj);                                 /* the suspension in obj under evaluation (obj_blackhole) */
void ms_load_state(Masm *m, int r, int obj);                        /* r := the state of the suspension in obj (thunk_state) */
void ms_unless_unentered(Masm *m, int obj, AsmLabel *to);            /* to `to` where the object in obj is anything but an unevaluated suspension that is no selector (obj_is_unentered) */
void ms_if_free_selector(Masm *m, int obj, int r, AsmLabel *to);     /* to `to` where it is an unevaluated selector that no fiber holds (obj_is_free_selector); r clobbered */
void ms_need_plain_thunks(Masm *m, AsmLabel *slow);                  /* to slow where BLACKHOLE or UPDATE is more than its store (vm.h, View.thunks) */
void ms_own_thunk(Masm *m, int obj, int r, int r2);                  /* the suspension in obj under evaluation by the running fiber (thunk_owned); r and r2 clobbered */
void ms_if_waited(Masm *m, int obj, int r, AsmLabel *to);            /* to `to` where fibers wait for the suspension in obj (THUNK_WAITS), or its first field is a value's that looks so; r clobbered */
/* Of several workers (runtime/fiber.c, Suspensions among several workers; value.h).
   The claim: the suspension in obj, found free, held; else to `unclaimed`, with
   the contag that it has in R_S0. r is clobbered. */
void ms_claim(Masm *m, int obj, int r, AsmLabel *unclaimed);
/* a selector's, whose contag the claim left in R_S0: to `claimed`, or on where it is another's, or was no selector */
void ms_claim_selector(Masm *m, int obj, int r, AsmLabel *claimed);
/* to slow where the suspension in obj is not of the nursery, or BLACKHOLE and UPDATE are more than what is in line (View.young_thunks); r clobbered */
void ms_need_young_thunk(Masm *m, int obj, int r, AsmLabel *slow);
/* the second question alone, for a suspension that is not of the nursery: to slow where they are more than that */
void ms_need_owned_thunks(Masm *m, AsmLabel *slow);
/* what the suspension in obj captured, which is not of the nursery and is about to go under evaluation, in the worker's log; to slow,
   with nothing logged, where that has not the room. R_S1, R_S2, R_S3 and R_S6 are clobbered. */
void ms_log_captures(Masm *m, int obj, AsmLabel *slow);
/* it goes under evaluation by the running fiber: the name first, then the state, held no more; r clobbered */
void ms_own_claimed(Masm *m, int obj, int r);
/* it is no more under evaluation, and nobody waits; else to `waited`, for obj_settles to say so again */
void ms_settles(Masm *m, int obj, AsmLabel *waited);
void ms_set_selector(Masm *m, int obj, int r);                       /* the unevaluated suspension in obj a selector: its contag := the byte in r, THUNK_SELECTOR + i (thunk_selector) */

/* arrays of values outside the heap's objects: the constants, the globals,
   a frame's registers at an address */
void ms_load_nth(Masm *m, int32_t d, int base, uint32_t i);         /* R(d) := the i-th value at base */
int ms_real_home(const Masm *m, int32_t d);                         /* R(d)'s home holds a real's double */
int ms_num_home(const Masm *m, int32_t d);                          /* R(d)'s home holds the 64 bits of an int or a word (ms_set gives them) */
void ms_set_real_known(Masm *m, int32_t d, uint64_t bits);          /* R(d) := the double of these bits (ms_real_home) */
void ms_store_nth(Masm *m, int base, uint32_t i, int32_t s);        /* the i-th value at base := R(s) */
void ms_slot_addr(Masm *m, int r, int32_t s);                       /* r := the address of R(s) */
void ms_fill_units(Masm *m, int base, uint32_t from, uint32_t to);  /* the values from..to-1 at base := unit */
void ms_field_from_nth(Masm *m, int obj, uint32_t i, int base, uint32_t k);   /* field i of the object in obj := the k-th value at base */
void ms_field_from_field(Masm *m, int obj, uint32_t i, int src, uint32_t k);  /* field i of the fresh object in obj := field k of the object in src (a fill: no barrier) */
void ms_nth_from_nth(Masm *m, int base, uint32_t i, uint32_t k);    /* the i-th value at base := the k-th, its bits: a tail call's callee's registers, as many as it has, from their copies above the frame (no home of this function's touched) */
void ms_scale_index(Masm *m, int r);                               /* r := r * the size of a value: a count of values or registers as bytes */

/* --jit-dump: the role of the code from here on, and the one it had (a
   mark where it changes, where marks are kept); and a mark where the
   instruction at pc begins */
int ms_role(Masm *m, int role);
void ms_mark_pc(Masm *m, uint32_t pc);

/* slow paths */
Slow *ms_slow(Masm *m, int kind, uint32_t pc);
void ms_emit_slow_paths(Masm *m, void (*emit)(Masm *m, Slow *s));

/* the stubs, into their own buffers: enter(VM *vm, const void *at) and
   leave, which returns what rax says */
void ms_emit_enter(Asm *a, int win);
void ms_emit_leave(Asm *a, int win);
void ms_emit_fatal(Asm *a, int win, MsHelper helper);              /* the stub of the fatal errors: helper(vm, rax, rcx), which never returns (compile.c, jit_fatal) */
/* the return trampoline (VMShared.ret_tramp, performance M6): where compiled
   code's RET goes for a caller that is not compiled code -- the return
   word VMShared.ret_word of a frame's header (native-frames.md, M4) -- the value
   in R_S0 and r14 the frame that returns: the count and the frame to the
   VM, helper(vm, value), and the VM handed back with its answer through
   the leave stub at leave. Its address is odd (as_ret_align). */
void ms_emit_ret_tramp(Asm *a, int win, MsHelper helper, AsmLabel *leave);
/* where compiled code's call goes to a function with no code (the table of
   calls, M6), r14 the callee's frame, its header and registers made, and
   R_S6 its function's word (2f + 1, as a closure holds it): the count,
   the frame and the function to the VM,
   helper(vm), and the VM handed back with its answer */
void ms_emit_call_interp(Asm *a, int win, MsHelper helper, AsmLabel *leave, int callret);   /* callret: --jit-returns=call, the return address stored first (M7) */
/* the stack's return barrier (native-frames.md, M5): where a RET of the
   frame at the watermark goes, the value in R_S0 and r14 the frame:
   helper(vm, its registers), which lowers the watermark and gives back
   where the frame's own return word goes, and on there with the value.
   Its address is odd (as_ret_align): it is a return word. */
void ms_emit_barrier(Asm *a, int win, MsHelper helper);
/* The select stub (D17's C; compile.c, SLOW_SELECT): called (as_call_to)
   with a selector in R_S0 -- a suspension, its contag THUNK_SELECTOR or
   more -- whose program does not rerun; back (as_ret) with R_S0 what
   vm_selected gives of it: the field of its tuple where the tuple is
   evaluated, by gc_select's step in code; the selector itself where the
   tuple is not, at once; and through a chain of selectors, helper's
   (jit_h_selected) answer, every home C clobbers kept around the call.
   The scratch registers and the flags clobbered, no home: one copy for
   every FORCE, whose own code is a call. */
void ms_emit_select(Asm *a, int win, MsHelper helper);

#endif

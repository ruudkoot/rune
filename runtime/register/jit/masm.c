/* The macro-assembler of runtime/register's JIT (masm.h). */
#include "masm.h"
#include "gc/gc.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void store_top_live(Masm *m, uint32_t pc);
#define SLOT(k) slot(m, k)

/* The layout as the code here writes it (runtime/value.h has it in C; this
   branch's is the tagged word of docs/plans/heap-layout.md, M5): a Value
   of 8 bytes, whose low bit says an immediate (2n+1: an int, a word, a
   char, a nullary constructor's tag, unit as 1; or a real in its
   encoding) from a pointer, and an object's header of kind, contag and
   len before its fields. A change of layout is a change to value.h and to
   the operations here, and these say so at compile time. */
#define VALUE_SIZE ((int32_t)sizeof(Value))
#define VALUE_SHIFT 3
#define FIELD_OFF(i) ((int32_t)(sizeof(Obj) + sizeof(Value) * (i)))
#define IMM(n) ((int64_t)(((uint64_t)(int64_t)(n) << 1) | 1u))   /* the word of the immediate n */
_Static_assert(sizeof(Value) == 8, "masm.c writes 8-byte values");
_Static_assert((1 << VALUE_SHIFT) == sizeof(Value), "masm.c scales an index by 8");
_Static_assert(offsetof(Chunk, dirty_at) == 0, "the barrier reads a chunk's dirty_at as its first word");
_Static_assert(sizeof(((Chunk *)0)->dirty_at) == 8 && sizeof(((Chunk *)0)->cards_at) == 8 && sizeof(((Chunk *)0)->dirty_any) == 1,
               "the barrier reads a chunk's table offsets as 64 bits and stores a byte into its summary");
/* raw homes for ints and words: only where they are 64 bits, and asked for */
#if defined(RUNE_INT64) && defined(RUNE_RAW_HOMES)
#define RUNE_RAW_NUMS 1
#endif

/* the header as compiled code reads it, in every VM but the census VM,
   whose header carries an id word (runtime/value.h, RUNE_CENSUS) and which
   runs no compiled code (runtime/main.c forces --jit=off; docs/census.md) */
#ifndef RUNE_CENSUS
_Static_assert(offsetof(Obj, kind) == 0 && offsetof(Obj, contag) == 2 && offsetof(Obj, len) == 4 && sizeof(Obj) == 8, "masm.c reads the header as kind, contag, len, then the fields");
#endif

/* A measuring build (docs/plans/performance-64bit.md, experiments 1 and
   5): every conversion between a raw number and its word that compiled
   code makes is counted as it runs, by the instruction that makes it and
   by whether it is that instruction's own work, a write-back at a
   safepoint or a reload of the homes; runevm --jit-stats prints the
   table. */
#ifdef RUNE_JIT_CONV
uint64_t jit_conv[3][256][13];
enum { CONV_REAL_DEC, CONV_REAL_ENC, CONV_REAL_BOX, CONV_NUM_DEC, CONV_NUM_ENC, CONV_NUM_BOX,
       /* a field read into a register that is not a raw home, by what the
          section says the register holds: a real, any value, something
          else, or nothing said (tier 1) */
       CONV_LOAD_REAL_SLOT, CONV_LOAD_ANY, CONV_LOAD_OTHER, CONV_LOAD_T1,
       /* a field written from a register of reals: one with a home, one without */
       CONV_STORE_REAL_HOME, CONV_STORE_REAL_SLOT,
       /* a field written from a register of 64-bit ints or words */
       CONV_STORE_NUM };
static int conv_rep(const Masm *m, int32_t r) { return m->reps && (uint32_t)r < m->nlocals ? m->reps[r] : -1; }
uint64_t jit_conv_prim[PRIM__COUNT][2];   /* a primitive's own decodes and encodes of reals */
static void conv_at(Masm *m, int what, uint32_t pc) {
    int op = m->conv_code ? m->conv_code[pc] : 0;
    as_count(&m->a, &jit_conv[m->conv_ctx][op][what]);
    if (op == m->conv_prim_op && m->conv_ctx == 0 && what <= CONV_REAL_ENC) {
        int32_t prim = read_i32(m->conv_code + pc + 1);
        if (prim >= 0 && prim < PRIM__COUNT) as_count(&m->a, &jit_conv_prim[prim][what]);
    }
}
#define CONV(m, what) conv_at((m), (what), (m)->cur_pc)
#else
#define CONV(m, what) ((void)0)
#endif

/* The object at r is of the kind, else to unless: the header's first byte
   compared whole, as obj_kind reads it (value.h). */
static void kind_is(Masm *m, int r, int kind, AsmLabel *unless) {
    as_cmp8_mi(&m->a, r, (int32_t)offsetof(Obj, kind), kind);
    as_jcc(&m->a, CC_NE, unless);
}

/* an emitter's mistake (masm.h) */
static void bug(const char *what, long long k, long long of) {
    fprintf(stderr, "runevm: jit: internal error: %s: %lld of %lld\n", what, k, of);
    abort();
}
/* where register k of the frame is, from r14 */
static int32_t slot(const Masm *m, int32_t k) {
    if (k < 0 || (uint32_t)k >= m->nslots) bug("a register the frame does not have", k, m->nslots);
    return VALUE_SIZE * k;
}

/* every field nothing, but those given: the record of a caller that sets
   no more (tests/register/masm_test.c) makes code that knows nothing of
   the region (placed 0, no trampolines), homes or representations */
void ms_init(Masm *m, uint32_t nlocals, uint32_t maxstack, int win, const void *leave) {
    memset(m, 0, sizeof *m);
    as_init(&m->a);
    m->win = win;
    m->nlocals = nlocals;
    m->nslots = nlocals + maxstack;
    m->nfields = UINT32_MAX;
    m->leave = leave;
}
void ms_free(Masm *m) {
    for (int i = 0; i < m->nslow; i++) { as_label_free(&m->slow[i]->here); as_label_free(&m->slow[i]->back); free(m->slow[i]); }
    free(m->slow);
    as_free(&m->a);
}

int ms_arg(const Masm *m, int i) { return as_arg(m->win, i); }

/* ---- the roles of the code, for --jit-dump (masm.h) ---- */
const char *const ms_role_names[MR__COUNT] = { "body", "count", "poll", "writeback", "args", "room", "frameroom", "frame", "jump",
    "fill", "land", "ret", "slow", "sync", "closure", "ptrload", "tag", "alloc" };
static void mark(Masm *m, int32_t role, uint32_t pc) {
    MsMarks *mk = m->marks;
    if (mk->n == mk->cap) {
        size_t cap = mk->cap ? 2 * mk->cap : 1024;
        MsMark *at = realloc(mk->at, cap * sizeof *at);
        if (!at) { m->a.failed = 1; return; }
        mk->at = at;
        mk->cap = cap;
    }
    mk->at[mk->n].off = (uint32_t)m->a.n;
    mk->at[mk->n].role = role;
    mk->at[mk->n].pc = pc;
    mk->n++;
}
int ms_role(Masm *m, int role) {
    int old = m->role;
    if (m->in_slow) return old;   /* a slow path's sync, reload and all are the slow path's */
    if (m->marks && role != old) mark(m, role, m->cur_pc);
    m->role = role;
    return old;
}
void ms_mark_pc(Masm *m, uint32_t pc) { if (m->marks) mark(m, -1, pc); }

/* ---- values ---- */

static int is_xmm(const Home *h) { return h && h->kind == HOME_XMM; }
/* A home that holds its value raw, not as its word: a real's double, and
   the 64 bits of an Int64.int or a Word64.word -- a number past 63 has no
   word but a box's address, and arithmetic on the bits themselves needs no
   test for one. A raw home's slot may be behind (cur_reals says which are
   not). With RUNE_RAW_HOMES where the VM keeps ints and words of 64 bits
   (RUNE_INT64), an int's and a word's homes are raw too: a switch, because
   it cuts both ways there (docs/plans/heap-layout.md, M4): code whose
   words pass 63 bits runs in a quarter of the instructions, and code whose
   ints are small pays a decoding and an encoding wherever a value crosses
   a slot, which a call does. */
static int word_tag(int tag) { return tag == T_WORD || tag == T_WORD64; }
static int is_raw_gpr(const Home *h) {
    if (!h || h->kind != HOME_GPR) return 0;
    if (h->tag == T_INT64 || h->tag == T_WORD64) return 1;
#ifdef RUNE_RAW_NUMS
    return h->tag == T_INT || h->tag == T_WORD;
#else
    return 0;
#endif
}
static int is_raw(const Home *h) { return is_xmm(h) || is_raw_gpr(h); }
/* a home of any word (M7): a pointer's, a constructor's, or one the section
   says nothing of -- the word as the slot has it */
static int is_any_word(const Home *h) { return h && h->kind == HOME_GPR && h->tag == T_PTR; }
const Home *ms_word_home(const Masm *m, int32_t s) {
    const Home *h = ms_home(m, s);
    return h && !is_raw(h) ? h : NULL;
}
static int real_current(const Masm *m, int32_t s) { return s >= 0 && s < 64 && ((m->cur_reals >> s) & 1); }
static void real_behind(Masm *m, int32_t s) { if (s >= 0 && s < 64) m->cur_reals &= ~((uint64_t)1 << s); }
static void real_made(Masm *m, int32_t s) { if (s >= 0 && s < 64) m->cur_reals |= (uint64_t)1 << s; }
/* the word of a real in its home is wanted where its slot is behind: an
   emitter that did not say ms_need_word at the instruction's start */
static void want_current(const Masm *m, int32_t s) {
    if (!real_current(m, s)) bug("the word of a real whose slot is behind (ms_need_word)", s, (long long)m->cur_pc);
}

/* R_S2 := the word of the real in xmm where it has an immediate (value.h,
   real_encode: 2^61 added and the sum rotated left by two, an immediate
   where the low bit is then set); +0.0, which becomes 2^63, has the VM's
   box; else to fail. R_S3 clobbered. */
static void encode_real(Masm *m, int xmm, AsmLabel *fail) {
    CONV(m, CONV_REAL_ENC);
#ifdef RUNE_REAL_BOXED
    (void)xmm;
    as_jmp(&m->a, fail);
#else
    AsmLabel ok; as_label_init(&ok);
    as_fmov_rf(&m->a, R_S2, xmm);
    as_mov_ri(&m->a, R_S3, (int64_t)REAL_ROT_OFF);
    as_add_rr(&m->a, R_S2, R_S3);
    as_ror_ri(&m->a, R_S2, 62);
    as_test_ri(&m->a, R_S2, 1);
    as_jcc(&m->a, CC_NE, &ok);
    as_shl_ri(&m->a, R_S3, 2);
    as_cmp_rr(&m->a, R_S2, R_S3);
    as_jcc(&m->a, CC_NE, fail);
    as_ld64(&m->a, R_S2, VMR, OFF(shared));
    as_ld64(&m->a, R_S2, R_S2, SHARED_OFF(real_boxes) + 8 * REAL_BOX_ZERO);
    as_bind(&m->a, &ok);
    as_label_free(&ok);
#endif
}
/* xmm := the real of the word in R_S2: an immediate, decoded (the word
   rotated back and 2^61 taken off), or a box, read. To unless where it is
   neither; with unless NULL the word is trusted to be a real's (tier 2, a
   register the section says is one). R_S3 clobbered. */
static void decode_real(Masm *m, int xmm, AsmLabel *unless) {
    CONV(m, CONV_REAL_DEC);
    AsmLabel box, done; as_label_init(&box); as_label_init(&done);
    as_test_ri(&m->a, R_S2, 1);
    as_jcc(&m->a, CC_E, &box);
#ifdef RUNE_REAL_BOXED
    /* every real is a box; a register trusted to be a real that is an
       immediate is one not yet defined, unit: zero */
    if (unless) as_jmp(&m->a, unless);
    else { as_fzero(&m->a, xmm); as_jmp(&m->a, &done); }
#else
    as_ror_ri(&m->a, R_S2, 2);
    as_mov_ri(&m->a, R_S3, (int64_t)REAL_ROT_OFF);
    as_sub_rr(&m->a, R_S2, R_S3);
    as_fmov_fr(&m->a, xmm, R_S2);
    as_jmp(&m->a, &done);
#endif
    as_bind(&m->a, &box);
    if (unless) {
        as_test_rr(&m->a, R_S2, R_S2);
        as_jcc(&m->a, CC_E, unless);
        kind_is(m, R_S2, K_REAL, unless);
    }
    as_fld(&m->a, xmm, R_S2, (int32_t)sizeof(Obj));
    as_bind(&m->a, &done);
    as_label_free(&box); as_label_free(&done);
}

/* A real's home to its slot: encoded, or boxed by the slow path, which
   may collect (pushed: what is above the frame's registers on the stack,
   for the collector; live: the pc whose live homes the slow path saves).
   Nothing where the slot is up to date. */
static void real_to_slot(Masm *m, int32_t s, const Home *h, int pushed, uint32_t live) {
    if (real_current(m, s)) return;
    Slow *sl = ms_slow(m, SLOW_BOXREAL, m->cur_pc);
    if (!sl) return;
    sl->a = s; sl->b = h->reg; sl->c = pushed; sl->n = live;
    int which = m->nslow - 1;
    encode_real(m, h->reg, &m->slow[which]->here);
    as_st64(&m->a, BASER, SLOT(s), R_S2);
    as_bind(&m->a, &m->slow[which]->back);
    real_made(m, s);
}
/* R_S2 := the word of the 64-bit int or word in r, which is left as it
   was; to fail where it has no immediate (it is past 63 bits) */
static void encode_num(Masm *m, int r, int tag, AsmLabel *fail) {
    CONV(m, CONV_NUM_ENC);
    if (word_tag(tag)) {
        as_test_rr(&m->a, r, r);
        as_jcc(&m->a, CC_S, fail);
        as_lea(&m->a, R_S2, r, r, 1, 1);
    } else {
        as_mov_rr(&m->a, R_S2, r);
        as_add_rr(&m->a, R_S2, R_S2);
        as_jcc(&m->a, CC_O, fail);
        as_lea(&m->a, R_S2, R_S2, -1, 1, 1);
    }
}
/* reg := the 64 bits of the int or word whose word is in R_S2: an
   immediate's payload, or its box's bits. To unless where it is neither;
   with unless NULL the word is trusted (tier 2, a register the section
   says holds an int or a word; unit, a register not yet defined, is 0). */
static void decode_num(Masm *m, int reg, int tag, AsmLabel *unless) {
    CONV(m, CONV_NUM_DEC);
    AsmLabel box, done; as_label_init(&box); as_label_init(&done);
    as_test_ri(&m->a, R_S2, 1);
    as_jcc(&m->a, CC_E, &box);
    if (reg != R_S2) as_mov_rr(&m->a, reg, R_S2);
    if (word_tag(tag)) as_shr_ri(&m->a, reg, 1); else as_sar_ri(&m->a, reg, 1);
    as_jmp(&m->a, &done);
    as_bind(&m->a, &box);
    if (unless) {
        as_test_rr(&m->a, R_S2, R_S2);
        as_jcc(&m->a, CC_E, unless);
        kind_is(m, R_S2, K_BOX, unless);
    }
    as_ld64(&m->a, reg, R_S2, (int32_t)sizeof(Obj));
    as_bind(&m->a, &done);
    as_label_free(&box); as_label_free(&done);
}
/* A raw int's or word's home to its slot: its word, or boxed by the slow
   path where it has none, as a real's (real_to_slot). */
static void num_to_slot(Masm *m, int32_t s, const Home *h, int pushed, uint32_t live) {
    if (real_current(m, s)) return;
    Slow *sl = ms_slow(m, SLOW_BOXNUM, m->cur_pc);
    if (!sl) return;
    sl->a = s; sl->b = h->reg; sl->c = pushed; sl->n = live;
    int which = m->nslow - 1;
    encode_num(m, h->reg, h->tag, &m->slow[which]->here);
    as_st64(&m->a, BASER, SLOT(s), R_S2);
    as_bind(&m->a, &m->slow[which]->back);
    real_made(m, s);
}
/* A home holds its value's word, as the slot does: written back and loaded
   by a plain move -- but a raw one (is_raw), whose slot is brought up to
   date where a word is wanted and read back by decoding it. */
static void home_to_slot(Masm *m, int32_t s, const Home *h) {
    if (is_raw(h)) { want_current(m, s); return; }
    as_st64(&m->a, BASER, SLOT(s), h->reg);
}
static void slot_to_home(Masm *m, int32_t s, const Home *h) {
    if (is_xmm(h)) {
        as_ld64(&m->a, R_S2, BASER, SLOT(s));
        decode_real(m, h->reg, NULL);
        real_made(m, s);   /* the slot is the home's word */
        return;
    }
    if (is_raw_gpr(h)) {
        as_ld64(&m->a, R_S2, BASER, SLOT(s));
        decode_num(m, h->reg, h->tag, NULL);
        real_made(m, s);
        return;
    }
    as_ld64(&m->a, h->reg, BASER, SLOT(s));
}
void ms_begin(Masm *m, uint32_t pc) { m->cur_pc = pc; m->cur_reals = m->in_slow ? 0 : m->slots; m->cur_def = 0; }
void ms_need_word(Masm *m, int32_t s) {
    const Home *h = ms_home(m, s);
    if (is_xmm(h)) real_to_slot(m, s, h, 0, m->cur_pc);
    else if (is_raw_gpr(h)) num_to_slot(m, s, h, 0, m->cur_pc);
}

void ms_copy(Masm *m, int32_t d, int32_t s) {
    const Home *hd = ms_home(m, d), *hs = ms_home(m, s);
    if (d == s) return;
    if (is_xmm(hd)) {
        if (is_xmm(hs)) as_fmov(&m->a, hd->reg, hs->reg);
        else if (is_any_word(hs)) { as_mov_rr(&m->a, R_S2, hs->reg); decode_real(m, hd->reg, NULL); }   /* a real's word (M7) */
        else if (hs) bug("a real's home given what is in a general register", d, s);
        else { as_ld64(&m->a, R_S2, BASER, SLOT(s)); decode_real(m, hd->reg, NULL); }
        real_behind(m, d);
        return;
    }
    if (is_xmm(hs)) {
        want_current(m, s);   /* its slot has its word: the real's box where it has no immediate (M7) */
        if (is_any_word(hd)) { as_ld64(&m->a, hd->reg, BASER, SLOT(s)); return; }
        if (hd) bug("a general register given a real's home", d, s);
        as_fld(&m->a, F_S0, BASER, SLOT(s));
        as_fst(&m->a, BASER, SLOT(d), F_S0);
        return;
    }
    if (is_raw_gpr(hd)) {   /* a number's 64 bits */
        if (is_raw_gpr(hs)) as_mov_rr(&m->a, hd->reg, hs->reg);
        else if (is_any_word(hs)) { as_mov_rr(&m->a, R_S2, hs->reg); decode_num(m, hd->reg, hd->tag, NULL); }   /* a number's word (M7) */
        else if (hs) { as_mov_rr(&m->a, hd->reg, hs->reg); as_sar_ri(&m->a, hd->reg, 1); }   /* a char's or a tag's word */
        else { as_ld64(&m->a, R_S2, BASER, SLOT(s)); decode_num(m, hd->reg, hd->tag, NULL); }
        real_behind(m, d);
        return;
    }
    if (is_raw_gpr(hs)) {
        want_current(m, s);   /* its slot has its word, or its box (M7) */
        if (is_any_word(hd)) { as_ld64(&m->a, hd->reg, BASER, SLOT(s)); return; }
        if (hd) bug("a home of words given an int's 64 bits", d, s);
        as_fld(&m->a, F_S0, BASER, SLOT(s));
        as_fst(&m->a, BASER, SLOT(d), F_S0);
        return;
    }
    if (hd && hs) as_mov_rr(&m->a, hd->reg, hs->reg);
    else if (hd) slot_to_home(m, s, hd);
    else if (hs) home_to_slot(m, d, hs);
    else {
        as_fld(&m->a, F_S0, BASER, SLOT(s));   /* eight bytes through xmm0: no general register is needed */
        as_fst(&m->a, BASER, SLOT(d), F_S0);
    }
}
void ms_move(Masm *m, int32_t d, int32_t s) {
    if (d != s && !is_raw(ms_home(m, d))) ms_need_word(m, s);
    ms_copy(m, d, s);
}
/* the word of the value of tag and payload */
static int64_t word_of(int tag, int64_t payload) { return tag == T_PTR ? payload : IMM(payload); }
void ms_set(Masm *m, int32_t d, int tag, int64_t payload) {
    const Home *h = ms_home(m, d);
    int64_t w = word_of(tag, payload);
    if (is_xmm(h)) bug("a real's home set to an immediate that is none", d, tag);
    if (is_raw_gpr(h)) { as_mov_ri(&m->a, h->reg, payload); real_behind(m, d); return; }
    if (h) { as_mov_ri(&m->a, h->reg, w); return; }
    if (w >= INT32_MIN && w <= INT32_MAX) as_st64i(&m->a, BASER, SLOT(d), (int32_t)w);
    else { as_mov_ri(&m->a, R_S0, w); as_st64(&m->a, BASER, SLOT(d), R_S0); }
}
void ms_set_bits(Masm *m, int32_t d, int r) {
    const Home *h = ms_home(m, d);
    if (is_xmm(h)) {   /* a real's word: into the home as the double */
        if (r != R_S2) as_mov_rr(&m->a, R_S2, r);
        decode_real(m, h->reg, NULL);
        real_behind(m, d);
        return;
    }
    if (is_raw_gpr(h)) {   /* an int's or a word's word: into the home as its 64 bits */
        if (r != R_S2) as_mov_rr(&m->a, R_S2, r);
        decode_num(m, h->reg, h->tag, NULL);
        real_behind(m, d);
        return;
    }
    if (h) as_mov_rr(&m->a, h->reg, r);
    else as_st64(&m->a, BASER, SLOT(d), r);
}
void ms_set_reg(Masm *m, int32_t d, int tag, int r) {
    const Home *h = ms_home(m, d);
    if (is_raw_gpr(h)) { as_mov_rr(&m->a, h->reg, r); real_behind(m, d); return; }   /* the payload is the home's */
    if (tag != T_PTR) as_lea(&m->a, r, r, r, 1, 1);   /* 2n+1; the flags are left as they were */
    ms_set_bits(m, d, r);
}
void ms_load_bits(Masm *m, int r, int32_t s) {
    const Home *h = ms_home(m, s);
    if (is_raw(h)) { want_current(m, s); as_ld64(&m->a, r, BASER, SLOT(s)); return; }
    if (h) as_mov_rr(&m->a, r, h->reg);
    else as_ld64(&m->a, r, BASER, SLOT(s));
}
void ms_load_payload(Masm *m, int r, int32_t s) {
    const Home *h = ms_home(m, s);
    if (is_raw_gpr(h)) { as_mov_rr(&m->a, r, h->reg); return; }
    ms_load_bits(m, r, s);
    as_sar_ri(&m->a, r, 1);
}
void ms_load_value(Masm *m, int32_t d, int base, int32_t disp) {
    const Home *h = ms_home(m, d);
    if (is_xmm(h)) {
        as_ld64(&m->a, R_S2, base, disp);
        decode_real(m, h->reg, NULL);
        real_behind(m, d);
        return;
    }
    if (is_raw_gpr(h)) {
        as_ld64(&m->a, R_S2, base, disp);
        decode_num(m, h->reg, h->tag, NULL);
        real_behind(m, d);
        return;
    }
#ifdef RUNE_JIT_CONV
    { int r = conv_rep(m, d); CONV(m, r < 0 ? CONV_LOAD_T1 : r == REP_REAL ? CONV_LOAD_REAL_SLOT : r == REP_ANY ? CONV_LOAD_ANY : CONV_LOAD_OTHER); }
#endif
    if (h) { as_ld64(&m->a, h->reg, base, disp); return; }
    as_fld(&m->a, F_S0, base, disp);
    as_fst(&m->a, BASER, SLOT(d), F_S0);
}
void ms_store_value(Masm *m, int base, int32_t disp, int32_t s) {
    const Home *h = ms_home(m, s);
#ifdef RUNE_JIT_CONV
    if (is_xmm(h)) CONV(m, CONV_STORE_REAL_HOME);
    else if (conv_rep(m, s) == REP_REAL) CONV(m, CONV_STORE_REAL_SLOT);
    else if (conv_rep(m, s) == REP_INT64 || conv_rep(m, s) == REP_WORD64) CONV(m, CONV_STORE_NUM);
#endif
    if (h && !is_raw(h)) { as_st64(&m->a, base, disp, h->reg); return; }
    if (h) want_current(m, s);   /* a raw home: its slot has its word */
    as_fld(&m->a, F_S0, BASER, SLOT(s));
    as_fst(&m->a, base, disp, F_S0);
}
void ms_value_to(Masm *m, int base, int32_t disp, int32_t s) { ms_store_value(m, base, disp, s); }
void ms_value_from(Masm *m, int32_t d, int base, int32_t disp) { ms_load_value(m, d, base, disp); }
void ms_cmp_bits(Masm *m, int r, int32_t s) {
    const Home *h = ms_home(m, s);
    if (is_raw(h)) want_current(m, s);
    if (h && !is_raw(h)) as_cmp_rr(&m->a, r, h->reg);
    else as_cmp_rm(&m->a, r, BASER, SLOT(s));
}
void ms_cmp_words(Masm *m, int32_t x, int32_t y) {
    const Home *hx = ms_home(m, x);
    if (hx && !is_raw(hx)) { ms_cmp_bits(m, hx->reg, y); return; }
    ms_load_bits(m, R_S0, x);
    ms_cmp_bits(m, R_S0, y);
}
void ms_test_false(Masm *m, int32_t s) {
    const Home *h = ms_home(m, s);
    if (is_raw(h)) bug("a real or a number tested as a bool", s, 0);
    if (h) as_cmp_ri(&m->a, h->reg, (int32_t)IMM(0));
    else as_cmp_mi(&m->a, BASER, SLOT(s), (int32_t)IMM(0));
}
void ms_bool_flags(Masm *m, int r) { as_cmp_ri(&m->a, r, (int32_t)IMM(0)); }
void ms_load_xmm(Masm *m, int xmm, int32_t s) {
    const Home *h = ms_home(m, s);
    if (h && !is_raw(h)) { as_fmov_fr(&m->a, xmm, h->reg); return; }
    if (h) want_current(m, s);
    as_fld(&m->a, xmm, BASER, SLOT(s));
}
void ms_xmm_to(Masm *m, int base, int32_t disp, int xmm) { as_fst(&m->a, base, disp, xmm); }
void ms_unit_to(Masm *m, int base, int32_t disp) { as_st64i(&m->a, base, disp, (int32_t)IMM(0)); }
void ms_next_value(Masm *m, int r) { as_add_ri(&m->a, r, VALUE_SIZE); }

/* whether the word of R(s), wanted as an immediate of tag, must be tested:
   a slot's always; a home's holds what its representation says, which
   under RUNE_INT64 is, for an int or a word, an immediate or its box */
static int imm_tested(const Masm *m, int32_t s, int tag) {
    if (!ms_home(m, s) || is_any_word(ms_home(m, s))) return 1;
#ifdef RUNE_INT64
    return tag == T_INT || tag == T_WORD;
#else
    (void)tag;
    return 0;
#endif
}
int ms_imm_trusted(const Masm *m, int32_t s, int tag) {
    const Home *h = ms_home(m, s);
    return h && !is_raw(h) && !imm_tested(m, s, tag);
}
void ms_check_tag(Masm *m, int32_t s, int tag, AsmLabel *unless) {
    const Home *h = ms_home(m, s);
    if (is_xmm(h)) { if (tag != T_REAL) as_jmp(&m->a, unless); return; }
    if (is_raw_gpr(h)) { if (tag == T_PTR || tag == T_REAL) as_jmp(&m->a, unless); return; }   /* a number, whatever its size */
    if (tag == T_PTR) {
        if (is_any_word(h)) { as_test_ri(&m->a, h->reg, 1); as_jcc(&m->a, CC_NE, unless); return; }
        if (h) { as_jmp(&m->a, unless); return; }   /* a home of numbers holds no object the program sees */
        as_test8_mi(&m->a, BASER, SLOT(s), 1);
        as_jcc(&m->a, CC_NE, unless);
        return;
    }
    if (!imm_tested(m, s, tag)) return;
    if (h) as_test_ri(&m->a, h->reg, 1);
    else as_test8_mi(&m->a, BASER, SLOT(s), 1);
    as_jcc(&m->a, CC_E, unless);
}

/* ---- ints and words ----
   The operands of an arithmetic or a comparison come into R_S0 and R_S1 in
   the form the arithmetic is done in, and the result goes from that form
   into its register (ms_set_num). The form is the word itself, 2n+1: the
   machine's overflow of a sum of words is the overflow of 63 bits. With
   ints and words of 63 bits (D2 B) a word wraps where its word does and
   nothing is ever a box; with 64 bits kept (RUNE_INT64, D2 A) an operand
   that is a box, or a result past 63 bits, is the primitive's C to do.
   With raw homes as well (RUNE_RAW_HOMES) the form is the 64 bits: an
   operand's are its immediate's payload or its box's, read in line, tier
   2's homes hold them as they are, the machine's overflow is the int's, a
   word's arithmetic has no test at all, and a result is given its word, or
   its box by a helper, only when it goes to a slot. R_S2 is clobbered. */
void ms_two_words(Masm *m, int32_t x, int32_t y, AsmLabel *heap) {
    ms_load_bits(m, R_S0, x);
    ms_load_bits(m, R_S1, y);
    as_mov_rr(&m->a, R_S2, R_S0);
    as_and_rr(&m->a, R_S2, R_S1);
    as_test_ri(&m->a, R_S2, 1);
    as_jcc(&m->a, CC_E, heap);
}
/* ---- the 64 bits of a number ----
   An Int64.int and a Word64.word (and, under RUNE_RAW_HOMES, an int and a
   word): the operands come into R_S0 and R_S1 as their 64 bits, an
   immediate's payload or its box's read in line, tier 2's homes hold them
   as they are, the machine's overflow is the int's, a word's arithmetic
   has no test at all, and a result is given its word, or its box by a
   helper, only when it goes to a slot. R_S2 is clobbered. */
/* reg := the 64 bits of the number, char or tag in R(s); to slow where it
   is none (a slot the section does not vouch for) */
static void load_num(Masm *m, int reg, int32_t s, int tag, AsmLabel *slow) {
    const Home *h = ms_home(m, s);
    if (is_xmm(h)) bug("a real read as a number", s, tag);
    if (is_raw_gpr(h)) { as_mov_rr(&m->a, reg, h->reg); return; }
    if (h && !is_any_word(h)) { as_mov_rr(&m->a, reg, h->reg); as_sar_ri(&m->a, reg, 1); return; }   /* a char or a tag: its word */
    if (h) as_mov_rr(&m->a, R_S2, h->reg); else as_ld64(&m->a, R_S2, BASER, SLOT(s));   /* any word: tested as a slot's (M7) */
    if (tag == T_CHAR || tag == T_CON0) {   /* never a box */
        as_test_ri(&m->a, R_S2, 1);
        as_jcc(&m->a, CC_E, slow);
        as_mov_rr(&m->a, reg, R_S2);
        as_sar_ri(&m->a, reg, 1);
        return;
    }
    int rep = m->reps && (uint32_t)s < m->nlocals ? m->reps[s] : REP_ANY;
    int trusted = rep == REP_INT64 || rep == REP_WORD64 || rep == REP_INT || rep == REP_WORD;
    decode_num(m, reg, tag, trusted ? NULL : slow);
}
void ms_one_num64(Masm *m, int32_t x, int tag, AsmLabel *slow) { load_num(m, R_S0, x, tag, slow); }
void ms_two_num64(Masm *m, int32_t x, int32_t y, int tag, AsmLabel *slow) {
    load_num(m, R_S0, x, tag, slow);
    load_num(m, R_S1, y, tag, slow);
}
void ms_int64_arith(Masm *m, int op, AsmLabel *slow) {
    switch (op) {
    case MS_ADD: as_add_rr(&m->a, R_S0, R_S1); as_jcc(&m->a, CC_O, slow); break;
    case MS_SUB: as_sub_rr(&m->a, R_S0, R_S1); as_jcc(&m->a, CC_O, slow); break;
    case MS_MUL: as_mul_jo(&m->a, R_S0, R_S1, slow); break;
    default: bug("an operation ints do not have", op, MS_MUL);
    }
}
void ms_int64_neg(Masm *m, AsmLabel *slow) {
    as_mov_ri(&m->a, R_S1, 0);
    as_sub_rr(&m->a, R_S1, R_S0);
    as_jcc(&m->a, CC_O, slow);
    as_mov_rr(&m->a, R_S0, R_S1);
}
void ms_word64_arith(Masm *m, int op) {   /* modulo 2^64, as the machine's */
    switch (op) {
    case MS_ADD: as_add_rr(&m->a, R_S0, R_S1); break;
    case MS_SUB: as_sub_rr(&m->a, R_S0, R_S1); break;
    case MS_MUL: as_mul_rr(&m->a, R_S0, R_S1); break;
    case MS_AND: as_and_rr(&m->a, R_S0, R_S1); break;
    case MS_OR: as_or_rr(&m->a, R_S0, R_S1); break;
    case MS_XOR: as_xor_rr(&m->a, R_S0, R_S1); break;
    default: bug("an operation words do not have", op, MS_XOR);
    }
}
void ms_word64_not(Masm *m) { as_not(&m->a, R_S0); }
void ms_set_num64(Masm *m, int32_t d, int tag, int r, AsmLabel *slow) {
    const Home *h = ms_home(m, d);
    if (is_xmm(h)) bug("a number into a real's home", d, tag);
    if (is_raw_gpr(h)) { if (r != h->reg) as_mov_rr(&m->a, h->reg, r); real_behind(m, d); return; }
    if (tag == T_CHAR || tag == T_CON0) {   /* always an immediate */
        as_lea(&m->a, R_S2, r, r, 1, 1);
        if (h) as_mov_rr(&m->a, h->reg, R_S2); else as_st64(&m->a, BASER, SLOT(d), R_S2);
        return;
    }
    if (h && !is_any_word(h)) bug("an int or a word into a home of words", d, tag);
    /* into a slot: its word, or where it has none its box, which a helper
       makes from the bits (the primitive need not be done again in C);
       where there is no such helper (templates.c) the slow path is the
       primitive's. A home of any word takes it from there (M7). */
    if (!m->box_num) {
        encode_num(m, r, tag, slow);
        as_st64(&m->a, BASER, SLOT(d), R_S2);
        if (h) as_mov_rr(&m->a, h->reg, R_S2);
        return;
    }
    Slow *sl = ms_slow(m, SLOW_BOXNUM, m->cur_pc);
    if (!sl) return;
    sl->a = d; sl->b = r; sl->c = 0; sl->n = m->cur_pc;
    int which = m->nslow - 1;
    encode_num(m, r, tag, &m->slow[which]->here);
    as_st64(&m->a, BASER, SLOT(d), R_S2);
    as_bind(&m->a, &m->slow[which]->back);
    if (h) as_ld64(&m->a, h->reg, BASER, SLOT(d));
}
/* R_S1 := the count of a shift, the payload of the word in R(y); to slow
   where it is no immediate */
void ms_shift_count(Masm *m, int32_t y, AsmLabel *slow) {
#ifdef RUNE_RAW_NUMS
    load_num(m, R_S1, y, T_WORD, slow);
#else
    ms_load_bits(m, R_S1, y);
    if (imm_tested(m, y, T_WORD)) { as_test_ri(&m->a, R_S1, 1); as_jcc(&m->a, CC_E, slow); }
    as_shr_ri(&m->a, R_S1, 1);
#endif
}
/* ---- division by a constant (divplan.h; functors-units M1) ---- */
/* r &= c, through tmp where c is no 32-bit immediate */
static void and_const(Masm *m, int r, uint64_t c, int tmp) {
    int64_t v = (int64_t)c;
    if (v >= INT32_MIN && v <= INT32_MAX) as_and_ri(&m->a, r, (int32_t)v);
    else { as_mov_ri(&m->a, tmp, v); as_and_rr(&m->a, r, tmp); }
}
/* rd := rs * c, the low 64 bits, through tmp where c is no 32-bit immediate */
static void mul_const(Masm *m, int rd, int rs, uint64_t c, int tmp) {
    int64_t v = (int64_t)c;
    if (v >= INT32_MIN && v <= INT32_MAX) { as_mul_ri(&m->a, rd, rs, (int32_t)v); return; }
    as_mov_ri(&m->a, tmp, v);
    if (rd != rs) as_mov_rr(&m->a, rd, rs);
    as_mul_rr(&m->a, rd, tmp);
}
/* The steps of each plan, the dividend n in R_S0 and the result left
   there; the comments say what each register then holds. A signed
   division's fix-ups take a sign's mask (0 or -1) for a branch: the
   floor's quotient is the truncation's less 1, and its remainder the
   truncation's plus c, where the truncation's remainder is not 0 and
   its sign is not c's. */
void ms_div_const(Masm *m, const DivPlan *p) {
    Asm *a = &m->a;
    uint64_t c = p->c;
    int neg = p->sign && (int64_t)c < 0;
    int op = p->op;
    switch (p->kind) {
    case DP_ONE:
        if (op == DIV_MOD || op == DIV_REM) as_mov_ri(a, R_S0, 0);
        return;
    case DP_POW2:
        if (!p->sign) {
            if (op == DIV_DIV) as_shr_ri(a, R_S0, p->k);
            else and_const(m, R_S0, c - 1, R_S1);
            return;
        }
        if (!neg && op == DIV_DIV) { as_sar_ri(a, R_S0, p->k); return; }   /* the floor by 2^k */
        if (!neg && op == DIV_MOD) { and_const(m, R_S0, ((uint64_t)1 << p->k) - 1, R_S1); return; }
        as_mov_rr(a, R_S1, R_S0);                 /* R_S1: n */
        as_sar_ri(a, R_S0, 63);
        as_shr_ri(a, R_S0, 64 - p->k);
        as_add_rr(a, R_S0, R_S1);                 /* n + 2^k - 1 where n < 0 */
        as_sar_ri(a, R_S0, p->k);                 /* R_S0: trunc(n / 2^k) */
        if (op != DIV_QUOT) {
            as_mov_rr(a, R_S2, R_S0);
            as_shl_ri(a, R_S2, p->k);
            as_sub_rr(a, R_S1, R_S2);             /* R_S1: r = n - that * 2^k, the truncation's remainder */
        }
        if (neg) as_neg(a, R_S0);                 /* R_S0: q = trunc(n / c) */
        if (op == DIV_QUOT) return;
        if (op == DIV_REM) { as_mov_rr(a, R_S0, R_S1); return; }
        /* the floor by c < 0: where r > 0 */
        as_mov_rr(a, R_S3, R_S1);
        as_neg(a, R_S3);
        as_sar_ri(a, R_S3, 63);                   /* R_S3: -1 where r > 0, else 0 */
        if (op == DIV_DIV) { as_add_rr(a, R_S0, R_S3); return; }
        and_const(m, R_S3, c, R_S2);
        as_add_rr(a, R_S1, R_S3);
        as_mov_rr(a, R_S0, R_S1);
        return;
    case DP_UFLOOR:
        as_mov_rr(a, R_S3, R_S0);
        as_sar_ri(a, R_S3, 63);                   /* R_S3: s, the sign's mask */
        as_mov_rr(a, R_S1, R_S0);
        as_xor_rr(a, R_S1, R_S3);                 /* R_S1: u = n ^ s, below 2^63 */
        as_mov_ri(a, R_S0, (int64_t)p->m);
        as_umulhi(a, R_S1);
        if (p->sh) as_shr_ri(a, R_S2, p->sh);     /* R_S2: q' = floor(u / c) */
        if (op == DIV_DIV) { as_xor_rr(a, R_S2, R_S3); as_mov_rr(a, R_S0, R_S2); return; }   /* s ^ q' */
        mul_const(m, R_S2, R_S2, c, R_S0);
        as_sub_rr(a, R_S1, R_S2);                 /* R_S1: r' = u - q' c */
        as_xor_rr(a, R_S1, R_S3);
        and_const(m, R_S3, c, R_S0);
        as_add_rr(a, R_S1, R_S3);                 /* (r' ^ s) + (s & c) */
        as_mov_rr(a, R_S0, R_S1);
        return;
    case DP_SMAGIC:
        as_mov_rr(a, R_S1, R_S0);                 /* R_S1: n */
        as_mov_ri(a, R_S0, (int64_t)p->m);
        as_smulhi(a, R_S1);
        if (p->add > 0) as_add_rr(a, R_S2, R_S1);
        if (p->add < 0) as_sub_rr(a, R_S2, R_S1);
        if (p->sh) as_sar_ri(a, R_S2, p->sh);
        as_mov_rr(a, R_S0, R_S2);
        as_shr_ri(a, R_S0, 63);
        as_add_rr(a, R_S2, R_S0);                 /* R_S2: q = trunc(n / c) */
        if (op == DIV_QUOT) { as_mov_rr(a, R_S0, R_S2); return; }
        mul_const(m, R_S0, R_S2, c, R_S3);
        as_sub_rr(a, R_S1, R_S0);                 /* R_S1: r = n - q c */
        if (op == DIV_REM) { as_mov_rr(a, R_S0, R_S1); return; }
        as_mov_rr(a, R_S3, R_S1);
        if (neg) as_neg(a, R_S3);
        as_sar_ri(a, R_S3, 63);                   /* R_S3: -1 where r and c differ in sign, else 0 */
        if (op == DIV_DIV) { as_add_rr(a, R_S2, R_S3); as_mov_rr(a, R_S0, R_S2); return; }
        and_const(m, R_S3, c, R_S0);
        as_add_rr(a, R_S1, R_S3);
        as_mov_rr(a, R_S0, R_S1);
        return;
    case DP_UMAGIC:
        as_mov_rr(a, R_S1, R_S0);                 /* R_S1: n */
        as_mov_ri(a, R_S0, (int64_t)p->m);
        as_umulhi(a, R_S1);                       /* R_S2: t = hi(m n) */
        if (p->add) {                             /* t + (n - t) / 2, below 2^64 */
            as_mov_rr(a, R_S0, R_S1);
            as_sub_rr(a, R_S0, R_S2);
            as_shr_ri(a, R_S0, 1);
            as_add_rr(a, R_S2, R_S0);
        }
        if (p->sh) as_shr_ri(a, R_S2, p->sh);     /* R_S2: q = floor(n / c) */
        if (op == DIV_DIV) { as_mov_rr(a, R_S0, R_S2); return; }
        mul_const(m, R_S2, R_S2, c, R_S0);
        as_sub_rr(a, R_S1, R_S2);                 /* n - q c */
        as_mov_rr(a, R_S0, R_S1);
        return;
    default:
        bug("a division by a constant without a plan", p->kind, (int)p->op);
    }
}
#ifndef RUNE_INT64
/* Between the 64 bits in R_S0 and the word of an int or a word, which is 63:
   as an int, to slow where the number is past an int's bits (signed; or
   unsigned, above an int's largest); as a word, its low 63 bits. */
void ms_num64_as_int(Masm *m, AsmLabel *slow) {
    as_add_rr(&m->a, R_S0, R_S0);
    as_jcc(&m->a, CC_O, slow);
    as_lea(&m->a, R_S0, R_S0, -1, 1, 1);
}
void ms_word64_as_int(Masm *m, AsmLabel *slow) {
    as_mov_rr(&m->a, R_S2, R_S0);
    as_shr_ri(&m->a, R_S2, 62);
    as_test_rr(&m->a, R_S2, R_S2);
    as_jcc(&m->a, CC_NE, slow);
    as_lea(&m->a, R_S0, R_S0, R_S0, 1, 1);
}
void ms_word64_as_word(Masm *m) { as_lea(&m->a, R_S0, R_S0, R_S0, 1, 1); }
#endif
#ifdef RUNE_RAW_NUMS
void ms_one_imm(Masm *m, int32_t x, int tag, AsmLabel *slow) { ms_one_num64(m, x, tag, slow); }
void ms_two_imm(Masm *m, int32_t x, int32_t y, int tag, AsmLabel *slow) { ms_two_num64(m, x, y, tag, slow); }
void ms_int_arith(Masm *m, int op, AsmLabel *slow) { ms_int64_arith(m, op, slow); }
void ms_int_neg(Masm *m, AsmLabel *slow) { ms_int64_neg(m, slow); }
void ms_int_to_char(Masm *m, AsmLabel *slow) {
    as_cmp_ri(&m->a, R_S0, 255);
    as_jcc(&m->a, CC_A, slow);   /* unsigned: negative is out too */
}
void ms_word_arith(Masm *m, int op, AsmLabel *slow) { (void)slow; ms_word64_arith(m, op); }
void ms_word_not(Masm *m, AsmLabel *slow) { (void)slow; ms_word64_not(m); }
/* a word as an int: toInt of one past 2^63 - 1 is Overflow, the
   primitive's; toIntX is the same bits */
void ms_word_to_int(Masm *m, int x, AsmLabel *slow) {
    if (x) return;
    as_test_rr(&m->a, R_S0, R_S0);
    as_jcc(&m->a, CC_S, slow);
}
void ms_int_to_word(Masm *m, AsmLabel *slow) { (void)m; (void)slow; }
void ms_untag(Masm *m, int r, int tag) { (void)m; (void)r; (void)tag; }   /* the form is the payload already */
void ms_set_num(Masm *m, int32_t d, int tag, int r, AsmLabel *slow) { ms_set_num64(m, d, tag, r, slow); }
void ms_set_payload(Masm *m, int32_t d, int tag, int r, AsmLabel *slow) { ms_set_num64(m, d, tag, r, slow); }
void ms_set_word(Masm *m, int32_t d, int r, AsmLabel *slow) { ms_set_num64(m, d, T_WORD, r, slow); }
#else
void ms_one_imm(Masm *m, int32_t x, int tag, AsmLabel *slow) {
    ms_load_bits(m, R_S0, x);
    if (imm_tested(m, x, tag)) { as_test_ri(&m->a, R_S0, 1); as_jcc(&m->a, CC_E, slow); }
}
void ms_two_imm(Masm *m, int32_t x, int32_t y, int tag, AsmLabel *slow) {
    int tx = imm_tested(m, x, tag), ty = imm_tested(m, y, tag);
    ms_load_bits(m, R_S0, x);
    ms_load_bits(m, R_S1, y);
    if (tx && ty) {   /* both low bits in one test */
        as_mov_rr(&m->a, R_S2, R_S0);
        as_and_rr(&m->a, R_S2, R_S1);
        as_test_ri(&m->a, R_S2, 1);
        as_jcc(&m->a, CC_E, slow);
    } else if (tx || ty) {
        as_test_ri(&m->a, tx ? R_S0 : R_S1, 1);
        as_jcc(&m->a, CC_E, slow);
    }
}
/* 2a+1 and 2b+1: the sum is (2a) + (2b+1), the difference (2a+1) - (2b+1)
   + 1, the product (2a) * b + 1, and the machine's overflow of each is the
   overflow of 63 bits */
void ms_int_arith(Masm *m, int op, AsmLabel *slow) {
    switch (op) {
    case MS_ADD:
        as_lea(&m->a, R_S0, R_S0, -1, 1, -1);
        as_add_rr(&m->a, R_S0, R_S1);
        as_jcc(&m->a, CC_O, slow);
        break;
    case MS_SUB:
        as_sub_rr(&m->a, R_S0, R_S1);
        as_jcc(&m->a, CC_O, slow);
        as_lea(&m->a, R_S0, R_S0, -1, 1, 1);
        break;
    case MS_MUL:
        as_sar_ri(&m->a, R_S1, 1);
        as_lea(&m->a, R_S0, R_S0, -1, 1, -1);
        as_mul_jo(&m->a, R_S0, R_S1, slow);
        as_lea(&m->a, R_S0, R_S0, -1, 1, 1);
        break;
    default: bug("an operation ints do not have", op, MS_MUL);
    }
}
/* 2a+1 + 2b+1 - 1 and 2a+1 - (2b+1) + 1, as ms_int_arith, with the second
   operand from its home (or its slot, its word loaded) and the result into
   d's home (or its slot) */
void ms_int_addsub_homes(Masm *m, int op, int32_t d, int32_t x, int32_t y, AsmLabel *slow) {
    const Home *hx = ms_word_home(m, x), *hy = ms_word_home(m, y), *hd = ms_word_home(m, d);
    int ry = hy ? hy->reg : R_S1;
    if (!hy) ms_load_bits(m, R_S1, y);
    if (op == MS_ADD) {
        as_lea(&m->a, R_S0, hx->reg, -1, 1, -1);
        as_add_rr(&m->a, R_S0, ry);
        if (slow) as_jcc(&m->a, CC_O, slow);
        if (hd) as_mov_rr(&m->a, hd->reg, R_S0); else ms_set_bits(m, d, R_S0);
    } else {
        as_mov_rr(&m->a, R_S0, hx->reg);
        as_sub_rr(&m->a, R_S0, ry);
        if (slow) as_jcc(&m->a, CC_O, slow);
        if (hd) as_lea(&m->a, hd->reg, R_S0, -1, 1, 1);
        else { as_lea(&m->a, R_S0, R_S0, -1, 1, 1); ms_set_bits(m, d, R_S0); }
    }
}
void ms_int_neg(Masm *m, AsmLabel *slow) {
    as_mov_ri(&m->a, R_S1, 2);   /* 2 - (2n+1) = 2(-n)+1 */
    as_sub_rr(&m->a, R_S1, R_S0);
    as_jcc(&m->a, CC_O, slow);
    as_mov_rr(&m->a, R_S0, R_S1);
}
void ms_int_to_char(Masm *m, AsmLabel *slow) {
    as_cmp_ri(&m->a, R_S0, (int32_t)IMM(255));
    as_jcc(&m->a, CC_A, slow);   /* unsigned: negative is out too */
}
#ifndef RUNE_INT64
/* An int modulo its 63 bits: the words' arithmetic modulo 2^64 is the
   ints' modulo 2^63, as it is the words' (ms_word_arith), and so are and,
   or and xor of the words and the complement; the negation is
   2 - (2n+1) = 2(-n)+1 */
void ms_int_wrap_arith(Masm *m, int op) { ms_word_arith(m, op, NULL); }
void ms_int_wrap_neg(Masm *m) {
    as_neg(&m->a, R_S0);
    as_add_ri(&m->a, R_S0, 2);
}
void ms_int_not(Masm *m) { ms_word_not(m, NULL); }
#endif
/* A word is 63 bits (RUNE_INT63) and arithmetic is modulo 2^63, which the
   words' own arithmetic modulo 2^64 gives; or 64 (RUNE_INT64), where a
   result past 63 bits is a box, which the primitive's C makes. */
void ms_word_arith(Masm *m, int op, AsmLabel *slow) {
    switch (op) {
    case MS_ADD:
        as_lea(&m->a, R_S0, R_S0, -1, 1, -1);
#ifdef RUNE_INT64
        as_add_jc(&m->a, R_S0, R_S1, slow);
#else
        (void)slow;
        as_add_rr(&m->a, R_S0, R_S1);
#endif
        break;
    case MS_SUB:
#ifdef RUNE_INT64
        as_sub_jb(&m->a, R_S0, R_S1, slow);
#else
        as_sub_rr(&m->a, R_S0, R_S1);
#endif
        as_lea(&m->a, R_S0, R_S0, -1, 1, 1);
        break;
    case MS_MUL:
#ifdef RUNE_INT64
        /* two numbers below 2^63: the signed product overflows where it is not below 2^63 */
        as_shr_ri(&m->a, R_S0, 1);
        as_shr_ri(&m->a, R_S1, 1);
        as_mul_jo(&m->a, R_S0, R_S1, slow);
        as_lea(&m->a, R_S0, R_S0, R_S0, 1, 1);
#else
        as_shr_ri(&m->a, R_S1, 1);
        as_lea(&m->a, R_S0, R_S0, -1, 1, -1);
        as_mul_rr(&m->a, R_S0, R_S1);
        as_lea(&m->a, R_S0, R_S0, -1, 1, 1);
#endif
        break;
    case MS_AND: as_and_rr(&m->a, R_S0, R_S1); break;
    case MS_OR: as_or_rr(&m->a, R_S0, R_S1); break;
    case MS_XOR: as_xor_rr(&m->a, R_S0, R_S1); as_lea(&m->a, R_S0, R_S0, -1, 1, 1); break;
    default: bug("an operation words do not have", op, MS_XOR);
    }
}
void ms_word_not(Masm *m, AsmLabel *slow) {
#ifdef RUNE_INT64
    as_jmp(&m->a, slow);   /* the complement of a word below 2^63 is not below it */
#else
    (void)slow;
    as_neg(&m->a, R_S0);   /* -(2w+1) = 2(~w)+1 */
#endif
}
/* A word as an int: the same bits, where the int has them -- a word of 62
   bits or fewer, whose word has its top bit clear. toIntX of 63 bits is
   the same word; of 64, an int past 63 bits is a box. */
void ms_word_to_int(Masm *m, int x, AsmLabel *slow) {
#ifndef RUNE_INT64
    if (x) return;
#else
    (void)x;
#endif
    as_test_rr(&m->a, R_S0, R_S0);
    as_jcc(&m->a, CC_S, slow);
}
void ms_int_to_word(Masm *m, AsmLabel *slow) {
#ifdef RUNE_INT64
    as_test_rr(&m->a, R_S0, R_S0);   /* a negative int is a word past 63 bits */
    as_jcc(&m->a, CC_S, slow);
#else
    (void)m; (void)slow;
#endif
}
void ms_untag(Masm *m, int r, int tag) {
    if (tag == T_WORD) as_shr_ri(&m->a, r, 1); else as_sar_ri(&m->a, r, 1);
}
void ms_set_word(Masm *m, int32_t d, int r, AsmLabel *slow) {
#ifdef RUNE_INT64
    as_test_rr(&m->a, r, r);
    as_jcc(&m->a, CC_S, slow);
#else
    (void)slow;
#endif
    ms_set_reg(m, d, T_WORD, r);
}

/* the result of the arithmetic is its word already; a payload is given one,
   and a word's, which may be past 63 bits, is the primitive's to box */
void ms_set_num(Masm *m, int32_t d, int tag, int r, AsmLabel *slow) { (void)tag; (void)slow; ms_set_bits(m, d, r); }
void ms_set_payload(Masm *m, int32_t d, int tag, int r, AsmLabel *slow) {
    if (tag == T_WORD) ms_set_word(m, d, r, slow); else ms_set_reg(m, d, tag, r);
}
#endif

/* ---- reals: an immediate by the rotation, or a box (value.h) ---- */
void ms_encode_real(Masm *m, int xmm, AsmLabel *fail) { encode_real(m, xmm, fail); }
void ms_decode_real(Masm *m, int xmm, AsmLabel *unless) { decode_real(m, xmm, unless); }
void ms_load_real(Masm *m, int xmm, int32_t s, AsmLabel *unless) {
    const Home *h = ms_home(m, s);
    if (is_xmm(h)) { as_fmov(&m->a, xmm, h->reg); return; }
    ms_load_bits(m, R_S2, s);
    decode_real(m, xmm, unless);
}
void ms_set_real(Masm *m, int32_t d, int xmm, AsmLabel *slow) {
    const Home *h = ms_home(m, d);
    if (is_xmm(h)) { as_fmov(&m->a, h->reg, xmm); real_behind(m, d); return; }
    encode_real(m, xmm, slow);
    ms_set_bits(m, d, R_S2);
}

/* tier 2: the safepoints' write-back and reload of the homes live at pc */
static int live_at(const Masm *m, uint32_t pc, uint32_t r) {
    if (!m->live) return 1;
    return (m->live[pc - m->from] >> r) & 1;
}
/* a home's machine register as a bit: the general ones, then the reals' */
static uint64_t home_bit(const Home *h) {
    return (uint64_t)1 << (h->kind == HOME_XMM ? 32 + h->reg : h->reg);
}
/* whether a call into C leaves the home as it was (asm.h, by the convention) */
static int kept(const Masm *m, const Home *h) {
    return h->kind == HOME_XMM ? as_keeps_f(m->win, h->reg) : as_keeps_g(m->win, h->reg);
}
/* whether a home may hold the address of what a collection moves: under
   RUNE_INT64 without raw homes an int's or a word's home holds its word,
   which past 63 bits is its box's address (value.h). After a call that
   may collect it is loaded again from its slot, which the collector
   brings up to date, though C keeps its register; and across the helper
   that boxes it waits in that slot, not in the VM's cell, which the
   collector does not see. */
static int may_move(const Home *h) {
    if (is_any_word(h)) return 1;   /* a pointer's (M7) */
#if defined(RUNE_INT64) && !defined(RUNE_RAW_NUMS)
    return h->kind == HOME_GPR && (h->tag == T_INT || h->tag == T_WORD);
#else
    return 0;
#endif
}
/* the count to the VM: what the instructions so far make, the rest of the
   run, counted where it began, less (Masm.ahead; R_S0 clobbered) */
/* the allocation pointer (Masm.alloc_reg; native-frames.md, M8) written
   back where C can look -- alloc.used, and the bytes allocated since it
   was last, which are what compiled code's bump moved it by -- and taken
   again after; R_S0 clobbered */
static void store_alloc(Masm *m) {
    if (!m->alloc_reg) return;
    as_mov_rr(&m->a, R_S0, BASEI);
    as_sub_rm(&m->a, R_S0, VMR, OFF(alloc.from));
    as_sub_rm(&m->a, R_S0, VMR, OFF(alloc.used));
    as_add_rm_to_mem(&m->a, VMR, OFF(bytes_allocated), R_S0);
    as_add_rm_to_mem(&m->a, VMR, OFF(alloc.used), R_S0);
}
static void reload_alloc(Masm *m) {
    if (!m->alloc_reg) return;
    as_ld64(&m->a, BASEI, VMR, OFF(alloc.from));
    as_add_rm(&m->a, BASEI, VMR, OFF(alloc.used));
}
static void store_count(Masm *m) {
    if (!m->ahead) { as_st64(&m->a, VMR, OFF(instructions), COUNTR); return; }
    as_lea(&m->a, R_S0, COUNTR, -1, 1, -(int32_t)m->ahead);
    as_st64(&m->a, VMR, OFF(instructions), R_S0);
}
void ms_store_counts(Masm *m) {
    store_count(m);
    store_alloc(m);
}
static int in_slot(const Masm *m, uint32_t r) { return !m->in_slow && r < 64 && ((m->slots >> r) & 1); }
static void writeback(Masm *m, uint32_t pc, int pushed) {
    if (!m->homes) return;
#ifdef RUNE_JIT_CONV
    int ctx = m->conv_ctx;
    m->conv_ctx = 1;
#endif
    for (uint32_t r = 0; r < m->nlocals; r++) {
        const Home *h = &m->homes[r];
        if (h->kind == HOME_SLOT || !live_at(m, pc, r) || in_slot(m, r)) continue;
        if (h->kind == HOME_XMM) real_to_slot(m, (int32_t)r, h, pushed, pc);
        else if (is_raw_gpr(h)) num_to_slot(m, (int32_t)r, h, pushed, pc);
        else home_to_slot(m, (int32_t)r, h);
    }
#ifdef RUNE_JIT_CONV
    m->conv_ctx = ctx;
#endif
}
void ms_writeback(Masm *m, uint32_t pc) { writeback(m, pc, 0); }
/* At a call of an SML function: the homes the frame still needs -- live
   where the call returns, but for the register it returns into, which the
   return writes -- written back, the callee having the machine's
   registers. In a function with a handler, every home live at the call:
   what a handler needs is live at every call in its scope. An argument
   that dies at the call is not written back; the call stores it into the
   callee's register from its home, or from its word (ms_need_word) where
   the home holds a raw number. */
void ms_writeback_call(Masm *m, uint32_t pc, uint32_t after, int32_t result) {
    if (!m->homes) return;
    if (m->has_handlers) { writeback(m, pc, 0); return; }
#ifdef RUNE_JIT_CONV
    int ctx = m->conv_ctx;
    m->conv_ctx = 1;
#endif
    for (uint32_t r = 0; r < m->nlocals; r++) {
        const Home *h = &m->homes[r];
        if (h->kind == HOME_SLOT || !live_at(m, after, r) || (int32_t)r == result || in_slot(m, r)) continue;
        if (h->kind == HOME_XMM) real_to_slot(m, (int32_t)r, h, 0, pc);
        else if (is_raw_gpr(h)) num_to_slot(m, (int32_t)r, h, 0, pc);
        else home_to_slot(m, (int32_t)r, h);
    }
#ifdef RUNE_JIT_CONV
    m->conv_ctx = ctx;
#endif
}
/* where a general home waits in the VM across the helper that boxes; a
   register that is no home (a result on its way to a slot) has the cell
   after them */
_Static_assert(sizeof ((VM *)0)->jit_gspill == 32 * sizeof(uint64_t) && sizeof ((VM *)0)->jit_fspill == 32 * sizeof(uint64_t),
               "a cell of VM.jit_gspill and of VM.jit_fspill for each of the machine's registers");
static int32_t gspill(int reg) { return OFF(jit_gspill) + 8 * (reg & 31); }
static int32_t fspill(int f) { return OFF(jit_fspill) + 8 * (f & 31); }
/* The slow path of a raw home's write-back: the real, or the int or word
   of 64 bits, has no immediate, and the helper boxes it into the slot. It
   may collect, so the VM is given its stack pointer; and every live home
   that C does not keep waits in the VM and is loaded again after -- there
   and not in its slot, where a raw home's bits are no value. A home that
   waits is an immediate, a number's bits or a double: nothing a
   collection moves. One that may hold a box (may_move) waits in its slot,
   which holds its word, and is loaded again from there, C keeping its
   register or not. */
void ms_emit_box(Masm *m, Slow *sp) {
    Slow s = *sp;
    uint32_t live = s.n;
    int real = s.kind == SLOW_BOXREAL;
#ifdef RUNE_JIT_CONV
    conv_at(m, real ? CONV_REAL_BOX : CONV_NUM_BOX, s.cur);
#endif
    int32_t at = real ? fspill(s.b) : gspill(s.b);
    for (uint32_t r = 0; m->homes && r < m->nlocals; r++) {
        const Home *h = &m->homes[r];
        if (h->kind == HOME_SLOT || !live_at(m, live, r)) continue;
        if (may_move(h)) as_st64(&m->a, BASER, SLOT(r), h->reg);
        else if (kept(m, h)) continue;
        else if (h->kind == HOME_GPR) as_st64(&m->a, VMR, gspill(h->reg), h->reg);
        else as_fst(&m->a, VMR, fspill(h->reg), h->reg);
    }
    /* the one to box, live or not: the helper takes it from there */
    if (real) as_fst(&m->a, VMR, at, s.b); else as_st64(&m->a, VMR, at, s.b);
    as_st32i(&m->a, VMR, OFF(pc), (int32_t)s.pc);
    ms_store_fp(m, m->nlocals + (uint32_t)s.c);
    store_count(m);
    store_top_live(m, live);   /* (after the instruction, where --deopt-stress leaves) */
    store_alloc(m);
    as_mov_ri(&m->a, ms_arg(m, 1), s.a);
    as_ld64(&m->a, ms_arg(m, 2), VMR, at);
    ms_call(m, (MsHelper)(real ? m->box_real : m->box_num));
    reload_alloc(m);   /* the box allocated, and may have collected */
    for (uint32_t r = 0; m->homes && r < m->nlocals; r++) {
        const Home *h = &m->homes[r];
        if (h->kind == HOME_SLOT || !live_at(m, live, r)) continue;
        if (may_move(h)) as_ld64(&m->a, h->reg, BASER, SLOT(r));
        else if (kept(m, h)) continue;
        else if (h->kind == HOME_GPR) as_ld64(&m->a, h->reg, VMR, gspill(h->reg));
        else as_fld(&m->a, h->reg, VMR, fspill(h->reg));
    }
    if (real) { if (!as_keeps_f(m->win, s.b)) as_fld(&m->a, s.b, VMR, at); }
    else if (!as_keeps_g(m->win, s.b)) as_ld64(&m->a, s.b, VMR, at);
    as_jmp(&m->a, &s.back);
}
/* A call of a function of the C library on reals -- sin and the like,
   which is all their primitives do (prims.c) -- with its arguments in
   F_S0 and F_S1 and its result in F_S0. It touches nothing of the VM,
   so nothing is synced or reloaded: the homes C does not keep and that
   are live at the instruction's start or at after wait in the VM's
   cells as they are, the double or the 64 bits, and are loaded again
   (those at the start too: a slow path after the call writes them back
   for the primitive's C to read). d's does not where it holds a real raw,
   which takes the result as it is, nor where it is not live at the start:
   the result goes there.
   The call is through the function's trampoline, whose move of the VM
   into the first general argument the function never reads. */
/* a home that waits in its cell around a lean call: live at the start or
   at after, d's at the start alone and no raw real, and in a register C does
   not keep */
static int waits(const Masm *m, uint32_t r, uint32_t after, int32_t d) {
    const Home *h = &m->homes[r];
    if (h->kind == HOME_SLOT || kept(m, h)) return 0;
    if ((int32_t)r == d) return !is_xmm(h) && live_at(m, m->cur_pc, r);
    return live_at(m, m->cur_pc, r) || live_at(m, after, r);
}
void ms_save_volatile(Masm *m, uint32_t after, int32_t d) {
    for (uint32_t r = 0; m->homes && r < m->nlocals; r++) {
        if (!waits(m, r, after, d)) continue;
        const Home *h = &m->homes[r];
        if (h->kind == HOME_GPR) as_st64(&m->a, VMR, gspill(h->reg), h->reg);
        else as_fst(&m->a, VMR, fspill(h->reg), h->reg);
    }
}
void ms_restore_volatile(Masm *m, uint32_t after, int32_t d) {
    for (uint32_t r = 0; m->homes && r < m->nlocals; r++) {
        if (!waits(m, r, after, d)) continue;
        const Home *h = &m->homes[r];
        if (h->kind == HOME_GPR) as_ld64(&m->a, h->reg, VMR, gspill(h->reg));
        else as_fld(&m->a, h->reg, VMR, fspill(h->reg));
    }
}
void ms_call_pure(Masm *m, MsHelper f, uint32_t after, int32_t d) {
    ms_save_volatile(m, after, d);
    ms_call(m, f);
    ms_restore_volatile(m, after, d);
}
void ms_reload_clobbered(Masm *m, uint32_t pc) {
    if (!m->homes) return;
#ifdef RUNE_JIT_CONV
    int ctx = m->conv_ctx;
    m->conv_ctx = 2;
#endif
    for (uint32_t r = 0; r < m->nlocals; r++)
        if (m->homes[r].kind != HOME_SLOT && live_at(m, pc, r) && !kept(m, &m->homes[r])) slot_to_home(m, (int32_t)r, &m->homes[r]);
#ifdef RUNE_JIT_CONV
    m->conv_ctx = ctx;
#endif
}
void ms_reload_homes_but(Masm *m, uint32_t pc, int32_t d) {
    if (!m->homes) return;
    m->slots = 0;
    for (uint32_t r = 0; r < m->nlocals; r++) {
        if (m->homes[r].kind == HOME_SLOT || (int32_t)r == d || !live_at(m, pc, r)) continue;
        slot_to_home(m, (int32_t)r, &m->homes[r]);
        if (r < 64) m->slots |= (uint64_t)1 << r;
    }
}
void ms_frame_back(Masm *m) {
    as_sub_ri(&m->a, BASER, VALUE_SIZE * (int32_t)(m->nlocals + MS_HEADER));
}
/* VM.stack_room is the clean part's end less ROOM_SLACK values: a frame
   that wants no more compares its base, r14, with it (native-frames.md,
   M4), one that wants more its base plus the rest */
void ms_room(Masm *m, uint32_t need, AsmLabel *slow) {
    if (need <= ROOM_SLACK) as_cmp_rm(&m->a, BASER, VMR, OFF(stack_room));
    else {
        as_lea(&m->a, R_S0, BASER, -1, 1, VALUE_SIZE * (int32_t)(need - ROOM_SLACK));
        as_cmp_rm(&m->a, R_S0, VMR, OFF(stack_room));
    }
    as_jcc(&m->a, CC_A, slow);
}
void ms_room_dynamic(Masm *m, int r, uint32_t above, AsmLabel *slow) {
    as_lea(&m->a, R_S0, BASER, r, VALUE_SIZE, VALUE_SIZE * ((int32_t)above - ROOM_SLACK));
    as_cmp_rm(&m->a, R_S0, VMR, OFF(stack_room));
    as_jcc(&m->a, CC_A, slow);
}
/* the same for the general path's cases shared by the calls of n arguments
   (item 24, emit.c: apply_shared): the room of r words (r may be rax) past
   the bytes in register above over the frame's base, a call's, or (above
   -1) past its base, a tail call's; to slow where there is none, which a
   general path in C claims (rax clobbered) */
void ms_room_shared(Masm *m, int r, int above, AsmLabel *slow) {
    as_lea(&m->a, R_S0, BASER, r, VALUE_SIZE, -VALUE_SIZE * ROOM_SLACK);
    if (above >= 0) as_add_rr(&m->a, R_S0, above);
    as_cmp_rm(&m->a, R_S0, VMR, OFF(stack_room));
    as_jcc(&m->a, CC_A, slow);
}
/* (the frame's need itself, less the slack, not clamped at the frame's
   base as ms_room's compare is: jit_h_grow claims the need, as the
   interpreter's ROOM does, rather than ROOM_SLACK values, so that the
   stack grows, and passes its limit, at the same calls -- lifting-limits
   M7) */
void ms_room_compared(Masm *m, int r, uint32_t need) {
    as_lea(&m->a, r, BASER, -1, 1, VALUE_SIZE * ((int32_t)need - ROOM_SLACK));
}
void ms_slot_end(Masm *m, int r, uint32_t k) { as_lea(&m->a, r, BASER, -1, 1, VALUE_SIZE * (int32_t)k); }
void ms_base_index(Masm *m, int r, uint32_t k) {
    as_mov_rr(&m->a, r, BASER);
    as_sub_rm(&m->a, r, VMR, OFF(stack));
    as_shr_ri(&m->a, r, VALUE_SHIFT);
    if (k) as_add_ri(&m->a, r, (int32_t)k);
}
void ms_reload_homes(Masm *m, uint32_t pc) {
    if (!m->homes) return;
#ifdef RUNE_JIT_CONV
    int ctx = m->conv_ctx;
    m->conv_ctx = 2;
#endif
    for (uint32_t r = 0; r < m->nlocals; r++)
        if (m->homes[r].kind != HOME_SLOT && live_at(m, pc, r)) slot_to_home(m, (int32_t)r, &m->homes[r]);
#ifdef RUNE_JIT_CONV
    m->conv_ctx = ctx;
#endif
}
/* an immediate by the section, whose word is the value: under RUNE_INT64
   an int or a word may be a box, and two boxes of one number are not one
   word */
int ms_immediate(const Masm *m, int32_t s) {
    if (!m->reps || (uint32_t)s >= m->nlocals) return 0;
    int rep = m->reps[s];
#ifdef RUNE_INT64
    return rep == REP_CHAR || rep == REP_CON0;
#else
    return rep == REP_INT || rep == REP_WORD || rep == REP_CHAR || rep == REP_CON0;
#endif
}
int ms_number(const Masm *m, int32_t s) {
    if (!m->reps || (uint32_t)s >= m->nlocals) return 0;
    if (m->reps[s] == REP_INT64) return T_INT64;
    if (m->reps[s] == REP_WORD64) return T_WORD64;
#ifdef RUNE_RAW_NUMS
    return m->reps[s] == REP_INT ? T_INT : m->reps[s] == REP_WORD ? T_WORD : 0;
#else
    return 0;
#endif
}
int ms_trusts(const Masm *m, int32_t s, int kind) {
    if (!m->reps || (uint32_t)s >= m->nlocals) return 0;
    int rep = m->reps[s];
    return rep == REP_PTR || (rep == REP_CON && kind == K_CON);
}
void ms_load_obj(Masm *m, int r, int32_t s, int kind, AsmLabel *unless) {
    m->nfields = UINT32_MAX;   /* an object of the program's, whose length the code tests */
    int role = ms_role(m, MR_PTRLD);
    const Home *h = ms_home(m, s);
    if (is_any_word(h)) as_mov_rr(&m->a, r, h->reg);   /* the home's (M7) */
    else as_ld64(&m->a, r, BASER, SLOT(s));
    if (!ms_trusts(m, s, kind)) {   /* tier 2: the section says so (M10) */
        ms_role(m, MR_TAG);
        as_test_ri(&m->a, r, 1);
        as_jcc(&m->a, CC_NE, unless);
        kind_is(m, r, kind, unless);
    }
    ms_role(m, role);
}
void ms_load_obj_tested(Masm *m, int r, int32_t s, int kind, AsmLabel *unless) {
    const uint8_t *reps = m->reps;
    m->reps = NULL;
    ms_load_obj(m, r, s, kind, unless);
    m->reps = reps;
}
void ms_load_kind(Masm *m, int r, int obj) { as_ld8(&m->a, r, obj, (int32_t)offsetof(Obj, kind)); }
/* ---- suspensions (value.h: K_THUNK, K_IND, obj_become_thunk,
   obj_blackhole, obj_become_ind's kind; docs/ir.md, Suspensions) ---- */
void ms_jump_if_immediate(Masm *m, int r, AsmLabel *to) {
    as_test_ri(&m->a, r, 1);
    as_jcc(&m->a, CC_NE, to);
}
void ms_set_kind(Masm *m, int obj, int kind, int r) {
    as_ld8(&m->a, r, obj, (int32_t)offsetof(Obj, kind));
    as_and_ri(&m->a, r, OBJ_RAW_BITS);
    as_or_ri(&m->a, r, kind);
    as_st8(&m->a, obj, (int32_t)offsetof(Obj, kind), r);
}
/* the contag's low byte, its high one being THUNK_UNEVALUATED's, on the
   JIT's machines, which are little-endian */
_Static_assert(THUNK_UNEVALUATED == 0 && THUNK_BLACKHOLE > 0 && THUNK_BLACKHOLE < 256,
               "a suspension goes under evaluation by the low byte of its contag");
void ms_blackhole(Masm *m, int obj) { as_st8i(&m->a, obj, (int32_t)offsetof(Obj, contag), THUNK_BLACKHOLE); }
void ms_load_state(Masm *m, int r, int obj) { as_ld8(&m->a, r, obj, (int32_t)offsetof(Obj, contag)); }
/* the header's first four bytes, which are the kind in the first, the
   collector's marks, none of which a suspension has but where RUNE_GC_BITS
   sets them, and the contag */
_Static_assert(offsetof(Obj, kind) == 0 && offsetof(Obj, contag) == 2 && THUNK_UNEVALUATED == 0, "a suspension's kind and state in one word");
void ms_unless_unentered(Masm *m, int obj, AsmLabel *to) {
#ifdef RUNE_GC_BITS
    as_ld32(&m->a, R_S0, obj, 0);
    as_and_ri(&m->a, R_S0, (int32_t)~((uint32_t)OBJ_GC_BITS << 8 * offsetof(Obj, pad)));
    as_cmp_ri(&m->a, R_S0, K_THUNK);
#else
    as_cmp32_mi(&m->a, obj, 0, K_THUNK);
#endif
    as_jcc(&m->a, CC_NE, to);
}
void ms_if_free_selector(Masm *m, int obj, int r, AsmLabel *to) {
    AsmLabel no; as_label_init(&no);
    ms_load_kind(m, r, obj);
    as_cmp_ri(&m->a, r, K_THUNK);
    as_jcc(&m->a, CC_NE, &no);
    ms_load_contag(m, r, obj);
    as_sub_ri(&m->a, r, THUNK_SELECTOR);
    as_cmp_ri(&m->a, r, THUNK_HELD - THUNK_SELECTOR);
    as_jcc(&m->a, CC_B, to);
    as_bind(&m->a, &no);
    as_label_free(&no);
}
void ms_need_plain_thunks(Masm *m, AsmLabel *slow) {
    as_cmp32_mi(&m->a, VMR, OFF(view.thunks), 0);
    as_jcc(&m->a, CC_NE, slow);
}
void ms_own_thunk(Masm *m, int obj, int r, int r2) {
    ms_blackhole(m, obj);
    as_mov_ri(&m->a, r, (int64_t)THUNK_NOBODY);
    as_ld64(&m->a, r2, VMR, OFF(fiber));
    as_or_rr(&m->a, r, r2);
    as_st64(&m->a, obj, (int32_t)FIELD_OFF(0), r);
}
/* ---- the same of several workers (value.h, obj_claim, obj_settles), whose
   stores no other of the machine's passes (x86-64) ---- */
void ms_claim(Masm *m, int obj, int r, AsmLabel *unclaimed) {
#if RUNE_SHARES != 2   /* (a measuring build's: vm.h) */
    as_mov_ri(&m->a, R_S0, THUNK_UNEVALUATED);
    as_mov_ri(&m->a, r, THUNK_UNEVALUATED | THUNK_HELD);
    as_cas16_mr(&m->a, obj, (int32_t)offsetof(Obj, contag), r);
    as_jcc(&m->a, CC_NE, unclaimed);
#else
    (void)m; (void)obj; (void)r; (void)unclaimed;
#endif
}
void ms_claim_selector(Masm *m, int obj, int r, AsmLabel *claimed) {
    AsmLabel no; as_label_init(&no);
    as_lea(&m->a, r, R_S0, -1, 1, -THUNK_SELECTOR);
    as_cmp_ri(&m->a, r, THUNK_HELD - THUNK_SELECTOR);
    as_jcc(&m->a, CC_AE, &no);
    as_lea(&m->a, r, R_S0, -1, 1, THUNK_HELD);
    as_cas16_mr(&m->a, obj, (int32_t)offsetof(Obj, contag), r);
    as_jcc(&m->a, CC_E, claimed);
    as_bind(&m->a, &no);
    as_label_free(&no);
}
void ms_own_claimed(Masm *m, int obj, int r) {
    as_ld64(&m->a, r, VMR, OFF(names));
    as_st64(&m->a, obj, (int32_t)FIELD_OFF(0), r);
    as_mov_ri(&m->a, r, THUNK_BLACKHOLE);
    as_st16(&m->a, obj, (int32_t)offsetof(Obj, contag), r);
}
_Static_assert((THUNK_WAITED & 255) == 0 && THUNK_WAITED >> 8 < 256, "what ms_settles tests is in the contag's high byte");
void ms_settles(Masm *m, int obj, AsmLabel *waited) {
    as_st8i(&m->a, obj, (int32_t)offsetof(Obj, contag), THUNK_UPDATED);
    as_test8_mi(&m->a, obj, (int32_t)offsetof(Obj, contag) + 1, THUNK_WAITED >> 8);
    as_jcc(&m->a, CC_NE, waited);
}
/* to slow where the object in obj is not one of the first [VM + size] bytes of the nursery; r is clobbered */
static void need_young(Masm *m, int obj, int r, int32_t size, AsmLabel *slow) {
    as_mov_rr(&m->a, r, obj);
    as_sub_rm(&m->a, r, VMR, OFF(view.young_from));
    as_cmp_rm(&m->a, r, VMR, size);
    as_jcc(&m->a, CC_AE, slow);
}
void ms_need_young_thunk(Masm *m, int obj, int r, AsmLabel *slow) { need_young(m, obj, r, OFF(view.young_thunks), slow); }
void ms_need_owned_thunks(Masm *m, AsmLabel *slow) {
    as_cmp32_mi(&m->a, VMR, OFF(view.thunks), THUNKS_OWNED | THUNKS_MARKING);
    as_jcc(&m->a, CC_NE, slow);
    as_cmp32_mi(&m->a, VMR, OFF(view.marking), MARKING_LOGS);
    as_jcc(&m->a, CC_NE, slow);
}
/* What a suspension captured, but for the immediates, in the log (vm.h, gc_blackholes, whose order is the same): before the
   name and the state that its BLACKHOLE writes, since who finds that state follows none of its fields (obj_scanned_fields) and has
   to find in the log what they held; x86-64 lets no store pass an earlier one. Its claim, at the ENTER, came before and
   lets go of nothing: a suspension that is held is followed as one that is not, and no other worker may let go of what it
   captured. So a stop between the claim and here, as where the call of the ENTER came to compile the suspension's code,
   finds the fields followed and nothing in the log. None falls between here and the state, there being no poll and no
   call of C between them (slow is a BLACKHOLE of its own from its start), and one after it finds none followed and every
   one in the log. */
void ms_log_captures(Masm *m, int obj, AsmLabel *slow) {
    enum { I = R_S1, USED = R_S2, V = R_S3, AT = R_S6 };
    AsmLabel next, done, more; as_label_init(&next); as_label_init(&done); as_label_init(&more);
    ms_load_len(m, I, obj);
    as_ld64(&m->a, USED, VMR, OFF(log_used));
    as_lea(&m->a, V, I, USED, 1, 0);
    as_cmp_ri(&m->a, V, LOG_WORDS);
    as_jcc(&m->a, CC_A, slow);   /* (as if field 0, the function's index, were one of them) */
    as_sub_ri(&m->a, I, 1);
    as_jcc(&m->a, CC_E, &done);
    as_bind(&m->a, &more);
    as_ld64x(&m->a, V, obj, I, VALUE_SIZE, FIELD_OFF(0));
    ms_jump_if_immediate(m, V, &next);
    as_lea(&m->a, AT, VMR, USED, VALUE_SIZE, OFF(log));
    as_st64(&m->a, AT, 0, V);
    as_add_ri(&m->a, USED, 1);
    as_bind(&m->a, &next);
    as_sub_ri(&m->a, I, 1);
    as_jcc(&m->a, CC_NE, &more);
    as_st64(&m->a, VMR, OFF(log_used), USED);
    as_bind(&m->a, &done);
    as_label_free(&next); as_label_free(&done); as_label_free(&more);
}
_Static_assert(THUNK_WAITS == (Value)1 << 62, "what ms_if_waited tests");
void ms_if_waited(Masm *m, int obj, int r, AsmLabel *to) {
    as_ld64(&m->a, r, obj, (int32_t)FIELD_OFF(0));
    as_shr_ri(&m->a, r, 62);
    as_test_ri(&m->a, r, 1);
    as_jcc(&m->a, CC_NE, to);
}
/* a selector's state the same way (thunk_selector, D17's C): below 256 */
_Static_assert(THUNK_SELECTOR > THUNK_BLACKHOLE && THUNK_SELECTOR < 256, "a selector's state is the low byte of its contag");
void ms_set_selector(Masm *m, int obj, int r) { as_st8(&m->a, obj, (int32_t)offsetof(Obj, contag), r); }
/* `=` in line (masm.h): values_equal's answers that need no walk. A
   string's bytes are compared a word at a time, its last word's bytes past
   the length -- the high ones on the JIT's machines, which are
   little-endian -- shifted out of the difference, since nothing says what
   they hold; a string of n bytes has a payload of n rounded up to 8, so
   that every word read is the string's own. */
void ms_equal_heap(Masm *m, int a, int b, AsmLabel *yes, AsmLabel *no, AsmLabel *walk) {
    enum { KA = R_S2, KB = R_S3 };
    if (a != R_S0 || b != R_S1) bug("ms_equal_heap: the words are not in R_S0 and R_S1", a, b);
    AsmLabel differ, strings;
    as_label_init(&differ); as_label_init(&strings);
    as_mov_rr(&m->a, KA, a);
    as_xor_rr(&m->a, KA, b);
    as_test_ri(&m->a, KA, 1);
    as_jcc(&m->a, CC_NE, no);                    /* an immediate against a pointer */
    as_cmp_rr(&m->a, a, b);
    as_jcc(&m->a, CC_NE, &differ);
    ms_load_kind(m, KA, a);                      /* a pointer against itself: equal, but for a real's box (a NaN) */
    as_cmp_ri(&m->a, KA, K_REAL);
    as_jcc(&m->a, CC_E, walk);
    as_jmp(&m->a, yes);
    as_bind(&m->a, &differ);
    ms_load_kind(m, KA, a);
    ms_load_kind(m, KB, b);
    as_cmp_rr(&m->a, KA, KB);
    as_jcc(&m->a, CC_NE, no);                    /* of different kinds */
    as_cmp_ri(&m->a, KA, K_STRING);
    as_jcc(&m->a, CC_E, &strings);
    static const int identity[] = { K_REF, K_ARRAY, K_BYTES, K_REALS };   /* equal by their address alone */
    for (size_t i = 0; i < sizeof identity / sizeof identity[0]; i++) {
        as_cmp_ri(&m->a, KA, identity[i]);
        as_jcc(&m->a, CC_E, no);
    }
    as_cmp_ri(&m->a, KA, K_BOX);
    as_jcc(&m->a, CC_NE, walk);
    as_ld64(&m->a, KA, a, (int32_t)sizeof(Obj));   /* two boxes of numbers: their bits */
    as_cmp_rm(&m->a, KA, b, (int32_t)sizeof(Obj));
    as_jcc(&m->a, CC_E, yes);
    as_jmp(&m->a, no);
    as_bind(&m->a, &strings);
    ms_string_equal(m, a, b, yes, no, walk);
    as_label_free(&differ); as_label_free(&strings);
}
void ms_string_equal(Masm *m, int a, int b, AsmLabel *yes, AsmLabel *no, AsmLabel *escape) {
    enum { KA = R_S2, KB = R_S3, T = R_S6 };
    if (a != R_S0 || b != R_S1) bug("ms_string_equal: the strings are not in R_S0 and R_S1", a, b);
    AsmLabel loop, last, rare;
    as_label_init(&loop); as_label_init(&last); as_label_init(&rare);
    /* the lengths sign-extended: one test then finds two empty strings and
       lengths of 2^31 or more, among them the escape's (value.h), which C
       compares, in as many instructions as the empty strings' alone */
    as_ld32s(&m->a, KA, a, (int32_t)offsetof(Obj, len));
    as_ld32s(&m->a, KB, b, (int32_t)offsetof(Obj, len));
    as_cmp_rr(&m->a, KA, KB);
    as_jcc(&m->a, CC_NE, no);
    as_test_rr(&m->a, KA, KA);
    as_jcc(&m->a, CC_LE, &rare);
#if LEN_ESCAPE != UINT32_C(0xFFFFFFFF)
    /* the escape's test VMs (value.h), where it is below 2^31 */
    as_cmp_ri(&m->a, KA, (int32_t)LEN_ESCAPE);
    as_jcc(&m->a, CC_AE, escape);
#endif
    as_bind(&m->a, &loop);
    as_ld64(&m->a, KB, a, (int32_t)sizeof(Obj));
    as_ld64(&m->a, T, b, (int32_t)sizeof(Obj));
    as_xor_rr(&m->a, KB, T);
    as_cmp_ri(&m->a, KA, 8);
    as_jcc(&m->a, CC_BE, &last);
    as_test_rr(&m->a, KB, KB);
    as_jcc(&m->a, CC_NE, no);
    as_add_ri(&m->a, a, 8);
    as_add_ri(&m->a, b, 8);
    as_sub_ri(&m->a, KA, 8);
    as_jmp(&m->a, &loop);
    as_bind(&m->a, &last);
    /* the difference of the last word, of which KA bytes (1 to 8) count:
       the others shifted out, by 64 - 8 KA */
    as_shl_ri(&m->a, KA, 3);
    as_mov_ri(&m->a, R_S1, 64);
    as_sub_rr(&m->a, R_S1, KA);
    as_shl_rr(&m->a, KB);
    as_test_rr(&m->a, KB, KB);
    as_jcc(&m->a, CC_E, yes);
    as_jmp(&m->a, no);
    as_bind(&m->a, &rare);
    as_test_rr(&m->a, KA, KA);
    as_jcc(&m->a, CC_E, yes);                    /* two empty strings */
    as_jmp(&m->a, escape);
    as_label_free(&loop); as_label_free(&last); as_label_free(&rare);
}
/* the order of two short strings in line (masm.h): str_cmp's, on the
   bytes as unsigned (runtime/prims.c) */
void ms_string_order_short(Masm *m, AsmLabel *longer) {
    enum { SA = R_S0, SB = R_S2, LA = R_S3, LB = R_S6, N = R_S1 };
    AsmLabel min, lengths, done;
    as_label_init(&min); as_label_init(&lengths); as_label_init(&done);
    as_ld32(&m->a, LA, SA, (int32_t)offsetof(Obj, len));
    as_ld32(&m->a, LB, SB, (int32_t)offsetof(Obj, len));
    as_mov_rr(&m->a, N, LA);
    as_cmp_rr(&m->a, LA, LB);
    as_jcc(&m->a, CC_BE, &min);
    as_mov_rr(&m->a, N, LB);
    as_bind(&m->a, &min);
    as_cmp_ri(&m->a, N, 8);
    as_jcc(&m->a, CC_A, longer);
    as_test_rr(&m->a, N, N);
    as_jcc(&m->a, CC_E, &lengths);               /* one is empty */
    as_ld64(&m->a, SA, SA, (int32_t)sizeof(Obj));
    as_ld64(&m->a, SB, SB, (int32_t)sizeof(Obj));
    as_bswap(&m->a, SA);
    as_bswap(&m->a, SB);
    as_shl_ri(&m->a, N, 3);                      /* the bytes past the shorter's length shifted out: by 64 - 8 N */
    as_neg(&m->a, N);
    as_add_ri(&m->a, N, 64);
    as_shr_rr(&m->a, SA);
    as_shr_rr(&m->a, SB);
    as_cmp_rr(&m->a, SA, SB);
    as_jcc(&m->a, CC_NE, &done);
    as_bind(&m->a, &lengths);
    as_cmp_rr(&m->a, LA, LB);                    /* the same bytes: the shorter first */
    as_bind(&m->a, &done);
    as_label_free(&min); as_label_free(&lengths); as_label_free(&done);
}

/* what the section says register s holds, at tier 2 (M8 of
   docs/plans/jit.md); REP_ANY at tier 1 and past the section */
static int rep_of(const Masm *m, int32_t s) {
    return m->reps && s >= 0 && (uint32_t)s < m->nlocals ? m->reps[s] : REP_ANY;
}

/* a nullary constructor's tag is its immediate; one with an argument's is
   in the object's header */
/* the same of the word in register r, a constructor's whatever it holds
   (the native back end's, M13): r := the tag */
void ms_tag_of_con_reg(Masm *m, int r) {
    AsmLabel ptr, done;
    as_label_init(&ptr); as_label_init(&done);
    as_test_ri(&m->a, r, 1);
    as_jcc(&m->a, CC_E, &ptr);
    as_sar_ri(&m->a, r, 1);
    as_jmp(&m->a, &done);
    as_bind(&m->a, &ptr);
    as_ld16(&m->a, r, r, (int32_t)offsetof(Obj, contag));
    as_bind(&m->a, &done);
    as_label_free(&ptr); as_label_free(&done);
}
void ms_load_tag_of_con(Masm *m, int r, int32_t s, AsmLabel *unless) {
    const Home *h = ms_home(m, s);
    if (h && !is_any_word(h)) { as_mov_rr(&m->a, r, h->reg); as_sar_ri(&m->a, r, 1); return; }   /* a nullary constructor */
    /* tier 2 (native-frames.md, M2): a datatype of nullary constructors
       alone is its immediate wherever it is; one whose constructors all
       carry a value is a pointer to a constructor, which the section
       vouches for, so that its word need not be tested */
    if (rep_of(m, s) == REP_CON0) { as_ld64(&m->a, r, BASER, SLOT(s)); as_sar_ri(&m->a, r, 1); return; }
    if (rep_of(m, s) == REP_PTR) { as_ld16(&m->a, r, h ? h->reg : (as_ld64(&m->a, r, BASER, SLOT(s)), r), (int32_t)offsetof(Obj, contag)); return; }
    AsmLabel ptr, done;
    as_label_init(&ptr); as_label_init(&done);
    if (h) as_mov_rr(&m->a, r, h->reg); else as_ld64(&m->a, r, BASER, SLOT(s));
    as_test_ri(&m->a, r, 1);
    as_jcc(&m->a, CC_E, &ptr);
    as_sar_ri(&m->a, r, 1);
    as_jmp(&m->a, &done);
    as_bind(&m->a, &ptr);
    /* not nullary: a pointer to a constructor, which the section
       vouches for at tier 2 (M10); else tested */
    int trusted = m->reps && (uint32_t)s < m->nlocals && m->reps[s] == REP_CON;
    if (!trusted) kind_is(m, r, K_CON, unless);
    as_ld16(&m->a, r, r, (int32_t)offsetof(Obj, contag));
    as_bind(&m->a, &done);
    as_label_free(&ptr); as_label_free(&done);
}

/* JUMPIFNOTTAG: to target unless R(s) is a value of the constructor of tag
   c. At tier 2 by what the section says of s (native-frames.md, M2): a
   nullary constructor's word compared with c's; a pointer's tag compared
   without its word tested; a word that may be either tested for its low
   bit and then compared, as the immediate it is or by its object's tag,
   with no kind tested (the section vouches for a constructor). Else the
   tag made as ms_load_tag_of_con makes it, and compared. R_S0 clobbered. */
void ms_jump_unless_tag(Masm *m, int32_t s, int32_t c, AsmLabel *target, AsmLabel *unless) {
    const Home *h = ms_home(m, s);
    int rep = rep_of(m, s);
    int64_t w = IMM(c);
    int small = w <= INT32_MAX;   /* c's word an immediate of the compare (else the tag made, then compared) */
    if (small && ((h && !is_any_word(h)) || rep == REP_CON0)) {
        if (h) as_cmp_ri(&m->a, h->reg, (int32_t)w); else as_cmp_mi(&m->a, BASER, SLOT(s), (int32_t)w);
        as_jcc(&m->a, CC_NE, target);
        return;
    }
    if (small && rep == REP_CON) {
        AsmLabel imm, done; as_label_init(&imm); as_label_init(&done);
        int r = h ? h->reg : R_S0;
        if (!h) as_ld64(&m->a, R_S0, BASER, SLOT(s));
        as_test_ri(&m->a, r, 1);
        as_jcc(&m->a, CC_NE, &imm);
        as_ld16(&m->a, R_S0, r, (int32_t)offsetof(Obj, contag));
        as_cmp_ri(&m->a, R_S0, c);
        as_jcc(&m->a, CC_NE, target);
        as_jmp(&m->a, &done);
        as_bind(&m->a, &imm);
        as_cmp_ri(&m->a, r, (int32_t)w);
        as_jcc(&m->a, CC_NE, target);
        as_bind(&m->a, &done);
        as_label_free(&imm); as_label_free(&done);
        return;
    }
    ms_load_tag_of_con(m, R_S0, s, unless);
    as_cmp_ri(&m->a, R_S0, c);
    as_jcc(&m->a, CC_NE, target);
}

/* ---- the VM ---- */
/* Compiled code keeps its frame in r14 alone -- a call and a return
   touch neither VM.fp nor VM.func -- and tells the VM at every sync, on
   the way into the interpreter and in the stubs: C's VM.fp, the frame's
   base as an index into the stack, and VM.func are the truth only there,
   and after a call into C r14 is made from VM.fp again (ms_reload). */
/* the registers live at pc, the instruction's entry, and the frame, for a
   collection the call into C may make: VM.top_live (M6); R_S0 clobbered */
static void store_top_live(Masm *m, uint32_t pc) {
    if (!m->sync_live) return;
    as_mov_ri(&m->a, R_S0, (int64_t)m->sync_live[pc - m->from]);
    as_st64(&m->a, VMR, OFF(top_live), R_S0);
    as_st64(&m->a, VMR, OFF(top_frame), BASER);
}
/* vm->fp := r14's frame's base, vm->func := the function, and vm->sp :=
   the base plus k; R_S0 clobbered */
void ms_store_fp(Masm *m, uint32_t k) {
    ms_base_index(m, R_S0, 0);
    as_st64(&m->a, VMR, OFF(fp), R_S0);
    if (k) as_add_ri(&m->a, R_S0, (int32_t)k);
    as_st64(&m->a, VMR, OFF(sp), R_S0);
    as_st32i(&m->a, VMR, OFF(func), (int32_t)m->func);
}
void ms_sync(Masm *m, uint32_t pc, int pushed) {
    int role = ms_role(m, MR_SYNC);
    writeback(m, m->cur_pc, pushed);
    m->sync_pc = pc;
    as_st32i(&m->a, VMR, OFF(pc), (int32_t)pc);
    ms_store_fp(m, m->nlocals + (uint32_t)pushed);
    store_count(m);
    store_top_live(m, m->cur_pc);
    store_alloc(m);
    if (m->verify) {   /* for the check after the call (ms_reload, M7) */
        as_ld64(&m->a, R_S0, VMR, OFF(shared));
        as_ld64(&m->a, R_S0, R_S0, SHARED_OFF(gc_count));
        as_st64(&m->a, VMR, OFF(verify_gc), R_S0);
        as_st64(&m->a, VMR, OFF(verify_frame), BASER);
    }
    ms_role(m, role);
}
/* the frame's registers from the VM, and no home (masm.h) */
void ms_reload_frame(Masm *m) {
    int role = ms_role(m, MR_SYNC);
    m->nfields = UINT32_MAX;
    as_ld64(&m->a, BASER, VMR, OFF(fp));
    as_shl_ri(&m->a, BASER, VALUE_SHIFT);
    as_add_rm(&m->a, BASER, VMR, OFF(stack));   /* the stack itself has no register: only this wants it */
    reload_alloc(m);
    ms_role(m, role);
}
/* those and the homes: after a call into C, which may have moved the
   stack, and only where the function's frame is the VM's still: a home is
   loaded from its slot, and a real's or a number's read through what it
   finds there. After a helper that may have raised, or entered a function,
   the answer is tested first. */
void ms_reload(Masm *m) {
    int role = ms_role(m, MR_SYNC);
    ms_reload_frame(m);
    /* the homes live at the instruction's entry (the call clobbered them)
       and at its end (the helper may have written the slot of the one it
       defines) */
    /* --gc-verify and --gc-stress (M7): where the code synced before the call, its frame
       is the VM's still and no collection ran, the homes C kept that are
       live at the instruction's entry -- but the one it defines -- agree
       with their slots: a pointer's home too, before it is loaded again
       below. A home that does not is a fatal error. */
    if (m->homes && m->verify && m->home_fails) {
        AsmLabel skip; as_label_init(&skip);
        as_ld64(&m->a, R_S2, VMR, OFF(shared));
        as_ld64(&m->a, R_S2, R_S2, SHARED_OFF(gc_count));
        as_cmp_rm(&m->a, R_S2, VMR, OFF(verify_gc));
        as_jcc(&m->a, CC_NE, &skip);
        as_cmp_rm(&m->a, BASER, VMR, OFF(verify_frame));
        as_jcc(&m->a, CC_NE, &skip);
        for (uint32_t r = 0; r < m->nlocals; r++) {
            const Home *h = &m->homes[r];
            if (h->kind != HOME_GPR || is_raw_gpr(h) || !live_at(m, m->cur_pc, r) || !kept(m, h) || ((m->cur_def >> r) & 1)) continue;
            as_cmp_rm(&m->a, h->reg, BASER, SLOT(r));
            as_jcc(&m->a, CC_NE, m->home_fails(m, r));
        }
        as_bind(&m->a, &skip);
        as_label_free(&skip);
        as_st64i(&m->a, VMR, OFF(verify_gc), -1);   /* until the next sync: a collection count never reached */
    }
    if (m->homes) {
        /* Two registers that are never live together may have one home
           (compile.c): the ones live at the entry have theirs, and of the
           others the one the instruction defines has one that none of
           those has; a register live at sync_pc alone that is neither --
           sync_pc is no successor of a jump -- is not loaded over them.
           A home that C keeps still holds its register, unless that is
           the one the instruction defines, whose slot the helper may
           have written, or a box the collection may have moved
           (may_move). */
        uint64_t taken = 0;
        for (uint32_t r = 0; r < m->nlocals; r++)
            if (m->homes[r].kind != HOME_SLOT && live_at(m, m->cur_pc, r)) {
                taken |= home_bit(&m->homes[r]);
                if (kept(m, &m->homes[r]) && !may_move(&m->homes[r]) && !((m->cur_def >> r) & 1)) continue;
                slot_to_home(m, (int32_t)r, &m->homes[r]);
            }
        for (uint32_t r = 0; r < m->nlocals; r++)
            if (m->homes[r].kind != HOME_SLOT && !live_at(m, m->cur_pc, r) && live_at(m, m->sync_pc, r)
                && !(taken & home_bit(&m->homes[r]))) {
                taken |= home_bit(&m->homes[r]);
                slot_to_home(m, (int32_t)r, &m->homes[r]);
            }
    }
    ms_role(m, role);
}
void ms_call_lean(Masm *m, MsHelper helper) {
    ms_call(m, helper);
    ms_reload_clobbered(m, m->cur_pc);
}
/* the helper's trampoline, where it has one and the code can reach it */
static const void *trampoline(const Masm *m, uint64_t at) {
    if (!m->placed || !m->tramp_from) return NULL;
    for (uint32_t i = ms_tramp_slot(at, m->tramp_mask); m->tramp_from[i]; i = (i + 1) & m->tramp_mask)
        if (m->tramp_from[i] == at) return m->tramp_to[i];
    return NULL;
}
/* A call into C, the VM its first argument: through the helper's
   trampoline in the code's region, which moves the VM, a direct call of
   five bytes (or one bl), where it has one; else the move, the address
   in a register and an indirect call (as_call_c) */
void ms_call(Masm *m, MsHelper helper) {
    uint64_t at = 0; /* ISO C has no cast for function-pointer bits. */
    if (sizeof helper > sizeof at) abort();
    memcpy(&at, &helper, sizeof helper);
    const void *t = trampoline(m, at);
    if (t) { as_call_to(&m->a, t); return; }
    as_mov_rr(&m->a, ms_arg(m, 0), VMR);
    as_call_c(&m->a, m->win, at);
}
/* lea, not add: the flags of a comparison just made live through it to
   the branch after (emit.c, a fused compare and branch, M7) */
void ms_count(Masm *m, uint32_t k) {
    if (!k) return;
#ifdef RUNE_ALLOC_RUNS
    m->run_seq++;
#endif
    int role = ms_role(m, MR_COUNT);
    as_lea(&m->a, COUNTR, COUNTR, -1, 1, (int32_t)k);
    ms_role(m, role);
}
void ms_exit(Masm *m, uint32_t pc, uint32_t remaining, int code) {
    ms_writeback(m, pc);
    as_st32i(&m->a, VMR, OFF(pc), (int32_t)pc);
    ms_store_fp(m, m->nlocals);
    store_alloc(m);
    as_lea(&m->a, R_S0, COUNTR, -1, 1, -(int32_t)remaining);
    as_st64(&m->a, VMR, OFF(instructions), R_S0);
    ms_handback(m, code);
}
void ms_handback(Masm *m, int code) {
    as_mov_ri(&m->a, R_S0, code);
    ms_handback_rax(m);
}
void ms_handback_rax(Masm *m) {
    if (m->placed) { as_jmp_to(&m->a, m->leave); return; }   /* the leave stub is at the region's start, in reach */
    as_mov_ri(&m->a, R_S6, (int64_t)(intptr_t)m->leave);
    as_jmp_r(&m->a, R_S6);
}

/* ---- the heap ---- */
#ifdef RUNE_ALLOC_RUNS
uint64_t jit_alloc_runs[2];
#endif
void ms_alloc(Masm *m, int kind, int contag, uint32_t n, AsmLabel *slow) {
    uint32_t size = (uint32_t)obj_size_of(kind, n);
    int role = ms_role(m, MR_ALLOC);
#ifdef RUNE_ALLOC_RUNS
    /* a measuring build's (native-frames.md, M8): the inline allocations,
       and the runs that make one -- counted at their first -- which a count
       of objects per run would add to once */
    as_count(&m->a, &jit_alloc_runs[0]);
    if (m->alloc_seq != m->run_seq) { m->alloc_seq = m->run_seq; as_count(&m->a, &jit_alloc_runs[1]); }
#endif
    if (m->alloc_reg) {
        as_mov_rr(&m->a, R_S0, BASEI);
        as_add_ri(&m->a, BASEI, (int32_t)size);
        as_cmp_rm(&m->a, BASEI, VMR, OFF(alloc_limit));
        as_jcc(&m->a, CC_A, slow);
        as_add_mi(&m->a, VMR, OFF(objects_allocated), 1);
        as_st32i(&m->a, R_S0, 0, (int32_t)((uint32_t)kind | ((uint32_t)contag << 16)));
        as_st32i(&m->a, R_S0, 4, (int32_t)n);
        m->nfields = n;
        ms_role(m, role);
        return;
    }
    as_cmp_mi(&m->a, VMR, OFF(gc_stress), 0);
    as_jcc(&m->a, CC_NE, slow);
    as_ld64(&m->a, R_S0, VMR, OFF(alloc.used));
    as_lea(&m->a, R_S1, R_S0, -1, 1, (int32_t)size);
    as_cmp_rm(&m->a, R_S1, VMR, OFF(alloc.size));
    as_jcc(&m->a, CC_A, slow);
    as_st64(&m->a, VMR, OFF(alloc.used), R_S1);
    as_add_mi(&m->a, VMR, OFF(bytes_allocated), (int32_t)size);
    as_add_mi(&m->a, VMR, OFF(objects_allocated), 1);
    as_add_rm(&m->a, R_S0, VMR, OFF(alloc.from));
    /* the header: kind, pad 0, contag; then len */
    as_st32i(&m->a, R_S0, 0, (int32_t)((uint32_t)kind | ((uint32_t)contag << 16)));
    as_st32i(&m->a, R_S0, 4, (int32_t)n);
    m->nfields = n;
    ms_role(m, role);
}
void ms_alloc_undo(Masm *m, int kind, uint32_t n) {
    if (m->alloc_reg) as_sub_ri(&m->a, BASEI, (int32_t)obj_size_of(kind, n));
}
void ms_alloc_dynamic(Masm *m, int kind, int len, int size, AsmLabel *slow) {
    int role = ms_role(m, MR_ALLOC);
    if (m->alloc_reg) {
        AsmLabel undo, done; as_label_init(&undo); as_label_init(&done);
        as_mov_rr(&m->a, R_S0, BASEI);
        as_add_rr(&m->a, BASEI, size);
        as_cmp_rm(&m->a, BASEI, VMR, OFF(alloc_limit));
        as_jcc(&m->a, CC_A, &undo);
        as_add_mi(&m->a, VMR, OFF(objects_allocated), 1);
        as_jmp(&m->a, &done);
        as_bind(&m->a, &undo);
        as_sub_rr(&m->a, BASEI, size);
        as_jmp(&m->a, slow);
        as_bind(&m->a, &done);
        as_label_free(&undo); as_label_free(&done);
    } else {
        as_cmp_mi(&m->a, VMR, OFF(gc_stress), 0);
        as_jcc(&m->a, CC_NE, slow);
        as_ld64(&m->a, R_S0, VMR, OFF(alloc.used));
        as_lea(&m->a, R_S1, R_S0, size, 1, 0);
        as_cmp_rm(&m->a, R_S1, VMR, OFF(alloc.size));
        as_jcc(&m->a, CC_A, slow);
        as_st64(&m->a, VMR, OFF(alloc.used), R_S1);
        as_add_rm_to_mem(&m->a, VMR, OFF(bytes_allocated), size);
        as_add_mi(&m->a, VMR, OFF(objects_allocated), 1);
        as_add_rm(&m->a, R_S0, VMR, OFF(alloc.from));
    }
    as_st32i(&m->a, R_S0, (int32_t)offsetof(Obj, kind), (int32_t)(uint32_t)kind);
    as_st32(&m->a, R_S0, (int32_t)offsetof(Obj, len), len);
    m->nfields = UINT32_MAX;
    ms_role(m, role);
}
/* What D15 C's cases in compiled code do to a partial application
   (emit.c, apply_fast): an object's layout is masm.c's alone. */
void ms_store_field_reg(Masm *m, int obj, uint32_t i, int r) {
    if (i >= m->nfields) bug("a field the object does not have", i, m->nfields);
    as_st64(&m->a, obj, FIELD_OFF(i), r);
}
void ms_field_address(Masm *m, int rd, int obj, uint32_t i) { as_lea(&m->a, rd, obj, -1, 1, FIELD_OFF(i)); }
/* the i-th value from at, where ms_field_address or a frame's base put it,
   := the word in r: a fresh object's fields past what it holds, or a
   callee's registers (item 24's shared cases, emit.c) */
void ms_store_word_at(Masm *m, int at, uint32_t i, int r) { as_st64(&m->a, at, VALUE_SIZE * (int32_t)i, r); }
void ms_object_size(Masm *m, int r) {
    as_shl_ri(&m->a, r, VALUE_SHIFT);
    as_add_ri(&m->a, r, (int32_t)sizeof(Obj));
}
void ms_set_kind_contag(Masm *m, int obj, int kind, int r) {
    as_shl_ri(&m->a, r, 16);
    as_or_ri(&m->a, r, kind);
    as_st32(&m->a, obj, (int32_t)offsetof(Obj, kind), r);
}
void ms_copy_words(Masm *m, int src, int dst, int end, int tmp) {
    AsmLabel loop, done; as_label_init(&loop); as_label_init(&done);
    as_bind(&m->a, &loop);
    as_cmp_rr(&m->a, src, end);
    as_jcc(&m->a, CC_AE, &done);
    as_ld64(&m->a, tmp, src, 0);
    as_st64(&m->a, dst, 0, tmp);
    as_add_ri(&m->a, src, VALUE_SIZE);
    as_add_ri(&m->a, dst, VALUE_SIZE);
    as_jmp(&m->a, &loop);
    as_bind(&m->a, &done);
    as_label_free(&loop); as_label_free(&done);
}
void ms_store_field(Masm *m, int obj, uint32_t i, int32_t s) {
    if (i >= m->nfields) bug("a field the object does not have", i, m->nfields);
    ms_store_value(m, obj, FIELD_OFF(i), s);
}
void ms_load_field(Masm *m, int32_t d, int obj, uint32_t i) {
    ms_load_value(m, d, obj, FIELD_OFF(i));
}
void ms_load_len(Masm *m, int r, int obj) { as_ld32(&m->a, r, obj, (int32_t)offsetof(Obj, len)); }
void ms_load_length(Masm *m, int r, int obj, AsmLabel *escape) {
    as_cmp32_mi(&m->a, obj, (int32_t)offsetof(Obj, len), (int32_t)LEN_ESCAPE);
    as_jcc(&m->a, CC_E, escape);
    ms_load_len(m, r, obj);
}
void ms_check_len(Masm *m, int obj, uint32_t n, AsmLabel *unless) {
    as_cmp32_mi(&m->a, obj, (int32_t)offsetof(Obj, len), (int32_t)n);
    as_jcc(&m->a, CC_NE, unless);
}
void ms_load_contag(Masm *m, int r, int obj) { as_ld16(&m->a, r, obj, (int32_t)offsetof(Obj, contag)); }
void ms_need_len(Masm *m, int obj, uint32_t n, AsmLabel *unless) {
    as_cmp32_mi(&m->a, obj, (int32_t)offsetof(Obj, len), (int32_t)n);
    as_jcc(&m->a, CC_BE, unless);
}
/* THE BARRIER, in compiled code: a store into an object that exists is
   this one operation, the store and what it does beside it (value.h,
   BARRIER), so that the barrier has what C's has -- the object, the field
   and the value. After the store, as vm.h's gc_barrier: where the value is
   a pointer into the nursery (alloc's room) and the object is not in it,
   the field's card in the object's chunk is marked, the card's block
   dirty, and the chunk's summary set (runtime/gc/gc.h, gc_remember). The
   chunk is the object's address masked; its cards are at the offset its
   header's cards_at holds, its dirty bytes at the one its first word holds
   (64 bits each: a huge chunk's tables follow its object, at any size).
   Under RUNE_BARRIER_CARDS the measuring
   table's card is marked too. R_S2, R_S3 and R_S6 are clobbered. The
   value is tested in the register val that is stored, and never read back
   from the field, where another worker may have stored a value of its own
   by then, whose card is that worker's to mark (the concurrent-runtime
   roadmap, D38); so the barrier may come before the store as well
   (ms_exchange_field). val may be R_S2, not the other two. */
static void barrier_of(Masm *m, int obj, int at, int32_t off, int val) {
    enum { S = R_S2, T = R_S3, U = R_S6 };
    AsmLabel done; as_label_init(&done);
#ifdef RUNE_BARRIER_CARDS
    as_lea(&m->a, U, at, -1, 1, off);   /* (U, since val may be S) */
    as_shr_ri(&m->a, U, CARD_SHIFT);
    as_and_ri(&m->a, U, (int32_t)(CARD_COUNT - 1));
    as_ld64(&m->a, T, VMR, OFF(shared));
    as_add_rm(&m->a, U, T, SHARED_OFF(jit_cards));
    as_st8i(&m->a, U, 0, 1);
#endif
    as_test_ri(&m->a, val, 1);
    as_jcc(&m->a, CC_NE, &done);                 /* an immediate */
    if (val != S) as_mov_rr(&m->a, S, val);
    as_ld64(&m->a, U, VMR, OFF(view.young_from));
    as_sub_rr(&m->a, S, U);
    as_cmp_rm(&m->a, S, VMR, OFF(view.young_size));
    as_jcc(&m->a, CC_AE, &done);                 /* no young object: none is where there is no nursery */
    as_mov_rr(&m->a, T, obj);
    as_sub_rr(&m->a, T, U);
    as_cmp_rm(&m->a, T, VMR, OFF(view.young_size));
    as_jcc(&m->a, CC_B, &done);                  /* into a young object */
    as_mov_rr(&m->a, T, obj);
    as_and_ri(&m->a, T, -(int32_t)CHUNK_SIZE);
    as_lea(&m->a, S, at, -1, 1, off);
    as_sub_rr(&m->a, S, T);                      /* the field's offset in the chunk */
    as_mov_rr(&m->a, U, S);
    as_shr_ri(&m->a, U, GC_CARD_SHIFT);
    /* the cards at the offset the chunk's header holds: a huge chunk's
       follow its object (runtime/gc/gc.h) */
    as_add_rm(&m->a, U, T, (int32_t)offsetof(Chunk, cards_at));
    as_add_rr(&m->a, U, T);
    as_st8i(&m->a, U, 0, 1);
    as_shr_ri(&m->a, S, GC_BLOCK_SHIFT);
    as_ld64(&m->a, U, T, (int32_t)offsetof(Chunk, dirty_at));
    as_add_rr(&m->a, U, T);
    as_add_rr(&m->a, U, S);
    as_st8i(&m->a, U, 0, 1);
    as_st8i(&m->a, T, (int32_t)offsetof(Chunk, dirty_any), 1);   /* the chunk's summary */
    as_bind(&m->a, &done);
    as_label_free(&done);
}
/* R(s) stored at [at + off], and the register that it was stored from: its
   home, or R_S2 */
static int word_in(Masm *m, int32_t s, int r) {
    const Home *h = ms_home(m, s);
    if (h && !is_raw(h)) return h->reg;
    ms_load_bits(m, r, s);
    return r;
}
static int store_kept(Masm *m, int at, int32_t off, int32_t s) {
    int r = word_in(m, s, R_S2);
    as_st64(&m->a, at, off, r);
    return r;
}
/* THE BARRIER's flag (vm.h, gc_barrier): to slow, where the store is the
   primitive's in C, through the barrier, while the low-pause collector's
   cycle marks -- before the store, the value it overwrites being what the
   snapshot's barrier marks (runtime/gc/cycle.c). Nothing allocates between
   the test and the store, so no cycle begins between them. Native code's
   `:=` and `Array.update` test it too (needUnmarked). */
void ms_need_unmarked(Masm *m, AsmLabel *slow) {
    if (m->shares) {   /* (always marking: MARKING_LOGS) */
        as_cmp32_mi(&m->a, VMR, OFF(log_used), LOG_WORDS);
        as_jcc(&m->a, CC_E, slow);
        return;
    }
    as_cmp32_mi(&m->a, VMR, OFF(view.marking), 0);
    as_jcc(&m->a, CC_NE, slow);
}
/* and what it does of several workers, whose stores are all as if a cycle
   marked (cycle.c, gc_shade_old, MARKING_LOGS): the word at [at + off], about to
   be overwritten, in the worker's log, which has room (ms_need_unmarked),
   where it is a pointer and obj is not of the nursery, as few objects that are
   stored into are. r and r2 are clobbered; r2 may be `at`. */
static void logs_in(Masm *m, int obj, int at, int32_t off, int r, int r2) {
    AsmLabel old, done; as_label_init(&old); as_label_init(&done);
    need_young(m, obj, r, OFF(view.young_size), &old);
    as_jmp(&m->a, &done);
    as_bind(&m->a, &old);
    as_ld64(&m->a, r, at, off);
    ms_jump_if_immediate(m, r, &done);
    as_ld64(&m->a, r2, VMR, OFF(log_used));
    as_lea(&m->a, r2, VMR, r2, VALUE_SIZE, OFF(log));
    as_st64(&m->a, r2, 0, r);
    as_add_mi(&m->a, VMR, OFF(log_used), 1);
    as_bind(&m->a, &done);
    as_label_free(&old); as_label_free(&done);
}
/* R_S2, R_S3 and R_S6 are clobbered */
static void logs(Masm *m, int obj, int at, int32_t off) { if (m->shares) logs_in(m, obj, at, off, R_S2, R_S3); }
/* The same of native code, which one worker runs as well as several: out of
   line, where ms_need_unmarked has found that something marks. To slow, for
   the store in C, where a cycle does, or the log has no room. */
void ms_log_reg(Masm *m, int obj, int at, uint32_t i, int r, int r2, AsmLabel *slow) {
    as_cmp32_mi(&m->a, VMR, OFF(view.marking), MARKING_LOGS);
    as_jcc(&m->a, CC_NE, slow);
    as_cmp32_mi(&m->a, VMR, OFF(log_used), LOG_WORDS);
    as_jcc(&m->a, CC_E, slow);
    logs_in(m, obj, at, FIELD_OFF(i), r, r2);
}
/* whether the word stored from R(s) is an immediate whatever R(s) holds,
   so that the barrier has nothing to remember (D15 B, M7): a home's int or
   word of 63 bits, char or constant constructor; not a slot's, which may
   hold anything, nor a real's or a number's of 64 bits, whose word may be a
   box. The snapshot's flag is tested all the same (ms_need_unmarked): what
   the store overwrites may be a pointer. */
static int word_immediate(const Masm *m, int32_t s) {
    const Home *h = ms_home(m, s);
    if (!h || is_xmm(h)) return 0;
#ifdef RUNE_INT64
    if (h->tag == T_INT || h->tag == T_WORD) return 0;
#endif
    return h->tag == T_INT || h->tag == T_WORD || h->tag == T_CHAR || h->tag == T_CON0;
}
int ms_word_in(Masm *m, int32_t s, int r, int *imm) {
    *imm = word_immediate(m, s);
    return word_in(m, s, r);
}
void ms_set_field(Masm *m, int obj, uint32_t i, int32_t s) {
    logs(m, obj, obj, FIELD_OFF(i));
    ms_set_dead_field(m, obj, i, s);
}
void ms_set_dead_field(Masm *m, int obj, uint32_t i, int32_t s) {
    if (word_immediate(m, s)) { ms_store_field(m, obj, i, s); return; }
    barrier_of(m, obj, obj, FIELD_OFF(i), store_kept(m, obj, FIELD_OFF(i), s));
}
/* the same with the value in register r (the native back end's, M13 of
   the ir-and-optimization roadmap): imm, a value that is an immediate
   whatever it holds, which leaves the barrier out */
void ms_set_field_reg(Masm *m, int obj, uint32_t i, int r, int imm) {
    as_st64(&m->a, obj, FIELD_OFF(i), r);
    if (!imm) barrier_of(m, obj, obj, FIELD_OFF(i), r);
}
/* The same for an element of an array: its address, from the index and the
   array, in index's register, the array kept in obj, since the barrier finds
   what it marks from the object and not from the field (an element of a
   large array may lie past the first chunk of its run). */
void ms_set_element(Masm *m, int obj, int index, int32_t s) {
    ms_scale_index(m, index);
    as_add_rr(&m->a, index, obj);
    logs(m, obj, index, FIELD_OFF(0));
    if (word_immediate(m, s)) { ms_store_value(m, index, FIELD_OFF(0), s); return; }
    barrier_of(m, obj, index, FIELD_OFF(0), store_kept(m, index, FIELD_OFF(0), s));
}
/* the same with the value in register r (the native back end's): the
   element's address in one lea, the value tested in r */
void ms_set_element_reg(Masm *m, int obj, int index, int r, int imm) {
    as_lea(&m->a, index, obj, index, VALUE_SIZE, 0);
    as_st64(&m->a, index, FIELD_OFF(0), r);
    if (!imm) barrier_of(m, obj, index, FIELD_OFF(0), r);
}
/* A field that fibers share (masm.h). The barrier's card is marked before
   the store, and where a swap then stores nothing it is marked without
   need: a collection between the two, at a safepoint, there is none. */
static void stored_word(Masm *m, int obj, int at, int32_t s) {
    logs(m, obj, at, FIELD_OFF(0));
    if (!word_immediate(m, s)) {
        ms_load_bits(m, R_S2, s);
        barrier_of(m, obj, at, FIELD_OFF(0), R_S2);
    }
    ms_load_bits(m, R_S2, s);
}
void ms_exchange_field(Masm *m, int obj, int at, int32_t s) {
    stored_word(m, obj, at, s);
    as_xchg_mr(&m->a, at, FIELD_OFF(0), R_S2);
}
void ms_swap_field(Masm *m, int obj, int at, int32_t t, int32_t s) {
    stored_word(m, obj, at, s);
    ms_load_bits(m, R_S0, t);
    as_cas_mr(&m->a, at, FIELD_OFF(0), R_S2);
}
void ms_exchange_field_reg(Masm *m, int obj, int at, int r, int imm) {
    if (!imm) barrier_of(m, obj, at, FIELD_OFF(0), r);
    as_xchg_mr(&m->a, at, FIELD_OFF(0), r);
}
void ms_swap_field_reg(Masm *m, int obj, int at, int r, int imm) {
    if (!imm) barrier_of(m, obj, at, FIELD_OFF(0), r);
    as_cas_mr(&m->a, at, FIELD_OFF(0), r);
}
/* What the field holds is read once and tried again as the failed swap
   found it. The words are 2n+1, so the sum of two is one too many: it is
   taken off first, and the sum overflows where 63 bits do not hold it. An
   int needs no barrier: neither it nor what it takes the place of is an
   object (the test, where an int may be a box). */
void ms_add_field(Masm *m, int obj, int n, int o, int t, AsmLabel *slow) {
    AsmLabel again; as_label_init(&again);
    as_ld64(&m->a, o, obj, FIELD_OFF(0));
    as_bind(&m->a, &again);
    as_test_ri(&m->a, o, 1);
    as_jcc(&m->a, CC_E, slow);
    as_lea(&m->a, t, o, -1, 1, -1);
    as_add_rr(&m->a, t, n);
    as_jcc(&m->a, CC_O, slow);
    as_cas_mr(&m->a, obj, FIELD_OFF(0), t);
    as_jcc(&m->a, CC_NE, &again);
    as_label_free(&again);
}
void ms_element_address(Masm *m, int rd, int obj, int index) { as_lea(&m->a, rd, obj, index, VALUE_SIZE, 0); }
void ms_store_field_imm(Masm *m, int obj, uint32_t i, int tag, int32_t payload) {
    as_st64i(&m->a, obj, FIELD_OFF(i), (int32_t)word_of(tag, payload));
}
void ms_load_field_bits(Masm *m, int r, int obj, uint32_t i) { as_ld64(&m->a, r, obj, FIELD_OFF(i)); }
void ms_load_field_payload(Masm *m, int r, int obj, uint32_t i) {
    as_ld64(&m->a, r, obj, FIELD_OFF(i));
    as_sar_ri(&m->a, r, 1);
}
void ms_element(Masm *m, int obj, int index) {
    ms_scale_index(m, index);
    as_add_rr(&m->a, obj, index);
}
void ms_string_byte(Masm *m, int r, int obj, int index) {
    as_add_rr(&m->a, obj, index);
    as_ld8(&m->a, r, obj, (int32_t)sizeof(Obj));
}
/* the native back end's (M13 of the ir-and-optimization roadmap): r :=
   element index (a payload) of the vector or array in obj, in one load, and
   a check of such an index against the length (t clobbered), unsigned, so
   that a negative index is out too */
void ms_load_element(Masm *m, int r, int obj, int index) { as_ld64x(&m->a, r, obj, index, VALUE_SIZE, FIELD_OFF(0)); }
void ms_check_index(Masm *m, int obj, int index, int t, AsmLabel *unless) {
    as_ld32(&m->a, t, obj, (int32_t)offsetof(Obj, len));
    as_cmp_rr(&m->a, index, t);
    as_jcc(&m->a, CC_AE, unless);
}
void ms_load_nth(Masm *m, int32_t d, int base, uint32_t i) { ms_load_value(m, d, base, (int32_t)(VALUE_SIZE * i)); }
/* R(d) := a real known as the code is made (a constant), where d's home
   holds a real's double: the double's bits, not its word decoded each time
   the code runs. ms_real_home says whether d has such a home. */
int ms_real_home(const Masm *m, int32_t d) { return is_xmm(ms_home(m, d)); }
int ms_num_home(const Masm *m, int32_t d) { return is_raw_gpr(ms_home(m, d)); }
void ms_set_real_known(Masm *m, int32_t d, uint64_t bits) {
    const Home *h = ms_home(m, d);
    if (bits == 0) as_fzero(&m->a, h->reg);
    else { as_mov_ri(&m->a, R_S2, (int64_t)bits); as_fmov_fr(&m->a, h->reg, R_S2); }
    real_behind(m, d);
}
void ms_store_nth(Masm *m, int base, uint32_t i, int32_t s) { ms_store_value(m, base, (int32_t)(VALUE_SIZE * i), s); }
void ms_slot_addr(Masm *m, int r, int32_t s) { as_lea(&m->a, r, BASER, -1, 1, SLOT(s)); }
void ms_fill_units(Masm *m, int base, uint32_t from, uint32_t to) {
    for (uint32_t i = from; i < to; i++) ms_unit_to(m, base, (int32_t)(VALUE_SIZE * i));
}
void ms_field_from_nth(Masm *m, int obj, uint32_t i, int base, uint32_t k) {
    as_fld(&m->a, F_S0, base, (int32_t)(VALUE_SIZE * k));
    as_fst(&m->a, obj, FIELD_OFF(i), F_S0);
}
void ms_field_from_field(Masm *m, int obj, uint32_t i, int src, uint32_t k) {
    if (i >= m->nfields) bug("a field the object does not have", i, m->nfields);
    as_fld(&m->a, F_S0, src, FIELD_OFF(k));
    as_fst(&m->a, obj, FIELD_OFF(i), F_S0);
}
void ms_scale_index(Masm *m, int r) { as_shl_ri(&m->a, r, VALUE_SHIFT); }
/* by index from base, not SLOT: what it writes is a callee's register in
   the frame a tail call gives it, which may have more registers than this
   function's frame (nslots), and which the caller's room has made */
void ms_nth_from_nth(Masm *m, int base, uint32_t i, uint32_t k) {
    as_fld(&m->a, F_S0, base, (int32_t)(VALUE_SIZE * k));
    as_fst(&m->a, base, (int32_t)(VALUE_SIZE * i), F_S0);
}

/* ---- slow paths ---- */
Slow *ms_slow(Masm *m, int kind, uint32_t pc) {
    if (m->nslow == m->slow_cap) {
        int cap = m->slow_cap ? m->slow_cap * 2 : 8;
        Slow **all = realloc(m->slow, (size_t)cap * sizeof *all);
        if (!all) { m->a.failed = 1; return NULL; }
        m->slow = all;
        m->slow_cap = cap;
    }
    /* a record of its own, so that a pointer to one, or to its labels,
       holds while the emitter that has it adds another slow path */
    Slow *s = calloc(1, sizeof *s);
    if (!s) { m->a.failed = 1; return NULL; }
    m->slow[m->nslow++] = s;
    as_label_init(&s->here);
    as_label_init(&s->back);
    s->kind = kind;
    s->pc = pc;
    s->cur = m->cur_pc;
    s->ahead = m->ahead;
    return s;
}
/* Those that something jumps to: a primitive done in line has one whether
   it leaves C a case or not, as the arithmetic of reals in their homes does
   not. A slow path may be jumped to from another alone, before it in the
   list or after, or be added by one, so the list is gone through until
   nothing more is asked for: one that is written has its label bound, and
   what jumps there later asks for nothing. */
void ms_emit_slow_paths(Masm *m, void (*emit)(Masm *m, Slow *s)) {
    ms_role(m, MR_SLOW);
    m->in_slow = 1;
    for (int more = 1; more && !m->a.failed; ) {   /* (a label is not bound once the code has failed) */
        more = 0;
        for (int i = 0; i < m->nslow; i++) {
            if (!as_dangling(&m->slow[i]->here)) continue;
            more = 1;
            as_bind(&m->a, &m->slow[i]->here);
            m->cur_pc = m->slow[i]->cur;
            m->ahead = m->slow[i]->ahead;
            ms_mark_pc(m, m->slow[i]->cur);
            emit(m, m->slow[i]);
        }
    }
    m->in_slow = 0;
}

/* ---- the stubs ---- */
/* the stubs: what C keeps saved and restored by the target (asm.h), the
   VM's registers loaded between */
void ms_emit_enter(Asm *a, int win) {
    Masm m;
    memset(&m, 0, sizeof m);
    m.a = *a; m.win = win; m.nfields = UINT32_MAX;
    m.alloc_reg = 1;   /* the allocation pointer taken too (M8) */
    as_stub_enter(&m.a, win);   /* the VM into VMR, where to go into R_GO */
    ms_reload(&m);
    as_ld64(&m.a, COUNTR, VMR, OFF(instructions));
    as_ld64(&m.a, R_S0, VMR, OFF(ret_value));   /* for a landing: the value the interpreter returns (native-frames.md, M4) */
    as_jmp_r(&m.a, R_GO);
    *a = m.a;
}
/* the stub of the fatal errors (compile.c, jit_fatal): rax the number of
   the error's record, rcx the value its message may want, the machine
   stack as the code keeps it; the helper never returns */
/* VM.fp := r14's frame's base, in R_S2 (the stubs) */
static void stub_fp(Masm *m) {
    as_mov_rr(&m->a, R_S2, BASER);
    as_sub_rm(&m->a, R_S2, VMR, OFF(stack));
    as_shr_ri(&m->a, R_S2, VALUE_SHIFT);
    as_st64(&m->a, VMR, OFF(fp), R_S2);
}
void ms_emit_fatal(Asm *a, int win, MsHelper helper) {
    Masm m;
    memset(&m, 0, sizeof m);
    m.a = *a; m.win = win; m.nfields = UINT32_MAX;
    stub_fp(&m);   /* the frame, for the error's report (rdx: neither argument yet); its function the helper's (the record) */
    m.alloc_reg = 1;
    as_mov_rr(&m.a, R_S3, R_S0);   /* (the record's number, which store_alloc's rax would lose) */
    store_alloc(&m);
    as_mov_rr(&m.a, R_S0, R_S3);
    as_mov_rr(&m.a, ms_arg(&m, 2), R_S1);   /* first: rcx is the first argument on Windows */
    as_mov_rr(&m.a, ms_arg(&m, 1), R_S0);
    ms_call(&m, helper);
    as_trap(&m.a);
    *a = m.a;
}
void ms_emit_ret_tramp(Asm *a, int win, MsHelper helper, AsmLabel *leave) {
    Masm m;
    memset(&m, 0, sizeof m);
    m.a = *a; m.win = win; m.nfields = UINT32_MAX;
    as_st64(&m.a, VMR, OFF(instructions), COUNTR);
    stub_fp(&m);   /* the frame that returns */
    m.alloc_reg = 1;
    as_mov_rr(&m.a, R_S3, R_S0);   /* (the value, which store_alloc's rax would lose) */
    store_alloc(&m);
    as_mov_rr(&m.a, ms_arg(&m, 1), R_S3);
    ms_call(&m, helper);
    as_jmp(&m.a, leave);   /* with the answer in R_S0 */
    *a = m.a;
}
void ms_emit_barrier(Asm *a, int win, MsHelper helper) {
    Masm m;
    memset(&m, 0, sizeof m);
    m.a = *a; m.win = win; m.nfields = UINT32_MAX;
    as_st64(&m.a, VMR, OFF(ret_value), R_S0);   /* the value, kept across the call */
    /* and the results past it that native code returns in registers
       between its own functions (lib/native, D29 B; as_result), kept on the
       machine stack: no collection comes between */
    for (int k = 0; k < AS_NRESULTS; k++) as_push(&m.a, as_result(k));
    as_call_room(&m.a, win, 1);
    as_mov_rr(&m.a, ms_arg(&m, 1), BASER);      /* the frame that returns */
    ms_call(&m, helper);
    as_call_room(&m.a, win, 0);
    as_mov_rr(&m.a, R_S6, R_S0);
    for (int k = AS_NRESULTS; k-- > 0; ) as_pop(&m.a, as_result(k));
    as_ld64(&m.a, R_S0, VMR, OFF(ret_value));
    as_jmp_r(&m.a, R_S6);
    *a = m.a;
}
void ms_emit_select(Asm *a, int win, MsHelper helper) {
    Masm m;
    memset(&m, 0, sizeof m);
    m.a = *a; m.win = win; m.nfields = UINT32_MAX;
    AsmLabel same, take, chain;
    as_label_init(&same); as_label_init(&take); as_label_init(&chain);
    /* its tuple, through one indirection: a constructor of tag 0 */
    ms_load_len(&m, R_S1, R_S0);
    as_cmp_ri(&m.a, R_S1, 2);
    as_jcc(&m.a, CC_B, &same);
    ms_load_field_bits(&m, R_S1, R_S0, 1);
    ms_jump_if_immediate(&m, R_S1, &same);
    ms_load_kind(&m, R_S2, R_S1);
    AsmLabel con; as_label_init(&con);
    as_cmp_ri(&m.a, R_S2, K_IND);
    as_jcc(&m.a, CC_NE, &con);
    ms_load_field_bits(&m, R_S1, R_S1, 0);
    ms_jump_if_immediate(&m, R_S1, &same);
    ms_load_kind(&m, R_S2, R_S1);
    as_bind(&m.a, &con);
    as_label_free(&con);
    as_cmp_ri(&m.a, R_S2, K_CON);
    as_jcc(&m.a, CC_NE, &same);
    ms_load_contag(&m, R_S2, R_S1);
    as_cmp_ri(&m.a, R_S2, 0);
    as_jcc(&m.a, CC_NE, &same);
    /* field i, i = contag - THUNK_SELECTOR, within the tuple */
    ms_load_state(&m, R_S2, R_S0);
    as_sub_ri(&m.a, R_S2, THUNK_SELECTOR);
    ms_load_len(&m, R_S3, R_S1);
    as_cmp_rr(&m.a, R_S2, R_S3);
    as_jcc(&m.a, CC_AE, &same);
    as_ld64x(&m.a, R_S2, R_S1, R_S2, 8, (int32_t)FIELD_OFF(0));
    /* a field that is a selector: C goes on from the selector */
    ms_jump_if_immediate(&m, R_S2, &take);
    ms_load_kind(&m, R_S3, R_S2);
    as_cmp_ri(&m.a, R_S3, K_THUNK);
    as_jcc(&m.a, CC_NE, &take);
    ms_load_state(&m, R_S3, R_S2);
    as_cmp_ri(&m.a, R_S3, THUNK_SELECTOR);
    as_jcc(&m.a, CC_AE, &chain);
    as_bind(&m.a, &take);
    as_mov_rr(&m.a, R_S0, R_S2);
    as_bind(&m.a, &same);
    as_ret(&m.a);
    /* a chain of selectors: vm_selected from the first, which steps it as
       the collector would (Brent's method on a cycle), every home C would
       clobber kept in the VM's cells around the call, as the stub's caller
       keeps none */
    as_bind(&m.a, &chain);
    for (int k = 0; k < AS_NHOMES_G; k++) { int r = as_home_g(win, k); if (!as_keeps_g(win, r)) as_st64(&m.a, VMR, gspill(r), r); }
    for (int k = 0; k < AS_NHOMES_F; k++) { int f = as_home_f(win, k); if (!as_keeps_f(win, f)) as_fst(&m.a, VMR, fspill(f), f); }
#if JIT_TARGET == 2
    as_st64(&m.a, VMR, gspill(X30), X30);   /* the stub's return, which the call takes */
#else
    as_sub_ri(&m.a, R_SP, 8);               /* the stack as at a call of compiled code, which the call of the stub moved */
#endif
    as_call_room(&m.a, win, 1);             /* what compiled code keeps for a call's home space lies past the stub's return */
    as_mov_rr(&m.a, ms_arg(&m, 1), R_S0);
    as_mov_rr(&m.a, ms_arg(&m, 0), VMR);
    uint64_t at = 0;
    memcpy(&at, &helper, sizeof helper);
    as_call_c(&m.a, win, at);
    as_call_room(&m.a, win, 0);
#if JIT_TARGET == 2
    as_ld64(&m.a, X30, VMR, gspill(X30));
#else
    as_add_ri(&m.a, R_SP, 8);
#endif
    for (int k = 0; k < AS_NHOMES_G; k++) { int r = as_home_g(win, k); if (!as_keeps_g(win, r)) as_ld64(&m.a, r, VMR, gspill(r)); }
    for (int k = 0; k < AS_NHOMES_F; k++) { int f = as_home_f(win, k); if (!as_keeps_f(win, f)) as_fld(&m.a, f, VMR, fspill(f)); }
    as_ret(&m.a);
    as_label_free(&same); as_label_free(&take); as_label_free(&chain);
    *a = m.a;
}
void ms_emit_call_interp(Asm *a, int win, MsHelper helper, AsmLabel *leave, int callret) {
    Masm m;
    memset(&m, 0, sizeof m);
    m.a = *a; m.win = win; m.nfields = UINT32_MAX;
    if (callret) as_pop_ret(&m.a, BASER, -(int32_t)sizeof(Value));   /* a call's entry stores the return address (M7) */
    as_st64(&m.a, VMR, OFF(instructions), COUNTR);
    stub_fp(&m);   /* the callee's frame */
    m.alloc_reg = 1;
    store_alloc(&m);
    as_shr_ri(&m.a, R_S6, 1);   /* its function, from the word (2f + 1) the call has */
    as_st32(&m.a, VMR, OFF(func), R_S6);
    ms_call(&m, helper);
    as_jmp(&m.a, leave);   /* with the answer in R_S0 */
    *a = m.a;
}
void ms_emit_leave(Asm *a, int win) {
    as_stub_leave(a, win);
}

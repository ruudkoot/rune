/* runtime/value.h -- THE LAYOUT (docs/plans/heap-layout.md, *The architecture*,
   M3): how a value is represented and how an object is laid out, in one
   place. Every test of a tag, every construction of a value, every unboxing
   of a payload, every read and write of a header, every field access, the
   size of an object and its forwarding, and the image's encoding of a value
   are the functions here, and nothing outside this header names a tag
   byte, a header field or an offset: runtime/prims.c, runtime/runtime.c, runtime/heap.c,
   runtime/image.c, runtime/loader.c, the loops (src/isa/stack.sml and regs.sml, whose
   bodies are C) and runtime/register/fastprim.h are written over these names. The
   JIT's macro-assembler (runtime/register/jit/masm.c) is the same operations as
   machine code, and the native back end's sequences are generated from it
   (lib/native/native_sequences.sml). A change of layout is a change here and in
   masm.c, and nowhere else; runtime/native/native_offsets.h names what the generated
   code needs of it.

   This branch's layout: the tagged 8-byte word (below), and an object with
   an 8-byte header (kind, pad, contag, len) and a payload of words, or of
   bytes for a string, rounded up to a word and at least one (a forwarding
   pointer fits): the least object is 16 bytes. Included by vm.h. */
#ifndef RUNE_VALUE_H
#define RUNE_VALUE_H

#include <stddef.h>
#include <stdint.h>
#include <string.h>
#include "sys/glibc_floor.h"


/* MEMORY THAT WORKERS SHARE (the concurrent-runtime roadmap, D5, D46): what
   one worker may write while another reads it -- a mutable field of an
   object, a global, a byte of the card table -- is read and written by the
   operations below, never by a plain access of C, which two threads may not
   make of one place: a C compiler may make two reads of one or a copy of
   bytes of a loop, and ThreadSanitizer (make vm-tsan) reports each. On
   x86-64 each is the one move that the plain access was.
   A store is a release: whoever finds in the field a pointer to an object
   finds that object whole, its header and its fields written before it. A
   read is relaxed: what it reads through the pointer depends on the
   pointer, which orders the two on every machine, and is all there is to
   order. It is written as a read of what is volatile, one move of the whole
   word as well, which GCC folds into the instruction that uses the value
   where it does not fold __atomic_load_n: by up to 1% of what the
   interpreter runs. ThreadSanitizer knows no dependency and takes a volatile
   read for a plain one, so its build reads by an acquire, which is the same
   move on x86-64.
   A machine whose words are not of 64 bits has one worker (D4), and nothing
   to order. Nor has a loop that only a program of one worker runs
   (RUNE_ONE_WORKER, which its file defines before it includes this:
   runtime/register/interp.c): its accesses are plain, and cost what they
   did. */
#if defined(RUNE_ONE_WORKER) || UINTPTR_MAX == UINT32_MAX
#define SHARED_READ(p) (*(p))
#define SHARED_WRITE(p, v) ((void)(*(p) = (v)))
#else
#if defined(__SANITIZE_THREAD__)
#define SHARED_READ(p) __atomic_load_n((p), __ATOMIC_ACQUIRE)
#elif defined(__has_feature)
#if __has_feature(thread_sanitizer)
#define SHARED_READ(p) __atomic_load_n((p), __ATOMIC_ACQUIRE)
#endif
#endif
#ifndef SHARED_READ
#define SHARED_READ(p) (*(const volatile __typeof__(*(p)) *)(p))
#endif
#define SHARED_WRITE(p, v) __atomic_store_n((p), (v), __ATOMIC_RELEASE)
#endif

enum Tag { T_UNIT = 0, T_INT, T_WORD, T_REAL, T_CHAR, T_CON0, T_PTR,
           T_INT64, T_WORD64 };   /* Int64.int and Word64.word: an immediate, or a K_BOX past 63 bits */

typedef struct Obj Obj;

/* THE TAGGED WORD (heap-layout M5: D1 B, D2 B, D3 C).
   A Value is one 64-bit word. Its low bit says what it is:
     1  an immediate: an int, a word, a char, a constructor tag or unit as
        2n+1 (63 bits; unit is 1), or a real in its encoding (below);
     0  a pointer to an object, 8-byte aligned, or NULL (0).
   The type of an immediate is the program's, not the word's: an int and a
   char with the same payload are the same word, which SML's typing keeps
   apart. int and word are the immediate's 63 bits (D2 B): Overflow is
   raised where an int would need a 64th, and a word wraps there. What does
   not fit the word is a small object: a real outside the encoding's range
   is a K_REAL box, and an Int64.int or a Word64.word, the types that keep
   64 bits, is an immediate where it fits 63 and a K_BOX where it does not;
   the readers of those types test for the box. Under RUNE_INT64 (D2 A,
   behind its switch: a compiler given --int-bits=64) int and word keep 64
   bits the same way. Under RUNE_REAL_BOXED (D3 B) every real that reaches a
   value is boxed. */
typedef uint64_t Value;
#define RUNE_VALUE_HDR 0
#define VALUE_TAG_BITS 1

enum ObjKind {
    K_TUPLE = 1,  /* len fields; also vectors */
    K_CON,        /* contag; 1 field, the argument -- or the n fields of an argument that is a tuple of n (CONN) */
    K_CLOSURE,    /* field 0 = the function index, an immediate (CLOSURE_NARY of it for one of more parameters); fields 1.. = environment */
    K_STRING,     /* len bytes */
    K_REF,        /* 1 field */
    K_ARRAY,      /* len fields */
    K_EXN,        /* 2 fields: constructor, payload */
    K_EXNCON,     /* 1 field: name string; identity is the address */
    K_FORWARD,    /* GC forwarding: first payload word is the new address */
    K_REAL,       /* a boxed real: 8 raw bytes, the double */
    K_BOX,        /* an Int64.int or a Word64.word beyond 63 bits (an int or word too, under RUNE_INT64): 8 raw bytes */
    K_BYTES,      /* an array of bytes: len bytes, laid out as a string's and as C has them; it can be written, and its
                     identity is the address (Word8Array, CharArray; heap-layout M8) */
    K_REALS,      /* reals side by side: len doubles, raw, as C has an array of them (RealArray, RealVector) */
    /* A suspension of a lazy front end (docs/plans/language/haskell98.md,
       D11): a flat closure of a function of one argument, field 0 the
       function's index and the others what it captured, which ENTER enters
       as CALL enters a K_CLOSURE; its contag is its state (THUNK_*, below).
       No program of SML makes one: thunk_make makes it of a fresh closure. */
    K_THUNK,
    /* What a suspension becomes once it has its value, in place
       (obj_become_ind): field 0 is the value, the others are dead. The
       collector gives a field that points to one what it holds. */
    K_IND
};
#define K_LAST K_IND   /* the last kind an object has */
/* What field 0 of a closure of a function f of k >= 2 parameters holds (eval/apply,
   the haskell98 roadmap's D15 C, its contag k): not f but -2 - f, negative as a
   partial application's -1 is, so that a call of one argument tests no
   parameters -- the check of the index it makes anyway sends both to the general
   path (item 24, option 1). Its own inverse: a call of k arguments, and whatever
   reads a closure's function (the collector's CAF tables), takes f back by it. */
#define CLOSURE_NARY(f) (-2 - (int64_t)(f))
_Static_assert(K_IND < 16, "a kind fits four bits, which is what the header keeps for it (D4 A)");
/* A K_THUNK's state, in its contag: unevaluated, or under evaluation once
   its code has said BLACKHOLE, having read what it captured first. Under
   evaluation the collector follows none of its fields, which is how the
   captures of a thunk that runs are let go (D12), and a second ENTER is a
   loop. A selector (the haskell98 roadmap's D17, C: Wadler's rule) is
   unevaluated too, THUNK_SELECTOR + i: a suspension whose code gives field
   i of the tuple its first capture holds, which thunk_selector marked; a
   collection gives a field that points to one that field of the tuple,
   once the tuple is evaluated (runtime/gc/gc.h). Below 256, since the
   JIT's BLACKHOLE writes the low byte alone.

   In a program that spawned a fiber, whose suspension is under evaluation
   (docs/ir.md, Suspensions; runtime/fiber.c): BLACKHOLE leaves the name of
   the fiber in field 0, which nothing reads once the code runs (below,
   thunk_owned). And lazy ML's, which does not go under evaluation, has
   THUNK_HELD beside its state from where a fiber that runs its code gave
   the worker away: above the low byte, which stays the state.

   Of several workers (runtime/fiber.c, Suspensions among several workers)
   the low byte is the state still. THUNK_HELD is there from the ENTER on,
   which puts it there by a compare-and-swap: that is the claim, of any
   suspension, until its code says BLACKHOLE; lazy ML's says nothing, and
   stays held. THUNK_WAITED is beside one under evaluation that some fiber
   waits for, or did. And while the value is being written the state is
   THUNK_UPDATED, which nobody sees in a stop, but who marks beside the others
   may (gc/beside.c): whatever asks of a state takes it for one that is not to
   be run and has nothing to be followed. With THUNK_WAITED beside it nothing
   is written yet, and will not be before it is a BLACKHOLE again (obj_settles).

   THUNK_FIBER is no suspension: it is a fiber's object (runtime/fiber.h),
   whose one field is an immediate that says which. It is a K_THUNK so that
   the comparison by which every collector already takes a suspension or an
   indirection aside finds it too, and a program without fibers pays
   nothing for them; no instruction is given one as a suspension, for the
   value has no type but the program's own abstract one. Its state is
   THUNK_UPDATED's, which is not to be run either, and a bit that no suspension
   has says that it is none: the first field of one that is being updated may
   be a value already, which is not to be taken for a fiber. */
enum { THUNK_UNEVALUATED = 0, THUNK_BLACKHOLE = 1, THUNK_UPDATED = 2, THUNK_SELECTOR = 3,
       THUNK_HELD = 256, THUNK_WAITED = 512, THUNK_FIBER = 1024 | THUNK_UPDATED };
/* a suspension's state, without what is beside it */
static inline unsigned thunk_state(unsigned contag) { return (uint8_t)contag; }
/* its state unevaluated: its code not yet run, a selector's too (and one that
   is held, whose code has yet to read what it captured, or may run again) */
static inline int thunk_unevaluated(unsigned contag) { return (uint8_t)(contag - THUNK_BLACKHOLE) >= 2; }
static inline int thunk_is_selector(unsigned contag) { return thunk_state(contag) >= THUNK_SELECTOR; }
/* ... that no fiber holds */
static inline int thunk_is_free_selector(unsigned contag) { return contag >= THUNK_SELECTOR && contag < THUNK_HELD; }
_Static_assert(THUNK_UPDATED == THUNK_BLACKHOLE + 1 && THUNK_SELECTOR == THUNK_UPDATED + 1, "what thunk_unevaluated tests in one comparison");
/* What BLACKHOLE leaves in field 0 where suspensions have owners: an
   immediate, which the collector does not follow, below 0, which no
   function's index is: the address of the fiber's struct; or, once another
   waits, of the fiber that waits last, which says who owns it (fiber.c,
   fiber_wait), with THUNK_WAITS beside it; or neither, where the code was
   left by a raise and nobody evaluates it. One that went under evaluation
   before the program's first spawn, and was left so, has its function's
   index still, and is nobody's too. (A 32-bit VM runs no fibers.) */
#define THUNK_NOBODY ((Value)1 << 63 | 1)
#define THUNK_WAITS ((Value)1 << 62)
static inline Value thunk_owned(const void *fiber) { return (Value)(uintptr_t)fiber | THUNK_NOBODY; }
static inline void *thunk_owner(Value w) { return w >> 63 ? (void *)(uintptr_t)(w & ~(THUNK_NOBODY | THUNK_WAITS)) : NULL; }

/* Who writes the header of an object that exists (the concurrent-runtime
   roadmap, D39): the program the kind and the contag, the collector pad
   and, over an object it has copied, K_FORWARD. */
struct Obj {
    uint8_t kind;
    uint8_t pad;    /* the collector's marks (PAD_ and OBJ_GC_, below); zero in a fresh object */
    uint16_t contag;
    uint32_t len;   /* number of fields, or byte length for strings; 1 for a box */
#ifdef RUNE_CENSUS
    uint64_t id;
#endif
    /* payload follows: Value fields[] or char bytes[] */
};

#define OBJ_FIELDS(o) ((Value *)((char *)(o) + sizeof(Obj)))
#define OBJ_BYTES(o) ((char *)(o) + sizeof(Obj))

/* the immediates: 63 bits, 2n+1 */
#define IMM_MIN (-(INT64_C(1) << 62))
#define IMM_MAX ((INT64_C(1) << 62) - 1)
static inline int int_fits(int64_t i) { return i >= IMM_MIN && i <= IMM_MAX; }
static inline int word_fits(uint64_t w) { return (w >> 63) == 0; }
static inline Value mk_imm(int64_t i) { return ((uint64_t)i << 1) | 1u; }
static inline Value mk_unit(void) { return 1; }
/* an int, a char, a constructor tag that fit: the callers know they do
   (a length, an index, a tag); arithmetic goes through mk_int_vm below */
static inline Value mk_int(int64_t i) { return mk_imm(i); }
static inline Value mk_char(int64_t c) { return mk_imm(c); }
static inline Value mk_con0(int64_t t) { return mk_imm(t); }
/* The largest tag of a constructor: of one with an argument, which its
   object's header holds (contag, 16 bits), and of a nullary one, an
   immediate, which a test compares as the word 2t+1 in a 32-bit immediate
   (the JIT's, native code's): below 2^30. A bytecode's tag operands are held
   to the first, but CON0's and JUMPIFNOTTAG's, which may name a nullary
   constructor, to the second: a datatype of more than 65,536 constructors
   numbers those with an argument first (docs/ir.md, Tags by name) */
#define TAG_BOXED_MAX 65535
#define TAG_IMM_MAX ((INT32_C(1) << 30) - 1)
/* The tags of the list's constructors and of the order's, as the compiler
   numbers them: a datatype's constructors are numbered by their names,
   sorted, but for these two sets, which keep the order of their
   declarations (nil 0, :: 1; LESS 0, EQUAL 1, GREATER 2; docs/ir.md,
   Tags by name) */
enum { TAG_NIL = 0, TAG_CONS = 1, TAG_LESS = 0, TAG_EQUAL = 1, TAG_GREATER = 2 };
static inline Value mk_nil(void) { return mk_con0(TAG_NIL); }
static inline Value mk_bool(int b) { return mk_imm(b ? 1 : 0); }
static inline Value mk_word(uint64_t w) { return mk_imm((int64_t)w); }
static inline Value mk_ptr(Obj *p) { return (Value)(uintptr_t)p; }

/* A real in the word (D3 C, by the rotation the gate of M4 chose:
   docs/plans/real-encoding.md): the double's bits with 2^61 added, rotated
   left by two. The sum's bit 62 lands in the word's low bit, and it is set
   for the exponents 0x200 to 0x5ff, a normal number from 2^-511 up to
   2^513: those are immediates, and each comes back bit for bit by the
   rotation and the subtraction. The rest -- zero, the subnormals, the
   infinities, NaN, the normals outside that range -- are boxes (K_REAL),
   and the ones met everywhere, +0.0 and -0.0, the two infinities and the
   quiet NaN of either sign, are each one box that the VM keeps
   (vm->shared->real_boxes, made as it starts), so that none of them allocates. */
static inline uint64_t real_bits(double d) { uint64_t b; memcpy(&b, &d, 8); return b; }
static inline double real_of_bits(uint64_t b) { double d; memcpy(&d, &b, 8); return d; }
#define REAL_ROT_OFF ((uint64_t)1 << 61)
static inline int real_encode(double d, Value *v) {
    uint64_t u = real_bits(d) + REAL_ROT_OFF;
    u = (u << 2) | (u >> 62);
    if (!(u & 1)) return 0;
    *v = u;
    return 1;
}
static inline double real_decode(Value v) { return real_of_bits(((v >> 2) | (v << 62)) - REAL_ROT_OFF); }
/* the VM's boxes: which holds the double of these bits, or -1 */
enum { REAL_BOX_ZERO, REAL_BOX_NEG_ZERO, REAL_BOX_INF, REAL_BOX_NEG_INF, REAL_BOX_NAN, REAL_BOX_NEG_NAN, REAL_BOXES };
#define REAL_BOX_BITS { UINT64_C(0), UINT64_C(0x8000000000000000), UINT64_C(0x7FF0000000000000), UINT64_C(0xFFF0000000000000), \
                        UINT64_C(0x7FF8000000000000), UINT64_C(0xFFF8000000000000) }
static inline int real_box_of(uint64_t bits) {
    switch (bits) {
    case UINT64_C(0): return REAL_BOX_ZERO;
    case UINT64_C(0x8000000000000000): return REAL_BOX_NEG_ZERO;
    case UINT64_C(0x7FF0000000000000): return REAL_BOX_INF;
    case UINT64_C(0xFFF0000000000000): return REAL_BOX_NEG_INF;
    case UINT64_C(0x7FF8000000000000): return REAL_BOX_NAN;
    case UINT64_C(0xFFF8000000000000): return REAL_BOX_NEG_NAN;   /* what 0.0 / 0.0 is on x86 */
    default: return -1;
    }
}
/* a real as a value without allocating: 0 where it needs a box (a fast
   path answers 0 and the primitive boxes) */
static inline int mk_real_imm(double d, Value *v) {
#ifdef RUNE_REAL_BOXED
    (void)d; (void)v; return 0;
#else
    return real_encode(d, v);
#endif
}

/* ---- reading a value: the tag, and the payload as what the tag says ---- */
static inline int val_is_imm(Value v) { return (v & 1u) != 0; }
static inline Obj *val_ptr(Value v) { return (Obj *)(uintptr_t)v; }
static inline int obj_kind(const Obj *o);
/* the tag: T_INT for any immediate (the program knows which of int, char,
   tag or unit), T_REAL and T_INT for the boxes, T_PTR for a pointer */
static inline int val_tag(Value v) {
    if (val_is_imm(v)) return T_INT;
    if (v == 0) return T_PTR;
    int k = obj_kind(val_ptr(v));
    return k == K_REAL ? T_REAL : k == K_BOX ? T_INT : T_PTR;
}
/* a number of the 64-bit types: an immediate or its box */
static inline int val_is_num64(Value v) { return val_is_imm(v) || (v != 0 && obj_kind(val_ptr(v)) == K_BOX); }
static inline int val_is(Value v, int tag) {
    switch (tag) {
    case T_PTR: return val_tag(v) == T_PTR;   /* a pointer the program sees: not a box */
    case T_REAL: return val_is_imm(v) || (v != 0 && obj_kind(val_ptr(v)) == K_REAL);
    case T_INT64: case T_WORD64: return val_is_num64(v);
    default:
#ifdef RUNE_INT64
        return val_is_num64(v);
#else
        return val_is_imm(v);
#endif
    }
}
static inline int val_is_ptr(Value v) { return !val_is_imm(v) && v != 0; }
static inline const char *obj_bytes_c(const Obj *o);
static inline uint64_t box_bits(Value v) { uint64_t b; memcpy(&b, obj_bytes_c(val_ptr(v)), 8); return b; }
/* an Int64.int and a Word64.word: the immediate's payload, or the box's 64 bits */
static inline int64_t val_int64(Value v) { return val_is_imm(v) ? (int64_t)v >> 1 : (int64_t)box_bits(v); }
static inline uint64_t val_word64(Value v) { return val_is_imm(v) ? v >> 1 : box_bits(v); }
/* an int, a char or a nullary constructor's tag: the signed payload */
static inline int64_t val_imm(Value v) {
#ifdef RUNE_INT64
    if (!val_is_imm(v)) return (int64_t)box_bits(v);
#endif
    return (int64_t)v >> 1;
}
static inline int64_t val_int(Value v) { return val_imm(v); }
static inline int64_t val_char(Value v) { return (int64_t)v >> 1; }
static inline int64_t val_con0(Value v) { return (int64_t)v >> 1; }
static inline uint64_t val_word(Value v) {
#ifdef RUNE_INT64
    if (!val_is_imm(v)) return box_bits(v);
#endif
    return v >> 1;
}
/* a word read as the int of the same bits (Word.toIntX): the word's top bit is the sign */
static inline int64_t word_as_int(uint64_t w) {
#ifdef RUNE_INT64
    return (int64_t)w;
#else
    return (int64_t)(w << 1) >> 1;
#endif
}
/* the int of a number's low bits, in two's complement: the number modulo
   2^63, the int's bits (2^64 under RUNE_INT64) -- what the wrapping
   primitives of an int give (the haskell2010 roadmap's D21) */
static inline int64_t int_wrap(uint64_t u) { return word_as_int(u); }
/* an int's bits read without a sign, below 2^63 (2^64 under RUNE_INT64):
   what int_lsr shifts */
static inline uint64_t int_unsigned(int64_t i) {
#ifdef RUNE_INT64
    return (uint64_t)i;
#else
    return (uint64_t)i & (UINT64_MAX >> 1);
#endif
}
static inline double val_real(Value v) { return val_is_imm(v) ? real_decode(v) : real_of_bits(box_bits(v)); }
/* the word itself: for an image, a hash, the census */
static inline uint64_t val_bits(Value v) { return v; }
/* a value from an image's tag and bits: an immediate's word as it was; a
   pointer's is the reader's to relocate */
static inline Value mk_tagged(int tag, uint64_t bits) { (void)tag; return bits; }
/* two values that are the same immediate (imm_eq; values_equal's case for
   the tags that are not a real or a pointer) */
static inline int val_same_imm(Value a, Value b) {
    if (a == b) return 1;
    /* two boxes of one number: an Int64.int or a Word64.word past 63 bits.
       An immediate is never the number of a box, so one of each is two
       numbers -- which their payloads read as signed would not say (a box
       of 2^64 - 1 and the immediate 2^63 - 1 are both ~1 that way). */
    if (!val_is_imm(a) && !val_is_imm(b) && a != 0 && b != 0
        && obj_kind(val_ptr(a)) == K_BOX && obj_kind(val_ptr(b)) == K_BOX)
        return box_bits(a) == box_bits(b);
    return 0;
}
/* whether a value's payload is what a pointer is not: needs no scan */
static inline int val_is_immediate(Value v) { return val_is_imm(v); }

/* ---- an object: the header and the fields ---- */
/* The header's first byte is the kind, in its low four bits. The other four
   are zero in every object, and nobody's to set: they are kept for a count
   of an object's raw fields (the native-codegen roadmap), which is why a
   write of the kind carries them along. A reader of a kind reads the byte
   whole, in C (obj_kind) and in compiled code (runtime/register/jit/masm.c,
   kind_is).
   The second byte, pad, is the collector's (the concurrent-runtime
   roadmap, D39): the program writes it once, zero, as it makes the object,
   and it goes with the header where the object is copied. What is in it:
   PAD_CAF_ONLY, within one full collection (runtime/gc/gc.h, caf_only_add);
   PAD_RUNNING, of an indirection or a selector (below); and four bits for a collector to
   come: an age or a colour in two, "in the remembered set", and "not to be
   moved". No collector sets those four. A VM built with RUNE_GC_BITS is the
   test that one may: its collector sets them on every object it copies, and
   whoever reads the header's first four bytes at once (obj_is_unentered,
   ms_unless_unentered) leaves the byte out there. A collector that sets
   them makes that the build. */
#define OBJ_KIND_MASK 0x0f
#define OBJ_RAW_BITS 0xf0
#define PAD_CAF_ONLY 0x01
/* An indirection that a collection found a frame running as its closure
   (gc_pin_running, runtime/gc/copy.c). Lazy ML's suspension does not go
   under evaluation, so its code may outlive its own update -- a force of it
   from inside updated it first -- and writes it again through its frame's
   closure (UPDATE): such an indirection is never given what it holds, or
   the second update would be lost or written over the first value (the
   haskell98 roadmap's D57, M26; E14). Or a selector found so, which is not
   given its field: that UPDATE is to find the suspension. It stays so. */
#define PAD_RUNNING 0x02
#define OBJ_GC_BITS 0xf0
#define OBJ_GC_AGE 0x30          /* two bits: the collections survived, to three; or a colour */
#define OBJ_GC_AGE_ONE 0x10
#define OBJ_GC_REMEMBERED 0x40   /* in the remembered set: it holds a pointer the collector must find */
#define OBJ_GC_PINNED 0x80       /* not to be moved (docs/plans/heap-layout.md, D9) */
_Static_assert(offsetof(struct Obj, kind) == 0, "the kind is the header's first byte");
_Static_assert((OBJ_KIND_MASK & OBJ_RAW_BITS) == 0 && (OBJ_KIND_MASK | OBJ_RAW_BITS) == 0xff,
               "the kind and the bits kept beside it are the whole byte");
_Static_assert(offsetof(struct Obj, pad) == 1, "the header's second byte is the collector's");
_Static_assert((PAD_CAF_ONLY & PAD_RUNNING) == 0 && ((PAD_CAF_ONLY | PAD_RUNNING) & OBJ_GC_BITS) == 0,
               "each of the collector's marks has bits of its own");
_Static_assert((OBJ_GC_AGE | OBJ_GC_REMEMBERED | OBJ_GC_PINNED) == OBJ_GC_BITS &&
               (OBJ_GC_AGE & OBJ_GC_REMEMBERED) == 0 && (OBJ_GC_AGE & OBJ_GC_PINNED) == 0 &&
               (OBJ_GC_REMEMBERED & OBJ_GC_PINNED) == 0 && OBJ_GC_AGE == 3 * OBJ_GC_AGE_ONE,
               "the collector's four bits: two of age, remembered, pinned");
_Static_assert(K_IND <= OBJ_KIND_MASK, "every kind fits the four bits the header has for it");
static inline int obj_kind(const Obj *o) { return o->kind; }
/* the same of a suspension that another worker may be making an indirection:
   whoever finds the kind finds the value (obj_is_ind) */
#if defined(RUNE_ONE_WORKER) || UINTPTR_MAX == UINT32_MAX
static inline int obj_kind_first(const Obj *o) { return o->kind; }
#else
static inline int obj_kind_first(const Obj *o) { return __atomic_load_n(&o->kind, __ATOMIC_ACQUIRE); }
#endif
static inline int obj_pad_has(const Obj *o, int mark) { return o->pad & mark; }
static inline void obj_pad_add(Obj *o, int mark) { o->pad = (uint8_t)(o->pad | mark); }
static inline void obj_pad_take(Obj *o, int mark) { o->pad = (uint8_t)(o->pad & ~mark); }
/* the same where several ask of one object at once: whether it is there, and whether it was and the caller took it */
#if UINTPTR_MAX != UINT32_MAX
static inline int obj_pad_there(const Obj *o, int mark) { return __atomic_load_n(&o->pad, __ATOMIC_RELAXED) & mark; }
static inline int obj_pad_taken(Obj *o, int mark) {
    return obj_pad_there(o, mark) && (__atomic_fetch_and(&o->pad, (uint8_t)~mark, __ATOMIC_RELAXED) & mark);
}
#endif
static inline int obj_gc_bits(const Obj *o) { return obj_pad_has(o, OBJ_GC_BITS); }
#ifdef RUNE_GC_BITS
static inline void obj_set_gc_bits(Obj *o, int bits) { obj_pad_take(o, OBJ_GC_BITS); obj_pad_add(o, bits & OBJ_GC_BITS); }
#endif
/* The header's len: the length below LEN_ESCAPE, else LEN_ESCAPE -- a
   bound, which is all a check of an index needs (a bound below the length is
   sound). The length itself is obj_length's. */
static inline uint32_t obj_len(const Obj *o) { return o->len; }
/* The length escape (the lifting-limits roadmap's D3 B, M6): an object whose
   length is LEN_ESCAPE or more -- only ever the one object of a huge chunk
   (runtime/gc/gc.h), more than half a chunk -- has LEN_ESCAPE in its header
   and its length in its chunk's header, at CHUNK_LEN64_AT from the object's
   address masked to OBJ_CHUNK_MASK. A build of -DLEN_ESCAPE=N, N at least
   2^21 (bin/runevm-escape, make check), takes the escape at objects of N
   elements or bytes: one of N bytes is past half a chunk, so it is alone in
   a huge chunk of its own, with a nursery or without. */
#ifndef LEN_ESCAPE
#define LEN_ESCAPE UINT32_C(0xFFFFFFFF)
#endif
_Static_assert(LEN_ESCAPE >= (UINT32_C(1) << 21), "an escaped object must be alone in a huge chunk: at least 2 MiB");
#define OBJ_CHUNK_MASK ((((uintptr_t)2) << 20) - 1)
#define CHUNK_LEN64_AT 16
static inline uint64_t *obj_len64_at(const Obj *o) { return (uint64_t *)(void *)(((uintptr_t)o & ~OBJ_CHUNK_MASK) + CHUNK_LEN64_AT); }
static inline uint64_t obj_length(const Obj *o) { return o->len < LEN_ESCAPE ? o->len : *obj_len64_at(o); }
static inline uint16_t obj_contag(const Obj *o) { return SHARED_READ(&o->contag); }
static inline void obj_set_contag(Obj *o, uint16_t c) { SHARED_WRITE(&o->contag, c); }
/* the header of a fresh object; the fields are the caller's to fill */
static inline void obj_init(Obj *o, int kind, uint16_t contag, uint32_t len) {
    o->kind = (uint8_t)kind;
    o->pad = 0;
    o->contag = contag;
    o->len = len;
}
/* ... of any length: one of the escape's in its huge chunk's header */
static inline void obj_init_long(Obj *o, int kind, uint16_t contag, uint64_t len) {
    obj_init(o, kind, contag, len < LEN_ESCAPE ? (uint32_t)len : LEN_ESCAPE);
    if (len >= LEN_ESCAPE) *obj_len64_at(o) = len;
}
static inline Value *obj_fields(Obj *o) { return OBJ_FIELDS(o); }
static inline const Value *obj_fields_c(const Obj *o) { return (const Value *)((const char *)(o) + sizeof(Obj)); }
static inline char *obj_bytes(Obj *o) { return OBJ_BYTES(o); }
static inline const char *obj_bytes_c(const Obj *o) { return (const char *)(o) + sizeof(Obj); }
/* a field's index has 64 bits: an array of the length escape has more than 2^32 */
static inline Value obj_field(const Obj *o, uint64_t i) { return SHARED_READ(&obj_fields_c(o)[i]); }
/* an element of an array of bytes, and one of an array of reals, as its bits */
static inline unsigned char obj_byte(const Obj *o, uint64_t i) { return (unsigned char)SHARED_READ(&obj_bytes_c(o)[i]); }
static inline void obj_set_byte(Obj *o, uint64_t i, int b) { SHARED_WRITE(&obj_bytes(o)[i], (char)b); }
static inline double obj_real(const Obj *o, uint64_t i) {
    uint64_t bits = SHARED_READ(&((const uint64_t *)(const void *)obj_bytes_c(o))[i]);
    double x;
    memcpy(&x, &bits, sizeof x);
    return x;
}
static inline void obj_set_real(Obj *o, uint64_t i, double x) {
    uint64_t bits;
    memcpy(&bits, &x, sizeof bits);
    SHARED_WRITE(&((uint64_t *)(void *)obj_bytes(o))[i], bits);
}
/* a field of a fresh object, being filled: no barrier */
static inline void obj_fill_field(Obj *o, uint64_t i, Value v) { OBJ_FIELDS(o)[i] = v; }
/* THE BARRIER: what a store into an object that exists does beside the
   store. Nothing today: the copier needs none. It is one operation, here
   for C and ms_set_field and ms_set_element for compiled code
   (runtime/register/jit/masm.c, and native code's sequences made from them),
   so that a collector that needs one writes its body in two places and
   finds every store already going through it. It sees what any barrier
   needs (docs/plans/garbage-collector-v2.md, D6): the VM whose heap it is
   (a nursery's range is the VM's), the object o, the field's address f and
   the value v stored, and it comes before the store, so that *f is still
   the value overwritten, which a snapshot barrier logs. Its body is
   gc_barrier, in runtime/vm.h, where the VM is known. RUNE_BARRIER_CARDS
   makes it a card mark, to measure what a barrier of that kind costs before
   there is a collector that reads the cards (docs/plans/heap-layout.md,
   M7): the card of the field's address, one byte for every 512 bytes of
   address, in a table the address is folded into. */
#ifdef RUNE_BARRIER_CARDS
#define CARD_SHIFT 9
#define CARD_COUNT ((uintptr_t)1 << 20)
extern uint8_t *rune_cards;   /* CARD_COUNT bytes (runtime/heap.c) */
#endif
struct VM;
static inline void gc_barrier(struct VM *vm, Obj *o, Value *f, Value v);
static inline void gc_barrier_code(struct VM *vm, Obj *o);
/* a store into an object that exists (ref_set, array_update, SETENV),
   through the barrier */
static inline void obj_set_field(struct VM *vm, Obj *o, uint64_t i, Value v) {
    Value *f = &OBJ_FIELDS(o)[i];
    gc_barrier(vm, o, f, v);
    SHARED_WRITE(f, v);
}

/* A FIELD THAT FIBERS SHARE (the structure Atomic and its primitives,
   atomic_*; the concurrent-runtime roadmap, D46 to D48): the word of a
   field of an object that exists, read, written, and read and written, each
   in one step, all of them in one order that every worker sees, which C's
   sequentially consistent operations give on every machine; a store goes
   through the barrier as obj_set_field's does. obj_swap_field compares the
   word, and nothing the word points to, and never fails where the field
   holds it. The JIT's (ms_exchange_field and the others,
   runtime/register/jit/masm.c) are the same operations. */
#if UINTPTR_MAX > UINT32_MAX
#define WORD_LOAD(f) __atomic_load_n(f, __ATOMIC_SEQ_CST)
#define WORD_EXCHANGE(f, v) __atomic_exchange_n(f, v, __ATOMIC_SEQ_CST)
#define WORD_SWAP(f, old, v) __atomic_compare_exchange_n(f, old, v, 0, __ATOMIC_SEQ_CST, __ATOMIC_SEQ_CST)
#else
#define WORD_LOAD(f) (*(f))
static inline Value WORD_EXCHANGE(Value *f, Value v) { Value old = *f; *f = v; return old; }
static inline int WORD_SWAP(Value *f, Value *old, Value v) { if (*f != *old) return 0; *f = v; return 1; }
#endif
static inline Value obj_field_atomic(const Obj *o, uint64_t i) { return WORD_LOAD(&obj_fields_c(o)[i]); }
static inline Value obj_exchange_field(struct VM *vm, Obj *o, uint64_t i, Value v) {
    Value *f = &OBJ_FIELDS(o)[i];
    gc_barrier(vm, o, f, v);
    return WORD_EXCHANGE(f, v);
}
/* v into the field where it holds old: whether it did. (Where it does not,
   what the barrier did is only a card looked at and an object kept without
   need.) */
static inline int obj_swap_field(struct VM *vm, Obj *o, uint64_t i, Value old, Value v) {
    Value *f = &OBJ_FIELDS(o)[i];
    gc_barrier(vm, o, f, v);
    return WORD_SWAP(f, &old, v);
}
/* whether the payload of an object of kind k, or of o, holds values the collector follows */
static inline int kind_has_fields(int k) {
    return k != K_STRING && k != K_REAL && k != K_BOX && k != K_BYTES && k != K_REALS;
}
static inline int obj_has_fields(const Obj *o) { return kind_has_fields(obj_kind(o)); }
/* how many of them it follows, from the first: every field; an
   indirection's one; none of a suspension under evaluation, or of a
   fiber's object, whose stack it takes apart (gc_fiber_reached). The kinds
   below K_THUNK, every one a program of SML makes, take one comparison. */
static inline uint32_t obj_scanned_fields(const Obj *o) {
    int k = obj_kind(o);
    if (k < K_THUNK) return o->len;
    return k == K_IND ? 1 : thunk_unevaluated(o->contag) ? o->len : 0;
}
/* ... of any object, one of the length escape too (obj_size_huge,
   runtime/vm.h, says where) */
static inline uint64_t obj_scanned_fields_huge(const Obj *o) {
    int k = obj_kind(o);
    if (k < K_THUNK) return obj_length(o);
    return k == K_IND ? 1 : thunk_unevaluated(o->contag) ? o->len : 0;
}
/* whether a frame's closure has the environment its code reads (ENV): a
   closure's, or a suspension's until its code says BLACKHOLE */
static inline int obj_has_env(const Obj *o) {
    int k = obj_kind(o);
    return k == K_CLOSURE || (k == K_THUNK && thunk_unevaluated(obj_contag(o)));   /* (whose claim another worker may be failing at) */
}
/* whether ENTER may run o's code with no more ado: a suspension not yet
   evaluated and no selector, one comparison of the header's first four
   bytes; and the same of a selector, which is not lazy ML's held */
static inline int obj_is_unentered(const Obj *o) {
    const Obj want = {.kind = K_THUNK, .contag = THUNK_UNEVALUATED};
    uint32_t w, h;
    memcpy(&w, &want, sizeof w);
#if defined(RUNE_ONE_WORKER) || UINTPTR_MAX == UINT32_MAX
    memcpy(&h, o, sizeof h);
#else
    typedef uint32_t __attribute__((may_alias)) HeaderStart;
    h = __atomic_load_n((const HeaderStart *)(const void *)o, __ATOMIC_RELAXED);
#endif
#ifdef RUNE_GC_BITS
    const Obj bits = {.kind = 0xff, .pad = (uint8_t)~OBJ_GC_BITS, .contag = 0xffff};
    uint32_t m;
    memcpy(&m, &bits, sizeof m);
    h &= m;
#endif
    return h == w;
}
static inline int obj_is_free_selector(const Obj *o) {
    unsigned c = SHARED_READ(&o->contag);
    return obj_kind_first(o) == K_THUNK && thunk_is_free_selector(c);
}
/* A fresh closure becomes a suspension of the same fields, in place
   (thunk_make): the kind rewritten, the bits beside it kept. */
static inline void obj_become_thunk(Obj *o) { o->kind = (uint8_t)((o->kind & OBJ_RAW_BITS) | K_THUNK); }
/* An array that nothing else holds becomes the vector of its fields, in
   place (array_freeze, which Vector.tabulate makes its vector with): the
   kind rewritten, the bits beside it kept. The two are laid out alike,
   and the fields were written through the barrier while it was an array. */
static inline void obj_freeze(Obj *o) { SHARED_WRITE(&o->kind, (uint8_t)((o->kind & OBJ_RAW_BITS) | K_TUPLE)); }   /* (which one that marks beside may be looking at: gc/beside.c) */
/* A suspension goes under evaluation (BLACKHOLE): a header write. What it
   held is let go; while the low-pause collector's cycle marks, the caller
   shades it first, as a store over it would (vm_blackhole, runtime/vm.h). */
static inline void obj_blackhole(Obj *o) { SHARED_WRITE(&o->contag, THUNK_BLACKHOLE); }
/* field 0 of one under evaluation, or held: whose it is (thunk_owned) */
static inline void obj_name(Obj *o, Value w) { SHARED_WRITE(&OBJ_FIELDS(o)[0], w); }
#if UINTPTR_MAX > UINT32_MAX
/* What several workers do to a suspension's state (runtime/fiber.c).
   The claim: o, which the caller found free (obj_is_unentered,
   obj_is_free_selector), held, in one step; 0, another has had it since. A
   state is never free again once it was claimed -- but lazy ML's, whose
   field 0 is then its function still -- so that what was read of o before
   is as it was. */
static inline int obj_claim(Obj *o) {
    uint16_t c = __atomic_load_n(&o->contag, __ATOMIC_RELAXED);
    if (thunk_state(c) != c || !thunk_unevaluated(c)) return 0;
    return __atomic_compare_exchange_n(&o->contag, &c, (uint16_t)(c | THUNK_HELD), 0, __ATOMIC_ACQUIRE, __ATOMIC_RELAXED);
}
/* one under evaluation waited for: 0, it is so no more, or was waited for */
static inline int obj_awaited(Obj *o) {
    uint16_t c = THUNK_BLACKHOLE;
    return __atomic_compare_exchange_n(&o->contag, &c, THUNK_BLACKHOLE | THUNK_WAITED, 0, __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE);
}
/* Its code, which has its value, or which a raise leaves, says that, and then
   looks for THUNK_WAITED: 1, nobody waits, and whoever comes to finds
   THUNK_UPDATED and looks again, so that field 0 is the caller's to write;
   0, somebody may, and it is under evaluation as it was. That the word is
   written before it is looked at is not this side's to see to, for it costs
   ten times what the two do: who waits has every thread do so, once, between
   its own two (sys_fence_others). The state's byte is the contag's low one. */
#if defined(__BYTE_ORDER__) && __BYTE_ORDER__ == __ORDER_BIG_ENDIAN__
#define CONTAG_STATE 1
#else
#define CONTAG_STATE 0
#endif
static inline int obj_settles(Obj *o) {
    uint8_t *c = (uint8_t *)&o->contag;
    __atomic_store_n(&c[CONTAG_STATE], THUNK_UPDATED, __ATOMIC_RELAXED);
    __atomic_signal_fence(__ATOMIC_SEQ_CST);
    if (!(__atomic_load_n(&c[1 - CONTAG_STATE], __ATOMIC_RELAXED) & THUNK_WAITED >> 8)) return 1;
    __atomic_store_n(&c[CONTAG_STATE], THUNK_BLACKHOLE, __ATOMIC_RELEASE);
    return 0;
}
#else
/* a machine of 32 bits has one worker: nobody else has it, and its loop of several (many_loop.c), which is built there too, never runs */
static inline int obj_claim(Obj *o) { (void)o; return 1; }
#endif
/* An object becomes an indirection to a value, in place (obj_is_ind: the
   writes alone): the header's kind
   is rewritten and the first field is the value, which is what a lazy front
   end's update of a suspension is (UPDATE; no program of SML does it). The
   store goes through the barrier, the object existing and the value being
   newer. The length stays, so the object keeps its size; the collector
   follows the first field alone, the others being dead from here on.
   (vm_update, runtime/vm.h, is what an UPDATE does.) */
static inline void obj_ind_kind(Obj *o) { SHARED_WRITE(&o->kind, (uint8_t)((o->kind & OBJ_RAW_BITS) | K_IND)); }
static inline void obj_is_ind(Obj *o, Value v) {
    /* the value first: another worker that finds the kind finds the value */
    SHARED_WRITE(&OBJ_FIELDS(o)[0], v);
    obj_ind_kind(o);
}
/* ... and before those the barriers of that */
static inline void obj_ind_barriers(struct VM *vm, Obj *o, Value v) {
    /* the fields after the first that the collector followed are let go as
       if overwritten: what a snapshot reaches by them is kept (the
       low-pause collector's cycle). Those of a suspension under evaluation
       were let go when it went under (obj_blackhole), and hold what may be
       gone since. A suspension not yet evaluated, whose code may run, has
       that code's globals taken first (gc_barrier_code). */
    gc_barrier_code(vm, o);
    uint32_t n = obj_kind(o) == K_THUNK && !thunk_unevaluated(obj_contag(o)) ? 0 : obj_scanned_fields(o);   /* (whose state another worker may ask about: obj_awaited) */
    for (uint32_t i = 1; i < n; i++) gc_barrier(vm, o, &OBJ_FIELDS(o)[i], mk_unit());
    gc_barrier(vm, o, &OBJ_FIELDS(o)[0], v);
}
static inline void obj_become_ind(struct VM *vm, Obj *o, Value v) {
    obj_ind_barriers(vm, o, v);
    obj_is_ind(o, v);
}

/* ---- sizes ---- */
/* the payload of an object, rounded to what the heap allocates: PAYLOAD_MIN
   bytes at least, so that a forwarding pointer fits, and a multiple of
   PAYLOAD_ALIGN: a word each under this layout, so that an object is its
   header and its fields, 8-aligned, and the least one 16 bytes */
#define PAYLOAD_ALIGN 8
#define PAYLOAD_MIN 8
/* What the layout keeps open (heap-layout M5). An object is its header and
   a payload in multiples of 8 in a heap that is 8-aligned, so bits 1 and 2
   of a pointer are zero. They are not to be used for anything: a later
   layout gives them a code -- two shapes of object without a header, and a
   lazy front end's "evaluated" (D4 C) -- and the mask that reads a pointer
   then comes with whichever uses a code first; nothing masks them today,
   since nothing sets them. heap_init and the collector check the heap's
   alignment where they get one. */
#define PTR_SPARE_BITS ((Value)6)
_Static_assert(PAYLOAD_ALIGN % 8 == 0 && PAYLOAD_MIN % 8 == 0 && sizeof(struct Obj) % 8 == 0,
               "an object is 8-aligned: bits 1 and 2 of a pointer are free");
static inline int ptr_spare_clear(Value v) { return (v & PTR_SPARE_BITS) == 0; }
static inline size_t payload_size(size_t bytes) {
    size_t r = (bytes + PAYLOAD_ALIGN - 1) & ~(size_t)(PAYLOAD_ALIGN - 1);
    return r < PAYLOAD_MIN ? PAYLOAD_MIN : r;
}
/* the payload a new object of kind and len needs, before rounding: worked
   out in 64 bits, and SIZE_MAX where it does not fit a size_t -- on a 32-bit
   machine, 2^29 fields or more -- which no allocation grants (vm_alloc,
   vm_try_alloc). Of a length of 64 bits, the escape's (_long), and of a
   header's 32, which every object's size in a collection is: the same
   computation, written twice so that the 32-bit one compiles as it did
   (an allocation's code moved by the one written in terms of the other). */
static inline size_t obj_payload_bytes_long(int kind, uint64_t len) {
    uint64_t b = kind == K_STRING || kind == K_BYTES ? len
               : kind == K_REAL || kind == K_BOX ? 8
               : kind == K_REALS ? len * 8
               : len * sizeof(Value);
#if SIZE_MAX < UINT64_MAX
    if (b > SIZE_MAX) return SIZE_MAX;
#endif
    return (size_t)b;
}
static inline size_t obj_payload_bytes(int kind, uint32_t len) {
    uint64_t b = kind == K_STRING || kind == K_BYTES ? (uint64_t)len
               : kind == K_REAL || kind == K_BOX ? 8
               : kind == K_REALS ? (uint64_t)len * 8
               : (uint64_t)len * sizeof(Value);
#if SIZE_MAX < UINT64_MAX
    if (b > SIZE_MAX) return SIZE_MAX;
#endif
    return (size_t)b;
}
static inline size_t obj_size_of(int kind, uint32_t len) { return sizeof(Obj) + payload_size(obj_payload_bytes(kind, len)); }
static inline size_t obj_size_of_long(int kind, uint64_t len) { return sizeof(Obj) + payload_size(obj_payload_bytes_long(kind, len)); }
/* whether an object of this kind may have this length: the fields that the
   code of every engine reads without a look at the length are there. What
   an image is asked of each of its objects (runtime/image.c); nothing makes
   another. */
static inline int kind_takes_length(int kind, uint32_t len) {
    switch (kind) {
    case K_REF: case K_EXNCON: case K_REAL: case K_BOX: return len == 1;
    case K_EXN: return len == 2;
    case K_CON: case K_CLOSURE: case K_THUNK: case K_IND: return len >= 1;
    default: return 1;
    }
}
/* what the heap gives an object of that payload: the header and the rounded
   payload, or SIZE_MAX where that does not fit a size_t (no object of an
   existing heap comes near: this is for a request) */
static inline size_t obj_alloc_size(size_t payload_bytes) {
    if (payload_bytes > SIZE_MAX - sizeof(Obj) - PAYLOAD_ALIGN - PAYLOAD_MIN) return SIZE_MAX;
    return sizeof(Obj) + payload_size(payload_bytes);
}
/* the same as constant expressions (a case label): the size of an object of n fields */
#define PAYLOAD_SIZE_CONST(b) (((b) + PAYLOAD_ALIGN - 1) / PAYLOAD_ALIGN * PAYLOAD_ALIGN < PAYLOAD_MIN ? PAYLOAD_MIN : ((b) + PAYLOAD_ALIGN - 1) / PAYLOAD_ALIGN * PAYLOAD_ALIGN)
#define OBJ_SIZE_FIELDS(n) (sizeof(Obj) + PAYLOAD_SIZE_CONST((n) * sizeof(Value)))
/* the least an object takes: its header (an image's scan stops short of one) */
#define OBJ_HEADER_SIZE sizeof(Obj)

/* ---- what needs the heap (runtime/heap.c): a real or an int that does not fit the word ---- */
struct VM;
Value mk_real(struct VM *vm, double d);          /* encoded, or a K_REAL box: the VM's own for zero, the infinities and NaN */
Value mk_int_vm(struct VM *vm, int64_t i);       /* an int: an immediate; one that does not fit is a fatal error (the callers keep to 63 bits), or a K_BOX under RUNE_INT64 */
Value mk_word_vm(struct VM *vm, uint64_t w);     /* a word: its low 63 bits; or all 64, with a K_BOX, under RUNE_INT64 */
Value mk_int64_vm(struct VM *vm, int64_t i);     /* an Int64.int: an immediate, or a K_BOX */
Value mk_word64_vm(struct VM *vm, uint64_t w);   /* a Word64.word: an immediate, or a K_BOX */
Value mk_box_vm(struct VM *vm, uint64_t bits);   /* the K_BOX of a number that has no immediate */

/* ---- forwarding (runtime/heap.c): a copied object points at its copy ---- */
static inline int obj_forwarded(const Obj *o) { return obj_kind(o) == K_FORWARD; }
static inline Obj *obj_forwarding(const Obj *o) { Obj *n; memcpy(&n, obj_bytes_c(o), sizeof n); return n; }
static inline void obj_forward(Obj *o, Obj *to) { o->kind = K_FORWARD; memcpy(OBJ_BYTES(o), &to, sizeof to); }

/* Whether the collector may give a field that points to v what v holds:
   v an indirection no frame runs (PAD_RUNNING), whose value is no
   suspension and no indirection itself -- looked at through its forwarding
   pointer where this collection has copied it already. A suspension's
   value may be a suspension ('a susp susp, which lazy ML has and Haskell
   cannot make): a field that held the outer must not come to hold the
   inner, whose force would then run it (the haskell98 roadmap's D57, M26;
   E2's kernels/nested.sml). Asked only where a function of the program
   says UPDATE and not BLACKHOLE (Program's reruns); elsewhere every
   indirection is shortcut, as before. */
static inline int ind_may_shortcut(Value v) {
    const Obj *o = val_ptr(v);
    if (obj_kind(o) != K_IND || obj_pad_has(o, PAD_RUNNING)) return 0;
    Value w = OBJ_FIELDS(o)[0];
    if (!val_is_ptr(w)) return 1;
    const Obj *t = val_ptr(w);
    if (obj_forwarded(t)) t = obj_forwarding(t);
    int k = obj_kind(t);
    return k != K_THUNK && k != K_IND;
}

#endif

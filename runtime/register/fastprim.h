/* The common case of the primitives done inline, in runtime/register's loop
   from the registers, with nothing pushed: PRIM asks prim_fast first
   (src/isa/regs.sml). It gives the result runtime/prims.c would give, or 0 to
   say the primitive is to give it -- an overflow, a divisor of zero or of
   ~1, an index out of bounds, a real or a pointer for `=`, an argument of
   the wrong kind, which the primitive raises or reports -- and never a
   different result: tests/opt/prims.sml runs every one on its edge cases on
   both VMs (scripts/check-register.sh), and a PRIM counts one either way. A
   primitive that stores into the heap (ref_set, array_update) stores
   through HEAP_STORE, where a collector's write barrier goes, and an atomic
   one through the operations of value.h that have it (A field that fibers
   share). */
#ifndef RUNE_FASTPRIM_H
#define RUNE_FASTPRIM_H

#include "vm.h"
#include <math.h>

#ifdef RUNE_CENSUS
/* the value stored is always the last argument, register L[n-1] */
#define CENSUS_FAST_STORE(obj, i, v) census_store_fast((obj), (uint64_t)(i), (v), read_i32(L + 4 * (size_t)(n - 1)))
#define HEAP_STORE(obj, i, v) (CENSUS_FAST_STORE(obj, i, v), obj_set_field(vm, (obj), (uint32_t)(i), (v)))
void census_store_fast(Obj *o, uint64_t i, Value v, int32_t reg);
#else
#define CENSUS_FAST_STORE(obj, i, v) ((void)0)
#define HEAP_STORE(obj, i, v) obj_set_field(vm, (obj), (uint32_t)(i), (v))
#endif

/* LESS, EQUAL or GREATER, the nullary constructors 0, 1 and 2 (TAG_LESS, ...) */
static inline Value fast_order(int lt, int gt) { return mk_con0(1 + gt - lt); }
/* the order of two strings, str_cmp's (runtime/prims.c): their bytes as
   unsigned, then their lengths */
static inline int fast_str_cmp(const Obj *a, const Obj *b) {
    uint32_t la = obj_len(a), lb = obj_len(b);   /* neither of the escape (OBJ_SHORT) */
    int c = memcmp(obj_bytes_c(a), obj_bytes_c(b), la < lb ? la : lb);
    return c ? c : la < lb ? -1 : la > lb;
}
/* `=` where values_equal (runtime/runtime.c) need not walk (performance
   M5, as the JIT's code has it: masm.c, ms_equal_heap): 1 or 0, or -1 for
   the primitive -- a tuple, a constructor, an exception, a real's box
   against itself (a NaN) */
static inline int fast_equal(Value a, Value b) {
    if (val_is_imm(a) && val_is_imm(b)) return a == b;   /* val_same_imm of two immediates */
    if (val_is_imm(a) || val_is_imm(b)) return 0;        /* an immediate is never a box's number, nor an object */
    if (a == b) return obj_kind(val_ptr(a)) == K_REAL ? -1 : 1;
    const Obj *x = val_ptr(a), *y = val_ptr(b);
    if (obj_kind(x) != obj_kind(y)) return 0;
    switch (obj_kind(x)) {
    case K_STRING:
        if (obj_len(x) != obj_len(y)) return 0;
        if (obj_len(x) == LEN_ESCAPE) return -1;   /* the length escape (value.h): the primitive's */
        return memcmp(obj_bytes_c(x), obj_bytes_c(y), obj_len(x)) == 0;
    case K_REF: case K_ARRAY: case K_BYTES: case K_REALS: case K_CLOSURE: case K_EXNCON: return 0;   /* their identity */
    case K_BOX: return box_bits(a) == box_bits(b);
    default: return -1;
    }
}
/* the word (heap-layout M5): a fast path never allocates, so a result the
   word cannot hold -- an int beyond 63 bits (Overflow, or a box under
   RUNE_INT64), an Int64.int or a Word64.word beyond them (a box), a real
   outside the encoding -- answers 0 and the primitive does it; a word
   wraps at 63 bits (under RUNE_INT64 one with its top bit set is a box) */
#define FAST_INT64(v) do { int64_t v_ = (v); if (!int_fits(v_)) return 0; r = mk_imm(v_); } while (0)
#define FAST_WORD64(w) do { uint64_t w_ = (w); if (!word_fits(w_)) return 0; r = mk_imm((int64_t)w_); } while (0)
#define FAST_INT(v) do { if (!int_fits(v)) return 0; r = mk_int(v); } while (0)
#ifdef RUNE_INT64
#define FAST_WORD(w) do { uint64_t w_ = (w); if (!word_fits(w_)) return 0; r = mk_word(w_); } while (0)
#else
#define FAST_WORD(w) do { r = mk_word((w) & ((UINT64_C(1) << 63) - 1)); } while (0)
#endif
/* a real that has no immediate: one of the VM's boxes (zero, the infinities, NaN), or the primitive's to box */
#define FAST_REAL(d) do { \
        double d_ = (d); \
        if (!mk_real_imm(d_, &r)) { \
            int k_ = real_box_of(real_bits(d_)); \
            if (k_ < 0 || !vm->shared->real_boxes[k_]) return 0; \
            r = mk_ptr(vm->shared->real_boxes[k_]); \
        } \
    } while (0)

static inline int fast_add(int64_t a, int64_t b, int64_t *r) {
#if defined(__GNUC__)
    return !__builtin_add_overflow(a, b, r);
#else
    if ((b > 0 && a > INT64_MAX - b) || (b < 0 && a < INT64_MIN - b)) return 0;
    *r = a + b; return 1;
#endif
}
static inline int fast_sub(int64_t a, int64_t b, int64_t *r) {
#if defined(__GNUC__)
    return !__builtin_sub_overflow(a, b, r);
#else
    if ((b < 0 && a > INT64_MAX + b) || (b > 0 && a < INT64_MIN + b)) return 0;
    *r = a - b; return 1;
#endif
}
static inline int fast_mul(int64_t a, int64_t b, int64_t *r) {
#if defined(__GNUC__)
    return !__builtin_mul_overflow(a, b, r);
#else
    /* asked before it is made: a product that overflows has no value in C */
    if (b == -1) { if (a == INT64_MIN) return 0; *r = -a; return 1; }
    if (b > 0 && (a > INT64_MAX / b || a < INT64_MIN / b)) return 0;
    if (b < 0 && (a < INT64_MAX / b || a > INT64_MIN / b)) return 0;
    *r = a * b; return 1;
#endif
}

/* The primitives that write a cell that fibers share (the structure Atomic;
   runtime/prims.c) -- a ref's field or an array's element --, tried where
   prim_fast has given 0, by a call: in line in the loop they cost every
   PRIM of it the registers they need. PRIM's primitive and destination are
   the two operands before L. A swap that fails is done, and false; a sum
   that is no immediate int is the primitive's. */
#if defined(__GNUC__)
__attribute__((noinline, unused))   /* (compile.c asks for prim_fast alone) */
#endif
static int prim_fast_shared(VM *vm, Value *base, const uint8_t *L) {
#define ARGUMENT(k) base[read_i32(L + 4 * (k))]
#define CELL do { if (!val_is_ptr(cell) || obj_kind(val_ptr(cell)) != K_REF) return 0; } while (0)
#define ELEMENT do { \
        if (!val_is_ptr(cell) || obj_kind(val_ptr(cell)) != K_ARRAY || !val_is(y, T_INT)) return 0; \
        if (val_imm(y) < 0 || (uint64_t)val_imm(y) >= obj_len(val_ptr(cell))) return 0; \
    } while (0)
    int prim = read_i32(L - 8);
    Value cell = ARGUMENT(0), y = ARGUMENT(1), v, r;
    int swapped;
#ifdef RUNE_CENSUS
    uint32_t n = prim_arity[prim];
#endif
    switch (prim) {
    case PRIM_atomic_set: CELL; CENSUS_FAST_STORE(val_ptr(cell), 0, y); obj_exchange_field(vm, val_ptr(cell), 0, y); r = mk_unit(); break;
    case PRIM_atomic_exchange: CELL; CENSUS_FAST_STORE(val_ptr(cell), 0, y); r = obj_exchange_field(vm, val_ptr(cell), 0, y); break;
    case PRIM_atomic_swap:
        CELL; v = ARGUMENT(2);
        swapped = obj_swap_field(vm, val_ptr(cell), 0, y, v);
        if (swapped) CENSUS_FAST_STORE(val_ptr(cell), 0, v);
        r = mk_bool(swapped); break;
    case PRIM_atomic_add: {
        int64_t sum;
        CELL; if (!val_is_imm(y)) return 0;
        do {
            r = obj_field_atomic(val_ptr(cell), 0);
            if (!val_is_imm(r) || !fast_add(val_imm(r), val_imm(y), &sum) || !int_fits(sum)) return 0;
        } while (!obj_swap_field(vm, val_ptr(cell), 0, r, mk_imm(sum)));
        break;
    }
    case PRIM_atomic_array_set:
        ELEMENT; v = ARGUMENT(2); CENSUS_FAST_STORE(val_ptr(cell), val_imm(y), v);
        obj_exchange_field(vm, val_ptr(cell), (uint64_t)val_imm(y), v); r = mk_unit(); break;
    case PRIM_atomic_array_exchange:
        ELEMENT; v = ARGUMENT(2); CENSUS_FAST_STORE(val_ptr(cell), val_imm(y), v);
        r = obj_exchange_field(vm, val_ptr(cell), (uint64_t)val_imm(y), v); break;
    case PRIM_atomic_array_swap:
        ELEMENT; v = ARGUMENT(3);
        swapped = obj_swap_field(vm, val_ptr(cell), (uint64_t)val_imm(y), ARGUMENT(2), v);
        if (swapped) CENSUS_FAST_STORE(val_ptr(cell), val_imm(y), v);
        r = mk_bool(swapped); break;
    default: return 0;
    }
#undef ARGUMENT
#undef CELL
#undef ELEMENT
    CENSUS_PRIM_RESULT(prim, r);
    base[read_i32(L - 4)] = r;
    return 1;
}

/* prim of the n registers of L, into *out: 1 when done, 0 for the
   primitive to do. The arguments are read where they are and every one is
   read before *out is written, since *out may be one of them. In the loop,
   inlined: a call for each PRIM, with the switch's table behind it, cost
   as much as the work. */
#if defined(__GNUC__)
__attribute__((always_inline))
#endif
static inline int prim_fast(VM *vm, int prim, uint32_t n, const Value *base, const uint8_t *L, Value *out) {
    const Value *x, *y, *z;
    Value r;
    if (n == 0 || n > 3) return 0;
    x = &base[read_i32(L)];
    y = n > 1 ? &base[read_i32(L + 4)] : x;
    z = n > 2 ? &base[read_i32(L + 8)] : x;
#define INT2 if (!val_is(*x, T_INT) || !val_is(*y, T_INT)) return 0
#define WORD2 if (!val_is(*x, T_WORD) || !val_is(*y, T_WORD)) return 0
#define REAL2 if (!val_is(*x, T_REAL) || !val_is(*y, T_REAL)) return 0
#define CHAR2 if (!val_is(*x, T_CHAR) || !val_is(*y, T_CHAR)) return 0
#define OBJ(v, k) if (!val_is(*(v), T_PTR) || obj_kind(val_ptr(*(v))) != (k)) return 0
/* ... and not of the length escape (value.h), which the primitive takes,
   so that the lengths here are the headers' */
#define OBJ_SHORT(v, k) if (!val_is(*(v), T_PTR) || obj_kind(val_ptr(*(v))) != (k) || obj_len(val_ptr(*(v))) == LEN_ESCAPE) return 0
    switch (prim) {
    /* `=` where values_equal need not walk: immediates, identity, kinds,
       refs and arrays, boxes of numbers, strings (performance M5) */
    case PRIM_poly_eq: { int e = fast_equal(*x, *y); if (e < 0) return 0; r = mk_bool(e); break; }
    /* the identity of two values (p_ptr_eq): their words, or two boxes' bits */
    case PRIM_ptr_eq:
        r = mk_bool(*x == *y || (val_is_ptr(*x) && val_is_ptr(*y) && obj_kind(val_ptr(*x)) == K_BOX
                                 && obj_kind(val_ptr(*y)) == K_BOX && box_bits(*x) == box_bits(*y)));
        break;
    case PRIM_imm_eq:
        if (val_is(*x, T_PTR) || val_is(*y, T_PTR)) return 0;
        r = mk_bool(val_same_imm(*x, *y)); break;

    case PRIM_int_add: { INT2; int64_t v; if (!fast_add(val_imm(*x), val_imm(*y), &v) || !int_fits(v)) return 0; r = mk_int(v); break; }
    case PRIM_int_sub: { INT2; int64_t v; if (!fast_sub(val_imm(*x), val_imm(*y), &v) || !int_fits(v)) return 0; r = mk_int(v); break; }
    case PRIM_int_mul: { INT2; int64_t v; if (!fast_mul(val_imm(*x), val_imm(*y), &v) || !int_fits(v)) return 0; r = mk_int(v); break; }
    /* a divisor of 0 or ~1 (where the quotient may overflow) is the primitive's */
    case PRIM_int_div: {
        INT2; if (val_imm(*y) == 0 || val_imm(*y) == -1) return 0;
        int64_t q = val_imm(*x) / val_imm(*y);
        if ((val_imm(*x) % val_imm(*y) != 0) && ((val_imm(*x) < 0) != (val_imm(*y) < 0))) q--;
        FAST_INT(q); break;
    }
    case PRIM_int_mod: {
        INT2; if (val_imm(*y) == 0 || val_imm(*y) == -1) return 0;
        int64_t m = val_imm(*x) % val_imm(*y);
        if (m != 0 && ((m < 0) != (val_imm(*y) < 0))) m += val_imm(*y);
        FAST_INT(m); break;
    }
    case PRIM_int_quot: INT2; if (val_imm(*y) == 0 || val_imm(*y) == -1) return 0; FAST_INT(val_imm(*x) / val_imm(*y)); break;
    case PRIM_int_rem: INT2; if (val_imm(*y) == 0 || val_imm(*y) == -1) return 0; FAST_INT(val_imm(*x) % val_imm(*y)); break;
    case PRIM_int_neg: if (!val_is(*x, T_INT) || val_imm(*x) == INT64_MIN) return 0; FAST_INT(-val_imm(*x)); break;
    case PRIM_int_lt: INT2; r = mk_bool(val_imm(*x) < val_imm(*y)); break;
    case PRIM_int_le: INT2; r = mk_bool(val_imm(*x) <= val_imm(*y)); break;
    case PRIM_int_gt: INT2; r = mk_bool(val_imm(*x) > val_imm(*y)); break;
    case PRIM_int_ge: INT2; r = mk_bool(val_imm(*x) >= val_imm(*y)); break;
    case PRIM_int_order: INT2; r = fast_order(val_imm(*x) < val_imm(*y), val_imm(*x) > val_imm(*y)); break;
    case PRIM_int_to_char: if (!val_is(*x, T_INT) || val_imm(*x) < 0 || val_imm(*x) > 255) return 0; r = mk_char(val_imm(*x)); break;

    /* an int modulo its bits, and its bits (the haskell2010 roadmap's D21
       and D22; runtime/prims.c): what the int's word holds, which under
       RUNE_INT64 a result past 63 bits is not (a box, the primitive's); a
       divisor of 0 the primitive's, and of ~1 the negation */
    case PRIM_int_add_wrap: INT2; FAST_INT(int_wrap((uint64_t)val_imm(*x) + (uint64_t)val_imm(*y))); break;
    case PRIM_int_sub_wrap: INT2; FAST_INT(int_wrap((uint64_t)val_imm(*x) - (uint64_t)val_imm(*y))); break;
    case PRIM_int_mul_wrap: INT2; FAST_INT(int_wrap((uint64_t)val_imm(*x) * (uint64_t)val_imm(*y))); break;
    case PRIM_int_neg_wrap: if (!val_is(*x, T_INT)) return 0; FAST_INT(int_wrap(0 - (uint64_t)val_imm(*x))); break;
    case PRIM_int_abs_wrap:
        if (!val_is(*x, T_INT)) return 0;
        FAST_INT(int_wrap(val_imm(*x) < 0 ? 0 - (uint64_t)val_imm(*x) : (uint64_t)val_imm(*x))); break;
    case PRIM_int_quot_wrap:
        INT2; if (val_imm(*y) == 0) return 0;
        if (val_imm(*y) == -1) { FAST_INT(int_wrap(0 - (uint64_t)val_imm(*x))); break; }
        FAST_INT(val_imm(*x) / val_imm(*y)); break;
    case PRIM_int_div_wrap: {
        INT2; if (val_imm(*y) == 0) return 0;
        if (val_imm(*y) == -1) { FAST_INT(int_wrap(0 - (uint64_t)val_imm(*x))); break; }
        int64_t q = val_imm(*x) / val_imm(*y);
        if ((val_imm(*x) % val_imm(*y) != 0) && ((val_imm(*x) < 0) != (val_imm(*y) < 0))) q--;
        FAST_INT(q); break;
    }
    case PRIM_int_andb: INT2; FAST_INT(val_imm(*x) & val_imm(*y)); break;
    case PRIM_int_orb: INT2; FAST_INT(val_imm(*x) | val_imm(*y)); break;
    case PRIM_int_xorb: INT2; FAST_INT(val_imm(*x) ^ val_imm(*y)); break;
    case PRIM_int_notb: if (!val_is(*x, T_INT)) return 0; FAST_INT(~val_imm(*x)); break;
    case PRIM_int_lsl: INT2; FAST_INT(int_wrap((uint64_t)val_imm(*y) >= 64 ? 0 : (uint64_t)val_imm(*x) << val_imm(*y))); break;
    case PRIM_int_lsr: INT2; FAST_INT(int_wrap((uint64_t)val_imm(*y) >= 64 ? 0 : int_unsigned(val_imm(*x)) >> val_imm(*y))); break;
    case PRIM_int_asr: {
        INT2;
        uint64_t sign = val_imm(*x) < 0 ? UINT64_MAX : 0;
        FAST_INT((int64_t)((((uint64_t)val_imm(*x) ^ sign) >> ((uint64_t)val_imm(*y) >= 64 ? 63 : val_imm(*y))) ^ sign)); break;
    }

    /* IntInf.int (haskell98 M31): two immediates, as an int's are; a large
       operand, a result past 63 bits, or a divisor of 0 or ~1 the
       primitive's (p_intinf_add and the rest), which makes a large value.
       An immediate is tested as such, never as T_INT, which under
       RUNE_INT64 takes a box: no box is an IntInf.int. */
#define IMM2 if (!val_is_imm(*x) || !val_is_imm(*y)) return 0
    case PRIM_intinf_add: { IMM2; int64_t v; if (!fast_add(val_imm(*x), val_imm(*y), &v) || !int_fits(v)) return 0; r = mk_imm(v); break; }
    case PRIM_intinf_sub: { IMM2; int64_t v; if (!fast_sub(val_imm(*x), val_imm(*y), &v) || !int_fits(v)) return 0; r = mk_imm(v); break; }
    case PRIM_intinf_mul: { IMM2; int64_t v; if (!fast_mul(val_imm(*x), val_imm(*y), &v) || !int_fits(v)) return 0; r = mk_imm(v); break; }
    case PRIM_intinf_div: {
        IMM2; if (val_imm(*y) == 0 || val_imm(*y) == -1) return 0;
        int64_t q = val_imm(*x) / val_imm(*y);
        if ((val_imm(*x) % val_imm(*y) != 0) && ((val_imm(*x) < 0) != (val_imm(*y) < 0))) q--;
        r = mk_imm(q); break;
    }
    case PRIM_intinf_mod: {
        IMM2; if (val_imm(*y) == 0 || val_imm(*y) == -1) return 0;
        int64_t m = val_imm(*x) % val_imm(*y);
        if (m != 0 && ((m < 0) != (val_imm(*y) < 0))) m += val_imm(*y);
        r = mk_imm(m); break;
    }
    case PRIM_intinf_quot: IMM2; if (val_imm(*y) == 0 || val_imm(*y) == -1) return 0; r = mk_imm(val_imm(*x) / val_imm(*y)); break;
    case PRIM_intinf_rem: IMM2; if (val_imm(*y) == 0 || val_imm(*y) == -1) return 0; r = mk_imm(val_imm(*x) % val_imm(*y)); break;
    case PRIM_intinf_neg: if (!val_is_imm(*x) || val_imm(*x) == IMM_MIN) return 0; r = mk_imm(-val_imm(*x)); break;
    case PRIM_intinf_lt: IMM2; r = mk_bool(val_imm(*x) < val_imm(*y)); break;
    case PRIM_intinf_le: IMM2; r = mk_bool(val_imm(*x) <= val_imm(*y)); break;
    case PRIM_intinf_gt: IMM2; r = mk_bool(val_imm(*x) > val_imm(*y)); break;
    case PRIM_intinf_ge: IMM2; r = mk_bool(val_imm(*x) >= val_imm(*y)); break;
    case PRIM_intinf_order: IMM2; r = fast_order(val_imm(*x) < val_imm(*y), val_imm(*x) > val_imm(*y)); break;
    /* an immediate is the same word as an int and as an IntInf.int */
    case PRIM_intinf_from_int: case PRIM_intinf_to_int: case PRIM_intinf_to_int_wrap: if (!val_is_imm(*x)) return 0; r = *x; break;
#undef IMM2

    case PRIM_word_add: WORD2; FAST_WORD(val_word(*x) + val_word(*y)); break;
    case PRIM_word_sub: WORD2; FAST_WORD(val_word(*x) - val_word(*y)); break;
    case PRIM_word_mul: WORD2; FAST_WORD(val_word(*x) * val_word(*y)); break;
    case PRIM_word_div: WORD2; if (val_word(*y) == 0) return 0; FAST_WORD(val_word(*x) / val_word(*y)); break;
    case PRIM_word_mod: WORD2; if (val_word(*y) == 0) return 0; FAST_WORD(val_word(*x) % val_word(*y)); break;
    case PRIM_word_lt: WORD2; r = mk_bool(val_word(*x) < val_word(*y)); break;
    case PRIM_word_le: WORD2; r = mk_bool(val_word(*x) <= val_word(*y)); break;
    case PRIM_word_gt: WORD2; r = mk_bool(val_word(*x) > val_word(*y)); break;
    case PRIM_word_ge: WORD2; r = mk_bool(val_word(*x) >= val_word(*y)); break;
    case PRIM_word_order: WORD2; r = fast_order(val_word(*x) < val_word(*y), val_word(*x) > val_word(*y)); break;
    case PRIM_word_andb: WORD2; FAST_WORD(val_word(*x) & val_word(*y)); break;
    case PRIM_word_orb: WORD2; FAST_WORD(val_word(*x) | val_word(*y)); break;
    case PRIM_word_xorb: WORD2; FAST_WORD(val_word(*x) ^ val_word(*y)); break;
    case PRIM_word_notb: if (!val_is(*x, T_WORD)) return 0; FAST_WORD(~val_word(*x)); break;
    case PRIM_word_lsl: WORD2; FAST_WORD(val_word(*y) >= 64 ? 0 : val_word(*x) << val_word(*y)); break;
    case PRIM_word_lsr: WORD2; FAST_WORD(val_word(*y) >= 64 ? 0 : val_word(*x) >> val_word(*y)); break;
    case PRIM_word_to_int: if (!val_is(*x, T_WORD) || val_word(*x) > (uint64_t)INT64_MAX) return 0; FAST_INT((int64_t)val_word(*x)); break;
    case PRIM_word_to_int_x: if (!val_is(*x, T_WORD)) return 0; FAST_INT(word_as_int(val_word(*x))); break;
    case PRIM_word_from_int: if (!val_is(*x, T_INT)) return 0; FAST_WORD((uint64_t)val_imm(*x)); break;

    /* Int64.int and Word64.word: the operands immediates or boxes, the result an immediate or the primitive's */
#define I64_2 if (!val_is_num64(*x) || !val_is_num64(*y)) return 0
#define I64_1 if (!val_is_num64(*x)) return 0
    case PRIM_int64_add: { I64_2; int64_t v; if (!fast_add(val_int64(*x), val_int64(*y), &v)) return 0; FAST_INT64(v); break; }
    case PRIM_int64_sub: { I64_2; int64_t v; if (!fast_sub(val_int64(*x), val_int64(*y), &v)) return 0; FAST_INT64(v); break; }
    case PRIM_int64_mul: { I64_2; int64_t v; if (!fast_mul(val_int64(*x), val_int64(*y), &v)) return 0; FAST_INT64(v); break; }
    case PRIM_int64_div: {
        I64_2; int64_t a = val_int64(*x), b = val_int64(*y); if (b == 0 || b == -1) return 0;
        int64_t q = a / b;
        if ((a % b != 0) && ((a < 0) != (b < 0))) q--;
        FAST_INT64(q); break;
    }
    case PRIM_int64_mod: {
        I64_2; int64_t a = val_int64(*x), b = val_int64(*y); if (b == 0 || b == -1) return 0;
        int64_t m = a % b;
        if (m != 0 && ((m < 0) != (b < 0))) m += b;
        FAST_INT64(m); break;
    }
    case PRIM_int64_quot: I64_2; if (val_int64(*y) == 0 || val_int64(*y) == -1) return 0; FAST_INT64(val_int64(*x) / val_int64(*y)); break;
    case PRIM_int64_rem: I64_2; if (val_int64(*y) == 0 || val_int64(*y) == -1) return 0; FAST_INT64(val_int64(*x) % val_int64(*y)); break;
    case PRIM_int64_neg: I64_1; if (val_int64(*x) == INT64_MIN) return 0; FAST_INT64(-val_int64(*x)); break;
    case PRIM_int64_lt: I64_2; r = mk_bool(val_int64(*x) < val_int64(*y)); break;
    case PRIM_int64_le: I64_2; r = mk_bool(val_int64(*x) <= val_int64(*y)); break;
    case PRIM_int64_gt: I64_2; r = mk_bool(val_int64(*x) > val_int64(*y)); break;
    case PRIM_int64_ge: I64_2; r = mk_bool(val_int64(*x) >= val_int64(*y)); break;
    case PRIM_int64_order: I64_2; r = fast_order(val_int64(*x) < val_int64(*y), val_int64(*x) > val_int64(*y)); break;
    case PRIM_int64_to_int: I64_1; FAST_INT(val_int64(*x)); break;
    case PRIM_int64_from_int: if (!val_is(*x, T_INT)) return 0; FAST_INT64(val_imm(*x)); break;

    case PRIM_word64_add: I64_2; FAST_WORD64(val_word64(*x) + val_word64(*y)); break;
    case PRIM_word64_sub: I64_2; FAST_WORD64(val_word64(*x) - val_word64(*y)); break;
    case PRIM_word64_mul: I64_2; FAST_WORD64(val_word64(*x) * val_word64(*y)); break;
    case PRIM_word64_div: I64_2; if (val_word64(*y) == 0) return 0; FAST_WORD64(val_word64(*x) / val_word64(*y)); break;
    case PRIM_word64_mod: I64_2; if (val_word64(*y) == 0) return 0; FAST_WORD64(val_word64(*x) % val_word64(*y)); break;
    case PRIM_word64_lt: I64_2; r = mk_bool(val_word64(*x) < val_word64(*y)); break;
    case PRIM_word64_le: I64_2; r = mk_bool(val_word64(*x) <= val_word64(*y)); break;
    case PRIM_word64_gt: I64_2; r = mk_bool(val_word64(*x) > val_word64(*y)); break;
    case PRIM_word64_ge: I64_2; r = mk_bool(val_word64(*x) >= val_word64(*y)); break;
    case PRIM_word64_order: I64_2; r = fast_order(val_word64(*x) < val_word64(*y), val_word64(*x) > val_word64(*y)); break;
    case PRIM_word64_andb: I64_2; FAST_WORD64(val_word64(*x) & val_word64(*y)); break;
    case PRIM_word64_orb: I64_2; FAST_WORD64(val_word64(*x) | val_word64(*y)); break;
    case PRIM_word64_xorb: I64_2; FAST_WORD64(val_word64(*x) ^ val_word64(*y)); break;
    case PRIM_word64_notb: I64_1; FAST_WORD64(~val_word64(*x)); break;
    case PRIM_word64_lsl: if (!val_is_num64(*x) || !val_is(*y, T_WORD)) return 0; FAST_WORD64(val_word(*y) >= 64 ? 0 : val_word64(*x) << val_word(*y)); break;
    case PRIM_word64_lsr: if (!val_is_num64(*x) || !val_is(*y, T_WORD)) return 0; FAST_WORD64(val_word(*y) >= 64 ? 0 : val_word64(*x) >> val_word(*y)); break;
    case PRIM_word64_to_int: I64_1; if (val_word64(*x) > (uint64_t)INT64_MAX) return 0; FAST_INT((int64_t)val_word64(*x)); break;
    case PRIM_word64_to_int_x: I64_1; FAST_INT((int64_t)val_word64(*x)); break;
    case PRIM_word64_from_int: if (!val_is(*x, T_INT)) return 0; FAST_WORD64((uint64_t)val_imm(*x)); break;
    case PRIM_word64_to_word: I64_1; FAST_WORD(val_word64(*x)); break;
    case PRIM_word64_from_word: if (!val_is(*x, T_WORD)) return 0; FAST_WORD64(val_word(*x)); break;
    case PRIM_word64_from_word_x: if (!val_is(*x, T_WORD)) return 0; FAST_WORD64((uint64_t)word_as_int(val_word(*x))); break;
    case PRIM_word64_to_int64: I64_1; FAST_INT64((int64_t)val_word64(*x)); break;
    case PRIM_word64_from_int64: I64_1; FAST_WORD64((uint64_t)val_int64(*x)); break;
#undef I64_2
#undef I64_1

    case PRIM_real_add: REAL2; FAST_REAL(val_real(*x) + val_real(*y)); break;
    case PRIM_real_sub: REAL2; FAST_REAL(val_real(*x) - val_real(*y)); break;
    case PRIM_real_mul: REAL2; FAST_REAL(val_real(*x) * val_real(*y)); break;
    case PRIM_real_div: REAL2; FAST_REAL(val_real(*x) / val_real(*y)); break;
    case PRIM_real_neg: if (!val_is(*x, T_REAL)) return 0; FAST_REAL(-val_real(*x)); break;
    case PRIM_real_sqrt: if (!val_is(*x, T_REAL)) return 0; FAST_REAL(sqrt(val_real(*x))); break;
    case PRIM_real_abs: if (!val_is(*x, T_REAL)) return 0; FAST_REAL(fabs(val_real(*x))); break;
    case PRIM_int_to_real: if (!val_is(*x, T_INT)) return 0; FAST_REAL((double)val_imm(*x)); break;
    /* a real as an int: what an int holds here; a NaN and the rest are the primitive's to raise for */
    case PRIM_real_trunc: case PRIM_real_floor: case PRIM_real_ceil: {
        if (!val_is(*x, T_REAL)) return 0;
        double e = val_real(*x);
        e = prim == PRIM_real_trunc ? trunc(e) : prim == PRIM_real_floor ? floor(e) : ceil(e);
        if (!(e >= -9223372036854775808.0 && e < 9223372036854775808.0)) return 0;   /* 64 bits hold it; FAST_INT asks for an int's */
        FAST_INT((int64_t)e); break;
    }
    case PRIM_real_lt: REAL2; r = mk_bool(val_real(*x) < val_real(*y)); break;
    case PRIM_real_le: REAL2; r = mk_bool(val_real(*x) <= val_real(*y)); break;
    case PRIM_real_gt: REAL2; r = mk_bool(val_real(*x) > val_real(*y)); break;
    case PRIM_real_ge: REAL2; r = mk_bool(val_real(*x) >= val_real(*y)); break;
    case PRIM_real_eq: REAL2; r = mk_bool(val_real(*x) == val_real(*y)); break;

    case PRIM_char_ord: if (!val_is(*x, T_CHAR)) return 0; FAST_INT(val_imm(*x)); break;
    case PRIM_char_lt: CHAR2; r = mk_bool(val_imm(*x) < val_imm(*y)); break;
    case PRIM_char_le: CHAR2; r = mk_bool(val_imm(*x) <= val_imm(*y)); break;
    case PRIM_char_gt: CHAR2; r = mk_bool(val_imm(*x) > val_imm(*y)); break;
    case PRIM_char_ge: CHAR2; r = mk_bool(val_imm(*x) >= val_imm(*y)); break;
    case PRIM_char_order: CHAR2; r = fast_order(val_imm(*x) < val_imm(*y), val_imm(*x) > val_imm(*y)); break;

    case PRIM_string_size: OBJ_SHORT(x, K_STRING); FAST_INT(obj_len(val_ptr(*x))); break;
    /* the compiler's `=` at string (performance M5): the lengths, then the bytes */
    case PRIM_string_eq: {
        OBJ_SHORT(x, K_STRING); OBJ_SHORT(y, K_STRING);
        Obj *a = val_ptr(*x), *b = val_ptr(*y);
        r = mk_bool(a == b || (obj_len(a) == obj_len(b) && memcmp(obj_bytes(a), obj_bytes(b), obj_len(a)) == 0));
        break;
    }
    /* the order of two strings (performance M5) */
    case PRIM_string_order: OBJ_SHORT(x, K_STRING); OBJ_SHORT(y, K_STRING); { int c = fast_str_cmp(val_ptr(*x), val_ptr(*y)); r = fast_order(c < 0, c > 0); } break;
    case PRIM_string_lt: OBJ_SHORT(x, K_STRING); OBJ_SHORT(y, K_STRING); r = mk_bool(fast_str_cmp(val_ptr(*x), val_ptr(*y)) < 0); break;
    case PRIM_string_le: OBJ_SHORT(x, K_STRING); OBJ_SHORT(y, K_STRING); r = mk_bool(fast_str_cmp(val_ptr(*x), val_ptr(*y)) <= 0); break;
    case PRIM_string_gt: OBJ_SHORT(x, K_STRING); OBJ_SHORT(y, K_STRING); r = mk_bool(fast_str_cmp(val_ptr(*x), val_ptr(*y)) > 0); break;
    case PRIM_string_ge: OBJ_SHORT(x, K_STRING); OBJ_SHORT(y, K_STRING); r = mk_bool(fast_str_cmp(val_ptr(*x), val_ptr(*y)) >= 0); break;
    case PRIM_string_sub:
        OBJ(x, K_STRING); if (!val_is(*y, T_INT) || val_imm(*y) < 0 || (uint64_t)val_imm(*y) >= obj_len(val_ptr(*x))) return 0;
        r = mk_char((unsigned char)obj_bytes(val_ptr(*x))[val_imm(*y)]); break;
    /* a suspension of a fresh closure that captures, made in place
       (runtime/prims.c, p_thunk_make); the copy of one that does not is the
       primitive's */
    case PRIM_thunk_make: OBJ(x, K_CLOSURE); if (obj_len(val_ptr(*x)) < 2) return 0; obj_become_thunk(val_ptr(*x)); r = *x; break;
    /* a selector's suspension marked (runtime/prims.c, p_thunk_selector; the
       haskell98 roadmap's D17, C): s, unevaluated, whose first capture is t,
       of field i of t, which the contag can name; else nothing. i, the
       compiler's constant, is an int or the primitive's to judge */
    case PRIM_thunk_selector:
        if (!val_is(*z, T_INT)) return 0;
        if (val_is_ptr(*x) && obj_kind(val_ptr(*x)) == K_THUNK && obj_contag(val_ptr(*x)) == THUNK_UNEVALUATED
            && obj_len(val_ptr(*x)) >= 2 && obj_field(val_ptr(*x), 1) == *y && val_imm(*z) >= 0
            && THUNK_SELECTOR + val_imm(*z) < 256)
            obj_set_contag(val_ptr(*x), (uint16_t)(THUNK_SELECTOR + val_imm(*z)));
        r = mk_unit(); break;
    case PRIM_ref_get: OBJ(x, K_REF); r = obj_field(val_ptr(*x), 0); break;
    case PRIM_ref_set: OBJ(x, K_REF); HEAP_STORE(val_ptr(*x), 0, *y); r = mk_unit(); break;
    case PRIM_array_length: OBJ_SHORT(x, K_ARRAY); FAST_INT(obj_len(val_ptr(*x))); break;
    case PRIM_array_sub:
        OBJ(x, K_ARRAY); if (!val_is(*y, T_INT) || val_imm(*y) < 0 || (uint64_t)val_imm(*y) >= obj_len(val_ptr(*x))) return 0;
        r = obj_field(val_ptr(*x), val_imm(*y)); break;
    case PRIM_array_update:
        OBJ(x, K_ARRAY); if (!val_is(*y, T_INT) || val_imm(*y) < 0 || (uint64_t)val_imm(*y) >= obj_len(val_ptr(*x))) return 0;
        HEAP_STORE(val_ptr(*x), val_imm(*y), *z); r = mk_unit(); break;
    /* a cell that fibers share, read (its writes: prim_fast_shared), and what a ticket holds */
    case PRIM_atomic_get: case PRIM_atomic_ticket: OBJ(x, K_REF); r = obj_field_atomic(val_ptr(*x), 0); break;
    case PRIM_atomic_array_get: case PRIM_atomic_array_ticket:
        OBJ(x, K_ARRAY); if (!val_is(*y, T_INT) || val_imm(*y) < 0 || (uint64_t)val_imm(*y) >= obj_len(val_ptr(*x))) return 0;
        r = obj_field_atomic(val_ptr(*x), (uint64_t)val_imm(*y)); break;
    case PRIM_ticket_value: r = *x; break;
    /* the interrupt's mask (runtime/prims.c, p_rt_interrupt_mask), where no
       interrupt and no limit's exception waits, for either of which the
       primitive raises or keeps the poll's word: one that comes after the
       test is seen by the next poll, which reads the mask set here. Nor where
       the end of the turn was put off until the mask goes, which the primitive
       asks for then: that is in Fiber.pending too (PENDING_TURN) */
    case PRIM_rt_interrupt_mask:
        if (!val_is(*x, T_CON0) || vm_asked(vm) || fiber_pending(vm->fiber)) return 0;
        r = mk_bool(vm->fiber->interrupt_mask != 0); fiber_masks(vm->fiber, val_imm(*x) != 0); break;
    /* the arrays of bytes and of reals (heap-layout M8) */
    case PRIM_bytes_length: OBJ_SHORT(x, K_BYTES); FAST_INT(obj_len(val_ptr(*x))); break;
    case PRIM_bytes_sub:
        OBJ(x, K_BYTES); if (!val_is(*y, T_INT) || val_imm(*y) < 0 || (uint64_t)val_imm(*y) >= obj_len(val_ptr(*x))) return 0;
        r = mk_char(obj_byte(val_ptr(*x), (uint64_t)val_imm(*y))); break;
    case PRIM_bytes_update:
        OBJ(x, K_BYTES); if (!val_is(*y, T_INT) || val_imm(*y) < 0 || (uint64_t)val_imm(*y) >= obj_len(val_ptr(*x))) return 0;
        if (!val_is(*z, T_CHAR)) return 0;
        obj_set_byte(val_ptr(*x), (uint64_t)val_imm(*y), (int)(val_imm(*z) & 255)); r = mk_unit(); break;
    case PRIM_reals_length: OBJ_SHORT(x, K_REALS); FAST_INT(obj_len(val_ptr(*x))); break;
    case PRIM_reals_sub: {
        OBJ(x, K_REALS); if (!val_is(*y, T_INT) || val_imm(*y) < 0 || (uint64_t)val_imm(*y) >= obj_len(val_ptr(*x))) return 0;
        double e = obj_real(val_ptr(*x), (uint64_t)val_imm(*y));
        FAST_REAL(e); break;
    }
    case PRIM_reals_update: {
        OBJ(x, K_REALS); if (!val_is(*y, T_INT) || val_imm(*y) < 0 || (uint64_t)val_imm(*y) >= obj_len(val_ptr(*x))) return 0;
        if (!val_is(*z, T_REAL)) return 0;
        obj_set_real(val_ptr(*x), (uint64_t)val_imm(*y), val_real(*z)); r = mk_unit(); break;
    }
    case PRIM_vector_length: OBJ_SHORT(x, K_TUPLE); FAST_INT(obj_len(val_ptr(*x))); break;
    case PRIM_vector_sub:
        OBJ(x, K_TUPLE); if (!val_is(*y, T_INT) || val_imm(*y) < 0 || (uint64_t)val_imm(*y) >= obj_len(val_ptr(*x))) return 0;
        r = obj_field(val_ptr(*x), val_imm(*y)); break;
    default:
        return 0;
    }
#undef INT2
#undef WORD2
#undef REAL2
#undef CHAR2
#undef OBJ
    CENSUS_PRIM_RESULT(prim, r);
    *out = r;
    return 1;
}

#endif

/* Primitive operations. Each primitive pops its arguments and pushes a result,
   or raises an SML exception (returning 1 after unwinding the machine).
   Arguments are read from the stack (not popped) until the result exists, so
   that a garbage collection during allocation keeps them alive. */
#include "version.h"
#include "vm.h"
#include "intinf.h"
#include "foreign.h"
#include "gc/gc.h"
#include <math.h>
#include <errno.h>
#include <fenv.h>
#include <float.h>
#include <limits.h>
#include "sys/sys.h"
#include "topology.h"
#include "fiber.h"
#include "world.h"
#include "io_ops.h"

/* an int of the language: 64 bits under RUNE_INT64, else the immediate's 63 */
static inline int int_fits_lang(int64_t i) {
#ifdef RUNE_INT64
    (void)i; return 1;
#else
    return int_fits(i);
#endif
}
/* the word (runtime/value.h, heap-layout M5): an int past an immediate's 63
   bits is Overflow, which the overflow checks below raise at the word's
   range (or a box under RUNE_INT64); a real that has no immediate is a box */
#define mk_int(i) mk_int_vm(vm, (i))
#define mk_word(w) mk_word_vm(vm, (w))
#define mk_real(d) (mk_real)(vm, (d))
#ifdef RUNE_INT64
#define INT_MIN_VALUE INT64_MIN
#define INT_MAX_VALUE INT64_MAX
#else
#define INT_MIN_VALUE IMM_MIN
#define INT_MAX_VALUE IMM_MAX
#endif
#define ARG(n) (vm->stack[vm->sp - 1 - (size_t)(n)])   /* ARG(0) is the last argument */

static int ret(VM *vm, int arity, Value v) {
    CENSUS_PRIM_RESULT(census_prim, v);
    vm->sp -= (size_t)arity;
    vm_push(vm, v);
    return 0;
}

static void check_tag(VM *vm, Value v, int tag, const char *prim) {
    if (!val_is(v, tag)) vm_fatal(vm, "primitive %s: wrong argument type", prim);
}

static Obj *check_obj(VM *vm, Value v, int kind, const char *prim) {
    if (!val_is(v, T_PTR) || obj_kind(val_ptr(v)) != kind) vm_fatal(vm, "primitive %s: wrong argument type", prim);
    return val_ptr(v);
}

/* String.maxSize and the Basis's other caps: a longer result raises Size.
   They are the longest objects the heap makes (LONGEST_BYTES for a string
   or a byte array, LONGEST_WORDS for an array, a vector or an array of
   reals: runtime/gc/gc.h), which the Basis reads at load (rt_max_length),
   so that a length the check lets through is one the heap can make and the
   Basis and the primitives agree on every width (the lifting-limits
   roadmap's D5 B).

   A primitive that makes an object of a size its arguments ask for refuses
   it before it does anything else: past its cap, or where the heap cannot
   hold it -- past the largest object, under --heap-limit after a
   collection, or a mapping the system refuses (vm_try_alloc) -- it raises
   Size, from a PRIM, which every engine raises at, with nothing done.

   A read is not such a request: its n is the most the caller will take
   (PrimIO's readVec, Posix.IO.readVec, inputN), not what it asks the heap
   for, and a short file gives what it has whatever n is. So a read refuses
   before it reads only an n past a string's longest (the Basis's Size),
   and a file's bytes that cannot be held where it can tell how many there
   are (file_read_vec, read_all: vm_try_room). Else it reads into a buffer
   outside the heap (read_buffer, or the file's own: file_more) and
   raises Size only where the bytes that came cannot be held: past a
   string's longest, under --heap-limit after a collection, or a mapping
   the system refuses. That is after the read: a file or a descriptor that
   seeks is put back where it was (read_undone, posix_read), and what came
   from a pipe, a terminal or a socket is lost, for it cannot be given
   back. A buffer the system will not give or grow ends the read short,
   which a read may be. */
#define MAX_STRING LONGEST_BYTES

enum { EXN_MATCH = 0, EXN_BIND, EXN_OVERFLOW, EXN_DIV, EXN_SUBSCRIPT, EXN_SIZE, EXN_CHR, EXN_DOMAIN };

static int raise_with(VM *vm, int arity, int k) {
    vm->sp -= (size_t)arity;
    return vm_raise_builtin(vm, k);
}
/* An index i past o's last, and a run ending at end past its length: by the
   header's length, a bound below the length (runtime/value.h), the length
   of the escape read only where the index passes the header's */
static inline int past_last(uint64_t i, const Obj *o) { return i >= obj_len(o) && (obj_len(o) != LEN_ESCAPE || i >= obj_length(o)); }
static inline int past_end(uint64_t end, const Obj *o) { return end > obj_len(o) && (obj_len(o) != LEN_ESCAPE || end > obj_length(o)); }

/* the string of buf's n bytes, buf freed; NULL where it cannot be made */
static Obj *read_string(VM *vm, char *buf, size_t n) {
    Obj *s = n > MAX_STRING ? NULL : vm_try_alloc(vm, K_STRING, 0, n);
    if (s && n) memcpy(obj_bytes(s), buf, n);
    free(buf);
    return s;
}
/* A read's first buffer, where it does not know how much will come, and
   what one read of a descriptor, a terminal or a socket gives where the
   system will not give the n it asks for: it holds any datagram of IP. */
#define READ_FIRST 65536
/* The buffer of one read of at most *n bytes: a descriptor's, a
   terminal's, a socket's, which one call of the system has to fill, for a
   second may wait and a datagram's rest is lost. It is malloc's, not the
   heap's, and the system commits its pages as the read fills them, so n
   asks nothing of the heap and a short read costs what came. Where the
   system will not give n bytes, a smaller buffer, *n lowered to it, as
   small as READ_FIRST: a read may give fewer bytes than it asks. NULL where
   not even that. */
static char *read_buffer(int64_t *n) {
    size_t want = *n ? (size_t)*n : 1;
    for (;;) {
        char *buf = malloc(want);
        if (buf) { if ((int64_t)want < *n) *n = (int64_t)want; return buf; }
        if (want <= READ_FIRST) return NULL;
        want = want / 2 < READ_FIRST ? READ_FIRST : want / 2;
    }
}
/* SOME v (allocates) */
static Value mk_some(VM *vm, Value v) {
    vm_push(vm, v);
    Obj *c = vm_alloc_fields(vm, K_CON, 1, 1);
    obj_fill_field(c, 0, vm_pop(vm));
    return mk_ptr(c);
}

/* --- overflow-checked arithmetic: in 64 bits (Int64.int), and in an int's --- */
static int add_ov64(int64_t a, int64_t b, int64_t *r) {
#if defined(__GNUC__)
    return __builtin_add_overflow(a, b, r);
#else
    if ((b > 0 && a > INT64_MAX - b) || (b < 0 && a < INT64_MIN - b)) return 1;
    *r = a + b; return 0;
#endif
}
static int sub_ov64(int64_t a, int64_t b, int64_t *r) {
#if defined(__GNUC__)
    return __builtin_sub_overflow(a, b, r);
#else
    if ((b < 0 && a > INT64_MAX + b) || (b > 0 && a < INT64_MIN + b)) return 1;
    *r = a - b; return 0;
#endif
}
static int mul_ov64(int64_t a, int64_t b, int64_t *r) {
#if defined(__GNUC__)
    return __builtin_mul_overflow(a, b, r);
#else
    if (a == 0 || b == 0) { *r = 0; return 0; }
    if ((a == -1 && b == INT64_MIN) || (b == -1 && a == INT64_MIN)) return 1;
    int64_t p = a * b;
    if (p / b != a) return 1;
    *r = p; return 0;
#endif
}
static int add_ov(int64_t a, int64_t b, int64_t *r) { return add_ov64(a, b, r) || !int_fits_lang(*r); }
static int sub_ov(int64_t a, int64_t b, int64_t *r) { return sub_ov64(a, b, r) || !int_fits_lang(*r); }
static int mul_ov(int64_t a, int64_t b, int64_t *r) { return mul_ov64(a, b, r) || !int_fits_lang(*r); }

/* ================================================================ poly */
/* = (values_equal); where the walk gave up for the user's interrupt, that
   raised, as a read from a terminal it cut short raises it (read_fd) */
static int p_poly_eq(VM *vm) {
    int equal = values_equal(vm, ARG(1), ARG(0));
    if (equal < 0) { vm->sp -= 2; return vm_interrupt(vm); }
    return ret(vm, 2, mk_bool(equal));
}
/* `=` where the compiler knows the type's values are never in the heap
   (middle-end M11): their tags and bits. */
static int p_imm_eq(VM *vm) {
    Value a = ARG(1), b = ARG(0);
    if (val_is(a, T_PTR) || val_is(b, T_PTR)) vm_fatal(vm, "primitive imm_eq: a value in the heap");
    return ret(vm, 2, mk_bool(val_same_imm(a, b)));
}
/* exn values are K_EXN [constructor, payload]; a constructor is K_EXNCON [name]. */
static int p_exn_name(VM *vm) {
    Obj *e = check_obj(vm, ARG(0), K_EXN, "exn_name");
    Value con = obj_field(e, 0);
    if (!val_is(con, T_PTR) || obj_kind(val_ptr(con)) != K_EXNCON) vm_fatal(vm, "primitive exn_name: malformed exception value");
    return ret(vm, 1, obj_field(val_ptr(con), 0));
}
static int p_ptr_eq(VM *vm) {
    Value a = ARG(1), b = ARG(0);
    int eq = val_is(a, T_PTR) ? val_is(b, T_PTR) && val_ptr(a) == val_ptr(b) : val_same_imm(a, b);
    return ret(vm, 2, mk_bool(eq));
}

/* ================================================================ int */
#define INT2(name) int64_t x = val_imm(ARG(1)), y = val_imm(ARG(0)); check_tag(vm, ARG(1), T_INT, name); check_tag(vm, ARG(0), T_INT, name)
#define INT1(name) int64_t x = val_imm(ARG(0)); check_tag(vm, ARG(0), T_INT, name)

static int p_int_add(VM *vm) { INT2("int_add"); int64_t r; if (add_ov(x, y, &r)) return raise_with(vm, 2, EXN_OVERFLOW); return ret(vm, 2, mk_int(r)); }
static int p_int_sub(VM *vm) { INT2("int_sub"); int64_t r; if (sub_ov(x, y, &r)) return raise_with(vm, 2, EXN_OVERFLOW); return ret(vm, 2, mk_int(r)); }
static int p_int_mul(VM *vm) { INT2("int_mul"); int64_t r; if (mul_ov(x, y, &r)) return raise_with(vm, 2, EXN_OVERFLOW); return ret(vm, 2, mk_int(r)); }
static int p_int_div(VM *vm) {
    INT2("int_div");
    if (y == 0) return raise_with(vm, 2, EXN_DIV);
    if (x == INT_MIN_VALUE && y == -1) return raise_with(vm, 2, EXN_OVERFLOW);
    int64_t q = x / y;
    if ((x % y != 0) && ((x < 0) != (y < 0))) q--;
    return ret(vm, 2, mk_int(q));
}
static int p_int_mod(VM *vm) {
    INT2("int_mod");
    if (y == 0) return raise_with(vm, 2, EXN_DIV);
    if (y == -1) return ret(vm, 2, mk_int(0));
    int64_t r = x % y;
    if (r != 0 && ((r < 0) != (y < 0))) r += y;
    return ret(vm, 2, mk_int(r));
}
static int p_int_quot(VM *vm) {
    INT2("int_quot");
    if (y == 0) return raise_with(vm, 2, EXN_DIV);
    if (x == INT_MIN_VALUE && y == -1) return raise_with(vm, 2, EXN_OVERFLOW);
    return ret(vm, 2, mk_int(x / y));
}
static int p_int_rem(VM *vm) {
    INT2("int_rem");
    if (y == 0) return raise_with(vm, 2, EXN_DIV);
    if (y == -1) return ret(vm, 2, mk_int(0));
    return ret(vm, 2, mk_int(x % y));
}
static int p_int_neg(VM *vm) { INT1("int_neg"); if (x == INT_MIN_VALUE) return raise_with(vm, 1, EXN_OVERFLOW); return ret(vm, 1, mk_int(-x)); }
static int p_int_abs(VM *vm) { INT1("int_abs"); if (x == INT_MIN_VALUE) return raise_with(vm, 1, EXN_OVERFLOW); return ret(vm, 1, mk_int(x < 0 ? -x : x)); }
static int p_int_lt(VM *vm) { INT2("int_lt"); return ret(vm, 2, mk_bool(x < y)); }
static int p_int_le(VM *vm) { INT2("int_le"); return ret(vm, 2, mk_bool(x <= y)); }
static int p_int_gt(VM *vm) { INT2("int_gt"); return ret(vm, 2, mk_bool(x > y)); }
static int p_int_ge(VM *vm) { INT2("int_ge"); return ret(vm, 2, mk_bool(x >= y)); }

static int p_int_to_string(VM *vm) {
    INT1("int_to_string");
    char buf[32];
    if (x < 0) {
        /* avoid overflow on INT64_MIN */
        snprintf(buf, sizeof buf, "~%llu", (unsigned long long)(0 - (uint64_t)x));
    } else {
        snprintf(buf, sizeof buf, "%lld", (long long)x);
    }
    Obj *s = vm_string_from(vm, buf, (uint32_t)strlen(buf));
    return ret(vm, 1, mk_ptr(s));
}

/* Parses an optional sign (~, -, +) and decimal digits; prefix semantics like Int.fromString. */
static int p_int_from_string(VM *vm) {
    Obj *s = check_obj(vm, ARG(0), K_STRING, "int_from_string");
    const char *b = obj_bytes(s);
    uint64_t n = obj_length(s), i = 0;
    while (i < n && (b[i] == ' ' || b[i] == '\t' || b[i] == '\n' || b[i] == '\r')) i++;
    int neg = 0;
    if (i < n && (b[i] == '~' || b[i] == '-')) { neg = 1; i++; }
    else if (i < n && b[i] == '+') i++;
    if (i >= n || b[i] < '0' || b[i] > '9') return ret(vm, 1, mk_con0(0));
    uint64_t acc = 0;
    int overflow = 0;
    while (i < n && b[i] >= '0' && b[i] <= '9') {
        int d = b[i] - '0';
        if (acc > (UINT64_MAX - (uint64_t)d) / 10) overflow = 1;
        else acc = acc * 10 + (uint64_t)d;
        i++;
    }
    if (overflow || acc > (neg ? (uint64_t)INT_MAX_VALUE + 1 : (uint64_t)INT_MAX_VALUE)) return raise_with(vm, 1, EXN_OVERFLOW);
    int64_t v = neg ? (int64_t)(0 - acc) : (int64_t)acc;
    Value r = mk_some(vm, mk_int(v));
    return ret(vm, 1, r);
}
static int p_int_to_char(VM *vm) { INT1("int_to_char"); if (x < 0 || x > 255) return raise_with(vm, 1, EXN_CHR); return ret(vm, 1, mk_char(x)); }
static int p_int_to_real(VM *vm) { INT1("int_to_real"); return ret(vm, 1, mk_real((double)x)); }

/* ---- an int modulo its bits, and its bits (Haskell's Int: the haskell2010
   roadmap's D21 and D22): the arithmetic done on the 64 bits without a
   sign, where it wraps, and the low bits kept (int_wrap, runtime/value.h);
   no overflow, and a division by 0 Div. A shift's count is an int, read
   without a sign: one of 64 or more, which a negative count is, shifts
   every bit out, as one of the int's width does. */
static int p_int_add_wrap(VM *vm) { INT2("int_add_wrap"); return ret(vm, 2, mk_int(int_wrap((uint64_t)x + (uint64_t)y))); }
static int p_int_sub_wrap(VM *vm) { INT2("int_sub_wrap"); return ret(vm, 2, mk_int(int_wrap((uint64_t)x - (uint64_t)y))); }
static int p_int_mul_wrap(VM *vm) { INT2("int_mul_wrap"); return ret(vm, 2, mk_int(int_wrap((uint64_t)x * (uint64_t)y))); }
static int p_int_neg_wrap(VM *vm) { INT1("int_neg_wrap"); return ret(vm, 1, mk_int(int_wrap(0 - (uint64_t)x))); }
static int p_int_abs_wrap(VM *vm) { INT1("int_abs_wrap"); return ret(vm, 1, mk_int(int_wrap(x < 0 ? 0 - (uint64_t)x : (uint64_t)x))); }
/* by ~1, the negation, which the least int's quotient wraps to: C's
   division would overflow there */
static int p_int_quot_wrap(VM *vm) {
    INT2("int_quot_wrap");
    if (y == 0) return raise_with(vm, 2, EXN_DIV);
    if (y == -1) return ret(vm, 2, mk_int(int_wrap(0 - (uint64_t)x)));
    return ret(vm, 2, mk_int(x / y));
}
static int p_int_div_wrap(VM *vm) {
    INT2("int_div_wrap");
    if (y == 0) return raise_with(vm, 2, EXN_DIV);
    if (y == -1) return ret(vm, 2, mk_int(int_wrap(0 - (uint64_t)x)));
    int64_t q = x / y;
    if ((x % y != 0) && ((x < 0) != (y < 0))) q--;
    return ret(vm, 2, mk_int(q));
}
static int p_int_andb(VM *vm) { INT2("int_andb"); return ret(vm, 2, mk_int(x & y)); }
static int p_int_orb(VM *vm) { INT2("int_orb"); return ret(vm, 2, mk_int(x | y)); }
static int p_int_xorb(VM *vm) { INT2("int_xorb"); return ret(vm, 2, mk_int(x ^ y)); }
static int p_int_notb(VM *vm) { INT1("int_notb"); return ret(vm, 1, mk_int(~x)); }
static int p_int_lsl(VM *vm) { INT2("int_lsl"); return ret(vm, 2, mk_int(int_wrap((uint64_t)y >= 64 ? 0 : (uint64_t)x << y))); }
static int p_int_lsr(VM *vm) { INT2("int_lsr"); return ret(vm, 2, mk_int(int_wrap((uint64_t)y >= 64 ? 0 : int_unsigned(x) >> y))); }
/* the sign's mask around a shift without one, so that no right shift of a
   negative number, which C leaves to the implementation, is asked for */
static int p_int_asr(VM *vm) {
    INT2("int_asr");
    uint64_t sign = x < 0 ? UINT64_MAX : 0;
    return ret(vm, 2, mk_int((int64_t)((((uint64_t)x ^ sign) >> ((uint64_t)y >= 64 ? 63 : y)) ^ sign)));
}

/* ================================================================ word */
#define WORD2(name) uint64_t x = val_word(ARG(1)), y = val_word(ARG(0)); check_tag(vm, ARG(1), T_WORD, name); check_tag(vm, ARG(0), T_WORD, name)
#define WORD1(name) uint64_t x = val_word(ARG(0)); check_tag(vm, ARG(0), T_WORD, name)

static int p_word_add(VM *vm) { WORD2("word_add"); return ret(vm, 2, mk_word(x + y)); }
static int p_word_sub(VM *vm) { WORD2("word_sub"); return ret(vm, 2, mk_word(x - y)); }
static int p_word_mul(VM *vm) { WORD2("word_mul"); return ret(vm, 2, mk_word(x * y)); }
static int p_word_div(VM *vm) { WORD2("word_div"); if (y == 0) return raise_with(vm, 2, EXN_DIV); return ret(vm, 2, mk_word(x / y)); }
static int p_word_mod(VM *vm) { WORD2("word_mod"); if (y == 0) return raise_with(vm, 2, EXN_DIV); return ret(vm, 2, mk_word(x % y)); }
static int p_word_lt(VM *vm) { WORD2("word_lt"); return ret(vm, 2, mk_bool(x < y)); }
static int p_word_le(VM *vm) { WORD2("word_le"); return ret(vm, 2, mk_bool(x <= y)); }
static int p_word_gt(VM *vm) { WORD2("word_gt"); return ret(vm, 2, mk_bool(x > y)); }
static int p_word_ge(VM *vm) { WORD2("word_ge"); return ret(vm, 2, mk_bool(x >= y)); }
static int p_word_andb(VM *vm) { WORD2("word_andb"); return ret(vm, 2, mk_word(x & y)); }
static int p_word_orb(VM *vm) { WORD2("word_orb"); return ret(vm, 2, mk_word(x | y)); }
static int p_word_xorb(VM *vm) { WORD2("word_xorb"); return ret(vm, 2, mk_word(x ^ y)); }
static int p_word_notb(VM *vm) { WORD1("word_notb"); return ret(vm, 1, mk_word(~x)); }
static int p_word_neg(VM *vm) { WORD1("word_neg"); return ret(vm, 1, mk_word(0 - x)); }
static int p_word_lsl(VM *vm) { WORD2("word_lsl"); return ret(vm, 2, mk_word(y >= 64 ? 0 : x << y)); }
static int p_word_lsr(VM *vm) { WORD2("word_lsr"); return ret(vm, 2, mk_word(y >= 64 ? 0 : x >> y)); }
static int p_word_to_int(VM *vm) { WORD1("word_to_int"); if (x > (uint64_t)INT_MAX_VALUE) return raise_with(vm, 1, EXN_OVERFLOW); return ret(vm, 1, mk_int((int64_t)x)); }
static int p_word_to_int_x(VM *vm) { WORD1("word_to_int_x"); return ret(vm, 1, mk_int(word_as_int(x))); }
static int p_word_from_int(VM *vm) { INT1("word_from_int"); return ret(vm, 1, mk_word((uint64_t)x)); }
static int p_word_to_string(VM *vm) {
    WORD1("word_to_string");
    char buf[32];
    snprintf(buf, sizeof buf, "%llX", (unsigned long long)x);
    return ret(vm, 1, mk_ptr(vm_string_from(vm, buf, (uint32_t)strlen(buf))));
}

/* ================================================================ Int64.int */
/* 64 bits on every VM: an immediate where the number fits 63 bits, a K_BOX
   where it does not (runtime/value.h) */
#define mk_int64(i) mk_int64_vm(vm, (i))
#define mk_word64(w) mk_word64_vm(vm, (w))
/* (the tags first: the values are read from the boxes) */
#define I64_2(name) check_tag(vm, ARG(1), T_INT64, name); check_tag(vm, ARG(0), T_INT64, name); int64_t x = val_int64(ARG(1)), y = val_int64(ARG(0))
#define I64_1(name) check_tag(vm, ARG(0), T_INT64, name); int64_t x = val_int64(ARG(0))

static int p_int64_add(VM *vm) { I64_2("int64_add"); int64_t r; if (add_ov64(x, y, &r)) return raise_with(vm, 2, EXN_OVERFLOW); return ret(vm, 2, mk_int64(r)); }
static int p_int64_sub(VM *vm) { I64_2("int64_sub"); int64_t r; if (sub_ov64(x, y, &r)) return raise_with(vm, 2, EXN_OVERFLOW); return ret(vm, 2, mk_int64(r)); }
static int p_int64_mul(VM *vm) { I64_2("int64_mul"); int64_t r; if (mul_ov64(x, y, &r)) return raise_with(vm, 2, EXN_OVERFLOW); return ret(vm, 2, mk_int64(r)); }
static int p_int64_div(VM *vm) {
    I64_2("int64_div");
    if (y == 0) return raise_with(vm, 2, EXN_DIV);
    if (x == INT64_MIN && y == -1) return raise_with(vm, 2, EXN_OVERFLOW);
    int64_t q = x / y;
    if ((x % y != 0) && ((x < 0) != (y < 0))) q--;
    return ret(vm, 2, mk_int64(q));
}
static int p_int64_mod(VM *vm) {
    I64_2("int64_mod");
    if (y == 0) return raise_with(vm, 2, EXN_DIV);
    if (y == -1) return ret(vm, 2, mk_int64(0));
    int64_t r = x % y;
    if (r != 0 && ((r < 0) != (y < 0))) r += y;
    return ret(vm, 2, mk_int64(r));
}
static int p_int64_quot(VM *vm) {
    I64_2("int64_quot");
    if (y == 0) return raise_with(vm, 2, EXN_DIV);
    if (x == INT64_MIN && y == -1) return raise_with(vm, 2, EXN_OVERFLOW);
    return ret(vm, 2, mk_int64(x / y));
}
static int p_int64_rem(VM *vm) {
    I64_2("int64_rem");
    if (y == 0) return raise_with(vm, 2, EXN_DIV);
    if (y == -1) return ret(vm, 2, mk_int64(0));
    return ret(vm, 2, mk_int64(x % y));
}
static int p_int64_neg(VM *vm) { I64_1("int64_neg"); if (x == INT64_MIN) return raise_with(vm, 1, EXN_OVERFLOW); return ret(vm, 1, mk_int64(-x)); }
static int p_int64_abs(VM *vm) { I64_1("int64_abs"); if (x == INT64_MIN) return raise_with(vm, 1, EXN_OVERFLOW); return ret(vm, 1, mk_int64(x < 0 ? -x : x)); }
static int p_int64_lt(VM *vm) { I64_2("int64_lt"); return ret(vm, 2, mk_bool(x < y)); }
static int p_int64_le(VM *vm) { I64_2("int64_le"); return ret(vm, 2, mk_bool(x <= y)); }
static int p_int64_gt(VM *vm) { I64_2("int64_gt"); return ret(vm, 2, mk_bool(x > y)); }
static int p_int64_ge(VM *vm) { I64_2("int64_ge"); return ret(vm, 2, mk_bool(x >= y)); }
static int p_int64_order(VM *vm) { I64_2("int64_order"); return ret(vm, 2, mk_con0(x < y ? TAG_LESS : x == y ? TAG_EQUAL : TAG_GREATER)); }
static int p_int64_to_string(VM *vm) {
    I64_1("int64_to_string");
    char buf[32];
    if (x < 0) snprintf(buf, sizeof buf, "~%llu", (unsigned long long)(0 - (uint64_t)x));   /* INT64_MIN too */
    else snprintf(buf, sizeof buf, "%lld", (long long)x);
    return ret(vm, 1, mk_ptr(vm_string_from(vm, buf, (uint32_t)strlen(buf))));
}
static int p_int64_to_int(VM *vm) { I64_1("int64_to_int"); if (!int_fits_lang(x)) return raise_with(vm, 1, EXN_OVERFLOW); return ret(vm, 1, mk_int(x)); }
static int p_int64_from_int(VM *vm) { INT1("int64_from_int"); return ret(vm, 1, mk_int64(x)); }

/* ================================================================ Word64.word */
#define W64_2(name) check_tag(vm, ARG(1), T_WORD64, name); check_tag(vm, ARG(0), T_WORD64, name); uint64_t x = val_word64(ARG(1)), y = val_word64(ARG(0))
#define W64_1(name) check_tag(vm, ARG(0), T_WORD64, name); uint64_t x = val_word64(ARG(0))
/* a shift: the count is a word */
#define W64_SHIFT(name) check_tag(vm, ARG(1), T_WORD64, name); check_tag(vm, ARG(0), T_WORD, name); uint64_t x = val_word64(ARG(1)), y = val_word(ARG(0))

static int p_word64_add(VM *vm) { W64_2("word64_add"); return ret(vm, 2, mk_word64(x + y)); }
static int p_word64_sub(VM *vm) { W64_2("word64_sub"); return ret(vm, 2, mk_word64(x - y)); }
static int p_word64_mul(VM *vm) { W64_2("word64_mul"); return ret(vm, 2, mk_word64(x * y)); }
static int p_word64_div(VM *vm) { W64_2("word64_div"); if (y == 0) return raise_with(vm, 2, EXN_DIV); return ret(vm, 2, mk_word64(x / y)); }
static int p_word64_mod(VM *vm) { W64_2("word64_mod"); if (y == 0) return raise_with(vm, 2, EXN_DIV); return ret(vm, 2, mk_word64(x % y)); }
static int p_word64_neg(VM *vm) { W64_1("word64_neg"); return ret(vm, 1, mk_word64(0 - x)); }
static int p_word64_lt(VM *vm) { W64_2("word64_lt"); return ret(vm, 2, mk_bool(x < y)); }
static int p_word64_le(VM *vm) { W64_2("word64_le"); return ret(vm, 2, mk_bool(x <= y)); }
static int p_word64_gt(VM *vm) { W64_2("word64_gt"); return ret(vm, 2, mk_bool(x > y)); }
static int p_word64_ge(VM *vm) { W64_2("word64_ge"); return ret(vm, 2, mk_bool(x >= y)); }
static int p_word64_order(VM *vm) { W64_2("word64_order"); return ret(vm, 2, mk_con0(x < y ? TAG_LESS : x == y ? TAG_EQUAL : TAG_GREATER)); }
static int p_word64_andb(VM *vm) { W64_2("word64_andb"); return ret(vm, 2, mk_word64(x & y)); }
static int p_word64_orb(VM *vm) { W64_2("word64_orb"); return ret(vm, 2, mk_word64(x | y)); }
static int p_word64_xorb(VM *vm) { W64_2("word64_xorb"); return ret(vm, 2, mk_word64(x ^ y)); }
static int p_word64_notb(VM *vm) { W64_1("word64_notb"); return ret(vm, 1, mk_word64(~x)); }
static int p_word64_lsl(VM *vm) { W64_SHIFT("word64_lsl"); return ret(vm, 2, mk_word64(y >= 64 ? 0 : x << y)); }
static int p_word64_lsr(VM *vm) { W64_SHIFT("word64_lsr"); return ret(vm, 2, mk_word64(y >= 64 ? 0 : x >> y)); }
static int p_word64_asr(VM *vm) {
    W64_SHIFT("word64_asr");
    uint64_t sign = (x >> 63) ? ~UINT64_C(0) : 0;
    return ret(vm, 2, mk_word64(y >= 64 ? sign : y == 0 ? x : (x >> y) | (sign << (64 - y))));
}
static int p_word64_to_int(VM *vm) { W64_1("word64_to_int"); if (x > (uint64_t)INT_MAX_VALUE) return raise_with(vm, 1, EXN_OVERFLOW); return ret(vm, 1, mk_int((int64_t)x)); }
static int p_word64_to_int_x(VM *vm) { W64_1("word64_to_int_x"); if (!int_fits_lang((int64_t)x)) return raise_with(vm, 1, EXN_OVERFLOW); return ret(vm, 1, mk_int((int64_t)x)); }
static int p_word64_from_int(VM *vm) { INT1("word64_from_int"); return ret(vm, 1, mk_word64((uint64_t)x)); }
static int p_word64_to_word(VM *vm) { W64_1("word64_to_word"); return ret(vm, 1, mk_word(x)); }
static int p_word64_from_word(VM *vm) { WORD1("word64_from_word"); return ret(vm, 1, mk_word64(x)); }
static int p_word64_from_word_x(VM *vm) { WORD1("word64_from_word_x"); return ret(vm, 1, mk_word64((uint64_t)word_as_int(x))); }
static int p_word64_to_string(VM *vm) {
    W64_1("word64_to_string");
    char buf[32];
    snprintf(buf, sizeof buf, "%llX", (unsigned long long)x);
    return ret(vm, 1, mk_ptr(vm_string_from(vm, buf, (uint32_t)strlen(buf))));
}
static int p_word64_to_int64(VM *vm) { W64_1("word64_to_int64"); return ret(vm, 1, mk_int64((int64_t)x)); }
static int p_word64_from_int64(VM *vm) { I64_1("word64_from_int64"); return ret(vm, 1, mk_word64((uint64_t)x)); }

/* ================================================================ real */
#define REAL2(name) check_tag(vm, ARG(1), T_REAL, name); check_tag(vm, ARG(0), T_REAL, name); double x = val_real(ARG(1)), y = val_real(ARG(0))
#define REAL1(name) check_tag(vm, ARG(0), T_REAL, name); double x = val_real(ARG(0))

static int p_real_add(VM *vm) { REAL2("real_add"); return ret(vm, 2, mk_real(x + y)); }
static int p_real_sub(VM *vm) { REAL2("real_sub"); return ret(vm, 2, mk_real(x - y)); }
static int p_real_mul(VM *vm) { REAL2("real_mul"); return ret(vm, 2, mk_real(x * y)); }
static int p_real_div(VM *vm) { REAL2("real_div"); return ret(vm, 2, mk_real(x / y)); }
static int p_real_neg(VM *vm) { REAL1("real_neg"); return ret(vm, 1, mk_real(-x)); }
/* The 64 bits of a real, IEEE 754 binary64, and back (PackReal). */
static int p_real_to_bits(VM *vm) {
    REAL1("real_to_bits");
    uint64_t w;
    memcpy(&w, &x, sizeof w);
    return ret(vm, 1, mk_word64(w));
}
static int p_real_from_bits(VM *vm) {
    W64_1("real_from_bits");
    double d;
    memcpy(&d, &x, sizeof d);
    return ret(vm, 1, mk_real(d));
}
static int p_real_abs(VM *vm) { REAL1("real_abs"); return ret(vm, 1, mk_real(fabs(x))); }
static int p_real_lt(VM *vm) { REAL2("real_lt"); return ret(vm, 2, mk_bool(x < y)); }
static int p_real_le(VM *vm) { REAL2("real_le"); return ret(vm, 2, mk_bool(x <= y)); }
static int p_real_gt(VM *vm) { REAL2("real_gt"); return ret(vm, 2, mk_bool(x > y)); }
static int p_real_ge(VM *vm) { REAL2("real_ge"); return ret(vm, 2, mk_bool(x >= y)); }
static int p_real_eq(VM *vm) { REAL2("real_eq"); return ret(vm, 2, mk_bool(x == y)); }

static int real_to_int(VM *vm, double r) {
    if (isnan(r)) return raise_with(vm, 1, EXN_DOMAIN);
    /* an int's range: INT_MAX_VALUE + 1 and INT_MIN_VALUE are powers of two, exact as doubles */
    if (r >= -(double)INT_MIN_VALUE || r < (double)INT_MIN_VALUE) return raise_with(vm, 1, EXN_OVERFLOW);
    return ret(vm, 1, mk_int((int64_t)r));
}
/* The whole real nearest x, a tie going to the even one, whatever the
   rounding mode (real_round, real_round_r); the sign is x's. Not floor
   (x + 0.5): the sum is rounded, so 2^52 + 1 gives 2^52 + 2 (the sum is a
   tie, which goes to even), and upward the greatest real below 1/2 gives 1.
   floor x is exact, and so is d = x - floor x but where -1/2 < x < 0: d is
   above 1/2 there and rounds to no less, which gives the 0 that is right
   all the same. A real with a fraction is below 2^52, so below + 1.0 is
   exact. */
static double round_to_even(double x) {
    if (isnan(x) || isinf(x)) return x;
    double below = floor(x), d = x - below, r;
    if (d < 0.5) r = below;
    else if (d > 0.5) r = below + 1.0;
    else r = fmod(below, 2.0) == 0.0 ? below : below + 1.0;
    return copysign(r, x);
}
static int p_real_floor(VM *vm) { REAL1("real_floor"); return real_to_int(vm, floor(x)); }
static int p_real_ceil(VM *vm) { REAL1("real_ceil"); return real_to_int(vm, ceil(x)); }
static int p_real_round(VM *vm) { REAL1("real_round"); return real_to_int(vm, round_to_even(x)); }
static int p_real_trunc(VM *vm) { REAL1("real_trunc"); return real_to_int(vm, trunc(x)); }

/* SML rendering: ~ for minus, E for exponent, always a fractional part or exponent. */
static void format_real(double d, char *out, size_t n) {
    if (isnan(d)) { snprintf(out, n, "nan"); return; }
    if (isinf(d)) { snprintf(out, n, d > 0 ? "inf" : "~inf"); return; }
    char tmp[64];
    snprintf(tmp, sizeof tmp, "%.12g", d);
    char mant[64], expo[16];
    char *e = strchr(tmp, 'e');
    if (e) { *e = 0; snprintf(expo, sizeof expo, "%s", e + 1); } else expo[0] = 0;
    snprintf(mant, sizeof mant, "%s", tmp);
    size_t o = 0;
    for (size_t i = 0; mant[i] && o + 1 < n; i++) out[o++] = mant[i] == '-' ? '~' : mant[i];
    if (!strchr(mant, '.') && !expo[0] && o + 2 < n) { out[o++] = '.'; out[o++] = '0'; }
    if (expo[0]) {
        const char *x = expo;
        int neg = 0;
        if (*x == '-') { neg = 1; x++; } else if (*x == '+') x++;
        while (*x == '0' && x[1]) x++;
        if (o + 1 < n) out[o++] = 'E';
        if (neg && o + 1 < n) out[o++] = '~';
        while (*x && o + 1 < n) out[o++] = *x++;
    }
    out[o] = 0;
}

static int p_real_to_string(VM *vm) {
    REAL1("real_to_string");
    char buf[80];
    format_real(x, buf, sizeof buf);
    return ret(vm, 1, mk_ptr(vm_string_from(vm, buf, (uint32_t)strlen(buf))));
}

/* A numeral in C syntax (~ read as -) to a double, or with single to the
   nearest binary32 value; NONE when it does not start as a number. */
/* Reading a numeral in the current rounding mode. glibc's strtod and strtof
   round in the mode; mingw's round to the nearest whatever it is. So the
   numeral is read to the nearest, and then stepped to the other neighbour
   when the mode asks for it: the exact decimal expansion of the nearest,
   which printf gives with enough digits, is compared with the numeral. The
   result is the same with every C library. */

/* The significant digits of a decimal numeral [s, end), into digits (which
   has room for end - s + 1), and the exponent of the first one: the numeral
   is d.ddd * 10^exp. "" for zero. An exponent is kept to what cannot
   overflow; a numeral that needs more is not finite and not zero, and is
   not compared. */
static void decimal_digits(const char *s, const char *end, char *digits, long long *exp) {
    size_t n = 0;
    long long e = 0, point = -1, first = -1, pos = 0;
    for (; s < end && (*s == '-' || *s == '+'); s++) {}
    for (; s < end && ((*s >= '0' && *s <= '9') || *s == '.'); s++) {
        if (*s == '.') { point = pos; continue; }
        if (first < 0 && *s == '0') { pos++; continue; }
        if (first < 0) first = pos;
        digits[n++] = *s;
        pos++;
    }
    if (s < end && (*s == 'e' || *s == 'E')) {
        e = strtoll(s + 1, NULL, 10);
        if (e > 1000000000LL) e = 1000000000LL;
        if (e < -1000000000LL) e = -1000000000LL;
    }
    while (n > 0 && digits[n - 1] == '0') n--;
    digits[n] = 0;
    if (point < 0) point = pos;
    *exp = first < 0 ? 0 : e + point - first - 1;
}

/* -1, 0 or 1 as the magnitude of the numeral [s, end) is below, equal to or
   above |x|. */
static int decimal_compare(const char *s, const char *end, double x) {
    /* 767 significant digits are the most a double has */
    char x_text[1200];
    int n = snprintf(x_text, sizeof x_text, "%.780e", fabs(x));
    char *a = malloc((size_t)(end - s) + 1), *b = malloc((size_t)n + 1);
    if (!a || !b) { free(a); free(b); return 0; }
    long long ea, eb;
    decimal_digits(s, end, a, &ea);
    decimal_digits(x_text, x_text + n, b, &eb);
    int c;
    if (!a[0] || !b[0]) c = (a[0] != 0) - (b[0] != 0);
    else if (ea != eb) c = ea < eb ? -1 : 1;
    else { c = strcmp(a, b); c = c < 0 ? -1 : c > 0 ? 1 : 0; }
    free(a);
    free(b);
    return c;
}

static double parse_rounded(const char *buf, char **end, int single) {
    int mode = fegetround();
    fesetround(FE_TONEAREST);
    errno = 0;
    double x = single ? (double)strtof(buf, end) : strtod(buf, end);
    int range = errno == ERANGE;
    fesetround(mode);
    if (mode == FE_TONEAREST || *end == buf || isnan(x)) return x;
    for (const char *c = buf; c < *end; c++)
        if (!((*c >= '0' && *c <= '9') || *c == '.' || *c == '-' || *c == '+' || *c == 'e' || *c == 'E'))
            return x;   /* inf, nan, hexadecimal: nothing to round */
    int negative = buf[0] == '-';
    double big = single ? FLT_MAX : DBL_MAX;
    if (isinf(x)) {
        /* beyond the largest finite number: where the mode rounds toward
           zero, the result is that number */
        if (range && (mode == FE_TOWARDZERO || (mode == FE_DOWNWARD && !negative) || (mode == FE_UPWARD && negative)))
            return negative ? -big : big;
        return x;
    }
    int c = decimal_compare(buf, *end, x);   /* the numeral against |x| */
    if (c == 0) return x;
    /* the numeral is further from zero than x (c > 0), or nearer */
    int above = negative ? c < 0 : c > 0;    /* the numeral is above x */
    double toward;
    if (mode == FE_UPWARD) { if (!above) return x; toward = INFINITY; }
    else if (mode == FE_DOWNWARD) { if (above) return x; toward = -INFINITY; }
    else { if (c > 0) return x; toward = 0.0; }   /* FE_TOWARDZERO */
    if (single) return (double)nextafterf((float)x, (float)toward);
    return nextafter(x, toward);
}

static int real_parse(VM *vm, const char *name, int single) {
    Obj *s = check_obj(vm, ARG(0), K_STRING, name);
    uint64_t n = obj_length(s);
    const char *b = obj_bytes(s);
    char *buf = malloc((size_t)n + 1);   /* a numeral may have any number of digits */
    if (!buf) vm_limit(vm, "out of memory");
    uint64_t i = 0, o = 0;
    while (i < n && (b[i] == ' ' || b[i] == '\t' || b[i] == '\n')) i++;
    for (; i < n; i++) buf[o++] = b[i] == '~' ? '-' : b[i];
    buf[o] = 0;
    if (o == 0 || !((buf[0] >= '0' && buf[0] <= '9') || buf[0] == '-' || buf[0] == '+' || buf[0] == '.')) {
        free(buf);
        return ret(vm, 1, mk_con0(0));
    }
    char *end;
    double d = parse_rounded(buf, &end, single);
    int none = end == buf;
    free(buf);
    if (none) return ret(vm, 1, mk_con0(0));
    Value r = mk_some(vm, mk_real(d));
    return ret(vm, 1, r);
}
static int p_real_from_string(VM *vm) { return real_parse(vm, "real_from_string", 0); }
static int p_real_single_from_string(VM *vm) { return real_parse(vm, "real_single_from_string", 1); }
/* Real32: a double rounded to binary32 in the current rounding mode. */
static int p_real_to_single(VM *vm) {
    REAL1("real_to_single");
    volatile float f = (float)x;
    return ret(vm, 1, mk_real((double)f));
}
static int p_real_sqrt(VM *vm) { REAL1("real_sqrt"); return ret(vm, 1, mk_real(sqrt(x))); }
static int p_real_exp(VM *vm) { REAL1("real_exp"); return ret(vm, 1, mk_real(exp(x))); }
static int p_real_ln(VM *vm) { REAL1("real_ln"); return ret(vm, 1, mk_real(log(x))); }
static int p_real_sin(VM *vm) { REAL1("real_sin"); return ret(vm, 1, mk_real(sin(x))); }
static int p_real_cos(VM *vm) { REAL1("real_cos"); return ret(vm, 1, mk_real(cos(x))); }
static int p_real_tan(VM *vm) { REAL1("real_tan"); return ret(vm, 1, mk_real(tan(x))); }
static int p_real_atan(VM *vm) { REAL1("real_atan"); return ret(vm, 1, mk_real(atan(x))); }
static int p_real_atan2(VM *vm) { REAL2("real_atan2"); return ret(vm, 2, mk_real(atan2(x, y))); }
static int p_real_pow(VM *vm) { REAL2("real_pow"); return ret(vm, 2, mk_real(pow(x, y))); }
static int p_real_is_nan(VM *vm) { REAL1("real_is_nan"); return ret(vm, 1, mk_bool(isnan(x))); }

/* --- the parts of REAL and MATH that need the C library (all ISO C99) --- */
static int p_real_floor_r(VM *vm) { REAL1("real_floor_r"); return ret(vm, 1, mk_real(floor(x))); }
static int p_real_ceil_r(VM *vm) { REAL1("real_ceil_r"); return ret(vm, 1, mk_real(ceil(x))); }
static int p_real_trunc_r(VM *vm) { REAL1("real_trunc_r"); return ret(vm, 1, mk_real(trunc(x))); }
static int p_real_round_r(VM *vm) { REAL1("real_round_r"); return ret(vm, 1, mk_real(round_to_even(x))); }
static int p_real_sign_bit(VM *vm) { REAL1("real_sign_bit"); return ret(vm, 1, mk_bool(signbit(x) != 0)); }
static int p_real_copy_sign(VM *vm) { REAL2("real_copy_sign"); return ret(vm, 2, mk_real(copysign(x, y))); }
static int p_real_frexp_man(VM *vm) { REAL1("real_frexp_man"); int e; return ret(vm, 1, mk_real(frexp(x, &e))); }
static int p_real_frexp_exp(VM *vm) {
    REAL1("real_frexp_exp");
    int e = 0;
    if (!isnan(x) && !isinf(x) && x != 0.0) (void)frexp(x, &e);
    return ret(vm, 1, mk_int(e));
}
static int p_real_ldexp(VM *vm) {
    check_tag(vm, ARG(1), T_REAL, "real_ldexp");
    check_tag(vm, ARG(0), T_INT, "real_ldexp");
    double x = val_real(ARG(1));
    int64_t n = val_imm(ARG(0));
    if (n > 100000) n = 100000;
    if (n < -100000) n = -100000;
    return ret(vm, 2, mk_real(ldexp(x, (int)n)));
}
static int p_real_next_after(VM *vm) { REAL2("real_next_after"); return ret(vm, 2, mk_real(nextafter(x, y))); }
static int p_real_rem(VM *vm) { REAL2("real_rem"); return ret(vm, 2, mk_real(fmod(x, y))); }

/* printf of a finite real with n digits after the point; the longest result
   is that of %f for the largest real, 309 digits before the point. */
static int real_printf(VM *vm, const char *name, const char *format) {
    check_tag(vm, ARG(1), T_REAL, name);
    check_tag(vm, ARG(0), T_INT, name);
    double x = val_real(ARG(1));
    int64_t n = val_imm(ARG(0));
    if (n < 0 || n > 100000) return raise_with(vm, 2, EXN_SIZE);
    size_t cap = (size_t)n + 400;
    char *buf = malloc(cap);
    if (!buf) vm_limit(vm, "out of memory");
    int len = snprintf(buf, cap, format, (int)n, x);
    Obj *s = vm_string_from(vm, buf, (uint32_t)len);
    free(buf);
    return ret(vm, 2, mk_ptr(s));
}
static int p_real_fmt_e(VM *vm) { return real_printf(vm, "real_fmt_e", "%.*e"); }
static int p_real_fmt_f(VM *vm) { return real_printf(vm, "real_fmt_f", "%.*f"); }
/* the next decimal of as many digits above s, one of %e's; 0 where all are
   nines, whose next has fewer */
static int decimal_above(char *s) {
    for (char *p = s + strcspn(s, "e"); p-- > s; ) {
        if (*p == '.') continue;
        if (*p != '9') { ++*p; return 1; }
        *p = '0';
    }
    return 0;
}
/* The fewest digits that read back as x >= 0: those of the decimal nearest to
   it, or at a power of two, below which the reals lie twice as close as above
   it, those of the next above that. */
static int p_real_shortest(VM *vm) {
    REAL1("real_shortest");
    char buf[64];
    int len = 0, e, power = frexp(x, &e) == 0.5;
    for (int k = 0; k <= 16; k++) {
        len = snprintf(buf, sizeof buf, "%.*e", k, x);
        if (strtod(buf, NULL) == x) break;
        if (power && decimal_above(buf) && strtod(buf, NULL) == x) break;
    }
    return ret(vm, 1, mk_ptr(vm_string_from(vm, buf, (uint32_t)len)));
}
static const int rounding_modes[4] = { FE_TONEAREST, FE_DOWNWARD, FE_UPWARD, FE_TOWARDZERO };
void vm_rounding(VM *vm, int k) {
    fesetround(rounding_modes[k]);
    vm->rounding = k;
}
int vm_rounding_now(void) {
    int mode = fegetround(), k = 0;
    for (int i = 0; i < 4; i++) if (rounding_modes[i] == mode) k = i;
    return k;
}
static int p_real_set_round(VM *vm) {
    INT1("real_set_round");
    if (x < 0 || x > 3) vm_fatal(vm, "primitive real_set_round: bad mode");
    vm_rounding(vm, (int)x);
    return ret(vm, 1, mk_unit());
}
static int p_real_get_round(VM *vm) { return ret(vm, 1, mk_int(vm_rounding_now())); }
static int p_real_sinh(VM *vm) { REAL1("real_sinh"); return ret(vm, 1, mk_real(sinh(x))); }
static int p_real_cosh(VM *vm) { REAL1("real_cosh"); return ret(vm, 1, mk_real(cosh(x))); }
static int p_real_tanh(VM *vm) { REAL1("real_tanh"); return ret(vm, 1, mk_real(tanh(x))); }

/* ================================================================ char */
#define CHAR2(name) int64_t x = val_imm(ARG(1)), y = val_imm(ARG(0)); check_tag(vm, ARG(1), T_CHAR, name); check_tag(vm, ARG(0), T_CHAR, name)
static int p_char_ord(VM *vm) { check_tag(vm, ARG(0), T_CHAR, "char_ord"); return ret(vm, 1, mk_int(val_imm(ARG(0)))); }
static int p_char_lt(VM *vm) { CHAR2("char_lt"); return ret(vm, 2, mk_bool(x < y)); }
static int p_char_le(VM *vm) { CHAR2("char_le"); return ret(vm, 2, mk_bool(x <= y)); }
static int p_char_gt(VM *vm) { CHAR2("char_gt"); return ret(vm, 2, mk_bool(x > y)); }
static int p_char_ge(VM *vm) { CHAR2("char_ge"); return ret(vm, 2, mk_bool(x >= y)); }

/* ================================================================ string */
/* two strings of the length escape (value.h), their first LEN_ESCAPE bytes
   equal: the rest, then their lengths (str_cmp) */
#if defined(__GNUC__)
__attribute__((noinline, cold))
#endif
static int str_cmp_long(const Obj *a, const Obj *b) {
    uint64_t la = obj_length(a), lb = obj_length(b), n = la < lb ? la : lb;
    int c = memcmp(obj_bytes_c(a) + LEN_ESCAPE, obj_bytes_c(b) + LEN_ESCAPE, n - LEN_ESCAPE);
    if (c != 0) return c < 0 ? -1 : 1;
    return la == lb ? 0 : la < lb ? -1 : 1;
}
/* ... and their equality, all their bytes */
#if defined(__GNUC__)
__attribute__((noinline, cold))
#endif
static int str_eq_long(const Obj *a, const Obj *b) {
    return obj_length(a) == obj_length(b) && memcmp(obj_bytes_c(a), obj_bytes_c(b), obj_length(a)) == 0;
}
/* by the headers' lengths, a bound below each length, so that the bytes up
   to the shorter's compare as they are and a string of the escape is
   longer than any other; two of the escape the rest (str_cmp_long) */
static int str_cmp(Obj *a, Obj *b) {
    uint32_t n = obj_len(a) < obj_len(b) ? obj_len(a) : obj_len(b);
    int c = n ? memcmp(obj_bytes(a), obj_bytes(b), n) : 0;
    if (c != 0) return c < 0 ? -1 : 1;
    if (obj_len(a) == obj_len(b)) return obj_len(a) == LEN_ESCAPE ? str_cmp_long(a, b) : 0;
    return obj_len(a) < obj_len(b) ? -1 : 1;
}
#define STR2(name) Obj *a = check_obj(vm, ARG(1), K_STRING, name); Obj *b = check_obj(vm, ARG(0), K_STRING, name)

static int p_string_size(VM *vm) { Obj *s = check_obj(vm, ARG(0), K_STRING, "string_size"); return ret(vm, 1, mk_int(obj_length(s))); }
static int p_string_sub(VM *vm) {
    Obj *s = check_obj(vm, ARG(1), K_STRING, "string_sub");
    check_tag(vm, ARG(0), T_INT, "string_sub");
    int64_t i = val_imm(ARG(0));
    if (i < 0 || past_last((uint64_t)i, s)) return raise_with(vm, 2, EXN_SUBSCRIPT);
    return ret(vm, 2, mk_char((unsigned char)obj_bytes(s)[i]));
}
static int p_string_concat(VM *vm) {
    STR2("string_concat");
    /* by the headers' lengths: where one is of the escape (value.h) the sum
       is LEN_ESCAPE or more, and the lengths are read from the chunks */
    uint64_t la = obj_len(a), lb = obj_len(b);
    if (la + lb >= LEN_ESCAPE) { la = obj_length(a); lb = obj_length(b); }
    uint64_t n = la + lb;
    Obj *r = n > MAX_STRING ? NULL : vm_try_alloc(vm, K_STRING, 0, n);
    if (!r) return raise_with(vm, 2, EXN_SIZE);
    a = val_ptr(ARG(1)); b = val_ptr(ARG(0));   /* may have moved */
    memcpy(obj_bytes(r), obj_bytes(a), la);
    memcpy(obj_bytes(r) + la, obj_bytes(b), lb);
    return ret(vm, 2, mk_ptr(r));
}
/* A chain of ^ of k strings, made at once (Simplify's part concat). */
static int concat_all(VM *vm, int k, const char *name) {
    uint64_t n = 0;
    for (int i = k - 1; i >= 0; i--) n += obj_len(check_obj(vm, ARG(i), K_STRING, name));
    /* by the headers' lengths, as p_string_concat */
    int escaped = n >= LEN_ESCAPE;
    if (escaped) {
        n = 0;
        for (int i = k - 1; i >= 0; i--) n += obj_length(val_ptr(ARG(i)));
    }
    Obj *r = n > MAX_STRING ? NULL : vm_try_alloc(vm, K_STRING, 0, n);
    if (!r) return raise_with(vm, k, EXN_SIZE);
    char *to = obj_bytes(r);
    for (int i = k - 1; i >= 0; i--) {
        Obj *s = val_ptr(ARG(i));   /* may have moved */
        uint64_t len = escaped ? obj_length(s) : obj_len(s);
        memcpy(to, obj_bytes(s), len);
        to += len;
    }
    return ret(vm, k, mk_ptr(r));
}
static int p_string_concat3(VM *vm) { return concat_all(vm, 3, "string_concat3"); }
static int p_string_concat4(VM *vm) { return concat_all(vm, 4, "string_concat4"); }
static int p_string_extract(VM *vm) {
    Obj *s = check_obj(vm, ARG(2), K_STRING, "string_extract");
    check_tag(vm, ARG(1), T_INT, "string_extract");
    check_tag(vm, ARG(0), T_INT, "string_extract");
    int64_t i = val_imm(ARG(1)), n = val_imm(ARG(0));
    if (i < 0 || n < 0 || past_end((uint64_t)i + (uint64_t)n, s)) return raise_with(vm, 3, EXN_SUBSCRIPT);
    Obj *r = vm_try_alloc(vm, K_STRING, 0, (uint64_t)n);
    if (!r) return raise_with(vm, 3, EXN_SIZE);
    s = val_ptr(ARG(2));
    if (n) memcpy(obj_bytes(r), obj_bytes(s) + i, (size_t)n);
    return ret(vm, 3, mk_ptr(r));
}
static int p_string_lt(VM *vm) { STR2("string_lt"); return ret(vm, 2, mk_bool(str_cmp(a, b) < 0)); }
static int p_string_le(VM *vm) { STR2("string_le"); return ret(vm, 2, mk_bool(str_cmp(a, b) <= 0)); }
static int p_string_gt(VM *vm) { STR2("string_gt"); return ret(vm, 2, mk_bool(str_cmp(a, b) > 0)); }
static int p_string_ge(VM *vm) { STR2("string_ge"); return ret(vm, 2, mk_bool(str_cmp(a, b) >= 0)); }
static int p_string_compare(VM *vm) { STR2("string_compare"); return ret(vm, 2, mk_int(str_cmp(a, b))); }

/* The comparisons that answer an order: LESS, EQUAL and GREATER are the
   nullary constructors 0, 1 and 2 of lib/basis/initial.sml (TAG_LESS, ...). */
static Value mk_order(int c) { return mk_con0(c < 0 ? TAG_LESS : c == 0 ? TAG_EQUAL : TAG_GREATER); }
static int p_int_order(VM *vm) { INT2("int_order"); return ret(vm, 2, mk_order(x < y ? -1 : x > y)); }
static int p_word_order(VM *vm) { WORD2("word_order"); return ret(vm, 2, mk_order(x < y ? -1 : x > y)); }
static int p_char_order(VM *vm) { CHAR2("char_order"); return ret(vm, 2, mk_order(x < y ? -1 : x > y)); }
static int p_string_order(VM *vm) { STR2("string_order"); return ret(vm, 2, mk_order(str_cmp(a, b))); }
/* `=` where the compiler knows the type is string (performance M5, D7 B):
   the lengths, then the bytes -- values_equal's case for two strings. */
static int p_string_eq(VM *vm) {
    STR2("string_eq");
    /* by the headers' lengths; two of the escape (value.h) out of line, tested
       before the bytes, so that nothing is kept across memcmp */
    return ret(vm, 2, mk_bool(a == b || (obj_len(a) == obj_len(b)
                                         && (obj_len(a) != LEN_ESCAPE ? memcmp(obj_bytes(a), obj_bytes(b), obj_len(a)) == 0
                                                                      : str_eq_long(a, b)))));
}
static int p_string_from_char(VM *vm) {
    check_tag(vm, ARG(0), T_CHAR, "string_from_char");
    char c = (char)val_imm(ARG(0));
    return ret(vm, 1, mk_ptr(vm_string_from(vm, &c, 1)));
}

/* Walks an SML list; returns its length or -1 if malformed. A cell is one
   object of two fields, head and tail (vm_cons). */
static int64_t list_length(Value l) {
    int64_t n = 0;
    for (;;) {
        if (val_is(l, T_CON0)) return n;
        if (!val_is(l, T_PTR) || obj_kind(val_ptr(l)) != K_CON || obj_len(val_ptr(l)) != 2) return -1;
        l = obj_field(val_ptr(l), 1);
        n++;
    }
}
static Value list_head(Value l) { return obj_field(val_ptr(l), 0); }
static Value list_tail(Value l) { return obj_field(val_ptr(l), 1); }

/* ================================================================ system */
static int push_string_value(VM *vm, const char *s) {
    Obj *o = vm_string_from(vm, s, (uint32_t)strlen(s));
    return ret(vm, 1, mk_ptr(o));
}

/* a string of the system layer's, which is the caller's to free: the
   program's, "" for NULL */
static int push_owned(VM *vm, char *s, int arity) {
    Obj *o = vm_string_from(vm, s ? s : "", s ? (uint32_t)strlen(s) : 0);
    free(s);
    return ret(vm, arity, mk_ptr(o));
}
/* and as an option, NONE for NULL */
static int push_owned_option(VM *vm, char *s, int arity) {
    if (!s) return ret(vm, arity, mk_con0(0));
    Obj *o = vm_string_from(vm, s, (uint32_t)strlen(s));
    free(s);
    return ret(vm, arity, mk_some(vm, mk_ptr(o)));
}

static int p_sys_errno(VM *vm) { return ret(vm, 1, mk_int(sys_errno())); }
static int push_error_msg(VM *vm, int e, int arity) {
    char said[SYS_ERROR_MSG];
    sys_error_msg(e, said, sizeof said);
    return ret(vm, arity, mk_ptr(vm_string_from(vm, said, (uint32_t)strlen(said))));
}
/* (a number that no int of C holds is no error's: -1, which is none's either) */
static int as_errno(int64_t x) { return x == (int)x ? (int)x : -1; }
static int p_sys_error_msg(VM *vm) { INT1("sys_error_msg"); return push_error_msg(vm, as_errno(x), 1); }
static int p_sys_error_name(VM *vm) { INT1("sys_error_name"); return push_string_value(vm, sys_error_name(as_errno(x))); }
static int p_sys_error_of_name(VM *vm) {
    Obj *s = check_obj(vm, ARG(0), K_STRING, "sys_error_of_name");
    char *name = malloc((size_t)obj_length(s) + 1);
    if (!name) vm_limit(vm, "out of memory");
    memcpy(name, obj_bytes(s), obj_length(s));
    name[obj_length(s)] = 0;
    int e = sys_error_of_name(name);
    free(name);
    return ret(vm, 1, mk_int(e));
}

static int p_time_now(VM *vm) { return ret(vm, 1, mk_int(sys_time_now())); }
static int p_time_user(VM *vm) { return ret(vm, 1, mk_int(sys_time_user())); }
static int p_time_sys(VM *vm) { return ret(vm, 1, mk_int(sys_time_sys())); }
static int p_time_gc_user(VM *vm) { return ret(vm, 1, mk_int(vm->gc_user_us)); }
static int p_time_gc_sys(VM *vm) { return ret(vm, 1, mk_int(vm->gc_sys_us)); }
static int p_time_sleep(VM *vm) { INT1("time_sleep"); return fiber_sleep(vm, x); }

/* A number of the system's own choosing -- an offset, an inode, a limit --
   has 64 bits, and an int two fewer below the sign: where one of the n is
   none, the call failed, with EOVERFLOW, as the system's own do for a number
   that the caller's type does not hold. */
static int told_all(const int64_t *xs, int n) {
    for (int i = 0; i < n; i++) if (!int_fits(xs[i])) { sys_set_errno(EOVERFLOW); return 0; }
    return 1;
}
static int64_t told(int64_t x) { return told_all(&x, 1) ? x : -1; }

/* A list of the ints in xs, built on the VM stack so that the collector sees
   every cell while the next one is allocated. */
static int push_int_list(VM *vm, const int64_t *xs, int n, int arity) {
    vm_push(vm, mk_nil());
    for (int i = n; i > 0; i--) {
        vm_push(vm, mk_int(xs[i - 1]));
        vm_cons(vm);
    }
    Value l = vm_pop(vm);
    return ret(vm, arity, l);
}

/* The ints of a list, at most n of them; -1 when the list is malformed or
   longer than n. */
static int int_list(Value l, int32_t *out, int n) {
    int64_t len = list_length(l);
    if (len < 0 || len > n) return -1;
    for (int i = 0; i < (int)len; i++) {
        Value head = list_head(l);
        if (!val_is(head, T_INT)) return -1;
        out[i] = (int32_t)val_imm(head);
        l = list_tail(l);
    }
    return (int)len;
}

/* The strings a system call left one after another, as a list. */
static int push_strings(VM *vm, const char *packed, int arity) {
    int n = 0;
    for (const char *p = packed; p && *p; p += strlen(p) + 1) n++;
    vm_push(vm, mk_nil());
    /* backwards, so that the list comes out in order */
    for (int i = n; i > 0; i--) {
        const char *p = packed;
        for (int k = 1; k < i; k++) p += strlen(p) + 1;
        Obj *s = vm_string_from(vm, p, (uint32_t)strlen(p));
        vm_push(vm, mk_ptr(s));
        vm_cons(vm);
    }
    Value l = vm_pop(vm);
    return ret(vm, arity, l);
}

static int p_date_parts(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "date_parts");
    check_tag(vm, ARG(0), T_INT, "date_parts");
    int32_t parts[9];
    if (sys_date_parts(val_imm(ARG(1)), (int)val_imm(ARG(0)), parts) != 0) return push_int_list(vm, NULL, 0, 2);
    int64_t wide[9];
    for (int i = 0; i < 9; i++) wide[i] = parts[i];
    return push_int_list(vm, wide, 9, 2);
}

static int p_date_seconds(VM *vm) {
    check_tag(vm, ARG(0), T_INT, "date_seconds");
    int32_t parts[9];
    for (int i = 0; i < 9; i++) parts[i] = 0;
    parts[8] = -1;
    if (int_list(ARG(1), parts, 9) < 0) vm_fatal(vm, "primitive date_seconds: malformed list");
    int64_t t = sys_date_seconds(parts, (int)val_imm(ARG(0)));
    if (t == INT64_MIN) return push_int_list(vm, NULL, 0, 2);
    int64_t wide[10];
    wide[0] = t;
    for (int i = 0; i < 9; i++) wide[i + 1] = parts[i];
    return push_int_list(vm, wide, 10, 2);
}

static int p_date_offset(VM *vm) {
    INT1("date_offset");
    int32_t offset = 0;
    if (sys_date_offset(x, &offset) != 0) return raise_with(vm, 1, EXN_DOMAIN);
    return ret(vm, 1, mk_int(offset));
}

/* Date.fmt: strftime of the C locale, written here so that every platform
   formats the same. The library passes only the directives of the
   specification, aAbBcdHIjmMpSUwWxXyYZ% (lib/basis/date.sml), and a date
   that is valid, with a year that fits a C int. The rules are glibc's: %Y
   without padding and with a sign ("-5"), %y the year modulo 100 counted
   from below (95 for -5), %c as %a %b %e %H:%M:%S %Y. Only %Z, the name of
   the local zone, is asked of the system (sys_date_format), and only for a
   local date: the library writes the zone of any other. parts[] is as
   sys_date_parts fills it. */
typedef struct { char *out; size_t n, cap; int refused; } Text;   /* (refused: there was no memory for the rest) */
static void put_bytes(Text *t, const char *s, size_t k) {
    if (k > t->cap - t->n) {
        size_t cap = 2 * t->cap + k;   /* (a zone's name is as long as the system has it) */
        char *more = cap > t->cap && !t->refused ? realloc(t->out, cap) : NULL;
        if (!more) { t->refused = 1; return; }
        t->out = more;
        t->cap = cap;
    }
    memcpy(t->out + t->n, s, k);
    t->n += k;
}
static void put(Text *t, const char *s) { put_bytes(t, s, strlen(s)); }
static void put_number(Text *t, long long v, int width, char pad) {
    char buf[32];
    int k = snprintf(buf, sizeof buf, "%lld", v);
    for (; k < width; k++) { char p[2] = { pad, 0 }; put(t, p); }
    put(t, buf);
}
static const char *const day_names[7] =
    { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" };
static const char *const month_names[12] =
    { "January", "February", "March", "April", "May", "June", "July", "August",
      "September", "October", "November", "December" };
static void put_name(Text *t, const char *const *names, int n, int i, int abbreviated) {
    if (i < 0 || i >= n) { put(t, "?"); return; }
    char buf[16];
    snprintf(buf, sizeof buf, abbreviated ? "%.3s" : "%s", names[i]);
    put(t, buf);
}
static void format_date(Text *t, const char *format, size_t length, const int32_t parts[9], int local) {
    long long year = (long long)parts[5] + 1900;
    int hour = parts[2], wday = parts[6], yday = parts[7];
    for (const char *f = format, *end = format + length; f < end; f++) {
        if (*f != '%' || f + 1 == end) { put_bytes(t, f, 1); continue; }
        switch (*++f) {
        case 'a': put_name(t, day_names, 7, wday, 1); break;
        case 'A': put_name(t, day_names, 7, wday, 0); break;
        case 'b': put_name(t, month_names, 12, parts[4], 1); break;
        case 'B': put_name(t, month_names, 12, parts[4], 0); break;
        case 'c':
            format_date(t, "%a %b ", 6, parts, local);
            put_number(t, parts[3], 2, ' ');
            format_date(t, " %H:%M:%S %Y", 12, parts, local);
            break;
        case 'd': put_number(t, parts[3], 2, '0'); break;
        case 'H': put_number(t, hour, 2, '0'); break;
        case 'I': put_number(t, hour % 12 == 0 ? 12 : hour % 12, 2, '0'); break;
        case 'j': put_number(t, yday + 1, 3, '0'); break;
        case 'm': put_number(t, parts[4] + 1, 2, '0'); break;
        case 'M': put_number(t, parts[1], 2, '0'); break;
        case 'p': put(t, hour < 12 ? "AM" : "PM"); break;
        case 'S': put_number(t, parts[0], 2, '0'); break;
        case 'U': put_number(t, (yday + 7 - wday) / 7, 2, '0'); break;
        case 'w': put_number(t, wday, 1, '0'); break;
        case 'W': put_number(t, (yday + 7 - (wday + 6) % 7) / 7, 2, '0'); break;
        case 'x': format_date(t, "%m/%d/%y", 8, parts, local); break;
        case 'X': format_date(t, "%H:%M:%S", 8, parts, local); break;
        case 'y': put_number(t, (year % 100 + 100) % 100, 2, '0'); break;
        case 'Y': put_number(t, year, 1, '0'); break;
        case 'Z': {
            char zone[128];
            int k = local ? sys_date_format("%Z", parts, 1, zone, sizeof zone) : 0;
            if (k > 0 && (size_t)k < sizeof zone) { zone[k] = 0; put(t, zone); }
            break;
        }
        case '%': put(t, "%"); break;
        default: put_bytes(t, f - 1, 2);
        }
    }
}

static int p_date_format(VM *vm) {
    Obj *f = check_obj(vm, ARG(2), K_STRING, "date_format");
    check_tag(vm, ARG(0), T_INT, "date_format");
    int32_t parts[9];
    for (int i = 0; i < 9; i++) parts[i] = 0;
    if (int_list(ARG(1), parts, 9) < 0) vm_fatal(vm, "primitive date_format: malformed list");
    /* a buffer that grows with what the format gives: Size where it cannot
       be had, or the string made */
    size_t length = (size_t)obj_length(f);
    char *format = malloc(length + 1), *out = malloc(256);
    if (!format || !out) { free(format); free(out); return raise_with(vm, 3, EXN_SIZE); }
    memcpy(format, obj_bytes(f), length);
    Text t = { out, 0, 256, 0 };
    format_date(&t, format, length, parts, (int)val_imm(ARG(0)));
    free(format);
    if (t.refused) { free(t.out); return raise_with(vm, 3, EXN_SIZE); }
    Obj *s = read_string(vm, t.out, t.n);
    if (!s) return raise_with(vm, 3, EXN_SIZE);
    return ret(vm, 3, mk_ptr(s));
}

/* The string of a K_STRING argument, as a C string the caller frees. */
static char *c_string(VM *vm, Value v, const char *prim) {
    Obj *s = check_obj(vm, v, K_STRING, prim);
    char *out = malloc((size_t)obj_length(s) + 1);
    if (!out) vm_limit(vm, "out of memory");
    memcpy(out, obj_bytes(s), obj_length(s));
    out[obj_length(s)] = 0;
    return out;
}

/* Whether argument i, a string, holds a NUL. A string of the system's ends at
   one, so nothing of the system's has such a name, and the name cut short is
   another's: the call fails, as one that the system refused, with EINVAL. */
static int nul_in(VM *vm, int i, const char *prim) {
    Obj *s = check_obj(vm, ARG(i), K_STRING, prim);
    if (!obj_length(s) || !memchr(obj_bytes(s), 0, obj_length(s))) return 0;
    sys_set_errno(EINVAL);
    return 1;
}
/* and one of the strings of argument i, a list */
static int nul_among(VM *vm, int i, const char *prim) {
    int64_t n = list_length(ARG(i));
    if (n < 0) vm_fatal(vm, "primitive %s: malformed list", prim);
    Value l = ARG(i);
    for (; n > 0; n--, l = list_tail(l)) {
        Obj *s = check_obj(vm, list_head(l), K_STRING, prim);
        if (obj_length(s) && memchr(obj_bytes(s), 0, obj_length(s))) { sys_set_errno(EINVAL); return 1; }
    }
    return 0;
}

/* The calls that name a file or a directory are made in place, whatever the
   backend, though the interface has a kind for most of them (IO_STAT to
   IO_SYMLINK): of a cached name that takes a quarter to a twelfth of the
   processor time that the ring takes. What it gives up, and what another way
   or an option would take, is in docs/runtime.md, Calls on a path. */

/* A primitive that takes a path and gives an int. */
#define PATH_INT(name, call)                                   \
    static int p_##name(VM *vm) {                              \
        if (nul_in(vm, 0, #name)) return ret(vm, 1, mk_int(-1)); \
        char *path = c_string(vm, ARG(0), #name);              \
        int64_t r; IN_C_LONG(vm, r = call(path));                              \
        free(path);                                            \
        return ret(vm, 1, mk_int(told(r)));                    \
    }
PATH_INT(os_mkdir, sys_mkdir)
PATH_INT(os_rmdir, sys_rmdir)
PATH_INT(os_chdir, sys_chdir)
PATH_INT(os_remove, sys_remove)
PATH_INT(os_file_kind, sys_file_kind)
PATH_INT(os_link_kind, sys_link_kind)
PATH_INT(os_file_size, sys_file_size)
/* (a time before 1970 is below 0: the smallest int is the failure) */
static int p_os_mod_time(VM *vm) {
    char *path = c_string(vm, ARG(0), "os_mod_time");
    int64_t r; IN_C_LONG(vm, r = sys_mod_time(path));
    free(path);
    return ret(vm, 1, mk_int(r == INT64_MIN ? INT_MIN_VALUE : r));
}

/* A primitive that takes a path and gives a string, empty on failure. */
#define PATH_STRING(name, call)                                \
    static int p_##name(VM *vm) {                              \
        if (nul_in(vm, 0, #name)) return push_owned(vm, NULL, 1); \
        char *path = c_string(vm, ARG(0), #name);              \
        char *r; IN_C_LONG(vm, r = call(path));                                \
        free(path);                                            \
        return push_owned(vm, r, 1);                           \
    }
PATH_STRING(os_read_link, sys_read_link)
PATH_STRING(os_real_path, sys_real_path)

static int p_os_getcwd(VM *vm) { char *r; IN_C_LONG(vm, r = sys_getcwd()); return push_owned(vm, r, 1); }
static int p_os_tmp_name(VM *vm) { char *r; IN_C_LONG(vm, r = sys_tmp_name()); return push_owned(vm, r, 1); }

static int p_os_rename(VM *vm) {
    if (nul_in(vm, 1, "os_rename") || nul_in(vm, 0, "os_rename")) return ret(vm, 2, mk_int(-1));
    char *from = c_string(vm, ARG(1), "os_rename");
    char *to = c_string(vm, ARG(0), "os_rename");
    int r;
    IN_C_LONG(vm, r = sys_rename(from, to));
    free(from);
    free(to);
    return ret(vm, 2, mk_int(r));
}

static int p_os_access(VM *vm) {
    if (nul_in(vm, 2, "os_access")) return ret(vm, 3, mk_int(-1));
    char *path = c_string(vm, ARG(2), "os_access");
    check_tag(vm, ARG(1), T_INT, "os_access");
    check_tag(vm, ARG(0), T_INT, "os_access");
    int64_t flags = val_imm(ARG(1));
    int r;
    IN_C_LONG(vm, r = sys_access(path, (flags & 1) != 0, (flags & 2) != 0, (flags & 4) != 0));
    free(path);
    return ret(vm, 3, mk_int(r));
}

static int p_os_set_time(VM *vm) {
    if (nul_in(vm, 2, "os_set_time")) return ret(vm, 3, mk_int(-1));
    char *path = c_string(vm, ARG(2), "os_set_time");
    check_tag(vm, ARG(1), T_INT, "os_set_time");
    check_tag(vm, ARG(0), T_INT, "os_set_time");
    int64_t a1 = val_imm(ARG(1)), a0 = val_imm(ARG(0));
    int r;
    IN_C_LONG(vm, r = sys_set_time(path, a1, (int)a0));
    free(path);
    return ret(vm, 3, mk_int(r));
}

static int p_os_file_id(VM *vm) {
    if (nul_in(vm, 0, "os_file_id")) return push_int_list(vm, NULL, 0, 1);
    char *path = c_string(vm, ARG(0), "os_file_id");
    int64_t id[2];
    int ok;
    IN_C_LONG(vm, ok = sys_file_id(path, &id[0], &id[1]));
    free(path);
    return push_int_list(vm, id, ok == 0 && told_all(id, 2) ? 2 : 0, 1);
}

static int p_os_open_dir(VM *vm) {
    if (nul_in(vm, 0, "os_open_dir")) return ret(vm, 1, mk_int(-1));
    char *path = c_string(vm, ARG(0), "os_open_dir");
    int r;
    IN_C_LONG(vm, r = sys_open_dir(path));
    free(path);
    return ret(vm, 1, mk_int(r));
}

static int p_os_read_dir(VM *vm) {
    INT1("os_read_dir");
    char *name;
    IN_C(vm, name = sys_read_dir((int)x));
    return push_owned_option(vm, name, 1);
}

static int p_os_rewind_dir(VM *vm) { INT1("os_rewind_dir"); IN_C(vm, x = sys_rewind_dir((int)x)); return ret(vm, 1, mk_int(x)); }
static int p_os_close_dir(VM *vm) { INT1("os_close_dir"); return ret(vm, 1, mk_int(sys_close_dir((int)x))); }


/* An open that the system could not make at once (sys_openf_now), for a pipe
   whose other end nobody has: a helper waits for that, or who opens it later
   may be a fiber of this worker's. What the primitive prim returns at once, or 0
   and *op, which is over */
static int open_waits(VM *vm, int prim, const char *path, int flags, int mode, IoOp **op) {
    size_t n = strlen(path) + 1;
    *op = fiber_op(vm, IO_OPEN, (int64_t)n);
    memcpy((*op)->data, path, n);
    (*op)->flags = flags;
    (*op)->mode = mode;
    return fiber_waits(vm, prim, *op);
}
/* the result of a call that a helper made: it, or -1 and errno */
static int64_t helped(VM *vm, IoOp *op) {
    int64_t r = op->result;
    fiber_op_free(vm, op);
    if (r >= 0) return r;
    sys_set_errno((int)-r);
    return -1;
}

/* A handle of the library is the descriptor the system gave, for these
   primitives; the ones of the VM's own table go through descriptor_of. */
static int p_posix_openf(VM *vm) {
    IoOp *op = fiber_answer(vm);
    if (op) return ret(vm, 3, mk_int(helped(vm, op)));
    if (nul_in(vm, 2, "posix_openf")) return ret(vm, 3, mk_int(-1));
    char *path = c_string(vm, ARG(2), "posix_openf");
    check_tag(vm, ARG(1), T_INT, "posix_openf");
    check_tag(vm, ARG(0), T_INT, "posix_openf");
    int flags = (int)val_imm(ARG(1)), mode = (int)val_imm(ARG(0)), may = fiber_may_wait(vm), r = 0;
    int64_t fd;
    IN_C_LONG(vm, fd = may ? sys_openf_now(path, flags, mode) : sys_openf(path, flags, mode));
    if (fd == -2 && !(r = open_waits(vm, PRIM_posix_openf, path, flags, mode, &op))) fd = helped(vm, op);
    free(path);
    return r ? r : ret(vm, 3, mk_int(fd));
}

static int p_posix_close(VM *vm) {
    INT1("posix_close");
    return ret(vm, 1, mk_int(fiber_close_fd(vm, (int)x)));
}
static int p_posix_dup(VM *vm) { INT1("posix_dup"); return ret(vm, 1, mk_int(sys_dup((int)x))); }

static int p_posix_dup2(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "posix_dup2");
    check_tag(vm, ARG(0), T_INT, "posix_dup2");
    int old = (int)val_imm(ARG(1)), new = (int)val_imm(ARG(0));
    int64_t r;
    if (old != new && sys_desc_kind(old) >= 0 && fiber_close_known(vm, new, old, &r)) {
        if (r < 0) sys_set_errno((int)-r);
        return ret(vm, 2, mk_int(r < 0 ? -1 : new));
    }
    IN_C_LONG(vm, r = sys_dup2(old, new));   /* (it closes the second) */
    return ret(vm, 2, mk_int(r));
}

static int p_posix_pipe(VM *vm) {
    int fds[2];
    int ok = sys_pipe(fds);
    int64_t out[2] = { fds[0], fds[1] };
    return push_int_list(vm, out, ok == 0 ? 2 : 0, 1);
}

/* A read of descriptor fd, or of the file f of the VM's table where it is
   not NULL, of at most n bytes, as sys_read_fd's; where
   the user's interrupt ended it (a terminal's, sys_read_fd), *raised says
   so: the interrupt raised, the caller's arity arguments popped, where the
   mask lets it, else the read again (docs/runtime.md, Interrupts) */
/* the flag a wait of the system layer looks at, where the program catches
   the user's interrupt: its first worker's, which the handler sets */
static const volatile int *wait_flag(const VM *vm) { return fiber_told(&vm->shared->sched.catches) ? &vm->shared->workers->interrupt : NULL; }
/* an interrupt ended a wait in place (EINTR): whether it is the running
   fiber's to raise. Where not, the wait goes on, the mask holding it or the
   fiber it is for having been told */
static int wait_cut(VM *vm) { fiber_interrupt_found(vm); return vm_interrupted(vm); }

static int64_t read_in_c(VM *vm, int fd, char *buf, int64_t n) {
    const volatile int *flag = wait_flag(vm);
    int64_t got;
    IN_C_LONG(vm, got = sys_read_fd(fd, buf, n, flag));
    return got;
}
static int64_t read_fd(VM *vm, OpenFile *f, int fd, char *buf, int64_t n, int arity, int *raised) {
    int64_t got;
    *raised = 0;
    while ((got = f ? file_read(vm, f, buf, n, wait_flag(vm)) : read_in_c(vm, fd, buf, n)) < 0 && sys_errno() == EINTR && (vm_asked(vm->shared->workers) & 1))
        if (wait_cut(vm)) { vm->sp -= (size_t)arity; *raised = 1; return vm_interrupt(vm); }
    return got;
}

int fiber_fd_waits(VM *vm, int fd) { return sys_desc_kind(fd) > 1 && io_waits(fiber_io(vm), fd) == 1; }
/* the same of a socket whose call says -EAGAIN */
static int socket_waits(VM *vm, int h) { return io_waits(fiber_io(vm), h) == 1; }

/* the string of the `got` bytes that a fiber has read of fd, at buf in op,
   which is freed; or errno's e where there are none. seeks: they are given
   back where the heap does not hold them */
static int read_answer(VM *vm, int fd, IoOp *op, const char *buf, int64_t got, int e, int seeks) {
    Obj *s = vm_try_alloc(vm, K_STRING, 0, (uint64_t)got);
    if (s && got) memcpy(obj_bytes(s), buf, (size_t)got);
    fiber_op_free(vm, op);
    if (!s) {
        if (got && seeks) sys_lseek_fd(fd, -got, SEEK_CUR);
        return raise_with(vm, 2, EXN_SIZE);
    }
    sys_set_errno(got ? 0 : e);
    return ret(vm, 2, mk_ptr(s));
}
/* where in a file those bytes begin that a read which does not wait has left
   out, for they are not cached: it gave k of n, or -1 and errno's e.
   -1: it left out none. The page cache lacks whole pages (PAGE divides the
   size of every system's), and a file seldom ends where one does. A pipe has
   no such place */
enum { PAGE = 4096 };
static int64_t not_cached(int fd, int64_t k, int e, int64_t n) {
    if (k == 0 || k >= n || (k < 0 && e != EAGAIN)) return -1;
    int64_t at = sys_lseek_fd(fd, 0, SEEK_CUR);
    return k > 0 && (at == 0 || at % PAGE) ? -1 : at;
}
/* fiber_read of a file for which the page cache has not all of the bytes: they
   go to op->meta, op->room are asked for, those before op->data are there,
   and the descriptor stands behind those, at op->offset, where some are not
   cached. They are fetched (fiber_fetch), a part at a time, into the very
   place, and then read there; came: a fetch is over. Or they are read in
   place, where nothing fetches, or one was in vain; -1: all of them are to be */
static int file_read_on(VM *vm, int fd, IoOp *op, int came) {
    int fetches = came || fiber_fetches(vm), place = !fetches, e = 0;
    for (;;) {
        int64_t had = op->data - op->meta, rest = op->room - had, part = rest < FETCH_MOST ? rest : FETCH_MOST, k;
        if (!place) {
            if (!came) {
                op->n = part;
                op->how = IO_OR_READY | (had ? IO_REST : 0);
                int r = fiber_waits(vm, PRIM_posix_read, op);
                if (r) return r;
            }
            came = 0;
            if (had && op->result == -ECANCELED) break;   /* (the interrupt is still to be raised) */
            if (op->ended == IO_CLOSED || io_gone(op)) { e = EBADF; break; }
        }
        /* Another fiber has read by the descriptor meanwhile, whose bytes come
           between; from here on none does, since every posix_read has the
           scheduler's lock but while it waits */
        if (had && sys_lseek_fd(fd, 0, SEEK_CUR) != op->offset) break;
        if (place) {
            IN_C(vm, k = sys_read_fd(fd, op->data, part, NULL));
            e = k < 0 ? sys_errno() : 0;
            if (k > 0) op->data += k;
            if (k < part || k == rest) break;
            op->offset += k;
            place = !fetches;
        } else {
            k = sys_try_fd(fd, op->data, rest, 0);
            e = k < 0 ? sys_errno() : 0;
            if (k > 0) op->data += k;
            int64_t at = not_cached(fd, k, e, rest);
            if (at < 0) break;
            place = k < 0 && at == op->offset;
            if (place && !had) { fiber_op_free(vm, op); return -1; }
            op->offset = at;
        }
    }
    return read_answer(vm, fd, op, op->meta, op->data - op->meta, e, 1);
}
/* posix_read by a fiber (fiber_may_wait): -1 where nothing was read that
   would wait, which is then to be read in place. A file gives all the bytes
   there are, up to n, as it does in place, though only the first of them may
   be cached (sys_try_fd gives those) */
static int fiber_read(VM *vm, int fd, int64_t n) {
    IoOp *op = fiber_answer(vm);
    int seeks = 1;   /* for all that is known */
    /* (where the others are read in place, it is one call that does it, which gives the lock back) */
    if (!op && worlds(vm) && !fiber_fetches(vm) && sys_desc_kind(fd) == 0) return -1;
again:
    if (op && op->offset >= 0) return file_read_on(vm, fd, op, 1);
    if (op && io_only_ready(op)) {
        int gone = io_gone(op);
        fiber_op_free(vm, op);
        op = NULL;
        seeks = 0;
        if (gone) {
            sys_set_errno(EBADF);
            return ret(vm, 2, mk_ptr(vm_string_from(vm, "", 0)));
        }
    }
    if (!op) {
        char *buf = read_buffer(&n);
        if (!buf) return raise_with(vm, 2, EXN_SIZE);
        int64_t got = sys_try_fd(fd, buf, n, 0), at = -1;
        int e = got < 0 ? sys_errno() : 0, waits = e == EAGAIN || e == ENOSYS, kind = waits ? sys_desc_kind(fd) : -1;
        if (seeks && (got > 0 || kind == 0)) at = not_cached(fd, got, e, n);
        if (at >= 0 && (waits || sys_desc_kind(fd) == 0)) {
            if (got < 0 && !fiber_fetches(vm)) { free(buf); return -1; }
            op = fiber_op(vm, IO_READ, n);
            op->h = fd;
            op->offset = at;
            op->meta = op->data;
            if (got > 0) { memcpy(op->data, buf, (size_t)got); op->data += got; }
            free(buf);
            return file_read_on(vm, fd, op, 0);
        }
        if (waits) {
            free(buf);
            if (kind < 2 || io_waits(fiber_io(vm), fd) != 1) return -1;
            op = fiber_op(vm, IO_READ, 0);
            op->h = fd;
            op->room = op->n = n;
            op->how = IO_LAZY | IO_OR_READY | (e == EAGAIN ? IO_TRIED : 0);
            int r = fiber_waits(vm, PRIM_posix_read, op);
            if (r) return r;
            goto again;
        } else {
            Obj *s = read_string(vm, buf, got < 0 ? 0 : (size_t)got);
            if (!s) {
                if (got > 0) sys_lseek_fd(fd, -got, SEEK_CUR);
                return raise_with(vm, 2, EXN_SIZE);
            }
            sys_set_errno(e);
            return ret(vm, 2, mk_ptr(s));
        }
    }
    return read_answer(vm, fd, op, op->data, op->moved, op->result < 0 ? (int)-op->result : 0, 0);
}

static int p_posix_read(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "posix_read");
    check_tag(vm, ARG(0), T_INT, "posix_read");
    int64_t n = val_imm(ARG(0));
    if (n < 0 || n > MAX_STRING) return raise_with(vm, 2, EXN_SIZE);
    if (fiber_may_wait(vm)) {
        int r = fiber_read(vm, (int)val_imm(ARG(1)), n);
        if (r >= 0) return r;
    }
    char *buf = read_buffer(&n);
    if (!buf) return raise_with(vm, 2, EXN_SIZE);
    int fd = (int)val_imm(ARG(1)), raised;
    int64_t got = read_fd(vm, NULL, fd, buf, n, 2, &raised);
    if (raised) { free(buf); return 1; }
    if (got < 0) got = 0;
    Obj *s = read_string(vm, buf, (size_t)got);
    if (!s) {
        /* what came is more than the heap holds: a descriptor that seeks
           is put back before it, the bytes of one that does not are lost */
        if (got) sys_lseek_fd(fd, -got, SEEK_CUR);
        return raise_with(vm, 2, EXN_SIZE);
    }
    return ret(vm, 2, mk_ptr(s));
}

/* An operation that takes n bytes of o, or puts them there, from buf on: of
   a large object where it lies, else by a copy, since a collection may move
   it meanwhile (D28 of the concurrent-runtime roadmap) */
static IoOp *op_of(VM *vm, int kind, Obj *o, char *buf, int64_t n) {
    size_t pin = vm_hold(vm, o);
    IoOp *op = fiber_op(vm, kind, pin ? 0 : n);
    if ((op->pin = pin)) { op->data = buf; op->n = n; }
    else memcpy(op->data, buf, (size_t)n);
    return op;
}
/* sys_write_fd of the string s from its byte `from` on. Among several workers
   it is made in C, of a large string where it lies and of a copy else, and
   without the lock: who reads the other end may need it */
static int64_t write_of(VM *vm, int fd, Obj *s, int64_t from) {
    char *bytes = obj_bytes(s) + from, few[8192], *copy = few;
    int64_t n = obj_length(s) - from, r;
    if (!worlds(vm)) return sys_write_fd(fd, bytes, n);
    size_t pin = vm_hold(vm, s);
    if (!pin) {
        if (n > (int64_t)sizeof few && !(copy = malloc((size_t)n))) vm_no_memory(vm, "bytes to write");
        bytes = memcpy(copy, bytes, (size_t)n);
    }
    IN_C_LONG(vm, r = sys_write_fd(fd, bytes, n));
    int e = sys_errno();
    vm_let_go(vm, pin);
    if (copy != few) free(copy);
    sys_set_errno(e);
    return r;
}
/* posix_write by a fiber. As a write in place it is over when all of the
   bytes have gone, but on a descriptor that does not wait */
static int fiber_write(VM *vm, int fd, Obj *s) {
    int64_t n = obj_length(s), gone;
    IoOp *op = fiber_answer(vm);
    if (!op) {
        gone = sys_try_fd(fd, obj_bytes(s), n, 1);
        int e = gone < 0 ? sys_errno() : EAGAIN;
        if (gone == n || (gone < 0 && e != EAGAIN && e != ENOSYS)) return ret(vm, 2, mk_int(gone));
        if (gone < 0) gone = 0;
        if (!fiber_fd_waits(vm, fd)) {
            int64_t k = write_of(vm, fd, s, gone);
            return ret(vm, 2, mk_int(k >= 0 ? gone + k : gone ? gone : -1));
        }
        op = op_of(vm, IO_WRITE, s, obj_bytes(s) + gone, n - gone);
        op->h = fd;
        op->how = IO_ALL | (e == EAGAIN ? IO_TRIED : 0) | (gone ? IO_REST : 0);
        int r = fiber_waits(vm, PRIM_posix_write, op);
        if (r) return r;
    }
    gone = n - op->n + op->moved;
    int e = (int)-op->result;
    fiber_op_free(vm, op);
    if (gone == 0 && n > 0) { sys_set_errno(e); gone = -1; }
    return ret(vm, 2, mk_int(gone));
}

static int p_posix_write(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "posix_write");
    Obj *s = check_obj(vm, ARG(0), K_STRING, "posix_write");
    if (fiber_may_wait(vm)) return fiber_write(vm, (int)val_imm(ARG(1)), s);
    int64_t k = write_of(vm, (int)val_imm(ARG(1)), s, 0);
    return ret(vm, 2, mk_int(k));
}

/* the same where they need not wait, whatever the descriptor's mode, which
   other processes may share */
static int p_posix_try_read(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "posix_try_read");
    check_tag(vm, ARG(0), T_INT, "posix_try_read");
    int fd = (int)val_imm(ARG(1)), events = 1;
    if (val_imm(ARG(0)) <= 0 || sys_poll(&fd, &events, 1, 0, NULL) != 0) return p_posix_read(vm);
    sys_set_errno(EAGAIN);
    return ret(vm, 2, mk_ptr(vm_string_from(vm, "", 0)));
}
static int p_posix_try_write(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "posix_try_write");
    Obj *s = check_obj(vm, ARG(0), K_STRING, "posix_try_write");
    int fd = (int)val_imm(ARG(1));
    int64_t n = obj_length(s), k = -1;
    if (sys_fd_tells(fd) < 2) sys_set_errno(ENOSYS);
    else if (n == 0) k = 0;
    else {
        k = sys_try_fd(fd, obj_bytes(s), n, 1);
        int e = k < 0 ? sys_errno() : 0;
        if (e == ENOSYS || (e == EAGAIN && sys_desc_kind(fd) <= 1)) k = write_of(vm, fd, s, 0);
        else if (e) sys_set_errno(e);
    }
    return ret(vm, 2, mk_int(k));
}

static int p_posix_lseek(VM *vm) {
    check_tag(vm, ARG(2), T_INT, "posix_lseek");
    check_tag(vm, ARG(1), T_INT, "posix_lseek");
    check_tag(vm, ARG(0), T_INT, "posix_lseek");
    return ret(vm, 3, mk_int(told(sys_lseek_fd((int)val_imm(ARG(2)), val_imm(ARG(1)), (int)val_imm(ARG(0))))));
}

/* (a ring's own, else a helper's. Under --slice nobody waits for a disk) */
static int p_posix_fsync(VM *vm) {
    IoOp *op = fiber_answer(vm);
    INT1("posix_fsync");
    if (!op && fiber_may_wait(vm) && !vm->shared->sliced) {
        op = fiber_op(vm, IO_SYNC, 0);
        op->h = (int)x;
        op->how = IO_SLOW;
        int r = fiber_waits(vm, PRIM_posix_fsync, op);
        if (r) return r;
    }
    if (op) x = helped(vm, op); else IN_C_LONG(vm, x = sys_fsync((int)x));
    return ret(vm, 1, mk_int(x));
}

static int p_posix_fcntl(VM *vm) {
    check_tag(vm, ARG(2), T_INT, "posix_fcntl");
    check_tag(vm, ARG(1), T_INT, "posix_fcntl");
    check_tag(vm, ARG(0), T_INT, "posix_fcntl");
    return ret(vm, 3, mk_int(sys_fcntl((int)val_imm(ARG(2)), (int)val_imm(ARG(1)), (int)val_imm(ARG(0)))));
}

static int p_posix_ftruncate(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "posix_ftruncate");
    check_tag(vm, ARG(0), T_INT, "posix_ftruncate");
    int64_t fd = val_imm(ARG(1)), size = val_imm(ARG(0));
    int r;
    IN_C_LONG(vm, r = sys_ftruncate((int)fd, size));
    return ret(vm, 2, mk_int(r));
}

static int p_posix_stat(VM *vm) {
    if (nul_in(vm, 2, "posix_stat")) return push_int_list(vm, NULL, 0, 3);
    char *path = c_string(vm, ARG(2), "posix_stat");
    check_tag(vm, ARG(1), T_INT, "posix_stat");
    check_tag(vm, ARG(0), T_INT, "posix_stat");
    int64_t out[11];
    int64_t a1 = val_imm(ARG(1)), a0 = val_imm(ARG(0));
    int ok;
    IN_C_LONG(vm, ok = sys_stat_of(path[0] ? path : NULL, (int)a1 == 0, (int)a0, out));
    free(path);
    return push_int_list(vm, out, ok == 0 && told_all(out, 11) ? 11 : 0, 3);
}

/* A lock that another process holds, which a helper waits for (IO_CUT). One that
   comes though the fiber was interrupted is the program's, and the interrupt
   waits (fiber.c, comes_back); where the call was left to the helper, since the
   system has no way to end it, the lock is given back */
typedef struct { int fd, command; int64_t range[5]; } Locking;
static int64_t call_lock(void *data, int64_t room) {
    const Locking *l = data;
    int64_t out[5];
    (void)room;
    return sys_lock(l->fd, l->command, (int)l->range[0], (int)l->range[1], l->range[2], l->range[3], out, io_cut()) == 0 ? 0 : -(int64_t)errno;
}
static void drop_lock(int64_t result, void *data, int64_t room) {
    const Locking *l = data;
    int64_t out[5];
    (void)room;
    if (l && result >= 0) (void)sys_lock(l->fd, l->command, (int)sys_const("F_UNLCK"), (int)l->range[1], l->range[2], l->range[3], out, NULL);
}
/* posix_lock (fd, command, type, whence, start, length) */
static int p_posix_lock(VM *vm) {
    for (int i = 0; i < 6; i++) check_tag(vm, ARG(i), T_INT, "posix_lock");
    IoOp *op = fiber_answer(vm);
    int64_t a5 = val_imm(ARG(5)), a4 = val_imm(ARG(4)), a3 = val_imm(ARG(3)), a2 = val_imm(ARG(2)), a1 = val_imm(ARG(1)), a0 = val_imm(ARG(0));
    int64_t out[5];
    int ok = -2;
    if (!op) {
        int may = fiber_may_wait(vm);
        IN_C_LONG(vm, ok = may ? sys_lock_now((int)a5, (int)a4, (int)a3, (int)a2, a1, a0, out)
                               : sys_lock((int)a5, (int)a4, (int)a3, (int)a2, a1, a0, out, NULL));
        if (ok == -2) {
            op = fiber_op(vm, IO_CALL, (int64_t)sizeof(Locking));
            Locking *l = (Locking *)(void *)op->data;
            op->h = l->fd = (int)a5;
            l->command = (int)a4;
            memcpy(l->range, out, sizeof out);
            op->call = call_lock;
            op->drop = drop_lock;
            op->how = IO_CUT | IO_LONG;
            int r = fiber_waits(vm, PRIM_posix_lock, op);
            if (r) return r;
        }
    }
    if (op) {
        ok = (int)helped(vm, op);
        out[0] = a3; out[1] = a2; out[2] = a1; out[3] = a0; out[4] = 0;
    }
    return push_int_list(vm, out, ok == 0 && told_all(out, 5) ? 5 : 0, 6);
}

/* posix_pathconf (path, fd, name): of the descriptor when the path is "" */
static int p_posix_pathconf(VM *vm) {
    if (nul_in(vm, 2, "posix_pathconf") || nul_in(vm, 0, "posix_pathconf")) return push_int_list(vm, NULL, 0, 3);
    char *path = c_string(vm, ARG(2), "posix_pathconf");
    check_tag(vm, ARG(1), T_INT, "posix_pathconf");
    char *name = c_string(vm, ARG(0), "posix_pathconf");
    int64_t v;
    int64_t a1 = val_imm(ARG(1));
    int ok;
    IN_C_LONG(vm, ok = sys_pathconf(path[0] ? path : NULL, (int)a1, name, &v));
    free(path);
    free(name);
    return push_int_list(vm, &v, ok == 0 && told_all(&v, 1) ? 1 : 0, 3);
}

/* The terminal: posix_tcgetattr fd, posix_tcsetattr (fd, action, numbers),
   posix_tcop (op, fd, argument); see sys_tcgetattr for the numbers. */
static int p_posix_tcgetattr(VM *vm) {
    check_tag(vm, ARG(0), T_INT, "posix_tcgetattr");
    int n = 6 + sys_nccs();
    int64_t *out = malloc((size_t)n * sizeof *out);
    if (!out) vm_limit(vm, "out of memory");
    int ok = sys_tcgetattr((int)val_imm(ARG(0)), out);
    int r = push_int_list(vm, out, ok == 0 ? n : 0, 1);
    free(out);
    return r;
}

/* What a terminal is asked that waits until its output is out, or for who
   writes to it: a helper asks it (IO_CUT) */
typedef struct { int op, fd; int64_t argument; } Tty;
static int64_t call_tty(void *data, int64_t room) {
    const Tty *t = data;
    (void)room;
    int64_t r = sys_tcop(t->op, t->fd, t->argument, io_cut());
    return r < 0 ? -(int64_t)errno : r;
}
static int tty_asks(VM *vm, int prim, int what, int fd, int64_t argument, IoOp **op) {
    Tty t = { what, fd, argument };
    *op = fiber_op(vm, IO_CALL, (int64_t)sizeof t);
    memcpy((*op)->data, &t, sizeof t);
    (*op)->h = fd;
    (*op)->call = call_tty;
    (*op)->how = IO_CUT | IO_LONG;
    return fiber_waits(vm, prim, *op);
}
/* What was written to the terminal is out, for a primitive that is to set it:
   1, by a helper that has waited for that; 0: the setting itself is to wait, or
   fails at once; -1 and errno; and in *w what prim returns at once, or 0. What
   another fiber writes between that and the setting is the program's affair */
static int tty_drained(VM *vm, int prim, int fd, int *w) {
    IoOp *op = fiber_answer(vm);
    *w = 0;
    if (!op) {
        int waits = 0;
        if (fiber_may_wait(vm)) IN_C_LONG(vm, waits = sys_tty_waits(fd));   /* (it may stop the process) */
        if (!waits || (*w = tty_asks(vm, prim, 0, fd, 0, &op))) return 0;
    }
    return helped(vm, op) < 0 ? -1 : 1;
}
static int p_posix_tcsetattr(VM *vm) {
    check_tag(vm, ARG(2), T_INT, "posix_tcsetattr");
    check_tag(vm, ARG(1), T_INT, "posix_tcsetattr");
    int n = 6 + sys_nccs();
    int32_t *narrow = malloc((size_t)n * sizeof *narrow);
    int64_t *in = malloc((size_t)n * sizeof *in);
    if (!narrow || !in) vm_limit(vm, "out of memory");
    int r = 0, w = 0;
    if (int_list(ARG(0), narrow, n) != n) { sys_set_errno(EINVAL); r = -1; }
    else {
        for (int i = 0; i < n; i++) in[i] = narrow[i];
        int64_t fd = val_imm(ARG(2)), when = val_imm(ARG(1));
        int drained = when == sys_const("TCSANOW") ? 0 : tty_drained(vm, PRIM_posix_tcsetattr, (int)fd, &w);
        if (drained < 0) r = -1;
        else if (!w) IN_C_LONG(vm, r = sys_tcsetattr((int)fd, (int)when, in, drained));   /* (which may wait for what was written) */
    }
    free(narrow);
    free(in);
    return w ? w : ret(vm, 3, mk_int(r));
}

static int p_posix_tcop(VM *vm) {
    IoOp *over = fiber_answer(vm);
    if (over) return ret(vm, 3, mk_int(helped(vm, over)));
    for (int i = 0; i < 3; i++) check_tag(vm, ARG(i), T_INT, "posix_tcop");
    int64_t op = val_imm(ARG(2)), fd = val_imm(ARG(1)), arg = val_imm(ARG(0)), r;
    int waits = 0;
    if ((op == 0 || op == 2 || op == 3) && fiber_may_wait(vm)) IN_C_LONG(vm, waits = sys_tty_waits((int)fd));
    if (!waits) IN_C_LONG(vm, r = sys_tcop((int)op, (int)fd, arg, NULL));
    else {
        int w = tty_asks(vm, PRIM_posix_tcop, (int)op, (int)fd, arg, &over);
        if (w) return w;
        r = helped(vm, over);
    }
    return ret(vm, 3, mk_int(r));
}

/* socket_linger (fd, set, seconds): [seconds] afterwards (~1 when off), []
   on failure */
static int p_socket_linger(VM *vm) {
    for (int i = 0; i < 3; i++) check_tag(vm, ARG(i), T_INT, "socket_linger");
    int seconds = (int)val_imm(ARG(0));
    int64_t out = 0;
    int ok = sys_linger((int)val_imm(ARG(2)), (int)val_imm(ARG(1)), &seconds);
    out = seconds;
    return push_int_list(vm, &out, ok == 0 ? 1 : 0, 3);
}
static int p_socket_query(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "socket_query");
    check_tag(vm, ARG(0), T_INT, "socket_query");
    return ret(vm, 2, mk_int(sys_socket_query((int)val_imm(ARG(1)), (int)val_imm(ARG(0)))));
}

static int p_posix_utime(VM *vm) {
    if (nul_in(vm, 2, "posix_utime")) return ret(vm, 3, mk_int(-1));
    char *path = c_string(vm, ARG(2), "posix_utime");
    check_tag(vm, ARG(1), T_INT, "posix_utime");
    check_tag(vm, ARG(0), T_INT, "posix_utime");
    int64_t a1 = val_imm(ARG(1)), a0 = val_imm(ARG(0));
    int r;
    IN_C_LONG(vm, r = sys_utime(path, a1, a0));
    free(path);
    return ret(vm, 3, mk_int(r));
}

static int p_posix_chmod(VM *vm) {
    if (nul_in(vm, 2, "posix_chmod")) return ret(vm, 3, mk_int(-1));
    char *path = c_string(vm, ARG(2), "posix_chmod");
    check_tag(vm, ARG(1), T_INT, "posix_chmod");
    check_tag(vm, ARG(0), T_INT, "posix_chmod");
    int64_t a1 = val_imm(ARG(1)), a0 = val_imm(ARG(0));
    int r;
    IN_C_LONG(vm, r = sys_chmod(path[0] ? path : NULL, (int)a1, (int)a0));
    free(path);
    return ret(vm, 3, mk_int(r));
}

static int p_posix_chown(VM *vm) {
    if (nul_in(vm, 3, "posix_chown")) return ret(vm, 4, mk_int(-1));
    char *path = c_string(vm, ARG(3), "posix_chown");
    check_tag(vm, ARG(2), T_INT, "posix_chown");
    check_tag(vm, ARG(1), T_INT, "posix_chown");
    check_tag(vm, ARG(0), T_INT, "posix_chown");
    int64_t a2 = val_imm(ARG(2)), a1 = val_imm(ARG(1)), a0 = val_imm(ARG(0));
    int r;
    IN_C_LONG(vm, r = sys_chown(path[0] ? path : NULL, (int)a2, a1, a0));
    free(path);
    return ret(vm, 4, mk_int(r));
}

#define TWO_PATHS(name, call)                                  \
    static int p_##name(VM *vm) {                              \
        if (nul_in(vm, 1, #name) || nul_in(vm, 0, #name)) return ret(vm, 2, mk_int(-1)); \
        char *from = c_string(vm, ARG(1), #name);              \
        char *to = c_string(vm, ARG(0), #name);                \
        int r; IN_C_LONG(vm, r = call(from, to));                              \
        free(from); free(to);                                  \
        return ret(vm, 2, mk_int(r));                          \
    }
TWO_PATHS(posix_link, sys_link)
TWO_PATHS(posix_symlink, sys_symlink)

static int p_posix_mkfifo(VM *vm) {
    if (nul_in(vm, 1, "posix_mkfifo")) return ret(vm, 2, mk_int(-1));
    char *path = c_string(vm, ARG(1), "posix_mkfifo");
    check_tag(vm, ARG(0), T_INT, "posix_mkfifo");
    int64_t a0 = val_imm(ARG(0));
    int r;
    IN_C_LONG(vm, r = sys_mkfifo(path, (int)a0));
    free(path);
    return ret(vm, 2, mk_int(r));
}

static int p_posix_mkdir(VM *vm) {
    char *path = c_string(vm, ARG(1), "posix_mkdir");
    check_tag(vm, ARG(0), T_INT, "posix_mkdir");
    int64_t a0 = val_imm(ARG(0));
    int r;
    IN_C_LONG(vm, r = sys_mkdir_mode(path, (int)a0));
    free(path);
    return ret(vm, 2, mk_int(r));
}

static int p_posix_umask(VM *vm) { INT1("posix_umask"); return ret(vm, 1, mk_int(sys_umask((int)x))); }

/* The strings of a user or a group, with the numbers written after them. */
static int push_strings_and_ints(VM *vm, const char *packed, const int64_t *xs, int n, int arity) {
    vm_push(vm, mk_nil());
    for (int i = n; i > 0; i--) {
        char buffer[32];
        snprintf(buffer, sizeof buffer, "%lld", (long long)xs[i - 1]);
        vm_push(vm, mk_ptr(vm_string_from(vm, buffer, (uint32_t)strlen(buffer))));
        vm_cons(vm);
    }
    int count = 0;
    for (const char *p = packed; p && *p; p += strlen(p) + 1) count++;
    for (int i = count; i > 0; i--) {
        const char *p = packed;
        for (int k = 1; k < i; k++) p += strlen(p) + 1;
        vm_push(vm, mk_ptr(vm_string_from(vm, p, (uint32_t)strlen(p))));
        vm_cons(vm);
    }
    Value l = vm_pop(vm);
    return ret(vm, arity, l);
}

/* The databases of users, of groups, of protocols and of services, whose
   source may be a server: what prim returns at once, or 0, the entry (NULL,
   and errno) and its numbers. name and service are arguments, -1 for none */
enum { LOOK_USER, LOOK_GROUP, LOOK_LOGIN, LOOK_PROTOCOL, LOOK_PROTOCOL_NUMBER, LOOK_SERVICE, LOOK_PORT };
static int looked_up(VM *vm, int prim, const char *called, int what, int name, int service, int64_t number,
                     int64_t ids[2], char **packed);
static int p_posix_getpw(VM *vm) {
    check_tag(vm, ARG(0), T_INT, "posix_getpw");
    int64_t ids[2];
    char *packed;
    int w = looked_up(vm, PRIM_posix_getpw, "posix_getpw", LOOK_USER, 1, -1, val_imm(ARG(0)), ids, &packed);
    if (w) return w;
    if (!packed) return push_int_list(vm, NULL, 0, 2);
    int r = push_strings_and_ints(vm, packed, ids, 2, 2);
    free(packed);
    return r;
}

static int p_posix_getgr(VM *vm) {
    check_tag(vm, ARG(0), T_INT, "posix_getgr");
    int64_t ids[2];
    char *packed;
    int w = looked_up(vm, PRIM_posix_getgr, "posix_getgr", LOOK_GROUP, 1, -1, val_imm(ARG(0)), ids, &packed);
    if (w) return w;
    if (!packed) return push_int_list(vm, NULL, 0, 2);
    /* the name, the number, then the members */
    const char *group_members = packed + strlen(packed) + 1;
    vm_push(vm, mk_nil());
    int count = 0;
    for (const char *p = group_members; *p; p += strlen(p) + 1) count++;
    for (int i = count; i > 0; i--) {
        const char *p = group_members;
        for (int k = 1; k < i; k++) p += strlen(p) + 1;
        vm_push(vm, mk_ptr(vm_string_from(vm, p, (uint32_t)strlen(p))));
        vm_cons(vm);
    }
    char buffer[32];
    snprintf(buffer, sizeof buffer, "%lld", (long long)ids[0]);
    vm_push(vm, mk_ptr(vm_string_from(vm, buffer, (uint32_t)strlen(buffer))));
    vm_cons(vm);
    vm_push(vm, mk_ptr(vm_string_from(vm, packed, (uint32_t)strlen(packed))));
    vm_cons(vm);
    free(packed);
    Value l = vm_pop(vm);
    return ret(vm, 2, l);
}

/* ================================================================ Windows */
/* A list of n strings of the given lengths (bytes, NULs among them), built
   on the VM stack so that the collector sees every cell. */
static int push_byte_strings(VM *vm, const char *const *strs, const size_t *lens, int n, int arity) {
    vm_push(vm, mk_nil());
    for (int i = n; i > 0; i--) {
        vm_push(vm, mk_ptr(vm_string_from(vm, strs[i - 1], (uint32_t)lens[i - 1])));
        vm_cons(vm);
    }
    Value l = vm_pop(vm);
    return ret(vm, arity, l);
}
static int push_c_strings(VM *vm, const char *const *strs, int n, int arity) {
    size_t lens[8] = { 0 };
    for (int i = 0; i < n; i++) lens[i] = strlen(strs[i]);
    return push_byte_strings(vm, strs, lens, n, arity);
}
/* the list of the one string s, which is freed, or of none for NULL */
static int push_owned_list(VM *vm, char *s, int arity) {
    const char *one = s;
    int r = push_c_strings(vm, &one, s ? 1 : 0, arity);
    free(s);
    return r;
}
static int p_win_reg_open(VM *vm) {
    check_tag(vm, ARG(3), T_INT, "win_reg_open");
    check_tag(vm, ARG(1), T_INT, "win_reg_open");
    check_tag(vm, ARG(0), T_INT, "win_reg_open");
    if (nul_in(vm, 2, "win_reg_open")) return push_int_list(vm, NULL, 0, 4);
    char *name = c_string(vm, ARG(2), "win_reg_open");
    int64_t out[2];
    int r = sys_win_reg_open((int)val_imm(ARG(3)), name, (int)val_imm(ARG(1)), (int)val_imm(ARG(0)), out);
    free(name);
    return push_int_list(vm, out, r == 0 ? 2 : 0, 4);
}
static int p_win_reg_close(VM *vm) { INT1("win_reg_close"); return ret(vm, 1, mk_int(sys_win_reg_close((int)x))); }
static int p_win_reg_delete(VM *vm) {
    check_tag(vm, ARG(2), T_INT, "win_reg_delete");
    check_tag(vm, ARG(0), T_INT, "win_reg_delete");
    if (nul_in(vm, 1, "win_reg_delete")) return ret(vm, 3, mk_int(-1));
    char *name = c_string(vm, ARG(1), "win_reg_delete");
    int r = sys_win_reg_delete((int)val_imm(ARG(2)), name, (int)val_imm(ARG(0)));
    free(name);
    return ret(vm, 3, mk_int(r));
}
static int p_win_reg_enum(VM *vm) {
    for (int i = 0; i < 3; i++) check_tag(vm, ARG(i), T_INT, "win_reg_enum");
    return push_owned_list(vm, sys_win_reg_enum((int)val_imm(ARG(2)), (int)val_imm(ARG(1)), (int)val_imm(ARG(0))), 3);
}
static int p_win_reg_query(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "win_reg_query");
    if (nul_in(vm, 0, "win_reg_query")) return push_c_strings(vm, NULL, 0, 2);
    char *name = c_string(vm, ARG(0), "win_reg_query");
    int type = 0;
    int64_t length = 0;
    char *data = sys_win_reg_query((int)val_imm(ARG(1)), name, &type, &length);
    free(name);
    if (!data || length < 0) { free(data); return push_c_strings(vm, NULL, 0, 2); }
    char kind[16];
    snprintf(kind, sizeof kind, "%d", type);
    const char *strs[2] = { kind, data };
    size_t lens[2] = { strlen(kind), (size_t)length };
    int r = push_byte_strings(vm, strs, lens, 2, 2);
    free(data);
    return r;
}
static int p_win_reg_set(VM *vm) {
    check_tag(vm, ARG(3), T_INT, "win_reg_set");
    check_tag(vm, ARG(1), T_INT, "win_reg_set");
    if (nul_in(vm, 2, "win_reg_set")) return ret(vm, 4, mk_int(-1));
    char *name = c_string(vm, ARG(2), "win_reg_set");
    Obj *data = check_obj(vm, ARG(0), K_STRING, "win_reg_set");
    int r = sys_win_reg_set((int)val_imm(ARG(3)), name, (int)val_imm(ARG(1)), obj_bytes(data), (int64_t)obj_length(data));
    free(name);
    return ret(vm, 4, mk_int(r));
}
static int p_win_config(VM *vm) {
    INT1("win_config");
    return push_owned(vm, sys_win_config((int)x), 1);
}
static int p_win_version(VM *vm) {
    int64_t out[4];
    char *csd = sys_win_version(out);
    if (!csd) return push_c_strings(vm, NULL, 0, 1);
    char n[4][24];
    for (int i = 0; i < 4; i++) snprintf(n[i], sizeof n[i], "%lld", (long long)out[i]);
    const char *strs[5] = { n[0], n[1], n[2], n[3], csd };
    int r = push_c_strings(vm, strs, 5, 1);
    free(csd);
    return r;
}
static int p_win_volume(VM *vm) {
    if (nul_in(vm, 0, "win_volume")) return push_c_strings(vm, NULL, 0, 1);
    char *root = c_string(vm, ARG(0), "win_volume");
    int64_t out[2];
    char *names = sys_win_volume(root, out);
    free(root);
    if (!names) return push_c_strings(vm, NULL, 0, 1);
    char serial[24], longest[24];
    snprintf(serial, sizeof serial, "%lld", (long long)out[0]);
    snprintf(longest, sizeof longest, "%lld", (long long)out[1]);
    const char *strs[4] = { names, names + strlen(names) + 1, serial, longest };
    int r = push_c_strings(vm, strs, 4, 1);
    free(names);
    return r;
}
static int p_win_find_executable(VM *vm) {
    if (nul_in(vm, 0, "win_find_executable")) return push_owned_list(vm, NULL, 1);
    char *name = c_string(vm, ARG(0), "win_find_executable");
    char *path = sys_win_find_executable(name);
    free(name);
    return push_owned_list(vm, path, 1);
}
static int win_shell_execute(VM *vm);
static int p_win_shell_execute(VM *vm) { return win_shell_execute(vm); }   /* (below, with what else a helper is asked) */
static int p_win_spawn(VM *vm) {
    int32_t given[3];
    if (int_list(ARG(0), given, 3) != 3) vm_fatal(vm, "primitive win_spawn: malformed descriptors");
    if (nul_in(vm, 2, "win_spawn") || nul_in(vm, 1, "win_spawn")) return ret(vm, 3, mk_int(-1));
    char *command = c_string(vm, ARG(2), "win_spawn");
    char *arg = c_string(vm, ARG(1), "win_spawn");
    int fds[3] = { given[0], given[1], given[2] };
    files_flush_standard(vm);
    int64_t pid = sys_win_spawn(command, arg, fds);
    free(command);
    free(arg);
    return ret(vm, 3, mk_int(pid));
}
static int child_untold(VM *vm);
static int child_waits(VM *vm, int prim, int64_t pid, int flags, int *untold);
static int p_win_wait(VM *vm) {
    INT1("win_wait");
    int64_t code = 0;
    int untold = child_untold(vm), r;
    if (!fiber_may_wait(vm)) IN_C_LONG(vm, r = sys_win_wait(x, 0, &code));
    else while ((r = sys_win_wait(x, 1, &code)) == 0) {
        int w = child_waits(vm, PRIM_win_wait, x, 0, &untold);
        if (w) return w;
    }
    return push_int_list(vm, &code, r > 0 ? 1 : 0, 1);
}
static int p_win_dde_start(VM *vm) {
    if (nul_in(vm, 1, "win_dde_start") || nul_in(vm, 0, "win_dde_start")) return ret(vm, 2, mk_int(-1));
    char *service = c_string(vm, ARG(1), "win_dde_start");
    char *topic = c_string(vm, ARG(0), "win_dde_start");
    int r;
    IN_C_LONG(vm, r = sys_win_dde_start(service, topic));
    free(service);
    free(topic);
    return ret(vm, 2, mk_int(r));
}
static int p_win_dde_execute(VM *vm) {
    check_tag(vm, ARG(3), T_INT, "win_dde_execute");
    check_tag(vm, ARG(1), T_INT, "win_dde_execute");
    check_tag(vm, ARG(0), T_INT, "win_dde_execute");
    if (nul_in(vm, 2, "win_dde_execute")) return ret(vm, 4, mk_int(-1));
    char *command = c_string(vm, ARG(2), "win_dde_execute");
    int talk = (int)val_imm(ARG(3)), retries = (int)val_imm(ARG(1)), r;
    int64_t delay = val_imm(ARG(0));
    IN_C_LONG(vm, r = sys_win_dde_execute(talk, command, retries, delay));
    free(command);
    return ret(vm, 4, mk_int(r));
}
static int p_win_dde_stop(VM *vm) { INT1("win_dde_stop"); int r; IN_C_LONG(vm, r = sys_win_dde_stop((int)x)); return ret(vm, 1, mk_int(r)); }

/* ================================================================ sockets */
/* the address a call gave, "" where it failed */
static int push_addr(VM *vm, int ok, const SysAddr *a, int arity) {
    Obj *o = vm_string_from(vm, ok == 0 ? a->bytes : "", ok == 0 ? (uint32_t)a->length : 0);
    return ret(vm, arity, mk_ptr(o));
}

static int p_socket_create(VM *vm) {
    check_tag(vm, ARG(2), T_INT, "socket_create");
    check_tag(vm, ARG(1), T_INT, "socket_create");
    check_tag(vm, ARG(0), T_INT, "socket_create");
    return ret(vm, 3, mk_int(sys_socket((int)val_imm(ARG(2)), (int)val_imm(ARG(1)), (int)val_imm(ARG(0)))));
}

static int p_socket_pair(VM *vm) {
    check_tag(vm, ARG(2), T_INT, "socket_pair");
    check_tag(vm, ARG(1), T_INT, "socket_pair");
    check_tag(vm, ARG(0), T_INT, "socket_pair");
    int fds[2];
    int ok = sys_socketpair((int)val_imm(ARG(2)), (int)val_imm(ARG(1)), (int)val_imm(ARG(0)), fds);
    int64_t out[2] = { fds[0], fds[1] };
    return push_int_list(vm, out, ok == 0 ? 2 : 0, 3);
}

/* an address's length for a call that takes an int: one of 2 GiB or more
   stays longer than any address is, which the system refuses */
static int addr_length(const Obj *a) { return obj_length(a) > INT32_MAX ? INT32_MAX : (int)obj_length(a); }

#define SOCK_ADDR(name, call)                                               \
    static int p_##name(VM *vm) {                                           \
        check_tag(vm, ARG(1), T_INT, #name);                                \
        Obj *a = check_obj(vm, ARG(0), K_STRING, #name);                    \
        int r = call((int)val_imm(ARG(1)), obj_bytes(a), addr_length(a));                  \
        return ret(vm, 2, mk_int(r));                                       \
    }
SOCK_ADDR(socket_bind, sys_bind)
SOCK_ADDR(socket_connect, sys_connect)

static int p_socket_listen(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "socket_listen");
    check_tag(vm, ARG(0), T_INT, "socket_listen");
    return ret(vm, 2, mk_int(sys_listen((int)val_imm(ARG(1)), (int)val_imm(ARG(0)))));
}

static int p_socket_accept(VM *vm) { INT1("socket_accept"); IN_C_LONG(vm, x = sys_accept((int)x)); return ret(vm, 1, mk_int(x)); }

static int p_socket_send(VM *vm) {
    check_tag(vm, ARG(2), T_INT, "socket_send");
    Obj *b = check_obj(vm, ARG(1), K_STRING, "socket_send");
    check_tag(vm, ARG(0), T_INT, "socket_send");
    return ret(vm, 3, mk_int(sys_send((int)val_imm(ARG(2)), obj_bytes(b), obj_length(b), (int)val_imm(ARG(0)))));
}

static int p_socket_sendto(VM *vm) {
    check_tag(vm, ARG(3), T_INT, "socket_sendto");
    Obj *b = check_obj(vm, ARG(2), K_STRING, "socket_sendto");
    check_tag(vm, ARG(1), T_INT, "socket_sendto");
    Obj *a = check_obj(vm, ARG(0), K_STRING, "socket_sendto");
    int64_t k = sys_sendto((int)val_imm(ARG(3)), obj_bytes(b), obj_length(b), (int)val_imm(ARG(1)),
                           obj_bytes(a), addr_length(a));
    return ret(vm, 4, mk_int(k));
}

/* the buffer of a receive of at most *n bytes (read_buffer); NULL, for
   Size before the receive, where n is past a string's longest or not even
   a small buffer can be had. What came and the heap cannot hold is Size
   after it, the bytes lost. */
static char *receive_buffer(int64_t *n) {
    if (*n < 0 || *n > MAX_STRING) return NULL;
    return read_buffer(n);
}

static int p_socket_recv(VM *vm) {
    check_tag(vm, ARG(2), T_INT, "socket_recv");
    check_tag(vm, ARG(1), T_INT, "socket_recv");
    check_tag(vm, ARG(0), T_INT, "socket_recv");
    int64_t n = val_imm(ARG(1));
    char *buf = receive_buffer(&n);
    if (!buf) return raise_with(vm, 3, EXN_SIZE);
    int64_t fd = val_imm(ARG(2)), flags = val_imm(ARG(0)), got;
    IN_C_LONG(vm, got = sys_recv((int)fd, buf, n, (int)flags));
    Obj *s = read_string(vm, buf, got < 0 ? 0 : (size_t)got);
    if (!s) return raise_with(vm, 3, EXN_SIZE);
    return ret(vm, 3, mk_ptr(s));
}

static int p_socket_recvfrom(VM *vm) {
    check_tag(vm, ARG(2), T_INT, "socket_recvfrom");
    check_tag(vm, ARG(1), T_INT, "socket_recvfrom");
    check_tag(vm, ARG(0), T_INT, "socket_recvfrom");
    int64_t n = val_imm(ARG(1));
    char *buf = receive_buffer(&n);
    if (!buf) return raise_with(vm, 3, EXN_SIZE);
    SysAddr from;
    int64_t fd = val_imm(ARG(2)), flags = val_imm(ARG(0)), got;
    IN_C_LONG(vm, got = sys_recvfrom((int)fd, buf, n, (int)flags, &from));
    if (got < 0) { free(buf); return push_int_list(vm, NULL, 0, 3); }
    /* the bytes, then the address, built on the stack so the collector sees them */
    vm_push(vm, mk_nil());
    vm_push(vm, mk_ptr(vm_string_from(vm, from.bytes, (uint32_t)from.length)));
    vm_cons(vm);
    Obj *s = read_string(vm, buf, (size_t)got);
    if (!s) { vm_pop(vm); return raise_with(vm, 3, EXN_SIZE); }
    vm_push(vm, mk_ptr(s));
    vm_cons(vm);
    Value l = vm_pop(vm);
    return ret(vm, 3, l);
}

static int p_socket_shutdown(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "socket_shutdown");
    check_tag(vm, ARG(0), T_INT, "socket_shutdown");
    return ret(vm, 2, mk_int(sys_shutdown((int)val_imm(ARG(1)), (int)val_imm(ARG(0)))));
}

static int p_socket_name(VM *vm) {
    INT1("socket_name");
    SysAddr a;
    int ok = sys_sock_name((int)x, &a);
    return push_addr(vm, ok, &a, 1);
}
static int p_socket_peer(VM *vm) {
    INT1("socket_peer");
    SysAddr a;
    int ok = sys_sock_peer((int)x, &a);
    return push_addr(vm, ok, &a, 1);
}

static int p_socket_getopt(VM *vm) {
    check_tag(vm, ARG(2), T_INT, "socket_getopt");
    check_tag(vm, ARG(1), T_INT, "socket_getopt");
    check_tag(vm, ARG(0), T_INT, "socket_getopt");
    return ret(vm, 3, mk_int(sys_getsockopt((int)val_imm(ARG(2)), (int)val_imm(ARG(1)), (int)val_imm(ARG(0)))));
}

static int p_socket_setopt(VM *vm) {
    check_tag(vm, ARG(3), T_INT, "socket_setopt");
    check_tag(vm, ARG(2), T_INT, "socket_setopt");
    check_tag(vm, ARG(1), T_INT, "socket_setopt");
    check_tag(vm, ARG(0), T_INT, "socket_setopt");
    return ret(vm, 4, mk_int(sys_setsockopt((int)val_imm(ARG(3)), (int)val_imm(ARG(2)),
                                            (int)val_imm(ARG(1)), (int)val_imm(ARG(0)))));
}

static int p_socket_inet_addr(VM *vm) {
    if (nul_in(vm, 1, "socket_inet_addr")) return push_addr(vm, -1, NULL, 2);
    char *host = c_string(vm, ARG(1), "socket_inet_addr");
    check_tag(vm, ARG(0), T_INT, "socket_inet_addr");
    SysAddr a;
    int ok = sys_inet_addr(host, (int)val_imm(ARG(0)), &a);
    free(host);
    return push_addr(vm, ok, &a, 2);
}

static int p_socket_inet6_addr(VM *vm) {
    if (nul_in(vm, 1, "socket_inet6_addr")) return push_addr(vm, -1, NULL, 2);
    char *host = c_string(vm, ARG(1), "socket_inet6_addr");
    check_tag(vm, ARG(0), T_INT, "socket_inet6_addr");
    SysAddr a;
    int ok = sys_inet6_addr(host, (int)val_imm(ARG(0)), &a);
    free(host);
    return push_addr(vm, ok, &a, 2);
}

static int p_socket_unix_addr(VM *vm) {
    if (nul_in(vm, 0, "socket_unix_addr")) return push_addr(vm, -1, NULL, 1);
    char *path = c_string(vm, ARG(0), "socket_unix_addr");
    SysAddr a;
    int ok = sys_unix_addr(path, &a);
    free(path);
    return push_addr(vm, ok, &a, 1);
}

static int p_socket_addr_family(VM *vm) {
    Obj *a = check_obj(vm, ARG(0), K_STRING, "socket_addr_family");
    return ret(vm, 1, mk_int(sys_addr_family(obj_bytes(a), addr_length(a))));
}

/* the host and the port of an address, or nothing */
static int push_parts(VM *vm, char *host, int port) {
    if (!host) return push_int_list(vm, NULL, 0, 1);
    char buffer[32];
    snprintf(buffer, sizeof buffer, "%d", port);
    vm_push(vm, mk_nil());
    vm_push(vm, mk_ptr(vm_string_from(vm, buffer, (uint32_t)strlen(buffer))));
    vm_cons(vm);
    vm_push(vm, mk_ptr(vm_string_from(vm, host, (uint32_t)strlen(host))));
    vm_cons(vm);
    free(host);
    Value l = vm_pop(vm);
    return ret(vm, 1, l);
}

static int p_socket_inet_parts(VM *vm) {
    Obj *a = check_obj(vm, ARG(0), K_STRING, "socket_inet_parts");
    int port = 0;
    char *host = sys_inet_parts(obj_bytes(a), addr_length(a), &port);
    return push_parts(vm, host, port);
}

static int p_socket_inet6_parts(VM *vm) {
    Obj *a = check_obj(vm, ARG(0), K_STRING, "socket_inet6_parts");
    int port = 0;
    char *host = sys_inet6_parts(obj_bytes(a), addr_length(a), &port);
    return push_parts(vm, host, port);
}

static int p_socket_unix_path(VM *vm) {
    Obj *a = check_obj(vm, ARG(0), K_STRING, "socket_unix_path");
    return push_owned(vm, sys_unix_path(obj_bytes(a), addr_length(a)), 1);
}

/* an entry of a database, malloc'd by the system layer: pushed as its
   strings, then freed */
static int push_entry(VM *vm, char *packed, int arity) {
    int r = push_strings(vm, packed ? packed : "", arity);
    free(packed);
    return r;
}
/* A call of the system that may take long and that nothing tells the end of:
   of a fiber that may wait a helper thread makes it (IO_CALL), so that it
   reads and writes this alone, the strings too, which are malloc's. Where
   the fiber is interrupted the helper is left to it */
typedef struct {
    char *name, *service;    /* or the command, or a payload */
    char addr[NET_ADDR_MAX];
    int an, pn, family, kind, flags;
    int64_t us, ids[2];
    char out[5 + NET_ADDR_MAX];
    char *answer;
    int n;
} Asked;
static void asked_drop(int64_t result, void *data, int64_t room) {
    Asked *a = data;
    (void)result; (void)room;
    if (!a) return;          /* (a helper is still in it) */
    free(a->name);
    free(a->service);
    free(a->answer);
}
/* call(a), whose answer is where *a points to from then on: 0, or what the
   primitive prim returns at once, which is called again. answered(...)
   when it has read it */
static int asks(VM *vm, int prim, int64_t (*call)(void *, int64_t), Asked **a, IoOp **op) {
    if (!fiber_may_wait(vm)) { IN_C_LONG(vm, (void)call(*a, 0)); return 0; }
    *op = fiber_op(vm, IO_CALL, (int64_t)sizeof **a);
    memcpy((*op)->data, *a, sizeof **a);
    (*op)->call = call;
    (*op)->drop = asked_drop;
    (*op)->how = IO_MAY_LEAVE | (prim == PRIM_os_system ? IO_LONG : 0);   /* (a command may wait for another's) */
    int r = fiber_waits(vm, prim, *op);
    if (!r) *a = (Asked *)(void *)(*op)->data;   /* (else an interrupt may have freed it) */
    return r;
}
static void answered(Asked *a, IoOp *op) {
    asked_drop(0, a, 0);
    io_op_free(op);
}
/* a string of a call's, which nobody frees after it */
static char *taken(char **p) { char *r = *p; *p = NULL; return r; }

/* (Windows may ask the user first) */
static int64_t asks_shell_execute(void *a, int64_t room) {
    Asked *q = a;
    (void)room;
    q->n = sys_win_shell_execute(q->name, q->service, q->kind) == 0 ? 0 : sys_errno();
    return 0;
}
static int win_shell_execute(VM *vm) {
    IoOp *op = fiber_answer(vm);
    Asked here, *a = op ? (Asked *)(void *)op->data : &here;
    if (!op) {
        if (nul_in(vm, 2, "win_shell_execute") || nul_in(vm, 1, "win_shell_execute")) return ret(vm, 3, mk_int(-1));
        memset(a, 0, sizeof *a);
        check_tag(vm, ARG(0), T_INT, "win_shell_execute");
        a->kind = (int)val_imm(ARG(0));
        a->name = c_string(vm, ARG(2), "win_shell_execute");
        a->service = c_string(vm, ARG(1), "win_shell_execute");
        int r = asks(vm, PRIM_win_shell_execute, asks_shell_execute, &a, &op);
        if (r) return r;
    }
    int e = a->n;
    answered(a, op);
    if (e) sys_set_errno(e);
    return ret(vm, 3, mk_int(e ? -1 : 0));
}
static int64_t asks_host_byname(void *a, int64_t room) { (void)room; ((Asked *)a)->answer = sys_host_byname(((Asked *)a)->name); return 0; }
static int64_t asks_host_byaddr(void *a, int64_t room) { (void)room; ((Asked *)a)->answer = sys_host_byaddr(((Asked *)a)->name); return 0; }
static int netdb_host(VM *vm, int prim, int64_t (*call)(void *, int64_t), const char *name) {
    IoOp *op = fiber_answer(vm);
    Asked here, *a = op ? (Asked *)(void *)op->data : &here;
    if (!op) {
        if (nul_in(vm, 0, name)) return push_entry(vm, NULL, 1);
        memset(a, 0, sizeof *a);
        a->name = c_string(vm, ARG(0), name);
        int r = asks(vm, prim, call, &a, &op);
        if (r) return r;
    }
    char *packed = taken(&a->answer);
    answered(a, op);
    return push_entry(vm, packed, 1);
}
static int p_netdb_host_byname(VM *vm) { return netdb_host(vm, PRIM_netdb_host_byname, asks_host_byname, "netdb_host_byname"); }
static int p_netdb_host_byaddr(VM *vm) { return netdb_host(vm, PRIM_netdb_host_byaddr, asks_host_byaddr, "netdb_host_byaddr"); }
static int64_t asks_looked_up(void *a, int64_t room) {
    Asked *q = a;
    (void)room;
    switch (q->kind) {
    case LOOK_USER: q->answer = sys_getpw(q->name[0] ? q->name : NULL, q->us, q->ids); break;
    case LOOK_GROUP: q->answer = sys_getgr(q->name[0] ? q->name : NULL, q->us, q->ids); break;
    case LOOK_LOGIN: q->answer = sys_getlogin(); break;
    case LOOK_PROTOCOL: q->answer = sys_proto_byname(q->name); break;
    case LOOK_PROTOCOL_NUMBER: q->answer = sys_proto_bynumber((int)q->us); break;
    case LOOK_SERVICE: q->answer = sys_serv_byname(q->name, q->service); break;
    default: q->answer = sys_serv_byport((int)q->us, q->service);
    }
    q->n = sys_errno();
    return 0;
}
static int looked_up(VM *vm, int prim, const char *called, int what, int name, int service, int64_t number,
                     int64_t ids[2], char **packed) {
    IoOp *op = fiber_answer(vm);
    Asked here, *a = op ? (Asked *)(void *)op->data : &here;
    if (!op) {
        if ((name >= 0 && nul_in(vm, name, called)) || (service >= 0 && nul_in(vm, service, called))) { *packed = NULL; return 0; }
        memset(a, 0, sizeof *a);
        a->kind = what;
        a->us = number;
        if (name >= 0) a->name = c_string(vm, ARG(name), called);
        if (service >= 0) a->service = c_string(vm, ARG(service), called);
        int r = asks(vm, prim, asks_looked_up, &a, &op);
        if (r) return r;
    }
    *packed = taken(&a->answer);
    if (ids) memcpy(ids, a->ids, sizeof a->ids);
    int e = a->n;
    answered(a, op);
    sys_set_errno(e);
    return 0;
}
static int looked_up_entry(VM *vm, int prim, const char *called, int what, int name, int service, int64_t number, int arity) {
    char *packed;
    int w = looked_up(vm, prim, called, what, name, service, number, NULL, &packed);
    return w ? w : push_entry(vm, packed, arity);
}
static int p_netdb_proto_byname(VM *vm) {
    return looked_up_entry(vm, PRIM_netdb_proto_byname, "netdb_proto_byname", LOOK_PROTOCOL, 0, -1, 0, 1);
}

static int p_netdb_hostname(VM *vm) { return push_owned(vm, sys_hostname(), 1); }

static int p_netdb_proto_bynumber(VM *vm) {
    INT1("netdb_proto_bynumber");
    return looked_up_entry(vm, PRIM_netdb_proto_bynumber, "netdb_proto_bynumber", LOOK_PROTOCOL_NUMBER, -1, -1, x, 1);
}

static int p_netdb_serv_byname(VM *vm) {
    return looked_up_entry(vm, PRIM_netdb_serv_byname, "netdb_serv_byname", LOOK_SERVICE, 1, 0, 0, 2);
}

static int p_netdb_serv_byport(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "netdb_serv_byport");
    return looked_up_entry(vm, PRIM_netdb_serv_byport, "netdb_serv_byport", LOOK_PORT, -1, 0, val_imm(ARG(1)), 2);
}

static int64_t asks_system(void *a, int64_t room) {
    Asked *q = a;
    (void)room;
    q->n = sys_system(q->name);
    q->kind = sys_errno();
    return 0;
}
static int p_os_system(VM *vm) {
    IoOp *op = fiber_answer(vm);
    Asked here, *a = op ? (Asked *)(void *)op->data : &here;
    if (!op) {
        if (nul_in(vm, 0, "os_system")) return ret(vm, 1, mk_int(-1));
        int r = files_first(vm, PRIM_os_system, FILES_STANDARD);
        if (r) return r;
        memset(a, 0, sizeof *a);
        a->name = c_string(vm, ARG(0), "os_system");
        r = asks(vm, PRIM_os_system, asks_system, &a, &op);
        if (r) return r;
    }
    if (op && op->result < 0) { a->n = -1; a->kind = (int)-op->result; }   /* (it was not made) */
    int status = a->n;
    sys_set_errno(a->kind);
    answered(a, op);
    return ret(vm, 1, mk_int(status));
}

static int p_os_getenv(VM *vm) {
    if (nul_in(vm, 0, "os_getenv")) { sys_set_errno(0); return push_owned_option(vm, NULL, 1); }   /* (no variable of that name) */
    char *name = c_string(vm, ARG(0), "os_getenv");
    char *value = sys_getenv(name);
    free(name);
    return push_owned_option(vm, value, 1);
}

static int p_string_implode(VM *vm) {
    int64_t n = list_length(ARG(0));
    if (n < 0) vm_fatal(vm, "string_implode: malformed list");
    Obj *r = n > MAX_STRING ? NULL : vm_try_alloc(vm, K_STRING, 0, (uint64_t)n);
    if (!r) return raise_with(vm, 1, EXN_SIZE);
    Value l = ARG(0);
    for (int64_t i = 0; i < n; i++) {
        Value c = list_head(l);
        if (!val_is(c, T_CHAR)) vm_fatal(vm, "string_implode: non-char element");
        obj_bytes(r)[i] = (char)val_imm(c);
        l = list_tail(l);
    }
    return ret(vm, 1, mk_ptr(r));
}
static int p_string_explode(VM *vm) {
    Obj *s = check_obj(vm, ARG(0), K_STRING, "string_explode");
    uint64_t n = obj_length(s);
    vm_push(vm, mk_nil());
    for (uint64_t i = n; i > 0; i--) {
        s = val_ptr(vm->stack[vm->sp - 2]);
        vm_push(vm, mk_char((unsigned char)obj_bytes(s)[i - 1]));
        vm_cons(vm);
    }
    Value l = vm_pop(vm);
    return ret(vm, 1, l);
}
static int p_string_concat_list(VM *vm) {
    Value l = ARG(0);
    uint64_t total = 0;
    int64_t n = list_length(l);
    if (n < 0) vm_fatal(vm, "string_concat_list: malformed list");
    for (Value x = l; val_is(x, T_PTR); x = list_tail(x)) {
        Value s = list_head(x);
        if (!val_is(s, T_PTR) || obj_kind(val_ptr(s)) != K_STRING) vm_fatal(vm, "string_concat_list: non-string element");
        total += obj_len(val_ptr(s));
    }
    /* by the headers' lengths, as p_string_concat: where one is of the
       escape the sum is LEN_ESCAPE or more, and the lengths are read again */
    int escaped = total >= LEN_ESCAPE;
    if (escaped) {
        total = 0;
        for (Value x = l; val_is(x, T_PTR); x = list_tail(x)) {
            uint64_t m = obj_length(val_ptr(list_head(x)));
            if (m > MAX_STRING - total) return raise_with(vm, 1, EXN_SIZE);   /* (before the sum wraps: one string may be many times in the list) */
            total += m;
        }
    }
    Obj *r = vm_try_alloc(vm, K_STRING, 0, total);
    if (!r) return raise_with(vm, 1, EXN_SIZE);
    uint64_t o = 0;
    if (escaped)
        for (Value x = ARG(0); val_is(x, T_PTR); x = list_tail(x)) {
            Obj *s = val_ptr(list_head(x));
            memcpy(obj_bytes(r) + o, obj_bytes(s), obj_length(s));
            o += obj_length(s);
        }
    else
        for (Value x = ARG(0); val_is(x, T_PTR); x = list_tail(x)) {
            Obj *s = val_ptr(list_head(x));
            memcpy(obj_bytes(r) + o, obj_bytes(s), obj_len(s));
            o += obj_len(s);
        }
    return ret(vm, 1, mk_ptr(r));
}

/* ================================================================ ref / array / vector */
static int p_ref_new(VM *vm) {
    Obj *r = vm_alloc_fields(vm, K_REF, 0, 1);
    obj_fill_field(r, 0, ARG(0));
    return ret(vm, 1, mk_ptr(r));
}
static int p_ref_get(VM *vm) { Obj *r = check_obj(vm, ARG(0), K_REF, "ref_get"); return ret(vm, 1, obj_field(r, 0)); }
static int p_ref_set(VM *vm) { Obj *r = check_obj(vm, ARG(1), K_REF, "ref_set"); CENSUS_STORE(r, 0, ARG(0), 1, 15); obj_set_field(vm, r, 0, ARG(0)); return ret(vm, 2, mk_unit()); }

static int p_array_new(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "array_new");
    int64_t n = val_imm(ARG(1));
    Obj *a = n < 0 || n > LONGEST_WORDS ? NULL : vm_try_array(vm, (uint64_t)n, vm->sp - 1);   /* ARG(0), the value */
    if (!a) return raise_with(vm, 2, EXN_SIZE);
    return ret(vm, 2, mk_ptr(a));
}
static int p_array_length(VM *vm) { Obj *a = check_obj(vm, ARG(0), K_ARRAY, "array_length"); return ret(vm, 1, mk_int(obj_length(a))); }
static int p_array_sub(VM *vm) {
    Obj *a = check_obj(vm, ARG(1), K_ARRAY, "array_sub");
    check_tag(vm, ARG(0), T_INT, "array_sub");
    int64_t i = val_imm(ARG(0));
    if (i < 0 || past_last((uint64_t)i, a)) return raise_with(vm, 2, EXN_SUBSCRIPT);
    return ret(vm, 2, obj_field(a, i));
}
static int p_array_update(VM *vm) {
    Obj *a = check_obj(vm, ARG(2), K_ARRAY, "array_update");
    check_tag(vm, ARG(1), T_INT, "array_update");
    int64_t i = val_imm(ARG(1));
    if (i < 0 || past_last((uint64_t)i, a)) return raise_with(vm, 3, EXN_SUBSCRIPT);
    CENSUS_STORE(a, i, ARG(0), 2, 15);
    obj_set_field(vm, a, i, ARG(0));
    return ret(vm, 3, mk_unit());
}
static int from_list(VM *vm, int kind, const char *name) {
    int64_t n = list_length(ARG(0));
    if (n < 0) vm_fatal(vm, "%s: malformed list", name);
    Obj *a = n > LONGEST_WORDS ? NULL : vm_try_alloc(vm, (uint8_t)kind, 0, (uint64_t)n);
    if (!a) return raise_with(vm, 1, EXN_SIZE);
    Value l = ARG(0);
    for (int64_t i = 0; i < n; i++) { obj_fill_field(a, i, list_head(l)); l = list_tail(l); }
    return ret(vm, 1, mk_ptr(a));
}
static int p_array_from_list(VM *vm) { return from_list(vm, K_ARRAY, "array_from_list"); }
static int p_vector_from_list(VM *vm) { return from_list(vm, K_TUPLE, "vector_from_list"); }
/* a vector of an array's elements, copied (performance M8: the Basis's
   vectors made without a list) */
/* (Size where the heap cannot hold the copy: a resource's alone, so the
   primitive stays removable, D6; a call nothing uses is dropped with its
   demand) */
static int p_array_to_vector(VM *vm) {
    uint64_t n = obj_length(check_obj(vm, ARG(0), K_ARRAY, "array_to_vector"));
    Obj *v = vm_try_alloc(vm, K_TUPLE, 0, n);
    if (!v) return raise_with(vm, 1, EXN_SIZE);
    Obj *a = val_ptr(ARG(0));   /* may have moved */
    /* each element read once and whole, while another fiber may store there
       (docs/ir.md, What fibers share): not a loop the C compiler may make a
       copy of bytes of */
    for (uint64_t i = 0; i < n; i++) obj_fill_field(v, i, obj_field(a, i));
    return ret(vm, 1, mk_ptr(v));
}
/* The array Vector.tabulate has filled, which nothing else holds, made its
   vector in place (obj_freeze): no copy, and no second allocation */
static int p_array_freeze(VM *vm) {
    Obj *a = check_obj(vm, ARG(0), K_ARRAY, "array_freeze");
    obj_freeze(a);
    return ret(vm, 1, mk_ptr(a));
}
static int p_vector_length(VM *vm) { Obj *a = check_obj(vm, ARG(0), K_TUPLE, "vector_length"); return ret(vm, 1, mk_int(obj_length(a))); }
static int p_vector_sub(VM *vm) {
    Obj *a = check_obj(vm, ARG(1), K_TUPLE, "vector_sub");
    check_tag(vm, ARG(0), T_INT, "vector_sub");
    int64_t i = val_imm(ARG(0));
    if (i < 0 || past_last((uint64_t)i, a)) return raise_with(vm, 2, EXN_SUBSCRIPT);
    return ret(vm, 2, obj_field(a, i));
}

/* ---- cells that fibers share (the structure Atomic; the
   concurrent-runtime roadmap, D46 to D49): a ref's field and an array's
   elements, each operation one step in the order of all of them
   (runtime/value.h, A field that fibers share). A ticket is the word a cell
   held, so atomic_ticket is atomic_get by another type, and a swap compares
   words: Runtime.same and `=` are other questions. */
static Obj *atomic_cell(VM *vm, Value v, const char *name) { return check_obj(vm, v, K_REF, name); }
/* the element that index names of the array: 0 where there is none */
static int atomic_element(VM *vm, Value array, Value index, const char *name, Obj **a, uint64_t *i) {
    *a = check_obj(vm, array, K_ARRAY, name);
    check_tag(vm, index, T_INT, name);
    int64_t at = val_imm(index);
    *i = (uint64_t)at;
    return at >= 0 && !past_last((uint64_t)at, *a);
}
static int p_atomic_get(VM *vm) { return ret(vm, 1, obj_field_atomic(atomic_cell(vm, ARG(0), "atomic_get"), 0)); }
static int p_atomic_set(VM *vm) {
    Obj *r = atomic_cell(vm, ARG(1), "atomic_set");
    CENSUS_STORE(r, 0, ARG(0), 1, 15);
    obj_exchange_field(vm, r, 0, ARG(0));
    return ret(vm, 2, mk_unit());
}
static int p_atomic_exchange(VM *vm) {
    Obj *r = atomic_cell(vm, ARG(1), "atomic_exchange");
    CENSUS_STORE(r, 0, ARG(0), 1, 15);
    return ret(vm, 2, obj_exchange_field(vm, r, 0, ARG(0)));
}
static int p_atomic_ticket(VM *vm) { return ret(vm, 1, obj_field_atomic(atomic_cell(vm, ARG(0), "atomic_ticket"), 0)); }
static int p_ticket_value(VM *vm) { return ret(vm, 1, ARG(0)); }
static int p_atomic_swap(VM *vm) {
    Obj *r = atomic_cell(vm, ARG(2), "atomic_swap");
    int swapped = obj_swap_field(vm, r, 0, ARG(1), ARG(0));
    if (swapped) CENSUS_STORE(r, 0, ARG(0), 1, 15);
    return ret(vm, 3, mk_bool(swapped));
}
static int p_atomic_add(VM *vm) {
    int64_t n = val_imm(ARG(0));
    check_tag(vm, ARG(0), T_INT, "atomic_add");
    for (;;) {
        Value old = obj_field_atomic(atomic_cell(vm, ARG(1), "atomic_add"), 0);
        check_tag(vm, old, T_INT, "atomic_add");
        int64_t was = val_imm(old), sum;
        if (add_ov(was, n, &sum)) return raise_with(vm, 2, EXN_OVERFLOW);
        /* an int past 63 bits is a box (RUNE_INT64), whose making may move
           the cell and what it held: both are read again */
        Value v = mk_int(sum);
        Obj *r = val_ptr(ARG(1));
        old = obj_field_atomic(r, 0);
        if (val_imm(old) == was && obj_swap_field(vm, r, 0, old, v)) return ret(vm, 2, old);
    }
}
static int p_atomic_array_get(VM *vm) {
    Obj *a; uint64_t i;
    if (!atomic_element(vm, ARG(1), ARG(0), "atomic_array_get", &a, &i)) return raise_with(vm, 2, EXN_SUBSCRIPT);
    return ret(vm, 2, obj_field_atomic(a, i));
}
static int p_atomic_array_set(VM *vm) {
    Obj *a; uint64_t i;
    if (!atomic_element(vm, ARG(2), ARG(1), "atomic_array_set", &a, &i)) return raise_with(vm, 3, EXN_SUBSCRIPT);
    CENSUS_STORE(a, i, ARG(0), 2, 15);
    obj_exchange_field(vm, a, i, ARG(0));
    return ret(vm, 3, mk_unit());
}
static int p_atomic_array_exchange(VM *vm) {
    Obj *a; uint64_t i;
    if (!atomic_element(vm, ARG(2), ARG(1), "atomic_array_exchange", &a, &i)) return raise_with(vm, 3, EXN_SUBSCRIPT);
    CENSUS_STORE(a, i, ARG(0), 2, 15);
    return ret(vm, 3, obj_exchange_field(vm, a, i, ARG(0)));
}
static int p_atomic_array_ticket(VM *vm) {
    Obj *a; uint64_t i;
    if (!atomic_element(vm, ARG(1), ARG(0), "atomic_array_ticket", &a, &i)) return raise_with(vm, 2, EXN_SUBSCRIPT);
    return ret(vm, 2, obj_field_atomic(a, i));
}
static int p_atomic_array_swap(VM *vm) {
    Obj *a; uint64_t i;
    if (!atomic_element(vm, ARG(3), ARG(2), "atomic_array_swap", &a, &i)) return raise_with(vm, 4, EXN_SUBSCRIPT);
    int swapped = obj_swap_field(vm, a, i, ARG(1), ARG(0));
    if (swapped) CENSUS_STORE(a, i, ARG(0), 2, 15);
    return ret(vm, 4, mk_bool(swapped));
}

/* Vectors made by copying the fields of others, in C, where the library
   would go through lists (Vector.concat, VectorSlice.vector, WideString.^).
   The new vector is filled as a fresh object is, after its allocation, which
   may move the sources: they are read again from the stack. */
#define MAX_VECTOR LONGEST_WORDS
static int p_vector_concat(VM *vm) {
    Obj *a = check_obj(vm, ARG(1), K_TUPLE, "vector_concat");
    Obj *b = check_obj(vm, ARG(0), K_TUPLE, "vector_concat");
    uint64_t n = (uint64_t)obj_length(a) + obj_length(b);
    Obj *r = n > MAX_VECTOR ? NULL : vm_try_alloc(vm, K_TUPLE, 0, n);
    if (!r) return raise_with(vm, 2, EXN_SIZE);
    a = val_ptr(ARG(1)); b = val_ptr(ARG(0));   /* may have moved */
    uint64_t na = obj_length(a), nb = obj_length(b);
    for (uint64_t i = 0; i < na; i++) obj_fill_field(r, i, obj_field(a, i));
    for (uint64_t i = 0; i < nb; i++) obj_fill_field(r, na + i, obj_field(b, i));
    return ret(vm, 2, mk_ptr(r));
}
static int p_vector_concat_list(VM *vm) {
    uint64_t total = 0;
    if (list_length(ARG(0)) < 0) vm_fatal(vm, "vector_concat_list: malformed list");
    for (Value x = ARG(0); val_is(x, T_PTR); x = list_tail(x)) {
        Value v = list_head(x);
        if (!val_is(v, T_PTR) || obj_kind(val_ptr(v)) != K_TUPLE) vm_fatal(vm, "vector_concat_list: non-vector element");
        total += obj_length(val_ptr(v));
        if (total > MAX_VECTOR) return raise_with(vm, 1, EXN_SIZE);
    }
    Obj *r = vm_try_alloc(vm, K_TUPLE, 0, total);
    if (!r) return raise_with(vm, 1, EXN_SIZE);
    uint64_t o = 0;
    for (Value x = ARG(0); val_is(x, T_PTR); x = list_tail(x)) {   /* the list may have moved */
        Obj *v = val_ptr(list_head(x));
        uint64_t n = obj_length(v);
        for (uint64_t i = 0; i < n; i++) obj_fill_field(r, o + i, obj_field(v, i));
        o += n;
    }
    return ret(vm, 1, mk_ptr(r));
}
static int p_vector_extract(VM *vm) {
    Obj *v = check_obj(vm, ARG(2), K_TUPLE, "vector_extract");
    check_tag(vm, ARG(1), T_INT, "vector_extract");
    check_tag(vm, ARG(0), T_INT, "vector_extract");
    int64_t i = val_imm(ARG(1)), n = val_imm(ARG(0));
    if (i < 0 || n < 0 || past_end((uint64_t)i + (uint64_t)n, v)) return raise_with(vm, 3, EXN_SUBSCRIPT);
    Obj *r = vm_try_alloc(vm, K_TUPLE, 0, (uint64_t)n);
    if (!r) return raise_with(vm, 3, EXN_SIZE);
    v = val_ptr(ARG(2));   /* may have moved */
    for (int64_t k = 0; k < n; k++) obj_fill_field(r, (uint64_t)k, obj_field(v, (uint64_t)(i + k)));
    return ret(vm, 3, mk_ptr(r));
}

/* One sequence of UTF-8 at p, of which avail bytes are there: its length,
   with its code point in *cp; 0 when it is not UTF-8 (the well-formed
   sequences are those of the Unicode Standard's Table 3-7, so an overlong
   form, a surrogate and a value past 0x10FFFF are not); -1 when the avail
   bytes are the beginning of one that the end cuts short. */
static int utf8_sequence(const unsigned char *p, size_t avail, uint32_t *cp) {
    unsigned b = p[0];
    int len;
    unsigned lo = 0x80, hi = 0xBF;
    if (b < 0x80) { *cp = b; return 1; }
    if (b < 0xC2) return 0;
    if (b < 0xE0) len = 2;
    else if (b < 0xF0) { len = 3; if (b == 0xE0) lo = 0xA0; else if (b == 0xED) hi = 0x9F; }
    else if (b < 0xF5) { len = 4; if (b == 0xF0) lo = 0x90; else if (b == 0xF4) hi = 0x8F; }
    else return 0;
    uint32_t c = b & (0x7Fu >> len);
    for (int k = 1; k < len; k++) {
        if ((size_t)k >= avail) return -1;
        unsigned x = p[k];
        if (x < (k == 1 ? lo : 0x80) || x > (k == 1 ? hi : 0xBF)) return 0;
        c = (c << 6) | (x & 0x3F);
    }
    *cp = c;
    return len;
}
static int p_utf8_decode(VM *vm) {
    Obj *s = check_obj(vm, ARG(2), K_STRING, "utf8_decode");
    check_tag(vm, ARG(1), T_INT, "utf8_decode");
    check_tag(vm, ARG(0), T_INT, "utf8_decode");
    int64_t i = val_imm(ARG(1)), n = val_imm(ARG(0));
    size_t len = obj_length(s);
    if (i < 0 || (uint64_t)i > len || n < 0) return raise_with(vm, 3, EXN_SUBSCRIPT);
    /* how many there are and where they stop, then the vector */
    const unsigned char *b = (const unsigned char *)obj_bytes(s);
    size_t j = (size_t)i;
    int64_t count = 0;
    int status = 0;
    uint32_t cp;
    while (count < n && j < len) {
        int k = utf8_sequence(b + j, len - j, &cp);
        if (k <= 0) { status = k == 0 ? 1 : 2; break; }
        j += (size_t)k;
        count++;
    }
    /* more characters than a vector may have: Size, as Vector.maxLen says */
    Obj *v = count > MAX_VECTOR ? NULL : vm_try_alloc(vm, K_TUPLE, 0, (uint64_t)count);
    if (!v) return raise_with(vm, 3, EXN_SIZE);
    b = (const unsigned char *)obj_bytes(val_ptr(ARG(2)));   /* may have moved */
    size_t at = (size_t)i;
    for (int64_t c = 0; c < count; c++) {
        at += (size_t)utf8_sequence(b + at, len - at, &cp);
        obj_fill_field(v, (uint64_t)c, mk_int((int64_t)cp));
    }
    vm_push(vm, mk_ptr(v));
    Obj *t = vm_alloc_fields(vm, K_TUPLE, 0, 3);
    obj_fill_field(t, 0, vm_pop(vm));
    obj_fill_field(t, 1, mk_int((int64_t)j));
    obj_fill_field(t, 2, mk_int(status));
    return ret(vm, 3, mk_ptr(t));
}

/* ================================================================ I/O and system */
/* print and print_err write to the VM's files 1 and 2, as a stream of TextIO
   does: what owns the file owns all the program writes there
   (docs/plans/repl.md, D18 and M10; runtime/files.c) */
static inline int print_to(VM *vm, int i, const char *prim) {
    OpenFile *f = file_standard(vm, i);
    Obj *s = check_obj(vm, ARG(0), K_STRING, prim);
    if (file_put(vm, f, obj_bytes(s), obj_length(s), s) > 0) file_room_soon(vm, f);
    return ret(vm, 1, mk_unit());
}
static int p_print(VM *vm) { return print_to(vm, 1, "print"); }
static int p_print_err(VM *vm) { return print_to(vm, 2, "print_err"); }
static int p_flush_out(VM *vm) { (void)file_flush(vm, file_standard(vm, 1)); return ret(vm, 1, mk_unit()); }

/* f put back by the n bytes a read took, where it seeks, before the read
   raises Size: what came is more than the heap holds, or than a string
   may. Where f does not seek (a pipe, a terminal), the bytes are lost. */
static int read_undone(VM *vm, OpenFile *f, size_t n, int arity) {
    file_unread(f, n);
    return raise_with(vm, arity, EXN_SIZE);
}

/* The file read ahead until there is a line, or, where `line` is 0, all of
   it: *n bytes of what was read ahead. 0; or what the primitive prim returns
   at once, whose fiber waits for more of the file and which is called again.
   What came until then stays with the file, for whoever reads it next: two
   fibers that read lines of one file have whole lines. */
static int read_until(VM *vm, OpenFile *f, int prim, int line, size_t *n) {
    int ends = file_ended(vm);
    *n = 0;
    if (!f) return 0;
    uint32_t turn = f->turn;
    for (size_t seen = 0;;) {
        if (f->turn != turn) { turn = f->turn; seen = 0; }   /* (others took of what was seen) */
        *n = f->nin - f->in_at;
        const char *end = line && *n > seen ? memchr(f->in + f->in_at + seen, '\n', *n - seen) : NULL;
        if (end) *n = (size_t)(end - (f->in + f->in_at)) + 1;
        if (end || ends) return 0;
        seen = *n;
        int64_t k = file_more(vm, f, fiber_may_wait(vm));
        if (k == FILE_AGAIN) continue;
        if (k == FILE_WAITS) {
            int r = file_reads(vm, f, prim, 4096);
            if (r > 0) return r;
            ends = r < 0;
        } else ends = k <= 0;
    }
}
/* the n bytes of it, and `more` after them where that is not NULL, as a
   string; NULL, and they are given back (read_undone), where a string may
   not have so many or the heap does not hold them */
static Obj *read_ahead(VM *vm, OpenFile *f, size_t n, const char *more) {
    size_t all = n + (more ? 1 : 0);
    Obj *s = all > (size_t)MAX_STRING ? NULL : vm_try_alloc(vm, K_STRING, 0, all);
    if (s) {
        if (n) memcpy(obj_bytes(s), f->in + f->in_at, n);
        if (more) obj_bytes(s)[n] = *more;
    }
    file_took(f, n);
    if (!s) file_unread(f, n);
    return s;
}
/* Read one line (including its newline) from f; a final line without a
   newline gets one (Basis). Pops `arity` arguments, pushes string option.
   A line longer than a string may be, or than the heap holds, is Size. */
static int read_line(VM *vm, OpenFile *f, int prim, int arity) {
    size_t n;
    int r = read_until(vm, f, prim, 1, &n);
    if (r) return r;
    if (n == 0) return ret(vm, arity, mk_con0(0));
    Obj *s = read_ahead(vm, f, n, f->in[f->in_at + n - 1] == '\n' ? NULL : "\n");
    if (!s) return raise_with(vm, arity, EXN_SIZE);
    Value v = mk_some(vm, mk_ptr(s));
    return ret(vm, arity, v);
}
/* Read the rest of f into a string. More than a string may hold, or than
   the heap can make, is Size: before anything is read where f is a file
   whose length can be told, else once the bytes are read (read_undone). */
static int read_all(VM *vm, OpenFile *f, int prim, int arity) {
    int64_t left = f && !fiber_came(vm) ? file_left(vm, f) : -1;
    if (left > MAX_STRING || (left > 0 && !vm_try_room(vm, K_STRING, (uint64_t)left))) return raise_with(vm, arity, EXN_SIZE);
    size_t n;
    int r = read_until(vm, f, prim, 0, &n);
    if (r) return r;
    Obj *s = f ? read_ahead(vm, f, n, NULL) : vm_string_from(vm, "", 0);
    if (!s) return raise_with(vm, arity, EXN_SIZE);
    return ret(vm, arity, mk_ptr(s));
}
/* the VM's standard input, which is the process's but in one of several VMs (runtime/copies.c) */
static int p_input_line(VM *vm) { return read_line(vm, file_standard(vm, 0), PRIM_input_line, 1); }
static int p_input_all(VM *vm) { return read_all(vm, file_standard(vm, 0), PRIM_input_all, 1); }

/* --- files: handles are vm_file's; an invalid or closed one yields NULL --- */
static OpenFile *file_of(VM *vm, Value h, const char *prim) {
    check_tag(vm, h, T_INT, prim);
    OpenFile *f = vm_file(vm, (uint64_t)val_imm(h));   /* (of a negative one, none) */
    if (f && f->busy) file_rests(vm, f);               /* (after which an argument that is no number may lie elsewhere) */
    return f && f->fd >= 0 ? f : NULL;
}
static int p_file_open(VM *vm) {
    IoOp *op = fiber_answer(vm);
    check_tag(vm, ARG(0), T_INT, "file_open");
    int64_t mode = val_imm(ARG(0));
    if (mode < 0 || mode > 3) vm_fatal(vm, "primitive file_open: bad mode");
    char *path = c_string(vm, ARG(1), "file_open");
    int fd = -1;
    if (op || !nul_in(vm, 1, "file_open")) {
        int may = fiber_may_wait(vm);
        if (!op) IN_C_LONG(vm, fd = may ? sys_open_file_now(path, (int)mode) : sys_open_file(path, (int)mode));
        if (fd == -2) {
            int r = open_waits(vm, PRIM_file_open, path, sys_open_flags((int)mode), 0666, &op);
            if (r) { free(path); return r; }
        }
        if (op && (fd = (int)helped(vm, op)) >= 0 && mode == SYS_OPEN_APPEND) (void)sys_lseek_fd(fd, 0, SEEK_END);
    }
    if (fd < 0) { vm->fiber->io_errno = sys_errno(); free(path); return ret(vm, 2, mk_con0(0)); }
    /* the path is kept so that Runtime.save can name the file again: a saved
       image is read by a process that inherited no descriptor from this one */
    size_t h;
    OpenFile *f = vm_file_new(vm, &h);
    if (!f) vm_limit(vm, "out of memory");
    f->mode = (uint8_t)mode;
    f->path = path;
    f->fd = fd;
    Value r = mk_some(vm, mk_int((int64_t)h));   /* may collect; the path string is no longer needed */
    return ret(vm, 2, r);
}
/* what a call on a file did, 0 or -1 with errno, as a bool, io_errno saying
   why it is false: 0 where it is 1, what is written being under way, for
   which the fiber is to wait by file_wait. So the primitives that write push
   no RESULT, which most of the writes need not have */
static int done(VM *vm, int arity, int r) {
    if (r) vm->fiber->io_errno = r < 0 ? errno : 0;
    return ret(vm, arity, mk_bool(r == 0));
}
/* false where the close fails, or the write of what waited before it (a
   full device), io_errno saying why; the handle is closed either way, but
   where io_errno is 0: then it is to be closed again after file_wait */
static int p_file_close(VM *vm) {
    OpenFile *f = file_of(vm, ARG(0), "file_close");
    if (!f || val_imm(ARG(0)) < 3) return done(vm, 1, 0);
    return done(vm, 1, file_send(vm, f) > 0 ? 1 : file_close(vm, f));
}
/* true once what was written to the file has gone, false where that failed */
static int p_file_wait(VM *vm) {
    OpenFile *f = file_of(vm, ARG(0), "file_wait");
    if (fiber_came(vm)) return ret(vm, 1, mk_bool(vm->fiber->io_errno == 0));
    int r = f ? file_waits(vm, f, PRIM_file_wait) : 0;
    return r > 0 ? r : done(vm, 1, r);
}
static int p_file_write(VM *vm) {
    OpenFile *f = file_of(vm, ARG(1), "file_write");
    Obj *s = check_obj(vm, ARG(0), K_STRING, "file_write");
    if (!f) { vm->fiber->io_errno = EBADF; return ret(vm, 2, mk_bool(0)); }
    if (f->nin) file_read_back(f);
    return done(vm, 2, file_put(vm, f, obj_bytes(s), obj_length(s), s));
}
/* file_write of one character, which TextIO.output1 writes with no string
   made */
static int p_file_write_char(VM *vm) {
    OpenFile *f = file_of(vm, ARG(1), "file_write_char");
    check_tag(vm, ARG(0), T_CHAR, "file_write_char");
    if (!f) { vm->fiber->io_errno = EBADF; return ret(vm, 2, mk_bool(0)); }
    if (f->nin) file_read_back(f);
    char c = (char)(val_imm(ARG(0)) & 255);
    return done(vm, 2, file_put(vm, f, &c, 1, NULL));
}
/* false where the write fails (a full device), io_errno saying why; true
   for a handle that is closed or none, which holds nothing */
static int p_file_flush(VM *vm) {
    OpenFile *f = file_of(vm, ARG(0), "file_flush");
    return done(vm, 1, f ? file_send(vm, f) : 0);
}
/* file_buffer (h, buffer, waiting, room): the stream on file h buffers in an
   array of bytes of its own, of which the first !waiting wait to be written;
   the VM writes them where file_flush, file_close or the end of a run asks,
   and sets the ref to what is left, 0. It sets room to ~1 where the program
   spawns its first fiber */
static int p_file_buffer(VM *vm) {
    OpenFile *f = file_of(vm, ARG(3), "file_buffer");
    Obj *b = check_obj(vm, ARG(2), K_BYTES, "file_buffer"), *n = check_obj(vm, ARG(1), K_REF, "file_buffer");
    Obj *room = check_obj(vm, ARG(0), K_REF, "file_buffer");
    if (f) file_buffer(vm, f, mk_ptr(b), mk_ptr(n), mk_ptr(room));
    return ret(vm, 4, mk_unit());
}
static int p_file_read_line(VM *vm) {
    return read_line(vm, file_of(vm, ARG(0), "file_read_line"), PRIM_file_read_line, 1);
}
static int p_file_read_all(VM *vm) {
    return read_all(vm, file_of(vm, ARG(0), "file_read_all"), PRIM_file_read_all, 1);
}
/* how many bytes file_read_vec has of a read that answered k; where they are
   none, io_errno says whether the read failed (errno's) or the file is at its
   end (0) */
static size_t have_read(VM *vm, int64_t k) {
    if (k > 0) return (size_t)k;
    vm->fiber->io_errno = k < 0 ? errno : 0;
    return 0;
}
/* a wait for a file (file_reads) that brought nothing, as a read's answer: 0
   at the end, -1 with errno where it failed */
static int64_t read_brought(int over) {
    if (over == FILE_ENDS) return 0;
    errno = FILE_ENDS - over;
    return -1;
}
/* file_read_vec by a fiber (fiber_may_wait), with a buffer of `room` bytes:
   -1 where it need not wait, and is to be done in place */
static int fiber_file_read(VM *vm, OpenFile *f, char *block, size_t room, int64_t n) {
    int over = file_ended(vm);
    int64_t k = over ? read_brought(over) : FILE_WAITS;
    if (!f || n == 0) return -1;
    char *buf = block;
    if (k && (uint64_t)n > room) {
        int64_t left = file_left(vm, f);
        if (left >= 0 && !fiber_fetches(vm)) return -1;
        if (left > 0 && left < n) n = left;   /* (as in place, below) */
        if (left > 0 && !vm_try_room(vm, K_STRING, (uint64_t)n)) return raise_with(vm, 2, EXN_SIZE);
        buf = read_buffer(&n);
        if (!buf) return raise_with(vm, 2, EXN_SIZE);
    }
    while (k == FILE_WAITS && (k = file_read_now(vm, f, buf, n)) == FILE_WAITS) {
        int r = file_reads(vm, f, PRIM_file_read_vec, n);
        if (r > 0) { if (buf != block) free(buf); return r; }
        if (r < 0) k = read_brought(r);
    }
    size_t got = have_read(vm, k);
    Obj *s = buf == block ? vm_try_alloc(vm, K_STRING, 0, got) : read_string(vm, buf, got);
    if (!s) return read_undone(vm, f, got, 2);
    if (buf == block && got) memcpy(obj_bytes(s), block, got);
    return ret(vm, 2, mk_ptr(s));
}
/* Read at most n bytes, waiting for one (PrimIO's readVec), the empty
   string at the end of the file, and where the read fails, which io_errno
   tells apart (0, errno's): one read of the descriptor, which gives a file's
   bytes, or what a pipe or a terminal has, a line typed. */
static int p_file_read_vec(VM *vm) {
    OpenFile *f = file_of(vm, ARG(1), "file_read_vec");
    check_tag(vm, ARG(0), T_INT, "file_read_vec");
    int64_t n = val_imm(ARG(0));
    if (n < 0 || n > MAX_STRING) return raise_with(vm, 2, EXN_SIZE);
    char block[4096];   /* a stream's chunk, read with no buffer made */
    if (fiber_may_wait(vm)) {
        int r = fiber_file_read(vm, f, block, sizeof block, n);
        if (r >= 0) return r;
    }
    if (!f || n == 0) {
        vm->fiber->io_errno = 0;
        return ret(vm, 2, mk_ptr(vm_string_from(vm, "", 0)));
    }
    int raised;
    if ((uint64_t)n <= sizeof block) {
        int64_t k = read_fd(vm, f, f->fd, block, n, 2, &raised);
        if (raised) return 1;
        size_t got = have_read(vm, k);
        Obj *s = vm_try_alloc(vm, K_STRING, 0, got);
        if (!s) return read_undone(vm, f, got, 2);
        memcpy(obj_bytes(s), block, got);
        return ret(vm, 2, mk_ptr(s));
    }
    /* n is what the caller will take, not what the file has, so the heap is
       asked for the bytes there are: where n is more than a first buffer and
       the file tells what it has left, n comes down to that -- a file that
       grows gives the rest to the next read -- and the heap is asked for it
       before the read. Bytes read that the heap then cannot hold are Size,
       a file put back, what came of a pipe lost (read_undone). */
    int64_t left = n > READ_FIRST ? file_left(vm, f) : -1;
    if (left > 0 && left < n) n = left;
    if (left > 0 && !vm_try_room(vm, K_STRING, (uint64_t)n)) return raise_with(vm, 2, EXN_SIZE);
    char *buf = read_buffer(&n);
    if (!buf) return raise_with(vm, 2, EXN_SIZE);
    int64_t k = read_fd(vm, f, f->fd, buf, n, 2, &raised);
    if (raised) { free(buf); return 1; }
    size_t got = have_read(vm, k);
    Obj *s = read_string(vm, buf, got);
    if (!s) return read_undone(vm, f, got, 2);
    return ret(vm, 2, mk_ptr(s));
}

static int p_file_ready(VM *vm) {
    OpenFile *f = file_of(vm, ARG(1), "file_ready");
    check_tag(vm, ARG(0), T_INT, "file_ready");
    int r = f ? file_ready(vm, f, (int)val_imm(ARG(0))) : -1;
    if (r < 0) vm->fiber->io_errno = f ? errno : EBADF;
    return ret(vm, 2, mk_int(r));
}
static int p_file_try_read(VM *vm) {
    OpenFile *f = file_of(vm, ARG(1), "file_try_read");
    check_tag(vm, ARG(0), T_INT, "file_try_read");
    int ready = f && val_imm(ARG(0)) > 0 ? file_ready(vm, f, 1) : 1;
    vm->fiber->io_errno = ready ? 0 : -1;
    /* (one that cannot be asked is read, which says what there is to say) */
    return ready ? p_file_read_vec(vm) : ret(vm, 2, mk_ptr(vm_string_from(vm, "", 0)));
}
static int p_file_try_write(VM *vm) {
    OpenFile *f = file_of(vm, ARG(1), "file_try_write");
    Obj *s = check_obj(vm, ARG(0), K_STRING, "file_try_write");
    int64_t k = f ? file_try_write(vm, f, obj_bytes(s), obj_length(s), s) : -1;
    if (k < 0) vm->fiber->io_errno = !f ? EBADF : errno == EAGAIN ? -1 : errno;
    return ret(vm, 2, mk_int(k));
}

/* What a seekable file has left; ~1 for anything else, which the library
   reads as "cannot be told without waiting". */
static int p_file_avail(VM *vm) {
    OpenFile *f = file_of(vm, ARG(0), "file_avail");
    if (!f) return ret(vm, 1, mk_int(0));
    return ret(vm, 1, mk_int(file_left(vm, f)));
}

static int p_file_errno(VM *vm) { return ret(vm, 1, mk_int(vm->fiber->io_errno)); }

/* file_tell h: the position of the file, in bytes, or -1 (not a file that
   has positions, or an invalid handle). */
static int p_file_tell(VM *vm) {
    OpenFile *f = file_of(vm, ARG(0), "file_tell");
    int64_t here = f ? told(file_tell(vm, f)) : -1;
    if (here < 0) vm->fiber->io_errno = errno;
    return ret(vm, 1, mk_int(here < 0 ? -1 : here));
}

/* file_seek (h, p): move to byte p from the start, what waits to be written
   written first; 0, or -1 on failure. */
static int p_file_seek(VM *vm) {
    OpenFile *f = file_of(vm, ARG(1), "file_seek");
    check_tag(vm, ARG(0), T_INT, "file_seek");
    int ok = f && file_seek(vm, f, val_imm(ARG(0))) == 0;
    if (!ok) vm->fiber->io_errno = f ? errno : EBADF;
    return ret(vm, 2, mk_int(ok ? 0 : -1));
}

/* The handles of the library are indices of the VM's table; the system
   knows the descriptors of the files behind them. */
static int descriptor_of(VM *vm, Value h, const char *prim) {
    OpenFile *f = file_of(vm, h, prim);
    return f ? f->fd : -1;
}

/* ================================================================ POSIX */
static int p_posix_const(VM *vm) {
    if (nul_in(vm, 0, "posix_const")) return ret(vm, 1, mk_int(-1));
    char *name = c_string(vm, ARG(0), "posix_const");
    int64_t v = sys_const(name);
    free(name);
    return ret(vm, 1, mk_int(v));
}

/* The strings of a list, as a NULL-terminated array the caller frees. */
static char **string_array(VM *vm, Value l, const char *prim, const char *first) {
    int64_t n = list_length(l);
    if (n < 0) vm_fatal(vm, "primitive %s: malformed list", prim);
    int extra = first ? 1 : 0;
    char **out = calloc((size_t)n + (size_t)extra + 1, sizeof *out);
    if (!out) vm_limit(vm, "out of memory");
    if (first) {
        out[0] = malloc(strlen(first) + 1);
        if (!out[0]) vm_limit(vm, "out of memory");
        strcpy(out[0], first);
    }
    for (int64_t i = 0; i < n; i++) {
        Obj *s = check_obj(vm, list_head(l), K_STRING, prim);
        out[i + extra] = malloc((size_t)obj_length(s) + 1);
        if (!out[i + extra]) vm_limit(vm, "out of memory");
        memcpy(out[i + extra], obj_bytes(s), obj_length(s));
        out[i + extra][obj_length(s)] = 0;
        l = list_tail(l);
    }
    return out;
}

static void free_array(char **a) {
    if (!a) return;
    for (char **p = a; *p; p++) free(*p);
    free(a);
}

/* Where the system has no fork, or runevm is given --emulate-fork, the child
   is a second VM handed this one's state (runtime/image.c), which is written
   while the argument is still on the stack. */
/* posix_fork f: the child has the calling fiber alone, which calls f as it
   ends if it was spawned (fiber_end) */
static int p_posix_fork(VM *vm) {
    check_obj(vm, ARG(0), K_CLOSURE, "posix_fork");
    if ((!worlds(vm) && foreign_live(vm->shared->foreign)) || vm->addresses_used) { vm->fiber->io_errno = EBUSY; sys_set_errno(EBUSY); return ret(vm, 1, mk_int(-1)); }
    int emulated = vm->shared->emulate_fork || !sys_has_fork();
    int w = files_first(vm, PRIM_posix_fork, emulated ? FILES_STREAMS : 0);
    if (w) return w;
    if (vm->shared->gc_log) fflush(vm->shared->gc_log);
    /* the other workers stand still, out of their contexts too: what the
       child has is a copy of all that they had. (Nobody writes to a file
       between the question above and this: each needs the lock that this
       worker has. Foreign code has one of its own, and is asked after here.) */
    world_stopped(vm);
    if (worlds(vm) && foreign_live(vm->shared->foreign)) {
        world_go(vm);
        vm->fiber->io_errno = EBUSY;
        sys_set_errno(EBUSY);
        return ret(vm, 1, mk_int(-1));
    }
    world_quiet(vm);
    if (emulated) {
        int64_t child = vm_fork(vm);
        int e = sys_errno();
        world_go(vm);
        sys_set_errno(e);
        return ret(vm, 1, mk_int(child));
    }
    if (vm->shared->io_hub) io_fork_begin(vm->shared->io_hub);
    int64_t pid = sys_fork();
    int why = sys_errno();
    if (pid == 0) { fiber_forked(vm); fiber_ends(vm, ARG(0)); } else if (vm->shared->io_hub) io_fork_parent(vm->shared->io_hub);
    world_go(vm);
    sys_set_errno(why);
    if (pid == 0) CENSUS_FORK_CHILD();   /* the child traces nothing: the parent's files are its */
    if (pid == 0) vm->shared->gc_log = NULL;     /* nor does it log: the parent's log is the parent's */
    if (pid == 0) vm_isa_forked(vm);
    return ret(vm, 1, mk_int(pid));
}

/* prim (path, args, search) or, with an environment, (path, args, env) */
static int exec_with(VM *vm, int prim) {
    int search = prim == PRIM_posix_exec ? (int)val_imm(ARG(0)) : 0;
    if (nul_in(vm, 2, "posix_exec") || nul_among(vm, 1, "posix_exec") || (prim == PRIM_posix_exece && nul_among(vm, 0, "posix_exece")))
        return ret(vm, 3, mk_int(-1));
    int w = files_first(vm, prim, FILES_ALL);
    if (w) return w;
    fiber_alarm_given(vm);
    char *path = c_string(vm, ARG(2), "posix_exec");
    char **argv = string_array(vm, ARG(1), "posix_exec", NULL);
    char **envp = prim == PRIM_posix_exece ? string_array(vm, ARG(0), "posix_exece", NULL) : NULL;
    /* the monitor's thread is none of the next program's: it ends first, also
       where the system's exec leaves this process waiting for another
       (sys_win.c), and is there again where there is no next one */
    int watched = vm->shared->sched.monitor != NULL;
    world_stopped(vm);   /* (nothing of this program goes on once the next has begun; and where it does not begin, all does) */
    if (watched) fiber_monitor_stop(vm);
    int r = sys_exec(path, argv, envp, search);
    int why = sys_errno();
    if (watched) fiber_monitor_start(vm);
    world_go(vm);
    sys_set_errno(why);
    free(path);
    free_array(argv);
    free_array(envp);
    return ret(vm, 3, mk_int(r));
}

static int p_posix_exec(VM *vm) {
    check_tag(vm, ARG(0), T_INT, "posix_exec");
    return exec_with(vm, PRIM_posix_exec);
}

/* posix_spawn (path, args, env, flags, fds) */
static int p_posix_spawn(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "posix_spawn");
    int32_t given[3];
    if (int_list(ARG(0), given, 3) != 3) vm_fatal(vm, "primitive posix_spawn: malformed descriptors");
    int64_t flags = val_imm(ARG(1));
    if (nul_in(vm, 4, "posix_spawn") || nul_among(vm, 3, "posix_spawn") || ((flags & 2) && nul_among(vm, 2, "posix_spawn"))) return ret(vm, 5, mk_int(-1));
    int w = files_first(vm, PRIM_posix_spawn, FILES_STANDARD);
    if (w) return w;
    char *path = c_string(vm, ARG(4), "posix_spawn");
    char **argv = string_array(vm, ARG(3), "posix_spawn", NULL);
    char **envp = (flags & 2) ? string_array(vm, ARG(2), "posix_spawn", NULL) : NULL;
    int fds[3] = { given[0], given[1], given[2] };
    int64_t pid;
    IN_C_LONG(vm, pid = sys_spawn(path, argv, envp, (int)(flags & 1), fds));
    free(path);
    free_array(argv);
    free_array(envp);
    return ret(vm, 5, mk_int(pid));
}

static int p_posix_exece(VM *vm) { return exec_with(vm, PRIM_posix_exece); }

/* how long a fiber waits between two looks at children that it is not told of */
#define CHILD_LOOK_NS 10000000
/* A fiber waits for a child that has not ended: 0, and it is to be looked at
   again, or what the primitive prim returns at once, which is called again.
   *untold: the system says of this child nothing when it ends, which
   child_untold gives where prim is called again */
static int child_untold(VM *vm) {
    IoOp *op = fiber_answer(vm);
    int untold = op && op->result < 0;
    io_op_free(op);
    return untold;
}
static int child_waits(VM *vm, int prim, int64_t pid, int flags, int *untold) {
    /* of any child of several, and of one that stops, nothing tells either */
    if (pid <= 0 || flags || *untold) return fiber_waits_for(vm, prim, CHILD_LOOK_NS);
    IoOp *op = fiber_op(vm, IO_CHILD, 0);
    op->h = (int)pid;
    int r = fiber_waits(vm, prim, op);
    if (r) return r;
    *untold = op->result < 0;
    io_op_free(op);
    return 0;
}
static int p_posix_waitpid(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "posix_waitpid");
    check_tag(vm, ARG(0), T_INT, "posix_waitpid");
    int64_t pid = val_imm(ARG(1)), out[3];
    int flags = (int)val_imm(ARG(0)), now = (int)sys_const("WNOHANG"), ok;
    int untold = child_untold(vm);
    if (!fiber_may_wait(vm) || (flags & now)) IN_C_LONG(vm, ok = sys_waitpid(pid, flags, out));
    else for (;;) {
        out[0] = 0;
        ok = sys_waitpid(pid, flags | now, out);
        if (ok != 0 || out[0] != 0) break;
        int r = child_waits(vm, PRIM_posix_waitpid, pid, flags, &untold);
        if (r) return r;
    }
    return push_int_list(vm, out, ok == 0 ? 3 : 0, 2);
}

static int p_posix_kill(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "posix_kill");
    check_tag(vm, ARG(0), T_INT, "posix_kill");
    return ret(vm, 2, mk_int(sys_kill(val_imm(ARG(1)), (int)val_imm(ARG(0)))));
}

static int p_posix_alarm(VM *vm) { INT1("posix_alarm"); return ret(vm, 1, mk_int(fiber_alarm(vm, x))); }
static int p_posix_pause(VM *vm) { return fiber_pause(vm); }
static int p_posix_getpid(VM *vm) { return ret(vm, 1, mk_int(sys_getpid())); }
static int p_posix_getppid(VM *vm) { return ret(vm, 1, mk_int(sys_getppid())); }
static int p_posix_getuid(VM *vm) { return ret(vm, 1, mk_int(sys_getuid())); }
static int p_posix_geteuid(VM *vm) { return ret(vm, 1, mk_int(sys_geteuid())); }
static int p_posix_getgid(VM *vm) { return ret(vm, 1, mk_int(sys_getgid())); }
static int p_posix_getegid(VM *vm) { return ret(vm, 1, mk_int(sys_getegid())); }
static int p_posix_setuid(VM *vm) { INT1("posix_setuid"); return ret(vm, 1, mk_int(sys_setuid(x))); }
static int p_posix_setgid(VM *vm) { INT1("posix_setgid"); return ret(vm, 1, mk_int(sys_setgid(x))); }

static int p_posix_getgroups(VM *vm) {
    int64_t failed = -1, *groups = NULL;
    int n = sys_getgroups(NULL, 0);
    while (n > 0) {
        int room = n;
        free(groups);
        groups = malloc((size_t)room * sizeof *groups);
        if (!groups) { errno = ENOMEM; n = -1; break; }
        if ((n = sys_getgroups(groups, room)) >= 0 || errno != EINVAL) break;
        n = sys_getgroups(NULL, 0);                 /* there are more by now */
    }
    int e = errno, w = push_int_list(vm, n < 0 ? &failed : groups, n < 0 ? 1 : n, 1);
    free(groups);
    errno = e;
    return w;
}

static int p_posix_getlogin(VM *vm) {
    char *name;
    int w = looked_up(vm, PRIM_posix_getlogin, "posix_getlogin", LOOK_LOGIN, -1, -1, 0, NULL, &name);
    return w ? w : push_owned(vm, name, 1);
}

static int p_posix_getpgrp(VM *vm) { return ret(vm, 1, mk_int(sys_getpgrp())); }
static int p_posix_setsid(VM *vm) { return ret(vm, 1, mk_int(sys_setsid())); }

static int p_posix_setpgid(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "posix_setpgid");
    check_tag(vm, ARG(0), T_INT, "posix_setpgid");
    return ret(vm, 2, mk_int(sys_setpgid(val_imm(ARG(1)), val_imm(ARG(0)))));
}

static int p_posix_uname(VM *vm) { return push_entry(vm, sys_uname(), 1); }

static int p_posix_times(VM *vm) {
    int64_t out[5];
    int ok = sys_times(out);
    return push_int_list(vm, out, ok == 0 ? 5 : 0, 1);
}

static int p_posix_environ(VM *vm) { return push_entry(vm, sys_environ(), 1); }

static int p_posix_ctermid(VM *vm) { return push_owned(vm, sys_ctermid(), 1); }

/* These four take a descriptor of the system, as Posix and the sockets have
   them; file_descriptor gives the one of a handle of the VM's table. */
static int p_file_descriptor(VM *vm) {
    return ret(vm, 1, mk_int(descriptor_of(vm, ARG(0), "file_descriptor")));
}

static int p_posix_ttyname(VM *vm) {
    INT1("posix_ttyname");
    int fd = (int)x;
    return push_owned(vm, fd < 0 ? NULL : sys_ttyname(fd), 1);
}

static int p_posix_isatty(VM *vm) {
    INT1("posix_isatty");
    int fd = (int)x;
    return ret(vm, 1, mk_int(fd < 0 ? 0 : sys_isatty(fd)));
}

static int p_posix_sysconf(VM *vm) {
    if (nul_in(vm, 0, "posix_sysconf")) return ret(vm, 1, mk_int(-1));
    char *name = c_string(vm, ARG(0), "posix_sysconf");
    int64_t v = sys_sysconf(name);
    free(name);
    return ret(vm, 1, mk_int(told(v)));
}

static int p_os_desc_kind(VM *vm) {
    INT1("os_desc_kind");
    int fd = (int)x;
    return ret(vm, 1, mk_int(fd < 0 ? -1 : sys_desc_kind(fd)));
}

/* the microseconds left of a wait of microseconds begun at start_ns (-1:
   no limit), for a wait a signal ended that is begun again */
static int64_t wait_left(int64_t microseconds, int64_t start_ns) {
    if (microseconds < 0) return -1;
    int64_t left = microseconds - (sys_clock_ns() - start_ns) / 1000;
    return left < 0 ? 0 : left;
}

static int p_os_poll(VM *vm) {
    check_tag(vm, ARG(0), T_INT, "os_poll");
    int64_t n = list_length(ARG(2));
    if (n < 0 || list_length(ARG(1)) != n) vm_fatal(vm, "primitive os_poll: malformed list");
    int32_t *fds = malloc((size_t)(n > 0 ? n : 1) * sizeof *fds);
    int32_t *events = malloc((size_t)(n > 0 ? n : 1) * sizeof *events);
    if (!fds || !events) vm_limit(vm, "out of memory");
    if (int_list(ARG(2), fds, (int)n) != n || int_list(ARG(1), events, (int)n) != n)
        vm_fatal(vm, "primitive os_poll: malformed list");
    int *wide_fds = calloc((size_t)(n > 0 ? n : 1), sizeof *wide_fds);
    int *wide_events = calloc((size_t)(n > 0 ? n : 1), sizeof *wide_events);
    if (!wide_fds || !wide_events) vm_limit(vm, "out of memory");
    for (int i = 0; i < (int)n; i++) {
        wide_fds[i] = fds[i];
        wide_events[i] = events[i];
    }
    /* the user's interrupt that ended the wait raised, as a read of a
       terminal raises it (read_fd); where it is masked, the wait goes on. A
       fiber waits for the first of them that is ready, and then sees which
       are, unless another has taken what there was: until the same time */
    int64_t us = val_imm(ARG(0)), start = sys_clock_ns();
    IoOp *op = fiber_answer(vm);
    int may = us != 0 && fiber_may_wait(vm), late = fiber_came(vm) && !op;
    if (us != 0) for (int i = 0; i < (int)n; i++) if (events[i] & 1) file_asks(vm, wide_fds[i]);
    int64_t until = op ? op->deadline : us < 0 || us >= (TIME_NEVER - start) / 1000 ? TIME_NEVER : start + 1000 * us;
    int ready, closed = op && op->result == -EBADF ? op->mode : -1;
    io_op_free(op);
    for (;;) {
        int64_t left = may ? 0 : wait_left(us, start);
        const volatile int *flag = may ? NULL : wait_flag(vm);
        if (left == 0) ready = sys_poll(wide_fds, wide_events, (int)n, left, flag);
        else IN_C_LONG(vm, ready = sys_poll(wide_fds, wide_events, (int)n, left, flag));
        if (closed >= 0) {
            /* as the system has it of a descriptor that is not open: at once, and nothing is so of it */
            if (ready == 0) ready = 1;
            wide_events[closed] = 0;
        }
        if (may && ready == 0 && !late && (start = sys_clock_ns()) < until) {
            int some = 0;
            for (int i = 0; i < (int)n; i++) {
                wide_events[i] = wide_events[i] == SYS_POLL_OVER ? 0 : events[i];
                some |= wide_events[i];
            }
            int r = some ? fiber_waits_any(vm, PRIM_os_poll, wide_fds, wide_events, (int)n, until)
                         : fiber_waits_for(vm, PRIM_os_poll, until - start);
            if (!r) continue;
            free(fds); free(events); free(wide_fds); free(wide_events);
            return r;
        }
        if (ready >= 0 || sys_errno() != EINTR) break;
        if (wait_cut(vm)) {
            free(fds); free(events); free(wide_fds); free(wide_events);
            vm->sp -= 3;
            return vm_interrupt(vm);
        }
    }
    int64_t *out = malloc((size_t)(n > 0 ? n : 1) * sizeof *out);
    if (!out) vm_limit(vm, "out of memory");
    for (int i = 0; i < (int)n; i++) out[i] = wide_events[i] & ~SYS_POLL_OVER;
    free(fds); free(events); free(wide_fds); free(wide_events);
    int r = push_int_list(vm, out, ready < 0 ? 0 : (int)n, 3);
    free(out);
    return r;
}

static int p_file_error(VM *vm) {
    return push_error_msg(vm, vm->fiber->io_errno, 1);
}
static int p_exit(VM *vm) {
    check_tag(vm, ARG(0), T_INT, "exit");
    vm_exit(vm, (int)val_imm(ARG(0)));
    return 0;
}
/* files_end false: the program ends in order, by this fiber. files_end true:
   nothing of it is left to do but this. The fiber waits, where it may, for
   what the files have been given by now, while the others go on, who may be
   the ones that read it; what they give from then on, files_last writes or
   gives up. So it does with all of it where the user ends the wait */
static int p_files_end(VM *vm) {
    check_tag(vm, ARG(0), T_CON0, "files_end");
    if (!val_imm(ARG(0))) fiber_ends_program(vm);
    else if (fiber_may_wait(vm)) {
        fiber_ends_waits(vm);
        int w = files_first(vm, PRIM_files_end, FILES_STREAMS);
        if (w) return w;
        fiber_ends_waited(vm);
    }
    return ret(vm, 1, mk_unit());
}
/* Posix.Process.exit: at once, with nothing flushed. */
static int p_posix_exit(VM *vm) {
    check_tag(vm, ARG(0), T_INT, "posix_exit");
    sys_exit_now((int)val_imm(ARG(0)));
    return 0;
}
static int p_command_args(VM *vm) {
    vm_push(vm, mk_nil());
    for (int i = vm->shared->argc; i > 0; i--) {
        Obj *s = vm_string_from(vm, vm->shared->argv[i - 1], (uint32_t)strlen(vm->shared->argv[i - 1]));
        vm_push(vm, mk_ptr(s));
        vm_cons(vm);
    }
    Value l = vm_pop(vm);
    return ret(vm, 1, l);
}
static int p_command_name(VM *vm) {
    return ret(vm, 1, mk_ptr(vm_string_from(vm, vm->progname, (uint32_t)strlen(vm->progname))));
}

/* ================================================================ runtime (Runtime) */

/* The counters the VM keeps for the program it is running. None of these
   allocates, so a program reading all six sees one consistent set: only an
   allocation can move the numbers of the heap. */
static int p_rt_instructions(VM *vm) { return ret(vm, 1, mk_int((int64_t)vm_totals(vm).instructions)); }
static int p_rt_bytes(VM *vm) { return ret(vm, 1, mk_int((int64_t)vm_totals(vm).bytes)); }
static int p_rt_objects(VM *vm) { return ret(vm, 1, mk_int((int64_t)vm_totals(vm).objects)); }
static int p_rt_collections(VM *vm) { return ret(vm, 1, mk_int((int64_t)vm->shared->gc_count)); }
static int p_rt_live(VM *vm) { return ret(vm, 1, mk_int((int64_t)(heap_used(vm) - heap_boxes(vm)))); }
static int p_rt_heap_size(VM *vm) { return ret(vm, 1, mk_int((int64_t)vm->gc.size)); }
/* the collector's counters (Runtime.stats; docs/plans/garbage-collector-v2.md,
   D12): every collection not a minor one is of the whole heap */
static int p_rt_minor_collections(VM *vm) { return ret(vm, 1, mk_int((int64_t)vm->gc.minors)); }
static int p_rt_major_collections(VM *vm) { return ret(vm, 1, mk_int((int64_t)(vm->shared->gc_count - vm->gc.minors))); }
static int p_rt_promoted(VM *vm) { return ret(vm, 1, mk_int((int64_t)vm->gc.promoted)); }

/* A collection on demand. It moves every object, so nothing of the heap may
   be held in a C variable across it; the argument on the stack is unit, and
   the collector walks the stack itself. */
static int p_rt_collect(VM *vm) { vm_collect(vm); return ret(vm, 1, mk_unit()); }
static int p_rt_share(VM *vm) { return ret(vm, 1, mk_int((int64_t)vm_share(vm))); }
static int p_rt_alone(VM *vm) {
    check_tag(vm, ARG(0), T_CON0, "rt_alone");
    fiber_alone(vm, val_imm(ARG(0)) != 0);
    return ret(vm, 1, mk_unit());
}
/* Compiler.addPrettyPrinter where no REPL rewrote it (Translate): nothing */
static int p_repl_printer_add(VM *vm) { return ret(vm, 1, mk_unit()); }
/* the library's own cast: the value, whatever its type (RuneShow) */
static int p_unsafe_cast(VM *vm) { return ret(vm, 1, ARG(0)); }

/* ---- suspensions (docs/ir.md, Suspensions; docs/plans/language/haskell98.md, D11) ----
   thunk_make: the fresh closure made a suspension in place; one that
   captures nothing may be a constant the program shares, so a suspension of
   its function is made instead. runtime/register/fastprim.h and the JIT
   (emit.c) do the first in line. */
static int p_thunk_make(VM *vm) {
    Obj *c = check_obj(vm, ARG(0), K_CLOSURE, "thunk_make");
    if (obj_len(c) >= 2) { obj_become_thunk(c); return ret(vm, 1, ARG(0)); }
    Obj *t = vm_alloc_fields(vm, K_THUNK, THUNK_UNEVALUATED, 1);
    obj_fill_field(t, 0, obj_field(val_ptr(ARG(0)), 0));   /* the closure read again: the allocation may have moved it */
    return ret(vm, 1, mk_ptr(t));
}
/* what each target makes instructions of (FORCE, BLACKHOLE, UPDATE): a
   program that calls one has code no compiler made */
static int p_thunk_force(VM *vm) { vm_fatal(vm, "primitive thunk_force: the compiler makes it FORCE"); return 0; }
static int p_thunk_blackhole(VM *vm) { vm_fatal(vm, "primitive thunk_blackhole: the compiler makes it BLACKHOLE"); return 0; }
static int p_thunk_self_update(VM *vm) { vm_fatal(vm, "primitive thunk_self_update: the compiler makes it UPDATE"); return 0; }
/* any_check (rune --check-casts): a value a cast says is evaluated, which
   a suspension or an indirection is not */
static int p_any_check(VM *vm) {
    Value v = ARG(0);
    if (val_is_ptr(v) && (obj_kind(val_ptr(v)) == K_THUNK || obj_kind(val_ptr(v)) == K_IND))
        vm_fatal(vm, "a suspension where a cast says the value is evaluated (any_check)");
    return ret(vm, 1, v);
}
/* thunk_selector (the haskell98 roadmap's D17, C: Wadler's rule): s, the
   suspension of a selector of field i of the tuple t that a pattern binding
   made, marked a selector (THUNK_SELECTOR + i, value.h), which a collection
   gives that field of the tuple once the tuple is evaluated (gc.h,
   gc_select). Only a suspension unevaluated whose first capture is t itself
   -- its code the selector's -- and a field the contag can name (below
   256, which the JIT's BLACKHOLE needs); else nothing, and the selector is
   a suspension as any other. ARG(2) is s, ARG(1) t, ARG(0) i. */
static int p_thunk_selector(VM *vm) {
    check_tag(vm, ARG(0), T_INT, "thunk_selector");
    Value s = ARG(2), t = ARG(1);
    int64_t i = val_imm(ARG(0));
    if (val_is_ptr(s) && obj_kind(val_ptr(s)) == K_THUNK && obj_contag(val_ptr(s)) == THUNK_UNEVALUATED
        && obj_len(val_ptr(s)) >= 2 && obj_field(val_ptr(s), 1) == t && i >= 0 && i < 256 - THUNK_SELECTOR)
        val_ptr(s)->contag = (uint16_t)(THUNK_SELECTOR + i);
    return ret(vm, 3, mk_unit());
}

/* One frame as (name, file, line, column), built on the VM stack: every
   allocation here can collect, and the strings must survive the next one. */
static void push_frame(VM *vm, const char *name, const char *file, int64_t line, int64_t col) {
    vm_push(vm, mk_ptr(vm_string_from(vm, name, (uint32_t)strlen(name))));
    vm_push(vm, mk_ptr(vm_string_from(vm, file, (uint32_t)strlen(file))));
    vm_push(vm, mk_int(line));
    vm_push(vm, mk_int(col));
    Obj *t = vm_alloc_fields(vm, K_TUPLE, 0, 4);
    for (int i = 0; i < 4; i++) obj_fill_field(t, i, vm->stack[vm->sp - 4 + i]);
    vm->sp -= 4;
    vm_push(vm, mk_ptr(t));
}

/* The frames of an activation of function f stopped at pc, innermost
   first: its function's, and those of the functions inlined where it is
   (trace_frames). */
static uint32_t frames_at(VM *vm, uint32_t f, uint32_t pc, TraceFrame *fs, uint32_t max) {
    const char *name = f < vm->prog.nfuncs ? vm->prog.funcs[f].name : "?";
    const LineEntry *e = line_in(&vm->prog, f, pc > 0 ? pc - 1 : 0);
    if (e && e->file < vm->prog.nfiles) return trace_frames(&vm->prog, e, name, fs, max);
    fs[0].name = name; fs[0].file = UINT32_MAX; fs[0].line = 0; fs[0].col = 0;
    return 1;
}

/* The frames, innermost first, leaving out the innermost `skip` of them --
   which is how Runtime keeps its own frames out of what it reports. Built
   from the outermost inwards so that each cons puts its frame at the head. */
static int p_rt_trace(VM *vm) {
    INT1("rt_trace");
    size_t skip = x < 0 ? 0 : (size_t)x;
    vm_push(vm, mk_nil());
    FrameRef *fr;
    size_t nf = vm_frames_from(vm, 0, &fr);
    if (nf) {
        /* the activations' functions and pcs, the top level's first, kept
           apart: what is consed below allocates, and a collection walks the
           frames into the buffer fr is (native-frames.md, M3) */
        uint32_t *at = malloc(2 * nf * sizeof *at);
        if (!at) vm_limit(vm, "out of memory (rt_trace)");
        for (size_t i = 0; i < nf; i++) { at[2 * i] = fr[i].func; at[2 * i + 1] = fr[i].pc; }
        /* the frames of the trace, not of the VM: those of functions
           inlined count, as their calls would have */
        TraceFrame fs[64];
        size_t total = 0;
        for (size_t i = 0; i < nf; i++) total += frames_at(vm, at[2 * i], at[2 * i + 1], fs, 64);
        size_t keep = total > skip ? total - skip : 0, k = 0;
        for (size_t i = 0; i < nf && k < keep; i++) {
            uint32_t n = frames_at(vm, at[2 * i], at[2 * i + 1], fs, 64);
            for (uint32_t j = n; j > 0 && k < keep; j--, k++) {
                const TraceFrame *t = &fs[j - 1];
                push_frame(vm, t->name, t->file == UINT32_MAX ? "" : vm->prog.files[t->file], t->line, t->col);
                vm_cons(vm);
            }
        }
        free(at);
    }
    Value l = vm_pop(vm);
    return ret(vm, 1, l);
}

/* rt_raise_mark m: with m = ~1, the handler pushed last is the REPL's own,
   and a raise that takes it records the frames it leaves (vm_raise); any
   other m is a mark rt_raise_mark gave before, put back (0: none). The mark
   it replaces. */
static int p_rt_raise_mark(VM *vm) {
    INT1("rt_raise_mark");
    size_t before = vm->raise_mark;
    vm->raise_mark = x == -1 ? vm->hp : x < 0 ? 0 : (size_t)x;
    return ret(vm, 1, mk_int((int64_t)before));
}

/* rt_raise_trace (): the frames the last raise that left the REPL's code
   left, innermost first, as rt_trace gives them, inlined functions each a
   frame of its own; built from the outermost in */
static int p_rt_raise_trace(VM *vm) {
    vm_push(vm, mk_nil());
    TraceFrame fs[64];
    for (uint32_t k = vm->raise_n; k > 0; k--) {
        uint32_t f = vm->raise_frames[k - 1].func, pc = vm->raise_frames[k - 1].pc;
        const char *name = f < vm->prog.nfuncs ? vm->prog.funcs[f].name : "?";
        const LineEntry *e = line_in(&vm->prog, f, pc > 0 ? pc - 1 : 0);
        uint32_t n;
        if (e && e->file < vm->prog.nfiles) n = trace_frames(&vm->prog, e, name, fs, 64);
        else { fs[0].name = name; fs[0].file = UINT32_MAX; fs[0].line = 0; fs[0].col = 0; n = 1; }
        for (uint32_t j = n; j > 0; j--) {
            const TraceFrame *t = &fs[j - 1];
            push_frame(vm, t->name, t->file == UINT32_MAX ? "" : vm->prog.files[t->file], t->line, t->col);
            vm_cons(vm);
        }
    }
    Value l = vm_pop(vm);
    return ret(vm, 1, l);
}

/* ---- the debugger's (the REPL roadmap's D22 and M12; runtime/debug.c) ---- */

/* rt_debug_hook f: f the hook, and <debug>, which calls it, made the first
   time -- a function more in the program, which PRIM_NEW_WORLD, after the
   result is pushed, makes the loop and the JIT take again, as rt_link's
   does; false where the VM has none (runevm-stack, and a run with native
   code: dbg_get) */
static int p_rt_debug_hook(VM *vm) {
    Debugger *d = dbg_get(vm);
    if (!d) return ret(vm, 1, mk_bool(0));
    int grew = 0;
    if (d->func == UINT32_MAX) {
        uint8_t code[64];
        uint32_t nlocals;
        uint32_t len = debug_function_code(code, &nlocals);
        char err[256];
        if (!len) return ret(vm, 1, mk_bool(0));
        d->func = program_add_function(vm, "<debug>", code, len, nlocals, 2, err, sizeof err);
        if (d->func == UINT32_MAX) return ret(vm, 1, mk_bool(0));
        grew = 1;
    }
    if (d->has_hook) vm_handle_set(vm, d->hook, ARG(0));
    else { d->hook = vm_handle_new(vm, ARG(0)); d->has_hook = 1; }
    ret(vm, 1, mk_bool(1));
    return grew ? PRIM_NEW_WORLD : 0;
}

static int dbg_flags(const Debugger *d) {
    return (d->on ? 1 : 0) | (d->raise_mode == 1 ? 2 : 0) | (d->raise_mode == 2 ? 4 : 0) | (d->pauses ? 8 : 0)
           | (d->pending ? 16 : 0);
}

/* rt_debug_mode m: debug mode (1), a stop at every raise (2) or at a raise
   the REPL's handler takes (4) -- which only the debug loop makes --, the
   user's interrupt a pause (8), and, with 8 and while the hook does not
   run, a pause asked for (16): the program stops at the first instruction
   of a line of the user's files that it runs, and a mode without 16
   withdraws a pause so asked for that it has not made -- the REPL's, for
   an interrupt that waited for the code it runs (src/repl/debug.sml,
   pauseAhead); the mode it replaces */
static int p_rt_debug_mode(VM *vm) {
    INT1("rt_debug_mode");
    if (vm->callback_depth) return ret(vm, 1, mk_int(-1));
    Debugger *d = dbg_get(vm);
    if (!d) return ret(vm, 1, mk_int(0));
    int was = dbg_flags(d);
    d->raise_mode = (x & 2) ? 1 : (x & 4) ? 2 : 0;
    d->pauses = (x & 8) != 0;
    int pause = (x & 16) && d->pauses && !d->in_hook;
    int on = (x & 1) || d->raise_mode || pause;
    int began = on && !d->on;
    if (on != d->on) dbg_set_on(vm, on);
    if (pause) d->pending = 2;
    else if (d->pending == 2) d->pending = 0;
    dbg_update(d);
    ret(vm, 1, mk_int(was));
    /* debug mode put on: the loop gives the program to the driver (PRIMPUSH) */
    return began ? PRIM_NEW_WORLD : 0;
}

static int p_rt_debug_user(VM *vm) {
    Debugger *d = dbg_get(vm);
    if (d) d->user_files = vm->prog.nfiles;
    return ret(vm, 1, mk_unit());
}

static int break_set(Debugger *d, LineKey key, int set) {
    uint32_t lo = 0, hi = d->nbreaks;
    while (lo < hi) {
        uint32_t mid = lo + (hi - lo) / 2;
        if (d->breaks[mid] < key) lo = mid + 1; else hi = mid;
    }
    int there = lo < d->nbreaks && d->breaks[lo] == key;
    if (set && !there) {
        if (d->nbreaks == d->breaks_cap) {
            uint32_t cap = d->breaks_cap ? 2 * d->breaks_cap : 16;
            LineKey *b = realloc(d->breaks, cap * sizeof *b);
            if (!b) return 0;
            d->breaks = b;
            d->breaks_cap = cap;
        }
        memmove(d->breaks + lo + 1, d->breaks + lo, (d->nbreaks - lo) * sizeof *d->breaks);
        d->breaks[lo] = key;
        d->nbreaks++;
    } else if (!set && there) {
        memmove(d->breaks + lo, d->breaks + lo + 1, (d->nbreaks - lo - 1) * sizeof *d->breaks);
        d->nbreaks--;
    }
    return 1;
}

/* rt_debug_break (file, line, set): the breakpoint set or cleared in every
   file of the program of that name; how many entries of the line table
   begin the line, 0 where no code is there (yet) */
static int p_rt_debug_break(VM *vm) {
    Obj *f = check_obj(vm, ARG(2), K_STRING, "rt_debug_break");
    check_tag(vm, ARG(1), T_INT, "rt_debug_break");
    check_tag(vm, ARG(0), T_INT, "rt_debug_break");
    int64_t line = val_imm(ARG(1));
    int set = val_imm(ARG(0)) != 0;
    Debugger *d = dbg_get(vm);
    if (!d) return ret(vm, 3, mk_int(0));
    const Program *p = &vm->prog;
    if (obj_len(f) == 0 && !set) { d->nbreaks = 0; dbg_update(d); return ret(vm, 3, mk_int(0)); }
    int64_t n = 0;
    if (line > 0 && line <= UINT32_MAX)
        for (uint32_t i = 0; i < p->nfiles; i++) {
            if (strlen(p->files[i]) != obj_length(f) || memcmp(p->files[i], obj_bytes(f), obj_length(f)) != 0) continue;
            if (!break_set(d, LINE_KEY(i, (uint32_t)line), set)) vm_limit(vm, "out of memory");
            for (uint32_t k = 0; k < p->nlines; k++)
                if (p->lines[k].file == i && p->lines[k].line == (uint32_t)line
                    && (k == 0 || p->lines[k - 1].file != i || p->lines[k - 1].line != (uint32_t)line)) n++;
        }
    dbg_update(d);
    return ret(vm, 3, mk_int(n));
}

/* rt_debug_step m: how the stop ends (vm.h, DBG_GO ... DBG_ABORT); a step
   puts debug mode on */
static int p_rt_debug_step(VM *vm) {
    INT1("rt_debug_step");
    Debugger *d = vm->shared->dbg;
    int began = 0;
    if (d && d->in_hook) {
        if (x == DBG_ABORT) d->resume = DBG_ABORT;
        else if (x >= DBG_STEP_IN && x <= DBG_STEP_OUT) {
            d->step = (int)x;
            d->step_of = vm->fiber;
            d->step_fp = d->stop_fp;
            if (!d->on) { dbg_set_on(vm, 1); began = 1; }
        } else { d->step = DBG_GO; d->step_fp = 0; }
        dbg_update(d);
    }
    ret(vm, 1, mk_unit());
    return began ? PRIM_NEW_WORLD : 0;
}

/* the frames of the stop: frame k of it, k frames below the frame that
   stopped, in f; 0 where there is none, or it is the REPL's own (the walk
   of vm.h; native-frames.md, M3) */
static int stop_frame(VM *vm, int64_t k, FrameRef *f) {
    const Debugger *d = vm->shared->dbg;
    if (!d || !d->in_hook || k < 0 || !vm_frame_find(vm, d->stop_fp, f)) return 0;
    for (int64_t j = 0; j < k; j++) if (!vm_frame_down(vm, f)) return 0;
    if (d->stop_floor && f->id <= d->stop_floor) return 0;
    return 1;
}
/* the pc a trace reads for a frame of the stop: in the instruction it is at */
static uint32_t stop_pc_in(const VM *vm, const FrameRef *f) {
    const Debugger *d = vm->shared->dbg;
    if (f->id == d->stop_fp)
        return d->event == DBG_RAISE || d->event == DBG_UNCAUGHT ? (d->stop_pc ? d->stop_pc - 1 : 0) : d->stop_pc;
    return f->pc ? f->pc - 1 : 0;
}

static int p_rt_debug_frames(VM *vm) {
    vm_push(vm, mk_nil());
    TraceFrame fs[64];
    size_t lowest = SIZE_MAX;
    FrameRef fr;
    for (int64_t k = 0; stop_frame(vm, k, &fr); k++) lowest = (size_t)k;
    for (size_t kk = lowest + 1; lowest != SIZE_MAX && kk > 0; kk--) {
        stop_frame(vm, (int64_t)(kk - 1), &fr);
        uint32_t f = fr.func;
        const char *name = f < vm->prog.nfuncs ? vm->prog.funcs[f].name : "?";
        const LineEntry *e = line_in(&vm->prog, f, stop_pc_in(vm, &fr));
        uint32_t n;
        if (e && e->file < vm->prog.nfiles) n = trace_frames(&vm->prog, e, name, fs, 64);
        else { fs[0].name = name; fs[0].file = UINT32_MAX; fs[0].line = 0; fs[0].col = 0; n = 1; }
        for (uint32_t j = n; j > 0; j--) {
            const TraceFrame *t = &fs[j - 1];
            const char *file = t->file == UINT32_MAX ? "" : vm->prog.files[t->file];
            vm_push(vm, mk_int((int64_t)(kk - 1)));
            vm_push(vm, mk_ptr(vm_string_from(vm, t->name, (uint32_t)strlen(t->name))));
            vm_push(vm, mk_ptr(vm_string_from(vm, file, (uint32_t)strlen(file))));
            vm_push(vm, mk_int(t->line));
            vm_push(vm, mk_int(t->col));
            Obj *tu = vm_alloc_fields(vm, K_TUPLE, 0, 5);
            for (int q = 0; q < 5; q++) obj_fill_field(tu, q, vm->stack[vm->sp - 5 + q]);
            vm->sp -= 5;
            vm_push(vm, mk_ptr(tu));
            vm_cons(vm);
        }
    }
    Value l = vm_pop(vm);
    return ret(vm, 1, l);
}

static int pair(VM *vm, int arity, int64_t a, int64_t b) {
    Obj *t = vm_alloc_fields(vm, K_TUPLE, 0, 2);
    obj_fill_field(t, 0, mk_int(a));
    obj_fill_field(t, 1, mk_int(b));
    return ret(vm, arity, mk_ptr(t));
}

static int p_rt_debug_where(VM *vm) {
    INT1("rt_debug_where");
    FrameRef fr;
    if (!stop_frame(vm, x, &fr)) return pair(vm, 1, -1, 0);
    uint32_t f = fr.func;
    return pair(vm, 1, f, (int64_t)stop_pc_in(vm, &fr) - (int64_t)vm->prog.funcs[f].code_offset);
}

static int p_rt_debug_live(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "rt_debug_live");
    check_tag(vm, ARG(0), T_INT, "rt_debug_live");
    FrameRef fr;
    int found = stop_frame(vm, val_imm(ARG(1)), &fr);
    int64_t r = val_imm(ARG(0));
    if (!found || r < 0 || (uint64_t)r >= vm->prog.funcs[fr.func].nlocals) return ret(vm, 2, mk_int(0));
    uint64_t live = vm->shared->frame_live ? vm->shared->frame_live(vm, fr.func, fr.pc) : ~(uint64_t)0;
    if (r >= 64) {   /* a dead one past the 64th is as another: the collector made it unit (vm_frame_far) */
        const uint64_t *more = vm->shared->frame_live ? vm->shared->frame_more(vm, fr.func, fr.pc) : NULL;
        live = more ? more[(r >> 6) - 1] : ~(uint64_t)0;
    }
    if (!((live >> (r & 63)) & 1)) return ret(vm, 2, mk_int(0));
    /* an immediate is what a register holds before it is written, and what
       the collector leaves in one dead where its frame waited: the REPL
       reads one only at a type an immediate may be */
    return ret(vm, 2, mk_int(val_is_ptr(vm->stack[fr.base + (size_t)r]) ? 2 : 1));
}

static int p_rt_debug_local(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "rt_debug_local");
    check_tag(vm, ARG(0), T_INT, "rt_debug_local");
    FrameRef fr;
    int found = stop_frame(vm, val_imm(ARG(1)), &fr);
    int64_t r = val_imm(ARG(0));
    if (!found || r < 0 || (uint64_t)r >= vm->prog.funcs[fr.func].nlocals) return ret(vm, 2, mk_unit());
    return ret(vm, 2, vm->stack[fr.base + (size_t)r]);
}

static int p_rt_debug_env(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "rt_debug_env");
    check_tag(vm, ARG(0), T_INT, "rt_debug_env");
    FrameRef fr;
    int found = stop_frame(vm, val_imm(ARG(1)), &fr);
    int64_t e = val_imm(ARG(0));
    Obj *c = found ? fr.closure : NULL;
    if (!c || e < 0 || (uint64_t)e + 1 >= obj_len(c)) return ret(vm, 2, mk_unit());
    return ret(vm, 2, obj_field(c, (uint32_t)e + 1));
}

static int p_rt_debug_exn(VM *vm) {
    const Debugger *d = vm->shared->dbg;
    if (!d || !d->in_hook) vm_fatal(vm, "rt_debug_exn where nothing stopped");
    /* in register 3 of <debug>'s frame, the one above the frame that stopped */
    FrameRef fr, above;
    int found = 0;
    for (int more = vm_frame_top(vm, &fr); more && fr.id > d->stop_fp; more = vm_frame_down(vm, &fr)) { above = fr; found = 1; }
    if (!found) vm_fatal(vm, "rt_debug_exn where nothing stopped");
    return ret(vm, 1, vm->stack[above.base + 3]);
}

/* rt_debug_return x, <debug>'s last: its frame off, and the program on
   from where it stopped -- at the instruction, or, after a raise, with the
   exception x, or with the interrupt's where the REPL said so; the loop
   takes the VM up as after a raise (1) */
static int p_rt_debug_return(VM *vm) {
    Debugger *d = vm->shared->dbg;
    FrameRef f;
    if (!d || !d->in_hook || !vm_frame_top(vm, &f) || f.func != d->func)
        vm_fatal(vm, "rt_debug_return outside <debug>");
    Value exn = ARG(0);
    uint32_t at = f.ret_pc;
    size_t top = f.head;
    vm_frame_drop(vm);
    vm->sp = top;
    vm->pc = at;
    int event = d->event, resume = d->resume;
    d->in_hook = 0;
    d->event = 0;
    d->resume = DBG_GO;
    dbg_update(d);
    if (resume == DBG_ABORT && vm->interrupt_exn) {
        exn = mk_ptr(vm->interrupt_exn);
        /* raised in the instruction it stopped at, which a trace reads as
           a raise's, before the pc (p_rt_raise_trace) */
        if (event != DBG_RAISE && event != DBG_UNCAUGHT) vm->pc = at + 1;
    } else if (event != DBG_RAISE && event != DBG_UNCAUGHT) return 1;
    d->skip_raise = 1;
    vm_raise(vm, exn);
    d->skip_raise = 0;
    return 1;
}

static int p_rt_debug_program(VM *vm) { return ret(vm, 1, mk_int(vm->prog.nfuncs)); }

/* rt_random_bytes n: n bytes of the system's randomness, "" where it has
   none; Size for a negative n, or one a string cannot hold */
static int p_rt_random_bytes(VM *vm) {
    INT1("rt_random_bytes");
    Obj *str = x < 0 || x > MAX_STRING ? NULL : vm_try_alloc(vm, K_STRING, 0, (uint64_t)x);
    if (!str) return raise_with(vm, 1, EXN_SIZE);
    if (x && sys_random(obj_bytes(str), (size_t)x) != 0) str = vm_string_from(vm, "", 0);
    return ret(vm, 1, mk_ptr(str));
}

/* win_event_new (): an event a child inherits, watched as its interrupt (sys.h) */
static int p_win_event_new(VM *vm) { return ret(vm, 1, mk_int(sys_event_new())); }
static int p_win_event_set(VM *vm) {
    INT1("win_event_set");
    return ret(vm, 1, mk_bool(sys_event_set(x) == 0));
}

/* The path given, C's own: the string may be moved while the world is waited
   for. NULL where a character of it is NUL, which no path has */
static char *image_path(VM *vm, const char *prim) { return nul_in(vm, 0, prim) ? NULL : c_string(vm, ARG(0), prim); }

/* Runtime.save: 0 in the world that writes the image, and 1 -- `Restored` --
   in the world that starts again from it, which vm_resume pushes in place of
   this call's argument. ~1 says the image could not be written. */
static int p_rt_save(VM *vm) {
    char *path = image_path(vm, "rt_save");
    world_stopped(vm);
    int ok = path && vm_save(vm, path);
    world_go(vm);
    free(path);
    return ret(vm, 1, mk_int(ok ? 0 : -1));
}

/* Runtime.restore: on success this world is gone and the loop carries on in
   the one the image holds, which read_image has already left ready -- so
   there is no result to return here, and none to return it onto. ~1 and the
   old world on failure. */
static int p_rt_restore(VM *vm) {
    char *path = image_path(vm, "rt_restore");
    world_stopped(vm);
    int ok = path && vm_become(vm, path);
    world_go(vm);
    free(path);
    if (ok) return PRIM_NEW_WORLD;
    return ret(vm, 1, mk_int(-1));
}

/* Runtime.link: the bytes of a unit's file appended to the program
   (load_unit_mem; docs/units.md, Loading), SOME of the closure of its top
   level, which the caller runs, or NONE and why for rt_link_error. The bytes
   are copied first, since making the unit's constants may move the string.
   The program grew: PRIM_NEW_WORLD, after the result is pushed, makes the
   JIT's view of it again (runtime/register/jit.c, jit_make). */
static int p_rt_link(VM *vm) {
    Obj *s = check_obj(vm, ARG(0), K_STRING, "rt_link");
    size_t n = obj_length(s);
    uint8_t *data = malloc(n ? n : 1);
    if (!data) return raise_with(vm, 1, EXN_SIZE);   /* before anything is linked */
    memcpy(data, obj_bytes(s), n);
    world_stopped(vm);   /* (the code, the constants and the globals may move, of which every worker has a View) */
    int64_t top = load_unit_mem(vm, data, n, vm->unit_error, sizeof vm->unit_error);
    if (worlds(vm)) vm_isa_workers(vm);
    world_go(vm);
    free(data);
    if (top < 0) return ret(vm, 1, mk_int(0));   /* NONE, tag 0 */
    Obj *c = vm_alloc_fields(vm, K_CLOSURE, 0, 1);
    obj_fill_field(c, 0, mk_int(top));
    Value r = mk_some(vm, mk_ptr(c));
    ret(vm, 1, r);
    return PRIM_NEW_WORLD;
}

static int p_rt_link_error(VM *vm) {
    return ret(vm, 1, mk_ptr(vm_string_from(vm, vm->unit_error, (uint32_t)strlen(vm->unit_error))));
}

/* Only successful links publish the reserved top-level export. This is
   linkage information; the VM does not infer whether the caller ran it. */
static int unit_source_current(VM *vm, const UnitExport *source, const char *name) {
    const char prefix[] = "\001RuneSource:";
    size_t n = sizeof prefix - 1;
    if (strncmp(name, prefix, n) != 0) return 1;
    /* the hash runs to the first ':' (hexadecimal digits, as many as the
       compiler's Pickle.hash gives) */
    const char *colon = strchr(name + n, ':');
    if (colon == NULL || colon == name + n) return 0;
    const char *identity = colon + 1;
    for (uint32_t i = 0; i < vm->nunit_exports; i++) {
        const UnitExport *unit = &vm->unit_exports[i];
        if (unit->kind == 0 && unit->stamp == -1 &&
            strcmp(vm->unit_sessions[unit->session], identity) == 0)
            return unit->index == source->index;
    }
    return 0;
}

static int p_rt_linked_units(VM *vm) {
    check_tag(vm, ARG(0), T_CON0, "rt_linked_units");
    vm->sp--;
    vm_push(vm, mk_nil());
    for (uint32_t i = vm->nunit_exports; i > 0; i--) {
        const UnitExport *e = &vm->unit_exports[i - 1];
        if (e->kind != 0 || e->stamp != -1) continue;
        const char *name = vm->unit_sessions[e->session];
        if (!unit_source_current(vm, e, name)) continue;
        vm_push(vm, mk_ptr(vm_string_from(vm, name, (uint32_t)strlen(name))));
        vm_cons(vm);
    }
    return 0;
}

/* rt_interrupt_catch e: from now on the user's interrupt raises e where
   the program next polls (VM.interrupt; docs/runtime.md, Interrupts), the
   exception kept before the handler is installed; false where the system
   has no interrupt to catch */
static int p_rt_interrupt_catch(VM *vm) {
    (void)check_obj(vm, ARG(0), K_EXN, "rt_interrupt_catch");
    int among = worlds(vm);
    if (among) world_take(vm);   /* (the one that asked before may be ending, which lets go of it: catches_no_more) */
    vm->interrupt_exn = val_ptr(ARG(0));
    fiber_tells(&vm->shared->sched.catches, vm->fiber);   /* the last that asks (D53) */
    /* the calls' poll too (vm.h, M6), and native code's allocations' (D30 B);
       of the program's first worker, whichever asks */
    VM *first = vm->shared->workers;
    int caught = sys_interrupt_catch(&first->interrupt, &first->stack_room, &first->alloc_limit, fiber_interrupted, first) == 0;
    if (among) world_give(vm);
    return ret(vm, 1, mk_bool(caught));
}

/* rt_uncaught f: what an uncaught exception leaves to be run (vm_last_words) */
static int p_rt_uncaught(VM *vm) {
    Obj *f = check_obj(vm, ARG(0), K_CLOSURE, "rt_uncaught");
    if (vm->shared->uncaught) vm_handle_free(vm, vm->shared->uncaught - 1);
    vm->shared->uncaught = vm_handle_new(vm, mk_ptr(f)) + 1;
    return ret(vm, 1, mk_unit());
}

/* rt_interrupt_mask b: the mask set, what it was given back; an interrupt
   that waited for the mask raised here, as the mask goes. A worker of several
   takes the scheduler's lock for it only where something waits: what comes
   once that was asked is seen by the next poll, which reads the mask set here */
static int mask_set(VM *vm) {
    int was = vm->fiber->interrupt_mask;
    fiber_masks(vm->fiber, val_imm(ARG(0)) != 0);
    if ((fiber_pending(vm->fiber) & PENDING_TURN) && !vm->fiber->interrupt_mask) fiber_mask_goes(vm);
    vm_limit_mask(vm, vm->fiber->interrupt_mask);
    /* a limit's exception that waited for the mask first, then the user's
       interrupt, which another worker may be about to find */
    fiber_interrupt_found(vm);
    if (vm_limit_due(vm)) { vm->sp -= 1; return vm_limit_raise(vm); }
    if (vm_interrupted(vm)) { vm->sp -= 1; return vm_interrupt(vm); }
    return ret(vm, 1, mk_bool(was));
}
static int p_rt_interrupt_mask(VM *vm) {
    check_tag(vm, ARG(0), T_CON0, "rt_interrupt_mask");
    if (!worlds(vm)) return mask_set(vm);
    if (!((vm_asked(vm) | vm_asked(vm->shared->workers)) & (1 | INTERRUPT_PENDING)) && !(fiber_pending(vm->fiber) & ~(PENDING_TURN | PENDING_LATE))) {
        int was = vm->fiber->interrupt_mask;
        fiber_masks(vm->fiber, val_imm(ARG(0)) != 0);
        if ((fiber_pending(vm->fiber) & PENDING_TURN) && !vm->fiber->interrupt_mask) fiber_mask_goes(vm);
        return ret(vm, 1, mk_bool(was));
    }
    world_take(vm);
    int r = mask_set(vm);
    world_give(vm);
    return r;
}

/* rt_interrupt_is e: whether e is of the constructor of the exception
   the user's interrupt raises */
static int p_rt_interrupt_is(VM *vm) {
    Obj *e = check_obj(vm, ARG(0), K_EXN, "rt_interrupt_is");
    int is = vm->interrupt_exn && val_bits(obj_field(e, 0)) == val_bits(obj_field(vm->interrupt_exn, 0));
    return ret(vm, 1, mk_bool(is));
}

/* The limits a program catches (docs/runtime.md, Limits a program catches;
   the lifting-limits roadmap's M7, D6 C). rt_limit_stack e: the next time
   the stack passes --stack-size, e is raised at the next call rather than
   the run ending, once. */
static int p_rt_limit_stack(VM *vm) {
    Obj *e = check_obj(vm, ARG(0), K_EXN, "rt_limit_stack");
    vm_limit_rearm(vm, LIMIT_STACK, e);
    return ret(vm, 1, mk_bool(1));
}
/* rt_limit_heap (n, e): the next time a full collection leaves more than n
   bytes live, e is raised at the next call, once; the heap may then grow
   past n, to --heap-limit where one is given. false, and nothing armed,
   where n is not positive or not below --heap-limit. */
static int p_rt_limit_heap(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "rt_limit_heap");
    Obj *e = check_obj(vm, ARG(0), K_EXN, "rt_limit_heap");
    int64_t n = val_imm(ARG(1));
    if (n <= 0 || (uint64_t)n > SIZE_MAX || (vm->shared->heap_limit && (size_t)n >= vm->shared->heap_limit))
        return ret(vm, 2, mk_bool(0));
    vm->shared->heap_soft = (size_t)n;
    vm_limit_rearm(vm, LIMIT_HEAP, e);
    return ret(vm, 2, mk_bool(1));
}

static int p_rt_version(VM *vm) {
    return ret(vm, 1, mk_ptr(vm_string_from(vm, RUNE_VERSION, (uint32_t)strlen(RUNE_VERSION))));
}

/* ================================================================ table (generated order from prims.def) */
#define PRIM_ENTRY(name) p_##name,
/* ================================================================ arrays of bytes and of reals */
/* K_BYTES: len bytes, laid out as a string's (Word8Array, CharArray).
   K_REALS: len doubles, raw (RealArray, RealVector). Neither has fields
   the collector follows, and each is what C has for the same thing, which
   is what the FFI's objects are (docs/plans/heap-layout.md, M8). */
#define MAX_REALS LONGEST_WORDS
/* the run [i, i + n) lies in [0, len) */
static int run_ok(int64_t i, int64_t n, const Obj *o) { return i >= 0 && n >= 0 && !past_end((uint64_t)i + (uint64_t)n, o); }

static int p_bytes_new(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "bytes_new");
    check_tag(vm, ARG(0), T_INT, "bytes_new");
    int64_t n = val_imm(ARG(1));
    int byte = (int)(val_imm(ARG(0)) & 255);
    Obj *a = n < 0 || n > MAX_STRING ? NULL : vm_try_alloc(vm, K_BYTES, 0, (uint64_t)n);
    if (!a) return raise_with(vm, 2, EXN_SIZE);
    if (n) memset(obj_bytes(a), byte, (size_t)n);
    return ret(vm, 2, mk_ptr(a));
}
static int p_bytes_length(VM *vm) { Obj *a = check_obj(vm, ARG(0), K_BYTES, "bytes_length"); return ret(vm, 1, mk_int(obj_length(a))); }
static int p_bytes_sub(VM *vm) {
    Obj *a = check_obj(vm, ARG(1), K_BYTES, "bytes_sub");
    check_tag(vm, ARG(0), T_INT, "bytes_sub");
    int64_t i = val_imm(ARG(0));
    if (i < 0 || past_last((uint64_t)i, a)) return raise_with(vm, 2, EXN_SUBSCRIPT);
    return ret(vm, 2, mk_char(obj_byte(a, (uint64_t)i)));
}
static int p_bytes_update(VM *vm) {
    Obj *a = check_obj(vm, ARG(2), K_BYTES, "bytes_update");
    check_tag(vm, ARG(1), T_INT, "bytes_update");
    check_tag(vm, ARG(0), T_CHAR, "bytes_update");
    int64_t i = val_imm(ARG(1));
    if (i < 0 || past_last((uint64_t)i, a)) return raise_with(vm, 3, EXN_SUBSCRIPT);
    obj_set_byte(a, (uint64_t)i, (int)(val_imm(ARG(0)) & 255));
    return ret(vm, 3, mk_unit());
}
static int bytes_copy(VM *vm, int from, const char *name) {
    Obj *src = check_obj(vm, ARG(4), from, name), *dst = check_obj(vm, ARG(2), K_BYTES, name);
    check_tag(vm, ARG(3), T_INT, name); check_tag(vm, ARG(1), T_INT, name); check_tag(vm, ARG(0), T_INT, name);
    int64_t si = val_imm(ARG(3)), di = val_imm(ARG(1)), n = val_imm(ARG(0));
    if (!run_ok(si, n, src) || !run_ok(di, n, dst)) return raise_with(vm, 5, EXN_SUBSCRIPT);
    if (n) memmove(obj_bytes(dst) + di, obj_bytes(src) + si, (size_t)n);
    return ret(vm, 5, mk_unit());
}
static int p_bytes_blit(VM *vm) { return bytes_copy(vm, K_BYTES, "bytes_blit"); }
static int p_bytes_blit_string(VM *vm) { return bytes_copy(vm, K_STRING, "bytes_blit_string"); }
static int p_bytes_extract(VM *vm) {
    Obj *a = check_obj(vm, ARG(2), K_BYTES, "bytes_extract");
    check_tag(vm, ARG(1), T_INT, "bytes_extract"); check_tag(vm, ARG(0), T_INT, "bytes_extract");
    int64_t i = val_imm(ARG(1)), n = val_imm(ARG(0));
    if (!run_ok(i, n, a)) return raise_with(vm, 3, EXN_SUBSCRIPT);
    Obj *r = vm_try_alloc(vm, K_STRING, 0, (uint64_t)n);
    if (!r) return raise_with(vm, 3, EXN_SIZE);
    a = val_ptr(ARG(2));   /* may have moved */
    if (n) memcpy(obj_bytes(r), obj_bytes(a) + i, (size_t)n);
    return ret(vm, 3, mk_ptr(r));
}

/* The words of PackWord<N>Big and PackWord<N>Little (lib/basis/pack_word.sml):
   element i of a run of bytes read or written as a word of a form, the
   element's width w in bytes, 1 to 8, plus 16 where its most significant
   byte comes first. Another form is a bytecode error. */
static unsigned word_form(VM *vm, Value form, const char *name, int *big) {
    check_tag(vm, form, T_INT, name);
    int64_t f = val_imm(form);
    if (f < 1 || f > 24 || (f & 15) < 1 || (f & 15) > 8) vm_fatal(vm, "primitive %s: bad form", name);
    *big = (f & 16) != 0;
    return (unsigned)(f & 15);
}
/* element i of width w lies in a run of len bytes: i >= 0 and w * (i + 1)
   <= len, worked out without the product, which may overflow */
static int word_in(int64_t i, unsigned w, uint64_t len) { return i >= 0 && len >= w && (uint64_t)i <= (len - w) / w; }
static uint64_t word_read(const unsigned char *p, unsigned w, int big) {
    uint64_t r = 0;
    for (unsigned k = 0; k < w; k++) r = r << 8 | p[big ? k : w - 1 - k];
    return r;
}
static int sub_word(VM *vm, int kind, const char *name) {
    Obj *s = check_obj(vm, ARG(2), kind, name);
    check_tag(vm, ARG(1), T_INT, name);
    int big;
    unsigned w = word_form(vm, ARG(0), name, &big);
    int64_t i = val_imm(ARG(1));
    if (!word_in(i, w, obj_length(s))) return raise_with(vm, 3, EXN_SUBSCRIPT);
    uint64_t x = word_read((const unsigned char *)obj_bytes(s) + (uint64_t)i * w, w, big);
    return ret(vm, 3, mk_word64(x));   /* may collect: s is not read again */
}
static int p_bytes_sub_word(VM *vm) { return sub_word(vm, K_BYTES, "bytes_sub_word"); }
static int p_string_sub_word(VM *vm) { return sub_word(vm, K_STRING, "string_sub_word"); }
static int p_bytes_update_word(VM *vm) {
    Obj *a = check_obj(vm, ARG(3), K_BYTES, "bytes_update_word");
    check_tag(vm, ARG(2), T_INT, "bytes_update_word");
    check_tag(vm, ARG(0), T_WORD64, "bytes_update_word");
    int big;
    unsigned w = word_form(vm, ARG(1), "bytes_update_word", &big);
    int64_t i = val_imm(ARG(2));
    if (!word_in(i, w, obj_length(a))) return raise_with(vm, 4, EXN_SUBSCRIPT);
    unsigned char *p = (unsigned char *)obj_bytes(a) + (uint64_t)i * w;
    uint64_t x = val_word64(ARG(0));
    for (unsigned k = 0; k < w; k++, x >>= 8) p[big ? w - 1 - k : k] = (unsigned char)(x & 255);
    return ret(vm, 4, mk_unit());
}

static int p_reals_new(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "reals_new");
    check_tag(vm, ARG(0), T_REAL, "reals_new");
    int64_t n = val_imm(ARG(1));
    double x = val_real(ARG(0));   /* read before the allocation, which may move its box */
    Obj *a = n < 0 || n > MAX_REALS ? NULL : vm_try_alloc(vm, K_REALS, 0, (uint64_t)n);
    if (!a) return raise_with(vm, 2, EXN_SIZE);
    double *d = (double *)(void *)obj_bytes(a);
    for (int64_t i = 0; i < n; i++) d[i] = x;
    return ret(vm, 2, mk_ptr(a));
}
static int p_reals_length(VM *vm) { Obj *a = check_obj(vm, ARG(0), K_REALS, "reals_length"); return ret(vm, 1, mk_int(obj_length(a))); }
static int p_reals_sub(VM *vm) {
    Obj *a = check_obj(vm, ARG(1), K_REALS, "reals_sub");
    check_tag(vm, ARG(0), T_INT, "reals_sub");
    int64_t i = val_imm(ARG(0));
    if (i < 0 || past_last((uint64_t)i, a)) return raise_with(vm, 2, EXN_SUBSCRIPT);
    double x = obj_real(a, (uint64_t)i);
    return ret(vm, 2, mk_real(x));
}
static int p_reals_update(VM *vm) {
    Obj *a = check_obj(vm, ARG(2), K_REALS, "reals_update");
    check_tag(vm, ARG(1), T_INT, "reals_update");
    check_tag(vm, ARG(0), T_REAL, "reals_update");
    int64_t i = val_imm(ARG(1));
    if (i < 0 || past_last((uint64_t)i, a)) return raise_with(vm, 3, EXN_SUBSCRIPT);
    obj_set_real(a, (uint64_t)i, val_real(ARG(0)));
    return ret(vm, 3, mk_unit());
}
static int p_reals_blit(VM *vm) {
    Obj *src = check_obj(vm, ARG(4), K_REALS, "reals_blit"), *dst = check_obj(vm, ARG(2), K_REALS, "reals_blit");
    check_tag(vm, ARG(3), T_INT, "reals_blit"); check_tag(vm, ARG(1), T_INT, "reals_blit"); check_tag(vm, ARG(0), T_INT, "reals_blit");
    int64_t si = val_imm(ARG(3)), di = val_imm(ARG(1)), n = val_imm(ARG(0));
    if (!run_ok(si, n, src) || !run_ok(di, n, dst)) return raise_with(vm, 5, EXN_SUBSCRIPT);
    if (n) memmove(obj_bytes(dst) + 8 * (size_t)di, obj_bytes(src) + 8 * (size_t)si, (size_t)n * 8);
    return ret(vm, 5, mk_unit());
}

/* ================================================================ the terminal of a line editor
   (Terminal; docs/plans/repl.md, D4 and D5; sys.h) */
static int p_term_size(VM *vm) {
    INT1("term_size");
    int cols = 0, rows = 0;
    int64_t out[2];
    if (sys_term_size((int)x, &cols, &rows) != 0) return push_int_list(vm, NULL, 0, 1);
    out[0] = cols;
    out[1] = rows;
    return push_int_list(vm, out, 2, 1);
}
static int p_term_resizes(VM *vm) { return ret(vm, 1, mk_int(sys_term_resizes())); }
static int p_term_enter(VM *vm) {
    check_tag(vm, ARG(3), T_INT, "term_enter");
    check_tag(vm, ARG(2), T_INT, "term_enter");
    Obj *undo = check_obj(vm, ARG(1), K_STRING, "term_enter");
    check_tag(vm, ARG(0), T_INT, "term_enter");
    char bytes[TERM_UNDO];
    int64_t in = val_imm(ARG(3)), out = val_imm(ARG(2)), quiet = val_imm(ARG(0)) != 0, n = (int64_t)obj_length(undo);
    memcpy(bytes, obj_bytes(undo), (size_t)(n < TERM_UNDO ? n : TERM_UNDO));   /* (more is refused) */
    int w, r = -1, drained = tty_drained(vm, PRIM_term_enter, (int)in, &w);
    if (w) return w;
    if (drained >= 0) IN_C_LONG(vm, r = sys_term_enter((int)in, (int)out, bytes, n, (int)quiet, drained));
    return ret(vm, 4, mk_int(r));
}
/* An interrupt that comes while a helper writes what undoes the program's
   modes and waits for it to be out: the terminal is put back at once, and then
   it is raised */
typedef struct { int in, out; int64_t n; char undo[TERM_UNDO]; } Leaving;
static int64_t call_undo(void *data, int64_t room) {
    const Leaving *l = data;
    (void)room;
    return sys_term_undo(l->in, l->out, l->undo, l->n, io_cut()) == 0 ? 0 : -(int64_t)errno;
}
static void drop_undo(int64_t result, void *data, int64_t room) {
    (void)data; (void)room;
    if (result < 0) (void)sys_term_leave(TERM_AT_ONCE);
}
static int p_term_leave(VM *vm) {
    IoOp *op = fiber_answer(vm);
    Leaving l;
    int r, how = TERM_WAITS;
    if (!op && fiber_may_wait(vm) && sys_term_leaving(&l.in, &l.out, l.undo, &l.n)) {
        int waits;
        IN_C_LONG(vm, waits = sys_tty_waits(l.in));
        if (waits) {
            op = fiber_op(vm, IO_CALL, (int64_t)sizeof l);
            memcpy(op->data, &l, sizeof l);
            op->h = l.in;
            op->call = call_undo;
            op->drop = drop_undo;
            op->how = IO_CUT | IO_LONG;
            int w = fiber_waits(vm, PRIM_term_leave, op);
            if (w) return w;
        }
    }
    if (op) { (void)helped(vm, op); how = TERM_WRITTEN; }
    IN_C_LONG(vm, r = sys_term_leave(how));
    return ret(vm, 1, mk_int(r));
}
/* SOME "" for nothing in the time; NONE at the end or on failure; the
   user's interrupt raised where it ended the wait, as read_fd does */
static int p_term_read(VM *vm) {
    check_tag(vm, ARG(2), T_INT, "term_read");
    check_tag(vm, ARG(1), T_INT, "term_read");
    check_tag(vm, ARG(0), T_INT, "term_read");
    int64_t n = val_imm(ARG(1));
    if (n < 0 || n > MAX_STRING) return raise_with(vm, 3, EXN_SIZE);
    char *buf = read_buffer(&n);
    if (!buf) return raise_with(vm, 3, EXN_SIZE);
    int64_t fd = val_imm(ARG(2)), ms = val_imm(ARG(0)), got = 0;
    IoOp *op = fiber_answer(vm);
    if (n && ms != 0 && fiber_may_wait(vm)) {
        /* The fiber waits for a key or for another size of the window, until
           the time, which its argument is from the first call on, and then
           looks. What is only found by looking is looked for now and then */
        enum { NOW_AND_THEN = 50000000 };
        int64_t now = sys_clock_ns();
        if (!fiber_came(vm)) ARG(0) = mk_int(ms = ms < 0 || ms >= (TIME_NEVER - now) / 1000000 ? -1 : now / 1000 + 1000 * ms);
        int64_t until = ms < 0 ? TIME_NEVER : 1000 * ms;
        int closed = op && op->result == -EBADF;   /* (its number may be another file's by now) */
        io_op_free(op);
        for (;;) {
            if (closed) { sys_set_errno(EBADF); got = -1; break; }
            IN_C_LONG(vm, got = sys_term_read((int)fd, buf, n, 0, NULL));
            if (got != 0 || (now = sys_clock_ns()) >= until) break;
            int hs[2] = {(int)fd, sys_term_resize_fd()}, evs[2] = {NET_EV_READ, NET_EV_READ};
            int w = fiber_waits_any(vm, PRIM_term_read, hs, evs, hs[1] < 0 ? 1 : 2,
                                    hs[1] == -2 && until - now > NOW_AND_THEN ? now + NOW_AND_THEN : until);
            if (w) { free(buf); return w; }
        }
        if (got == TERM_RESIZED) got = 0;
    } else {
        const volatile int *flag = fiber_rests(vm, 1);
        if (n) IN_C_LONG(vm, got = sys_term_read((int)fd, buf, n, ms, flag));
        (void)fiber_rests(vm, 0);
        if (got == TERM_RESIZED) got = 0;
    }
    if (got == 0 && wait_cut(vm)) {
        free(buf);
        vm->sp -= 3;
        return vm_interrupt(vm);
    }
    if (got < 0) {
        free(buf);
        if (got == -2) sys_set_errno(0);
        return ret(vm, 3, mk_con0(0));
    }
    /* what was typed and the heap cannot hold is lost */
    Obj *str = read_string(vm, buf, (size_t)got);
    if (!str) return raise_with(vm, 3, EXN_SIZE);
    return ret(vm, 3, mk_some(vm, mk_ptr(str)));
}

/* ================================================================ what a test runner needs (docs/plans/unit-testing.md, M2) */
static int p_rt_clock_ns(VM *vm) { return ret(vm, 1, mk_int(sys_clock_ns())); }
/* the machine is read when it is first asked of, and what the process may
   use of it is then what it was */
static int p_rt_processors(VM *vm) {
    if (vm->shared->processors <= 0) {
        files_flush(vm);   /* where C has no memory the reading ends the process itself (topo_room) */
        vm->shared->processors = topo_processors_now(vm->shared->processors == PROCESSORS_CORES);
    }
    return ret(vm, 1, mk_int(vm->shared->processors));
}

/* rt_max_length n: the longest object of elements of n bytes each the heap
   makes (LONGEST, runtime/gc/gc.h), which the Basis's maxLen and maxSize
   are; 0 for an n below 1 */
static int p_rt_max_length(VM *vm) {
    INT1("rt_max_length");
    return ret(vm, 1, mk_int(x < 1 ? 0 : LONGEST((uint64_t)x)));
}

/* the ints of a list of at most n, into out; its length, or -1 */
static int int64_list(Value l, int64_t *out, int n) {
    int64_t len = list_length(l);
    if (len < 0 || len > n) return -1;
    for (int i = 0; i < (int)len; i++) {
        Value head = list_head(l);
        if (!val_is(head, T_INT)) return -1;
        out[i] = val_imm(head);
        l = list_tail(l);
    }
    return (int)len;
}

/* proc_spawn (path, args, env, flags, fds, dir, limits) */
static int p_proc_spawn(VM *vm) {
    check_tag(vm, ARG(3), T_INT, "proc_spawn");
    int32_t given[3];
    int64_t limits[4];
    if (int_list(ARG(2), given, 3) != 3) vm_fatal(vm, "primitive proc_spawn: malformed descriptors");
    if (int64_list(ARG(0), limits, 4) != 4) vm_fatal(vm, "primitive proc_spawn: malformed limits");
    int64_t flags = val_imm(ARG(3));
    if (nul_in(vm, 6, "proc_spawn") || nul_among(vm, 5, "proc_spawn") || ((flags & 2) && nul_among(vm, 4, "proc_spawn")) || nul_in(vm, 1, "proc_spawn"))
        return ret(vm, 7, mk_int(-1));
    int w = files_first(vm, PRIM_proc_spawn, FILES_STANDARD);
    if (w) return w;
    char *path = c_string(vm, ARG(6), "proc_spawn");
    char **argv = string_array(vm, ARG(5), "proc_spawn", NULL);
    char **envp = (flags & 2) ? string_array(vm, ARG(4), "proc_spawn", NULL) : NULL;
    char *dir = c_string(vm, ARG(1), "proc_spawn");
    int fds[3] = { given[0], given[1], given[2] };
    int64_t pid;
    IN_C_LONG(vm, pid = sys_spawn_with(path, argv, envp, (int)(flags & 1), fds, dir[0] ? dir : NULL, (int)((flags >> 2) & 1), (int)((flags >> 3) & 1), limits));
    free(path);
    free(dir);
    free_array(argv);
    free_array(envp);
    return ret(vm, 7, mk_int(pid));
}

static int p_proc_wait(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "proc_wait");
    check_tag(vm, ARG(0), T_INT, "proc_wait");
    int64_t pid = val_imm(ARG(1)), out[6];
    int flags = (int)val_imm(ARG(0)), untold = child_untold(vm), ok;
    if (!fiber_may_wait(vm) || (flags & 1)) IN_C_LONG(vm, ok = sys_wait_usage(pid, flags, out));
    else for (;;) {
        out[0] = 0;
        ok = sys_wait_usage(pid, flags | 1, out);
        if (ok != 0 || out[0] != 0) break;
        int r = child_waits(vm, PRIM_proc_wait, pid, 0, &untold);
        if (r) return r;
    }
    return push_int_list(vm, out, ok == 0 ? 6 : 0, 2);
}

static int p_proc_kill(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "proc_kill");
    check_tag(vm, ARG(0), T_INT, "proc_kill");
    return ret(vm, 2, mk_int(sys_kill_group(val_imm(ARG(1)), (int)val_imm(ARG(0)))));
}

/* Packed storage for the SML IntInf kernels. These functions only change
   the digit encoding; signs and all arithmetic stay in the library. The
   width is explicit so the host adapter can use 15-bit digits on a narrow
   int. No native limb width or byte order is part of the representation. */
static unsigned intinf_width(VM *vm, Value v, const char *name) {
    check_tag(vm, v, T_INT, name);
    int64_t width = val_int(v);
    if (width != 15 && width != 30) vm_fatal(vm, "primitive %s: invalid limb width", name);
    return (unsigned)width;
}
static int p_intinf_unpack(VM *vm) {
    Obj *s = check_obj(vm, ARG(1), K_STRING, "intinf_unpack");
    unsigned width = intinf_width(vm, ARG(0), "intinf_unpack");
    uint64_t len = obj_length(s);
    uint64_t count = ((uint64_t)len * 8 + width - 1) / width;
    /* past Array.maxLen, or what the heap cannot hold: Size */
    Obj *a = count > (uint64_t)LONGEST_WORDS ? NULL : vm_try_alloc(vm, K_ARRAY, 0, count);
    if (!a) return raise_with(vm, 2, EXN_SIZE);
    s = val_ptr(ARG(1)); /* allocation may have moved the input */
    const unsigned char *p = (const unsigned char *)obj_bytes(s);
    uint64_t acc = 0, mask = (UINT64_C(1) << width) - 1;
    unsigned bits = 0;
    uint64_t at = 0;
    for (uint64_t i = 0; i < len; i++) {
        acc |= (uint64_t)p[i] << bits;
        bits += 8;
        if (bits >= width) {
            /* Digits fit an immediate even under RUNE_INT64: no allocation. */
            obj_fill_field(a, at++, mk_int((int64_t)(acc & mask)));
            acc >>= width;
            bits -= width;
        }
    }
    if (bits) obj_fill_field(a, at++, mk_int((int64_t)acc));
    if (at != count) vm_fatal(vm, "primitive intinf_unpack: internal length mismatch");
    return ret(vm, 2, mk_ptr(a));
}
static int p_intinf_pack(VM *vm) {
    Obj *a = check_obj(vm, ARG(2), K_ARRAY, "intinf_pack");
    check_tag(vm, ARG(1), T_INT, "intinf_pack");
    unsigned width = intinf_width(vm, ARG(0), "intinf_pack");
    int64_t requested = val_int(ARG(1));
    if (requested < 0 || past_end((uint64_t)requested, a))
        vm_fatal(vm, "primitive intinf_pack: invalid limb count");
    uint64_t n = (uint64_t)requested;
    uint64_t base = UINT64_C(1) << width;
    for (uint64_t i = 0; i < n; i++) {
        Value d = obj_field(a, i);
        check_tag(vm, d, T_INT, "intinf_pack");
        if (val_int(d) < 0 || (uint64_t)val_int(d) >= base)
            vm_fatal(vm, "primitive intinf_pack: invalid limb");
    }
    while (n && val_int(obj_field(a, n - 1)) == 0) n--;
    unsigned top_bits = 0;
    if (n) {
        uint64_t top = (uint64_t)val_int(obj_field(a, n - 1));
        while (top) { top_bits++; top >>= 1; }
    }
    uint64_t length = n ? (((uint64_t)n - 1) * width + top_bits + 7) / 8 : 0;
    Obj *s = length > (uint64_t)MAX_STRING ? NULL : vm_try_alloc(vm, K_STRING, 0, length);
    if (!s) return raise_with(vm, 3, EXN_SIZE);
    a = val_ptr(ARG(2)); /* allocation may have moved the input */
    unsigned char *p = (unsigned char *)obj_bytes(s);
    uint64_t acc = 0;
    unsigned bits = 0;
    uint64_t at = 0;
    for (uint64_t i = 0; i < n; i++) {
        acc |= (uint64_t)val_int(obj_field(a, i)) << bits;
        bits += width;
        while (bits >= 8) {
            if (at < length) p[at++] = (unsigned char)acc;
            acc >>= 8;
            bits -= 8;
        }
    }
    if (at < length) p[at++] = (unsigned char)acc;
    if (at != length) vm_fatal(vm, "primitive intinf_pack: internal length mismatch");
    return ret(vm, 3, mk_ptr(s));
}

/* The SML layer owns exceptions, normalization, and backend dispatch. */
static int intinf_boolean(VM *vm, Value v) {
    if (!val_is(v, T_CON0) || val_imm(v) < 0 || val_imm(v) > 1)
        vm_fatal(vm, "intinf primitive: invalid boolean");
    return (int)val_imm(v);
}
static void intinf_unit(VM *vm, Value v) {
    if (!val_is(v, T_UNIT) || val_imm(v) != 0)
        vm_fatal(vm, "intinf primitive: expected unit");
}
static int p_intinf_gmp_available(VM *vm) {
    intinf_unit(vm, ARG(0));
    return ret(vm, 1, mk_bool(vm_intinf_available(vm)));
}
static int p_intinf_max_bits(VM *vm) {
    intinf_unit(vm, ARG(0));
    return ret(vm, 1, mk_int((int64_t)vm_intinf_max_bits(vm)));
}
static int p_intinf_check_bits(VM *vm) {
    check_tag(vm, ARG(0), T_INT, "intinf_check_bits");
    int64_t bits = val_int(ARG(0));
    if (bits < 0) vm_fatal(vm, "intinf primitive: negative bit count");
    if (!vm_intinf_within(vm, (uint64_t)bits)) return raise_with(vm, 1, EXN_SIZE);
    return ret(vm, 1, mk_unit());
}
/* The GMP primitives raise Size where a number they are given or would
   make passes --intinf-max-bits (runtime/intinf.h), before GMP is asked
   anything or, for a result whose size GMP alone knows, before it is made. */
static int p_intinf_binary(VM *vm) {
    check_tag(vm, ARG(4), T_INT, "intinf_binary");
    int64_t op = val_int(ARG(4));
    if (op < 0 || op > 5) vm_fatal(vm, "intinf primitive: invalid operation");
    int na = intinf_boolean(vm, ARG(3)), nb = intinf_boolean(vm, ARG(1));
    Value v;
    if (!vm_intinf_binary(vm, (unsigned)op, na, ARG(2), nb, ARG(0), &v)) return raise_with(vm, 5, EXN_SIZE);
    return ret(vm, 5, v);
}
static int p_intinf_divmod(VM *vm) {
    int floor = intinf_boolean(vm, ARG(4));
    int na = intinf_boolean(vm, ARG(3)), nb = intinf_boolean(vm, ARG(1));
    Obj *divisor = check_obj(vm, ARG(0), K_STRING, "intinf_divmod");
    if (obj_len(divisor) == 0) {
        if (vm_intinf_validate(vm, ARG(2), na) < 0 || vm_intinf_validate(vm, ARG(0), nb) < 0)
            return raise_with(vm, 5, EXN_SIZE);
        return raise_with(vm, 5, EXN_DIV);
    }
    /* The nonzero path validates both operands in the shared binding. */
    Value v;
    if (!vm_intinf_divmod(vm, floor, na, ARG(2), nb, ARG(0), &v)) return raise_with(vm, 5, EXN_SIZE);
    return ret(vm, 5, v);
}
static int p_intinf_shift(VM *vm) {
    int left = intinf_boolean(vm, ARG(3)), neg = intinf_boolean(vm, ARG(2));
    check_tag(vm, ARG(0), T_WORD, "intinf_shift");
    Value v;
    if (!vm_intinf_shift(vm, left, neg, ARG(1), val_word(ARG(0)), &v)) return raise_with(vm, 4, EXN_SIZE);
    return ret(vm, 4, v);
}
static int p_intinf_power(VM *vm) {
    int neg = intinf_boolean(vm, ARG(2));
    check_tag(vm, ARG(0), T_INT, "intinf_power");
    int64_t exponent = val_int(ARG(0));
    if (exponent < 0) vm_fatal(vm, "intinf primitive: negative exponent");
    Value v;
    if (!vm_intinf_power(vm, neg, ARG(1), (uint64_t)exponent, &v)) return raise_with(vm, 3, EXN_SIZE);
    return ret(vm, 3, v);
}
static int p_intinf_decimal(VM *vm) {
    Value v;
    if (!vm_intinf_decimal(vm, ARG(0), &v)) return raise_with(vm, 1, EXN_SIZE);
    return ret(vm, 1, v);
}

/* IntInf.int (haskell98 M31, D20 D): an immediate where the number fits
   63 bits, else a pair of its sign and magnitude (runtime/intinf.h). Two
   immediates are worked on here, as runtime/register/fastprim.h and the
   JIT do in line; the rest is runtime/intinf.c's. A primitive that would
   make a number past --intinf-max-bits, or computes with one, raises Size
   before it has made anything; the comparisons read a number's form alone
   and raise nothing. */
static int intinf_arith(VM *vm, unsigned op, const char *name) {
    Value x = ARG(1), y = ARG(0);
    if (val_is_imm(x) && val_is_imm(y)) {
        int64_t a = val_imm(x), b = val_imm(y), r;
        switch (op) {
        case INTINF_ADD: if (!add_ov64(a, b, &r) && int_fits(r)) return ret(vm, 2, mk_imm(r)); break;
        case INTINF_SUB: if (!sub_ov64(a, b, &r) && int_fits(r)) return ret(vm, 2, mk_imm(r)); break;
        case INTINF_MUL: if (!mul_ov64(a, b, &r) && int_fits(r)) return ret(vm, 2, mk_imm(r)); break;
        default:
            if (b == 0) return raise_with(vm, 2, EXN_DIV);
            if (b != -1) {
                int64_t q = a / b, m = a % b;
                if ((op == INTINF_DIV || op == INTINF_MOD) && m != 0 && ((m < 0) != (b < 0))) { q -= 1; m += b; }
                return ret(vm, 2, mk_imm(op == INTINF_QUOT || op == INTINF_DIV ? q : m));
            }
        }
    } else if (op != INTINF_ADD && op != INTINF_SUB && op != INTINF_MUL) {
        int zero = vm_intinf_is_zero(vm, y, name);
        if (zero == INTINF_REFUSED) return raise_with(vm, 2, EXN_SIZE);
        if (zero) {
            if (vm_intinf_check_value(vm, x, 1, name) == INTINF_REFUSED) return raise_with(vm, 2, EXN_SIZE);
            return raise_with(vm, 2, EXN_DIV);
        }
    }
    Value v;
    if (!vm_intinf_arith(vm, op, x, y, name, &v)) return raise_with(vm, 2, EXN_SIZE);
    return ret(vm, 2, v);
}
static int p_intinf_add(VM *vm) { return intinf_arith(vm, INTINF_ADD, "intinf_add"); }
static int p_intinf_sub(VM *vm) { return intinf_arith(vm, INTINF_SUB, "intinf_sub"); }
static int p_intinf_mul(VM *vm) { return intinf_arith(vm, INTINF_MUL, "intinf_mul"); }
static int p_intinf_div(VM *vm) { return intinf_arith(vm, INTINF_DIV, "intinf_div"); }
static int p_intinf_mod(VM *vm) { return intinf_arith(vm, INTINF_MOD, "intinf_mod"); }
static int p_intinf_quot(VM *vm) { return intinf_arith(vm, INTINF_QUOT, "intinf_quot"); }
static int p_intinf_rem(VM *vm) { return intinf_arith(vm, INTINF_REM, "intinf_rem"); }
static int p_intinf_neg(VM *vm) {
    Value v;
    if (!vm_intinf_negate(vm, ARG(0), "intinf_neg", &v)) return raise_with(vm, 1, EXN_SIZE);
    return ret(vm, 1, v);
}
static int p_intinf_lt(VM *vm) { return ret(vm, 2, mk_bool(vm_intinf_compare(vm, ARG(1), ARG(0), "intinf_lt") < 0)); }
static int p_intinf_le(VM *vm) { return ret(vm, 2, mk_bool(vm_intinf_compare(vm, ARG(1), ARG(0), "intinf_le") <= 0)); }
static int p_intinf_gt(VM *vm) { return ret(vm, 2, mk_bool(vm_intinf_compare(vm, ARG(1), ARG(0), "intinf_gt") > 0)); }
static int p_intinf_ge(VM *vm) { return ret(vm, 2, mk_bool(vm_intinf_compare(vm, ARG(1), ARG(0), "intinf_ge") >= 0)); }
static int p_intinf_order(VM *vm) { return ret(vm, 2, mk_con0(1 + vm_intinf_compare(vm, ARG(1), ARG(0), "intinf_order"))); }
/* an int as itself where it is an immediate; under RUNE_INT64 one past 63
   bits is a box, whose number is a large IntInf.int */
static int p_intinf_from_int(VM *vm) {
    check_tag(vm, ARG(0), T_INT, "intinf_from_int");
    if (val_is_imm(ARG(0))) return ret(vm, 1, ARG(0));
    Value v;
    if (!vm_intinf_of_int64(vm, val_int(ARG(0)), &v)) return raise_with(vm, 1, EXN_SIZE);
    return ret(vm, 1, v);
}
static int p_intinf_to_int(VM *vm) {
    int64_t i;
    int fits = vm_intinf_to_int64(vm, ARG(0), &i, "intinf_to_int");
    if (fits == INTINF_REFUSED) return raise_with(vm, 1, EXN_SIZE);
    if (!fits || !int_fits_lang(i)) return raise_with(vm, 1, EXN_OVERFLOW);
    return ret(vm, 1, mk_int(i));
}
/* modulo the int's bits (the haskell2010 roadmap's D21): Haskell's
   fromInteger at Int */
static int p_intinf_to_int_wrap(VM *vm) { return ret(vm, 1, mk_int(int_wrap(vm_intinf_low64(vm, ARG(0), "intinf_to_int_wrap")))); }
static int p_intinf_is_small(VM *vm) { return ret(vm, 1, mk_bool(vm_intinf_check_value(vm, ARG(0), 0, "intinf_is_small"))); }
/* (negative, magnitude): a large value's own pair, or one made of an immediate */
static int p_intinf_parts(VM *vm) {
    int small = vm_intinf_check_value(vm, ARG(0), 1, "intinf_parts");
    if (small == INTINF_REFUSED) return raise_with(vm, 1, EXN_SIZE);
    if (!small) return ret(vm, 1, ARG(0));
    int64_t i = val_imm(ARG(0));
    vm_push(vm, vm_intinf_magnitude_of_small(vm, i));
    Obj *pair = vm_alloc_fields(vm, K_TUPLE, 0, 2);
    obj_fill_field(pair, 0, mk_bool(i < 0));
    obj_fill_field(pair, 1, vm_pop(vm));
    return ret(vm, 1, mk_ptr(pair));
}
static int p_intinf_make(VM *vm) {
    int neg = intinf_boolean(vm, ARG(1));
    int64_t small;
    int fits = vm_intinf_fits(vm, neg, ARG(0), &small, "intinf_make");
    if (fits == INTINF_REFUSED) return raise_with(vm, 2, EXN_SIZE);
    if (fits) return ret(vm, 2, mk_imm(small));
    Obj *pair = vm_alloc_fields(vm, K_TUPLE, 0, 2);
    obj_fill_field(pair, 0, mk_bool(neg));
    obj_fill_field(pair, 1, ARG(0));   /* the magnitude, rooted as an argument across the allocation */
    return ret(vm, 2, mk_ptr(pair));
}

/* Pseudo-terminal ownership stays in the system layer; SML gets only a
   session token and borrowed descriptors, and reaps its ordinary child. */
static int p_pty_spawn(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "pty_spawn");
    check_tag(vm, ARG(0), T_INT, "pty_spawn");
    if (nul_in(vm, 5, "pty_spawn") || nul_among(vm, 4, "pty_spawn") || nul_among(vm, 3, "pty_spawn") || nul_in(vm, 2, "pty_spawn")) return push_int_list(vm, NULL, 0, 6);
    char *path = c_string(vm, ARG(5), "pty_spawn");
    char **argv = string_array(vm, ARG(4), "pty_spawn", NULL);
    char **envp = string_array(vm, ARG(3), "pty_spawn", NULL);
    char *dir = c_string(vm, ARG(2), "pty_spawn");
    int64_t columns = val_imm(ARG(1)), rows = val_imm(ARG(0));
    int out[3];
    int64_t pid;
    IN_C_LONG(vm, pid = sys_pty_spawn(path, argv, envp, dir[0] ? dir : NULL,
                                      columns > 0 && columns <= 32767 ? (int)columns : 0,
                                      rows > 0 && rows <= 32767 ? (int)rows : 0, out));
    free(path); free_array(argv); free_array(envp); free(dir);
    int64_t values[4];
    if (pid >= 0) { values[0] = pid; values[1] = out[2]; values[2] = out[0]; values[3] = out[1]; }
    return push_int_list(vm, values, pid < 0 ? 0 : 4, 6);
}
static int p_pty_resize(VM *vm) {
    check_tag(vm, ARG(2), T_INT, "pty_resize");
    check_tag(vm, ARG(1), T_INT, "pty_resize");
    check_tag(vm, ARG(0), T_INT, "pty_resize");
    int64_t token = val_imm(ARG(2)), columns = val_imm(ARG(1)), rows = val_imm(ARG(0));
    int ok = sys_pty_resize(token >= 0 && token <= INT_MAX ? (int)token : -1,
                           columns > 0 && columns <= 32767 ? (int)columns : 0,
                           rows > 0 && rows <= 32767 ? (int)rows : 0);
    return ret(vm, 3, mk_int(ok));
}
static int p_pty_close(VM *vm) {
    INT1("pty_close");
    return ret(vm, 1, mk_int(sys_pty_close(x >= 0 && x <= INT_MAX ? (int)x : -1)));
}

/* Shared memory-mapped file regions stay in the system layer; SML gets an
   opaque non-negative integer token and bounds-checked data/atomic access. */
static int p_shm_map(VM *vm) {
    check_tag(vm, ARG(3), T_INT, "shm_map");
    check_tag(vm, ARG(2), T_INT, "shm_map");
    check_tag(vm, ARG(1), T_INT, "shm_map");
    check_tag(vm, ARG(0), T_CON0, "shm_map");
    int64_t fd64 = val_imm(ARG(3));
    int64_t off = val_imm(ARG(2));
    int64_t len = val_imm(ARG(1));
    int64_t writable = val_imm(ARG(0));
    if (writable < 0 || writable > 1) vm_fatal(vm, "primitive shm_map: invalid boolean");
    int fd = fd64 >= 0 && fd64 <= INT_MAX ? (int)fd64 : -1;
    int token = sys_shm_map(&vm->shared->shm, fd, off, len, (int)writable);
    return ret(vm, 4, mk_int(token));
}
static int p_shm_unmap(VM *vm) {
    check_tag(vm, ARG(0), T_INT, "shm_unmap");
    int64_t tok64 = val_imm(ARG(0));
    int tok = tok64 >= 0 && tok64 <= INT_MAX ? (int)tok64 : -1;
    return ret(vm, 1, mk_int(sys_shm_unmap(vm->shared->shm, tok)));
}
static int p_shm_read(VM *vm) {
    check_tag(vm, ARG(2), T_INT, "shm_read");
    check_tag(vm, ARG(1), T_INT, "shm_read");
    check_tag(vm, ARG(0), T_INT, "shm_read");
    int64_t tok64 = val_imm(ARG(2));
    int64_t off = val_imm(ARG(1));
    int64_t len = val_imm(ARG(0));
    if (len < 0 || (uint64_t)len > MAX_STRING) return raise_with(vm, 3, EXN_SIZE);
    int tok = tok64 >= 0 && tok64 <= INT_MAX ? (int)tok64 : -1;
    char *buf = malloc(len > 0 ? (size_t)len : 1);
    if (!buf) return raise_with(vm, 3, EXN_SIZE);
    int64_t n = sys_shm_read(vm->shared->shm, tok, off, buf, len);
    if (n < 0) {
        free(buf);
        return raise_with(vm, 3, EXN_SUBSCRIPT);
    }
    Obj *s = read_string(vm, buf, (size_t)n);
    if (!s) return raise_with(vm, 3, EXN_SIZE);
    return ret(vm, 3, mk_ptr(s));
}
static int p_shm_write(VM *vm) {
    check_tag(vm, ARG(2), T_INT, "shm_write");
    check_tag(vm, ARG(1), T_INT, "shm_write");
    Obj *s = check_obj(vm, ARG(0), K_STRING, "shm_write");
    int64_t tok64 = val_imm(ARG(2));
    int64_t off = val_imm(ARG(1));
    uint64_t len = obj_length(s);
    int tok = tok64 >= 0 && tok64 <= INT_MAX ? (int)tok64 : -1;
    if (len > (uint64_t)INT64_MAX) {
        sys_set_errno(EINVAL);
        return ret(vm, 3, mk_int(-1));
    }
    return ret(vm, 3, mk_int(sys_shm_write(vm->shared->shm, tok, off, obj_bytes(s), (int64_t)len)));
}
static int p_shm_load32(VM *vm) {
    check_tag(vm, ARG(1), T_INT, "shm_load32");
    check_tag(vm, ARG(0), T_INT, "shm_load32");
    int64_t tok64 = val_imm(ARG(1));
    int64_t off = val_imm(ARG(0));
    int tok = tok64 >= 0 && tok64 <= INT_MAX ? (int)tok64 : -1;
    uint32_t w = 0;
    if (sys_shm_load32(vm->shared->shm, tok, off, &w) < 0)
        return raise_with(vm, 2, (off < 0 || (off & 3) != 0) ? EXN_DOMAIN : EXN_SUBSCRIPT);
    return ret(vm, 2, mk_word((uint64_t)w));
}
static int p_shm_store32(VM *vm) {
    check_tag(vm, ARG(2), T_INT, "shm_store32");
    check_tag(vm, ARG(1), T_INT, "shm_store32");
    check_tag(vm, ARG(0), T_WORD, "shm_store32");
    int64_t tok64 = val_imm(ARG(2));
    int64_t off = val_imm(ARG(1));
    uint32_t w = (uint32_t)val_word(ARG(0));
    int tok = tok64 >= 0 && tok64 <= INT_MAX ? (int)tok64 : -1;
    return ret(vm, 3, mk_int(sys_shm_store32(vm->shared->shm, tok, off, w)));
}
static int p_shm_fence(VM *vm) {
    check_tag(vm, ARG(0), T_UNIT, "shm_fence");
    if (val_imm(ARG(0)) != 0) vm_fatal(vm, "primitive shm_fence: wrong argument type");
    sys_shm_fence();
    return ret(vm, 1, mk_unit());
}

/* ================================================================ networking (NetSys) */
/* lib/basis/netsys.sml; runtime/sys/sys.h, Networking; docs/plans/lib/net.md.
   Every call gives the system layer's r >= 0 or -e as it is. Data moves in
   place: a byte array's bytes are handed to the system for the length of a
   call that allocates nothing (docs/runtime.md, What C can hold), and the
   waits, which block, hold no pointer into the heap. */
static int net_int(VM *vm, Value v, const char *prim) {
    check_tag(vm, v, T_INT, prim);
    int64_t x = val_imm(v);
    return x < INT_MIN ? INT_MIN : x > INT_MAX ? INT_MAX : (int)x;
}
/* the run [i, i + n) of a byte array or a string, or NULL for Subscript */
static char *net_run(VM *vm, Value v, int kind, Value at, Value len, int64_t *n, const char *prim) {
    Obj *o = check_obj(vm, v, kind, prim);
    check_tag(vm, at, T_INT, prim);
    check_tag(vm, len, T_INT, prim);
    int64_t i = val_imm(at);
    *n = val_imm(len);
    if (!run_ok(i, *n, o)) return NULL;
    return obj_bytes(o) + i;
}
/* a byte array to write an address or a record into: its bytes, and its
   length in *cap */
static char *net_out(VM *vm, Value v, int *cap, const char *prim) {
    Obj *o = check_obj(vm, v, K_BYTES, prim);
    uint64_t n = obj_length(o);
    *cap = n > INT_MAX ? INT_MAX : (int)n;
    return obj_bytes(o);
}

static int p_net_socket(VM *vm) {
    int d = net_int(vm, ARG(3), "net_socket"), k = net_int(vm, ARG(2), "net_socket");
    int p = net_int(vm, ARG(1), "net_socket"), f = net_int(vm, ARG(0), "net_socket");
    return ret(vm, 4, mk_int(sys_net_socket(d, k, p, f)));
}
static int p_net_socketpair(VM *vm) {
    int d = net_int(vm, ARG(2), "net_socketpair"), k = net_int(vm, ARG(1), "net_socketpair");
    int f = net_int(vm, ARG(0), "net_socketpair");
    int fds[2];
    int r = sys_net_socketpair(d, k, f, fds);
    int64_t out[2] = { r < 0 ? r : fds[0], fds[1] };
    return push_int_list(vm, out, r < 0 ? 1 : 2, 3);
}
static int p_net_nonblocking(VM *vm) {
    int h = net_int(vm, ARG(1), "net_nonblocking"), on = net_int(vm, ARG(0), "net_nonblocking");
    return ret(vm, 2, mk_int(vm->io ? io_mode(vm->io, h, on) : sys_net_nonblocking(h, on)));
}
/* A call in place, where fibers may not wait, that gave -EAGAIN of a socket
   that waits for all that the program knows, but that the interface took the
   mode of for an accept or a connect (io_waits): 1 once the socket is ready,
   for the call to be made again -- by the primitive from its beginning, since
   the bytes it was made with may lie elsewhere after the wait (IN_C_LONG) */
static int net_again(VM *vm, int h, int events, int64_t r) {
    if (r != -EAGAIN || !vm->io || io_waits(vm->io, h) != 1) return 0;
    IN_C_LONG(vm, r = sys_net_wait(h, events, -1, NULL));
    return r >= 0;
}
/* The same before a call that would wait in place, of a function that C
   called back among several workers: the socket is waited for in C, and not in
   the call, whose bytes lie in the heap and which a stop would wait for. To be
   asked before the bytes are looked for */
static void net_ready(VM *vm, int h, int f, int events) {
    if (!worlds(vm) || !vm->callback_depth || (f & NET_MSG_DONTWAIT) || !socket_waits(vm, h)) return;
    int r;
    IN_C_LONG(vm, r = sys_net_wait(h, events, -1, NULL));
    (void)r;   /* (a socket in error: the call says which) */
}
/* A call that has no operation of its own is tried without waiting by a
   fiber that may wait, f being what the program gave it: *w is 0, and the
   flags to try with are given. Where the socket was closed while the fiber
   waited for it, or once it was ready and before the fiber ran again, its
   number may be another's by now, and *w is -EBADF. What
   the try gave, r, says net_tried: 0, the result; negative, the call is to
   be made again, by the primitive from its beginning (net_again); or what the
   primitive returns at once, which is called again once h is ready */
static int net_try(VM *vm, int f, int *w) {
    IoOp *op = fiber_answer(vm);
    *w = op && (op->ended == IO_CLOSED || (io_only_ready(op) && io_gone(op))) ? -EBADF : 0;
    fiber_op_free(vm, op);
    return fiber_may_wait(vm) ? f | NET_MSG_DONTWAIT : f;
}
static int net_tried(VM *vm, int prim, int h, int f, int events, int64_t r) {
    if (r != -EAGAIN || (f & NET_MSG_DONTWAIT)) return 0;
    if (!fiber_may_wait(vm)) return net_again(vm, h, events, r) ? -1 : 0;
    if (!socket_waits(vm, h)) return 0;
    IoOp *op = fiber_op(vm, IO_POLL, 0);
    op->h = h;
    op->events = events;
    op->how = IO_TRIED;
    int w = fiber_waits(vm, prim, op);
    if (w) return w;
    fiber_op_free(vm, op);
    return -1;
}
#define NET_ADDR_PRIM(name, call)                                                       \
    static int p_##name(VM *vm) {                                                       \
        int h = net_int(vm, ARG(1), #name);                                             \
        Obj *a = check_obj(vm, ARG(0), K_STRING, #name);                                \
        uint64_t n = obj_length(a);                                                     \
        return ret(vm, 2, mk_int(n > NET_ADDR_MAX ? -EINVAL : call(h, obj_bytes(a), (int)n))); \
    }
NET_ADDR_PRIM(net_bind, sys_net_bind)
static int p_net_connect(VM *vm) {
    int h = net_int(vm, ARG(1), "net_connect");
    Obj *a = check_obj(vm, ARG(0), K_STRING, "net_connect");
    uint64_t n = obj_length(a);
    IoOp *op = fiber_answer(vm);
    if (!op) {
        if (n > NET_ADDR_MAX) return ret(vm, 2, mk_int(-EINVAL));
        if (!fiber_may_wait(vm) || !socket_waits(vm, h)) return ret(vm, 2, mk_int(sys_net_connect(h, obj_bytes(a), (int)n)));
        op = fiber_op(vm, IO_CONNECT, 0);
        op->h = h;
        memcpy(op->addr, obj_bytes(a), (size_t)n);
        op->alen = (int)n;
        int r = fiber_waits(vm, PRIM_net_connect, op);
        if (r) return r;
    }
    int64_t r = op->result;
    io_op_free(op);
    return ret(vm, 2, mk_int(r));
}
static int p_net_listen(VM *vm) {
    int h = net_int(vm, ARG(1), "net_listen"), b = net_int(vm, ARG(0), "net_listen");
    return ret(vm, 2, mk_int(sys_net_listen(h, b)));
}
static int p_net_connect_result(VM *vm) { return ret(vm, 1, mk_int(sys_net_connect_result(net_int(vm, ARG(0), "net_connect_result")))); }
static int p_net_accept(VM *vm) {
    int h = net_int(vm, ARG(2), "net_accept"), f = net_int(vm, ARG(1), "net_accept"), cap;
    net_ready(vm, h, 0, NET_EV_READ);
again:;
    char *addr = net_out(vm, ARG(0), &cap, "net_accept");
    IoOp *op = fiber_answer(vm);
    int64_t r;
    if (cap < NET_ADDR_MAX) return raise_with(vm, 3, EXN_SUBSCRIPT);
    if (!op) {
        if (!fiber_may_wait(vm) || !socket_waits(vm, h)) {
            r = sys_net_accept(h, f, addr, cap);
            if (net_again(vm, h, NET_EV_READ, r)) goto again;
            return ret(vm, 3, mk_int(r));
        }
        op = fiber_op(vm, IO_ACCEPT, 0);
        op->h = h;
        op->flags = f & 1;
        int w = fiber_waits(vm, PRIM_net_accept, op);
        if (w) return w;
    }
    r = op->result;
    if (r >= 0) memcpy(addr, op->addr, NET_ADDR_MAX);
    io_op_free(op);
    return ret(vm, 3, mk_int(r));
}
static int p_net_recv(VM *vm) {
    int h = net_int(vm, ARG(4), "net_recv"), f = net_int(vm, ARG(0), "net_recv");
    int64_t n;
    net_ready(vm, h, f, NET_EV_READ);
again:;
    char *buf = net_run(vm, ARG(3), K_BYTES, ARG(2), ARG(1), &n, "net_recv");
    IoOp *op = fiber_answer(vm);
    int64_t r;
    if (!buf) return raise_with(vm, 5, EXN_SUBSCRIPT);
    int ready = 0;
came:
    if (op && io_only_ready(op)) {
        int gone = io_gone(op);
        fiber_op_free(vm, op);
        op = NULL;
        if (gone) return ret(vm, 5, mk_int(-EBADF));
        ready = 1;
    }
    if (!op) {
        if (!fiber_may_wait(vm) || (f & NET_MSG_DONTWAIT)) {
            r = sys_net_recv(h, buf, n, f);
            if (!(f & NET_MSG_DONTWAIT) && net_again(vm, h, NET_EV_READ, r)) goto again;
            return ret(vm, 5, mk_int(r));
        }
        /* one try, where the system has a call that does not wait and some
           bytes are enough */
        int try = (ready || sys_net_dontwait()) && !(f & NET_MSG_WAITALL);
        r = try ? sys_net_recv(h, buf, n, f | NET_MSG_DONTWAIT) : -EAGAIN;
        if (r != -EAGAIN) return ret(vm, 5, mk_int(r));
        if (!socket_waits(vm, h)) return ret(vm, 5, mk_int(try ? r : sys_net_recv(h, buf, n, f)));
        /* (into a large array itself; else by the call above once there are
           bytes, or into the system's buffer; one of all that is asked into
           a buffer) */
        op = fiber_op(vm, IO_RECV, 0);
        op->h = h;
        op->flags = f & ~NET_MSG_WAITALL;
        if ((op->pin = vm_hold(vm, val_ptr(ARG(3))))) op->data = buf; else op->room = n;
        op->n = n;
        op->how = (op->pin ? 0 : IO_LAZY) | (try ? IO_TRIED : 0) | (f & NET_MSG_WAITALL ? IO_ALL : op->pin ? 0 : IO_OR_READY);
        int w = fiber_waits(vm, PRIM_net_recv, op);
        if (w) return w;
        goto came;
    }
    r = op->moved > 0 ? op->moved : op->result;
    if (op->moved > 0 && !op->pin) memcpy(buf, op->data, (size_t)op->moved);
    fiber_op_free(vm, op);
    return ret(vm, 5, mk_int(r));
}
/* As a send in place it is over when all of a stream's bytes have gone, but
   on a socket that does not wait */
static int net_send_from(VM *vm, int kind, int self, const char *prim) {
    int h = net_int(vm, ARG(4), prim), f = net_int(vm, ARG(0), prim);
    int64_t n;
    net_ready(vm, h, f, NET_EV_WRITE);
again:;
    char *buf = net_run(vm, ARG(3), kind, ARG(2), ARG(1), &n, prim);
    IoOp *op = fiber_answer(vm);
    int64_t r;
    if (!buf) return raise_with(vm, 5, EXN_SUBSCRIPT);
    if (!op) {
        if (!fiber_may_wait(vm) || (f & NET_MSG_DONTWAIT)) {
            r = sys_net_send(h, buf, n, f);
            if (!(f & NET_MSG_DONTWAIT) && net_again(vm, h, NET_EV_WRITE, r)) goto again;
            return ret(vm, 5, mk_int(r));
        }
        int try = sys_net_dontwait();
        r = try ? sys_net_send(h, buf, n, f | NET_MSG_DONTWAIT) : -EAGAIN;
        if (r == n || (r < 0 && r != -EAGAIN)) return ret(vm, 5, mk_int(r));
        if (!socket_waits(vm, h)) return ret(vm, 5, mk_int(try ? r : sys_net_send(h, buf, n, f)));
        int64_t gone = r < 0 ? 0 : r;
        op = op_of(vm, IO_SEND, val_ptr(ARG(3)), buf + gone, n - gone);
        op->h = h;
        op->flags = f;
        op->how = IO_ALL | (try ? IO_TRIED : 0) | (gone ? IO_REST : 0);
        int w = fiber_waits(vm, self, op);
        if (w) return w;
    }
    int64_t gone = n - op->n + op->moved;
    r = gone > 0 ? gone : op->result;
    fiber_op_free(vm, op);
    return ret(vm, 5, mk_int(r));
}
static int p_net_send(VM *vm) { return net_send_from(vm, K_STRING, PRIM_net_send, "net_send"); }
static int p_net_send_bytes(VM *vm) { return net_send_from(vm, K_BYTES, PRIM_net_send_bytes, "net_send_bytes"); }

/* The pieces of a gather: a list of strings and the list of their runs,
   (offset, length) after one another. At most NET_PIECES; the arrays are
   malloc's, and point into the heap for a call that allocates nothing.
   0, -1 for Subscript. */
#define NET_PIECES 1024
static int net_pieces(VM *vm, Value strs, Value runs, const char ***bufs, int64_t **lens, int *count, const char *prim) {
    int64_t n = list_length(strs), m = list_length(runs);
    if (n < 0 || m < 0) vm_fatal(vm, "primitive %s: malformed list", prim);
    if (m != 2 * n || n > NET_PIECES) return -1;
    *bufs = malloc((size_t)(n ? n : 1) * sizeof **bufs);
    *lens = malloc((size_t)(n ? n : 1) * sizeof **lens);
    if (!*bufs || !*lens) vm_limit(vm, "out of memory");
    for (int i = 0; i < (int)n; i++) {
        Value s = list_head(strs), at = list_head(runs), len = list_head(list_tail(runs));
        int64_t k;
        char *p = net_run(vm, s, K_STRING, at, len, &k, prim);
        if (!p) { free(*bufs); free(*lens); return -1; }
        (*bufs)[i] = p;
        (*lens)[i] = k;
        strs = list_tail(strs);
        runs = list_tail(list_tail(runs));
    }
    *count = (int)n;
    return 0;
}
static int p_net_sendv(VM *vm) {
    int h = net_int(vm, ARG(3), "net_sendv"), f = net_int(vm, ARG(0), "net_sendv"), count;
    const char **bufs;
    int64_t *lens;
    net_ready(vm, h, f, NET_EV_WRITE);
again:;
    if (net_pieces(vm, ARG(2), ARG(1), &bufs, &lens, &count, "net_sendv") != 0) return raise_with(vm, 4, EXN_SUBSCRIPT);
    int w, g = net_try(vm, f, &w);
    int64_t r = w;
    if (!w) {
        r = sys_net_sendv(h, bufs, lens, count, g);
        w = net_tried(vm, PRIM_net_sendv, h, f, NET_EV_WRITE, r);
        if (w < 0) { free(bufs); free(lens); goto again; }
    }
    free(bufs);
    free(lens);
    return w > 0 ? w : ret(vm, 4, mk_int(r));
}
static int p_net_recvfrom(VM *vm) {
    int h = net_int(vm, ARG(5), "net_recvfrom"), f = net_int(vm, ARG(1), "net_recvfrom"), cap, alen = 0;
    int64_t n;
    net_ready(vm, h, f, NET_EV_READ);
again:;
    char *buf = net_run(vm, ARG(4), K_BYTES, ARG(3), ARG(2), &n, "net_recvfrom");
    char *addr = net_out(vm, ARG(0), &cap, "net_recvfrom");
    if (!buf || cap < NET_ADDR_MAX) return raise_with(vm, 6, EXN_SUBSCRIPT);
    int w, g = net_try(vm, f, &w);
    int64_t r = w;
    if (!w) {
        r = sys_net_recvfrom(h, buf, n, g, addr, cap, &alen);
        w = net_tried(vm, PRIM_net_recvfrom, h, f, NET_EV_READ, r);
        if (w < 0) goto again;
    }
    return w > 0 ? w : ret(vm, 6, mk_int(r));
}
/* A receive that makes its string of what came, so that a fiber that waits
   for it holds its operation and nothing else: with the source's address
   (net_recvfrom_vec), or without. n is the most that the caller takes, not
   what it asks of the heap. What failed says io_errno, which is 0 at the end */
static int recv_gives(VM *vm, int from, int64_t r, const char *buf, const char *addr, int alen) {
    vm->fiber->io_errno = r < 0 ? (int)-r : 0;
    size_t k = r < 0 ? 0 : (size_t)r;
    Obj *s = vm_try_alloc(vm, K_STRING, 0, k);
    if (!s) return raise_with(vm, 3, EXN_SIZE);   /* (what came is lost: a socket takes nothing back) */
    if (k) memcpy(obj_bytes(s), buf, k);
    if (!from) return ret(vm, 3, mk_ptr(s));
    vm_push(vm, mk_ptr(s));
    vm_push(vm, mk_ptr(vm_string_from(vm, addr, r < 0 ? 0 : (uint32_t)alen)));
    Obj *pair = vm_alloc_fields(vm, K_TUPLE, 0, 2);
    obj_fill_field(pair, 1, vm_pop(vm));
    obj_fill_field(pair, 0, vm_pop(vm));
    return ret(vm, 3, mk_ptr(pair));
}
/* The room for a receive of at most n bytes: above READ_FIRST, which holds
   any datagram of IP, as much as waits (FIONREAD). A stream may give fewer
   bytes than asked; a datagram's rest is lost, and one of a Unix socket may be
   longer, so that where none is there yet it is n */
static int64_t recv_room(int h, int from, int64_t n) {
    if (n <= READ_FIRST) return n;
    int64_t there = sys_net_getopt(h, NET_OPT_NREAD);
    if (from && there <= 0) return n;
    return there <= READ_FIRST ? READ_FIRST : there < n ? there : n;
}
static int recv_string(VM *vm, int from, int self, const char *prim, char *block, int64_t size) {
    int h = net_int(vm, ARG(2), prim), f = net_int(vm, ARG(0), prim) & ~NET_MSG_WAITALL;
    int64_t n = val_imm(ARG(1)), r;
    int waits = !(f & (NET_MSG_DONTWAIT | NET_MSG_OOB));   /* (none of urgent data does) */
    int may = waits && fiber_may_wait(vm), ready = 0, alen = 0;
    char addr[NET_ADDR_MAX];
    IoOp *op = fiber_answer(vm);
    for (;;) {
        if (op && !io_only_ready(op)) {
            /* the system had a buffer for what came; or it failed */
            int w = recv_gives(vm, from, op->moved > 0 ? op->moved : op->result, op->data, addr, 0);
            fiber_op_free(vm, op);
            return w;
        }
        if (op) {
            int gone = io_gone(op);
            fiber_op_free(vm, op);
            op = NULL;
            if (gone) return recv_gives(vm, from, -EBADF, NULL, addr, 0);
            ready = 1;
        }
        /* a fiber that may wait tries first, where the system has a call that
           does not wait: of a receive with an address it always has */
        int try = may && (from || ready || sys_net_dontwait());
        if (may && !try) r = -EAGAIN;
        else {
            int64_t want = recv_room(h, from, n);
            char *buf = want > size ? read_buffer(&want) : block;
            int g = try ? f | NET_MSG_DONTWAIT : f;
            if (!buf) return raise_with(vm, 3, EXN_SIZE);
            if (waits && !may)
                IN_C_LONG(vm, r = from ? sys_net_recvfrom(h, buf, want, g, addr, sizeof addr, &alen) : sys_net_recv(h, buf, want, g));
            else r = from ? sys_net_recvfrom(h, buf, want, g, addr, sizeof addr, &alen) : sys_net_recv(h, buf, want, g);
            int again = r == -EAGAIN && waits && (may ? socket_waits(vm, h) : net_again(vm, h, NET_EV_READ, r));
            int w = again ? 0 : recv_gives(vm, from, r, buf, addr, alen);
            if (buf != block) free(buf);
            if (!again) return w;
            if (!may) continue;
        }
        if (!try && !socket_waits(vm, h)) { may = waits = 0; continue; }   /* (the program's own mode: the call says) */
        op = fiber_op(vm, from ? IO_POLL : IO_RECV, 0);
        op->h = h;
        if (from) { op->events = NET_EV_READ; op->how = IO_TRIED; }
        else {
            op->flags = f;
            op->room = op->n = n < READ_FIRST ? n : READ_FIRST;
            op->how = IO_LAZY | IO_OR_READY | (try ? IO_TRIED : 0);
        }
        int w = fiber_waits(vm, self, op);
        if (w) return w;
    }
}
/* A few bytes are read into a block of C's stack that is a stream's chunk,
   and more into one that is READ_FIRST long: what is not used of a block is
   not touched either */
#if defined(__GNUC__)
__attribute__((noinline))
#endif
static int recv_much(VM *vm, int from, int self, const char *prim) {
    char block[READ_FIRST];
    return recv_string(vm, from, self, prim, block, sizeof block);
}
static int net_recv_string(VM *vm, int from, int self, const char *prim) {
    char block[4096];
    check_tag(vm, ARG(1), T_INT, prim);
    int64_t n = val_imm(ARG(1));
    if (n < 0 || n > MAX_STRING) return raise_with(vm, 3, EXN_SIZE);
    if (n > (int64_t)sizeof block) return recv_much(vm, from, self, prim);
    return recv_string(vm, from, self, prim, block, sizeof block);
}
static int p_net_recv_vec(VM *vm) { return net_recv_string(vm, 0, PRIM_net_recv_vec, "net_recv_vec"); }
static int p_net_recvfrom_vec(VM *vm) { return net_recv_string(vm, 1, PRIM_net_recvfrom_vec, "net_recvfrom_vec"); }
static int net_sendto_from(VM *vm, int kind, int self, const char *prim) {
    int h = net_int(vm, ARG(5), prim), f = net_int(vm, ARG(1), prim);
    int64_t n;
    net_ready(vm, h, f, NET_EV_WRITE);
again:;
    char *buf = net_run(vm, ARG(4), kind, ARG(3), ARG(2), &n, prim);
    Obj *a = check_obj(vm, ARG(0), K_STRING, prim);
    if (!buf) return raise_with(vm, 6, EXN_SUBSCRIPT);
    uint64_t an = obj_length(a);
    if (an > NET_ADDR_MAX) return ret(vm, 6, mk_int(-EINVAL));
    int w, g = net_try(vm, f, &w);
    int64_t r = w;
    if (!w) {
        r = sys_net_sendto(h, buf, n, g, obj_bytes(a), (int)an);
        w = net_tried(vm, self, h, f, NET_EV_WRITE, r);
        if (w < 0) goto again;
    }
    return w > 0 ? w : ret(vm, 6, mk_int(r));
}
static int p_net_sendto(VM *vm) { return net_sendto_from(vm, K_STRING, PRIM_net_sendto, "net_sendto"); }
static int p_net_sendto_bytes(VM *vm) { return net_sendto_from(vm, K_BYTES, PRIM_net_sendto_bytes, "net_sendto_bytes"); }
static int p_net_recvmsg(VM *vm) {
    int h = net_int(vm, ARG(5), "net_recvmsg"), f = net_int(vm, ARG(1), "net_recvmsg"), cap, mlen = 0;
    int64_t n;
    net_ready(vm, h, f, NET_EV_READ);
again:;
    char *buf = net_run(vm, ARG(4), K_BYTES, ARG(3), ARG(2), &n, "net_recvmsg");
    char *meta = net_out(vm, ARG(0), &cap, "net_recvmsg");
    if (!buf || cap < NET_ADDR_MAX + 2) return raise_with(vm, 6, EXN_SUBSCRIPT);
    int w, g = net_try(vm, f, &w);
    int64_t r = w;
    if (!w) {
        r = sys_net_recvmsg(h, buf, n, g, meta, cap, &mlen);
        w = net_tried(vm, PRIM_net_recvmsg, h, f, NET_EV_READ, r);
        if (w < 0) goto again;
    }
    return w > 0 ? w : ret(vm, 6, mk_int(r));
}
static int p_net_sendmsg(VM *vm) {
    int h = net_int(vm, ARG(4), "net_sendmsg"), f = net_int(vm, ARG(1), "net_sendmsg"), count;
    const char **bufs;
    int64_t *lens;
    net_ready(vm, h, f, NET_EV_WRITE);
again:;
    Obj *meta = check_obj(vm, ARG(0), K_STRING, "net_sendmsg");
    if (obj_length(meta) > 4096) return raise_with(vm, 5, EXN_SUBSCRIPT);
    if (net_pieces(vm, ARG(3), ARG(2), &bufs, &lens, &count, "net_sendmsg") != 0) return raise_with(vm, 5, EXN_SUBSCRIPT);
    int w, g = net_try(vm, f, &w);
    int64_t r = w;
    if (!w) {
        r = sys_net_sendmsg(h, bufs, lens, count, g, obj_bytes(meta), (int)obj_length(meta));
        w = net_tried(vm, PRIM_net_sendmsg, h, f, NET_EV_WRITE, r);
        if (w < 0) { free(bufs); free(lens); goto again; }
    }
    free(bufs);
    free(lens);
    return w > 0 ? w : ret(vm, 5, mk_int(r));
}
/* the runs of a batch, (offset, length) after one another, each in buf */
static int p_net_recvmmsg(VM *vm) {
    int h = net_int(vm, ARG(4), "net_recvmmsg"), f = net_int(vm, ARG(1), "net_recvmmsg"), cap;
    net_ready(vm, h, f, NET_EV_READ);
again:;
    Obj *buf = check_obj(vm, ARG(3), K_BYTES, "net_recvmmsg");
    char *meta = net_out(vm, ARG(0), &cap, "net_recvmmsg");
    int64_t m = list_length(ARG(2));
    if (m < 0) vm_fatal(vm, "primitive net_recvmmsg: malformed list");
    int count = (int)(m / 2);
    int64_t offs[64], lens[64];
    if (m % 2 != 0 || count < 1 || count > 64 || cap < count * (5 + NET_ADDR_MAX)) return raise_with(vm, 5, EXN_SUBSCRIPT);
    Value runs = ARG(2);
    for (int i = 0; i < count; i++) {
        Value at = list_head(runs), len = list_head(list_tail(runs));
        check_tag(vm, at, T_INT, "net_recvmmsg");
        check_tag(vm, len, T_INT, "net_recvmmsg");
        offs[i] = val_imm(at);
        lens[i] = val_imm(len);
        if (!run_ok(offs[i], lens[i], buf)) return raise_with(vm, 5, EXN_SUBSCRIPT);
        runs = list_tail(list_tail(runs));
    }
    int w, g = net_try(vm, f, &w);
    int64_t r = w;
    if (!w) {
        r = sys_net_recvmmsg(h, obj_bytes(buf), offs, lens, count, g, meta, cap);
        w = net_tried(vm, PRIM_net_recvmmsg, h, f, NET_EV_READ, r);
        if (w < 0) goto again;
    }
    return w > 0 ? w : ret(vm, 5, mk_int(r));
}
static int p_net_sendmmsg(VM *vm) {
    int h = net_int(vm, ARG(4), "net_sendmmsg"), f = net_int(vm, ARG(1), "net_sendmmsg"), count;
    const char **bufs;
    int64_t *lens;
    net_ready(vm, h, f, NET_EV_WRITE);
again:;
    if (net_pieces(vm, ARG(3), ARG(2), &bufs, &lens, &count, "net_sendmmsg") != 0) return raise_with(vm, 5, EXN_SUBSCRIPT);
    int64_t na = list_length(ARG(0));
    if (na != count || count < 1 || count > 64) { free(bufs); free(lens); return raise_with(vm, 5, EXN_SUBSCRIPT); }
    const char *addrs[64];
    int alens[64];
    Value l = ARG(0);
    for (int i = 0; i < count; i++) {
        Obj *a = check_obj(vm, list_head(l), K_STRING, "net_sendmmsg");
        uint64_t an = obj_length(a);
        if (an > NET_ADDR_MAX) { free(bufs); free(lens); return ret(vm, 5, mk_int(-EINVAL)); }
        addrs[i] = obj_bytes(a);
        alens[i] = (int)an;
        l = list_tail(l);
    }
    int w, g = net_try(vm, f, &w);
    int64_t r = w;
    if (!w) {
        r = sys_net_sendmmsg(h, bufs, lens, count, g, addrs, alens);
        w = net_tried(vm, PRIM_net_sendmmsg, h, f, NET_EV_WRITE, r);
        if (w < 0) { free(bufs); free(lens); goto again; }
    }
    free(bufs);
    free(lens);
    return w > 0 ? w : ret(vm, 5, mk_int(r));
}
static int p_net_shutdown(VM *vm) {
    int h = net_int(vm, ARG(1), "net_shutdown"), how = net_int(vm, ARG(0), "net_shutdown");
    return ret(vm, 2, mk_int(sys_net_shutdown(h, how)));
}
static int p_net_close(VM *vm) {
    int h = net_int(vm, ARG(0), "net_close");
    int64_t r;
    if (!fiber_close_known(vm, h, -1, &r)) IN_C_LONG(vm, r = sys_net_close(h));
    return ret(vm, 1, mk_int(r));
}
static int p_net_local(VM *vm) {
    int h = net_int(vm, ARG(1), "net_local"), cap;
    char *addr = net_out(vm, ARG(0), &cap, "net_local");
    if (cap < NET_ADDR_MAX) return raise_with(vm, 2, EXN_SUBSCRIPT);
    return ret(vm, 2, mk_int(sys_net_local(h, addr, cap)));
}
static int p_net_peer(VM *vm) {
    int h = net_int(vm, ARG(1), "net_peer"), cap;
    char *addr = net_out(vm, ARG(0), &cap, "net_peer");
    if (cap < NET_ADDR_MAX) return raise_with(vm, 2, EXN_SUBSCRIPT);
    return ret(vm, 2, mk_int(sys_net_peer(h, addr, cap)));
}
static int p_net_getopt(VM *vm) {
    int h = net_int(vm, ARG(1), "net_getopt"), opt = net_int(vm, ARG(0), "net_getopt");
    return ret(vm, 2, mk_int(sys_net_getopt(h, opt)));
}
static int p_net_setopt(VM *vm) {
    int h = net_int(vm, ARG(2), "net_setopt"), opt = net_int(vm, ARG(1), "net_setopt");
    check_tag(vm, ARG(0), T_INT, "net_setopt");
    return ret(vm, 3, mk_int(sys_net_setopt(h, opt, val_imm(ARG(0)))));
}
static int p_net_setopt_bytes(VM *vm) {
    int h = net_int(vm, ARG(2), "net_setopt_bytes"), opt = net_int(vm, ARG(1), "net_setopt_bytes");
    Obj *v = check_obj(vm, ARG(0), K_STRING, "net_setopt_bytes");
    if (obj_length(v) > 4096) return ret(vm, 3, mk_int(-EINVAL));
    return ret(vm, 3, mk_int(sys_net_setopt_bytes(h, opt, obj_bytes(v), (int)obj_length(v))));
}
static int p_net_getopt_bytes(VM *vm) {
    int h = net_int(vm, ARG(2), "net_getopt_bytes"), opt = net_int(vm, ARG(1), "net_getopt_bytes"), cap;
    char *out = net_out(vm, ARG(0), &cap, "net_getopt_bytes");
    return ret(vm, 3, mk_int(sys_net_getopt_bytes(h, opt, out, cap)));
}

/* A wait the user's interrupt ended raises it where the mask lets it, as a
   read of a terminal does (read_fd); else it goes on with the time left. */
static int p_net_wait(VM *vm) {
    int h = net_int(vm, ARG(2), "net_wait"), ev = net_int(vm, ARG(1), "net_wait");
    check_tag(vm, ARG(0), T_INT, "net_wait");
    int64_t us = val_imm(ARG(0)), start = sys_clock_ns();
    IoOp *op = fiber_answer(vm);
    if (!op && us != 0 && fiber_may_wait(vm)) {
        int r = sys_net_wait(h, ev, 0, NULL);
        if (r != 0) return ret(vm, 3, mk_int(r));
        op = fiber_op(vm, IO_POLL, 0);
        op->h = h;
        op->events = ev;
        op->how = IO_TRIED;
        if (us > 0 && us < (TIME_NEVER - start) / 1000) op->deadline = start + 1000 * us;
        r = fiber_waits(vm, PRIM_net_wait, op);
        if (r) return r;
    }
    if (op) {
        int64_t r = op->ended == IO_TIMED_OUT ? 0 : op->result;
        fiber_op_free(vm, op);
        return ret(vm, 3, mk_int(r));
    }
    for (;;) {
        int64_t left = wait_left(us, start);
        const volatile int *flag = wait_flag(vm);
        int r;
        IN_C_LONG(vm, r = sys_net_wait(h, ev, left, flag));
        if (r != -EINTR) return ret(vm, 3, mk_int(r));
        if (wait_cut(vm)) { vm->sp -= 3; return vm_interrupt(vm); }
    }
}
/* among several workers a thread that waits in place for a poller's sockets
   (a function that C called back) waits for the poller's own descriptor or a moment,
   and never by the poller, which another fiber may close meanwhile or give one
   more */
static void poller_looked(VM *vm, int p, int64_t left) {
    int h, ev, n = sys_net_poller_waits_for(p, &h, &ev, 1);
    const volatile int *flag = wait_flag(vm);
    if (left < 0 || left > 20000) left = 20000;
    if (n == 1) IN_C_LONG(vm, (void)sys_net_wait(h, ev, left, flag));
    else IN_C_LONG(vm, sys_time_sleep(left < 1000 ? left : 1000));
}
static int p_net_poller_new(VM *vm) { return ret(vm, 1, mk_int(sys_net_poller_new(net_int(vm, ARG(0), "net_poller_new")))); }
static int p_net_poller_ctl(VM *vm) {
    int p = net_int(vm, ARG(3), "net_poller_ctl"), h = net_int(vm, ARG(2), "net_poller_ctl");
    int ev = net_int(vm, ARG(1), "net_poller_ctl"), t = net_int(vm, ARG(0), "net_poller_ctl");
    int r = sys_net_poller_ctl(p, h, ev, t);
    /* one that is its sockets has others now: who waits for it waits for them */
    if (r == 0 && sys_net_poller_backend(p) > 0) fiber_asks_again(vm, PRIM_net_poller_wait, 2, ARG(3), ARG(3));
    return ret(vm, 4, mk_int(r));
}
static int p_net_poller_wait(VM *vm) {
    int p = net_int(vm, ARG(2), "net_poller_wait"), cap;
    check_tag(vm, ARG(0), T_INT, "net_poller_wait");
    int64_t us = val_imm(ARG(0)), start = sys_clock_ns();
    (void)net_out(vm, ARG(1), &cap, "net_poller_wait");
    IoOp *op = fiber_answer(vm);
    if (us != 0 && fiber_may_wait(vm)) {
        /* a fiber waits for what the poller waits for: where that is the
           sockets themselves, for those that it has now, and is called again
           where they become others or the poller is closed. Its last
           argument is from then on the time at which its wait is over, -1
           for none (one of 35 years) */
        if (!fiber_came(vm)) ARG(0) = mk_int(us < 0 || us >> 50 ? -1 : start + 1000 * us);
        int64_t until = val_imm(ARG(0)) < 0 ? TIME_NEVER : val_imm(ARG(0));
        io_op_free(op);
        vm->shared->sched.pollers = 1;
        for (;;) {
            int r = sys_net_poller_wait(p, obj_bytes(val_ptr(ARG(1))), cap, 0, NULL);
            if (r != 0 || (start = sys_clock_ns()) >= until) return ret(vm, 3, mk_int(r));
            int n = sys_net_poller_waits_for(p, NULL, NULL, 0), w;
            if (n <= 0) w = fiber_waits_for(vm, PRIM_net_poller_wait, until - start);
            else {
                int *hs = malloc((size_t)n * sizeof *hs), *evs = malloc((size_t)n * sizeof *evs);
                if (!hs || !evs) vm_limit(vm, "out of memory");
                (void)sys_net_poller_waits_for(p, hs, evs, n);
                w = fiber_waits_any(vm, PRIM_net_poller_wait, hs, evs, n, until);
                free(hs);
                free(evs);
            }
            if (w) return w;
        }
    }
    char *records = malloc((size_t)(cap > 0 ? cap : 1));
    if (!records) vm_limit(vm, "out of memory");
    for (;;) {
        /* the records are gathered outside the heap, which the wait must not
           hold a pointer into, and copied in after */
        int64_t left = wait_left(us, start);
        int r = sys_net_poller_wait(p, records, cap, worlds(vm) ? 0 : left, wait_flag(vm));
        if (r == 0 && left != 0 && worlds(vm)) {
            poller_looked(vm, p, left);
            if (!(vm_asked(vm->shared->workers) & 1)) continue;
            r = -EINTR;
        }
        if (r != -EINTR) {
            if (r > 0) memcpy(obj_bytes(val_ptr(ARG(1))), records, (size_t)r * 8);
            free(records);
            return ret(vm, 3, mk_int(r));
        }
        if (wait_cut(vm)) { free(records); vm->sp -= 3; return vm_interrupt(vm); }
    }
}
/* Whoever waits for it hears of it as of a socket's close, -EBADF: called
   again for no poller, since the number may be another's by then */
static int p_net_poller_close(VM *vm) {
    int fd, r = sys_net_poller_close(net_int(vm, ARG(0), "net_poller_close"), &fd);
    if (r == 0) fiber_asks_again(vm, PRIM_net_poller_wait, 2, ARG(0), mk_int(-1));
    if (fd >= 0) (void)fiber_close_fd(vm, fd);
    return ret(vm, 1, mk_int(r));
}
static int p_net_poller_backend(VM *vm) { return ret(vm, 1, mk_int(sys_net_poller_backend(net_int(vm, ARG(0), "net_poller_backend")))); }

/* an answer of the layer's, freed, as a string; a status of ENOMEM where
   there was none */
static int net_answer(VM *vm, char *answer, int n, int arity) {
    static const char no_memory[4] = { (char)0xff, (char)0xff, (char)0xff, (char)(-ENOMEM & 0xff) };
    Obj *s = answer ? vm_string_from(vm, answer, (uint32_t)n) : vm_string_from(vm, no_memory, 4);
    free(answer);
    return ret(vm, arity, mk_ptr(s));
}
/* argument i, a string, as a C string, NULL where it holds a NUL (no such name) */
static char *net_name(VM *vm, int i, const char *prim) { return nul_in(vm, i, prim) ? NULL : c_string(vm, ARG(i), prim); }
static int64_t asks_resolve(void *a, int64_t room) {
    Asked *q = a;
    (void)room;
    q->answer = sys_net_resolve(q->name, q->service, q->family, q->kind, q->flags, &q->n);
    return 0;
}
static int64_t asks_nameinfo(void *a, int64_t room) {
    Asked *q = a;
    (void)room;
    q->answer = sys_net_nameinfo(q->addr, q->an, q->flags, &q->n);
    return 0;
}
static int p_net_resolve(VM *vm) {
    static const char no_name[4] = { 0, 0, 0, 1 };
    IoOp *op = fiber_answer(vm);
    Asked here, *a = op ? (Asked *)(void *)op->data : &here;
    if (!op) {
        memset(a, 0, sizeof *a);
        a->name = net_name(vm, 4, "net_resolve");
        a->service = net_name(vm, 3, "net_resolve");
        a->family = net_int(vm, ARG(2), "net_resolve");
        a->kind = net_int(vm, ARG(1), "net_resolve");
        a->flags = net_int(vm, ARG(0), "net_resolve");
        if (!a->name || !a->service) {
            answered(a, NULL);
            return ret(vm, 5, mk_ptr(vm_string_from(vm, no_name, 4)));
        }
        int r = asks(vm, PRIM_net_resolve, asks_resolve, &a, &op);
        if (r) return r;
    }
    int n = a->n;
    char *answer = taken(&a->answer);
    answered(a, op);
    return net_answer(vm, answer, n, 5);
}
static int p_net_nameinfo(VM *vm) {
    IoOp *op = fiber_answer(vm);
    Asked here, *a = op ? (Asked *)(void *)op->data : &here;
    if (!op) {
        Obj *s = check_obj(vm, ARG(1), K_STRING, "net_nameinfo");
        memset(a, 0, sizeof *a);
        a->flags = net_int(vm, ARG(0), "net_nameinfo");
        if (obj_length(s) <= NET_ADDR_MAX) {
            a->an = (int)obj_length(s);
            memcpy(a->addr, obj_bytes(s), (size_t)a->an);
        }
        int r = asks(vm, PRIM_net_nameinfo, asks_nameinfo, &a, &op);
        if (r) return r;
    }
    int n = a->n;
    char *answer = taken(&a->answer);
    answered(a, op);
    return net_answer(vm, answer, n, 2);
}
static int p_net_interfaces(VM *vm) {
    int n = 0;
    char *answer = sys_net_interfaces(&n);
    return net_answer(vm, answer, n, 1);
}
static int p_net_if_index(VM *vm) {
    char *name = net_name(vm, 0, "net_if_index");
    int r = name ? sys_net_if_index(name) : 0;
    free(name);
    return ret(vm, 1, mk_int(r));
}
static int p_net_if_name(VM *vm) {
    char *name = sys_net_if_name(net_int(vm, ARG(0), "net_if_name"));
    Obj *s = vm_string_from(vm, name ? name : "", name ? (uint32_t)strlen(name) : 0);
    free(name);
    return ret(vm, 1, mk_ptr(s));
}
/* The system's copy has no word for not waiting, so a fiber's socket is made
   non-blocking for it. It copies a part at a time, and the fiber waits for
   room before the next, so that a long file is not all of its worker's time.
   What has gone by then is the record's, and the result where an error or an
   interrupt comes */
static int p_net_sendfile(VM *vm) {
    enum { PART = 1 << 20 };
    int h = net_int(vm, ARG(3), "net_sendfile"), fd = net_int(vm, ARG(2), "net_sendfile");
    check_tag(vm, ARG(1), T_INT, "net_sendfile");
    check_tag(vm, ARG(0), T_INT, "net_sendfile");
    int64_t at = val_imm(ARG(1)), n = val_imm(ARG(0)), gone = 0, r;
    IoOp *op = fiber_answer(vm);
    int may = op || (fiber_may_wait(vm) && sys_desc_kind(h) == 5 && socket_waits(vm, h));
    if (may && !op && (r = io_own_mode(fiber_io(vm), h)) < 0) return ret(vm, 4, mk_int(r));
    for (;;) {
        if (op) {
            gone = op->n;
            r = op->result < 0 ? op->result : io_gone(op) ? -EBADF : 0;
            fiber_op_free(vm, op);
            if (r < 0) break;
        }
        IN_C_LONG(vm, r = sys_net_sendfile(h, fd, at + gone, may && n - gone > PART ? PART : n - gone));
        if (!may && net_again(vm, h, NET_EV_WRITE, r)) continue;
        if (r > 0) gone += r;
        if (!may || r == 0 || gone == n || (r < 0 && r != -EAGAIN)) break;
        op = fiber_op(vm, IO_POLL, 0);
        op->h = h;
        op->events = NET_EV_WRITE;
        op->n = gone;
        op->how = (r < 0 ? IO_TRIED : 0) | (gone ? IO_REST : 0);
        int w = fiber_waits(vm, PRIM_net_sendfile, op);
        if (w) return w;
    }
    return ret(vm, 4, mk_int(gone > 0 ? gone : r));
}
/* the address and the payload copied out of the heap, for the wait */
static int64_t asks_icmp_echo(void *a, int64_t room) {
    Asked *q = a;
    (void)room;
    q->n = sys_net_icmp_echo(q->addr, q->an, q->name, q->pn, q->us, q->out, (int)sizeof q->out);
    return 0;
}
static int p_net_icmp_echo(VM *vm) {
    IoOp *op = fiber_answer(vm);
    Asked here, *a = op ? (Asked *)(void *)op->data : &here;
    if (!op) {
        Obj *to = check_obj(vm, ARG(3), K_STRING, "net_icmp_echo");
        Obj *pl = check_obj(vm, ARG(2), K_STRING, "net_icmp_echo");
        check_tag(vm, ARG(1), T_INT, "net_icmp_echo");
        int cap;
        (void)net_out(vm, ARG(0), &cap, "net_icmp_echo");
        if (cap < 5 + NET_ADDR_MAX || obj_length(to) > NET_ADDR_MAX || obj_length(pl) > 65500) return raise_with(vm, 4, EXN_SUBSCRIPT);
        memset(a, 0, sizeof *a);
        a->an = (int)obj_length(to);
        a->pn = (int)obj_length(pl);
        a->us = val_imm(ARG(1));
        a->name = malloc((size_t)(a->pn ? a->pn : 1));
        if (!a->name) vm_limit(vm, "out of memory");
        memcpy(a->addr, obj_bytes(to), (size_t)a->an);
        memcpy(a->name, obj_bytes(pl), (size_t)a->pn);
        int r = asks(vm, PRIM_net_icmp_echo, asks_icmp_echo, &a, &op);
        if (r) return r;
    }
    int n = a->n;
    if (n > 0) memcpy(obj_bytes(val_ptr(ARG(0))), a->out, (size_t)n);
    answered(a, op);
    return ret(vm, 4, mk_int(n));
}
/* the least length of a byte array that the collector never moves: the
   large-object space's, with a nursery; -1 where every object may move */
static int p_net_stable_bytes(VM *vm) {
    return ret(vm, 1, mk_int(vm->gc.nursery ? (int64_t)vm->gc.los_min : -1));
}

/* ---- fibers (runtime/fiber.c) ---- */
static int p_fiber_spawn(VM *vm) { return fiber_spawn(vm); }
static int p_fiber_self(VM *vm) { return fiber_self(vm); }
static int p_fiber_yield(VM *vm) { return fiber_yield(vm); }
static int p_fiber_local(VM *vm) { return fiber_local(vm); }
static int p_fiber_local_set(VM *vm) { return fiber_local_set(vm); }
static int p_fiber_workers(VM *vm) { return fiber_workers(vm); }
static int p_fiber_bind(VM *vm) { check_tag(vm, ARG(0), T_INT, "fiber_bind"); return fiber_bind(vm); }
static int p_fiber_end(VM *vm) { return fiber_end(vm); }
static int p_fiber_stat(VM *vm) { check_tag(vm, ARG(0), T_INT, "fiber_stat"); return fiber_stat(vm); }
static int p_fiber_wait(VM *vm) { return fiber_wait(vm); }
static int p_fiber_wait_park(VM *vm) { return fiber_wait_park(vm); }
static int p_fiber_wait_unpark(VM *vm) { return fiber_wait_unpark(vm); }
static int p_fiber_interrupt(VM *vm) { return fiber_interrupt(vm); }
static int p_fiber_wait_until(VM *vm) { check_tag(vm, ARG(1), T_INT, "fiber_wait_until"); return fiber_wait_until(vm); }
/* which backend serves the operations that wait, "" where none is to be had */
static int p_lock_try(VM *vm) { return fiber_lock_try(vm); }
static int p_lock_take(VM *vm) { return fiber_lock_take(vm, PRIM_lock_take); }
static int p_lock_give(VM *vm) { return fiber_lock_give(vm); }
static int p_rt_io_backend(VM *vm) {
    Io *io = vm_io(vm);
    const char *name = io ? io_backend(io) : "";
    return ret(vm, 1, mk_ptr(vm_string_from(vm, name, (uint32_t)strlen(name))));
}

#include "foreign_prim.h"
#include "address_prim.h"

const PrimFn prim_table[PRIM__COUNT] = {
    RUNE_PRIM_LIST(PRIM_ENTRY)
};

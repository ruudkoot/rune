/* What the collectors of one minor collection have between them (minor_many.c;
   docs/runtime.md, Workers): the word that says where an object's copy is,
   the pieces that the roots are cut into, what one gives another that has
   nothing to do, and how all find out that nobody has. Every atomic access of
   the collection by several is here or in a slot that is scanned, so that
   tests/concurrency/genmc/together_harness.c runs this file as it stands under
   the models of C11 and of the machines (docs/testing.md, GenMC). It knows no
   VM and no heap: who includes it may say what the capitals below are. */
#ifndef RUNE_GC_TOGETHER_H
#define RUNE_GC_TOGETHER_H

#include <stddef.h>
#include <stdint.h>

/* ---- where an object's copy is ----
   An object's header is one word of 64 bits, whose low byte is its kind. The
   one that copies it swaps that word for the copy's address with K_FORWARD in
   that byte (D39 of the concurrent-runtime roadmap): one compare-and-swap,
   against the word that it read before it copied, which is the header it gave
   the copy. So nobody reads half of it; the fields of the object stay as they
   were, for who is still copying it or looks through it; and of two that copy
   one object the second is told where the first one's copy is.

   The swap releases what the copy holds. Who reads the copy itself, its
   header or a field, and has found it by this word reads the word with
   acquire (forward_read does); who only stores the address needs no order,
   and gets it for nothing where a load is one anyway. */
#ifndef FORWARD_KIND
#define FORWARD_KIND 9                         /* K_FORWARD, which minor_many.c asserts */
#define FORWARD_PACK(to) ((uint64_t)(uintptr_t)(to))   /* (an address of a program's has 57 bits at most) */
#define FORWARD_UNPACK(n) ((void *)(uintptr_t)(n))
#endif
#if defined(__GNUC__)
typedef uint64_t __attribute__((__may_alias__)) ForwardHeader;   /* (a struct's four fields elsewhere) */
#else
typedef uint64_t ForwardHeader;
#endif
static inline uint64_t forward_read(const ForwardHeader *header) { return __atomic_load_n(header, __ATOMIC_ACQUIRE); }
static inline int forward_is(uint64_t word) { return (word & 0xff) == FORWARD_KIND; }
static inline void *forward_to(uint64_t word) { return FORWARD_UNPACK(word >> 8); }
static inline uint64_t forward_word(void *to) { return FORWARD_PACK(to) << 8 | FORWARD_KIND; }
/* the header, which was `was`, says where the copy is: 1. 0: another was
   first, and *was is what the header says now */
static inline int forward_swap(ForwardHeader *header, uint64_t *was, void *to) {
    return __atomic_compare_exchange_n(header, was, forward_word(to), 0, __ATOMIC_RELEASE, __ATOMIC_ACQUIRE);
}
/* the same where no other can come first: one collector, or a lock */
static inline void forward_tell(ForwardHeader *header, void *to) { __atomic_store_n(header, forward_word(to), __ATOMIC_RELEASE); }

/* ---- a slot that may be read by one and written by another ----
   A field of an old object, or of a copy: two collectors may promote what one
   holds, and then both store the same address. Who loads from it may go on to
   read the copy (minor_many.c lists where), so what the copier has written goes along with
   the store: on x86-64 these are plain moves. */
#define SLOT_READ(p) __atomic_load_n((p), __ATOMIC_ACQUIRE)
#define SLOT_WRITE(p, v) __atomic_store_n((p), (v), __ATOMIC_RELEASE)

/* ---- the bit that says that an object begins there ----
   One collector writes the bits of a block, whose blocks they are; another,
   which scans a card of that block, finds objects by them. */
static inline void begins_mark(uint64_t *word, uint64_t bit) { __atomic_store_n(word, *word | bit, __ATOMIC_RELEASE); }
static inline uint64_t begins_read(const uint64_t *word) { return __atomic_load_n(word, __ATOMIC_ACQUIRE); }

/* ---- the pieces, the gifts and the end ----
   The roots that are shared are cut into pieces, which are given out by a
   count. After that a collector lives on what it finds itself, and on gifts:
   some of the objects that another has still to scan, the oldest, in a place
   of the giver's own. One is made only while somebody is hungry, which who
   scans asks by a plain load, so that nobody pays for a queue that all can
   reach. `active` counts the collectors that may still make work: that have
   objects to scan, a piece of the roots, or a gift that nobody has taken yet.
   One that has nothing counts itself out, and in again before it takes a
   gift; so once the count is 0 nothing is left, and nothing comes. */
#ifndef GIFT_MOST
#define GIFT_MOST 256
#endif
#ifndef TOGETHER_MOST
#define TOGETHER_MOST 256
#endif
/* `who` has looked n times for nothing; not 0: it is to look no more, since a collector cannot go on */
#ifndef TOGETHER_PAUSE
#define TOGETHER_PAUSE(who, n) ((void)(who), (void)(n), 0)
#endif
/* between two steps of `who`, where a test holds it up */
#ifndef TOGETHER_STEP
#define TOGETHER_STEP(who) ((void)0)
#endif
enum { GIFT_NONE, GIFT_THERE, GIFT_TAKEN };
typedef struct Gift {
    int state;               /* atomic */
    uint32_t n;              /* how many: this and the objects are the giver's while there is none, and the taker's once it has it */
    void *of[GIFT_MOST];
} Gift;
typedef struct Together {
    size_t next;             /* the first piece that nobody has taken: atomic */
    size_t npieces;          /* this and the next written before anybody joins */
    int most;                /* the collectors' numbers are below it */
    char apart[104];
    int active;              /* atomic, as the next two */
    int hungry;              /* how many are not */
    int joined;              /* how many there are, or were */
    char apart_too[116];
    Gift *gifts[TOGETHER_MOST];   /* by the collectors' numbers: atomic; NULL: nobody has it yet */
} Together;

/* The first collector, whose number is 0, begins: with npieces to be taken,
   and most of them in all, before anybody else can join */
static inline void together_begin(Together *t, size_t npieces, int most, Gift *gift) {
    t->npieces = npieces;
    t->most = most;
    __atomic_store_n(&t->next, 0, __ATOMIC_RELAXED);
    for (int i = 0; i < most; i++) __atomic_store_n(&t->gifts[i], i ? NULL : gift, __ATOMIC_RELAXED);
    __atomic_store_n(&t->hungry, 0, __ATOMIC_RELAXED);
    __atomic_store_n(&t->joined, 1, __ATOMIC_RELAXED);
    __atomic_store_n(&t->active, 1, __ATOMIC_RELEASE);
}
/* collector `me` joins: 0 where all is done already, or was never begun */
static inline int together_joins(Together *t, int me, Gift *gift) {
    for (;;) {
        int n = __atomic_load_n(&t->active, __ATOMIC_ACQUIRE);
        if (!n) return 0;
        if (__atomic_compare_exchange_n(&t->active, &n, n + 1, 0, __ATOMIC_ACQ_REL, __ATOMIC_RELAXED)) break;
    }
    __atomic_store_n(&t->gifts[me], gift, __ATOMIC_RELEASE);
    __atomic_fetch_add(&t->joined, 1, __ATOMIC_RELAXED);
    return 1;
}
/* the number of a piece that is the caller's from here on; npieces or more: there is none */
static inline size_t together_piece(Together *t) {
    size_t i = __atomic_load_n(&t->next, __ATOMIC_RELAXED);
    return i >= t->npieces ? i : __atomic_fetch_add(&t->next, 1, __ATOMIC_RELAXED);
}
/* whether a gift of the caller's would be taken: somebody is hungry, and what it gave last is gone */
static inline int together_wants(const Together *t, const Gift *mine) {
    return __atomic_load_n(&t->hungry, __ATOMIC_RELAXED) > 0 && __atomic_load_n(&mine->state, __ATOMIC_ACQUIRE) == GIFT_NONE;
}
static inline void together_gives(Gift *mine) { __atomic_store_n(&mine->state, GIFT_THERE, __ATOMIC_RELEASE); }
static inline int gift_there(const Gift *g) { return __atomic_load_n(&g->state, __ATOMIC_RELAXED) == GIFT_THERE; }
static inline int gift_take(Gift *g) {
    int there = GIFT_THERE;
    return __atomic_compare_exchange_n(&g->state, &there, GIFT_TAKEN, 0, __ATOMIC_ACQUIRE, __ATOMIC_RELAXED);
}
/* the taker has the objects out of it */
static inline void together_took(Gift *g) { __atomic_store_n(&g->state, GIFT_NONE, __ATOMIC_RELEASE); }
/* Collector `me` has nothing left, and there is no piece: a gift that it has
   taken, or NULL, the end. Its own first, while it is active: so whoever is
   not has none lying there, and a gift that is there has a giver who is
   active, or was when it was taken by one who had counted itself in. */
static inline Gift *together_more(Together *t, int me, void *who) {
    Gift *mine = __atomic_load_n(&t->gifts[me], __ATOMIC_RELAXED);
    if (gift_there(mine) && gift_take(mine)) return mine;
    TOGETHER_STEP(who);
    __atomic_fetch_add(&t->hungry, 1, __ATOMIC_RELAXED);
    __atomic_fetch_sub(&t->active, 1, __ATOMIC_ACQ_REL);
    TOGETHER_STEP(who);
    for (unsigned looks = 0;; looks++) {
        for (int i = 1; i < t->most; i++) {
            Gift *g = __atomic_load_n(&t->gifts[(me + i) % t->most], __ATOMIC_ACQUIRE);
            if (!g || !gift_there(g)) continue;
            TOGETHER_STEP(who);
            __atomic_fetch_add(&t->active, 1, __ATOMIC_ACQ_REL);
            TOGETHER_STEP(who);
            if (gift_take(g)) {
                __atomic_fetch_sub(&t->hungry, 1, __ATOMIC_RELAXED);
                return g;
            }
            __atomic_fetch_sub(&t->active, 1, __ATOMIC_ACQ_REL);
        }
        if (!__atomic_load_n(&t->active, __ATOMIC_ACQUIRE)) return NULL;
        if (TOGETHER_PAUSE(who, looks)) return NULL;
    }
}
#endif

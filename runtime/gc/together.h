/* What the collectors of one collection have between them (collectors.h;
   docs/runtime.md, Workers): the word that says where an object's copy is,
   the mark that one of them sets, the pieces that the roots are cut into, what one gives another that has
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
#define FORWARD_KIND 9                         /* K_FORWARD, which collectors.h asserts */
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
   read the copy (collectors.h lists where), so what the copier has written goes along with
   the store: on x86-64 these are plain moves. */
#define SLOT_READ(p) __atomic_load_n((p), __ATOMIC_ACQUIRE)
#define SLOT_WRITE(p, v) __atomic_store_n((p), (v), __ATOMIC_RELEASE)

/* ---- a suspension's first word, as others evaluate it ----
   For who marks beside the fibers that run (beside.c). The first word of a
   suspension is the index of its function, the name of a fiber or the value,
   and that of a fiber's object a name; which it is, the header says, another
   word. So the header is read, the word, and the header again: where the two
   are the same, the word is what they say. 0: they are not, *was is what the
   header says now, and the word is to be read again.

   Who writes them (runtime/value.h, runtime/fiber.c, and the same in compiled
   code, on x86-64, whose stores no other passes) changes the header before the
   word where the word is to be of another sense, and after it as well:
     its claim, by a compare-and-swap: held. The index stays.
     BLACKHOLE: the evaluator's name; then "under evaluation". Between the two
       it is held, and has a name: one that is held may have either, which its
       top bit tells apart (thunk_owner, caf_word). What it held, with the
       index, is in the log before.
     UPDATE, and a raise that leaves the code: THUNK_UPDATED; then the value,
       or that it is nobody's; then the kind of an indirection, or "under
       evaluation". Where somebody waits, as THUNK_WAITED beside it says, it goes
       back to "under evaluation" with no word written, which is a name meanwhile
       as before and after, and does the same with the scheduler's lock.
     who waits, with that lock: THUNK_WAITED beside the state; then its name.
       Under evaluation, or held, it is before and after, and the word a name, or, held, the index again.
     who takes a fiber's name out of its object for a moment (parking.h), and
       puts it back: a header that stays, and a word of its own for that.
   The word is stored with release and read with acquire, so who finds one
   finds, at its second look at the header, what was stored there before it or
   something later. A value that follows THUNK_UPDATED is so never found
   between two looks at a header from before that. After it there is an
   indirection, for good: no header from before a value ever comes back. It does
   come back after THUNK_UPDATED where somebody waits, and where a raise
   left it; then what was stored between the two was no value but a name. That
   may be an older one than what is there by then: of a fiber that evaluated it
   or waited for it since the last stop, and whose struct is there still, since
   none is freed but in a stop. The cycle has its stack or a word of it, so that
   nothing is missed, and to name it once more does no harm. */
static inline int first_read(const ForwardHeader *header, uint64_t *was, const uint64_t *word, uint64_t *first) {
    *first = __atomic_load_n(word, __ATOMIC_ACQUIRE);
    const uint64_t is = forward_read(header);
    const int same = is == *was;
    *was = is;
    return same;
}

/* ---- the stack of a fiber that does not run, walked beside those that do ----
   For a cycle that marks beside the fibers (fibers.c). The stack is to be
   walked once, as it was when the cycle began, by one of those who mark or by
   the worker that is to run the fiber or to write to its stack. *stack says
   which cycle has it: `now`, this one; one more, somebody is at it for this
   one; anything else, nobody yet (a cycle's number is even and never
   comes back). Who claims it walks it, and says so (stack_walked). Who only
   marks leaves one that another has. Who is to write to it waits, since the
   other may be reading: whatever it stores after it has found `now` there, by
   stack_claims or by a load with acquire (fiber.h, fiber_due), no walk sees.
   And the claim takes with acquire what the last who had the stack wrote. */
#ifndef STACK_PAUSE
#define STACK_PAUSE(n) ((void)(n))             /* it has looked n times, and once more, and another has it */
#endif
static inline int stack_claims(uint32_t *stack, uint32_t now, int waits) {
    for (unsigned n = 0; ; n++) {
        uint32_t was = __atomic_load_n(stack, __ATOMIC_ACQUIRE);
        if (was == now) return 0;
        if (was == now + 1) {
            if (!waits) return 0;
            STACK_PAUSE(n);
        } else if (__atomic_compare_exchange_n(stack, &was, now + 1, 0, __ATOMIC_ACQUIRE, __ATOMIC_RELAXED)) return 1;
    }
}
static inline void stack_walked(uint32_t *stack, uint32_t now) { __atomic_store_n(stack, now, __ATOMIC_RELEASE); }

/* ---- the bit that says that an object begins there ----
   One collector writes the bits of a block, whose blocks they are; another,
   which scans a card of that block, finds objects by them. */
static inline void begins_mark(uint64_t *word, uint64_t bit) { __atomic_store_n(word, *word | bit, __ATOMIC_RELEASE); }
static inline uint64_t begins_read(const uint64_t *word) { return __atomic_load_n(word, __ATOMIC_ACQUIRE); }
/* In a collection of the whole heap the same bit is a mark (below). So a copy
   made in one has it before anybody can be told of the copy: who comes to it
   by a field that another has changed would mark it otherwise, and scan it a
   second time. If another's copy came first nothing begins there after all,
   and nobody was told that it does. Otherwise as forward_swap.
   Both stores of the word are plain, beside others that set their marks by an
   atomic or, since none of those is in this word: a copy made in a collection
   of the whole heap goes into a block that was free when it began
   (immix_full_begin, segfit_full_begin), where nobody comes to an old object.
   In a block that has any, a mark set in between would be lost */
static inline int forward_marked(ForwardHeader *header, uint64_t *was, void *to, uint64_t *word, uint64_t bit) {
    begins_mark(word, bit);
    if (forward_swap(header, was, to)) return 1;
    __atomic_store_n(word, *word & ~bit, __ATOMIC_RELAXED);
    return 0;
}

/* ---- what one of them does, of all that come to it ----
   An old object that stays where it is has a mark, the same bit, in a word
   that has the marks of 64: a collector that finds it clear sets it by an
   atomic or, which says whether another was first; and who set it scans the
   object. So each is scanned once, and nobody's mark is lost with another's
   store of the word. The mark tells nothing about the object, whose contents
   were there before the collection, or were told of by who copied it, whose
   mark was there before anybody could come to the copy: no order goes along.
   The bit is looked at first, since most of what a field leads to is marked,
   and a load costs nothing where an atomic or costs twenty times as much. */
static inline int mark_there(const uint64_t *word, uint64_t bit) { return (__atomic_load_n(word, __ATOMIC_RELAXED) & bit) != 0; }
static inline int mark_sets(uint64_t *word, uint64_t bit) { return !(__atomic_fetch_or(word, bit, __ATOMIC_RELAXED) & bit); }
/* the same by one that is alone */
static inline int mark_alone(uint64_t *word, uint64_t bit) { return __atomic_store_n(word, *word | bit, __ATOMIC_RELAXED), 1; }
/* The same of what has a number of its own, which says `now` once somebody
   has it: 1, it is the caller's; 0, it was another's */
#define CLAIMS(p, now) (__atomic_load_n((p), __ATOMIC_RELAXED) != (now) && __atomic_exchange_n((p), (now), __ATOMIC_RELAXED) != (now))

/* ---- the pieces, the gifts and the end ----
   The roots that are shared are cut into pieces, which are given out by a
   count. After that a collector lives on what it finds itself, and on gifts:
   some of the objects that another has still to scan, the oldest, in a place
   of the giver's own. One is made only while somebody is hungry, which who
   scans asks by a plain load, so that nobody pays for a queue that all can
   reach. `active` counts the collectors that may still make work: that have
   objects to scan, a piece of the roots, or a gift that nobody has taken yet.
   One that has nothing counts itself out, and in again before it takes a
   gift; so once the count is 0 nothing is left, and nothing comes.

   ROUNDS. A collection of the whole heap may have more to do once nothing is
   left (mark_many.c): then the first, once the others have all come to that end too, does what it has to
   do alone, and begins another round, for whose number they wait. A count of
   the last round is not looked at in the next: whoever joined the one is
   waited for (together_arrives) before the other is begun. */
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
#define TOGETHER_OVER (-1)
typedef struct Together {
    size_t next;             /* the first piece that nobody has taken: atomic */
    size_t npieces;          /* this and the next written before anybody joins */
    int most;                /* the collectors' numbers are below it */
    char apart[104];
    int active;              /* atomic, as the next two */
    int hungry;              /* how many are not */
    int joined;              /* how many there are, or were, in this round */
    int arrived;             /* of these all but the first: who has come to its end. Atomic */
    int round;               /* its number; TOGETHER_OVER: there is none after it. Atomic */
    char apart_too[108];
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
    __atomic_store_n(&t->arrived, 0, __ATOMIC_RELAXED);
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

/* ---- rounds ---- */
/* the first of a collection: before anybody else is asked for, and before its together_begin */
static inline void together_first(Together *t) { __atomic_store_n(&t->round, 0, __ATOMIC_RELAXED); }
static inline int together_round(const Together *t) { return __atomic_load_n(&t->round, __ATOMIC_ACQUIRE); }
/* one that had joined comes to the end of the round: what it did, and has written, is the first's to read */
static inline void together_arrives(Together *t) { __atomic_fetch_add(&t->arrived, 1, __ATOMIC_RELEASE); }
/* The first waits for all that joined, once it has found that nothing is
   left, after which nobody joins. 0: it is to wait no more */
static inline int together_awaits(Together *t, void *who) {
    int others = __atomic_load_n(&t->joined, __ATOMIC_ACQUIRE) - 1;
    for (unsigned looks = 0; __atomic_load_n(&t->arrived, __ATOMIC_ACQUIRE) < others; looks++)
        if (TOGETHER_PAUSE(who, looks)) return 0;
    return 1;
}
/* and has the others know of another round, which it has begun (together_begin), or that there is none */
static inline void together_next(Together *t) { __atomic_store_n(&t->round, __atomic_load_n(&t->round, __ATOMIC_RELAXED) + 1, __ATOMIC_RELEASE); }
static inline void together_over(Together *t) { __atomic_store_n(&t->round, TOGETHER_OVER, __ATOMIC_RELEASE); }
/* Another waits for a round after the one that it saw: 0, there is none, or
   it is to wait no more */
static inline int together_waits(Together *t, int saw, void *who) {
    int now;
    for (unsigned looks = 0; (now = together_round(t)) == saw; looks++)
        if (TOGETHER_PAUSE(who, looks)) return 0;
    return now != TOGETHER_OVER;
}
#endif

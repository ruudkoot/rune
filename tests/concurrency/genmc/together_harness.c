/* What the collectors of one minor collection have between them, under the
   memory models of C11 and of what lies below it, by GenMC (docs/testing.md,
   GenMC): runtime/gc/together.h as it stands, with every execution of a few steps
   of two or three collectors that a model allows. SCENARIO chooses the steps;
   the table is tests/concurrency/genmc/scenarios.tsv.

   An object is a header and a field, and its copy the same, in the room of the
   collector that made it. The address that a header is given is the copy's index
   here. The copy is not atomic: that somebody reads it who came to it by a
   word, a slot, a bit or a gift that does not bring along what was written before is a race,
   which GenMC tells of. In the scenarios of the pieces, the gifts and the end an
   object is a number, some of which lead to others; each is scanned exactly
   once, and all are when a collector finds that nothing is left. */
#include <assert.h>
#include <pthread.h>
#include <stddef.h>
#include <stdint.h>
#include <genmc.h>

#if SCENARIO <= 2
#define COLLECTORS 3
#else
#define COLLECTORS 2
#endif
#define GIFT_MOST 2
#define TOGETHER_MOST COLLECTORS
/* It looks a second time and no third: whatever comes in between is found at
   one of the two in some execution, and one that would look on is cut off */
#define LOOKS 2
#define TOGETHER_PAUSE(who, n) ((void)(who), __VERIFIER_assume((n) + 1 < LOOKS), 0)
#include "gc/together.h"

#define HEADER 0x700            /* a header's: its low byte is a kind, and no forwarding's */
typedef struct { uint64_t header; int field; } Thing;
static Thing young[2], old[COLLECTORS][2];
static int kept[2];             /* the copies of each that stay */
static Thing *thing(void *at) { int i = (int)(uintptr_t)at - 1; assert(i >= 0 && i < COLLECTORS * 2); return &old[i / 2][i % 2]; }

/* as minor_many.c's promote does it: where the copy of young[i] is */
static void *promoted(int me, int i) {
    uint64_t was = forward_read(&young[i].header);
    if (forward_is(was)) return forward_to(was);
    Thing *n = &old[me][i];
    n->header = was;
    n->field = young[i].field;
    if (!forward_swap(&young[i].header, &was, (void *)(uintptr_t)(me * 2 + i + 1))) return forward_to(was);
    __atomic_fetch_add(&kept[i], 1, __ATOMIC_RELAXED);
    return (void *)(uintptr_t)(me * 2 + i + 1);
}
/* one that reads the copy, as kind_beyond and selected do */
static void looked(void *at) {
    Thing *n = thing(at);
    assert(n->header == HEADER && n->field == 42);
}

#if SCENARIO == 1               /* one object, reached by all; each reads the copy that it is told of */
static void *where[COLLECTORS];
static void *collector(void *arg) {
    int me = (int)(intptr_t)arg;
    where[me] = promoted(me, 0);
    looked(where[me]);
    return NULL;
}
static void begins(void) { }
static void ends(void) {
    for (int k = 1; k < COLLECTORS; k++) assert(where[k] == where[0]);
    assert(kept[0] == 1);
}
#elif SCENARIO == 2             /* a field of an old object: both promote what it holds, and one looks through it */
static uint64_t slot;           /* odd: the young object; else its copy's index, doubled */
static void *collector(void *arg) {
    int me = (int)(intptr_t)arg;
    if (me == 2) {
        uint64_t v = SLOT_READ(&slot);
        if (!(v & 1)) looked((void *)(uintptr_t)(v >> 1));
        return NULL;
    }
    if (SLOT_READ(&slot) & 1) SLOT_WRITE(&slot, (uint64_t)(uintptr_t)promoted(me, 0) << 1);
    return NULL;
}
static void begins(void) { slot = 1; }
static void ends(void) { assert(kept[0] == 1 && (void *)(uintptr_t)(slot >> 1) == forward_to(young[0].header)); }
#elif SCENARIO == 3             /* a block's bits: one places copies there, and another scans a card of it */
static uint64_t bits;
static void *collector(void *arg) {
    int me = (int)(intptr_t)arg;
    if (me == 0) {
        for (int i = 0; i < 2; i++) {
            (void)promoted(0, i);
            begins_mark(&bits, (uint64_t)1 << i);
        }
        return NULL;
    }
    uint64_t there = begins_read(&bits);
    for (int i = 0; i < 2; i++) if (there >> i & 1) looked((void *)(uintptr_t)(i + 1));
    return NULL;
}
static void begins(void) { }
static void ends(void) { assert(bits == 3); }
#else
/* ---- the pieces, the gifts and the end: a collector as minor_many.c's `collects` ---- */
#define THINGS 5
#if SCENARIO == 7
#define BEHIND 4
#else
#define BEHIND 2
#endif
static Together t;
static Gift gifts[COLLECTORS];
static int leads[THINGS][BEHIND];   /* the objects behind one, by their numbers and one more; 0: none */
static int wrote[THINGS];       /* by who found it, before anybody else can have it: not atomic */
static int scanned[THINGS];
static int out[COLLECTORS];
static int all_there, npieces;
#if SCENARIO == 6
#define NO_GIFTS 1              /* only who has pieces makes any */
#else
#define NO_GIFTS 0
#endif

static void collects(int me) {
    int queue[THINGS + 1], n = 0, oldest = 0;
    for (;;) {
        while (n > oldest) {
            if (!NO_GIFTS && n - oldest > 1 && together_wants(&t, &gifts[me])) {
                gifts[me].of[0] = (void *)(uintptr_t)(queue[oldest++] + 1);
                gifts[me].n = 1;
                together_gives(&gifts[me]);
            }
            int i = queue[--n];
            assert(wrote[i] == 42);
            assert(__atomic_fetch_add(&scanned[i], 1, __ATOMIC_RELAXED) == 0);
            for (int k = 0; k < BEHIND; k++)
                if (leads[i][k]) { wrote[leads[i][k] - 1] = 42; queue[n++] = leads[i][k] - 1; }
        }
        n = oldest = 0;
        size_t p = together_piece(&t);
        if (p < (size_t)npieces) { wrote[p] = 42; queue[n++] = (int)p; continue; }
        Gift *g = together_more(&t, me, NULL);
        if (!g) break;
        for (uint32_t k = 0; k < g->n; k++) queue[n++] = (int)(uintptr_t)g->of[k] - 1;
        together_took(g);
    }
    /* the end: nothing is left, whoever had it */
    for (int i = 0; i < all_there; i++) assert(__atomic_load_n(&scanned[i], __ATOMIC_RELAXED) == 1);
    out[me] = 1;
}
static void *collector(void *arg) {
    int me = (int)(intptr_t)arg;
    if (me && !together_joins(&t, me, &gifts[me])) return NULL;
    collects(me);
    return NULL;
}
static void begins(void) {
#if SCENARIO == 4               /* one object leads to two, of which the older is given to who has nothing */
    npieces = 1; all_there = 3;
    leads[0][0] = 2; leads[0][1] = 3;
#elif SCENARIO == 5             /* what was given leads on, while who gave it has done */
    npieces = 1; all_there = 4;
    leads[0][0] = 2; leads[0][1] = 3;
    leads[1][0] = 4;
#elif SCENARIO == 7             /* one object leads to four, of which two are given, one after the other in one place */
    npieces = 1; all_there = 5;
    for (int k = 0; k < 4; k++) leads[0][k] = k + 2;
#elif SCENARIO == 6             /* three pieces, and one who comes when they may be gone */
    npieces = 3; all_there = 3;
#endif
    together_begin(&t, (size_t)npieces, COLLECTORS, &gifts[0]);
}
static void ends(void) {
    assert(out[0]);
    for (int i = 0; i < all_there; i++) assert(scanned[i] == 1);
    for (int k = 0; k < COLLECTORS; k++) assert(gifts[k].state == GIFT_NONE);
}
#endif

int main(void) {
    pthread_t other[COLLECTORS];
    for (int i = 0; i < 2; i++) { young[i].header = HEADER; young[i].field = 42; }
    begins();
    for (int k = 1; k < COLLECTORS; k++) pthread_create(&other[k], NULL, collector, (void *)(intptr_t)k);
    (void)collector((void *)(intptr_t)0);
    for (int k = 1; k < COLLECTORS; k++) pthread_join(other[k], NULL);
    ends();
    return 0;
}

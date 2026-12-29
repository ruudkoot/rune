/* How a fiber parks at its wait and is woken, where several workers run the
   fibers (docs/runtime.md, Fibers): by one exchange each of two words, and no
   lock. A program of one worker does not come here.

   A WAIT is an object of the heap whose first field names the fiber, until
   the wait is over: whoever takes the fiber out of it, by one exchange, has
   ended it, and nobody else has. So of all who would give it a value, cut it
   short or leave it, one does.
     Whether the fiber is to be made ready is another question, and `permit`
   answers it: PARKS, the fiber waits; GIVEN, a value is there. Each of the
   two is said by one exchange, and who comes second sees the first: a value
   that comes before the fiber parks is taken without a switch.
     An interrupt is left in `pending`. Who leaves it looks afterwards whether
   the fiber is parked, and the fiber that parks looks afterwards whether one
   is pending (Dekker; a fence in both), so that not both miss the other.
     Who ends the wait of a fiber that is parked, and nobody else, makes it
   ready, and may write to it before that what it is to find. All else of
   the fiber -- its stack, `wait`, `permit` once it is over -- is the
   fiber's own to write.
     The program NAMES a fiber by another such object, which says the fiber
   until that ends, and its place is the next one's. Who gives to a wait or
   ends it needs no name: the fiber cannot end before it is told. Who
   interrupts one that may be about to end holds the name for as long, and the
   end waits for that.

   Who includes this says what a fiber is (ParkingFiber: its fields wait,
   permit, pending and interrupt_mask are those meant here), what a wait is
   (ParkingWait; PARKING_NOWHERE for none, and PARKING_IS, whether it is one),
   what a name is (ParkingName) and what it says (ParkingSays: PARKING_WORD, a
   fiber's, whose fiber PARKING_FIBER is; PARKING_HELD; PARKING_GONE), read
   with acquire (PARKING_NAME), written with release (PARKING_NAMES) and
   changed by a compare-and-swap that does both (PARKING_RENAMES),
   which kinds of what is pending end one (PARKING_KINDS), how the fiber waits
   a moment for another thread (PARKING_PAUSE) and how a wait is ended:
   PARKING_ENDS(cx, w), whether the caller has, by an exchange that acquires and
   releases. tests/concurrency/genmc/parking_harness.c runs the file as it
   stands in every order that the memory models allow. */
#ifndef RUNE_PARKING_H
#define RUNE_PARKING_H

#include <stdint.h>

enum { PARKING_NONE, PARKING_GIVEN, PARKING_PARKS };   /* permit: of one worker, and in an image, the first two */

#if defined(__GNUC__) && UINTPTR_MAX > UINT32_MAX
#define PARKING_LOAD(p, order) __atomic_load_n((p), __ATOMIC_##order)
#define PARKING_STORE(p, v, order) __atomic_store_n((p), (v), __ATOMIC_##order)
#define PARKING_FENCE() __atomic_thread_fence(__ATOMIC_SEQ_CST)
/* the same right after an exchange, which on this processor is a fence itself */
#if (defined(__x86_64__) || defined(__i386__)) && !defined(PARKING_FENCES)
#define PARKING_FENCED() __atomic_signal_fence(__ATOMIC_SEQ_CST)
#else
#define PARKING_FENCED() PARKING_FENCE()
#endif
#define PARKING_ADDS(p, bits) ((void)__atomic_fetch_or((p), (bits), __ATOMIC_ACQ_REL))
/* v said in `permit`: what it was; and PARKS, where nothing is said there yet: whether that was so */
static inline int parking_says(ParkingFiber *f, int v) { return __atomic_exchange_n(&f->permit, v, __ATOMIC_ACQ_REL); }
static inline int parking_waits(ParkingFiber *f) {
    unsigned char was = PARKING_NONE;
    return __atomic_compare_exchange_n(&f->permit, &was, PARKING_PARKS, 0, __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE);
}
#else   /* a build that has one worker (world.h, RUNE_WORKERS), which does not come here */
#define PARKING_LOAD(p, order) (*(p))
#define PARKING_STORE(p, v, order) ((void)(*(p) = (v)))
#define PARKING_FENCE() ((void)0)
#define PARKING_FENCED() ((void)0)
#define PARKING_ADDS(p, bits) ((void)(*(p) |= (bits)))
static inline int parking_says(ParkingFiber *f, int v) { int was = f->permit; f->permit = (unsigned char)v; return was; }
static inline int parking_waits(ParkingFiber *f) { return f->permit == PARKING_NONE ? (f->permit = PARKING_PARKS, 1) : 0; }
#endif

/* Between two steps of it, where a test holds a thread up (RUNE_PLACES; tests/runtime/knob.c) */
#ifdef RUNE_PLACES
void parking_at(void);
#define PARKING_AT() parking_at()
#else
#define PARKING_AT() ((void)0)
#endif

/* ---- the fiber itself */
/* a value was given to its present wait, and is there to be taken */
static inline int parking_has(const ParkingFiber *f) { return PARKING_LOAD(&f->permit, ACQUIRE) == PARKING_GIVEN; }
/* its wait is over, and what was given to it taken, or let go: it has none */
static inline void parking_rests(ParkingFiber *f) {
    PARKING_STORE(&f->permit, PARKING_NONE, RELAXED);
    PARKING_STORE(&f->wait, PARKING_NOWHERE, RELAXED);
}
/* It ends its wait, at which it is not parked. Whether a value was given to
   it all the same, which is there then. Who gives one has ended the wait and
   is about to say so in `permit`: a few instructions that the fiber waits for,
   since what is said later would be taken for its next wait's, or another
   fiber's */
static inline int parking_ended(ParkingCx cx, ParkingFiber *f) {
    if (!PARKING_IS(f->wait) || PARKING_ENDS(cx, f->wait)) return 0;
    while (!parking_has(f)) PARKING_PAUSE();
    return 1;
}
/* It has a new wait, the last one over (parking_rests) */
static inline void parking_begins(ParkingFiber *f, ParkingWait w) {
    PARKING_STORE(&f->wait, w, RELEASE);   /* who sees it sees `permit` as it is since the last one was over */
}
/* It is at its wait, and parks.
     GIVEN: a value is there, and it goes on.
     NONE: an interrupt ended the wait, which it raises.
     PARKS: it is parked. Its context is saved, and its worker lets go of it
   (sched_leaves): until then whoever wakes it puts it in no queue. Or its
   worker has let go of it before (sched_lets): then another may run it from
   the moment that it says that it parks, it may have another wait, or be over
   and its place another fiber's. So what is its own is read before that, and
   the wait that is ended here is this one: where it has gone on, that is over. */
static inline int parking_parks(ParkingCx cx, ParkingFiber *f) {
    ParkingWait w = f->wait;
    int masked = f->interrupt_mask;
    PARKING_AT();
    if (!parking_waits(f)) return PARKING_GIVEN;
    PARKING_AT();
    PARKING_FENCED();   /* `permit`, then `pending`: the other half is in parking_cuts */
    if (masked || !(PARKING_LOAD(&f->pending, RELAXED) & PARKING_KINDS)) return PARKING_PARKS;
    if (!PARKING_ENDS(cx, w)) return PARKING_PARKS;   /* somebody else has, and makes it ready */
    return PARKING_NONE;
}

/* ---- the others */
/* The caller has ended the fiber's wait and left the value with it. Whether
   the fiber is parked: then the caller makes it ready */
static inline int parking_gives(ParkingFiber *f) {
    PARKING_AT();
    if (PARKING_LOAD(&f->permit, ACQUIRE) == PARKING_PARKS) { PARKING_STORE(&f->permit, PARKING_GIVEN, RELAXED); return 1; }   /* it is parked, and whose wait the caller has ended changes nothing itself before it is made ready */
    return parking_says(f, PARKING_GIVEN) == PARKING_PARKS;
}

/* The caller ends the wait at which the fiber is parked, whatever that is
   for; as an interrupt (`cuts`) not one that is masked, nor one of a fiber
   that has nothing pending any more: 1, and it makes the fiber ready. 0: it is
   not parked, or another has ended its wait.
     The wait is read before `permit`: so one that is read with PARKS is that at
   which it is parked, or is over. What is asked of a fiber that is parked is
   read after that, since it does not change until the wait is over. An interrupt that
   it has raised by itself since it was left is not to end the wait it has come
   to by then */
static inline int parking_stops(ParkingCx cx, ParkingFiber *f, int cuts) {
    ParkingWait w = PARKING_LOAD(&f->wait, ACQUIRE);
    PARKING_AT();
    if (PARKING_LOAD(&f->permit, ACQUIRE) != PARKING_PARKS || !PARKING_IS(w)) return 0;
    if (cuts && PARKING_LOAD(&f->interrupt_mask, RELAXED)) return 0;
    if (cuts && !(PARKING_LOAD(&f->pending, RELAXED) & PARKING_KINDS)) return 0;
    PARKING_AT();
    return PARKING_ENDS(cx, w);
}
/* An interrupt for it, of a kind. Whether the caller has cut its wait short,
   and makes it ready. If not, the fiber finds what is pending: as it parks, as
   it begins to run, or at its next poll, for which the caller has to ask the
   worker that runs it */
static inline int parking_cuts(ParkingCx cx, ParkingFiber *f, int kind) {
    PARKING_AT();
    PARKING_ADDS(&f->pending, kind);
    PARKING_AT();
    PARKING_FENCE();   /* `pending`, then `permit` */
    return parking_stops(cx, f, 1);
}

/* ---- a fiber by its name */
/* The fiber that n names, which does not end before parking_lets; NULL: it has */
static inline ParkingFiber *parking_holds(ParkingCx cx, ParkingName n) {
    for (;;) {
        ParkingSays w = PARKING_NAME(n);
        if (w == PARKING_GONE) return NULL;
        if (w != PARKING_HELD && PARKING_RENAMES(cx, n, w, PARKING_HELD)) return PARKING_FIBER(cx, w);
        PARKING_PAUSE();   /* (another holds it: a few instructions) */
    }
}
static inline void parking_lets(ParkingCx cx, ParkingName n, ParkingFiber *f) { PARKING_NAMES(cx, n, PARKING_WORD(cx, f)); }
/* f, which runs, ends: nobody who had it by its name has it from here on */
static inline void parking_over(ParkingCx cx, ParkingName n, ParkingFiber *f) {
    while (!PARKING_RENAMES(cx, n, PARKING_WORD(cx, f), PARKING_GONE)) PARKING_PAUSE();
}
#endif

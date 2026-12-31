/* A test of the collections of several workers (runtime/gc/minor_many.c, of the
   nursery, and runtime/gc/mark_many.c, of the whole heap), in C: what two
   collectors do to one object that both have found, that one with nothing to
   do is given some of what another has, how a program ends where a
   collector finds no memory while the others are in the middle of their part,
   and which of the two kinds a full nursery is collected by.

   The runtime is compiled with its places (RUNE_PLACES): world_at below holds
   a collector there until another is where the schedule has it, so that a
   schedule comes about every time, whatever the machine does meanwhile. A
   collection that never ends, ends the test after a minute.

     collectors_test                 the first two
     collectors_test helper          a worker that was let in finds no memory
     collectors_test stopper         the one that stopped the world does
     collectors_test full-helper     the same of a collection of the whole heap
     collectors_test full-stopper
     collectors_test segfit [...]    each of these in the segregated old space, --gc low-pause's
     collectors_test cycle           what the logs of two workers hold is marked by a cycle, and what
                                     one has left where it has to end, by all (gc/beside.c)
     collectors_test beside          ... which two workers mark beside the third, that runs and updates what they read;
                                     and the stack of a fiber, which one of them walks

     collectors_test asked           one that sleeps for want of work is woken for a large collection, and sleeps on
     collectors_test early           the threads of a program that has spawned nothing yet

   Exit status 0 where all holds; a FAIL line and 1 where something does not. */
#include "world.h"
#include "fiber.h"
#include "io_ops.h"
#include "scheduler.h"
#include "gc/gc.h"
#include "gc/collectors.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if RUNE_WORKERS
#define WORKERS 3
#define PIECES 3
#define FIELDS (PIECES * 4096)        /* three pieces of a large object (minor_many.c, FIELDS_EACH) */
static VM *vms[WORKERS];
static int fails;
static SysLock *lock;
static SysCond *changed;
#define LONG (8 * 4096)              /* eight parts of one (mark_many.c) */
enum { NOTHING, ONE_OBJECT, A_GIFT, CARDS, HELPER, STOPPER, FULL_OLD, FULL_YOUNG, FULL_MOVED, FULL_GIFT, FULL_HELPER, FULL_STOPPER, ASKED, ASKED_TOO, ASKED_SOON,
       CYCLE_REST, BESIDE_PART, BESIDE_BOTH, BESIDE_UPDATE, BESIDE_WAITED, BESIDE_STACK };
static int schedule;                 /* the number of the last */
static struct {
    int number;                      /* the schedule's; NOTHING: none is on */
    int came[WORKERS][AT__PLACES];   /* how often each worker came to each place */
    const Obj *first, *object;       /* of a collection of the whole heap: where who has all waits, and the one object that two come to */
    int begun;                       /* it has gone on from the first */
    int found;                       /* how many came to the one object */
    int refused;                     /* the one that has no memory has said so, or is about to */
    int over;
    int sleeps, woke;                /* the worker that sleeps for want of work: how often it was about to, and has woken */
    int asked;                       /* ... and it has been asked */
    int marks;                       /* the workers that mark beside the others, a bit each */
    int ran;                         /* the fiber runs whose stack is walked */
} now;
#define NOTE(e) do { sys_lock_take(lock); e; sys_cond_signal(changed, 1); sys_lock_give(lock); } while (0)
#define UNTIL(e) do { sys_lock_take(lock); while (!(e)) sys_cond_wait(changed, lock); sys_lock_give(lock); } while (0)
static int done;
#define BELOW_ZERO mk_int(-3)

static void fail(const char *what) {
    printf("FAIL %s (schedule %d)\n", what, schedule);
    fflush(stdout);
    fails++;
}
/* how many workers came to that place at least so many times */
static int times(int place, int least) {
    int n = 0;
    for (int k = 0; k < WORKERS; k++) n += now.came[k][place] >= least;
    return n;
}
static int came(int place) { return times(place, 1); }

/* A collection of the whole heap begins with who stopped the world, which has
   all there is: it waits at the object `first`, until the others have nothing,
   and gives them something as soon as it goes on. (Before that one it marks
   what the VM has of its own.) */
static int at_any(int k) { return now.came[k][AT_COPIED] + now.came[k][AT_MARKS]; }
/* The others have nothing, nor is there a gift for them: they wait for this
   collector's next. Who is in the middle of one comes by a place before long,
   and changed is signalled there. */
static int hungry(VM *vm) {
    const Together *t = &vm->shared->world->collectors->between;
    return __atomic_load_n(&t->hungry, __ATOMIC_ACQUIRE) >= WORKERS - 1 && together_wants(t, &vm->collector->gift);
}
static void full_at(VM *vm, int me, int place) {
    int mine, begun;
    if (place != AT_COPIED && place != AT_MARKS) return;
    if (vm->collector->at == now.first) { UNTIL(times(AT_STEPS, 2) >= WORKERS - 1); NOTE(now.begun = 1); return; }
    NOTE(begun = now.begun);
    if (!begun) return;
    switch (now.number) {
    case FULL_OLD:     /* whoever finds the object without its mark waits until another has too */
    case FULL_YOUNG:   /* ... or has copied it */
    case FULL_MOVED:
        if (vm->collector->at == now.object && place == (now.number == FULL_OLD ? AT_MARKS : AT_COPIED)) { NOTE(now.found++); UNTIL(now.found >= 2); }
        break;
    case FULL_GIFT:
        /* (what they were given before may have held nothing that had to be marked, and then they are to be given more) */
        if (me == 0 && at_any(0) >= 100) UNTIL(at_any(1) || at_any(2) || hungry(vm));
        break;
    case FULL_HELPER:  /* the first of those let in that has anything has no memory */
        if (place != AT_COPIED) break;
        if (me == 0) { UNTIL(now.refused); break; }
        NOTE(mine = !now.refused; now.refused = 1);
        if (mine) vm_no_memory(vm, NULL);
        break;
    case FULL_STOPPER:
        if (place != AT_COPIED) break;
        if (me != 0) { UNTIL(now.refused); break; }
        UNTIL(came(AT_COPIED) >= 2);
        NOTE(now.refused = 1);
        vm_no_memory(vm, NULL);
        break;
    }
}
static void until_marked(VM *vm);
static void cycle_at_any(VM *vm, int me, int place) {
    int n;
    if (now.number == BESIDE_WAITED) return;
    if (now.number == BESIDE_UPDATE) {   /* the suspension is updated by its evaluator, as one marks that has read its header */
        if (place == AT_GIVES) { NOTE(now.marks = 1 << 1); until_marked(vm); }
        if (place != AT_READS) return;
        Obj *o = (Obj *)(uintptr_t)cycle_at(vm);
        if (o == now.first && ++now.came[me][place] == 2) obj_name(o, FIBER_GONE);   /* ... and who had a fiber for a moment lets go of it */
        if (o != now.object || now.found) return;
        NOTE(now.found++);
        if (!obj_settles(o)) fail("somebody waits for a suspension");
        obj_is_ind(o, BELOW_ZERO);
        return;
    }
    if (now.number == BESIDE_PART) {   /* it is in the middle of a long object as a stop is asked for */
        if (place != AT_PARTS || me != 1) return;
        NOTE(n = ++now.came[me][place]);
        if (n != 4) return;
        NOTE(now.begun = 1; now.marks = 0);   /* (nor does it go on after that stop: under --gc-stress the world is stopped twice in a row, and it may run between) */
        while (!(vm_asked(vm) & INTERRUPT_STOP)) sys_time_sleep(1);
        return;
    }
    if (place == AT_PARTS && now.number == CYCLE_REST) {   /* who stopped the world has all there is, and waits until another has some of it */
        NOTE(n = ++now.came[me][place]);
        if (me == 0 && n == 100) UNTIL(came(AT_PARTS) >= 2);
    }
    if (place != AT_MARKS || cycle_at(vm) != now.object) return;
    if (now.number == BESIDE_STACK) {   /* it is in the middle of a stack that another wants, who is not to have it for all this time */
        NOTE(now.begun = 1);
        for (int i = 0, ran = 0; i < 200 && !ran; i++) { sys_time_sleep(1); NOTE(ran = now.ran); }
        NOTE(now.found = 1);
        return;
    }
    NOTE(now.found++);
    UNTIL(now.found >= 2);
}
void sched_at(Sched *s, int me, int place) { (void)s; (void)me; (void)place; }
void parking_at(void) { }
void world_at(VM *vm, int place) {
    if (place == AT_ASKS) NOTE(now.asked = now.number);
    if (place == AT_RESTS) {
        /* the second time it goes back to sleep; the third it is held here until it has been both asked and
           sent something, and the fourth until it has been asked */
        NOTE(now.sleeps++);
        if (now.sleeps == 3) UNTIL(now.asked == ASKED_TOO && now.begun);
        if (now.sleeps == 4) UNTIL(now.asked == ASKED_SOON);
        return;
    }
    if (place < AT_JOINED || !now.number) return;
    int me = vm->own->number, first, n;
    if (now.number >= CYCLE_REST) { cycle_at_any(vm, me, place); return; }
    NOTE(n = ++now.came[me][place]; first = place == AT_COPIED && came(AT_COPIED) == 1);
    if (now.number >= FULL_OLD) { full_at(vm, me, place); return; }
    if (now.number == A_GIFT) {
        /* the only one that has anything waits until the others have nothing --
           twice they come by before they look for a gift, together.h -- and,
           once it has given some of it, until another has copied, or has
           found nothing to copy in that */
        if (first && n == 1) UNTIL(times(AT_STEPS, 2) >= WORKERS - 1);
        if (place == AT_COPIED && n >= 100) UNTIL(came(AT_COPIED) >= 2 || hungry(vm));
    }
    if (n > 1) return;
    switch (now.number) {
    case ONE_OBJECT:   /* whoever has copied it waits until another has too */
        if (place == AT_COPIED) UNTIL(came(AT_COPIED) >= 2);
        break;
    case HELPER:       /* one of those let in has no memory, while the others have not told where their first copies are */
        if (me == 1 && place == AT_COPIED) { UNTIL(came(AT_COPIED) == WORKERS); NOTE(now.refused = 1); vm_no_memory(vm, NULL); }
        if (me != 1 && place == AT_COPIED) UNTIL(now.refused);
        break;
    case STOPPER:
        if (me == 0 && place == AT_COPIED) { UNTIL(came(AT_COPIED) == WORKERS); NOTE(now.refused = 1); vm_no_memory(vm, NULL); }
        if (me != 0 && place == AT_COPIED) UNTIL(now.refused);
        break;
    }
}

/* a worker with nothing of its own to do: it comes to every stop, and marks where it is to */
static void polls(SysThread *self, void *arg) {
    VM *vm = arg;
    (void)self;
    for (;;) {
        sys_lock_take(lock);
        int over = now.over, marks = now.marks >> vm->own->number & 1;
        sys_lock_give(lock);
        if (over) break;
        if (marks) (void)cycle_beside(vm, SIZE_MAX, SIZE_MAX);
        if (vm_asked(vm) & INTERRUPT_STOP) world_safepoint(vm);
        sys_time_sleep(1);
    }
    world_outside(vm);
}

static Obj *pair(VM *vm, Value a, Value b) {   /* (neither in the nursery, or nothing collected between) */
    Obj *o = vm_alloc_fields(vm, K_CON, 5, 2);
    obj_fill_field(o, 0, a);
    obj_fill_field(o, 1, b);
    return o;
}
static void begins(int number) {
    sys_lock_take(lock);
    memset(now.came, 0, sizeof now.came);
    now.begun = now.found = now.ran = 0;
    now.number = schedule = number;
    sys_lock_give(lock);
}
/* a block of the segregated space is nobody's once the sweep has listed them
   all, and after a collection of the nursery that of who stopped the world
   alone (collectors.c, cells_end). What is counted is held to what is there
   by --gc-verify's check, which is on */
static void none_kept(VM *vm, int from) {
    for (int i = from; i < WORKERS; i++) {
        const Collector *c = vm->shared->world->collectors->of[i];
        for (int k = 0; c && c->cells && k < SF_CLASSES; k++)
            if (c->cells[k].block) { fail("a collector keeps a block that others are given"); return; }
    }
}
static void collects(int number) {
    VM *vm = vms[0];
    begins(number);
    world_stopped(vm);
    collect_minor(vm);
    none_kept(vm, 1);
    world_go(vm);
    NOTE(now.number = NOTHING);
}
/* the whole heap: how many objects it marked or copied */
static uint64_t collects_all(int number) {
    VM *vm = vms[0];
    begins(number);
    world_stopped(vm);
    collect_pass(vm, vm->gc.size);
    uint64_t objects = vm->gc_counts.objects;
    none_kept(vm, 0);
    world_go(vm);
    NOTE(now.number = NOTHING);
    return objects;
}
/* the same again by who stops the world alone, which finds what is there: as many, and as many bytes */
static void each_once(uint64_t objects) {
    VM *vm = vms[0];
    size_t bytes = vm->gc.closed + vm->gc.los_bytes;
    collectors_are(vm->shared->world->collectors, 0, (size_t)1 << 30);
    uint64_t alone = collects_all(NOTHING);
    collectors_are(vm->shared->world->collectors, 0, 0);
    if (objects != alone) { printf("%llu objects by several, %llu by one\n", (unsigned long long)objects, (unsigned long long)alone); fail("an object is not marked once"); }
    if (bytes != vm->gc.closed + vm->gc.los_bytes) fail("the bytes that live are others where several count them");
}

/* A large object of three pieces, each field of which is one and the same
   young object, which two find before either has told: they are one still. */
static void one_object(VM *vm) {
    size_t large = vm_handle_new(vm, mk_ptr(vm_alloc_fields(vm, K_ARRAY, 0, FIELDS)));
    Obj *o = val_ptr(vm_handle_get(vm, large)), *x = pair(vm, mk_int(41), mk_int(42));
    for (uint32_t i = 0; i < FIELDS; i++) obj_fill_field(o, i, mk_ptr(x));
    collects(ONE_OBJECT);
    if (came(AT_COPIED) < 2) fail("one object was not copied by two");
    o = val_ptr(vm_handle_get(vm, large));
    x = val_ptr(obj_field(o, 0));
    if (heap_is_young(vm, x) || obj_kind(x) != K_CON || obj_len(x) != 2 || val_int(obj_field(x, 0)) != 41 || val_int(obj_field(x, 1)) != 42) fail("the copy of the object is not what it was");
    for (uint32_t i = 1; i < FIELDS; i++)
        if (val_ptr(obj_field(o, i)) != x) { fail("one object is two after a minor collection"); break; }
    vm_handle_free(vm, large);
}

/* One field, behind which lies a tree: whoever has it gives some to the others. */
enum { DEPTH = 12 };
static Value tree(VM *vm, int depth, int n) {
    if (!depth) return mk_int(n);
    Value l = tree(vm, depth - 1, 2 * n), r = tree(vm, depth - 1, 2 * n + 1);
    return mk_ptr(pair(vm, l, r));
}
static int right(VM *vm, Value v, int depth, int n) {
    if (!depth) return val_int(v) == n;
    if (!val_is_ptr(v) || heap_is_young(vm, val_ptr(v)) || obj_kind(val_ptr(v)) != K_CON) return 0;
    return right(vm, obj_field(val_ptr(v), 0), depth - 1, 2 * n) && right(vm, obj_field(val_ptr(v), 1), depth - 1, 2 * n + 1);
}
static int right_pair(VM *vm, Value v, int n) {
    return val_is_ptr(v) && !heap_is_young(vm, val_ptr(v)) && obj_kind(val_ptr(v)) == K_CON && obj_len(val_ptr(v)) == 2 && val_int(obj_field(val_ptr(v), 0)) == n;
}
static void a_gift(VM *vm) {
    size_t large = vm_handle_new(vm, mk_ptr(vm_alloc_fields(vm, K_ARRAY, 0, 4096)));
    Obj *o = val_ptr(vm_handle_get(vm, large));
    for (uint32_t i = 0; i < 4096; i++) obj_fill_field(o, i, mk_unit());
    obj_fill_field(o, 77, tree(vm, DEPTH, 1));
    collects(A_GIFT);
    if (came(AT_COPIED) < 2) fail("nobody was given anything by the one who had all");
    if (!right(vm, obj_field(val_ptr(vm_handle_get(vm, large)), 77), DEPTH, 1)) fail("a tree is another after a minor collection");
    vm_handle_free(vm, large);
}

/* Young objects that only fields of old ones lead to, whose cards the barrier
   marked: of a pair, and of a large object. */
static void cards(VM *vm) {
    size_t large = vm_handle_new(vm, mk_ptr(vm_alloc_fields(vm, K_ARRAY, 0, FIELDS))), small = vm_handle_new(vm, mk_ptr(pair(vm, mk_unit(), mk_unit())));
    Obj *o = val_ptr(vm_handle_get(vm, large));
    for (uint32_t i = 0; i < FIELDS; i++) obj_fill_field(o, i, mk_unit());
    collects(NOTHING);
    o = val_ptr(vm_handle_get(vm, large));
    Obj *p = val_ptr(vm_handle_get(vm, small));
    if (heap_is_young(vm, o) || heap_is_young(vm, p)) fail("what was kept is not old");
    for (uint32_t i = 0; i < FIELDS; i += 100) obj_set_field(vm, o, i, mk_ptr(pair(vm, mk_int(i), mk_unit())));
    obj_set_field(vm, p, 1, mk_ptr(pair(vm, mk_int(7), mk_unit())));
    collects(CARDS);
    o = val_ptr(vm_handle_get(vm, large));
    p = val_ptr(vm_handle_get(vm, small));
    for (uint32_t i = 0; i < FIELDS; i += 100)
        if (!right_pair(vm, obj_field(o, i), i)) { fail("what a dirty card of a large object leads to is lost"); break; }
    if (!right_pair(vm, obj_field(p, 1), 7)) fail("what a dirty card leads to is lost");
    vm_handle_free(vm, small);
    vm_handle_free(vm, large);
}

/* The whole heap: a long object, most fields of which are one and the same
   object, old or young, which two find before either has its mark set, or has
   told where its copy is. The first is another, for who has all to wait at,
   far enough before them for it to look around once it goes on; it has no
   fields, so that it is no gift. */
#define FROM 1024
static Obj *long_object(VM *vm, size_t large, Value second) {
    Obj *o = val_ptr(vm_handle_get(vm, large));
    for (uint32_t i = 0; i < obj_len(o); i++) obj_fill_field(o, i, mk_unit());
    obj_fill_field(o, 1, second);
    collects(NOTHING);
    o = val_ptr(vm_handle_get(vm, large));
    obj_set_field(vm, o, 0, mk_ptr(vm_alloc_string(vm, 8)));
    now.first = val_ptr(obj_field(o, 0));
    return o;
}
/* An old one is marked where it is if its block is full, and moved if
   there is little in that: a block is full of others, all dead by now */
enum { FULL_BLOCKS = 4096 };
static Value others(VM *vm, int n) {
    Value l = mk_unit();
    for (int i = 0; i < n; i++) {
        Value x = mk_ptr(pair(vm, mk_int(41), mk_int(42)));
        l = mk_ptr(pair(vm, x, l));
    }
    return l;
}
static void one_object_full(VM *vm, int number) {
    int young = number == FULL_YOUNG, among = number == FULL_OLD ? FULL_BLOCKS : 1;
    size_t large = vm_handle_new(vm, mk_ptr(vm_alloc_fields(vm, K_ARRAY, 0, LONG)));
    Obj *o = long_object(vm, large, others(vm, among));
    Value l = obj_field(o, 1);
    for (int i = 0; i < among / 2; i++) l = obj_field(val_ptr(l), 1);
    Value x = young ? mk_ptr(pair(vm, mk_int(41), mk_int(42))) : obj_field(val_ptr(l), 0);
    if (heap_is_young(vm, val_ptr(x)) != young) fail("the object is not as old as it is to be");
    now.object = val_ptr(x);
    obj_set_field(vm, o, 1, mk_unit());
    for (uint32_t i = FROM; i < LONG; i++) obj_set_field(vm, o, i, x);
    uint64_t objects = collects_all(number);
    if (now.found < 2) fail("one object was not found by two");
    o = val_ptr(vm_handle_get(vm, large));
    x = obj_field(o, FROM);
    if ((val_ptr(x) == now.object) != (number == FULL_OLD)) fail("the object is where it was, or is not, and should not be");
    if (!right_pair(vm, x, 41) || val_int(obj_field(val_ptr(x), 1)) != 42) fail("the object is not what it was");
    for (uint32_t i = FROM; i < LONG; i++)
        if (val_ptr(obj_field(o, i)) != val_ptr(x)) { fail("one object is two after a full collection"); break; }
    each_once(objects);
    vm_handle_free(vm, large);
}
static void a_gift_full(VM *vm) {   /* (an object of one part: what is given is of the tree) */
    size_t large = vm_handle_new(vm, mk_ptr(vm_alloc_fields(vm, K_ARRAY, 0, 4096)));
    (void)long_object(vm, large, tree(vm, DEPTH, 1));
    uint64_t objects = collects_all(FULL_GIFT);
    if (!at_any(1) && !at_any(2)) fail("nobody was given anything by the one who had all");
    if (!right(vm, obj_field(val_ptr(vm_handle_get(vm, large)), 1), DEPTH, 1)) fail("a tree is another after a full collection");
    each_once(objects);
    vm_handle_free(vm, large);
}

/* A full nursery is collected by a full collection where the last minor one
   promoted more than the last full one left, by more than 131,072 bytes
   (heap.c, full_cheaper): 100,000 bytes live, and in turn 160,000 and
   320,000 promoted. */
static size_t pairs(VM *vm, size_t bytes) {
    Value l = mk_unit();
    for (size_t made = 0; made < bytes; made += OBJ_SIZE_FIELDS(2)) l = mk_ptr(pair(vm, mk_int(1), l));
    return vm_handle_new(vm, l);
}
static int filled_by_full(VM *vm, size_t promotes) {
    size_t h = pairs(vm, promotes);
    collects(NOTHING);
    vm_handle_free(vm, h);
    uint64_t fulls = vm->gc.fulls;
    size_t made = vm->shared->gc_count;
    while (vm->shared->gc_count == made) (void)pair(vm, mk_int(1), mk_unit());
    return vm->gc.fulls != fulls;
}
static void cheaper(VM *vm) {
    collectors_are(vm->shared->world->collectors, 0, (size_t)1 << 17);
    size_t h = pairs(vm, 100000);
    vm_collect(vm);
    if (filled_by_full(vm, 160000)) fail("a full collection where it is the cheaper by little");
    vm_collect(vm);
    if (!filled_by_full(vm, 320000)) fail("a minor collection where a full one costs less");
    vm_handle_free(vm, h);
    collectors_are(vm->shared->world->collectors, 0, 0);
}

/* A cycle of the low-pause collector, whose snapshot has 600 old objects that
   the program reaches by two arrays alone. Before anything but the arrays has
   its mark two workers write over every field of theirs, one of them more often
   than its log has room for: the check of the snapshot (--gc-verify, check.c)
   finds each of the 600 marked as the cycle ends. */
enum { FIRST = 500, SECOND = 100 };
static void forgets(VM *w, size_t array) {
    Obj *o = val_ptr(vm_handle_get(w, array));
    for (uint32_t i = 0; i < obj_len(o); i++) obj_set_field(w, o, i, mk_unit());
}
static size_t of_pairs(VM *vm, uint32_t n, int from) {   /* an array of n pairs, which hold the numbers from `from` on */
    size_t h = vm_handle_new(vm, mk_ptr(vm_alloc_fields(vm, K_ARRAY, 0, n)));
    for (uint32_t i = 0; i < n; i++) obj_fill_field(val_ptr(vm_handle_get(vm, h)), i, mk_unit());
    for (uint32_t i = 0; i < n; i++) {
        Value p = mk_ptr(pair(vm, mk_int(from + (int)i), mk_unit()));
        obj_set_field(vm, val_ptr(vm_handle_get(vm, h)), i, p);
    }
    return h;
}
static void stresses(VM *vm, size_t every) {
    FOR_WORKERS(vm, k) { k->gc_stress = every; vm_alloc_limit(k); }
}
static void a_cycle(VM *vm) {
    size_t one = of_pairs(vm, FIRST, 0), two = of_pairs(vm, SECOND, 0);
    collects(NOTHING);
    vm->gc.stress_cycles = 1;
    world_stopped(vm);
    stresses(vm, 1);
    collect_minor(vm);
    if (!vm->gc.marking) fail("no cycle has begun");
    forgets(vms[1], one);
    forgets(vms[2], two);
    uint64_t before = vm->gc.cycles;
    for (int i = 0; i < 10000 && vm->gc.cycles == before; i++) collect_minor(vm);
    if (vm->gc.cycles == before) fail("the cycle does not end");
    stresses(vm, 0);
    world_go(vm);
    vm_handle_free(vm, one);
    vm_handle_free(vm, two);
}

/* A cycle begun in a stop, and ended by those that follow, `stops` of them at
   the most; and then what it has counted is what a collection of the whole heap
   by one finds. */
static void cycle_begins(VM *vm, int number) {
    begins(number);
    vm->gc.stress_cycles = 1;
    world_stopped(vm);
    stresses(vm, 1);
    collect_minor(vm);
    if (!vm->gc.marking || !cycle_gray(vm)) fail("no cycle has begun");
    world_go(vm);
}
static void counted_right(VM *vm) {
    size_t bytes = vm->gc.closed + vm->gc.los_bytes;
    collectors_are(vm->shared->world->collectors, 0, (size_t)1 << 30);
    (void)collects_all(NOTHING);
    collectors_are(vm->shared->world->collectors, 0, 0);
    if (bytes != vm->gc.closed + vm->gc.los_bytes) fail("the bytes that live are others where a cycle counts them");
}
static void cycle_over(VM *vm, int stops) {
    uint64_t before = vm->gc.cycles;
    NOTE(now.marks = 0);
    for (int i = 0; i < stops && vm->gc.cycles == before; i++) {
        world_stopped(vm);   /* (which collects as well, under --gc-stress) */
        if (vm->gc.cycles == before) collect_minor(vm);
        world_go(vm);
    }
    if (vm->gc.cycles == before) fail("a cycle does not end");
    NOTE(now.number = NOTHING);
    stresses(vm, 0);
}
static void cycle_ends(VM *vm, int stops) { cycle_over(vm, stops); counted_right(vm); }
/* After a_cycle: what its logs named is free by now, and the next cycle hears nothing of it */
static void another_cycle(VM *vm) {
    (void)collects_all(NOTHING);
    size_t h = of_pairs(vm, 500, 0);
    collects(NOTHING);
    cycle_begins(vm, NOTHING);
    cycle_ends(vm, 10000);
    vm_handle_free(vm, h);
}
/* The program asks for a full collection while a cycle marks: all that is left
   is marked in that stop, by those who wait for its end too, two of whom find
   one object before either has set its mark. */
enum { LEAD = 6000 };
static Value a_pair(VM *vm) { return mk_ptr(pair(vm, mk_int(41), mk_int(42))); }
static size_t to_one(VM *vm, Value (*made)(VM *vm)) {   /* so many old pairs, each of which holds now.object */
    size_t h = of_pairs(vm, LEAD, 0);
    Value x = made(vm);
    for (uint32_t i = 0; i < LEAD; i++) obj_set_field(vm, val_ptr(obj_field(val_ptr(vm_handle_get(vm, h)), i)), 1, x);
    collects(NOTHING);
    now.object = val_ptr(obj_field(val_ptr(obj_field(val_ptr(vm_handle_get(vm, h)), 0)), 1));
    return h;
}
static void rest_of_cycle(VM *vm) {
    size_t h = to_one(vm, a_pair);
    cycle_begins(vm, CYCLE_REST);
    uint64_t before = vm->gc.cycles;
    world_stopped(vm);
    if (!cycle_complete(vm) || vm->gc.marking || vm->gc.cycles != before + 1) fail("a cycle does not end where it has to");
    world_go(vm);
    if (came(AT_PARTS) < 2) fail("nobody helps to mark what a cycle has left");
    if (now.found < 2) fail("one object was not found by two");
    NOTE(now.number = NOTHING);
    stresses(vm, 0);
    counted_right(vm);
    vm_handle_free(vm, h);
}

/* Until nothing is left to be marked, and nobody has any in hand */
static void until_marked(VM *vm) {
    for (int left = 1; left; ) {
        sys_time_sleep(1);
        world_heap_take(vm);
        left = cycle_gray(vm) || vm->gc.nbeside;
        world_heap_give(vm);
    }
}
/* One is in the middle of a long object as a stop is asked for: what it has
   left is the pool's in that stop, and another goes on with it. The next stop
   after that one is done ends the cycle. */
static void a_part_beside(VM *vm) {
    size_t large = vm_handle_new(vm, mk_ptr(vm_alloc_fields(vm, K_ARRAY, 0, LONG)));
    for (uint32_t i = 0; i < LONG; i++) obj_fill_field(val_ptr(vm_handle_get(vm, large)), i, i % 16 ? mk_unit() : mk_ptr(pair(vm, mk_int((int)i), mk_unit())));
    collects(NOTHING);
    cycle_begins(vm, BESIDE_PART);
    NOTE(now.marks = 1 << 1);
    UNTIL(now.begun);
    world_stopped(vm);
    const GcState *g = &vm->gc;
    if (g->nbeside || g->ngray_parts != 1 || !g->gray_parts[0].at || g->gray_parts[0].end != LONG) fail("the rest of a long object is not left to the others");
    NOTE(now.marks = 1 << 2);
    uint64_t before = g->cycles;
    collect_minor(vm);
    if (g->cycles != before) fail("a cycle ends where something is left to be marked");
    world_go(vm);
    until_marked(vm);
    cycle_ends(vm, 1);
    vm_handle_free(vm, large);
}
/* Two find one object, before either has set its mark */
static void both_beside(VM *vm) {
    size_t h = to_one(vm, a_pair);
    cycle_begins(vm, BESIDE_BOTH);
    NOTE(now.marks = 1 << 1 | 1 << 2);
    until_marked(vm);
    if (now.found < 2) fail("one object was not found by two");
    cycle_ends(vm, 1);
    vm_handle_free(vm, h);
}

/* Two suspensions under evaluation, whose value is a number below 0, which has
   the top bit of a fiber's name: one is updated between a marker's look at its
   header and that at its first word, and the other, which somebody waits for or
   nobody, has its value but does not say so yet for as long as the others mark. And
   a fiber whose name another has taken out of its object for a moment
   (FIBER_HELD). `state`: the second one's */
static Value suspended(VM *vm) {
    Obj *o = vm_alloc_fields(vm, K_THUNK, THUNK_BLACKHOLE, 1);
    obj_fill_field(o, 0, THUNK_NOBODY);
    return mk_ptr(o);
}
static Value two_suspended(VM *vm) {
    Obj *f = vm_alloc_fields(vm, K_THUNK, THUNK_FIBER, 1);
    obj_fill_field(f, 0, FIBER_GONE);
    Value one = suspended(vm), two = suspended(vm);
    return mk_ptr(pair(vm, mk_ptr(pair(vm, one, two)), mk_ptr(f)));
}
static void updated_beside(VM *vm, uint16_t state) {
    size_t h = to_one(vm, two_suspended);
    const Obj *both = val_ptr(obj_field(now.object, 0));
    Obj *slow = val_ptr(obj_field(both, 0)), *fiber = val_ptr(obj_field(now.object, 1));
    now.object = val_ptr(obj_field(both, 1));
    now.first = fiber;
    vm->shared->sched.used = vm->prog.suspends = 1;
    vm_view(vm);
    cycle_begins(vm, BESIDE_UPDATE);
    if (!(vm->view.thunks & THUNKS_OWNED)) fail("suspensions have no owners");
    obj_set_contag(slow, state);
    obj_name(fiber, FIBER_HELD);
    vm_update_slow(vm, slow, BELOW_ZERO);   /* (and at AT_GIVES the other marks everything) */
    if (cycle_gray(vm) || !now.found || obj_field(fiber, 0) != FIBER_GONE) fail("no marker came to a suspension, or to the fiber");
    cycle_over(vm, 1);   /* (a full collection goes past an indirection, and counts less) */
    vm->shared->sched.used = vm->prog.suspends = 0;
    vm_view(vm);
    vm_handle_free(vm, h);
}

/* A suspension that a fiber waits for, which nothing else leads to, is looked
   at as its evaluator asks whether anybody waits, in the middle of obj_settles: the
   cycle has that fiber all the same, for the evaluator may still wait for the
   scheduler's lock at the cycle's end */
static Value one_suspended(VM *vm) { return mk_ptr(pair(vm, suspended(vm), mk_unit())); }
static void waited_beside(VM *vm) {
    size_t h = to_one(vm, one_suspended);
    Obj *o = val_ptr(obj_field(now.object, 0));
    Fiber *f = calloc(1, sizeof *f), **all = &vm->shared->fibers;
    Value *stack = calloc(64, sizeof *stack);
    if (!f || !stack) { fail("no memory"); free(f); free(stack); return; }
    f->object = f->local = f->value = f->wait = mk_unit();
    f->state = FIBER_WAITS;
    f->stack = stack;
    f->stack_cap = 64;
    f->stack[f->sp++] = mk_ptr(o);
    f->stack[f->sp++] = obj_field(o, 0);
    f->next = *all;
    *all = f;
    obj_name(o, thunk_owned(f) | THUNK_WAITS);
    obj_set_contag(o, THUNK_BLACKHOLE | THUNK_WAITED);
    vm->shared->sched.used = vm->prog.suspends = 1;
    vm_view(vm);
    cycle_begins(vm, BESIDE_WAITED);
    obj_set_contag(o, THUNK_UPDATED | THUNK_WAITED);
    NOTE(now.marks = 1 << 1);
    until_marked(vm);
    obj_set_contag(o, THUNK_BLACKHOLE | THUNK_WAITED);
    cycle_over(vm, 3);
    if (f->state != FIBER_WAITS) fail("a cycle has lost who waits for a suspension");
    vm->shared->sched.used = vm->prog.suspends = 0;
    vm_view(vm);
    obj_name(o, THUNK_NOBODY);
    while (*all != f) all = &(*all)->next;
    *all = f->next;
    free(stack);
    free(f);
    vm_handle_free(vm, h);
}

/* A fiber waits, and what is on its stack is held by nothing else: one that
   marks walks it as another worker is about to run the fiber, which waits
   until that is done, and then takes everything from there */
enum { HELD = 64 };
static void a_stack_beside(VM *vm) {
    Fiber *f = calloc(1, sizeof *f);
    size_t h = of_pairs(vm, HELD, 0), to = vm_handle_new(vm, mk_ptr(vm_alloc_fields(vm, K_ARRAY, 0, HELD)));
    if (!f || !(f->stack = calloc(HELD, sizeof *f->stack))) { fail("no memory for a fiber"); return; }
    for (uint32_t i = 0; i < HELD; i++) obj_fill_field(val_ptr(vm_handle_get(vm, to)), i, mk_unit());
    collects(NOTHING);
    for (uint32_t i = 0; i < HELD; i++) f->stack[i] = obj_field(val_ptr(vm_handle_get(vm, h)), i);
    now.object = val_ptr(f->stack[HELD / 2]);
    vm_handle_free(vm, h);
    f->object = f->local = f->value = f->wait = mk_unit();
    f->sp = f->stack_cap = f->stack_clean = HELD;
    f->state = FIBER_PARKED;
    f->epoch = vm->shared->sched.epoch - 2;
    f->next = vm->shared->fibers;
    vm->shared->fibers = f;
    vm->shared->sched.used = 1;
    gc_fiber_later(vm, f);
    cycle_begins(vm, BESIDE_STACK);
    if (!fiber_due(vm, f)) fail("the stack of one that waits is walked in the stop");
    NOTE(now.marks = 1 << 1);
    UNTIL(now.begun);
    gc_fiber_shade(vm, f);
    NOTE(now.ran = 1);
    if (!now.found) fail("a fiber runs while its stack is walked");
    if (fiber_due(vm, f)) fail("a stack was walked, and its fiber does not say so");
    for (uint32_t i = 0; i < HELD; i++) obj_set_field(vm, val_ptr(vm_handle_get(vm, to)), i, f->stack[i]);
    f->sp = 0;
    until_marked(vm);
    cycle_ends(vm, 1);
    f->state = FIBER_ENDED;
    vm->shared->sched.used = 0;
    vm_handle_free(vm, to);
}
/* Old pairs with a free cell beside each, and as many young ones: what a
   collection of the whole heap copies goes into none of those cells, for the
   pairs beside them have no mark before they are found (gc/together.h,
   forward_marked). */
static void half_empty(VM *vm) {
    enum { PAIRS = 1000 };
    size_t h = of_pairs(vm, PAIRS, 0);
    (void)collects_all(NOTHING);
    for (uint32_t i = 1; i < PAIRS; i += 2) obj_set_field(vm, val_ptr(vm_handle_get(vm, h)), i, mk_unit());
    (void)collects_all(NOTHING);
    size_t young = of_pairs(vm, PAIRS / 2, PAIRS);
    (void)collects_all(NOTHING);
    for (uint32_t i = 0; i < PAIRS; i += 2)
        if (!right_pair(vm, obj_field(val_ptr(vm_handle_get(vm, h)), i), (int)i)
            || !right_pair(vm, obj_field(val_ptr(vm_handle_get(vm, young)), i / 2), (int)(PAIRS + i / 2))) { fail("a copy is where an old object was"); break; }
    vm_handle_free(vm, young);
    vm_handle_free(vm, h);
}

/* A worker that sleeps in its context for want of work (fiber.c, rests) */
static void rests(SysThread *self, void *arg) {
    VM *vm = arg;
    (void)self;
    world_inside(vm);
    (void)fiber_io(vm);
    for (int i = 0; i < 3; i++) {
        world_rests(vm, INT64_MAX);
        NOTE(now.woke++);
    }
    world_outside(vm);
}
static const SharedCounts *said_minor(void) { return &vms[0]->shared->world->collectors->said[SAID_MINOR]; }
static size_t a_list(VM *vm, int64_t n) {
    size_t h = vm_handle_new(vm, mk_unit());
    for (int64_t i = 0; i < n; i++) {
        Value p = mk_ptr(pair(vm, mk_int(i), mk_unit()));
        obj_set_field(vm, val_ptr(p), 1, vm_handle_get(vm, h));
        vm_handle_set(vm, h, p);
    }
    return h;
}
static void asked(VM *vm) {
    UNTIL(now.sleeps == 1);
    /* it alone can help: the others of this test are told to go first */
    size_t h = a_list(vm, 1000);
    collects(ASKED);
    if (said_minor()->woken != 1 || said_minor()->joined != 1) fail("one that sleeps is not asked, or does not come");
    UNTIL(now.sleeps == 2);
    if (now.woke) fail("one that was asked to help goes on as if there were work for it");
    vm_handle_free(vm, h);
    io_wake(vms[1]->io, NULL);
    UNTIL(now.sleeps == 3);
    if (now.woke != 1) fail("one that was sent something sleeps on");
    /* the same at once: what it was sent must not be lost among it */
    collectors_are(vm->shared->world->collectors, 0, 1);
    h = a_list(vm, 1000);
    begins(ASKED_TOO);
    world_stopped(vm);
    io_wake(vms[1]->io, NULL);
    collect_minor(vm);
    world_go(vm);
    if (said_minor()->woken != 2) fail("one that is about to sleep is not asked");
    NOTE(now.begun = 1);
    UNTIL(now.sleeps == 4);
    if (now.woke != 2) fail("it does not hear what it was sent as it was asked");
    vm_handle_free(vm, h);
    /* asked before it sleeps, which it looks for once it has said that it does: who asked waits for it here */
    collectors_are(vm->shared->world->collectors, 0, 0);
    h = a_list(vm, 1000);
    collects(ASKED_SOON);
    UNTIL(now.sleeps == 5);
    if (said_minor()->woken != 3 || now.woke != 2) fail("one that is asked before it sleeps does not come, or goes on");
    vm_handle_free(vm, h);
    io_wake(vms[1]->io, NULL);
    UNTIL(now.woke == 3);
}
/* The program has one thread, and a collection that is large begins the others' */
static void early(VM *vm) {
    const World *w = vm->shared->world;
    for (int i = 0; i < 3; i++) {
        size_t h = a_list(vm, 1000);
        collects(NOTHING);
        vm_handle_free(vm, h);
    }
    if (w->early != WORKERS - 1 || said_minor()->woken != 3 * (WORKERS - 1) || said_minor()->joined != 3 * (WORKERS - 1)) fail("a large collection does not begin the others' threads, each once");
    if (w->started || w->begun || sched_sleepers(w->queues) != 0) fail("they are taken for workers of the program");
}

static int over(void);
#define SAID "said.txt"              /* the file, where the test runs, that stands for the standard error */
static void refused(VMHost *host, VM *vm, int status, int ended) {
    char line[200] = "";
    (void)host; (void)ended;
    fflush(stderr);
    FILE *f = fopen(SAID, "r");
    if (!f || !fgets(line, sizeof line, f)) fail("the program ends without a word");
    else if (strcmp(line, "runevm: out of memory\n") != 0) { printf("%s", line); fail("the program ends with another message"); }
    if (f) fclose(f);
    remove(SAID);
    if (status != 2) fail("a program that has no memory ends with another status");
    if (vm->own->number != 0) fail("another ends the program than the one that stopped the world");
    exit(over());
}
static void no_room(VM *vm, int number) {
    static VMHost host = {NULL, refused};
    int full = number >= FULL_OLD;
    size_t large = vm_handle_new(vm, mk_ptr(vm_alloc_fields(vm, K_ARRAY, 0, LONG)));
    if (full) {
        Obj *o = long_object(vm, large, mk_unit());
        for (uint32_t i = FROM; i < LONG; i += 64) obj_set_field(vm, o, i, mk_ptr(pair(vm, mk_int(1), mk_int(2))));
    } else {
        Obj *o = val_ptr(vm_handle_get(vm, large));
        for (uint32_t i = 0; i < LONG; i++) obj_fill_field(o, i, i % 64 ? mk_unit() : mk_ptr(pair(vm, mk_int(1), mk_int(2))));
    }
    if (!freopen(SAID, "w", stderr)) { fail("no file for the standard error"); return; }
    vm->shared->host = &host;
    if (full) (void)collects_all(number); else collects(number);
    fail("a collection comes to its end without the memory it needs");
}

static void watch(SysThread *self, void *arg) {
    (void)self; (void)arg;
    for (int i = 0; i < 600; i++) {
        if (__atomic_load_n(&done, __ATOMIC_SEQ_CST)) return;
        sys_time_sleep(100000);
    }
    printf("FAIL a collection that never ends (schedule %d)\n", schedule);
    fflush(stdout);
    _Exit(1);
}
static SysThread *watcher;
static int over(void) {
    __atomic_store_n(&done, 1, __ATOMIC_SEQ_CST);
    sys_thread_join(watcher);
    printf(fails ? "collectors_test: %d failed\n" : "collectors_test: all passed\n", fails);
    return fails != 0;
}

int main(int argc, char **argv) {
    int segfit = argc > 1 && strcmp(argv[1], "segfit") == 0;
    argc -= segfit;
    argv += segfit;
    int cycle = argc > 1 && strcmp(argv[1], "cycle") == 0, beside = argc > 1 && strcmp(argv[1], "beside") == 0, sleeper = argc > 1 && strcmp(argv[1], "asked") == 0, alone = argc > 1 && strcmp(argv[1], "early") == 0;
    lock = sys_lock_new();
    changed = sys_cond_new();
    VM *vm = vm_new();
    if (!vm || !lock || !changed) return 2;
    vm_init(vm, (size_t)4 << 20);
    vm_grow_stack(vm, 64);
    vm->gc.old_kind = segfit || cycle || beside ? OLD_SEGFIT : OLD_IMMIX;
    const char *why = world_make(vm, WORKERS, NULL);
    if (why) { printf("FAIL %s\n", why); return 1; }
    heap_nursery(vm, (size_t)1 << 20);
    int n = 0;
    FOR_WORKERS(vm, k) vms[n++] = k;
    collectors_are(vm->shared->world->collectors, 0, 0);   /* (the others are asked, whatever there is to copy) */
    vm->shared->gc_verify = 1;
    watcher = sys_thread_start(watch, NULL, (size_t)1 << 20);
    SysThread *t[WORKERS];
    world_inside(vm);
    if (alone) { early(vm); return over(); }
    vm->shared->world->started = 1;   /* (the threads are the test's own: no collection is to begin any) */
    if (sleeper) {
        if (!(t[1] = sys_thread_start(rests, vms[1], (size_t)1 << 20))) { fail("no thread"); return over(); }
        asked(vm);
        world_outside(vm);
        sys_thread_join(t[1]);
        return over();
    }
    for (int i = 1; i < WORKERS; i++) world_inside(vms[i]);
    for (int i = 1; i < WORKERS; i++) if (!(t[i] = sys_thread_start(polls, vms[i], (size_t)1 << 20))) { fail("no thread"); return over(); }
    if (cycle) { a_cycle(vm); another_cycle(vm); rest_of_cycle(vm); }
    else if (beside) { a_part_beside(vm); both_beside(vm); updated_beside(vm, THUNK_BLACKHOLE); updated_beside(vm, THUNK_BLACKHOLE | THUNK_WAITED); waited_beside(vm); a_stack_beside(vm); }
    else if (argc > 1) {
        int whole = strncmp(argv[1], "full-", 5) == 0;
        no_room(vm, strcmp(argv[1] + (whole ? 5 : 0), "helper") == 0 ? whole ? FULL_HELPER : HELPER : whole ? FULL_STOPPER : STOPPER);
    } else {
        one_object(vm);
        a_gift(vm);
        cards(vm);
        one_object_full(vm, FULL_OLD);
        one_object_full(vm, FULL_YOUNG);
        if (!segfit) one_object_full(vm, FULL_MOVED);   /* (the segregated space moves nothing) */
        a_gift_full(vm);
        half_empty(vm);
        if (!segfit) cheaper(vm);                       /* (nor is a full collection ever chosen there) */
    }
    NOTE(now.over = 1);
    world_outside(vm);
    for (int i = 1; i < WORKERS; i++) sys_thread_join(t[i]);
    return over();
}
#else
int main(void) { printf("collectors_test: this build runs one worker\n"); return 0; }
#endif

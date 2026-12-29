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

   Exit status 0 where all holds; a FAIL line and 1 where something does not. */
#include "world.h"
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
enum { NOTHING, ONE_OBJECT, A_GIFT, CARDS, HELPER, STOPPER, FULL_OLD, FULL_YOUNG, FULL_MOVED, FULL_GIFT, FULL_HELPER, FULL_STOPPER };
static int schedule;                 /* the number of the last */
static struct {
    int number;                      /* the schedule's; NOTHING: none is on */
    int came[WORKERS][AT__PLACES];   /* how often each worker came to each place */
    const Obj *first, *object;       /* of a collection of the whole heap: where who has all waits, and the one object that two come to */
    int begun;                       /* it has gone on from the first */
    int found;                       /* how many came to the one object */
    int refused;                     /* the one that has no memory has said so, or is about to */
    int over;
} now;
#define NOTE(e) do { sys_lock_take(lock); e; sys_cond_signal(changed, 1); sys_lock_give(lock); } while (0)
#define UNTIL(e) do { sys_lock_take(lock); while (!(e)) sys_cond_wait(changed, lock); sys_lock_give(lock); } while (0)
static int done;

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
        if (me == 0 && at_any(0) == 100) UNTIL(at_any(1) || at_any(2));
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
void sched_at(Sched *s, int me, int place) { (void)s; (void)me; (void)place; }
void parking_at(void) { }
void world_at(VM *vm, int place) {
    if (place < AT_JOINED || !now.number) return;
    int me = vm->own->number, first, n;
    NOTE(n = ++now.came[me][place]; first = place == AT_COPIED && came(AT_COPIED) == 1);
    if (now.number >= FULL_OLD) { full_at(vm, me, place); return; }
    if (now.number == A_GIFT) {
        /* the only one that has anything waits until the others have nothing --
           twice they come by before they look for a gift, together.h -- and,
           once it has given some of it, until another has copied */
        if (first && n == 1) UNTIL(times(AT_STEPS, 2) >= WORKERS - 1);
        if (place == AT_COPIED && n == 100) UNTIL(came(AT_COPIED) >= 2);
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

/* a worker with nothing of its own to do: it comes to every stop */
static void polls(SysThread *self, void *arg) {
    VM *vm = arg;
    (void)self;
    for (;;) {
        sys_lock_take(lock);
        int over = now.over;
        sys_lock_give(lock);
        if (over) break;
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
    now.begun = now.found = 0;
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

/* Every part of a large object has young objects of its own, so that each of the three copies. */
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
    lock = sys_lock_new();
    changed = sys_cond_new();
    VM *vm = vm_new();
    if (!vm || !lock || !changed) return 2;
    vm_init(vm, (size_t)4 << 20);
    vm_grow_stack(vm, 64);
    vm->gc.old_kind = segfit ? OLD_SEGFIT : OLD_IMMIX;
    const char *why = world_make(vm, WORKERS, NULL);
    if (why) { printf("FAIL %s\n", why); return 1; }
    heap_nursery(vm, (size_t)1 << 20);
    int n = 0;
    FOR_WORKERS(vm, k) vms[n++] = k;
    collectors_are(vm->shared->world->collectors, 0, 0);   /* (the others are asked, whatever there is to copy) */
    vm->shared->gc_verify = 1;
    watcher = sys_thread_start(watch, NULL, (size_t)1 << 20);
    SysThread *t[WORKERS];
    for (int i = 0; i < WORKERS; i++) world_inside(vms[i]);
    for (int i = 1; i < WORKERS; i++) if (!(t[i] = sys_thread_start(polls, vms[i], (size_t)1 << 20))) { fail("no thread"); return over(); }
    if (argc > 1) {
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

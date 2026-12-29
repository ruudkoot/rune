/* A test of the minor collection of several workers (runtime/gc/minor_many.c),
   in C: what two collectors do to one object that both have found, that one
   with nothing to do is given some of what another has, and how a program ends
   where a collector finds no memory while the others are in the middle of their part.

   The runtime is compiled with its places (RUNE_PLACES): world_at below holds
   a collector there until another is where the schedule has it, so that a
   schedule comes about every time, whatever the machine does meanwhile. A
   collection that never ends, ends the test after a minute.

     collectors_test            the first two
     collectors_test helper     a worker that was let in finds no memory
     collectors_test stopper    the one that stopped the world does

   Exit status 0 where all holds; a FAIL line and 1 where something does not. */
#include "world.h"
#include "gc/gc.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if RUNE_WORKERS
#define WORKERS 3
#define PARTS 3
#define FIELDS (PARTS * 4096)        /* three pieces of a large object (minor_many.c, FIELDS_EACH) */
static VM *vms[WORKERS];
static int fails;
static SysLock *lock;
static SysCond *changed;
enum { NOTHING, ONE_OBJECT, A_GIFT, CARDS, HELPER, STOPPER };
static int schedule;                 /* the number of the last */
static struct {
    int number;                      /* the schedule's; NOTHING: none is on */
    int came[WORKERS][AT__PLACES];   /* how often each worker came to each place */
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

void sched_at(Sched *s, int me, int place) { (void)s; (void)me; (void)place; }
void parking_at(void) { }
void world_at(VM *vm, int place) {
    if (place < AT_JOINED || !now.number) return;
    int me = vm->own->number, first, n;
    NOTE(n = ++now.came[me][place]; first = place == AT_COPIED && came(AT_COPIED) == 1);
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
static void collects(int number) {
    VM *vm = vms[0];
    sys_lock_take(lock);
    memset(now.came, 0, sizeof now.came);
    now.number = schedule = number;
    sys_lock_give(lock);
    world_stopped(vm);
    collect_minor(vm);
    world_go(vm);
    NOTE(now.number = NOTHING);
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
    size_t large = vm_handle_new(vm, mk_ptr(vm_alloc_fields(vm, K_ARRAY, 0, FIELDS)));
    Obj *o = val_ptr(vm_handle_get(vm, large));
    for (uint32_t i = 0; i < FIELDS; i++) obj_fill_field(o, i, i % 64 ? mk_unit() : mk_ptr(pair(vm, mk_int(1), mk_int(2))));
    if (!freopen(SAID, "w", stderr)) { fail("no file for the standard error"); return; }
    vm->shared->host = &host;
    collects(number);
    fail("a collection comes to its end without the memory it needs");
}

static void watch(SysThread *self, void *arg) {
    (void)self; (void)arg;
    for (int i = 0; i < 600; i++) {
        if (__atomic_load_n(&done, __ATOMIC_SEQ_CST)) return;
        sys_time_sleep(100000);
    }
    printf("FAIL a minor collection that never ends (schedule %d)\n", schedule);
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
    lock = sys_lock_new();
    changed = sys_cond_new();
    VM *vm = vm_new();
    if (!vm || !lock || !changed) return 2;
    vm_init(vm, (size_t)4 << 20);
    vm_grow_stack(vm, 64);
    vm->gc.old_kind = OLD_IMMIX;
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
    if (argc > 1) no_room(vm, strcmp(argv[1], "helper") == 0 ? HELPER : STOPPER);
    else { one_object(vm); a_gift(vm); cards(vm); }
    NOTE(now.over = 1);
    world_outside(vm);
    for (int i = 1; i < WORKERS; i++) sys_thread_join(t[i]);
    return over();
}
#else
int main(void) { printf("collectors_test: this build runs one worker\n"); return 0; }
#endif

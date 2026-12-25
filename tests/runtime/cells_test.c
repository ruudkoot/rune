/* The field of an object that several threads read and write at once, by
   the operations of runtime/value.h (A field that fibers share; docs/ir.md,
   What fibers share; the concurrent-runtime roadmap's D46 to D48), which
   the primitives atomic_* are made of:

   * a read gives a value that some thread stored, whole: the two halves of
     every value stored agree, so half of one and half of another would
     show. The stores are the plain ones of `:=` too, and the reads those of
     a vector made of an array;
   * no exchange, no swap and no sum made with a swap is lost;
   * a swap fails where the field holds another word, and never where it
     holds the one it was given;
   * two threads that each exchange a field and then read the other's do not
     both read what was there before, which plain stores allow.

   What is stored is a number, so the barrier has nothing to do and the
   threads share one VM, in which nothing is allocated while they run.
   Under ThreadSanitizer (concurrency/tsan/cells) the plain stores are left
   out: C calls one beside another thread's read a race, whatever the
   machine makes of it, and workers bring stores that are none (the
   roadmap's M16). */
#include "vm.h"
#include "sys/sys.h"

#include <stdio.h>
#include <stdlib.h>

#if defined(__SANITIZE_THREAD__)
#define PLAIN_STORES 0
#elif defined(__has_feature)
#if __has_feature(thread_sanitizer)
#define PLAIN_STORES 0
#endif
#endif
#ifndef PLAIN_STORES
#define PLAIN_STORES 1
#endif

enum { THREADS = 4, ROUNDS = 50000, CELLS = 64 };

static int fails;   /* the main thread's alone */
#define CHECK(what, cond) do { if (!(cond)) { printf("FAIL %s (%s:%d)\n", what, __FILE__, __LINE__); fails++; } } while (0)

typedef struct { VM *vm; Obj *o; int me; uint64_t seen; int bad; } Thread;

static void run(void (*body)(SysThread *, void *), Thread *t, VM *vm, Obj *o, int n) {
    SysThread *id[THREADS];
    for (int i = 0; i < n; i++) {
        t[i] = (Thread){ vm, o, i, 0, 0 };
        id[i] = sys_thread_start(body, &t[i], 1 << 20);
        if (!id[i]) { printf("no thread\n"); exit(2); }
    }
    for (int i = 0; i < n; i++) sys_thread_join(id[i]);
}

/* a value whose halves agree: k in the word's bits 1 to 24 and 33 to 56 */
static Value twice(int64_t k) { return mk_imm(k << 32 | k); }
static int whole(Value v) { return val_imm(v) >> 32 == (val_imm(v) & 0xffffffff); }

/* half of the threads store, half read every field, as p_array_to_vector does */
static void words(SysThread *self, void *arg) {
    (void)self;
    Thread *t = arg;
    for (int n = 0; n < ROUNDS; n++) {
        uint64_t i = (uint64_t)n % CELLS;
        if (t->me % 2 == 0) {
            Value v = twice((int64_t)(n * 251 + t->me) & 0xffffff);
            if (PLAIN_STORES && n % 3 != 0) obj_set_field(t->vm, t->o, i, v);
            else obj_exchange_field(t->vm, t->o, i, v);
        } else if (!whole(n % 2 ? obj_field_whole(t->o, i) : obj_field_atomic(t->o, i))) t->bad++;
    }
}

/* field 0 is a sum, field 1 holds one token that goes round */
static void counts(SysThread *self, void *arg) {
    (void)self;
    Thread *t = arg;
    for (int n = 0; n < ROUNDS; n++) {
        for (;;) {
            Value old = obj_field_atomic(t->o, 0);
            if (obj_swap_field(t->vm, t->o, 0, old, mk_imm(val_imm(old) + t->me + 1))) break;
        }
        t->seen += (uint64_t)val_imm(obj_exchange_field(t->vm, t->o, 1, mk_imm((int64_t)n * THREADS + t->me)));
    }
}

/* until the other is in round n; its thread may have no processor */
static void meet(Obj *o, uint64_t i, int64_t n) {
    for (int tries = 1; val_imm(obj_field_atomic(o, i)) < n; tries++)
        if (tries % 1024 == 0) sys_time_sleep(1);
}
/* fields 0 and 1 are the two cells, 2 and 3 the round each thread is in:
   where both read the other's cell from before its exchange, neither came
   first */
static void orders(SysThread *self, void *arg) {
    (void)self;
    Thread *t = arg;
    uint64_t mine = (uint64_t)t->me, theirs = 1 - mine;
    for (int64_t n = 1; n <= ROUNDS / 5; n++) {
        obj_exchange_field(t->vm, t->o, 2 + mine, mk_imm(n));
        meet(t->o, 2 + theirs, n);
        obj_exchange_field(t->vm, t->o, mine, mk_imm(n));
        int64_t other = val_imm(obj_field_atomic(t->o, theirs));
        /* what it read, for the other to judge with its own: the two meet
           again before the next round */
        obj_exchange_field(t->vm, t->o, 4 + mine, mk_imm(other));
        obj_exchange_field(t->vm, t->o, 6 + mine, mk_imm(n));
        meet(t->o, 6 + theirs, n);
        if (other < n && val_imm(obj_field_atomic(t->o, 4 + theirs)) < n) t->bad++;
    }
}

int main(void) {
#if UINTPTR_MAX > UINT32_MAX
    VM *vm = calloc(1, sizeof(VM));
    if (!vm) return 2;
    vm_init(vm, 1 << 16);
    Thread t[THREADS];

    Obj *o = vm_alloc_fields(vm, K_ARRAY, 0, CELLS);
    for (uint32_t i = 0; i < CELLS; i++) obj_fill_field(o, i, twice(0));
    run(words, t, vm, o, THREADS);
    for (int i = 0; i < THREADS; i++) CHECK("every value read was stored whole", t[i].bad == 0);

    for (uint32_t i = 0; i < CELLS; i++) obj_fill_field(o, i, mk_imm(0));
    run(counts, t, vm, o, THREADS);
    CHECK("no sum is lost", val_imm(obj_field(o, 0)) == (int64_t)ROUNDS * (THREADS * (THREADS + 1) / 2));
    uint64_t seen = (uint64_t)val_imm(obj_field(o, 1)), put = 0;
    for (int i = 0; i < THREADS; i++) seen += t[i].seen;
    for (uint64_t k = 0; k < (uint64_t)ROUNDS * THREADS; k++) put += k;
    CHECK("what an exchange stores another one gives back, once", seen == put);

    for (uint32_t i = 0; i < CELLS; i++) obj_fill_field(o, i, mk_imm(0));
    run(orders, t, vm, o, 2);
    CHECK("of two exchanges one comes first", t[0].bad == 0 && t[1].bad == 0);

    obj_fill_field(o, 0, mk_imm(5));
    CHECK("a swap against another word fails", !obj_swap_field(vm, o, 0, mk_imm(4), mk_imm(6)) && val_imm(obj_field(o, 0)) == 5);
    CHECK("a swap against the word stores", obj_swap_field(vm, o, 0, mk_imm(5), mk_imm(6)) && val_imm(obj_field(o, 0)) == 6);

    if (fails) { printf("cells_test: %d failed\n", fails); return 1; }
    printf("cells_test: a field that threads share is read and written whole\n");
#else
    printf("cells_test: a machine whose words are not of 64 bits runs one worker\n");
#endif
    return 0;
}

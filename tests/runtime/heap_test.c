/* The hooks the collector to come needs, as the copier of today keeps them
   (docs/plans/heap-layout.md, M7): the four bits kept for a collector to
   come are zero, and with RUNE_GC_BITS, the build whose collector sets
   them, they go with their object; an object made an
   indirection in place is followed through its first field alone; young is
   told by address; two VMs of a process collect independently; the roots
   listed in heap.c are all there; with RUNE_BARRIER_CARDS a store into an
   object marks the card of its field; heap_check finds a heap that is not
   sound; and with a nursery, the minor collection, the barrier's cards,
   the large-object space and the stack's watermark
   (docs/plans/garbage-collector-v2.md, M3), and huge chunks (the
   lifting-limits roadmap's D4). Built by make test, and by make test-heap
   with each switch. */
#define _GNU_SOURCE   /* mlockall and the rest, of Linux alone (below) */
#include "vm.h"
#include "gc/gc.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifdef __linux__
#include <sys/mman.h>
#include <sys/resource.h>
#include <unistd.h>
#endif

/* a sanitizer has an mlockall of its own, which does nothing */
#if defined(__SANITIZE_THREAD__) || defined(__SANITIZE_ADDRESS__)
#define MLOCKALL 0
#elif defined(__has_feature)
#if __has_feature(thread_sanitizer) || __has_feature(address_sanitizer)
#define MLOCKALL 0
#endif
#endif
#ifndef MLOCKALL
#define MLOCKALL 1
#endif

static int fails;
#define CHECK(what, cond) do { if (!(cond)) { printf("FAIL %s (%s:%d)\n", what, __FILE__, __LINE__); fails++; } } while (0)

static VM *new_vm(size_t heap) {
    VM *vm = vm_new();
    if (!vm) exit(2);
    vm_init(vm, heap);
    vm_grow_stack(vm, 64);
    return vm;
}

/* whether p points into the room objects are made in: the last chunk's, or the nursery's */
static int in_room(const VM *vm, const void *p) {
    return (uintptr_t)p - (uintptr_t)vm->alloc.from < vm->alloc.size;
}

static Value tuple(VM *vm, uint32_t n, int64_t first) {
    Obj *t = vm_alloc_fields(vm, K_TUPLE, 0, n);
    for (uint32_t i = 0; i < n; i++) obj_fill_field(t, i, mk_imm(first + i));
    return mk_ptr(t);
}

/* a list of n more cells (the rest, a number), of 24 bytes each, onto the
   stack's top */
static void list_onto(VM *vm, int n) {
    for (int i = 0; i < n; i++) {
        Obj *t = vm_alloc_fields(vm, K_TUPLE, 0, 2);
        obj_fill_field(t, 0, vm->stack[vm->sp - 1]);
        obj_fill_field(t, 1, mk_imm(i));
        vm->stack[vm->sp - 1] = mk_ptr(t);
    }
}

int main(void) {
    VM *vm = new_vm(1 << 16);

    /* a collection moves an object whole; the collector's four bits are zero
       where no collector sets them, and where one does (RUNE_GC_BITS) they
       are no part of the kind and go with the object */
    vm_push(vm, tuple(vm, 3, 10));
    vm_push(vm, tuple(vm, 1, 20));
    Obj *a = val_ptr(vm->stack[0]), *b = val_ptr(vm->stack[1]);
    obj_set_field(vm, a, 2, mk_ptr(b));
#ifdef RUNE_GC_BITS
    obj_set_gc_bits(a, 2 * OBJ_GC_AGE_ONE | OBJ_GC_PINNED);
    obj_set_gc_bits(b, OBJ_GC_REMEMBERED);
    CHECK("the collector's bits are no part of the kind", obj_kind(a) == K_TUPLE && obj_kind(b) == K_TUPLE);
    CHECK("an object with bits has its fields", obj_has_fields(a) && obj_len(a) == 3);
#else
    CHECK("a fresh object has none of the collector's bits", obj_gc_bits(a) == 0 && obj_gc_bits(b) == 0);
#endif
    vm_gc(vm, 0);
    Obj *a2 = val_ptr(vm->stack[0]), *b2 = val_ptr(vm->stack[1]);
    CHECK("the collection moved them", a2 != a && b2 != b);
    CHECK("the copy is the object", obj_kind(a2) == K_TUPLE && obj_len(a2) == 3 && obj_field(a2, 0) == mk_imm(10));
    CHECK("its field follows the other", obj_field(a2, 2) == mk_ptr(b2) && obj_field(b2, 0) == mk_imm(20));
#ifdef RUNE_GC_BITS
    CHECK("the copy has the age it had and one collection more", (obj_gc_bits(a2) & OBJ_GC_AGE) == OBJ_GC_AGE);
    CHECK("the other is one collection old", (obj_gc_bits(b2) & OBJ_GC_AGE) == OBJ_GC_AGE_ONE);
    obj_set_gc_bits(a2, 0); obj_set_gc_bits(b2, 0);
    CHECK("the bits are cleared and the kind stays", obj_gc_bits(a2) == 0 && obj_kind(a2) == K_TUPLE);
#else
    CHECK("the copier sets none", obj_gc_bits(a2) == 0 && obj_gc_bits(b2) == 0);
#endif
    CHECK("what was left is forwarded", obj_forwarded(a) && obj_forwarding(a) == a2);

    /* an indirection made in place: the first field alone is followed */
    vm->sp = 0;
    vm_push(vm, mk_unit());                                     /* the suspension, when it is made */
    vm_push(vm, tuple(vm, 2, 30));                              /* its value */
    vm_push(vm, tuple(vm, 2, 40));                              /* what its second field held */
    Obj *th = vm_alloc_fields(vm, K_THUNK, 0, 3);
    obj_fill_field(th, 0, mk_imm(7));
    obj_fill_field(th, 1, vm->stack[2]);
    vm->stack[0] = mk_ptr(th);
    Obj *dead = val_ptr(vm->stack[2]);
    vm->sp = 2;                                                 /* the second field's object is reachable through the suspension alone */
#ifdef RUNE_GC_BITS
    obj_set_gc_bits(th, OBJ_GC_AGE_ONE);
#endif
    obj_become_ind(vm, th, vm->stack[1]);
    CHECK("it is an indirection", obj_kind(th) == K_IND);
#ifdef RUNE_GC_BITS
    CHECK("with the bits it had", (obj_gc_bits(th) & OBJ_GC_AGE) == OBJ_GC_AGE_ONE);
#endif
    size_t before = vm->shared->copied;
    vm_gc(vm, 0);
    Obj *ind = val_ptr(vm->stack[0]), *val = val_ptr(vm->stack[1]);
    CHECK("the indirection moved, the same size", obj_kind(ind) == K_IND && obj_len(ind) == 3);
    CHECK("its first field is the value, moved", obj_field(ind, 0) == mk_ptr(val) && obj_field(val, 0) == mk_imm(30));
    CHECK("what its other fields held was not followed", !obj_forwarded(dead));
    CHECK("the collection copied the two and the VM's boxes alone",
          vm->shared->copied - before == obj_size(ind) + obj_size(val) + (size_t)REAL_BOXES * obj_size_of(K_REAL, 1));

    /* where a collection puts them, by address */
    static char elsewhere[64];
    CHECK("an object of the heap is in its last chunk", in_room(vm, ind) && in_room(vm, val));
    CHECK("the space left behind is not", !in_room(vm, th));
    CHECK("nor is what is not of the heap", !in_room(vm, elsewhere) && !in_room(vm, vm));
    CHECK("nothing is young where there is no nursery", !heap_is_young(vm, ind) && !heap_is_young(vm, vm->alloc.from) && !heap_is_young(vm, NULL));

    /* every root of the list: a global, a constant, a frame's closure,
       a built-in exception's constructor, the VM's boxes */
    Value g = tuple(vm, 1, 50), k = tuple(vm, 1, 60);
    vm->shared->globals = &g; vm->prog.nglobals = 1;
    vm->prog.consts = &k; vm->prog.nconsts = 1;
    Obj *clo = vm_alloc_fields(vm, K_CLOSURE, 0, 1);
    vm->frames = calloc(1, sizeof(Frame)); vm->frames_active = 1; vm->fp = 0;
    vm->frames[0].closure = clo;
    Obj *exn = vm_alloc_fields(vm, K_EXNCON, 0, 1);
    vm->shared->builtin_exns[0] = exn;
    Obj *zero = vm->shared->real_boxes[REAL_BOX_ZERO];
    vm->sp = 0;
    vm_gc(vm, 0);
    CHECK("a global is a root", val_ptr(g) != NULL && obj_field(val_ptr(g), 0) == mk_imm(50) && in_room(vm, val_ptr(g)));
    CHECK("a constant is a root", obj_field(val_ptr(k), 0) == mk_imm(60) && in_room(vm, val_ptr(k)));
    CHECK("a frame's closure is a root", vm->frames[0].closure != clo && obj_kind(vm->frames[0].closure) == K_CLOSURE);
    CHECK("a built-in exception is a root", vm->shared->builtin_exns[0] != exn && obj_kind(vm->shared->builtin_exns[0]) == K_EXNCON);
    CHECK("the VM's boxes are roots", vm->shared->real_boxes[REAL_BOX_ZERO] != zero && obj_kind(vm->shared->real_boxes[REAL_BOX_ZERO]) == K_REAL);
    vm->frames_active = 0; vm->prog.nglobals = 0; vm->prog.nconsts = 0; vm->shared->builtin_exns[0] = NULL;

    /* two VMs: the one's collection is not the other's */
    VM *other = new_vm(1 << 16);
    vm_push(other, tuple(other, 2, 70));
    vm_push(vm, tuple(vm, 2, 80));
    Obj *mine = val_ptr(vm->stack[0]), *theirs = val_ptr(other->stack[0]);
    size_t n0 = vm->shared->gc_count, m0 = other->shared->gc_count;
    vm_gc(other, 0);
    CHECK("the other VM collected and this one did not", other->shared->gc_count == m0 + 1 && vm->shared->gc_count == n0);
    CHECK("this VM's object is where it was", val_ptr(vm->stack[0]) == mine && obj_field(mine, 0) == mk_imm(80));
    CHECK("the other's moved, whole", val_ptr(other->stack[0]) != theirs && obj_field(val_ptr(other->stack[0]), 1) == mk_imm(71));
    vm_gc(vm, 0);
    CHECK("and this one's after it", obj_field(val_ptr(vm->stack[0]), 1) == mk_imm(81) && obj_field(val_ptr(other->stack[0]), 0) == mk_imm(70));

    /* The arrays C can read (M8): an array of bytes and one of reals, each
       laid out as C has it, handed to a C function through the handle
       table and found again after a collection moved them; and a copy that
       stays where it is for C to keep a pointer to (vm_pin), given back. */
    {
        Obj *bytes = vm_alloc(vm, K_BYTES, 0, 5, 5);
        memcpy(obj_bytes(bytes), "hello", 5);
        size_t hb = vm_handle_new(vm, mk_ptr(bytes));
        Obj *reals = vm_alloc(vm, K_REALS, 0, 3, 24);
        double three[3] = { 1.5, -0.0, 1e300 };
        memcpy(obj_bytes(reals), three, sizeof three);
        size_t hr = vm_handle_new(vm, mk_ptr(reals));
        CHECK("an array of bytes takes a byte an element", obj_size(bytes) == sizeof(Obj) + 8 && !obj_has_fields(bytes));
        CHECK("an array of reals takes a double an element", obj_size(reals) == sizeof(Obj) + 24 && !obj_has_fields(reals));
        vm->sp = 0;
        vm_gc(vm, 0);                                   /* nothing but the handles holds them */
        Obj *b2 = val_ptr(vm_handle_get(vm, hb)), *r2 = val_ptr(vm_handle_get(vm, hr));
        CHECK("a handle is a root, and names the object where it is", b2 != bytes && r2 != reals && obj_kind(b2) == K_BYTES && obj_kind(r2) == K_REALS);
        CHECK("the bytes are C's", obj_len(b2) == 5 && memcmp(obj_bytes(b2), "hello", 5) == 0);
        CHECK("the reals are C's", memcmp(obj_bytes(r2), three, sizeof three) == 0);
        size_t n = 0;
        char *held = vm_pin(vm, hb, &n);
        CHECK("a pinned copy has the bytes", held && n == 5 && memcmp(held, "hello", 5) == 0);
        vm_gc(vm, 0);                                   /* the object moves; C's copy does not */
        if (held) memcpy(held, "HELLO", 5);
        vm_unpin(vm, hb, held);
        Obj *b3 = val_ptr(vm_handle_get(vm, hb));
        CHECK("what C wrote is in the object, where it is now", b3 != b2 && memcmp(obj_bytes(b3), "HELLO", 5) == 0);
        CHECK("a handle that names no such array pins nothing", vm_pin(vm, vm_handle_new(vm, mk_imm(3)), NULL) == NULL);
        vm_handle_free(vm, hb);
        size_t again = vm_handle_new(vm, mk_imm(9));
        CHECK("a freed handle is given again", again == hb && vm_handle_get(vm, again) == mk_imm(9));
        vm_handle_free(vm, hr); vm_handle_free(vm, again);
        uint64_t copied = vm->shared->copied;
        vm_gc(vm, 0);
        CHECK("a freed handle keeps nothing", vm->shared->copied - copied == (uint64_t)REAL_BOXES * obj_size_of(K_REAL, 1));
    }

    /* --gc-verify (heap_check): a sound heap passes, and a pointer that is
       to no object's start, in a field or on the stack, is found */
    {
        vm_push(vm, tuple(vm, 2, 90));
        vm_push(vm, tuple(vm, 2, 92));
        const void *at = NULL;
        CHECK("copies of the shared part that are not what they copy are found", vm_view_stale(vm) && heap_check(vm, NULL) != NULL);
        vm_view(vm);
        CHECK("a sound heap passes heap_check", heap_check(vm, &at) == NULL);
        Obj *a = val_ptr(vm->stack[vm->sp - 2]), *b = val_ptr(vm->stack[vm->sp - 1]);
        Obj *inside = (Obj *)(void *)((char *)b + 8);
        obj_fill_field(a, 0, mk_ptr(inside));
        CHECK("a field into the middle of an object is found", heap_check(vm, &at) != NULL && at == inside);
        obj_fill_field(a, 0, mk_imm(90));
        vm->stack[vm->sp - 1] = mk_ptr(inside);
        CHECK("a slot of the stack into the middle of an object is found", heap_check(vm, &at) != NULL && at == inside);
        vm->stack[vm->sp - 1] = mk_ptr(b);
        CHECK("and the heap mended passes again", heap_check(vm, NULL) == NULL);
        vm->sp -= 2;
    }

    /* The nursery (runtime/gc/minor.c; docs/plans/garbage-collector-v2.md,
       M3): an object is made in it, and a minor collection promotes what is
       reached into the old space; a store of a young pointer into an old
       object marks its card, which is a root of the next minor collection,
       and one that the barrier did not see is found by heap_check; an
       object of los_min bytes or more is made in the large-object space,
       remembered whole until the next minor collection, never moved, and
       freed by the full collection that does not reach it. */
    {
        VM *nv = new_vm(1 << 20);
        heap_nursery(nv, 1 << 14);
        vm_push(nv, tuple(nv, 2, 100));
        Obj *young = val_ptr(nv->stack[0]);
        CHECK("an object is made in the nursery", heap_is_young(nv, young) && nv->gc.nursery);
        CHECK("which is its whole room and no more", heap_is_young(nv, nv->alloc.from) && heap_is_young(nv, nv->alloc.from + nv->gc.nursery_size - 1)
              && !heap_is_young(nv, nv->alloc.from + nv->gc.nursery_size) && !heap_is_young(nv, elsewhere) && !heap_is_young(nv, NULL));
        collect_minor(nv);
        Obj *old = val_ptr(nv->stack[0]);
        CHECK("a minor collection promotes it, whole", old != young && !heap_is_young(nv, old) && obj_field(old, 1) == mk_imm(101));
        CHECK("and counts it", nv->gc.minors == 1 && nv->gc.promoted == obj_size(old) && nv->alloc.used == 0);

        Obj *y = val_ptr(tuple(nv, 1, 110));
        obj_set_field(nv, old, 0, mk_ptr(y));
        Chunk *c = chunk_of(old);
        uintptr_t at = (uintptr_t)((char *)&obj_fields(old)[0] - (char *)c);
        CHECK("a store of a young pointer into an old object marks its card and block",
              chunk_cards(c)[at >> GC_CARD_SHIFT] == 1 && chunk_dirty(c)[at >> GC_BLOCK_SHIFT] == 1);
        CHECK("the heap with it remembered passes heap_check", heap_check(nv, NULL) == NULL);
        collect_minor(nv);
        Obj *y2 = val_ptr(obj_field(old, 0));
        CHECK("the card is a root: what it holds is promoted", y2 != y && !heap_is_young(nv, y2) && obj_field(y2, 0) == mk_imm(110));
        CHECK("and the card is cleared", chunk_cards(c)[at >> GC_CARD_SHIFT] == 0 && chunk_dirty(c)[at >> GC_BLOCK_SHIFT] == 0);
        obj_set_field(nv, old, 1, mk_imm(7));
        CHECK("an immediate stored marks nothing", chunk_cards(c)[(at + 8) >> GC_CARD_SHIFT] == 0);

        Value z = tuple(nv, 1, 120);
        obj_fill_field(old, 1, z);
        const void *where = NULL;
        CHECK("a young pointer in an old object that no card has is found",
              heap_check(nv, &where) != NULL && where == &obj_fields(old)[1]);
        obj_set_field(nv, old, 1, z);
        CHECK("and once stored through the barrier passes", heap_check(nv, NULL) == NULL);

        size_t los0 = nv->gc.los_bytes;
        Obj *big = vm_alloc_fields(nv, K_ARRAY, 0, 1024);
        CHECK("a large object is not made in the nursery", !heap_is_young(nv, big) && nv->gc.los_bytes == los0 + obj_size(big));
        obj_fill_field(big, 5, tuple(nv, 1, 130));
        vm_push(nv, mk_ptr(big));
        collect_minor(nv);
        Obj *t = val_ptr(obj_field(big, 5));
        CHECK("a large object made since the last minor collection is scanned whole", !heap_is_young(nv, t) && obj_field(t, 0) == mk_imm(130));
        obj_set_field(nv, big, 1000, tuple(nv, 1, 135));
        nv->gc_counts.fields = 0;
        collect_minor(nv);
        Obj *t2 = val_ptr(obj_field(big, 1000));
        CHECK("a store into a large object far from its start is scanned by its card alone",
              !heap_is_young(nv, t2) && obj_field(t2, 0) == mk_imm(135) && nv->gc_counts.fields <= 512 / sizeof(Value));
        vm_gc(nv, 0);
        CHECK("a full collection does not move it", val_ptr(nv->stack[1]) == big && obj_field(val_ptr(obj_field(big, 5)), 0) == mk_imm(130));
        CHECK("and the heap after it passes heap_check", heap_check(nv, NULL) == NULL);
        nv->sp = 1;
        vm_gc(nv, 0);
        CHECK("one that nothing reaches is freed by the next", nv->gc.los_bytes == los0 && nv->gc.fulls == 2);
        CHECK("and what is reached is still there", obj_field(val_ptr(obj_field(val_ptr(nv->stack[0]), 0)), 0) == mk_imm(110));
        {
            /* a large array of bytes pins in place: C has the object itself (D17) */
            Obj *lb = vm_alloc(nv, K_BYTES, 0, 16384, 16384);
            memset(obj_bytes(lb), 7, 16384);
            size_t hb = vm_handle_new(nv, mk_ptr(lb)), n = 0;
            char *held = vm_pin(nv, hb, &n);
            vm_gc(nv, 0);
            CHECK("a large array pins in place", held == (char *)obj_bytes(lb) && n == 16384 && val_ptr(vm_handle_get(nv, hb)) == lb);
            vm_unpin(nv, hb, held);
            vm_handle_free(nv, hb);
        }

        /* the stack's watermark (D9): a minor collection leaves it at the
           frame that runs and does not scan below it, so a young pointer
           put there by a frame that ran unseen is found by heap_check; a
           pop lowers it */
        vm_push_frame(nv, 0, NULL, 0, 0);
        vm_push(nv, mk_unit());                              /* frame 0's slot 1 */
        vm_push_frame(nv, 0, NULL, 0, nv->sp);
        vm_push(nv, tuple(nv, 1, 140));                      /* frame 1's slot */
        collect_minor(nv);
        CHECK("a minor collection leaves the watermark at the frame that runs", nv->fp_low == 1 && !heap_is_young(nv, val_ptr(nv->stack[2])));
        nv->stack[1] = tuple(nv, 1, 150);
        where = NULL;
        CHECK("a young pointer below the watermark is found", heap_check(nv, &where) != NULL && where == &nv->stack[1]);
        vm_frame_pop(nv);
        CHECK("a pop lowers the watermark", nv->fp == 0 && nv->fp_low == 0 && heap_check(nv, NULL) == NULL);
        collect_minor(nv);
        CHECK("and the slot is scanned again", !heap_is_young(nv, val_ptr(nv->stack[1])) && obj_field(val_ptr(nv->stack[1]), 0) == mk_imm(150));
        vm_destroy(nv);
    }

    /* A non-moving old space (runtime/gc/mark.c; --old-space mark): what a
       minor collection promotes is placed and given its bit; a full
       collection leaves an old object where it is, takes the bit of one it
       does not reach and gives back a chunk it found nothing in; a card is
       scanned through the bits; and heap_check finds a field whose object
       has no bit. */
    {
        VM *mv = new_vm(1 << 20);
        mv->gc.old_kind = OLD_MARK;
        heap_nursery(mv, 1 << 14);
        CHECK("the heap's first objects are adopted", mv->gc.first->kind == CHUNK_MARK && heap_check(mv, NULL) == NULL);
        vm_push(mv, tuple(mv, 2, 200));
        vm_push(mv, tuple(mv, 2, 210));
        collect_minor(mv);
        Obj *keep = val_ptr(mv->stack[0]), *drop = val_ptr(mv->stack[1]);
        Chunk *c = chunk_of(keep);
        size_t koff = (size_t)((char *)keep - (char *)c), doff = (size_t)((char *)drop - (char *)c);
        CHECK("a promoted object has its bit", c->kind == CHUNK_MARK && chunk_bit(c, koff) && chunk_bit(c, doff));
        mv->sp = 1;
        size_t closed = mv->gc.closed;
        vm_gc(mv, 0);
        CHECK("a full collection leaves what it reaches where it is", val_ptr(mv->stack[0]) == keep && obj_field(keep, 1) == mk_imm(201));
        CHECK("and takes the bit of what it does not", chunk_bit(c, koff) && !chunk_bit(c, doff) && mv->gc.closed < closed);
        Obj *y = val_ptr(tuple(mv, 1, 220));
        obj_set_field(mv, keep, 0, mk_ptr(y));
        collect_minor(mv);
        Obj *y2 = val_ptr(obj_field(keep, 0));
        CHECK("a card of a non-moving chunk is scanned through the bits", y2 != y && !heap_is_young(mv, y2) && obj_field(y2, 0) == mk_imm(220));
        CHECK("and the heap passes heap_check", heap_check(mv, NULL) == NULL);
        Chunk *k = chunk_of(y2);
        size_t yoff = (size_t)((char *)y2 - (char *)k);
        chunk_bits(k)[yoff >> 9] &= ~((uint64_t)1 << (yoff >> 3 & 63));
        k->used -= obj_size(y2); mv->gc.closed -= obj_size(y2);   /* as if it had never been placed */
        const void *where = NULL;
        CHECK("a field whose object has no bit is found", heap_check(mv, &where) != NULL && where == y2);
        chunk_bit_set(k, yoff);
        k->used += obj_size(y2); mv->gc.closed += obj_size(y2);
        CHECK("and with its bit again passes", heap_check(mv, NULL) == NULL);
        size_t chunks = 0, after = 0;
        for (Chunk *x = mv->gc.first; x; x = x->next) chunks++;
        for (int i = 0; i < 20000; i++) vm_push(mv, tuple(mv, 4, i)), mv->sp--;   /* garbage to fill chunks */
        mv->sp = 1;
        collect_minor(mv);
        vm_gc(mv, 0);
        for (Chunk *x = mv->gc.first; x; x = x->next) after++;
        CHECK("a chunk with nothing reached is given back", after <= chunks + 1 && obj_field(val_ptr(obj_field(keep, 0)), 0) == mk_imm(220));
        vm_destroy(mv);
    }

    /* The mark-region old space (runtime/gc/immix.c; --old-space immix): the
       lines a full collection does not mark are holes that promotion bumps
       into, and a block with free lines is evacuated by the next full
       collection, its objects whole where they went */
    {
        VM *iv = new_vm(1 << 20);
        iv->gc.old_kind = OLD_IMMIX;
        heap_nursery(iv, 1 << 14);
        enum { N = 4000 };
        Obj *arr = vm_alloc_fields(iv, K_ARRAY, 0, N);   /* a large object: it stays, and roots the tuples */
        vm_push(iv, mk_ptr(arr));
        for (int i = 0; i < N; i++) { Value t = tuple(iv, 3, 10 * i); obj_set_field(iv, arr, (uint32_t)i, t); }
        vm_gc(iv, 0);
        CHECK("every tuple promoted and kept", heap_check(iv, NULL) == NULL && obj_field(val_ptr(obj_field(arr, 3999)), 2) == mk_imm(39992));
        size_t chunks = 0;
        for (Chunk *x = iv->gc.first; x; x = x->next) chunks++;
        for (int i = 1000; i < 3000; i++) obj_set_field(iv, arr, (uint32_t)i, mk_unit());
        vm_gc(iv, 0);
        CHECK("the lines of what died are free", iv->gc.ix_nrecycle + iv->gc.ix_nfree > 0 && heap_check(iv, NULL) == NULL);
        for (int i = 1000; i < 3000; i++) { Value t = tuple(iv, 3, 7 * i); obj_set_field(iv, arr, (uint32_t)i, t); }
        collect_minor(iv);
        size_t now = 0;
        for (Chunk *x = iv->gc.first; x; x = x->next) now++;
        CHECK("promotion fills the holes before a new chunk", now == chunks && obj_field(val_ptr(obj_field(arr, 2999)), 1) == mk_imm(7 * 2999 + 1));
        for (int i = 0; i < N; i += 2) obj_set_field(iv, arr, (uint32_t)i, mk_unit());
        vm_gc(iv, 0);                                    /* half of every line free: sparse blocks */
        vm_gc(iv, 0);                                    /* which this one evacuates */
        int whole = 1;
        for (int i = 1; i < N; i += 2) {
            Obj *t = val_ptr(obj_field(arr, (uint32_t)i));
            int64_t first = i >= 1000 && i < 3000 ? 7 * i : 10 * i;
            whole &= obj_len(t) == 3 && obj_field(t, 0) == mk_imm(first) && obj_field(t, 2) == mk_imm(first + 2);
        }
        CHECK("a full collection evacuates blocks with free lines", iv->gc.ix_evacuated > 0);
        CHECK("and what it moved is whole where it went", whole && heap_check(iv, NULL) == NULL);
        vm_destroy(iv);
    }

    /* The segregated old space (runtime/gc/segfit.c; --old-space segfit):
       objects of each size in blocks of their class, the cells a full
       collection does not mark taken again by promotion before a new chunk */
    {
        VM *sv = new_vm(1 << 20);
        sv->gc.old_kind = OLD_SEGFIT;
        heap_nursery(sv, 1 << 14);
        enum { N = 4000 };
        Obj *arr = vm_alloc_fields(sv, K_ARRAY, 0, N);
        vm_push(sv, mk_ptr(arr));
        for (int i = 0; i < N; i++) { Value t = tuple(sv, (uint32_t)(1 + i % 5), 10 * i); obj_set_field(sv, arr, (uint32_t)i, t); }
        vm_gc(sv, 0);
        Obj *t2 = val_ptr(obj_field(arr, 2)), *t3 = val_ptr(obj_field(arr, 3));
        CHECK("objects of two sizes are in blocks of two classes",
              chunk_sfblocks(chunk_of(t2))[((char *)t2 - (char *)chunk_of(t2)) >> SF_BLOCK_SHIFT].cls
              != chunk_sfblocks(chunk_of(t3))[((char *)t3 - (char *)chunk_of(t3)) >> SF_BLOCK_SHIFT].cls);
        CHECK("and the heap passes heap_check", heap_check(sv, NULL) == NULL);
        size_t chunks = 0, now = 0;
        for (Chunk *x = sv->gc.first; x; x = x->next) chunks++;
        for (int i = 0; i < N; i += 2) obj_set_field(sv, arr, (uint32_t)i, mk_unit());
        vm_gc(sv, 0);
        for (int i = 0; i < N; i += 2) { Value t = tuple(sv, (uint32_t)(1 + i % 5), 7 * i); obj_set_field(sv, arr, (uint32_t)i, t); }
        collect_minor(sv);
        for (Chunk *x = sv->gc.first; x; x = x->next) now++;
        int whole = 1;
        for (int i = 0; i < N; i++) {
            Obj *t = val_ptr(obj_field(arr, (uint32_t)i));
            int64_t first = i % 2 ? 10 * i : 7 * i;
            whole &= obj_len(t) == (uint32_t)(1 + i % 5) && obj_field(t, 0) == mk_imm(first);
        }
        CHECK("freed cells are taken again before a new chunk", now == chunks && whole && heap_check(sv, NULL) == NULL);
        vm_destroy(sv);
    }

    /* What lay in the heap before it was segregated, or was slid down at the
       limit, lies side by side: a block in which nothing begins is not free
       while an object of the block before runs into it */
    {
        VM *rv = new_vm(1 << 20);
        rv->gc.old_kind = OLD_SEGFIT;
        enum { N = 200, LEN = 400 };
        for (int i = 0; i < N; i++) vm_push(rv, tuple(rv, LEN, 1000 * i));
        heap_nursery(rv, 1 << 14);
        int over = -1;
        for (int i = N / 2; i < N && over < 0; i++) {
            char *t = (char *)val_ptr(rv->stack[i]);
            if ((uintptr_t)t >> SF_BLOCK_SHIFT != (uintptr_t)(t + obj_size((Obj *)t) - 1) >> SF_BLOCK_SHIFT) over = i;
        }
        CHECK("an object lies in two blocks", over >= 0);
        for (int i = 0; i < N; i++) if (i != over) rv->stack[i] = mk_unit();
        vm_gc(rv, 0);
        CHECK("it is not moved, and the heap without the others passes heap_check", heap_check(rv, NULL) == NULL);
        for (int k = 0; k < 40; k++) for (int i = 0; i < N; i++) if (i != over) rv->stack[i] = tuple(rv, (uint32_t)(1 + i % 5), 7 * i);
        collect_minor(rv);
        for (int i = 0; i < N; i++) if (i != over) rv->stack[i] = tuple(rv, 100, 7 * i);
        collect_minor(rv);
        Obj *t = val_ptr(rv->stack[over]);
        int whole = obj_len(t) == LEN;
        for (uint32_t k = 0; whole && k < LEN; k++) whole = obj_field(t, k) == mk_imm(1000 * over + (int)k);
        CHECK("and it is whole once others were placed after a collection", whole && heap_check(rv, NULL) == NULL);
        vm_destroy(rv);
    }

    /* The mark-compact old space (runtime/gc/compact.c; --old-space compact):
       a full collection slides what it reaches down to the first chunk's
       payload, in order, every pointer made the object's new place, and
       gives back the chunks left empty */
    {
        VM *cv = new_vm(1 << 20);
        cv->gc.old_kind = OLD_COMPACT;
        heap_nursery(cv, 1 << 14);
        enum { N = 4000 };
        Obj *arr = vm_alloc_fields(cv, K_ARRAY, 0, N);
        vm_push(cv, mk_ptr(arr));
        for (int i = 0; i < N; i++) { Value t = tuple(cv, (uint32_t)(1 + i % 5), 10 * i); obj_set_field(cv, arr, (uint32_t)i, t); }
        vm_gc(cv, 0);
        Obj *first = val_ptr(obj_field(arr, 1));
        size_t chunks = 0, now = 0;
        for (Chunk *x = cv->gc.first; x; x = x->next) chunks++;
        for (int i = 0; i < N; i += 2) obj_set_field(cv, arr, (uint32_t)i, mk_unit());
        vm_gc(cv, 0);
        for (Chunk *x = cv->gc.first; x; x = x->next) now++;
        int whole = 1;
        for (int i = 1; i < N; i += 2) {
            Obj *t = val_ptr(obj_field(arr, (uint32_t)i));
            whole &= obj_len(t) == (uint32_t)(1 + i % 5) && obj_field(t, 0) == mk_imm(10 * i);
        }
        CHECK("a full collection slides what lives down, whole", whole && val_ptr(obj_field(arr, 1)) <= first && heap_check(cv, NULL) == NULL);
        CHECK("and the old space then holds no more than what lives",
              cv->gc.closed == cv->gc.first->used + (cv->gc.first->next ? cv->gc.first->next->used : 0) && now <= chunks);
        vm_destroy(cv);
    }

    /* The low-pause collector's cycle (runtime/gc/cycle.c; D7, M6): what
       the snapshot reaches by a field alone that is overwritten while the
       cycle marks is kept (the barrier marked it), what is made during the
       cycle is kept, and what the snapshot did not reach is freed at its end */
    {
        VM *lv = new_vm(1 << 20);
        lv->gc.old_kind = OLD_SEGFIT;
        heap_nursery(lv, 1 << 14);
        Obj *r = vm_alloc_fields(lv, K_REF, 0, 1);
        vm_push(lv, mk_ptr(r));                          /* slot 0: a ref */
        obj_set_field(lv, r, 0, tuple(lv, 2, 50));       /* the one pointer to a tuple */
        vm_push(lv, tuple(lv, 3, 60));                   /* slot 1 */
        collect_minor(lv);                               /* all of it old */
        r = val_ptr(lv->stack[0]);
        Obj *g = val_ptr(lv->stack[1]);
        lv->sp = 1;                                      /* slot 1's tuple garbage */
        lv->gc_stress = 1;
        lv->gc.stress_cycles = 1;                        /* a minor collection begins a cycle */
        collect_minor(lv);
        CHECK("a cycle begins after a minor collection, its roots marked", lv->gc.marking == 1 && lv->gc.ngray >= 1);
        vm_push(lv, obj_field(r, 0));                    /* slot 1: the tuple, as a register holds it */
        obj_set_field(lv, r, 0, mk_unit());              /* the ref lets go of it before the cycle scans the ref */
        vm_push(lv, tuple(lv, 1, 70));                   /* slot 2: made during the cycle (a minor collection, a slice) */
        for (int i = 0; i < 100 && lv->gc.marking; i++) collect_minor(lv);
        Obj *t = val_ptr(lv->stack[1]), *y = val_ptr(lv->stack[2]);
        Chunk *gk = chunk_of(g);
        CHECK("what the snapshot reached by an overwritten field is kept",
              !lv->gc.marking && lv->gc.cycles == 1 && obj_len(t) == 2 && obj_field(t, 0) == mk_imm(50) && heap_check(lv, NULL) == NULL);
        CHECK("what was made during the cycle is kept", obj_len(y) == 1 && obj_field(y, 0) == mk_imm(70));
        CHECK("and what the snapshot did not reach is freed", !chunk_bit(gk, (size_t)((char *)g - (char *)gk)));
        vm_destroy(lv);
    }

    /* An indirection shortcut (D18): a minor collection gives the field that
       pointed to a young one what it holds, and copies the indirection not;
       a full collection does the same for an old one */
    {
        VM *iv = new_vm(1 << 20);
        iv->gc.old_kind = OLD_IMMIX;
        heap_nursery(iv, 1 << 14);
        vm_push(iv, mk_unit());                          /* slot 0: the suspension */
        vm_push(iv, tuple(iv, 2, 80));                   /* slot 1: its value */
        Obj *th = vm_alloc_fields(iv, K_THUNK, 0, 2);
        obj_fill_field(th, 0, mk_imm(0));
        obj_fill_field(th, 1, mk_imm(0));
        iv->stack[0] = mk_ptr(th);
        obj_become_ind(iv, th, iv->stack[1]);
        collect_minor(iv);
        CHECK("a minor collection shortcuts a young indirection", iv->stack[0] == iv->stack[1] && obj_field(val_ptr(iv->stack[0]), 0) == mk_imm(80));
        Obj *old = vm_alloc_fields(iv, K_THUNK, 0, 1);   /* an old one: promoted while it is a suspension */
        obj_fill_field(old, 0, mk_imm(0));
        iv->stack[0] = mk_ptr(old);
        collect_minor(iv);
        old = val_ptr(iv->stack[0]);
        obj_become_ind(iv, old, iv->stack[1]);
        vm_gc(iv, 0);
        CHECK("and a full one an old one", iv->stack[0] == iv->stack[1] && heap_check(iv, NULL) == NULL);
        vm_destroy(iv);
    }

    /* Huge chunks (the lifting-limits roadmap's D4, M4): an object of more
       than half a chunk has a mapping of its own, its header page first and
       nothing in front of it that grows with it; an array's cards and dirty
       bytes follow it, at the offsets its header holds, and the barrier
       marks them and the chunk's summary; a string's chunk has no tables; a
       minor collection passes over a chunk whose summary is clear; a huge
       chunk of exactly CHUNK_SIZE goes back to the system, never to the
       pool; an array filled with a value that is not young is not scanned
       whole by the next minor collection; and a request larger than any
       chunk holds is refused before anything is done. */
    {
        CHECK("an object of half a chunk takes a shared chunk",
              chunk_size_for(CHUNK_ROOM / 2, 1) == CHUNK_SIZE && chunk_size_for(CHUNK_ROOM / 2, 0) == CHUNK_SIZE);
        size_t big = (size_t)3 << 20, sz = chunk_size_for(big, 1), sr = chunk_size_for(big, 0);
        CHECK("a huge chunk holds its header page, its object and, with fields, its tables",
              sz >= HUGE_PAYLOAD + big + (sz >> GC_CARD_SHIFT) + (sz >> GC_BLOCK_SHIFT) && sz % ((size_t)64 << 10) == 0
              && sr >= HUGE_PAYLOAD + big && sr <= sz && sr % ((size_t)64 << 10) == 0);
        CHECK("an object larger than any chunk holds has no chunk", chunk_size_for(HUGE_MOST + 1, 0) == 0);
#if SIZE_MAX <= UINT32_MAX
        CHECK("a 32-bit VM's huge chunk holds 0x7fff0000 bytes at most",
              chunk_size_for(0x7fff0000, 0) != 0 && chunk_size_for(0x7fff0001, 0) == 0);
#endif

        VM *hv = new_vm(64 << 20);
        heap_nursery(hv, 1 << 16);
        uint32_t n = 300000;   /* 2.4 MB of fields */
        vm_push(hv, mk_imm(5));
        Obj *arr = vm_try_array(hv, n, hv->sp - 1);
        Chunk *c = chunk_of(arr);
        CHECK("a large array has a huge chunk of its own, its object after the header page",
              arr && c->huge && c->kind == CHUNK_LOS && (char *)arr == (char *)c + HUGE_PAYLOAD && obj_len(arr) == n
              && obj_field(arr, n - 1) == mk_imm(5));
        CHECK("its cards and dirty bytes follow it",
              c->cards_at >= HUGE_PAYLOAD + obj_size(arr) && c->dirty_at == c->cards_at + (c->size >> GC_CARD_SHIFT)
              && c->dirty_at + (c->size >> GC_BLOCK_SHIFT) <= c->size && !c->dirty_any);
        CHECK("filled with an immediate it is not remembered whole", hv->gc.nborn == 0);
        vm_push(hv, mk_ptr(arr));
        size_t arr_slot = hv->sp - 1;
        collect_minor(hv);
        Value v300 = tuple(hv, 1, 300);
        arr = val_ptr(hv->stack[arr_slot]);   /* (a large object is never moved: read again all the same) */
        obj_set_field(hv, arr, n - 1, v300);
        uintptr_t at = (uintptr_t)((char *)&obj_fields(arr)[n - 1] - (char *)c);
        CHECK("a young pointer stored at its end marks its card, its block and the chunk's summary",
              chunk_cards(c)[at >> GC_CARD_SHIFT] == 1 && chunk_dirty(c)[at >> GC_BLOCK_SHIFT] == 1 && c->dirty_any == 1
              && heap_check(hv, NULL) == NULL);
        collect_minor(hv);
        Obj *t = val_ptr(obj_field(arr, n - 1));
        CHECK("the card is a root, scanned alone, and cleared with the summary",
              !heap_is_young(hv, t) && obj_field(t, 0) == mk_imm(300) && hv->gc_counts.fields <= 512 / sizeof(Value)
              && chunk_cards(c)[at >> GC_CARD_SHIFT] == 0 && chunk_dirty(c)[at >> GC_BLOCK_SHIFT] == 0 && !c->dirty_any);
        vm_push(hv, tuple(hv, 1, 310));
        Obj *arr2 = vm_try_array(hv, n, hv->sp - 1);
        CHECK("filled with a young value it is remembered whole", arr2 && hv->gc.nborn == 1);
        vm_push(hv, mk_ptr(arr2));
        collect_minor(hv);
        arr2 = val_ptr(hv->stack[hv->sp - 1]);
        CHECK("and its fields follow the value", !heap_is_young(hv, val_ptr(obj_field(arr2, 0)))
              && obj_field(arr2, 0) == obj_field(arr2, n - 1) && obj_field(val_ptr(obj_field(arr2, n - 1)), 0) == mk_imm(310));

        Obj *str = vm_try_alloc(hv, K_STRING, 0, (uint64_t)3 << 20);
        Chunk *sc = chunk_of(str);
        CHECK("a large string's huge chunk has no tables", str && sc->huge && sc->cards_at == 0 && sc->dirty_at == 0
              && sc->size == chunk_size_for(obj_size(str), 0));

        /* a byte array whose huge chunk is exactly CHUNK_SIZE: freed, it goes
           back to the system, not to the pool, which keeps shared chunks */
        size_t exact = CHUNK_SIZE - HUGE_PAYLOAD - 64;
        CHECK("an object of CHUNK_SIZE less its header page has a huge chunk of CHUNK_SIZE", chunk_size_for(exact, 0) == CHUNK_SIZE);
        Obj *eb = vm_try_alloc(hv, K_BYTES, 0, exact - sizeof(Obj));
        CHECK("it is made so", eb && chunk_of(eb)->huge && chunk_of(eb)->size == CHUNK_SIZE);
        vm_gc(hv, 0);
        int huge_pooled = 0;
        for (Chunk *k = hv->gc.pool; k; k = k->next) huge_pooled |= k->huge;
        CHECK("and freed, it is not pooled", !huge_pooled && heap_check(hv, NULL) == NULL);
        CHECK("what was reached is still there", obj_field(val_ptr(obj_field(val_ptr(hv->stack[arr_slot]), n - 1)), 0) == mk_imm(300));
#if SIZE_MAX <= UINT32_MAX
        uint64_t made = hv->objects_allocated;
        CHECK("a request larger than any chunk holds is refused, nothing made",
              vm_try_alloc(hv, K_BYTES, 0, 0x7fff0001) == NULL && hv->objects_allocated == made);
#endif
        vm_destroy(hv);
    }

    /* Without a nursery a large object is a run of the copier's, a huge
       chunk too: copied whole by a full collection into another */
    {
        VM *cv = new_vm(64 << 20);
        heap_nursery(cv, 0);
        uint32_t n = 400000;
        vm_push(cv, mk_imm(9));
        Obj *run = vm_try_array(cv, n, cv->sp - 1);
        vm_push(cv, mk_ptr(run));
        Value v400 = tuple(cv, 1, 400);
        run = val_ptr(cv->stack[cv->sp - 1]);
        obj_set_field(cv, run, n - 1, v400);
        CHECK("a run is a huge chunk of the old space", chunk_of(run)->huge && chunk_of(run)->kind == CHUNK_OLD);
        vm_gc(cv, 0);
        Obj *moved = val_ptr(cv->stack[cv->sp - 1]);
        CHECK("a full collection copies it into another, whole", moved != run && chunk_of(moved)->huge && obj_len(moved) == n
              && obj_field(moved, 0) == mk_imm(9) && obj_field(val_ptr(obj_field(moved, n - 1)), 0) == mk_imm(400)
              && heap_check(cv, NULL) == NULL);
        vm_destroy(cv);
    }

    /* The adaptive nursery (docs/plans/garbage-collector-v2.md, D2): after a
       full collection, half of the heap's room, within its least and most */
    {
        VM *av = new_vm(16 << 20);
        av->gc.nursery_max = 8 << 20;
        heap_nursery(av, 1 << 20);
        vm_gc(av, 0);
        CHECK("a full collection makes the nursery half the heap's room, at most the most",
              av->gc.nursery_size > (size_t)7 << 20 && av->gc.nursery_size <= (size_t)8 << 20 && av->alloc.size == av->gc.nursery_size);
        av->gc.nursery_max = 0;
        heap_nursery(av, 1 << 20);
        vm_gc(av, 0);
        CHECK("and with no most it stays", av->gc.nursery_size == (size_t)1 << 20 && heap_check(av, NULL) == NULL);
        vm_destroy(av);
    }

    /* The throughput collector's heap holds twice the nursery's least beside
       what lives (copy.c, grown_to; the ir-and-optimization roadmap's M10):
       its 4 MiB nursery in the 4 MiB heap a run starts with fills into
       minor collections after the first full one, not full ones; the
       low-pause collector's heap is as it was */
    {
        VM *tv = new_vm(4 << 20);
        tv->gc.old_kind = OLD_IMMIX;
        tv->gc.nursery_max = 8 << 20;
        heap_nursery(tv, 4 << 20);
        vm_push(tv, tuple(tv, 2, 1));
        vm_gc(tv, 0);
        CHECK("a full collection leaves the heap room for twice the nursery's least",
              tv->gc.size >= USED_STOCK(tv) + ((size_t)8 << 20) && heap_check(tv, NULL) == NULL);
        uint64_t fulls = tv->gc.fulls, minors = tv->gc.minors;
        for (int i = 0; i < 1 << 19; i++) (void)tuple(tv, 2, i);   /* 12 MiB of garbage */
        CHECK("and the nursery filled with garbage is collected by minor collections",
              tv->gc.minors >= minors + 2 && tv->gc.fulls == fulls && heap_check(tv, NULL) == NULL);
        VM *pv = new_vm(4 << 20);
        pv->gc.old_kind = OLD_SEGFIT;
        heap_nursery(pv, 1 << 20);
        vm_gc(pv, 0);
        CHECK("the low-pause collector's heap stays twice what lives, at least its first size",
              pv->gc.size == (size_t)4 << 20 && heap_check(pv, NULL) == NULL);
        vm_destroy(tv);
        vm_destroy(pv);
    }

    /* and its nursery filled is a full collection while the last minor one
       promoted more than the last full one left live (heap.c, full_cheaper):
       a list promoted, then dead, is found dead by full collections, until
       one leaves more live than that again */
    {
        VM *fv = new_vm(4 << 20);
        fv->gc.old_kind = OLD_IMMIX;
        fv->gc.nursery_max = 1 << 20;
        heap_nursery(fv, 1 << 20);
        vm_gc(fv, 0);
        vm_push(fv, mk_imm(0));
        list_onto(fv, 50000);   /* 1.2 MB, live while it is made */
        CHECK("a minor collection promotes the list made so far",
              fv->gc.minors == 1 && fv->gc.promoted_last > ((size_t)3 << 20) / 4 && fv->gc.promoted_last > fv->live_last);
        fv->stack[fv->sp - 1] = mk_imm(0);
        uint64_t fulls = fv->gc.fulls, minors = fv->gc.minors;
        for (int i = 0; i < 1 << 17; i++) (void)tuple(fv, 2, i);   /* 3 MiB of garbage */
        CHECK("then the nursery filled is a full collection, which finds the list dead, and again",
              fv->gc.fulls >= fulls + 2 && fv->gc.minors == minors && fv->live_last < fv->gc.promoted_last && heap_check(fv, NULL) == NULL);
        list_onto(fv, 125000);   /* 3 MB */
        CHECK("and a minor one again once a full one leaves more live than that",
              fv->gc.minors > minors && heap_check(fv, NULL) == NULL);
        vm_destroy(fv);
    }

    /* The stack's roots count on the full one's side, a word each: the same
       list, promoted, then dead, over a stack of 200,000 roots, is not
       looked for by full collections, each of which would take them all */
    {
        VM *sv = new_vm(4 << 20);
        sv->gc.old_kind = OLD_IMMIX;
        sv->gc.nursery_max = 1 << 20;
        heap_nursery(sv, 1 << 20);
        vm_grow_stack(sv, 200064);
        for (int i = 0; i < 200000; i++) vm_push(sv, mk_imm(i));
        vm_gc(sv, 0);
        CHECK("a full collection counts the stack's roots, a word each",
              sv->seen->root_bytes == 200000 * sizeof(Value) && sv->live_last < ((size_t)1 << 16));
        list_onto(sv, 50000);
        CHECK("a minor collection promotes less than the stack's roots", sv->gc.minors == 1
              && sv->gc.promoted_last > ((size_t)3 << 20) / 4 && sv->gc.promoted_last < sv->seen->root_bytes);
        sv->stack[sv->sp - 1] = mk_imm(0);
        uint64_t fulls = sv->gc.fulls, minors = sv->gc.minors;
        for (int i = 0; i < 1 << 17; i++) (void)tuple(sv, 2, i);   /* 3 MiB of garbage */
        CHECK("then the nursery filled is a minor collection, the full one having the whole stack to take",
              sv->gc.minors >= minors + 2 && sv->gc.fulls == fulls && heap_check(sv, NULL) == NULL);
        vm_destroy(sv);
    }

    /* and a minor one is tried again once the full ones chosen since the
       last have cost eight nurseries: of a list a minor collection promoted,
       most lives, and the program makes garbage alone after, which a full
       collection would mark the list for at every nursery, for ever; the
       minor one tried promotes nothing, and the next are minor ones too */
    {
        VM *kv = new_vm(4 << 20);
        kv->gc.old_kind = OLD_IMMIX;
        kv->gc.nursery_max = 1 << 20;
        heap_nursery(kv, 1 << 20);
        vm_gc(kv, 0);
        vm_push(kv, mk_imm(0));
        list_onto(kv, 45000);
        CHECK("a minor collection promotes the list, more than lived", kv->gc.minors == 1 && kv->gc.promoted_last > kv->live_last);
        for (int i = 0; i < 15000; i++) kv->stack[kv->sp - 1] = obj_field(val_ptr(kv->stack[kv->sp - 1]), 0);
        uint64_t fulls = kv->gc.fulls, minors = kv->gc.minors;
        for (int i = 0; i < 1 << 21; i++) (void)tuple(kv, 2, i);   /* 48 MiB of garbage */
        CHECK("a full collection is chosen, whose cost is what lives", kv->gc.fulls > fulls && kv->live_last > (size_t)700000);
        CHECK("and not for ever: they cost eight nurseries, and then minor ones promote nothing",
              kv->gc.fulls <= fulls + 13 && kv->gc.minors >= minors + 30 && kv->gc.promoted_last == 0 && heap_check(kv, NULL) == NULL);
        vm_destroy(kv);
    }

    {
        /* the raw-address family's guard (heap_overlap; docs/ffi/addresses.md):
           an object of the old space, of the nursery, a large object, the
           value stack overlap the VM's memory; memory of C's does not */
        VM *gv = new_vm(1 << 20);
        heap_nursery(gv, 1 << 14);
        vm_push(gv, tuple(gv, 2, 1));
        Obj *young = val_ptr(gv->stack[0]);
        CHECK("a young object's bytes overlap the nursery",
              heap_overlap(gv, (uintptr_t)young, 8) && strcmp(heap_overlap(gv, (uintptr_t)young, 8), "the nursery") == 0);
        vm_gc(gv, 0);
        Obj *old = val_ptr(gv->stack[0]);
        CHECK("an old object's overlap a chunk of the heap",
              heap_overlap(gv, (uintptr_t)obj_fields(old), 16) && strcmp(heap_overlap(gv, (uintptr_t)obj_fields(old), 16), "a chunk of the heap") == 0);
        vm_push(gv, mk_ptr(vm_alloc(gv, K_BYTES, 0, 16384, 16384)));
        CHECK("a large object's overlap the large objects' chunks",
              heap_overlap(gv, (uintptr_t)val_ptr(gv->stack[1]), 1) && strcmp(heap_overlap(gv, (uintptr_t)val_ptr(gv->stack[1]), 1), "a chunk of the large objects") == 0);
        CHECK("a slot of the value stack overlaps it",
              heap_overlap(gv, (uintptr_t)&gv->stack[1], 8) && strcmp(heap_overlap(gv, (uintptr_t)&gv->stack[1], 8), "the value stack") == 0);
        CHECK("a range ending at the stack's first byte overlaps it", heap_overlap(gv, (uintptr_t)gv->stack - 4, 5) != NULL);
        char *mine = malloc(64);
        CHECK("C's memory does not", mine && heap_overlap(gv, (uintptr_t)mine, 64) == NULL);
        CHECK("and no bytes are no access", heap_overlap(gv, (uintptr_t)&gv->stack[0], 0) == NULL);
        CHECK("a range ending before the stack does not", heap_overlap(gv, (uintptr_t)gv->stack - 4, 4) == NULL);
        free(mine);
        vm_destroy(gv);
    }

    {
        /* Two workers of one program (vm.h, The state, in three): what each
           holds of its own -- its result slots, its counts, its alloc -- is
           seen by the collector, the totals and the check, and what each
           copies of the shared part is made again for both */
        VM *one = new_vm(1 << 20), *two = calloc(1, sizeof *two);
        if (!two) return 2;
        two->shared = one->shared;
        for (int i = 0; i < VM_RETS; i++) two->rets[i] = mk_unit();
        one->next_worker = two;
        heap_nursery(one, 1 << 14);
        CHECK("both workers have the nursery's range", two->view.young_from == one->view.young_from && two->view.young_size == 1 << 14);
        two->view.marking = 1;
        CHECK("a copy of the second that is not what it copies is found", vm_view_stale(one) && heap_check(one, NULL) != NULL);
        vm_view(one);
        CHECK("and vm_view makes it again", heap_check(one, NULL) == NULL);
        one->rets[1] = tuple(one, 2, 100);
        two->rets[1] = tuple(one, 2, 200);
        Obj *mine = val_ptr(one->rets[1]), *its = val_ptr(two->rets[1]);
        collect_minor(one);
        CHECK("a minor collection takes the result slots of each",
              val_ptr(one->rets[1]) != mine && val_ptr(two->rets[1]) != its && !heap_is_young(one, val_ptr(two->rets[1])));
        vm_gc(one, 0);
        CHECK("and so does a full one, each its own",
              obj_field(val_ptr(one->rets[1]), 0) == mk_imm(100) && obj_field(val_ptr(two->rets[1]), 0) == mk_imm(200));
        CHECK("the check takes them", heap_check(one, NULL) == NULL);
        Value was = two->rets[1];
        two->rets[1] = mk_ptr((Obj *)((char *)val_ptr(was) + 8));
        CHECK("and finds one that is no object's", heap_check(one, NULL) != NULL);
        two->rets[1] = was;
        size_t boxes = heap_boxes(one), used = heap_used(one);
        Totals before = vm_totals(one);
        two->instructions += 3;
        two->bytes_allocated += 16;
        two->objects_allocated += 1;
        two->young_boxes += 16;
        two->alloc.used += 16;
        Totals after = vm_totals(one);
        CHECK("the counts are summed", after.instructions == before.instructions + 3 && after.bytes == before.bytes + 16
                                       && after.objects == before.objects + 1);
        CHECK("and what their allocs hold", heap_boxes(one) == boxes + 16 && heap_used(one) == used + 16);
        two->alloc.used = 0;
        collect_minor(one);
        CHECK("which a collection empties", two->young_boxes == 0 && heap_boxes(one) == boxes);
        /* a file the program opened is where it was while others are opened */
        size_t h;
        OpenFile *out = vm_file(one, 1), *first = vm_file_new(one, &h);
        int kept = first && h == 3;
        for (size_t i = 4; i < 100; i++) kept = kept && vm_file_new(one, &h) == vm_file(one, i) && h == i;
        CHECK("the files stay where they are", kept && vm_file(one, 1) == out && out->fd == 1 && vm_file(one, 3) == first);
        CHECK("and one that nothing was opened as is closed", first->fd == -1 && vm_file(one, 99)->fd == -1);
        CHECK("and no other handle is one", !vm_file(one, 100) && !vm_file(one, UINT64_MAX));
        one->next_worker = NULL;
        free(two);
        vm_destroy(one);
    }

    /* The nursery as a pool of pieces (runtime/gc/nursery.c; the
       concurrent-runtime roadmap's M16, D32): a worker fills one and draws
       the next, and only the pool's end is a collection; and the second
       worker draws from the same pool */
    {
        VM *one = new_vm(1 << 20);
        one->gc.piece_want = 4096;
        heap_nursery(one, 1 << 14);
        char *from = one->alloc.from;
        CHECK("the nursery is cut into pieces, and alloc is the first",
              one->gc.npieces == 4 && from == one->view.young_from && one->alloc.size == 4096 && one->view.young_size == 1 << 14);
        size_t each = obj_size(val_ptr(tuple(one, 2, 0))), fit = 4096 / each, n = 1;
        uint64_t minors = one->gc.minors;
        for (; n < 4 * fit; n++) tuple(one, 2, (int64_t)n);
        CHECK("a piece that is full is followed by another, not by a collection",
              one->gc.minors == minors && one->piece == 4 && one->alloc.from == from + 3 * 4096);
        CHECK("and what every piece holds is counted", heap_used(one) == one->gc.closed + n * each && heap_check(one, NULL) == NULL);
        size_t seen = 0;
        int order = 1;
        for (Obj *o = young_first(one); o; o = young_next(one, o)) order = order && obj_field(o, 0) == mk_imm((int64_t)seen++);
        CHECK("the walk of the young objects takes those of each piece, in their order", order && seen == n);
        one->gc.left_used += 16;
        CHECK("pieces that hold other than is counted are found", heap_check(one, NULL) != NULL);
        one->gc.left_used -= 16;
        tuple(one, 2, 0);
        CHECK("no piece left is a collection, and the first piece the worker's again",
              one->gc.minors == minors + 1 && one->piece == 1 && one->alloc.from == from && one->alloc.used == each && one->gc.left_used == 0);
        VM *two = calloc(1, sizeof *two);
        if (!two) exit(2);
        two->shared = one->shared;
        two->fiber = one->shared->fibers;
        two->seen = &one->shared->first_seen;
        one->next_worker = two;
        vm_view(one);
        CHECK("another worker has no piece until it draws one", nursery_draw(two) && two->piece == 2 && two->alloc.from == from + 4096);
        for (int i = 0; i < 300; i++) { tuple(one, 2, i); tuple(two, 2, i); }
        CHECK("two workers never have the same", one->piece != two->piece && heap_check(one, NULL) == NULL);
        uint32_t its = two->piece;
        two->piece = one->piece;
        CHECK("which would be found", heap_check(one, NULL) != NULL);
        two->piece = its;
        collect_minor(one);
        CHECK("a collection takes the pieces of both, and the one that did not make it has none",
              one->piece == 1 && two->piece == 0 && two->alloc.size == 0 && heap_check(one, NULL) == NULL);
        one->next_worker = NULL;
        free(two);
        vm_destroy(one);
    }

    /* what the pieces leave at the nursery's end: a piece of its own where it
       holds every object that is made in the nursery, else the last one's */
    {
        VM *ends = new_vm(1 << 20);
        ends->gc.piece_want = (size_t)1 << 20;
        heap_nursery(ends, ((size_t)1 << 20) + 4096);
        CHECK("4 KiB past a piece of 1 MiB are that piece's, where objects of 6,000 bytes are the nursery's",
              ends->gc.los_min == 8192 && ends->gc.npieces == 1 && ends->alloc.size == ((size_t)1 << 20) + 4096);
        heap_nursery(ends, ((size_t)1 << 20) + 8192);
        CHECK("and 8 KiB a piece", ends->gc.npieces == 2 && ends->alloc.size == (size_t)1 << 20);
        ends->gc.piece_want = (size_t)64 << 10;
        for (size_t past = 8; past <= 16384; past += 1024) {
            heap_nursery(ends, ((size_t)128 << 10) + past);
            size_t end = (size_t)(ends->view.young_from - (char *)0) + ends->view.young_size;
            int in = 1;
            uint64_t minors = ends->gc.minors;
            while (ends->gc.minors == minors) {
                Obj *o = vm_alloc(ends, K_STRING, 0, 6000, obj_payload_bytes(K_STRING, 6000));
                memset(obj_bytes(o), 'x', 6000);
                in = in && heap_is_young(ends, o) && (size_t)((char *)o - (char *)0) + obj_size(o) <= end;
            }
            if (!in || heap_check(ends, NULL)) CHECK("every object of the nursery ends in it", 0);
        }
        CHECK("whatever is left at the end, the objects end in the nursery", heap_check(ends, NULL) == NULL);
        vm_destroy(ends);
    }

    /* The heap's range (nursery.c; D44): a chunk given back is no memory, its
       address stays the heap's, and what is made there next is zero */
    {
        VM *rv = new_vm(1 << 20);
        rv->gc.nursery_max = (size_t)4 << 20;
        heap_nursery(rv, 1 << 16);
        if (rv->gc.nranges) {
            Chunk *c = slot_take(rv);
            memset(c, 0x5a, CHUNK_SIZE);
            c->slot = 1;
            c->size = CHUNK_SIZE;
            chunk_release(rv, c);
            Chunk *again = slot_take(rv);
            int zero = 1;
            for (size_t i = 0; again && i < CHUNK_SIZE; i += 512) zero = zero && ((char *)again)[i] == 0;
            CHECK("a chunk given back is taken again at its place, and zero", again == c && zero);
#ifdef __linux__
            /* the system made to refuse a mapping of that size, as it does a process with too many: every mapping to
               come is to stay in memory, of which a process may keep little (none is refused where root runs this) */
            struct rlimit most, little;
            getrlimit(RLIMIT_MEMLOCK, &most);
            little = most;
            little.rlim_cur = (rlim_t)64 << 10;
            memset(again, 0x5a, CHUNK_SIZE);
            again->slot = 1;
            again->size = CHUNK_SIZE;
            if (setrlimit(RLIMIT_MEMLOCK, &little) == 0 && mlockall(MCL_FUTURE) == 0) {
                void *none = mmap(NULL, CHUNK_SIZE, PROT_NONE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE, -1, 0);
                chunk_release(rv, again);
                munlockall();
                CHECK("a mapping is refused", none == MAP_FAILED || !MLOCKALL || geteuid() == 0);
                if (none != MAP_FAILED) munmap(none, CHUNK_SIZE);
            } else chunk_release(rv, again);
            setrlimit(RLIMIT_MEMLOCK, &most);
            again = slot_take(rv);
            zero = 1;
            for (size_t i = 0; again && i < CHUNK_SIZE; i += 512) zero = zero && ((char *)again)[i] == 0;
            CHECK("one given back while the system has no mapping for it is zero too", again == c && zero);
            /* and what the system will not give is none: no memory, which who asks tells, and not a wait for it */
            size_t slots = rv->gc.nslots;
            getrlimit(RLIMIT_DATA, &most);
            little = most;
            little.rlim_cur = 4096;
            chunk_release(rv, again);
            setrlimit(RLIMIT_DATA, &little);
            again = slot_take(rv);
            Chunk *other = chunk_try(rv, 64, CHUNK_OLD, 1);
            setrlimit(RLIMIT_DATA, &most);
            CHECK("no memory for a chunk is said, and its place is kept", again == NULL && other == NULL && rv->gc.nslots == slots + 1);
#endif
            HeapRange *r = &rv->gc.ranges[0];
            CHECK("the nursery is in the range, with room to grow",
                  rv->view.young_from >= r->base && rv->view.young_from < r->base + r->slots * CHUNK_SIZE && rv->gc.nursery_slots == 3);
            const char *from = rv->view.young_from;
            nursery_start(rv, (size_t)4 << 20);
            memset(rv->alloc.from, 1, rv->alloc.size);
            CHECK("where it grows and stays", rv->view.young_from == from && rv->alloc.size == (size_t)4 << 20);
            nursery_start(rv, 1 << 16);
            CHECK("and shrinks", rv->view.young_from == from && rv->alloc.size == 1 << 16 && heap_check(rv, NULL) == NULL);
            nursery_start(rv, (size_t)32 << 20);
            memset(rv->alloc.from, 1, rv->alloc.size);
            nursery_start(rv, 1 << 16);
            CHECK("one larger than its room has another place, whose memory goes back past a bound",
                  rv->view.young_from != from && rv->gc.nursery->size <= ((size_t)9 << 20) && heap_check(rv, NULL) == NULL);
            nursery_start(rv, (size_t)32 << 20);
            zero = 1;
            for (size_t i = (size_t)16 << 20; i < rv->alloc.size; i += 4096) zero = zero && rv->alloc.from[i] == 0;
            CHECK("and comes back zero", zero);
        } else CHECK("a machine of 64 bits has a range", sizeof(void *) < 8);
        vm_destroy(rv);
    }

#ifdef RUNE_BARRIER_CARDS
    /* the measuring barrier: a store into an object marks the card of its field, a fill of a fresh one does not */
    memset(rune_cards, 0, CARD_COUNT);
    Obj *r = val_ptr(vm->stack[0]);
    size_t card = ((uintptr_t)&obj_fields(r)[0] >> CARD_SHIFT) & (CARD_COUNT - 1);
    obj_fill_field(r, 0, mk_imm(1));
    CHECK("a fill marks nothing", rune_cards[card] == 0);
    obj_set_field(vm, r, 0, mk_imm(2));
    CHECK("a store marks the card of its field", rune_cards[card] == 1);
#endif

    if (fails) { printf("heap_test: %d failed\n", fails); return 1; }
    printf("heap_test: the collector's hooks hold\n");
    return 0;
}

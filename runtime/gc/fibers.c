/* The collector's part of the fibers (runtime/fiber.h; docs/runtime.md,
   Fibers; docs/plans/concurrent-runtime/concurrent-runtime.md, D13, D40).

   The roots are the fiber that runs, those that are ready, those that wait
   for what comes from outside the program -- an alarm and the user's
   interrupt among that -- and the first.
   Of another, parked, the stack and the values are part of its object
   (K_THUNK, THUNK_FIBER): a collection that reaches one takes them then --
   the copier and the marking as they take the field that points to it
   (gc_shortcut_walk, gc.h, which every field that points to a suspension
   or an indirection goes through already), a cycle of the low-pause
   collector as it takes the object off its gray list (cycle.c). What a
   collection has reached is told by its number (Fiber.epoch), so that a
   collection writes to no fiber it does not reach. Once nothing is left to
   follow, a parked fiber not reached is one that nothing can wake: it is
   freed with its stack (gc_fibers_sweep), its object going as any does.

   A suspension under evaluation reaches its evaluator, whose name it has,
   and the fibers that wait for it (fiber.c, Suspensions; each reaches the
   one that came before it): it is they who will make it a value, and it
   that will wake them. In a program with suspensions the CAF tables
   (caf.c) take of each stack what they take of the running fiber's.

   A minor collection takes the fibers that ran since the last one, or were
   given a value or made (Fibers.touched), as roots, whether or not an
   object names them, and asks after no other: their stacks hold nothing
   young.

   While a cycle marks, a parked stack is as it was when the cycle began,
   for it has not run: it is taken where its object is reached or, before
   anything is written there, where it is made ready (fiber_wait_unpark). Among
   several workers it is named there and taken in the next stop
   (gc_fiber_shade), or by the worker that runs it before (gc_fiber_logged). */
#include "gc/gc.h"
#include "fiber.h"
#include "world.h"

/* ---- the stacks that wait, each in the VM's place while it is walked ---- */
void fiber_walk_begin(VM *vm, FiberWalk *w) {
    w->runs = vm->fiber;
    w->top_live = vm->top_live;
    w->top_frame = vm->top_frame;
    w->verify_frame = vm->verify_frame;
    w->scope = vm->callback_scope;
    w->room = vm_room_left(vm) != 0;
    fiber_save(vm, vm->fiber);
    vm->callback_scope = NULL;   /* a callback's frames are the running fiber's */
    vm->verify_frame = NULL;
    vm_room_set(vm, 0);          /* the one that runs has it made again */
}
void fiber_walk_in(VM *vm, Fiber *f) {
    /* (asked before this VM has f for the fiber that it runs, or it would be found first, where it comes before that worker) */
    VM *k = f->state == FIBER_RUNS ? world_running(vm, f) : NULL;
    fiber_load(vm, f);
    vm->fiber = f;
    vm->seen = f->seen ? f->seen : walker_unseen(vm);
    vm->top_frame = NULL;
    /* its topmost frame waits at a RESULT, as those below it do: a register
       not live there may hold what an earlier frame left. Not so one that
       another worker runs, stopped where it is: what of its frame is live is
       what its compiled code said last, as for the fiber that runs here, and
       else every slot; and C's frames of a callback may lie on it */
    if (f->state == FIBER_RUNS) {
        vm->callback_scope = k ? k->callback_scope : NULL;
        if (k && k != vm) { vm->top_frame = k->top_frame; vm->top_live = k->top_live; }
    } else {
        vm->callback_scope = NULL;
        if (f->frames_active && vm->shared->frame_live) isa_fiber_top(vm);
    }
}
void fiber_walk_out(VM *vm, Fiber *f) { fiber_save(vm, f); }
void fiber_walk_end(VM *vm, const FiberWalk *w) {
    fiber_load(vm, w->runs);
    vm->fiber = w->runs;
    vm->seen = w->runs->seen ? w->runs->seen : &vm->shared->sched.unseen;
    vm->top_live = w->top_live;
    vm->top_frame = w->top_frame;
    vm->verify_frame = w->verify_frame;
    vm->callback_scope = w->scope;
    if (w->room) vm_room_again(vm);
}

/* ---- a full collection, and a cycle ---- */
void gc_fiber_values(VM *vm, Fiber *f, void (*visit)(VM *, Value *)) {
    if (val_is_ptr(f->object)) visit(vm, &f->object);
    if (val_is_ptr(f->local)) visit(vm, &f->local);
    if (val_is_ptr(f->value)) visit(vm, &f->value);
    if (val_is_ptr(f->wait)) visit(vm, &f->wait);
}

static void reached(VM *vm, Fiber *f) {
    Fibers *s = &vm->shared->sched;
#if RUNE_WORKERS
    if (vm->walker && vm->gc.marking) {   /* (beside.c: the fiber may be running. Its stack is taken in the next stop, or logged by who runs it) */
        if (__atomic_load_n(&f->epoch, __ATOMIC_RELAXED) != s->epoch) fiber_list(vm, &vm->own->named, f);
        return;
    }
#endif
    if (vm->walker) { mark_many_fiber(vm, f); return; }
    if (f->epoch == s->epoch) return;
    f->epoch = s->epoch;
    fiber_list(vm, &s->reached, f);
}
void gc_fiber_by(VM *vm, uint16_t contag, Value name) {
    Fiber *f = contag == THUNK_FIBER ? fiber_by(vm, name) : thunk_owner(name);
    if (f) reached(vm, f);
}
void gc_fiber_reached(VM *vm, const Obj *o) { gc_fiber_by(vm, o->contag, obj_field(o, 0)); }

void gc_fibers_begin(VM *vm) {
    Fibers *s = &vm->shared->sched;
    if (!s->used) return;
    s->epoch++;
    s->reached.n = 0;   /* (those of a cycle given up) */
    s->root_slots = s->all_slots = 0;
    vm->fiber->epoch = s->epoch;   /* its stack is the VM's (gc_stack_roots) */
}
static void reached_task(void *vm, SchedTask *t) { reached(vm, (Fiber *)(void *)((char *)t - offsetof(Fiber, task))); }
void gc_fibers_roots(VM *vm, void (*visit)(VM *, Value *)) {
    Fibers *s = &vm->shared->sched;
    gc_fiber_values(vm, vm->fiber, visit);
    if (worlds(vm)) FOR_WORKERS(vm, k) {
        if (k != vm && k->fiber != &k->own->nobody) reached(vm, k->fiber);
        if (k->own->left) reached(vm, k->own->left);
    }
    reached(vm, s->first);
    for (Fiber *f = s->head; f; f = f->queue) reached(vm, f);
    if (worlds(vm)) {
        sched_each(vm->shared->world->queues, reached_task, vm);
        fiber_bound_each(vm, reached_task, vm);
    }
    if (s->alarm_of) reached(vm, s->alarm_of);
    if (s->catches) reached(vm, s->catches);   /* (whom the user may wake) */
    FiberCounts all = fibers_counted(vm);
    if (all.nwaiting || all.nlined)
        for (Fiber *f = vm->shared->fibers; f; f = f->next) if (f->state == FIBER_ASKS || f->state == FIBER_PAUSES || f->timed) reached(vm, f);
}

size_t gc_fiber_take(VM *vm, Fiber *f, void (*visit)(VM *, Value *), int nothing_young, int cafs) {
    Fibers *s = &vm->shared->sched;
    gc_fiber_values(vm, f, visit);
    Value waits = f->state == FIBER_WAITS ? fiber_waits_word(f) : THUNK_NOBODY;
    if (f->state == FIBER_WAITS && f->queue) reached(vm, f->queue);
    if (thunk_owner(waits)) reached(vm, thunk_owner(waits));
    fiber_walk_in(vm, f);
    if (cafs) {
        /* (one that another worker runs is stopped in the middle of an
           instruction, whose call its pc is past) */
        caf_frames(vm, visit, cafs == CAFS_LAST, f->state != FIBER_RUNS);
        if (!(waits >> 63)) caf_func(vm, val_int(waits), visit);
    }
    gc_stack_roots(vm, visit);
    if (cafs) { caf_frames_forget(vm); caf_back(vm); }
    if (nothing_young) vm_frames_mark_low(vm, vm_frame_id(vm));
    size_t slots = vm->sp;
    *(vm->walker ? &vm->walker->root_slots : &s->root_slots) += vm->seen->root_bytes / sizeof(Value);
    *(vm->walker ? &vm->walker->all_slots : &s->all_slots) += slots;
    fiber_walk_out(vm, f);
    return slots;
}
size_t gc_fibers_scan(VM *vm, void (*visit)(VM *, Value *), int nothing_young, int cafs) {
    Fibers *s = &vm->shared->sched;
    if (!s->reached.n) return 0;
    size_t slots = 0;
    FiberWalk w;
    fiber_walk_begin(vm, &w);
    while (s->reached.n) slots += gc_fiber_take(vm, s->reached.of[--s->reached.n], visit, nothing_young, cafs);
    fiber_walk_end(vm, &w);
    return slots;
}

/* a stack a cycle has not taken yet, before it is written
   (fiber_wait_unpark, and a suspension's waiters) */
void gc_fiber_shade(VM *vm, Fiber *f) {
    if (worlds(vm)) { fiber_list(vm, &vm->own->named, f); return; }   /* (which the next stop takes, unless a worker runs f first: gc_fiber_logged) */
    reached(vm, f);
    (void)gc_fibers_scan(vm, gc_shade_root, 0, vm->gc.cycle_cafs ? CAFS_NOW : CAFS_NONE);
}

/* The same of several workers, f being what this one is about to run, while a
   cycle marks that has not taken it: all that its stack holds goes into the
   log, as if this worker had written over every slot; with the CAF tables the
   functions of its frames too, by their numbers, whose tables are taken whole,
   where a frame's own is of its code from there on. Nobody else looks into the
   stack meanwhile: it is claimed first, and what marks does so in a stop */
static void logged(VM *vm, Value *v) { if (val_is_ptr(*v) && !heap_is_young(vm, val_ptr(*v))) gc_log(vm, *v); }
void gc_fiber_logged(VM *vm, Fiber *f) {
    fiber_has_epoch(f, vm->shared->sched.epoch);
    if (!vm->own->walks && !(vm->own->walks = calloc(1, sizeof *vm->own->walks))) vm_no_memory(vm, "fibers");
    vm->walker = vm->own->walks;
    if (!f->seen) vm->seen = &vm->walker->unseen;
    gc_fiber_values(vm, f, logged);
    if (f->frames_active && vm->shared->frame_live) isa_fiber_top(vm);
    if (vm->gc.cycle_cafs) {
        FrameRef r;
        for (int more = vm_frame_top(vm, &r); more; more = vm_frame_down(vm, &r)) gc_log(vm, mk_int((int64_t)r.func));
    }
    gc_stack_roots(vm, logged);
    vm->walker = NULL;
    vm->top_frame = NULL;
    vm->seen = f->seen ? f->seen : &vm->shared->sched.unseen;
}
/* one that a worker logged by its name (gc_fiber_shade): over since, perhaps, or another's struct by now, newer than the snapshot */
void gc_fiber_named(VM *vm, Fiber *f) { if (f->state < FIBER_ENDED) reached(vm, f); }

/* every stack that waits and every fiber's values again, where the objects
   moved (compact.c) or became one (share.c) */
void gc_fibers_each(VM *vm, void (*visit)(VM *, Value *)) {
    Fibers *s = &vm->shared->sched;
    if (!s->used) return;
    FiberWalk w;
    gc_fiber_values(vm, vm->fiber, visit);
    fiber_walk_begin(vm, &w);
    for (Fiber *f = vm->shared->fibers; f; f = f->next) {
        if (f == w.runs || f->state >= FIBER_ENDED) continue;
        gc_fiber_values(vm, f, visit);
        fiber_walk_in(vm, f);
        gc_stack_roots(vm, visit);
        fiber_walk_out(vm, f);
    }
    fiber_walk_end(vm, &w);
}

static void quiet(FiberList *l) {
    for (size_t i = 0; i < l->n; i++) l->of[i]->touched = 0;
    l->n = 0;
}
/* Nothing is left to follow: the fibers that wait and were not reached freed. Of the
   structs with no fiber as many kept as were spawned since the last time,
   and a few more, the rest freed: all on one list, of which workers take
   theirs again. full: every stack was taken, and nothing
   is young. */
void gc_fibers_sweep(VM *vm, int full) {
    Fibers *s = &vm->shared->sched;
    if (!s->used) return;
    if (full) {
        quiet(&s->touched);
        if (vm->own) FOR_WORKERS(vm, k) quiet(&k->own->touched);
    }
    uint64_t created = fibers_counted(vm).created, keep = created - s->created_then + 64;
    s->created_then = created;
    s->idle = NULL;
    s->nidle = 0;
    if (vm->own) FOR_WORKERS(vm, k) { k->own->idle = NULL; k->own->nidle = 0; }
    for (Fiber **at = &vm->shared->fibers, *f; (f = *at);) {
        if ((f->state == FIBER_PARKED || f->state == FIBER_WAITS) && !f->timed && f->epoch != s->epoch && f != s->first && f != s->alarm_of && f != s->catches) {
            fiber_dropped(vm, f);
            s->collected++;
        }
        if (f->state != FIBER_ENDED) { at = &f->next; continue; }
        if (s->nidle < keep || f->touched) {
            f->queue = s->idle;
            s->idle = f;
            s->nidle++;
            at = &f->next;
            continue;
        }
        *at = f->next;
        fibers_bytes(vm, 0 - (sizeof *f + f->stack_cap * sizeof *f->stack + f->handlers_cap * sizeof *f->handlers));
        free(f->stack);
        free(f->handlers);
        free(f);
    }
    s->bytes_due = s->bytes > FIBER_BYTES_LEAST / 2 ? 2 * s->bytes : FIBER_BYTES_LEAST;
}

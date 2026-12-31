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
   several workers that is no part of a stop, but for the fibers that run as
   the cycle begins: a fiber that is reached is walked by one of those who mark
   (beside.c), and one that is to run, or to be given something on its stack,
   by the worker that is about to, first. Whose it is, Fiber.epoch says
   (gc_fiber_walked and gc_fiber_shade, below). */
#include "gc/gc.h"
#include "fiber.h"
#include "world.h"
#include "sys/sys.h"
#if RUNE_WORKERS
#define STACK_PAUSE(n) do { if ((n) % 64 == 63) sys_thread_rests(); } while (0)
#include "gc/together.h"
#endif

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
    if (vm->walker && vm->gc.marking) { if (fiber_due(vm, f)) fiber_list(vm, &vm->own->named, f); return; }   /* (whom beside.c takes next) */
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
    s->epoch += 2;
    s->serials_then = s->serials;
    s->reached.n = 0;   /* (those of a cycle given up) */
    s->root_slots = s->all_slots = 0;
    vm->fiber->epoch = s->epoch;   /* its stack is the VM's (gc_stack_roots) */
}
/* one that does not run, which a cycle of several workers leaves to who marks */
static void root(VM *vm, Fiber *f) { if (vm->gc.marking) gc_fiber_later(vm, f); else reached(vm, f); }
static void root_task(void *vm, SchedTask *t) { root(vm, (Fiber *)(void *)((char *)t - offsetof(Fiber, task))); }
void gc_fibers_roots(VM *vm, void (*visit)(VM *, Value *)) {
    Fibers *s = &vm->shared->sched;
    gc_fiber_values(vm, vm->fiber, visit);
    if (worlds(vm)) FOR_WORKERS(vm, k) {
        if (k != vm && k->fiber != &k->own->nobody) reached(vm, k->fiber);
        if (k->own->left) reached(vm, k->own->left);
    }
    root(vm, s->first);
    for (Fiber *f = s->head; f; f = f->queue) root(vm, f);
    if (worlds(vm)) {
        sched_each(vm->shared->world->queues, root_task, vm);
        fiber_bound_each(vm, root_task, vm);
    }
    if (s->alarm_of) root(vm, s->alarm_of);
    if (s->catches) root(vm, s->catches);   /* (whom the user may wake) */
    FiberCounts all = fibers_counted(vm);
    if (all.nwaiting || all.nlined)
        for (Fiber *f = vm->shared->fibers; f; f = f->next) if (f->state == FIBER_ASKS || f->state == FIBER_PAUSES || f->timed) root(vm, f);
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

/* ---- the stack of one that does not run, while a cycle of several workers marks ----

   It is as it was when the cycle began, and is walked once, by who claims it:
   one who marks, for whom what it holds is reached, or the worker that is about
   to run the fiber or to write to its stack, which puts all of it into its log,
   as if it had written over every slot (together.h, stack_claims, with
   Fiber.epoch). Who walks it has it alone, and writes there what any walk may:
   unit in a slot that no frame has or a register that is not live
   (gc_stack_roots). The fiber's own fields stay as they are, but for the
   summary of its stack, which is made in its place (Fiber.seen).
   A walk goes on where a stop is asked for, so in a stop nobody is at one.
   What another gives a fiber meanwhile (Fiber.value) is no part of what it had.
   With the CAF tables the functions of the frames are told too, whose tables
   are taken whole, where a frame's own is of its code from there on. */
#if RUNE_WORKERS
/* in a VM that is there for this alone: the worker's may be in the middle of what its own fiber does */
static size_t walked(VM *vm, Fiber *f, void (*visit)(VM *, Value *), void (*code)(VM *, Value)) {
    Worker *own = vm->own;
    if (!own->looks && !(own->looks = calloc(1, sizeof *own->looks))) vm_no_memory(vm, "fibers");
    if (!own->walks && !(own->walks = calloc(1, sizeof *own->walks))) vm_no_memory(vm, "fibers");
    VM *w = own->looks;
    w->shared = vm->shared;
    w->view = vm->view;
    w->own = own;
    w->jit_own = vm->jit_own;
    w->walker = own->walks;
    fiber_load(w, f);
    w->fiber = f;
    w->seen = f->seen ? f->seen : walker_unseen(w);
    w->top_frame = NULL;
    if (f->frames_active && w->shared->frame_live) isa_fiber_top(w);
    visit(w, &f->object);
    visit(w, &f->local);
    visit(w, &f->value);
    visit(w, &f->wait);
    int waits = __atomic_load_n(&f->state, __ATOMIC_RELAXED) == FIBER_WAITS;   /* (which it stays, with its place among those that do, until this is done) */
    if (waits) {
        const Value word = fiber_waits_word(f);
        if (f->queue) reached(w, f->queue);
        if (thunk_owner(word)) reached(w, thunk_owner(word));
        else if (vm->gc.cycle_cafs && !(word >> 63)) code(w, word);
    }
    if (vm->gc.cycle_cafs) {
        FrameRef r;
        for (int more = vm_frame_top(w, &r); more; more = vm_frame_down(w, &r)) code(w, mk_int((int64_t)r.func));
    }
    gc_stack_roots(w, visit);
    const size_t slots = w->sp;
    for (uint32_t i = 0; i < w->log_used; i++) gc_log(vm, w->log[i]);
    w->log_used = 0;
    vm->jit_own = w->jit_own;
    stack_walked(&f->epoch, vm->shared->sched.epoch);
    return slots;
}
size_t gc_fiber_walked(VM *vm, Fiber *f, void (*visit)(VM *, Value *), void (*code)(VM *, Value)) {
    return stack_claims(&f->epoch, vm->shared->sched.epoch, 0) ? walked(vm, f, visit, code) + 1 : 0;
}
static void logged(VM *vm, Value *v) {
    const Value is = SLOT_READ(v);
    if (val_is_ptr(is) && !heap_is_young(vm, val_ptr(is))) gc_log(vm, is);
}
#endif

/* a stack a cycle has not taken yet, before it is written
   (fiber_wait_unpark, and a suspension's waiters) or its fiber runs */
void gc_fiber_shade(VM *vm, Fiber *f) {
#if RUNE_WORKERS
    if (worlds(vm)) { if (stack_claims(&f->epoch, vm->shared->sched.epoch, 1)) (void)walked(vm, f, logged, gc_log); return; }
#endif
    reached(vm, f);
    (void)gc_fibers_scan(vm, gc_shade_root, 0, vm->gc.cycle_cafs ? CAFS_NOW : CAFS_NONE);
}
/* one that is reached here and may be reached from nowhere else by the time
   that it is looked for: a name for who marks. (By then its fiber may be over,
   and the struct another's, newer than the snapshot: both have the number) */
void gc_fiber_later(VM *vm, Fiber *f) {
    if (worlds(vm)) { if (fiber_due(vm, f)) fiber_list(vm, &vm->own->named, f); return; }
    gc_fiber_shade(vm, f);
}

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
   theirs again. What those kept hold is not counted in what asks for the next
   collection (Fibers.bytes_due), or it would double each time where a program
   goes on dropping the fibers it makes: none asks before they are used again
   (fiber_new). Nor is what those hold that were made since a cycle began, which
   it has not looked at: they are there however many of them nobody can wake, and
   each cycle would come later than the one before for as long as they are slow
   to end. full: every stack was taken, and nothing is young. */
static size_t fiber_bytes(const Fiber *f) { return sizeof *f + f->stack_cap * sizeof *f->stack + f->handlers_cap * sizeof *f->handlers; }
void gc_fibers_sweep(VM *vm, int full) {
    Fibers *s = &vm->shared->sched;
    if (!s->used) return;
    if (full) {
        quiet(&s->touched);
        if (vm->own) FOR_WORKERS(vm, k) quiet(&k->own->touched);
    }
    uint64_t created = fibers_counted(vm).created, keep = created - s->created_then + 64;
    s->created_then = created;
    size_t kept = 0, newer = 0;
    s->idle = NULL;
    s->nidle = 0;
    if (vm->own) FOR_WORKERS(vm, k) { k->own->idle = NULL; k->own->nidle = 0; }
    for (Fiber **at = &vm->shared->fibers, *f; (f = *at);) {
        if ((f->state == FIBER_PARKED || f->state == FIBER_WAITS) && !f->timed && f->epoch != s->epoch && f != s->first && f != s->alarm_of && f != s->catches) {
            fiber_dropped(vm, f);
            s->collected++;
        }
        if (f->state != FIBER_ENDED) {
            if (f->serial > s->serials_then) newer += fiber_bytes(f);
            at = &f->next;
            continue;
        }
        if (s->nidle < keep || f->touched) {
            f->queue = s->idle;
            s->idle = f;
            s->nidle++;
            kept += fiber_bytes(f);
            at = &f->next;
            continue;
        }
        *at = f->next;
        fibers_bytes(vm, 0 - fiber_bytes(f));
        free(f->stack);
        free(f->handlers);
        free(f);
    }
    const size_t left = s->bytes > kept + newer ? s->bytes - kept - newer : 0;   /* (one that runs may have another stack than its struct says) */
    s->bytes_due = left > FIBER_BYTES_LEAST / 2 ? 2 * left : FIBER_BYTES_LEAST;
}

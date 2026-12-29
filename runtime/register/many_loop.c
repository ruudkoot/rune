/* The register VM's loop of a worker among several (runevm --workers=N;
   runtime/world.h), in a file of its own beside interp.c's: the same bodies
   (reg_loop.h) and words (loop_words.h), with the accesses of what workers
   share as value.h gives them, not plain. A poll is a place where the worker
   may be stopped, and a primitive that touches more than the heap and what
   the worker has to itself is called with the scheduler's lock. A turn needs
   no lock.

   There is no JIT here yet (M17), so that the loop ends where the program
   does. */
#include "world.h"

static int reg_poll_many(VM *vm, uint32_t len, int call);
static int prim_many(VM *vm, int p);
#define REG_POLL reg_poll_many
#define POLLED() RELOAD(); break
#define CALL_PRIM(p) prim_many(vm, (p))
/* Suspensions (runtime/fiber.c, Suspensions among several workers), from the
   first spawn on, before which no worker runs but one. An ENTER begins again
   where another worker was first: found so by its slow path, or by the claim,
   or since field 0 is no function's any more but a fiber's name or the value.
   The claim says whether the word that was read is an index, since it sees the
   state as it is by now: where it can be had, field 0 was the function's all
   along, and one that is no index is a bad one; where it cannot, the word may
   be a name or a value, as one that looks like an index may, a small integer. */
#define ENTER_BEGINS() { pc -= 9; count--; NEXT; }
#define ENTERS_AGAIN(r) if ((r) == ENTER_AGAIN) ENTER_BEGINS() else (void)0
#define ENTERED(c, held) ((held) ? (int64_t)vm->enters : val_imm(obj_field((c), 0)))
#define TAKEN(c, fidx, held) if (!(held) && (uint64_t)(fidx) >= p->nfuncs && !obj_claim(c)) ENTER_BEGINS() else (void)0
#define CLAIM(c, held) if (!(held) && vm->view.thunks & THUNKS_OWNED && !obj_claim(c)) ENTER_BEGINS() else (void)0
#define THUNKS_SYNC() if (vm->view.thunks) SYNC(); else (void)0
#define THUNKS_RELOAD() if (vm->view.thunks) RELOAD(); else (void)0
#include "loop_words.h"

/* what reg_poll_slow says, after a stop where one was asked for. The
   instruction then goes on: nothing of the heap is in the loop's variables
   at a poll, which comes before it does anything, but the frame's place,
   which is taken again (POLLED). */
#if defined(__GNUC__)
__attribute__((noinline, cold))
#endif
static int reg_poll_many(VM *vm, uint32_t len, int call) {
    if (vm_asked(vm) & INTERRUPT_STOP) {
        world_safepoint(vm);
        if (!vm_asked(vm)) return 0;
    }
    /* a wait that a print left, which is in a line of the file's, and a limit,
       which is the program's; the user's interrupt takes the lock itself */
    int locks = fiber_pending(vm->fiber) & (PENDING_BEHIND | PENDING_LIMITS);
    if (locks) world_take(vm);
    int r = reg_poll_slow(vm, len, call);
    if (locks) world_give(vm);
    return r;
}

/* the primitives that have the effect System, or one that counts as it
   (src/isa/isa.sml) */
static const uint8_t prim_system[PRIM__COUNT] = {
#define X(p) [PRIM_##p] = 1,
RUNE_SYSTEM_PRIMS(X)
#undef X
};
/* Of those, what is asked of the worker, its fiber or the system alone; and
   what is asked of every worker at once, or changes what each has a copy of,
   for which the world is stopped. */
enum { PRIM_ALONE, PRIM_LOCKS, PRIM_STOPS };
static int prim_needs(int p) {
    switch (p) {
    case PRIM_fiber_local: case PRIM_fiber_workers: case PRIM_any_check:
    case PRIM_real_get_round: case PRIM_real_set_round: case PRIM_sys_errno:
    case PRIM_rt_clock_ns: case PRIM_time_now: case PRIM_rt_version:
    case PRIM_shm_load32: case PRIM_shm_store32: case PRIM_shm_fence:
    case PRIM_fiber_self: case PRIM_fiber_local_set: case PRIM_rt_raise_mark:
    case PRIM_rt_max_length: case PRIM_posix_const: case PRIM_posix_getpid:
    case PRIM_rt_interrupt_mask:   /* (which takes the lock where it has to, as those after it do) */
    case PRIM_fiber_wait: case PRIM_fiber_wait_park: case PRIM_fiber_wait_until: case PRIM_fiber_wait_unpark: case PRIM_fiber_yield:
    case PRIM_fiber_spawn: case PRIM_fiber_end: case PRIM_lock_try: case PRIM_lock_take: case PRIM_lock_give:
    case PRIM_foreign: case PRIM_foreign_callback: case PRIM_foreign_blocking: case PRIM_address_of: case PRIM_address_adopt: case PRIM_address_call:
        return PRIM_ALONE;
    case PRIM_rt_bytes: case PRIM_rt_objects: case PRIM_rt_instructions: case PRIM_rt_live: case PRIM_rt_heap_size:
    case PRIM_rt_limit_heap: case PRIM_rt_limit_stack: case PRIM_rt_share:
        return PRIM_STOPS;
    default: return PRIM_LOCKS;
    }
}
static int prim_many(VM *vm, int p) {
    int needs = prim_system[p] ? prim_needs(p) : PRIM_ALONE;
    if (needs == PRIM_ALONE) return prim_table[p](vm);
    world_take(vm);
    if (needs == PRIM_STOPS) world_stopped(vm);
    int r = prim_table[p](vm);
    if (needs == PRIM_STOPS) world_go(vm);
    world_give(vm);
    return r;
}

#define LOOP_NAME loop_many_body
#define TRACED 0
#define SLICED 0
#include "reg_loop.h"
#undef LOOP_NAME
#undef TRACED
#undef SLICED

int loop_many(VM *vm) { return loop_many_body(vm, NULL); }

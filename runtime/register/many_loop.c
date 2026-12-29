/* The register VM's loop of a worker among several (runevm --workers=N;
   runtime/world.h), in a file of its own beside interp.c's: the same bodies
   (reg_loop.h) and words (loop_words.h), with the accesses of what workers
   share as value.h gives them, not plain. A poll is a place where the worker
   may be stopped, and a primitive that touches more than the heap and what
   the worker has to itself is called with the scheduler's lock. A turn needs
   no lock. And the driver of such a worker (loop_many), which goes between
   the loop and compiled code as vm_loop's does. */
#include "world.h"
#include "jit.h"

static int reg_poll_many(VM *vm, uint32_t len, int call);
#define REG_POLL reg_poll_many
#define POLLED() RELOAD(); break
#define CALL_PRIM(p) reg_prim_many(vm, (p))
/* The JIT's words (loop_words.h). A counter is any worker's, and one that two
   write at once may lose a count; an entry is looked at as one that another
   may be giving meanwhile. A compile, and code taken away under --jit-stress,
   may stop the world: the VM exact, and read again after. */
static inline uint32_t counted(uint32_t *n) {
#if defined(__GNUC__)
    uint32_t k = __atomic_load_n(n, __ATOMIC_RELAXED) + 1;
    __atomic_store_n(n, k, __ATOMIC_RELAXED);
    return k;
#else
    return ++*n;
#endif
}
#define TIERS_UP(f, count, threshold) \
    if (JIT_TIERS(vm->shared->jit.mode) && !jit_code(&jit->codes[(f)]) && counted(&jit->codes[(f)].count) >= (threshold)) { \
        SYNC(); \
        jit_tier_up(vm, jit, (f)); \
        RELOAD(); \
    } else (void)0
#define ON_IN_CODE(at_, how) do { SYNC(); vm->jit_own.at = (at_); vm->jit_own.how++; return RUN_NATIVE; } while (0)
#define HANDOVER(f) \
    do { \
        if (jit) { \
            uint32_t f_ = (f); \
            TIERS_UP(vm->func, work, jit->work_threshold); \
            TIERS_UP(f_, calls, jit->calls_threshold); \
            if (jit->stress && jit_code(&jit->codes[f_]) && ++vm->jit_own.stress_count % jit->stress == 0) { SYNC(); jit_stress(vm, jit, f_); RELOAD(); } \
            const void *entry_ = jit_code(&jit->codes[f_]); \
            if (entry_) ON_IN_CODE(entry_, handed_native); \
        } \
    } while (0)
#define RESUME_NATIVE(f, at_pc) \
    do { \
        if (jit && jit_code(&jit->codes[(f)])) { \
            const void *there_ = jit_osr(&jit->codes[(f)], (at_pc)); \
            if (there_) ON_IN_CODE(there_, osr_entries); \
        } \
    } while (0)
#define BACKWARD(t) \
    do { \
        if (jit) { \
            uint32_t to_ = (t); \
            TIERS_UP(vm->func, work, jit->work_threshold); \
            const void *there_ = jit_code(&jit->codes[vm->func]) ? jit_osr(&jit->codes[vm->func], to_) : NULL; \
            if (there_) { pc = to_; ON_IN_CODE(there_, osr_entries); } \
        } \
    } while (0)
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
int reg_prim_alone(int p) { return !prim_system[p] || prim_needs(p) == PRIM_ALONE; }
int reg_prim_many(VM *vm, int p) {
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

int loop_many_called(VM *vm) { return loop_many_body(vm, NULL); }

/* The driver, as vm_loop has it: the frame on top run at its tier, until the
   program ends. No worker makes the JIT's tables here but the first, before
   there is another; what makes them again does it within its stop
   (vm_isa_workers), and not who asks for them next. The fiber that a worker
   begins with may have run elsewhere before, and left native code where nothing
   but Fiber.at says (reg_goes_on). */
int loop_many(VM *vm) {
    JitProgram *jit = RUN_JIT ? jit_program(vm) : NULL;
    int r = jit && reg_goes_on(vm, jit) ? RUN_NATIVE : RUN_INTERP;
    for (;;) {
        jit = RUN_JIT ? jit_program(vm) : NULL;
        if (r == RUN_INTERP && jit) {
            uint32_t f = vm->func;
            if (JIT_TIERS(vm->shared->jit.mode) && !jit_code(&jit->codes[f]) && vm->pc == vm->prog.funcs[f].code_offset
                && counted(&jit->codes[f].calls) >= jit->calls_threshold) jit_tier_up(vm, jit, f);
            const void *at = jit_code(&jit->codes[f]) ? jit_osr(&jit->codes[f], vm->pc) : NULL;
            if (at) { vm->jit_own.at = at; vm->jit_own.osr_entries++; r = RUN_NATIVE; }
        }
        r = r == RUN_NATIVE ? jit_run(vm, jit, vm->jit_own.at) : loop_many_body(vm, jit);
        if (r == RUN_HALT) return 0;
    }
}

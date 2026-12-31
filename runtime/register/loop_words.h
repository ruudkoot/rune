/* What the register VM's loops that the driver runs a program in share, and
   the debug loop does not (runtime/register/interp.c, which has loop_fast
   and loop_traced, and runtime/register/slice_loop.c, which has the
   deterministic schedule's): the words of the JIT and of the polls. SLICED is each
   loop's own. */
#ifndef RUNE_REGISTER_LOOP_WORDS_H
#define RUNE_REGISTER_LOOP_WORDS_H

#include "reg_words.h"
#include "fiber.h"

/* the loops (reg_loop.h), but for the two that are the driver's file's */
int loop_debug(VM *vm, JitProgram *jit);    /* runtime/register/debug_loop.c */
int loop_sliced(VM *vm, JitProgram *jit);   /* runtime/register/slice_loop.c */
int loop_many(VM *vm);                      /* runtime/register/many_loop.c */
int loop_many_called(VM *vm);               /* ... in a foreign callback, interpreted (vm_callback_loop) */
int reg_goes_on(VM *vm, JitProgram *jit);

/* The words of the JIT's counters and entries, which one worker writes and
   reads as they are; many_loop.c has its own. The frame on top handed to the
   driver, where function f has native code (runtime/register/jit.h): the VM
   made exact first */
#ifndef HANDOVER
#define HANDOVER(f) \
    do { \
        if (jit) { \
            CodeObject *co_ = &jit->codes[(f)]; \
            if (JIT_TIERS(vm->shared->jit.mode)) { \
                /* the work of the frame on top too, the function called: \
                   counting its caller's here instead was measured worse \
                   (native-frames.md, M8; runtime/register/README.md, Tiering) */ \
                CodeObject *me_ = &jit->codes[vm->func]; \
                if (!me_->entry && ++me_->work >= jit->work_threshold) jit_tier_up(vm, jit, vm->func); \
                if (!co_->entry && ++co_->calls >= jit->calls_threshold) jit_tier_up(vm, jit, (f)); \
            } \
            if (co_->entry && jit->stress && ++vm->jit_own.stress_count % jit->stress == 0) jit_invalidate(vm, jit, (f)); \
            if (co_->entry) { SYNC(); vm->jit_own.at = co_->entry; vm->jit_own.handed_native++; return RUN_NATIVE; } \
        } \
    } while (0)
/* a JUMP back to t, the head of a loop (M6): the function's counter, its
   code where the counter says so, and on in the code at t where it has
   some, the frame being the same */
#define BACKWARD(t) \
    do { \
        if (jit) { \
            CodeObject *co_ = &jit->codes[vm->func]; \
            if (!co_->entry && JIT_TIERS(vm->shared->jit.mode) && ++co_->work >= jit->work_threshold) jit_tier_up(vm, jit, vm->func); \
            if (co_->entry) { \
                const void *at_ = jit_osr(co_, (t)); \
                if (at_) { pc = (t); SYNC(); vm->jit_own.at = at_; vm->jit_own.osr_entries++; return RUN_NATIVE; } \
            } \
        } \
    } while (0)
/* on at pc in the code of function f, where it has some and a run begins
   there (M6): a return into a frame that kept no native address, a raise
   into a handler that kept none */
#define RESUME_NATIVE(f, at_pc) \
    do { \
        if (jit && jit->codes[(f)].entry) { \
            const void *at_ = jit_osr(&jit->codes[(f)], (at_pc)); \
            if (at_) { SYNC(); vm->jit_own.at = at_; vm->jit_own.osr_entries++; return RUN_NATIVE; } \
        } \
    } while (0)
#endif
/* The deterministic schedule (runevm --slice=N; runtime/fiber.h,
   fiber_turn): where the running fiber has had its slice, the instruction
   put off, its count taken back, and another fiber goes on where it was. In
   the loops with SLICED alone, so that a program that did not ask for it
   does not ask for the count. Not a do-while, for that NEXT. */
#define SLICE_OVER(len) \
    if (SLICED && RARELY(count >= vm->slice_end)) { \
        SYNC(); \
        if (fiber_turn(vm, (len))) { RELOAD(); count = vm->instructions; FIBER_GOES_ON(); NEXT; } \
    } else (void)0
/* the user's interrupt, where one waits and the mask lets it, raised at
   this instruction as RAISE raises (VM.interrupt; D11): at a jump back and
   at a call, before either does anything -- and, at a call alone, a limit
   the program catches (vm.h, INTERRUPT_PENDING). The test is of the flag whole,
   as it was before the debugger, and what it found is the cold path's to
   tell (reg_poll_slow): the interrupt raised, the mask's wait, or -- where the
   debugger makes the interrupt a pause, or has put debug mode on -- the
   instruction, len bytes back, left to the debug loop, uncounted. Not a
   do-while: NEXT is `continue` in the switch's loop. */
#ifndef REG_POLL
#define REG_POLL reg_poll_slow
#endif
#define POLL_AT(len, call) \
    SLICE_OVER(len); \
    if (vm_asked(vm)) { \
        SYNC(); \
        switch (REG_POLL(vm, (len), (call))) { \
        case 1: RELOAD(); RAISED(); NEXT; \
        case 2: return RUN_INTERP; \
        case 3: RELOAD(); count = vm->instructions; FIBER_GOES_ON(); NEXT; \
        default: POLLED(); \
        } \
    } else (void)0
/* what a poll that has nothing for the fiber leaves changed: nothing, but
   where the worker may have been stopped at it (many_loop.c) */
#ifndef POLLED
#define POLLED() break
#endif
/* a call's poll, which raises a limit the program catches too (vm_limit_due),
   and a jump back's, which does not */
#define POLL(len) POLL_AT((len), 1)
#define POLL_BACK(len) POLL_AT((len), 0)
/* the debug loop's look at an instruction (loop_debug, below); nothing in
   the others */
#define DBG_CHECK() ((void)0)
/* a primitive put debug mode on (PRIMPUSH, PRIM_NEW_WORLD): the program to
   the driver, which runs the debug loop */
#define DEBUG_BEGUN() do { if (vm->shared->dbg && vm->shared->dbg->on) { SYNC(); return RUN_INTERP; } } while (0)
/* a return into native code, at the address the frame kept */
#define RETURN_NATIVE(at_) do { SYNC(); vm->jit_own.at = (at_); vm->jit_own.handed_native++; return RUN_NATIVE; } while (0)
/* another fiber in the running one's place, the VM reloaded: on where it left
   compiled code (Fiber.at), which of native code nothing else tells, or in
   its function's code at pc, or here */
#define FIBER_GOES_ON() do { if (jit && reg_goes_on(vm, jit)) return RUN_NATIVE; } while (0)
/* a return into compiled code, at the landing of the return word w, which
   takes the value v from the VM (the enter stub) with the frame that
   returns as it is: its landing pops it (native-frames.md, M4) */
#define RETURN_LANDING(w, v) \
    do { \
        if (jit) { \
            SYNC(); \
            vm->ret_value = (v); \
            vm->jit_own.at = (const void *)(uintptr_t)((w) - JIT_RET_BIAS); \
            vm->jit_own.handed_native++; \
            return RUN_NATIVE; \
        } \
    } while (0)
/* the program became another (Runtime.restore): the JIT's view of it again */
#define NEW_PROGRAM() (jit = RUN_JIT && !vm->shared->trace ? jit_program(vm) : NULL)
/* after a raise (vm_raise, which left the handler it took at hp): on in the
   handler's native code where it has some, else the next instruction. Not a
   do-while: NEXT is `continue` in the switch's loop. */
#define RAISED() \
    { \
        if (jit && vm->handlers[vm->hp].native) RETURN_NATIVE(vm->handlers[vm->hp].native); \
        RESUME_NATIVE(vm->func, pc); \
        NEXT; \
    }

#endif

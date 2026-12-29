/* What runtime/register's loops share (runtime/register/interp.c, which
   has loop_fast and loop_traced, runtime/register/slice_loop.c, which has the
   deterministic schedule's, and runtime/register/debug_loop.c, which has the
   debugger's): the words the bodies of src/isa/regs.sml are
   written in that are the same in each. Each file defines the rest --
   HANDOVER, BACKWARD, POLL, RAISED and the others of the JIT and the
   debugger -- or includes loop_words.h, and then reg_loop.h. Several files, so that
   a loop is no part of what the compiler weighs as it compiles another. */
#ifndef RUNE_REGISTER_WORDS_H
#define RUNE_REGISTER_WORDS_H

#include "regvm.h"
#include "live.h"
#include "fastprim.h"
#include "jit.h"

#ifndef RUNE_JIT
#define RUNE_JIT 1
#endif

#define RUN_JIT (RUNE_JIT != 0)

/* a condition that seldom holds: said to the C compiler where a path that
   few programs take would cost every other instruction of the loop a
   register (a switch of fibers did, 0.3 machine instructions each) */
#ifdef __GNUC__
#define RARELY(c) __builtin_expect((c) != 0, 0)
#else
#define RARELY(c) (c)
#endif

#if defined(__GNUC__) && !defined(RUNE_SWITCH)
#define THREADED 1
/* a computed goto is not ISO C, which -pedantic says of every one */
#pragma GCC diagnostic ignored "-Wpedantic"
#else
#define THREADED 0
#endif

/* a primitive called: at once, but in the loop of a worker among several */
#ifndef CALL_PRIM
#define CALL_PRIM(p) prim_table[(p)](vm)
#endif

/* The words the bodies are written in (src/isa/regs.sml). The loop is
   given the JIT's view of the program (jit), NULL where --jit is off. */
#define R(x) (base[(x)])
#define LIST(i) read_i32(L + 4 * (size_t)(i))
#define PUSH(v) (*sp++ = (v))
#define POP() (*--sp)
#define SYNC() (vm->sp = (size_t)(sp - vm->stack), vm->pc = pc, vm->instructions = count)
#define RELOAD() (code = p->code, pc = vm->pc, base = vm->stack + vm->fp, sp = vm->stack + vm->sp)
#define ENTER(slot, fn) (base = (slot), sp = (slot) + (fn)->nlocals, pc = (fn)->code_offset)
/* A frame's header in the value stack, below its registers (regvm.h;
   docs/plans/native-frames.md, M4): written for a frame whose registers
   begin at top, its caller the frame that runs, returning to the RESULT
   at at_pc, the closure (unit for none), and the interpreter's return
   word; and the running frame's closure in its own */
#define FRAME_HEADER REG_HEADER
#define HEADER(top, at_pc, closure) \
    (vm->stack[(top) - 3] = reg_info(vm->func, (at_pc), REG_INFO_CALLER), vm->stack[(top) - 2] = (closure), \
     vm->stack[(top) - 1] = p->ret_word)
#define CLOSURE() (base[-2])
/* room on the stack for a frame of fn whose registers begin at top: its
   registers and its deepest stack above them; growing the stack moves it,
   and may pass a limit the program catches, raised here (LIMIT_AT_CALL).
   Not a do-while, for that NEXT. */
#define ROOM(top, fn) \
    if ((top) + (fn)->nlocals + (fn)->maxstack > vm->stack_cap) { \
        SYNC(); \
        vm_grow_stack(vm, (top) + (fn)->nlocals + (fn)->maxstack); \
        base = vm->stack + vm->fp; \
        sp = vm->stack + vm->sp; \
        LIMIT_AT_CALL(); \
    } else (void)0
/* a limit the program catches that a call's claim of its callee's room has
   just passed (vm_grow_stack), raised at the call, before the callee's
   frame: where compiled code's call polls, after its room check's claim
   (vm.h, INTERRUPT_PENDING). Not a do-while: NEXT is `continue` in the
   switch's loop. */
#define LIMIT_AT_CALL() \
    if (vm_limit_due(vm)) { SYNC(); vm_limit_raise(vm); RELOAD(); RAISED(); NEXT; } else (void)0
/* D15 C: the closure fv applied to n arguments the general way
   (reg_apply, isa_regs.c), for a closure of another arity or a partial
   application: fv and the arguments above the frame's registers, where
   the collector sees them, then a frame made and its function entered,
   or a value left for the RESULT after a call (REG_APPLY_VALUE). APPLY's
   arguments are at args, APPLY_LIST's the instruction's list. Not a
   do-while: NEXT is `continue` in the switch's loop. */
#define APPLY_FROM(fv, n, ARG, tail) \
    { \
        Value fv_ = (fv); \
        for (uint32_t i_ = 0; i_ < (uint32_t)(n); i_++) sp[1 + i_] = ARG(i_); \
        sp[0] = fv_; \
        sp += (uint32_t)(n) + 1; \
        SYNC(); \
        int r_ = reg_apply(vm, (uint32_t)(n), (tail), pc); \
        RELOAD(); \
        if (r_ != REG_APPLY_VALUE) HANDOVER(vm->func); \
        NEXT; \
    }
#define APPLY_ARG_AT_(i) (apply_args_[(i)])
#define APPLY(fv, n, args, tail) { const Value *apply_args_ = (args); APPLY_FROM((fv), (n), APPLY_ARG_AT_, (tail)) }
#define APPLY_LIST_ARG_(i) (R(LIST(i)))
#define APPLY_LIST(fv, n, tail) APPLY_FROM((fv), (n), APPLY_LIST_ARG_, (tail))
/* The words of suspensions, which say something where there are several workers
   (many_loop.c): an ENTER begun again; the function of the suspension c, and
   whether the word that was read is no function any more; the claim of c, the
   last thing that may have the ENTER begin again; and the VM exact around a
   BLACKHOLE or an UPDATE that may take a lock */
#ifndef CLAIM
#define ENTERS_AGAIN(r) ((void)0)
#define ENTERED(c, held) ((void)(held), val_imm(obj_field((c), 0)))
#define TAKEN(c, fidx, held) ((void)0)
#define CLAIM(c, held) ((void)0)
#define THUNKS_SYNC() ((void)0)
#define THUNKS_RELOAD() ((void)0)
#endif
#define FATAL(...) (SYNC(), vm_fatal(vm, __VA_ARGS__))
#define EXPECT(v, kind, what) expect_obj(vm, (v), (kind), (what), sp, pc, count)
/* The object v points to, which must be of that kind; the program stops
   with "expected <what>" where it is not, the VM told where it is. */
static inline Obj *expect_obj(VM *vm, Value v, int kind, const char *what, Value *sp, uint32_t pc, uint64_t count) {
    if (!val_is(v, T_PTR) || obj_kind(val_ptr(v)) != kind) {
        SYNC();
        vm_fatal(vm, "expected %s", what);
    }
    return val_ptr(v);
}

#endif

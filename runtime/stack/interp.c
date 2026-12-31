/* The interpreter loop: an instruction at a time, from vm->pc. What each
   instruction does is its body in src/isa/stack.sml, from which runeisa
   writes the cases of the loop (interp_cases.h, and the labels of
   interp_labels.h) and the functions some of them call (ops.h).

   The loop keeps the stack pointer, the frame, its base, the pc and the
   count of instructions in its own variables (performance.md, item 15), and
   gives them to the VM (SYNC) before whatever reads them there -- the
   collector, a raise, a primitive, a frame pushed, a fatal error -- and
   takes them back (RELOAD) after whatever may have changed them. A push
   does not check for room: the loader has worked out how deep each
   function's stack goes (Function.maxstack), and a call makes room for it.
   Where the compiler has computed goto (__GNUC__), each case goes straight
   to the next; elsewhere, and with -DRUNE_SWITCH, a switch does. A second
   copy of the loop prints every instruction (runevm-stack --trace), so that the
   first need not ask. */
#include "vm.h"
#include "opcodes.h"
#include "ops.h"

#if defined(__GNUC__) && !defined(RUNE_SWITCH)
#define THREADED 1
/* a computed goto is not ISO C, which -pedantic says of every one */
#pragma GCC diagnostic ignored "-Wpedantic"
#else
#define THREADED 0
#endif

/* The words the bodies are written in (src/isa/stack.sml). */
#define PUSH(v) (*sp++ = (v))
#define POP() (*--sp)
#define TOP(k) (sp[-1 - (k)])
#define LOCALV(l) (base[(l)])
#define FRAME fr
#define PC pc
#define JUMP_TO(o) (pc = (uint32_t)(o))
#define SYNC() (vm->sp = (size_t)(sp - vm->stack), vm->pc = pc, vm->instructions = count)
#define RELOAD() (code = p->code, pc = vm->pc, fr = &vm->frames[vm->fp], base = vm->stack + fr->base, \
                  sp = vm->stack + vm->sp)
#define ENTER(slot, fn) (fr = &vm->frames[vm->fp], base = (slot), sp = (slot) + (fn)->nlocals, \
                         pc = (fn)->code_offset)
#define RETURN_TO(back) (fr = &vm->frames[vm->fp], base = vm->stack + fr->base, pc = (back))
#define FATAL(...) (SYNC(), vm_fatal(vm, __VA_ARGS__))
/* the user's interrupt, where one waits and the mask lets it, raised at
   this instruction as RAISE raises (VM.interrupt; D11). Not a do-while:
   NEXT is `continue` in the switch's loop. */
/* a jump back's poll: the user's interrupt; and a call's, which raises a
   limit the program catches first (vm_limit_due; vm.h, INTERRUPT_PENDING) */
#define POLL_BACK() if (vm_interrupted(vm)) { SYNC(); vm_interrupt(vm); RELOAD(); NEXT; } else (void)0
#define POLL() if (vm_asked(vm)) { if (vm_limit_due(vm)) { SYNC(); vm_limit_raise(vm); RELOAD(); NEXT; } POLL_BACK(); } else (void)0
/* the room of a callee's frame, its locals from at on (more: the frames it
   adds, 0 for a tail call's), claimed before anything of the frame is made;
   and a limit the program catches that the claim has just passed raised at
   the call (vm.h, INTERRUPT_PENDING), as runtime/register's LIMIT_AT_CALL. Not a
   do-while, for that NEXT. */
#define ROOM(at, fn, more) \
    if ((at) + (fn)->nlocals + (fn)->maxstack > vm->stack_cap || vm->fp + (more) >= vm->frames_cap) { \
        SYNC(); \
        if (vm->fp + (more) >= vm->frames_cap) vm_grow_frames(vm); \
        vm_grow_stack(vm, (at) + (fn)->nlocals + (fn)->maxstack); \
        RELOAD(); \
        if (vm_limit_due(vm)) { SYNC(); vm_limit_raise(vm); RELOAD(); NEXT; } \
    } else (void)0
#define EXPECT(v, kind, what) expect_obj(vm, (v), (kind), (what), sp, pc, count)
/* D15 C: the general path (stack_apply, runtime/stack/isa_stack.c), the
   closure and n arguments on the stack's top: on in the function it
   enters, or after the call with the partial application it made. Not a
   do-while: NEXT is `continue` in the switch's loop. */
#define APPLY(n, tail) { SYNC(); stack_apply(vm, (uint32_t)(n), (tail), PC); RELOAD(); NEXT; }

/* The object v points to, which must be of that kind; the program stops
   with "expected <what>" where it is not, the VM told where it is. */
static inline Obj *expect_obj(VM *vm, Value v, int kind, const char *what, Value *sp, uint32_t pc, uint64_t count) {
    if (!val_is(v, T_PTR) || obj_kind(val_ptr(v)) != kind) {
        SYNC();
        vm_fatal(vm, "expected %s", what);
    }
    return val_ptr(v);
}

/* Room on the stack for every frame there is to go as deep as its function
   does: the loop's pushes do not check. A frame made by vm_start or read
   from an image (runtime/image.c, Runtime.restore's too) has not had it made yet. */
static void make_room(VM *vm) {
    size_t need = vm->sp + 1;
    for (size_t i = 0; i <= vm->fp; i++) {
        Frame *f = &vm->frames[i];
        Function *fn = &vm->prog.funcs[f->func];
        size_t n = f->base + fn->nlocals + fn->maxstack;
        if (n > need) need = n;
    }
    if (need > vm->stack_cap) vm_grow_stack(vm, need);
}

#define LOOP_NAME loop_fast
#define TRACED 0
#include "loop.h"
#undef LOOP_NAME
#undef TRACED

#define LOOP_NAME loop_traced
#define TRACED 1
#include "loop.h"
#undef LOOP_NAME
#undef TRACED

#ifndef RUNE_CALLBACK_ONLY
int vm_run(VM *vm) {
    vm_start(vm);
    return vm_loop(vm);
}

/* The JIT is runtime/register's (docs/plans/jit.md): this VM has none. */
int vm_jit_arg(const char *arg, JitOptions *jit, int *check) {
    (void)jit; (void)check;
    fprintf(stderr, "runevm: %s: this VM has no JIT (bin/runevm has)\n", arg);
    return 0;
}
int vm_jit_check(void) { return 2; }
int vm_jit_env(const char *mode, int *out) { (void)mode; (void)out; return 1; }

/* The loop alone: a VM resumed from an image (runtime/image.c) enters it here,
   its built-in exceptions and frames being those of the image. */
int vm_loop(VM *vm) {
    vm->callback_loop = vm_callback_loop;
    make_room(vm);
    return vm->shared->trace ? loop_traced(vm) : loop_fast(vm);
}

#endif /* ordinary stack driver */
/* This bounded entry is deliberately independent of vm_loop: the callback
   RET returns 3 before touching the parked caller's return word. */
int vm_callback_loop(VM *vm) {
    make_room(vm);
    return vm->shared->trace ? loop_traced(vm) : loop_fast(vm);
}

/* runtime/register's loop (docs/plans/jit.md, M2): the register bytecode an
   instruction at a time, from vm->pc. What each instruction does is its
   body in src/isa/regs.sml, from which runeisa writes the cases of the loop
   (reg_cases.h, and the labels of reg_labels.h). Everything else -- frames,
   handlers, primitives, the collector, images -- is the runtime
   runevm-stack has, from build/librune.a: a register is a slot of
   its frame on the VM's stack, so the runtime sees it as it sees a local.

   The loop keeps the frame's registers (base), the stack pointer, the pc
   and the count of instructions in its own variables, and gives them to
   the VM (SYNC) before whatever reads them there -- the collector, a raise,
   a primitive, a handler pushed, a fatal error -- and takes them back
   (RELOAD) after whatever may have changed them, or moved the stack. A push
   does not check for room: the checker has worked out how deep each
   function's stack goes above its registers (Function.maxstack,
   runtime/register/isa_regs.c), and a call makes room for it (ROOM). Where the
   compiler has computed goto (__GNUC__), each case goes straight to the
   next; elsewhere, and with -DRUNE_SWITCH, a switch does. A second copy of
   the loop prints every instruction (--trace), so that the first need not
   ask. */
#include "reg_words.h"
#ifdef RUNE_FIBER_TURNS
#include "fiber.h"
#endif

/* the frame on top handed to the driver, where function f has native code
   (runtime/register/jit.h): the VM made exact first */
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
/* the user's interrupt, where one waits and the mask lets it, raised at
   this instruction as RAISE raises (VM.interrupt; D11): at a jump back and
   at a call, before either does anything -- and, at a call alone, a limit
   the program catches (vm.h, INTERRUPT_LIMIT). The test is of the flag whole,
   as it was before the debugger, and what it found is the cold path's to
   tell (poll_slow): the interrupt raised, the mask's wait, or -- where the
   debugger makes the interrupt a pause, or has put debug mode on -- the
   instruction, len bytes back, left to the debug loop, uncounted. Not a
   do-while: NEXT is `continue` in the switch's loop. */
#define POLL_AT(len, call) \
    if (vm->interrupt) { \
        SYNC(); \
        switch (poll_slow(vm, (len), (call))) { \
        case 1: RELOAD(); RAISED(); NEXT; \
        case 2: return RUN_INTERP; \
        TURNED() \
        default: break; \
        } \
    } else (void)0
#ifdef RUNE_FIBER_TURNS   /* another fiber's turn (runtime/fiber.h, fiber_turn) */
#define TURNED() case PRIM_SWITCHED: RELOAD(); RESUME_NATIVE(vm->func, pc); NEXT;
#else
#define TURNED()
#endif
/* a call's poll, which raises a limit the program catches too (vm_limit_due),
   and a jump back's, which does not */
#define POLL(len) POLL_AT((len), 1)
#define POLL_BACK(len) POLL_AT((len), 0)
/* 0: on (the mask holds the interrupt, or nothing a jump back raises
   waits); 1: raised; 2: the VM at the instruction's start for the debug
   loop (runtime/debug.c). Out of the loops' way, so that their code is
   what it was. */
#if defined(__GNUC__)
__attribute__((noinline, cold))
#endif
static int poll_slow(VM *vm, uint32_t len, int call) {
#ifdef RUNE_FIBER_TURNS
    if (fiber_turn(vm, len)) return PRIM_SWITCHED;
#endif
    if (!(vm->interrupt & 2) && vm->fiber->interrupt_mask) return 0;
    if ((vm->interrupt & 2) || ((vm->interrupt & 1) && vm->shared->dbg && vm->shared->dbg->pauses && dbg_pause(vm))) {
        vm->pc -= len;
        vm->instructions--;
        return 2;
    }
    /* a limit the program catches, at a call alone (vm_limit_due), first */
    if (call && vm_limit_due(vm)) { vm_limit_raise(vm); return 1; }
    if (!(vm->interrupt & 1)) return 0;
    vm_interrupt(vm);
    return 1;
}
/* the debug loop's look at an instruction (loop_debug, below); nothing in
   the others */
#define DBG_CHECK() ((void)0)
/* a primitive put debug mode on (PRIMPUSH, PRIM_NEW_WORLD): the program to
   the driver, which runs the debug loop */
#define DEBUG_BEGUN() do { if (vm->shared->dbg && vm->shared->dbg->on) { SYNC(); return RUN_INTERP; } } while (0)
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
/* a return into native code, at the address the frame kept */
#define RETURN_NATIVE(at_) do { SYNC(); vm->jit_own.at = (at_); vm->jit_own.handed_native++; return RUN_NATIVE; } while (0)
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
   handler's native code where it has some, else the next instruction */
#define RAISED() \
    do { \
        if (jit && vm->handlers[vm->hp].native) RETURN_NATIVE(vm->handlers[vm->hp].native); \
        RESUME_NATIVE(vm->func, pc); \
        NEXT; \
    } while (0)

#define LOOP_NAME loop_fast
#define TRACED 0
#include "reg_loop.h"
#undef LOOP_NAME
#undef TRACED

#define LOOP_NAME loop_traced
#define TRACED 1
#include "reg_loop.h"
#undef LOOP_NAME
#undef TRACED

/* the debug loop (runtime/register/debug_loop.c) */
int loop_debug(VM *vm, JitProgram *jit);

/* Room on the stack for every frame there is to go as deep as its function
   does: the loop's pushes do not check. A frame made by vm_start or read
   from an image (runtime/image.c) has not had it made yet. */
static void make_room(VM *vm) {
    size_t need = vm->sp + 1;
    FrameRef *fr;
    size_t nf = vm_frames_from(vm, 0, &fr);
    for (size_t i = 0; i < nf; i++) {
        const Function *fn = &vm->prog.funcs[fr[i].func];
        size_t n = fr[i].base + fn->nlocals + fn->maxstack;
        if (n > need) need = n;
    }
    if (need > vm->stack_cap) vm_grow_stack(vm, need);
}

int vm_run(VM *vm) {
    vm_start(vm);
    return vm_loop(vm);
}

/* The driver (runtime/register/jit.h): runs the frame on top at its tier, in the
   interpreter or in its native code, until the program ends. No engine
   calls another, so the machine stack never grows with the program's. A
   VM resumed from an image (runtime/image.c) enters here too, its built-in
   exceptions and frames being those of the image. */
int vm_loop(VM *vm) {
    vm->callback_loop = vm_callback_loop;
    make_room(vm);
#ifndef RUNE_ROOTS_ALL   /* the switch: every register a root, as before heap-layout M6 */
    vm->shared->frame_live = reg_frame_live;
    vm->shared->frame_more = reg_frame_more;
#endif
#ifdef RUNE_BARRIER_CARDS
    heap_cards(vm);
#endif
    int r = RUN_INTERP;
    for (;;) {
        /* debug mode: the debug loop, which gives the program back when it
           ends (runtime/debug.c) */
        if (r == RUN_INTERP && vm->shared->dbg && vm->shared->dbg->on) {
            vm->shared->dbg->running = 1;
            r = loop_debug(vm, NULL);
            vm->shared->dbg->running = 0;
            if (r == RUN_HALT) return 0;
            continue;
        }
        /* the program may have become another (Runtime.restore) */
        JitProgram *jit = RUN_JIT && !vm->shared->trace ? jit_program(vm) : NULL;   /* --trace: every instruction, interpreted */
        /* a frame handed to the interpreter whose function has code, at a
           place a run begins, goes on in the code (M6): the top level's
           frame at its first instruction, a frame of an image at its
           resume point */
        if (r == RUN_INTERP && jit) {
            uint32_t f = vm->func;
            CodeObject *co = &jit->codes[f];
            /* a call from native code into an interpreted function lands here,
               at the function's first instruction: its counter (M6), which the
               interpreter's own calls keep in HANDOVER; compiled only here,
               never from native code, whose pages the compiler would make
               writable under it */
            if (!co->entry && JIT_TIERS(vm->shared->jit.mode) && vm->pc == vm->prog.funcs[f].code_offset
                && ++co->calls >= jit->calls_threshold) jit_tier_up(vm, jit, f);
            const void *at = co->entry ? jit_osr(co, vm->pc) : NULL;
            if (at) { vm->jit_own.at = at; vm->jit_own.osr_entries++; r = RUN_NATIVE; }
        }
        if (r == RUN_NATIVE) r = jit_run(vm, jit, vm->jit_own.at);
        else r = vm->shared->trace ? loop_traced(vm, jit) : loop_fast(vm, jit);
        if (r == RUN_HALT) return 0;
    }
}

/* --jit-NAME=N: a count of at least 1 */
static int count_arg(const char *arg, size_t prefix, uint32_t *out) {
    char *end;
    unsigned long v = strtoul(arg + prefix, &end, 10);
    if (*end || v == 0 || v > 0xffffffffu) { fprintf(stderr, "runevm: %s: a count of at least 1\n", arg); return 0; }
    *out = (uint32_t)v;
    return 1;
}
int vm_jit_arg(const char *arg, JitOptions *jit, int *check) {
    if (!RUN_JIT) {
        fprintf(stderr, "runevm: %s: this VM is built without the JIT (RUNE_JIT=0)\n", arg);
        return 0;
    }
    if (strcmp(arg, "--jit-stats") == 0) { jit->stats = 1; return 1; }
    if (strcmp(arg, "--jit-perf-map") == 0) { jit->perf_map = 1; return 1; }
    if (strncmp(arg, "--jit-dump=", 11) == 0 && arg[11]) { jit->dump = arg + 11; return 1; }
    if (strcmp(arg, "--jit-profile") == 0) { jit->profile = 1; return 1; }
    if (strncmp(arg, "--jit-only=", 11) == 0) {
        /* LO-HI, odd or even (runtime/register/jit.c) */
        unsigned long a, b;
        const char *spec = arg + 11;
        if (strcmp(spec, "odd") == 0 || strcmp(spec, "even") == 0 || (sscanf(spec, "%lu-%lu", &a, &b) == 2 && a <= b)) { jit->only = spec; return 1; }
        fprintf(stderr, "runevm: %s: LO-HI, odd or even\n", arg);
        return 0;
    }
    if (strncmp(arg, "--jit-calls=", 12) == 0) return count_arg(arg, 12, &jit->calls);
    if (strncmp(arg, "--jit-work=", 11) == 0) return count_arg(arg, 11, &jit->work);
    if (strncmp(arg, "--jit-stress=", 13) == 0) return count_arg(arg, 13, &jit->stress);
    if (strncmp(arg, "--deopt-stress=", 15) == 0) return count_arg(arg, 15, &jit->deopt_stress);
    if (strncmp(arg, "--jit-tier=", 11) == 0) {
        if (!count_arg(arg, 11, &jit->tier)) return 0;
        if (jit->tier <= 2) return 1;
        fprintf(stderr, "runevm: %s: the tiers are 1 and 2\n", arg);
        return 0;
    }
    if (strcmp(arg, "--jit-check") == 0) { *check = 1; return 1; }
    if (strcmp(arg, "--native") == 0) { jit->native = ""; return 1; }
    if (strncmp(arg, "--native=", 9) == 0 && arg[9]) { jit->native = arg + 9; return 1; }
    if (strcmp(arg, "--jit-region=once") == 0) { jit->region = JIT_REGION_ONCE; return 1; }
    if (strcmp(arg, "--jit-region=none") == 0) { jit->region = JIT_REGION_NONE; return 1; }
    if (strcmp(arg, "--jit-returns=jmp") == 0) { jit->returns = JIT_RET_JMP; return 1; }
    if (strcmp(arg, "--jit-returns=call") == 0) { jit->returns = JIT_RET_CALL; return 1; }
    if (strcmp(arg, "--jit=off") == 0) { jit->mode = JIT_OFF; return 1; }
    if (strcmp(arg, "--jit=baseline") == 0) { jit->mode = JIT_BASELINE; return 1; }
    if (strcmp(arg, "--jit=opt") == 0) { jit->mode = JIT_OPT; return 1; }
    if (strcmp(arg, "--jit=all") == 0) { jit->mode = JIT_ALL; return 1; }
    fprintf(stderr, "runevm: %s: the modes are off, baseline, opt and all\n", arg);
    return 0;
}

int vm_jit_check(void) { return jit_check(); }

int vm_jit_env(const char *mode, int *out) {
    JitOptions jit;
    int check = 0;
    char arg[64];
    memset(&jit, 0, sizeof jit);
    snprintf(arg, sizeof arg, "--jit=%s", mode);
    if (!vm_jit_arg(arg, &jit, &check)) { fprintf(stderr, "runevm: RUNEVM_JIT=%s: not a mode\n", mode); return 0; }
    *out = jit.mode;
    return 1;
}

/* Foreign callbacks run only the plain interpreter. Passing no JitProgram
   forbids tier-up, OSR, invalidation and executable-page changes while a
   native foreign-call frame is parked below the callback delimiter. */
int vm_callback_loop(VM *vm) {
    make_room(vm);
    return vm->shared->trace ? loop_traced(vm, NULL) : loop_fast(vm, NULL);
}

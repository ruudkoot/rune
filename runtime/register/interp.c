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
   ask, and a third asks at each poll whether the fiber's slice is over
   (--slice; slice_loop.c). */
/* The loops here run the programs of one worker, whose accesses of what
   workers share are plain (value.h). They are most of what an interpreted
   program costs: with the others' accesses the strict programs of the gate
   ran up to 1.5% more instructions, by what GCC then kept in registers. */
#define RUNE_ONE_WORKER
#include "loop_words.h"

/* 0: on (the mask holds the interrupt, or nothing a jump back raises
   waits); 1: raised; 2: the VM at the instruction's start for the debug
   loop (runtime/debug.c); 3: another fiber runs, for the monitor asked for
   a turn or this one has to wait, and the VM is where that one goes on. Out of the loops' way, so that their code is
   what it was. */
#if defined(__GNUC__)
__attribute__((noinline, cold))
#endif
int reg_poll_slow(VM *vm, uint32_t len, int call) {
    if (vm_debug_leaves(vm)) {
        vm->pc -= len;
        vm->instructions--;
        return 2;
    }
    fiber_interrupt_found(vm);
    if ((vm_asked(vm) & INTERRUPT_TURN) || (fiber_pending(vm->fiber) & PENDING_BEHIND)) {
        int r = fiber_asked(vm, len);
        if (r) return r == 2 ? 1 : 3;
    }
    /* a limit the program catches, at a call alone (vm_limit_due), first */
    if (call && vm_limit_due(vm)) { vm_limit_raise(vm); return 1; }
    if (!vm_interrupted(vm)) return 0;
    vm_interrupt(vm);
    return 1;
}

/* Another fiber runs in the place of the one that did: whether it goes on in
   compiled code, at vm->jit_own.at, for the driver -- where it left it
   (Fiber.at), which of native code nothing else tells, or where a run begins
   in its function's code -- or here. Out of the loops' way as well. */
#if defined(__GNUC__)
__attribute__((noinline, cold))
#endif
int reg_goes_on(VM *vm, JitProgram *jit) {
    const CodeObject *co = &jit->codes[vm->func];
    const void *at = vm->fiber->at;
    if (at) vm->jit_own.handed_native++;
    else if (co->entry && (at = jit_osr(co, vm->pc))) vm->jit_own.osr_entries++;
    else return 0;
    vm->jit_own.at = at;
    return 1;
}

#define LOOP_NAME loop_fast
#define TRACED 0
#define SLICED 0
#include "reg_loop.h"
#undef LOOP_NAME
#undef TRACED
#undef SLICED

#define LOOP_NAME loop_traced
#define TRACED 1
#define SLICED 1
#include "reg_loop.h"
#undef LOOP_NAME
#undef TRACED
#undef SLICED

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
    if (!vm->callback_loop) vm->callback_loop = vm_callback_loop;
    make_room(vm);
#ifndef RUNE_ROOTS_ALL   /* the switch: every register a root, as before heap-layout M6 */
    if (!vm->shared->frame_live) {   /* (once: another worker's collection may be about to ask) */
        vm->shared->frame_live = reg_frame_live;
        vm->shared->frame_more = reg_frame_more;
    }
#endif
    if (vm->shared->world) return loop_many(vm);
#ifdef RUNE_BARRIER_CARDS
    heap_cards(vm);
#endif
    int r = RUN_INTERP;
    for (;;) {
        /* debug mode: the debug loop, which gives the program back when it
           ends (runtime/debug.c) */
        if (r != RUN_NATIVE && vm->shared->dbg && vm->shared->dbg->on) {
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
        else r = vm->shared->trace ? loop_traced(vm, jit) : vm->shared->slice ? loop_sliced(vm, jit) : loop_fast(vm, jit);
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
    if (vm->shared->world) return loop_many(vm);
    return vm->shared->trace ? loop_traced(vm, NULL) : loop_fast(vm, NULL);
}

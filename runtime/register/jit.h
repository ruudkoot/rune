/* The JIT's view of a program in runtime/register (docs/plans/jit.md, M3): a code
   object per function -- its entry, its tier, its counters -- the modes of
   --jit, and the protocol between the driver (vm_loop, runtime/register/interp.c) and
   the engines that run a frame: the interpreter, and the code the JIT makes.

   The driver runs whatever frame is on top at that frame's tier, and no
   engine calls another: the interpreter hands the VM back to the driver
   when the function it is about to run has a native entry, and native
   code hands it back when it must run an interpreted frame or returns
   into one. So the machine stack is one C frame deep whatever the program
   does (plus the call into C in progress), which is what lets frames be
   switched (green threads), copied (continuations) and rebuilt
   (deoptimisation) later. Foreign callbacks alone may enter a bounded
   plain-interpreter delimiter while native code is parked; they never
   enter this driver or mutate its JitProgram (docs/ffi/callbacks.md). */
#ifndef RUNE_JIT_H
#define RUNE_JIT_H

#ifndef RUNE_JIT   /* 0 builds the VM without it */
#define RUNE_JIT 1
#endif

#include "vm.h"

/* --jit=MODE (vm->shared->jit.mode): which tiers run. No option gives
   JIT_DEFAULT, which jit_program makes the mode of the sweep's choosing
   (M6) the first time it is asked. */
enum JitMode {
    JIT_DEFAULT = 0,    /* no --jit= given: JIT_DEFAULT_MODE (runtime/register/jit.c) */
    JIT_OFF,            /* the interpreter alone */
    JIT_BASELINE,       /* tiers 0 and 1, by the counters (M6) */
    JIT_OPT,            /* tiers 0, 1 and 2 (M9) */
    JIT_ALL             /* every function compiled at load, as BEAM does */
};
/* the modes in which the loop tiers a function up by its counters (M6):
   to tier 1 under baseline, to tier 2 under opt (M9) */
#define JIT_TIERS(mode) ((mode) == JIT_BASELINE || (mode) == JIT_OPT)

/* What an engine says when it hands the VM back to the driver, with the
   VM exact (sp, pc, fp, the count) */
enum RunResult {
    RUN_HALT = 0,       /* the program ended: what vm_loop returns */
    RUN_INTERP,         /* the frame on top is the interpreter's, from vm->pc */
    RUN_NATIVE,         /* the frame on top has native code: enter it (at its
                           entry for a fresh frame, at the landing its
                           callee's return word names where the callee
                           returns into it, the value in VM.ret_value) */
    RUN_STAY            /* as RUN_INTERP, though its code may be entered there:
                           which left this instruction to the interpreter,
                           and would again */
};

/* How compiled code returns (--jit-returns, native-frames.md, M7): by a
   jump through the frame's return word, which the caller writes
   (JIT_RET_JMP, as M4 built it), or by `call` and `ret`, the callee's
   entry storing the return address as the word and its return pushing it
   again, so that the processor predicts the return (JIT_RET_CALL). */
enum { JIT_RET_DEFAULT = 0, JIT_RET_JMP, JIT_RET_CALL };
#define JIT_RETURNS_DEFAULT JIT_RET_JMP
#define JIT_CALLS_RET(vm) (((vm)->shared->jit.returns ? (vm)->shared->jit.returns : JIT_RETURNS_DEFAULT) == JIT_RET_CALL)
/* A frame's return word (vm.h, isa_frame_header; native-frames.md, M4):
   where compiled code's RET goes, an odd number, which the collector takes
   for an immediate -- the interpreter's return stub (VMShared.ret_word) or a
   landing in compiled code, at its address plus JIT_RET_BIAS (asm.h,
   as_ret_addr): 0 where the landing is at an odd address (x86-64), 1
   where instructions are words (aarch64). */
#if defined(__aarch64__)
#define JIT_RET_BIAS 1
#else
#define JIT_RET_BIAS 0
#endif

/* One per function: the tier its code is at and the code's entry, which
   is NULL while the function is interpreted; the counters tier 0 keeps for
   the tiering policy (M6: calls of the function, and its work -- the
   iterations of its loops and its calls, a second time -- against the thresholds
   of JitProgram); and the code's table of pc to
   address, one entry for each place a run of instructions begins (a jump's
   target, a loop's head, a handler, the instruction after a call, the
   RESULT after a PRIMPUSH), where the interpreter may enter the code with
   the frame as it is (M6: jit_osr). An entry is published last, with one
   store, so that a compiling thread could publish it too (D13): of several
   workers one compiles while the others run, and read it (jit_code). */
typedef struct CodeObject {
    const void *entry;
    int dying;              /* its code is being invalidated: the walk of the stacks takes every address of it out (jit_invalidate) */
    /* where the code begins: the entry of a call under --jit-returns=call,
       which stores the return address as the frame's return word and goes
       on at entry (native-frames.md, M7); entry itself else. The offsets
       of the tables below are from here. */
    const uint8_t *code;
    uint32_t tier;
    uint32_t size;          /* bytes of code */
    uint32_t calls;
    uint32_t work;
    uint32_t nosr;          /* the table: pcs in order, and each one's offset from the entry */
    uint32_t *osr_pcs;
    uint32_t *osr_offs;
    /* the functions whose code jumps straight into this one's (M7): they
       go with it when it is invalidated */
    uint32_t ncallers, callers_cap;
    uint32_t *callers;
    /* the profile of the code, under --jit-profile (M8): a site per call
       through a closure, per branch and per jump back, in the order the
       code was emitted; NULL otherwise */
    uint32_t nsites;
    struct Site *sites;
    /* its arguments in registers (native-frames.md, M6): where tier 2's
       code may be entered with the parameters already in their homes --
       the first instruction's label, past the entry's landing, which
       loads them from the slots -- as its offset from the entry, or -1
       where there is none; and per parameter (the arity's) the home a
       known call puts it in, or REG_ARG_SLOT (into its slot) or
       REG_ARG_DEAD (nowhere: the callee never reads it) */
    int32_t reg_entry;
    int32_t reg_call;   /* under --jit-returns=call, the same entry for a call: the return address stored first (M7) */
    uint32_t nparams;
    int8_t *param_home;
    void *fills;        /* nothing: it makes the struct 128 bytes. The loops find a function's in the table of them (JitProgram.codes) by a shift then; with
                           120 bytes they multiply, and what GCC makes of the whole loop (loop_fast) runs up to 1.4% more instructions of an interpreted program */
} CodeObject;
#if UINTPTR_MAX > UINT32_MAX
_Static_assert(sizeof(CodeObject) == 128, "a function's CodeObject is found by a shift");
#endif
enum { REG_ARG_SLOT = -1, REG_ARG_DEAD = -2 };

/* Where compiled code's calls go (performance M6): per function, the
   entry of its code, or the region's stub that hands the frame, pushed
   and its registers made, to the interpreter (JitProgram.call_interp);
   and the room its frame wants, its registers and its deepest stack above
   them. A call through a closure finds both by the word of the closure's
   function (2f + 1: the entry at 8 times it less 8, the room at 8 times
   it), a known call to a function that had no code when the call was
   compiled its entry, and it keeps doing so once the function has some:
   code in the region is never written again (the concurrent runtime's
   M6). Compiling a function puts its entry here, invalidating it the
   stub. VMShared.jit_calls is the table, which a unit
   loaded grows (jit_grow). */
typedef struct CallInfo {
    const void *entry;
    uint64_t need;
} CallInfo;

/* A site of a profile: what a call through a closure called (the first
   two functions, and how often each, and how often anything else), which
   way a branch went, how often a loop went round. */
enum SiteKind { SITE_CALL, SITE_BRANCH, SITE_LOOP };
typedef struct Site {
    uint32_t kind, pc;
    uint32_t f0, f1;        /* SITE_CALL: the callees seen first and second (UINT32_MAX: none yet) */
    uint64_t n0, n1, other; /* SITE_CALL: their counts, and the others'; SITE_BRANCH: taken, not; SITE_LOOP: n0 */
} Site;
/* a call through a closure at site s called function f (a lean helper of
   the code under --jit-profile: touches nothing of the VM) */
void jit_h_called(VM *vm, Site *s, uint32_t f);

/* The code objects of the program a VM runs, made when the driver first
   sees it, and again when the program changes (Runtime.restore). */
/* a fatal error of compiled code (compile.c, jit_fatal): what its message
   says, the pc it is told at, and whether the message's first number is
   the value the code has in rcx */
typedef struct JitFatalSite {
    uint32_t pc;
    uint32_t func;      /* the function whose code it is in (VM.func: native-frames.md, M4) */
    int32_t what, a, b;
    int value;
} JitFatalSite;

/* How the region is mapped: twice, code written at one address and run at
   the other, and no page's protection ever changed (sys_code_twice; the
   concurrent runtime's M6, D56). Where the system refuses that -- a sandbox,
   a machine without it, a Windows executable's own region -- once, the
   pages a function's code lands on made writable for it and executable
   again: code no other thread may be running meanwhile, so that of several
   workers the one that compiles stops the others. And where it refuses
   that too, not at all: every function is interpreted. --jit-region gives
   less than there is, for the tests. */
typedef enum JitRegion { JIT_REGION_TWICE, JIT_REGION_ONCE, JIT_REGION_NONE } JitRegion;

typedef struct JitProgram {
    uint64_t epoch;         /* the program these belong to: its VMShared.prog_epoch, the same while units are loaded
                               into it, and when its bytecode moves (world_start, program_code_stays) */
    uint32_t nfuncs;
    CodeObject *codes;
    /* the code region (M4), where its code runs, and where it is written
       (JitRegion; the same address where it is mapped once): code is added
       from the start up to code_used and from the end down to code_top, by
       jit_code_write alone, which writes nothing below the one nor from
       the other on; its stubs enter native code and leave it */
    JitRegion region;
    uint8_t *code_mem, *code_write;
    size_t code_cap, code_used;
    int code_forked;            /* this process is a fork's child, its region the parent's too: a copy is made before the next write */
    uint64_t protections;       /* --jit-stats: the changes of a page's protection since the region was made */
    /* the general path's cases shared by the calls through a closure of n
       arguments, [0][n] and of tail calls [1][n], placed from the region's
       top down to code_top as a call first wants them, NULL before (item
       24; jit/emit.c, apply_shared); a program made again forgets them */
    size_t code_top;
    const void *apply_shared[2][VM_APPLY_ARGS + 1];
    const void *enter_at, *leave_at;
    const void *fatal_at;       /* the stub of the fatal errors, beside them */
    JitFatalSite *fatals;           /* the fatal errors of the code, by the number it gives the stub */
    uint32_t nfatals, fatals_cap;
    uint64_t *tramp_from;       /* the trampolines of the calls into C, beside the stubs: helper to trampoline (masm.h) */
    const void **tramp_to;
    uint32_t tramp_mask;
    /* the policy (M6): --jit=baseline compiles a function at its
       calls_threshold-th call, or when its work -- the iterations of its
       loops, so that a function called once that runs long in one is
       compiled too, and entered at its head, and its calls a second time --
       reaches work_threshold; --jit-stress=N invalidates the callee's code
       at every Nth call into compiled code */
    uint32_t calls_threshold, work_threshold;
    uint32_t stress;
    int full;                   /* the region is full: nothing more is compiled */
    /* --jit-stats: what is the program's (a worker's own counts: vm.h, JitOwn) */
    int stats;                  /* asked for: the code counts what it does (JitCount) */
    uint64_t compiled;          /* functions given an entry */
    uint64_t compiled_opt;      /* of them, at tier 2 (M9) */
    uint64_t invalidated;       /* code objects invalidated */
    uint64_t invalidations;     /* the times any were, each one walk of every stack; and what those walked */
    uint64_t walked_stacks, walked_frames, walked_handlers;
    uint64_t dead_bytes;        /* their code, left in the region */
    double compile_seconds;     /* CPU time compiling (clock) */
    /* tier 2's homes, general ([0]) and of reals ([1]): the registers a
       home could hold and those given one; their weights by the number of
       the home each has, or would have were there that many ([k]: the
       k+1st; the last for all beyond), so that the sum to k says what k
       homes hold (compile.c, choose_homes); and the functions too large to
       have any */
    uint64_t homes_wanted[2], homes_given[2], homes_weight[2][32];
    uint64_t homes_too_large;
    int profile;                /* --jit-profile (M8): the sites counted, and the functions' names kept
                                   (the program is gone when the statistics print at exit) */
    char **names;
    /* the Program's, by which the code there is was compiled (emit.c,
       emit_RAISE, emit_FORCE): a unit that changes one takes it back
       (jit_grow) */
    int suspends, reruns;
    int shares;                 /* several workers run the code there is, or are to (among, runtime/world.h) */
    /* per function, the lowest register a call must fill with unit, the
       ones below it being written before anything can collect or read
       them (M7, jit_fill_from); UINT32_MAX while not yet worked out */
    uint32_t *fill_from;
    int all_meta;               /* every function has its arity in the section: a callee's code fills its own registers (M10) */
    struct JitDump *dump;       /* --jit-dump=DIR: where the code goes (jit/dump.c); NULL until the first function */
    CallInfo *calls;            /* per function, where calls go in (M6); VMShared.jit_calls */
    const void *call_interp;    /* the stub a call goes to where the callee has no code (M6), in the region */
    const void *ret_tramp;      /* the return trampoline (VMShared.ret_tramp, M6), in the region: a new world's VM is given it again (jit_make) */
    const void *barrier;        /* the stack's return barrier (VMShared.barrier_stub; native-frames.md, M5), in the region: and the barrier too */
    const void *select;         /* the select stub (masm.h, ms_emit_select; D17's C), in the region */
    uint32_t deopt_stress;      /* --deopt-stress=N (M11): the code counts instruction boundaries (JitOwn.deopt_count) and leaves at every Nth */
    /* the code in the region by address (native-frames.md, M4): a range
       per function's code as it was compiled, in the order of the region
       and so of address, its function UINT32_MAX once no frame returns into
       it (range_dies); and the landings of its calls, where a callee returns
       to, each the offset of its landing from lo and the pc of the call's
       RESULT, the offsets rising -- what a frame's return word says of its
       caller, the frame's function and pc (jit_landing_info) */
    struct CodeRange { uintptr_t lo, hi; uint32_t func, nlands; uint32_t *land_offs, *land_pcs; } *ranges;
    uint32_t nranges, ranges_cap;
    /* Of several workers one compiles at a time, whoever has this, and who
       finds it taken goes on interpreting (jit_tier_up). A compile comes to
       no place where the world may be stopped: within a stop nobody has it,
       and what only a stop changes -- the tables that a unit or an image makes
       again, what an invalidation takes away -- stays as it is for as long as
       a compile takes. The arrays that a compile makes larger are read
       without it: the old ones, for who may read them still, till the end */
    int compiling;
    void **kept;
    uint32_t nkept, kept_cap;
    uint32_t *dying, ndying, dying_cap;   /* the functions an invalidation takes with it (jit_invalidate) */
    int native_loaded;          /* the native code made ahead of time was asked for (jit/aot.c), once */
    int apply_fast;             /* the general path's common cases compiled (jit/emit.c; RUNE_JIT_APPLY_FAST=0: not) */
    int code_ours;              /* code_mem is the system's, not an executable's own bss */
    FILE *perf_map;             /* --jit-perf-map's file; NULL until the first function */
} JitProgram;
/* the lowest register of function f a call must fill with unit */
uint32_t jit_fill_from(VM *vm, JitProgram *jit, uint32_t f);

/* What the code counts of what it does under --jit-stats, each worker its
   own (JitOwn.counts); from JIT_PRIMS on, the calls of each primitive's C
   from code (M7) */
enum JitCount {
    JIT_DIV_CONST, JIT_DIV_VAR,         /* divisions (div, mod, quot, rem) by a constant tier 2 knows, and the rest (functors-units M1) */
    JIT_EQ_CALLS, JIT_EQ_WALKED,        /* poly_eq's calls from code, and those walked by values_equal in C (performance M5) */
    JIT_PUSHES, JIT_PUSHES_C,           /* handlers pushed by code, and of them by the helper (M5) */
    JIT_RAISES, JIT_RAISES_C,           /* RAISEs of code, and of them through the helper (M5) */
    JIT_THUNKS, JIT_THUNKS_C,           /* BLACKHOLEs and UPDATEs of code, and of them in C */
    JIT_PRIMS
};
/* A worker's own part of the JIT made, its cache of return words reserved,
   and given back */
void jit_worker(VM *vm);
void jit_worker_release(VM *vm);

/* What one worker writes and others read without a lock */
#if defined(__GNUC__)
#define JIT_SEES(x) __atomic_load_n(&(x), __ATOMIC_ACQUIRE)
#define JIT_SHOWS(x, v) __atomic_store_n(&(x), (v), __ATOMIC_RELEASE)
#else
#define JIT_SEES(x) (x)
#define JIT_SHOWS(x, v) ((x) = (v))
#endif
/* the entry of a function's code, NULL for none: with it, what it was made with is there */
static inline const void *jit_code(const CodeObject *co) { return JIT_SEES(co->entry); }
/* The JIT for a program that is about to have several workers, or has another
   one, or whose tables changed while the world is stopped: what one of them
   would make as it first asks, made here (vm_isa_workers) */
void jit_workers(VM *vm);
/* old, of `had` bytes, as an array of `size`: with several workers another,
   the old one kept for who reads it (JitProgram.kept). NULL: no memory */
void *jit_grown(JitProgram *jit, void *old, size_t had, size_t size);
/* The state of the VM's JIT (VMShared.jit_program), made of its program where it
   is not yet, or NULL where the VM is built without one (RUNE_JIT=0). */
JitProgram *jit_program(VM *vm);
/* Everything of it given back: its VM is gone, and no thread runs its code
   or has a frame of it. */
void jit_release(JitProgram *jit);
/* The entry of function f, or NULL while it is interpreted. */
static inline const void *jit_entry(JitProgram *jit, uint32_t f) {
    return jit ? jit->codes[f].entry : NULL;
}
/* Run the frame on top in its native code: what it says on handing back. */
int jit_run(VM *vm, JitProgram *jit, const void *at);
/* --jit-stats at the end of the run (vm_isa_report) */
void jit_print_stats(VM *vm);
/* --jit-check: executable memory, and code in it, work on this machine */
int jit_check(void);
/* tier 1: function f compiled, or not (runtime/register/jit/compile.c) */
int jit_compile(VM *vm, JitProgram *jit, uint32_t f);
int jit_compile_tier(VM *vm, JitProgram *jit, uint32_t f, int tier);   /* at tier 1 or 2 (M9) */
/* The policy's compile: f compiled and timed, unless the region is full, or
   another worker compiles. The VM exact: where the system maps the code's
   region once (JitRegion) the world is stopped for it. */
void jit_tier_up(VM *vm, JitProgram *jit, uint32_t f);
/* Where the code of co goes on at pc, or NULL where no run begins there. */
const void *jit_osr(const CodeObject *co, uint32_t pc);
/* Function f interpreted again, and with it every function whose code jumps
   straight into code that dies: their entries reset, and every frame and
   handler of every stack that would return into their code made to return
   to the interpreter instead, in one walk of the stacks however many die.
   Never called while native code runs: the driver's protocol has none on
   the machine stack when the interpreter does. Of several workers it is
   with the world stopped, and another may stand in the middle of code that
   dies, in what that called in C: it goes on there, for that code stays
   where it is and is as right as it was, until it returns, or calls. */
void jit_invalidate(VM *vm, JitProgram *jit, uint32_t f);
/* the same for --jit-stress, the VM exact: with the world stopped, where another may have been first */
void jit_stress(VM *vm, JitProgram *jit, uint32_t f);
/* A primitive called by a worker among several (runtime/register/many_loop.c):
   with the scheduler's lock, or the world stopped, as it needs; and whether it
   needs neither, so that compiled code calls its C itself */
int reg_prim_many(VM *vm, int p);
int reg_prim_alone(int p);
/* caller's code jumps straight into callee's: said, for invalidation; 0
   where there is no memory to say it, and caller's code is not to be used */
int jit_depend(JitProgram *jit, uint32_t callee, uint32_t caller);
/* what the return word w of a frame says of its caller where w is a
   landing in compiled code: the caller's function and the pc of the
   RESULT of the call (the walk of the frames, runtime/register/isa_regs.c);
   0 where it is none */
int jit_landing_info(VM *vm, Value w, uint32_t *func, uint32_t *pc);
/* The return words a worker asked it of last (JitOwn.seen; NULL while the
   JIT has no program), by jit_seen_slot, one slot a word: looked at in line by
   the walk first. Code that dies (jit_invalidate), and a program made
   again (jit_make), forget every worker's: the slots written since the last
   time (JitOwn.seen_used) are emptied, not the whole cache; and a lookup
   tests the word alone, as it did (an epoch's test cost a deep stack's
   walk 0.5%: rec, 100,000 frames).
   JIT_SEEN_BITS is 12, 4096 slots of 24 bytes, one cache a worker. The
   slots needed are those of the words that a stack of the program's returns
   to over and over, few, and enough more that two of them seldom share one:
   that is chance, the code's layout and the region's address in each run,
   and a walk of the frames then reads the code's ranges for most frames.
   With 256 slots nofib's gg took 8% more on one build of the VM than on
   another (haskell98 M25, D17), when a collection read a stack whole;
   since one reads what ran since the last, 0.007%, and a cycle of 32
   functions 200,000 deep 2.0%. 65536 slots, what there was then, one cache a
   process, look up the least (the compiler compiling itself 1,488 words,
   and 1,825 with 4096, of 71 billion instructions the same to 0.0004%), but
   each word lands on a page of its own: 1.5 MiB of them for the compiler,
   which every worker would touch. 4096 slots are 24 pages in all
   (concurrent-runtime M6: 2^4 to 2^16 tried).
   The slots and the list of those written (16 KiB) are pages of their
   own (sys_mem_reserve), which the system gives zeroed as they are first
   written: a program that walks few frames touches few of them, and
   malloc's arena is as it was. */
#define JIT_SEEN_BITS 12
#define JIT_SEEN (1u << JIT_SEEN_BITS)
#define JIT_SEEN_ALIGN 65536   /* for sys_mem_reserve: a page and Windows' granularity */
struct LandingSeen { Value word; uint32_t func, pc; size_t below; };   /* below: how far below the frame its caller's base is, the caller's registers and the header; word 0: empty */
#define JIT_SEEN_BYTES (((size_t)JIT_SEEN * (sizeof(struct LandingSeen) + sizeof(uint32_t)) + JIT_SEEN_ALIGN - 1) & ~(size_t)(JIT_SEEN_ALIGN - 1))   /* with the list of the slots written */
static inline uint32_t jit_seen_slot(Value w) { return (uint32_t)((w >> 1) * 0x9E3779B97F4A7C15u >> (64 - JIT_SEEN_BITS)); }
/* function f's code is placed at at, size bytes: its range, for
   jit_landing_info, which has its landings from here on */
void jit_code_placed(VM *vm, JitProgram *jit, uint32_t f, const void *at, size_t size, uint32_t nlands, uint32_t *land_offs, uint32_t *land_pcs);
/* The region's memory, cap bytes, at own where that is not NULL (an
   executable's bss, in reach of its text), mapped as JitRegion says: 1,
   with code_mem and code_write, or 0 where the system gives none; and
   given back. */
int jit_region_map(VM *vm, JitProgram *jit, size_t cap, uint8_t *own);
void jit_region_free(JitProgram *jit);
/* n bytes of code written into the region at offset off, where there is
   none yet, and made ready to run at code_mem + off: the only place that
   writes the region. 0 where it cannot be: nothing more is compiled then. */
int jit_code_write(VM *vm, JitProgram *jit, size_t off, const uint8_t *code, size_t n);
/* --jit-perf-map: function f's code named in /tmp/perf-PID.map */
void jit_perf_map(VM *vm, JitProgram *jit, uint32_t f);
/* runtime/register/isa_regs.c: fn on every stack there is, the workers' and
   the waiting fibers', each in turn the stack of the VM it is given; no
   other worker runs meanwhile. An address of the region that a stack holds
   -- a frame's return word, the barrier's, a handler's -- is written by
   such a walk alone where it is not the running frames'. */
void reg_stacks_each(VM *vm, void (*fn)(VM *vm, void *ctx), void *ctx);
/* of the VM's own stack: the frames whose return word is a landing in the
   code of a function whose code object is dying (codes NULL: in any) made
   to return to the interpreter, each told its caller's function and pc in
   its info word, and how many frames there are; and every frame that
   returns to the interpreter given VMShared.ret_word, which the region's
   return stub became */
size_t reg_frames_to_interpreter(VM *vm, const CodeObject *codes);
void reg_frames_ret_word(VM *vm);
/* the stub the region has for a return to the interpreter, and the one of
   the return barrier, made every stack's (jit_region_init, jit_make) */
void jit_stubs_everywhere(VM *vm, JitProgram *jit);

#endif

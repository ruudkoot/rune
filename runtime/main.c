/* runevm: portable interpreter for Rune bytecode. Built with RUNE_EMBEDDED,
   the main of a native executable instead (rune --native -o PROG;
   runtime/register/README.md, Native executables): its program is the one
   linked into it (LinkedProgram, vm.h), every argument is the program's,
    and the runtime's options come from RUNEVM_OPTIONS. */
#include "version.h"
#include "vm.h"
#include "intinf.h"
#include "sys/sys.h"
#include "fiber.h"
#include "events.h"
#include "world.h"
#include "io_ops.h"
#include "topology.h"
#if defined(RUNE_CENSUS) || defined(RUNE_PCCOV)
#include "register/jit.h"
#endif
/* runevm --copies (copies.h) is a test's: not in a native executable, which
   is one program's, nor in the census's VMs, which write files that are the
   process's */
#if !defined(RUNE_EMBEDDED) && !defined(RUNE_CENSUS) && !defined(RUNE_PCCOV)
#define RUNE_COPIES 1
#include "copies.h"
#endif

#include <errno.h>
#ifdef RUNE_EMBEDDED
#include <fenv.h>
#endif

#ifdef RUNE_PCCOV
/* the coverage guard's VM (runtime/census/census.h): the map of the
   instructions that run, and the program's positions to write with it */
static void pccov_begin(const Program *p) {
    size_t cap = 1, n = 0;
    for (uint32_t i = 0; i < p->nlines; i++) cap += strlen(p->files[p->lines[i].file]) + 40;
    char *text = malloc(cap);
    if (!text) return;
    for (uint32_t i = 0; i < p->nlines; i++) {
        const LineEntry *e = &p->lines[i];
        n += (size_t)snprintf(text + n, cap - n, "%u\t%s\t%u\t%u\n", (unsigned)e->pc, p->files[e->file],
                              (unsigned)e->line, (unsigned)e->col);
    }
    pccov_start(p->code_len, text, n);
}
#endif

static void usage(void) {
    fprintf(stderr,
        "usage: runevm [options] file.rbc [args ...]\n"
        "  --heap-size N   initial semispace size in bytes (default 4194304)\n"
        "  --heap-limit N  maximum semispace size in bytes, at least 4096 (unlimited by default)\n"
        "  --equality-work N  maximum steps per structural comparison (no limit by default)\n"
        "  --stack-size N  the most bytes the stack may grow to (default 1073741824): a\n"
        "                  recursion without end stops here, not at the machine's memory\n"
        "  --disasm        print the bytecode and exit\n"
        "  --trace         trace every instruction to stderr\n"
        "  --stats         print heap statistics to stderr at exit\n"
        "  --count         print instructions executed and bytes and objects allocated\n"
        "                  to stderr at exit; the same for every run of a program\n"
        "  --gc-stress N   collect before every Nth allocation (testing the collector\n"
        "                  and the primitives' handling of heap pointers)\n"
        "  --heap-fill P   grow the heap until at most P percent of it is in use after\n"
        "                  a collection, 1 to 100 (default 50)\n"
        "  --heap-stack M  what of the stack the heap's size counts as live beside the heap:\n"
        "                  off (the default), roots (the slots a full collection took as roots)\n"
        "                  or all (every slot); a deep stack, fewer full collections, a larger heap\n"
        "  --gc-log FILE   write a line about every collection into FILE (docs/runtime.md)\n"
        "  --events FILE   write what the workers do, and when, into FILE at the end (docs/runtime.md, The events)\n"
        "  --gc-verify     check the heap before and after every collection (testing the collector)\n"
        "  --gc-compact    compact the old space at every full collection (testing the collector)\n"
        "  --gc-stress-full  make --gc-stress's collection a full one (testing the collector)\n"
        "  --caf-tables M  a program's globals at a full collection: auto (the default), kept only\n"
        "                  where live code reaches them in a program with suspensions, roots in any\n"
        "                  other; off, roots; on, kept by the tables in any program (testing them)\n"
        "  --gc-stress-cycles  make --gc-stress's collection a minor one, which begins the low-pause\n"
        "                  collector's cycle or marks a little of it (testing the collector)\n"
        "  --nursery N     a nursery of N bytes, at least 4096, before the old space (default 4194304,\n"
        "                  1048576 under --gc low-pause; 0: none, every object made in the old space as\n"
        "                  the copier had it); after a\n"
        "                  full collection the nursery is half the room the heap has, from N to\n"
        "  --nursery-max N the most (default 8388608; 0: the nursery stays N)\n"
        "  --nursery-piece N  the nursery drawn in pieces of N bytes, at least 4096 (testing the\n"
        "                  collector; not the low-pause one's)\n"
        "  --huge-pages    ask the system for huge pages for the heap's memory (Linux)\n"
        "  --gc G          the collector: throughput (the default: the least memory and time, its\n"
        "                  full collections stopping the program) or low-pause (docs/runtime.md)\n"
        "  --old-space S   the old space beneath --gc, for testing it: copy, which a full\n"
        "                  collection copies (as with --nursery 0); mark: one\n"
        "                  whose objects stay where they are (docs/plans/garbage-collector-v2.md, M4);\n"
        "                  immix: a mark-region one (--gc throughput, the default); segfit: one\n"
        "                  of segregated size classes (--gc low-pause); compact: one that every full\n"
        "                  collection slides down (measured beside them)\n");
    /* in three, each within the length C99 asks a compiler to take */
    fprintf(stderr,
        "  --checked       DECON tests the tag it is given, which a match that names\n"
        "                  every constructor leaves untested (for testing the compiler)\n"
        "  --check-bytecode  check the bytecode a native executable carries, trusted otherwise, as a\n"
        "                  file's is; and hold what is read of trusted code to what the check finds\n"
        "  --emulate-fork  fork as on Windows, which has none: by a second runevm that\n"
        "                  is handed this one's state (testing that path)\n"
        "  --resume TOKEN  carry on as the child of such a fork; runevm gives this itself\n"
        "  --restore FILE  carry on the world Runtime.save wrote to FILE, with the\n"
        "                  arguments after it, if any or after --, as its\n"
        "                  CommandLine.arguments\n"
        "  --name NAME     the name the program has (CommandLine.name), the file's\n"
        "                  else: for a script that runs a .rbc as a command of its own\n"
        "  --              the end of the options\n");
    fprintf(stderr,
        "  --jit=MODE      register VM: off, baseline, opt or all (docs/plans/jit.md)\n"
        "  --jit-stats     register VM: what the JIT did, to stderr at exit\n"
        "  --jit-only=SPEC register VM: give code to functions LO-HI, or the odd or even ones, alone\n"
        "  --jit-calls=N, --jit-work=N  register VM: compile a function at its Nth call, or at N iterations of its loops and calls it makes (baseline)\n"
        "  --jit-stress=N  register VM: every Nth call into compiled code invalidates it (a test of invalidation)\n"
        "  --deopt-stress=N  register VM: compiled code leaves for the interpreter at every Nth instruction (a test of the frames' exactness)\n"
        "  --jit-perf-map  register VM: write /tmp/perf-PID.map, so that perf record names compiled functions\n"
        "  --jit-dump=DIR  register VM: write the code of every function compiled into DIR, with what each part\n"
        "                  of it is for, and perf's jitdump of it (runtime/register/jit/dump.c)\n"
        "  --jit-profile   register VM: count what compiled code calls, branches and loops on (--jit-stats shows them)\n"
        "  --jit-check     register VM: run a few bytes of code from executable memory and exit\n"
        "  --jit-region=R  register VM: once or none, less memory for code than the system gives, as where a sandbox refuses it\n"
        "  --jit-returns=R register VM: jmp or call, how compiled code returns (docs/plans/native-frames.md, M7)\n"
        "  --native[=FILE] register VM: run the native code `rune --native` made of the program (FILE, else\n"
        "                  the program's name with .nat for .rbc), the JIT the functions it lacks\n"
        "  --intinf=MODE   auto (default), gmp or sml; explicit GMP requires a supported library\n"
        "  --intinf-max-bits N  magnitude budget, 64..1073741822 (default 134217728)\n"
        "  --intinf-gmp-memory N  tracked GMP allocation budget in bytes (default 268435456)\n"
        "  --intinf-stats  report backend and native arithmetic allocations\n"
        "  --processors=N  what Runtime.processors says: a number, threads (the default: the hardware\n"
        "                  threads the program may use, its quota of time among them) or cores (docs/runtime.md)\n"
        "  --slice=N       fibers take turns by their count of instructions, N to a slice, at least 2, so that\n"
        "                  every run of a program switches at the same places; 0: only where they give way\n"
        "                  themselves (docs/runtime.md, Fibers)\n"
        "  --quantum=N     without --slice, how many microseconds a fiber runs before the next that is ready\n"
        "                  gets its turn (10000 is the default); 0: as --slice=0\n"
        "  --workers=N     N threads run the program's fibers, each with a processor to itself where the machine\n"
        "                  has as many (1 is the default); processors: as many as Runtime.processors says\n"
        "                  (docs/runtime.md, Workers)\n"
        "  --watch=N       of several workers one of those that sleep looks each N microseconds whether a fiber\n"
        "                  waits beside one that runs (50 is the default); 0: none does, and each fiber that is\n"
        "                  made ready wakes a worker (docs/runtime.md, The scheduler's queues)\n"
        "  --watch-most=N  ... each time after twice as long, to N microseconds, while it finds none (400)\n"
        "  --watch-young=N ... and leaves alone one that waits for less than N microseconds (5)\n"
        "  --watch-looks=N ... and gives up after N looks at which no other had been made ready (10)\n"
        "  --bind=KIND     each of several workers stays in one group of the machine's: pu, core, l2, l3, die, node,\n"
        "                  package or another kind that bin/rune-topology names (docs/runtime.md, Workers)\n"
        "  --gc-workers=N  so many of the workers at most do a minor collection together (all is the default)\n"
        "  --gc-share=N    the others are asked to one that copies N bytes (131072 is the default); 0: to each, and\n"
        "                  whoever can come is waited for (testing the collector; docs/runtime.md, Workers)\n"
        "  --io=BACKEND    what serves the operations that fibers wait for: uring or epoll on Linux, port\n"
        "                  on Windows, and no other in its place; without it the first the system gives,\n"
        "                  in that order (docs/runtime.md, Operations that wait)\n"
        "  --version       print the version and exit\n"
#ifdef RUNE_CENSUS
        "  --census-dir DIR     census VM: write the allocation traces of docs/census.md into DIR\n"
        "  --census-every N     census VM: a forced collection every N bytes allocated (default 32768; 0 = none)\n"
        "  --census-at C,C,...  census VM: a forced collection also where the clock reaches each C (ascending)\n"
        "  --census-fields 0|1  census VM: write fields.bin (default 1)\n"
        "  --census-summary     census VM: no trace files (but pcs.bin) and no per-object arrays: census.txt alone\n"
        "  --census-ids N       census VM: the objects expected, so that the per-object arrays are allocated once\n"
        "  --census-static      census VM: print the static census of the program (docs/census.md) and exit\n"
        "  --census-graph       census VM: also graph.bin, the id each field points to at allocation\n"
#endif
        );
}

/* A size in bytes or a count: a decimal number that fits a size_t, which is
   32 bits on a 32-bit VM. 0 when the text is not one. */
static int size_arg(const char *text, size_t *out) {
    char *end;
    errno = 0;
    unsigned long long v = strtoull(text, &end, 10);
    if (errno != 0 || end == text || *end != 0 || text[0] < '0' || text[0] > '9' || v > SIZE_MAX) return 0;
    *out = (size_t)v;
    return 1;
}

#ifdef RUNE_EMBEDDED
/* Whether a world read from an image runs the program a native executable
   carries: the same code, functions, globals and constants, which its
   native code is made of, and code that gives no results in registers (its table's flag 1, jit/aot.c),
   which the frames of a world begun in the interpreter would not read. An
   image of another program, or of this one where its code does, is carried
   on without the native code. */
static int linked_same(const VM *world, const LinkedProgram *lp) {
    uint32_t flags = 0;
    if (lp->table_size >= 44) memcpy(&flags, LINKED_AT(lp, table) + 40, 4);   /* little-endian: x86-64 alone */
    if (flags & 1) return 0;
    VM *mine = vm_new();
    if (!mine) return 0;
    vm_init(mine, 1u << 16);
    mine->shared->check_bytecode = world->shared->check_bytecode;
    char err[256];
    /* the constants as a program starts with them: a real is read by
       strtod, which rounds as the mode is, and the image has put its own */
    int mode = fegetround();
    fesetround(FE_TONEAREST);
    int same = load_program_mem(mine, LINKED_AT(lp, rbc), (size_t)lp->rbc_size, 1, err, sizeof err);
    fesetround(mode);
    const Program *a = &mine->prog, *b = &world->prog;
    same = same && a->nconsts == b->nconsts && a->nglobals == b->nglobals && a->nfuncs <= b->nfuncs
        && a->code_len == b->code_len && memcmp(a->code, b->code, a->code_len) == 0;
    for (uint32_t i = 0; same && i < a->nfuncs; i++)
        same = a->funcs[i].code_offset == b->funcs[i].code_offset && a->funcs[i].code_end == b->funcs[i].code_end
            && strcmp(a->funcs[i].name, b->funcs[i].name) == 0;
    for (uint32_t i = 0; same && i < a->nconsts; i++) {
        Value x = a->consts[i], y = b->consts[i];
        if (a->const_kinds[i] != b->const_kinds[i] || val_tag(x) != val_tag(y)) same = 0;
        else if (val_is(x, T_PTR))
            same = obj_kind(val_ptr(x)) == K_STRING && obj_kind(val_ptr(y)) == K_STRING && obj_length(val_ptr(x)) == obj_length(val_ptr(y))
                && memcmp(obj_bytes(val_ptr(x)), obj_bytes(val_ptr(y)), obj_length(val_ptr(x))) == 0;
        /* a number by what it is, not by its word: a box is another address in each VM */
        else if (a->const_kinds[i] == CONST_REAL) same = real_bits(val_real(x)) == real_bits(val_real(y));
        else if (a->const_kinds[i] == CONST_INT64 || a->const_kinds[i] == CONST_WORD64) same = val_word64(x) == val_word64(y);
        else same = val_word(x) == val_word(y);
    }
    vm_destroy(mine);
    return same;
}
#endif

/* --processors= and RUNEVM_PROCESSORS: threads, cores or a number from 1 */
static int processors_arg(const char *text, int *out) {
    long n = 0;
    if (strcmp(text, "threads") == 0) { *out = 0; return 1; }
    if (strcmp(text, "cores") == 0) { *out = PROCESSORS_CORES; return 1; }
    for (const char *p = text; *p; p++) {
        if (*p < '0' || *p > '9' || (n = n * 10 + (*p - '0')) > PROCESSORS_MAX) return 0;
    }
    *out = (int)n;
    return n > 0;
}

/* --io=NAME, or RUNEVM_IO's name where that is not given (from: which of the
   two): the worker's context made at once with that backend, so that one the
   system has not, or refuses, ends the program before it began. 0 then, and
   it is said why; without a name nothing is done, and the first operation
   that waits makes the context of what is to be had (fiber_io) */
static int io_named(const char *name, const char *from) {
    int i = 0;
    while (name && io_name(i) && strcmp(io_name(i), name) != 0) i++;
    if (!name || io_name(i)) return 1;
    fprintf(stderr, "runevm: %s=%s: this system has", from, name);
    for (i = 0; io_name(i); i++) fprintf(stderr, "%s %s", i == 0 ? "" : io_name(i + 1) ? "," : " and", io_name(i));
    fputs("\n", stderr);
    return 0;
}
static int io_begun(VM *vm, const char *name, const char *from) {
    vm->shared->io_name = name;
    if (!name || vm_io(vm)) return 1;
    char said[SYS_ERROR_MSG];
    sys_error_msg(sys_errno(), said, sizeof said);
    fprintf(stderr, "runevm: %s=%s: not to be had here: %s\n", from, name, said);
    vm_destroy(vm);
    return 0;
}

/* What one worker alone does as yet (the concurrent-runtime roadmap's M18), or
   for good: that name, or NULL */
static const char *workers_with(int resumed, int trace, int sliced, int low_pause, int copies, size_t nursery) {
    return resumed ? "--resume" : trace ? "--trace" : sliced ? "--slice"
         : low_pause ? "--gc low-pause" : copies ? "--copies" : nursery == 0 ? "--nursery 0" : NULL;
}

/* --watch and the three that go with it, their microseconds: whether it is one of them */
static int watch_arg(const char *text, SchedRule *r) {
    size_t n;
    const char *is = strchr(text, '=');
    if (!is || !size_arg(is + 1, &n) || n > 1000000000) return 0;
    if (is == text) r->watch = (int64_t)n * 1000;
    else if (strncmp(text, "-most=", 6) == 0) r->most = (int64_t)n * 1000;
    else if (strncmp(text, "-young=", 7) == 0) r->young = (int64_t)n * 1000;
    else if (strncmp(text, "-looks=", 7) == 0) r->looks = (int)n;
    else return 0;
    return 1;
}

/* The workers of vm made, whose program is read: 1, or 0, said why not. The
   nursery is theirs together, as much for each as one alone has */
static int with_workers(VM *vm, size_t n, int bind, const SchedRule *watch, size_t collect, size_t share, size_t *nursery, size_t *most) {
    const char *why = world_make(vm, (int)n, vm_loop);
    if (why) { fprintf(stderr, "runevm: --workers: %s\n", why); return 0; }
    if (bind >= 0 && (why = world_bind(vm, bind)) != NULL) { fprintf(stderr, "runevm: --bind=%s: %s\n", topo_kind_name(bind), why); return 0; }
    sched_rule(vm->shared->world->queues, watch);
    collectors_are(vm->shared->world->collectors, collect, share);
    if (*nursery <= SIZE_MAX / 4 / n) *nursery *= n;
    if (*most <= SIZE_MAX / 4 / n) *most *= n;
    return 1;
}

/* The VM's command line, argv[0] its name: its options, then the program's
   file and the program's arguments; or, for a native executable, the
   options alone, the program linked and its arguments pargc and pargv. The
   VM's end is the process's, but for one of several, which has a host. */
static int vm_main(int argc, char **argv, const LinkedProgram *linked, int pargc, char **pargv, VMHost *host) {
    size_t heap = 4u << 20, gc_stress = 0, heap_fill = 50, stack = (size_t)1 << 30;
    size_t heap_limit = 0, equality_work = 0, nursery = NURSERY_DEFAULT, nursery_max = (size_t)8 << 20, nursery_piece = 0;
    int huge_pages = 0, old_kind = OLD_IMMIX, gc_compact = 0, gc_stress_cycles = 0, low_pause = 0, nursery_max_set = 0, nursery_set = 0;   /* --gc throughput, the default (docs/plans/garbage-collector-v2.md, D3) */
    int gc_stress_full = 0, caf_mode = CAF_MODE_AUTO, heap_stack = HEAP_STACK_OFF;
    int disasm = 0, trace = 0, stats = 0, count = 0, emulate_fork = 0, checked = 0, gc_verify = 0, check_bytecode = 0;
    size_t intinf_bits = 0, intinf_memory = 0;
    int intinf_mode = INTINF_AUTO, intinf_given = 0, intinf_stats = 0;
    int processors = 0, processors_given = 0;
    size_t slice = 0, quantum = FIBER_QUANTUM, workers = 1, gc_workers = 0, gc_share = SIZE_MAX;
    int bind = -1;
    SchedRule watch = sched_rules();
    int watch_given = 0;
    int sliced = 0;
    int stack_given = 0;   /* --stack-size given: an image restored keeps the smaller of it and its own, else its own */
    int jit_check = 0, jit_given = 0;
    JitOptions jit;
    memset(&jit, 0, sizeof jit);
    const char *resume = NULL, *restore = NULL, *gc_log = NULL, *events = NULL, *name = NULL, *io = NULL, *io_from = "--io";
#ifdef RUNE_CENSUS
    const char *census_dir = NULL;
    size_t census_every_arg = 32768, census_fields = 1, census_ids = 0;
    int census_summary = 0, census_static_mode = 0, census_graph = 0;
#endif
    int i = 1;
    int args_given = 0;   /* `--` ended the options: what follows is the program's, even nothing */
    for (; i < argc; i++) {
        if (strcmp(argv[i], "--heap-size") == 0 && i + 1 < argc) {
            if (!size_arg(argv[++i], &heap)) { usage(); return 2; }
            if (heap < 4096) heap = 4096;
        } else if (strcmp(argv[i], "--heap-limit") == 0 && i + 1 < argc) {
            if (!size_arg(argv[++i], &heap_limit) || heap_limit < 4096) { usage(); return 2; }
        } else if (strcmp(argv[i], "--equality-work") == 0 && i + 1 < argc) {
            if (!size_arg(argv[++i], &equality_work) || equality_work == 0) { usage(); return 2; }
        } else if (strncmp(argv[i], "--intinf=", 9) == 0) {
            if (!vm_intinf_mode(argv[i] + 9, &intinf_mode)) { usage(); return 2; }
            intinf_given = 1;
        } else if (strcmp(argv[i], "--intinf-max-bits") == 0 && i + 1 < argc) {
            if (!size_arg(argv[++i], &intinf_bits) || intinf_bits < 64 || intinf_bits > INTINF_MAX_BITS) { usage(); return 2; }
        } else if (strcmp(argv[i], "--intinf-gmp-memory") == 0 && i + 1 < argc) {
            if (!size_arg(argv[++i], &intinf_memory) || !intinf_memory) { usage(); return 2; }
        } else if (strncmp(argv[i], "--processors=", 13) == 0) {
            if (!processors_arg(argv[i] + 13, &processors)) { usage(); return 2; }
            processors_given = 1;
        } else if (strncmp(argv[i], "--slice=", 8) == 0) {
            if (!size_arg(argv[i] + 8, &slice) || (slice > 0 && slice < FIBER_SLICE_LEAST)) { usage(); return 2; }
            sliced = 1;
        } else if (strncmp(argv[i], "--workers=", 10) == 0) {
            if (strcmp(argv[i] + 10, "processors") == 0) workers = 0;   /* (asked of the machine below) */
            else if (!size_arg(argv[i] + 10, &workers) || workers < 1 || workers > WORKERS_MOST) { usage(); return 2; }
        } else if (strncmp(argv[i], "--bind=", 7) == 0) {
            if ((bind = topo_kind(argv[i] + 7)) < 0) { usage(); return 2; }
        } else if (strncmp(argv[i], "--gc-workers=", 13) == 0) {
            if (!size_arg(argv[i] + 13, &gc_workers) || gc_workers < 1 || gc_workers > WORKERS_MOST) { usage(); return 2; }
        } else if (strncmp(argv[i], "--gc-share=", 11) == 0) {
            if (!size_arg(argv[i] + 11, &gc_share) || gc_share == SIZE_MAX) { usage(); return 2; }
        } else if (strncmp(argv[i], "--watch", 7) == 0) {
            if (!watch_arg(argv[i] + 7, &watch)) { usage(); return 2; }
            watch_given = 1;
        } else if (strncmp(argv[i], "--quantum=", 10) == 0) {
            if (!size_arg(argv[i] + 10, &quantum) || quantum > 1000000000) { usage(); return 2; }
        } else if (strncmp(argv[i], "--io=", 5) == 0) {
            io = argv[i] + 5;
        } else if (strcmp(argv[i], "--intinf-stats") == 0) intinf_stats = 1;
        else if (strcmp(argv[i], "--stack-size") == 0 && i + 1 < argc) {
            if (!size_arg(argv[++i], &stack) || stack < 65536) { usage(); return 2; }
            stack_given = 1;
        } else if (strcmp(argv[i], "--disasm") == 0) disasm = 1;
        else if (strcmp(argv[i], "--trace") == 0) trace = 1;
        else if (strcmp(argv[i], "--stats") == 0) stats = 1;
        else if (strcmp(argv[i], "--count") == 0) count = 1;
        else if (strcmp(argv[i], "--emulate-fork") == 0) emulate_fork = 1;
        else if (strcmp(argv[i], "--checked") == 0) checked = 1;
        else if (strcmp(argv[i], "--check-bytecode") == 0) check_bytecode = 1;
        else if (strcmp(argv[i], "--resume") == 0 && i + 1 < argc) resume = argv[++i];
        else if (strcmp(argv[i], "--restore") == 0 && i + 1 < argc) restore = argv[++i];
        else if (strcmp(argv[i], "--name") == 0 && i + 1 < argc) name = argv[++i];
        else if (strcmp(argv[i], "--gc-log") == 0 && i + 1 < argc) gc_log = argv[++i];
        else if (strcmp(argv[i], "--events") == 0 && i + 1 < argc) events = argv[++i];
        else if (strcmp(argv[i], "--gc-verify") == 0) gc_verify = 1;
        else if (strcmp(argv[i], "--gc-compact") == 0) gc_compact = 1;
        else if (strcmp(argv[i], "--gc-stress-cycles") == 0) gc_stress_cycles = 1;
        else if (strcmp(argv[i], "--gc-stress-full") == 0) gc_stress_full = 1;
        else if (strcmp(argv[i], "--caf-tables") == 0 && i + 1 < argc) {
            const char *m = argv[++i];
            if (strcmp(m, "auto") == 0) caf_mode = CAF_MODE_AUTO;
            else if (strcmp(m, "off") == 0) caf_mode = CAF_MODE_OFF;
            else if (strcmp(m, "on") == 0) caf_mode = CAF_MODE_ON;
            else { fprintf(stderr, "runevm: --caf-tables takes auto, off or on, not %s\n", m); return 2; }
        }
        else if (strcmp(argv[i], "--heap-stack") == 0 && i + 1 < argc) {
            const char *m = argv[++i];
            if (strcmp(m, "off") == 0) heap_stack = HEAP_STACK_OFF;
            else if (strcmp(m, "roots") == 0) heap_stack = HEAP_STACK_ROOTS;
            else if (strcmp(m, "all") == 0) heap_stack = HEAP_STACK_ALL;
            else { fprintf(stderr, "runevm: --heap-stack takes off, roots or all, not %s\n", m); return 2; }
        }
        else if (strcmp(argv[i], "--nursery") == 0 && i + 1 < argc) {
            if (!size_arg(argv[++i], &nursery)) { usage(); return 2; }
            nursery_set = 1;
        }
        else if (strcmp(argv[i], "--gc") == 0 && i + 1 < argc) {
            i++;
            if (strcmp(argv[i], "throughput") == 0) old_kind = OLD_IMMIX, low_pause = 0;
            else if (strcmp(argv[i], "low-pause") == 0) old_kind = OLD_SEGFIT, low_pause = 1;
            else { usage(); return 2; }
        }
        else if (strcmp(argv[i], "--old-space") == 0 && i + 1 < argc) {
            i++;
            if (strcmp(argv[i], "copy") == 0) old_kind = OLD_COPY;
            else if (strcmp(argv[i], "mark") == 0) old_kind = OLD_MARK;
            else if (strcmp(argv[i], "immix") == 0) old_kind = OLD_IMMIX;
            else if (strcmp(argv[i], "segfit") == 0) old_kind = OLD_SEGFIT;
            else if (strcmp(argv[i], "compact") == 0) old_kind = OLD_COMPACT;
            else { usage(); return 2; }
        }
        else if (strcmp(argv[i], "--nursery-max") == 0 && i + 1 < argc) {
            if (!size_arg(argv[++i], &nursery_max)) { usage(); return 2; }
            nursery_max_set = 1;
        }
        else if (strcmp(argv[i], "--nursery-piece") == 0 && i + 1 < argc) {
            if (!size_arg(argv[++i], &nursery_piece)) { usage(); return 2; }
        }
        else if (strcmp(argv[i], "--huge-pages") == 0) huge_pages = 1;
        else if (strcmp(argv[i], "--gc-stress") == 0 && i + 1 < argc) {
            if (!size_arg(argv[++i], &gc_stress) || gc_stress == 0) { usage(); return 2; }
        }
        else if (strcmp(argv[i], "--heap-fill") == 0 && i + 1 < argc) {
            if (!size_arg(argv[++i], &heap_fill) || heap_fill < 1 || heap_fill > 100) { usage(); return 2; }
        }
        else if (strncmp(argv[i], "--jit", 5) == 0 || strncmp(argv[i], "--deopt-stress=", 15) == 0
                 || strcmp(argv[i], "--native") == 0 || strncmp(argv[i], "--native=", 9) == 0) {
            if (!vm_jit_arg(argv[i], &jit, &jit_check)) { usage(); return 2; }
            if (strncmp(argv[i], "--jit=", 6) == 0) jit_given = 1;
        }
#ifdef RUNE_CENSUS
        else if (strcmp(argv[i], "--census-dir") == 0 && i + 1 < argc) census_dir = argv[++i];
        else if (strcmp(argv[i], "--census-every") == 0 && i + 1 < argc) {
            if (!size_arg(argv[++i], &census_every_arg)) { usage(); return 2; }
        }
        else if (strcmp(argv[i], "--census-at") == 0 && i + 1 < argc) {
            if (!census_at_parse(argv[++i])) { usage(); return 2; }
        }
        else if (strcmp(argv[i], "--census-fields") == 0 && i + 1 < argc) {
            if (!size_arg(argv[++i], &census_fields) || census_fields > 1) { usage(); return 2; }
        }
        else if (strcmp(argv[i], "--census-summary") == 0) census_summary = 1;
        else if (strcmp(argv[i], "--census-static") == 0) census_static_mode = 1;
        else if (strcmp(argv[i], "--census-graph") == 0) census_graph = 1;
        else if (strcmp(argv[i], "--census-ids") == 0 && i + 1 < argc) {
            if (!size_arg(argv[++i], &census_ids)) { usage(); return 2; }
        }
#endif
        else if (strcmp(argv[i], "--version") == 0) { printf("runevm %s\n", RUNE_VERSION); vm_intinf_version(stdout); return 0; }
        else if (strcmp(argv[i], "--help") == 0) { usage(); return 0; }
        else if (strcmp(argv[i], "--") == 0) { i++; args_given = 1; break; }
        else if (argv[i][0] == '-' && argv[i][1] != 0) { usage(); return 2; }
        else break;
    }
    if (linked && i < argc) { fprintf(stderr, "runevm: RUNEVM_OPTIONS: %s is not an option\n", argv[i]); return 2; }
    if (host && (resume || restore || gc_log || events || disasm || jit.perf_map || jit.dump)) {
        fprintf(stderr, "runevm: --copies: not with an option that names one world or one file for them all\n");
        return 2;
    }
    /* RUNEVM_JIT names the mode where no --jit= does: for the test runners,
       which start a VM they cannot give options (runtime/register; docs/bytecode.md),
       and not a native executable, which they give RUNEVM_OPTIONS */
    char *named = linked || jit_given ? NULL : sys_getenv("RUNEVM_JIT");
    if (named && !vm_jit_env(named, &jit.mode)) return 2;
    free(named);
    /* and RUNEVM_JIT_TIER the tier, where no --jit-tier= does (M9) */
    named = linked || jit.tier ? NULL : sys_getenv("RUNEVM_JIT_TIER");
    if (named) {
        if (strcmp(named, "1") == 0) jit.tier = 1;
        else if (strcmp(named, "2") == 0) jit.tier = 2;
        else { fprintf(stderr, "runevm: RUNEVM_JIT_TIER=%s: 1 or 2\n", named); return 2; }
    }
    free(named);
    named = resume || intinf_given ? NULL : sys_getenv("RUNEVM_INTINF");
    if (named && !vm_intinf_mode(named, &intinf_mode)) {
        fputs("runevm: RUNEVM_INTINF must be auto, gmp or sml\n", stderr);
        return 2;
    }
    free(named);
    named = processors_given ? NULL : sys_getenv("RUNEVM_PROCESSORS");
    if (named && !processors_arg(named, &processors)) {
        fputs("runevm: RUNEVM_PROCESSORS must be a number, threads or cores\n", stderr);
        return 2;
    }
    free(named);
    if (workers == 0) {   /* what Runtime.processors says: and that it says then, whatever changes */
        if (processors <= 0) processors = topo_processors_now(processors == PROCESSORS_CORES);
        workers = processors < WORKERS_MOST ? (size_t)processors : WORKERS_MOST;
    }
    /* RUNEVM_IO as RUNEVM_JIT is (kept for the run: VMShared.io_name) */
    if (!io && !linked && (io = sys_getenv("RUNEVM_IO")) != NULL) io_from = "RUNEVM_IO";
    if (!io_named(io, io_from)) return 2;
    if (bind >= 0 && workers < 2) { fputs("runevm: --bind: not with one worker (--workers)\n", stderr); return 2; }
    if (workers < 2 && (gc_workers || gc_share != SIZE_MAX)) { fprintf(stderr, "runevm: --gc-%s: not with one worker (--workers)\n", gc_workers ? "workers" : "share"); return 2; }
    if (workers < 2 && watch_given) { fprintf(stderr, "runevm: --watch: not with one worker (--workers)\n"); return 2; }
    if (workers > 1) {
        if (!vm_isa_many()) { fputs("runevm: --workers: this VM runs one worker\n", stderr); return 2; }
        const char *with = workers_with(resume != NULL, trace, sliced, low_pause || old_kind == OLD_SEGFIT, host != NULL, nursery);
        if (with) { fprintf(stderr, "runevm: --workers: not with %s\n", with); return 2; }
    }
    VM arithmetic = {0};
    VMShared options = {0};
    arithmetic.shared = &options;
    options.intinf_mode = intinf_mode;
    if (!vm_intinf_configure(&arithmetic)) return 2;
    if (jit_check) return vm_jit_check();
    /* the low-pause collector's nursery stays --nursery N, 1 MiB unless it
       is given: a minor collection's pause is in proportion to it
       (docs/runtime.md) */
    if (low_pause && !nursery_max_set) nursery_max = 0;
    if (low_pause && !nursery_set) nursery = NURSERY_LOW_PAUSE;
    if (restore) {
        /* a world Runtime.save wrote: it carries on from that call, which
           gives it `Restored` */
        VM *vm = vm_new();
        char err[256];
        if (vm) vm->shared->stack_limit = stack_given ? stack : 0;   /* before the image's stack is made; 0: the image's */
        if (vm) { vm->shared->heap_limit = heap_limit; vm->shared->equality_work = equality_work; vm->gc.nursery_size = vm->gc.nursery_min = nursery; vm->gc.nursery_max = nursery_max; vm->gc.piece_want = nursery_piece; vm->gc.huge_pages = huge_pages; vm->gc.old_kind = old_kind; vm->gc.compact_always = gc_compact; vm->gc.stress_cycles = gc_stress_cycles; vm->gc.stress_full = gc_stress_full; vm->shared->caf_mode = caf_mode; }
        if (vm) {
            vm->shared->intinf_max_bits = intinf_bits; vm->shared->intinf_gmp_memory = intinf_memory;
            vm->shared->intinf_mode = intinf_mode; vm->shared->intinf_stats = intinf_stats;
            vm->shared->processors = processors;
            vm->shared->sliced = sliced; vm->shared->slice = slice; vm->shared->quantum = (int64_t)quantum;
        }
        if (!vm || !vm_restore(vm, restore, err, sizeof err)) {
            fprintf(stderr, "runevm: --restore: %s\n", vm ? err : "out of memory");
            if (vm) vm_destroy(vm);
            return 2;
        }
        vm->shared->checked = checked;
        vm_view(vm);
        vm->shared->jit = jit;
        vm->shared->check_bytecode = check_bytecode;
#ifdef RUNE_EMBEDDED
        vm->shared->linked = linked && linked_same(vm, linked) ? linked : NULL;
#endif
        vm->shared->gc_verify = gc_verify;
        /* --count as without --restore: the command line's, not the
           image's; the counts go on from those the image was saved with */
        vm->shared->count = count;
        if (workers > 1) {
            heap_nursery_empty(vm);   /* (what was made as the image was read) */
            if (!with_workers(vm, workers, bind, &watch, gc_workers, gc_share, &nursery, &nursery_max)) return 2;
            vm->gc.nursery_max = nursery_max;
            heap_nursery(vm, nursery);
        }
        if (gc_log) heap_log_open(vm, gc_log);
        if (events && !events_open(vm, events)) return 2;
        /* arguments after the file take the place of those the world was
           saved with (CommandLine.arguments), and after `--` even none: a
           REPL's boot image is started with the files it is to use
           (docs/repl.md); a native executable's, after a first `--` too */
        if (linked && pargc > 0) {
            int skip = strcmp(pargv[0], "--") == 0;
            argv = pargv + skip - 1; argc = pargc + 1 - skip; i = 1; args_given = 1;
        }
        if (i < argc || args_given) {
            char **args = calloc((size_t)(argc - i) + 1, sizeof(char *));
            if (!args) { fprintf(stderr, "runevm: out of memory\n"); return 2; }
            for (int k = i; k < argc; k++) {
                size_t n = strlen(argv[k]);
                args[k - i] = malloc(n + 1);
                if (!args[k - i]) { fprintf(stderr, "runevm: out of memory\n"); return 2; }
                memcpy(args[k - i], argv[k], n + 1);
            }
            if (vm->owns_args) {
                for (int k = 0; vm->shared->argv && k < vm->shared->argc; k++) free(vm->shared->argv[k]);
                free(vm->shared->argv);
            }
            vm->shared->argv = args;
            vm->shared->argc = argc - i;
            vm->owns_args = 1;
        }
        /* and --name the name it was saved with */
        if (name) {
            size_t len = strlen(name);
            char *n = malloc(len + 1);
            if (!n) { fprintf(stderr, "runevm: out of memory\n"); return 2; }
            memcpy(n, name, len + 1);
            free((char *)vm->progname);   /* the image's: vm->owns_args */
            vm->progname = n;
        }
        if (!io_begun(vm, io, io_from)) return 2;
        vm_exit(vm, vm_loop(vm));   /* does not return */
    }
    if (resume) {
        /* the child of a fork by a second VM: its state, flags included, is
           the parent's, and it carries on where the parent forked */
        VM *vm = vm_new();
        char err[256];
        if (vm) vm->shared->stack_limit = stack_given ? stack : 0;
        if (vm) { vm->shared->heap_limit = heap_limit; vm->shared->equality_work = equality_work; vm->gc.nursery_size = vm->gc.nursery_min = nursery; vm->gc.nursery_max = nursery_max; vm->gc.piece_want = nursery_piece; vm->gc.huge_pages = huge_pages; vm->gc.old_kind = old_kind; vm->gc.compact_always = gc_compact; vm->gc.stress_cycles = gc_stress_cycles; vm->gc.stress_full = gc_stress_full; vm->shared->caf_mode = caf_mode; }
        if (vm) {
            vm->shared->intinf_max_bits = intinf_bits; vm->shared->intinf_gmp_memory = intinf_memory;
            vm->shared->intinf_mode = intinf_mode; vm->shared->intinf_stats = intinf_stats;
            vm->shared->processors = processors;
            vm->shared->sliced = sliced; vm->shared->slice = slice; vm->shared->quantum = (int64_t)quantum;
        }
        if (!vm || !vm_resume(vm, resume, err, sizeof err)) {
            fprintf(stderr, "runevm: --resume: %s\n", vm ? err : "out of memory");
            if (vm) vm_destroy(vm);
            return 2;
        }
        vm->shared->jit = jit;
        vm->shared->check_bytecode = check_bytecode;
#ifdef RUNE_EMBEDDED
        vm->shared->linked = linked && linked_same(vm, linked) ? linked : NULL;
#endif
        if (!io_begun(vm, io, io_from)) return 2;
        vm_exit(vm, vm_loop(vm));   /* does not return */
    }
    if (!linked && i >= argc) { usage(); return 2; }

    VM *vm = vm_new();
    if (!vm) { fprintf(stderr, "runevm: out of memory\n"); return 2; }
    vm->shared->host = host;
    vm->shared->trace = trace;
    vm->shared->stats = stats;
    vm->shared->count = count;
    vm->gc_stress = gc_stress;
    vm_alloc_limit(vm);
    vm->shared->gc_verify = gc_verify;
    vm->shared->emulate_fork = emulate_fork;
    vm->shared->checked = checked;
    vm_view(vm);
    vm->shared->jit = jit;
    vm->shared->linked = linked;
    vm->shared->check_bytecode = check_bytecode;
    vm->shared->jit.native_rbc = linked ? NULL : argv[i];
    vm->progname = name ? name : linked ? argv[0] : argv[i];
    vm->shared->argc = linked ? pargc : argc - i - 1;
    vm->shared->argv = linked ? pargv : argv + i + 1;
    vm->shared->stack_limit = stack;
    vm->shared->heap_limit = heap_limit;
    vm->shared->equality_work = equality_work;
    vm->shared->intinf_max_bits = intinf_bits; vm->shared->intinf_gmp_memory = intinf_memory;
    vm->shared->intinf_mode = intinf_mode; vm->shared->intinf_stats = intinf_stats;
    vm->shared->processors = processors;
    vm->shared->sliced = sliced; vm->shared->slice = slice; vm->shared->quantum = (int64_t)quantum;
    vm->gc.huge_pages = huge_pages;
    vm_init(vm, heap);
    vm->shared->heap_fill = (unsigned)heap_fill;
    if (workers > 1 && !with_workers(vm, workers, bind, &watch, gc_workers, gc_share, &nursery, &nursery_max)) return 2;
#ifdef RUNE_CENSUS
    nursery = 0;   /* the census VM traces the heap as the copier makes it */
#endif
    vm->gc.old_kind = old_kind;
    vm->gc.nursery_max = nursery_max;
    vm->gc.piece_want = nursery_piece;
    vm->gc.compact_always = gc_compact;
    vm->gc.stress_cycles = gc_stress_cycles;
    vm->gc.stress_full = gc_stress_full;
    vm->shared->caf_mode = caf_mode;
    vm->gc.heap_stack = heap_stack;
    heap_nursery(vm, nursery);
    if (gc_log) heap_log_open(vm, gc_log);
    if (events && !events_open(vm, events)) return 2;
#ifdef RUNE_CENSUS
    /* the census VM interprets everything: the JIT allocates in line
       (runtime/register/jit/masm.c) with its own idea of the header */
    if (jit.mode != JIT_OFF) fprintf(stderr, "runevm-census: --jit ignored: the interpreter alone runs\n");
    vm->shared->jit.mode = JIT_OFF;
    if (census_dir) census_init(vm, census_dir, (uint64_t)census_every_arg, (int)census_fields, census_summary, (uint64_t)census_ids, census_graph);
#endif
#ifdef RUNE_PCCOV
    if (getenv("RUNE_PCCOV")) vm->shared->jit.mode = JIT_OFF;   /* the interpreter alone marks what runs */
#endif

    char err[256];
    if (linked ? !load_program_mem(vm, LINKED_AT(linked, rbc), (size_t)linked->rbc_size, 1, err, sizeof err)
               : !load_program(vm, argv[i], err, sizeof err)) {
        fprintf(stderr, "runevm: %s: %s\n", linked ? argv[0] : argv[i], err);
        vm_destroy(vm);
        return 2;
    }
    if (disasm) { disassemble(&vm->prog, stdout); vm_destroy(vm); return 0; }
#ifdef RUNE_CENSUS
    if (census_static_mode) { census_static(&vm->prog, argv[i], stdout); vm_destroy(vm); return 0; }
#endif

#ifdef RUNE_PCCOV
    if (getenv("RUNE_PCCOV")) pccov_begin(&vm->prog);
#endif
    if (!io_begun(vm, io, io_from)) return 2;
    if (host) host->ready(host, vm);
    vm_exit(vm, vm_run(vm));   /* does not return */
    return 0;
}

/* the arguments made the program's text (sys_init_args), or why not */
static int arguments(int *argc, char ***argv) {
    if (sys_init_args(argc, argv) == 0) return 1;
    char said[SYS_ERROR_MSG];
    sys_error_msg(sys_errno(), said, sizeof said);
    fprintf(stderr, "runevm: arguments: %s\n", said);
    return 0;
}

#ifdef RUNE_EMBEDDED
extern const LinkedProgram rune_program;   /* the executable's program (lib/native's NativeObject) */

/* A native executable: the options of RUNEVM_OPTIONS, and RUNEVM_NAME's
   name (runevm --name), both taken out
   of the environment that the program and its children see; every argument
   the program's, but for the child of a fork by a second VM (sys_fork_start),
   which is started as `runevm --resume TOKEN`. */
int main(int argc, char **argv) {
    if (!arguments(&argc, &argv)) return 2;
    if (argc == 3 && strcmp(argv[0], "runevm") == 0 && strcmp(argv[1], "--resume") == 0)
        return vm_main(argc, argv, &rune_program, 0, NULL, NULL);
    char *text = sys_getenv("RUNEVM_OPTIONS"), *named = sys_getenv("RUNEVM_NAME");
    char **opts = calloc((text ? strlen(text) : 0) / 2 + 4, sizeof *opts);   /* (kept for the run: the options point into text) */
    if (!opts) { fprintf(stderr, "runevm: out of memory\n"); return 2; }
    int n = 0;
    opts[n++] = argv[0];
    for (char *t = text ? strtok(text, " \t\n") : NULL; t; t = strtok(NULL, " \t\n")) opts[n++] = t;
    if (named) { opts[n++] = "--name"; opts[n++] = named; }
    sys_unsetenv("RUNEVM_OPTIONS");
    sys_unsetenv("RUNEVM_NAME");
    return vm_main(n, opts, &rune_program, argc - 1, argv + 1, NULL);
}
#else
#ifdef RUNE_COPIES
/* runevm --copies N [--copies-in FILE] [--copies-out PREFIX] and then the
   command line of one VM: that run N times at once (copies.h). A test's
   mode, which --help leaves out; its options come first, so that a program's
   run never meets them. */
typedef struct Launch { int argc; char **argv; } Launch;
static int copy_run(VMHost *host, void *launch) {
    Launch *l = launch;
    return vm_main(l->argc, l->argv, NULL, 0, NULL, host);
}
static int copies_main(int argc, char **argv) {
    Copies o;
    Launch l;
    int i = 1;
    memset(&o, 0, sizeof o);
    for (; i + 1 < argc; i += 2) {
        if (strcmp(argv[i], "--copies") == 0) {
            if (!size_arg(argv[i + 1], &o.n) || o.n < 1 || o.n > 1024) { fprintf(stderr, "runevm: --copies takes 1 to 1024\n"); return 2; }
        }
        else if (strcmp(argv[i], "--copies-in") == 0) o.in = argv[i + 1];
        else if (strcmp(argv[i], "--copies-out") == 0) o.out = argv[i + 1];
        else break;
    }
    if (o.n == 0) { usage(); return 2; }
    /* what is left, with a word in its name's place: vm_main asks no
       argv[0] but a native executable's, and the array is the system
       layer's, which frees each word of it once (sys_init_args) */
    l.argc = argc - (i - 1);
    l.argv = argv + (i - 1);
    o.run = copy_run;
    o.launch = &l;
    return copies_run(&o);
}
#endif
int main(int argc, char **argv) {
    if (!arguments(&argc, &argv)) return 2;
#ifdef RUNE_COPIES
    if (argc > 1 && strcmp(argv[1], "--copies") == 0) return copies_main(argc, argv);
#endif
    return vm_main(argc, argv, NULL, 0, NULL, NULL);
}
#endif

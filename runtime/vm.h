/* Rune virtual machine: shared declarations. C99, no dependencies beyond libc. */
#ifndef RUNE_VM_H
#define RUNE_VM_H

#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "isa.h"
#include "prims_table.h"
#include "timer.h"
#include "scheduler.h"

/* ---------------------------------------------------------------- values */

/* The layout of a value and of an object: runtime/value.h, the one place that
   knows it. */
#include "value.h"

/* ---------------------------------------------------------------- program */

/* A block of a function, as the compiler laid it out: where it begins and
   the registers of its parameters (the representations section,
   docs/bytecode.md). */
typedef struct MetaBlock {
    uint32_t pc;
    uint32_t nparams;
    uint32_t *params;
} MetaBlock;

typedef struct Function {
    uint32_t code_offset;
    uint32_t code_end;
    uint32_t maxstack;   /* how deep its operand stack goes: the loader works it out (runtime/stack/isa_stack.c) */
    uint32_t nlocals;
    char *name;
    /* the function reads the closure it runs in (ENV, SELF): the loader
       works it out (runtime/register/isa_regs.c), for a frame's closure in
       the value stack, which counts only where it is read
       (docs/plans/native-frames.md, M4) */
    int reads_closure;
    /* The representations section of the register bytecode (docs/bytecode.md;
       docs/plans/jit.md, M8): what the compiler says of the function beside
       its code, for the JIT's tier 2. has_meta is 0 where the file says
       nothing (the stack bytecode, a hand-made file). */
    int has_meta;
    uint32_t arity;
    /* The slots of a frame of the function's native code made ahead of time
       (register/jit/aot.c), 0 where it has none. The interpreter makes
       frames of the same function, of nlocals registers, in a callback and
       from an image: which of the two a frame is, the header above it says
       (vm_frame_slots). */
    uint32_t native_slots;
    uint8_t *reps;       /* nlocals of them: what each register holds (REP_*) */
    uint32_t nblocks;
    MetaBlock *blocks;
    uint32_t nloops;
    uint32_t *loops;     /* the pcs of the loop heads */
    /* What is live where a frame of the function waits for a call
       (runtime/register/live.c), made when the collector first asks: the
       pcs calls return to, in a table of nlive slots by a hash of the pc,
       and the registers live at each: a word of the first 64, and of a
       function of more than those the words for the rest, 64 to each
       (live.c, more_block; NULL where there are none: all live). Not in a
       file or an image; they go with the program (program_free_meta). */
    int live_made;           /* (register/live.c, LIVE_NOT and the others: atomic, for several collectors ask) */
    uint32_t nlive;
    uint32_t *live_pc;
    uint64_t *live_at;
    uint64_t *live_more;
} Function;

/* What a register holds, as the compiler says (Low.rep; the numbers are the
   file's) */
enum Rep { REP_ANY = 0, REP_INT, REP_WORD, REP_REAL, REP_CHAR, REP_CON0, REP_PTR, REP_CON, REP_UNIT,
           REP_INT64, REP_WORD64,   /* Int64.int, Word64.word: an immediate or a K_BOX */
           REP__COUNT };

/* Where an instruction came from: the file, line and column the compiler
   recorded for the instructions from `pc` up to the next entry's, and the
   functions inlined on the way there (inl, a number of Program.inlines;
   0: none). */
typedef struct LineEntry {
    uint32_t pc;
    uint32_t file;
    uint32_t line;
    uint32_t col;
    uint32_t inl;
} LineEntry;

/* A function whose code was inlined into another's: its name, where it was
   called from -- line 0 where it was called in tail position, taking the
   place of the function it was called from, as a tail call's frame does --
   and the inlined function that call is in itself (parent, a number below
   this one's; 0: none). Numbered from 1. */
typedef struct Inlined {
    char *name;
    uint32_t file;
    uint32_t line;
    uint32_t col;
    uint32_t parent;
} Inlined;

/* the kinds of a constant, as a bytecode file numbers them */
enum ConstKind { CONST_INT = 0, CONST_WORD = 1, CONST_REAL = 2, CONST_STRING = 3, CONST_CHAR = 4,
                 CONST_INT64 = 5, CONST_WORD64 = 6, CONST__COUNT };

typedef struct Program {
    uint32_t nconsts;
    Value *consts;
    uint8_t *const_kinds;   /* what the bytecode said each is (CONST_INT ...): a value does not say, and an image must */
    uint32_t nglobals;
    uint32_t nfuncs;
    Function *funcs;
    uint32_t code_len;
    uint8_t *code;
    size_t code_range;      /* 0, or the length of the address range that the code has, which never moves in it (program_code_stays) */
    /* debug information: the files the program was compiled from, and the
       position of every instruction, in order of pc */
    uint32_t nfiles;
    char **files;
    uint32_t nlines;
    LineEntry *lines;
    uint32_t ninlines;
    Inlined *inlines;
    /* whether a function of it says UPDATE and not BLACKHOLE: a suspension
       in lazy ML's reading, which a force from inside its own code runs
       again while it runs (D57); the collector pins what such a frame runs
       (gc_pin_running). One that says BLACKHOLE, at its entry as Haskell's
       do, is not run again while it runs */
    int reruns;
    /* whether a function of it says UPDATE or BLACKHOLE: a program with
       suspensions, whose full collections keep a global only where live
       code reaches it (runtime/gc/caf.c; the haskell98 roadmap's D19). No
       program of SML has one but lazy ML's */
    int suspends;
    /* whether it says fiber_spawn: it is then given <fiber start>, the
       function every fiber begins in (vm_isa_after_load) */
    int spawns;
    /* the most parameters a CLOSUREN or ARITY of the code gives a closure,
       and the most arguments a CALLN or TAILCALLN gives (0: none), which
       the check of the code finds (D15 C: the general path's
       functions it needs, vm_isa_after_load) */
    uint32_t apply_amax, apply_nmax;
} Program;
/* The most parameters of such a closure, and arguments of such a call, that
   the check of the code lets by: the general path's functions are as many
   as the one times the other, and the compiler makes neither of more than 8
   (Uncurry.maxArity, lib/compiler/core/workers.sml), what is left of a
   function's parameters being the next closure's. A call by name has no such
   bound. */
#define APPLY_MOST 64
/* and what the lowest word of a SWITCHWORD's table is below, as the compiler
   makes them (MatchComp.keyMax) */
#define SWITCHWORD_MOST (1u << 30)
/* the representations section freed with the program (runtime/loader.c) */
void program_free_meta(Program *p);
int program_code_stays(Program *p);   /* the code does not move from here on, however much is loaded: 0 where the system has no range for it */
void program_code_free(Program *p);

/* What a unit loaded into the program exports (runtime/loader.c,
   load_unit_mem; docs/units.md, Loading): a function or a global another
   unit may name, by the compile it came from (an index of
   VMShared.unit_sessions) and its stamp there, and its number in the program. */
typedef struct UnitExport {
    uint32_t session;
    int32_t stamp;
    uint32_t kind;       /* 0 a function, 1 a global */
    uint32_t index;
} UnitExport;

/* --caf-tables=MODE (runtime/gc/caf.c): auto, the tables where the program
   has suspensions; off, every global a root; on, the tables in any program */
enum { CAF_MODE_AUTO, CAF_MODE_OFF, CAF_MODE_ON };
struct VM;
void caf_reset(struct VM *vm);   /* the tables made again: a unit loaded, an image read */
void caf_free(struct VM *vm);
void caf_stats(struct VM *vm, FILE *out);

/* ---------------------------------------------------------------- machine */

typedef struct Frame {
    uint32_t func;
    uint32_t ret_pc;
    size_t base;     /* stack index of local 0 */
    Obj *closure;    /* NULL for the toplevel */
    /* In runtime/register, the register of the caller's RESULT, which the return
       writes into, or UINT32_MAX where the caller takes the value from the
       stack (docs/plans/jit.md, M7) -- or where the loop's RET is to read it
       from the code at ret_pc: a frame compiled code pushed records none
       (M6), and one made to return to the interpreter says UINT32_MAX. Not
       in an image: made again from the code at ret_pc when one is read
       (runtime/register/interp.c, make_room). */
    uint32_t result;
} Frame;

typedef struct Handler {
    uint32_t pc;
    uint32_t func;   /* its frame's function: runtime/register's, whose frames hold no record (native-frames.md, M4) */
    size_t sp;
    size_t fp;       /* its frame's id (vm_frame_id) */
    /* In runtime/register, the native code of the handler where the frame that
       installed it runs compiled (runtime/register/jit.h); NULL for the interpreter.
       An image does not carry it. */
    const void *native;
} Handler;

/* The --jit options of runtime/register (runtime/register/jit.h, docs/plans/jit.md): the mode;
   --jit-stats; --jit-only=SPEC, which functions alone get code; the
   thresholds of --jit=baseline, in calls of a function and in its work,
   the iterations of its loops and its calls a second time (0: the
   defaults);
   --jit-stress=N, every Nth call into compiled code invalidating it
   instead. */
typedef struct JitOptions {
    int mode;
    int stats;
    int perf_map;            /* --jit-perf-map: /tmp/perf-PID.map, for perf record (M7) */
    const char *dump;        /* --jit-dump=DIR: the code of every function compiled, with its roles, and perf's jitdump (performance M1); NULL: none */
    int profile;             /* --jit-profile: the profiles of tier 1's code, shown by --jit-stats (M8) */
    const char *only;
    uint32_t calls, work;
    uint32_t stress;
    uint32_t tier;           /* --jit-tier=N: the tier functions are compiled at (0: the mode's; M9) */
    uint32_t deopt_stress;   /* --deopt-stress=N: code leaves for the interpreter at every Nth instruction boundary (M11) */
    int region;              /* --jit-region=once|none: less than the system gives the memory of the code, as where a sandbox refuses it (runtime/register/jit.h, JitRegion); 0: what it gives */
    int returns;             /* --jit-returns=jmp|call: how compiled code returns (native-frames.md, M7); 0: the default */
    const char *native;      /* --native[=FILE]: the image of native code to load (jit/aot.c; "" beside the program); NULL: none */
    const char *native_rbc;  /* the program's file, which the image is checked against */
} JitOptions;

/* The program a native executable carries (rune --native -o PROG: lib/native's
   NativeObject, linked by lib/link; runtime/register/README.md, Native
   executables), which its main (runtime/main.c built with RUNE_EMBEDDED)
   runs: its .rbc; the table of its native code, an image's (jit/aot.c)
   without the code; the code, in the executable's text; the slots of the
   helpers and the real constants the code reads, in its bss, which the
   loader fills at start-up, an image's offset slot_base the first of them;
   and the JIT's region (jit_region_init), in its bss too (on Windows a
   section of its own, .jit), so that the JIT's code and the native code
   reach each other by a direct jump. A place is
   the distance from the field that holds it, so that nothing of it is
   relocated when the program is loaded; a size is in bytes. */
typedef struct LinkedProgram {
    int64_t rbc, table, code, slots, region;
    uint64_t rbc_size, table_size, slot_base, region_size;
} LinkedProgram;
/* (the distance is 32 bits and its sign: COFF relocates no more of a word) */
#define LINKED_AT(lp, field) ((const uint8_t *)&(lp)->field + (int32_t)(lp)->field)

#define NUM_BUILTIN_EXNS 8
/* the most arguments a call through a closure hands the general path's
   shared cases in compiled code (VM.apply_args; item 24) */
#define VM_APPLY_ARGS 8
/* the most values a RETN of the register bytecode returns, the first among
   them (VM.rets; mid-proposals M6) */
#define VM_RETS 16

/* Where the next object goes: the state of the thread that allocates, one of
   these a worker (VM); a nursery of a thread's own or
   a buffer it bumps in is this struct and the fast path of vm_alloc, of the
   JIT's ms_alloc, changed together
   (docs/plans/heap-layout.md, M7; D6, D8). It is the room the fast paths
   bump into, from..from+size, of which used is taken: the chunk of the heap
   being filled (runtime/gc/), as far as the heap's size allows, so that an
   allocation leaves the fast path where the chunk is full or a collection
   is due (runtime/heap.c, vm_alloc). */
typedef struct AllocState {
    char *from;      /* the payload of the chunk objects go into */
    size_t size;     /* how far into it they may go */
    size_t used;     /* how much of it is taken */
} AllocState;

typedef struct Chunk Chunk;   /* runtime/gc/gc.h */
/* a range of address space the heap's chunks are slots of, and how many of
   them were ever taken (runtime/gc/nursery.c) */
typedef struct HeapRange { char *base; size_t slots, taken; } HeapRange;
#define HEAP_RANGES 24
/* a piece of the nursery (nursery.c): the bytes of objects in it, once the
   worker that filled it has left it (nursery_settle), and, while an image is
   written, the offset of the first of them */
typedef struct Piece { size_t used; uint64_t base; } Piece;
/* where a run of an image's objects was read to (runtime/gc/chunk.c, heap_read_take) */
typedef struct HeapSeg { uint64_t base; char *at; size_t len; } HeapSeg;
enum { OLD_COPY, OLD_MARK, OLD_IMMIX, OLD_SEGFIT, OLD_COMPACT };   /* the old spaces (runtime/gc/gc.h) */
/* a size class of the segregated old space (runtime/gc/segfit.c): the block
   placement takes cells from and the next of them to look at; its other
   blocks with free cells, from the last sweep */
typedef struct SfClass {
    char *block, *first;   /* the block, and its first cell */
    uint32_t next, cells, size;
    char **list;
    size_t n, cap, at;
} SfClass;
#define SF_CLASSES 64

/* --heap-stack's ways (GcState.heap_stack) */
enum { HEAP_STACK_OFF = 0, HEAP_STACK_ROOTS = 1, HEAP_STACK_ALL = 2 };
/* What the pass in progress has counted (--gc-log, --stats) */
typedef struct GcCounts {
    uint64_t objects;    /* objects copied */
    uint64_t slots;      /* slots of the value stack looked at */
    uint64_t live_slots; /* of them, the ones that were roots (the rest were dead registers) */
    uint64_t frames;     /* waiting frames whose live registers were asked for */
    uint64_t other_roots;
    uint64_t promoted;   /* bytes copied out of the nursery */
    uint64_t cards_dirty;    /* a minor's dirty cards, */
    uint64_t cards_scanned;  /* and the cards of the dirty blocks it looked at */
    uint64_t remembered;     /* large objects scanned whole */
    uint64_t cards_young;    /* dirty cards that held a pointer into the nursery */
    uint64_t fields;         /* fields scanned in dirty cards and remembered objects */
} GcCounts;

/* The collector's own (runtime/gc/), with what one collection keeps for
   itself (GcRun, below): nothing of it is a variable of the file, so every
   VM of a process collects by itself (tests/runtime/state.tsv). The heap is
   a list of chunks of 2 MiB, the one alloc fills last; its size is what a
   semispace was, the bytes of objects it may hold before it is collected,
   and collected into a list of its own (runtime/gc/copy.c). */
typedef struct GrayPart { Obj *of; uint64_t at, end; } GrayPart;   /* the fields [at, end) of an object, which are to be scanned */
typedef struct GcState {
    Chunk *first, *last; /* the heap's chunks, in the order they were filled; last is alloc's */
    size_t closed;       /* the bytes of objects in every chunk but last */
    size_t size;         /* the heap's size: collected when its objects would pass it */
    Chunk *pool;         /* chunks given back by a collection, for the next to take */
    size_t pooled;
    void *hint;          /* where the next chunk of a mapping of its own is asked for (sys_mem_reserve) */
    /* the heap's address space (nursery.c; the concurrent-runtime roadmap's
       D44): its ranges, and the slots of them that are no memory now */
    HeapRange ranges[HEAP_RANGES];
    unsigned nranges;
    char **slots;
    size_t nslots, slots_cap;
    int huge_pages;      /* --huge-pages: the system asked for them where the heap's memory is taken */
    size_t to_used;      /* during a collection: the bytes copied */
    size_t to_boxes;     /* of them, the boxes (old_boxes, once the collection is over) */
    size_t to_used_stock;   /* the census VM's count of to_used by the stock sizes */
    int reloc_ok;        /* heap_relocate */
    /* The nursery (runtime/gc/nursery.c, minor.c;
       docs/plans/garbage-collector-v2.md, M3): its chunk, and the bytes it
       holds, the room of the workers' allocs; none (NULL, 0) makes alloc the
       room of the heap's last chunk */
    Chunk *nursery;
    size_t nursery_size;
    size_t nursery_slots;   /* the slots of the heap's range it has; 0: a mapping of its own */
    /* the pieces it is cut into (D32): each of piece bytes but the last; the
       next to be drawn; and the bytes of objects in those that a worker has
       filled and left */
    Piece *pieces;
    size_t piece, pieces_cap;
    uint32_t npieces, next_piece;
    size_t left_used;
    size_t piece_want;      /* --nursery-piece N; 0: by the workers */
    int old_kind;        /* the old space's (runtime/gc/gc.h, --old-space): OLD_COPY, or OLD_MARK where there is a nursery */
    int compact_always;  /* --gc-compact: every full collection of a non-moving old space compacts it (testing D4) */
    /* the mark-region old space's (runtime/gc/immix.c): the hole placement
       bumps into, in its block; the overflow block's, for an object of more
       than a line that the hole does not take; the blocks with free lines
       and those with none used, from the last sweep */
    char *ix_cursor, *ix_limit, *ix_block, *ix_ocursor, *ix_olimit;
    char **ix_recycle, **ix_free;
    size_t ix_nrecycle, ix_recycle_cap, ix_recycle_at, ix_nfree, ix_free_cap;
    int ix_in_full;      /* a full collection is marking: whole free blocks alone */
    uint64_t ix_evacuated;
    /* the segregated old space's (runtime/gc/segfit.c): the classes, their
       sizes, the class of each size by eights, and the free blocks */
    SfClass sf[SF_CLASSES];
    uint32_t sf_size[SF_CLASSES];
    int sf_nclasses;
    uint8_t *sf_class_of;
    char **sf_free;
    size_t sf_nfree, sf_free_cap;
    char *sf_bump, *sf_bump_limit;   /* the block of no class an image's objects are read into */
    int sf_in_full;
    /* The low-pause collector's cycle (runtime/gc/cycle.c; D7): marking, the
       flag the barrier tests in every engine, compiled code too (masm.c),
       1 from the cycle's start to its end; the
       objects marked whose fields are still to be marked; the bytes it has
       marked, the most it may mark (the heap's at its start), and of what
       it marked the boxes (old_boxes, once it ends) */
    uint64_t marking;
    int cycle_cafs;        /* the cycle keeps its globals by the CAF tables (runtime/gc/caf.c, caf_cycle_begin) */
    Obj **gray;
    size_t ngray, gray_cap;
    /* the same of long objects of which a part is scanned, where several workers mark (runtime/gc/beside.c): both the pool
       from which they take, under the heap's lock; and how many mark */
    GrayPart *gray_parts;
    size_t ngray_parts, gray_parts_cap;
    struct Fiber **gray_fibers;    /* and fibers that were reached, whose stacks are still to be walked, or have been since by who needed them (runtime/gc/fibers.c) */
    size_t ngray_fibers, gray_fibers_cap;
    int nbeside;
    uint64_t beside, parts;    /* the bytes marked beside the fibers, and in how many parts */
    size_t cycle_marked, cycle_work, cycle_boxes;
    size_t cycle_due;      /* what was left to mark as cycle_rate was made */
    size_t cycle_walked;   /* of several workers: the bytes of the stacks that were walked beside the marking, which cycle_work has too */
    double cycle_rate;     /* the bytes a slice marks for every byte allocated since the last (cycle.c) */
    size_t slice_every;    /* the bytes allocated between two slices, less where they fall behind */
    uint64_t cycle_alloc;  /* the bytes the program had allocated at the last minor collection */
    Obj *gray_part;        /* an object of many fields scanned in part, from field gray_at */
    uint64_t gray_at;
    uint64_t cycles, slices;
    int stress_cycles;     /* --gc-stress-cycles: --gc-stress's collection a minor one, which begins a cycle where none marks, each slice marking little */
    int stress_full;       /* --gc-stress-full: --gc-stress's collection a full one */
    int full_wanted;       /* vm_collect's: a full collection, not a cycle's end alone */
    int cycle_wanted;      /* cycle_for_fibers': a cycle, however little the heap holds */
    size_t nursery_min, nursery_max;   /* the nursery's bounds (D2): after a full collection it is half the heap's room, within these; nursery_max 0: fixed */
    /* The large-object space (runtime/gc/los.c): objects of los_min bytes
       or more, in its chunks; its bytes count with the old space's; those
       with fields made since the last minor collection, and a full
       collection's to scan */
    Chunk *los;
    size_t los_min, los_bytes;
    Obj **born;
    size_t nborn, born_cap;
    Obj **queue;
    size_t nqueue, queue_cap;
    uint64_t minors, fulls, promoted, large_objects, large_bytes;
    size_t promoted_last;   /* the bytes the last minor collection promoted (heap.c, full_cheaper) */
    size_t old_boxes;    /* the old space's bytes that are boxes (heap_boxes) */
    /* --heap-stack (runtime/gc/copy.c, grown's callers): what of the stack
       the heap's sizing counts as live data beside the heap's -- nothing
       (HEAP_STACK_OFF, the default), the slots the last walk of the whole
       stack found roots (HEAP_STACK_ROOTS, stack_root_bytes), or every
       slot (HEAP_STACK_ALL) -- so that a run whose full collections each
       take a deep stack makes fewer of them, for a larger heap */
    int heap_stack;
    uint32_t fulls_chosen;   /* the full collections made in place of a minor one since the last minor one (heap.c, full_cheaper) */
    HeapSeg *segs;       /* an image read back, until heap_relocate */
    size_t nsegs, segs_cap;
    uint8_t *begins;     /* and where in it an object begins: a bit for each 8 bytes */
} GcState;

enum { PROCESSORS_CORES = -1, PROCESSORS_MAX = 1 << 20 };   /* VMShared.processors */

/* What one collection keeps for itself, from its beginning to its end or
   from one to the next only as room (runtime/gc/): one a VM, whose
   collections are one at a time. */
typedef struct CafFast { uint32_t nfuncs; const uint32_t *scc; const uint64_t *sccepoch; uint64_t epoch; } CafFast;
/* the room of a walk of a function's code (isa_caf_walk, runtime/gc/gc.h) */
typedef struct CafRoom { uint8_t *seen; uint32_t *work; uint32_t room; } CafRoom;
typedef struct GcRun {
    CafFast caf_fast;           /* what the collector's loop asks of the CAF tables (runtime/gc/gc.h, caf_code_due) */
    CafRoom caf_room;
    /* The frames' closures set aside until the rest is marked (caf_frames,
       caf_back, caf_late), of every stack the collection takes: those of
       the stack that is walked from aside_from on, those not yet taken from
       aside_late on. And the closures of the frames below a slot of a
       stack (aside_below, of the one that is walked) set aside by its
       summary's bits, not in the list (StackSeen.aside): below, a stack
       each. caf_begin to caf_end */
    struct CafAside *aside;
    size_t naside, capaside, aside_from, aside_late, aside_below;
    struct CafBelow *below;
    size_t nbelow, capbelow, below_late;
    /* the frames caf_frames walked, and where their slots begin, for
       gc_stack_roots's walk after it in the same collection (once) */
    struct FrameRef *reuse_f;
    size_t reuse_n, reuse_from;
    int reuse_on;
    struct Compact *compaction; /* runtime/gc/compact.c's, for its visitors */
    struct Share *share;        /* runtime/gc/share.c's, for its visitors */
} GcRun;

/* The general path of a call through a closure, counted
   (runtime/register/isa_regs.c, reg_apply): its uses, saturated, partial,
   over-applied and of a partial application, always; and, where
   RUNE_APPLY_STATS asks (stats 1, or 2 for the sites too), those of
   compiled code (jit/emit.c): a partial application made, one entered with
   the arguments it wants by a call and by a tail call, a closure of one
   over-applied through its stub by a call and by a tail call, and a
   partial application made of one given fewer than it wants. */
typedef struct ApplyCounts {
    uint64_t general[4], fast[6];
    int stats;
    struct ApplySite *sites;   /* of the general path, by site (a table of APPLY_SITES); NULL before the first */
} ApplyCounts;

/* What runs a VM that is one of several in its process (runtime/copies.c),
   told on the VM's own thread: ready, the VM made and its program loaded,
   before its first instruction; and over, its run over -- ended in order
   with status, the VM whole, or stopped where it was, by an error, the VM
   as the error found it -- in place of the process's end. over does not
   return: it ends the thread. */
typedef struct VMHost {
    void (*ready)(struct VMHost *host, struct VM *vm);
    void (*over)(struct VMHost *host, struct VM *vm, int status, int ended);
} VMHost;

/* ------------------------------------------- the state, in three (concurrent-runtime M5)

   What the runtime keeps of a program is in three structs, by who owns it:

   - VM, a WORKER's: what one thread that runs the program's code changes at
     every instruction -- where its next object goes, its counts, the word
     its polls read, the scratch of its calls into C -- with the state of
     the fiber it runs and copies of what it reads of the shared part. It is
     the context compiled code has in its pinned register, and what every
     function of the runtime is given: from it the other two are reached.
   - Fiber, a line of control's: its stack and where it stands in it, its
     handlers, the watermark, the interrupt's mask, what the collector
     remembers of its stack; and how it waits (runtime/fiber.h).
   - VMShared, the program's: its code and constants, its globals, the heap
     and the collector's state, the open files, the JIT's tables, the
     options.

   There is one worker today, which runs the program's fibers in turn; a
   program that spawns none has the one it begins with.

   A field is written vm->shared->NAME or vm->fiber->NAME; the names that
   are a word of nothing else in the runtime are kept short by the macros
   after the structs (vm->gc, vm->prog).

   Two things a worker holds that are not its own, each with one list, so
   that what has to be moved or made again is written down once:

   - FIBER_RUNNING: the running fiber's fields that the loops and compiled
     code read at every instruction. They are in the VM while the fiber
     runs and in the Fiber while it waits; a switch moves these and no
     others, and makes stack_room and raw_delta again (vm_room, vm_raw_area).
   - View: copies of what the program's code reads of the shared part. That
     changes only where no worker runs the program's code (a program or a
     unit loaded, an image read, a collection, the JIT's region made), and
     whoever changes it calls vm_view, which makes every worker's copies
     again. --gc-verify holds them to their homes (runtime/gc/check.c). */

/* What the switch moves: the field's type in the VM, the type a fiber that
   waits keeps it in, and its name (fiber_save, fiber_load, runtime/fiber.h).
   A size is kept in 32 bits: the first spawn bounds the stacks of its
   program to what those count (fiber_spawn). runevm-stack's frames are not
   among them: fibers are the register VM's. In the order of the kept
   type, so that a fiber's struct has no room between two. */
#define FIBER_RUNNING(X) \
    X(Value *, Value *, stack) \
    X(Handler *, Handler *, handlers) \
    X(uint64_t *, uint64_t *, raw) \
    X(Value, Value, barrier_word) \
    X(size_t, uint32_t, sp) \
    X(size_t, uint32_t, stack_cap) \
    X(size_t, uint32_t, stack_clean) \
    X(size_t, uint32_t, fp) \
    X(size_t, uint32_t, fp_low) \
    X(uint32_t, uint32_t, func) \
    X(uint32_t, uint32_t, pc) \
    X(size_t, uint32_t, hp) \
    X(size_t, uint32_t, handlers_cap) \
    X(size_t, uint32_t, barrier_at) \
    X(uint32_t, uint32_t, barrier_step) \
    X(size_t, uint32_t, raise_mark) \
    X(int, uint8_t, frames_active)

/* The stack's summary (runtime/gc/copy.c, gc_stack_roots): which slots
   the collections' walks of the stack found roots, a bit a slot, below
   the frame that ran then. The frames below the lowest that has run
   since are as those walks left them, so the next walk takes their
   roots from the bits and decodes only the frames above: a full
   collection does not decode a deep recursion again. */
typedef struct StackSeen {
    uint64_t *roots;
    uint64_t *aside;     /* a bit a slot, the closure of a frame, which the CAF tables take last (caf.c) */
    size_t words;        /* the room of each */
    size_t valid;        /* roots describes the slots [0, valid) */
    size_t aside_valid;  /* and aside the slots [0, aside_valid) */
    size_t low;          /* the frame that ran when they were made, or the lowest watermark since of a
                            minor collection that did not make them again (minor.c) */
    size_t root_bytes;   /* the bytes of the slots the last walk of the whole stack found roots (HEAP_STACK_ROOTS) */
    /* The CAF tables' part (caf.c): the tables of the places where the
       frames below the slot kept_to wait, each with the lowest frame that
       waits there; and the frames from it up, lowest first, each as a walk
       gave it, their tables and the bits of their closures made at the
       next full collection */
    struct KeptTable *kept;
    uint32_t nkept, capkept;
    size_t kept_to;
    struct PendFrame *pend;
    size_t npend, cappend;
} StackSeen;

/* What a full collection keeps while it lasts, of each of several workers that
   do it together (runtime/gc/mark_many.c), and else has once
   (VMShared.gc_run, gc_counts, Fibers.unseen): walker_run and the others
   below (gc.h) say which. met: the places whose CAF table this one has asked
   for (runtime/gc/caf.c), each by a hash and with the collection's number */
typedef struct Walker {
    GcRun run;
    GcCounts counts;
    StackSeen unseen;
    size_t root_slots, all_slots;   /* Fibers' */
    struct { uint64_t key, epoch; } met[64];
} Walker;

/* the most frames a raise records for a REPL's :bt (VM.raise_frames) */
#define RAISE_FRAMES 64

/* The bits of VM.interrupt that are the VM's own, beside the user's (1) and
   the debugger's (2). INTERRUPT_PENDING: something waits in the fiber that
   runs that a poll of its is to raise, and its mask lets it, or that it is to
   wait for there, its mask or not (vm_pending_bit, Fiber.pending). INTERRUPT_TURN: the monitor asks for a turn
   (runtime/monitor.c), of whichever fiber runs, its mask or not; the worker
   clears it as it takes the request (register/isa_regs.c, reg_poll_slow), and
   nothing else does. INTERRUPT_STOP: another worker stops the world, or has
   put an interrupt into the fiber that runs here (runtime/world.h). */
#define INTERRUPT_PENDING 4
#define INTERRUPT_TURN 8
#define INTERRUPT_STOP 16
/* Fiber.pending: the limits passed, a bit each (1 << LIMIT_STACK, 1 <<
   LIMIT_HEAP); the user's interrupt, which another fiber's poll found; one
   for its next poll, an alarm's or, in the fiber that catches the user's, a
   Fiber.interrupt; a Fiber.interrupt in any other, for its next wait; that
   it wrote to the standard output or the standard error more than those are to
   be behind, for which it waits at its next poll (fiber_asked); and that the
   end of its turn was put off until its mask goes, and that the mask has gone
   since (puts_off). Those two are here so that who takes the mask off need ask
   for nothing more than whether anything waits, which the loop and compiled
   code do before they set it themselves (fastprim.h; emit.c) */
enum { PENDING_LIMITS = 3, PENDING_USER = 4, PENDING_POLLS = 8, PENDING_WAITS = 16, PENDING_BEHIND = 32, PENDING_TURN = 64, PENDING_LATE = 128,
       PENDING_INTERRUPT = PENDING_USER | PENDING_POLLS | PENDING_WAITS };

/* A program has as many of these as it has fibers, so what is here is
   counted in bytes: 200, and its stack (docs/runtime.md, Fibers). */
typedef struct Fiber {
#define X(type, kept, name) kept name;
    FIBER_RUNNING(X)
#undef X
    uint8_t state;           /* FIBER_RUNS and the others (runtime/fiber.h) */
    uint8_t permit;          /* its present wait was given value, for which it is yet to park (fiber_wait_unpark); of several
                                workers what runtime/parking.h has it say */
    uint8_t touched;         /* on the list of the stacks a minor collection takes (Fibers.touched) */
    uint8_t rounding;        /* the rounding of reals it left the worker with (VM.rounding) */
    uint8_t stack_lent;      /* the stack may take a reserve past --stack-size: from when it passed that until it is
                                below again, its limit's exception pending or being handled */
    uint8_t timed;           /* what it waits by, the word on top of its stack, is a time (runtime/fiber.c) */
    uint8_t lined;           /* it is a line that it stands in (FiberLine) */
    uint8_t awaited;         /* another has waited for a suspension that it evaluates (runtime/fiber.c, circle) */
    uint8_t goes_under;      /* it stands at a BLACKHOLE that waits for the scheduler's lock: read in a stop (enters_among) */
    uint16_t bound;          /* the thread that runs it and no other does (runtime/fiber.h, BOUND_MAIN); 0: any */
    /* while it is not 0, what is to be raised in it waits (pending, and
       the user's interrupt, VM.interrupt); an image keeps it. 0 or 1, which
       compiled code gives as a bool */
    int interrupt_mask;
    /* What waits to be raised in this fiber, once the mask lets it: the
       exception of a limit it passed (PENDING_LIMITS, below), at its next
       call's poll, which an image keeps; and an interrupt, where it waits
       or, but for PENDING_WAITS, at its next poll. Written by the fiber's own
       worker and by whoever interrupts it, on any (fiber_pends). */
    uint16_t pending;
    /* what is to be done as the fiber comes back from a wait, beside going
       on (runtime/fiber.h, AGAIN_PRIM and the others); 0 while it runs. Next
       to pending, so that one comparison asks after both. */
    uint16_t again;
    int io_errno;            /* errno of the last failed file_open / file_write */
    uint32_t settled;        /* where it waits in files_first: the file that comes next */
    int kept_errno;          /* C's errno as a poll took the worker from it (fiber_turn), which a primitive after that may ask for */
    uint32_t epoch;          /* the last full collection or cycle that reached it (Fibers.epoch) */
    uint64_t serial;         /* which of the program's fibers it is, no other's ever (Fibers.serials) */
    Value object;            /* what names it in the program's heap (runtime/fiber.h); 0 while the first fiber has none */
    Value local;             /* the program's one value a fiber (fiber_local); 0 until it is set */
    Value value;             /* what its park at its present wait returns, where permit says so */
    Value wait;              /* its present wait (fiber_wait), until that is over; unit where it has none */
    StackSeen *seen;         /* the collector's summary of its stack; NULL while it is too short to have one (gc_stack_record) */
    /* where compiled code goes on with it: the landing of the RESULT it waits
       at, where it left the worker in compiled code; NULL where the driver
       is to find that (runtime/register/jit/emit.c, switch_to_next) */
    const void *at;
    struct Fiber *next;      /* (VMShared.fibers) */
    /* `queue`: the next in the run queue or in a line, or of the structs that
       wait for a spawn. `task`: what the scheduler of several workers has of
       it (runtime/scheduler.h), whose first word is a next one too. A fiber
       is in one of all these at most, so the two words are one */
#if defined(__STDC_VERSION__) && __STDC_VERSION__ >= 201112L
    union { struct Fiber *queue; SchedTask task; };
#else
    struct Fiber *queue;
    SchedTask task;
#endif
} Fiber;
/* Fibers that wait for something of the runtime's, first come first
   (fiber_waits_in, runtime/fiber.h) */
typedef struct FiberLine {
    Fiber *first, *last;
    struct IoOp *op;         /* what they all wait for, taken back where the last of them is interrupted; or NULL */
    size_t lock;             /* of a lock of the library's: a handle on it, plus 1 */
    Value owner;             /* and the word of the fiber that has it */
} FiberLine;

#define FIBER_QUANTUM 10000   /* VMShared.quantum, where nothing else is said */
/* The program's fibers and their scheduler (runtime/fiber.c, and the
   collector's part, runtime/gc/fibers.c). The run queue, the counts, the
   structs and records that are free and the stacks that ran are those of a
   program of one worker; several have theirs each (World.queues and Worker,
   runtime/world.h) */
/* What a worker counts of the fibers. Of several each has its own, and the
   program's is their sum (fibers_counted, runtime/fiber.h): a wait that began
   on one and ended on another is one more here and one less there, so that a
   part alone may be below 0 */
typedef struct FiberCounts {
    uint64_t created, ended, switches, waits;   /* (waits: for a suspension, runtime/fiber.c) */
    uint64_t preempted;      /* the switches of them that a poll made (fiber_turn) */
    uint64_t put_off;        /* the ends of a turn that were put off under a mask (puts_off) */
    uint64_t late;           /* those of them that came as the mask went */
    int64_t live;            /* spawned, and neither ended nor collected */
    int64_t nwaiting;        /* what the program waits for from outside: how many operations and times, an alarm among them, and pauses */
    int64_t nlined;          /* the fibers that stand in lines */
} FiberCounts;
typedef struct FiberList {
    Fiber **of;
    size_t n, cap;
} FiberList;
typedef struct Fibers {
    Fiber *first;            /* the one the program begins with, whose struct is the VM's */
    Fiber *head, *tail;      /* the run queue */
    Fiber *idle;             /* structs whose fiber ended, for the next spawn; of several workers those that none has taken for itself, under World.lists */
    size_t nready, nidle;
    /* the fibers whose stacks or values may hold what is young, beside the
       one that runs (fiber_touch); and those a full collection or a cycle
       reached whose stacks it has yet to take */
    FiberList touched, reached;
    uint32_t epoch;          /* the number of the full collection or cycle, an even one: Fiber.epoch says whom it reached, and by one more
                                whose stack somebody walks at this moment while a cycle marks (gc/together.h, stack_claims) */
    int used;                /* a primitive of theirs made a fiber's object: the collector asks after them */
    int bounded;             /* a fiber was spawned: the stacks are bounded (FIBER_RUNNING) */
    FiberCounts n;
    uint64_t serials;        /* the serial of the next that is spawned, less 1; the first fiber has 0. Several workers take SERIALS at a time */
    uint64_t lone_below, lone;   /* the serials below lone_below, but lone, are of fibers that a fork or an image left behind; 0: none is */
    uint64_t collected;      /* never woken, and found so by a full collection */
    uint64_t created_then;   /* created at the last full collection (gc_fibers_sweep) */
    uint64_t serials_then;   /* serials as the last one began, or a cycle (gc_fibers_begin) */
    uint32_t start;          /* <fiber start>'s number, 0 while it is not known (isa_fiber_start) */
    size_t bytes, bytes_due; /* what the spawned ones hold of the C heap, the idle ones too, and where that asks for a full collection, or a cycle */
    size_t root_slots, all_slots;   /* the slots of the stacks that wait, the last full collection's roots among them and all (--heap-stack) */
    struct FiberTime *times; /* records of times that are free */
    struct FiberTime *alarm; /* the program's alarm (posix_alarm), NULL for none, and who set it, NULL once that one has ended */
    Fiber *alarm_of;
    Fiber *catches;          /* the one that the user's interrupt is for: who called rt_interrupt_catch last; NULL before that, and once it has ended */
    StackSeen unseen;        /* the summary of a stack that has none */
    /* the thread that asks for a turn each quantum (runtime/monitor.c), NULL
       where there is none; and that the first spawn has asked for one */
    struct Monitor *monitor;
    int monitored;
    int over;                /* the program ends in order, and what the files had been given by then has gone (files_end) */
    int pollers;             /* a fiber has waited for a poller, which is asked after as one changes (fiber_asks_again) */
    int alone;               /* no other fiber runs for a few stores of this one's (fiber_alone) */
    Fiber *ender;            /* the one that waits for that, or has: no fiber interrupts it (fiber_interrupt) */
    size_t ends;             /* what the first calls as it ends, where it was spawned: a fork's child (fiber_ends); a handle and one more, 0 for none */
    /* --slice=N in a program with native code, which counts no
       instructions: N, the polls to a slice, and how many the running fiber
       has had (fiber_asked); 0 where instructions are counted */
    uint64_t polls, polled;
} Fibers;

/* A worker's copies (above): vm_view makes them, and nothing else writes
   them. In the order of what compiled code reads most, and with no room
   between two (vm_view_stale compares the bytes). */
typedef struct View {
    Value *globals;
    uint8_t *global_set;
    Value *consts;           /* prog.consts, prog.funcs, prog.nfuncs, prog.code */
    Function *funcs;
    const void *jit_calls;
    /* the nursery's room, which the barrier asks of a pointer (gc_barrier,
       and compiled code): where it begins and its bytes, 0 where there is
       no nursery, so that no pointer is in it */
    const char *young_from;
    size_t young_size;
    size_t young_thunks;     /* young_size where, among several workers, BLACKHOLE and UPDATE of a suspension of the nursery want
                                nothing of C's: suspensions have owners, none runs again, and the stores are logged and no more.
                                Else 0, so that no suspension is one of those. view_make alone writes it (runtime.c, which says
                                who has it do so) */
    const uint8_t *code;
    Value ret_word, barrier_stub;
    struct Debugger *dbg;    /* which every raise asks for its raise_mode */
    uint32_t nfuncs;
    int marking;             /* MARKING_*: what a store does with what it overwrites, 0 for nothing */
    int checked;
    int thunks;              /* THUNKS_*: what BLACKHOLE and UPDATE do beside their store, 0 for nothing */
} View;
/* A cycle of the low-pause collector marks, and takes what a store
   overwrites; and several workers have the heap: each keeps that in a log of its own (VM.log). */
/* Of several workers MARKING_LOGS always, and while a cycle marks MARKING_CYCLE
   beside it only where the cycle keeps its globals by the CAF tables: compiled
   code leaves a suspension to C then, whose function goes into the log too
   (gc_shade_code) */
enum { MARKING_CYCLE = 1, MARKING_LOGS = 2 };
/* what a suspension lets go is taken so (View.marking); and the program has suspensions and has spawned a fiber, or has
   several workers, from when on each under evaluation says whose it is (runtime/fiber.c);
   several workers have them, and lazy ML's are among them, which what is in
   line in compiled code does not know (Program.reruns) */
enum { THUNKS_MARKING = 1, THUNKS_OWNED = 2, THUNKS_RERUNS = 4 };
/* A build that measures what the code for several workers costs where there
   is one (docs/testing.md, The standing gate): -DRUNE_SHARES=1, all of it, on every program;
   2, without the claim. */
#ifndef RUNE_SHARES
#define RUNE_SHARES 0
#endif

/* A file the program opened, by its handle (vm_file; runtime/files.c): a
   descriptor of the system, and what waits to be written to it or was read
   ahead from it. */
typedef struct OpenFile {
    int fd;                  /* -1 before it is opened and once it is closed */
    uint8_t mode;            /* its mode of file_open, which an image of the VM carries */
    uint8_t each;            /* when out is written (SYS_OUT_BLOCKS, SYS_OUT_LINES, SYS_OUT_WRITES: sys/sys.h) */
    FILE *c;                 /* C's stdin or stdout, for the standard input and output of a program that may run C of
                                its own (files_share); else NULL */
    char *out;               /* what waits to be written, nout bytes; NULL before the first */
    size_t nout, left;       /* left: how many more a write adds and looks no further, 0 where each one looks */
    char *in;                /* what was read ahead: the bytes from in_at to nin; for a line or a whole file, more than a block */
    size_t in_at, nin, in_room;
    struct FileOps *ops;     /* the writes of a program with fibers that are under way (runtime/files.c); NULL before the first */
    size_t buffer, waiting;  /* the stream's own buffer in the heap, an array of bytes, and the ref of how many of
                                it wait to be written (file_buffer): their handles plus one, 0 for none */
    size_t room;             /* and that of the ref of how many may wait before an output looks */
    char *path;              /* what it was opened by, for an image that a process does not inherit
                                descriptors from (Runtime.save); NULL for the standard streams */
    struct VM *busy;         /* the worker that reads or writes it in C, for which it has given back the scheduler's lock: nobody
                                else looks at the file until that is over (runtime/files.c); NULL: none, as ever in a program of one */
    int writes;              /* it writes */
    uint32_t turn;           /* how often a reader took of what was read ahead, or another's read added to it */
    int64_t fetched;         /* one more than where the last fetch began (fiber_fetch), so that what is still not cached there is read in place; negative: where the next is to begin */
} OpenFile;
#define FILE_BLOCKS 40       /* 8 files in the first block, twice as many in each after it */

struct VMShared;

/* A worker's own part of runtime/register's JIT (runtime/register/jit.h): the
   words that its run writes at every crossing between the interpreter and
   compiled code, apart from what is the program's -- the code, its region,
   the table of calls: VMShared.jit_program -- so that two workers write no
   word both. A world that becomes another (Runtime.restore) keeps it. */
typedef struct JitOwn {
    const void *at;          /* where compiled code is entered next (RUN_NATIVE) */
    /* its cache of return words, which the walk of the frames reads in line
       (JIT_SEEN; NULL while there is none), and the slots written since
       they were last forgotten, each once */
    struct LandingSeen *seen;
    uint32_t *seen_used, nseen_used;
    uint64_t stress_count;   /* --jit-stress: the calls into compiled code */
    uint64_t deopt_count;    /* --deopt-stress: the boundaries passed since the code last left */
    /* --jit-stats */
    uint64_t handed_native;  /* the times the interpreter handed a frame to compiled code, and compiled code one back */
    uint64_t handed_interp;
    uint64_t osr_entries;    /* the times the interpreter went on in a function's code mid-way */
    uint64_t deopts;         /* the times compiled code left mid-way (--deopt-stress) */
    uint64_t walked_landings;   /* the return words of compiled code the walks of the frames looked up in the tables */
    uint64_t *counts;        /* what the code counts of what it does (JitCount); NULL without --jit-stats */
} JitOwn;

typedef struct VM {
    /* First what compiled code reads and writes most, in 128 bytes:
       runtime/register's JIT (and native code) names a field by its
       offset from the VM, and on x86-64 an offset below 128 makes every
       instruction that names it three bytes shorter -- a tenth of the
       code the compiler compiles to was those bytes. The order of the
       rest is nothing's concern. */
    uint64_t instructions;   /* executed so far */
    /* ---- the running fiber's (FIBER_RUNNING), here and below */
    uint32_t pc;
    uint32_t func;           /* the running frame's function (runtime/register) */
    /* the running frame's id (vm_frame_id): the index of its record in
       frames (runevm-stack), the first slot of its registers
       (runtime/register, whose frames are in the value stack:
       native-frames.md, M4) */
    size_t fp;
    /* (made again at a switch) the limit of compiled code's room checks (the
       calls' poll, M6): the address of the end of the stack's clean part
       (stack_clean, below) less a slack (vm_slack), so that a call whose
       frame wants no more than that compares the frame's own base with it
       (native-frames.md, M4); 0 where an interrupt waits (vm_room) */
    uintptr_t stack_room;
    Value *stack;
    size_t sp, stack_cap;
    /* ---- the worker's: where the next object goes, and what it made */
    AllocState alloc;        /* (runtime/gc/) */
    /* where runtime/register's compiled code may allocate up to: the
       address of alloc's room's end, or 0 where every allocation is to go
       to C (--gc-stress); the code keeps alloc's pointer in a register of
       its own, and writes alloc.used back where C can look
       (native-frames.md, M8; vm_alloc_limit) */
    uintptr_t alloc_limit;
    uint64_t bytes_allocated;  /* not size_t: --count prints the same where it is 32 bits */
    uint64_t objects_allocated;
    /* the running fiber's: the stack's watermark (runtime/gc/minor.c;
       docs/plans/garbage-collector-v2.md, D9): no frame below it has run
       since the last minor collection, so its slots hold no young pointer;
       every pop of a frame lowers it to the frame it returns to
       (vm_frame_pop) */
    size_t fp_low;
    /* ---- the other two structs */
    struct VMShared *shared;
    Fiber *fiber;            /* the one that runs */
    Value names;             /* what it leaves in a suspension that it evaluates (thunk_owned), made as it is given the worker (world_runs) */
    View view;               /* the copies of the shared part's */

    /* ---- the running fiber's (FIBER_RUNNING), the rest */
    /* The stack's clean part (docs/plans/performance.md, M6): the slots
       from sp up to here hold unit, or a value written since the last
       collection -- never what a collection left behind -- so that a
       frame made there needs no unit in its registers, every one being
       a root already, nor in its header's closure (runtime/register:
       native-frames.md, M4). Compiled code's room checks claim from it, by
       its end's address less a slack (stack_room); jit_h_grow claims more (unit),
       every collection makes the slots above sp unit and claims
       no further than CLEAN_AHEAD past sp, and an image's stack is clean
       to its sp. It is also the poll of the calls of compiled code: the
       user's interrupt, and the debugger's, make stack_room 0
       (sys_interrupt_catch, vm_poll_soon), so that the next room check
       goes to its slow path, which looks at VM.interrupt. */
    size_t stack_clean;
    /* The raw area of native code's frames (ir-and-optimization D27 B): as
       many words as the stack has values, which the collector never reads.
       A frame at base b keeps the bits of the reals live across its calls
       in the words from b on, no more of them than it has slots, so that
       those of the frames above it lie past them, and what a frame leaves
       there is nobody's: no value was ever in it, nor is it in the stack,
       whose clean part it would break. Code reads and writes them at the
       area's distance from the stack, in bytes, added to its frame's base,
       made anew wherever either moves (vm_raw_area). NULL, and 0, until
       native code with such slots is loaded (register/jit/aot.c). */
    uint64_t *raw;
    uintptr_t raw_delta;     /* (made again at a switch) */
    int frames_active;       /* 1 once the toplevel frame exists */
    Handler *handlers;
    size_t hp, handlers_cap;
    /* The raises that leave the code a REPL runs, for its :bt (the REPL
       roadmap's D22, its first stage): the number of handlers there were
       when the REPL marked its own (rt_raise_mark), 0 for none, which every
       raise asks; one that takes that handler records the frames it leaves
       (VM.raise_frames). An image keeps none of it. */
    size_t raise_mark;
    /* runtime/register's watermark by a return barrier (native-frames.md,
       M5; runtime/register/isa_regs.c): the base of the frame at the
       watermark, whose return word is the word of the barrier's stub in
       the JIT's region (VMShared.barrier_stub; 0: no frame's); that frame's
       own return word; and the frames a return through it lowers the
       watermark by, doubling from 1 after a collection */
    size_t barrier_at;
    Value barrier_word;
    uint32_t barrier_step;

    /* ---- the worker's: the word its polls read */
    /* The user's interrupt (docs/runtime.md, Interrupts; the incremental
       roadmap's D11): interrupt is 1 from when the handler that
       rt_interrupt_catch installed ran (sys_interrupt_catch) until a poll
       takes it -- a jump back or a call, in either loop and in compiled
       code -- and raises VMShared.interrupt_exn there (vm_interrupt) or,
       where another fiber than the one that asked for it runs
       (Fibers.catches), gives it to that one (fiber_interrupt_found); while
       the fiber's interrupt_mask is not 0, its polls leave it waiting. An
       image keeps the exception and the mask, and its world catches the
       interrupt again. */
    volatile int interrupt;   /* bit 1 the user's; bit 2 the debugger's (runtime/debug.c), which compiled code leaves at; INTERRUPT_PENDING, INTERRUPT_TURN; written by vm_interrupt_bits */

    /* ---- the worker's: the scratch of a call into C, and compiled code's */
    /* runtime/register's JIT (M6): the registers live at the instruction
       compiled code made the VM exact at (a sync, before a call into C),
       and its frame's record. Where that frame is the one that runs, a
       collection takes its registers as it takes those of a frame that
       waits for a call -- a dead one is no root -- since compiled code
       does not fill a frame's registers with unit and one it has not
       written yet may hold what an earlier frame there wrote. The driver
       forgets it whenever compiled code hands back (jit_run). */
    uint64_t top_live;
    const void *top_frame;   /* the address of that frame's registers (native-frames.md, M4) */
    /* a value the interpreter hands to compiled code's landing with the VM
       (the enter stub takes it into the result's register; native-frames.md,
       M4) */
    Value ret_value;
    /* --gc-verify and --gc-stress, runtime/register's code (M7): the collections and the
       frame's record at its last sync, which the reload after the call
       into C compares (masm.c, ms_reload) */
    size_t verify_gc;
    const void *verify_frame;   /* the address of the frame's registers there (native-frames.md, M4) */
    /* the frames vm_frames_from gives, walked into a buffer of the VM's (native-frames.md, M3) */
    struct FrameRef *frame_buf;
    size_t frame_buf_cap;
    uint64_t jit_fspill[32]; /* tier 2's reals in their homes, raw, across the helper that boxes one: a cell for each of the machine's registers, by its number (jit/masm.c) */
    uint64_t jit_gspill[32]; /* and its general homes, an int's or a word's 64 bits among them, and the number being boxed where it is in no home */
    /* The return area (docs/bytecode.md, Calls; mid-proposals M6, D6 E):
       the values after the first that a RETN of the register bytecode
       returns, at 1 to n - 1, which a RESULTX after its caller's RESULT
       reads; the area results-in-globals' values go through on the register
       target, where they went through globals. A value stays until another
       RETN writes its place, and a caller may read a place that the RETN
       before did not write (a datatype's constructor of fewer fields than
       another's), so the places are roots, as the globals were, unit when
       the VM begins and when an image is restored (no RESULTX waits across
       a primitive, so no switch comes between a RETN and its RESULTXs:
       they are the worker's, and no fiber keeps them). */
    Value rets[VM_RETS];
    /* The arguments' words that a call through a closure in compiled code
       hands the general path's cases shared by every call of as many (the
       haskell98 roadmap's item 24; register/jit/emit.c, apply_shared):
       read at once by code that calls nothing and collects nothing, so no
       root. */
    Value apply_args[VM_APPLY_ARGS];
    /* an equality's pairs of the length escape, their fields past the first
       LEN_ESCAPE, which the walk takes when nothing else waits (runtime.c) */
    struct EqTail *eq_tails;
    size_t eq_ntails, eq_tails_cap;
    /* a callback from C, which runs on this thread's stack to its end: no
       switch while there is one (callback_depth) */
    struct CallbackScope *callback_scope; /* bounded foreign callback delimiter */
    size_t callback_frame; /* frame whose RET returns to the delimiter */
    Value callback_result;
    unsigned callback_depth;
    int telling;             /* the fatal errors being told (vm_fatal) */
    /* the context of the operations that this worker's fibers wait for
       (runtime/io_ops.h), NULL until it is asked for (fiber_io); a signal's
       handler reads it */
    struct Io *io;
    int64_t turns;           /* until the context is looked at while fibers are ready */
    int coming;              /* a primitive is called again (comes_back), and the operation that it is to find */
    struct IoOp *answer;

    /* ---- the worker's: its counts */
    size_t gc_stress;        /* --gc-stress N: collect before every Nth allocation; 0 = off (set aside where the runtime begins) */
    /* The boxes of the representation -- a real with no immediate, an int
       or a word past 63 bits under RUNE_INT64 -- are counted apart: they
       are the layout's, not the program's, and where one is made is the
       engine's (tier 2 boxes a real when a safepoint wants its word, the
       loop when it is produced), so --count leaves them out and stays the
       same on every engine and under every layout; --stats reports them. */
    uint64_t boxes_allocated;
    uint64_t box_bytes_allocated;
    uint64_t barrier_runs;   /* the returns through the return barrier (--jit-stats) */
    size_t intinf_gmp_live, intinf_gmp_peak;   /* GMP's memory (runtime/intinf.c) */
    uint64_t intinf_gmp_allocated, intinf_gmp_allocations, intinf_gmp_calls;
    ApplyCounts apply;
    /* ---- the worker's: of its alloc, what compiled code does not read */
    size_t young_boxes;      /* the bytes of the boxes alloc took since the last collection (heap_boxes) */
    size_t alloc_room;       /* the bytes alloc has: alloc.size, or more while a slice point comes first (gc/cycle.c, slice_point) */
    uint32_t piece;          /* the piece of the nursery it is, from 1; 0: none (gc/nursery.c) */
    size_t slice_from;       /* alloc.used at the last slice point or minor collection */
#ifdef RUNE_CENSUS
    size_t census_used_stock;  /* alloc.used as the stock VM would count it (8-byte headers): the collector's trigger */
#endif
    /* ---- the worker's: what its run writes of the JIT's */
    JitOwn jit_own;

    /* ---- the worker's, of the fiber it runs */
    StackSeen *seen;         /* the collector's summary of the running fiber's stack (Fiber.seen, or Fibers.unseen) */
    int rounding;            /* the rounding of reals as the machine's register has it (vm_rounding): Real's rounding
                                mode is a fiber's own (D54), and a switch sets it where the two differ */
    uint64_t slice_end;      /* --slice=N: the count of instructions from which a poll gives the worker to the next
                                fiber (runtime/fiber.h, fiber_turn); UINT64_MAX while no poll is to */
    /* the frames the last raise to the REPL's handler left (VM.raise_mark),
       innermost first, by function and pc (rt_raise_trace) */
    uint32_t raise_n;
    struct { uint32_t func, pc; } raise_frames[RAISE_FRAMES];

    struct VM *next_worker;  /* (FOR_WORKERS) */
    struct Events *events;   /* where it writes what happens in it (runtime/events.h); NULL without --events */
    struct Worker *own;      /* what a worker among several has of its own (runtime/world.h); NULL where it is the only one */

    /* ---- native code made for fibers (register/jit/aot.c): where it goes
       on with the running fiber, and the pc its frame has there, should the
       C it has called give the worker to another (fiber_leaves, which makes
       it Fiber.at); NULL while no such call is under way */
    const void *landing;
    uint32_t landing_pc;
    uint32_t enters;         /* the function that vm_enter_slow found for an ENTER without a claim (ENTER_RUNS, of several workers) */

    /* ---- the log of a worker among several (gc/cycle.c, gc_shade_old): the pointers that its stores took out of
       objects outside the nursery, the first log_used of log; full at LOG_WORDS. A cycle that marks reads it in the next stop,
       and a full one is put by for that (Worker.handed); where none does it begins again. An immediate in it is the number of a
       function whose code runs from there on (gc_shade_code) */
    uint64_t log_used;
#define LOG_WORDS 256
    Value log[LOG_WORDS];

    /* ---- runevm-stack's, which runs no fibers */
    Frame *frames;
    size_t frames_cap;

    /* ---- the worker's, while it takes part in a collection by several, and of a VM that stacks are
       walked in there (runtime/gc/collectors.h); and, in a full one, what it keeps of it for itself. Else NULL */
    struct Collector *collector;
    Walker *walker;
} VM;

typedef struct VMShared {
    VM *workers;             /* every worker of the program's (FOR_WORKERS), the first the one it began with */
    struct World *world;     /* what they have between them (runtime/world.h); NULL where there is one */
    Fiber *fibers;           /* and every fiber, running or not, each with a stack that may hold
                                addresses of the JIT's code (reg_stacks_each), and the structs that wait for one */
    Fibers sched;
    StackSeen first_seen;    /* the first fiber's Fiber.seen */

    /* ---- the program */
    Program prog;
    Value *globals;          /* (each worker's View has these, and all below that View names) */
    uint8_t *global_set;
    /* Which program this is: a new number each time one is read, from a
       .rbc or from an image (program_epoch), and the same while units are
       appended to it -- what tells the JIT a program that grew from one
       that became another (runtime/register/jit.c, jit_grow) */
    uint64_t prog_epoch;
    /* The constants a minor collection has taken as roots, from 0: they
       never change, so those below it point into the old space and are not
       taken again (runtime/gc/gc.h, MINOR_ROOTS); a unit loaded adds above
       it. The globals' own mark is global_set: 1 written since the last
       minor collection, which every engine's SETGLOBAL stores, 2 taken since,
       0 never written. */
    uint32_t consts_minor;
    /* The units loaded into the program (runtime/loader.c, load_unit_mem;
       docs/units.md, Loading): the compiles they came from, what they
       export, found by a table of their hashes (an index of unit_exports
       plus one, 0 for none; unit_slots a power of 2), and the function the
       top level of a unit loaded last goes to (UINT32_MAX until one is
       loaded). An image carries them all but the table, which is made
       again. The last, for rt_link_error, is why the last load failed. */
    char **unit_sessions;
    uint32_t nunit_sessions;
    UnitExport *unit_exports;
    uint32_t nunit_exports, unit_exports_cap;
    uint32_t *unit_table;
    uint32_t unit_slots;
    uint32_t unit_return;
    char unit_error[256];
    /* D15 C (runtime/register/isa_regs.c, reg_apply): the functions of the
       general path of a call, which the loader adds to a program with an
       n-ary call or closure, found by their names: <apply return>, which
       returns its argument, and <apply K R>, which applies a closure of K
       parameters to K arguments and what that returns to R more. A table by
       name, made again when the program has another number of functions. */
    uint32_t *apply_stubs;   /* apply_kmax * apply_rmax, row k - 1; UINT32_MAX for none */
    uint32_t apply_kmax, apply_rmax, apply_return, apply_nfuncs;
    /* A native executable's own program (LinkedProgram, above), which jit/aot.c
       places in place of an image; NULL for none. */
    const LinkedProgram *linked;

    /* ---- the roots held by value, here and nowhere else, and C's handles */
    Obj *builtin_exns[NUM_BUILTIN_EXNS];
    /* the built-in exceptions as raised, each its constructor applied to
       unit: made once as a program begins and when an image is read
       (vm_builtin_packets), so that a primitive that raises one allocates
       nothing -- Size where the heap has no room (vm_raise_builtin). An
       exception is immutable and no equality type, so one serves every
       raise. Roots; no image keeps them. */
    Obj *builtin_packets[NUM_BUILTIN_EXNS];
    /* Loop, the exception ENTER raises of a suspension under evaluation (a
       loop: docs/bytecode.md, ENTER; the haskell98 roadmap's D12 and ruling
       58), which rhc's top level takes for NonTermination: a constructor of
       the VM's own, of no SML name, made at the first loop (vm_raise_loop)
       and a root from then on; no image keeps it */
    Obj *loop_exn;
    Obj *real_boxes[REAL_BOXES];   /* the boxes of the reals that have no immediate and are everywhere
                                      (value.h): made as the VM starts, roots, in an image */
    Obj *interrupt_exn;      /* what an interrupt raises, the user's or another's; NULL until the program says it (rt_interrupt_catch, fiber_interrupt) */
    /* The limits a program catches (docs/runtime.md, Limits a program
       catches; the lifting-limits roadmap's M7, D6 C): the stack's
       (LIMIT_STACK, --stack-size) and a soft heap limit of its own
       (LIMIT_HEAP, heap_soft bytes live after a full collection), each
       armed by the program's call with the exception to raise
       (rt_limit_stack, rt_limit_heap) and disarmed when it is passed, its
       exception then pending in the fiber that passed it
       (Fiber.pending). limit_exn are roots; an image keeps them, the
       bits and heap_soft. */
    Obj *limit_exn[2];
    int limit_armed;
    size_t heap_soft;
    /* The values that C holds across a collection (docs/plans/heap-layout.md,
       D9 and M8): a handle is an index here, the table is a root, and what a
       handle names is found again after the object moved. The free entries
       are a list through the table (each holds the next one's number as an
       immediate; handles_free is the first's, plus one, 0 for none). An
       image has no handles: they are a process's. Shared, since what holds
       one is: the debugger's hook, a callback's closure. */
    Value *handles;
    size_t nhandles, handles_cap, handles_free;

    /* ---- the heap's and the collector's */
    GcState gc;
    GcRun gc_run;            /* the one collection's */
    size_t gc_count;
    size_t live_last;        /* bytes the last collection kept, and the one before it: */
    size_t live_before;      /* vm_gc guesses from them whether the heap must grow */
    int64_t gc_user_us;      /* processor time spent collecting, in microseconds */
    int64_t gc_sys_us;
    int64_t gc_longest_us;   /* the longest of the collections, both times together (--stats): what the program waited at once */
    /* What --gc-log and RUNE_MEMSTAT report (runtime/heap.c; docs/runtime.md):
       the log, the calls of vm_gc, the monotonic time of every collection in
       all and of the longest, and what the pass in progress has counted */
    FILE *gc_log;
    FILE *events_file;       /* --events, whose times are from events_from (runtime/events.h) */
    int64_t events_from;
    int64_t gc_log_t0;       /* sys_clock_ns when the log was opened */
    uint64_t gc_calls;
    int64_t gc_ns;
    int64_t gc_longest_ns;
    GcCounts gc_counts;
    uint64_t copied;         /* bytes every collection copied, in all (--stats) */
    size_t max_live;         /* the most a collection kept (--stats) */
    /* a full collection's objects of the length escape (value.h), scanned
       apart (gc_queue_huge) */
    Obj **gc_huge;
    size_t gc_nhuge, gc_huge_cap;
    /* Which registers of function FUNC are live while a frame of it waits
       for the call that returns to RET_PC (bit r for register r), for the
       collector's roots (heap.c). NULL where the engine does not say, and
       every slot of the stack is a root: the stack bytecode. frame_more
       gives, of a function of more than 64, the words for the others, 64 to
       each, NULL where they are not known and all live. */
    uint64_t (*frame_live)(struct VM *vm, uint32_t func, uint32_t ret_pc);
    const uint64_t *(*frame_more)(struct VM *vm, uint32_t func, uint32_t ret_pc);
    /* CAF tables (runtime/gc/caf.c): made at the first full collection of a
       program with suspensions, NULL before; and --caf-tables's mode */
    struct CafTables *caf;
    int caf_mode;
    /* a primitive of the address family ran (runtime/address_prim.h): the
       heap may hold native addresses, which no image carries, so save,
       restore and fork refuse from then on (image.c) */
    int addresses_used;
#ifdef RUNE_BARRIER_CARDS
    uint8_t *jit_cards;      /* the measuring barrier's table, where compiled code finds it (value.h, BARRIER) */
#endif

    /* ---- the JIT's: its state and what of its region the frames hold */
    JitOptions jit;          /* the --jit options, runtime/register's (runtime/register/jit.h); all 0 in runevm-stack */
    /* the state of its JIT (runtime/register/jit.h; NULL until its first
       function is asked for, and always in runevm-stack), kept where an
       image takes the VM's place (vm_become) */
    struct JitProgram *jit_program;
    const void *jit_calls;   /* the table of where calls go (CallInfo, register/jit.h; M6) */
    /* where compiled code's RET goes for a caller that is not compiled code
       (performance M6), the interpreter's return stub, which ret_word names
       in a frame's header (native-frames.md, M4); NULL until the JIT's
       region is made, and in every other VM */
    const void *ret_tramp;
    /* the return word the interpreter and the runtime give a frame they
       push (native-frames.md, M4): ret_tramp's address once there is one
       (an odd number: an immediate to the collector), else an immediate of
       their own */
    Value ret_word;
    Value barrier_stub;      /* the word of the return barrier's stub in the JIT's region, 0 while there is none (VM.barrier_at) */

    /* ---- the options */
    size_t stack_limit;      /* the most bytes the value stack, the frames or the handlers may take (--stack-size): a runaway recursion stops here, not at the machine's memory */
    size_t heap_limit;       /* the most bytes of objects the heap may hold (--heap-limit); 0 = unlimited */
    unsigned heap_fill;      /* --heap-fill P: the heap grows until at most P% of it is in use
                                after a collection; 50 unless the option says otherwise */
    size_t equality_work;    /* comparison steps; 0 = no limit (the default) */
    size_t intinf_max_bits, intinf_gmp_memory; /* zero selects finite defaults */
    int intinf_mode, intinf_stats; /* resolved from this VM, never from an image */
    int processors;          /* what Runtime.processors says: 0 until it is asked, which reads the machine
                                (runtime/topology.h); PROCESSORS_CORES the same, a core counting once;
                                else the number, read or --processors' */
    int checked;             /* --checked: DECON tests its tag (decision D14), for the test suites */
    int gc_verify;           /* --gc-verify: the heap checked before and after every collection (runtime/gc/check.c) */
    struct Snapshot *snapshot;    /* --gc-verify: what the cycle that marks is to mark at least (gc/check.c) */
    struct LogsSeen *logs_seen;   /* and, of several workers, what the old objects held as the last one ended */
    int trace;
    int stats;
    int count;               /* --count: report the deterministic counters at exit */
    int emulate_fork;        /* --emulate-fork: fork as Windows must, by a second VM (runtime/image.c) */
    /* --slice=N, the deterministic schedule: the program's fibers take turns by
       their count of instructions alone, N to a slice, or, where N is 0, as
       they give way themselves */
    int sliced;
    uint64_t slice;
    int64_t quantum;         /* else the microseconds between two requests of the monitor's for a turn; 0: none (--quantum=N) */
    const char *io_name;     /* --io: the backend that operations that wait are to have; NULL: the first there is */
    /* --check-bytecode: a linked program's bytecode checked as a file's is
       (load_program_mem), and what the check finds of any program held to
       what is read of a trusted one */
    int check_bytecode;

    /* ---- the process's, as the program sees it */
    int argc;
    char **argv;             /* arguments after the bytecode file */
    const char *progname;
    int owns_args;           /* argv and progname were read from an image (runtime/image.c) */
    /* The open files by handle (vm_file): 0 stdin, 1 stdout, 2 stderr (never
       closed); handles are never reused. In blocks, each twice the one
       before, that stay where they are once made, so that a worker uses a
       file while another opens one. */
    OpenFile *files[FILE_BLOCKS];
    size_t nfiles;           /* the handles given */
    size_t nheld;            /* the handles of vm_hold */
    size_t uncaught;         /* the closure an uncaught exception leaves to be run (rt_uncaught): its handle
                                plus one, 0 for none */
    struct Foreign *foreign; /* process-local native resources; never part of an image */
    struct VM *foreign_by;   /* of several workers the one that has foreign code's lock, or had it last: a callback on its thread is of its program (foreign.c, OWNS) */
    struct IoHub *io_hub;    /* what the workers' contexts share (VM.io), with the first of them */
    int (*callback_loop)(struct VM *); /* process-local engine entry, never serialized */
    struct SysShm *shm;      /* the files mapped by OS primitives' shm_map, by number (runtime/sys/sys.h); NULL before the first */
    /* The debugger (the REPL roadmap's D22, M12; runtime/debug.c): NULL
       until the REPL asks for it */
    struct Debugger *dbg;
    VMHost *host;            /* NULL where the process is this VM's: its end the process's (vm_stop) */
    int native_code;         /* the native code that was loaded (register/jit/aot.c, nat_load): NATIVE_CODE_* */
} VMShared;
/* none; of a program that spawns no fiber, whose calls into C may not give
   the worker to another; and made for fibers, whose may */
enum { NATIVE_CODE_NONE = 0, NATIVE_CODE_PLAIN = 1, NATIVE_CODE_FIBERS = 2 };

/* The names of the other two structs that are a word of nothing else in the
   runtime, kept short: vm->gc is the shared part's. One that compiled code
   names is none of them, since it is then a member's name in offsetof too
   (OFF, SHARED_OFF and FIBER_OFF of register/jit/masm.h). */
#define prog             shared->prog
#define prog_epoch       shared->prog_epoch
#define consts_minor     shared->consts_minor
#define unit_sessions    shared->unit_sessions
#define nunit_sessions   shared->nunit_sessions
#define unit_exports     shared->unit_exports
#define nunit_exports    shared->nunit_exports
#define unit_exports_cap shared->unit_exports_cap
#define unit_table       shared->unit_table
#define unit_slots       shared->unit_slots
#define unit_return      shared->unit_return
#define unit_error       shared->unit_error
#define apply_stubs      shared->apply_stubs
#define apply_kmax       shared->apply_kmax
#define apply_rmax       shared->apply_rmax
#define apply_return     shared->apply_return
#define apply_nfuncs     shared->apply_nfuncs
#define builtin_packets  shared->builtin_packets
#define loop_exn         shared->loop_exn
#define interrupt_exn    shared->interrupt_exn
#define limit_exn        shared->limit_exn
#define limit_armed      shared->limit_armed
#define gc               shared->gc
#define gc_run           shared->gc_run
#define live_last        shared->live_last
#define live_before      shared->live_before
#define gc_user_us       shared->gc_user_us
#define gc_sys_us        shared->gc_sys_us
#define gc_longest_us    shared->gc_longest_us
#define gc_log_t0        shared->gc_log_t0
#define gc_calls         shared->gc_calls
#define gc_ns            shared->gc_ns
#define gc_longest_ns    shared->gc_longest_ns
#define gc_counts        shared->gc_counts
#define max_live         shared->max_live
#define gc_huge          shared->gc_huge
#define gc_nhuge         shared->gc_nhuge
#define gc_huge_cap      shared->gc_huge_cap
#define addresses_used   shared->addresses_used
#define progname         shared->progname
#define owns_args        shared->owns_args
#define callback_loop    shared->callback_loop

/* A VM made: a worker with the shared part and the fiber of its own that a
   program begins with, zero but for the pointers between them; NULL with no
   memory. One piece of memory, which free gives back. */
VM *vm_new(void);
/* every worker's View made again: what it copies has changed; the heap's part
   of one (runtime/gc/chunk.c); and whether one is not what it copies */
void vm_view(VM *vm);
void heap_view(const VM *vm, View *view);
int vm_view_stale(const VM *vm);

/* Every worker of the program's: what is each one's own and yet the
   collector's or the statistics' to see -- the roots a worker holds by
   value, the objects its alloc holds, its counts -- is taken through this,
   and so is every worker's View. The list grows at its end, while others go
   through it (world_lone), and nothing ever leaves it. */
#if defined(__GNUC__)
#define NEXT_WORKER(w) __atomic_load_n(&(w)->next_worker, __ATOMIC_ACQUIRE)
#else
#define NEXT_WORKER(w) ((w)->next_worker)
#endif
#define FOR_WORKERS(vm, w) for (VM *w = (vm)->shared->workers; w; w = NEXT_WORKER(w))
/* The workers' counts, summed: what --count, --stats, the collector's log
   and Runtime.stats report, and an image keeps. */
typedef struct Totals {
    uint64_t instructions, bytes, objects;
    uint64_t boxes, box_bytes, barrier_runs;
} Totals;
Totals vm_totals(const VM *vm);

/* Whether p points into the nursery: nothing does where there is none.
   Young and old are told apart by address, not by a bit of the header
   (docs/plans/heap-layout.md, D7), and by the nursery's own room, not by
   that of a worker's alloc, which is a part of it. */
static inline int heap_is_young(const VM *vm, const void *p) {
    return (uintptr_t)p - (uintptr_t)vm->view.young_from < vm->view.young_size;
}
/* The bytes of objects in the heap (boxes too), as the collector counts them:
   the old space's chunks, the large objects and what is in the workers'
   allocs, those that were pieces of the nursery and are full too */
static inline size_t allocs_used(const VM *vm) {
    size_t used = vm->gc.left_used;
    FOR_WORKERS(vm, w) used += w->alloc.used;
    return used;
}
static inline size_t heap_used(const VM *vm) { return vm->gc.closed + vm->gc.los_bytes + allocs_used(vm); }
/* of them, the boxes', which Runtime.stats's live leaves out, as its bytes do */
static inline size_t heap_boxes(const VM *vm) {
    size_t boxes = vm->gc.old_boxes;
    FOR_WORKERS(vm, w) boxes += w->young_boxes;
    return boxes;
}

/* THE BARRIER's body (runtime/value.h, obj_set_field;
   docs/plans/garbage-collector-v2.md, D6, D7): where there is a nursery, a
   pointer into it stored into an object that is not in it marks the card
   of the field (runtime/gc/minor.c, gc_write), so that the next minor
   collection finds it; while a cycle of the low-pause collector marks, the
   value overwritten is marked (the snapshot's barrier); every other store
   is the store alone. And the measuring card mark, in the build that
   measures one. Before the store: *f is the value overwritten. */
void gc_write(Obj *o, Value *f);
void gc_shade_old(VM *vm, Obj *o, Value old);
void gc_shade_code(VM *vm, Obj *o);
void gc_log(VM *vm, Value v);
static inline void gc_barrier(VM *vm, Obj *o, Value *f, Value v) {
#ifdef RUNE_BARRIER_CARDS
    rune_cards[((uintptr_t)f >> CARD_SHIFT) & (CARD_COUNT - 1)] = 1;
#endif
    /* while the low-pause collector's cycle marks: the value overwritten,
       which the snapshot it marks may reach by this field alone, marked;
       of several workers, logged (runtime/gc/cycle.c). Read before the
       store, that of an atomic operation too, though another worker's may
       come between: what the snapshot reached by this field is lost to the
       first who writes, and that one read it here, since nobody stops there */
    if (vm->view.marking) gc_shade_old(vm, o, SHARED_READ(f));
    if (val_is_ptr(v) && heap_is_young(vm, val_ptr(v)) && !heap_is_young(vm, o)) gc_write(o, f);
}
/* THE BARRIER's part for code, while a cycle of the low-pause collector
   keeps the globals by the CAF tables (runtime/gc/caf.c): a suspension
   whose code may run stops being one (BLACKHOLE, UPDATE), its code then
   running in a frame the cycle's snapshot never saw, so the globals that
   code reads are taken now, as marking the suspension would have taken
   them; else the cycle's end makes unit a global the code goes on to read
   (D19's B under --gc low-pause). Every engine's BLACKHOLE and UPDATE come
   here while a cycle marks (the JIT's through SLOW_THUNK). */
static inline int cycle_marks(const VM *vm) { return vm->view.marking && vm->gc.marking; }
static inline void gc_barrier_code(VM *vm, Obj *o) {
    if (vm->view.marking && vm->gc.cycle_cafs) gc_shade_code(vm, o);
}
/* A suspension goes under evaluation (BLACKHOLE): what it captured is let
   go as if each field were overwritten, which the snapshot of the
   low-pause collector's cycle may reach by those fields alone; and the
   globals its code reads taken (gc_barrier_code). Before the header is
   written (obj_blackhole). */
static inline void gc_blackholes(VM *vm, Obj *o) {
    if (vm->view.marking) {
        gc_barrier_code(vm, o);
        uint32_t n = thunk_unevaluated(obj_contag(o)) ? obj_len(o) : 0;
        for (uint32_t i = 1; i < n; i++) gc_shade_old(vm, o, obj_field(o, i));
    }
}
/* BLACKHOLE, and UPDATE with v, of the suspension o, whose code the running
   frame runs: a header write, and the write of an indirection past the
   nursery's barrier; or, where a cycle marks or suspensions have owners
   (View.thunks), what fiber.c does, for which the VM is exact where there are
   several workers: an object may move. */
void vm_blackhole_slow(VM *vm, Obj *o);
void vm_update_slow(VM *vm, Obj *o, Value v);
static inline void vm_blackhole(VM *vm, Obj *o) {
    if (vm->view.thunks) vm_blackhole_slow(vm, o);
    else obj_blackhole(o);
}
static inline void vm_update(VM *vm, Obj *o, Value v) {
    if (vm->view.thunks) { vm_update_slow(vm, o, v); return; }
#ifdef RUNE_BARRIER_CARDS
    obj_become_ind(vm, o, v);
#else
    if (val_is_ptr(v) && heap_is_young(vm, val_ptr(v)) && !heap_is_young(vm, o)) gc_write(o, obj_fields(o));
    obj_is_ind(o, v);
#endif
}
/* ENTER of v, which is no suspension ENTER may run as it is
   (obj_is_unentered, obj_is_free_selector): under evaluation, by this
   fiber, by nobody or by another, which is then waited for; or evaluated
   by another since a FORCE found it a suspension. The VM exact, its pc past
   the ENTER. ENTER_RUNS, its code is to run (lazy ML's); 1, Loop raised;
   PRIM_SWITCHED, another fiber runs; ENTER_VALUE, the value is on the
   stack for the RESULT. Of several workers also ENTER_AGAIN, the instruction
   is to begin again; and with ENTER_RUNS no claim is to be made, and the
   function is VM.enters. (runtime/fiber.c) */
enum { ENTER_RUNS = 0, ENTER_VALUE = 4, ENTER_AGAIN = 5 };
int vm_enter_slow(VM *vm, Value v);
/* the frames above the one named id left by a raise of exn: the suspensions
   whose code they run nobody's (vm_raise, where THUNKS_OWNED). Gives exn,
   which may have moved */
Value vm_thunks_left(VM *vm, size_t id, Value exn);

/* heap.c */
void heap_init(VM *vm, size_t size);   /* a heap of that size (runtime/gc/) */
void heap_nursery(VM *vm, size_t bytes);   /* --nursery: a nursery of bytes before the heap (0: none) */
void heap_nursery_empty(VM *vm);   /* what the nursery holds made old, before another is cut for several workers */
/* The nursery's first size and its least where --nursery is not given
   (main.c): 4 MiB (the ir-and-optimization roadmap's
   M10, D40 B), in a heap with room for it (copy.c, grown_to) and with
   full collections where they are the cheaper (heap.c, full_cheaper):
   docs/runtime.md, The heap, says what that gains over 1 MiB; the
   low-pause collector's 1 MiB, its minor collections' pauses in
   proportion to it */
#define NURSERY_DEFAULT ((size_t)4 << 20)
#define NURSERY_LOW_PAUSE ((size_t)1 << 20)
/* (a length below LEN_ESCAPE, value.h: a longer object is a request's, vm_try_alloc) */
Obj *vm_alloc(VM *vm, uint8_t kind, uint16_t contag, uint32_t len, size_t payload_bytes);
Obj *vm_alloc_fields(VM *vm, uint8_t kind, uint16_t contag, uint32_t nfields);
Obj *vm_alloc_string(VM *vm, uint32_t len);
Obj *vm_string_from(VM *vm, const char *s, uint32_t len);
/* A request that may be refused (docs/runtime.md, What a program may have):
   an object of kind and len, or NULL with nothing changed but what its
   collection did, where it is larger than any chunk holds, does not fit
   under --heap-limit after a collection, or is refused a mapping. Its
   fields, if any, are unit. For a primitive that raises Size where it is
   NULL, before it has done anything else; everything else allocates with
   vm_alloc, which ends the run instead. */
Obj *vm_try_alloc(VM *vm, uint8_t kind, uint16_t contag, uint64_t len);
/* whether an object of kind and len could be made now, the heap collected
   first where its allocation would collect it; nothing made: for a read of
   a file that tells how many bytes it has left (file_read_vec, read_all in
   runtime/prims.c), so that it refuses them before the read. Of several
   workers another may take the room before the caller does: its own
   allocation may fail too (vm_try_alloc) and is then refused after the read,
   the file put back */
int vm_try_room(VM *vm, uint8_t kind, uint64_t len);
/* An array of n fields, each the value the stack slot holds, which a
   collection keeps current: vm_try_alloc's, NULL as it is; filled once,
   and, where the value is not young, not scanned whole by the next minor
   collection (runtime/gc/minor.c's born) */
Obj *vm_try_array(VM *vm, uint64_t n, size_t slot);
/* header and payload, rounded as the heap lays it out: inline, being asked
   of every object every collection visits */
static inline size_t obj_size(const Obj *o) { return obj_size_of(obj_kind(o), obj_len(o)); }
/* ... of any object, one of the length escape too (value.h): where the
   collector may meet the one object of a huge chunk -- the large objects, a
   run of the copier's, the born, the huge queue. Everywhere else (the
   nursery's objects, a shared chunk's) obj_size's, which tests nothing more. */
static inline size_t obj_size_huge(const Obj *o) { return obj_size_of_long(obj_kind(o), obj_length(o)); }
void vm_gc(VM *vm, size_t needed);
int vm_gc_try(VM *vm, size_t needed);   /* the same, 0 where --heap-limit leaves no room for needed after it */
/* a selector whose tuple is evaluated: the field the collector would give
   for it, where FORCE would ENTER it (D17's count); else v */
Value vm_selected(const VM *vm, Value v);
void vm_collect(VM *vm);   /* Runtime.collect: a full collection, the low-pause collector's cycle ended first */
uint64_t vm_share(VM *vm);   /* Runtime.share: equal immutable objects made one (runtime/gc/share.c); the bytes freed */
int heap_relocate(VM *vm, uintptr_t old_base);  /* after an image is read: 0 when it is not sound */
/* --gc-log FILE: one line per pass of the collector into FILE, and its last
   lines when the VM exits (docs/runtime.md, *Watching it*) */
void heap_log_open(VM *vm, const char *path);
void heap_log_close(VM *vm);
/* --gc-verify: what of the heap does not hold, and where, or NULL (docs/runtime.md, *Watching it*) */
const char *heap_check(VM *vm, const void **at);
/* what of the VM's own memory, a chunk of the heap, the value stack or the
   frames, length bytes at at overlap, or NULL (runtime/gc/check.c; the
   raw-address family's guard, runtime/address_prim.h) */
const char *heap_overlap(const VM *vm, uintptr_t at, uint64_t length);
/* The handles (VMShared.handles): a value kept for C across collections. */
size_t vm_handle_new(VM *vm, Value v);            /* a handle for the value */
Value vm_handle_get(const VM *vm, size_t h);      /* the value, where it is now */
void vm_handle_set(VM *vm, size_t h, Value v);
void vm_handle_free(VM *vm, size_t h);
/* An array of bytes or of reals for C to keep a pointer to across calls
   that may collect, and give back. One in the large-object space (8 KiB or
   more, with a nursery) never moves, so vm_pin returns the object's own
   payload and vm_unpin does nothing (docs/plans/garbage-collector-v2.md,
   D17); any other may move, so vm_pin copies its payload out and returns
   the copy, NULL where there is no memory or the handle names no such
   array, and vm_unpin copies it back into the object, wherever it is by
   then, and frees the copy. */
void *vm_pin(VM *vm, size_t h, size_t *bytes);
void vm_unpin(VM *vm, size_t h, void *copy);
/* A string or an array that the system reads or writes where it lies, by an
   operation that is under way when the primitive that asked for it is over
   (runtime/io_ops.h): neither freed nor moved, nor made one with another
   (vm_share), until vm_let_go is given what vm_hold gave, once for each.
   0 where the object may move, which is any but one of the large-object
   space: its bytes are then to be copied. */
size_t vm_hold(VM *vm, Obj *o);
void vm_let_go(VM *vm, size_t held);
void heap_stressed(VM *vm);   /* a collection, as --gc-stress makes it */
#ifdef RUNE_BARRIER_CARDS
void heap_cards(VM *vm);
#endif

/* runtime.c: all of a VM but its dispatch loop and its command line. What
   the loop does at every instruction is inline here, where it can be made
   part of the loop; only what grows an array is not. */
/* A function that never returns: the loop needs nothing kept for after it. */
#if defined(__GNUC__)
#define VM_NORETURN __attribute__((noreturn))
#else
#define VM_NORETURN
#endif

void vm_init(VM *vm, size_t heap);           /* the standard files and the heap */
/* The files (runtime/files.c). The file of a handle, NULL where it is none;
   and a new one, closed yet, its handle in *handle, NULL where there is no
   memory. Of the others an int is 0, or -1 with the reason in errno. */
OpenFile *vm_file(const VM *vm, uint64_t handle);
OpenFile *vm_file_new(VM *vm, size_t *handle);
int files_make(VM *vm);                      /* the standard streams, the first three handles; 0: no memory */
static inline OpenFile *file_standard(const VM *vm, int i) { return &vm->shared->files[0][i]; }   /* one of them */
int file_put_slowly(VM *vm, OpenFile *f, const char *p, size_t n, Obj *of);
int file_flush(VM *vm, OpenFile *f);           /* what waits is written, the stream's own buffer too */
/* the same, but that where the write would have to wait and the fiber may,
   the file has the bytes and the answer is 1, as it is file_put's then: the
   fiber is to wait until they have gone (file_waits) */
int file_send(VM *vm, OpenFile *f);
/* until what was given to the file has gone: 0; -1, with errno, where that
   failed; or what the primitive prim returns at once, which is called again
   (fiber_came), the fiber's io_errno saying how it went, 0 for well */
int file_waits(VM *vm, OpenFile *f, int prim);
/* until no more than a buffer of it is left to write: print's wait. By the
   fiber at its next poll; or here, by the thread, where no fiber may wait */
void file_room_soon(VM *vm, OpenFile *f);
void file_room(VM *vm, OpenFile *f);
/* more than that behind: the line that a fiber waits in until it is not, and
   in *mark what it waits for there; or NULL */
struct FiberLine *file_behind(const VM *vm, OpenFile *f, uint64_t *mark);
void file_heard(VM *vm, OpenFile *f, const struct IoOp *op);   /* its operation op is over (runtime/fiber.c) */
/* until no other worker reads or writes the file in C: a primitive on a file
   asks for that before it reads its other arguments, which may have moved by then */
void file_rests(VM *vm, OpenFile *f);
void files_ops_end(VM *vm);                    /* before the context goes: what is not written by now is given up */
void files_alone(VM *vm);                      /* in the child of a fork: what other workers did in C is the parent's */
size_t files_forked(VM *vm);                   /* in the child of a fork: what is under way is the parent's. How many files had some */
int file_close(VM *vm, OpenFile *f);           /* flushed and closed, closed even where that fails */
int64_t file_tell(VM *vm, OpenFile *f);        /* where the program is in the file; -1: it has no positions */
int file_seek(VM *vm, OpenFile *f, int64_t to);
int64_t file_left(VM *vm, OpenFile *f);        /* what is left to read of a file that seeks; -1 of another */
int64_t file_read(VM *vm, OpenFile *f, char *buf, int64_t n, const volatile int *interrupt);   /* as sys_read_fd */
/* the same by a fiber that may wait (fiber_may_wait): FILE_WAITS where it has
   to. And more of the file read ahead, from f->in + f->in_at to
   f->in + f->nin: how much; of which file_took takes n bytes */
#define FILE_WAITS (-2)
#define FILE_AGAIN (-3)
int64_t file_read_now(VM *vm, OpenFile *f, char *buf, int64_t n);
/* PrimIO's entries that do not wait: whether the file is ready to be read (1)
   or written to (2), or, asked for 0, what can be told of it (sys_fd_tells);
   and as many of n bytes as go without a wait: -1 where none does, errno
   EAGAIN where it is because it would */
int file_ready(VM *vm, OpenFile *f, int what);
void file_asks(VM *vm, int fd);              /* before a wait until fd can be read: a question is written, as before a read */
int64_t file_try_write(VM *vm, OpenFile *f, const char *p, size_t n, Obj *of);
int64_t file_more(VM *vm, OpenFile *f, int may);
void file_took(OpenFile *f, size_t n);
/* The fiber waits until more of the file was read ahead, by a read of n
   bytes or by the one that another waits for: what the primitive prim
   returns at once, which is called again, and then asks file_ended whether
   the read brought nothing: FILE_ENDS at the end, FILE_FAILED (errno) where
   it failed, else 0. Where it need not wait: 0, there is more, or one of
   these two */
#define FILE_ENDS (-1)
#define FILE_FAILED(e) (FILE_ENDS - (e))
int file_reads(VM *vm, OpenFile *f, int prim, int64_t n);
int file_ended(VM *vm);
void file_read_back(OpenFile *f);              /* what was read ahead given back, where the file seeks */
void file_unread(OpenFile *f, size_t n);       /* and the n bytes before it */
void file_buffer(VM *vm, OpenFile *f, Value buffer, Value waiting, Value room);   /* the file has a stream that buffers in the heap */
void files_shared(VM *vm);                   /* the program has fibers: each output to such a stream is to look first (streamio_fn.sml) */
void files_flush_standard(VM *vm);
/* What the files hold is written before another program writes to them too, or
   the process has a child or is another program's: 0, or what the primitive
   prim returns at once, which is called again. The fiber waits, where it may,
   for one file after the other, until what that was given by then has gone:
   not for what others give meanwhile, who may never cease. That is the
   file's to go on with, but where nobody would (FILES_ALL): then the fiber
   waits until nothing is under way. A stream's own buffer stays the stream's,
   but where the child is to have it empty (FILES_STREAMS) */
enum { FILES_STANDARD = 1,   /* the standard output and error alone */
       FILES_ALL = 2, FILES_STREAMS = 4 };
int files_first(VM *vm, int prim, int how);
void files_share(VM *vm);                    /* before C of the program's own may run: with C's stdin and stdout */
void files_flush(VM *vm);                    /* every file */
void files_last(VM *vm);                     /* the same as the run ends, which waits for no fiber (runtime/files.c) */
void files_give_back(VM *vm);                /* every file's file_read_back */
void files_forget_heap(VM *vm);
void files_release(VM *vm);
/* n bytes into the file's buffer, or where they go (file_put_slowly); of the
   object `of` where they lie in the heap, which they do not after it, else NULL */
static inline int file_put(VM *vm, OpenFile *f, const char *p, size_t n, Obj *of) {
    if (n - 1 >= f->left) return file_put_slowly(vm, f, p, n, of);
    memcpy(f->out + f->nout, p, n);
    f->nout += n;
    f->left -= n;
    return 0;
}
VM_NORETURN void vm_fatal(VM *vm, const char *fmt, ...);
VM_NORETURN void vm_limit(VM *vm, const char *message);
/* --stack-size where none is given (runtime/runtime.c, which defines it the
   same), and what an image records as 0 */
#define STACK_LIMIT_DEFAULT ((size_t)1 << 30)
void vm_grow_stack(VM *vm, size_t need);     /* make room for `need` values in total */
void vm_raw_area(VM *vm);                    /* VM.raw made, for native code that has raw slots */
void vm_grow_frames(VM *vm);                 /* make room for another frame */
/* The stack's clean part (VM.stack_clean, performance M6): claimed to
   need at least, the stack grown and the slots claimed made unit; and,
   after a collection, the slots
   above sp made unit again, as far as CLEAN_AHEAD past sp, which is then
   all that stays claimed */
#define CLEAN_AHEAD 4096
/* the values past a frame's base that compiled code's room check of it
   promises without adding them (VM.stack_room): at most CLEAN_AHEAD, and
   few, since a stack holds as many past every frame that compiled code
   calls, a fiber's as the first's; most functions' frames want fewer */
#define ROOM_SLACK 64
/* the same for native code (rune --native), whose functions want 72 values
   past their frame (lib/native/backend/emit.sml, need); and for native code
   made for fibers, each of whose stacks holds as many past its last frame */
#define NATIVE_SLACK 256
#define NATIVE_FIBER_SLACK 96
static inline size_t vm_slack(const VM *vm) {
    if (vm->shared->native_code == NATIVE_CODE_FIBERS) return NATIVE_FIBER_SLACK;
    return vm->shared->jit.native || vm->shared->linked ? NATIVE_SLACK : ROOM_SLACK;
}
/* What asks something of the worker (VM.interrupt), and the word that its
   compiled code's calls compare with (VM.stack_room), as the worker reads
   and writes them: other threads write both at any time, the monitor and on
   Windows the interrupt's. A request is never read out of stack_room, where
   the worker may have written over a 0: the bit is what counts, which it
   reads again after each write (clean_written) */
static inline int vm_asked(const VM *vm) {
#if defined(__GNUC__)
    return __atomic_load_n(&vm->interrupt, __ATOMIC_RELAXED);
#else
    return vm->interrupt;
#endif
}
static inline uintptr_t vm_room_left(const VM *vm) {
#if defined(__GNUC__)
    return __atomic_load_n(&vm->stack_room, __ATOMIC_RELAXED);
#else
    return vm->stack_room;
#endif
}
static inline void vm_room_set(VM *vm, uintptr_t room) {
#if defined(__GNUC__)
    __atomic_store_n(&vm->stack_room, room, __ATOMIC_RELAXED);
#else
    vm->stack_room = room;
#endif
}
/* VM.stack_room for a clean part that ends at slot clean: a number, which
   lies before the stack where that part is shorter than the slack (a new
   fiber's), so that a check that has the need added is exact there too */
static inline uintptr_t vm_room_of(const VM *vm, size_t clean, size_t slack) { return (uintptr_t)(vm->stack + clean) - slack * sizeof(Value); }
static inline uintptr_t vm_room(const VM *vm, size_t clean) { return vm->stack ? vm_room_of(vm, clean, vm_slack(vm)) : 1; }
void vm_claim_stack(VM *vm, size_t need);
void vm_stack_ahead(VM *vm, size_t need);   /* the same, where the stack it makes is far from the limit */
/* Fiber.pending: what is there; more of it; and less. Another worker may put
   something there meanwhile, but where there is one (value.h,
   RUNE_ONE_WORKER) */
static inline int fiber_pending(const Fiber *f) {
#if defined(__GNUC__) && !defined(RUNE_ONE_WORKER)
    return __atomic_load_n(&f->pending, __ATOMIC_RELAXED);
#else
    return f->pending;
#endif
}
static inline void fiber_pends(Fiber *f, int kinds) {
#if defined(__GNUC__)
    __atomic_fetch_or(&f->pending, (uint16_t)kinds, __ATOMIC_SEQ_CST);
#else
    f->pending |= (uint16_t)kinds;
#endif
}
static inline void fiber_pends_not(Fiber *f, int kinds) {
#if defined(__GNUC__)
    __atomic_fetch_and(&f->pending, (uint16_t)~kinds, __ATOMIC_SEQ_CST);
#else
    f->pending &= (uint16_t)~kinds;
#endif
}
/* The running fiber's mask. Another worker may ask of it (runtime/parking.h) */
static inline void fiber_masks(Fiber *f, int masked) {
#if defined(__GNUC__) && !defined(RUNE_ONE_WORKER)
    __atomic_store_n(&f->interrupt_mask, masked, __ATOMIC_RELAXED);
#else
    f->interrupt_mask = masked;
#endif
}
/* The fiber that the user's interrupt is for, and the one that set the alarm
   (Fibers.catches, .alarm_of): told with the scheduler's lock; without it a
   fiber may ask whether it is that one, which it is by its own doing alone */
static inline Fiber *fiber_told(Fiber *const *who) {
#if defined(__GNUC__)
    return __atomic_load_n(who, __ATOMIC_RELAXED);
#else
    return *who;
#endif
}
static inline void fiber_tells(Fiber **who, Fiber *f) {
#if defined(__GNUC__)
    __atomic_store_n(who, f, __ATOMIC_RELAXED);
#else
    *who = f;
#endif
}
/* whether an interrupt waits that a poll of the running fiber raises: the
   user's, where it is this fiber's, or one that was given to it; and the mask
   lets it */
static inline int vm_interrupted(const VM *vm) {
    return (vm_asked(vm) & (1 | INTERRUPT_PENDING)) && !vm->fiber->interrupt_mask
           && (((vm_asked(vm) & 1) && fiber_told(&vm->shared->sched.catches) == vm->fiber) || (fiber_pending(vm->fiber) & (PENDING_USER | PENDING_POLLS)));
}
/* VM.alloc_limit made again where alloc's room or --gc-stress has changed
   (native-frames.md, M8): every change of alloc.from or alloc.size ends
   with this. 0 too while the user's interrupt waits and the mask lets it
   (vm_interrupted), since native code's loops that allocate take the
   allocation's limit for their poll (ir-and-optimization D30 B): the
   system's handler makes it 0 as it sets the flag, and the flag is read
   again once the limit is written. (The debugger's bit and a limit's do
   not: a jump back takes neither in native code, and so no allocation
   does.) */
static inline void vm_alloc_limit(VM *vm) {
    uintptr_t limit = vm->gc_stress || !vm->alloc.from || vm_interrupted(vm) ? 0 : (uintptr_t)(vm->alloc.from + vm->alloc.size);
#if defined(__GNUC__)
    /* (the handler may run on another thread, sys_interrupt_catch) */
    __atomic_store_n(&vm->alloc_limit, limit, __ATOMIC_RELAXED);
    __atomic_thread_fence(__ATOMIC_SEQ_CST);
    if (vm_interrupted(vm)) __atomic_store_n(&vm->alloc_limit, 0, __ATOMIC_RELAXED);
#else
    vm->alloc_limit = limit;
    if (vm_interrupted(vm)) vm->alloc_limit = 0;
#endif
}
void vm_clean_stack(VM *vm);
/* an interrupt waits that the program is to take (VM.interrupt, not held
   by the mask): compiled code's calls see it at their room checks, the
   stack's clean part claimed afresh after */
void vm_poll_soon(VM *vm);
/* INTERRUPT_PENDING where it is to be set, else 0 */
static inline int vm_pending_bit(const VM *vm) {
    int pending = fiber_pending(vm->fiber) & ~(PENDING_WAITS | PENDING_TURN | PENDING_LATE);
    return pending && (!vm->fiber->interrupt_mask || (pending & PENDING_BEHIND)) ? INTERRUPT_PENDING : 0;
}
/* the stack's room made again where its clean part ends (VM.stack_room),
   the stack another fiber's or its room put aside; an interrupt that waits
   makes it 0 */
void vm_room_again(VM *vm);
static inline void vm_push(VM *vm, Value v) {
    if (vm->sp >= vm->stack_cap) vm_grow_stack(vm, vm->sp + 1);
    vm->stack[vm->sp++] = v;
}
static inline Value vm_pop(VM *vm) {
    if (vm->sp == 0) vm_fatal(vm, "stack underflow");
    return vm->stack[--vm->sp];
}
static inline Value *vm_top(VM *vm, size_t depth) {    /* pointer to stack[sp-1-depth] */
    if (vm->sp <= depth) vm_fatal(vm, "stack underflow");
    return &vm->stack[vm->sp - 1 - depth];
}
/* The object v points to, which must be of that kind; the instructions stop
   the program with "expected <what>" where it is not. */
static inline Obj *vm_expect_obj(VM *vm, Value v, int kind, const char *what) {
    if (!val_is(v, T_PTR) || !val_ptr(v) || obj_kind(val_ptr(v)) != kind) vm_fatal(vm, "expected %s", what);
    return val_ptr(v);
}
static inline void vm_push_frame(VM *vm, uint32_t func, Obj *closure, uint32_t ret_pc, size_t base) {
    size_t idx = vm->frames_active ? vm->fp + 1 : 0;
    if (idx >= vm->frames_cap) vm_grow_frames(vm);
    vm->frames[idx].func = func;
    vm->frames[idx].closure = closure;
    vm->frames[idx].ret_pc = ret_pc;
    vm->frames[idx].base = base;
    vm->frames[idx].result = UINT32_MAX; /* runtime/register's loop and code set it */
    vm->fp = idx;
    vm->frames_active = 1;
}
/* The frame on top popped, in every engine (and the frames down to a
   handler's, vm_raise): the watermark follows the frame that runs again */
static inline void vm_set_fp_low(VM *vm, size_t low) {
    vm->fp_low = low;
}
static inline void vm_frame_pop(VM *vm) {
    vm->fp--;
    if (vm->fp < vm->fp_low) vm_set_fp_low(vm, vm->fp);
}

/* ---- The frames, as the runtime reads them (native-frames.md, M3) ----
   Every reader of frames outside an engine -- the collector, images,
   traces and raises, the debugger and its primitives, the census -- goes
   through these, which each instruction set gives
   (runtime/stack/isa_stack.c, runtime/register/isa_regs.c), so that an
   engine may keep its frames its own way. A frame is named while it lives
   by its id, which is larger the deeper the frame: the watermark, a
   handler and the debugger hold ids. */
typedef struct FrameRef {
    uint32_t func;      /* its function */
    uint32_t pc;        /* where it is: the running frame's, the VM's pc; a waiting one's, where its callee returns to */
    uint32_t ret_pc;    /* where it returns to in its caller (the top level's: what vm_start gave it) */
    size_t base;        /* its registers' first slot */
    size_t id;          /* what names it */
    size_t head;        /* its first slot: its header's where it has one in the value stack (runtime/register), else its base */
    Obj *closure;       /* its closure, NULL where it has none (or does not read it: runtime/register) */
    /* the cell of its closure where the collector is to take it as a root
       (the array's: NULL where the closure is a slot of the value stack,
       which the stack's scan takes, as runtime/register's are) */
    Obj **closure_root;
    /* that slot of the value stack, or NULL: the collector makes it unit
       where the frame has no closure it reads (closure NULL), so that it
       keeps nothing alive and points nowhere after the collection */
    Value *closure_slot;
    /* a slot of its header that holds what the slot held before, or NULL:
       runtime/register's info word where compiled code made the call,
       which does not write it (native-frames.md, M4). The collector makes
       it unit where it is a pointer, which it then need not follow. */
    Value *stale_slot;
    /* the instruction set's own, for vm_frame_down: the caller's base and
       function, and whether the frame has none (the top level's) */
    size_t caller_base;
    uint32_t caller_func;
    int bottom;
} FrameRef;
/* the registers of a frame that compiled code has of function fn: its native code's, where it has some, else the bytecode's */
static inline uint32_t vm_compiled_slots(const Function *fn) { return fn->native_slots ? fn->native_slots : fn->nlocals; }
/* the words a frame keeps below its registers in the value stack: 0 for
   runevm-stack's (its frames are records of their own), 3 for
   runtime/register's header (native-frames.md, M4) */
extern const uint32_t isa_frame_header;
size_t vm_frame_id(const VM *vm);                   /* the running frame's id (frames_active) */
int vm_frame_top(VM *vm, FrameRef *f);              /* the frame that runs: 0 where there is none */
int vm_frame_down(VM *vm, FrameRef *f);             /* f made its caller: 0 where f is the top level's */
int vm_frame_find(VM *vm, size_t id, FrameRef *f);  /* the frame named id: 0 where none is */
/* the frames whose id is at least low, the deepest last, in a buffer of
   the VM's that the next call may reuse (VM.frame_buf): how many, 0 where
   there are none */
size_t vm_frames_from(VM *vm, size_t low, FrameRef **out);
/* whether what compiled code said is live in the frame that runs
   (VM.top_live, performance M6) is of the frame top */
int vm_frame_top_live(const VM *vm, const FrameRef *top);
/* the stack's watermark set at the frame named id: no frame below it has
   run since (garbage-collector-v2.md, D9) */
void vm_frames_mark_low(VM *vm, size_t id);
/* the watermark's id (above the frame that runs only where a pop forgot
   to lower it: runtime/gc/check.c) */
size_t vm_frames_low(const VM *vm);
/* a frame pushed above the one that runs, for function func at the
   stack's slot top (its header first, where it has one), returning to
   ret_pc (the debugger's <debug>): where its registers begin; and the
   frame that runs popped (rt_debug_return), the watermark lowered */
size_t vm_frame_push(VM *vm, uint32_t func, Obj *closure, uint32_t ret_pc, size_t top);
void vm_frame_drop(VM *vm);
/* runtime/gc/check.c's question of the frames under --gc-verify: what is
   wrong with what the instruction set keeps of them (runtime/register's
   return barrier at the watermark), or NULL */
const char *vm_frames_check(VM *vm);
/* the top level's frame, function 0 applied to unit, made on an empty
   stack (vm_start) */
void vm_frame_top_level(VM *vm);
/* the frame named id, of function func, made the one that runs, the
   frames above it gone and the watermark lowered to it: a raise into a
   handler of it (vm_raise; Handler.func) */
void vm_frame_unwind(VM *vm, size_t id, uint32_t func);
/* the frames an image gives, the top level's first: installed as the
   VM's (runtime/image.c), with the stack and the handlers as the image has
   them -- without the words of a header (isa_frame_header), a handler's
   frame by its index -- which the instruction set makes its own; 0 where
   there is no memory or the frames are not sound, and err says which */
typedef struct FrameRecord { uint32_t func, ret_pc; size_t base; Obj *closure; } FrameRecord;
/* Whether an image's frames, the top level's first, and its handlers are
   what the code of the program, which has been checked, has where each frame
   stopped: the caller's before the call returns, the one on top in the
   primitive that wrote the image. -1: there was no memory to say. */
int isa_frames_sound(VM *vm, const FrameRef *frames, size_t n);
int vm_frames_install(VM *vm, const FrameRecord *frames, size_t n, const char **err);
/* every frame made to return to the interpreter: the debugger's debug
   mode (runtime/debug.c) */
void vm_frames_to_interpreter(VM *vm);
/* Every normal end of a run (halt, the exit primitive, an uncaught exception)
   goes through vm_exit, which flushes and prints what --count and --stats ask for. */
VM_NORETURN void vm_exit(VM *vm, int status);
/* Every other end of the runtime's, after its message, wherever it is met:
   what the instruction set counted told (vm_isa_report), and the process
   ended with status -- or the VM's host told, where it has one (VMHost). No
   other function outside runtime/sys calls exit once there is a VM. */
VM_NORETURN void vm_stop(VM *vm, int status);
/* ... with status 2 and the message "out of memory", and of what, where
   what is not NULL */
VM_NORETURN void vm_no_memory(VM *vm, const char *what);
int vm_raise(VM *vm, Value exn);            /* unwinds; returns 1 (never returns on uncaught) */
int vm_raise_builtin(VM *vm, int k);        /* k's packet raised: allocates nothing */
void vm_builtin_packets(VM *vm);            /* the built-in exceptions' packets made, where they are not (VMShared.builtin_packets) */
int vm_raise_loop(VM *vm);
int vm_interrupt(VM *vm);                   /* the interrupt waiting raised, the VM exact (VM.interrupt) */
/* VM.interrupt's bits, these cleared and then those set: how the VM writes
   it, beside the system's handler, which sets the user's bit from a signal
   or on a thread of its own (sys_interrupt_catch) */
void vm_interrupt_bits(VM *vm, int clear, int set);
/* The limits a program catches (VMShared.limit_exn): the exception of one
   that is pending is raised by a call's poll alone (vm_limit_due), at the
   call once the callee's room is claimed and before the callee runs -- where
   compiled code's call polls -- never a jump back's. */
#define LIMIT_STACK 0
#define LIMIT_HEAP 1
static inline int vm_limit_due(const VM *vm) { return (fiber_pending(vm->fiber) & PENDING_LIMITS) && !vm->fiber->interrupt_mask; }
void vm_ask_turn(VM *vm);                    /* bit 8 of VM.interrupt set, from another thread */
int vm_limit_taken(VM *vm, int k);           /* limit k disarmed: whether it was armed, which one worker is told */
int vm_limit_passed(VM *vm, int k);          /* limit k passed: its exception pending, where the program armed it, else 0 */
int vm_limit_raise(VM *vm);                  /* the pending limit's exception raised (vm_limit_due), as RAISE raises */
void vm_limit_rearm(VM *vm, int k, Obj *exn);   /* the program's call: limit k armed with exn (and the stack's reserve given back where it can be) */
void vm_limit_mask(VM *vm, int masked);      /* the mask set: INTERRUPT_PENDING cleared, or set again where a limit is pending */
void vm_push_handler(VM *vm, uint32_t pc);
void vm_start(VM *vm);                       /* the builtin exceptions, and function 0 called with () */
void vm_cons(VM *vm);                        /* stack: ..., hd, tl  ->  ..., hd :: tl */
int values_equal(VM *vm, Value a, Value b);  /* 1 or 0; -1 where it gave up for the user's interrupt (vm_interrupted), which the caller raises */
void vm_print_trace(VM *vm, FILE *out);
void vm_print_string(FILE *out, Obj *s);   /* the bytes of a string, whatever they are */
int vm_release(VM *vm);                      /* -1 preserves VM roots on active/failed FFI teardown */
int vm_destroy(VM *vm);                      /* frees VM only after successful release */

/* The debugger (runtime/debug.c; the REPL roadmap's D22 and M12). The
   REPL installs an SML hook; where the program stops -- at a breakpoint, a
   step, a pause, a raise -- the VM pushes a frame of `<debug>`, a function
   it makes, above the frame that stopped, which calls the hook with the
   event and, when the hook returns, takes the frame off again and goes on
   (rt_debug_return): from the instruction it stopped at, or with the
   exception it stopped for. Nothing of it costs while it is off. In debug
   mode (`on`) the driver runs runtime/register's debug loop, which looks
   at every instruction for a new line, and compiled code leaves for it at
   its next poll (bit 2 of VM.interrupt). */
enum { DBG_BREAK = 1, DBG_STEP = 2, DBG_PAUSE = 3, DBG_RAISE = 4, DBG_UNCAUGHT = 5 };
enum { DBG_GO = 0, DBG_STEP_IN = 1, DBG_STEP_OVER = 2, DBG_STEP_OUT = 3, DBG_ABORT = 4 };
/* a line of a file, as one number: (file + 1) << 32 | line, 0 for none */
typedef uint64_t LineKey;
#define LINE_KEY(file, line) (((LineKey)(file) + 1) << 32 | (line))
#define DBG_NOKEY UINT64_MAX
typedef struct Debugger {
    int on;                  /* debug mode */
    int running;             /* the debug loop runs: a raise stops only there */
    int in_hook;             /* the hook runs: nothing stops */
    int check;               /* the debug loop looks at each instruction: armed, or debug mode ended */
    int raise_mode;          /* 0 none, 1 every raise, 2 a raise the REPL's handler takes */
    int pauses;              /* the user's interrupt pauses the program rather than raising */
    int pending;             /* a pause asked for: at the next instruction of the user's (1, dbg_pause), or
                                at the next on a line of the user's files (2, rt_debug_mode's 16) */
    int skip_raise;          /* rt_debug_return raising what it stopped for */
    int step;                /* DBG_GO or DBG_STEP_*, and the frame it is of, and whose that is */
    size_t step_fp;
    const Fiber *step_of;
    int resume;              /* how the stop ends: DBG_GO, or DBG_ABORT (the interrupt's exception raised) */
    size_t hook;             /* the hook closure, a handle (heap.c) */
    int has_hook;
    uint32_t func;           /* <debug>'s number, UINT32_MAX until made */
    uint32_t user_files;     /* files from this one on are the user's; before it the library's */
    int event;               /* the stop: what, of which frame, at which pc, and the REPL's frame below the user's */
    size_t stop_fp;
    const Fiber *stop_of;    /* and of whose */
    uint32_t stop_pc;
    size_t stop_floor;
    /* lines: per function, a key per byte of its code, made the first time
       the debug loop runs it; per frame, the key
       last seen there (DBG_NOKEY in a frame just made); the breakpoints,
       sorted keys */
    uint32_t nfuncs;
    LineKey **keys;
    size_t nframe_keys;
    LineKey *frame_key;
    uint32_t nbreaks, breaks_cap;
    LineKey *breaks;
    /* the collector's liveness, put aside in debug mode: every register a
       root, so that a variable dead where its frame waits keeps its value
       for the debugger to show */
    uint64_t (*frame_live)(struct VM *vm, uint32_t func, uint32_t ret_pc);
} Debugger;
Debugger *dbg_get(VM *vm);                   /* made on first use; NULL with no memory */
void dbg_free(VM *vm);
void dbg_update(Debugger *d);                /* check, from the rest */
void dbg_set_on(VM *vm, int on);
int dbg_pause(VM *vm);                       /* a poll's: the user's interrupt as a pause, debug mode on; 1 when it is one */
LineKey dbg_key_slow(VM *vm, uint32_t func, uint32_t pc);
static inline LineKey dbg_key(VM *vm, Debugger *d, uint32_t func, uint32_t pc) {
    if (func < d->nfuncs && d->keys[func]) return d->keys[func][pc - vm->prog.funcs[func].code_offset];
    return dbg_key_slow(vm, func, pc);
}
void dbg_new_frame(VM *vm);                  /* the debug loop's call: the frame on top is new */
int dbg_event(VM *vm, uint32_t pc, LineKey key);   /* the debug loop at an instruction it looks at: 1 when it stopped */
int dbg_raise(VM *vm, Value exn);            /* vm_raise's: 1 when it stopped */
void dbg_unwound(VM *vm);                    /* and once it has unwound, where the hook ran: whether that went with it */
int dbg_in_user(const VM *vm);               /* the user's code runs: a frame above the REPL's handler */
/* whether a poll leaves for the debug loop (bit 2), or makes the user's
   interrupt a pause */
static inline int vm_debug_leaves(VM *vm) {
    return (vm_asked(vm) & 2) || ((vm_asked(vm) & 1) && vm->shared->dbg && vm->shared->dbg->pauses && !vm->fiber->interrupt_mask && dbg_pause(vm));
}
/* whether compiled code leaves its poll to the interpreter's: for that, or
   for a turn that the monitor asks for or a wait that a print left to it,
   or to give another fiber the user's interrupt */
static inline int vm_poll_leaves(VM *vm) {
    return vm_debug_leaves(vm) || (vm_asked(vm) & INTERRUPT_TURN) || (fiber_pending(vm->fiber) & PENDING_BEHIND) || ((vm_asked(vm) & 1) && fiber_told(&vm->shared->sched.catches) != vm->fiber);
}
/* The code of <debug>, in the VM's instruction set, at out (64 bytes);
   its length, 0 where the VM has no debugger (runtime/stack) */
uint32_t debug_function_code(uint8_t *out, uint32_t *nlocals);
/* A function added to the program (runtime/loader.c): its number, or
   UINT32_MAX and why in err */
uint32_t program_add_function(VM *vm, const char *name, const uint8_t *code, uint32_t len, uint32_t nlocals,
                              uint32_t arity, char *err, size_t errlen);

/* interp.c */
int vm_run(VM *vm);                          /* vm_start, then the loop */
/* Opaque native safepoint addresses snapshot by the owning instruction set.
   Indices survive value-stack and separate frame-array relocation. */
typedef struct NativeSafepoints { size_t top, verify; int has_top, has_verify; } NativeSafepoints;
void vm_safepoints_save(const VM *vm, NativeSafepoints *saved);
void vm_safepoints_restore(VM *vm, const NativeSafepoints *saved);
int vm_callback_loop(VM *vm); /* the interpreter, or the debug loop, alone; never enters a driver or JIT */
void vm_last_words(VM *vm);                  /* the closure of rt_uncaught run, the program's frames given up */
int vm_callback_apply(VM *vm, size_t closure, const char *input, size_t length, char *output, size_t capacity, size_t *written);
/* the registers of the frame f that waits below the frame above -- how
   many (*n), at its base -- and which of the first 64 are live, bit r for
   register r (runtime/callback.c). Those past them, which few frames have,
   are all taken for live, once vm_frame_far has made unit the ones among
   them, before the slot end, that are not (VMShared.frame_more): the walk of all
   the frames a deep recursion has is as short as without them. */
uint64_t vm_frame_slots(VM *vm, const FrameRef *f, const FrameRef *above, uint32_t *n);
void vm_frame_far(VM *vm, const FrameRef *f, const FrameRef *above, uint32_t n, size_t end);
/* the same of the frame that runs, whose first 64 are VM.top_live, where
   vm_frame_top_live says that compiled code told them */
void vm_top_far(VM *vm, const FrameRef *top, uint32_t n);
int vm_loop(VM *vm);                         /* the dispatch loop alone, from vm->pc */
/* The options of the JIT (--jit=MODE, --jit-stats, --jit-check), which
   runtime/register takes and runevm-stack refuses: 1 when the option is taken, 0 when it is
   not one. vm_jit_check runs --jit-check and gives the exit status. */
int vm_jit_arg(const char *arg, JitOptions *jit, int *check);
int vm_jit_check(void);
/* RUNEVM_JIT in the environment, the mode where no --jit= is given: taken
   by runtime/register, ignored by runevm-stack; 0 for a mode
   that is none. */
int vm_jit_env(const char *mode, int *out);

/* image.c: fork as a second VM that is handed this one's state */
int64_t vm_fork(VM *vm);                     /* the child's pid in the parent, or -1 */
void vm_run_options(VM *vm, const VM *from);   /* what the command line says of a run, whose heap is not made yet */
int vm_resume(VM *vm, const char *token, char *err, size_t errlen);   /* in the child */
int vm_save(VM *vm, const char *path);       /* the whole VM in a file (Runtime.save); 0 on failure */
int vm_restore(VM *vm, const char *path, char *err, size_t errlen);  /* runevm --restore FILE */
int vm_become(VM *vm, const char *path);     /* Runtime.restore: this world becomes that one; 0 on failure */

/* loader.c */
/* what is left of a file, which the caller frees, and how much it is; NULL
   where it cannot be read */
uint8_t *vm_read_file(FILE *f, size_t *size);
int load_program(VM *vm, const char *path, char *err, size_t errlen);
/* A program from the bytes of a .rbc, which stay the caller's. Its code is
   checked (validate_program), as that of a .rbc's file, of an image and of
   a unit loaded into a program always is, but where it is trusted: a
   native executable's own (LinkedProgram). What makes that so: the rune
   that made the executable wrote the bytes, in the same file as the
   machine code it made of them and the runtime that reads them, neither of
   which anybody checks; whoever can change the one can change the others.
   What the check works out besides is read from the code of a trusted
   program alone (program_facts), and --check-bytecode (VMShared.check_bytecode)
   has it checked all the same. */
int load_program_mem(VM *vm, const uint8_t *data, size_t size, int trusted, char *err, size_t errlen);
/* Where every instruction begins, or NULL: a program from a .rbc or from an
   image is checked the same way. The caller frees it. */
uint8_t *validate_program(Program *p, char *err, size_t errlen);
/* what that finds of a program besides, for one that is trusted, whose
   code is read and not checked: 1, or 0 and why where it is no sequence of
   instructions (runtime/register/isa_regs.c) */
int program_facts(Program *p, char *err, size_t errlen);
/* the same of the functions from first on and the code from where the
   first of them begins, which a unit appended brings; indexed from there */
uint8_t *validate_program_from(Program *p, uint32_t first, char *err, size_t errlen);
/* A unit's file (docs/bytecode.md, Units) appended to the running program:
   the number of its top level's function, or -1 and why (docs/units.md,
   Loading). The bytes stay the caller's. */
int64_t load_unit_mem(VM *vm, const uint8_t *data, size_t size, char *err, size_t errlen);
/* the exports of the units loaded, found again after an image was read */
int unit_exports_rehash(VM *vm);
/* the program is another (VMShared.prog_epoch: past every number this VM's
   programs had, the image's that takes its place too, vm_become) */
void program_epoch(VM *vm);

/* What each instruction set gives the loading of a unit (runtime/stack/isa_stack.c,
   runtime/register/isa_regs.c): its code's operands renumbered from the
   unit's to the program's, by their kinds -- a function of its own by its
   base, of another unit by what its import names; a global by the map; a
   constant by its base; a label by where the code goes -- or 0 and why;
   and the code of a function that returns its argument. */
typedef struct Relocation {
    uint32_t nfuncs, func_base;          /* the unit's own functions and where they go */
    uint32_t nimports;                   /* the functions it names past its own: */
    const uint32_t *imports;             /* the program's number of each (UINT32_MAX: none) */
    uint32_t nglobals;
    const uint32_t *globals;             /* the program's number of each of the unit's globals */
    uint32_t nconsts, const_base;
    uint32_t code_len, code_base;
} Relocation;
int relocate_code(uint8_t *code, const Relocation *r, char *err, size_t errlen);
/* into out, at least 16 bytes: the code; its frame's size; how long */
uint32_t return_function_code(uint8_t *out, uint32_t *nlocals);
/* what the instruction set adds to a program it has loaded: the functions
   of the general path of a call (D15 C), <apply return> and <apply K R>,
   where the program has a closure of more parameters than one or a call
   of more arguments, those it has not already, and <fiber start>, where it
   spawns fibers: after a program is loaded,
   and after each unit (load_unit_mem). A program of rune --native has them.
   1, or 0 and why. */
int vm_isa_after_load(VM *vm, char *err, size_t errlen);
/* What the instruction set gives the fibers (runtime/fiber.c): whether its
   engines switch between them; the function each begins in, <fiber start>,
   which calls register 0 with unit and then fiber_end, or UINT32_MAX, and
   the values its frame needs of a stack; that frame made the one frame of
   f's stack, about to run; and, of the fiber whose context is the VM's and
   which waits, its topmost frame said to have live what is live there
   (VM.top_live), as those below it do. */
extern const int isa_fibers;
uint32_t isa_fiber_start(VM *vm, size_t *need);
void isa_fiber_frame(VM *vm, Fiber *f, uint32_t start, Value closure);
void isa_fiber_top(VM *vm);
/* ... and f, which waits at the RESULT of its ENTER of v, put back to the
   start of that ENTER */
void isa_fiber_again(VM *vm, Fiber *f, Value v);
/* Several workers (world.h): whether this instruction set has a loop for
   them; and what one would make of the shared part when it first asks, made
   now, since others are about to ask as well (world_start) */
int vm_isa_many(void);
void vm_isa_workers(VM *vm);
/* what the instruction set tells at the end of a run (--jit-stats,
   RUNE_APPLY_STATS), its last message; and what of it outlives its VM --
   the JIT's state, whose code the VM's thread may still have frames of
   while it ends -- given back once that thread is gone (VMShared.jit_program);
   and what of it is a worker's and holds no code, given back with the
   worker (JitOwn). And what a fork makes of it, told in the child: the
   memory of its code is the parent's too (sys_code_twice). */
void vm_isa_forked(VM *vm);
void vm_isa_report(VM *vm);
void vm_isa_release(struct JitProgram *jit);
void vm_isa_worker_release(VM *vm);
/* The stack bytecode's general path of a call through a closure (D15 C;
   runtime/stack/isa_stack.c), for its loop: the closure and n arguments
   on the stack's top; a frame made (pushed at the closure, returning to
   ret_pc; for a tail call in the running one's place) and vm->pc its function's code, or a
   partial application left on the stack for the instruction at ret_pc,
   vm->pc. */
enum { STACK_APPLY_ENTERED = 0, STACK_APPLY_VALUE = 1 };
int stack_apply(VM *vm, uint32_t n, int tail, uint32_t ret_pc);

/* What each VM's instruction set gives (runtime/stack/isa_stack.c, runtime/register/isa_regs.c):
   the fingerprint an .rbc must carry, and the first bytes of an image. */
#define ISA_IMAGE_MAGIC_SIZE sizeof("runevm image 19 isa 00000000")
extern const uint32_t isa_fingerprint;
extern const char isa_image_magic[ISA_IMAGE_MAGIC_SIZE];
const LineEntry *line_at(const Program *p, uint32_t pc);
/* the same for a place in function f, NULL where the VM made it (<fiber
   start>): a function of the program's begins with an entry of its own */
const LineEntry *line_in(const Program *p, uint32_t f, uint32_t pc);

/* Whether function f is one that the VM calls closures through, <apply
   return> or an <apply K R> (docs/bytecode.md, The general path). */
static inline int is_apply(const Program *p, uint32_t f) {
    return f < p->nfuncs && p->funcs[f].name && strncmp(p->funcs[f].name, "<apply ", 7) == 0;
}
/* The frames a trace shows for a VM frame of function f that is in the
   instruction at pc: the functions inlined there and its own, innermost
   first, at most max of them in out; how many. None for the VM's own
   between a call and the function called (is_apply), which a program has at
   one level of the optimiser and not at another. */
typedef struct TraceFrame {
    const char *name;
    uint32_t file, line, col;   /* file UINT32_MAX, and 0: no position is known */
} TraceFrame;
uint32_t trace_frames(const Program *p, uint32_t f, uint32_t pc, TraceFrame *out, uint32_t max);
void disassemble(const Program *p, FILE *out);

/* prims.c */
/* Real's rounding mode k (0 to 3) made the machine's, and VM.rounding; and
   the one the machine has, which an image's reading sets */
void vm_rounding(VM *vm, int k);
int vm_rounding_now(void);
/* What a primitive gives back to the dispatch loop: 0 for an ordinary return
   (`ret`), 1 where it raised, and where the loop is to begin again from the
   VM's state: PRIM_NEW_WORLD, the program it is running replaced
   (runtime/image.c, Runtime.restore), and PRIM_SWITCHED, another fiber in
   the running one's place (runtime/fiber.c). Only a primitive that PRIMPUSH
   calls gives one of the last two. PRIM_WAITS no loop sees: what a primitive
   that the scheduler called again answers it where it has to wait once more. */
#define PRIM_NEW_WORLD 2
#define PRIM_SWITCHED 3
#define PRIM_WAITS 4
typedef int (*PrimFn)(VM *vm);
extern const PrimFn prim_table[PRIM__COUNT];

/* utilities */
static inline int32_t read_i32(const uint8_t *p) {
    uint32_t u = (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
    return (int32_t)u;
}
static inline uint32_t read_u32(const uint8_t *p) { return (uint32_t)read_i32(p); }
static inline void write_u32(uint8_t *p, uint32_t u) {
    p[0] = (uint8_t)u; p[1] = (uint8_t)(u >> 8); p[2] = (uint8_t)(u >> 16); p[3] = (uint8_t)(u >> 24);
}

#include "census/census.h"

#endif

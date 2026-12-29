/* The JIT of runtime/register (docs/plans/jit.md): its code objects and the driver's
   protocol (jit.h); the compiler is runtime/register/jit (compile.c), tier 1 from
   M4. Under --jit=all every function tier 1 can compile is compiled when
   the program is first seen; the rest stay interpreted. */
#include "jit.h"
#include "regvm.h"
#include "world.h"
#include "sys/sys.h"
#include "jit/compile.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

/* the mode (tier 2 by the counters since M10), and the thresholds of
   --jit=baseline and --jit=opt, where no option gives them (M6, the
   sweep) */
#define JIT_DEFAULT_MODE JIT_OPT
#define DEFAULT_CALLS 100
#define DEFAULT_WORK 100

int jit_region_map(VM *vm, JitProgram *jit, size_t cap, uint8_t *own) {
    int most = vm->shared->jit.region;
    void *mem = NULL, *write = NULL;
    jit->region = JIT_REGION_TWICE;
    if (most == JIT_REGION_TWICE) mem = sys_code_twice(cap, own, &write);
    if (!mem) {
        jit->region = JIT_REGION_ONCE;
        if (most != JIT_REGION_NONE) write = mem = own ? own : sys_code_alloc(cap);
    }
    if (!mem) { jit->region = JIT_REGION_NONE; return 0; }
    jit->code_mem = mem;
    jit->code_write = write;
    jit->code_ours = !own;
    jit->code_cap = jit->code_top = cap;
    jit->code_used = 0;
    return 1;
}
void jit_region_free(JitProgram *jit) {
    if (jit->code_mem && jit->region == JIT_REGION_TWICE) sys_code_twice_free(jit->code_mem, jit->code_write, jit->code_cap);
    else if (jit->code_mem && jit->code_ours) sys_code_free(jit->code_mem, jit->code_cap);
    jit->code_mem = jit->code_write = NULL;
}
int jit_code_write(VM *vm, JitProgram *jit, size_t off, const uint8_t *code, size_t n) {
    if (off < jit->code_used || off > jit->code_top || n > jit->code_top - off) vm_fatal(vm, "the JIT was to write code where its region has some");
    if (jit->full) return 0;
    if (jit->code_forked) {
        if (!sys_code_twice_again(jit->code_mem, jit->code_write, jit->code_cap, jit->code_used, jit->code_top)) { jit->full = 1; return 0; }
        jit->code_forked = 0;
    }
    if (jit->region == JIT_REGION_TWICE) memcpy(jit->code_write + off, code, n);
    else {
        /* the pages it lands on alone are made writable and executable
           again: protecting the whole region, 64 MB, for each function was
           most of a compile on Windows */
        size_t page = sys_code_page();
        size_t lo = off & ~(page - 1), hi = (off + n + page - 1) & ~(page - 1);
        if (worlds(vm) && !world_mine(vm)) vm_fatal(vm, "the JIT was to write code that other workers may be running");
        if (!sys_code_protect(jit->code_mem + lo, hi - lo, 0)) { jit->full = 1; return 0; }
        memcpy(jit->code_mem + off, code, n);
        if (!sys_code_protect(jit->code_mem + lo, hi - lo, 1)) {
            if (jit->code_used) vm_fatal(vm, "the JIT's code cannot be made executable again");
            jit->full = 1;
            return 0;
        }
        if (jit->code_used) jit->protections += 2;
    }
    sys_code_flush(jit->code_mem + off, n);
    return 1;
}

static void free_tables(JitProgram *jit) {
    for (uint32_t i = 0; jit->codes && i < jit->nfuncs; i++) {
        free(jit->codes[i].osr_pcs); free(jit->codes[i].osr_offs); free(jit->codes[i].callers);
        free(jit->codes[i].sites);
        free(jit->codes[i].param_home);
        if (jit->names) free(jit->names[i]);
    }
    free(jit->names);
    jit->names = NULL;
}
static void range_empty(struct CodeRange *r) {
    free(r->land_offs); free(r->land_pcs);
    r->land_offs = r->land_pcs = NULL;
    r->nlands = 0;
    r->func = UINT32_MAX;
}
void *jit_grown(JitProgram *jit, void *old, size_t had, size_t size) {
    if (!jit->shares) return realloc(old, size);
    void *more = malloc(size);
    if (!more || !old) return more;
    if (jit->nkept == jit->kept_cap) {
        uint32_t cap = jit->kept_cap ? 2 * jit->kept_cap : 16;
        void **kept = realloc(jit->kept, cap * sizeof *kept);
        if (!kept) { free(more); return NULL; }
        jit->kept = kept;
        jit->kept_cap = cap;
    }
    memcpy(more, old, had);
    jit->kept[jit->nkept++] = old;
    return more;
}
void jit_release(JitProgram *jit) {
    if (!jit) return;
    free_tables(jit);
    for (uint32_t i = 0; i < jit->nranges; i++) range_empty(&jit->ranges[i]);
    for (uint32_t i = 0; i < jit->nkept; i++) free(jit->kept[i]);
    free(jit->kept);
    free(jit->codes); free(jit->calls); free(jit->fill_from);
    free(jit->fatals); free(jit->ranges); free(jit->dying);
    free(jit->tramp_from); free(jit->tramp_to);
    if (jit->perf_map) fclose(jit->perf_map);
    jit_region_free(jit);
    free(jit);
}

#define JIT_COUNTS (JIT_PRIMS + PRIM__COUNT)
void jit_worker(VM *vm) {
    JitOwn *own = &vm->jit_own;
    /* the cache and its list of slots written, pages of their own from
       the system, zeroed, each touched when first written: not
       malloc's, whose arena a block this size would rearrange for
       everything the compiler allocates after it (jit.h) */
    char *seen = sys_mem_reserve(JIT_SEEN_BYTES, JIT_SEEN_ALIGN, NULL);
    if (!seen) vm_no_memory(vm, "JIT");
    own->seen = (struct LandingSeen *)seen;
    own->seen_used = (uint32_t *)(seen + (size_t)JIT_SEEN * sizeof *own->seen);
    if (vm->shared->jit.stats && !(own->counts = calloc(JIT_COUNTS, sizeof *own->counts))) vm_no_memory(vm, "JIT");
}
void jit_worker_release(VM *vm) {
    if (vm->jit_own.seen) sys_mem_release(vm->jit_own.seen, JIT_SEEN_BYTES);
    free(vm->jit_own.counts);
    memset(&vm->jit_own, 0, sizeof vm->jit_own);
}

void jit_h_called(VM *vm, Site *s, uint32_t f) {
    (void)vm;
    if (s->f0 == f) s->n0++;
    else if (s->f0 == UINT32_MAX) { s->f0 = f; s->n0 = 1; }
    else if (s->f1 == f) s->n1++;
    else if (s->f1 == UINT32_MAX) { s->f1 = f; s->n1 = 1; }
    else s->other++;
}

/* --jit-stats: the hottest sites of each kind */
static void print_profile(JitProgram *jit) {
    const char *kinds[3] = { "calls through a closure", "branches", "loops" };
    if (!jit->names) return;
#define NAME(f) (jit->names[(f)] ? jit->names[(f)] : "?")
    for (int kind = 0; kind < 3; kind++) {
        for (int k = 0; k < 6; k++) {
            uint32_t bf = UINT32_MAX, bs = 0;
            uint64_t best = 0;
            for (uint32_t f = 0; f < jit->nfuncs; f++)
                for (uint32_t i = 0; i < jit->codes[f].nsites; i++) {
                    Site *s = &jit->codes[f].sites[i];
                    if ((int)s->kind != kind) continue;
                    uint64_t n = s->kind == SITE_CALL ? s->n0 + s->n1 + s->other : s->kind == SITE_BRANCH ? s->n0 + s->n1 : s->n0;
                    if (n > best) { best = n; bf = f; bs = i; }
                }
            if (bf == UINT32_MAX || best == 0) break;
            if (k == 0) fprintf(stderr, "runevm: jit: the hottest %s:\n", kinds[kind]);
            Site *s = &jit->codes[bf].sites[bs];
            fprintf(stderr, "  %s at %u:", NAME(bf), s->pc);
            if (s->kind == SITE_CALL) {
                if (s->f0 != UINT32_MAX && s->f0 < jit->nfuncs) fprintf(stderr, " %s %llu", NAME(s->f0), (unsigned long long)s->n0);
                if (s->f1 != UINT32_MAX && s->f1 < jit->nfuncs) fprintf(stderr, ", %s %llu", NAME(s->f1), (unsigned long long)s->n1);
                if (s->other) fprintf(stderr, ", others %llu", (unsigned long long)s->other);
                fprintf(stderr, "\n");
            } else if (s->kind == SITE_BRANCH) fprintf(stderr, " taken %llu, not %llu\n", (unsigned long long)s->n0, (unsigned long long)s->n1);
            else fprintf(stderr, " %llu times round\n", (unsigned long long)s->n0);
            s->n0 = s->n1 = s->other = 0;   /* out of the running */
        }
    }
#undef NAME
}

void jit_depend(JitProgram *jit, uint32_t callee, uint32_t caller) {
    CodeObject *co = &jit->codes[callee];
    for (uint32_t i = 0; i < co->ncallers; i++) if (co->callers[i] == caller) return;
    if (co->ncallers == co->callers_cap) {
        uint32_t cap = co->callers_cap ? co->callers_cap * 2 : 4;
        uint32_t *c = realloc(co->callers, cap * sizeof *c);
        if (!c) return;   /* not recorded: the caller keeps jumping into dead code, which is the same code */
        co->callers = c;
        co->callers_cap = cap;
    }
    co->callers[co->ncallers++] = caller;
}

/* every slot of every worker's cache forgotten (JitOwn.seen): those
   written since the last time, emptied */
static void landings_forget(VM *vm) {
    FOR_WORKERS(vm, w) {
        JitOwn *own = &w->jit_own;
        for (uint32_t i = 0; i < own->nseen_used; i++) own->seen[own->seen_used[i]].word = 0;
        own->nseen_used = 0;
    }
}
void nat_load(VM *vm, JitProgram *jit);
static void dies(VM *vm, JitProgram *jit, uint32_t f);
static void invalidate_dying(VM *vm, JitProgram *jit);

static void stack_stubs(VM *vm, void *ctx) {
    (void)ctx;
    reg_frames_ret_word(vm);
    reg_barrier_arm(vm);
}
void jit_stubs_everywhere(VM *vm, JitProgram *jit) {
    VMShared *s = vm->shared;
    s->ret_tramp = jit->ret_tramp;
    s->ret_word = (Value)(uintptr_t)jit->ret_tramp + JIT_RET_BIAS;   /* (native-frames.md, M4) */
    s->barrier_stub = (Value)(uintptr_t)jit->barrier + JIT_RET_BIAS;   /* (M5) */
    vm_view(vm);
    reg_stacks_each(vm, stack_stubs, NULL);
}

static void jit_make(VM *vm, JitProgram *jit) {
    Program *p = &vm->prog;
    /* a world Runtime.restore made has a VM of its own, which the region's
       return trampoline is given again, and its frames with it (M6) */
    if (jit->ret_tramp && vm->shared->ret_tramp != jit->ret_tramp) jit_stubs_everywhere(vm, jit);
    /* the code made for the program before goes first: its frames return
       into the interpreter (jit_invalidate), since that code names the
       tables made again here. After Runtime.restore no frame returns into
       it; after a unit is loaded (Runtime.link, runtime/loader.c) the frames
       below the load do. */
    if (jit->codes) {
        for (uint32_t f = 0; f < jit->nfuncs; f++) dies(vm, jit, f);
        invalidate_dying(vm, jit);
        for (uint32_t i = 0; i < jit->nranges; i++) range_empty(&jit->ranges[i]);
    }
    free_tables(jit);
    free(jit->codes);
    jit->codes = calloc(p->nfuncs ? p->nfuncs : 1, sizeof(CodeObject));
    free(jit->fill_from);
    jit->fill_from = malloc((p->nfuncs ? p->nfuncs : 1) * sizeof *jit->fill_from);
    if (jit->fill_from) for (uint32_t i = 0; i < p->nfuncs; i++) jit->fill_from[i] = UINT32_MAX;
    if (!jit->codes) vm_no_memory(vm, "code objects");
    jit->nfuncs = p->nfuncs;
    jit->suspends = p->suspends;
    jit->reruns = p->reruns;
    jit->shares = among(vm);
    jit->compiled = 0;
    /* where calls go (M6): every function interpreted, its room */
    free(jit->calls);
    jit->calls = malloc((p->nfuncs ? p->nfuncs : 1) * sizeof *jit->calls);
    if (!jit->calls) vm_no_memory(vm, "code objects");
    for (uint32_t i = 0; i < p->nfuncs; i++) {
        jit->calls[i].entry = jit->call_interp;
        jit->calls[i].need = (uint64_t)p->funcs[i].nlocals + p->funcs[i].maxstack;
    }
    vm->shared->jit_calls = jit->calls;
    vm_view(vm);
    /* the code of the program before is left where it is: a frame of an
       image never returns into it, since its return word is not carried */
    landings_forget(vm);
    jit->code_used = jit->code_mem ? jit->code_used : 0;
    memset(jit->apply_shared, 0, sizeof jit->apply_shared);   /* (the program's stubs may be others) */
    jit->all_meta = 1;
    for (uint32_t i = 0; i < p->nfuncs; i++) if (!p->funcs[i].has_meta) jit->all_meta = 0;
    jit->profile = vm->shared->jit.profile;
    if (jit->profile) {
        jit->names = calloc(p->nfuncs ? p->nfuncs : 1, sizeof(char *));
        for (uint32_t i = 0; jit->names && i < p->nfuncs; i++) {
            size_t n = strlen(p->funcs[i].name);
            jit->names[i] = malloc(n + 1);
            if (jit->names[i]) memcpy(jit->names[i], p->funcs[i].name, n + 1);
        }
    }
    jit->calls_threshold = vm->shared->jit.calls ? vm->shared->jit.calls : DEFAULT_CALLS;
    jit->work_threshold = vm->shared->jit.work ? vm->shared->jit.work : DEFAULT_WORK;
    jit->stress = vm->shared->jit.stress;
    jit->deopt_stress = vm->shared->jit.deopt_stress;
    /* the native code made ahead of time (jit/aot.c: runevm --native, a
       native executable's): once, into the program it was made of, and
       before the JIT compiles a function, whose code jumps straight into a
       callee's as it then is; and the ranges of the code are in the order
       of their places (jit_landing_info), an executable's text below the
       region in its bss */
    if (!jit->native_loaded) { jit->native_loaded = 1; nat_load(vm, jit); }
    /* what each function's calls must fill, where one has no arity in the
       section: worked out now for all that have no native code (which needs
       nothing filled, nat_load), since a call through a closure then reads
       it from the table at run time */
    if (jit->fill_from && !jit->all_meta) for (uint32_t i = 0; i < p->nfuncs; i++) jit_fill_from(vm, jit, i);
    if (vm->shared->jit.mode == JIT_ALL) {
        /* --jit-only=LO-HI compiles functions LO to HI alone: for finding,
           by halving, a function whose code is wrong; =odd or =even
           compiles every other function, so that calls, returns and raises
           cross between the tiers both ways (scripts/check-jit.sh). An
           option, not a variable of the environment, which a program can
           read: --count must not see the difference. */
        uint32_t lo = 0, hi = p->nfuncs, step = 1;
        const char *only = vm->shared->jit.only;
        if (only) {
            unsigned long a = 0, b = 0;
            if (sscanf(only, "%lu-%lu", &a, &b) == 2 && a <= b) { lo = (uint32_t)a; hi = b < p->nfuncs ? (uint32_t)b + 1 : p->nfuncs; }
            else if (strcmp(only, "odd") == 0) { lo = 1; step = 2; }
            else if (strcmp(only, "even") == 0) { step = 2; }
        }
        for (uint32_t i = lo; i < hi; i += step) jit_tier_up(vm, jit, i);
    }
}

/* --jit-perf-map: a line per function compiled, in the form perf reads
   (tools/perf/Documentation/jit-interface.txt): start, size, name; the
   native code's functions are named jit3 */
void jit_perf_map(VM *vm, JitProgram *jit, uint32_t f) {
    if (!jit->perf_map) {
        char name[64];
        snprintf(name, sizeof name, "/tmp/perf-%lld.map", (long long)sys_getpid());
        jit->perf_map = fopen(name, "w");
        if (!jit->perf_map) return;
    }
    fprintf(jit->perf_map, "%llx %x jit%u:%s\n", (unsigned long long)(uintptr_t)jit->codes[f].code, (unsigned)jit->codes[f].size, (unsigned)jit->codes[f].tier, vm->prog.funcs[f].name);
    fflush(jit->perf_map);
}

/* the tier a function is compiled at: --jit-tier=N, else tier 2 under
   --jit=opt and tier 1 under the other modes (M9) */
static int tier_of(const VM *vm) {
    if (vm->shared->jit.tier) return (int)vm->shared->jit.tier;
    return vm->shared->jit.mode == JIT_OPT ? 2 : 1;
}
static void tier_up(VM *vm, JitProgram *jit, uint32_t f) {
    if (!jit_compile_tier(vm, jit, f, tier_of(vm)) && jit->code_used + (1u << 20) > jit->code_top) jit->full = 1;
    else if (vm->shared->jit.perf_map && jit->codes[f].entry) jit_perf_map(vm, jit, f);
}
/* ... by one worker of several (JitProgram.compiling). Any number may come to
   a function's threshold together: one compiles it, those that find the JIT
   taken go on interpreting and ask at the next call, and one that asked
   before the code was there and has the JIT after finds it. The time is the
   clock's, since the processor's is all threads'. */
static void tier_up_among(VM *vm, JitProgram *jit, uint32_t f) {
#if defined(__GNUC__)
    if (__atomic_load_n(&jit->compiling, __ATOMIC_RELAXED)) return;
    /* a region that is mapped once: nobody may run what a page has while a
       function is written into it. Before the JIT is taken, since nobody has
       it who is stopped */
    int stops = worlds(vm) && (!jit->code_mem || jit->region != JIT_REGION_TWICE);
    if (stops) world_stopped(vm);
    if (!__atomic_exchange_n(&jit->compiling, 1, __ATOMIC_ACQUIRE)) {
        if (!jit->full && !jit->codes[f].entry) {
            int64_t from = sys_clock_ns();
            tier_up(vm, jit, f);
            jit->compile_seconds += (double)(sys_clock_ns() - from) / 1e9;
        }
        __atomic_store_n(&jit->compiling, 0, __ATOMIC_RELEASE);
    }
    if (stops) world_go(vm);
#else
    (void)vm; (void)jit; (void)f;
#endif
}
void jit_tier_up(VM *vm, JitProgram *jit, uint32_t f) {
    if (jit->full || jit_code(&jit->codes[f])) return;
    if (jit->shares) { tier_up_among(vm, jit, f); return; }
    clock_t t0 = clock();
    tier_up(vm, jit, f);
    jit->compile_seconds += (double)(clock() - t0) / CLOCKS_PER_SEC;
}

const void *jit_osr(const CodeObject *co, uint32_t pc) {
    uint32_t lo = 0, hi = co->nosr;
    while (lo < hi) {
        uint32_t mid = lo + (hi - lo) / 2;
        if (co->osr_pcs[mid] < pc) lo = mid + 1;
        else if (co->osr_pcs[mid] > pc) hi = mid;
        else return co->code + co->osr_offs[mid];
    }
    return NULL;
}

/* the range of the code of function f, at lo: of no function (lo is the
   region's, and rises with the order of the compiles). Not with several
   workers, of whom one may be in the middle of that code, and make frames
   that return into it (jit_invalidate) */
static void range_dies(JitProgram *jit, uintptr_t lo) {
    if (jit->shares) return;
    uint32_t a = 0, b = jit->nranges;
    while (a < b) {
        uint32_t mid = a + (b - a) / 2;
        if (jit->ranges[mid].lo < lo) a = mid + 1;
        else b = mid;
    }
    if (a < jit->nranges && jit->ranges[a].lo == lo) range_empty(&jit->ranges[a]);
}
void jit_code_placed(VM *vm, JitProgram *jit, uint32_t f, const void *at, size_t size, uint32_t nlands, uint32_t *land_offs, uint32_t *land_pcs) {
    if (jit->nranges == jit->ranges_cap) {
        uint32_t cap = jit->ranges_cap ? 2 * jit->ranges_cap : 256;
        struct CodeRange *r = jit_grown(jit, jit->ranges, jit->nranges * sizeof *r, cap * sizeof *r);
        if (!r) vm_no_memory(vm, "code objects");
        JIT_SHOWS(jit->ranges, r);
        jit->ranges_cap = cap;
    }
    /* (whole before it is counted: jit_landing_info) */
    struct CodeRange *r = &jit->ranges[jit->nranges];
    r->lo = (uintptr_t)at;
    r->hi = (uintptr_t)at + size;
    r->func = f;
    r->nlands = nlands;
    r->land_offs = land_offs;
    r->land_pcs = land_pcs;
    JIT_SHOWS(jit->nranges, jit->nranges + 1);
}

/* A return word that is a landing: the code it is in by the ranges, and
   the call by the code's landings; the last asked kept, each in its slot
   of the JIT_SEEN (jit.h). Another worker may be adding a range: the number
   first, then the array, which has as many at least */
int jit_landing_info(VM *vm, Value w, uint32_t *func, uint32_t *pc) {
    JitProgram *jit = vm->shared->jit_program;
    uint32_t nranges = jit ? JIT_SEES(jit->nranges) : 0;
    if (!nranges) return 0;
    const struct CodeRange *ranges = JIT_SEES(jit->ranges);
    JitOwn *own = &vm->jit_own;
    uint32_t slot = jit_seen_slot(w);
    struct LandingSeen *seen = own->seen ? &own->seen[slot] : NULL;
    if (seen && seen->word == w) { *func = seen->func; *pc = seen->pc; return 1; }
    uintptr_t at = (uintptr_t)w - JIT_RET_BIAS;
    uint32_t a = 0, b = nranges;
    while (a < b) {   /* the last range at or below at */
        uint32_t mid = a + (b - a) / 2;
        if (ranges[mid].lo <= at) a = mid + 1;
        else b = mid;
    }
    if (a == 0) return 0;
    const struct CodeRange *r = &ranges[a - 1];
    if (at >= r->hi || r->func == UINT32_MAX || r->func >= jit->nfuncs) return 0;
    uint32_t off = (uint32_t)(at - r->lo), x = 0, y = r->nlands;
    while (x < y) {
        uint32_t mid = x + (y - x) / 2;
        if (r->land_offs[mid] < off) x = mid + 1;
        else y = mid;
    }
    if (x == r->nlands || r->land_offs[x] != off) return 0;
    *func = r->func;
    *pc = r->land_pcs[x];
    own->walked_landings++;
    if (!seen) return 1;
    if (!seen->word) own->seen_used[own->nseen_used++] = slot;   /* (at most JIT_SEEN: a slot once, till forgotten) */
    seen->word = w; seen->func = *func; seen->pc = *pc;
    seen->below = REG_HEADER + vm_compiled_slots(&vm->prog.funcs[*func]);
    return 1;
}

/* Invalidation, in three steps: what dies is marked, f and every function
   whose code jumps straight into code that dies; the stacks are walked,
   once, every address of that code taken out of them, while its landings
   can still be read; and its code objects are emptied. */
static void dies(VM *vm, JitProgram *jit, uint32_t f) {
    CodeObject *co = &jit->codes[f];
    if (!co->entry || co->dying) return;
    if (jit->ndying == jit->dying_cap) {
        uint32_t cap = jit->dying_cap ? 2 * jit->dying_cap : 64;
        uint32_t *d = realloc(jit->dying, cap * sizeof *d);
        if (!d) vm_no_memory(vm, "code objects");
        jit->dying = d;
        jit->dying_cap = cap;
    }
    co->dying = 1;
    jit->dying[jit->ndying++] = f;
}
/* one stack: the frames that return into the code that dies return to the
   interpreter, told where by the code's landings (native-frames.md, M4),
   and its handlers are the interpreter's */
static void stack_leaves_dying(VM *vm, void *ctx) {
    JitProgram *jit = ctx;
    jit->walked_stacks++;
    jit->walked_frames += reg_frames_to_interpreter(vm, jit->codes);
    jit->walked_handlers += vm->hp;
    if (vm->frames_active && jit->codes[vm->func].dying) vm->fiber->at = NULL;
    for (size_t i = 0; i < vm->hp; i++)
        if (vm->handlers[i].native && jit->codes[vm->handlers[i].func].dying) vm->handlers[i].native = NULL;
}
static void code_dies(JitProgram *jit, uint32_t f) {
    CodeObject *co = &jit->codes[f];
    range_dies(jit, (uintptr_t)co->code);
    free(co->param_home);
    co->param_home = NULL;
    co->nparams = 0;
    co->reg_entry = -1;
    co->entry = NULL;
    co->code = NULL;
    jit->calls[f].entry = jit->call_interp;   /* calls go to the interpreter (M6) */
    co->tier = 0;
    co->calls = co->work = 0;
    free(co->osr_pcs); free(co->osr_offs);
    co->osr_pcs = co->osr_offs = NULL;
    co->nosr = 0;
    jit->dead_bytes += co->size;
    co->size = 0;
    free(co->callers);
    co->ncallers = co->callers_cap = 0;
    co->callers = NULL;
    co->dying = 0;
    jit->invalidated++;
}
static void invalidate_dying(VM *vm, JitProgram *jit) {
    if (!jit->ndying) return;
    /* (the list grows as it is read) */
    for (uint32_t k = 0; k < jit->ndying; k++) {
        const CodeObject *co = &jit->codes[jit->dying[k]];
        for (uint32_t i = 0; i < co->ncallers; i++) dies(vm, jit, co->callers[i]);
    }
    jit->invalidations++;
    reg_stacks_each(vm, stack_leaves_dying, jit);
    for (uint32_t k = 0; k < jit->ndying; k++) code_dies(jit, jit->dying[k]);
    jit->ndying = 0;
    landings_forget(vm);
}
void jit_invalidate(VM *vm, JitProgram *jit, uint32_t f) {
    dies(vm, jit, f);
    invalidate_dying(vm, jit);
}
void jit_stress(VM *vm, JitProgram *jit, uint32_t f) {
    if (worlds(vm)) world_stopped(vm);
    jit_invalidate(vm, jit, f);
    if (worlds(vm)) world_go(vm);
}

/* The program grew: a unit was loaded (runtime/loader.c, load_unit_mem),
   whose functions come after the ones the tables have. The tables grow,
   and what is compiled stays: compiled code reads the tables' places from
   the JitProgram and the VM when it runs (emit.c, entry_of,
   closure_function), so the tables may move. Where the unit is the first
   with suspensions, or the first with lazy ML's, the code goes all the
   same: a raise compiled for a program without them would not see whose it
   leaves (emit.c, emit_RAISE). */
static void jit_grow(VM *vm, JitProgram *jit) {
    Program *p = &vm->prog;
    uint32_t old = jit->nfuncs, n = p->nfuncs;
    if (jit->suspends != p->suspends || jit->reruns != p->reruns) {
        /* (native code, tier 3, raises in C) */
        for (uint32_t f = 0; f < old; f++) if (jit->codes[f].tier != 3) dies(vm, jit, f);
        invalidate_dying(vm, jit);
        jit->suspends = p->suspends;
        jit->reruns = p->reruns;
    }
    CodeObject *codes = realloc(jit->codes, n * sizeof(CodeObject));
    if (!codes) vm_no_memory(vm, "code objects");
    jit->codes = codes;
    memset(codes + old, 0, (n - old) * sizeof(CodeObject));
    CallInfo *calls = realloc(jit->calls, n * sizeof(CallInfo));
    if (!calls) vm_no_memory(vm, "code objects");
    jit->calls = calls;
    for (uint32_t i = old; i < n; i++) {
        calls[i].entry = jit->call_interp;
        calls[i].need = (uint64_t)p->funcs[i].nlocals + p->funcs[i].maxstack;
    }
    vm->shared->jit_calls = calls;
    vm_view(vm);
    if (jit->fill_from) {
        uint32_t *fill = realloc(jit->fill_from, n * sizeof *fill);
        if (!fill) vm_no_memory(vm, "code objects");
        jit->fill_from = fill;
        for (uint32_t i = old; i < n; i++) fill[i] = UINT32_MAX;
    }
    if (jit->names) {
        char **names = realloc(jit->names, n * sizeof *names);
        if (!names) vm_no_memory(vm, "code objects");
        jit->names = names;
        for (uint32_t i = old; i < n; i++) {
            size_t len = strlen(p->funcs[i].name);
            names[i] = malloc(len + 1);
            if (names[i]) memcpy(names[i], p->funcs[i].name, len + 1);
        }
    }
    jit->nfuncs = n;
    for (uint32_t i = old; i < n; i++) if (!p->funcs[i].has_meta) jit->all_meta = 0;
    if (jit->fill_from && !jit->all_meta) for (uint32_t i = 0; i < n; i++) jit_fill_from(vm, jit, i);   /* (those it has are kept) */
    if (vm->shared->jit.mode == JIT_ALL && !vm->shared->jit.only)
        for (uint32_t i = old; i < n; i++) jit_tier_up(vm, jit, i);
}

JitProgram *jit_program(VM *vm) {
    if (vm->shared->jit.mode == JIT_DEFAULT) vm->shared->jit.mode = JIT_DEFAULT_MODE;
    if (vm->shared->jit.mode == JIT_OFF) {
        /* native code (runevm --native) is placed among the JIT's */
        if (vm->shared->jit.native || vm->shared->linked) { fprintf(stderr, "runevm: --native: not with --jit=off\n"); vm_stop(vm, 2); }
        return NULL;
    }
    /* native code is never taken back: its frames are not the bytecode's,
       which the interpreter would take them up as (jit_invalidate) */
    if ((vm->shared->jit.native || vm->shared->linked) && vm->shared->jit.stress) { fprintf(stderr, "runevm: --native: not with --jit-stress\n"); vm_stop(vm, 2); }
    JitProgram *jit = vm->shared->jit_program;
    if (!jit) {
        jit = vm->shared->jit_program = calloc(1, sizeof(JitProgram));
        if (!jit) vm_no_memory(vm, "JIT");
        jit->stats = vm->shared->jit.stats;
        FOR_WORKERS(vm, w) jit_worker(w);
        const char *fast = getenv("RUNE_JIT_APPLY_FAST");
        jit->apply_fast = !(fast && *fast == '0');
    }
    if (jit->epoch == vm->prog_epoch && jit->nfuncs < vm->prog.nfuncs) jit_grow(vm, jit);
    else if (jit->epoch != vm->prog_epoch || jit->nfuncs != vm->prog.nfuncs) {
        jit_make(vm, jit);
        jit->epoch = vm->prog_epoch;
    }
    return jit;
}

void jit_workers(VM *vm) {
    JitProgram *jit = RUNE_JIT && !vm->shared->trace ? jit_program(vm) : NULL;
    if (!jit) return;
    FOR_WORKERS(vm, k) if (!k->jit_own.seen) jit_worker(k);
    /* the region and its stubs, which the frames of every stack return
       through from here on */
    if (jit->code_mem || jit->full) return;
    while (!world_stop(vm)) { }
    (void)jit_region_init(vm, jit);
    world_go(vm);
}

int jit_run(VM *vm, JitProgram *jit, const void *at) {
    int (*enter)(VM *, const void *);
    memcpy(&enter, &jit->enter_at, sizeof enter);
    int r = enter(vm, at);
    vm->top_frame = NULL;   /* what compiled code said is live is of no frame the interpreter runs (VM.top_live, M6) */
    if (r == RUN_INTERP || r == RUN_STAY) vm->jit_own.handed_interp++;
    return r;
}

void jit_print_stats(VM *vm) {
    JitProgram *jit = vm->shared->jit_program;
    if (!jit) return;
    /* what each worker counted, summed */
    JitOwn t;
    uint64_t counts[JIT_COUNTS];
    memset(&t, 0, sizeof t);
    memset(counts, 0, sizeof counts);
    FOR_WORKERS(vm, w) {
        const JitOwn *own = &w->jit_own;
        t.handed_native += own->handed_native; t.handed_interp += own->handed_interp;
        t.osr_entries += own->osr_entries; t.deopts += own->deopts;
        t.walked_landings += own->walked_landings;
        for (int i = 0; own->counts && i < JIT_COUNTS; i++) counts[i] += own->counts[i];
    }
#ifdef RUNE_JIT_CONV
    {   /* the conversions compiled code made, by the instruction that made them (masm.c) */
        extern uint64_t jit_conv[3][256][13];
        static const char *const ctx[3] = { "own", "writeback", "reload" };
        fprintf(stderr, "runevm: conv: context instruction real-decode real-encode real-box num-decode num-encode num-box "
                "load-real-slot load-any load-other load-tier1 store-real-home store-real-slot store-num\n");
        for (int c = 0; c < 3; c++)
            for (int op = 0; op < 256; op++) {
                const uint64_t *n = jit_conv[c][op];
                uint64_t any = 0;
                for (int k = 0; k < 13; k++) any |= n[k];
                if (!any) continue;
                fprintf(stderr, "runevm: conv: %s %s", ctx[c], op < ROP__COUNT ? rop_names[op] : "?");
                for (int k = 0; k < 13; k++) fprintf(stderr, " %llu", (unsigned long long)n[k]);
                fprintf(stderr, "\n");
            }
        extern uint64_t jit_conv_prim[PRIM__COUNT][2];
        for (int p = 0; p < PRIM__COUNT; p++)
            if (jit_conv_prim[p][0] | jit_conv_prim[p][1])
                fprintf(stderr, "runevm: convprim: %s %llu %llu\n", prim_names[p],
                        (unsigned long long)jit_conv_prim[p][0], (unsigned long long)jit_conv_prim[p][1]);
    }
#endif
    fprintf(stderr, "runevm: jit: %llu of %u functions compiled (%llu at tier 2) in %.3f s, %llu bytes of code (%llu dead); handed to native code %llu times, back %llu; entered mid-way %llu times, left mid-way %llu; %llu invalidated\n",
            (unsigned long long)jit->compiled, jit->nfuncs, (unsigned long long)jit->compiled_opt, jit->compile_seconds, (unsigned long long)jit->code_used,
            (unsigned long long)jit->dead_bytes, (unsigned long long)t.handed_native, (unsigned long long)t.handed_interp,
            (unsigned long long)t.osr_entries, (unsigned long long)t.deopts, (unsigned long long)jit->invalidated);
    /* what is compiled is compiled once, unless its code was taken away */
    uint64_t again = jit->compiled - jit->invalidated;
    for (uint32_t i = 0; i < jit->nfuncs; i++) again -= jit->codes[i].entry && jit->codes[i].tier != 3;
    if (again) fprintf(stderr, "runevm: jit: %llu functions compiled that had code\n", (unsigned long long)again);
    if (jit->invalidations)
        fprintf(stderr, "runevm: jit: code invalidated %llu times, for which %llu stacks, %llu frames and %llu handlers were walked\n",
                (unsigned long long)jit->invalidations, (unsigned long long)jit->walked_stacks,
                (unsigned long long)jit->walked_frames, (unsigned long long)jit->walked_handlers);
    if (jit->code_mem)
        fprintf(stderr, "runevm: jit: the code's memory is mapped %s; %llu changes of a page's protection since it was made\n",
                jit->region == JIT_REGION_TWICE ? "twice, to write and to run" : "once", (unsigned long long)jit->protections);
    else if (jit->full) fprintf(stderr, "runevm: jit: no memory for code: the system refuses it, and nothing is compiled\n");
    fprintf(stderr, "runevm: jit: the walks of the frames looked up %llu return words in the code's tables\n", (unsigned long long)t.walked_landings);
#ifdef RUNE_ALLOC_RUNS
    {
        extern uint64_t jit_alloc_runs[2];
        fprintf(stderr, "runevm: jit: %llu inline allocations in %llu runs that allocate\n",
                (unsigned long long)jit_alloc_runs[0], (unsigned long long)jit_alloc_runs[1]);
    }
#endif
    if (vm->barrier_runs)
        fprintf(stderr, "runevm: jit: the stack's return barrier: %llu returns through it\n", (unsigned long long)vm->barrier_runs);
    if (jit->homes_wanted[0] | jit->homes_wanted[1] | jit->homes_too_large) {
        static const char *const kinds[2] = { "general", "real" };
        for (int k = 0; k < 2; k++)
            if (jit->homes_wanted[k]) {
                /* what 1, 2, ... homes would hold, by use, to the first number that holds all */
                uint64_t all = 0, sum = 0;
                for (int i = 0; i < 32; i++) all += jit->homes_weight[k][i];
                fprintf(stderr, "runevm: jit: tier 2's homes, %s: %llu of %llu registers have one; by use,", kinds[k],
                        (unsigned long long)jit->homes_given[k], (unsigned long long)jit->homes_wanted[k]);
                for (int i = 0; i < 32 && sum < all; i++) {
                    sum += jit->homes_weight[k][i];
                    fprintf(stderr, " %d: %.1f%%", i + 1, 100.0 * (double)sum / (double)all);
                }
                fprintf(stderr, "\n");
            }
        if (jit->homes_too_large)
            fprintf(stderr, "runevm: jit: tier 2's homes: %llu functions of more than 64 registers have none\n", (unsigned long long)jit->homes_too_large);
    }
    if (jit->profile) print_profile(jit);
    if (counts[JIT_DIV_CONST] || counts[JIT_DIV_VAR])
        fprintf(stderr, "runevm: jit: divisions in code: %llu by a constant, %llu by a divisor read when they run\n",
                (unsigned long long)counts[JIT_DIV_CONST], (unsigned long long)counts[JIT_DIV_VAR]);
    if (counts[JIT_EQ_CALLS])
        fprintf(stderr, "runevm: jit: poly_eq: %llu calls from code, %llu walked by values_equal in C (%.2f%%)\n",
                (unsigned long long)counts[JIT_EQ_CALLS], (unsigned long long)counts[JIT_EQ_WALKED],
                100.0 * (double)counts[JIT_EQ_WALKED] / (double)counts[JIT_EQ_CALLS]);
    if (counts[JIT_PUSHES] || counts[JIT_RAISES])
        fprintf(stderr, "runevm: jit: %llu handlers pushed by code, %llu of them in C; %llu raises, %llu of them in C\n",
                (unsigned long long)counts[JIT_PUSHES], (unsigned long long)counts[JIT_PUSHES_C],
                (unsigned long long)counts[JIT_RAISES], (unsigned long long)counts[JIT_RAISES_C]);
    if (counts[JIT_THUNKS])
        fprintf(stderr, "runevm: jit: %llu times code took a suspension under evaluation or updated it, %llu of them in C\n",
                (unsigned long long)counts[JIT_THUNKS], (unsigned long long)counts[JIT_THUNKS_C]);
    /* the primitives called from code, most called first: what is not in
       line yet, or in line and out of its fast case */
    uint64_t *prims = &counts[JIT_PRIMS], total = 0;
    for (int p = 0; p < PRIM__COUNT; p++) total += prims[p];
    if (total) {
        fprintf(stderr, "runevm: jit: %llu primitives called from code:", (unsigned long long)total);
        for (int k = 0; k < 8; k++) {
            int best = -1;
            for (int p = 0; p < PRIM__COUNT; p++) if (prims[p] && (best < 0 || prims[p] > prims[best])) best = p;
            if (best < 0) break;
            fprintf(stderr, " %s %llu", prim_names[best], (unsigned long long)prims[best]);
            prims[best] = 0;
        }
        fprintf(stderr, "\n");
    }
}

/* A function of no arguments that returns 42, as this machine's code, or
   nothing where no machine is known here: the executable memory of the
   system layer, written, made executable and run. */
int jit_check(void) {
#if defined(__x86_64__) || defined(_M_X64)
    static const unsigned char code[] = { 0xb8, 42, 0, 0, 0, 0xc3 };       /* mov eax, 42; ret */
#elif defined(__aarch64__)
    static const unsigned char code[] = { 0x40, 0x05, 0x80, 0x52, 0xc0, 0x03, 0x5f, 0xd6 };   /* mov w0, #42; ret */
#else
    static const unsigned char code[] = { 0 };
    printf("jit-check: no code for this machine\n");
    return 0;
#endif
    /* as the JIT asks for it: mapped twice, else once (JitRegion) */
    size_t size = 65536;
    char said[SYS_ERROR_MSG];
    void *write = NULL;
    unsigned char *mem = sys_code_twice(size, NULL, &write);
    int twice = mem != NULL;
    if (!twice) {
        sys_error_msg(sys_errno(), said, sizeof said);
        printf("jit-check: memory for code cannot be mapped twice (%s): it is mapped once, and its protection changes\n", said);
        write = mem = sys_code_alloc(size);
    }
    if (!mem) { sys_error_msg(sys_errno(), said, sizeof said); printf("jit-check: cannot allocate executable memory: %s\n", said); return 1; }
    memcpy(write, code, sizeof code);
    if (!twice && !sys_code_protect(mem, size, 1)) { sys_error_msg(sys_errno(), said, sizeof said); printf("jit-check: cannot make the memory executable: %s\n", said); return 1; }
    sys_code_flush(mem, size);
    /* an object pointer is not a function pointer in ISO C: the bytes of
       one become the other through memcpy */
    int (*f)(void);
    void *at = mem;
    memcpy(&f, &at, sizeof f);
    int got = f();
    if (twice) sys_code_twice_free(mem, write, size);
    else sys_code_free(mem, size);
    if (got != 42) { printf("jit-check: the code answered %d, not 42\n", got); return 1; }
    printf("jit-check: ok\n");
    return 0;
}

/* the native code made ahead of time (lib/native; ir-and-optimization
   M13): x86-64 alone */
#if defined(__x86_64__) || (defined(__aarch64__) && !defined(_WIN32))
#include "jit/aot.c"
#else
void nat_load(VM *vm, JitProgram *jit) {
    (void)jit;
    if (vm->shared->jit.native || vm->shared->linked) { fprintf(stderr, "runevm: --native: no native code on this machine\n"); vm_stop(vm, 2); }
}
#endif

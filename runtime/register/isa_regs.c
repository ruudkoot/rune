/* What of runtime/register is the register bytecode's (src/isa/regs.sml): the check of
   a program's code, its disassembly, and the fingerprint its .rbc files and
   images carry. It takes the place of runtime/stack/isa_stack.c, which build/librune.a
   holds for runevm-stack: a definition here is taken before the archive's. */
#include "regvm.h"
#include "fiber.h"
#include "jit.h"
#include "live.h"

const uint32_t isa_fingerprint = REG_ISA_FINGERPRINT;
const char isa_image_magic[ISA_IMAGE_MAGIC_SIZE] = "runevm image 19 isa " REG_ISA_FINGERPRINT_HEX;

static int fail(char *err, size_t errlen, const char *msg) {
    snprintf(err, errlen, "%s", msg);
    return 0;
}

/* Is v, an operand of this kind of instruction op, one the program
   allows? A register is one of the frame's; the rest are as in the stack
   bytecode: a tag one an object's header holds, but CON0's and
   JUMPIFNOTTAG's, which may be a nullary constructor's, an immediate
   (runtime/value.h, TAG_BOXED_MAX and TAG_IMM_MAX). */
static int operand_ok(const Program *p, uint32_t fi, int op, int kind, int32_t v) {
    switch ((enum RegOperandKind)kind) {
    case RK_REGISTER: return v >= 0 && (uint32_t)v < p->funcs[fi].nlocals;
    case RK_CONSTANT: return v >= 0 && (uint32_t)v < p->nconsts;
    case RK_STRING_CONSTANT: return v >= 0 && (uint32_t)v < p->nconsts && val_is(p->consts[v], T_PTR);
    case RK_IMMEDIATE: return 1;
    case RK_TAG: return v >= 0 && v <= (op == ROP_CON0 || op == ROP_JUMPIFNOTTAG ? TAG_IMM_MAX : TAG_BOXED_MAX);
    case RK_ENV_SLOT: return v >= 0;
    case RK_GLOBAL: return v >= 0 && (uint32_t)v < p->nglobals;
    case RK_FUNCTION: return v >= 0 && (uint32_t)v < p->nfuncs;
    case RK_LABEL: case RK_HANDLER_LABEL: return 1;     /* checked below, once every start is known */
    case RK_PRIMITIVE: return v >= 0 && v < PRIM__COUNT;
    case RK_COUNT: return v >= 0 && v <= 1000000;
    case RK_FIELD: return v >= 0;
    case RK_BUILTIN_EXN: return v >= 0 && v < NUM_BUILTIN_EXNS;
    default: return 0;
    }
}

/* One that the VM makes of the K arguments a closure takes and the R that
   are left is found by its name, a file's as well as its own
   (apply_table): it has a register for each of them and for the closure,
   and no more of them than a call may give. */
static int apply_sound(const Program *p, uint32_t f) {
    unsigned k, r;
    if (!is_apply(p, f) || sscanf(p->funcs[f].name, "<apply %u %u>", &k, &r) != 2) return 1;
    return k >= 1 && r >= 1 && k <= APPLY_MOST && r < APPLY_MOST && k + r < p->funcs[f].nlocals;
}

/* What the runtime keeps of a program's code beside it (Function.maxstack
   and reads_closure; Program's reruns, suspends, apply_amax and
   apply_nmax), worked out an instruction at a time, from the first
   function's on: by the check of the code below, and by program_facts,
   which reads the code of a program that is trusted and checks nothing.
   maxstack is how deep a function's stack goes above its registers: the
   arguments of a primitive, or the one value a call returns and a raise
   leaves for CATCH. */
typedef struct Facts {
    Program *p;
    uint32_t fi;         /* the function the walk is in */
    int updates, holes;  /* whether it says UPDATE, and BLACKHOLE (Program's reruns) */
} Facts;
static void facts_begin(Facts *f, Program *p, uint32_t first) {
    f->p = p; f->fi = first; f->updates = f->holes = 0;
    for (uint32_t i = first; i < p->nfuncs; i++) { p->funcs[i].maxstack = 1; p->funcs[i].reads_closure = 0; }
    if (first == 0) p->reruns = p->suspends = p->spawns = 0;
}
/* the walk leaves the function it is in */
static void facts_leave(Facts *f) {
    if (f->updates && !f->holes) f->p->reruns = 1;
    f->updates = f->holes = 0;
}
/* the instruction at `at`, whose list has n registers; inlined into both
   walks, since a call for each instruction adds four in a hundred to what
   the load of a program costs */
#if defined(__GNUC__)
__attribute__((always_inline))
#endif
static inline void facts_of(Facts *f, const uint8_t *at, uint32_t n) {
    Program *p = f->p;
    Function *fn = &p->funcs[f->fi];
    switch (at[0]) {
    case ROP_PRIMPUSH:
        if (read_i32(at + 1) == PRIM_fiber_spawn) p->spawns = 1;
        /* fall through */
    case ROP_PRIM:
        if (n > fn->maxstack) fn->maxstack = n;
        break;
    /* a call through a closure puts the closure and its arguments above the
       registers where it takes the general path (D15 C, reg_apply) */
    case ROP_CALL: case ROP_TAILCALL:
        if (2 > fn->maxstack) fn->maxstack = 2;
        break;
    /* and the most a program needs of the general path's functions: those
       functions' own calls are none of it (vm_isa_after_load) */
    case ROP_CALLN: case ROP_TAILCALLN:
        if (n + 1 > fn->maxstack) fn->maxstack = n + 1;
        if (n > p->apply_nmax && !is_apply(p, f->fi)) p->apply_nmax = n;
        break;
    case ROP_CLOSUREN: {
        uint32_t arity = (uint32_t)read_i32(at + 9);
        if (arity > p->apply_amax) p->apply_amax = arity;
        break;
    }
    /* what reads the frame's closure (ReadsClosure, src/isa/regs.sml): its
       captures, itself, or the suspension a suspension's code makes under
       evaluation and updates */
    case ROP_UPDATE: f->updates = 1; p->suspends = 1; fn->reads_closure = 1; break;
    case ROP_BLACKHOLE: f->holes = 1; p->suspends = 1; fn->reads_closure = 1; break;
    case ROP_ENV: case ROP_SELF: fn->reads_closure = 1; break;
    default: break;
    }
}

int program_facts(Program *p, char *err, size_t errlen) {
    Facts f;
    facts_begin(&f, p, 0);
    for (uint32_t pc = p->funcs[0].code_offset; f.fi < p->nfuncs; f.fi++) {
        uint32_t end = p->funcs[f.fi].code_end;
        while (pc < end && end <= p->code_len) {
            const uint8_t *at = p->code + pc;
            uint8_t op = at[0];
            uint32_t left = end - pc;
            if (op >= ROP__COUNT || left < 1 + 4 * (uint32_t)rop_nfixed[op]) break;
            uint32_t n = rop_list_length(at);
            uint64_t len = 1 + 4 * ((uint64_t)rop_nfixed[op] + n);
            if (len > left) break;
            facts_of(&f, at, n);
            pc += (uint32_t)len;
        }
        if (pc != end) { snprintf(err, errlen, "damaged bytecode at %u", pc); return 0; }
        facts_leave(&f);
    }
    return 1;
}

/* Where every instruction of a program begins, or NULL and a message: the
   opcodes, the operands by their kinds (a register below the frame's
   number, every register of a list among them), the jump targets, which
   stay in their function, and the function entries. A .rbc and an image
   are untrusted input alike. On the way it works out the facts above, the
   deepest stack among them: the loop's pushes do not check
   (runtime/register/interp.c), which this is what makes safe.

   Nothing lies above a frame's registers but between a call, or a
   primitive's PRIMPUSH, and the RESULT after it, and between a raise and
   the CATCH that the handler begins with. So the balance of the stack needs
   no walk along the ways through the code: a RESULT follows a call and
   nothing else does, no jump goes to one, and a CATCH is come to by a raise
   alone. What a function has of handlers needs one (handlers_walk), which
   few functions have to be given.

   validate_program_from checks the functions from first on, and the code
   from where the first of them begins, which is what a unit appended to
   the program brings (runtime/loader.c, load_unit_mem): what is before it
   was checked when it came. Its result is indexed from that place. */

uint8_t *validate_program(Program *p, char *err, size_t errlen) {
    return validate_program_from(p, 0, err, errlen);
}

/* what the check says of a byte of the code where an instruction begins */
enum { START = 1,
       START_ENTRY = 2,      /* a JUMP of a switch's table: nothing but the SWITCH comes to it */
       START_HANDLES = 4 };  /* the first of a function that says PUSHHANDLER or POPHANDLER */

/* whether the instruction after one of this opcode is come to from it */
static int goes_on(int op) {
    switch (rop_flow[op]) {
    case FLOW_JUMP: case FLOW_TAILCALL: case FLOW_RETURN: case FLOW_RAISE: case FLOW_HALT: return 0;
    default: return 1;
    }
}
/* whether it leaves a value on the stack, for the RESULT after it */
static int leaves_result(int op) { return rop_flow[op] == FLOW_CALL || op == ROP_PRIMPUSH; }

/* How many handlers of function fi are installed at each instruction that
   it can reach from its entry (held, by how far from its start; -1 where
   no way leads), or 0 and a message: the same whichever way it is reached,
   one at least where one is removed, and none where the function is left,
   so that a raise finds none but those of the frames there are (vm_raise,
   which does not check). `work` has room for as many places as the function
   has bytes. Called once the rest of the function is known to be sound. */
static int handlers_walk(const Program *p, uint32_t fi, int32_t *held, uint32_t *work, char *err, size_t errlen) {
    const Function *fn = &p->funcs[fi];
    const uint32_t from = fn->code_offset;
    size_t nwork = 0;
    for (uint32_t i = 0; i < fn->code_end - from; i++) held[i] = -1;
    held[0] = 0;
    work[nwork++] = from;
#define GOES(to_, n_) do { \
        uint32_t t_ = (to_); \
        int32_t *old_ = &held[t_ - from]; \
        if (*old_ < 0) { *old_ = (n_); work[nwork++] = t_; } \
        else if (*old_ != (n_)) { \
            snprintf(err, errlen, "%d and %d handlers are installed at %u", *old_, (n_), t_); \
            return 0; \
        } \
    } while (0)
    while (nwork) {
        uint32_t pc = work[--nwork];
        const uint8_t *at = p->code + pc;
        uint8_t op = at[0];
        uint32_t len = rop_length(at);
        int32_t n = held[pc - from];
        if (op == ROP_PUSHHANDLER) {
            GOES((uint32_t)read_i32(at + 1), n);
            n++;
        } else if (op == ROP_POPHANDLER) {
            if (n == 0) { snprintf(err, errlen, "a handler removed at %u where none is installed", pc); return 0; }
            n--;
        } else if (n > 0 && (rop_flow[op] == FLOW_RETURN || rop_flow[op] == FLOW_TAILCALL)) {
            snprintf(err, errlen, "a handler still installed where %s is left at %u", fn->name, pc);
            return 0;
        }
        if (rop_flow[op] == FLOW_SWITCH) {
            uint32_t m = (uint32_t)read_i32(at + 5);
            for (uint32_t k = 0; k < m; k++) GOES((uint32_t)read_i32(at + len + 5 * k + 1), n);
            GOES(pc + len + 5 * m, n);
            continue;
        }
        for (int k = 0; k < rop_nfixed[op]; k++)
            if (rop_kinds[op][k] == RK_LABEL) GOES((uint32_t)read_i32(at + 1 + 4 * k), n);
        if (goes_on(op)) GOES(pc + len, n);
    }
#undef GOES
    return 1;
}
/* the room of handlers_walk for the largest of the functions from first on
   that say something of a handler, or 0; *any whether one does */
static int handlers_room(const Program *p, uint32_t first, const uint8_t *starts, int32_t **held, uint32_t **work, int *any) {
    const uint32_t base = p->funcs[first].code_offset;
    size_t most = 0;
    *held = NULL; *work = NULL;
    for (uint32_t i = first; i < p->nfuncs; i++) {
        size_t n = p->funcs[i].code_end - p->funcs[i].code_offset;
        if ((starts[p->funcs[i].code_offset - base] & START_HANDLES) && n > most) most = n;
    }
    if (!(*any = most > 0)) return 1;
    *held = malloc(most * sizeof **held);
    *work = malloc(most * sizeof **work);
    return *held && *work;
}

uint8_t *validate_program_from(Program *p, uint32_t first, char *err, size_t errlen) {
    if (first >= p->nfuncs) { fail(err, errlen, "no function to check"); return NULL; }
    /* what a frame's info word holds (regvm.h, reg_info) */
    if (p->nfuncs >= (UINT32_C(1) << 30) || p->code_len >= (UINT32_C(1) << 31)) { fail(err, errlen, "a program too large"); return NULL; }
    const uint32_t base = p->funcs[first].code_offset;
    for (uint32_t i = first; i < p->nfuncs; i++) {
        if (p->funcs[i].code_offset >= p->code_len) { fail(err, errlen, "function offset out of range"); return NULL; }
        if (i > 0 && p->funcs[i].code_offset <= p->funcs[i - 1].code_offset) {
            snprintf(err, errlen, p->funcs[i].code_offset < p->funcs[i - 1].code_offset ? "functions out of order" : "a function without code");
            return NULL;
        }
        if (p->funcs[i].nlocals < 1 || p->funcs[i].nlocals > 1000000) { fail(err, errlen, "bad frame size"); return NULL; }
        uint32_t end = (i + 1 < p->nfuncs) ? p->funcs[i + 1].code_offset : p->code_len;
        if (p->funcs[i].code_end != end) { fail(err, errlen, "function does not end where the next begins"); return NULL; }
    }
    if (first > 0 && p->funcs[first - 1].code_end != base) { fail(err, errlen, "function does not end where the next begins"); return NULL; }
    uint8_t *starts = calloc(p->code_len - base + 1, 1);
    if (!starts) { fail(err, errlen, "out of memory"); return NULL; }
    Facts facts;
    facts_begin(&facts, p, first);
    uint32_t fi = first;
    uint32_t pc = base;
    int before = -1;           /* the opcode of the instruction before in this function, or -1 */
    uint64_t table_end = 0;    /* where the table of the last SWITCH ends */
#define REFUSE(...) do { free(starts); snprintf(err, errlen, __VA_ARGS__); return NULL; } while (0)
    for (;; ) {
        /* the end of a function: its last instruction does not go on */
        if (pc >= p->funcs[fi].code_end) {
            if (before >= 0 && goes_on(before)) REFUSE("the code runs off the end of %s", p->funcs[fi].name);
            facts_leave(&facts);
            before = -1;
            if (++fi == p->nfuncs) break;
            facts.fi = fi;
            if (pc != p->funcs[fi].code_offset) REFUSE("function entry is not an instruction");
        }
        const uint8_t *at = p->code + pc;
        uint8_t op = at[0];
        if (op >= ROP__COUNT) { free(starts); snprintf(err, errlen, "invalid opcode %u at %u", op, pc); return NULL; }
        if (pc + 1 + 4 * (uint32_t)rop_nfixed[op] > p->code_len) { free(starts); fail(err, errlen, "truncated instruction"); return NULL; }
        int bad = 0;
        for (int k = 0; k < rop_nfixed[op] && !bad; k++)
            bad = !operand_ok(p, fi, op, rop_kinds[op][k], read_i32(at + 1 + 4 * k));
        /* a known call gives no more arguments than its function has registers */
        if ((op == ROP_CALLK || op == ROP_TAILCALLK) && !bad)
            bad = read_i32(at + 5) > (int32_t)p->funcs[read_i32(at + 1)].nlocals;
        if (bad) { free(starts); snprintf(err, errlen, "bad operand for %s at %u", rop_names[op], pc); return NULL; }
        uint32_t len = rop_length(at);
        if (pc + len > p->code_len || (uint64_t)pc + len > p->code_len) { free(starts); fail(err, errlen, "truncated instruction"); return NULL; }
        uint32_t n = rop_list_length(at);
        for (uint32_t i = 0; i < n && !bad; i++)
            bad = !operand_ok(p, fi, op, RK_REGISTER, read_i32(at + 1 + 4 * (rop_nfixed[op] + i)));
        if (bad) { free(starts); snprintf(err, errlen, "bad register for %s at %u", rop_names[op], pc); return NULL; }
        facts_of(&facts, at, n);
        starts[pc - base] = START;
        if (op == ROP_RESULT ? before < 0 || !leaves_result(before) : before >= 0 && leaves_result(before))
            REFUSE(op == ROP_RESULT ? "a RESULT that follows no call at %u" : "a call that no RESULT follows at %u", pc);
        switch (op) {
        /* come to by a raise alone, from the handler that begins with it */
        case ROP_CATCH:
            if (before < 0 || goes_on(before)) REFUSE("a CATCH that code runs into at %u", pc);
            break;
        case ROP_PUSHHANDLER: case ROP_POPHANDLER:
            starts[p->funcs[fi].code_offset - base] |= START_HANDLES;
            break;
        /* an object of fields has one at least (TUPLE of none makes unit) */
        case ROP_CONN:
            if (n < 1) REFUSE("bad operand for %s at %u", rop_names[op], pc);
            break;
        /* D15 C: a closure of 2 parameters or more, as many as its function
           has registers at most, and a call through one of 2 arguments or more */
        case ROP_CLOSUREN: {
            int32_t f = read_i32(at + 5), k = read_i32(at + 9);
            if (k < 2 || k > APPLY_MOST) REFUSE("bad operand for %s at %u", rop_names[op], pc);
            if ((uint32_t)k > p->funcs[f].nlocals)
                REFUSE("a closure of %d parameters of a function of %u registers at %u", k, p->funcs[f].nlocals, pc);
            break;
        }
        case ROP_CALLN: case ROP_TAILCALLN:
            if (n < 2 || n > APPLY_MOST) REFUSE("bad operand for %s at %u", rop_names[op], pc);
            break;
        case ROP_RETN:
            if (n < 2 || n > VM_RETS) REFUSE("bad operand for %s at %u", rop_names[op], pc);
            break;
        case ROP_RESULTX:
            if (read_i32(at + 5) < 1 || read_i32(at + 5) >= VM_RETS) REFUSE("bad operand for %s at %u", rop_names[op], pc);
            break;
        /* a base is a word of 30 bits, as the compiler makes them: of one
           below 0 the loop, which widens it with its sign, and compiled
           code would each make another */
        case ROP_SWITCHWORD:
            if ((uint32_t)read_i32(at + 9) >= SWITCHWORD_MOST) REFUSE("bad operand for %s at %u", rop_names[op], pc);
            break;
        default: break;
        }
        /* a SWITCH's table is JUMPs of its own function, which the code goes on after */
        if (pc < table_end) {
            if (op != ROP_JUMP) REFUSE("bad table of a switch at %u", pc);
            starts[pc - base] |= START_ENTRY;
        }
        before = op;
        pc += len;
        if (rop_flow[op] == FLOW_SWITCH) {
            table_end = pc + 5 * (uint64_t)(uint32_t)read_i32(at + 5);
            if (table_end >= p->funcs[fi].code_end) REFUSE("bad table of a switch at %u", pc);
        }
    }
    /* a jump goes to an instruction of its function, and to none that takes
       what a call or a raise left, nor into a switch's table */
    pc = base;
    fi = first;
    while (pc < p->code_len) {
        while (fi + 1 < p->nfuncs && pc >= p->funcs[fi + 1].code_offset) fi++;
        const uint8_t *at = p->code + pc;
        uint8_t op = at[0];
        uint32_t from = p->funcs[fi].code_offset, to = p->funcs[fi].code_end;
        for (int k = 0; k < rop_nfixed[op]; k++)
            if (rop_kinds[op][k] == RK_LABEL || rop_kinds[op][k] == RK_HANDLER_LABEL) {
                int32_t t = read_i32(at + 1 + 4 * k);
                if (t < 0 || (uint32_t)t < from || (uint32_t)t >= to || !starts[(uint32_t)t - base]
                    || (starts[(uint32_t)t - base] & START_ENTRY) || p->code[t] == ROP_RESULT
                    || (p->code[t] == ROP_CATCH) != (rop_kinds[op][k] == RK_HANDLER_LABEL))
                    REFUSE("bad jump target at %u", pc);
            }
        pc += rop_length(at);
    }
    {
        int32_t *held;
        uint32_t *work;
        int any, ok = handlers_room(p, first, starts, &held, &work, &any) || fail(err, errlen, "out of memory");
        for (uint32_t i = first; ok && any && i < p->nfuncs; i++)
            if (starts[p->funcs[i].code_offset - base] & START_HANDLES) ok = handlers_walk(p, i, held, work, err, errlen);
        free(held);
        free(work);
        if (!ok) { free(starts); return NULL; }
    }
    /* the representations section, where the file has one: its blocks
       and loop heads begin at instructions of their functions, and each
       register's representation agrees with what the code writes into it,
       where the instruction says (docs/bytecode.md, The representations) */
    for (uint32_t fi = first; fi < p->nfuncs; fi++) {
        const Function *fn = &p->funcs[fi];
        if (!apply_sound(p, fi)) REFUSE("a function that %s cannot be", fn->name);
        if (!fn->has_meta) {
            /* compiled code goes by what the section says of every function */
            if (first > 0 && p->funcs[0].has_meta) REFUSE("no representations section, which the program has");
            continue;
        }
        if (fn->arity > fn->nlocals) REFUSE("%s has %u parameters and %u registers", fn->name, fn->arity, fn->nlocals);
        for (uint32_t k = 0; k < fn->nlocals; k++) if (fn->reps[k] >= REP__COUNT) REFUSE("bad representations section");
        for (uint32_t b = 0; b < fn->nblocks; b++)
            for (uint32_t k = 0; k < fn->blocks[b].nparams; k++)
                if (fn->blocks[b].params[k] >= fn->nlocals) REFUSE("bad representations section");
        for (uint32_t b = 0; b < fn->nblocks; b++)
            if (fn->blocks[b].pc < fn->code_offset || fn->blocks[b].pc >= fn->code_end || !starts[fn->blocks[b].pc - base]) {
                free(starts); snprintf(err, errlen, "a block of %s begins at %u, which is no instruction of it", fn->name, fn->blocks[b].pc); return NULL;
            }
        for (uint32_t k = 0; k < fn->nloops; k++)
            if (fn->loops[k] < fn->code_offset || fn->loops[k] >= fn->code_end || !starts[fn->loops[k] - base]) {
                free(starts); snprintf(err, errlen, "a loop of %s begins at %u, which is no instruction of it", fn->name, fn->loops[k]); return NULL;
            }
        for (uint32_t at = fn->code_offset; at < fn->code_end; ) {
            uint8_t op = p->code[at];
            uint32_t l = rop_length(p->code + at);
            int made = -1;   /* what the instruction writes, where it says */
            switch (op) {
            case ROP_INT: case ROP_CONTAG: made = REP_INT; break;
            case ROP_UNIT: made = REP_UNIT; break;
            case ROP_CON0: made = REP_CON0; break;
            case ROP_TUPLE: made = read_i32(p->code + at + 5) ? REP_PTR : REP_UNIT; break;   /* of nothing: unit */
            case ROP_CLOSURE: case ROP_CLOSUREN: case ROP_NEWEXN: case ROP_BUILTINEXN: case ROP_MKEXN:
            case ROP_SELF: case ROP_EXNCON: case ROP_CON: case ROP_CONN: made = REP_PTR; break;
            case ROP_CONST: {
                int32_t c = read_i32(p->code + at + 5);
                if (c >= 0 && (uint32_t)c < p->nconsts)
                    /* by the kind the bytecode gave it: an immediate's is not in its bits */
                    switch (p->const_kinds[c]) {
                    case CONST_INT: made = REP_INT; break;
                    case CONST_WORD: made = REP_WORD; break;
                    case CONST_INT64: made = REP_INT64; break;
                    case CONST_WORD64: made = REP_WORD64; break;
                    case CONST_REAL: made = REP_REAL; break;
                    case CONST_CHAR: made = REP_CHAR; break;
                    case CONST_STRING: made = REP_PTR; break;
                    default: break;
                    }
                break;
            }
            case ROP_PRIM: {
                int32_t prim = read_i32(p->code + at + 1);
                if (prim >= 0 && prim < PRIM__COUNT && prim_result[prim] != REP_ANY) made = prim_result[prim];
                break;
            }
            default: break;
            }
            if (made >= 0 && rop_dest[op] >= 0) {
                int32_t d = read_i32(p->code + at + 1 + 4 * rop_dest[op]);
                int have = d >= 0 && (uint32_t)d < fn->nlocals ? fn->reps[d] : REP_ANY;
                int ok = have == REP_ANY || have == made
                      || (have == REP_CON && (made == REP_CON0 || made == REP_PTR));
                if (!ok) {
                    free(starts);
                    snprintf(err, errlen, "the representation of register %d of %s disagrees with the code at %u", d, fn->name, at);
                    return NULL;
                }
            }
            if (rop_flow[op] == FLOW_SWITCH) at += l + 5 * (uint32_t)read_i32(p->code + at + 5);
            else at += l;
        }
    }
#undef REFUSE
    return starts;
}

/* A unit's code, its own numbers made the program's (vm.h, Relocation):
   every operand by the kind the instruction set gives it, the lists of
   registers left as they are. A number past what the unit has is refused
   here; the check of the code (validate_program_from) refuses the rest. */
int relocate_code(uint8_t *code, const Relocation *r, char *err, size_t errlen) {
    uint32_t pc = 0;
    while (pc < r->code_len) {
        uint8_t *at = code + pc;
        uint8_t op = at[0];
        if (op >= ROP__COUNT) { snprintf(err, errlen, "invalid opcode %u at %u", op, pc); return 0; }
        if ((uint64_t)pc + 1 + 4 * (uint64_t)rop_nfixed[op] > r->code_len) return fail(err, errlen, "truncated instruction");
        uint64_t len = 1 + 4 * ((uint64_t)rop_nfixed[op] + rop_list_length(at));
        if ((uint64_t)pc + len > r->code_len) return fail(err, errlen, "truncated instruction");
        for (int k = 0; k < rop_nfixed[op]; k++) {
            uint8_t *o = at + 1 + 4 * k;
            int32_t v = read_i32(o);
            uint32_t to;
            switch ((enum RegOperandKind)rop_kinds[op][k]) {
            case RK_FUNCTION:
                if (v >= 0 && (uint32_t)v < r->nfuncs) to = r->func_base + (uint32_t)v;
                else if (v >= 0 && (uint32_t)v - r->nfuncs < r->nimports && r->imports[(uint32_t)v - r->nfuncs] != UINT32_MAX)
                    to = r->imports[(uint32_t)v - r->nfuncs];
                else { snprintf(err, errlen, "a function of no unit for %s at %u", rop_names[op], pc); return 0; }
                break;
            case RK_GLOBAL:
                if (v < 0 || (uint32_t)v >= r->nglobals) { snprintf(err, errlen, "bad global for %s at %u", rop_names[op], pc); return 0; }
                to = r->globals[v];
                break;
            case RK_CONSTANT: case RK_STRING_CONSTANT:
                if (v < 0 || (uint32_t)v >= r->nconsts) { snprintf(err, errlen, "bad constant for %s at %u", rop_names[op], pc); return 0; }
                to = r->const_base + (uint32_t)v;
                break;
            case RK_LABEL: case RK_HANDLER_LABEL:
                if (v < 0 || (uint32_t)v >= r->code_len) { snprintf(err, errlen, "bad jump target at %u", pc); return 0; }
                to = r->code_base + (uint32_t)v;
                break;
            default:
                continue;
            }
            write_u32(o, to);
        }
        pc += (uint32_t)len;
    }
    return 1;
}

/* RET of register 0, the argument, in a frame of one register */
uint32_t return_function_code(uint8_t *out, uint32_t *nlocals) {
    out[0] = ROP_RET;
    write_u32(out + 1, 0);
    *nlocals = 1;
    return 5;
}

/* <debug> (runtime/debug.c): register 0 the hook, 1 the event, 2 what
   nothing reads, 3 the exception it stopped for or unit. The hook called,
   then rt_debug_return, which takes the frame off; the RET is never
   reached, but makes the code end as a function's does. */
uint32_t debug_function_code(uint8_t *out, uint32_t *nlocals) {
    uint32_t n = 0;
    out[n++] = ROP_CALL; write_u32(out + n, 0); n += 4; write_u32(out + n, 1); n += 4;
    out[n++] = ROP_RESULT; write_u32(out + n, 2); n += 4;
    out[n++] = ROP_PRIM; write_u32(out + n, PRIM_rt_debug_return); n += 4; write_u32(out + n, 2); n += 4;
    write_u32(out + n, 3); n += 4;
    out[n++] = ROP_RET; write_u32(out + n, 2); n += 4;
    *nlocals = 4;
    return n;
}

void disassemble(const Program *p, FILE *out) {
    for (uint32_t i = 0; i < p->nconsts; i++) {
        Value c = p->consts[i];
        fprintf(out, "const %u = ", i);
        switch (p->const_kinds[i]) {   /* what the bytecode said: the value does not */
        case CONST_INT: fprintf(out, "%lld\n", (long long)val_int(c)); break;
        case CONST_WORD: fprintf(out, "0wx%llX\n", (unsigned long long)val_word(c)); break;
        case CONST_INT64: fprintf(out, "%lld\n", (long long)val_int64(c)); break;
        case CONST_WORD64: fprintf(out, "0wx%llX\n", (unsigned long long)val_word64(c)); break;
        case CONST_REAL: fprintf(out, "%g\n", val_real(c)); break;
        case CONST_CHAR: fprintf(out, "#%lld\n", (long long)val_char(c)); break;
        case CONST_STRING: fputc('"', out); vm_print_string(out, val_ptr(c)); fputs("\"\n", out); break;
        default: fprintf(out, "?\n");
        }
    }
    fprintf(out, "globals %u\n", p->nglobals);
    uint32_t fi = 0;
    uint32_t pc = 0;
    while (pc < p->code_len) {
        while (fi < p->nfuncs && pc == p->funcs[fi].code_offset) {
            fprintf(out, "function %u %s (registers %u)\n", fi, p->funcs[fi].name, p->funcs[fi].nlocals);
            fi++;
        }
        const uint8_t *at = p->code + pc;
        uint8_t op = at[0];
        uint32_t len = rop_length(at);
        fprintf(out, "  %6u  %s", pc, rop_names[op]);
        for (uint32_t k = 0; 1 + 4 * k < len; k++) fprintf(out, " %d", read_i32(at + 1 + 4 * k));
        const LineEntry *e = line_at(p, pc);
        if (e && e->file < p->nfiles) fprintf(out, "\t; %s:%u:%u", p->files[e->file], e->line, e->col);
        fprintf(out, "\n");
        pc += len;
    }
}

/* ---- What code reaches (runtime/gc/caf.c's tables; the haskell98
   roadmap's D19) ----
   Each global the code of function fi reads, along every way on from pc
   and from each handler the function installs (a call the frame waits on
   may raise into it), given to global; each function an operand names --
   one it calls by name or makes a closure of -- given to callee, and fi
   itself where it takes its own closure for a value (SELF). The room
   of the walk is the caller's, kept from one walk to the next. */
int isa_caf_walk(const Program *p, CafRoom *room, uint32_t fi, uint32_t pc0, void (*global)(void *, uint32_t),
                 void (*callee)(void *, uint32_t), void *ctx) {
    if (fi >= p->nfuncs) return -1;
    uint32_t from = p->funcs[fi].code_offset, to = p->funcs[fi].code_end;
    if (to <= from) return 0;
    uint32_t n = to - from;
    if (n + 1 > room->room) {
        uint32_t cap = room->room ? room->room : 4096;
        while (cap < n + 1) cap *= 2;
        uint8_t *s = realloc(room->seen, cap);
        if (s) room->seen = s;
        uint32_t *w = realloc(room->work, sizeof(uint32_t) * (size_t)cap);
        if (w) room->work = w;
        if (!s || !w) return -1;
        room->room = cap;
    }
    uint8_t *seen = room->seen;
    uint32_t *work = room->work;
    memset(seen, 0, n);
    size_t nw = 0;
#define CAF_PUSH(x) do { uint32_t x_ = (x); if (x_ >= from && x_ < to && !seen[x_ - from]) { seen[x_ - from] = 1; work[nw++] = x_; } } while (0)
    CAF_PUSH(pc0);
    for (uint32_t pc = from; pc < to; ) {
        uint32_t len = rop_length(p->code + pc);
        if (!len) return -1;
        if (p->code[pc] == ROP_PUSHHANDLER) CAF_PUSH((uint32_t)read_i32(p->code + pc + 1));
        pc += len;
    }
    while (nw) {
        uint32_t pc = work[--nw];
        uint8_t op = p->code[pc];
        if (op >= ROP__COUNT) return -1;
        if (op == ROP_SELF) callee(ctx, fi);   /* the closure as a value, which may be called from its start */
        uint32_t len = rop_length(p->code + pc);
        for (uint32_t k = 0; k < rop_nfixed[op]; k++) {
            int kind = rop_kinds[op][k];
            if (kind != RK_LABEL && kind != RK_HANDLER_LABEL && kind != RK_GLOBAL && kind != RK_FUNCTION) continue;
            uint32_t v = (uint32_t)read_i32(p->code + pc + 1 + 4 * k);
            if (kind == RK_FUNCTION) callee(ctx, v);
            else if (kind != RK_GLOBAL) CAF_PUSH(v);
            else if (op != ROP_SETGLOBAL) global(ctx, v);   /* a store reads nothing */
        }
        switch (rop_flow[op]) {
        case FLOW_SWITCH: {
            /* the JUMPs of its table, and past them */
            uint32_t m = (uint32_t)read_i32(p->code + pc + 5);
            for (uint32_t k = 0; k <= m; k++) CAF_PUSH(pc + len + 5 * k);
            break;
        }
        case FLOW_JUMP: case FLOW_TAILCALL: case FLOW_RETURN: case FLOW_RAISE: case FLOW_HALT: break;
        default: CAF_PUSH(pc + len); break;
        }
    }
#undef CAF_PUSH
    return 0;
}

/* ---- The frames (vm.h, *The frames, as the runtime reads them*;
   docs/plans/native-frames.md, M4) ----
   A frame lives in the value stack: its registers from its base b, and
   below them its header of three words (regvm.h), which its caller writes --
     b-3  the info word: the caller's function and the pc of the RESULT the
          call returns to, and what it says of the caller's base; written by
          the interpreter and the runtime, and where a frame is made to
          return to the interpreter
     b-2  the closure the frame runs in, where it reads one
          (Function.reads_closure); else what the slot held, which the
          collector makes unit
     b-1  the return word: where compiled code's RET goes, an odd number --
          the interpreter's (VMShared.ret_word, or 1 before the region's return
          stub exists), or a landing in a caller's compiled code, which
          says the caller's function and pc (jit_landing_info) --
   and, below them, for a frame the runtime pushed above values of its own
   (vm_frame_push), the caller's base. A frame's caller's registers end
   where its header begins, but for those; the top level's frame has no
   caller. A frame's id is its base, which grows with the depth; vm->fp is
   the running frame's, vm->func its function. */
const uint32_t isa_frame_header = REG_HEADER;

static Value ret_word(const VM *vm) { return vm->shared->ret_word; }

/* the frame's return word, seen through the return barrier where the
   frame is the barrier's (below, M5) */
static inline int barrier_at(const VM *vm, size_t b) {
    return vm->barrier_at && b == vm->barrier_at && vm->stack[b - 1] == vm->shared->barrier_stub;
}
static inline Value ret_word_at(const VM *vm, size_t b) { return barrier_at(vm, b) ? vm->barrier_word : vm->stack[b - 1]; }
static void set_ret_word_at(VM *vm, size_t b, Value w) {
    if (barrier_at(vm, b)) vm->barrier_word = w;
    else vm->stack[b - 1] = w;
}
/* what the header of the frame at base b says of its caller -- its base,
   function and pc in f's caller_*, f's ret_pc; bottom where it has none --
   and where the header begins. A caller whose registers would not end
   below the header is a fault of the VM's (or of an image's, which
   vm_frames_install checks). */
static void broken_below(VM *vm, size_t b) { vm_fatal(vm, "the frames are broken below the frame at %zu", b); }
static void read_header(VM *vm, size_t b, FrameRef *f) {
    Value w = ret_word_at(vm, b);
    size_t slots;   /* the caller's registers, which end where the header begins: of the code that called */
    f->bottom = 0;
    f->head = b - 3;
    f->stale_slot = NULL;
    if (reg_interp_word(vm, w)) {
        Value info = vm->stack[b - 3];
        f->caller_func = reg_info_func(info);
        f->ret_pc = reg_info_pc(info);
        int kind = reg_info_kind(info);
        if (kind == REG_INFO_BOTTOM) { f->caller_base = 0; f->bottom = 1; return; }
        if (f->caller_func >= vm->prog.nfuncs) broken_below(vm, b);
        slots = vm->prog.funcs[f->caller_func].nlocals;
        if (kind == REG_INFO_EXPLICIT) {
            /* (compiled code's, where C that it called pushed the frame above values of its own) */
            if (vm->prog.funcs[f->caller_func].native_slots) slots = 0;
            f->head = b - 4;
            f->caller_base = (size_t)val_imm(vm->stack[b - 4]);
        } else f->caller_base = b - 3 - slots;
    } else {
        if (!jit_landing_info(vm, w, &f->caller_func, &f->ret_pc))
            vm_fatal(vm, "a frame returns to no code (its return word %#llx)", (unsigned long long)w);
        if (f->caller_func >= vm->prog.nfuncs) broken_below(vm, b);
        slots = vm_compiled_slots(&vm->prog.funcs[f->caller_func]);
        f->caller_base = b - 3 - slots;
        f->stale_slot = &vm->stack[b - 3];   /* compiled code called: the info word is not written */
    }
    if (f->caller_base < 3 || f->caller_base >= b || f->caller_base + slots > f->head)
        broken_below(vm, b);
}
/* The caller of the frame at b, as a walk steps down to it (the
   collections' walk, vm_frames_from; the barrier's pass): one of the two
   landings it met last -- a deep recursion's frames return to one or two,
   a recursive call or two -- or one the region was asked of lately
   (JitOwn.seen) read in line, the caller's base by how far below
   the frame it is; else the header read as above (*f filled, the step
   given 0). */
typedef struct { Value word; uint32_t func, pc; size_t below; } LastLanding;
typedef struct { size_t base; uint32_t func, pc; } Caller;
static inline void met(LastLanding *last, Value w, uint32_t func, uint32_t pc, size_t below) {
    last[1] = last[0];
    last[0] = (LastLanding){w, func, pc, below};
}
static inline int step_down(VM *vm, size_t b, LastLanding *last, Caller *c, FrameRef *f) {
    Value w = ret_word_at(vm, b);
    size_t below;
    if (w != last[0].word && w == last[1].word) {   /* the other of two, first now */
        LastLanding t = last[1];
        last[1] = last[0];
        last[0] = t;
    }
    if (w == last[0].word) {
        c->func = last[0].func;
        c->pc = last[0].pc;
        below = last[0].below;
    } else {
        const struct LandingSeen *seen = vm->jit_own.seen ? &vm->jit_own.seen[jit_seen_slot(w)] : NULL;
        if (seen && seen->word == w) {
            c->func = seen->func;
            c->pc = seen->pc;
            below = seen->below;
        } else {
            read_header(vm, b, f);
            c->base = f->caller_base;
            c->func = f->caller_func;
            c->pc = f->ret_pc;
            if (!f->bottom && !reg_interp_word(vm, w)) met(last, w, c->func, c->pc, b - c->base);
            return 0;
        }
        met(last, w, c->func, c->pc, below);
    }
    c->base = b - below;   /* (below b, else it wraps above it) */
    if (c->base < 3 || c->base >= b) broken_below(vm, b);
    return 1;
}
/* frame b, of function func, waiting at pc (the running one: at vm->pc) */
static void frame_at(VM *vm, size_t b, uint32_t func, uint32_t pc, FrameRef *f) {
    f->func = func;
    f->pc = pc;
    f->base = b;
    f->id = b;
    f->closure_root = NULL;
    read_header(vm, b, f);
    Value c = vm->stack[b - 2];
    f->closure = vm->prog.funcs[func].reads_closure && val_is_ptr(c) ? val_ptr(c) : NULL;
    f->closure_slot = &vm->stack[b - 2];
}

size_t vm_frame_id(const VM *vm) { return vm->fp; }

int vm_frame_top(VM *vm, FrameRef *f) {
    if (!vm->frames_active || vm->fp < 3 || vm->fp > vm->stack_cap) return 0;   /* (a fatal error may come before the frame is pushed) */
    frame_at(vm, vm->fp, vm->func, vm->pc, f);
    return 1;
}

int vm_frame_down(VM *vm, FrameRef *f) {
    if (f->bottom) return 0;
    uint32_t pc = f->ret_pc;
    frame_at(vm, f->caller_base, f->caller_func, pc, f);
    return 1;
}

int vm_frame_find(VM *vm, size_t id, FrameRef *f) {
    int more = vm_frame_top(vm, f);
    while (more && f->id > id) more = vm_frame_down(vm, f);
    return more && f->id == id;
}

size_t vm_frames_from(VM *vm, size_t low, FrameRef **out) {
    *out = NULL;
    if (!vm->frames_active || vm->fp < 3 || vm->fp > vm->stack_cap || low > vm->fp) return 0;
    /* filled from the end, the walk being from the top: a frame is four
       slots at least (a register and its header), which bounds how many */
    size_t most = (vm->fp - low) / 4 + 2;
    if (most > vm->frame_buf_cap) {
        size_t cap = vm->frame_buf_cap ? vm->frame_buf_cap : 64;
        while (cap < most) cap *= 2;
        FrameRef *b = realloc(vm->frame_buf, cap * sizeof *b);
        if (!b) vm_limit(vm, "out of memory (the frames walked)");
        vm->frame_buf = b;
        vm->frame_buf_cap = cap;
    }
    /* each frame made in its place, as frame_at makes it, from the top
       down: the walk of a collection, which goes as far as the watermark */
    FrameRef *end = vm->frame_buf + most, *at = end;
    const Function *funcs = vm->prog.funcs;
    LastLanding last[2] = {{0, 0, 0, 0}, {0, 0, 0, 0}};
    size_t b = vm->fp;
    uint32_t func = vm->func, pc = vm->pc;
    for (;;) {
        if (at == vm->frame_buf) vm_fatal(vm, "the frames are broken (more than their slots hold)");
        FrameRef *f = --at;
        Caller c;
        int bottom = 0;
        size_t head = b - 3;
        Value *stale = &vm->stack[b - 3];   /* a landing's: compiled code called */
        if (!step_down(vm, b, last, &c, f)) { bottom = f->bottom; head = f->head; stale = f->stale_slot; }
        Value k = vm->stack[b - 2];
        f->func = func;
        f->pc = pc;
        f->ret_pc = c.pc;
        f->base = b;
        f->id = b;
        f->head = head;
        f->closure = funcs[func].reads_closure && val_is_ptr(k) ? val_ptr(k) : NULL;
        f->closure_root = NULL;
        f->closure_slot = &vm->stack[b - 2];
        f->stale_slot = stale;
        f->caller_base = c.base;
        f->caller_func = c.func;
        f->bottom = bottom;
        if (bottom || c.base < low) break;
        b = c.base;
        func = c.func;
        pc = c.pc;
    }
    *out = at;
    return (size_t)(end - at);
}

int vm_frame_top_live(const VM *vm, const FrameRef *top) { return vm->top_frame == (const void *)(vm->stack + top->base); }

/* ---- The watermark (runtime/gc/minor.c) by a return barrier
   (docs/plans/native-frames.md, M5) ----
   Where the JIT's region has the barrier's stub (VMShared.barrier_stub, an odd
   word), the frame at the watermark has it for its return word, its own
   kept in VM.barrier_word: a return from that frame -- the only one that
   goes below the watermark -- goes through the stub, which lowers the
   watermark to the caller and moves the barrier there
   (reg_barrier_pass), so that compiled code's returns compare nothing.
   Every reader of a return word sees through it (ret_word_at). A
   collection sets the watermark at the frame that runs, the barrier
   leaving the frame it was at; a pop below it -- a raise, the debugger's
   frame dropped -- lowers it, the frame that had the barrier gone. */
/* the barrier at the frame based at b, where there is a stub */
static void barrier_arm(VM *vm, size_t b) {
    vm->barrier_at = 0;
    if (!vm->shared->barrier_stub || !vm->frames_active || b < 3 || b > vm->fp) return;
    vm->barrier_word = vm->stack[b - 1];
    vm->stack[b - 1] = vm->shared->barrier_stub;
    vm->barrier_at = b;
}
/* the watermark lowered to the frame based at id, below it popped (the
   barrier's frame with them) */
static void frames_lower(VM *vm, size_t id) {
    if (id >= vm->fp_low) return;
    vm->fp_low = id;
    barrier_arm(vm, id);
}
/* the watermark at id, the frames as they are: the barrier's frame given
   its return word back, and the barrier at id where a frame is based there */
void vm_frames_mark_low(VM *vm, size_t id) {
    if (barrier_at(vm, vm->barrier_at)) vm->stack[vm->barrier_at - 1] = vm->barrier_word;
    vm->barrier_at = 0;
    vm->barrier_step = 1;
    vm->fp_low = id;
    FrameRef f;
    if (vm->shared->barrier_stub && id >= 3 && vm_frame_find(vm, id, &f)) barrier_arm(vm, id);
}
size_t vm_frames_low(const VM *vm) { return vm->fp_low; }
/* a return through the barrier, the frame at the watermark returning: its
   return word, given back; the watermark lowered to its caller -- or
   further, by as many frames as the returns through the barrier since the
   last collection, doubling to 1024, so that a deep recursion that
   unwinds goes through it not at every return but at every 2^k-th, the
   collection after scanning at most twice the frames that ran (none of
   them is young but where it ran) -- and the barrier there (the top
   level's frame has none below it) */
Value reg_barrier_pass(VM *vm) {
    size_t b = vm->barrier_at;
    Value w = vm->barrier_word;
    vm->stack[b - 1] = w;
    vm->barrier_at = 0;
    vm->barrier_runs++;
    FrameRef f;
    LastLanding last[2] = {{0, 0, 0, 0}, {0, 0, 0, 0}};
    Caller c;
    int bottom = !step_down(vm, b, last, &c, &f) && f.bottom;   /* the top level's frame returns */
    for (uint32_t k = 1; !bottom && k < vm->barrier_step; k++) {
        size_t at = c.base;
        if (!step_down(vm, at, last, &c, &f) && f.bottom) { c.base = at; break; }   /* the watermark at the top level's frame */
    }
    if (vm->barrier_step < 1024) vm->barrier_step = vm->barrier_step ? 2 * vm->barrier_step : 1;
    if (!bottom) {
        vm->fp_low = c.base;
        if (vm->shared->barrier_stub) {
            vm->barrier_word = vm->stack[c.base - 1];
            vm->stack[c.base - 1] = vm->shared->barrier_stub;
            vm->barrier_at = c.base;
        }
    } else vm->fp_low = 0;   /* the program's end, with none below: another worker may collect yet */
    return w;
}
/* the barrier where the watermark is, the stub made (jit_region_init) */
void reg_barrier_arm(VM *vm) { vm_frames_mark_low(vm, vm->fp_low); }
/* runtime/gc/check.c: the barrier at the watermark's frame where there is
   a stub and a frame there, and nowhere else */
const char *vm_frames_check(VM *vm) {
    FrameRef f;
    int there = vm->shared->barrier_stub && vm->fp_low >= 3 && vm_frame_find(vm, vm->fp_low, &f);
    if (there && (vm->barrier_at != vm->fp_low || vm->stack[vm->fp_low - 1] != vm->shared->barrier_stub))
        return "the return barrier not at the stack's watermark";
    if (!there && vm->barrier_at) return "a return barrier where the stack's watermark has no frame";
    return NULL;
}

/* a frame the runtime pushes above values of its own keeps its caller's
   base below its header */
size_t vm_frame_push(VM *vm, uint32_t func, Obj *closure, uint32_t ret_pc, size_t top) {
    const Function *fn = &vm->prog.funcs[func];
    int below = vm->frames_active && top == vm->fp + vm->prog.funcs[vm->func].nlocals;
    size_t b = top + 3 + (below ? 0 : 1);
    if (b + fn->nlocals + fn->maxstack + 1 > vm->stack_cap) vm_grow_stack(vm, b + fn->nlocals + fn->maxstack + 1);
    if (!below) vm->stack[b - 4] = mk_int((int64_t)vm->fp);
    vm->stack[b - 3] = reg_info(vm->func, ret_pc, below ? REG_INFO_CALLER : REG_INFO_EXPLICIT);
    vm->stack[b - 2] = closure ? mk_ptr(closure) : mk_unit();
    vm->stack[b - 1] = ret_word(vm);
    vm->fp = b;
    vm->func = func;
    return b;
}

void vm_frame_drop(VM *vm) {
    FrameRef f;
    if (!vm_frame_top(vm, &f) || f.bottom) vm_fatal(vm, "no frame to drop");
    vm->fp = f.caller_base;
    vm->func = f.caller_func;
    frames_lower(vm, vm->fp);
}

void vm_frame_top_level(VM *vm) {
    vm->sp = 0;
    vm_push(vm, reg_info(0, 0, REG_INFO_BOTTOM));
    vm_push(vm, mk_unit());
    vm_push(vm, ret_word(vm));
    for (uint32_t i = 0; i < vm->prog.funcs[0].nlocals; i++) vm_push(vm, mk_unit());
    vm->fp = 3;
    vm->func = 0;
    vm->frames_active = 1;
    vm->barrier_at = 0;
}

void vm_frame_unwind(VM *vm, size_t id, uint32_t func) {
    vm->fp = id;
    vm->func = func;
    frames_lower(vm, vm->fp);
}
void reg_frames_lower(VM *vm, size_t id) { frames_lower(vm, id); }

/* An image's frames (runtime/image.c), its stack and handlers as the image
   has them, without the headers: the stack made over with a header below
   each frame's registers -- each frame returning to the interpreter, which
   its info word tells, and one whose registers do not begin where its
   caller's end given its caller's base -- and the handlers' places moved
   with it. The frames are checked to lie in order, each above the
   registers of the one below. (A closure is not yet an object here, but
   its distance into the heap: runtime/image.c places it, in the stack,
   and checks it.) */
int vm_frames_install(VM *vm, const FrameRecord *frames, size_t n, const char **err) {
    *err = "the frames of the image are not sound";
    vm->frames_active = n > 0;
    if (!n) return 1;
    const Program *p = &vm->prog;
    size_t sp = vm->sp;
    for (size_t k = 0; k < n; k++) {
        size_t end = k + 1 < n ? frames[k + 1].base : sp;
        if (frames[k].func >= p->nfuncs || (k == 0 && frames[k].base != 0) || frames[k].base > end
            || end - frames[k].base < p->funcs[frames[k].func].nlocals) return 0;
    }
    for (size_t i = 0; i < vm->hp; i++) {
        size_t k = vm->handlers[i].fp;
        if (k >= n || vm->handlers[i].sp < frames[k].base || (k + 1 < n && vm->handlers[i].sp > frames[k + 1].base)) return 0;
    }
    /* the words of the headers below each frame's base, each frame's own and those below */
    size_t *words = malloc(n * sizeof *words);
    *err = "out of memory";
    if (!words) return 0;
    for (size_t k = 0, sum = 0; k < n; k++) {
        sum += k > 0 && frames[k].base != frames[k - 1].base + p->funcs[frames[k - 1].func].nlocals ? 4 : 3;
        words[k] = sum;
    }
    size_t top = sp + words[n - 1];
    vm_grow_stack(vm, top + 1);
    for (size_t k = n; k-- > 0;) {
        size_t from = frames[k].base, to = k + 1 < n ? frames[k + 1].base : sp, at = from + words[k];
        memmove(vm->stack + at, vm->stack + from, (to - from) * sizeof(Value));
        int kind = k == 0 ? REG_INFO_BOTTOM : words[k] - words[k - 1] == 4 ? REG_INFO_EXPLICIT : REG_INFO_CALLER;
        if (kind == REG_INFO_EXPLICIT) vm->stack[at - 4] = mk_int((int64_t)(frames[k - 1].base + words[k - 1]));
        vm->stack[at - 3] = reg_info(k > 0 ? frames[k - 1].func : 0, frames[k].ret_pc, kind);
        vm->stack[at - 2] = frames[k].closure ? mk_ptr(frames[k].closure) : mk_unit();
        vm->stack[at - 1] = ret_word(vm);
    }
    for (size_t i = 0; i < vm->hp; i++) {
        size_t k = vm->handlers[i].fp;
        vm->handlers[i].fp = frames[k].base + words[k];
        vm->handlers[i].sp += words[k];
        vm->handlers[i].func = frames[k].func;
    }
    vm->sp = top;
    vm->fp = frames[n - 1].base + words[n - 1];
    vm->func = frames[n - 1].func;
    free(words);
    vm->stack_clean = vm->sp;   /* nothing above it claimed (vm.h, M6) */
    vm_room_set(vm, vm_room(vm, vm->sp));
    vm->barrier_at = 0;
    vm_frames_mark_low(vm, 0);
    return 1;
}

/* whether function f is the code that the VM makes for the debugger (debug.c) */
static int is_debug(const Program *p, uint32_t f) {
    uint8_t code[64];
    uint32_t nlocals, n = debug_function_code(code, &nlocals);
    const Function *fn = &p->funcs[f];
    return fn->nlocals == nlocals && fn->code_end - fn->code_offset == n && memcmp(p->code + fn->code_offset, code, n) == 0;
}
/* Each frame waits at the RESULT of a call or, the one on top, of the
   PRIMPUSH that wrote the image, whose argument lies above its registers;
   above another's there is nothing. Its handlers are as many as its code
   has installed there, in their order, each the one that the CATCH it goes
   to is the handler of, and with nothing above the registers either. The
   debugger's frame lies above one that waits at any instruction, to which it
   does not return in a world read from an image (rt_debug_return). */
int isa_frames_sound(VM *vm, const FrameRef *frames, size_t n) {
    const Program *p = &vm->prog;
    int32_t **held = calloc(p->nfuncs, sizeof *held);   /* handlers_walk's of the functions that frames are of */
    uint32_t *work = NULL;
    size_t room = 0, h = 0;
    int ok = held ? 1 : -1;
    for (size_t i = 0; i < n && ok > 0; i++) {
        const FrameRef *f = &frames[i];
        const Function *fn = &p->funcs[f->func];
        const uint32_t from = fn->code_offset, len = fn->code_end - from;
        int top = i + 1 == n, stopped = !top && is_debug(p, frames[i + 1].func);
        uint32_t pc = top ? vm->pc : frames[i + 1].ret_pc;
        size_t end = f->base + fn->nlocals;
        if (top ? vm->sp != end + 1 : !stopped && frames[i + 1].head != end) ok = 0;
        else if (!stopped && (pc < from || pc >= fn->code_end || p->code[pc] != ROP_RESULT)) ok = 0;
        else if (!held[f->func]) {
            if (len > room) {
                free(work);
                work = malloc((size_t)len * sizeof *work);
                room = work ? len : 0;
            }
            held[f->func] = malloc((size_t)len * sizeof **held);
            char why[8];
            if (!work || !held[f->func]) ok = -1;
            else if (!handlers_walk(p, f->func, held[f->func], work, why, sizeof why)) ok = 0;
        }
        if (ok <= 0) break;
        int32_t k = 0;
        for (; h < vm->hp && vm->handlers[h].fp == f->id && ok; h++, k++) {
            uint32_t at = vm->handlers[h].pc;
            ok = at >= from && at < fn->code_end && p->code[at] == ROP_CATCH && held[f->func][at - from] == k && vm->handlers[h].sp == end;
        }
        if (!stopped && held[f->func][pc - from] != k) ok = 0;
    }
    if (ok > 0 && h != vm->hp) ok = 0;
    for (size_t i = 0; held && i < n; i++) { free(held[frames[i].func]); held[frames[i].func] = NULL; }
    free(held);
    free(work);
    return ok;
}

/* (what another worker runs has its context in its struct while the world is
   stopped, and the worker takes it from there again: world_stop, world_go) */
void reg_stacks_each(VM *vm, void (*fn)(VM *vm, void *ctx), void *ctx) {
    fn(vm, ctx);
    if (!vm->shared->sched.used) return;
    FiberWalk w;
    fiber_walk_begin(vm, &w);
    for (Fiber *f = vm->shared->fibers; f; f = f->next) {
        if (f == w.runs || f->state >= FIBER_ENDED) continue;
        fiber_walk_in(vm, f);
        fn(vm, ctx);
        fiber_walk_out(vm, f);
    }
    fiber_walk_end(vm, &w);
}

/* ---- A fiber's first frame (runtime/fiber.c) ---- */
const int isa_fibers = 1;

/* <fiber start>: register 0 the fiber's closure, 1 unit, 2 what it returns,
   which fiber_end, that never comes back, is given */
#define FIBER_START "<fiber start>"
static uint32_t fiber_start_code(uint8_t *out, uint32_t *nlocals) {
    uint32_t n = 0;
    out[n++] = ROP_CALL; write_u32(out + n, 0); n += 4; write_u32(out + n, 1); n += 4;
    out[n++] = ROP_RESULT; write_u32(out + n, 2); n += 4;
    out[n++] = ROP_PRIMPUSH; write_u32(out + n, PRIM_fiber_end); n += 4; write_u32(out + n, 2); n += 4;
    out[n++] = ROP_RESULT; write_u32(out + n, 2); n += 4;
    out[n++] = ROP_RET; write_u32(out + n, 2); n += 4;
    *nlocals = 3;
    return n;
}
/* the slots of a frame of it: as many as the registers of its bytecode, and
   as its native code has, where it has some */
static uint32_t start_slots(const Function *fn) { return fn->native_slots > fn->nlocals ? fn->native_slots : fn->nlocals; }
uint32_t isa_fiber_start(VM *vm, size_t *need) {
    const Program *p = &vm->prog;
    uint32_t f = vm->shared->sched.start;
    if (!f || f >= p->nfuncs) {
        /* (an image's program has it by its name alone; function 0 is the top level) */
        for (f = p->nfuncs; f-- > 1 && !(p->funcs[f].name && strcmp(p->funcs[f].name, FIBER_START) == 0);) { }
        if (!f) return UINT32_MAX;
        vm->shared->sched.start = f;
    }
    *need = REG_HEADER + (size_t)start_slots(&p->funcs[f]) + p->funcs[f].maxstack + 1;
    return f;
}
void isa_fiber_frame(VM *vm, Fiber *f, uint32_t start, Value closure) {
    const Function *fn = &vm->prog.funcs[start];
    uint32_t slots = start_slots(fn);
    f->stack[0] = reg_info(0, 0, REG_INFO_BOTTOM);
    f->stack[1] = mk_unit();
    f->stack[2] = ret_word(vm);
    for (uint32_t i = 0; i < slots; i++) f->stack[REG_HEADER + i] = mk_unit();
    f->stack[REG_HEADER] = closure;
    f->sp = f->stack_clean = REG_HEADER + slots;   /* nothing above it claimed (vm.h, M6) */
    f->fp = REG_HEADER;
    f->fp_low = 0;
    f->func = start;
    f->pc = fn->code_offset;
    f->frames_active = 1;
    f->barrier_step = 1;
    const JitProgram *jit = vm->shared->jit_program;
    f->at = jit && start < jit->nfuncs ? jit_code(&jit->codes[start]) : NULL;
}
/* A fiber waits at the RESULT of a primitive that switched, whose live
   registers the table of the return points has (live.c), or at its first
   instruction, where every register is a root; or where native code left it,
   by that place's pc, whose table is native code's alone: of a frame that
   the interpreter made of such a function (an image's) every slot is one */
void isa_fiber_top(VM *vm) {
    if (vm->prog.funcs[vm->func].native_slots && !vm->fiber->at) return;
    vm->top_frame = vm->stack + vm->fp;
    vm->top_live = reg_frame_live(vm, vm->func, vm->pc);
}
/* ENTER f, x: register f may be dead at the RESULT the fiber waited at, and
   unit since a collection; x is unit whether or not it is live */
void isa_fiber_again(VM *vm, Fiber *f, Value v) {
    const uint8_t *code = vm->prog.code;
    f->pc -= 9;
    if (code[f->pc] != ROP_ENTER) vm_fatal(vm, "a fiber that waited for a suspension at no ENTER");
    f->stack[f->fp + (size_t)read_i32(code + f->pc + 1)] = v;
}
/* the frames whose return word is a landing in code that dies given the
   interpreter's, their info words told their callers */
size_t reg_frames_to_interpreter(VM *vm, const CodeObject *codes) {
    FrameRef f;
    size_t n = 0;
    for (int more = vm_frame_top(vm, &f); more; more = vm_frame_down(vm, &f), n++) {
        if (reg_interp_word(vm, ret_word_at(vm, f.base)) || (codes && !codes[f.caller_func].dying)) continue;
        vm->stack[f.base - 3] = reg_info(f.caller_func, f.ret_pc, REG_INFO_CALLER);
        set_ret_word_at(vm, f.base, ret_word(vm));
    }
    return n;
}
void reg_frames_ret_word(VM *vm) {
    FrameRef f;
    for (int more = vm_frame_top(vm, &f); more; more = vm_frame_down(vm, &f))
        if (reg_interp_word(vm, ret_word_at(vm, f.base))) set_ret_word_at(vm, f.base, ret_word(vm));
}
static void stack_to_interpreter(VM *vm, void *ctx) {
    (void)ctx;
    reg_frames_to_interpreter(vm, NULL);
    reg_frames_ret_word(vm);
}
void vm_frames_to_interpreter(VM *vm) { reg_stacks_each(vm, stack_to_interpreter, NULL); }

/* Register-native safepoints name frame bases in the moving value stack. */
void vm_safepoints_save(const VM *vm, NativeSafepoints *saved) {
    saved->has_top = vm->top_frame != NULL;
    saved->has_verify = vm->verify_frame != NULL;
    saved->top = saved->has_top ? (const Value *)vm->top_frame - vm->stack : 0;
    saved->verify = saved->has_verify ? (const Value *)vm->verify_frame - vm->stack : 0;
}
void vm_safepoints_restore(VM *vm, const NativeSafepoints *saved) {
    vm->top_frame = saved->has_top ? (const void *)(vm->stack + saved->top) : NULL;
    vm->verify_frame = saved->has_verify ? (const void *)(vm->stack + saved->verify) : NULL;
}

/* ---- Eval/apply proper (the haskell98 roadmap's D15 C) ----
   A call of n arguments through a closure that has not n parameters, or
   through a partial application, is this general path's (src/isa/regs.sml:
   CALL, TAILCALL, CALLN, TAILCALLN). The closure and the arguments are on
   the stack above the running frame's registers, where the collector sees
   them, the last at vm->sp - 1. A partial application is a K_CLOSURE whose
   field 0 is REG_PAP, its contag what it still wants, field 1 the closure
   it applies, and the rest what it was given; a closure of k parameters
   says k in its contag, 0 for one. */

static void apply_site(VM *vm, uint32_t caller, uint32_t callee, uint32_t n, uint32_t kind, uint64_t times);

/* <apply K R>: register 0 the closure, 1 to K its arguments, K + 1 to K + R
   the rest, K + R + 1 what the first call returns, which the rest are given
   to by a tail call */
static uint32_t apply_code(uint8_t *out, uint32_t k, uint32_t r, uint32_t *nlocals) {
    uint32_t n = 0, d = k + r + 1;
    if (k == 1) { out[n++] = ROP_CALL; write_u32(out + n, 0); n += 4; write_u32(out + n, 1); n += 4; }
    else {
        out[n++] = ROP_CALLN; write_u32(out + n, 0); n += 4; write_u32(out + n, k); n += 4;
        for (uint32_t i = 1; i <= k; i++) { write_u32(out + n, i); n += 4; }
    }
    out[n++] = ROP_RESULT; write_u32(out + n, d); n += 4;
    if (r == 1) { out[n++] = ROP_TAILCALL; write_u32(out + n, d); n += 4; write_u32(out + n, k + 1); n += 4; }
    else {
        out[n++] = ROP_TAILCALLN; write_u32(out + n, d); n += 4; write_u32(out + n, r); n += 4;
        for (uint32_t i = 0; i < r; i++) { write_u32(out + n, k + 1 + i); n += 4; }
    }
    *nlocals = d + 1;
    return n;
}

/* the table of the general path's functions, by their names, made again
   where the program has another number of functions than it was made of */
static void apply_table(VM *vm) {
    Program *p = &vm->prog;
    if (vm->apply_nfuncs == p->nfuncs && (vm->apply_stubs || vm->apply_return != UINT32_MAX)) return;
    uint32_t kmax = 0, rmax = 0;
    for (uint32_t f = 0; f < p->nfuncs; f++) {
        unsigned k, r;
        /* sscanf only on the names is_apply finds: it costs a few hundred
           instructions a name, and every program loaded pays for this */
        if (is_apply(p, f) && sscanf(p->funcs[f].name, "<apply %u %u>", &k, &r) == 2) {
            if (k > kmax) kmax = k;
            if (r > rmax) rmax = r;
        }
    }
    free(vm->apply_stubs);
    vm->apply_stubs = NULL;
    vm->apply_kmax = kmax; vm->apply_rmax = rmax;
    vm->apply_return = UINT32_MAX;
    if (kmax && rmax) {
        vm->apply_stubs = malloc((size_t)kmax * rmax * sizeof(uint32_t));
        if (!vm->apply_stubs) vm_limit(vm, "out of memory (apply stubs)");
        for (size_t i = 0; i < (size_t)kmax * rmax; i++) vm->apply_stubs[i] = UINT32_MAX;
    }
    for (uint32_t f = 0; f < p->nfuncs; f++) {
        unsigned k, r;
        if (!is_apply(p, f)) continue;
        if (strcmp(p->funcs[f].name, "<apply return>") == 0) vm->apply_return = f;
        else if (sscanf(p->funcs[f].name, "<apply %u %u>", &k, &r) == 2 && k >= 1 && r >= 1)
            vm->apply_stubs[(size_t)(k - 1) * rmax + (r - 1)] = f;
    }
    vm->apply_nfuncs = p->nfuncs;
}

/* The general path's functions added to a program that has an n-ary call
   or closure: <apply return>, and <apply K R> for each K up to the most
   parameters a closure of it has and each R up to one less than the most
   arguments a call of it gives, those it has not already -- an image's
   program has them, and a unit loaded later (loader.c) may need more, as
   the REPL's code does; and <fiber start>, to one that says fiber_spawn
   and has it not. The compiler puts all of them into a program that it makes
   native code of (lib/compiler/backend/vmfuncs.sml), by the same names and
   the same counts, so that they have native code too: what is asked for
   here is asked for there. 1, or 0 and why. */
int vm_isa_after_load(VM *vm, char *err, size_t errlen) {
    Program *p = &vm->prog;
    size_t need;
    if (p->spawns && isa_fiber_start(vm, &need) == UINT32_MAX) {
        uint8_t start[64];
        uint32_t registers, length = fiber_start_code(start, &registers);
        if (program_add_function(vm, FIBER_START, start, length, registers, 2, err, errlen) == UINT32_MAX) return 0;
    }
    /* what the check of the code found (validate_program_from), not the
       code read again: every program loaded pays for this */
    uint32_t amax0 = p->apply_amax, nmax0 = p->apply_nmax;
    uint32_t amax = amax0 > 1 ? amax0 : 1, nmax = nmax0 > 1 ? nmax0 : 1;
    int any = amax0 || nmax0;
    const char *stats = getenv("RUNE_APPLY_STATS");
    if (stats && (*stats == '1' || *stats == '2')) vm->apply.stats = *stats - '0';
    if (!any) return 1;
    /* those it has: the table as it is before any is added */
    vm->apply_nfuncs = UINT32_MAX;
    apply_table(vm);
    uint32_t *had = vm->apply_stubs, hk = vm->apply_kmax, hr = vm->apply_rmax;
    vm->apply_stubs = NULL;
    int ok = 1;
    uint8_t code[64];
    uint32_t nlocals, len;
    if (vm->apply_return == UINT32_MAX) {
        len = return_function_code(code, &nlocals);
        ok = program_add_function(vm, "<apply return>", code, len, nlocals, 1, err, errlen) != UINT32_MAX;
    }
    for (uint32_t k = 1; ok && k <= amax; k++)
        for (uint32_t r = 1; ok && r + 1 <= nmax; r++) {
            if (had && k <= hk && r <= hr && had[(size_t)(k - 1) * hr + (r - 1)] != UINT32_MAX) continue;
            uint8_t *buf = malloc(32 + 4 * (size_t)(k + r));
            if (!buf) { snprintf(err, errlen, "out of memory"); ok = 0; break; }
            char name[48];
            snprintf(name, sizeof name, "<apply %u %u>", k, r);
            len = apply_code(buf, k, r, &nlocals);
            ok = program_add_function(vm, name, buf, len, nlocals, k + r + 1, err, errlen) != UINT32_MAX;
            free(buf);
        }
    free(had);
    vm->apply_nfuncs = UINT32_MAX;
    apply_table(vm);
    return ok;
}

/* the frame of function f entered with the count values at stack[from],
   its closure cv (unit for none): above the running frame, whose
   registers end at t, returning to the RESULT at ret_pc; or, for a tail
   call, in the running frame's place */
static void apply_enter(VM *vm, uint32_t f, Value cv, size_t t, size_t from, uint32_t count, int tail, uint32_t ret_pc) {
    const Function *fn = &vm->prog.funcs[f];
    size_t top = tail ? vm->fp : t + REG_HEADER;
    size_t need = top + fn->nlocals + fn->maxstack;
    if (need < from + count) need = from + count;
    if (need > vm->stack_cap) vm_grow_stack(vm, need);
    memmove(vm->stack + top, vm->stack + from, (size_t)count * sizeof(Value));
    for (uint32_t i = count; i < fn->nlocals; i++) vm->stack[top + i] = mk_unit();
    if (tail) vm->stack[top - 2] = cv;   /* the header keeps its caller and its return */
    else {
        vm->stack[top - 3] = reg_info(vm->func, ret_pc, REG_INFO_CALLER);
        vm->stack[top - 2] = cv;
        vm->stack[top - 1] = vm->shared->ret_word;
        vm->fp = top;
    }
    vm->func = f;
    vm->sp = top + fn->nlocals;
    vm->pc = fn->code_offset;
}

void vm_isa_workers(VM *vm) {
    apply_table(vm);
    FOR_WORKERS(vm, k) k->apply.stats = vm->apply.stats;
    jit_workers(vm);
}
int vm_isa_many(void) { return 1; }
uint32_t reg_apply_stub(VM *vm, uint32_t k, uint32_t r) {
    apply_table(vm);   /* an image's program has its functions, and no table until here */
    if (!vm->apply_stubs || k < 1 || r < 1 || k > vm->apply_kmax || r > vm->apply_rmax) return UINT32_MAX;
    return vm->apply_stubs[(size_t)(k - 1) * vm->apply_rmax + (r - 1)];
}

/* with RUNE_APPLY_STATS=2, the general path's uses by site as well: the
   calling function, the function of the closure applied (a partial
   application's own), the arguments it is given (with a partial
   application's) and the case, the names kept as they are first seen
   (the program is gone at exit); the most used printed at exit */
enum { APPLY_SITES = 1 << 14 };
typedef struct ApplySite { uint32_t caller, callee, n, kind; uint64_t count; char *in, *of; } ApplySite;
static char *apply_name(VM *vm, uint32_t f) {
    const char *s = f < vm->prog.nfuncs && vm->prog.funcs[f].name ? vm->prog.funcs[f].name : "?";
    char *c = malloc(strlen(s) + 1);
    if (c) memcpy(c, s, strlen(s) + 1);
    return c;
}
static void apply_site(VM *vm, uint32_t caller, uint32_t callee, uint32_t n, uint32_t kind, uint64_t times) {
    ApplySite *sites = vm->apply.sites ? vm->apply.sites : (vm->apply.sites = calloc(APPLY_SITES, sizeof *sites));
    if (!sites) return;
    uint32_t h = (caller * 2654435761u ^ callee * 40503u ^ n * 97u ^ kind) & (APPLY_SITES - 1);
    for (uint32_t i = 0; i < APPLY_SITES; i++, h = (h + 1) & (APPLY_SITES - 1)) {
        ApplySite *s = &sites[h];
        if (s->count && (s->caller != caller || s->callee != callee || s->n != n || s->kind != kind)) continue;
        if (!s->count) {
            s->caller = caller; s->callee = callee; s->n = n; s->kind = kind;
            s->in = apply_name(vm, caller); s->of = apply_name(vm, callee);
        }
        s->count += times;
        return;
    }
}
static int apply_site_order(const void *a, const void *b) {
    uint64_t x = ((const ApplySite *)a)->count, y = ((const ApplySite *)b)->count;
    return x < y ? 1 : x > y ? -1 : 0;
}
static void apply_report(VM *vm) {
    FOR_WORKERS(vm, k) {
        if (k == vm) continue;
        for (int i = 0; i < 4; i++) vm->apply.general[i] += k->apply.general[i];
        for (int i = 0; i < 6; i++) vm->apply.fast[i] += k->apply.fast[i];
        const ApplySite *s = k->apply.sites;
        for (int i = 0; s && i < APPLY_SITES; i++) if (s[i].count) apply_site(vm, s[i].caller, s[i].callee, s[i].n, s[i].kind, s[i].count);
    }
    const uint64_t *general = vm->apply.general, *fast = vm->apply.fast;
    if (vm->apply.sites) {
        static const char *kinds[] = { "saturated", "partial", "over-applied" };
        qsort(vm->apply.sites, APPLY_SITES, sizeof(ApplySite), apply_site_order);
        for (int i = 0; i < 40 && vm->apply.sites[i].count; i++) {
            const ApplySite *s = &vm->apply.sites[i];
            fprintf(stderr, "runevm: apply site %llu %s, %u arguments, in %s, of %s\n", (unsigned long long)s->count,
                    kinds[s->kind], s->n, s->in ? s->in : "?", s->of ? s->of : "?");
        }
    }
    fprintf(stderr, "runevm: apply: general %llu saturated, %llu partial, %llu over-applied, %llu partial applications applied\n",
            (unsigned long long)general[0], (unsigned long long)general[1],
            (unsigned long long)general[2], (unsigned long long)general[3]);
    fprintf(stderr, "runevm: apply: compiled %llu partial, %llu partial applications applied, %llu in tail calls, %llu over-applied, %llu in tail calls, %llu partial of partial\n",
            (unsigned long long)fast[0], (unsigned long long)fast[1],
            (unsigned long long)fast[2], (unsigned long long)fast[3],
            (unsigned long long)fast[4], (unsigned long long)fast[5]);
}

void vm_isa_report(VM *vm) {
    if (vm->shared->jit.stats) jit_print_stats(vm);
    if (vm->apply.stats) apply_report(vm);
}
void vm_isa_release(struct JitProgram *jit) { jit_release(jit); }
void vm_isa_worker_release(VM *vm) { jit_worker_release(vm); }
void vm_isa_forked(VM *vm) {
    JitProgram *jit = vm->shared->jit_program;
    if (!jit) return;
    jit->code_forked = jit->region == JIT_REGION_TWICE;
    /* perf's map is of one process, by its number: the child has its own,
       with what was compiled before it; what --jit-dump writes is the
       parent's alone */
    if (jit->perf_map) {
        fclose(jit->perf_map);
        jit->perf_map = NULL;
        for (uint32_t f = 0; f < jit->nfuncs; f++) if (jit->codes[f].entry) jit_perf_map(vm, jit, f);
    }
    vm->shared->jit.dump = NULL;
}

int reg_apply(VM *vm, uint32_t n, int tail, uint32_t ret_pc) {
    Program *p = &vm->prog;
    size_t t = vm->sp - (n + 1);   /* the closure; the arguments after it */
    for (;;) {
        Value fv = vm->stack[t];
        if (!val_is(fv, T_PTR) || obj_kind(val_ptr(fv)) != K_CLOSURE) vm_fatal(vm, "expected closure in call");
        Obj *c = val_ptr(fv);
        int64_t fidx = val_imm(obj_field(c, 0));
        if (fidx == REG_PAP) {
            /* what it was given before the arguments, and the closure it applies */
            uint32_t s = obj_len(c) - 2;
            vm->apply.general[3]++;
            if (vm->sp + s > vm->stack_cap) { vm_grow_stack(vm, vm->sp + s); c = val_ptr(vm->stack[t]); }
            memmove(vm->stack + t + 1 + s, vm->stack + t + 1, (size_t)n * sizeof(Value));
            for (uint32_t i = 0; i < s; i++) vm->stack[t + 1 + i] = obj_field(c, 2 + i);
            vm->stack[t] = obj_field(c, 1);
            n += s;
            vm->sp += s;
            continue;
        }
        if (fidx <= CLOSURE_NARY(0)) fidx = CLOSURE_NARY(fidx);   /* a closure of more than one parameter (CLOSUREN) */
        if (fidx < 0 || (uint64_t)fidx >= p->nfuncs) vm_fatal(vm, "bad function index");
        uint32_t arity = obj_contag(c) ? obj_contag(c) : 1;
        if (n == arity) {
            vm->apply.general[0]++;
            if (vm->apply.stats == 2) apply_site(vm, vm->func, (uint32_t)fidx, n, 0, 1);
            apply_enter(vm, (uint32_t)fidx, fv, t, t + 1, n, tail, ret_pc);
            return REG_APPLY_ENTERED;
        }
        if (n < arity) {
            /* a partial application, made with the closure and the
               arguments where the collector sees them */
            vm->apply.general[1]++;
            if (vm->apply.stats == 2) apply_site(vm, vm->func, (uint32_t)fidx, n, 1, 1);
            Obj *pap = vm_alloc_fields(vm, K_CLOSURE, (uint16_t)(arity - n), n + 2);
            Value *fs = obj_fields(pap);
            fs[0] = mk_int(REG_PAP);
            for (uint32_t i = 0; i <= n; i++) fs[1 + i] = vm->stack[t + i];
            Value v = mk_ptr(pap);
            vm->stack[t] = v;
            vm->sp = t + 1;
            if (!tail) return REG_APPLY_VALUE;
            /* in tail position, the frame returns it: <apply return> in its place */
            apply_table(vm);
            if (vm->apply_return == UINT32_MAX) vm_fatal(vm, "a partial application in tail position, in a program without <apply return>");
            apply_enter(vm, vm->apply_return, mk_unit(), t, t, 1, 1, ret_pc);
            return REG_APPLY_ENTERED;
        }
        /* over-applied: <apply K R> given the closure and every argument,
           which enters it with its K and gives what it returns the rest */
        vm->apply.general[2]++;
        if (vm->apply.stats == 2) apply_site(vm, vm->func, (uint32_t)fidx, n, 2, 1);
        uint32_t k = arity, r = n - arity;
        apply_table(vm);
        uint32_t stub = k <= vm->apply_kmax && r <= vm->apply_rmax && vm->apply_stubs ? vm->apply_stubs[(size_t)(k - 1) * vm->apply_rmax + (r - 1)] : UINT32_MAX;
        if (stub == UINT32_MAX) vm_fatal(vm, "a closure of %u parameters given %u arguments, and no <apply %u %u>", k, n, k, r);
        apply_enter(vm, stub, mk_unit(), t, t, n + 1, tail, ret_pc);
        return REG_APPLY_ENTERED;
    }
}

/* 0: on (the mask holds the interrupt, or nothing a jump back raises
   waits); 1: raised; 2: the VM at the instruction's start for the debug
   loop (runtime/debug.c); 3: another fiber runs, for the monitor asked for
   a turn or this one has to wait, and the VM is where that one goes on. Out
   of the loops' way, so that their code is what it was, and out of interp.c,
   whose accesses of what workers share are plain: a worker among several
   asks it too (many_loop.c). */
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

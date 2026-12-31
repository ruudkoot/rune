/* What of a VM is the stack bytecode's (src/isa/stack.sml): the check of a
   program's code, its disassembly, and the fingerprint that .rbc files and
   images carry. Each VM links its own: runevm-stack this one, from
   build/librune.a, and runevm the register bytecode's
   (runtime/register/isa_regs.c), whose definitions are taken before the
   archive's. */
#include "vm.h"
#include "opcodes.h"

const uint32_t isa_fingerprint = STACK_ISA_FINGERPRINT;
const char isa_image_magic[ISA_IMAGE_MAGIC_SIZE] = "runevm image 19 isa " STACK_ISA_FINGERPRINT_HEX;

/* This VM runs one fiber (runtime/fiber.h): its loop answers no
   PRIM_SWITCHED, and its frames are records beside the stack, which a
   fiber does not keep (FIBER_RUNNING). */
const int isa_fibers = 0;
uint32_t isa_fiber_start(VM *vm, size_t *need) { (void)vm; *need = 0; return UINT32_MAX; }
void isa_fiber_frame(VM *vm, Fiber *f, uint32_t start, Value closure) { (void)vm; (void)f; (void)start; (void)closure; }
void isa_fiber_top(VM *vm) { (void)vm; }
void vm_isa_workers(VM *vm) { (void)vm; }
int vm_isa_many(void) { return 0; }
void isa_fiber_again(VM *vm, Fiber *f, Value v) { (void)vm; (void)f; (void)v; }

/* byte length of an instruction, or 0 for an invalid opcode */
static inline int instr_length(uint8_t op) {
    if (op >= OP__COUNT) return 0;
    return 1 + 4 * op_nargs[op];
}

static int fail(char *err, size_t errlen, const char *msg) {
    snprintf(err, errlen, "%s", msg);
    return 0;
}

/* What the stack is wherever a function's code gets to an instruction: how
   many values lie above the locals, and how many handlers of the function
   are installed; -1 where no way from the entry leads. */
typedef struct At { int32_t height, handlers; } At;

/* Every instruction that function fi can reach from its entry given what
   the stack is there (at, by how far from the function's start), or 0 and a
   message: the same whichever way it is reached, never less than it takes,
   and no handler left where the function is. Neither the loop's pushes and
   pops nor a raise check (runtime/stack/interp.c, vm_raise), which this is
   what makes safe; the compiler's code always keeps it, as its check says
   too (src/isa/rbccheck.sml). A handler's code begins with the exception on
   the stack where PUSHHANDLER found it, its handler gone. The function's
   deepest stack is given to `deep`. `work` has room for as many places as
   the function has bytes. Called once the instructions' starts and operands
   are known to be sound. */
static int stack_walk(const Program *p, uint32_t fi, At *at, uint32_t *work, int32_t *deep, char *err, size_t errlen) {
    const Function *fn = &p->funcs[fi];
    const uint32_t from = fn->code_offset;
    uint32_t nwork = 0;
    int32_t deepest = 0;
    for (uint32_t i = 0; i < fn->code_end - from; i++) at[i] = (At){-1, -1};
    at[0] = (At){0, 0};
    work[nwork++] = from;
#define GOES(to_, height_, handlers_) do { \
        uint32_t t_ = (to_); \
        At a_ = {(height_), (handlers_)}, *old_ = &at[t_ - from]; \
        if (old_->height < 0) { \
            *old_ = a_; \
            if (a_.height > deepest) deepest = a_.height; \
            work[nwork++] = t_; \
        } else if (old_->height != a_.height) { \
            snprintf(err, errlen, "the stack is %d and %d deep at %u", old_->height, a_.height, t_); \
            return 0; \
        } else if (old_->handlers != a_.handlers) { \
            snprintf(err, errlen, "%d and %d handlers are installed at %u", old_->handlers, a_.handlers, t_); \
            return 0; \
        } \
    } while (0)
    while (nwork > 0) {
        uint32_t pc = work[--nwork];
        int32_t h = at[pc - from].height, handlers = at[pc - from].handlers;
        uint8_t op = p->code[pc];
        int len = instr_length(op);
        int32_t a = op_nargs[op] > 0 ? read_i32(p->code + pc + 1) : 0;
        int32_t b = op_nargs[op] > 1 ? read_i32(p->code + pc + 5) : 0;
        int32_t pops = op_pops_fixed[op];
        if (op_pops_operand[op] >= 0) pops = op_pops_operand[op] == 0 ? a : b;
        if (op_pops_arity[op] >= 0) pops = prim_arity[op_pops_arity[op] == 0 ? a : b];
        if (pops > h) {
            snprintf(err, errlen, "the stack underflows at %u", pc);
            return 0;
        }
        int32_t after = h - pops + op_pushes[op];
        if (after > deepest) deepest = after;
        int flow = op_flow[op];
        if (op == OP_PUSHHANDLER) {
            GOES((uint32_t)a, h + 1, handlers);
            handlers++;
        } else if (op == OP_POPHANDLER) {
            if (handlers == 0) { snprintf(err, errlen, "a handler removed at %u where none is installed", pc); return 0; }
            handlers--;
        } else if (handlers > 0 && (flow == FLOW_RETURN || flow == FLOW_TAILCALL)) {
            snprintf(err, errlen, "a handler still installed where %s is left at %u", fn->name, pc);
            return 0;
        }
        /* a SWITCH goes to the targets of the table of JUMPs after it
           (validate_program has checked it), or past the table */
        if (flow == FLOW_SWITCH) {
            uint32_t table = pc + (uint32_t)len;
            for (int32_t k = 0; k <= a; k++)
                GOES(k < a ? (uint32_t)read_i32(p->code + table + 5 * (uint32_t)k + 1) : table + 5 * (uint32_t)a, after, handlers);
            continue;
        }
        for (int k = 0; k < op_nargs[op]; k++)
            if (op_kinds[op][k] == OPND_LABEL) GOES((uint32_t)(k == 0 ? a : b), after, handlers);
        if (flow == FLOW_NEXT || flow == FLOW_BRANCH || flow == FLOW_CALL) {
            if (pc + (uint32_t)len >= fn->code_end) {
                snprintf(err, errlen, "the code runs off the end of %s", fn->name);
                return 0;
            }
            GOES(pc + (uint32_t)len, after, handlers);
        }
    }
#undef GOES
    *deep = deepest;
    return 1;
}

/* The room of a walk for the largest of the functions from first on, or 0. */
static int walk_room(const Program *p, uint32_t first, At **at, uint32_t **work) {
    size_t most = 1;
    for (uint32_t fi = first; fi < p->nfuncs; fi++)
        if (p->funcs[fi].code_end - p->funcs[fi].code_offset > most) most = p->funcs[fi].code_end - p->funcs[fi].code_offset;
    *at = malloc(most * sizeof **at);
    *work = malloc(most * sizeof **work);
    return *at && *work;
}

/* How deep each function's operand stack goes (Function.maxstack), of the
   functions from first on, or 0 and a message. */
static int stack_heights(Program *p, uint32_t first, char *err, size_t errlen) {
    At *at;
    uint32_t *work;
    int ok = walk_room(p, first, &at, &work) || fail(err, errlen, "out of memory");
    for (uint32_t fi = first; fi < p->nfuncs && ok; fi++) {
        int32_t deepest = 0;
        ok = stack_walk(p, fi, at, work, &deepest, err, errlen);
        p->funcs[fi].maxstack = (uint32_t)deepest + 1;
    }
    free(at);
    free(work);
    return ok;
}

/* Where every instruction of a program begins, or NULL and a message: the
   opcodes, the ranges of the operands, and the jump targets and function
   entries, which must be instruction boundaries. The caller frees it.

   A .rbc is untrusted input and so, since Runtime.restore, is an image: both
   carry code, and both come through here (runtime/image.c).

   validate_program_from checks the functions from first on, and the code
   from where the first of them begins, which is what a unit appended to
   the program brings (runtime/loader.c, load_unit_mem): what is before it
   was checked when it came. Its result is indexed from that place. */
/* whether function f is one of the general path's (D15 C, vm_isa_after_load) */
static int apply_function(const Program *p, uint32_t f) {
    return p->funcs[f].name && strncmp(p->funcs[f].name, "<apply ", 7) == 0;
}
/* One that the VM makes of the K arguments a closure takes and the R that
   are left is found by its name, a file's as well as its own
   (apply_table): it has a local for each of them and for the closure, and
   no more of them than a call may give. */
static int apply_sound(const Program *p, uint32_t f) {
    unsigned k, r;
    if (!apply_function(p, f) || sscanf(p->funcs[f].name, "<apply %u %u>", &k, &r) != 2) return 1;
    return k >= 1 && r >= 1 && k <= APPLY_MOST && r < APPLY_MOST && k + r < p->funcs[f].nlocals;
}

uint8_t *validate_program(Program *p, char *err, size_t errlen) {
    return validate_program_from(p, 0, err, errlen);
}

/* (no executable carries stack bytecode, so that none of it is trusted:
   what the check finds) */
int program_facts(Program *p, char *err, size_t errlen) {
    uint8_t *starts = validate_program(p, err, errlen);
    free(starts);
    return starts != NULL;
}

uint8_t *validate_program_from(Program *p, uint32_t first, char *err, size_t errlen) {
    if (first >= p->nfuncs) { fail(err, errlen, "no function to check"); return NULL; }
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
    if (first == 0) p->reruns = p->suspends = p->selects = 0;
    uint32_t fi = first;
    uint32_t pc = base;
    /* whether the function fi says UPDATE, and BLACKHOLE (Program's reruns) */
    int updates = 0, holes = 0;
    int32_t made = -1;   /* the function of the CLOSURE that is the instruction before, else -1 */
    while (pc < p->code_len) {
        while (fi + 1 < p->nfuncs && pc >= p->funcs[fi + 1].code_offset) {
            if (updates && !holes) p->reruns = 1;
            updates = holes = 0;
            made = -1;
            fi++;
        }
        uint8_t op = p->code[pc];
        int len = instr_length(op);
        if (len == 0) { free(starts); snprintf(err, errlen, "invalid opcode %u at %u", op, pc); return NULL; }
        if (pc + len > p->code_len) { free(starts); fail(err, errlen, "truncated instruction"); return NULL; }
        starts[pc - base] = 1;
        int32_t a = len > 1 ? read_i32(p->code + pc + 1) : 0;
        int32_t b = len > 5 ? read_i32(p->code + pc + 5) : 0;
        /* each operand by its kind (src/isa/isa.sml); a label is checked
           below, once every instruction's start is known */
        int bad = 0;
        for (int k = 0; k < op_nargs[op] && !bad; k++) {
            int32_t v = k == 0 ? a : b;
            switch ((enum OperandKind)op_kinds[op][k]) {
            case OPND_CONSTANT: bad = v < 0 || (uint32_t)v >= p->nconsts; break;
            case OPND_STRING_CONSTANT: bad = v < 0 || (uint32_t)v >= p->nconsts || !val_is(p->consts[v], T_PTR); break;
            case OPND_IMMEDIATE: break;
            /* one an object's header holds, but a nullary constructor's,
               an immediate, in CON0 and JUMPIFNOTTAG (runtime/value.h) */
            case OPND_TAG: bad = v < 0 || v > (op == OP_CON0 || op == OP_JUMPIFNOTTAG ? TAG_IMM_MAX : TAG_BOXED_MAX); break;
            case OPND_LOCAL: bad = v < 0 || (uint32_t)v >= p->funcs[fi].nlocals; break;
            case OPND_ENV_SLOT: bad = v < 0; break;
            case OPND_GLOBAL: bad = v < 0 || (uint32_t)v >= p->nglobals; break;
            case OPND_FUNCTION: bad = v < 0 || (uint32_t)v >= p->nfuncs; break;
            case OPND_LABEL: case OPND_HANDLER_LABEL: break;
            case OPND_PRIMITIVE: bad = v < 0 || v >= PRIM__COUNT; break;
            case OPND_COUNT: bad = v < 0 || v > (op == OP_CALLN || op == OP_TAILCALLN ? APPLY_MOST + 1 : 1000000); break;
            case OPND_FIELD: bad = v < 0; break;
            case OPND_BUILTIN_EXN: bad = v < 0 || v >= NUM_BUILTIN_EXNS; break;
            }
        }
        /* an object of fields has one at least (TUPLE of none makes unit) */
        if (op == OP_CONN && b < 1) bad = 1;
        /* a known call gives no more arguments than its function has locals */
        if ((op == OP_CALLK || op == OP_TAILCALLK) && !bad) bad = (uint32_t)b > p->funcs[a].nlocals;
        /* D15 C: a closure of 2 parameters or more (ARITY, of the CLOSURE
           before it), as many as its function has locals at most, a call
           through one of 2 arguments or more (CALLN, TAILCALLN: m the closure
           and they); the most of each, for the general path's functions
           (vm_isa_after_load), whose own calls are none of it */
        if (op == OP_ARITY && !bad) {
            bad = a < 2 || a > APPLY_MOST;
            if (!bad && (made < 0 || (uint32_t)a > p->funcs[made].nlocals)) {
                free(starts);
                if (made < 0) snprintf(err, errlen, "an ARITY at %u that follows no CLOSURE", pc);
                else snprintf(err, errlen, "a closure of %d parameters of a function of %u locals at %u", a, p->funcs[made].nlocals, pc);
                return NULL;
            }
            if (!bad && (uint32_t)a > p->apply_amax) p->apply_amax = (uint32_t)a;
        }
        made = op == OP_CLOSURE ? a : -1;
        if ((op == OP_CALLN || op == OP_TAILCALLN) && !bad) { bad = a < 3; if (!bad && (uint32_t)a - 1 > p->apply_nmax && !apply_function(p, fi)) p->apply_nmax = (uint32_t)a - 1; }
        if (op == OP_UPDATE) updates = 1;
        if (op == OP_BLACKHOLE) holes = 1;
        if (op == OP_UPDATE || op == OP_BLACKHOLE) p->suspends = 1;
        if (op == OP_PRIM && a == PRIM_thunk_selector) p->selects = 1;
        /* a base is a word of 30 bits, as the compiler makes them (the loop
           widens it with its sign, and compiled code of the register
           bytecode's does not) */
        if (op == OP_SWITCHWORD && (uint32_t)b >= SWITCHWORD_MOST) bad = 1;
        if (bad) { free(starts); snprintf(err, errlen, "bad operand for %s at %u", op_names[op], pc); return NULL; }
        pc += len;
    }
    if (updates && !holes) p->reruns = 1;
    if (p->selects && p->reruns) { free(starts); fail(err, errlen, SELECTS_AND_RERUNS); return NULL; }
    /* jump targets and function entries must be instruction boundaries, a
       jump stays in its function, and none goes between a CLOSURE and its
       ARITY; a SWITCH's table is JUMPs of its own function, which the code
       goes on after */
    pc = base;
    fi = first;
    while (pc < p->code_len) {
        while (fi + 1 < p->nfuncs && pc >= p->funcs[fi + 1].code_offset) fi++;
        uint8_t op = p->code[pc];
        int len = instr_length(op);
        if (op_flow[op] == FLOW_SWITCH) {
            uint32_t n = (uint32_t)read_i32(p->code + pc + 1);
            uint64_t end = (uint64_t)pc + (uint32_t)len + 5 * (uint64_t)n;
            int bad = end >= p->funcs[fi].code_end;
            for (uint32_t k = 0; k < n && !bad; k++) {
                uint32_t e = pc + (uint32_t)len + 5 * k;
                bad = !starts[e - base] || p->code[e] != OP_JUMP;
            }
            if (bad || !starts[end - base]) { free(starts); snprintf(err, errlen, "bad %s table at %u", op_names[op], pc); return NULL; }
        }
        for (int k = 0; k < op_nargs[op]; k++)
            if (op_kinds[op][k] == OPND_LABEL || op_kinds[op][k] == OPND_HANDLER_LABEL) {
                int32_t t = read_i32(p->code + pc + 1 + 4 * k);
                if (t < 0 || (uint32_t)t < p->funcs[fi].code_offset || (uint32_t)t >= p->funcs[fi].code_end || !starts[(uint32_t)t - base]
                    || p->code[t] == OP_ARITY) {
                    free(starts); snprintf(err, errlen, "bad jump target at %u", pc); return NULL;
                }
            }
        pc += len;
    }
    for (uint32_t i = first; i < p->nfuncs; i++)
        if (!starts[p->funcs[i].code_offset - base]) { free(starts); fail(err, errlen, "function entry is not an instruction"); return NULL; }
    /* the representations section is the register bytecode's (runtime/register) */
    for (uint32_t i = first; i < p->nfuncs; i++)
        if (p->funcs[i].has_meta) { free(starts); fail(err, errlen, "a representations section in stack bytecode"); return NULL; }
    for (uint32_t i = first; i < p->nfuncs; i++)
        if (!apply_sound(p, i)) { free(starts); snprintf(err, errlen, "a function that %s cannot be", p->funcs[i].name); return NULL; }
    if (!stack_heights(p, first, err, errlen)) { free(starts); return NULL; }
    return starts;
}

/* A unit's code, its own numbers made the program's (vm.h, Relocation):
   every operand by the kind the instruction set gives it. A number past
   what the unit has is refused here; the check of the code
   (validate_program_from) refuses the rest. */
int relocate_code(uint8_t *code, const Relocation *r, char *err, size_t errlen) {
    uint32_t pc = 0;
    while (pc < r->code_len) {
        uint8_t op = code[pc];
        int len = instr_length(op);
        if (len == 0) { snprintf(err, errlen, "invalid opcode %u at %u", op, pc); return 0; }
        if ((uint64_t)pc + (uint32_t)len > r->code_len) return fail(err, errlen, "truncated instruction");
        for (int k = 0; k < op_nargs[op]; k++) {
            uint8_t *o = code + pc + 1 + 4 * k;
            int32_t v = read_i32(o);
            uint32_t to;
            switch ((enum OperandKind)op_kinds[op][k]) {
            case OPND_FUNCTION:
                if (v >= 0 && (uint32_t)v < r->nfuncs) to = r->func_base + (uint32_t)v;
                else if (v >= 0 && (uint32_t)v - r->nfuncs < r->nimports && r->imports[(uint32_t)v - r->nfuncs] != UINT32_MAX)
                    to = r->imports[(uint32_t)v - r->nfuncs];
                else { snprintf(err, errlen, "a function of no unit for %s at %u", op_names[op], pc); return 0; }
                break;
            case OPND_GLOBAL:
                if (v < 0 || (uint32_t)v >= r->nglobals) { snprintf(err, errlen, "bad global for %s at %u", op_names[op], pc); return 0; }
                to = r->globals[v];
                break;
            case OPND_CONSTANT: case OPND_STRING_CONSTANT:
                if (v < 0 || (uint32_t)v >= r->nconsts) { snprintf(err, errlen, "bad constant for %s at %u", op_names[op], pc); return 0; }
                to = r->const_base + (uint32_t)v;
                break;
            case OPND_LABEL: case OPND_HANDLER_LABEL:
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

/* LOCAL 0, the argument, and RET, in a frame of one local */
/* runevm-stack has no debugger (runtime/debug.c) */
uint32_t debug_function_code(uint8_t *out, uint32_t *nlocals) { (void)out; *nlocals = 0; return 0; }

uint32_t return_function_code(uint8_t *out, uint32_t *nlocals) {
    out[0] = OP_LOCAL;
    write_u32(out + 1, 0);
    out[5] = OP_RET;
    *nlocals = 1;
    return 6;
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
            fprintf(out, "function %u %s (locals %u)\n", fi, p->funcs[fi].name, p->funcs[fi].nlocals);
            fi++;
        }
        uint8_t op = p->code[pc];
        int len = instr_length(op);
        fprintf(out, "  %6u  %s", pc, op_names[op]);
        for (int k = 0; k < op_nargs[op]; k++) fprintf(out, " %d", read_i32(p->code + pc + 1 + 4 * k));
        {
            const LineEntry *e = line_at(p, pc);
            if (e && e->file < p->nfiles) fprintf(out, "\t; %s:%u:%u", p->files[e->file], e->line, e->col);
        }
        fprintf(out, "\n");
        pc += len;
    }
}


/* ---- Eval/apply proper (the haskell98 roadmap's D15 C) ----
   A call through a closure that has not as many parameters as the call
   gives arguments, or through a partial application, is this general
   path's (src/isa/stack.sml: CALL, TAILCALL, CALLN, TAILCALLN). The closure and its
   n arguments are on the stack's top, the last at vm->sp - 1. A partial
   application is a K_CLOSURE whose field 0 is mk_int(-1), its contag what
   it still wants, field 1 the closure it applies and the rest what it was
   given; a closure of k parameters says k in its contag (ARITY), 0 for
   one. Over-application enters <apply K R>, which calls the closure with
   its K and what that gives with the rest, by a tail call; a partial
   application made by a tail call returns through <apply return>. Those
   functions are added to a program that has an ARITY, CALLN or TAILCALLN
   (vm_isa_after_load). */

/* <apply K R>: local 0 the closure, 1 to K its arguments, K + 1 to K + R
   the rest */
static uint32_t apply_code(uint8_t *out, uint32_t k, uint32_t r) {
    uint32_t n = 0;
    for (uint32_t i = 0; i <= k; i++) { out[n++] = OP_LOCAL; write_u32(out + n, i); n += 4; }
    if (k == 1) out[n++] = OP_CALL;
    else { out[n++] = OP_CALLN; write_u32(out + n, k + 1); n += 4; }
    for (uint32_t i = 0; i < r; i++) { out[n++] = OP_LOCAL; write_u32(out + n, k + 1 + i); n += 4; }
    if (r == 1) out[n++] = OP_TAILCALL;
    else { out[n++] = OP_TAILCALLN; write_u32(out + n, r + 1); n += 4; }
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
        /* sscanf only on the names apply_function finds: it costs a few hundred
           instructions a name, and every program loaded pays for this */
        if (apply_function(p, f) && sscanf(p->funcs[f].name, "<apply %u %u>", &k, &r) == 2) {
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
        if (!apply_function(p, f)) continue;
        if (strcmp(p->funcs[f].name, "<apply return>") == 0) vm->apply_return = f;
        else if (sscanf(p->funcs[f].name, "<apply %u %u>", &k, &r) == 2 && k >= 1 && r >= 1)
            vm->apply_stubs[(size_t)(k - 1) * rmax + (r - 1)] = f;
    }
    vm->apply_nfuncs = p->nfuncs;
}

/* The general path's functions added to a program that has an ARITY,
   CALLN or TAILCALLN (the check of the code found the most parameters and
   arguments: Program.apply_amax, apply_nmax): <apply return>, then
   <apply K R> for each K up to the most parameters a closure of it has and
   each R up to one less than the most arguments a call of it gives, K the
   outer, those it has not already -- an image's program has them, and a
   unit loaded later (loader.c) may need more, as the REPL's code does. 1,
   or 0 and why. */
int vm_isa_after_load(VM *vm, char *err, size_t errlen) {
    Program *p = &vm->prog;
    uint32_t amax0 = p->apply_amax, nmax0 = p->apply_nmax;
    if (!amax0 && !nmax0) return 1;
    uint32_t amax = amax0 > 1 ? amax0 : 1, nmax = nmax0 > 1 ? nmax0 : 1;
    /* those it has: the table as it is before any is added */
    vm->apply_nfuncs = UINT32_MAX;
    apply_table(vm);
    uint32_t *had = vm->apply_stubs, hk = vm->apply_kmax, hr = vm->apply_rmax;
    vm->apply_stubs = NULL;
    int ok = 1;
    uint8_t code[16];
    uint32_t nlocals, len;
    if (vm->apply_return == UINT32_MAX) {
        len = return_function_code(code, &nlocals);
        ok = program_add_function(vm, "<apply return>", code, len, nlocals, 1, err, errlen) != UINT32_MAX;
    }
    for (uint32_t k = 1; ok && k <= amax; k++)
        for (uint32_t r = 1; ok && r + 1 <= nmax; r++) {
            if (had && k <= hk && r <= hr && had[(size_t)(k - 1) * hr + (r - 1)] != UINT32_MAX) continue;
            uint8_t *buf = malloc(32 + 5 * (size_t)(k + r + 1));
            if (!buf) { ok = fail(err, errlen, "out of memory"); break; }
            char name[48];
            snprintf(name, sizeof name, "<apply %u %u>", k, r);
            len = apply_code(buf, k, r);
            ok = program_add_function(vm, name, buf, len, k + r + 1, k + r + 1, err, errlen) != UINT32_MAX;
            free(buf);
        }
    free(had);
    vm->apply_nfuncs = UINT32_MAX;
    apply_table(vm);
    return ok;
}

/* the frame of function f with the count values at stack[from] as its
   first locals, its closure c: pushed at t, returning to ret_pc, or for a
   tail call in the running frame's place */
static void apply_enter(VM *vm, uint32_t f, Obj *c, size_t t, size_t from, uint32_t count, int tail, uint32_t ret_pc) {
    const Function *fn = &vm->prog.funcs[f];
    size_t at;
    if (tail) {
        Frame *fr = &vm->frames[vm->fp];
        at = fr->base;
        fr->func = f;
        fr->closure = c;
    } else {
        at = t;
        vm_push_frame(vm, f, c, ret_pc, at);
    }
    size_t need = at + fn->nlocals + fn->maxstack;
    if (need < from + count) need = from + count;
    if (need > vm->stack_cap) vm_grow_stack(vm, need);
    memmove(vm->stack + at, vm->stack + from, (size_t)count * sizeof(Value));
    for (uint32_t i = count; i < fn->nlocals; i++) vm->stack[at + i] = mk_unit();
    vm->sp = at + fn->nlocals;
    vm->pc = fn->code_offset;
}

int stack_apply(VM *vm, uint32_t n, int tail, uint32_t ret_pc) {
    Program *p = &vm->prog;
    size_t t = vm->sp - (n + 1);   /* the closure; the arguments after it */
    for (;;) {
        Obj *c = vm_expect_obj(vm, vm->stack[t], K_CLOSURE, "closure in call");
        int64_t fidx = val_imm(obj_field(c, 0));
        if (fidx == -1) {
            /* a partial application: what it holds before the arguments,
               and the closure it applies */
            uint32_t s = obj_len(c) - 2;
            if (vm->sp + s > vm->stack_cap) { vm_grow_stack(vm, vm->sp + s); c = val_ptr(vm->stack[t]); }
            memmove(vm->stack + t + 1 + s, vm->stack + t + 1, (size_t)n * sizeof(Value));
            for (uint32_t i = 0; i < s; i++) vm->stack[t + 1 + i] = obj_field(c, 2 + i);
            vm->stack[t] = obj_field(c, 1);
            n += s;
            vm->sp += s;
            continue;
        }
        if (fidx <= CLOSURE_NARY(0)) fidx = CLOSURE_NARY(fidx);   /* a closure of more than one parameter (ARITY) */
        if (fidx < 0 || (uint64_t)fidx >= p->nfuncs) vm_fatal(vm, "bad function index");
        uint32_t arity = obj_contag(c) ? obj_contag(c) : 1;
        if (n == arity) {
            apply_enter(vm, (uint32_t)fidx, c, t, t + 1, n, tail, ret_pc);
            return STACK_APPLY_ENTERED;
        }
        if (n < arity) {
            /* a partial application, made with the closure and the
               arguments where the collector sees them */
            Obj *pap = vm_alloc_fields(vm, K_CLOSURE, (uint16_t)(arity - n), n + 2);
            Value *fs = obj_fields(pap);
            fs[0] = mk_int(-1);
            for (uint32_t i = 0; i <= n; i++) fs[1 + i] = vm->stack[t + i];
            vm->stack[t] = mk_ptr(pap);
            vm->sp = t + 1;
            if (!tail) { vm->pc = ret_pc; return STACK_APPLY_VALUE; }
            apply_table(vm);
            if (vm->apply_return == UINT32_MAX) vm_fatal(vm, "a partial application in tail position, in a program without <apply return>");
            apply_enter(vm, vm->apply_return, NULL, t, t, 1, 1, ret_pc);
            return STACK_APPLY_ENTERED;
        }
        /* over-applied: <apply K R> given the closure and every argument */
        uint32_t k = arity, r = n - arity;
        apply_table(vm);
        uint32_t stub = k <= vm->apply_kmax && r <= vm->apply_rmax && vm->apply_stubs
                            ? vm->apply_stubs[(size_t)(k - 1) * vm->apply_rmax + (r - 1)] : UINT32_MAX;
        if (stub == UINT32_MAX) vm_fatal(vm, "a closure of %u parameters given %u arguments, and no <apply %u %u>", k, n, k, r);
        apply_enter(vm, stub, NULL, t, t, n + 1, tail, ret_pc);
        return STACK_APPLY_ENTERED;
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
        uint32_t len = (uint32_t)instr_length(p->code[pc]);
        if (!len) return -1;
        if (p->code[pc] == OP_PUSHHANDLER) CAF_PUSH((uint32_t)read_i32(p->code + pc + 1));
        pc += len;
    }
    while (nw) {
        uint32_t pc = work[--nw];
        uint8_t op = p->code[pc];
        if (op >= OP__COUNT) return -1;
        if (op == OP_SELF) callee(ctx, fi);   /* the closure as a value, which may be called from its start */
        uint32_t len = (uint32_t)instr_length(p->code[pc]);
        for (uint32_t k = 0; k < op_nargs[op]; k++) {
            int kind = op_kinds[op][k];
            if (kind != OPND_LABEL && kind != OPND_HANDLER_LABEL && kind != OPND_GLOBAL && kind != OPND_FUNCTION) continue;
            uint32_t v = (uint32_t)read_i32(p->code + pc + 1 + 4 * k);
            if (kind == OPND_FUNCTION) callee(ctx, v);
            else if (kind != OPND_GLOBAL) CAF_PUSH(v);
            else if (op != OP_SETGLOBAL) global(ctx, v);   /* a store reads nothing */
        }
        switch (op_flow[op]) {
        case FLOW_SWITCH: {
            /* the JUMPs of its table, and past them */
            uint32_t m = (uint32_t)read_i32(p->code + pc + 1);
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

/* the frames, as the runtime walks them (vm.h; native-frames.md, M3) */
#include "frames_array.inc"

/* A frame that waits for a call has on the stack what its code has where the
   call returns, but for the result, and the one on top all that it has where
   it goes on: the argument of the primitive that wrote the image is still
   there, in its result's place. Its handlers are as many as its code has
   installed there, in their order, each going where the stack was as high as
   it says, but for the exception. */
int isa_frames_sound(VM *vm, const FrameRef *frames, size_t n) {
    const Program *p = &vm->prog;
    At **at = calloc(p->nfuncs, sizeof *at);   /* stack_walk's of the functions that frames are of */
    uint32_t *work = NULL;
    size_t room = 0, h = 0;
    int ok = at ? 1 : -1;
    for (size_t i = 0; i < n && ok > 0; i++) {
        const FrameRef *f = &frames[i];
        const Function *fn = &p->funcs[f->func];
        const uint32_t from = fn->code_offset, len = fn->code_end - from;
        int top = i + 1 == n;
        uint32_t pc = top ? vm->pc : frames[i + 1].ret_pc;
        size_t above = (top ? vm->sp : frames[i + 1].base + 1) - (f->base + fn->nlocals);
        if (pc < from || pc >= fn->code_end) { ok = 0; break; }
        if (!at[f->func]) {
            if (len > room) {
                free(work);
                work = malloc((size_t)len * sizeof *work);
                room = work ? len : 0;
            }
            at[f->func] = malloc((size_t)len * sizeof **at);
            char why[8];
            int32_t deepest;
            if (!work || !at[f->func]) { ok = -1; break; }
            if (!stack_walk(p, f->func, at[f->func], work, &deepest, why, sizeof why)) { ok = 0; break; }
        }
        const At *is = at[f->func];
        if (is[pc - from].height < 1 || (size_t)is[pc - from].height != above) ok = 0;
        int32_t k = 0;
        for (; h < vm->hp && vm->handlers[h].fp == f->id && ok; h++, k++) {
            uint32_t to = vm->handlers[h].pc;
            ok = to >= from && to < fn->code_end && is[to - from].height >= 1 && is[to - from].handlers == k
                 && vm->handlers[h].sp == f->base + fn->nlocals + (size_t)is[to - from].height - 1;
        }
        if (is[pc - from].handlers != k) ok = 0;
    }
    if (ok > 0 && h != vm->hp) ok = 0;
    for (size_t i = 0; at && i < n; i++) { free(at[frames[i].func]); at[frames[i].func] = NULL; }
    free(at);
    free(work);
    return ok;
}

/* nothing is counted by this instruction set, and it has no JIT */
void vm_isa_report(VM *vm) { (void)vm; }
void vm_isa_release(struct JitProgram *jit) { (void)jit; }
void vm_isa_worker_release(VM *vm) { (void)vm; }
void vm_isa_forked(VM *vm) { (void)vm; }

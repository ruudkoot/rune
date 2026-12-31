/* The trusted binary bridge. Resource identities and scalar bits use
   little-endian 64-bit words; native addresses never enter these strings.
   Operation families are independent of the number of bound functions. */
static uint64_t foreign_u64(const unsigned char *bytes) {
    uint64_t word = 0;
    for (unsigned i = 0; i < 8; i++) word |= (uint64_t)bytes[i] << (8 * i);
    return word;
}
static void foreign_bytes(unsigned char *bytes, uint64_t word) {
    for (unsigned i = 0; i < 8; i++) bytes[i] = (unsigned char)(word >> (8 * i));
}
typedef struct { VM *vm; size_t closure; } ForeignClosureRoot;
/* Of several workers one is here at a time, and is the one that a callback
   comes back to. It takes the lock before it looks at its arguments, which may
   have moved by the time that it has it */
static inline void foreign_take(VM *vm) { if (worlds(vm)) world_foreign_take(vm); }
static inline int foreign_give(VM *vm, int r) { if (worlds(vm)) world_foreign_give(vm); return r; }
static void foreign_closure_free(void *opaque) {
    ForeignClosureRoot *root = opaque;
    vm_handle_free(root->vm, root->closure);
    free(root);
}
static ForeignValue foreign_wire_value(const unsigned char *data) {
    ForeignValue v; memset(&v, 0, sizeof v);
    v.type = (ForeignType)data[0];
    uint64_t word = foreign_u64(data + 1);
    if (v.type == FOREIGN_F32 || v.type == FOREIGN_F64) memcpy(&v.value.real, &word, sizeof word);
    else v.value.word = word;
    return v;
}
static int foreign_closure_enter(void *opaque, const ForeignValue *arguments, size_t count, ForeignValue *result) {
    ForeignClosureRoot *root = opaque;
    VM *vm = worlds(root->vm) ? root->vm->shared->foreign_by : root->vm;
    unsigned char *input = malloc(count ? count * 9 : 1), output[10]; size_t written = 0;
    if (!input) return -1;
    for (size_t i = 0; i < count; i++) {
        input[i * 9] = (unsigned char)arguments[i].type;
        uint64_t word;
        if (arguments[i].type == FOREIGN_F32 || arguments[i].type == FOREIGN_F64) memcpy(&word, &arguments[i].value.real, sizeof word);
        else word = arguments[i].value.word;
        foreign_bytes(input + i * 9 + 1, word);
    }
    int status = vm_callback_apply(vm, root->closure, (const char *)input, count * 9, (char *)output, sizeof output, &written);
    free(input);
    if (status != 0 || written != 10 || output[9] > 1) return -1;
    *result = foreign_wire_value(output);
    return output[9];
}
static int foreign_context(VM *vm, ForeignError *error);
static int p_foreign_callback(VM *vm) {
    foreign_take(vm);
    Obj *meta = check_obj(vm, ARG(2), K_STRING, "foreign_callback");
    Obj *failures = check_obj(vm, ARG(1), K_STRING, "foreign_callback");
    (void)check_obj(vm, ARG(0), K_CLOSURE, "foreign_callback");
    size_t nmeta = obj_length(meta), nfailures = obj_length(failures);
    const unsigned char *metadata = (const unsigned char *)obj_bytes(meta);
    const unsigned char *data = (const unsigned char *)obj_bytes(failures);
    ForeignId id = 0; ForeignError error; memset(&error, 0, sizeof error);
    if (!foreign_context(vm, &error)) { }
    else if (nmeta < 2 || nmeta - 2 > 1024 || nfailures < 9 || (nfailures - 9) % 25 || (nfailures - 9) / 25 > 1024) {
        error.error_number = EINVAL; strcpy(error.message, "invalid callback bridge specification");
    } else {
        /* (in memory of their own: this may run in a callback in a callback, and a thread's stack be 1 MiB) */
        size_t ncases = (nfailures - 9) / 25;
        ForeignType *arguments = malloc((nmeta - 2 + 1) * sizeof *arguments);
        ForeignCallbackFailure *cases = malloc((ncases + 1) * sizeof *cases);
        ForeignClosureRoot *root = malloc(sizeof *root);
        for (size_t i = 2; arguments && i < nmeta; i++) arguments[i - 2] = (ForeignType)metadata[i];
        for (size_t i = 0; cases && i < ncases; i++) {
            const unsigned char *rule = data + 9 + i * 25;
            uint64_t index = foreign_u64(rule);
            cases[i].index = index > SIZE_MAX ? SIZE_MAX : (size_t)index;
            cases[i].key = foreign_u64(rule + 8);
            cases[i].value = foreign_wire_value(rule + 16);
        }
        if (!root || !arguments || !cases) {
            free(root);
            error.error_number = ENOMEM; strcpy(error.message, "callback root allocation failed");
        }
        else {
            root->vm = vm; root->closure = vm_handle_new(vm, ARG(0));
            id = foreign_callback(vm->shared->foreign, metadata[0], (ForeignType)metadata[1], arguments, nmeta - 2,
                                  foreign_wire_value(data), cases, ncases, foreign_closure_enter, foreign_closure_free, root);
            if (!id) { error = *foreign_error(vm->shared->foreign); foreign_closure_free(root); }
        }
        free(arguments);
        free(cases);
    }
    vm_push(vm, mk_bool(id != 0));
    vm_push(vm, mk_word64(id));
    vm_push(vm, mk_ptr(vm_string_from(vm, error.message, (uint32_t)strlen(error.message))));
    vm_push(vm, mk_int(error.error_number));
    vm_push(vm, mk_word(error.native_error));
    Obj *result = vm_alloc_fields(vm, K_TUPLE, 0, 5);
    for (int i = 4; i >= 0; i--) obj_fill_field(result, (uint32_t)i, vm_pop(vm));
    return foreign_give(vm, ret(vm, 3, mk_ptr(result)));
}
/* The VM's registry, made at its first use. */
static int foreign_context(VM *vm, ForeignError *error) {
    if (!vm->shared->foreign) {
        ForeignSystem system = {sys_library_open, sys_library_symbol, sys_library_close,
                                sys_library_error, sys_foreign_capture, sys_library_program};
        vm->shared->foreign = foreign_create(&system);
        if (!vm->shared->foreign) { error->error_number = ENOMEM; strcpy(error->message, "foreign context allocation failed"); return 0; }
    }
    return 1;
}
/* A call's arguments, nine bytes each: a type code, then eight bytes. */
static ForeignValue *foreign_wire_arguments(const unsigned char *data, size_t ninput, size_t *count, ForeignError *error) {
    if (ninput % 9 || ninput / 9 > 1024) { error->error_number = EINVAL; return NULL; }
    *count = ninput / 9;
    ForeignValue *arguments = calloc(*count ? *count : 1, sizeof *arguments);
    if (!arguments) { error->error_number = ENOMEM; return NULL; }
    for (size_t i = 0; i < *count; i++) {
        arguments[i].type = (ForeignType)data[i * 9];
        uint64_t word = foreign_u64(data + i * 9 + 1);
        if (arguments[i].type == FOREIGN_F32 || arguments[i].type == FOREIGN_F64)
            memcpy(&arguments[i].value.real, &word, sizeof word);
        else arguments[i].value.word = word;
    }
    return arguments;
}
/* A call's result: a pointer's word in the reply's word, a scalar's bits in
   eight bytes. */
static void foreign_result(const ForeignValue *result, uint64_t *result_id, unsigned char *scalar, size_t *noutput) {
    if (result->type == FOREIGN_POINTER) *result_id = result->value.pointer;
    else if (result->type != FOREIGN_VOID) {
        uint64_t word;
        if (result->type == FOREIGN_F32 || result->type == FOREIGN_F64) memcpy(&word, &result->value.real, sizeof word);
        else word = result->value.word;
        foreign_bytes(scalar, word); *noutput = 8;
    }
}
/* The reply: success, the result's word, the bytes, the error's text, errno
   and the native error. C never retains a heap address: once native work is
   over, every partial result is rooted on the VM stack through each
   following allocation. The bytes of a buffer of their own (own_output) may
   be as many as a string holds: where the heap has no room for them the
   reply says so, ENOMEM. */
static int foreign_reply(VM *vm, int arity, int ok, uint64_t result_id, unsigned char *output, size_t noutput,
                         int own_output, ForeignError *error) {
    if (!ok && !error->message[0]) {
        sys_error_msg(error->error_number, error->message, sizeof error->message);
    }
    if (!ok) noutput = 0;
    Obj *bytes = own_output ? vm_try_alloc(vm, K_STRING, 0, noutput) : vm_string_from(vm, (const char *)output, (uint32_t)noutput);
    if (own_output) {
        if (bytes) memcpy(obj_bytes(bytes), output, noutput);
        free(output);
    }
    if (!bytes) {
        ok = 0;
        result_id = 0;
        error->error_number = ENOMEM;
        strcpy(error->message, "no room for the bytes read");
        bytes = vm_string_from(vm, "", 0);
    }
    vm_push(vm, mk_ptr(bytes));
    vm_push(vm, mk_ptr(vm_string_from(vm, error->message, (uint32_t)strlen(error->message))));
    vm_push(vm, mk_int(error->error_number));
    vm_push(vm, mk_word(error->native_error));
    vm_push(vm, mk_word64(result_id));
    Obj *result = vm_alloc_fields(vm, K_TUPLE, 0, 6);
    obj_fill_field(result, 0, mk_bool(ok));
    obj_fill_field(result, 1, vm_pop(vm));
    for (uint32_t i = 5; i >= 2; i--) obj_fill_field(result, i, vm_pop(vm));
    return ret(vm, arity, mk_ptr(result));
}
static void foreign_shares(VM *vm) {
    if (!worlds(vm)) { files_share(vm); return; }
    world_take(vm);
    files_share(vm);
    world_give(vm);
}
static int foreign_operation(VM *vm) {
    check_tag(vm, ARG(4), T_INT, "foreign");
    check_tag(vm, ARG(3), T_WORD64, "foreign");
    check_tag(vm, ARG(2), T_WORD64, "foreign");
    Obj *meta = check_obj(vm, ARG(1), K_STRING, "foreign");
    Obj *input = check_obj(vm, ARG(0), K_STRING, "foreign");
    int64_t operation = val_imm(ARG(4));
    uint64_t id = val_word64(ARG(3)), auxiliary = val_word64(ARG(2)), result_id = 0;
    size_t nmeta = obj_length(meta), ninput = obj_length(input), noutput = 0;
    const unsigned char *metadata = (const unsigned char *)obj_bytes(meta);
    const unsigned char *data = (const unsigned char *)obj_bytes(input);
    unsigned char scalar[FOREIGN_FACTS_BYTES] = {0}, *output = scalar;
    int ok = 1, own_output = 0;
    ForeignError error;
    memset(&error, 0, sizeof error);
    if (operation == 0) result_id = (uint64_t)foreign_available();
    else if (operation == 11) result_id = foreign_target();
    else if (operation == 17) { foreign_facts(scalar); noutput = FOREIGN_FACTS_BYTES; }
    else {
        ok = foreign_context(vm, &error);
        if (ok) switch (operation) {
        /* 1 and 20 are the only doors to C of the program's own: a symbol
           is a library's, and what is called is a symbol, a callback of
           the program's or an address that C gave */
        case 1:
            foreign_shares(vm);   /* (which may wait, and the name's bytes be elsewhere by then) */
            if (!(output = malloc(nmeta + 1))) { ok = 0; error.error_number = ENOMEM; output = scalar; break; }
            own_output = 1;
            memcpy(output, obj_bytes(val_ptr(ARG(1))), nmeta);
            IN_C(vm, result_id = foreign_library(vm->shared->foreign, (const char *)output, nmeta)); ok = result_id != 0; break;   /* (its initialisers are the program's own code) */
        case 2: result_id = foreign_symbol(vm->shared->foreign, id, (const char *)metadata, nmeta); ok = result_id != 0; break;
        case 3:
            if (auxiliary > SIZE_MAX) { ok = 0; error.error_number = ERANGE; break; }
            result_id = foreign_memory(vm->shared->foreign, (size_t)auxiliary); ok = result_id != 0; break;
        case 4:
            if (nmeta != 8 || auxiliary > SIZE_MAX || foreign_u64(metadata) > MAX_STRING) {
                ok = 0; error.error_number = ERANGE; break;
            }
            noutput = (size_t)foreign_u64(metadata);
            output = malloc(noutput ? noutput : 1); own_output = 1;
            if (!output) { ok = 0; error.error_number = ENOMEM; break; }
            ok = foreign_read(vm->shared->foreign, id, (size_t)auxiliary, output, noutput) == 0; break;
        case 5:
            if (auxiliary > SIZE_MAX) { ok = 0; error.error_number = ERANGE; break; }
            ok = foreign_write(vm->shared->foreign, id, (size_t)auxiliary, data, ninput) == 0; break;
        case 6:
            if (nmeta != 8 || auxiliary > SIZE_MAX || foreign_u64(metadata) > SIZE_MAX) {
                ok = 0; error.error_number = ERANGE; break;
            }
            result_id = foreign_view(vm->shared->foreign, id, (size_t)auxiliary, (size_t)foreign_u64(metadata)); ok = result_id != 0; break;
        case 7: ok = foreign_release(vm->shared->foreign, id) == 0; break;
        case 8: case 18: {
            if (nmeta < 2 || nmeta - 2 > 1024) { ok = 0; error.error_number = EINVAL; break; }
            if (operation == 18 && auxiliary > SIZE_MAX) { ok = 0; error.error_number = ERANGE; break; }
            ForeignType *arguments = malloc((nmeta - 2 + 1) * sizeof *arguments);   /* (not on C's stack, under the calls below of callbacks) */
            if (!arguments) { ok = 0; error.error_number = ENOMEM; break; }
            for (size_t i = 2; i < nmeta; i++) arguments[i - 2] = (ForeignType)metadata[i];
            result_id = operation == 18 ?
                foreign_prepare_variadic(vm->shared->foreign, id, metadata[0], (ForeignType)metadata[1], arguments, nmeta - 2, (size_t)auxiliary) :
                foreign_prepare(vm->shared->foreign, id, metadata[0], (ForeignType)metadata[1], arguments, nmeta - 2);
            free(arguments);
            ok = result_id != 0; break;
        }
        case 9: case 12: case 16: {
            if (ninput % 9 || ninput / 9 > 1024) { ok = 0; error.error_number = EINVAL; break; }
            if (operation != 9 && nmeta != 1) { ok = 0; error.error_number = EINVAL; break; }
            size_t count = 0;
            ForeignValue *arguments = foreign_wire_arguments(data, ninput, &count, &error), result;
            if (!arguments) { ok = 0; break; }
            int disposed = 0;
            ForeignFailure failure = operation == 9 ? (ForeignFailure)0 : (ForeignFailure)metadata[0];
            /* (its arguments are C's, and a callback comes back to the program first: vm_callback_apply) */
            IN_C(vm, ok = operation == 16 ?
                foreign_consume_handle(vm->shared->foreign, auxiliary, id, arguments, count, failure, &result, &error, &disposed) == 0 :
                operation == 12 ?
                foreign_dispose(vm->shared->foreign, auxiliary, id, arguments, count, failure, &result, &error, &disposed) == 0 :
                foreign_call(vm->shared->foreign, id, arguments, count, &result, &error) == 0);
            free(arguments);
            if (ok) {
                if (operation != 9) result_id = (uint64_t)disposed;
                foreign_result(&result, &result_id, scalar, &noutput);
            }
            break;
        }
        case 10: result_id = foreign_live(vm->shared->foreign); break;
        case 19: {
            if (auxiliary > 1 || nmeta || ninput) { ok = 0; error.error_number = EINVAL; break; }
            uint64_t rejected; ForeignCallbackFault first;
            ok = foreign_callback_status(vm->shared->foreign, id, (int)auxiliary, &rejected, &first) == 0;
            if (ok) { result_id = (uint64_t)first; foreign_bytes(scalar, rejected); noutput = 8; }
            break;
        }
        case 13: {
            int same = foreign_same(vm->shared->foreign, id, auxiliary);
            ok = same >= 0; if (ok) result_id = (uint64_t)same; break;
        }
        case 15: result_id = foreign_alias_handle(vm->shared->foreign, id); ok = result_id != 0; break;
        case 20:
            if (id || auxiliary || nmeta || ninput) { ok = 0; error.error_number = EINVAL; break; }
            foreign_shares(vm);
            result_id = foreign_program(vm->shared->foreign); ok = result_id != 0; break;
        case 21: {
            if (nmeta != 9 || auxiliary > SIZE_MAX) { ok = 0; error.error_number = ERANGE; break; }
            uint64_t limit = foreign_u64(metadata);
            if (limit > MAX_STRING) limit = MAX_STRING;
            int none = foreign_terminated(vm->shared->foreign, id, (size_t)auxiliary, (size_t)limit, metadata[8], &noutput);
            ok = none >= 0;
            if (none) break;
            result_id = 1;
            output = malloc(noutput); own_output = 1;
            if (!output) { ok = 0; error.error_number = ENOMEM; break; }
            ok = foreign_read(vm->shared->foreign, id, (size_t)auxiliary, output, noutput) == 0; break;
        }
        case 14: result_id = (uint64_t)foreign_alive(vm->shared->foreign, id); break;
        default: ok = 0; error.error_number = EINVAL; strcpy(error.message, "unknown foreign operation"); break;
        }
        if (!ok && !error.error_number) error = *foreign_error(vm->shared->foreign);
    }
    return foreign_reply(vm, 5, ok, result_id, output, noutput, own_output, &error);
}
static int p_foreign(VM *vm) {
    foreign_take(vm);
    return foreign_give(vm, foreign_operation(vm));
}
/* A call declared to be one that may wait (RuneForeign.blocking): a helper
   thread makes it while its fiber waits and the others run. Where no fiber
   may wait it is made here, and enters no callback either. A fiber that is
   bound to a thread asked for that one: it makes the call itself, without
   foreign code's lock, so that the fibers of other workers run and call
   meanwhile. */
static int64_t foreign_made(void *call, int64_t room) {
    (void)room;
    foreign_call_make(call);
    return 0;
}
/* the fiber was interrupted before a helper came to it (comes_back), or there
   was no thread for one */
static void foreign_unmade(int64_t result, void *call, int64_t room) {
    (void)result; (void)room;
    foreign_call_end(call, NULL, NULL);
}
static int p_foreign_blocking(VM *vm) {
    IoOp *op = fiber_answer(vm);
    ForeignCall *call = op ? (void *)op->data : NULL;
    ForeignValue result;
    ForeignError error;
    unsigned char scalar[8] = {0};
    size_t noutput = 0;
    uint64_t result_id = 0;
    memset(&error, 0, sizeof error);
    if (!op) {
        foreign_take(vm);
        check_tag(vm, ARG(1), T_WORD64, "foreign_blocking");
        Obj *input = check_obj(vm, ARG(0), K_STRING, "foreign_blocking");
        size_t count = 0;
        ForeignValue *arguments = foreign_context(vm, &error)
            ? foreign_wire_arguments((const unsigned char *)obj_bytes(input), obj_length(input), &count, &error) : NULL;
        call = arguments ? foreign_call_begin(vm->shared->foreign, val_word64(ARG(1)), arguments, count) : NULL;
        if (!call) {
            free(arguments);
            if (!error.error_number) error = *foreign_error(vm->shared->foreign);
            return foreign_give(vm, foreign_reply(vm, 2, 0, 0, scalar, 0, 0, &error));
        }
        if (vm->fiber->bound && worlds(vm) && !vm->callback_depth) {
            foreign_disowned(vm->shared->foreign);
            (void)foreign_give(vm, 0);
            IN_C_LONG(vm, foreign_call_make(call));
            foreign_take(vm);
        } else if (!vm->fiber->bound && fiber_may_wait(vm)) {
            (void)foreign_give(vm, 0);
            if (worlds(vm)) world_take(vm);
            op = fiber_op(vm, IO_CALL, 0);
            op->data = (char *)call;   /* the call's own record: it stays until the operation is over */
            op->call = foreign_made;
            op->drop = foreign_unmade;
            op->how = IO_LONG;         /* (for what another of them is to do, it may be) */
            int r = fiber_waits(vm, PRIM_foreign_blocking, op);
            if (worlds(vm)) world_give(vm);
            if (r) return r;
            foreign_take(vm);
        } else IN_C(vm, foreign_call_make(call));
    } else foreign_take(vm);
    int64_t refused = op && op->result < 0 ? -op->result : 0;
    io_op_free(op);
    if (refused) {
        foreign_unmade(0, call, 0);
        error.error_number = (int)refused;
        strcpy(error.message, "no thread for a call that may wait");
        return foreign_give(vm, foreign_reply(vm, 2, 0, 0, scalar, 0, 0, &error));
    }
    foreign_call_end(call, &result, &error);
    foreign_result(&result, &result_id, scalar, &noutput);
    return foreign_give(vm, foreign_reply(vm, 2, 1, result_id, scalar, noutput, 0, &error));
}

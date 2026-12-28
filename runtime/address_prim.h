/* The address family (the haskell2010 roadmap's D29; docs/ffi/addresses.md):
   raw native addresses, as Word64.word, for rhc's Core alone. The
   elaborator refuses these primitives to every SML program, --allow-prim or
   not, so only Mid text names them: what rhc writes, and tests/ffi's.
   Every access copies with memcpy, in the target's byte order, so that
   neither alignment nor C's aliasing rule binds. An address is checked
   only for what can be told without knowing what is there: one that does
   not fit the target's pointers, one in the null page, and a range that
   wraps are fatal errors, as a bytecode error is; anything else at an
   address is the program's, as in C. The first primitive of the family to
   run marks the VM, and save, restore and fork refuse from then on
   (runtime/image.c), since the heap may hold addresses no image carries. */
#define ADDRESS_NULL_PAGE 4096u
/* The guard (the owner's fourth question, as proposed): in the sanitiser
   builds, and under --gc-verify in any, an access that overlaps the VM's
   own memory, a chunk of the heap, the value stack or the frames
   (heap_overlap, runtime/gc/check.c), is a fatal error naming it, a stop at
   the cause rather than a crash in the collector later. Off by default: its
   cost is a walk of the heap's chunks at every access. */
#if defined(__SANITIZE_ADDRESS__)
#define ADDRESS_GUARD 1
#elif defined(__has_feature)
#if __has_feature(address_sanitizer)
#define ADDRESS_GUARD 1
#endif
#endif
#ifndef ADDRESS_GUARD
#define ADDRESS_GUARD 0
#endif
/* the type codes each primitive takes, as bits of ForeignType's numbers */
#define ADDRESS_INTS 0x07eu  /* 1 to 6: int8_t, uint8_t, int16_t, uint16_t, int32_t, uint32_t */
#define ADDRESS_WORDS 0x980u /* 7, 8 and 11: int64_t, uint64_t and a pointer */
#define ADDRESS_REALS 0x600u /* 9 and 10: float and double */
static const unsigned char address_widths[12] = {0, 1, 1, 2, 2, 4, 4, 8, 8, 4, 8, sizeof(void *)};

/* the native address of a word, for length bytes from it */
static unsigned char *address_at(VM *vm, uint64_t address, uint64_t length, const char *name) {
    vm->addresses_used = 1;
#if UINTPTR_MAX < UINT64_MAX
    if (address > UINTPTR_MAX)
        vm_fatal(vm, "%s: the address 0x%llx does not fit this target's pointers", name, (unsigned long long)address);
#endif
    if (length == 0) return (unsigned char *)(uintptr_t)address;
    if (address < ADDRESS_NULL_PAGE)
        vm_fatal(vm, "%s: the address 0x%llx is in the null page", name, (unsigned long long)address);
    if (length - 1 > (uint64_t)(UINTPTR_MAX - (uintptr_t)address))
        vm_fatal(vm, "%s: %llu bytes at 0x%llx wrap the address space", name, (unsigned long long)length, (unsigned long long)address);
    if (ADDRESS_GUARD || vm->shared->gc_verify) {
        const char *what = heap_overlap(vm, (uintptr_t)address, length);
        if (what)
            vm_fatal(vm, "%s: %llu bytes at 0x%llx overlap %s", name, (unsigned long long)length, (unsigned long long)address, what);
    }
    return (unsigned char *)(uintptr_t)address;
}
/* a type code among those the primitive takes, and its width */
static int64_t address_code(VM *vm, Value code, unsigned taken, const char *name) {
    check_tag(vm, code, T_INT, name);
    int64_t c = val_imm(code);
    if (c < 1 || c > 11 || !((taken >> c) & 1u)) vm_fatal(vm, "%s: %lld is not a type code it takes", name, (long long)c);
    return c;
}
static unsigned char *address_operand(VM *vm, Value address, int64_t code, const char *name) {
    check_tag(vm, address, T_WORD64, name);
    return address_at(vm, val_word64(address), address_widths[code], name);
}

static int p_address_peek_int(VM *vm) {
    int64_t code = address_code(vm, ARG(1), ADDRESS_INTS, "address_peek_int"), v = 0;
    const unsigned char *at = address_operand(vm, ARG(0), code, "address_peek_int");
    switch (code) {
#define PEEK(k, native) case k: { native x; memcpy(&x, at, sizeof x); v = x; break; }
    PEEK(FOREIGN_I8, int8_t) PEEK(FOREIGN_U8, uint8_t) PEEK(FOREIGN_I16, int16_t)
    PEEK(FOREIGN_U16, uint16_t) PEEK(FOREIGN_I32, int32_t) PEEK(FOREIGN_U32, uint32_t)
#undef PEEK
    default: break;
    }
    return ret(vm, 2, mk_int(v));
}
static int p_address_peek_word64(VM *vm) {
    int64_t code = address_code(vm, ARG(1), ADDRESS_WORDS, "address_peek_word64");
    const unsigned char *at = address_operand(vm, ARG(0), code, "address_peek_word64");
    uint64_t w;
    if (code == FOREIGN_POINTER) { void *p; memcpy(&p, at, sizeof p); w = (uint64_t)(uintptr_t)p; }
    else memcpy(&w, at, sizeof w);
    return ret(vm, 2, mk_word64(w));
}
static int p_address_peek_real(VM *vm) {
    int64_t code = address_code(vm, ARG(1), ADDRESS_REALS, "address_peek_real");
    const unsigned char *at = address_operand(vm, ARG(0), code, "address_peek_real");
    double d;
    if (code == FOREIGN_F32) { float x; memcpy(&x, at, sizeof x); d = x; }
    else memcpy(&d, at, sizeof d);
    return ret(vm, 2, mk_real(d));
}
static int p_address_poke_int(VM *vm) {
    int64_t code = address_code(vm, ARG(2), ADDRESS_INTS, "address_poke_int");
    unsigned char *at = address_operand(vm, ARG(1), code, "address_poke_int");
    check_tag(vm, ARG(0), T_INT, "address_poke_int");
    int64_t v = val_imm(ARG(0));
    /* the low bits, as C converts to an unsigned type of the width */
    switch (code) {
#define POKE(k, native) case k: { native x = (native)(uint64_t)v; memcpy(at, &x, sizeof x); break; }
    POKE(FOREIGN_I8, uint8_t) POKE(FOREIGN_U8, uint8_t) POKE(FOREIGN_I16, uint16_t)
    POKE(FOREIGN_U16, uint16_t) POKE(FOREIGN_I32, uint32_t) POKE(FOREIGN_U32, uint32_t)
#undef POKE
    default: break;
    }
    return ret(vm, 3, mk_unit());
}
static int p_address_poke_word64(VM *vm) {
    int64_t code = address_code(vm, ARG(2), ADDRESS_WORDS, "address_poke_word64");
    unsigned char *at = address_operand(vm, ARG(1), code, "address_poke_word64");
    check_tag(vm, ARG(0), T_WORD64, "address_poke_word64");
    uint64_t w = val_word64(ARG(0));
    if (code == FOREIGN_POINTER) {
#if UINTPTR_MAX < UINT64_MAX
        if (w > UINTPTR_MAX)
            vm_fatal(vm, "address_poke_word64: the address 0x%llx does not fit this target's pointers", (unsigned long long)w);
#endif
        void *p = (void *)(uintptr_t)w;
        memcpy(at, &p, sizeof p);
    } else memcpy(at, &w, sizeof w);
    return ret(vm, 3, mk_unit());
}
static int p_address_poke_real(VM *vm) {
    int64_t code = address_code(vm, ARG(2), ADDRESS_REALS, "address_poke_real");
    unsigned char *at = address_operand(vm, ARG(1), code, "address_poke_real");
    check_tag(vm, ARG(0), T_REAL, "address_poke_real");
    double d = val_real(ARG(0));
    if (code == FOREIGN_F32) { float x = (float)d; memcpy(at, &x, sizeof x); }
    else memcpy(at, &d, sizeof d);
    return ret(vm, 3, mk_unit());
}
static int p_address_peek_bytes(VM *vm) {
    check_tag(vm, ARG(1), T_WORD64, "address_peek_bytes");
    check_tag(vm, ARG(0), T_INT, "address_peek_bytes");
    int64_t n = val_imm(ARG(0));
    if (n < 0) vm_fatal(vm, "address_peek_bytes: a length of %lld", (long long)n);
    uint64_t address = val_word64(ARG(1));
    (void)address_at(vm, address, (uint64_t)n, "address_peek_bytes");
    /* a collection may run: the address is native memory, which it never moves */
    Obj *s = (uint64_t)n > MAX_STRING ? NULL : vm_try_alloc(vm, K_STRING, 0, (uint64_t)n);
    if (!s) return raise_with(vm, 2, EXN_SIZE);
    if (n) memcpy(obj_bytes(s), (const void *)(uintptr_t)address, (size_t)n);
    return ret(vm, 2, mk_ptr(s));
}
static int p_address_poke_bytes(VM *vm) {
    check_tag(vm, ARG(1), T_WORD64, "address_poke_bytes");
    Obj *s = check_obj(vm, ARG(0), K_STRING, "address_poke_bytes");
    uint64_t n = obj_length(s);
    unsigned char *at = address_at(vm, val_word64(ARG(1)), n, "address_poke_bytes");
    if (n) memcpy(at, obj_bytes(s), (size_t)n);
    return ret(vm, 2, mk_unit());
}
/* The address of a live pointer identity: an allocation, a view, a pointer
   C returned, a symbol, a callback's thunk, a handle. One that is stale,
   of another kind or being destroyed is a fatal error: rhc's library holds
   only identities it made. */
static int p_address_of(VM *vm) {
    foreign_take(vm);
    check_tag(vm, ARG(0), T_WORD64, "address_of");
    vm->addresses_used = 1;
    uint64_t address = 0;
    if (!vm->shared->foreign) vm_fatal(vm, "address_of: stale or foreign resource identity");
    if (foreign_address(vm->shared->foreign, val_word64(ARG(0)), &address) != 0)
        vm_fatal(vm, "address_of: %s", foreign_error(vm->shared->foreign)->message);
    return foreign_give(vm, ret(vm, 1, mk_word64(address)));
}
/* A pointer identity of an address, of no extent known, which `prepare`
   takes to call a function pointer (foreign's operation 8); 0, which every
   operation refuses, where the registry has none to give. */
static int p_address_adopt(VM *vm) {
    foreign_take(vm);
    check_tag(vm, ARG(0), T_WORD64, "address_adopt");
    uint64_t address = val_word64(ARG(0));
    (void)address_at(vm, address, 1, "address_adopt");
    ForeignError error;
    memset(&error, 0, sizeof error);
    return foreign_give(vm, ret(vm, 1, mk_word64(foreign_context(vm, &error) ? foreign_adopt(vm->shared->foreign, address) : 0)));
}
/* foreign's operation 9 with addresses: a pointer argument's word is the
   address itself, and a pointer result is its address, in the reply's word
   where operation 9 puts an identity; no lease is taken, and no identity
   made. The rest is operation 9's: the argument types and ranges checked,
   the activation a callback enters by, errno captured at once. */
static int p_address_call(VM *vm) {
    foreign_take(vm);
    check_tag(vm, ARG(1), T_WORD64, "address_call");
    Obj *input = check_obj(vm, ARG(0), K_STRING, "address_call");
    vm->addresses_used = 1;
    uint64_t call = val_word64(ARG(1)), result_id = 0;
    size_t count = 0, noutput = 0;
    unsigned char scalar[8] = {0};
    ForeignError error;
    memset(&error, 0, sizeof error);
    ForeignValue *arguments = NULL, result;
    int ok = foreign_context(vm, &error) &&
             (arguments = foreign_wire_arguments((const unsigned char *)obj_bytes(input), (size_t)obj_length(input), &count, &error)) != NULL;
    if (ok) {
        IN_C(vm, ok = foreign_call_addresses(vm->shared->foreign, call, arguments, count, &result, &error) == 0);
        if (ok) foreign_result(&result, &result_id, scalar, &noutput);
        else if (!error.error_number) error = *foreign_error(vm->shared->foreign);
    }
    free(arguments);
    return foreign_give(vm, foreign_reply(vm, 2, ok, result_id, scalar, noutput, 0, &error));
}

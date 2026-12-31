/* A test of the JIT's macro-assembler (runtime/register/jit/masm.h; make
   test-register-jit) on a small VM: the enter and leave stubs, values moved and
   made, a tuple allocated in line with its counts, the VM made exact, and
   an allocation's slow path taken. */
#include "register/jit/masm.h"
#include "sys/sys.h"
#include <stdio.h>
#include <string.h>

static void *place(X64 *a) {
    void *m = sys_code_alloc(65536);
    memcpy(m, a->buf, a->n);
    sys_code_protect(m, 65536, 1);
    sys_code_flush(m, 65536);
    return m;
}
typedef int (*Enter)(VM *, const void *);
static Enter as_enter(void *p) { Enter f; memcpy(&f, &p, sizeof f); return f; }

int main(void) {
    int fails = 0;
    X64 st; x64_init(&st);
    ms_emit_enter(&st, 0);
    size_t leave_at = st.n;
    ms_emit_leave(&st, 0);
    void *stubs = place(&st);
    const void *leave = (const char *)stubs + leave_at;

    /* a VM with one frame of 4 registers at base 3 of the stack (its
       header below them: native-frames.md, M4) */
    static VM vm;
    static VMShared shared;
    static Fiber fiber;
    static Value stack[64];
    static char heap[4096];
    vm.shared = &shared; vm.fiber = &fiber;
    vm.stack = stack; vm.sp = 7; vm.stack_cap = 64;
    vm.fp = 3; vm.frames_active = 1;
    vm.alloc.from = heap; vm.alloc.size = sizeof heap; vm.alloc.used = 32;
    vm.instructions = 100;
    stack[3] = mk_int(7);
    stack[4] = mk_ptr(NULL);

    Masm m;
    ms_init(&m, 4, 0, 0, leave);
    m.func = 5;
    X64Label bad; x64_label_init(&bad);
    ms_count(&m, 5);
    ms_copy(&m, 1, 0);                      /* R1 := R0 (int 7) */
    ms_set(&m, 2, T_CON0, 3);               /* R2 := constructor 3 */
    ms_load_payload(&m, RAX, 0);
    x64_add_ri(&m.a, RAX, 35);
    ms_set_reg(&m, 3, T_INT, RAX);          /* R3 := 42 */
    ms_check_tag(&m, 3, T_INT, &bad);
    ms_alloc(&m, K_TUPLE, 0, 2, &bad);      /* rax := a tuple of 2 */
    ms_store_field(&m, RAX, 0, 1);
    ms_store_field(&m, RAX, 1, 3);
    ms_set_reg(&m, 0, T_PTR, RAX);          /* R0 := the tuple */
    ms_sync(&m, 77, 0);
    ms_handback(&m, 2);
    x64_bind(&m.a, &bad);
    ms_handback(&m, 9);
    void *code = place(&m.a);
    int r = as_enter(stubs)(&vm, code);
    if (r != 2) { printf("FAIL answer %d\n", r); fails++; }
    /* through runtime/value.h, so that the test is of the operations and
       not of one layout */
    if (!val_is(stack[4], T_INT) || val_imm(stack[4]) != 7) { printf("FAIL copy\n"); fails++; }
    if (!val_is(stack[5], T_CON0) || val_con0(stack[5]) != 3) { printf("FAIL set\n"); fails++; }
    if (!val_is(stack[6], T_INT) || val_imm(stack[6]) != 42) { printf("FAIL set_reg\n"); fails++; }
    if (!val_is_ptr(stack[3])) { printf("FAIL alloc tag\n"); fails++; }
    else {
        Obj *t = val_ptr(stack[3]);
        if ((char *)t != heap + 32 || obj_kind(t) != K_TUPLE || obj_len(t) != 2 || obj_contag(t) != 0) { printf("FAIL header\n"); fails++; }
        if (val_imm(obj_field(t, 0)) != 7 || val_imm(obj_field(t, 1)) != 42) { printf("FAIL fields\n"); fails++; }
    }
    if (vm.alloc.used != 32 + OBJ_SIZE_FIELDS(2) || vm.bytes_allocated != OBJ_SIZE_FIELDS(2) || vm.objects_allocated != 1) { printf("FAIL counts %zu %llu\n", vm.alloc.used, (unsigned long long)vm.bytes_allocated); fails++; }
    if (vm.pc != 77 || vm.sp != 7 || vm.instructions != 105) { printf("FAIL sync pc %u sp %zu count %llu\n", vm.pc, vm.sp, (unsigned long long)vm.instructions); fails++; }
    if (vm.fp != 3 || vm.func != 5) { printf("FAIL sync frame %zu function %u\n", vm.fp, vm.func); fails++; }
    /* the slow path: no room */
    vm.alloc.used = sizeof heap - 8;
    r = as_enter(stubs)(&vm, code);
    if (r != 9) { printf("FAIL slow %d\n", r); fails++; }
    printf(fails ? "masm: %d failures\n" : "masm: ok\n", fails);
    return fails != 0;
}

#include "vm.h"
#include "callback.h"
#include "world.h"

/* A frame is compiled code's where the frame above it returns into such
   (its stale slot), or where C that compiled code called has called back,
   which the scope says; else the interpreter's, which makes frames of the
   same functions where they have native code made ahead of time too, in a
   callback and in a world read from an image. What the collector knows to
   be live of such a one is of its native code's slots
   (reg_frame_live_set): of the interpreter's frame every register is a
   root, as where its pc is no return point, each holding a value. */
uint64_t vm_frame_slots(VM *vm, const FrameRef *f, const FrameRef *above, uint32_t *n) {
    const Function *fn = &vm->view.funcs[f->func];
    for (const CallbackScope *s = vm->callback_scope; s; s = s->parent)
        if (s->has_live && s->parked_frame == f->id) { *n = vm_compiled_slots(fn); return s->parked_live; }
    if (!fn->native_slots) { *n = fn->nlocals; return vm->shared->frame_live(vm, f->func, f->pc); }
    if (above->stale_slot) { *n = fn->native_slots; return vm->shared->frame_live(vm, f->func, f->pc); }
    *n = fn->nlocals;
    return ~(uint64_t)0;
}
static void far_dead(VM *vm, size_t base, uint32_t n, size_t end, const uint64_t *more) {
    if (!more) return;
    for (uint32_t r = 64; r < n && base + r < end; r++)
        if (!((more[(r >> 6) - 1] >> (r & 63)) & 1) && val_is_ptr(vm->stack[base + r])) vm->stack[base + r] = mk_unit();
}
void vm_frame_far(VM *vm, const FrameRef *f, const FrameRef *above, uint32_t n, size_t end) {
    const uint64_t *more = NULL;
    const CallbackScope *s = vm->callback_scope;
    while (s && !(s->has_live && s->parked_frame == f->id)) s = s->parent;
    if (s) more = s->parked_more;
    else if (!vm->prog.funcs[f->func].native_slots || above->stale_slot) more = vm->shared->frame_more(vm, f->func, f->pc);
    far_dead(vm, f->base, n, end, more);
}
/* Native code's function of more than 64 slots has each of its syncs, too,
   in its table, by a pc of its own (reg_frame_live_set); the JIT's code
   tells nothing of those registers. */
static const uint64_t *top_more(VM *vm, const FrameRef *top) {
    return vm->prog.funcs[top->func].native_slots > 64 ? vm->shared->frame_more(vm, top->func, vm->pc) : NULL;
}
void vm_top_far(VM *vm, const FrameRef *top, uint32_t n) { far_dead(vm, top->base, n, vm->sp, top_more(vm, top)); }

/* The program is over, an exception uncaught, and what rt_uncaught was given
   is run on an empty stack: no value of the frames that raised is a root,
   and no handler of theirs takes what this raises. What an interrupt would
   raise waits, for ever. */
void vm_last_words(VM *vm) {
    if (!vm->shared->uncaught || !vm->callback_loop) return;
    Value c = vm_handle_get(vm, vm->shared->uncaught - 1);
    vm_handle_free(vm, vm->shared->uncaught - 1);
    vm->shared->uncaught = 0;
    uint32_t f = (uint32_t)val_imm(obj_field(val_ptr(c), 0));
    if (f >= vm->prog.nfuncs) return;
    const Function *fn = &vm->prog.funcs[f];
    vm->hp = 0;
    vm->raise_mark = 0;
    vm->callback_scope = NULL;
    vm->callback_depth = 1;
    fiber_masks(vm->fiber, 1);
    vm->top_frame = NULL;
    vm->verify_frame = NULL;
    vm_frames_mark_low(vm, 0);
    vm_frame_top_level(vm);
    size_t base = vm_frame_push(vm, f, val_ptr(c), vm->prog.funcs[0].code_offset, vm->sp);
    for (uint32_t i = 0; i < fn->nlocals; i++) vm->stack[base + i] = mk_unit();
    vm->sp = base + fn->nlocals;
    vm->pc = fn->code_offset;
    vm->callback_frame = vm_frame_id(vm);
    (void)vm->callback_loop(vm);
}

static int callback_apply(VM *vm, size_t handle, const char *input, size_t length,
                          char *output, size_t capacity, size_t *written) {
    if (!vm->callback_loop || vm->callback_depth >= 64 || length > UINT32_MAX) return -1;
    Value cv = vm_handle_get(vm, handle);
    if (!val_is_ptr(cv) || obj_kind(val_ptr(cv)) != K_CLOSURE) return -1;
    uint32_t f = (uint32_t)val_imm(obj_field(val_ptr(cv), 0));
    if (f >= vm->prog.nfuncs) return -1;
    FrameRef parked;
    if (!vm_frame_top(vm, &parked)) return -1;
    int told = vm_frame_top_live(vm, &parked);
    CallbackScope scope = {vm->callback_scope, parked.id, vm->top_live, told ? top_more(vm, &parked) : NULL, told, vm->hp};
    size_t old_sp = vm->sp, old_hp = vm->hp, old_boundary = vm->callback_frame;
    uint32_t old_pc = vm->pc;
    NativeSafepoints saved;
    vm_safepoints_save(vm, &saved);
    uint64_t old_live = vm->top_live;
    vm->callback_scope = &scope;
    vm->callback_depth++;
    int masked = vm->fiber->interrupt_mask;
    fiber_masks(vm->fiber, 1);
    vm->top_frame = NULL;
    vm->verify_frame = NULL;
    /* Preserve the input in a handle before pushing the callback frame. */
    Obj *arg = vm_string_from(vm, input, (uint32_t)length);
    size_t argument = vm_handle_new(vm, mk_ptr(arg));
    cv = vm_handle_get(vm, handle);
    const Function *fn = &vm->prog.funcs[f];
    size_t base = vm_frame_push(vm, f, val_ptr(cv), old_pc, old_sp);
    for (uint32_t i = 0; i < fn->nlocals; i++) vm->stack[base + i] = mk_unit();
    vm->stack[base] = vm_handle_get(vm, argument);
    vm_handle_free(vm, argument);
    vm->sp = base + fn->nlocals;
    vm->pc = fn->code_offset;
    vm->callback_frame = vm_frame_id(vm);
    int status = vm->callback_loop(vm);
    /* 3, the callback's frame returned (vm.h): whatever else ends the loop has ended the process */
    if (status != 3) vm_fatal(vm, "a callback that ended otherwise than by its return (%d)", status);
    Value result = vm->callback_result;
    int ok = vm->hp == old_hp && val_is_ptr(result) && obj_kind(val_ptr(result)) == K_STRING && obj_length(val_ptr(result)) <= capacity;
    if (ok) {
        *written = obj_length(val_ptr(result));
        memcpy(output, obj_bytes(val_ptr(result)), *written);
    }
    vm_frame_drop(vm);
    vm->sp = old_sp; vm->hp = old_hp; vm->pc = old_pc;
    vm->callback_frame = old_boundary;
    vm->callback_result = mk_unit();
    vm->callback_scope = scope.parent;
    vm->callback_depth--;
    /* as it was before the callback, whatever the callback made it
       (rt_interrupt_mask), a limit it held back seen by the polls again */
    fiber_masks(vm->fiber, masked);
    vm_limit_mask(vm, masked);
    if (vm_asked(vm)) vm_poll_soon(vm);   /* one that waited for the mask: the calls' polls and the allocations' see it */
    vm_alloc_limit(vm);
    vm->top_live = old_live;
    vm_safepoints_restore(vm, &saved);
    return ok ? 0 : -1;
}
int vm_callback_apply(VM *vm, size_t handle, const char *input, size_t length,
                      char *output, size_t capacity, size_t *written) {
    int away = world_called_back(vm);   /* the foreign call was made in C, for all that a stop knows */
    int r = callback_apply(vm, handle, input, length, output, capacity, written);
    if (away) world_aside(vm);
    return r;
}

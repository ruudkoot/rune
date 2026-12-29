/* runtime/native/native_offsets.h -- what native code needs to know of the
   VM's layout, by name: the offsets of the fields it reads and writes, the
   sizes, and the numbers of the tags and kinds. One list (an X-macro), from
   which bin/runenative-templates (runtime/register/jit/templates.c) writes
   lib/native/native_layout.sml, with the register VM's own
   (runtime/register/jit/native_layout.h). NATIVE_OFFSETS(X) applies
   X(name, value) to every entry. */
#ifndef RUNE_NATIVE_OFFSETS_H
#define RUNE_NATIVE_OFFSETS_H
#include "vm.h"
#include "gc/gc.h"
#include <stddef.h>

#define NATIVE_OFFSETS(X) \
    X("VM_STACK", offsetof(VM, stack)) \
    X("VM_CHECKED", offsetof(VM, view.checked)) \
    X("VM_SP", offsetof(VM, sp)) \
    X("VM_STACK_CAP", offsetof(VM, stack_cap)) \
    X("VM_FRAMES", offsetof(VM, frames)) \
    X("VM_FP", offsetof(VM, fp)) \
    X("VM_FRAMES_CAP", offsetof(VM, frames_cap)) \
    X("VM_FP_LOW", offsetof(VM, fp_low)) \
    X("VM_HP", offsetof(VM, hp)) \
    X("VM_CONSTS", offsetof(VM, view.consts)) \
    X("VM_GLOBALS", offsetof(VM, view.globals)) \
    X("VM_GLOBAL_SET", offsetof(VM, view.global_set)) \
    X("VM_INSTRUCTIONS", offsetof(VM, instructions)) \
    X("VM_PC", offsetof(VM, pc)) \
    X("VM_HEAP_FROM", offsetof(VM, alloc.from)) \
    X("VM_HEAP_SIZE", offsetof(VM, alloc.size)) \
    X("VM_HEAP_USED", offsetof(VM, alloc.used)) \
    X("VM_YOUNG_FROM", offsetof(VM, view.young_from)) \
    X("VM_YOUNG_SIZE", offsetof(VM, view.young_size)) \
    X("VM_GC_MARKING", offsetof(VM, view.marking)) \
    X("VM_LOG_USED", offsetof(VM, log_used)) \
    X("VM_LOG", offsetof(VM, log)) \
    X("VM_BYTES_ALLOCATED", offsetof(VM, bytes_allocated)) \
    X("VM_OBJECTS_ALLOCATED", offsetof(VM, objects_allocated)) \
    X("VM_GC_STRESS", offsetof(VM, gc_stress)) \
    X("VM_ALLOC_LIMIT", offsetof(VM, alloc_limit)) \
    X("VM_STACK_ROOM", offsetof(VM, stack_room)) \
    X("VM_RAW", offsetof(VM, raw)) \
    X("VM_RAW_DELTA", offsetof(VM, raw_delta)) \
    X("VM_INTERRUPT", offsetof(VM, interrupt)) \
    X("VM_FIBER", offsetof(VM, fiber)) \
    X("VM_TOP_LIVE", offsetof(VM, top_live)) \
    X("VM_TOP_FRAME", offsetof(VM, top_frame)) \
    X("VM_FUNC", offsetof(VM, func)) \
    X("VM_JIT_CALLS", offsetof(VM, view.jit_calls)) \
    X("VM_HANDLERS", offsetof(VM, handlers)) \
    X("VM_HANDLERS_CAP", offsetof(VM, handlers_cap)) \
    X("VM_RETS", offsetof(VM, rets)) \
    X("VM_FUNCS", offsetof(VM, view.funcs)) \
    X("VM_RET_WORD", offsetof(VM, view.ret_word)) \
    X("VM_BARRIER_STUB", offsetof(VM, view.barrier_stub)) \
    X("VM_BARRIER_WORD", offsetof(VM, barrier_word)) \
    X("VM_SHARED", offsetof(VM, shared)) \
    X("VM_DBG", offsetof(VM, view.dbg)) \
    X("VM_RAISE_MARK", offsetof(VM, raise_mark)) \
    X("VM_THUNKS", offsetof(VM, view.thunks)) \
    X("SHARED_BUILTIN_EXNS", offsetof(VMShared, builtin_exns)) \
    X("SHARED_REAL_BOXES", offsetof(VMShared, real_boxes)) \
    X("SHARED_LINKED", offsetof(VMShared, linked)) \
    X("FIBER_INTERRUPT_MASK", offsetof(Fiber, interrupt_mask)) \
    X("FIBER_PENDING", offsetof(Fiber, pending)) \
    X("HANDLER_SIZE", sizeof(Handler)) \
    X("HANDLER_PC", offsetof(Handler, pc)) \
    X("HANDLER_FUNC", offsetof(Handler, func)) \
    X("HANDLER_SP", offsetof(Handler, sp)) \
    X("HANDLER_FP", offsetof(Handler, fp)) \
    X("HANDLER_NATIVE", offsetof(Handler, native)) \
    X("FUNCTION_SIZE", sizeof(Function)) \
    X("FUNCTION_NLOCALS", offsetof(Function, nlocals)) \
    X("FRAME_SIZE", sizeof(Frame)) \
    X("FRAME_FUNC", offsetof(Frame, func)) \
    X("FRAME_RET_PC", offsetof(Frame, ret_pc)) \
    X("FRAME_BASE", offsetof(Frame, base)) \
    X("FRAME_CLOSURE", offsetof(Frame, closure)) \
    X("OBJ_KIND", offsetof(Obj, kind)) \
    X("OBJ_CONTAG", offsetof(Obj, contag)) \
    X("OBJ_LEN", offsetof(Obj, len)) \
    X("OBJ_FIELDS", sizeof(Obj)) \
    X("CHUNK_DIRTY_AT", offsetof(Chunk, dirty_at)) \
    X("CHUNK_CARDS_AT", offsetof(Chunk, cards_at)) \
    X("CHUNK_DIRTY_ANY", offsetof(Chunk, dirty_any)) \
    X("LEN_ESCAPE", LEN_ESCAPE) \
    X("VALUE_SIZE", sizeof(Value)) \
    X("T_UNIT", T_UNIT) \
    X("T_INT", T_INT) \
    X("T_WORD", T_WORD) \
    X("T_REAL", T_REAL) \
    X("T_CHAR", T_CHAR) \
    X("T_CON0", T_CON0) \
    X("T_PTR", T_PTR) \
    X("K_TUPLE", K_TUPLE) \
    X("K_CON", K_CON) \
    X("K_CLOSURE", K_CLOSURE) \
    X("K_STRING", K_STRING) \
    X("K_REF", K_REF) \
    X("K_ARRAY", K_ARRAY) \
    X("K_EXN", K_EXN) \
    X("K_EXNCON", K_EXNCON) \
    X("K_REAL", K_REAL) \
    X("K_BOX", K_BOX) \
    X("K_BYTES", K_BYTES) \
    X("K_REALS", K_REALS) \
    X("K_THUNK", K_THUNK) \
    X("K_IND", K_IND) \
    X("THUNK_SELECTOR", THUNK_SELECTOR)

#endif

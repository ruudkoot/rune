# structure NativeLayout

[Native](../README.md) &rsaquo; [Structures](../structures.md) &rsaquo; **NativeLayout**

|  |  |
| --- | --- |
| Signature | [`NATIVE_LAYOUT`](../sig/NATIVE_LAYOUT.md) |
| Status | required |
| Members | 114 |
| Tests | not listed |
| Source | [lib/native/native\_layout.sml](../../../../lib/native/native_layout.sml) |

## Synopsis

```sml
structure NativeLayout : NATIVE_LAYOUT
```

## Members

What each means is on [`NATIVE_LAYOUT`](../sig/NATIVE_LAYOUT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`BARRIER_CARDS`](../sig/NATIVE_LAYOUT.md#val-barrier_cards) | `int` |
| val | [`CHUNK_CARDS_AT`](../sig/NATIVE_LAYOUT.md#val-chunk_cards_at) | `int` |
| val | [`CHUNK_DIRTY_ANY`](../sig/NATIVE_LAYOUT.md#val-chunk_dirty_any) | `int` |
| val | [`CHUNK_DIRTY_AT`](../sig/NATIVE_LAYOUT.md#val-chunk_dirty_at) | `int` |
| val | [`CHUNK_SIZE`](../sig/NATIVE_LAYOUT.md#val-chunk_size) | `int` |
| val | [`CLOSURE_NARY0`](../sig/NATIVE_LAYOUT.md#val-closure_nary0) | `int` |
| val | [`FIBER_INTERRUPT_MASK`](../sig/NATIVE_LAYOUT.md#val-fiber_interrupt_mask) | `int` |
| val | [`FIBER_PENDING`](../sig/NATIVE_LAYOUT.md#val-fiber_pending) | `int` |
| val | [`FRAME_BASE`](../sig/NATIVE_LAYOUT.md#val-frame_base) | `int` |
| val | [`FRAME_CLOSURE`](../sig/NATIVE_LAYOUT.md#val-frame_closure) | `int` |
| val | [`FRAME_FUNC`](../sig/NATIVE_LAYOUT.md#val-frame_func) | `int` |
| val | [`FRAME_RET_PC`](../sig/NATIVE_LAYOUT.md#val-frame_ret_pc) | `int` |
| val | [`FRAME_SIZE`](../sig/NATIVE_LAYOUT.md#val-frame_size) | `int` |
| val | [`FUNCTION_NLOCALS`](../sig/NATIVE_LAYOUT.md#val-function_nlocals) | `int` |
| val | [`FUNCTION_SIZE`](../sig/NATIVE_LAYOUT.md#val-function_size) | `int` |
| val | [`GC_BITS`](../sig/NATIVE_LAYOUT.md#val-gc_bits) | `int` |
| val | [`GC_BLOCK_SHIFT`](../sig/NATIVE_LAYOUT.md#val-gc_block_shift) | `int` |
| val | [`GC_CARD_SHIFT`](../sig/NATIVE_LAYOUT.md#val-gc_card_shift) | `int` |
| val | [`HANDLER_FP`](../sig/NATIVE_LAYOUT.md#val-handler_fp) | `int` |
| val | [`HANDLER_FUNC`](../sig/NATIVE_LAYOUT.md#val-handler_func) | `int` |
| val | [`HANDLER_NATIVE`](../sig/NATIVE_LAYOUT.md#val-handler_native) | `int` |
| val | [`HANDLER_PC`](../sig/NATIVE_LAYOUT.md#val-handler_pc) | `int` |
| val | [`HANDLER_SIZE`](../sig/NATIVE_LAYOUT.md#val-handler_size) | `int` |
| val | [`HANDLER_SP`](../sig/NATIVE_LAYOUT.md#val-handler_sp) | `int` |
| val | [`INT64`](../sig/NATIVE_LAYOUT.md#val-int64) | `int` |
| val | [`K_ARRAY`](../sig/NATIVE_LAYOUT.md#val-k_array) | `int` |
| val | [`K_BOX`](../sig/NATIVE_LAYOUT.md#val-k_box) | `int` |
| val | [`K_BYTES`](../sig/NATIVE_LAYOUT.md#val-k_bytes) | `int` |
| val | [`K_CLOSURE`](../sig/NATIVE_LAYOUT.md#val-k_closure) | `int` |
| val | [`K_CON`](../sig/NATIVE_LAYOUT.md#val-k_con) | `int` |
| val | [`K_EXN`](../sig/NATIVE_LAYOUT.md#val-k_exn) | `int` |
| val | [`K_EXNCON`](../sig/NATIVE_LAYOUT.md#val-k_exncon) | `int` |
| val | [`K_IND`](../sig/NATIVE_LAYOUT.md#val-k_ind) | `int` |
| val | [`K_REAL`](../sig/NATIVE_LAYOUT.md#val-k_real) | `int` |
| val | [`K_REALS`](../sig/NATIVE_LAYOUT.md#val-k_reals) | `int` |
| val | [`K_REF`](../sig/NATIVE_LAYOUT.md#val-k_ref) | `int` |
| val | [`K_STRING`](../sig/NATIVE_LAYOUT.md#val-k_string) | `int` |
| val | [`K_THUNK`](../sig/NATIVE_LAYOUT.md#val-k_thunk) | `int` |
| val | [`K_TUPLE`](../sig/NATIVE_LAYOUT.md#val-k_tuple) | `int` |
| val | [`NATIVE_FIBER_SLACK`](../sig/NATIVE_LAYOUT.md#val-native_fiber_slack) | `int` |
| val | [`NATIVE_SLACK`](../sig/NATIVE_LAYOUT.md#val-native_slack) | `int` |
| val | [`OBJ_CONTAG`](../sig/NATIVE_LAYOUT.md#val-obj_contag) | `int` |
| val | [`OBJ_FIELDS`](../sig/NATIVE_LAYOUT.md#val-obj_fields) | `int` |
| val | [`OBJ_KIND`](../sig/NATIVE_LAYOUT.md#val-obj_kind) | `int` |
| val | [`OBJ_LEN`](../sig/NATIVE_LAYOUT.md#val-obj_len) | `int` |
| val | [`PAYLOAD_ALIGN`](../sig/NATIVE_LAYOUT.md#val-payload_align) | `int` |
| val | [`PAYLOAD_MIN`](../sig/NATIVE_LAYOUT.md#val-payload_min) | `int` |
| val | [`PRIM_COUNT`](../sig/NATIVE_LAYOUT.md#val-prim_count) | `int` |
| val | [`REAL_BOXED`](../sig/NATIVE_LAYOUT.md#val-real_boxed) | `int` |
| val | [`REAL_BOX_ZERO`](../sig/NATIVE_LAYOUT.md#val-real_box_zero) | `int` |
| val | [`REAL_ROT_SHIFT`](../sig/NATIVE_LAYOUT.md#val-real_rot_shift) | `int` |
| val | [`REG_HEADER`](../sig/NATIVE_LAYOUT.md#val-reg_header) | `int` |
| val | [`REG_PAP`](../sig/NATIVE_LAYOUT.md#val-reg_pap) | `int` |
| val | [`SHARED_BUILTIN_EXNS`](../sig/NATIVE_LAYOUT.md#val-shared_builtin_exns) | `int` |
| val | [`SHARED_LINKED`](../sig/NATIVE_LAYOUT.md#val-shared_linked) | `int` |
| val | [`SHARED_REAL_BOXES`](../sig/NATIVE_LAYOUT.md#val-shared_real_boxes) | `int` |
| val | [`THUNKS_OWNED`](../sig/NATIVE_LAYOUT.md#val-thunks_owned) | `int` |
| val | [`THUNK_SELECTOR`](../sig/NATIVE_LAYOUT.md#val-thunk_selector) | `int` |
| val | [`T_CHAR`](../sig/NATIVE_LAYOUT.md#val-t_char) | `int` |
| val | [`T_CON0`](../sig/NATIVE_LAYOUT.md#val-t_con0) | `int` |
| val | [`T_INT`](../sig/NATIVE_LAYOUT.md#val-t_int) | `int` |
| val | [`T_PTR`](../sig/NATIVE_LAYOUT.md#val-t_ptr) | `int` |
| val | [`T_REAL`](../sig/NATIVE_LAYOUT.md#val-t_real) | `int` |
| val | [`T_UNIT`](../sig/NATIVE_LAYOUT.md#val-t_unit) | `int` |
| val | [`T_WORD`](../sig/NATIVE_LAYOUT.md#val-t_word) | `int` |
| val | [`VALUE_SIZE`](../sig/NATIVE_LAYOUT.md#val-value_size) | `int` |
| val | [`VM_ALLOC_LIMIT`](../sig/NATIVE_LAYOUT.md#val-vm_alloc_limit) | `int` |
| val | [`VM_BARRIER_STUB`](../sig/NATIVE_LAYOUT.md#val-vm_barrier_stub) | `int` |
| val | [`VM_BARRIER_WORD`](../sig/NATIVE_LAYOUT.md#val-vm_barrier_word) | `int` |
| val | [`VM_BYTES_ALLOCATED`](../sig/NATIVE_LAYOUT.md#val-vm_bytes_allocated) | `int` |
| val | [`VM_CHECKED`](../sig/NATIVE_LAYOUT.md#val-vm_checked) | `int` |
| val | [`VM_CONSTS`](../sig/NATIVE_LAYOUT.md#val-vm_consts) | `int` |
| val | [`VM_DBG`](../sig/NATIVE_LAYOUT.md#val-vm_dbg) | `int` |
| val | [`VM_FIBER`](../sig/NATIVE_LAYOUT.md#val-vm_fiber) | `int` |
| val | [`VM_FP`](../sig/NATIVE_LAYOUT.md#val-vm_fp) | `int` |
| val | [`VM_FP_LOW`](../sig/NATIVE_LAYOUT.md#val-vm_fp_low) | `int` |
| val | [`VM_FRAMES`](../sig/NATIVE_LAYOUT.md#val-vm_frames) | `int` |
| val | [`VM_FRAMES_CAP`](../sig/NATIVE_LAYOUT.md#val-vm_frames_cap) | `int` |
| val | [`VM_FUNC`](../sig/NATIVE_LAYOUT.md#val-vm_func) | `int` |
| val | [`VM_FUNCS`](../sig/NATIVE_LAYOUT.md#val-vm_funcs) | `int` |
| val | [`VM_GC_MARKING`](../sig/NATIVE_LAYOUT.md#val-vm_gc_marking) | `int` |
| val | [`VM_GC_STRESS`](../sig/NATIVE_LAYOUT.md#val-vm_gc_stress) | `int` |
| val | [`VM_GLOBALS`](../sig/NATIVE_LAYOUT.md#val-vm_globals) | `int` |
| val | [`VM_GLOBAL_SET`](../sig/NATIVE_LAYOUT.md#val-vm_global_set) | `int` |
| val | [`VM_HANDLERS`](../sig/NATIVE_LAYOUT.md#val-vm_handlers) | `int` |
| val | [`VM_HANDLERS_CAP`](../sig/NATIVE_LAYOUT.md#val-vm_handlers_cap) | `int` |
| val | [`VM_HEAP_FROM`](../sig/NATIVE_LAYOUT.md#val-vm_heap_from) | `int` |
| val | [`VM_HEAP_SIZE`](../sig/NATIVE_LAYOUT.md#val-vm_heap_size) | `int` |
| val | [`VM_HEAP_USED`](../sig/NATIVE_LAYOUT.md#val-vm_heap_used) | `int` |
| val | [`VM_HP`](../sig/NATIVE_LAYOUT.md#val-vm_hp) | `int` |
| val | [`VM_INSTRUCTIONS`](../sig/NATIVE_LAYOUT.md#val-vm_instructions) | `int` |
| val | [`VM_INTERRUPT`](../sig/NATIVE_LAYOUT.md#val-vm_interrupt) | `int` |
| val | [`VM_JIT_CALLS`](../sig/NATIVE_LAYOUT.md#val-vm_jit_calls) | `int` |
| val | [`VM_LOG`](../sig/NATIVE_LAYOUT.md#val-vm_log) | `int` |
| val | [`VM_LOG_USED`](../sig/NATIVE_LAYOUT.md#val-vm_log_used) | `int` |
| val | [`VM_OBJECTS_ALLOCATED`](../sig/NATIVE_LAYOUT.md#val-vm_objects_allocated) | `int` |
| val | [`VM_PC`](../sig/NATIVE_LAYOUT.md#val-vm_pc) | `int` |
| val | [`VM_RAISE_MARK`](../sig/NATIVE_LAYOUT.md#val-vm_raise_mark) | `int` |
| val | [`VM_RAW`](../sig/NATIVE_LAYOUT.md#val-vm_raw) | `int` |
| val | [`VM_RAW_DELTA`](../sig/NATIVE_LAYOUT.md#val-vm_raw_delta) | `int` |
| val | [`VM_RETS`](../sig/NATIVE_LAYOUT.md#val-vm_rets) | `int` |
| val | [`VM_RETS_N`](../sig/NATIVE_LAYOUT.md#val-vm_rets_n) | `int` |
| val | [`VM_RET_WORD`](../sig/NATIVE_LAYOUT.md#val-vm_ret_word) | `int` |
| val | [`VM_SHARED`](../sig/NATIVE_LAYOUT.md#val-vm_shared) | `int` |
| val | [`VM_SP`](../sig/NATIVE_LAYOUT.md#val-vm_sp) | `int` |
| val | [`VM_STACK`](../sig/NATIVE_LAYOUT.md#val-vm_stack) | `int` |
| val | [`VM_STACK_CAP`](../sig/NATIVE_LAYOUT.md#val-vm_stack_cap) | `int` |
| val | [`VM_STACK_ROOM`](../sig/NATIVE_LAYOUT.md#val-vm_stack_room) | `int` |
| val | [`VM_THUNKS`](../sig/NATIVE_LAYOUT.md#val-vm_thunks) | `int` |
| val | [`VM_TOP_FRAME`](../sig/NATIVE_LAYOUT.md#val-vm_top_frame) | `int` |
| val | [`VM_TOP_LIVE`](../sig/NATIVE_LAYOUT.md#val-vm_top_live) | `int` |
| val | [`VM_YOUNG_FROM`](../sig/NATIVE_LAYOUT.md#val-vm_young_from) | `int` |
| val | [`VM_YOUNG_SIZE`](../sig/NATIVE_LAYOUT.md#val-vm_young_size) | `int` |
| val | [`layoutKey`](../sig/NATIVE_LAYOUT.md#val-layoutkey) | `int` |

---

<sub>Generated by runedoc from lib/native/native\_layout.sml; do not edit.</sub>

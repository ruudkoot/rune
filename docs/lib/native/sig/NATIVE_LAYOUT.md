# signature NATIVE_LAYOUT

[Native](../README.md) &rsaquo; **NATIVE_LAYOUT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 114 of 114 entries documented |
| Tests | not listed |
| Source | [lib/native/native\_layout.sml](../../../../lib/native/native_layout.sml) |

## Synopsis

```sml
signature NATIVE_LAYOUT
structure NativeLayout : NATIVE_LAYOUT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NativeLayout`](../str/NativeLayout.md) |  | [lib/native/native\_layout.sml](../../../../lib/native/native_layout.sml) |

The register VM's layout as the native back end's code names it: the
offsets of the VM's fields, the sizes and the numbers of the kinds, and
the key an image carries, which the runtime's loader compares with its
own (docs/plans/performance/ir-and-optimization.md, M13).

## Contents

[The offsets and sizes of runtime/native/native\_offsets.h](#the-offsets-and-sizes-of-runtimenativenativeoffsetsh) &middot;
[The layout of runtime/register/jit/native\_layout.h](#the-layout-of-runtimeregisterjitnativelayouth)

## Interface

<pre>
signature NATIVE_LAYOUT =
sig
  val <a href="#val-layoutkey">layoutKey</a> : int
  val <a href="#val-vm_stack">VM_STACK</a> : int
  val <a href="#val-vm_checked">VM_CHECKED</a> : int
  val <a href="#val-vm_sp">VM_SP</a> : int
  val <a href="#val-vm_stack_cap">VM_STACK_CAP</a> : int
  val <a href="#val-vm_frames">VM_FRAMES</a> : int
  val <a href="#val-vm_fp">VM_FP</a> : int
  val <a href="#val-vm_frames_cap">VM_FRAMES_CAP</a> : int
  val <a href="#val-vm_fp_low">VM_FP_LOW</a> : int
  val <a href="#val-vm_hp">VM_HP</a> : int
  val <a href="#val-vm_consts">VM_CONSTS</a> : int
  val <a href="#val-vm_globals">VM_GLOBALS</a> : int
  val <a href="#val-vm_global_set">VM_GLOBAL_SET</a> : int
  val <a href="#val-vm_instructions">VM_INSTRUCTIONS</a> : int
  val <a href="#val-vm_pc">VM_PC</a> : int
  val <a href="#val-vm_heap_from">VM_HEAP_FROM</a> : int
  val <a href="#val-vm_heap_size">VM_HEAP_SIZE</a> : int
  val <a href="#val-vm_heap_used">VM_HEAP_USED</a> : int
  val <a href="#val-vm_young_from">VM_YOUNG_FROM</a> : int
  val <a href="#val-vm_young_size">VM_YOUNG_SIZE</a> : int
  val <a href="#val-vm_gc_marking">VM_GC_MARKING</a> : int
  val <a href="#val-vm_log_used">VM_LOG_USED</a> : int
  val <a href="#val-vm_log">VM_LOG</a> : int
  val <a href="#val-vm_bytes_allocated">VM_BYTES_ALLOCATED</a> : int
  val <a href="#val-vm_objects_allocated">VM_OBJECTS_ALLOCATED</a> : int
  val <a href="#val-vm_gc_stress">VM_GC_STRESS</a> : int
  val <a href="#val-vm_alloc_limit">VM_ALLOC_LIMIT</a> : int
  val <a href="#val-vm_stack_room">VM_STACK_ROOM</a> : int
  val <a href="#val-vm_raw">VM_RAW</a> : int
  val <a href="#val-vm_raw_delta">VM_RAW_DELTA</a> : int
  val <a href="#val-vm_interrupt">VM_INTERRUPT</a> : int
  val <a href="#val-vm_fiber">VM_FIBER</a> : int
  val <a href="#val-vm_top_live">VM_TOP_LIVE</a> : int
  val <a href="#val-vm_top_frame">VM_TOP_FRAME</a> : int
  val <a href="#val-vm_func">VM_FUNC</a> : int
  val <a href="#val-vm_jit_calls">VM_JIT_CALLS</a> : int
  val <a href="#val-vm_handlers">VM_HANDLERS</a> : int
  val <a href="#val-vm_handlers_cap">VM_HANDLERS_CAP</a> : int
  val <a href="#val-vm_rets">VM_RETS</a> : int
  val <a href="#val-vm_funcs">VM_FUNCS</a> : int
  val <a href="#val-vm_ret_word">VM_RET_WORD</a> : int
  val <a href="#val-vm_barrier_stub">VM_BARRIER_STUB</a> : int
  val <a href="#val-vm_barrier_word">VM_BARRIER_WORD</a> : int
  val <a href="#val-vm_shared">VM_SHARED</a> : int
  val <a href="#val-vm_dbg">VM_DBG</a> : int
  val <a href="#val-vm_raise_mark">VM_RAISE_MARK</a> : int
  val <a href="#val-vm_thunks">VM_THUNKS</a> : int
  val <a href="#val-shared_builtin_exns">SHARED_BUILTIN_EXNS</a> : int
  val <a href="#val-shared_real_boxes">SHARED_REAL_BOXES</a> : int
  val <a href="#val-shared_linked">SHARED_LINKED</a> : int
  val <a href="#val-fiber_interrupt_mask">FIBER_INTERRUPT_MASK</a> : int
  val <a href="#val-fiber_pending">FIBER_PENDING</a> : int
  val <a href="#val-handler_size">HANDLER_SIZE</a> : int
  val <a href="#val-handler_pc">HANDLER_PC</a> : int
  val <a href="#val-handler_func">HANDLER_FUNC</a> : int
  val <a href="#val-handler_sp">HANDLER_SP</a> : int
  val <a href="#val-handler_fp">HANDLER_FP</a> : int
  val <a href="#val-handler_native">HANDLER_NATIVE</a> : int
  val <a href="#val-function_size">FUNCTION_SIZE</a> : int
  val <a href="#val-function_nlocals">FUNCTION_NLOCALS</a> : int
  val <a href="#val-frame_size">FRAME_SIZE</a> : int
  val <a href="#val-frame_func">FRAME_FUNC</a> : int
  val <a href="#val-frame_ret_pc">FRAME_RET_PC</a> : int
  val <a href="#val-frame_base">FRAME_BASE</a> : int
  val <a href="#val-frame_closure">FRAME_CLOSURE</a> : int
  val <a href="#val-obj_kind">OBJ_KIND</a> : int
  val <a href="#val-obj_contag">OBJ_CONTAG</a> : int
  val <a href="#val-obj_len">OBJ_LEN</a> : int
  val <a href="#val-obj_fields">OBJ_FIELDS</a> : int
  val <a href="#val-chunk_dirty_at">CHUNK_DIRTY_AT</a> : int
  val <a href="#val-chunk_cards_at">CHUNK_CARDS_AT</a> : int
  val <a href="#val-chunk_dirty_any">CHUNK_DIRTY_ANY</a> : int
  val <a href="#val-value_size">VALUE_SIZE</a> : int
  val <a href="#val-t_unit">T_UNIT</a> : int
  val <a href="#val-t_int">T_INT</a> : int
  val <a href="#val-t_word">T_WORD</a> : int
  val <a href="#val-t_real">T_REAL</a> : int
  val <a href="#val-t_char">T_CHAR</a> : int
  val <a href="#val-t_con0">T_CON0</a> : int
  val <a href="#val-t_ptr">T_PTR</a> : int
  val <a href="#val-k_tuple">K_TUPLE</a> : int
  val <a href="#val-k_con">K_CON</a> : int
  val <a href="#val-k_closure">K_CLOSURE</a> : int
  val <a href="#val-k_string">K_STRING</a> : int
  val <a href="#val-k_ref">K_REF</a> : int
  val <a href="#val-k_array">K_ARRAY</a> : int
  val <a href="#val-k_exn">K_EXN</a> : int
  val <a href="#val-k_exncon">K_EXNCON</a> : int
  val <a href="#val-k_real">K_REAL</a> : int
  val <a href="#val-k_box">K_BOX</a> : int
  val <a href="#val-k_bytes">K_BYTES</a> : int
  val <a href="#val-k_reals">K_REALS</a> : int
  val <a href="#val-k_thunk">K_THUNK</a> : int
  val <a href="#val-k_ind">K_IND</a> : int
  val <a href="#val-thunk_selector">THUNK_SELECTOR</a> : int
  val <a href="#val-int64">INT64</a> : int
  val <a href="#val-real_boxed">REAL_BOXED</a> : int
  val <a href="#val-gc_bits">GC_BITS</a> : int
  val <a href="#val-barrier_cards">BARRIER_CARDS</a> : int
  val <a href="#val-reg_header">REG_HEADER</a> : int
  val <a href="#val-reg_pap">REG_PAP</a> : int
  val <a href="#val-native_slack">NATIVE_SLACK</a> : int
  val <a href="#val-native_fiber_slack">NATIVE_FIBER_SLACK</a> : int
  val <a href="#val-thunks_owned">THUNKS_OWNED</a> : int
  val <a href="#val-chunk_size">CHUNK_SIZE</a> : int
  val <a href="#val-gc_card_shift">GC_CARD_SHIFT</a> : int
  val <a href="#val-gc_block_shift">GC_BLOCK_SHIFT</a> : int
  val <a href="#val-real_box_zero">REAL_BOX_ZERO</a> : int
  val <a href="#val-real_rot_shift">REAL_ROT_SHIFT</a> : int
  val <a href="#val-payload_align">PAYLOAD_ALIGN</a> : int
  val <a href="#val-payload_min">PAYLOAD_MIN</a> : int
  val <a href="#val-closure_nary0">CLOSURE_NARY0</a> : int
  val <a href="#val-vm_rets_n">VM_RETS_N</a> : int
  val <a href="#val-prim_count">PRIM_COUNT</a> : int
end
</pre>

### <a name="val-layoutkey"></a>`layoutKey`

```sml
val layoutKey : int
```

[`layoutKey`](#val-layoutkey) is the key of the layout below, which an image is made for.

## The offsets and sizes of runtime/native/native\_offsets.h

### <a name="val-vm_stack"></a>`VM_STACK`

```sml
val VM_STACK : int
```

[`VM_STACK`](#val-vm_stack) is `offsetof(VM, stack)`.

### <a name="val-vm_checked"></a>`VM_CHECKED`

```sml
val VM_CHECKED : int
```

[`VM_CHECKED`](#val-vm_checked) is `offsetof(VM, view.checked)`.

### <a name="val-vm_sp"></a>`VM_SP`

```sml
val VM_SP : int
```

[`VM_SP`](#val-vm_sp) is `offsetof(VM, sp)`.

### <a name="val-vm_stack_cap"></a>`VM_STACK_CAP`

```sml
val VM_STACK_CAP : int
```

[`VM_STACK_CAP`](#val-vm_stack_cap) is `offsetof(VM, stack_cap)`.

### <a name="val-vm_frames"></a>`VM_FRAMES`

```sml
val VM_FRAMES : int
```

[`VM_FRAMES`](#val-vm_frames) is `offsetof(VM, frames)`.

### <a name="val-vm_fp"></a>`VM_FP`

```sml
val VM_FP : int
```

[`VM_FP`](#val-vm_fp) is `offsetof(VM, fp)`.

### <a name="val-vm_frames_cap"></a>`VM_FRAMES_CAP`

```sml
val VM_FRAMES_CAP : int
```

[`VM_FRAMES_CAP`](#val-vm_frames_cap) is `offsetof(VM, frames_cap)`.

### <a name="val-vm_fp_low"></a>`VM_FP_LOW`

```sml
val VM_FP_LOW : int
```

[`VM_FP_LOW`](#val-vm_fp_low) is `offsetof(VM, fp_low)`.

### <a name="val-vm_hp"></a>`VM_HP`

```sml
val VM_HP : int
```

[`VM_HP`](#val-vm_hp) is `offsetof(VM, hp)`.

### <a name="val-vm_consts"></a>`VM_CONSTS`

```sml
val VM_CONSTS : int
```

[`VM_CONSTS`](#val-vm_consts) is `offsetof(VM, view.consts)`.

### <a name="val-vm_globals"></a>`VM_GLOBALS`

```sml
val VM_GLOBALS : int
```

[`VM_GLOBALS`](#val-vm_globals) is `offsetof(VM, view.globals)`.

### <a name="val-vm_global_set"></a>`VM_GLOBAL_SET`

```sml
val VM_GLOBAL_SET : int
```

[`VM_GLOBAL_SET`](#val-vm_global_set) is `offsetof(VM, view.global_set)`.

### <a name="val-vm_instructions"></a>`VM_INSTRUCTIONS`

```sml
val VM_INSTRUCTIONS : int
```

[`VM_INSTRUCTIONS`](#val-vm_instructions) is `offsetof(VM, instructions)`.

### <a name="val-vm_pc"></a>`VM_PC`

```sml
val VM_PC : int
```

[`VM_PC`](#val-vm_pc) is `offsetof(VM, pc)`.

### <a name="val-vm_heap_from"></a>`VM_HEAP_FROM`

```sml
val VM_HEAP_FROM : int
```

[`VM_HEAP_FROM`](#val-vm_heap_from) is `offsetof(VM, alloc.from)`.

### <a name="val-vm_heap_size"></a>`VM_HEAP_SIZE`

```sml
val VM_HEAP_SIZE : int
```

[`VM_HEAP_SIZE`](#val-vm_heap_size) is `offsetof(VM, alloc.size)`.

### <a name="val-vm_heap_used"></a>`VM_HEAP_USED`

```sml
val VM_HEAP_USED : int
```

[`VM_HEAP_USED`](#val-vm_heap_used) is `offsetof(VM, alloc.used)`.

### <a name="val-vm_young_from"></a>`VM_YOUNG_FROM`

```sml
val VM_YOUNG_FROM : int
```

[`VM_YOUNG_FROM`](#val-vm_young_from) is `offsetof(VM, view.young_from)`.

### <a name="val-vm_young_size"></a>`VM_YOUNG_SIZE`

```sml
val VM_YOUNG_SIZE : int
```

[`VM_YOUNG_SIZE`](#val-vm_young_size) is `offsetof(VM, view.young_size)`.

### <a name="val-vm_gc_marking"></a>`VM_GC_MARKING`

```sml
val VM_GC_MARKING : int
```

[`VM_GC_MARKING`](#val-vm_gc_marking) is `offsetof(VM, view.marking)`.

### <a name="val-vm_log_used"></a>`VM_LOG_USED`

```sml
val VM_LOG_USED : int
```

[`VM_LOG_USED`](#val-vm_log_used) is `offsetof(VM, log_used)`.

### <a name="val-vm_log"></a>`VM_LOG`

```sml
val VM_LOG : int
```

[`VM_LOG`](#val-vm_log) is `offsetof(VM, log)`.

### <a name="val-vm_bytes_allocated"></a>`VM_BYTES_ALLOCATED`

```sml
val VM_BYTES_ALLOCATED : int
```

[`VM_BYTES_ALLOCATED`](#val-vm_bytes_allocated) is `offsetof(VM, bytes_allocated)`.

### <a name="val-vm_objects_allocated"></a>`VM_OBJECTS_ALLOCATED`

```sml
val VM_OBJECTS_ALLOCATED : int
```

[`VM_OBJECTS_ALLOCATED`](#val-vm_objects_allocated) is `offsetof(VM, objects_allocated)`.

### <a name="val-vm_gc_stress"></a>`VM_GC_STRESS`

```sml
val VM_GC_STRESS : int
```

[`VM_GC_STRESS`](#val-vm_gc_stress) is `offsetof(VM, gc_stress)`.

### <a name="val-vm_alloc_limit"></a>`VM_ALLOC_LIMIT`

```sml
val VM_ALLOC_LIMIT : int
```

[`VM_ALLOC_LIMIT`](#val-vm_alloc_limit) is `offsetof(VM, alloc_limit)`.

### <a name="val-vm_stack_room"></a>`VM_STACK_ROOM`

```sml
val VM_STACK_ROOM : int
```

[`VM_STACK_ROOM`](#val-vm_stack_room) is `offsetof(VM, stack_room)`.

### <a name="val-vm_raw"></a>`VM_RAW`

```sml
val VM_RAW : int
```

[`VM_RAW`](#val-vm_raw) is `offsetof(VM, raw)`.

### <a name="val-vm_raw_delta"></a>`VM_RAW_DELTA`

```sml
val VM_RAW_DELTA : int
```

[`VM_RAW_DELTA`](#val-vm_raw_delta) is `offsetof(VM, raw_delta)`.

### <a name="val-vm_interrupt"></a>`VM_INTERRUPT`

```sml
val VM_INTERRUPT : int
```

[`VM_INTERRUPT`](#val-vm_interrupt) is `offsetof(VM, interrupt)`.

### <a name="val-vm_fiber"></a>`VM_FIBER`

```sml
val VM_FIBER : int
```

[`VM_FIBER`](#val-vm_fiber) is `offsetof(VM, fiber)`.

### <a name="val-vm_top_live"></a>`VM_TOP_LIVE`

```sml
val VM_TOP_LIVE : int
```

[`VM_TOP_LIVE`](#val-vm_top_live) is `offsetof(VM, top_live)`.

### <a name="val-vm_top_frame"></a>`VM_TOP_FRAME`

```sml
val VM_TOP_FRAME : int
```

[`VM_TOP_FRAME`](#val-vm_top_frame) is `offsetof(VM, top_frame)`.

### <a name="val-vm_func"></a>`VM_FUNC`

```sml
val VM_FUNC : int
```

[`VM_FUNC`](#val-vm_func) is `offsetof(VM, func)`.

### <a name="val-vm_jit_calls"></a>`VM_JIT_CALLS`

```sml
val VM_JIT_CALLS : int
```

[`VM_JIT_CALLS`](#val-vm_jit_calls) is `offsetof(VM, view.jit_calls)`.

### <a name="val-vm_handlers"></a>`VM_HANDLERS`

```sml
val VM_HANDLERS : int
```

[`VM_HANDLERS`](#val-vm_handlers) is `offsetof(VM, handlers)`.

### <a name="val-vm_handlers_cap"></a>`VM_HANDLERS_CAP`

```sml
val VM_HANDLERS_CAP : int
```

[`VM_HANDLERS_CAP`](#val-vm_handlers_cap) is `offsetof(VM, handlers_cap)`.

### <a name="val-vm_rets"></a>`VM_RETS`

```sml
val VM_RETS : int
```

[`VM_RETS`](#val-vm_rets) is `offsetof(VM, rets)`.

### <a name="val-vm_funcs"></a>`VM_FUNCS`

```sml
val VM_FUNCS : int
```

[`VM_FUNCS`](#val-vm_funcs) is `offsetof(VM, view.funcs)`.

### <a name="val-vm_ret_word"></a>`VM_RET_WORD`

```sml
val VM_RET_WORD : int
```

[`VM_RET_WORD`](#val-vm_ret_word) is `offsetof(VM, view.ret_word)`.

### <a name="val-vm_barrier_stub"></a>`VM_BARRIER_STUB`

```sml
val VM_BARRIER_STUB : int
```

[`VM_BARRIER_STUB`](#val-vm_barrier_stub) is `offsetof(VM, view.barrier_stub)`.

### <a name="val-vm_barrier_word"></a>`VM_BARRIER_WORD`

```sml
val VM_BARRIER_WORD : int
```

[`VM_BARRIER_WORD`](#val-vm_barrier_word) is `offsetof(VM, barrier_word)`.

### <a name="val-vm_shared"></a>`VM_SHARED`

```sml
val VM_SHARED : int
```

[`VM_SHARED`](#val-vm_shared) is `offsetof(VM, shared)`.

### <a name="val-vm_dbg"></a>`VM_DBG`

```sml
val VM_DBG : int
```

[`VM_DBG`](#val-vm_dbg) is `offsetof(VM, view.dbg)`.

### <a name="val-vm_raise_mark"></a>`VM_RAISE_MARK`

```sml
val VM_RAISE_MARK : int
```

[`VM_RAISE_MARK`](#val-vm_raise_mark) is `offsetof(VM, raise_mark)`.

### <a name="val-vm_thunks"></a>`VM_THUNKS`

```sml
val VM_THUNKS : int
```

[`VM_THUNKS`](#val-vm_thunks) is `offsetof(VM, view.thunks)`.

### <a name="val-shared_builtin_exns"></a>`SHARED_BUILTIN_EXNS`

```sml
val SHARED_BUILTIN_EXNS : int
```

[`SHARED_BUILTIN_EXNS`](#val-shared_builtin_exns) is `offsetof(VMShared, builtin_exns)`.

### <a name="val-shared_real_boxes"></a>`SHARED_REAL_BOXES`

```sml
val SHARED_REAL_BOXES : int
```

[`SHARED_REAL_BOXES`](#val-shared_real_boxes) is `offsetof(VMShared, real_boxes)`.

### <a name="val-shared_linked"></a>`SHARED_LINKED`

```sml
val SHARED_LINKED : int
```

[`SHARED_LINKED`](#val-shared_linked) is `offsetof(VMShared, linked)`.

### <a name="val-fiber_interrupt_mask"></a>`FIBER_INTERRUPT_MASK`

```sml
val FIBER_INTERRUPT_MASK : int
```

[`FIBER_INTERRUPT_MASK`](#val-fiber_interrupt_mask) is `offsetof(Fiber, interrupt_mask)`.

### <a name="val-fiber_pending"></a>`FIBER_PENDING`

```sml
val FIBER_PENDING : int
```

[`FIBER_PENDING`](#val-fiber_pending) is `offsetof(Fiber, pending)`.

### <a name="val-handler_size"></a>`HANDLER_SIZE`

```sml
val HANDLER_SIZE : int
```

[`HANDLER_SIZE`](#val-handler_size) is `sizeof(Handler)`.

### <a name="val-handler_pc"></a>`HANDLER_PC`

```sml
val HANDLER_PC : int
```

[`HANDLER_PC`](#val-handler_pc) is `offsetof(Handler, pc)`.

### <a name="val-handler_func"></a>`HANDLER_FUNC`

```sml
val HANDLER_FUNC : int
```

[`HANDLER_FUNC`](#val-handler_func) is `offsetof(Handler, func)`.

### <a name="val-handler_sp"></a>`HANDLER_SP`

```sml
val HANDLER_SP : int
```

[`HANDLER_SP`](#val-handler_sp) is `offsetof(Handler, sp)`.

### <a name="val-handler_fp"></a>`HANDLER_FP`

```sml
val HANDLER_FP : int
```

[`HANDLER_FP`](#val-handler_fp) is `offsetof(Handler, fp)`.

### <a name="val-handler_native"></a>`HANDLER_NATIVE`

```sml
val HANDLER_NATIVE : int
```

[`HANDLER_NATIVE`](#val-handler_native) is `offsetof(Handler, native)`.

### <a name="val-function_size"></a>`FUNCTION_SIZE`

```sml
val FUNCTION_SIZE : int
```

[`FUNCTION_SIZE`](#val-function_size) is `sizeof(Function)`.

### <a name="val-function_nlocals"></a>`FUNCTION_NLOCALS`

```sml
val FUNCTION_NLOCALS : int
```

[`FUNCTION_NLOCALS`](#val-function_nlocals) is `offsetof(Function, nlocals)`.

### <a name="val-frame_size"></a>`FRAME_SIZE`

```sml
val FRAME_SIZE : int
```

[`FRAME_SIZE`](#val-frame_size) is `sizeof(Frame)`.

### <a name="val-frame_func"></a>`FRAME_FUNC`

```sml
val FRAME_FUNC : int
```

[`FRAME_FUNC`](#val-frame_func) is `offsetof(Frame, func)`.

### <a name="val-frame_ret_pc"></a>`FRAME_RET_PC`

```sml
val FRAME_RET_PC : int
```

[`FRAME_RET_PC`](#val-frame_ret_pc) is `offsetof(Frame, ret_pc)`.

### <a name="val-frame_base"></a>`FRAME_BASE`

```sml
val FRAME_BASE : int
```

[`FRAME_BASE`](#val-frame_base) is `offsetof(Frame, base)`.

### <a name="val-frame_closure"></a>`FRAME_CLOSURE`

```sml
val FRAME_CLOSURE : int
```

[`FRAME_CLOSURE`](#val-frame_closure) is `offsetof(Frame, closure)`.

### <a name="val-obj_kind"></a>`OBJ_KIND`

```sml
val OBJ_KIND : int
```

[`OBJ_KIND`](#val-obj_kind) is `offsetof(Obj, kind)`.

### <a name="val-obj_contag"></a>`OBJ_CONTAG`

```sml
val OBJ_CONTAG : int
```

[`OBJ_CONTAG`](#val-obj_contag) is `offsetof(Obj, contag)`.

### <a name="val-obj_len"></a>`OBJ_LEN`

```sml
val OBJ_LEN : int
```

[`OBJ_LEN`](#val-obj_len) is `offsetof(Obj, len)`.

### <a name="val-obj_fields"></a>`OBJ_FIELDS`

```sml
val OBJ_FIELDS : int
```

[`OBJ_FIELDS`](#val-obj_fields) is `sizeof(Obj)`.

### <a name="val-chunk_dirty_at"></a>`CHUNK_DIRTY_AT`

```sml
val CHUNK_DIRTY_AT : int
```

[`CHUNK_DIRTY_AT`](#val-chunk_dirty_at) is `offsetof(Chunk, dirty_at)`.

### <a name="val-chunk_cards_at"></a>`CHUNK_CARDS_AT`

```sml
val CHUNK_CARDS_AT : int
```

[`CHUNK_CARDS_AT`](#val-chunk_cards_at) is `offsetof(Chunk, cards_at)`.

### <a name="val-chunk_dirty_any"></a>`CHUNK_DIRTY_ANY`

```sml
val CHUNK_DIRTY_ANY : int
```

[`CHUNK_DIRTY_ANY`](#val-chunk_dirty_any) is `offsetof(Chunk, dirty_any)`.

### <a name="val-value_size"></a>`VALUE_SIZE`

```sml
val VALUE_SIZE : int
```

[`VALUE_SIZE`](#val-value_size) is `sizeof(Value)`.

### <a name="val-t_unit"></a>`T_UNIT`

```sml
val T_UNIT : int
```

[`T_UNIT`](#val-t_unit) is [`T_UNIT`](#val-t_unit).

### <a name="val-t_int"></a>`T_INT`

```sml
val T_INT : int
```

[`T_INT`](#val-t_int) is [`T_INT`](#val-t_int).

### <a name="val-t_word"></a>`T_WORD`

```sml
val T_WORD : int
```

[`T_WORD`](#val-t_word) is [`T_WORD`](#val-t_word).

### <a name="val-t_real"></a>`T_REAL`

```sml
val T_REAL : int
```

[`T_REAL`](#val-t_real) is [`T_REAL`](#val-t_real).

### <a name="val-t_char"></a>`T_CHAR`

```sml
val T_CHAR : int
```

[`T_CHAR`](#val-t_char) is [`T_CHAR`](#val-t_char).

### <a name="val-t_con0"></a>`T_CON0`

```sml
val T_CON0 : int
```

[`T_CON0`](#val-t_con0) is [`T_CON0`](#val-t_con0).

### <a name="val-t_ptr"></a>`T_PTR`

```sml
val T_PTR : int
```

[`T_PTR`](#val-t_ptr) is [`T_PTR`](#val-t_ptr).

### <a name="val-k_tuple"></a>`K_TUPLE`

```sml
val K_TUPLE : int
```

[`K_TUPLE`](#val-k_tuple) is [`K_TUPLE`](#val-k_tuple).

### <a name="val-k_con"></a>`K_CON`

```sml
val K_CON : int
```

[`K_CON`](#val-k_con) is [`K_CON`](#val-k_con).

### <a name="val-k_closure"></a>`K_CLOSURE`

```sml
val K_CLOSURE : int
```

[`K_CLOSURE`](#val-k_closure) is [`K_CLOSURE`](#val-k_closure).

### <a name="val-k_string"></a>`K_STRING`

```sml
val K_STRING : int
```

[`K_STRING`](#val-k_string) is [`K_STRING`](#val-k_string).

### <a name="val-k_ref"></a>`K_REF`

```sml
val K_REF : int
```

[`K_REF`](#val-k_ref) is [`K_REF`](#val-k_ref).

### <a name="val-k_array"></a>`K_ARRAY`

```sml
val K_ARRAY : int
```

[`K_ARRAY`](#val-k_array) is [`K_ARRAY`](#val-k_array).

### <a name="val-k_exn"></a>`K_EXN`

```sml
val K_EXN : int
```

[`K_EXN`](#val-k_exn) is [`K_EXN`](#val-k_exn).

### <a name="val-k_exncon"></a>`K_EXNCON`

```sml
val K_EXNCON : int
```

[`K_EXNCON`](#val-k_exncon) is [`K_EXNCON`](#val-k_exncon).

### <a name="val-k_real"></a>`K_REAL`

```sml
val K_REAL : int
```

[`K_REAL`](#val-k_real) is [`K_REAL`](#val-k_real).

### <a name="val-k_box"></a>`K_BOX`

```sml
val K_BOX : int
```

[`K_BOX`](#val-k_box) is [`K_BOX`](#val-k_box).

### <a name="val-k_bytes"></a>`K_BYTES`

```sml
val K_BYTES : int
```

[`K_BYTES`](#val-k_bytes) is [`K_BYTES`](#val-k_bytes).

### <a name="val-k_reals"></a>`K_REALS`

```sml
val K_REALS : int
```

[`K_REALS`](#val-k_reals) is [`K_REALS`](#val-k_reals).

### <a name="val-k_thunk"></a>`K_THUNK`

```sml
val K_THUNK : int
```

[`K_THUNK`](#val-k_thunk) is [`K_THUNK`](#val-k_thunk).

### <a name="val-k_ind"></a>`K_IND`

```sml
val K_IND : int
```

[`K_IND`](#val-k_ind) is [`K_IND`](#val-k_ind).

### <a name="val-thunk_selector"></a>`THUNK_SELECTOR`

```sml
val THUNK_SELECTOR : int
```

[`THUNK_SELECTOR`](#val-thunk_selector) is [`THUNK_SELECTOR`](#val-thunk_selector).

## The layout of runtime/register/jit/native\_layout.h

### <a name="val-int64"></a>`INT64`

```sml
val INT64 : int
```

[`INT64`](#val-int64) is `NATIVE_INT64`.

### <a name="val-real_boxed"></a>`REAL_BOXED`

```sml
val REAL_BOXED : int
```

[`REAL_BOXED`](#val-real_boxed) is `NATIVE_REAL_BOXED`.

### <a name="val-gc_bits"></a>`GC_BITS`

```sml
val GC_BITS : int
```

[`GC_BITS`](#val-gc_bits) is `NATIVE_GC_BITS`.

### <a name="val-barrier_cards"></a>`BARRIER_CARDS`

```sml
val BARRIER_CARDS : int
```

[`BARRIER_CARDS`](#val-barrier_cards) is `NATIVE_BARRIER_CARDS`.

### <a name="val-reg_header"></a>`REG_HEADER`

```sml
val REG_HEADER : int
```

[`REG_HEADER`](#val-reg_header) is [`REG_HEADER`](#val-reg_header).

### <a name="val-reg_pap"></a>`REG_PAP`

```sml
val REG_PAP : int
```

[`REG_PAP`](#val-reg_pap) is [`REG_PAP`](#val-reg_pap).

### <a name="val-native_slack"></a>`NATIVE_SLACK`

```sml
val NATIVE_SLACK : int
```

[`NATIVE_SLACK`](#val-native_slack) is [`NATIVE_SLACK`](#val-native_slack).

### <a name="val-native_fiber_slack"></a>`NATIVE_FIBER_SLACK`

```sml
val NATIVE_FIBER_SLACK : int
```

[`NATIVE_FIBER_SLACK`](#val-native_fiber_slack) is [`NATIVE_FIBER_SLACK`](#val-native_fiber_slack).

### <a name="val-thunks_owned"></a>`THUNKS_OWNED`

```sml
val THUNKS_OWNED : int
```

[`THUNKS_OWNED`](#val-thunks_owned) is [`THUNKS_OWNED`](#val-thunks_owned).

### <a name="val-chunk_size"></a>`CHUNK_SIZE`

```sml
val CHUNK_SIZE : int
```

[`CHUNK_SIZE`](#val-chunk_size) is [`CHUNK_SIZE`](#val-chunk_size).

### <a name="val-gc_card_shift"></a>`GC_CARD_SHIFT`

```sml
val GC_CARD_SHIFT : int
```

[`GC_CARD_SHIFT`](#val-gc_card_shift) is [`GC_CARD_SHIFT`](#val-gc_card_shift).

### <a name="val-gc_block_shift"></a>`GC_BLOCK_SHIFT`

```sml
val GC_BLOCK_SHIFT : int
```

[`GC_BLOCK_SHIFT`](#val-gc_block_shift) is [`GC_BLOCK_SHIFT`](#val-gc_block_shift).

### <a name="val-real_box_zero"></a>`REAL_BOX_ZERO`

```sml
val REAL_BOX_ZERO : int
```

[`REAL_BOX_ZERO`](#val-real_box_zero) is [`REAL_BOX_ZERO`](#val-real_box_zero).

### <a name="val-real_rot_shift"></a>`REAL_ROT_SHIFT`

```sml
val REAL_ROT_SHIFT : int
```

[`REAL_ROT_SHIFT`](#val-real_rot_shift) is `61`.

### <a name="val-payload_align"></a>`PAYLOAD_ALIGN`

```sml
val PAYLOAD_ALIGN : int
```

[`PAYLOAD_ALIGN`](#val-payload_align) is [`PAYLOAD_ALIGN`](#val-payload_align).

### <a name="val-payload_min"></a>`PAYLOAD_MIN`

```sml
val PAYLOAD_MIN : int
```

[`PAYLOAD_MIN`](#val-payload_min) is [`PAYLOAD_MIN`](#val-payload_min).

### <a name="val-closure_nary0"></a>`CLOSURE_NARY0`

```sml
val CLOSURE_NARY0 : int
```

[`CLOSURE_NARY0`](#val-closure_nary0) is `CLOSURE_NARY(0)`.

### <a name="val-vm_rets_n"></a>`VM_RETS_N`

```sml
val VM_RETS_N : int
```

[`VM_RETS_N`](#val-vm_rets_n) is [`VM_RETS`](#val-vm_rets).

### <a name="val-prim_count"></a>`PRIM_COUNT`

```sml
val PRIM_COUNT : int
```

[`PRIM_COUNT`](#val-prim_count) is `PRIM__COUNT`.

---

<sub>Generated by runedoc from lib/native/native\_layout.sml; do not edit.</sub>

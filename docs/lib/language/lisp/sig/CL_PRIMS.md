# signature CL_PRIMS

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **CL_PRIMS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/language/lisp/runtime/cl\_prims\_sig.sml](../../../../../lib/language/lisp/runtime/cl_prims_sig.sml) |

## Synopsis

```sml
signature CL_PRIMS
structure ClPrims :> CL_PRIMS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ClPrims`](../str/ClPrims.md) | Shared Common Lisp primitive table and direct execution ([`CL_PRIMS`](CL_PRIMS.md)). | [lib/language/lisp/runtime/cl\_prims.sml](../../../../../lib/language/lisp/runtime/cl_prims.sml) |

Shared Common Lisp primitive table and direct-style execution for [`ClSupport`](../str/ClSupport.md)
and `ClEvalBridge` (docs/plans/language/lisp.md, M7, M10).

## Interface

<pre>
signature CL_PRIMS =
sig
  val <a href="#val-hasprim">hasPrim</a> : string -&gt; bool
  val <a href="#val-primnames">primNames</a> : unit -&gt; string list
  val <a href="#val-callprim">callPrim</a> : string * ClVal.cl_val list -&gt; ClVal.cl_val
  val <a href="#val-numerrtocondition">numErrToCondition</a> : string * ClNum.num_err * string -&gt; 'a
  val <a href="#val-registerruntimemacro">registerRuntimeMacro</a> : ClSym.sym * ClVal.cl_val -&gt; unit
  val <a href="#val-unregisterruntimemacro">unregisterRuntimeMacro</a> : ClSym.sym -&gt; unit
  val <a href="#val-lookupruntimemacro">lookupRuntimeMacro</a> : ClSym.sym -&gt; ClVal.cl_val option
  val <a href="#val-registerruntimeinline">registerRuntimeInline</a> : string * bool -&gt; unit
  val <a href="#val-lookupruntimeinline">lookupRuntimeInline</a> : string -&gt; bool option
  val <a href="#val-setruntimeinlinehook">setRuntimeInlineHook</a> : (string * bool -&gt; unit) option -&gt; unit
  val <a href="#val-setruntimemacrohooks">setRuntimeMacroHooks</a> : {
    <a href="#fld-setruntimemacrohooks.hasmacro">hasMacro</a> : ClSym.sym -&gt; bool,
    <a href="#fld-setruntimemacrohooks.undefmacro">undefMacro</a> : ClSym.sym -&gt; unit
  } option -&gt; unit
  val <a href="#val-parsetypespec">parseTypeSpec</a> : string -&gt; ClVal.cl_val
end
</pre>

### <a name="val-hasprim"></a>`hasPrim`

```sml
val hasPrim : string -> bool
```

`hasPrim name` returns `true` iff `name` is registered in the shared primitive table.

### <a name="val-primnames"></a>`primNames`

```sml
val primNames : unit -> string list
```

`primNames ()` returns all registered primitive names in sorted order.

### <a name="val-callprim"></a>`callPrim`

```sml
val callPrim : string * ClVal.cl_val list -> ClVal.cl_val
```

`callPrim (name, args)` executes primitive `name` on `args` in direct style.

Updates [`ClControl.mvCount`](../sig/CL_CONTROL.md#val-mvcount) / [`ClControl.mvBuf`](../sig/CL_CONTROL.md#val-mvbuf) for multi-value primitives
and signals Common Lisp conditions via [`ClControl.error`](../sig/CL_CONTROL.md#val-error) on errors.

### <a name="val-numerrtocondition"></a>`numErrToCondition`

```sml
val numErrToCondition : string * ClNum.num_err * string -> 'a
```

`numErrToCondition (opName, err, msg)` signals the ANSI condition matching `err`.

### <a name="val-registerruntimemacro"></a>`registerRuntimeMacro`

```sml
val registerRuntimeMacro : ClSym.sym * ClVal.cl_val -> unit
```

`registerRuntimeMacro (sym, fnVal)` records compiled macro transformer
`fnVal` for `sym` in the shared runtime macro registry.

### <a name="val-unregisterruntimemacro"></a>`unregisterRuntimeMacro`

```sml
val unregisterRuntimeMacro : ClSym.sym -> unit
```

`unregisterRuntimeMacro sym` removes any runtime macro transformer
registered for `sym`.

### <a name="val-lookupruntimemacro"></a>`lookupRuntimeMacro`

```sml
val lookupRuntimeMacro : ClSym.sym -> ClVal.cl_val option
```

`lookupRuntimeMacro sym` returns the compiled macro transformer for `sym`
if registered, or `NONE`.

### <a name="val-registerruntimeinline"></a>`registerRuntimeInline`

```sml
val registerRuntimeInline : string * bool -> unit
```

`registerRuntimeInline (fnKey, isInline)` records a global `inline`
or `notinline` declaration for canonical key `fnKey`.

`true` records `inline`; `false` records `notinline` in the runtime table.

### <a name="val-lookupruntimeinline"></a>`lookupRuntimeInline`

```sml
val lookupRuntimeInline : string -> bool option
```

`lookupRuntimeInline fnKey` returns `SOME true` (`inline`), `SOME false`
(`notinline`), or `NONE` (default) for canonical function key `fnKey`.

### <a name="val-setruntimeinlinehook"></a>`setRuntimeInlineHook`

```sml
val setRuntimeInlineHook : (string * bool -> unit) option -> unit
```

`setRuntimeInlineHook hookOpt` installs a notification callback invoked
whenever [`registerRuntimeInline`](#val-registerruntimeinline) updates the runtime inline table.

### <a name="val-setruntimemacrohooks"></a>`setRuntimeMacroHooks`

```sml
val setRuntimeMacroHooks : {
  hasMacro : ClSym.sym -> bool,
  undefMacro : ClSym.sym -> unit
} option -> unit
```

`setRuntimeMacroHooks hooksOpt` installs runtime callbacks synchronized
with the expander's global macro table for `$fboundp` and `$fmakunbound`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setruntimemacrohooks.hasmacro"></a>`hasMacro` | `ClSym.sym -> bool` |  |
| <a name="fld-setruntimemacrohooks.undefmacro"></a>`undefMacro` | `ClSym.sym -> unit` |  |

### <a name="val-parsetypespec"></a>`parseTypeSpec`

```sml
val parseTypeSpec : string -> ClVal.cl_val
```

`parseTypeSpec spec` converts a CL type specifier string (atom or parenthesized
compound specifier) into its runtime [`ClVal.cl_val`](../sig/CL_VAL.md#type-cl_val) representation.

---

<sub>Generated by runedoc from lib/language/lisp/runtime/cl\_prims\_sig.sml; do not edit.</sub>

# signature CL_PRIMS

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **CL_PRIMS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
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
  val <a href="#val-subsyssetf">subsysSetf</a> : int
  val <a href="#val-subsyspathnames">subsysPathnames</a> : int
  val <a href="#val-subsysclos">subsysClos</a> : int
  val <a href="#val-subsysconditions">subsysConditions</a> : int
  val <a href="#val-subsysxppprint">subsysXpPprint</a> : int
  val <a href="#val-subsysformat">subsysFormat</a> : int
  val <a href="#val-subsysmop">subsysMop</a> : int
  val <a href="#val-subsysgray">subsysGray</a> : int
  val <a href="#val-subsysextseq">subsysExtSeq</a> : int
  val <a href="#val-subsyscount">subsysCount</a> : int
  val <a href="#val-registersubsys">registerSubsys</a> : int * ClVal.cl_val -&gt; unit
  val <a href="#val-resetsubsystems">resetSubsystems</a> : unit -&gt; unit
  val <a href="#val-ensuresubsys">ensureSubsys</a> : int -&gt; unit
  val <a href="#val-ensuresubsystems">ensureSubsystems</a> : int -&gt; unit
  val <a href="#val-ensureallsubsystems">ensureAllSubsystems</a> : unit -&gt; unit
  val <a href="#val-ensuresubsysforsym">ensureSubsysForSym</a> : ClSym.sym -&gt; bool
  val <a href="#val-funguardref">funGuardRef</a> : ClSym.sym -&gt; bool ref
  val <a href="#val-setffunguardref">setfFunGuardRef</a> : ClSym.sym -&gt; bool ref
  val <a href="#val-notefundefun">noteFunDefun</a> : bool * ClSym.sym -&gt; unit
  val <a href="#val-notefunmutated">noteFunMutated</a> : bool * ClSym.sym -&gt; unit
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

### <a name="val-subsyssetf"></a>`subsysSetf`

```sml
val subsysSetf : int
```

Subsystem ID for lazy `setf` expander registration.

### <a name="val-subsyspathnames"></a>`subsysPathnames`

```sml
val subsysPathnames : int
```

Subsystem ID for lazy native pathname probing and defaults.

### <a name="val-subsysclos"></a>`subsysClos`

```sml
val subsysClos : int
```

Subsystem ID for lazy CLOS bootstrap and protocol generic functions.

### <a name="val-subsysconditions"></a>`subsysConditions`

```sml
val subsysConditions : int
```

Subsystem ID for lazy ANSI condition hierarchy and handlers.

### <a name="val-subsysxppprint"></a>`subsysXpPprint`

```sml
val subsysXpPprint : int
```

Subsystem ID for lazy XP pretty-printer dispatch tables.

### <a name="val-subsysformat"></a>`subsysFormat`

```sml
val subsysFormat : int
```

Subsystem ID for lazy `FORMAT` directive and parse caches.

### <a name="val-subsysmop"></a>`subsysMop`

```sml
val subsysMop : int
```

Subsystem ID for lazy CLOS MOP extension tables and GFs.

### <a name="val-subsysgray"></a>`subsysGray`

```sml
val subsysGray : int
```

Subsystem ID for lazy Gray streams classes and GFs.

### <a name="val-subsysextseq"></a>`subsysExtSeq`

```sml
val subsysExtSeq : int
```

Subsystem ID for lazy extensible sequences.

### <a name="val-subsyscount"></a>`subsysCount`

```sml
val subsysCount : int
```

Total number of lazy subsystem slots (`9`).

### <a name="val-registersubsys"></a>`registerSubsys`

```sml
val registerSubsys : int * ClVal.cl_val -> unit
```

`registerSubsys (id, fnVal)` records lazy initializer closure `fnVal` for
subsystem `id` (`0 <= id < subsysCount`).

### <a name="val-resetsubsystems"></a>`resetSubsystems`

```sml
val resetSubsystems : unit -> unit
```

`resetSubsystems ()` clears registered subsystem thunks, initialization
states, and lazy symbol tombstones on runtime reset.

### <a name="val-ensuresubsys"></a>`ensureSubsys`

```sml
val ensureSubsys : int -> unit
```

`ensureSubsys id` runs subsystem `id` and its dependencies once if
registered and still uninitialized.

### <a name="val-ensuresubsystems"></a>`ensureSubsystems`

```sml
val ensureSubsystems : int -> unit
```

`ensureSubsystems mask` initializes all registered subsystems selected by
`mask` bits (plus dependencies) in canonical ID order.

### <a name="val-ensureallsubsystems"></a>`ensureAllSubsystems`

```sml
val ensureAllSubsystems : unit -> unit
```

`ensureAllSubsystems ()` initializes all registered subsystems in canonical
ID order.

### <a name="val-ensuresubsysforsym"></a>`ensureSubsysForSym`

```sml
val ensureSubsysForSym : ClSym.sym -> bool
```

`ensureSubsysForSym s` initializes any registered subsystem owning `s`,
returning `true` iff an initialization ran.

### <a name="val-funguardref"></a>`funGuardRef`

```sml
val funGuardRef : ClSym.sym -> bool ref
```

`funGuardRef s` returns the shared validity ref guarding direct calls to
non-redefined `defun` target `s`.

### <a name="val-setffunguardref"></a>`setfFunGuardRef`

```sml
val setfFunGuardRef : ClSym.sym -> bool ref
```

`setfFunGuardRef s` returns the shared validity ref guarding direct calls to
non-redefined `(setf s)` target `s`.

### <a name="val-notefundefun"></a>`noteFunDefun`

```sml
val noteFunDefun : bool * ClSym.sym -> unit
```

`noteFunDefun (isSetf, s)` advances `s`'s `defun` guard state (`true` on
first `defun`, `false` once redefined).

### <a name="val-notefunmutated"></a>`noteFunMutated`

```sml
val noteFunMutated : bool * ClSym.sym -> unit
```

`noteFunMutated (isSetf, s)` marks `s`'s direct-call guard invalid (`false`)
after `(setf fdefinition)`, `fmakunbound`, macro, or eval rebinding.

---

<sub>Generated by runedoc from lib/language/lisp/runtime/cl\_prims\_sig.sml; do not edit.</sub>

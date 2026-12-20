# signature SCM_EXPAND

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **SCM_EXPAND**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/language/scheme/expand/scm\_expand\_sig.sml](../../../../../lib/language/scheme/expand/scm_expand_sig.sml) |

## Synopsis

```sml
signature SCM_EXPAND
structure ScmExpand :> SCM_EXPAND
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ScmExpand`](../str/ScmExpand.md) |  | [lib/language/scheme/expand/scm\_expand.sml](../../../../../lib/language/scheme/expand/scm_expand.sml) |

Flatt sets-of-scopes hygienic macro expander interface
(docs/plans/language/scheme.md, D5, D6, and M5).

Supports R4RS (`--ext=r4rs-macros`), R5RS, and R7RS-small `syntax-rules`
(including custom ellipsis, `_` wildcard, and `syntax-error`), and full R6RS
`syntax-case` (`syntax`, `quasisyntax`, `unsyntax`, `unsyntax-splicing`,
`with-syntax`, `datum->syntax`, `syntax->datum`, `bound-identifier=?`,
`free-identifier=?`, `generate-temporaries`, `identifier-syntax`,
`make-variable-transformer`, `syntax-violation`), with phase-indexed
binding tables, explicit/implicit phasing, internal definition splicing with
use-site scopes, expand-time [`ScmInterp`](../str/ScmInterp.md) execution guarded against `call/cc`
escape, single-step [`expand1`](#val-expand1), and export metadata for `ScmIface`.

## Contents

[Exceptions and diagnostics](#exceptions-and-diagnostics) &middot;
[Export metadata for separate compilation (\`ScmIface\`)](#export-metadata-for-separate-compilation-scmiface) &middot;
[Expansion environments and results](#expansion-environments-and-results) &middot;
[Expansion entry points](#expansion-entry-points)

## Interface

<pre>
signature SCM_EXPAND =
sig
  exception <a href="#exn-expanderror">ExpandError</a> of ScmSource.span * string
  val <a href="#val-formaterror">formatError</a> : ScmSource.span * string -&gt; string
  datatype <a href="#type-exported_target">exported_target</a> =
      <a href="#con-expglobal">ExpGlobal</a> of ScmCore.lib_ref * int * string
    | <a href="#con-expprim">ExpPrim</a> of string * ScmCore.prim_arity
    | <a href="#con-expcore">ExpCore</a> of string
    | <a href="#con-expmacro">ExpMacro</a> of {
        <a href="#fld-expmacro.id">id</a> : int,
        <a href="#fld-expmacro.isvartrans">isVarTrans</a> : bool,
        <a href="#fld-expmacro.transformer">transformer</a> : ScmCore.program,
        <a href="#fld-expmacro.scopesused">scopesUsed</a> : ScmScopes.t list
      }
  type <a href="#type-exported_binding">exported_binding</a> = {
    <a href="#fld-exported_binding.name">name</a> : string,
    <a href="#fld-exported_binding.phase">phase</a> : int,
    <a href="#fld-exported_binding.scopes">scopes</a> : ScmScopes.t,
    <a href="#fld-exported_binding.target">target</a> : exported_target
  }
  type <a href="#type-env">env</a>
  type <a href="#type-expand_result">expand_result</a> = {
    <a href="#fld-expand_result.program">program</a> : ScmCore.program,
    <a href="#fld-expand_result.exports">exports</a> : exported_binding list,
    <a href="#fld-expand_result.env">env</a> : env,
    <a href="#fld-expand_result.maxstamp">maxStamp</a> : int,
    <a href="#fld-expand_result.maxlamid">maxLamId</a> : int
  }
  val <a href="#val-emptyenv">emptyEnv</a> : ScmDialect.config -&gt; env
  val <a href="#val-initialenv">initialEnv</a> : ScmDialect.config -&gt; env
  val <a href="#val-r6rsbaseonlyenv">r6rsBaseOnlyEnv</a> : ScmDialect.phasing -&gt; env
  val <a href="#val-r6rscoreexports">r6rsCoreExports</a> : unit -&gt; exported_binding list
  val <a href="#val-r6rssyntaxcaseexports">r6rsSyntaxCaseExports</a> : unit -&gt; exported_binding list
  val <a href="#val-importbindings">importBindings</a> : env * exported_binding list * int -&gt; env
  val <a href="#val-bindglobal">bindGlobal</a> : env * string * int * ScmScopes.t * ScmCore.lib_ref * int -&gt; env
  val <a href="#val-exportbindings">exportBindings</a> : env * string list -&gt; exported_binding list
  val <a href="#val-shiftexports">shiftExports</a> : exported_binding list * int -&gt; exported_binding list
  val <a href="#val-maxscope">maxScope</a> : env -&gt; ScmScopes.scope
  val <a href="#val-freeidentifiereq">freeIdentifierEq</a> : env * int * ScmSyntaxObj.stx * ScmSyntaxObj.stx -&gt; bool
  val <a href="#val-sethaslibraryhook">setHasLibraryHook</a> : (string list -&gt; bool) -&gt; unit
  val <a href="#val-expand">expand</a> : env * ScmSyntaxObj.stx list -&gt; expand_result
  val <a href="#val-expandone">expandOne</a> : env * ScmSyntaxObj.stx -&gt; ScmCore.core_exp * env
  val <a href="#val-expand1">expand1</a> : env * ScmSyntaxObj.stx -&gt; ScmSyntaxObj.stx * bool
  val <a href="#val-expandtosyntax">expandToSyntax</a> : env * ScmSyntaxObj.stx -&gt; ScmSyntaxObj.stx
  val <a href="#val-expanddatum">expandDatum</a> : ScmDialect.config * ScmDatum.spanned list -&gt; expand_result
  val <a href="#val-expandsource">expandSource</a> : ScmDialect.config * string * string -&gt; expand_result
end
</pre>

## Exceptions and diagnostics

### <a name="exn-expanderror"></a>`ExpandError`

```sml
exception ExpandError of ScmSource.span * string
```

Raised on hygiene, phasing, pattern, template, or syntax errors during expansion.

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : ScmSource.span * string -> string
```

`formatError (sp, msg)` formats an expansion error as `FILE:LINE:COL: syntax error: MSG`.

## Export metadata for separate compilation (\`ScmIface\`)

### <a name="type-exported_target"></a>`exported_target`

```sml
datatype exported_target =
    ExpGlobal of ScmCore.lib_ref * int * string
  | ExpPrim of string * ScmCore.prim_arity
  | ExpCore of string
  | ExpMacro of {
      id : int,
      isVarTrans : bool,
      transformer : ScmCore.program,
      scopesUsed : ScmScopes.t list
    }
```

Target denoted by an exported binding at a given phase and scope set.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-expglobal"></a>`ExpGlobal` | `ScmCore.lib_ref * int * string` | runtime library global `(lib, slot, origName)` |
| <a name="con-expprim"></a>`ExpPrim` | `string * ScmCore.prim_arity` | inline [`ScmCore.PrimOp`](../sig/SCM_CORE.md#con-primop) primitive |
| <a name="con-expcore"></a>`ExpCore` | `string` | built-in core syntactic keyword |
| <a name="con-expmacro"></a>`ExpMacro` | `{ id : int, isVarTrans : bool, transformer : ScmCore.program, scopesUsed : ScmScopes.t list }` | compiled hygienic syntax transformer |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-expmacro.id"></a>`id` | `int` | Unique transformer identifier. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-expmacro.isvartrans"></a>`isVarTrans` | `bool` | Whether the transformer is a variable transformer. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-expmacro.transformer"></a>`transformer` | `ScmCore.program` | Compiled transformer program. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-expmacro.scopesused"></a>`scopesUsed` | `ScmScopes.t list` | Scope sets referenced by the transformer. |

### <a name="type-exported_binding"></a>`exported_binding`

```sml
type exported_binding = {
  name : string,
  phase : int,
  scopes : ScmScopes.t,
  target : exported_target
}
```

Single phase-indexed export row serialized in `ScmIface` (M24).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exported_binding.name"></a>`name` | `string` |  |
| <a name="fld-exported_binding.phase"></a>`phase` | `int` |  |
| <a name="fld-exported_binding.scopes"></a>`scopes` | `ScmScopes.t` |  |
| <a name="fld-exported_binding.target"></a>`target` | `exported_target` |  |

## Expansion environments and results

### <a name="type-env"></a>`env`

```sml
type env
```

Mutable/persistent expander environment holding phase-indexed bindings,
dialect configuration, scope/stamp generators, and expand-time [`ScmInterp`](../str/ScmInterp.md) state.

### <a name="type-expand_result"></a>`expand_result`

```sml
type expand_result = {
  program : ScmCore.program,
  exports : exported_binding list,
  env : env,
  maxStamp : int,
  maxLamId : int
}
```

Output of expanding a sequence of top-level forms or a program.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-expand_result.program"></a>`program` | `ScmCore.program` |  |
| <a name="fld-expand_result.exports"></a>`exports` | `exported_binding list` |  |
| <a name="fld-expand_result.env"></a>`env` | `env` |  |
| <a name="fld-expand_result.maxstamp"></a>`maxStamp` | `int` |  |
| <a name="fld-expand_result.maxlamid"></a>`maxLamId` | `int` |  |

### <a name="val-emptyenv"></a>`emptyEnv`

```sml
val emptyEnv : ScmDialect.config -> env
```

`emptyEnv cfg` creates a minimal expander environment with no user or
standard bindings (for building custom library environments).

### <a name="val-initialenv"></a>`initialEnv`

```sml
val initialEnv : ScmDialect.config -> env
```

`initialEnv cfg` creates the standard top-level expander environment for
dialect configuration `cfg`.

### <a name="val-r6rsbaseonlyenv"></a>`r6rsBaseOnlyEnv`

```sml
val r6rsBaseOnlyEnv : ScmDialect.phasing -> env
```

`r6rsBaseOnlyEnv phasing` creates an R6RS `(rnrs base)` environment.

Includes phase-0 runtime forms and phase-1 `syntax-rules` and
`identifier-syntax` for testing explicit vs. implicit phasing.

### <a name="val-r6rscoreexports"></a>`r6rsCoreExports`

```sml
val r6rsCoreExports : unit -> exported_binding list
```

`r6rsCoreExports ()` returns export rows for `(rnrs base)` runtime forms
at phase 0 (useful for explicit `(for ... expand)` and `(meta -1)` tests).

### <a name="val-r6rssyntaxcaseexports"></a>`r6rsSyntaxCaseExports`

```sml
val r6rsSyntaxCaseExports : unit -> exported_binding list
```

`r6rsSyntaxCaseExports ()` returns export rows for `(rnrs syntax-case)`
at phase 0 (shifted by `+1` when imported `(for (rnrs syntax-case) expand)`).

### <a name="val-importbindings"></a>`importBindings`

```sml
val importBindings : env * exported_binding list * int -> env
```

`importBindings (e, bs, phaseShift)` returns an environment extending `e`
with exported bindings `bs` shifted by `phaseShift` phases.

### <a name="val-bindglobal"></a>`bindGlobal`

```sml
val bindGlobal : env * string * int * ScmScopes.t * ScmCore.lib_ref * int -> env
```

`bindGlobal (e, name, phase, scopes, lib, slot)` binds `name` at `(phase, scopes)`
to runtime global `(lib, slot)`.

### <a name="val-exportbindings"></a>`exportBindings`

```sml
val exportBindings : env * string list -> exported_binding list
```

`exportBindings (e, names)` extracts phase-indexed export metadata for `names`
visible in `e`.

### <a name="val-shiftexports"></a>`shiftExports`

```sml
val shiftExports : exported_binding list * int -> exported_binding list
```

`shiftExports (bs, scopeDelta)` shifts all scope identifiers in `bs` by
`scopeDelta` to avoid cross-unit scope collisions on import.

### <a name="val-maxscope"></a>`maxScope`

```sml
val maxScope : env -> ScmScopes.scope
```

`maxScope e` returns the highest scope identifier allocated or imported in `e`.

### <a name="val-freeidentifiereq"></a>`freeIdentifierEq`

```sml
val freeIdentifierEq : env * int * ScmSyntaxObj.stx * ScmSyntaxObj.stx -> bool
```

`freeIdentifierEq (e, phase, a, b)` tests R6RS `free-identifier=?` at
`phase` in environment `e`.

## Expansion entry points

### <a name="val-sethaslibraryhook"></a>`setHasLibraryHook`

```sml
val setHasLibraryHook : (string list -> bool) -> unit
```

`setHasLibraryHook f` registers the `(library ...)` predicate for `cond-expand`.

Defaults to returning `false`; [`ScmLibrary`](../str/ScmLibrary.md) sets this to query built-in,
already-loaded, and discoverable `.sld`/`.sls` libraries.

### <a name="val-expand"></a>`expand`

```sml
val expand : env * ScmSyntaxObj.stx list -> expand_result
```

`expand (e, forms)` expands top-level syntax forms `forms` in `e` into a
validated [`ScmCore.program`](../sig/SCM_CORE.md#type-program) and export metadata.

**Raises** [`ExpandError`](#exn-expanderror) on syntax, hygiene, phasing, or transformer errors.

### <a name="val-expandone"></a>`expandOne`

```sml
val expandOne : env * ScmSyntaxObj.stx -> ScmCore.core_exp * env
```

`expandOne (e, form)` expands a single syntax form `form` to a [`ScmCore.core_exp`](../sig/SCM_CORE.md#type-core_exp)
and updated environment `e'`.

**Raises** [`ExpandError`](#exn-expanderror) on syntax, hygiene, phasing, or transformer errors.

### <a name="val-expand1"></a>`expand1`

```sml
val expand1 : env * ScmSyntaxObj.stx -> ScmSyntaxObj.stx * bool
```

`expand1 (e, form)` performs a single outermost macro or derived-form
expansion step for REPL `,expand1`, returning `(form', didExpand)`.

**Raises** [`ExpandError`](#exn-expanderror) on malformed macro syntax or transformer failure.

### <a name="val-expandtosyntax"></a>`expandToSyntax`

```sml
val expandToSyntax : env * ScmSyntaxObj.stx -> ScmSyntaxObj.stx
```

`expandToSyntax (e, form)` fully macro-expands `form` to core Scheme syntax
forms for REPL `,expand` and [`ScmExpandLint`](../str/ScmExpandLint.md).

**Raises** [`ExpandError`](#exn-expanderror) on syntax, hygiene, phasing, or transformer errors.

### <a name="val-expanddatum"></a>`expandDatum`

```sml
val expandDatum : ScmDialect.config * ScmDatum.spanned list -> expand_result
```

`expandDatum (cfg, spannedList)` wraps `spannedList` as syntax objects and
expands them in `initialEnv cfg`.

**Raises** [`ExpandError`](#exn-expanderror) on syntax, hygiene, phasing, or transformer errors.

### <a name="val-expandsource"></a>`expandSource`

```sml
val expandSource : ScmDialect.config * string * string -> expand_result
```

`expandSource (cfg, file, src)` reads UTF-8 Scheme source `src` under `cfg`
and expands it into [`expand_result`](#type-expand_result).

**Raises** [`ScmReader.ReadError`](../sig/SCM_READER.md#exn-readerror) or [`ExpandError`](#exn-expanderror).

---

<sub>Generated by runedoc from lib/language/scheme/expand/scm\_expand\_sig.sml; do not edit.</sub>

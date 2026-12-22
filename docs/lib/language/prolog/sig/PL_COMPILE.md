# signature PL_COMPILE

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Compiler and languages &rsaquo; **PL_COMPILE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/language/prolog/compile/compile\_sig.sml](../../../../../lib/language/prolog/compile/compile_sig.sml) |

## Synopsis

```sml
signature PL_COMPILE
structure PlCompile :> PL_COMPILE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PlCompile`](../str/PlCompile.md) | Clause compiler from resolved Prolog modules to WAM-lite IR (compile\_sig.sml; docs/plans/language/prolog.md, D2, D4, and M9a). | [lib/language/prolog/compile/compile.sml](../../../../../lib/language/prolog/compile/compile.sml) |

Clause compiler from resolved Prolog modules to WAM-lite IR
(docs/plans/language/prolog.md, D2, D4, and M9a).

Compiles a [`PlModule.resolved_program`](../sig/PL_MODULE.md#type-resolved_program) (or raw Prolog source text through
parsing, module resolution, DCG, tabling, and CHR expansion) into a
[`WamLint`](../str/WamLint.md)\-valid [`Wam.program`](../sig/WAM.md#type-program) with pre-interned atom and functor tables,
first-argument indexing, ISO cut levels, control constructs, dynamic
predicate hooks, determinism and shift-freedom analyses, optional
`DirectCall` specialization, and source span annotations.

## Contents

[Errors and configuration](#errors-and-configuration) &middot;
[Entry points](#entry-points)

## Interface

<pre>
signature PL_COMPILE =
sig
  exception <a href="#exn-compileerror">CompileError</a> of {<a href="#fld-compileerror.span">span</a> : PlSource.span, <a href="#fld-compileerror.kind">kind</a> : string, <a href="#fld-compileerror.message">message</a> : string}
  datatype <a href="#type-unknown_mode">unknown_mode</a> =
      <a href="#con-unknownerror">UnknownError</a>
    | <a href="#con-unknownfail">UnknownFail</a>
  type <a href="#type-config">config</a> = {
    <a href="#fld-config.moduleconfig">moduleConfig</a> : PlModule.config,
    <a href="#fld-config.enableindexing">enableIndexing</a> : bool,
    <a href="#fld-config.enabledirectcalls">enableDirectCalls</a> : bool,
    <a href="#fld-config.enablespans">enableSpans</a> : bool,
    <a href="#fld-config.expanddcg">expandDcg</a> : bool,
    <a href="#fld-config.expandtable">expandTable</a> : bool,
    <a href="#fld-config.expandchr">expandChr</a> : bool,
    <a href="#fld-config.unknown">unknown</a> : unknown_mode
  }
  type <a href="#type-ext_flags">ext_flags</a> = {
    <a href="#fld-ext_flags.delimited">delimited</a> : bool,
    <a href="#fld-ext_flags.attvar">attvar</a> : bool,
    <a href="#fld-ext_flags.tabling">tabling</a> : bool,
    <a href="#fld-ext_flags.chr">chr</a> : bool,
    <a href="#fld-ext_flags.swistrings">swiStrings</a> : bool,
    <a href="#fld-ext_flags.swidicts">swiDicts</a> : bool,
    <a href="#fld-ext_flags.rationals">rationals</a> : bool,
    <a href="#fld-ext_flags.registerruntimemeta">registerRuntimeMeta</a> : bool
  }
  val <a href="#val-defaultconfig">defaultConfig</a> : config
  val <a href="#val-swiconfig">swiConfig</a> : config
  val <a href="#val-strictisoextflags">strictIsoExtFlags</a> : ext_flags
  val <a href="#val-allextflags">allExtFlags</a> : ext_flags
  type <a href="#type-query_program">query_program</a> = {
    <a href="#fld-query_program.program">program</a> : Wam.program,
    <a href="#fld-query_program.querypi">queryPi</a> : Wam.pi,
    <a href="#fld-query_program.vars">vars</a> : string list
  }
  datatype <a href="#type-arg_mode">arg_mode</a> =
      <a href="#con-modein">ModeIn</a>
    | <a href="#con-modeout">ModeOut</a>
    | <a href="#con-modeany">ModeAny</a>
  type <a href="#type-proc_modes">proc_modes</a> = {
    <a href="#fld-proc_modes.pi">pi</a> : Wam.pi,
    <a href="#fld-proc_modes.det">det</a> : Wam.det,
    <a href="#fld-proc_modes.args">args</a> : arg_mode list
  }
  val <a href="#val-compile">compile</a> : config * PlModule.resolved_program -&gt; Wam.program
  val <a href="#val-compilewithext">compileWithExt</a> : config * ext_flags * PlModule.resolved_program -&gt; Wam.program
  val <a href="#val-compilesource">compileSource</a> : config * string * string -&gt; Wam.program
  val <a href="#val-compilesourcewithext">compileSourceWithExt</a> : config * ext_flags * string * string -&gt; Wam.program
  val <a href="#val-compilewithquery">compileWithQuery</a> : config * PlModule.resolved_program * string -&gt; query_program
  val <a href="#val-compilewithqueryext">compileWithQueryExt</a> : config * ext_flags * PlModule.resolved_program * string -&gt; query_program
  val <a href="#val-compilesourcewithquery">compileSourceWithQuery</a> : config * string * string * string -&gt; query_program
  val <a href="#val-compilewithqueryreport">compileWithQueryReport</a> : config * PlModule.resolved_program * string -&gt; query_program
  val <a href="#val-compilewithqueryreportext">compileWithQueryReportExt</a> : config * ext_flags * PlModule.resolved_program * string -&gt; query_program
  val <a href="#val-formaterror">formatError</a> : {<a href="#fld-formaterror.span">span</a> : PlSource.span, <a href="#fld-formaterror.kind">kind</a> : string, <a href="#fld-formaterror.message">message</a> : string} -&gt; string
  val <a href="#val-infermodes">inferModes</a> : Wam.program -&gt; proc_modes list
  val <a href="#val-optimizeprogram">optimizeProgram</a> : Wam.pi list * Wam.program -&gt; Wam.program
end
</pre>

## Errors and configuration

### <a name="exn-compileerror"></a>`CompileError`

```sml
exception CompileError of {span : PlSource.span, kind : string, message : string}
```

Raised when a Prolog clause, goal, or directive cannot be compiled.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compileerror.span"></a>`span` | `PlSource.span` |  |
| <a name="fld-compileerror.kind"></a>`kind` | `string` |  |
| <a name="fld-compileerror.message"></a>`message` | `string` |  |

### <a name="type-unknown_mode"></a>`unknown_mode`

```sml
datatype unknown_mode =
    UnknownError
  | UnknownFail
```

Behaviour for calls targeting undefined predicates.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unknownerror"></a>`UnknownError` |  | synthesize a stub throwing ISO `existence_error` |
| <a name="con-unknownfail"></a>`UnknownFail` |  | synthesize a stub executing [`Wam.Fail`](../sig/WAM.md#con-fail) |

### <a name="type-config"></a>`config`

```sml
type config = {
  moduleConfig : PlModule.config,
  enableIndexing : bool,
  enableDirectCalls : bool,
  enableSpans : bool,
  expandDcg : bool,
  expandTable : bool,
  expandChr : bool,
  unknown : unknown_mode
}
```

Compilation options controlling expansion and WAM-lite code generation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-config.moduleconfig"></a>`moduleConfig` | `PlModule.config` | module mode, parser state, and loader |
| <a name="fld-config.enableindexing"></a>`enableIndexing` | `bool` | emit first-argument `SwitchOn*` tables |
| <a name="fld-config.enabledirectcalls"></a>`enableDirectCalls` | `bool` | rewrite eligible calls to `DirectCall` |
| <a name="fld-config.enablespans"></a>`enableSpans` | `bool` | emit [`Wam.Span`](../sig/WAM.md#con-span) position annotations |
| <a name="fld-config.expanddcg"></a>`expandDcg` | `bool` | expand ISO TS 13211-3 DCG rules |
| <a name="fld-config.expandtable"></a>`expandTable` | `bool` | expand `:- table/1` and incremental dynamics |
| <a name="fld-config.expandchr"></a>`expandChr` | `bool` | expand CHR rules and directives |
| <a name="fld-config.unknown"></a>`unknown` | `unknown_mode` | handling of undefined predicate calls |

### <a name="type-ext_flags"></a>`ext_flags`

```sml
type ext_flags = {
  delimited : bool,
  attvar : bool,
  tabling : bool,
  chr : bool,
  swiStrings : bool,
  swiDicts : bool,
  rationals : bool,
  registerRuntimeMeta : bool
}
```

Feature flags gating non-ISO control constructs, built-ins, functional
dict evaluation, and runtime metadata startup hooks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ext_flags.delimited"></a>`delimited` | `bool` | enable `reset/3`, `shift/1`, `call_continuation/1` |
| <a name="fld-ext_flags.attvar"></a>`attvar` | `bool` | enable attributed variable built-ins |
| <a name="fld-ext_flags.tabling"></a>`tabling` | `bool` | enable SLG tabling built-ins |
| <a name="fld-ext_flags.chr"></a>`chr` | `bool` | enable CHR built-ins |
| <a name="fld-ext_flags.swistrings"></a>`swiStrings` | `bool` | enable SWI-7 string built-ins |
| <a name="fld-ext_flags.swidicts"></a>`swiDicts` | `bool` | enable SWI-7 dict built-ins and functional `.` |
| <a name="fld-ext_flags.rationals"></a>`rationals` | `bool` | enable SWI-7 rational built-ins |
| <a name="fld-ext_flags.registerruntimemeta"></a>`registerRuntimeMeta` | `bool` | emit startup hooks for ops, modules, and predicate properties |

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : config
```

Default strict ISO compilation configuration with indexing, direct calls,
spans, and DCG, tabling, and CHR expansion enabled.

### <a name="val-swiconfig"></a>`swiConfig`

```sml
val swiConfig : config
```

SWI-Prolog parity configuration using [`PlModule.quintusConfig`](../sig/PL_MODULE.md#val-quintusconfig).

### <a name="val-strictisoextflags"></a>`strictIsoExtFlags`

```sml
val strictIsoExtFlags : ext_flags
```

Strict ISO extension flags with all non-ISO extensions disabled.

### <a name="val-allextflags"></a>`allExtFlags`

```sml
val allExtFlags : ext_flags
```

Extension flags with all SWI-Prolog parity extensions enabled.

### <a name="type-query_program"></a>`query_program`

```sml
type query_program = {
  program : Wam.program,
  queryPi : Wam.pi,
  vars : string list
}
```

Compiled WAM-lite program bundled with a query entry point and its free
variable names in left-to-right order.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-query_program.program"></a>`program` | `Wam.program` | compiled WAM-lite program including `queryPi` |
| <a name="fld-query_program.querypi"></a>`queryPi` | `Wam.pi` | compiled entry procedure for the query goal |
| <a name="fld-query_program.vars"></a>`vars` | `string list` | distinct named free variables of the query |

### <a name="type-arg_mode"></a>`arg_mode`

```sml
datatype arg_mode =
    ModeIn
  | ModeOut
  | ModeAny
```

Inferred per-parameter usage mode for a compiled procedure.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-modein"></a>`ModeIn` |  | argument is inspected or matched as an input |
| <a name="con-modeout"></a>`ModeOut` |  | argument receives deterministic/semidet output construction only |
| <a name="con-modeany"></a>`ModeAny` |  | bidirectional, polymorphic, or unknown dataflow |

### <a name="type-proc_modes"></a>`proc_modes`

```sml
type proc_modes = {
  pi : Wam.pi,
  det : Wam.det,
  args : arg_mode list
}
```

Inferred determinism and per-argument mode summary for one procedure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-proc_modes.pi"></a>`pi` | `Wam.pi` | procedure indicator |
| <a name="fld-proc_modes.det"></a>`det` | `Wam.det` | inferred determinism (`Det`, `Semidet`, `Nondet`) |
| <a name="fld-proc_modes.args"></a>`args` | `arg_mode list` | inferred mode per parameter `0..arity-1` |

## Entry points

### <a name="val-compile"></a>`compile`

```sml
val compile : config * PlModule.resolved_program -> Wam.program
```

`compile (cfg, resolved)` compiles `resolved` into a [`WamLint`](../str/WamLint.md)\-valid
[`Wam.program`](../sig/WAM.md#type-program).

Expands any unexpanded DCG rules, tabling declarations, and CHR rules
according to `cfg`, compiles all static and dynamic procedures and
initialization directives, computes shift-freedom and determinism
fixpoints, and optionally specializes eligible calls to [`Wam.DirectCall`](../sig/WAM.md#con-directcall).

**Raises** [`CompileError`](#exn-compileerror) on invalid clauses or goals, or [`PlDcg.DcgError`](../sig/PL_DCG.md#exn-dcgerror),
[`PlTableExpand.TableError`](../sig/PL_TABLE_EXPAND.md#exn-tableerror), or [`PlChr.ChrError`](../sig/PL_CHR.md#exn-chrerror) on malformed extensions.

### <a name="val-compilewithext"></a>`compileWithExt`

```sml
val compileWithExt : config * ext_flags * PlModule.resolved_program -> Wam.program
```

`compileWithExt (cfg, ext, resolved)` compiles `resolved` under `cfg` and
explicit extension flags `ext` into a [`WamLint`](../str/WamLint.md)\-valid [`Wam.program`](../sig/WAM.md#type-program).

**Raises** [`CompileError`](#exn-compileerror) on invalid clauses or goals, or [`PlDcg.DcgError`](../sig/PL_DCG.md#exn-dcgerror),
[`PlTableExpand.TableError`](../sig/PL_TABLE_EXPAND.md#exn-tableerror), or [`PlChr.ChrError`](../sig/PL_CHR.md#exn-chrerror) on malformed extensions.

### <a name="val-compilesource"></a>`compileSource`

```sml
val compileSource : config * string * string -> Wam.program
```

`compileSource (cfg, file, src)` parses, resolves modules, expands, and
compiles `src` (named `file`) into a [`Wam.program`](../sig/WAM.md#type-program).

**Raises** [`PlSource.SyntaxError`](../sig/PL_SOURCE.md#exn-syntaxerror), [`PlModule.ModuleError`](../sig/PL_MODULE.md#exn-moduleerror), [`PlDcg.DcgError`](../sig/PL_DCG.md#exn-dcgerror),
[`PlTableExpand.TableError`](../sig/PL_TABLE_EXPAND.md#exn-tableerror), [`PlChr.ChrError`](../sig/PL_CHR.md#exn-chrerror), or [`CompileError`](#exn-compileerror).

### <a name="val-compilesourcewithext"></a>`compileSourceWithExt`

```sml
val compileSourceWithExt : config * ext_flags * string * string -> Wam.program
```

`compileSourceWithExt (cfg, ext, file, src)` parses, resolves modules,
expands, and compiles `src` (named `file`) under `cfg` and `ext`.

**Raises** [`PlSource.SyntaxError`](../sig/PL_SOURCE.md#exn-syntaxerror), [`PlModule.ModuleError`](../sig/PL_MODULE.md#exn-moduleerror), [`PlDcg.DcgError`](../sig/PL_DCG.md#exn-dcgerror),
[`PlTableExpand.TableError`](../sig/PL_TABLE_EXPAND.md#exn-tableerror), [`PlChr.ChrError`](../sig/PL_CHR.md#exn-chrerror), or [`CompileError`](#exn-compileerror).

### <a name="val-compilewithquery"></a>`compileWithQuery`

```sml
val compileWithQuery : config * PlModule.resolved_program * string -> query_program
```

`compileWithQuery (cfg, resolved, goalSrc)` compiles `resolved` with an
extra query procedure taking one argument per named free variable.

The query goal `goalSrc` is parsed under the entry module's operator table
and resolved in the entry module. Its free variables appear in `vars` in
left-to-right first-occurrence order so callers can pass fresh variables
to [`WamInterp.runFirst`](../sig/WAM_INTERP.md#val-runfirst) or [`WamInterp.runAll`](../sig/WAM_INTERP.md#val-runall).

**Raises** [`PlSource.SyntaxError`](../sig/PL_SOURCE.md#exn-syntaxerror), [`PlModule.ModuleError`](../sig/PL_MODULE.md#exn-moduleerror), [`PlDcg.DcgError`](../sig/PL_DCG.md#exn-dcgerror),
[`PlTableExpand.TableError`](../sig/PL_TABLE_EXPAND.md#exn-tableerror), [`PlChr.ChrError`](../sig/PL_CHR.md#exn-chrerror), or [`CompileError`](#exn-compileerror).

### <a name="val-compilewithqueryext"></a>`compileWithQueryExt`

```sml
val compileWithQueryExt : config * ext_flags * PlModule.resolved_program * string -> query_program
```

`compileWithQueryExt (cfg, ext, resolved, goalSrc)` compiles `resolved`
with a query procedure under `cfg` and explicit extension flags `ext`.

**Raises** [`PlSource.SyntaxError`](../sig/PL_SOURCE.md#exn-syntaxerror), [`PlModule.ModuleError`](../sig/PL_MODULE.md#exn-moduleerror), [`PlDcg.DcgError`](../sig/PL_DCG.md#exn-dcgerror),
[`PlTableExpand.TableError`](../sig/PL_TABLE_EXPAND.md#exn-tableerror), [`PlChr.ChrError`](../sig/PL_CHR.md#exn-chrerror), or [`CompileError`](#exn-compileerror).

### <a name="val-compilesourcewithquery"></a>`compileSourceWithQuery`

```sml
val compileSourceWithQuery : config * string * string * string -> query_program
```

`compileSourceWithQuery (cfg, file, src, goalSrc)` parses, resolves,
expands, and compiles `src` together with query `goalSrc`.

**Raises** [`PlSource.SyntaxError`](../sig/PL_SOURCE.md#exn-syntaxerror), [`PlModule.ModuleError`](../sig/PL_MODULE.md#exn-moduleerror), [`PlDcg.DcgError`](../sig/PL_DCG.md#exn-dcgerror),
[`PlTableExpand.TableError`](../sig/PL_TABLE_EXPAND.md#exn-tableerror), [`PlChr.ChrError`](../sig/PL_CHR.md#exn-chrerror), or [`CompileError`](#exn-compileerror).

### <a name="val-compilewithqueryreport"></a>`compileWithQueryReport`

```sml
val compileWithQueryReport : config * PlModule.resolved_program * string -> query_program
```

`compileWithQueryReport (cfg, resolved, goalSrc)` compiles `resolved` with
a zero-arity query procedure reporting bindings via `$report_binding`.

On each solution, the entry procedure invokes
`Wam.Builtin ("$report_binding", [nameAtomReg, valReg], NONE)` for each
variable in `vars` in left-to-right order, suitable for batch `-g Goal`
and `--all-solutions` drivers.

**Raises** [`PlSource.SyntaxError`](../sig/PL_SOURCE.md#exn-syntaxerror), [`PlModule.ModuleError`](../sig/PL_MODULE.md#exn-moduleerror), [`PlDcg.DcgError`](../sig/PL_DCG.md#exn-dcgerror),
[`PlTableExpand.TableError`](../sig/PL_TABLE_EXPAND.md#exn-tableerror), [`PlChr.ChrError`](../sig/PL_CHR.md#exn-chrerror), or [`CompileError`](#exn-compileerror).

### <a name="val-compilewithqueryreportext"></a>`compileWithQueryReportExt`

```sml
val compileWithQueryReportExt : config * ext_flags * PlModule.resolved_program * string -> query_program
```

`compileWithQueryReportExt (cfg, ext, resolved, goalSrc)` compiles a
binding-reporting query program under `cfg` and extension flags `ext`.

**Raises** [`PlSource.SyntaxError`](../sig/PL_SOURCE.md#exn-syntaxerror), [`PlModule.ModuleError`](../sig/PL_MODULE.md#exn-moduleerror), [`PlDcg.DcgError`](../sig/PL_DCG.md#exn-dcgerror),
[`PlTableExpand.TableError`](../sig/PL_TABLE_EXPAND.md#exn-tableerror), [`PlChr.ChrError`](../sig/PL_CHR.md#exn-chrerror), or [`CompileError`](#exn-compileerror).

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : {span : PlSource.span, kind : string, message : string} -> string
```

`formatError {span, kind, message}` formats a compilation error diagnostic
line.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formaterror.span"></a>`span` | `PlSource.span` |  |
| <a name="fld-formaterror.kind"></a>`kind` | `string` |  |
| <a name="fld-formaterror.message"></a>`message` | `string` |  |

### <a name="val-infermodes"></a>`inferModes`

```sml
val inferModes : Wam.program -> proc_modes list
```

`inferModes prog` infers per-parameter modes across all procedures in
`prog` using whole-program fixpoint analysis.

### <a name="val-optimizeprogram"></a>`optimizeProgram`

```sml
val optimizeProgram : Wam.pi list * Wam.program -> Wam.program
```

`optimizeProgram (extraRoots, prog)` optimizes all procedures in `prog`
and prunes procedures unreachable from `#init prog` and `extraRoots`.

---

<sub>Generated by runedoc from lib/language/prolog/compile/compile\_sig.sml; do not edit.</sub>

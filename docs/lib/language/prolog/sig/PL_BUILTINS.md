# signature PL_BUILTINS

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Compiler and languages &rsaquo; **PL_BUILTINS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/language/prolog/runtime/pl\_builtins\_sig.sml](../../../../../lib/language/prolog/runtime/pl_builtins_sig.sml) |

## Synopsis

```sml
signature PL_BUILTINS
structure PlBuiltins : PL_BUILTINS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PlBuiltins`](../str/PlBuiltins.md) | Central Prolog runtime environment and built-in predicate dispatcher (pl\_builtins\_sig.sml). | [lib/language/prolog/runtime/pl\_builtins.sml](../../../../../lib/language/prolog/runtime/pl_builtins.sml) |

Central Prolog runtime environment and built-in predicate dispatcher
(docs/plans/language/prolog.md, M11, M12, M17, M19-M26).

Bundles [`PlTerm.state`](../sig/PL_TERM.md#type-state), [`PlIo.state`](../sig/PL_IO.md#type-state), [`PlDb.state`](../sig/PL_DB.md#type-state), [`PlSolvers.state`](../sig/PL_SOLVERS.md#type-state),
[`PlTabling.state`](../sig/PL_TABLING.md#type-state), live [`PlOp.table`](../sig/PL_OP.md#type-table), [`PlLexer.char_conv`](../sig/PL_LEXER.md#type-char_conv), and ISO/extension
Prolog flags into one [`runtime_env`](#type-runtime_env), and dispatches every deterministic and
semidet ISO Core, SWI-7 string/dict, attributed variable, CLP(B/Q/R/FD),
CHR, and SLG tabling runtime primitive.

## Contents

[Types and exceptions](#types-and-exceptions) &middot;
[Environment lifecycle](#environment-lifecycle) &middot;
[Prolog flags](#prolog-flags) &middot;
[Backtrackable dict and solver trail hooks](#backtrackable-dict-and-solver-trail-hooks) &middot;
[REPL, portray, statistics, and protocol hooks](#repl-portray-statistics-and-protocol-hooks) &middot;
[Built-in dispatch and WAM integration](#built-in-dispatch-and-wam-integration)

## Interface

<pre>
signature PL_BUILTINS =
sig
  exception <a href="#exn-halted">Halted</a> of int
  type <a href="#type-runtime_env">runtime_env</a> = {
    <a href="#fld-runtime_env.term">term</a> : PlTerm.state,
    <a href="#fld-runtime_env.io">io</a> : PlIo.state,
    <a href="#fld-runtime_env.db">db</a> : PlDb.state,
    <a href="#fld-runtime_env.solvers">solvers</a> : PlSolvers.state,
    <a href="#fld-runtime_env.tabling">tabling</a> : PlTabling.state,
    <a href="#fld-runtime_env.ops">ops</a> : PlOp.table ref,
    <a href="#fld-runtime_env.charconv">charConv</a> : PlLexer.char_conv ref,
    <a href="#fld-runtime_env.doublequotes">doubleQuotes</a> : PlLexer.double_quotes ref,
    <a href="#fld-runtime_env.backquotes">backQuotes</a> : PlLexer.back_quotes ref,
    <a href="#fld-runtime_env.characterescapes">characterEscapes</a> : bool ref,
    <a href="#fld-runtime_env.charconversion">charConversion</a> : bool ref,
    <a href="#fld-runtime_env.unknown">unknown</a> : string ref,
    <a href="#fld-runtime_env.debug">debug</a> : bool ref,
    <a href="#fld-runtime_env.extensions">extensions</a> : string list ref,
    <a href="#fld-runtime_env.preferrationals">preferRationals</a> : bool ref,
    <a href="#fld-runtime_env.strictiso">strictIso</a> : bool ref,
    <a href="#fld-runtime_env.dicttrail">dictTrail</a> : ((int * PlTerm.term) vector ref * (int * PlTerm.term) vector) list ref,
    <a href="#fld-runtime_env.halthook">haltHook</a> : (int -&gt; unit) option ref,
    <a href="#fld-runtime_env.replcallback">replCallback</a> : (string * PlTerm.term list -&gt; WamInterp.builtin_result) option ref,
    <a href="#fld-runtime_env.statsprovider">statsProvider</a> : (unit -&gt; {inferences : int}) option ref,
    <a href="#fld-runtime_env.portraycallback">portrayCallback</a> : (PlTerm.term -&gt; string option) option ref,
    <a href="#fld-runtime_env.protocolwriter">protocolWriter</a> : (string -&gt; unit) option ref,
    <a href="#fld-runtime_env.protocolout">protocolOut</a> : TextIO.outstream option ref,
    <a href="#fld-runtime_env.extraflags">extraFlags</a> : (string * PlTerm.term) list ref,
    <a href="#fld-runtime_env.startcpu">startCpu</a> : Timer.cpu_timer,
    <a href="#fld-runtime_env.startreal">startReal</a> : Timer.real_timer,
    <a href="#fld-runtime_env.lastcpums">lastCpuMs</a> : IntInf.int ref,
    <a href="#fld-runtime_env.lastwallms">lastWallMs</a> : IntInf.int ref
  }
  val <a href="#val-createenv">createEnv</a> : unit -&gt; runtime_env
  val <a href="#val-createswienv">createSwiEnv</a> : unit -&gt; runtime_env
  val <a href="#val-createenvwithterm">createEnvWithTerm</a> : PlTerm.state * bool -&gt; runtime_env
  val <a href="#val-hasextension">hasExtension</a> : runtime_env * string -&gt; bool
  val <a href="#val-enableextension">enableExtension</a> : runtime_env * string -&gt; unit
  val <a href="#val-arithconfig">arithConfig</a> : runtime_env -&gt; PlArith.config
  val <a href="#val-parserstate">parserState</a> : runtime_env -&gt; PlParser.state
  val <a href="#val-getflag">getFlag</a> : runtime_env * string -&gt; PlTerm.term option
  val <a href="#val-setflag">setFlag</a> : runtime_env * string * PlTerm.term -&gt; unit
  val <a href="#val-allflags">allFlags</a> : runtime_env -&gt; (string * PlTerm.term) list
  val <a href="#val-dicttrailmark">dictTrailMark</a> : runtime_env -&gt; int
  val <a href="#val-dicttrailundo">dictTrailUndo</a> : runtime_env * int -&gt; unit
  val <a href="#val-solvertrailhooks">solverTrailHooks</a> : runtime_env -&gt; {<a href="#fld-solvertrailhooks.mark">mark</a> : unit -&gt; int, <a href="#fld-solvertrailhooks.restore">restore</a> : int -&gt; unit}
  val <a href="#val-setreplcallback">setReplCallback</a> : runtime_env * (string * PlTerm.term list -&gt; WamInterp.builtin_result) option -&gt; unit
  val <a href="#val-setstatsprovider">setStatsProvider</a> : runtime_env * (unit -&gt; {<a href="#fld-setstatsprovider.inferences">inferences</a> : int}) option -&gt; unit
  val <a href="#val-setportraycallback">setPortrayCallback</a> : runtime_env * (PlTerm.term -&gt; string option) option -&gt; unit
  val <a href="#val-portrayterm">portrayTerm</a> : runtime_env * PlTerm.term -&gt; string option
  val <a href="#val-setprotocolwriter">setProtocolWriter</a> : runtime_env * (string -&gt; unit) option -&gt; unit
  val <a href="#val-protocolwrite">protocolWrite</a> : runtime_env * string -&gt; unit
  val <a href="#val-isprotocolactive">isProtocolActive</a> : runtime_env -&gt; bool
  val <a href="#val-closeprotocol">closeProtocol</a> : runtime_env -&gt; unit
  val <a href="#val-stripansi">stripAnsi</a> : string -&gt; string
  val <a href="#val-dispatch">dispatch</a> : runtime_env * string * PlTerm.term list -&gt; WamInterp.builtin_result
  val <a href="#val-allbuiltinnames">allBuiltinNames</a> : string list
  val <a href="#val-aswambuiltins">asWamBuiltins</a> : runtime_env -&gt; (string * WamInterp.builtin_fn) list
end
</pre>

## Types and exceptions

### <a name="exn-halted"></a>`Halted`

```sml
exception Halted of int
```

Raised by `halt/0,1` when a custom halt hook is installed for in-process testing.

### <a name="type-runtime_env"></a>`runtime_env`

```sml
type runtime_env = {
  term : PlTerm.state,
  io : PlIo.state,
  db : PlDb.state,
  solvers : PlSolvers.state,
  tabling : PlTabling.state,
  ops : PlOp.table ref,
  charConv : PlLexer.char_conv ref,
  doubleQuotes : PlLexer.double_quotes ref,
  backQuotes : PlLexer.back_quotes ref,
  characterEscapes : bool ref,
  charConversion : bool ref,
  unknown : string ref,
  debug : bool ref,
  extensions : string list ref,
  preferRationals : bool ref,
  strictIso : bool ref,
  dictTrail : ((int * PlTerm.term) vector ref * (int * PlTerm.term) vector) list ref,
  haltHook : (int -> unit) option ref,
  replCallback : (string * PlTerm.term list -> WamInterp.builtin_result) option ref,
  statsProvider : (unit -> {inferences : int}) option ref,
  portrayCallback : (PlTerm.term -> string option) option ref,
  protocolWriter : (string -> unit) option ref,
  protocolOut : TextIO.outstream option ref,
  extraFlags : (string * PlTerm.term) list ref,
  startCpu : Timer.cpu_timer,
  startReal : Timer.real_timer,
  lastCpuMs : IntInf.int ref,
  lastWallMs : IntInf.int ref
}
```

Central mutable runtime environment for a Prolog execution instance.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-runtime_env.term"></a>`term` | `PlTerm.state` |  |
| <a name="fld-runtime_env.io"></a>`io` | `PlIo.state` |  |
| <a name="fld-runtime_env.db"></a>`db` | `PlDb.state` |  |
| <a name="fld-runtime_env.solvers"></a>`solvers` | `PlSolvers.state` |  |
| <a name="fld-runtime_env.tabling"></a>`tabling` | `PlTabling.state` |  |
| <a name="fld-runtime_env.ops"></a>`ops` | `PlOp.table ref` |  |
| <a name="fld-runtime_env.charconv"></a>`charConv` | `PlLexer.char_conv ref` |  |
| <a name="fld-runtime_env.doublequotes"></a>`doubleQuotes` | `PlLexer.double_quotes ref` |  |
| <a name="fld-runtime_env.backquotes"></a>`backQuotes` | `PlLexer.back_quotes ref` |  |
| <a name="fld-runtime_env.characterescapes"></a>`characterEscapes` | `bool ref` |  |
| <a name="fld-runtime_env.charconversion"></a>`charConversion` | `bool ref` |  |
| <a name="fld-runtime_env.unknown"></a>`unknown` | `string ref` |  |
| <a name="fld-runtime_env.debug"></a>`debug` | `bool ref` |  |
| <a name="fld-runtime_env.extensions"></a>`extensions` | `string list ref` |  |
| <a name="fld-runtime_env.preferrationals"></a>`preferRationals` | `bool ref` |  |
| <a name="fld-runtime_env.strictiso"></a>`strictIso` | `bool ref` |  |
| <a name="fld-runtime_env.dicttrail"></a>`dictTrail` | `((int * PlTerm.term) vector ref * (int * PlTerm.term) vector) list ref` |  |
| <a name="fld-runtime_env.halthook"></a>`haltHook` | `(int -> unit) option ref` |  |
| <a name="fld-runtime_env.replcallback"></a>`replCallback` | `(string * PlTerm.term list -> WamInterp.builtin_result) option ref` |  |
| <a name="fld-runtime_env.statsprovider"></a>`statsProvider` | `(unit -> {inferences : int}) option ref` |  |
| <a name="fld-runtime_env.portraycallback"></a>`portrayCallback` | `(PlTerm.term -> string option) option ref` |  |
| <a name="fld-runtime_env.protocolwriter"></a>`protocolWriter` | `(string -> unit) option ref` |  |
| <a name="fld-runtime_env.protocolout"></a>`protocolOut` | `TextIO.outstream option ref` |  |
| <a name="fld-runtime_env.extraflags"></a>`extraFlags` | `(string * PlTerm.term) list ref` |  |
| <a name="fld-runtime_env.startcpu"></a>`startCpu` | `Timer.cpu_timer` |  |
| <a name="fld-runtime_env.startreal"></a>`startReal` | `Timer.real_timer` |  |
| <a name="fld-runtime_env.lastcpums"></a>`lastCpuMs` | `IntInf.int ref` |  |
| <a name="fld-runtime_env.lastwallms"></a>`lastWallMs` | `IntInf.int ref` |  |

## Environment lifecycle

### <a name="val-createenv"></a>`createEnv`

```sml
val createEnv : unit -> runtime_env
```

`createEnv ()` creates a strict ISO/IEC 13211-1..4 runtime environment.

Connects [`PlDb`](../str/PlDb.md)'s mutation hook to [`PlTabling.invalidatePi`](../sig/PL_TABLING.md#val-invalidatepi) automatically.

### <a name="val-createswienv"></a>`createSwiEnv`

```sml
val createSwiEnv : unit -> runtime_env
```

`createSwiEnv ()` creates a runtime environment with all SWI-Prolog parity
extensions enabled.

### <a name="val-createenvwithterm"></a>`createEnvWithTerm`

```sml
val createEnvWithTerm : PlTerm.state * bool -> runtime_env
```

`createEnvWithTerm (st, swiMode)` wraps an existing [`PlTerm.state`](../sig/PL_TERM.md#type-state) in a
complete [`runtime_env`](#type-runtime_env), enabling SWI extensions when `swiMode = true`.

### <a name="val-hasextension"></a>`hasExtension`

```sml
val hasExtension : runtime_env * string -> bool
```

`hasExtension (env, ext)` is `true` iff extension name `ext` is enabled in `env`.

### <a name="val-enableextension"></a>`enableExtension`

```sml
val enableExtension : runtime_env * string -> unit
```

`enableExtension (env, ext)` enables extension `ext` and merges its standard
operators into `#ops env`.

### <a name="val-arithconfig"></a>`arithConfig`

```sml
val arithConfig : runtime_env -> PlArith.config
```

`arithConfig env` returns the [`PlArith.config`](../sig/PL_ARITH.md#type-config) derived from `env`'s flags.

### <a name="val-parserstate"></a>`parserState`

```sml
val parserState : runtime_env -> PlParser.state
```

`parserState env` builds a live [`PlParser.state`](../sig/PL_PARSER.md#type-state) from `env`'s operators,
character conversion table, and lexical flags.

## Prolog flags

### <a name="val-getflag"></a>`getFlag`

```sml
val getFlag : runtime_env * string -> PlTerm.term option
```

`getFlag (env, name)` returns `SOME valTerm` for known Prolog flag `name`,
or `NONE` if unknown.

### <a name="val-setflag"></a>`setFlag`

```sml
val setFlag : runtime_env * string * PlTerm.term -> unit
```

`setFlag (env, name, valTerm)` updates Prolog flag `name` in `env`.

**Raises** [`PlArith.IsoError`](../sig/PL_ARITH.md#exn-isoerror) on read-only flags, unknown flags, or invalid values.

### <a name="val-allflags"></a>`allFlags`

```sml
val allFlags : runtime_env -> (string * PlTerm.term) list
```

`allFlags env` returns all active `(flagName, valTerm)` pairs sorted by name.

## Backtrackable dict and solver trail hooks

### <a name="val-dicttrailmark"></a>`dictTrailMark`

```sml
val dictTrailMark : runtime_env -> int
```

`dictTrailMark env` returns the current backtrackable dict trail depth.

### <a name="val-dicttrailundo"></a>`dictTrailUndo`

```sml
val dictTrailUndo : runtime_env * int -> unit
```

`dictTrailUndo (env, mark)` unwinds `b_set_dict/3` mutations back to `mark`.

### <a name="val-solvertrailhooks"></a>`solverTrailHooks`

```sml
val solverTrailHooks : runtime_env -> {mark : unit -> int, restore : int -> unit}
```

`solverTrailHooks env` returns synchronized `{mark, restore}` callbacks
checkpointing and restoring [`PlSolvers`](../str/PlSolvers.md) together with `b_set_dict/3`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvertrailhooks.mark"></a>`mark` | `unit -> int` |  |
| <a name="fld-solvertrailhooks.restore"></a>`restore` | `int -> unit` |  |

## REPL, portray, statistics, and protocol hooks

### <a name="val-setreplcallback"></a>`setReplCallback`

```sml
val setReplCallback : runtime_env * (string * PlTerm.term list -> WamInterp.builtin_result) option -> unit
```

`setReplCallback (env, cbOpt)` installs or clears the callback invoked by
`$repl_call/2`.

### <a name="val-setstatsprovider"></a>`setStatsProvider`

```sml
val setStatsProvider : runtime_env * (unit -> {inferences : int}) option -> unit
```

`setStatsProvider (env, provOpt)` installs or clears the live inference
counter provider read by `statistics/0,2`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setstatsprovider.inferences"></a>`inferences` | `int` |  |

### <a name="val-setportraycallback"></a>`setPortrayCallback`

```sml
val setPortrayCallback : runtime_env * (PlTerm.term -> string option) option -> unit
```

`setPortrayCallback (env, cbOpt)` installs or clears the `portray/1`
formatting callback consulted by [`portrayTerm`](#val-portrayterm), `write_term/3`, and `~p`.

### <a name="val-portrayterm"></a>`portrayTerm`

```sml
val portrayTerm : runtime_env * PlTerm.term -> string option
```

`portrayTerm (env, term)` invokes the installed `portray/1` callback on
`term`, returning `SOME text` if portrayed or `NONE` otherwise.

### <a name="val-setprotocolwriter"></a>`setProtocolWriter`

```sml
val setProtocolWriter : runtime_env * (string -> unit) option -> unit
```

`setProtocolWriter (env, writerOpt)` installs or clears a custom sink for
[`protocolWrite`](#val-protocolwrite) (overriding any open `protocol/1` file stream).

### <a name="val-protocolwrite"></a>`protocolWrite`

```sml
val protocolWrite : runtime_env * string -> unit
```

`protocolWrite (env, text)` strips ANSI escape sequences from `text` and
mirrors the result to the active `protocol/1` log or custom writer.

### <a name="val-isprotocolactive"></a>`isProtocolActive`

```sml
val isProtocolActive : runtime_env -> bool
```

`isProtocolActive env` returns `true` iff a `protocol/1` log file or
custom protocol writer is currently active on `env`.

### <a name="val-closeprotocol"></a>`closeProtocol`

```sml
val closeProtocol : runtime_env -> unit
```

`closeProtocol env` flushes and closes any open `protocol/1` transcript
file on `env`.

### <a name="val-stripansi"></a>`stripAnsi`

```sml
val stripAnsi : string -> string
```

`stripAnsi text` removes ANSI CSI, OSC, and escape sequences from `text`.

## Built-in dispatch and WAM integration

### <a name="val-dispatch"></a>`dispatch`

```sml
val dispatch : runtime_env * string * PlTerm.term list -> WamInterp.builtin_result
```

`dispatch (env, name, args)` executes named built-in `name` on `args`,
returning a [`WamInterp.builtin_result`](../sig/WAM_INTERP.md#type-builtin_result).

### <a name="val-allbuiltinnames"></a>`allBuiltinNames`

```sml
val allBuiltinNames : string list
```

[`allBuiltinNames`](#val-allbuiltinnames) lists every built-in name handled by [`dispatch`](#val-dispatch) in
deterministic order.

### <a name="val-aswambuiltins"></a>`asWamBuiltins`

```sml
val asWamBuiltins : runtime_env -> (string * WamInterp.builtin_fn) list
```

`asWamBuiltins env` produces a `(name * WamInterp.builtin_fn) list` table
suitable for [`WamInterp.config`](../sig/WAM_INTERP.md#type-config).

---

<sub>Generated by runedoc from lib/language/prolog/runtime/pl\_builtins\_sig.sml; do not edit.</sub>

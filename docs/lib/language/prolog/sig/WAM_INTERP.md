# signature WAM_INTERP

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Compiler and languages &rsaquo; **WAM_INTERP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 45 of 45 entries documented |
| Tests | not listed |
| Source | [lib/language/prolog/wam/wam\_interp\_sig.sml](../../../../../lib/language/prolog/wam/wam_interp_sig.sml) |

## Synopsis

```sml
signature WAM_INTERP
structure WamInterp : WAM_INTERP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`WamInterp`](../str/WamInterp.md) | Reference CPS/backtracking interpreter for WAM-lite programs (wam\_interp\_sig.sml). | [lib/language/prolog/wam/wam\_interp.sml](../../../../../lib/language/prolog/wam/wam_interp.sml) |

Reference CPS/backtracking interpreter for WAM-lite programs
(docs/plans/language/prolog.md, D18 and M7).

Executes [`Wam.program`](../sig/WAM.md#type-program) directly over [`PlTerm`](../str/PlTerm.md) with choice-point failure
continuations, cut levels, an explicit catcher stack for `Catch`/`Throw`,
a prompt stack and forward-trail capture/replay for `Reset`/`Shift`,
attributed-variable wakeup hooks, and pluggable built-in and dynamic-DB
dispatch.

## Contents

[Lifecycle and live procedure table](#lifecycle-and-live-procedure-table) &middot;
[Batch and interactive execution](#batch-and-interactive-execution) &middot;
[Interrupts, aborts, and choice-point inspection](#interrupts-aborts-and-choice-point-inspection) &middot;
[Byrd 6-port debugger](#byrd-6-port-debugger)

## Interface

<pre>
signature WAM_INTERP =
sig
  datatype <a href="#type-builtin_result">builtin_result</a> =
      <a href="#con-builtinok">BuiltinOk</a> of PlTerm.term option
    | <a href="#con-builtinfail">BuiltinFail</a>
    | <a href="#con-builtinthrow">BuiltinThrow</a> of PlTerm.term
  type <a href="#type-builtin_fn">builtin_fn</a> = PlTerm.state * PlTerm.term list -&gt; builtin_result
  type <a href="#type-wakeup_hook">wakeup_hook</a> =
    PlTerm.state * PlTerm.wakeup list * ((unit -&gt; unit) -&gt; unit) * (unit -&gt; unit) -&gt; unit
  type <a href="#type-dynamic_hook">dynamic_hook</a> =
    PlTerm.state * Wam.pi * PlTerm.term list * ((unit -&gt; unit) -&gt; unit) * (unit -&gt; unit) -&gt; unit
  type <a href="#type-solver_trail">solver_trail</a> = {
    <a href="#fld-solver_trail.mark">mark</a> : unit -&gt; int,
    <a href="#fld-solver_trail.restore">restore</a> : int -&gt; unit
  }
  type <a href="#type-config">config</a> = {
    <a href="#fld-config.steps">steps</a> : int option,
    <a href="#fld-config.occurs_check">occurs_check</a> : PlTerm.occurs_check,
    <a href="#fld-config.builtins">builtins</a> : (string * builtin_fn) list,
    <a href="#fld-config.wakeup">wakeup</a> : wakeup_hook option,
    <a href="#fld-config.dynamic">dynamic</a> : dynamic_hook option
  }
  val <a href="#val-defaultconfig">defaultConfig</a> : config
  datatype <a href="#type-outcome">outcome</a> =
      <a href="#con-success">Success</a> of PlTerm.term list
    | <a href="#con-failure">Failure</a>
    | <a href="#con-uncaught">Uncaught</a> of PlTerm.term
    | <a href="#con-steplimit">StepLimit</a>
  datatype <a href="#type-all_outcome">all_outcome</a> =
      <a href="#con-solutions">Solutions</a> of PlTerm.term list list
    | <a href="#con-alluncaught">AllUncaught</a> of PlTerm.term * PlTerm.term list list
    | <a href="#con-allsteplimit">AllStepLimit</a> of PlTerm.term list list
  datatype <a href="#type-sol_action">sol_action</a> =
      <a href="#con-solstop">SolStop</a>
    | <a href="#con-solredo">SolRedo</a>
    | <a href="#con-soltraceredo">SolTraceRedo</a>
  datatype <a href="#type-interactive_outcome">interactive_outcome</a> =
      <a href="#con-interdone">InterDone</a>
    | <a href="#con-interfailure">InterFailure</a>
    | <a href="#con-interuncaught">InterUncaught</a> of PlTerm.term
    | <a href="#con-intersteplimit">InterStepLimit</a>
    | <a href="#con-interaborted">InterAborted</a>
    | <a href="#con-interexit">InterExit</a> of int
  datatype <a href="#type-interrupt_action">interrupt_action</a> =
      <a href="#con-intcontinue">IntContinue</a>
    | <a href="#con-intabort">IntAbort</a>
    | <a href="#con-inttrace">IntTrace</a>
    | <a href="#con-intdebug">IntDebug</a>
    | <a href="#con-intbreak">IntBreak</a>
    | <a href="#con-intexit">IntExit</a>
  datatype <a href="#type-debug_port">debug_port</a> =
      <a href="#con-portcall">PortCall</a>
    | <a href="#con-portexit">PortExit</a>
    | <a href="#con-portredo">PortRedo</a>
    | <a href="#con-portfail">PortFail</a>
    | <a href="#con-portunify">PortUnify</a>
    | <a href="#con-portexception">PortException</a>
  type <a href="#type-debug_frame">debug_frame</a> = {
    <a href="#fld-debug_frame.inv">inv</a> : int,
    <a href="#fld-debug_frame.depth">depth</a> : int,
    <a href="#fld-debug_frame.pi">pi</a> : Wam.pi,
    <a href="#fld-debug_frame.goal">goal</a> : PlTerm.term,
    <a href="#fld-debug_frame.clauseidx">clauseIdx</a> : int option,
    <a href="#fld-debug_frame.trailmark">trailMark</a> : int,
    <a href="#fld-debug_frame.solvermark">solverMark</a> : int,
    <a href="#fld-debug_frame.hasalt">hasAlt</a> : bool
  }
  datatype <a href="#type-debug_cmd">debug_cmd</a> =
      <a href="#con-dbgcreep">DbgCreep</a>
    | <a href="#con-dbgskip">DbgSkip</a>
    | <a href="#con-dbgleap">DbgLeap</a>
    | <a href="#con-dbgup">DbgUp</a>
    | <a href="#con-dbgfail">DbgFail</a>
    | <a href="#con-dbgretry">DbgRetry</a> of int option
    | <a href="#con-dbgabort">DbgAbort</a>
    | <a href="#con-dbgnodebug">DbgNodebug</a>
    | <a href="#con-dbgexit">DbgExit</a>
  exception <a href="#exn-stuck">Stuck</a> of string
  type <a href="#type-vm">vm</a>
  val <a href="#val-create">create</a> : Wam.program * config -&gt; vm
  val <a href="#val-createwithsolvertrail">createWithSolverTrail</a> : Wam.program * config * solver_trail -&gt; vm
  val <a href="#val-setsolvertrail">setSolverTrail</a> : vm * solver_trail option -&gt; unit
  val <a href="#val-state">state</a> : vm -&gt; PlTerm.state
  val <a href="#val-stepsused">stepsUsed</a> : vm -&gt; int
  val <a href="#val-inferences">inferences</a> : vm -&gt; int
  val <a href="#val-resetinferences">resetInferences</a> : vm -&gt; unit
  val <a href="#val-loadprocedures">loadProcedures</a> : vm * Wam.program -&gt; unit
  val <a href="#val-abolishprocedure">abolishProcedure</a> : vm * Wam.pi -&gt; unit
  val <a href="#val-hasprocedure">hasProcedure</a> : vm * Wam.pi -&gt; bool
  val <a href="#val-allprocedures">allProcedures</a> : vm -&gt; Wam.pi list
  val <a href="#val-lookupprocedure">lookupProcedure</a> : vm * Wam.pi -&gt; Wam.proc option
  val <a href="#val-runinit">runInit</a> : vm -&gt; outcome
  val <a href="#val-runfirst">runFirst</a> : vm * Wam.pi * PlTerm.term list -&gt; outcome
  val <a href="#val-runall">runAll</a> : vm * Wam.pi * PlTerm.term list * int option -&gt; all_outcome
  val <a href="#val-runinteractive">runInteractive</a> :
    vm * Wam.pi * PlTerm.term list
    * ({<a href="#fld-runinteractive.args">args</a> : PlTerm.term list, <a href="#fld-runinteractive.hasmore">hasMore</a> : bool, <a href="#fld-runinteractive.choicedepth">choiceDepth</a> : int} -&gt; sol_action)
    -&gt; interactive_outcome
  val <a href="#val-runprogram">runProgram</a> : Wam.program * config -&gt; outcome
  val <a href="#val-requestinterrupt">requestInterrupt</a> : vm -&gt; unit
  val <a href="#val-clearinterrupt">clearInterrupt</a> : vm -&gt; unit
  val <a href="#val-setinterrupthook">setInterruptHook</a> : vm * (unit -&gt; interrupt_action) option -&gt; unit
  val <a href="#val-requestabort">requestAbort</a> : vm -&gt; 'a
  val <a href="#val-requestexit">requestExit</a> : vm * int -&gt; 'a
  val <a href="#val-activechoicepoints">activeChoicepoints</a> : vm -&gt; (int * Wam.pi) list
  val <a href="#val-setdebughook">setDebugHook</a> : vm * (debug_port * debug_frame * debug_frame list -&gt; debug_cmd) option -&gt; unit
  val <a href="#val-setdebugactive">setDebugActive</a> : vm * bool -&gt; unit
  val <a href="#val-isdebugactive">isDebugActive</a> : vm -&gt; bool
  val <a href="#val-debugstack">debugStack</a> : vm -&gt; debug_frame list
  val <a href="#val-lastexception">lastException</a> : vm -&gt; PlTerm.term option
end
</pre>

### <a name="type-builtin_result"></a>`builtin_result`

```sml
datatype builtin_result =
    BuiltinOk of PlTerm.term option
  | BuiltinFail
  | BuiltinThrow of PlTerm.term
```

Outcome of executing a single built-in operation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-builtinok"></a>`BuiltinOk` | `PlTerm.term option` | succeeded with an optional result term |
| <a name="con-builtinfail"></a>`BuiltinFail` |  | failed and triggered backtracking |
| <a name="con-builtinthrow"></a>`BuiltinThrow` | `PlTerm.term` | raised a Prolog exception ball |

### <a name="type-builtin_fn"></a>`builtin_fn`

```sml
type builtin_fn = PlTerm.state * PlTerm.term list -> builtin_result
```

A deterministic built-in handler invoked by [`Wam.Builtin`](../sig/WAM.md#con-builtin).

### <a name="type-wakeup_hook"></a>`wakeup_hook`

```sml
type wakeup_hook =
  PlTerm.state * PlTerm.wakeup list * ((unit -> unit) -> unit) * (unit -> unit) -> unit
```

Attributed-variable wakeup hook invoked at control boundaries with the
state, pending wakeups, success continuation, and failure continuation.

### <a name="type-dynamic_hook"></a>`dynamic_hook`

```sml
type dynamic_hook =
  PlTerm.state * Wam.pi * PlTerm.term list * ((unit -> unit) -> unit) * (unit -> unit) -> unit
```

Dynamic predicate dispatch hook for procedures marked `dynamic = true`.

### <a name="type-solver_trail"></a>`solver_trail`

```sml
type solver_trail = {
  mark : unit -> int,
  restore : int -> unit
}
```

Synchronized external solver trail callbacks invoked in lockstep with
Prolog choice points and backtracking.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solver_trail.mark"></a>`mark` | `unit -> int` | capture the current solver trail watermark |
| <a name="fld-solver_trail.restore"></a>`restore` | `int -> unit` | rewind solver state to a prior watermark |

### <a name="type-config"></a>`config`

```sml
type config = {
  steps : int option,
  occurs_check : PlTerm.occurs_check,
  builtins : (string * builtin_fn) list,
  wakeup : wakeup_hook option,
  dynamic : dynamic_hook option
}
```

Interpreter configuration options.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-config.steps"></a>`steps` | `int option` | optional instruction step budget |
| <a name="fld-config.occurs_check"></a>`occurs_check` | `PlTerm.occurs_check` | initial ISO `occurs_check` flag |
| <a name="fld-config.builtins"></a>`builtins` | `(string * builtin_fn) list` | extra or overriding built-in handlers |
| <a name="fld-config.wakeup"></a>`wakeup` | `wakeup_hook option` | optional attributed-variable wakeup hook |
| <a name="fld-config.dynamic"></a>`dynamic` | `dynamic_hook option` | optional dynamic predicate dispatcher |

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : config
```

Default configuration: no step limit, `OccursFalse`, standard built-ins,
and no custom wakeup or dynamic hooks.

### <a name="type-outcome"></a>`outcome`

```sml
datatype outcome =
    Success of PlTerm.term list
  | Failure
  | Uncaught of PlTerm.term
  | StepLimit
```

Outcome of running a single query or initialization sequence.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-success"></a>`Success` | `PlTerm.term list` | first solution snapshot of query arguments |
| <a name="con-failure"></a>`Failure` |  | query failed with no solution |
| <a name="con-uncaught"></a>`Uncaught` | `PlTerm.term` | an uncaught `Throw` ball |
| <a name="con-steplimit"></a>`StepLimit` |  | instruction step budget was exhausted |

### <a name="type-all_outcome"></a>`all_outcome`

```sml
datatype all_outcome =
    Solutions of PlTerm.term list list
  | AllUncaught of PlTerm.term * PlTerm.term list list
  | AllStepLimit of PlTerm.term list list
```

Outcome of enumerating all solutions of a query.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-solutions"></a>`Solutions` | `PlTerm.term list list` | all collected solutions in order |
| <a name="con-alluncaught"></a>`AllUncaught` | `PlTerm.term * PlTerm.term list list` | uncaught ball and prior solutions |
| <a name="con-allsteplimit"></a>`AllStepLimit` | `PlTerm.term list list` | step limit hit and prior solutions |

### <a name="type-sol_action"></a>`sol_action`

```sml
datatype sol_action =
    SolStop
  | SolRedo
  | SolTraceRedo
```

Action returned by an interactive solution callback.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-solstop"></a>`SolStop` |  | accept the current solution and unwind choice points |
| <a name="con-solredo"></a>`SolRedo` |  | backtrack for the next solution |
| <a name="con-soltraceredo"></a>`SolTraceRedo` |  | enable debugger tracing and backtrack for the next solution |

### <a name="type-interactive_outcome"></a>`interactive_outcome`

```sml
datatype interactive_outcome =
    InterDone
  | InterFailure
  | InterUncaught of PlTerm.term
  | InterStepLimit
  | InterAborted
  | InterExit of int
```

Outcome of running an interactive query via [`runInteractive`](#val-runinteractive).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-interdone"></a>`InterDone` |  | query ended after accepting a solution |
| <a name="con-interfailure"></a>`InterFailure` |  | query failed or exhausted all solutions |
| <a name="con-interuncaught"></a>`InterUncaught` | `PlTerm.term` | an uncaught exception ball |
| <a name="con-intersteplimit"></a>`InterStepLimit` |  | instruction step budget was exhausted |
| <a name="con-interaborted"></a>`InterAborted` |  | query was aborted by interrupt, debugger, or [`requestAbort`](#val-requestabort) |
| <a name="con-interexit"></a>`InterExit` | `int` | interactive session requested exit with status code |

### <a name="type-interrupt_action"></a>`interrupt_action`

```sml
datatype interrupt_action =
    IntContinue
  | IntAbort
  | IntTrace
  | IntDebug
  | IntBreak
  | IntExit
```

Action returned by an interrupt hook when an asynchronous interrupt is polled.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-intcontinue"></a>`IntContinue` |  | resume execution normally |
| <a name="con-intabort"></a>`IntAbort` |  | abort the running query and unwind to [`InterAborted`](#con-interaborted) |
| <a name="con-inttrace"></a>`IntTrace` |  | enable tracing and resume execution |
| <a name="con-intdebug"></a>`IntDebug` |  | enable debugging and resume execution |
| <a name="con-intbreak"></a>`IntBreak` |  | hook ran a nested break level; resume execution |
| <a name="con-intexit"></a>`IntExit` |  | terminate the session with exit status 0 |

### <a name="type-debug_port"></a>`debug_port`

```sml
datatype debug_port =
    PortCall
  | PortExit
  | PortRedo
  | PortFail
  | PortUnify
  | PortException
```

Byrd 6-port debugger event port.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-portcall"></a>`PortCall` |  | entering a traced predicate invocation |
| <a name="con-portexit"></a>`PortExit` |  | succeeding from a traced predicate invocation |
| <a name="con-portredo"></a>`PortRedo` |  | backtracking back into a traced predicate invocation |
| <a name="con-portfail"></a>`PortFail` |  | exhausting all solutions of a traced predicate invocation |
| <a name="con-portunify"></a>`PortUnify` |  | clause head unified before entering its body |
| <a name="con-portexception"></a>`PortException` |  | exception ball thrown while frame is active |

### <a name="type-debug_frame"></a>`debug_frame`

```sml
type debug_frame = {
  inv : int,
  depth : int,
  pi : Wam.pi,
  goal : PlTerm.term,
  clauseIdx : int option,
  trailMark : int,
  solverMark : int,
  hasAlt : bool
}
```

Snapshot of an active traced call frame passed to the debugger hook.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-debug_frame.inv"></a>`inv` | `int` | monotonic invocation identifier |
| <a name="fld-debug_frame.depth"></a>`depth` | `int` | 1-based call nesting depth |
| <a name="fld-debug_frame.pi"></a>`pi` | `Wam.pi` | qualified predicate indicator |
| <a name="fld-debug_frame.goal"></a>`goal` | `PlTerm.term` | live goal term at the current port |
| <a name="fld-debug_frame.clauseidx"></a>`clauseIdx` | `int option` | 1-based clause index at [`PortUnify`](#con-portunify), else `NONE` |
| <a name="fld-debug_frame.trailmark"></a>`trailMark` | `int` | [`PlTerm`](../str/PlTerm.md) trail watermark captured at [`PortCall`](#con-portcall) |
| <a name="fld-debug_frame.solvermark"></a>`solverMark` | `int` | external solver watermark captured at [`PortCall`](#con-portcall) |
| <a name="fld-debug_frame.hasalt"></a>`hasAlt` | `bool` | `true` when this invocation leaves open choice points |

### <a name="type-debug_cmd"></a>`debug_cmd`

```sml
datatype debug_cmd =
    DbgCreep
  | DbgSkip
  | DbgLeap
  | DbgUp
  | DbgFail
  | DbgRetry of int option
  | DbgAbort
  | DbgNodebug
  | DbgExit
```

Command returned by a Byrd 6-port debugger hook.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dbgcreep"></a>`DbgCreep` |  | continue to the next visible port |
| <a name="con-dbgskip"></a>`DbgSkip` |  | skip ports of descendants until this invocation finishes |
| <a name="con-dbgleap"></a>`DbgLeap` |  | continue running; hook filters for spy points |
| <a name="con-dbgup"></a>`DbgUp` |  | skip until the parent invocation exits or fails |
| <a name="con-dbgfail"></a>`DbgFail` |  | force the current goal to fail |
| <a name="con-dbgretry"></a>`DbgRetry` | `int option` | rewind and retry current (`NONE`) or ancestor (`SOME inv`) frame |
| <a name="con-dbgabort"></a>`DbgAbort` |  | abort the running query cleanly |
| <a name="con-dbgnodebug"></a>`DbgNodebug` |  | turn off debugging and continue running |
| <a name="con-dbgexit"></a>`DbgExit` |  | exit the interactive session with status 0 |

### <a name="exn-stuck"></a>`Stuck`

```sml
exception Stuck of string
```

Raised when the interpreter encounters malformed WAM-lite IR that should
have been rejected by [`WamLint.check`](../sig/WAM_LINT.md#val-check).

### <a name="type-vm"></a>`vm`

```sml
type vm
```

A live WAM-lite interpreter instance initialized for a program.

## Lifecycle and live procedure table

### <a name="val-create"></a>`create`

```sml
val create : Wam.program * config -> vm
```

`create (prog, cfg)` initializes a VM instance for `prog` with
configuration `cfg`.

### <a name="val-createwithsolvertrail"></a>`createWithSolverTrail`

```sml
val createWithSolverTrail : Wam.program * config * solver_trail -> vm
```

`createWithSolverTrail (prog, cfg, trail)` initializes a VM instance for
`prog` with configuration `cfg` and synchronized solver trail `trail`.

### <a name="val-setsolvertrail"></a>`setSolverTrail`

```sml
val setSolverTrail : vm * solver_trail option -> unit
```

`setSolverTrail (vm, trailOpt)` installs or clears the synchronized solver
trail callbacks on `vm`.

### <a name="val-state"></a>`state`

```sml
val state : vm -> PlTerm.state
```

`state vm` returns the underlying [`PlTerm.state`](../sig/PL_TERM.md#type-state) of `vm`.

### <a name="val-stepsused"></a>`stepsUsed`

```sml
val stepsUsed : vm -> int
```

`stepsUsed vm` returns the number of instructions executed by the most
recent query or initialization run on `vm`.

### <a name="val-inferences"></a>`inferences`

```sml
val inferences : vm -> int
```

`inferences vm` returns the total number of procedure calls executed on `vm`.

### <a name="val-resetinferences"></a>`resetInferences`

```sml
val resetInferences : vm -> unit
```

`resetInferences vm` resets `vm`'s logical inference counter to zero.

### <a name="val-loadprocedures"></a>`loadProcedures`

```sml
val loadProcedures : vm * Wam.program -> unit
```

`loadProcedures (vm, unitProg)` installs or replaces procedures from
`unitProg` into `vm` after remapping atom and functor ids.

Existing [`PlTerm.state`](../sig/PL_TERM.md#type-state), dynamic database, streams, flags, tables, and
solver state are preserved in place.

### <a name="val-abolishprocedure"></a>`abolishProcedure`

```sml
val abolishProcedure : vm * Wam.pi -> unit
```

`abolishProcedure (vm, pi)` removes procedure `pi` from `vm`'s live table
if present.

### <a name="val-hasprocedure"></a>`hasProcedure`

```sml
val hasProcedure : vm * Wam.pi -> bool
```

`hasProcedure (vm, pi)` returns `true` iff `pi` is loaded in `vm`.

### <a name="val-allprocedures"></a>`allProcedures`

```sml
val allProcedures : vm -> Wam.pi list
```

`allProcedures vm` returns all loaded predicate indicators in `vm` sorted
by [`Wam.piCompare`](../sig/WAM.md#val-picompare).

### <a name="val-lookupprocedure"></a>`lookupProcedure`

```sml
val lookupProcedure : vm * Wam.pi -> Wam.proc option
```

`lookupProcedure (vm, pi)` returns `SOME proc` for the live remapped
procedure `pi` in `vm`, or `NONE` if absent.

## Batch and interactive execution

### <a name="val-runinit"></a>`runInit`

```sml
val runInit : vm -> outcome
```

`runInit vm` executes all initialization procedures of the program in order.

**Raises** [`Stuck`](#exn-stuck) if an initialization procedure is missing or malformed.

### <a name="val-runfirst"></a>`runFirst`

```sml
val runFirst : vm * Wam.pi * PlTerm.term list -> outcome
```

`runFirst (vm, pi, args)` executes `pi` on `args` and returns the first
solution snapshot or termination status.

**Raises** [`Stuck`](#exn-stuck) if `pi` is missing or arity does not match `args`.

### <a name="val-runall"></a>`runAll`

```sml
val runAll : vm * Wam.pi * PlTerm.term list * int option -> all_outcome
```

`runAll (vm, pi, args, limit)` enumerates solutions of `pi` on `args`
by backtracking, stopping after `n` solutions when `limit` is `SOME n`.

**Raises** [`Stuck`](#exn-stuck) if `pi` is missing or arity does not match `args`.

### <a name="val-runinteractive"></a>`runInteractive`

```sml
val runInteractive :
  vm * Wam.pi * PlTerm.term list
  * ({args : PlTerm.term list, hasMore : bool, choiceDepth : int} -> sol_action)
  -> interactive_outcome
```

`runInteractive (vm, pi, args, onSolution)` runs `pi` on `args`, yielding
each live solution to `onSolution` before unwinding the trail.

`hasMore` is `true` iff live choice points remain; `choiceDepth` is the
current choice-point stack depth. Safe to nest re-entrantly for `break/0`.

**Raises** [`Stuck`](#exn-stuck) if `pi` is missing or arity does not match `args`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-runinteractive.args"></a>`args` | `PlTerm.term list` |  |
| <a name="fld-runinteractive.hasmore"></a>`hasMore` | `bool` |  |
| <a name="fld-runinteractive.choicedepth"></a>`choiceDepth` | `int` |  |

### <a name="val-runprogram"></a>`runProgram`

```sml
val runProgram : Wam.program * config -> outcome
```

`runProgram (prog, cfg)` creates a VM for `prog` and runs its
initialization procedures.

**Raises** [`Stuck`](#exn-stuck) if the program is malformed.

## Interrupts, aborts, and choice-point inspection

### <a name="val-requestinterrupt"></a>`requestInterrupt`

```sml
val requestInterrupt : vm -> unit
```

`requestInterrupt vm` sets the pending asynchronous interrupt flag on `vm`.

### <a name="val-clearinterrupt"></a>`clearInterrupt`

```sml
val clearInterrupt : vm -> unit
```

`clearInterrupt vm` clears any pending interrupt flag on `vm`.

### <a name="val-setinterrupthook"></a>`setInterruptHook`

```sml
val setInterruptHook : vm * (unit -> interrupt_action) option -> unit
```

`setInterruptHook (vm, hookOpt)` installs or clears the callback invoked
when a pending interrupt is polled on `vm`.

### <a name="val-requestabort"></a>`requestAbort`

```sml
val requestAbort : vm -> 'a
```

`requestAbort vm` immediately aborts the active [`runInteractive`](#val-runinteractive) query,
unwinding trail, solver checkpoints, and control stacks to [`InterAborted`](#con-interaborted).

### <a name="val-requestexit"></a>`requestExit`

```sml
val requestExit : vm * int -> 'a
```

`requestExit (vm, code)` immediately exits the active [`runInteractive`](#val-runinteractive)
query with `InterExit code`.

### <a name="val-activechoicepoints"></a>`activeChoicepoints`

```sml
val activeChoicepoints : vm -> (int * Wam.pi) list
```

`activeChoicepoints vm` returns active `(choiceId, pi)` choice points from
innermost to outermost.

## Byrd 6-port debugger

### <a name="val-setdebughook"></a>`setDebugHook`

```sml
val setDebugHook : vm * (debug_port * debug_frame * debug_frame list -> debug_cmd) option -> unit
```

`setDebugHook (vm, hookOpt)` installs or clears the Byrd 6-port debugger
callback on `vm`.

### <a name="val-setdebugactive"></a>`setDebugActive`

```sml
val setDebugActive : vm * bool -> unit
```

`setDebugActive (vm, active)` enables or disables Byrd 6-port tracing on
`vm`; when `false`, procedure entry uses the zero-overhead fast path.

### <a name="val-isdebugactive"></a>`isDebugActive`

```sml
val isDebugActive : vm -> bool
```

`isDebugActive vm` returns `true` iff Byrd 6-port debugging is active on `vm`.

### <a name="val-debugstack"></a>`debugStack`

```sml
val debugStack : vm -> debug_frame list
```

`debugStack vm` returns the active traced call frames from innermost to
outermost.

### <a name="val-lastexception"></a>`lastException`

```sml
val lastException : vm -> PlTerm.term option
```

`lastException vm` returns the most recent exception ball observed at
[`PortException`](#con-portexception), or `NONE` if none has been recorded.

---

<sub>Generated by runedoc from lib/language/prolog/wam/wam\_interp\_sig.sml; do not edit.</sub>

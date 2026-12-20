(* Reference CPS/backtracking interpreter for WAM-lite programs
   (docs/plans/language/prolog.md, D18 and M7).

   Executes `Wam.program` directly over `PlTerm` with choice-point failure
   continuations, cut levels, an explicit catcher stack for `Catch`/`Throw`,
   a prompt stack and forward-trail capture/replay for `Reset`/`Shift`,
   attributed-variable wakeup hooks, and pluggable built-in and dynamic-DB
   dispatch.

   Area: Compiler and languages *)
signature WAM_INTERP =
sig
  (* Outcome of executing a single built-in operation. *)
  datatype builtin_result =
      BuiltinOk of PlTerm.term option  (* succeeded with an optional result term *)
    | BuiltinFail                      (* failed and triggered backtracking *)
    | BuiltinThrow of PlTerm.term      (* raised a Prolog exception ball *)

  (* A deterministic built-in handler invoked by `Wam.Builtin`. *)
  type builtin_fn = PlTerm.state * PlTerm.term list -> builtin_result

  (* Attributed-variable wakeup hook invoked at control boundaries with the
     state, pending wakeups, success continuation, and failure continuation. *)
  type wakeup_hook =
    PlTerm.state * PlTerm.wakeup list * ((unit -> unit) -> unit) * (unit -> unit) -> unit

  (* Dynamic predicate dispatch hook for procedures marked `dynamic = true`. *)
  type dynamic_hook =
    PlTerm.state * Wam.pi * PlTerm.term list * ((unit -> unit) -> unit) * (unit -> unit) -> unit

  (* Synchronized external solver trail callbacks invoked in lockstep with
     Prolog choice points and backtracking. *)
  type solver_trail = {
    mark : unit -> int,      (* capture the current solver trail watermark *)
    restore : int -> unit    (* rewind solver state to a prior watermark *)
  }

  (* Interpreter configuration options. *)
  type config = {
    steps : int option,                  (* optional instruction step budget *)
    occurs_check : PlTerm.occurs_check,  (* initial ISO `occurs_check` flag *)
    builtins : (string * builtin_fn) list, (* extra or overriding built-in handlers *)
    wakeup : wakeup_hook option,         (* optional attributed-variable wakeup hook *)
    dynamic : dynamic_hook option        (* optional dynamic predicate dispatcher *)
  }

  (* Default configuration: no step limit, `OccursFalse`, standard built-ins,
     and no custom wakeup or dynamic hooks. *)
  val defaultConfig : config

  (* Outcome of running a single query or initialization sequence. *)
  datatype outcome =
      Success of PlTerm.term list  (* first solution snapshot of query arguments *)
    | Failure                      (* query failed with no solution *)
    | Uncaught of PlTerm.term      (* an uncaught `Throw` ball *)
    | StepLimit                    (* instruction step budget was exhausted *)

  (* Outcome of enumerating all solutions of a query. *)
  datatype all_outcome =
      Solutions of PlTerm.term list list                   (* all collected solutions in order *)
    | AllUncaught of PlTerm.term * PlTerm.term list list   (* uncaught ball and prior solutions *)
    | AllStepLimit of PlTerm.term list list                (* step limit hit and prior solutions *)

  (* Action returned by an interactive solution callback. *)
  datatype sol_action =
      SolStop       (* accept the current solution and unwind choice points *)
    | SolRedo       (* backtrack for the next solution *)
    | SolTraceRedo  (* enable debugger tracing and backtrack for the next solution *)

  (* Outcome of running an interactive query via `runInteractive`. *)
  datatype interactive_outcome =
      InterDone                   (* query ended after accepting a solution *)
    | InterFailure                (* query failed or exhausted all solutions *)
    | InterUncaught of PlTerm.term (* an uncaught exception ball *)
    | InterStepLimit              (* instruction step budget was exhausted *)
    | InterAborted                (* query was aborted by interrupt, debugger, or `requestAbort` *)
    | InterExit of int            (* interactive session requested exit with status code *)

  (* Action returned by an interrupt hook when an asynchronous interrupt is polled. *)
  datatype interrupt_action =
      IntContinue  (* resume execution normally *)
    | IntAbort     (* abort the running query and unwind to `InterAborted` *)
    | IntTrace     (* enable tracing and resume execution *)
    | IntDebug     (* enable debugging and resume execution *)
    | IntBreak     (* hook ran a nested break level; resume execution *)
    | IntExit      (* terminate the session with exit status 0 *)

  (* Byrd 6-port debugger event port. *)
  datatype debug_port =
      PortCall       (* entering a traced predicate invocation *)
    | PortExit       (* succeeding from a traced predicate invocation *)
    | PortRedo       (* backtracking back into a traced predicate invocation *)
    | PortFail       (* exhausting all solutions of a traced predicate invocation *)
    | PortUnify      (* clause head unified before entering its body *)
    | PortException  (* exception ball thrown while frame is active *)

  (* Snapshot of an active traced call frame passed to the debugger hook. *)
  type debug_frame = {
    inv : int,               (* monotonic invocation identifier *)
    depth : int,             (* 1-based call nesting depth *)
    pi : Wam.pi,             (* qualified predicate indicator *)
    goal : PlTerm.term,      (* live goal term at the current port *)
    clauseIdx : int option,  (* 1-based clause index at `PortUnify`, else `NONE` *)
    trailMark : int,         (* `PlTerm` trail watermark captured at `PortCall` *)
    solverMark : int,        (* external solver watermark captured at `PortCall` *)
    hasAlt : bool            (* `true` when this invocation leaves open choice points *)
  }

  (* Command returned by a Byrd 6-port debugger hook. *)
  datatype debug_cmd =
      DbgCreep               (* continue to the next visible port *)
    | DbgSkip                (* skip ports of descendants until this invocation finishes *)
    | DbgLeap                (* continue running; hook filters for spy points *)
    | DbgUp                  (* skip until the parent invocation exits or fails *)
    | DbgFail                (* force the current goal to fail *)
    | DbgRetry of int option (* rewind and retry current (`NONE`) or ancestor (`SOME inv`) frame *)
    | DbgAbort               (* abort the running query cleanly *)
    | DbgNodebug             (* turn off debugging and continue running *)
    | DbgExit                (* exit the interactive session with status 0 *)

  (* Raised when the interpreter encounters malformed WAM-lite IR that should
     have been rejected by `WamLint.check`. *)
  exception Stuck of string

  (* A live WAM-lite interpreter instance initialized for a program. *)
  type vm

  (* ---- Lifecycle and live procedure table ---- *)

  (* `create (prog, cfg)` initializes a VM instance for `prog` with
     configuration `cfg`. *)
  val create : Wam.program * config -> vm

  (* `createWithSolverTrail (prog, cfg, trail)` initializes a VM instance for
     `prog` with configuration `cfg` and synchronized solver trail `trail`. *)
  val createWithSolverTrail : Wam.program * config * solver_trail -> vm

  (* `setSolverTrail (vm, trailOpt)` installs or clears the synchronized solver
     trail callbacks on `vm`. *)
  val setSolverTrail : vm * solver_trail option -> unit

  (* `state vm` returns the underlying `PlTerm.state` of `vm`. *)
  val state : vm -> PlTerm.state

  (* `stepsUsed vm` returns the number of instructions executed by the most
     recent query or initialization run on `vm`. *)
  val stepsUsed : vm -> int

  (* `inferences vm` returns the total number of procedure calls executed on `vm`. *)
  val inferences : vm -> int

  (* `resetInferences vm` resets `vm`'s logical inference counter to zero. *)
  val resetInferences : vm -> unit

  (* `loadProcedures (vm, unitProg)` installs or replaces procedures from
     `unitProg` into `vm` after remapping atom and functor ids.

     Existing `PlTerm.state`, dynamic database, streams, flags, tables, and
     solver state are preserved in place. *)
  val loadProcedures : vm * Wam.program -> unit

  (* `abolishProcedure (vm, pi)` removes procedure `pi` from `vm`'s live table
     if present. *)
  val abolishProcedure : vm * Wam.pi -> unit

  (* `hasProcedure (vm, pi)` returns `true` iff `pi` is loaded in `vm`. *)
  val hasProcedure : vm * Wam.pi -> bool

  (* `allProcedures vm` returns all loaded predicate indicators in `vm` sorted
     by `Wam.piCompare`. *)
  val allProcedures : vm -> Wam.pi list

  (* `lookupProcedure (vm, pi)` returns `SOME proc` for the live remapped
     procedure `pi` in `vm`, or `NONE` if absent. *)
  val lookupProcedure : vm * Wam.pi -> Wam.proc option

  (* ---- Batch and interactive execution ---- *)

  (* `runInit vm` executes all initialization procedures of the program in order.

     Raises: `Stuck` if an initialization procedure is missing or malformed. *)
  val runInit : vm -> outcome

  (* `runFirst (vm, pi, args)` executes `pi` on `args` and returns the first
     solution snapshot or termination status.

     Raises: `Stuck` if `pi` is missing or arity does not match `args`. *)
  val runFirst : vm * Wam.pi * PlTerm.term list -> outcome

  (* `runAll (vm, pi, args, limit)` enumerates solutions of `pi` on `args`
     by backtracking, stopping after `n` solutions when `limit` is `SOME n`.

     Raises: `Stuck` if `pi` is missing or arity does not match `args`. *)
  val runAll : vm * Wam.pi * PlTerm.term list * int option -> all_outcome

  (* `runInteractive (vm, pi, args, onSolution)` runs `pi` on `args`, yielding
     each live solution to `onSolution` before unwinding the trail.

     `hasMore` is `true` iff live choice points remain; `choiceDepth` is the
     current choice-point stack depth. Safe to nest re-entrantly for `break/0`.

     Raises: `Stuck` if `pi` is missing or arity does not match `args`. *)
  val runInteractive :
    vm * Wam.pi * PlTerm.term list
    * ({args : PlTerm.term list, hasMore : bool, choiceDepth : int} -> sol_action)
    -> interactive_outcome

  (* `runProgram (prog, cfg)` creates a VM for `prog` and runs its
     initialization procedures.

     Raises: `Stuck` if the program is malformed. *)
  val runProgram : Wam.program * config -> outcome

  (* ---- Interrupts, aborts, and choice-point inspection ---- *)

  (* `requestInterrupt vm` sets the pending asynchronous interrupt flag on `vm`. *)
  val requestInterrupt : vm -> unit

  (* `clearInterrupt vm` clears any pending interrupt flag on `vm`. *)
  val clearInterrupt : vm -> unit

  (* `setInterruptHook (vm, hookOpt)` installs or clears the callback invoked
     when a pending interrupt is polled on `vm`. *)
  val setInterruptHook : vm * (unit -> interrupt_action) option -> unit

  (* `requestAbort vm` immediately aborts the active `runInteractive` query,
     unwinding trail, solver checkpoints, and control stacks to `InterAborted`. *)
  val requestAbort : vm -> 'a

  (* `requestExit (vm, code)` immediately exits the active `runInteractive`
     query with `InterExit code`. *)
  val requestExit : vm * int -> 'a

  (* `activeChoicepoints vm` returns active `(choiceId, pi)` choice points from
     innermost to outermost. *)
  val activeChoicepoints : vm -> (int * Wam.pi) list

  (* ---- Byrd 6-port debugger ---- *)

  (* `setDebugHook (vm, hookOpt)` installs or clears the Byrd 6-port debugger
     callback on `vm`. *)
  val setDebugHook : vm * (debug_port * debug_frame * debug_frame list -> debug_cmd) option -> unit

  (* `setDebugActive (vm, active)` enables or disables Byrd 6-port tracing on
     `vm`; when `false`, procedure entry uses the zero-overhead fast path. *)
  val setDebugActive : vm * bool -> unit

  (* `isDebugActive vm` returns `true` iff Byrd 6-port debugging is active on `vm`. *)
  val isDebugActive : vm -> bool

  (* `debugStack vm` returns the active traced call frames from innermost to
     outermost. *)
  val debugStack : vm -> debug_frame list

  (* `lastException vm` returns the most recent exception ball observed at
     `PortException`, or `NONE` if none has been recorded. *)
  val lastException : vm -> PlTerm.term option
end

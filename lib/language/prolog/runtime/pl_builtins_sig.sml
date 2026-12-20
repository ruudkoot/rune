(* Central Prolog runtime environment and built-in predicate dispatcher
   (docs/plans/language/prolog.md, M11, M12, M17, M19-M26).

   Bundles `PlTerm.state`, `PlIo.state`, `PlDb.state`, `PlSolvers.state`,
   `PlTabling.state`, live `PlOp.table`, `PlLexer.char_conv`, and ISO/extension
   Prolog flags into one `runtime_env`, and dispatches every deterministic and
   semidet ISO Core, SWI-7 string/dict, attributed variable, CLP(B/Q/R/FD),
   CHR, and SLG tabling runtime primitive.

   Area: Compiler and languages *)
signature PL_BUILTINS =
sig
  (* ---- Types and exceptions ---- *)

  (* Raised by `halt/0,1` when a custom halt hook is installed for in-process testing. *)
  exception Halted of int

  (* Central mutable runtime environment for a Prolog execution instance. *)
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

  (* ---- Environment lifecycle ---- *)

  (* `createEnv ()` creates a strict ISO/IEC 13211-1..4 runtime environment.

     Connects `PlDb`'s mutation hook to `PlTabling.invalidatePi` automatically. *)
  val createEnv : unit -> runtime_env

  (* `createSwiEnv ()` creates a runtime environment with all SWI-Prolog parity
     extensions enabled. *)
  val createSwiEnv : unit -> runtime_env

  (* `createEnvWithTerm (st, swiMode)` wraps an existing `PlTerm.state` in a
     complete `runtime_env`, enabling SWI extensions when `swiMode = true`. *)
  val createEnvWithTerm : PlTerm.state * bool -> runtime_env

  (* `hasExtension (env, ext)` is `true` iff extension name `ext` is enabled in `env`. *)
  val hasExtension : runtime_env * string -> bool

  (* `enableExtension (env, ext)` enables extension `ext` and merges its standard
     operators into `#ops env`. *)
  val enableExtension : runtime_env * string -> unit

  (* `arithConfig env` returns the `PlArith.config` derived from `env`'s flags. *)
  val arithConfig : runtime_env -> PlArith.config

  (* `parserState env` builds a live `PlParser.state` from `env`'s operators,
     character conversion table, and lexical flags. *)
  val parserState : runtime_env -> PlParser.state

  (* ---- Prolog flags ---- *)

  (* `getFlag (env, name)` returns `SOME valTerm` for known Prolog flag `name`,
     or `NONE` if unknown. *)
  val getFlag : runtime_env * string -> PlTerm.term option

  (* `setFlag (env, name, valTerm)` updates Prolog flag `name` in `env`.

     Raises: `PlArith.IsoError` on read-only flags, unknown flags, or invalid values. *)
  val setFlag : runtime_env * string * PlTerm.term -> unit

  (* `allFlags env` returns all active `(flagName, valTerm)` pairs sorted by name. *)
  val allFlags : runtime_env -> (string * PlTerm.term) list

  (* ---- Backtrackable dict and solver trail hooks ---- *)

  (* `dictTrailMark env` returns the current backtrackable dict trail depth. *)
  val dictTrailMark : runtime_env -> int

  (* `dictTrailUndo (env, mark)` unwinds `b_set_dict/3` mutations back to `mark`. *)
  val dictTrailUndo : runtime_env * int -> unit

  (* `solverTrailHooks env` returns synchronized `{mark, restore}` callbacks
     checkpointing and restoring `PlSolvers` together with `b_set_dict/3`. *)
  val solverTrailHooks : runtime_env -> {mark : unit -> int, restore : int -> unit}

  (* ---- REPL, portray, statistics, and protocol hooks ---- *)

  (* `setReplCallback (env, cbOpt)` installs or clears the callback invoked by
     `$repl_call/2`. *)
  val setReplCallback : runtime_env * (string * PlTerm.term list -> WamInterp.builtin_result) option -> unit

  (* `setStatsProvider (env, provOpt)` installs or clears the live inference
     counter provider read by `statistics/0,2`. *)
  val setStatsProvider : runtime_env * (unit -> {inferences : int}) option -> unit

  (* `setPortrayCallback (env, cbOpt)` installs or clears the `portray/1`
     formatting callback consulted by `portrayTerm`, `write_term/3`, and `~p`. *)
  val setPortrayCallback : runtime_env * (PlTerm.term -> string option) option -> unit

  (* `portrayTerm (env, term)` invokes the installed `portray/1` callback on
     `term`, returning `SOME text` if portrayed or `NONE` otherwise. *)
  val portrayTerm : runtime_env * PlTerm.term -> string option

  (* `setProtocolWriter (env, writerOpt)` installs or clears a custom sink for
     `protocolWrite` (overriding any open `protocol/1` file stream). *)
  val setProtocolWriter : runtime_env * (string -> unit) option -> unit

  (* `protocolWrite (env, text)` strips ANSI escape sequences from `text` and
     mirrors the result to the active `protocol/1` log or custom writer. *)
  val protocolWrite : runtime_env * string -> unit

  (* `isProtocolActive env` returns `true` iff a `protocol/1` log file or
     custom protocol writer is currently active on `env`. *)
  val isProtocolActive : runtime_env -> bool

  (* `closeProtocol env` flushes and closes any open `protocol/1` transcript
     file on `env`. *)
  val closeProtocol : runtime_env -> unit

  (* `stripAnsi text` removes ANSI CSI, OSC, and escape sequences from `text`. *)
  val stripAnsi : string -> string

  (* ---- Built-in dispatch and WAM integration ---- *)

  (* `dispatch (env, name, args)` executes named built-in `name` on `args`,
     returning a `WamInterp.builtin_result`. *)
  val dispatch : runtime_env * string * PlTerm.term list -> WamInterp.builtin_result

  (* `allBuiltinNames` lists every built-in name handled by `dispatch` in
     deterministic order. *)
  val allBuiltinNames : string list

  (* `asWamBuiltins env` produces a `(name * WamInterp.builtin_fn) list` table
     suitable for `WamInterp.config`. *)
  val asWamBuiltins : runtime_env -> (string * WamInterp.builtin_fn) list
end

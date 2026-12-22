(* Direct `ScmCore` to Rune `Mid.program` lowering with CPS (`Proc0`..`Proc4`,
   `ProcN`, `CaseLam`, `MultiVal`), selective direct-style twins with error-flag
   bailout (`D19`), flat `ScmVal` (`D20`), and frozen SML support-layer linking
   (docs/plans/language/scheme.md, D19-D22, M8, M9, M10, M24).

   Constructs `Mid.program` values directly in SML without passing through
   `MidText` parsing, registers `real_num`, `scm_val`, `proc_val`, `winder`,
   `cont_val`, `promise_state`, and `scm_opaque` via `Ty.bindDatatypeDirect`
   with alphabetical constructor tags matching `ScmVal`, and supports both
   standalone whole-program compilation and separate compilation into
   `Link.unitCode` units linked against `ScmSupportAbi` layers.

   Area: Compiler and languages *)
signature SCM_TO_MID =
sig
  (* ---- Types and exceptions ---- *)

  (* Raised when a `ScmCore` program cannot be lowered (for example, an
     undeclared global slot or missing support symbol). *)
  exception LowerError of string

  (* Registered `Ty` stamps and type handles matching `ScmVal`. *)
  type scm_types = {
    realNumTy : Ty.ty,    (* `Mid` type `real_num` *)
    scmTy : Ty.ty,        (* `Mid` type `scm_val` *)
    procTy : Ty.ty,       (* `Mid` type `proc_val` *)
    winderTy : Ty.ty,     (* `Mid` type `winder` *)
    contTy : Ty.ty,       (* `Mid` type `cont_val` *)
    promiseTy : Ty.ty,    (* `Mid` type `promise_state` *)
    opaqueTy : Ty.ty,     (* `Mid` type `scm_opaque` *)
    kTy : Ty.ty           (* `Mid` continuation type `scm_val -> unit` *)
  }

  (* Procedure imported from an earlier compiled Scheme unit during separate
     compilation. *)
  type imported_proc = {
    lib : ScmCore.lib_ref,
    slot : int,
    cpsKey : Link.key,
    directKey : Link.key option,
    arity : ScmCore.arity,
    contFree : bool,
    total : bool
  }

  (* Procedure exported by a compiled Scheme unit for downstream units. *)
  type exported_proc = {
    lib : ScmCore.lib_ref,
    slot : int,
    cpsKey : Link.key,
    directKey : Link.key option,
    arity : ScmCore.arity,
    contFree : bool,
    total : bool
  }

  (* Global variable slot imported from an earlier compiled Scheme unit. *)
  type imported_global = {
    lib : ScmCore.lib_ref,
    slot : int,
    key : Link.key
  }

  (* Global variable slot exported by a compiled Scheme unit. *)
  type exported_global = {
    lib : ScmCore.lib_ref,
    slot : int,
    key : Link.key
  }

  (* Top-level execution mode emitted in the program's final `Mid.Do`. *)
  datatype entry_mode =
      EntryRun       (* execute `init`, flush ports, and return `unit` *)
    | EntryPrint     (* execute `init`, print non-void result via `rt_write_val`, flush, and return `unit` *)
    | EntryLibrary   (* library unit: initialize globals/init without printing and chain to next unit *)

  (* Options controlling `ScmCore` to `Mid` lowering. *)
  type options = {
    support : ScmSupportAbi.layer option,     (* frozen `bin/rscheme.support.layer` *)
    evalSupport : ScmSupportAbi.layer option, (* optional `bin/rscheme.eval.layer` *)
    optOptions : ScmOpt.options,              (* `ScmOpt` pass configuration *)
    importedProcs : imported_proc list,       (* procedures imported from earlier units *)
    importedGlobals : imported_global list,   (* global slots imported from earlier units *)
    entry : entry_mode,                       (* top-level entry execution mode *)
    initRuntime : bool                        (* call `ScmSupport.rt_init ()` at entry *)
  }

  (* Default lowering options (`EntryRun`, `initRuntime = true`, `ScmOpt.defaultOptions`). *)
  val defaultOptions : options

  (* Feature toggle enabling `Mid.JoinRec` loop lowering with unboxed `Ty.int`/`Ty.real`
     accumulators (default `true`; overridden by `RSCHEME_NO_JOINREC=1`). *)
  val joinRecLoops : bool ref

  (* Result of lowering a `ScmCore.program` directly to `Mid.program`. *)
  type lowered = {
    mid : Mid.program,
    imports : (int * Link.key * Mid.scheme * bool) list,
    exports : (int * string) list,
    procExports : {
      lib : ScmCore.lib_ref,
      slot : int,
      cpsName : string,
      directName : string option,
      arity : ScmCore.arity,
      contFree : bool,
      total : bool
    } list,
    globalExports : (ScmCore.lib_ref * int * int) list,
    evalReachable : bool,
    scmTypes : scm_types
  }

  (* Options for separate compilation into a `Link.unitCode`. *)
  type unit_options = {
    identity : string, (* unique unit identity used in `Link.key` *)
    lower : options    (* lowering options *)
  }

  (* ---- Lowering and compilation ---- *)

  (* `registerScmTypes ()` allocates fresh `Ty` stamps for `ScmVal`'s runtime
     datatypes and registers them via `Ty.bindDatatypeDirect` with exact
     alphabetical constructor tags. *)
  val registerScmTypes : unit -> scm_types

  (* `exportNumber name` computes a deterministic link-table export number
     above `65536` from export label `name`. *)
  val exportNumber : string -> int

  (* `lower (opts, prog)` optimizes `prog` via `ScmOpt` and lowers it directly
     into a `Mid.program` and its import/export tables without `MidText`.

     Raises: `LowerError` if `prog` references an undeclared global or missing
     support symbol. *)
  val lower : options * ScmCore.program -> lowered

  (* `compileUnit (uopts, prog)` lowers `prog` in separate-compilation mode,
     compiles it through `MidPipeline` to bytecode for `CompilerSettings.target`,
     and returns the resulting `Link.unitCode` with exported procedure/global
     keys and `evalReachable` metadata.

     Raises: `LowerError` if lowering fails or export numbers collide. *)
  val compileUnit : unit_options * ScmCore.program -> {
    unit : Link.unitCode,
    procs : exported_proc list,
    globals : exported_global list,
    evalReachable : bool
  }

  (* `compileAndLinkWhole (opts, prog, outPath)` compiles `prog` as a unit,
     links it with `support` (and `evalSupport` when `evalReachable` is `true`),
     and writes the executable `.rbc` file to `outPath`.

     Raises: `LowerError` if lowering or linking fails. *)
  val compileAndLinkWhole : options * ScmCore.program * string -> unit
end

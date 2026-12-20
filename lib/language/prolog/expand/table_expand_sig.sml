(* Compiler front end for SLG tabling (`:- table/1`) and incremental dynamic
   predicates (`:- dynamic/1 as incremental`).

   Parses variant, answer-subsumption, incremental, and monotonic tabling
   directives, cleanly rejects unsupported `subsumptive` tabling (deferred per
   D14), and lowers each tabled predicate into a worker predicate and a
   `'$table_call'/3` wrapper invoking the SLG tabling runtime driver.

   Area: Compiler and languages *)
signature PL_TABLE_EXPAND =
sig
  (* Raised when a tabling or incremental dynamic directive is invalid. *)
  exception TableError of {span : PlSource.span, kind : string, message : string}

  (* Predicate reference `P/Arity` with optional module qualifier. *)
  type pred_ref = {
    module : string option,
    name : string,
    arity : int
  }

  (* Mode specifier for a single argument of a mode-directed tabled predicate. *)
  datatype arg_mode =
      ModeIndex                 (* `+`, `_`, or `index` variant key argument *)
    | ModeOut                   (* `-` non-indexed output argument *)
    | ModeMin                   (* `min` minimum answer subsumption *)
    | ModeMax                   (* `max` maximum answer subsumption *)
    | ModeSum                   (* `sum` additive answer subsumption *)
    | ModeFirst                 (* `first` retain first answer *)
    | ModeLast                  (* `last` retain last answer *)
    | ModeLattice of pred_ref   (* `lattice(P/3)` user-defined join lattice *)
    | ModePo of pred_ref        (* `po(P/2)` user-defined partial order *)

  (* Parsed specification of a single tabled predicate. *)
  type table_spec = {
    module : string option,
    name : string,
    arity : int,
    modes : arg_mode list option,
    incremental : bool,
    monotonic : bool,
    span : PlSource.span
  }

  (* Parsed specification of an incremental or monotonic dynamic predicate. *)
  type incr_dynamic_spec = {
    module : string option,
    name : string,
    arity : int,
    incremental : bool,
    monotonic : bool,
    span : PlSource.span
  }

  (* Result of expanding tabling and incremental dynamic declarations. *)
  type result = {
    items : PlAst.program_item list,
    tabled : table_spec list,
    incrementalDynamics : incr_dynamic_spec list
  }

  (* `workerName name` is the internal worker functor name for `name`. *)
  val workerName : string -> string

  (* `parseTableDirective (arg, sp)` parses a `:- table/1` directive argument.

     Supports comma-separated conjunctions, lists, `Name/Arity`, `Name//Arity`,
     mode-directed heads `Name(M1, ..., Mn)`, and `as` options (`variant`,
     `incremental`, `monotonic`).

     Raises: `TableError` if the directive is malformed or requests
     `subsumptive` tabling. *)
  val parseTableDirective : PlAst.term * PlSource.span -> table_spec list

  (* `parseIncrDynamicDirective (arg, sp)` parses incremental dynamic specs.

     Returns `NONE` when `arg` contains no `as` annotations, or `SOME specs`
     listing the incremental or monotonic dynamic predicates found.

     Raises: `TableError` on invalid `as` options or malformed indicators. *)
  val parseIncrDynamicDirective : PlAst.term * PlSource.span -> incr_dynamic_spec list option

  (* `specToTerm spec` encodes `spec` as a Prolog metadata term.

     The resulting term is passed as the first argument to `'$table_call'/3`
     and `'$table_register'/2`. *)
  val specToTerm : table_spec -> PlAst.term

  (* `expandItems items` expands all tabling and incremental dynamic directives
     in `items`.

     Renames clauses of each tabled predicate `p/n` to `'$tabled_worker$p'/n`,
     emits `p(A1..An) :- '$table_call'(Spec, p(A1..An), '$tabled_worker$p'(A1..An))`
     wrappers, and emits IDG annotations for incremental dynamic predicates.

     Raises: `TableError` on malformed, unsupported, or conflicting directives. *)
  val expandItems : PlAst.program_item list -> result

  (* `formatError {span, kind, message}` formats a tabling error diagnostic. *)
  val formatError : {span : PlSource.span, kind : string, message : string} -> string
end

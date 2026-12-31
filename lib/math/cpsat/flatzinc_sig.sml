(* Complete FlatZinc 2.0 lexer, parser, CP-SAT flattener, and solution checker.

   Parses FlatZinc 2.0 source strings bounded by `CpSatLimits.t`, flattens
   standard FlatZinc 2.0 predicates, set constraints via Boolean vectors, and
   custom OR-Tools mznlib globals into `CpModel.t`, independently verifies
   candidate assignments against the parsed AST, and formats MiniZinc output.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/flatzinc` (`Parser`, `Model`,
   `CpModelFzSolver`, `CheckSolution`).

   See also: `CP_MODEL`, `CP_SOLVER`, `CPSAT_LIMITS`, `CPSAT_ERROR` *)
signature FLATZINC =
sig
  (* ---- FlatZinc 2.0 Abstract Syntax Tree ---- *)

  (* Declared domain of a FlatZinc variable or set element universe. *)
  datatype fz_domain =
      DomBool                             (* Boolean variable domain (`false..true`). *)
    | DomAllInt                           (* Unbounded integer declaration (`var int`). *)
    | DomIntRange of IntInf.int * IntInf.int (* Closed integer interval `lo..hi`. *)
    | DomIntSet of IntInf.int list        (* Explicit finite integer value list `{v1, ...}`. *)
    | DomFloat                            (* Unbounded float declaration (`var float`). *)
    | DomFloatRange of real * real        (* Closed floating-point interval `lo..hi`. *)
    | DomSetOf of fz_domain               (* Set-of-integers domain (`var set of dom`). *)

  (* FlatZinc 2.0 scalar, set, array, or identifier expression. *)
  datatype expr =
      EBool of bool                       (* Boolean literal `true` or `false`. *)
    | EInt of IntInf.int                  (* Exact integer literal. *)
    | EFloat of real                      (* Floating-point literal. *)
    | EString of string                   (* Double-quoted string literal. *)
    | ESetRange of IntInf.int * IntInf.int (* Closed integer set range `lo..hi`. *)
    | ESetLit of IntInf.int list          (* Explicit integer set literal `{v1, ...}`. *)
    | EIdent of string                    (* Parameter or variable identifier. *)
    | EArrayAccess of string * IntInf.int (* Indexed array element `arr[idx]`. *)
    | EArrayLit of expr list              (* Flat array literal `[e1, ...]`. *)

  (* Structured FlatZinc annotation attached to variables, constraints, or solve items. *)
  datatype ann =
      AnnAtom of string                   (* Bare annotation identifier (e.g., `output_var`). *)
    | AnnCall of string * ann list        (* Parameterized annotation `name(a1, ...)`. *)
    | AnnExpr of expr                     (* Expression argument inside an annotation. *)
    | AnnArray of ann list                (* Array of annotation items `[a1, ...]`. *)

  (* Predicate header declaration `predicate name(params);`. *)
  type pred_decl = {
    name : string,                  (* Declared predicate identifier. *)
    params : (string * string) list (* Parameter `(typeText, paramName)` pairs. *)
  }

  (* Parameter declaration `ty : name = value;`. *)
  type par_decl = {
    name : string,                            (* Parameter identifier. *)
    ty : string,                              (* Base type tag (`bool`, `int`, `float`, `set of int`). *)
    indexRange : (IntInf.int * IntInf.int) option, (* Optional 1D array index range `lo..hi`. *)
    value : expr                              (* Parameter value expression. *)
  }

  (* Variable or variable-array declaration with annotations and optional alias RHS. *)
  type var_decl = {
    name : string,                            (* Variable or array identifier. *)
    domain : fz_domain,                       (* Scalar or element domain specification. *)
    isArray : bool,                           (* `true` for array declarations, `false` for scalars. *)
    indexRange : (IntInf.int * IntInf.int) option, (* Optional 1D array index range `lo..hi`. *)
    annotations : ann list,                   (* Attached `::` annotations. *)
    rhs : expr option                         (* Optional defining expression or array literal. *)
  }

  (* Constraint item `constraint name(args) annotations;`. *)
  type constraint_decl = {
    name : string,          (* Constraint predicate name. *)
    args : expr list,       (* Argument expressions in declaration order. *)
    annotations : ann list  (* Attached `::` annotations. *)
  }

  (* Optimization or satisfaction goal of a FlatZinc `solve` item. *)
  datatype solve_goal =
      Satisfy          (* Pure constraint satisfaction (`solve satisfy;`). *)
    | Minimize of expr (* Minimize objective expression (`solve minimize e;`). *)
    | Maximize of expr (* Maximize objective expression (`solve maximize e;`). *)

  (* Solve item carrying the goal and search or warm-start annotations. *)
  type solve_decl = {
    goal : solve_goal,      (* Satisfaction or optimization objective. *)
    annotations : ann list  (* Search strategy and warm-start annotations. *)
  }

  (* Complete immutable parsed FlatZinc 2.0 model AST. *)
  type model = {
    predicates : pred_decl list,       (* Predicate declarations in file order. *)
    parameters : par_decl list,        (* Parameter definitions in file order. *)
    variables : var_decl list,         (* Variable declarations in file order. *)
    constraints : constraint_decl list, (* Constraint applications in file order. *)
    solve : solve_decl                 (* Required terminal `solve` item. *)
  }

  (* ---- Flattening, Solving, Verification, and Formatting ---- *)

  (* Concrete value assigned to a FlatZinc scalar variable in a solution. *)
  datatype sol_val =
      SolBool of bool             (* Assigned Boolean value. *)
    | SolInt of IntInf.int        (* Assigned exact integer value. *)
    | SolIntSet of IntInf.int list (* Assigned sorted integer set value. *)

  (* Abstract flattened FlatZinc model linking a `CpModel.t` to original variable names. *)
  type flattened

  (* Complete FlatZinc solve outcome with extracted variable values and CP-SAT response. *)
  type solution = {
    status : CpSolver.status,             (* Solver termination status. *)
    values : (string * sol_val) list,     (* Extracted scalar variable assignments (empty if none). *)
    objectiveValue : real option,         (* Objective value for optimization models, else `NONE`. *)
    cpResponse : CpSolver.response        (* Underlying `CpSolver.response` and counters. *)
  }

  (* `parse lim text` lexes and parses FlatZinc 2.0 source `text` enforcing `lim`.

     Raises: `CpSatError.Error` (`CodecError` or `LimitExceeded`) on syntax errors or cap violations. *)
  val parse : CpSatLimits.t -> string -> model

  (* `flatten lim model` flattens `model` into a `flattened` CP-SAT representation under `lim`.

     Supports standard FlatZinc 2.0 constraints, Boolean-vector set encodings,
     half-reified constraints, search annotations, and custom OR-Tools mznlib globals.

     Raises: `CpSatError.Error` on unsupported predicates, malformed arguments, or exceeded limits. *)
  val flatten : CpSatLimits.t -> model -> flattened

  (* `cpModel fl` extracts the compiled immutable `CpModel.t` from `fl`. *)
  val cpModel : flattened -> CpModel.t

  (* `toCpModel lim model` flattens `model` under `lim` and returns its `CpModel.t`.

     Raises: `CpSatError.Error` on malformed constraints, unsupported predicates, or exceeded limits. *)
  val toCpModel : CpSatLimits.t -> model -> CpModel.t

  (* `extractSolution (fl, cpSol)` decodes CP-SAT solution vector `cpSol` into FlatZinc variable bindings. *)
  val extractSolution : flattened * IntInf.int vector -> (string * sol_val) list

  (* `checkSolution (model, values)` independently checks `values` directly against `model`'s AST.

     Returns `NONE` iff every variable domain and every constraint in `model` holds. *)
  val checkSolution : model * (string * sol_val) list -> string option

  (* `formatSolution (model, sol)` formats `sol` in standard MiniZinc output syntax.

     Emits `output_var` and `output_array` assignments terminated by standard
     FlatZinc status separators. *)
  val formatSolution : model * solution -> string

  (* `solve opts model` flattens `model`, runs `CpSolver.solve opts`, and extracts verified values.

     Raises: `CpSatError.Error` on invalid options, flattening errors, or exceeded limits. *)
  val solve : CpSolver.options -> model -> solution

  (* `solveString opts text` parses `text` under `#limits opts` and solves it with `opts`.

     Raises: `CpSatError.Error` on parse, flattening, option, or limit failures. *)
  val solveString : CpSolver.options -> string -> solution
end

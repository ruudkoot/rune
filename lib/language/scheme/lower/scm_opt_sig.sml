(* ScmCore optimizer, constant folder, `call-with-values` fuser, primitive
   specializer, and continuation-freedom (`ContFree`) analyzer
   (docs/plans/language/scheme.md, D19-D22, M8).

   Runs Waddell-Sarkar-Dybvig `letrec*` fixing (`ScmLetrec.fixProgram`) and
   assignment conversion (`ScmAssignConv.convertProgram`), normalizes unique
   binder stamps and `Lam` identifiers, folds pure exact/boolean/char
   constants, specializes variadic arithmetic and core structural primitives,
   makes a call of the libraries' `values` or `call-with-values` through its
   global the core form, fuses `(call-with-values (lambda () body) consumer)`
   without `MultiVal` allocation, beta-reduces immediate lambda applications,
   resolves known `case-lambda` call clauses, and computes `ContFree` /
   `Total` / `Escaping` facts for `ScmToMid`, with the n of values every
   return of a procedure gives (`results`), which lets `ScmToMid` pass them
   through a tuple where the producer is no literal `values`
   (docs/plans/ir/mid-proposals.md, M7).

   Area: Languages *)
signature SCM_OPT =
sig
  (* ---- Options and analysis metadata ---- *)

  (* Imported or external global procedure facts supplied to `ContFree` analysis. *)
  type known_global = {
    lib : ScmCore.lib_ref,
    slot : int,
    contFree : bool,
    total : bool
  }

  (* Optimization pass toggles and external global facts. *)
  type options = {
    fixLetrec : bool,           (* run `ScmLetrec.fixProgram` *)
    assignConv : bool,          (* run `ScmAssignConv.convertProgram` *)
    foldConstants : bool,       (* fold pure exact/boolean/char/predicate ops and constant `If` *)
    fuseCallWithValues : bool,  (* fuse `(call-with-values (lambda () ...) ...)` *)
    specializePrims : bool,     (* specialize multi-arg `+`/`-`/`*` and core primitives *)
    betaReduce : bool,          (* beta-reduce immediate `App (Lam ..., args)` *)
    analyzeContFree : bool,     (* compute transitive `ContFree` and `Total` facts *)
    knownGlobals : known_global list (* known external `contFree`/`total` globals *)
  }

  (* Default optimizer options with all passes enabled. *)
  val defaultOptions : options

  (* Per-lambda optimization and lowering classification produced by `ScmOpt`. *)
  type lam_info = {
    id : int,
    name : string option,
    contFree : bool,
    total : bool,
    canDirect : bool,
    escaping : bool,
    clauses : (ScmCore.arity * int list) list,
    results : int option          (* n, 2 to 16, when every return of its one fixed clause gives n values
                                     and a fused `call-with-values` reaches it, for its twin *)
  }

  (* Set (`RSCHEME_MID_BASELINE`, read once), rscheme makes the code it made
     before mid-proposals M7: no `Flo` fast path, the support library called
     as closures (the error flag read through one), and `call-with-values`
     fused only with a literal producer
     (docs/plans/ir/mid-proposals.md, D5). *)
  val midBaseline : bool

  (* Result of optimizing a `ScmCore.program`. *)
  type opt_result = {
    program : ScmCore.program,
    lamInfo : lam_info IntMap.map,
    varToLam : int IntMap.map,
    progContFree : bool,
    progTotal : bool,
    evalReachable : bool,
    fusesValues : bool  (* `call-with-values` is fused beyond a literal producer *)
  }

  (* ---- Optimization and static queries ---- *)

  (* `isEvalReachable prog` returns `true` iff `eval`, `load`, `environment`,
     `interaction-environment`, `scheme-report-environment`, or
     `null-environment` is referenced anywhere in `prog`. *)
  val isEvalReachable : ScmCore.program -> bool

  (* `optimize (opts, prog)` runs the configured `ScmCore` optimization passes
     and static analyses on `prog`, returning the optimized program alongside
     `Lam` metadata and `eval` reachability. *)
  val optimize : options * ScmCore.program -> opt_result

  (* `optimizeExp (opts, exp)` optimizes a standalone closed expression `exp`. *)
  val optimizeExp : options * ScmCore.core_exp -> opt_result

  (* `fusedResults (r, producer, consumer)` is `SOME n` when
     `(call-with-values producer consumer)` in `r`'s program can pass its
     values through a tuple: `producer` is a thunk, or a variable bound to
     one, every return of which gives `n` values (a `values` of n, or a call
     of a procedure whose `results` is n), and `consumer`, where it is a
     lambda or bound to one, takes `n` arguments. *)
  val fusedResults : opt_result * ScmCore.core_exp * ScmCore.core_exp -> int option

  (* `findMatchingClause (clauses, argc)` returns `SOME (idx, arity, params, body)`
     for the first clause in `clauses` accepting `argc` arguments, or `NONE`. *)
  val findMatchingClause : (ScmCore.arity * int list * ScmCore.core_exp) list * int
                           -> (int * ScmCore.arity * int list * ScmCore.core_exp) option
end

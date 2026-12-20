(* ClCore optimizer, escape analyzer for `BLOCK`/`TAGBODY`, assignment
   analysis, multiple-value fusion, constant folder, dead-continuation pruner,
   and `eval` reachability analyzer (docs/plans/language/lisp.md, D19, D21, M8).

   Classifies `Block` and `Tagbody` extents (`escapes = true` whenever targeted
   across a closure `Lam`/`Labels`, a `Mid.Handle` dynamic/unwind boundary, or a
   local `Tagbody` `Mid.Fun` loop boundary), computes `assignedVars`, fuses
   syntactic `MVCall` / `nth-value` / `MVProg1` forms, folds pure primitives,
   beta-reduces simple known calls, prunes dead continuations after
   unconditional transfers, and tracks per-lambda `touchesMV` and `escaping`
   facts for `ClToMid`.

   Area: Compiler and languages *)
signature CL_OPT =
sig
  (* ---- Options and analysis metadata ---- *)

  (* Optimization pass toggles controlling `ClOpt.optimize`. *)
  type options = {
    assignConv : bool,       (* convert captured assigned `LexSet` bindings to `$box` cells *)
    foldConstants : bool,    (* fold pure `PrimOp`s on literals and simplify constant `If`/`Progn`/`Let` *)
    fuseMV : bool,           (* fuse syntactic `MVCall` / `nth-value` / `MVProg1` forms *)
    specializePrims : bool,  (* specialize multi-arg arithmetic and normalize `funcall`/`values` primops *)
    betaReduce : bool,       (* beta-reduce immediate fixed-arity `App (Lam ..., args)` *)
    pruneDeadCont : bool,    (* prune unreachable expressions following unconditional transfers *)
    analyzeEscapes : bool,   (* recompute `Block`/`Tagbody` `escapes` flags for `MidLint` *)
    analyzeMV : bool         (* compute per-lambda `touchesMV` facts for zero-overhead single-value calls *)
  }

  (* Default optimizer options with all simplification and analysis passes enabled
     (leaving `LexSet` direct for `ClToMid` unboxed `ref` cells unless `assignConv`
     boxing is explicitly requested). *)
  val defaultOptions : options

  (* Per-lambda static metadata produced by `ClOpt`. *)
  type lam_info = {
    id : int,
    name : ClCore.fun_name option,
    spec : ClCore.lambda_spec,
    escaping : bool,
    touchesMV : bool,
    isClosed : bool
  }

  (* Result of optimizing and analyzing a `ClCore.program`. *)
  type opt_result = {
    program : ClCore.program,
    lamInfo : lam_info IntMap.map,
    varToLam : int IntMap.map,
    assignedVars : IntSet.set,
    progTouchesMV : bool,
    evalReachable : bool
  }

  (* ---- Static queries and optimization ---- *)

  (* `isEvalReachable prog` returns `true` iff `CL:EVAL`, `CL:LOAD`,
     `CL:COMPILE`, `CL:COMPILE-FILE`, `CL:MACROEXPAND`, `CL:MACROEXPAND-1`,
     `CL:READ`, `CL:READ-FROM-STRING`, or `CL:READ-PRESERVING-WHITESPACE` is
     referenced in `prog`. *)
  val isEvalReachable : ClCore.program -> bool

  (* `markEscapes prog` recomputes `escapes` on every `Block` and `Tagbody` in
     `prog`, setting `escapes = true` whenever any `ReturnFrom` or `Go` crosses
     a closure, `Mid.Handle` region, or local `Tagbody` `Mid.Fun` boundary. *)
  val markEscapes : ClCore.program -> ClCore.program

  (* `optimize (opts, prog)` runs the configured `ClCore` optimization and
     escape/MV analysis passes on `prog`. *)
  val optimize : options * ClCore.program -> opt_result

  (* `optimizeExp (opts, exp)` optimizes a standalone `ClCore.cl_exp`. *)
  val optimizeExp : options * ClCore.cl_exp -> opt_result
end

(* Core-guided Weighted Partial MaxSAT solver with exact `IntInf.int` weights.

   Implements OLL, Fu-Malik, and model-guided linear descent over `SatCore`
   with weight stratification, core minimization, and bounded WCNF codecs.

   Area: Logic and solvers

   Equivalents: Google OR-Tools v10.0 `ortools/sat/optimization.h`,
   `ortools/sat/max_hs.h`; RC2 / Open-WBO / MaxHS.

   See also: `SAT_ERROR`, `SAT_CORE`, `SAT_PB` *)
signature SAT_MAX =
sig
  (* Signed 1-based Boolean literal shared with `SatCore.lit`. *)
  type lit = SatCore.lit

  (* Propositional clause shared with `SatCore.clause`. *)
  type clause = SatCore.clause

  (* Core-guided MaxSAT algorithm selector. *)
  datatype method =
      Oll        (* OLL core-guided relaxation with cardinality totalizers (default). *)
    | FuMalik    (* Classic Fu-Malik / MSU1 core-guided weight stratification. *)
    | LinearDown (* Model-guided linear upper-bound descent via PB objective bounds. *)

  (* Weighted soft clause whose falsification incurs exact positive penalty `weight`. *)
  type soft_clause = {
    weight : IntInf.int, (* Strictly positive violation penalty (`> 0`). *)
    clause : clause      (* Soft disjunction to satisfy if possible. *)
  }

  (* Weighted Partial MaxSAT instance combining mandatory hard clauses and weighted soft clauses. *)
  type wcnf = {
    numVars : int,               (* Total Boolean variables `1..numVars`. *)
    hard : clause vector,        (* Mandatory hard clauses that must all be satisfied. *)
    soft : soft_clause vector    (* Weighted soft clauses minimizing total falsified weight. *)
  }

  (* Configuration options for MaxSAT optimization. *)
  type options = {
    method : method,          (* Core-guided or linear optimization strategy. *)
    stratify : bool,          (* Stratify soft clauses by descending weight order. *)
    minimizeCores : bool,     (* Shrink extracted UNSAT cores before relaxing. *)
    satOptions : SatCore.options (* Underlying CDCL solver options and limits. *)
  }

  (* Weighted Partial MaxSAT termination result. *)
  datatype result =
      Optimal of {
        model : SatCore.model, (* Optimal Boolean assignment satisfying all hard clauses. *)
        cost : IntInf.int,     (* Exact minimum sum of falsified soft-clause weights. *)
        coresFound : int,      (* Number of UNSAT cores extracted during search. *)
        satCalls : int         (* Number of incremental CDCL solver invocations. *)
      }
    | Feasible of {
        model : SatCore.model, (* Best incumbent assignment found before limit. *)
        cost : IntInf.int,     (* Upper bound (incumbent falsified soft weight). *)
        lowerBound : IntInf.int, (* Proven dual lower bound from disjoint/stratified cores. *)
        coresFound : int,      (* Number of UNSAT cores extracted. *)
        satCalls : int         (* Number of incremental CDCL invocations. *)
      }
    | Unsat of {
        satCalls : int         (* Hard clauses alone are unsatisfiable. *)
      }
    | Unknown of {
        reason : string,       (* Resource limit reached before finding any feasible model. *)
        lowerBound : IntInf.int,
        coresFound : int,
        satCalls : int
      }

  (* Default MaxSAT options (`Oll`, stratification and core minimization enabled). *)
  val defaultOptions : options

  (* `solve opts inst` solves Weighted Partial MaxSAT instance `inst` under `opts`.

     Equivalents: OR-Tools `MinimizeCoreWithPropagation` / `MaxHs`; RC2.

     Raises: `SatError.Error` (`InvalidLiteral`, `InvalidFormula`, `InvalidConfig`, or `LimitExceeded`). *)
  val solve : options -> wcnf -> result

  (* `evaluateCost (inst, m)` returns `SOME cost` if `m` satisfies all hard clauses of `inst`, else `NONE`. *)
  val evaluateCost : wcnf * SatCore.model -> IntInf.int option

  (* `parseWcnf lim text` parses legacy or post-2022 DIMACS WCNF text bounded by `lim`.

     Raises: `SatError.Error` (`CodecError`, `InvalidLiteral`, or `LimitExceeded`). *)
  val parseWcnf : SatCore.limits -> string -> wcnf

  (* `formatWcnf inst` formats `inst` in canonical post-2022 WCNF text syntax. *)
  val formatWcnf : wcnf -> string
end

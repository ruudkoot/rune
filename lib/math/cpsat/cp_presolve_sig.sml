(* CP-SAT presolve, probing, nauty symmetry breaking, and exact postsolve.

   Performs fixed-variable substitution, exact domain tightening, affine
   equivalence collapsing via AffineRelation, 2-SAT implication SCC
   collapsing, dominated and unused variable elimination, root probing and
   bound shaving, GraphIso.canonicalNauty symmetry and orbitope breaking,
   and immutable `postsolve` solution reconstruction.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/sat/cp_model_presolve.h`,
   `cp_model_postsolve.h`, `cp_model_symmetries.h`, `probing.h`.

   See also: `CP_MODEL`, `CP_MODEL_CHECKER`, `CP_SOLVER`, `CPSAT_LIMITS` *)
signature CP_PRESOLVE =
sig
  (* Configuration flags and budgets for the presolve pipeline. *)
  type options = {
    enableAffine : bool,      (* Enable exact affine variable substitution via AffineRelation. *)
    enableTwoSat : bool,      (* Enable 2-SAT implication-graph SCC collapsing. *)
    enableDomination : bool,  (* Enable unused and monotone dominated variable elimination. *)
    enableProbing : bool,     (* Enable root literal probing and integer bound shaving. *)
    enableSymmetry : bool,    (* Enable GraphIso.canonicalNauty symmetry and orbitope breaking. *)
    keepAllSolutions : bool,  (* Preserve every feasible solution (disables domination and symmetry breaking). *)
    maxPasses : int,          (* Maximum fixpoint presolve iterations (`>= 0`). *)
    limits : CpSatLimits.t    (* Resource bounds enforced during presolve. *)
  }

  (* Default presolve options enabling all solution-preserving reductions and symmetry breaking. *)
  val defaultOptions : options

  (* Immutable reconstruction stack lifting presolved assignments to original model variables. *)
  type postsolve_stack

  (* Summary counters of reductions performed during presolve. *)
  type stats = {
    passes : int,               (* Fixpoint passes executed. *)
    fixedVars : int,            (* Variables tightened to a singleton value. *)
    substitutedVars : int,      (* Variables eliminated by affine or 2-SAT substitution. *)
    eliminatedVars : int,       (* Unused or dominated variables eliminated. *)
    removedConstraints : int,   (* Trivial, satisfied, or duplicate constraints removed. *)
    probedTightenings : int,    (* Domain tightenings proven by root probing or shaving. *)
    symmetryGenerators : int,   (* Verified variable automorphism generators detected. *)
    symmetryOrbitopes : int,    (* Column-interchangeable 0-1 orbitopes detected. *)
    symmetryClausesAdded : int  (* Lex-leader symmetry-breaking constraints added. *)
  }

  (* Outcome of running the presolve pipeline. *)
  datatype status =
      Reduced                   (* Model was simplified into a possibly smaller equivalent model. *)
    | TrivialInfeasible of string (* Presolve proved unsatisfiability with a diagnostic reason. *)

  (* Output bundle of `presolve`, carrying the reduced model and postsolve stack. *)
  type result = {
    status : status,
    model : CpModel.t,
    postsolve : postsolve_stack,
    symmetry : CpModel.symmetry_info option,
    stats : stats
  }

  (* `presolve opts model` simplifies `model` and returns the reduced model and exact `postsolve_stack`.

     Raises: `CpSatError.Error` (`InvalidModel`, `InvalidConfig`, or `LimitExceeded`). *)
  val presolve : options -> CpModel.t -> result

  (* `postsolve (stack, presolvedSol)` reconstructs an original-model assignment from `presolvedSol`.

     Raises: `CpSatError.Error` (`InvalidModel`) if `presolvedSol` length mismatches `stack`. *)
  val postsolve : postsolve_stack * IntInf.int vector -> IntInf.int vector

  (* `detectSymmetry lim model` extracts verified automorphisms and orbitopes via GraphIso.canonicalNauty.

     Raises: `CpSatError.Error` (`LimitExceeded`) if `lim` is invalid. *)
  val detectSymmetry : CpSatLimits.t -> CpModel.t -> CpModel.symmetry_info
end

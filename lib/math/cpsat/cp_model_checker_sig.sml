(* Independent validator and exact solution checker for `CpModel.t`.

   Verifies structural model well-formedness and checks candidate assignments
   against every constraint variant, half-reification enforcement literal,
   assumption, and objective domain on the original unpresolved model.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/sat/cp_model_checker.h`
   (`ValidateCpModel`, `SolutionIsFeasible`).

   See also: `CP_MODEL`, `CP_SOLVER` *)
signature CP_MODEL_CHECKER =
sig
  (* `validateModel m` returns `NONE` if `m` is structurally valid, or `SOME err`. *)
  val validateModel : CpModel.t -> string option

  (* `evalVarRef (r, sol)` evaluates variable reference `r` (negating when `r < 0`) in `sol`.

     Raises: `Subscript` if `CpModel.litVar r` is out of range for `sol`. *)
  val evalVarRef : CpModel.var_id * IntInf.int vector -> IntInf.int

  (* `evalLiteral (l, sol)` evaluates Boolean literal `l` in `sol`.

     Raises: `Subscript` if `CpModel.litVar l` is out of range for `sol`. *)
  val evalLiteral : CpModel.lit * IntInf.int vector -> bool

  (* `evalLinearExpr (e, sol)` evaluates exact `IntInf.int` expression `e` at `sol`.

     Raises: `Subscript` if any variable reference in `e` is out of range for `sol`. *)
  val evalLinearExpr : CpModel.linear_expr * IntInf.int vector -> IntInf.int

  (* `innerObjectiveValue (m, sol)` returns the exact unscaled integer objective sum, or `NONE`. *)
  val innerObjectiveValue : CpModel.t * IntInf.int vector -> IntInf.int option

  (* `objectiveValue (m, sol)` returns the displayed objective value of `m` at `sol`. *)
  val objectiveValue : CpModel.t * IntInf.int vector -> real

  (* `checkSolution (m, sol)` returns `NONE` iff `sol` satisfies all domains, constraints, assumptions, and objective bounds of `m`. *)
  val checkSolution : CpModel.t * IntInf.int vector -> string option
end

(* Exact `Rational.t` dimensional analysis engine: Buckingham Pi theorem,
   scaling-law exponent solver, symbolic formula homogeneity checking,
   dimension-matrix rank and independence, and dimensional change of basis.

   Area: Science and engineering *)
signature DIM_ANALYSIS =
sig
  (* Named physical variable with its assigned `Dimension.t`. *)
  type var_spec = {
    name : string,
    dim : Dimension.t
  }

  (* Canonical dimensionless Pi group expressed as a product of variable powers. *)
  type pi_group = {
    label : string,
    factors : (string * Rational.t) list
  }

  (* Result of solving `target = prod(var_i ^ e_i)` over exact rationals. *)
  datatype scaling_solution =
      Unique of (string * Rational.t) list
    | Underdetermined of {
        particular : (string * Rational.t) list,
        nullspace : (string * Rational.t) list list
      }
    | Inconsistent of string

  (* Symbolic expression AST for static dimensional homogeneity checking. *)
  datatype dim_expr =
      DimConst of Dimension.t
    | DimVar of string
    | DimAdd of dim_expr * dim_expr
    | DimSub of dim_expr * dim_expr
    | DimMul of dim_expr * dim_expr
    | DimDiv of dim_expr * dim_expr
    | DimPow of dim_expr * int
    | DimPowRat of dim_expr * Rational.t
    | DimUnaryDimless of string * dim_expr
    | DimTrig of string * dim_expr

  (* Result of checking dimensional homogeneity of a `dim_expr` or equation `lhs = rhs`. *)
  datatype check_result =
      Homogeneous of Dimension.t
    | Inhomogeneous of {
        message : string,
        expected : Dimension.t option,
        actual : Dimension.t option
      }

  (* `buckinghamPi vars` computes a canonical integer-cleared basis of dimensionless Pi groups via exact rational Gaussian elimination.

     Raises: `UnitError.Error` with `LimitExceeded` if `length vars > #maxPiVars UnitLimits.default`. *)
  val buckinghamPi : var_spec list -> pi_group list

  (* `buckinghamPiWith lim vars` runs Buckingham Pi enforcing DoS limits `lim`. *)
  val buckinghamPiWith : UnitLimits.t -> var_spec list -> pi_group list

  (* `buckinghamPiWithRepeating {vars, repeating}` computes Pi groups normalized over the caller-chosen independent `repeating` variable names. *)
  val buckinghamPiWithRepeating : {
    vars : var_spec list,
    repeating : string list
  } -> pi_group list

  (* `solveScaling {target, vars}` solves `target = prod(var_i ^ e_i)` for exact rational exponents over `Q`. *)
  val solveScaling : {
    target : Dimension.t,
    vars : var_spec list
  } -> scaling_solution

  (* `checkFormula {env, expr}` verifies dimensional consistency of `expr` under variable dimension environment `env`. *)
  val checkFormula : {
    env : var_spec list,
    expr : dim_expr
  } -> check_result

  (* `checkEquation {env, lhs, rhs}` verifies that `lhs` and `rhs` are both homogeneous and share compatible dimensions. *)
  val checkEquation : {
    env : var_spec list,
    lhs : dim_expr,
    rhs : dim_expr
  } -> check_result

  (* `dimensionRank dims` computes the exact linear rank of `dims` over `Q`. *)
  val dimensionRank : Dimension.t list -> int

  (* `isIndependent dims` returns `true` iff `dims` are dimensionally linearly independent over `Q`. *)
  val isIndependent : Dimension.t list -> bool

  (* `changeBasis {newBasis, target}` expresses `target` as exact rational powers of an independent `newBasis` (e.g., `{c, hbar, G}` Planck basis or `{F, L, T}`). *)
  val changeBasis : {
    newBasis : var_spec list,
    target : Dimension.t
  } -> (string * Rational.t) list

  (* `formatPiGroup g` renders `g` in readable ASCII product/quotient form (e.g., `"Pi1 = rho * v * L / mu"`). *)
  val formatPiGroup : pi_group -> string
end

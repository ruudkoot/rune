(* Differential fields `(K(t), delta)` and non-commutative Ore / differential
   operator rings `K[D]`, providing Euclidean left/right division, GCRD/GCLD,
   LCLM/LCRM, formal adjoints, symmetric and exterior powers, Riccati/rational/
   exponential solutions, van Hoeij and Beke operator factorization, and formal
   Frobenius/local solutions at regular and irregular singular points.

   Area: Mathematics

   Equivalents: Magma `DifferentialField`, `DifferentialOperatorRing`,
   `LeastCommonLeftMultiple`, `GreatestCommonRightDivisor`, `Adjoint`,
   `SymmetricPower`, `ExteriorPower`, `Factorisation`, `FormalSolutionData`,
   `IndicialPolynomial`, `RationalSolutions`, `ExponentialSolutions`. *)
signature DIFF_RING =
sig
  (* Commutative algebra resource budget matching `COMM_ALG_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxSPolys : int,
    maxMatrixRows : int,
    maxMatrixCols : int,
    maxNnz : int,
    maxBasisSize : int,
    maxDegree : int,
    maxTerms : int
  }

  (* Differential field `(F, delta)` carrying base `RingCtx.field_ctx` and derivation `delta : F -> F`. *)
  type 'a diff_field

  (* Linear differential operator `L = sum_{k=0}^n a_k D^k` in the Ore ring `F[D]` (`D * f = f * D + delta(f)`). *)
  type 'a diff_op

  (* Formal local solution `exp(integral(expPart / x)) * sum_{j>=0} logTerms[j](x) * log(x)^j / j!` at a singular point. *)
  type 'a formal_sol = {
    expPart : 'a PuiseuxSeries.pser,
    ramification : int,
    logTerms : 'a PuiseuxSeries.pser list
  }

  (* Local singularity classification and Newton slopes of a differential operator over `K(t)`. *)
  type local_data = {
    isSingular : bool,
    isRegularSingular : bool,
    slopes : Rational.t list
  }

  (* ---- Differential field and operator construction ---- *)

  (* `ratFuncDiffField fctx` builds the standard differential field `(K(t), d/dt)`.

     Equivalents: Magma `RationalDifferentialField`. *)
  val ratFuncDiffField : 'a RingCtx.field_ctx -> 'a RatFunc.rfrac diff_field

  (* `fromDerivation (fctx, delta)` builds a general differential field `(F, delta)`. *)
  val fromDerivation : 'a RingCtx.field_ctx * ('a -> 'a) -> 'a diff_field

  (* `baseField df` returns the underlying `RingCtx.field_ctx` of `df`. *)
  val baseField : 'a diff_field -> 'a RingCtx.field_ctx

  (* `derivation (df, x)` evaluates `delta(x)` in `df`. *)
  val derivation : 'a diff_field * 'a -> 'a

  (* `opFromCoeffs (df, cs)` builds operator `sum c_k D^k` from ascending coefficients `cs` in `df`. *)
  val opFromCoeffs : 'a diff_field * 'a vector -> 'a diff_op

  (* `opToCoeffs lop` returns ascending coefficients `[a_0, ..., a_n]` (empty for zero). *)
  val opToCoeffs : 'a diff_op -> 'a vector

  (* `opOrder lop` returns the order `n` of `lop` (`~1` for zero). *)
  val opOrder : 'a diff_op -> int

  (* `opZero df` returns the zero operator. *)
  val opZero : 'a diff_field -> 'a diff_op

  (* `opOne df` returns the identity operator `1`. *)
  val opOne : 'a diff_field -> 'a diff_op

  (* `opDeriv df` returns the derivation operator `D`. *)
  val opDeriv : 'a diff_field -> 'a diff_op

  (* `opIsZero lop` tests whether `lop = 0`. *)
  val opIsZero : 'a diff_op -> bool

  (* `opEqual (df, a, b)` tests equality of differential operators `a` and `b`. *)
  val opEqual : 'a diff_field * 'a diff_op * 'a diff_op -> bool

  (* `opMakeMonic (df, lop)` scales nonzero `lop` to have leading coefficient `1`. *)
  val opMakeMonic : 'a diff_field * 'a diff_op -> 'a diff_op

  (* ---- Non-commutative Ore arithmetic, division, GCD/LCM, adjoint, and tensor powers ---- *)

  (* `opAdd (df, a, b)` computes `a + b` in `F[D]`. *)
  val opAdd : 'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op

  (* `opSub (df, a, b)` computes `a - b` in `F[D]`. *)
  val opSub : 'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op

  (* `opNeg (df, a)` computes `-a` in `F[D]`. *)
  val opNeg : 'a diff_field * 'a diff_op -> 'a diff_op

  (* `opMul (df, a, b)` computes operator composition `a * b` using Leibniz rule `D * f = f * D + delta(f)`. *)
  val opMul : 'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op

  (* `opApply (df, lop, y)` evaluates `lop(y)` in `df`. *)
  val opApply : 'a diff_field * 'a diff_op * 'a -> 'a

  (* `rightDivRem (df, a, b)` computes `(q, r)` with `a = q * b + r` and `order r < order b`.

     Raises: `MathError.Error` with `DivByZero` if `opIsZero b`. *)
  val rightDivRem : 'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op * 'a diff_op

  (* `leftDivRem (df, a, b)` computes `(q, r)` with `a = b * q + r` and `order r < order b`.

     Raises: `MathError.Error` with `DivByZero` if `opIsZero b`. *)
  val leftDivRem : 'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op * 'a diff_op

  (* `gcrd (df, a, b)` computes the monic Greatest Common Right Divisor of `a` and `b`.

     Equivalents: Magma `GreatestCommonRightDivisor`. *)
  val gcrd : 'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op

  (* `gcld (df, a, b)` computes the monic Greatest Common Left Divisor of `a` and `b`.

     Equivalents: Magma `GreatestCommonLeftDivisor`. *)
  val gcld : 'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op

  (* `lclm (df, a, b)` computes the monic Least Common Left Multiple of `a` and `b`.

     Equivalents: Magma `LeastCommonLeftMultiple`. *)
  val lclm : 'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op

  (* `lcrm (df, a, b)` computes the monic Least Common Right Multiple of `a` and `b`. *)
  val lcrm : 'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op

  (* `adjoint (df, lop)` computes the formal Lagrange adjoint `sum (-1)^k D^k * a_k` of `lop`.

     Equivalents: Magma `Adjoint`. *)
  val adjoint : 'a diff_field * 'a diff_op -> 'a diff_op

  (* `symmetricPower bdg (df, lop, m)` computes the `m`-th symmetric power operator `Sym^m(lop)` (`m >= 1`).

     Raises: `MathError.Error` with `Domain` if `m < 1`.

     Equivalents: Magma `SymmetricPower`. *)
  val symmetricPower :
      budget -> 'a diff_field * 'a diff_op * int
      -> ('a diff_op, unit) MathError.decision

  (* `exteriorPower bdg (df, lop, m)` computes the `m`-th exterior power operator `Lambda^m(lop)` (`1 <= m <= opOrder lop`).

     Raises: `MathError.Error` with `Domain` if `m` is out of range.

     Equivalents: Magma `ExteriorPower`. *)
  val exteriorPower :
      budget -> 'a diff_field * 'a diff_op * int
      -> ('a diff_op, unit) MathError.decision

  (* ---- Solutions, singularities, and van Hoeij / Beke operator factorization over `K(t)` ---- *)

  (* `localDataAt (fctx, lop, ptOpt)` classifies singularity type and Newton slopes of `lop` at finite point `SOME a` or infinity `NONE`.

     Equivalents: Magma `IsRegularSingularOperator`, `NewtonPolygon`. *)
  val localDataAt : 'a RingCtx.field_ctx * 'a RatFunc.rfrac diff_op * 'a option -> local_data

  (* `indicialPolynomial (fctx, lop, ptOpt)` computes the indicial polynomial of `lop` at regular singular point `SOME a` or infinity `NONE`.

     Equivalents: Magma `IndicialPolynomial`. *)
  val indicialPolynomial : 'a RingCtx.field_ctx * 'a RatFunc.rfrac diff_op * 'a option -> 'a PolyCtx.poly

  (* `rationalSolutions bdg (fctx, lop)` computes a `K`-basis of all rational solutions `y in K(t)` of `lop(y) = 0`.

     Equivalents: Magma `RationalSolutions`. *)
  val rationalSolutions :
      budget -> 'a RingCtx.field_ctx * 'a RatFunc.rfrac diff_op
      -> ('a RatFunc.rfrac list, unit) MathError.decision

  (* `exponentialSolutions bdg (fctx, lop)` computes all hyperexponential solutions `y'/y = r in K(t)` (first-order right factors `D - r`).

     Equivalents: Magma `ExponentialSolutions`. *)
  val exponentialSolutions :
      budget -> 'a RingCtx.field_ctx * 'a RatFunc.rfrac diff_op
      -> ('a RatFunc.rfrac list, unit) MathError.decision

  (* `factorOperator bdg (fctx, lop)` factors `lop in K(t)[D]` into irreducible operators `[L_1, ..., L_r]` with `lop = lc * L_1 * ... * L_r` via van Hoeij / Beke methods.

     Equivalents: Magma `Factorisation` on `RngDiffOp`. *)
  val factorOperator :
      budget -> 'a RingCtx.field_ctx * 'a RatFunc.rfrac diff_op
      -> ('a RatFunc.rfrac * 'a RatFunc.rfrac diff_op list, 'a RatFunc.rfrac diff_op list) MathError.decision

  (* `verifyFactorization (df, lop, lc, factors)` certifies the exact non-commutative operator product `lop = lc * prod factors`. *)
  val verifyFactorization : 'a diff_field * 'a diff_op * 'a * 'a diff_op list -> bool

  (* `formalSolutions bdg (ac, lop, ptOpt, precTerms)` computes a basis of formal Frobenius/Puiseux local solutions around `ptOpt` over `AlgClosure`.

     Equivalents: Magma `FormalSolutionData`. *)
  val formalSolutions :
      budget -> 'k AlgClosure.closure * 'k RatFunc.rfrac diff_op * 'k option * int
      -> ('k AlgClosure.closure * 'k AlgClosure.elt formal_sol list, unit) MathError.decision
end

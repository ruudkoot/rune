# signature DIFF_RING

[Commutative Algebra](../README.md) &rsaquo; Mathematics &rsaquo; **DIFF_RING**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 39 of 39 entries documented |
| Tests | not listed |
| Source | [lib/math/commalg/diff\_ring\_sig.sml](../../../../../lib/math/commalg/diff_ring_sig.sml) |

## Synopsis

```sml
signature DIFF_RING
structure DiffRing :> DIFF_RING
```

| Implementation |  | Source |
| --- | --- | --- |
| [`DiffRing`](../str/DiffRing.md) |  | [lib/math/commalg/diff\_ring.sml](../../../../../lib/math/commalg/diff_ring.sml) |

Differential fields `(K(t), delta)` and non-commutative Ore / differential
operator rings `K[D]`, providing Euclidean left/right division, GCRD/GCLD,
LCLM/LCRM, formal adjoints, symmetric and exterior powers, Riccati/rational/
exponential solutions, van Hoeij and Beke operator factorization, and formal
Frobenius/local solutions at regular and irregular singular points.

**Equivalents** Magma `DifferentialField`, `DifferentialOperatorRing`,
`LeastCommonLeftMultiple`, `GreatestCommonRightDivisor`, `Adjoint`,
`SymmetricPower`, `ExteriorPower`, `Factorisation`, `FormalSolutionData`,
`IndicialPolynomial`, `RationalSolutions`, `ExponentialSolutions`.

## Contents

[Differential field and operator construction](#differential-field-and-operator-construction) &middot;
[Non-commutative Ore arithmetic, division, GCD/LCM, adjoint, and tensor powers](#non-commutative-ore-arithmetic-division-gcdlcm-adjoint-and-tensor-powers) &middot;
[Solutions, singularities, and van Hoeij / Beke operator factorization over \`K(t)\`](#solutions-singularities-and-van-hoeij--beke-operator-factorization-over-kt)

## Interface

<pre>
signature DIFF_RING =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxspolys">maxSPolys</a> : int,
    <a href="#fld-budget.maxmatrixrows">maxMatrixRows</a> : int,
    <a href="#fld-budget.maxmatrixcols">maxMatrixCols</a> : int,
    <a href="#fld-budget.maxnnz">maxNnz</a> : int,
    <a href="#fld-budget.maxbasissize">maxBasisSize</a> : int,
    <a href="#fld-budget.maxdegree">maxDegree</a> : int,
    <a href="#fld-budget.maxterms">maxTerms</a> : int
  }
  type 'a <a href="#type-diff_field">diff_field</a>
  type 'a <a href="#type-diff_op">diff_op</a>
  type 'a <a href="#type-formal_sol">formal_sol</a> = {
    <a href="#fld-formal_sol.exppart">expPart</a> : 'a PuiseuxSeries.pser,
    <a href="#fld-formal_sol.ramification">ramification</a> : int,
    <a href="#fld-formal_sol.logterms">logTerms</a> : 'a PuiseuxSeries.pser list
  }
  type <a href="#type-local_data">local_data</a> = {
    <a href="#fld-local_data.issingular">isSingular</a> : bool,
    <a href="#fld-local_data.isregularsingular">isRegularSingular</a> : bool,
    <a href="#fld-local_data.slopes">slopes</a> : Rational.t list
  }
  val <a href="#val-ratfuncdifffield">ratFuncDiffField</a> : 'a RingCtx.field_ctx -&gt; 'a RatFunc.rfrac diff_field
  val <a href="#val-fromderivation">fromDerivation</a> : 'a RingCtx.field_ctx * ('a -&gt; 'a) -&gt; 'a diff_field
  val <a href="#val-basefield">baseField</a> : 'a diff_field -&gt; 'a RingCtx.field_ctx
  val <a href="#val-derivation">derivation</a> : 'a diff_field * 'a -&gt; 'a
  val <a href="#val-opfromcoeffs">opFromCoeffs</a> : 'a diff_field * 'a vector -&gt; 'a diff_op
  val <a href="#val-optocoeffs">opToCoeffs</a> : 'a diff_op -&gt; 'a vector
  val <a href="#val-oporder">opOrder</a> : 'a diff_op -&gt; int
  val <a href="#val-opzero">opZero</a> : 'a diff_field -&gt; 'a diff_op
  val <a href="#val-opone">opOne</a> : 'a diff_field -&gt; 'a diff_op
  val <a href="#val-opderiv">opDeriv</a> : 'a diff_field -&gt; 'a diff_op
  val <a href="#val-opiszero">opIsZero</a> : 'a diff_op -&gt; bool
  val <a href="#val-opequal">opEqual</a> : 'a diff_field * 'a diff_op * 'a diff_op -&gt; bool
  val <a href="#val-opmakemonic">opMakeMonic</a> : 'a diff_field * 'a diff_op -&gt; 'a diff_op
  val <a href="#val-opadd">opAdd</a> : 'a diff_field * 'a diff_op * 'a diff_op -&gt; 'a diff_op
  val <a href="#val-opsub">opSub</a> : 'a diff_field * 'a diff_op * 'a diff_op -&gt; 'a diff_op
  val <a href="#val-opneg">opNeg</a> : 'a diff_field * 'a diff_op -&gt; 'a diff_op
  val <a href="#val-opmul">opMul</a> : 'a diff_field * 'a diff_op * 'a diff_op -&gt; 'a diff_op
  val <a href="#val-opapply">opApply</a> : 'a diff_field * 'a diff_op * 'a -&gt; 'a
  val <a href="#val-rightdivrem">rightDivRem</a> : 'a diff_field * 'a diff_op * 'a diff_op -&gt; 'a diff_op * 'a diff_op
  val <a href="#val-leftdivrem">leftDivRem</a> : 'a diff_field * 'a diff_op * 'a diff_op -&gt; 'a diff_op * 'a diff_op
  val <a href="#val-gcrd">gcrd</a> : 'a diff_field * 'a diff_op * 'a diff_op -&gt; 'a diff_op
  val <a href="#val-gcld">gcld</a> : 'a diff_field * 'a diff_op * 'a diff_op -&gt; 'a diff_op
  val <a href="#val-lclm">lclm</a> : 'a diff_field * 'a diff_op * 'a diff_op -&gt; 'a diff_op
  val <a href="#val-lcrm">lcrm</a> : 'a diff_field * 'a diff_op * 'a diff_op -&gt; 'a diff_op
  val <a href="#val-adjoint">adjoint</a> : 'a diff_field * 'a diff_op -&gt; 'a diff_op
  val <a href="#val-symmetricpower">symmetricPower</a> :
      budget -&gt; 'a diff_field * 'a diff_op * int
      -&gt; ('a diff_op, unit) MathError.decision
  val <a href="#val-exteriorpower">exteriorPower</a> :
      budget -&gt; 'a diff_field * 'a diff_op * int
      -&gt; ('a diff_op, unit) MathError.decision
  val <a href="#val-localdataat">localDataAt</a> : 'a RingCtx.field_ctx * 'a RatFunc.rfrac diff_op * 'a option -&gt; local_data
  val <a href="#val-indicialpolynomial">indicialPolynomial</a> : 'a RingCtx.field_ctx * 'a RatFunc.rfrac diff_op * 'a option -&gt; 'a PolyCtx.poly
  val <a href="#val-rationalsolutions">rationalSolutions</a> :
      budget -&gt; 'a RingCtx.field_ctx * 'a RatFunc.rfrac diff_op
      -&gt; ('a RatFunc.rfrac list, unit) MathError.decision
  val <a href="#val-exponentialsolutions">exponentialSolutions</a> :
      budget -&gt; 'a RingCtx.field_ctx * 'a RatFunc.rfrac diff_op
      -&gt; ('a RatFunc.rfrac list, unit) MathError.decision
  val <a href="#val-factoroperator">factorOperator</a> :
      budget -&gt; 'a RingCtx.field_ctx * 'a RatFunc.rfrac diff_op
      -&gt; ('a RatFunc.rfrac * 'a RatFunc.rfrac diff_op list, 'a RatFunc.rfrac diff_op list) MathError.decision
  val <a href="#val-verifyfactorization">verifyFactorization</a> : 'a diff_field * 'a diff_op * 'a * 'a diff_op list -&gt; bool
  val <a href="#val-formalsolutions">formalSolutions</a> :
      budget -&gt; 'k AlgClosure.closure * 'k RatFunc.rfrac diff_op * 'k option * int
      -&gt; ('k AlgClosure.closure * 'k AlgClosure.elt formal_sol list, unit) MathError.decision
end
</pre>

### <a name="type-budget"></a>`budget`

```sml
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
```

Commutative algebra resource budget matching [`COMM_ALG_BUDGET.t`](../sig/COMM_ALG_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxspolys"></a>`maxSPolys` | `int` |  |
| <a name="fld-budget.maxmatrixrows"></a>`maxMatrixRows` | `int` |  |
| <a name="fld-budget.maxmatrixcols"></a>`maxMatrixCols` | `int` |  |
| <a name="fld-budget.maxnnz"></a>`maxNnz` | `int` |  |
| <a name="fld-budget.maxbasissize"></a>`maxBasisSize` | `int` |  |
| <a name="fld-budget.maxdegree"></a>`maxDegree` | `int` |  |
| <a name="fld-budget.maxterms"></a>`maxTerms` | `int` |  |

### <a name="type-diff_field"></a>`diff_field`

```sml
type 'a diff_field
```

Differential field `(F, delta)` carrying base [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx) and derivation `delta : F -> F`.

### <a name="type-diff_op"></a>`diff_op`

```sml
type 'a diff_op
```

Linear differential operator `L = sum_{k=0}^n a_k D^k` in the Ore ring `F[D]` (`D * f = f * D + delta(f)`).

### <a name="type-formal_sol"></a>`formal_sol`

```sml
type 'a formal_sol = {
  expPart : 'a PuiseuxSeries.pser,
  ramification : int,
  logTerms : 'a PuiseuxSeries.pser list
}
```

Formal local solution `exp(integral(expPart / x)) * sum_{j>=0} logTerms[j](x) * log(x)^j / j!` at a singular point.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formal_sol.exppart"></a>`expPart` | `'a PuiseuxSeries.pser` |  |
| <a name="fld-formal_sol.ramification"></a>`ramification` | `int` |  |
| <a name="fld-formal_sol.logterms"></a>`logTerms` | `'a PuiseuxSeries.pser list` |  |

### <a name="type-local_data"></a>`local_data`

```sml
type local_data = {
  isSingular : bool,
  isRegularSingular : bool,
  slopes : Rational.t list
}
```

Local singularity classification and Newton slopes of a differential operator over `K(t)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-local_data.issingular"></a>`isSingular` | `bool` |  |
| <a name="fld-local_data.isregularsingular"></a>`isRegularSingular` | `bool` |  |
| <a name="fld-local_data.slopes"></a>`slopes` | `Rational.t list` |  |

## Differential field and operator construction

### <a name="val-ratfuncdifffield"></a>`ratFuncDiffField`

```sml
val ratFuncDiffField : 'a RingCtx.field_ctx -> 'a RatFunc.rfrac diff_field
```

`ratFuncDiffField fctx` builds the standard differential field `(K(t), d/dt)`.

**Equivalents** Magma `RationalDifferentialField`.

### <a name="val-fromderivation"></a>`fromDerivation`

```sml
val fromDerivation : 'a RingCtx.field_ctx * ('a -> 'a) -> 'a diff_field
```

`fromDerivation (fctx, delta)` builds a general differential field `(F, delta)`.

### <a name="val-basefield"></a>`baseField`

```sml
val baseField : 'a diff_field -> 'a RingCtx.field_ctx
```

`baseField df` returns the underlying [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx) of `df`.

### <a name="val-derivation"></a>`derivation`

```sml
val derivation : 'a diff_field * 'a -> 'a
```

`derivation (df, x)` evaluates `delta(x)` in `df`.

### <a name="val-opfromcoeffs"></a>`opFromCoeffs`

```sml
val opFromCoeffs : 'a diff_field * 'a vector -> 'a diff_op
```

`opFromCoeffs (df, cs)` builds operator `sum c_k D^k` from ascending coefficients `cs` in `df`.

### <a name="val-optocoeffs"></a>`opToCoeffs`

```sml
val opToCoeffs : 'a diff_op -> 'a vector
```

`opToCoeffs lop` returns ascending coefficients `[a_0, ..., a_n]` (empty for zero).

### <a name="val-oporder"></a>`opOrder`

```sml
val opOrder : 'a diff_op -> int
```

`opOrder lop` returns the order `n` of `lop` (`~1` for zero).

### <a name="val-opzero"></a>`opZero`

```sml
val opZero : 'a diff_field -> 'a diff_op
```

`opZero df` returns the zero operator.

### <a name="val-opone"></a>`opOne`

```sml
val opOne : 'a diff_field -> 'a diff_op
```

`opOne df` returns the identity operator `1`.

### <a name="val-opderiv"></a>`opDeriv`

```sml
val opDeriv : 'a diff_field -> 'a diff_op
```

`opDeriv df` returns the derivation operator `D`.

### <a name="val-opiszero"></a>`opIsZero`

```sml
val opIsZero : 'a diff_op -> bool
```

`opIsZero lop` tests whether `lop = 0`.

### <a name="val-opequal"></a>`opEqual`

```sml
val opEqual : 'a diff_field * 'a diff_op * 'a diff_op -> bool
```

`opEqual (df, a, b)` tests equality of differential operators `a` and `b`.

### <a name="val-opmakemonic"></a>`opMakeMonic`

```sml
val opMakeMonic : 'a diff_field * 'a diff_op -> 'a diff_op
```

`opMakeMonic (df, lop)` scales nonzero `lop` to have leading coefficient `1`.

## Non-commutative Ore arithmetic, division, GCD/LCM, adjoint, and tensor powers

### <a name="val-opadd"></a>`opAdd`

```sml
val opAdd : 'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op
```

`opAdd (df, a, b)` computes `a + b` in `F[D]`.

### <a name="val-opsub"></a>`opSub`

```sml
val opSub : 'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op
```

`opSub (df, a, b)` computes `a - b` in `F[D]`.

### <a name="val-opneg"></a>`opNeg`

```sml
val opNeg : 'a diff_field * 'a diff_op -> 'a diff_op
```

`opNeg (df, a)` computes `-a` in `F[D]`.

### <a name="val-opmul"></a>`opMul`

```sml
val opMul : 'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op
```

`opMul (df, a, b)` computes operator composition `a * b` using Leibniz rule `D * f = f * D + delta(f)`.

### <a name="val-opapply"></a>`opApply`

```sml
val opApply : 'a diff_field * 'a diff_op * 'a -> 'a
```

`opApply (df, lop, y)` evaluates `lop(y)` in `df`.

### <a name="val-rightdivrem"></a>`rightDivRem`

```sml
val rightDivRem : 'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op * 'a diff_op
```

`rightDivRem (df, a, b)` computes `(q, r)` with `a = q * b + r` and `order r < order b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `opIsZero b`.

### <a name="val-leftdivrem"></a>`leftDivRem`

```sml
val leftDivRem : 'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op * 'a diff_op
```

`leftDivRem (df, a, b)` computes `(q, r)` with `a = b * q + r` and `order r < order b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `opIsZero b`.

### <a name="val-gcrd"></a>`gcrd`

```sml
val gcrd : 'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op
```

`gcrd (df, a, b)` computes the monic Greatest Common Right Divisor of `a` and `b`.

**Equivalents** Magma `GreatestCommonRightDivisor`.

### <a name="val-gcld"></a>`gcld`

```sml
val gcld : 'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op
```

`gcld (df, a, b)` computes the monic Greatest Common Left Divisor of `a` and `b`.

**Equivalents** Magma `GreatestCommonLeftDivisor`.

### <a name="val-lclm"></a>`lclm`

```sml
val lclm : 'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op
```

`lclm (df, a, b)` computes the monic Least Common Left Multiple of `a` and `b`.

**Equivalents** Magma `LeastCommonLeftMultiple`.

### <a name="val-lcrm"></a>`lcrm`

```sml
val lcrm : 'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op
```

`lcrm (df, a, b)` computes the monic Least Common Right Multiple of `a` and `b`.

### <a name="val-adjoint"></a>`adjoint`

```sml
val adjoint : 'a diff_field * 'a diff_op -> 'a diff_op
```

`adjoint (df, lop)` computes the formal Lagrange adjoint `sum (-1)^k D^k * a_k` of `lop`.

**Equivalents** Magma `Adjoint`.

### <a name="val-symmetricpower"></a>`symmetricPower`

```sml
val symmetricPower :
    budget -> 'a diff_field * 'a diff_op * int
    -> ('a diff_op, unit) MathError.decision
```

`symmetricPower bdg (df, lop, m)` computes the `m`\-th symmetric power operator `Sym^m(lop)` (`m >= 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `m < 1`.

**Equivalents** Magma `SymmetricPower`.

### <a name="val-exteriorpower"></a>`exteriorPower`

```sml
val exteriorPower :
    budget -> 'a diff_field * 'a diff_op * int
    -> ('a diff_op, unit) MathError.decision
```

`exteriorPower bdg (df, lop, m)` computes the `m`\-th exterior power operator `Lambda^m(lop)` (`1 <= m <= opOrder lop`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `m` is out of range.

**Equivalents** Magma `ExteriorPower`.

## Solutions, singularities, and van Hoeij / Beke operator factorization over \`K(t)\`

### <a name="val-localdataat"></a>`localDataAt`

```sml
val localDataAt : 'a RingCtx.field_ctx * 'a RatFunc.rfrac diff_op * 'a option -> local_data
```

`localDataAt (fctx, lop, ptOpt)` classifies singularity type and Newton slopes of `lop` at finite point `SOME a` or infinity `NONE`.

**Equivalents** Magma `IsRegularSingularOperator`, `NewtonPolygon`.

### <a name="val-indicialpolynomial"></a>`indicialPolynomial`

```sml
val indicialPolynomial : 'a RingCtx.field_ctx * 'a RatFunc.rfrac diff_op * 'a option -> 'a PolyCtx.poly
```

`indicialPolynomial (fctx, lop, ptOpt)` computes the indicial polynomial of `lop` at regular singular point `SOME a` or infinity `NONE`.

**Equivalents** Magma `IndicialPolynomial`.

### <a name="val-rationalsolutions"></a>`rationalSolutions`

```sml
val rationalSolutions :
    budget -> 'a RingCtx.field_ctx * 'a RatFunc.rfrac diff_op
    -> ('a RatFunc.rfrac list, unit) MathError.decision
```

`rationalSolutions bdg (fctx, lop)` computes a `K`\-basis of all rational solutions `y in K(t)` of `lop(y) = 0`.

**Equivalents** Magma `RationalSolutions`.

### <a name="val-exponentialsolutions"></a>`exponentialSolutions`

```sml
val exponentialSolutions :
    budget -> 'a RingCtx.field_ctx * 'a RatFunc.rfrac diff_op
    -> ('a RatFunc.rfrac list, unit) MathError.decision
```

`exponentialSolutions bdg (fctx, lop)` computes all hyperexponential solutions `y'/y = r in K(t)` (first-order right factors `D - r`).

**Equivalents** Magma `ExponentialSolutions`.

### <a name="val-factoroperator"></a>`factorOperator`

```sml
val factorOperator :
    budget -> 'a RingCtx.field_ctx * 'a RatFunc.rfrac diff_op
    -> ('a RatFunc.rfrac * 'a RatFunc.rfrac diff_op list, 'a RatFunc.rfrac diff_op list) MathError.decision
```

`factorOperator bdg (fctx, lop)` factors `lop in K(t)[D]` into irreducible operators `[L_1, ..., L_r]` with `lop = lc * L_1 * ... * L_r` via van Hoeij / Beke methods.

**Equivalents** Magma `Factorisation` on `RngDiffOp`.

### <a name="val-verifyfactorization"></a>`verifyFactorization`

```sml
val verifyFactorization : 'a diff_field * 'a diff_op * 'a * 'a diff_op list -> bool
```

`verifyFactorization (df, lop, lc, factors)` certifies the exact non-commutative operator product `lop = lc * prod factors`.

### <a name="val-formalsolutions"></a>`formalSolutions`

```sml
val formalSolutions :
    budget -> 'k AlgClosure.closure * 'k RatFunc.rfrac diff_op * 'k option * int
    -> ('k AlgClosure.closure * 'k AlgClosure.elt formal_sol list, unit) MathError.decision
```

`formalSolutions bdg (ac, lop, ptOpt, precTerms)` computes a basis of formal Frobenius/Puiseux local solutions around `ptOpt` over [`AlgClosure`](../../algebra/str/AlgClosure.md).

**Equivalents** Magma `FormalSolutionData`.

---

<sub>Generated by runedoc from lib/math/commalg/diff\_ring\_sig.sml; do not edit.</sub>

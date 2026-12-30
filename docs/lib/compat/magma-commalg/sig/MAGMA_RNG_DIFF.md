# signature MAGMA_RNG_DIFF

[Magma Commutative Algebra Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_RNG_DIFF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/commalg/magma\_rng\_diff\_sig.sml](../../../../../lib/compat/magma/commalg/magma_rng_diff_sig.sml) |

## Synopsis

```sml
signature MAGMA_RNG_DIFF
structure MagmaRngDiff :> MAGMA_RNG_DIFF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaRngDiff`](../str/MagmaRngDiff.md) | Typed Magma V2.30 differential rings and operators facade (`H121`: `RngDiff`), dispatching directly to `DiffRing`. | [lib/compat/magma/commalg/magma\_rng\_diff.sml](../../../../../lib/compat/magma/commalg/magma_rng_diff.sml) |

Typed Magma V2.30 differential rings and operators facade (`H121`: `RngDiff`),
wrapping [`DIFF_RING`](../../../math/commalg/sig/DIFF_RING.md) differential fields, Ore operator arithmetic, LCLM/GCRD,
adjoints, symmetric/exterior powers, van Hoeij/Beke factorization, and
formal Frobenius local solutions.

**Equivalents** Magma V2.30 Handbook Chapter H121 (`RngDiff`, `RngDiffOp`).

## Interface

<pre>
signature MAGMA_RNG_DIFF =
sig
  type 'a <a href="#type-rng_diff">rng_diff</a>
  type 'a <a href="#type-rng_diff_op">rng_diff_op</a>
  val <a href="#val-rationaldifferentialfield">RationalDifferentialField</a> : 'a RingCtx.field_ctx -&gt; 'a RatFunc.rfrac rng_diff
  val <a href="#val-differentialoperator">DifferentialOperator</a> : 'a rng_diff * 'a vector -&gt; 'a rng_diff_op
  val <a href="#val-order">Order</a> : 'a rng_diff_op -&gt; int
  val <a href="#val-greatestcommonrightdivisor">GreatestCommonRightDivisor</a> : 'a rng_diff * 'a rng_diff_op * 'a rng_diff_op -&gt; 'a rng_diff_op
  val <a href="#val-leastcommonleftmultiple">LeastCommonLeftMultiple</a> : 'a rng_diff * 'a rng_diff_op * 'a rng_diff_op -&gt; 'a rng_diff_op
  val <a href="#val-adjoint">Adjoint</a> : 'a rng_diff * 'a rng_diff_op -&gt; 'a rng_diff_op
  val <a href="#val-symmetricpower">SymmetricPower</a> : MathBudget.t * 'a rng_diff * 'a rng_diff_op * int -&gt; ('a rng_diff_op, unit) MathError.decision
  val <a href="#val-exteriorpower">ExteriorPower</a> : MathBudget.t * 'a rng_diff * 'a rng_diff_op * int -&gt; ('a rng_diff_op, unit) MathError.decision
  val <a href="#val-indicialpolynomial">IndicialPolynomial</a> : 'a RingCtx.field_ctx * 'a RatFunc.rfrac rng_diff_op * 'a option -&gt; 'a PolyCtx.poly
  val <a href="#val-rationalsolutions">RationalSolutions</a> :
      MathBudget.t * 'a RingCtx.field_ctx * 'a RatFunc.rfrac rng_diff_op
      -&gt; ('a RatFunc.rfrac list, unit) MathError.decision
  val <a href="#val-factorisation">Factorisation</a> :
      MathBudget.t * 'a RingCtx.field_ctx * 'a RatFunc.rfrac rng_diff_op
      -&gt; ('a RatFunc.rfrac rng_diff_op list * 'a RatFunc.rfrac, 'a RatFunc.rfrac rng_diff_op list) MathError.decision
  val <a href="#val-formalsolutiondata">FormalSolutionData</a> :
      MathBudget.t * 'k AlgClosure.closure * 'k RatFunc.rfrac rng_diff_op * 'k option * int
      -&gt; ('k AlgClosure.closure * ('k AlgClosure.elt PuiseuxSeries.pser * 'k AlgClosure.elt PuiseuxSeries.pser list) list,
          unit) MathError.decision
end
</pre>

### <a name="type-rng_diff"></a>`rng_diff`

```sml
type 'a rng_diff
```

Differential field handle `(F, delta)`.

### <a name="type-rng_diff_op"></a>`rng_diff_op`

```sml
type 'a rng_diff_op
```

Differential operator handle `L in F[D]`.

### <a name="val-rationaldifferentialfield"></a>`RationalDifferentialField`

```sml
val RationalDifferentialField : 'a RingCtx.field_ctx -> 'a RatFunc.rfrac rng_diff
```

`RationalDifferentialField fctx` builds `(K(t), d/dt)`.

**Equivalents** Magma V2.30 [`RationalDifferentialField`](#val-rationaldifferentialfield).

### <a name="val-differentialoperator"></a>`DifferentialOperator`

```sml
val DifferentialOperator : 'a rng_diff * 'a vector -> 'a rng_diff_op
```

`DifferentialOperator (F, coeffs)` builds `sum c_k D^k` in `F[D]`.

**Equivalents** Magma V2.30 `DifferentialOperatorRing`.

### <a name="val-order"></a>`Order`

```sml
val Order : 'a rng_diff_op -> int
```

`Order L` returns the order of differential operator `L` (`~1` for zero).

**Equivalents** Magma V2.30 [`Order`](#val-order).

### <a name="val-greatestcommonrightdivisor"></a>`GreatestCommonRightDivisor`

```sml
val GreatestCommonRightDivisor : 'a rng_diff * 'a rng_diff_op * 'a rng_diff_op -> 'a rng_diff_op
```

`GreatestCommonRightDivisor (F, A, B)` computes `GCRD(A, B)` in `F[D]`.

**Equivalents** Magma V2.30 [`GreatestCommonRightDivisor`](#val-greatestcommonrightdivisor).

### <a name="val-leastcommonleftmultiple"></a>`LeastCommonLeftMultiple`

```sml
val LeastCommonLeftMultiple : 'a rng_diff * 'a rng_diff_op * 'a rng_diff_op -> 'a rng_diff_op
```

`LeastCommonLeftMultiple (F, A, B)` computes `LCLM(A, B)` in `F[D]`.

**Equivalents** Magma V2.30 [`LeastCommonLeftMultiple`](#val-leastcommonleftmultiple).

### <a name="val-adjoint"></a>`Adjoint`

```sml
val Adjoint : 'a rng_diff * 'a rng_diff_op -> 'a rng_diff_op
```

`Adjoint (F, L)` computes the Lagrange formal adjoint of `L`.

**Equivalents** Magma V2.30 [`Adjoint`](#val-adjoint).

### <a name="val-symmetricpower"></a>`SymmetricPower`

```sml
val SymmetricPower : MathBudget.t * 'a rng_diff * 'a rng_diff_op * int -> ('a rng_diff_op, unit) MathError.decision
```

`SymmetricPower (bdg, F, L, m)` computes `Sym^m(L)`.

**Equivalents** Magma V2.30 [`SymmetricPower`](#val-symmetricpower).

### <a name="val-exteriorpower"></a>`ExteriorPower`

```sml
val ExteriorPower : MathBudget.t * 'a rng_diff * 'a rng_diff_op * int -> ('a rng_diff_op, unit) MathError.decision
```

`ExteriorPower (bdg, F, L, m)` computes `Lambda^m(L)`.

**Equivalents** Magma V2.30 [`ExteriorPower`](#val-exteriorpower).

### <a name="val-indicialpolynomial"></a>`IndicialPolynomial`

```sml
val IndicialPolynomial : 'a RingCtx.field_ctx * 'a RatFunc.rfrac rng_diff_op * 'a option -> 'a PolyCtx.poly
```

`IndicialPolynomial (fctx, L, ptOpt)` computes the indicial polynomial of `L` at `ptOpt`.

**Equivalents** Magma V2.30 [`IndicialPolynomial`](#val-indicialpolynomial).

### <a name="val-rationalsolutions"></a>`RationalSolutions`

```sml
val RationalSolutions :
    MathBudget.t * 'a RingCtx.field_ctx * 'a RatFunc.rfrac rng_diff_op
    -> ('a RatFunc.rfrac list, unit) MathError.decision
```

`RationalSolutions (bdg, fctx, L)` computes a `K`\-basis of rational solutions of `L(y) = 0`.

**Equivalents** Magma V2.30 [`RationalSolutions`](#val-rationalsolutions).

### <a name="val-factorisation"></a>`Factorisation`

```sml
val Factorisation :
    MathBudget.t * 'a RingCtx.field_ctx * 'a RatFunc.rfrac rng_diff_op
    -> ('a RatFunc.rfrac rng_diff_op list * 'a RatFunc.rfrac, 'a RatFunc.rfrac rng_diff_op list) MathError.decision
```

`Factorisation (bdg, fctx, L)` factors `L` into irreducible operators `(factors, leadCoeff)`.

**Equivalents** Magma V2.30 [`Factorisation`](#val-factorisation) on `RngDiffOp`.

### <a name="val-formalsolutiondata"></a>`FormalSolutionData`

```sml
val FormalSolutionData :
    MathBudget.t * 'k AlgClosure.closure * 'k RatFunc.rfrac rng_diff_op * 'k option * int
    -> ('k AlgClosure.closure * ('k AlgClosure.elt PuiseuxSeries.pser * 'k AlgClosure.elt PuiseuxSeries.pser list) list,
        unit) MathError.decision
```

`FormalSolutionData (bdg, ac, L, ptOpt, precTerms)` computes formal local Puiseux/log solutions around `ptOpt`.

**Equivalents** Magma V2.30 [`FormalSolutionData`](#val-formalsolutiondata).

---

<sub>Generated by runedoc from lib/compat/magma/commalg/magma\_rng\_diff\_sig.sml; do not edit.</sub>

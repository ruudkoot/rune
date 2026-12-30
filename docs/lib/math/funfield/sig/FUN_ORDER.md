# signature FUN_ORDER

[Function Fields](../README.md) &rsaquo; Mathematics &rsaquo; **FUN_ORDER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 48 of 48 entries documented |
| Tests | not listed |
| Source | [lib/math/funfield/fun\_order\_sig.sml](../../../../../lib/math/funfield/fun_order_sig.sml) |

## Synopsis

```sml
signature FUN_ORDER
structure FunOrder :> FUN_ORDER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FunOrder`](../str/FunOrder.md) |  | [lib/math/funfield/fun\_order.sml](../../../../../lib/math/funfield/fun_order.sml) |

Finite and infinite orders of algebraic function fields `F = K(x)[y]/(f)`:
equation orders `K[x][y_int]` and `K[1/x][y_oo]`, maximal orders via Round-2
and Montes enlargement over `K[x]` and `K[1/x]`, integral bases,
discriminants, indices, fractional ideals in canonical `K[t]` row-HNF,
prime ideal decomposition, differents, and [`RingCtx.dedekind_ctx`](../../algebra/sig/RING_CTX.md#type-dedekind_ctx) adapters.

**Equivalents** Magma V2.30 H46 `EquationOrderFinite`,
`EquationOrderInfinite`, `MaximalOrderFinite`, `MaximalOrderInfinite`,
`Basis`, `Discriminant`, `Index`, `Different`, `Ideal`, `Factorization`,
`Decomposition`, `Valuation`, `Norm`.

## Contents

[Types](#types) &middot;
[Order construction](#order-construction) &middot;
[Order inspection and coordinates](#order-inspection-and-coordinates) &middot;
[Fractional ideals and prime decomposition](#fractional-ideals-and-prime-decomposition)

## Interface

<pre>
signature FUN_ORDER =
sig
  type 'a <a href="#type-order">order</a>
  type 'a <a href="#type-ideal">ideal</a>
  type 'a <a href="#type-prime_factor">prime_factor</a> = {
    <a href="#fld-prime_factor.ideal">ideal</a> : 'a ideal,
    <a href="#fld-prime_factor.basepoly">basePoly</a> : 'a PolyCtx.poly,
    <a href="#fld-prime_factor.ramindex">ramIndex</a> : int,
    <a href="#fld-prime_factor.inertiadeg">inertiaDeg</a> : int,
    <a href="#fld-prime_factor.uniformizer">uniformizer</a> : 'a AlgFunField.elt,
    <a href="#fld-prime_factor.antiuniformizer">antiUniformizer</a> : 'a AlgFunField.elt
  }
  val <a href="#val-equationorderfinite">equationOrderFinite</a> : 'a AlgFunField.field -&gt; 'a order
  val <a href="#val-equationorderinfinite">equationOrderInfinite</a> : 'a AlgFunField.field -&gt; 'a order
  val <a href="#val-maximalorderfinite">maximalOrderFinite</a> : 'a AlgFunField.field -&gt; 'a order
  val <a href="#val-maximalorderinfinite">maximalOrderInfinite</a> : 'a AlgFunField.field -&gt; 'a order
  val <a href="#val-pmaximalorder">pMaximalOrder</a> : 'a order * 'a PolyCtx.poly -&gt; 'a order
  val <a href="#val-field">field</a> : 'a order -&gt; 'a AlgFunField.field
  val <a href="#val-isinfinite">isInfinite</a> : 'a order -&gt; bool
  val <a href="#val-ismaximal">isMaximal</a> : 'a order -&gt; bool
  val <a href="#val-degree">degree</a> : 'a order -&gt; int
  val <a href="#val-basis">basis</a> : 'a order -&gt; 'a AlgFunField.elt vector
  val <a href="#val-basismatrix">basisMatrix</a> : 'a order -&gt; 'a RatFunc.rfrac MatCtx.mat
  val <a href="#val-basismatrixinv">basisMatrixInv</a> : 'a order -&gt; 'a RatFunc.rfrac MatCtx.mat
  val <a href="#val-discriminant">discriminant</a> : 'a order -&gt; 'a PolyCtx.poly
  val <a href="#val-index">index</a> : 'a order -&gt; 'a PolyCtx.poly
  val <a href="#val-toordercoords">toOrderCoords</a> : 'a order * 'a AlgFunField.elt -&gt; 'a RatFunc.rfrac vector
  val <a href="#val-fromordercoords">fromOrderCoords</a> : 'a order * 'a RatFunc.rfrac vector -&gt; 'a AlgFunField.elt
  val <a href="#val-isintegral">isIntegral</a> : 'a order * 'a AlgFunField.elt -&gt; bool
  val <a href="#val-codifferent">codifferent</a> : 'a order -&gt; 'a ideal
  val <a href="#val-different">different</a> : 'a order -&gt; 'a ideal
  val <a href="#val-idealorder">idealOrder</a> : 'a ideal -&gt; 'a order
  val <a href="#val-oneideal">oneIdeal</a> : 'a order -&gt; 'a ideal
  val <a href="#val-principalideal">principalIdeal</a> : 'a order * 'a AlgFunField.elt -&gt; 'a ideal
  val <a href="#val-idealfromgens">idealFromGens</a> : 'a order * 'a AlgFunField.elt list -&gt; 'a ideal
  val <a href="#val-idealfromhnf">idealFromHnf</a> : 'a order * 'a PolyCtx.poly MatCtx.mat * 'a PolyCtx.poly -&gt; 'a ideal
  val <a href="#val-idealhnf">idealHnf</a> : 'a ideal -&gt; 'a PolyCtx.poly MatCtx.mat
  val <a href="#val-idealdenom">idealDenom</a> : 'a ideal -&gt; 'a PolyCtx.poly
  val <a href="#val-idealbasis">idealBasis</a> : 'a ideal -&gt; 'a AlgFunField.elt vector
  val <a href="#val-idealequal">idealEqual</a> : 'a ideal * 'a ideal -&gt; bool
  val <a href="#val-idealcompare">idealCompare</a> : 'a ideal * 'a ideal -&gt; General.order
  val <a href="#val-idealisintegral">idealIsIntegral</a> : 'a ideal -&gt; bool
  val <a href="#val-idealcontains">idealContains</a> : 'a ideal * 'a AlgFunField.elt -&gt; bool
  val <a href="#val-idealsubset">idealSubset</a> : 'a ideal * 'a ideal -&gt; bool
  val <a href="#val-idealadd">idealAdd</a> : 'a ideal * 'a ideal -&gt; 'a ideal
  val <a href="#val-idealintersect">idealIntersect</a> : 'a ideal * 'a ideal -&gt; 'a ideal
  val <a href="#val-idealmul">idealMul</a> : 'a ideal * 'a ideal -&gt; 'a ideal
  val <a href="#val-idealpow">idealPow</a> : 'a ideal * int -&gt; 'a ideal
  val <a href="#val-idealinv">idealInv</a> : 'a ideal -&gt; 'a ideal
  val <a href="#val-idealdiv">idealDiv</a> : 'a ideal * 'a ideal -&gt; 'a ideal
  val <a href="#val-idealcolon">idealColon</a> : 'a ideal * 'a ideal -&gt; 'a ideal
  val <a href="#val-idealnorm">idealNorm</a> : 'a ideal -&gt; 'a RatFunc.rfrac
  val <a href="#val-decomposeprime">decomposePrime</a> : 'a order * 'a PolyCtx.poly -&gt; 'a prime_factor list
  val <a href="#val-idealfactor">idealFactor</a> : 'a ideal -&gt; ('a prime_factor * int) list
  val <a href="#val-valuationatprime">valuationAtPrime</a> : 'a prime_factor * 'a AlgFunField.elt -&gt; int
  val <a href="#val-idealvaluationatprime">idealValuationAtPrime</a> : 'a prime_factor * 'a ideal -&gt; int
  val <a href="#val-dedekindctx">dedekindCtx</a> : 'a order -&gt; ('a AlgFunField.elt, 'a ideal) RingCtx.dedekind_ctx
end
</pre>

## Types

### <a name="type-order"></a>`order`

```sml
type 'a order
```

Handle for a finite (`K[x]`) or infinite (`K[1/x]`) order of `F`.

### <a name="type-ideal"></a>`ideal`

```sml
type 'a ideal
```

Nonzero fractional ideal of an order stored in canonical `K[t]` row-HNF.

### <a name="type-prime_factor"></a>`prime_factor`

```sml
type 'a prime_factor = {
  ideal : 'a ideal,
  basePoly : 'a PolyCtx.poly,
  ramIndex : int,
  inertiaDeg : int,
  uniformizer : 'a AlgFunField.elt,
  antiUniformizer : 'a AlgFunField.elt
}
```

Prime ideal factor of `p(t) * O` in a maximal order `O`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-prime_factor.ideal"></a>`ideal` | `'a ideal` | Prime ideal `P` of `O`. |
| <a name="fld-prime_factor.basepoly"></a>`basePoly` | `'a PolyCtx.poly` | Monic irreducible `p(t)` below `P` (`u` for infinite). |
| <a name="fld-prime_factor.ramindex"></a>`ramIndex` | `int` | Ramification index `e(P \| p)`. |
| <a name="fld-prime_factor.inertiadeg"></a>`inertiaDeg` | `int` | Inertia degree `f(P \| p) = [O/P : K[t]/(p)]`. |
| <a name="fld-prime_factor.uniformizer"></a>`uniformizer` | `'a AlgFunField.elt` | Local uniformizer `pi in P \ P^2`. |
| <a name="fld-prime_factor.antiuniformizer"></a>`antiUniformizer` | `'a AlgFunField.elt` | Element `tau in P^-1 \ O` with `v_P(tau) = -1`. |

## Order construction

### <a name="val-equationorderfinite"></a>`equationOrderFinite`

```sml
val equationOrderFinite : 'a AlgFunField.field -> 'a order
```

`equationOrderFinite f` returns the finite equation order `K[x][y_int]` of `f`.

**Equivalents** Magma V2.30 H46 `EquationOrderFinite`.

### <a name="val-equationorderinfinite"></a>`equationOrderInfinite`

```sml
val equationOrderInfinite : 'a AlgFunField.field -> 'a order
```

`equationOrderInfinite f` returns the infinite equation order `K[1/x][y_oo]` of `f`.

**Equivalents** Magma V2.30 H46 `EquationOrderInfinite`.

### <a name="val-maximalorderfinite"></a>`maximalOrderFinite`

```sml
val maximalOrderFinite : 'a AlgFunField.field -> 'a order
```

`maximalOrderFinite f` computes the finite maximal order `O_{F,fin}` over `K[x]` via Round-2.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` or `Budget` if `f` is inseparable, lacks a required factorizer, or exceeds iteration budget.

**Equivalents** Magma V2.30 H46 `MaximalOrderFinite`.

### <a name="val-maximalorderinfinite"></a>`maximalOrderInfinite`

```sml
val maximalOrderInfinite : 'a AlgFunField.field -> 'a order
```

`maximalOrderInfinite f` computes the infinite maximal order `O_{F,oo}` over `K[1/x]` localized at `1/x = 0` via Round-2.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` or `Budget` if `f` is inseparable or exceeds iteration budget.

**Equivalents** Magma V2.30 H46 `MaximalOrderInfinite`.

### <a name="val-pmaximalorder"></a>`pMaximalOrder`

```sml
val pMaximalOrder : 'a order * 'a PolyCtx.poly -> 'a order
```

`pMaximalOrder (ord, p)` enlarges `ord` to a `p`\-maximal order at monic irreducible `p(t)` via Round-2.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `Unsupported`, or `Budget` on invalid `p` or budget exhaustion.

## Order inspection and coordinates

### <a name="val-field"></a>`field`

```sml
val field : 'a order -> 'a AlgFunField.field
```

`field ord` returns the parent algebraic function field of `ord`.

### <a name="val-isinfinite"></a>`isInfinite`

```sml
val isInfinite : 'a order -> bool
```

`isInfinite ord` returns `true` iff `ord` is an infinite order over `K[1/x]`.

### <a name="val-ismaximal"></a>`isMaximal`

```sml
val isMaximal : 'a order -> bool
```

`isMaximal ord` returns `true` iff `ord` is certified maximal (locally at `1/x = 0` for infinite orders).

### <a name="val-degree"></a>`degree`

```sml
val degree : 'a order -> int
```

`degree ord` returns the `K[t]`\-rank `[F : K(x)]` of `ord`.

### <a name="val-basis"></a>`basis`

```sml
val basis : 'a order -> 'a AlgFunField.elt vector
```

`basis ord` returns the `K[t]`\-basis elements `w_0, ..., w_{n-1}` of `ord` in `F`.

**Equivalents** Magma V2.30 H46 `Basis`.

### <a name="val-basismatrix"></a>`basisMatrix`

```sml
val basisMatrix : 'a order -> 'a RatFunc.rfrac MatCtx.mat
```

`basisMatrix ord` returns the `n`\-by-`n` matrix over `K(t)` expressing `basis ord` in the equation-order power basis.

**Equivalents** Magma V2.30 H46 `BasisMatrix`.

### <a name="val-basismatrixinv"></a>`basisMatrixInv`

```sml
val basisMatrixInv : 'a order -> 'a RatFunc.rfrac MatCtx.mat
```

`basisMatrixInv ord` returns the inverse of `basisMatrix ord` over `K(t)`.

### <a name="val-discriminant"></a>`discriminant`

```sml
val discriminant : 'a order -> 'a PolyCtx.poly
```

`discriminant ord` returns the discriminant polynomial `Disc(ord / K[t])` in `K[t]`.

**Equivalents** Magma V2.30 H46 `Discriminant`.

### <a name="val-index"></a>`index`

```sml
val index : 'a order -> 'a PolyCtx.poly
```

`index ord` returns the monic index polynomial `[ord : ord_eq]` in `K[t]`.

**Equivalents** Magma V2.30 H46 `Index`.

### <a name="val-toordercoords"></a>`toOrderCoords`

```sml
val toOrderCoords : 'a order * 'a AlgFunField.elt -> 'a RatFunc.rfrac vector
```

`toOrderCoords (ord, a)` expresses `a in F` as coordinates in `basis ord` over `K(t)` (`t = x` or `t = 1/x`).

### <a name="val-fromordercoords"></a>`fromOrderCoords`

```sml
val fromOrderCoords : 'a order * 'a RatFunc.rfrac vector -> 'a AlgFunField.elt
```

`fromOrderCoords (ord, cs)` reconstructs `sum cs[i] * w_i` in `F` from `K(t)`\-coordinates `cs`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if length of `cs` differs from `degree ord`.

### <a name="val-isintegral"></a>`isIntegral`

```sml
val isIntegral : 'a order * 'a AlgFunField.elt -> bool
```

`isIntegral (ord, a)` tests whether `a` belongs to `ord` (locally at `1/x = 0` for infinite orders).

### <a name="val-codifferent"></a>`codifferent`

```sml
val codifferent : 'a order -> 'a ideal
```

`codifferent ord` returns the dual fractional ideal `O^vee = {a in F : Tr(a * O) <= K[t]}`.

**Equivalents** Magma V2.30 H46 `Codifferent`.

### <a name="val-different"></a>`different`

```sml
val different : 'a order -> 'a ideal
```

`different ord` returns the different ideal `D(O / K[t]) = (O^vee)^-1` of maximal `ord`.

**Equivalents** Magma V2.30 H46 `Different`.

## Fractional ideals and prime decomposition

### <a name="val-idealorder"></a>`idealOrder`

```sml
val idealOrder : 'a ideal -> 'a order
```

`idealOrder idl` returns the parent order of `idl`.

### <a name="val-oneideal"></a>`oneIdeal`

```sml
val oneIdeal : 'a order -> 'a ideal
```

`oneIdeal ord` returns the unit ideal `1 * ord`.

### <a name="val-principalideal"></a>`principalIdeal`

```sml
val principalIdeal : 'a order * 'a AlgFunField.elt -> 'a ideal
```

`principalIdeal (ord, a)` constructs the principal fractional ideal `a * ord`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `a = 0`.

### <a name="val-idealfromgens"></a>`idealFromGens`

```sml
val idealFromGens : 'a order * 'a AlgFunField.elt list -> 'a ideal
```

`idealFromGens (ord, gens)` constructs the fractional ideal `sum g_i * ord` generated by `gens`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if all generators are zero.

**Equivalents** Magma V2.30 H46 `Ideal`.

### <a name="val-idealfromhnf"></a>`idealFromHnf`

```sml
val idealFromHnf : 'a order * 'a PolyCtx.poly MatCtx.mat * 'a PolyCtx.poly -> 'a ideal
```

`idealFromHnf (ord, h, den)` builds the fractional ideal whose `K[t]`\-basis is `(1 / den) * h` in `basis ord`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Singular` on invalid matrix or denominator.

### <a name="val-idealhnf"></a>`idealHnf`

```sml
val idealHnf : 'a ideal -> 'a PolyCtx.poly MatCtx.mat
```

`idealHnf idl` returns the canonical `n`\-by-`n` numerator row-HNF matrix over `K[t]` of `idl`.

### <a name="val-idealdenom"></a>`idealDenom`

```sml
val idealDenom : 'a ideal -> 'a PolyCtx.poly
```

`idealDenom idl` returns the canonical monic denominator polynomial `d(t)` of `idl`.

### <a name="val-idealbasis"></a>`idealBasis`

```sml
val idealBasis : 'a ideal -> 'a AlgFunField.elt vector
```

`idealBasis idl` returns the `K[t]`\-basis elements of `idl` in `F`.

### <a name="val-idealequal"></a>`idealEqual`

```sml
val idealEqual : 'a ideal * 'a ideal -> bool
```

`idealEqual (i1, i2)` tests exact equality of fractional ideals `i1` and `i2`.

### <a name="val-idealcompare"></a>`idealCompare`

```sml
val idealCompare : 'a ideal * 'a ideal -> General.order
```

`idealCompare (i1, i2)` returns a canonical total ordering on fractional ideals of the same order.

### <a name="val-idealisintegral"></a>`idealIsIntegral`

```sml
val idealIsIntegral : 'a ideal -> bool
```

`idealIsIntegral idl` tests whether `idl <= idealOrder idl`.

### <a name="val-idealcontains"></a>`idealContains`

```sml
val idealContains : 'a ideal * 'a AlgFunField.elt -> bool
```

`idealContains (idl, a)` tests whether `a in idl`.

### <a name="val-idealsubset"></a>`idealSubset`

```sml
val idealSubset : 'a ideal * 'a ideal -> bool
```

`idealSubset (i1, i2)` tests whether `i1 <= i2`.

### <a name="val-idealadd"></a>`idealAdd`

```sml
val idealAdd : 'a ideal * 'a ideal -> 'a ideal
```

`idealAdd (i1, i2)` computes the ideal sum `i1 + i2`.

### <a name="val-idealintersect"></a>`idealIntersect`

```sml
val idealIntersect : 'a ideal * 'a ideal -> 'a ideal
```

`idealIntersect (i1, i2)` computes the ideal intersection `i1 cap i2`.

### <a name="val-idealmul"></a>`idealMul`

```sml
val idealMul : 'a ideal * 'a ideal -> 'a ideal
```

`idealMul (i1, i2)` computes the ideal product `i1 * i2`.

### <a name="val-idealpow"></a>`idealPow`

```sml
val idealPow : 'a ideal * int -> 'a ideal
```

`idealPow (idl, e)` computes `idl^e` for signed integer exponent `e`.

### <a name="val-idealinv"></a>`idealInv`

```sml
val idealInv : 'a ideal -> 'a ideal
```

`idealInv idl` computes the inverse fractional ideal `idl^-1 = (O : idl)` of `idl`.

### <a name="val-idealdiv"></a>`idealDiv`

```sml
val idealDiv : 'a ideal * 'a ideal -> 'a ideal
```

`idealDiv (i1, i2)` computes the ideal quotient `i1 * i2^-1`.

### <a name="val-idealcolon"></a>`idealColon`

```sml
val idealColon : 'a ideal * 'a ideal -> 'a ideal
```

`idealColon (i1, i2)` computes the colon ideal `(i1 : i2) = {a in F : a * i2 <= i1}`.

### <a name="val-idealnorm"></a>`idealNorm`

```sml
val idealNorm : 'a ideal -> 'a RatFunc.rfrac
```

`idealNorm idl` returns the canonical norm `N(idl)` in `K(t)`.

**Equivalents** Magma V2.30 H46 `Norm`.

### <a name="val-decomposeprime"></a>`decomposePrime`

```sml
val decomposePrime : 'a order * 'a PolyCtx.poly -> 'a prime_factor list
```

`decomposePrime (ord, p)` decomposes `p(t) * ord` into prime ideal factors of maximal `ord`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `NotIrreducible`, or `Unsupported` on invalid `p` or non-maximal `ord`.

**Equivalents** Magma V2.30 H46 `Decomposition`.

### <a name="val-idealfactor"></a>`idealFactor`

```sml
val idealFactor : 'a ideal -> ('a prime_factor * int) list
```

`idealFactor idl` completely factors nonzero fractional ideal `idl` of a maximal order into prime powers.

**Equivalents** Magma V2.30 H46 `Factorization`.

### <a name="val-valuationatprime"></a>`valuationAtPrime`

```sml
val valuationAtPrime : 'a prime_factor * 'a AlgFunField.elt -> int
```

`valuationAtPrime (pf, a)` computes the exact discrete valuation `v_P(a)` of nonzero `a in F`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `a = 0`.

**Equivalents** Magma V2.30 H46 `Valuation`.

### <a name="val-idealvaluationatprime"></a>`idealValuationAtPrime`

```sml
val idealValuationAtPrime : 'a prime_factor * 'a ideal -> int
```

`idealValuationAtPrime (pf, idl)` computes the exact valuation `v_P(idl)`.

### <a name="val-dedekindctx"></a>`dedekindCtx`

```sml
val dedekindCtx : 'a order -> ('a AlgFunField.elt, 'a ideal) RingCtx.dedekind_ctx
```

`dedekindCtx ord` exposes maximal order `ord` as a first-class [`RingCtx.dedekind_ctx`](../../algebra/sig/RING_CTX.md#type-dedekind_ctx).

---

<sub>Generated by runedoc from lib/math/funfield/fun\_order\_sig.sml; do not edit.</sub>

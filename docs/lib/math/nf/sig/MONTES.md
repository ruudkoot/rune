# signature MONTES

[Number Fields](../README.md) &rsaquo; Mathematics &rsaquo; **MONTES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 40 of 40 entries documented |
| Tests | not listed |
| Source | [lib/math/nf/montes\_sig.sml](../../../../../lib/math/nf/montes_sig.sml) |

## Synopsis

```sml
signature MONTES
structure Montes :> MONTES
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Montes`](../str/Montes.md) |  | [lib/math/nf/montes.sml](../../../../../lib/math/nf/montes.sml) |

Guardia-Montes-Nart OM / Montes algorithm for prime ideal decomposition and
`p`\-maximal orders of number fields `K = Q[x]/(f)` at arbitrary primes, plus
general non-maximal orders `O <= O_K`, conductors, colon ideals,
multiplicator rings, invertibility, and non-maximal Picard groups.

Constructs complete higher-order Okutsu-Montes types `(phi_k; lambda_k, psi_k)`,
lifts local `p`\-adic factors via Montes refinement and Hensel iteration,
assembles Okutsu local integral bases into certified global maximal orders
satisfying `disc(O_K) * [O_K : Z[alpha]]^2 = disc(f)`, and computes
`Pic(O)` via the exact conductor sequence
`1 -> O_K^*/O^* -> (O_K/f)^*/(O/f)^* -> Pic(O) -> Cl(O_K) -> 1`.

**Equivalents** Magma V2.30 H39 `MaximalOrder`, [`pMaximalOrder`](#val-pmaximalorder),
`Decomposition`, `Order`, `Conductor`, `ColonIdeal`, `MultiplicatorRing`,
`IsInvertible`, `PicardGroup`, `RingClassGroup`.

## Contents

[Types](#types) &middot;
[Montes OM types, prime decomposition, and maximal orders](#montes-om-types-prime-decomposition-and-maximal-orders) &middot;
[Non-maximal orders \`O \<= O\_K\`](#non-maximal-orders-o--ok) &middot;
[Fractional ideals of non-maximal orders, colon ideals, and Picard groups](#fractional-ideals-of-non-maximal-orders-colon-ideals-and-picard-groups)

## Interface

<pre>
signature MONTES =
sig
  type <a href="#type-om_level">om_level</a> = {
    <a href="#fld-om_level.orderlevel">orderLevel</a> : int,
    <a href="#fld-om_level.phi">phi</a> : IntPoly.t,
    <a href="#fld-om_level.slopenum">slopeNum</a> : int,
    <a href="#fld-om_level.slopeden">slopeDen</a> : int,
    <a href="#fld-om_level.inertiastep">inertiaStep</a> : int,
    <a href="#fld-om_level.residualfield">residualField</a> : FiniteField.field,
    <a href="#fld-om_level.residualpoly">residualPoly</a> : FiniteField.elt vector
  }
  type <a href="#type-om_type">om_type</a> = {
    <a href="#fld-om_type.prime">prime</a> : IntInf.int,
    <a href="#fld-om_type.omorder">omOrder</a> : int,
    <a href="#fld-om_type.ramindex">ramIndex</a> : int,
    <a href="#fld-om_type.inertiadeg">inertiaDeg</a> : int,
    <a href="#fld-om_type.localdeg">localDeg</a> : int,
    <a href="#fld-om_type.levels">levels</a> : om_level list,
    <a href="#fld-om_type.localfactorapprox">localFactorApprox</a> : IntPoly.t,
    <a href="#fld-om_type.liftprec">liftPrec</a> : int,
    <a href="#fld-om_type.okutsubasis">okutsuBasis</a> : RatPoly.t vector
  }
  type <a href="#type-prime_dec_entry">prime_dec_entry</a> = {
    <a href="#fld-prime_dec_entry.omtype">omType</a> : om_type,
    <a href="#fld-prime_dec_entry.ramindex">ramIndex</a> : int,
    <a href="#fld-prime_dec_entry.inertiadeg">inertiaDeg</a> : int,
    <a href="#fld-prime_dec_entry.norm">norm</a> : IntInf.int,
    <a href="#fld-prime_dec_entry.twoeltgen">twoEltGen</a> : RatPoly.t,
    <a href="#fld-prime_dec_entry.ideal">ideal</a> : Ideal.t option,
    <a href="#fld-prime_dec_entry.primeideal">primeIdeal</a> : Nf.prime_ideal option
  }
  type <a href="#type-max_order_result">max_order_result</a> = {
    <a href="#fld-max_order_result.poly">poly</a> : IntPoly.t,
    <a href="#fld-max_order_result.basis">basis</a> : RatPoly.t vector,
    <a href="#fld-max_order_result.basismat">basisMat</a> : IntMat.t,
    <a href="#fld-max_order_result.basisden">basisDen</a> : IntInf.int,
    <a href="#fld-max_order_result.index">index</a> : IntInf.int,
    <a href="#fld-max_order_result.disc">disc</a> : IntInf.int,
    <a href="#fld-max_order_result.polydisc">polyDisc</a> : IntInf.int,
    <a href="#fld-max_order_result.certified">certified</a> : bool
  }
  type <a href="#type-order">order</a>
  eqtype <a href="#type-ord_ideal">ord_ideal</a>
  type <a href="#type-picard_data">picard_data</a> = {
    <a href="#fld-picard_data.order">order</a> : order,
    <a href="#fld-picard_data.group">group</a> : AbelianGroup.t,
    <a href="#fld-picard_data.gens">gens</a> : ord_ideal list,
    <a href="#fld-picard_data.classmap">classMap</a> : ord_ideal -&gt; AbelianGroup.elt,
    <a href="#fld-picard_data.isprincipal">isPrincipal</a> : ord_ideal -&gt; Nf.elt option
  }
  val <a href="#val-omtypes">omTypes</a> : IntPoly.t * IntInf.int -&gt; om_type list
  val <a href="#val-primedecomposition">primeDecomposition</a> : IntPoly.t * IntInf.int -&gt; prime_dec_entry list
  val <a href="#val-primedecompositionnf">primeDecompositionNf</a> : Nf.t * IntInf.int -&gt; prime_dec_entry list
  val <a href="#val-pmaximalorder">pMaximalOrder</a> : IntPoly.t * IntInf.int -&gt; max_order_result
  val <a href="#val-maximalorder">maximalOrder</a> : IntPoly.t -&gt; max_order_result
  val <a href="#val-maximalorderofnf">maximalOrderOfNf</a> : Nf.t -&gt; order
  val <a href="#val-equationorder">equationOrder</a> : Nf.t -&gt; order
  val <a href="#val-suborder">suborder</a> : Nf.t * Nf.elt list -&gt; order
  val <a href="#val-orderfrombasis">orderFromBasis</a> : Nf.t * IntMat.t -&gt; order
  val <a href="#val-orderfromconductor">orderFromConductor</a> : Nf.t * IntInf.int -&gt; order
  val <a href="#val-ordernf">orderNf</a> : order -&gt; Nf.t
  val <a href="#val-orderbasismat">orderBasisMat</a> : order -&gt; IntMat.t
  val <a href="#val-orderbasis">orderBasis</a> : order -&gt; Nf.elt vector
  val <a href="#val-orderindex">orderIndex</a> : order -&gt; IntInf.int
  val <a href="#val-orderdisc">orderDisc</a> : order -&gt; IntInf.int
  val <a href="#val-orderequal">orderEqual</a> : order * order -&gt; bool
  val <a href="#val-ordercontains">orderContains</a> : order * Nf.elt -&gt; bool
  val <a href="#val-ismaximalorder">isMaximalOrder</a> : order -&gt; bool
  val <a href="#val-conductor">conductor</a> : order -&gt; {<a href="#fld-conductor.ordideal">ordIdeal</a> : ord_ideal, <a href="#fld-conductor.maxideal">maxIdeal</a> : Ideal.t}
  val <a href="#val-orderasideal">orderAsIdeal</a> : order -&gt; ord_ideal
  val <a href="#val-ordidealfromgens">ordIdealFromGens</a> : order * Nf.elt list -&gt; ord_ideal
  val <a href="#val-ordidealfrommax">ordIdealFromMax</a> : order * Ideal.t -&gt; ord_ideal
  val <a href="#val-ordidealtomatrix">ordIdealToMatrix</a> : ord_ideal -&gt; IntMat.t * IntInf.int
  val <a href="#val-ordidealequal">ordIdealEqual</a> : ord_ideal * ord_ideal -&gt; bool
  val <a href="#val-ordidealcontains">ordIdealContains</a> : ord_ideal * Nf.elt -&gt; bool
  val <a href="#val-ordidealadd">ordIdealAdd</a> : order * ord_ideal * ord_ideal -&gt; ord_ideal
  val <a href="#val-ordidealmul">ordIdealMul</a> : order * ord_ideal * ord_ideal -&gt; ord_ideal
  val <a href="#val-ordidealintersect">ordIdealIntersect</a> : order * ord_ideal * ord_ideal -&gt; ord_ideal
  val <a href="#val-ordidealnorm">ordIdealNorm</a> : order * ord_ideal -&gt; Rational.t
  val <a href="#val-colonideal">colonIdeal</a> : order * ord_ideal * ord_ideal -&gt; ord_ideal
  val <a href="#val-multiplicatorring">multiplicatorRing</a> : order * ord_ideal -&gt; order
  val <a href="#val-isinvertibleideal">isInvertibleIdeal</a> : order * ord_ideal -&gt; bool
  val <a href="#val-picardgroup">picardGroup</a> : Bnf.t * order -&gt; picard_data
end
</pre>

## Types

### <a name="type-om_level"></a>`om_level`

```sml
type om_level = {
  orderLevel : int,
  phi : IntPoly.t,
  slopeNum : int,
  slopeDen : int,
  inertiaStep : int,
  residualField : FiniteField.field,
  residualPoly : FiniteField.elt vector
}
```

Single level `(phi_k, slope = h_k/e_k, psi_k)` of a Guardia-Montes-Nart OM type.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-om_level.orderlevel"></a>`orderLevel` | `int` | Level index `k >= 1`. |
| <a name="fld-om_level.phi"></a>`phi` | `IntPoly.t` | Monic key polynomial `phi_k in Z[x]`. |
| <a name="fld-om_level.slopenum"></a>`slopeNum` | `int` | Positive numerator `h_k` of negative slope `-h_k / e_k`. |
| <a name="fld-om_level.slopeden"></a>`slopeDen` | `int` | Positive denominator `e_k` (`gcd (h_k, e_k) = 1`). |
| <a name="fld-om_level.inertiastep"></a>`inertiaStep` | `int` | Degree `f_k = deg psi_k` of the residual factor. |
| <a name="fld-om_level.residualfield"></a>`residualField` | `FiniteField.field` | Residue field `F_k` at level `k`. |
| <a name="fld-om_level.residualpoly"></a>`residualPoly` | `FiniteField.elt vector` | Monic irreducible residual factor `psi_k in F_k[y]`. |

### <a name="type-om_type"></a>`om_type`

```sml
type om_type = {
  prime : IntInf.int,
  omOrder : int,
  ramIndex : int,
  inertiaDeg : int,
  localDeg : int,
  levels : om_level list,
  localFactorApprox : IntPoly.t,
  liftPrec : int,
  okutsuBasis : RatPoly.t vector
}
```

Complete OM representation of a single prime ideal `P | p * O_K`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-om_type.prime"></a>`prime` | `IntInf.int` | Rational prime `p`. |
| <a name="fld-om_type.omorder"></a>`omOrder` | `int` | Depth `r >= 1` of the OM tree branch. |
| <a name="fld-om_type.ramindex"></a>`ramIndex` | `int` | Total ramification index `e(P \| p)`. |
| <a name="fld-om_type.inertiadeg"></a>`inertiaDeg` | `int` | Total inertia degree `f(P \| p)`. |
| <a name="fld-om_type.localdeg"></a>`localDeg` | `int` | Local factor degree `e * f`. |
| <a name="fld-om_type.levels"></a>`levels` | `om_level list` | Ordered OM levels `1, ..., r`. |
| <a name="fld-om_type.localfactorapprox"></a>`localFactorApprox` | `IntPoly.t` | Monic `p`\-adic factor lift `F_P mod p^nu`. |
| <a name="fld-om_type.liftprec"></a>`liftPrec` | `int` | Precision exponent `nu` of `localFactorApprox`. |
| <a name="fld-om_type.okutsubasis"></a>`okutsuBasis` | `RatPoly.t vector` | Local Okutsu integral basis of `O_{K_P}` over `Z_p`. |

### <a name="type-prime_dec_entry"></a>`prime_dec_entry`

```sml
type prime_dec_entry = {
  omType : om_type,
  ramIndex : int,
  inertiaDeg : int,
  norm : IntInf.int,
  twoEltGen : RatPoly.t,
  ideal : Ideal.t option,
  primeIdeal : Nf.prime_ideal option
}
```

Prime ideal factor produced by Montes prime decomposition over `K = Q[x]/(f)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-prime_dec_entry.omtype"></a>`omType` | `om_type` | Complete OM type of the prime ideal. |
| <a name="fld-prime_dec_entry.ramindex"></a>`ramIndex` | `int` | Ramification index `e(P \| p)`. |
| <a name="fld-prime_dec_entry.inertiadeg"></a>`inertiaDeg` | `int` | Inertia degree `f(P \| p)`. |
| <a name="fld-prime_dec_entry.norm"></a>`norm` | `IntInf.int` | Prime ideal norm `p^f`. |
| <a name="fld-prime_dec_entry.twoeltgen"></a>`twoEltGen` | `RatPoly.t` | Second generator `alpha in O_K` with `P = p*O_K + alpha*O_K`. |
| <a name="fld-prime_dec_entry.ideal"></a>`ideal` | `Ideal.t option` | Exact [`Ideal.t`](../sig/IDEAL.md#type-t) when decomposed over an initialized [`Nf.t`](../sig/NF.md#type-t). |
| <a name="fld-prime_dec_entry.primeideal"></a>`primeIdeal` | `Nf.prime_ideal option` | Matching [`Nf.prime_ideal`](../sig/NF.md#type-prime_ideal) when decomposed over an [`Nf.t`](../sig/NF.md#type-t). |

### <a name="type-max_order_result"></a>`max_order_result`

```sml
type max_order_result = {
  poly : IntPoly.t,
  basis : RatPoly.t vector,
  basisMat : IntMat.t,
  basisDen : IntInf.int,
  index : IntInf.int,
  disc : IntInf.int,
  polyDisc : IntInf.int,
  certified : bool
}
```

Result of [`pMaximalOrder`](#val-pmaximalorder) or global [`maximalOrder`](#val-maximalorder) in row-basis convention.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-max_order_result.poly"></a>`poly` | `IntPoly.t` | Monic irreducible defining polynomial `f in Z[x]`. |
| <a name="fld-max_order_result.basis"></a>`basis` | `RatPoly.t vector` | Integral `Z`\-basis `[w_0, ..., w_{n-1}]` in `Q[x]`. |
| <a name="fld-max_order_result.basismat"></a>`basisMat` | `IntMat.t` | Canonical row-HNF numerator matrix `H` in power basis (`basis = (1/den)*H`). |
| <a name="fld-max_order_result.basisden"></a>`basisDen` | `IntInf.int` | Positive common denominator `den` of `basis`. |
| <a name="fld-max_order_result.index"></a>`index` | `IntInf.int` | Exact index `[O : Z[alpha]]`. |
| <a name="fld-max_order_result.disc"></a>`disc` | `IntInf.int` | Exact order discriminant `disc(O)`. |
| <a name="fld-max_order_result.polydisc"></a>`polyDisc` | `IntInf.int` | Defining polynomial discriminant `disc(f)`. |
| <a name="fld-max_order_result.certified"></a>`certified` | `bool` | `true` iff `disc * index^2 = polyDisc` and all prime factors verified. |

### <a name="type-order"></a>`order`

```sml
type order
```

General (possibly non-maximal) order `O <= O_K` in row-basis convention over `O_K`.

### <a name="type-ord_ideal"></a>`ord_ideal`

```sml
eqtype ord_ideal
```

Full-rank fractional `O`\-ideal `(1/den) * rowHnf` in `O_K`\-basis coordinates.

### <a name="type-picard_data"></a>`picard_data`

```sml
type picard_data = {
  order : order,
  group : AbelianGroup.t,
  gens : ord_ideal list,
  classMap : ord_ideal -> AbelianGroup.elt,
  isPrincipal : ord_ideal -> Nf.elt option
}
```

Picard group `Pic(O)` of an order `O <= O_K` with exact generators and principality test.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-picard_data.order"></a>`order` | `order` | Target order `O`. |
| <a name="fld-picard_data.group"></a>`group` | `AbelianGroup.t` | Finite abelian group `Pic(O)` in ascending invariants. |
| <a name="fld-picard_data.gens"></a>`gens` | `ord_ideal list` | Invertible integral `O`\-ideal generators aligned with `group`. |
| <a name="fld-picard_data.classmap"></a>`classMap` | `ord_ideal -> AbelianGroup.elt` | Maps any invertible fractional `O`\-ideal to its class in `Pic(O)`. |
| <a name="fld-picard_data.isprincipal"></a>`isPrincipal` | `ord_ideal -> Nf.elt option` | Returns `SOME alpha` with `I = alpha * O` if principal, else `NONE`. |

## Montes OM types, prime decomposition, and maximal orders

### <a name="val-omtypes"></a>`omTypes`

```sml
val omTypes : IntPoly.t * IntInf.int -> om_type list
```

`omTypes (poly, p)` runs the Guardia-Montes-Nart OM algorithm on monic irreducible `poly` at prime `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime`, `NotIrreducible`, or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid inputs.

**Equivalents** Magma V2.30 H39 `Decomposition` (Montes OM types).

### <a name="val-primedecomposition"></a>`primeDecomposition`

```sml
val primeDecomposition : IntPoly.t * IntInf.int -> prime_dec_entry list
```

`primeDecomposition (poly, p)` computes all prime ideals above `p` in `Q[x]/(poly)` via Montes.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime`, `NotIrreducible`, or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid inputs.

**Equivalents** Magma V2.30 H39 `Decomposition`.

### <a name="val-primedecompositionnf"></a>`primeDecompositionNf`

```sml
val primeDecompositionNf : Nf.t * IntInf.int -> prime_dec_entry list
```

`primeDecompositionNf (k, p)` computes Montes prime decomposition directly with [`Ideal.t`](../sig/IDEAL.md#type-t) and [`Nf.prime_ideal`](../sig/NF.md#type-prime_ideal) values in `k`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime.

**Equivalents** Magma V2.30 H39 `Decomposition`.

### <a name="val-pmaximalorder"></a>`pMaximalOrder`

```sml
val pMaximalOrder : IntPoly.t * IntInf.int -> max_order_result
```

`pMaximalOrder (poly, p)` computes the exact `p`\-maximal overorder of `Z[x]/(poly)` at prime `p` via Montes.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime`, `NotIrreducible`, or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid inputs.

**Equivalents** Magma V2.30 H39 [`pMaximalOrder`](#val-pmaximalorder).

### <a name="val-maximalorder"></a>`maximalOrder`

```sml
val maximalOrder : IntPoly.t -> max_order_result
```

`maximalOrder poly` computes the certified global maximal order `O_K` of `Q[x]/(poly)` via Montes across all primes dividing `disc(poly)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotIrreducible` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid `poly`.

**Equivalents** Magma V2.30 H39 `MaximalOrder`.

## Non-maximal orders \`O \<= O\_K\`

### <a name="val-maximalorderofnf"></a>`maximalOrderOfNf`

```sml
val maximalOrderOfNf : Nf.t -> order
```

`maximalOrderOfNf k` wraps the maximal order `O_K` of `k` as a [`Montes.order`](#type-order).

### <a name="val-equationorder"></a>`equationOrder`

```sml
val equationOrder : Nf.t -> order
```

`equationOrder k` returns the equation order `Z[theta] <= O_K` of `k`.

**Equivalents** Magma V2.30 H39 `EquationOrder`.

### <a name="val-suborder"></a>`suborder`

```sml
val suborder : Nf.t * Nf.elt list -> order
```

`suborder (k, gens)` constructs the smallest order `Z[gens] <= O_K` generated by `1` and integral `gens`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any element is non-integral or the subring has rank `< [K : Q]`.

**Equivalents** Magma V2.30 H39 `Order`.

### <a name="val-orderfrombasis"></a>`orderFromBasis`

```sml
val orderFromBasis : Nf.t * IntMat.t -> order
```

`orderFromBasis (k, basisMat)` constructs an order from an `n`\-by-`n` integer row matrix in `O_K`\-basis coordinates.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `basisMat` does not define a unital full-rank subring.

### <a name="val-orderfromconductor"></a>`orderFromConductor`

```sml
val orderFromConductor : Nf.t * IntInf.int -> order
```

`orderFromConductor (k, c)` constructs the order `Z + c * O_K` for integer `c >= 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c < 1`.

### <a name="val-ordernf"></a>`orderNf`

```sml
val orderNf : order -> Nf.t
```

`orderNf ord` returns the ambient number field `K`.

### <a name="val-orderbasismat"></a>`orderBasisMat`

```sml
val orderBasisMat : order -> IntMat.t
```

`orderBasisMat ord` returns the canonical `n`\-by-`n` row-HNF matrix of `ord` in `O_K`\-basis coordinates.

### <a name="val-orderbasis"></a>`orderBasis`

```sml
val orderBasis : order -> Nf.elt vector
```

`orderBasis ord` returns the `Z`\-basis elements of `ord` in `K`.

### <a name="val-orderindex"></a>`orderIndex`

```sml
val orderIndex : order -> IntInf.int
```

`orderIndex ord` returns the finite index `[O_K : ord]`.

**Equivalents** Magma V2.30 H39 `Index`.

### <a name="val-orderdisc"></a>`orderDisc`

```sml
val orderDisc : order -> IntInf.int
```

`orderDisc ord` returns `disc(ord) = [O_K : ord]^2 * disc(O_K)`.

**Equivalents** Magma V2.30 H39 `Discriminant`.

### <a name="val-orderequal"></a>`orderEqual`

```sml
val orderEqual : order * order -> bool
```

`orderEqual (o1, o2)` tests exact equality of two orders in the same number field.

### <a name="val-ordercontains"></a>`orderContains`

```sml
val orderContains : order * Nf.elt -> bool
```

`orderContains (ord, x)` returns `true` iff `x` belongs to `ord`.

### <a name="val-ismaximalorder"></a>`isMaximalOrder`

```sml
val isMaximalOrder : order -> bool
```

`isMaximalOrder ord` returns `true` iff `orderIndex ord = 1`.

### <a name="val-conductor"></a>`conductor`

```sml
val conductor : order -> {ordIdeal : ord_ideal, maxIdeal : Ideal.t}
```

`conductor ord` computes the conductor ideal `f = (O : O_K)` as both an [`ord_ideal`](#type-ord_ideal) and an [`Ideal.t`](../sig/IDEAL.md#type-t) of `O_K`.

**Equivalents** Magma V2.30 H39 `Conductor`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conductor.ordideal"></a>`ordIdeal` | `ord_ideal` |  |
| <a name="fld-conductor.maxideal"></a>`maxIdeal` | `Ideal.t` |  |

## Fractional ideals of non-maximal orders, colon ideals, and Picard groups

### <a name="val-orderasideal"></a>`orderAsIdeal`

```sml
val orderAsIdeal : order -> ord_ideal
```

`orderAsIdeal ord` views `ord` itself as the unit fractional `ord`\-ideal.

### <a name="val-ordidealfromgens"></a>`ordIdealFromGens`

```sml
val ordIdealFromGens : order * Nf.elt list -> ord_ideal
```

`ordIdealFromGens (ord, gens)` constructs the fractional `ord`\-ideal generated by `gens`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `gens` do not span a full-rank `ord`\-ideal.

### <a name="val-ordidealfrommax"></a>`ordIdealFromMax`

```sml
val ordIdealFromMax : order * Ideal.t -> ord_ideal
```

`ordIdealFromMax (ord, idl)` contracts or views an `O_K`\-ideal as an `ord`\-ideal (`idl` itself as a `Z`\-lattice).

### <a name="val-ordidealtomatrix"></a>`ordIdealToMatrix`

```sml
val ordIdealToMatrix : ord_ideal -> IntMat.t * IntInf.int
```

`ordIdealToMatrix idl` returns `(rowHnf, den)` representing `(1/den) * rowHnf` in `O_K`\-basis coordinates.

### <a name="val-ordidealequal"></a>`ordIdealEqual`

```sml
val ordIdealEqual : ord_ideal * ord_ideal -> bool
```

`ordIdealEqual (i1, i2)` tests exact equality of two fractional order ideals.

### <a name="val-ordidealcontains"></a>`ordIdealContains`

```sml
val ordIdealContains : ord_ideal * Nf.elt -> bool
```

`ordIdealContains (idl, x)` tests whether `x in idl`.

### <a name="val-ordidealadd"></a>`ordIdealAdd`

```sml
val ordIdealAdd : order * ord_ideal * ord_ideal -> ord_ideal
```

`ordIdealAdd (ord, i1, i2)` computes `i1 + i2`.

### <a name="val-ordidealmul"></a>`ordIdealMul`

```sml
val ordIdealMul : order * ord_ideal * ord_ideal -> ord_ideal
```

`ordIdealMul (ord, i1, i2)` computes `i1 * i2`.

### <a name="val-ordidealintersect"></a>`ordIdealIntersect`

```sml
val ordIdealIntersect : order * ord_ideal * ord_ideal -> ord_ideal
```

`ordIdealIntersect (ord, i1, i2)` computes `i1 cap i2`.

### <a name="val-ordidealnorm"></a>`ordIdealNorm`

```sml
val ordIdealNorm : order * ord_ideal -> Rational.t
```

`ordIdealNorm (ord, idl)` returns the rational generalized index `[ord : idl]`.

### <a name="val-colonideal"></a>`colonIdeal`

```sml
val colonIdeal : order * ord_ideal * ord_ideal -> ord_ideal
```

`colonIdeal (ord, i1, i2)` computes the exact colon ideal `(i1 : i2) = {x in K : x * i2 <= i1}`.

**Equivalents** Magma V2.30 H39 `ColonIdeal`.

### <a name="val-multiplicatorring"></a>`multiplicatorRing`

```sml
val multiplicatorRing : order * ord_ideal -> order
```

`multiplicatorRing (ord, idl)` computes the multiplicator ring `(idl : idl) = {x in K : x * idl <= idl}` as an overorder of `ord`.

**Equivalents** Magma V2.30 H39 `MultiplicatorRing`.

### <a name="val-isinvertibleideal"></a>`isInvertibleIdeal`

```sml
val isInvertibleIdeal : order * ord_ideal -> bool
```

`isInvertibleIdeal (ord, idl)` returns `true` iff `idl * (ord : idl) = ord`.

**Equivalents** Magma V2.30 H39 `IsInvertible`.

### <a name="val-picardgroup"></a>`picardGroup`

```sml
val picardGroup : Bnf.t * order -> picard_data
```

`picardGroup (bnf, ord)` computes the Picard group `Pic(ord)` via the conductor exact sequence using `bnf`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if `ord` does not belong to `Bnf.nf bnf`.

**Equivalents** Magma V2.30 H39 `PicardGroup`, `RingClassGroup`.

---

<sub>Generated by runedoc from lib/math/nf/montes\_sig.sml; do not edit.</sub>

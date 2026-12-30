# signature ETALE_ALG

[Number Fields](../README.md) &rsaquo; Mathematics &rsaquo; **ETALE_ALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 79 of 79 entries documented |
| Tests | not listed |
| Source | [lib/math/nf/etale\_alg\_sig.sml](../../../../../lib/math/nf/etale_alg_sig.sml) |

## Synopsis

```sml
signature ETALE_ALG
structure EtaleAlg :> ETALE_ALG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`EtaleAlg`](../str/EtaleAlg.md) |  | [lib/math/nf/etale\_alg.sml](../../../../../lib/math/nf/etale_alg.sml) |

Finite etale Q-algebras `A = prod_{i=1}^r K_i`, orders, fractional ideals,
colon ideals, multiplicator rings, overorders, weak equivalence classes,
Picard groups, ideal class monoids `ICM(O)`, and exact ideal isomorphism
testing (Magma V2.29 Chapter H42, Stefano Marseglia's algorithms).

Follows Rune's global row-vector convention: orders `O <= O_A = prod O_{K_i}`
are stored as canonical `n`\-by-`n` row-HNF integer lattices in the product
integral basis, and fractional ideals as scaled row-HNF lattices in `Q^n`.

**Equivalents** Magma V2.30 H42 `EtaleAlgebra`, `Components`,
`OrthogonalIdempotents`, `MaximalOrder`, `EquationOrder`, `Order`,
`Conductor`, [`Ideal`](../str/Ideal.md), `ColonIdeal`, `MultiplicatorRing`, `IsInvertible`,
`IsGorenstein`, `IsBass`, `OverOrders`, `IsWeakEquivalent`,
`WKICM`, `PicardGroup`, `ICM`, `IsIsomorphic`.

## Contents

[Types](#types) &middot;
[Algebra construction and inspection](#algebra-construction-and-inspection) &middot;
[Element construction, conversions, and arithmetic](#element-construction-conversions-and-arithmetic) &middot;
[Orders in \`A\`](#orders-in-a) &middot;
[Fractional ideals, weak equivalence, Picard group, ICM, and isomorphism](#fractional-ideals-weak-equivalence-picard-group-icm-and-isomorphism)

## Interface

<pre>
signature ETALE_ALG =
sig
  type <a href="#type-t">t</a>
  eqtype <a href="#type-elt">elt</a>
  type <a href="#type-order">order</a>
  eqtype <a href="#type-ideal">ideal</a>
  type <a href="#type-picard_data">picard_data</a> = {
    <a href="#fld-picard_data.order">order</a> : order,
    <a href="#fld-picard_data.group">group</a> : AbelianGroup.t,
    <a href="#fld-picard_data.gens">gens</a> : ideal list,
    <a href="#fld-picard_data.elements">elements</a> : ideal list,
    <a href="#fld-picard_data.isprincipal">isPrincipal</a> : ideal -&gt; elt option
  }
  type <a href="#type-icm_entry">icm_entry</a> = {
    <a href="#fld-icm_entry.ideal">ideal</a> : ideal,
    <a href="#fld-icm_entry.multiplicatorring">multiplicatorRing</a> : order,
    <a href="#fld-icm_entry.isinvertibleinorder">isInvertibleInOrder</a> : bool
  }
  type <a href="#type-icm_data">icm_data</a> = {
    <a href="#fld-icm_data.order">order</a> : order,
    <a href="#fld-icm_data.overorders">overorders</a> : order list,
    <a href="#fld-icm_data.weakclasses">weakClasses</a> : ideal list,
    <a href="#fld-icm_data.classes">classes</a> : icm_entry list,
    <a href="#fld-icm_data.size">size</a> : int
  }
  val <a href="#val-frompoly">fromPoly</a> : IntPoly.t * int -&gt; t
  val <a href="#val-fromratpoly">fromRatPoly</a> : RatPoly.t * int -&gt; t
  val <a href="#val-fromfields">fromFields</a> : Nf.t list -&gt; t
  val <a href="#val-dimension">dimension</a> : t -&gt; int
  val <a href="#val-numcomponents">numComponents</a> : t -&gt; int
  val <a href="#val-components">components</a> : t -&gt; Nf.t list
  val <a href="#val-definingpolyopt">definingPolyOpt</a> : t -&gt; IntPoly.t option
  val <a href="#val-idempotents">idempotents</a> : t -&gt; elt list
  val <a href="#val-discriminant">discriminant</a> : t -&gt; IntInf.int
  val <a href="#val-zero">zero</a> : t -&gt; elt
  val <a href="#val-one">one</a> : t -&gt; elt
  val <a href="#val-fromint">fromInt</a> : t * IntInf.int -&gt; elt
  val <a href="#val-fromrat">fromRat</a> : t * Rational.t -&gt; elt
  val <a href="#val-fromcomponents">fromComponents</a> : t * Nf.elt list -&gt; elt
  val <a href="#val-tocomponents">toComponents</a> : elt -&gt; Nf.elt list
  val <a href="#val-fromcoords">fromCoords</a> : t * Rational.t vector -&gt; elt
  val <a href="#val-tocoords">toCoords</a> : elt -&gt; Rational.t vector
  val <a href="#val-primitiveeltopt">primitiveEltOpt</a> : t -&gt; elt option
  val <a href="#val-iszero">isZero</a> : elt -&gt; bool
  val <a href="#val-equal">equal</a> : elt * elt -&gt; bool
  val <a href="#val-add">add</a> : t * elt * elt -&gt; elt
  val <a href="#val-sub">sub</a> : t * elt * elt -&gt; elt
  val <a href="#val-neg">neg</a> : t * elt -&gt; elt
  val <a href="#val-scale">scale</a> : t * Rational.t * elt -&gt; elt
  val <a href="#val-mul">mul</a> : t * elt * elt -&gt; elt
  val <a href="#val-isunit">isUnit</a> : elt -&gt; bool
  val <a href="#val-invopt">invOpt</a> : t * elt -&gt; elt option
  val <a href="#val-inv">inv</a> : t * elt -&gt; elt
  val <a href="#val-pow">pow</a> : t * elt * IntInf.int -&gt; elt
  val <a href="#val-trace">trace</a> : t * elt -&gt; Rational.t
  val <a href="#val-norm">norm</a> : t * elt -&gt; Rational.t
  val <a href="#val-charpoly">charPoly</a> : t * elt -&gt; RatPoly.t
  val <a href="#val-minpoly">minPoly</a> : t * elt -&gt; RatPoly.t
  val <a href="#val-ringctx">ringCtx</a> : t -&gt; elt RingCtx.ring_ctx
  val <a href="#val-maximalorder">maximalOrder</a> : t -&gt; order
  val <a href="#val-equationorder">equationOrder</a> : t -&gt; order
  val <a href="#val-orderfromgens">orderFromGens</a> : t * elt list -&gt; order
  val <a href="#val-orderfrombasis">orderFromBasis</a> : t * RatMat.t -&gt; order
  val <a href="#val-isorder">isOrder</a> : t * RatMat.t -&gt; bool
  val <a href="#val-orderalg">orderAlg</a> : order -&gt; t
  val <a href="#val-orderbasismat">orderBasisMat</a> : order -&gt; IntMat.t
  val <a href="#val-orderbasis">orderBasis</a> : order -&gt; elt vector
  val <a href="#val-orderindex">orderIndex</a> : order -&gt; IntInf.int
  val <a href="#val-orderdisc">orderDisc</a> : order -&gt; IntInf.int
  val <a href="#val-orderequal">orderEqual</a> : order * order -&gt; bool
  val <a href="#val-ordersubset">orderSubset</a> : order * order -&gt; bool
  val <a href="#val-ordercontains">orderContains</a> : order * elt -&gt; bool
  val <a href="#val-conductor">conductor</a> : order -&gt; ideal
  val <a href="#val-tracedual">traceDual</a> : order -&gt; ideal
  val <a href="#val-isgorenstein">isGorenstein</a> : order -&gt; bool
  val <a href="#val-isbass">isBass</a> : order -&gt; bool
  val <a href="#val-overorders">overorders</a> : order -&gt; order list
  val <a href="#val-orderasideal">orderAsIdeal</a> : order -&gt; ideal
  val <a href="#val-idealfromgens">idealFromGens</a> : order * elt list -&gt; ideal
  val <a href="#val-idealfrombasis">idealFromBasis</a> : order * RatMat.t -&gt; ideal
  val <a href="#val-idealtomatrix">idealToMatrix</a> : ideal -&gt; IntMat.t * IntInf.int
  val <a href="#val-idealequal">idealEqual</a> : ideal * ideal -&gt; bool
  val <a href="#val-idealsubset">idealSubset</a> : ideal * ideal -&gt; bool
  val <a href="#val-idealcontains">idealContains</a> : ideal * elt -&gt; bool
  val <a href="#val-idealadd">idealAdd</a> : t * ideal * ideal -&gt; ideal
  val <a href="#val-idealmul">idealMul</a> : t * ideal * ideal -&gt; ideal
  val <a href="#val-idealintersect">idealIntersect</a> : t * ideal * ideal -&gt; ideal
  val <a href="#val-idealscale">idealScale</a> : t * elt * ideal -&gt; ideal
  val <a href="#val-idealindex">idealIndex</a> : ideal * ideal -&gt; Rational.t
  val <a href="#val-colonideal">colonIdeal</a> : t * ideal * ideal -&gt; ideal
  val <a href="#val-multiplicatorring">multiplicatorRing</a> : t * ideal -&gt; order
  val <a href="#val-isinvertible">isInvertible</a> : order * ideal -&gt; bool
  val <a href="#val-isweaklyequivalent">isWeaklyEquivalent</a> : t * ideal * ideal -&gt; bool
  val <a href="#val-weakequivalenceclasses">weakEquivalenceClasses</a> : order -&gt; ideal list
  val <a href="#val-picardgroup">picardGroup</a> : order -&gt; picard_data
  val <a href="#val-idealclassmonoid">idealClassMonoid</a> : order -&gt; icm_data
  val <a href="#val-isisomorphicideal">isIsomorphicIdeal</a> : order * ideal * ideal -&gt; elt option
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Finite etale Q-algebra `A = prod_{i=1}^r K_i` of total dimension `n = sum [K_i : Q]`.

### <a name="type-elt"></a>`elt`

```sml
eqtype elt
```

Element of `A = prod_{i=1}^r K_i`.

### <a name="type-order"></a>`order`

```sml
type order
```

Full-rank Z-order `O <= O_A = prod O_{K_i}` in canonical row-HNF basis.

### <a name="type-ideal"></a>`ideal`

```sml
eqtype ideal
```

Full-rank fractional `O`\-ideal `(1/den) * rowHnf` in `O_A`\-basis coordinates.

### <a name="type-picard_data"></a>`picard_data`

```sml
type picard_data = {
  order : order,
  group : AbelianGroup.t,
  gens : ideal list,
  elements : ideal list,
  isPrincipal : ideal -> elt option
}
```

Picard group `Pic(O)` of an order `O <= O_A` with invertible ideal representatives.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-picard_data.order"></a>`order` | `order` | Target order `O`. |
| <a name="fld-picard_data.group"></a>`group` | `AbelianGroup.t` | Finite abelian group `Pic(O)` in ascending invariants. |
| <a name="fld-picard_data.gens"></a>`gens` | `ideal list` | Invertible ideal generators aligned with `group`. |
| <a name="fld-picard_data.elements"></a>`elements` | `ideal list` | Complete list of pairwise non-isomorphic invertible `O`\-ideal representatives. |
| <a name="fld-picard_data.isprincipal"></a>`isPrincipal` | `ideal -> elt option` | Returns `SOME u` with `u in A^*` and `u * O = I` if principal, else `NONE`. |

### <a name="type-icm_entry"></a>`icm_entry`

```sml
type icm_entry = {
  ideal : ideal,
  multiplicatorRing : order,
  isInvertibleInOrder : bool
}
```

Entry of the ideal class monoid `ICM(O)` paired with its multiplicator ring.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-icm_entry.ideal"></a>`ideal` | `ideal` | Representative fractional `O`\-ideal `I`. |
| <a name="fld-icm_entry.multiplicatorring"></a>`multiplicatorRing` | `order` | Multiplicator ring `S = (I : I)`. |
| <a name="fld-icm_entry.isinvertibleinorder"></a>`isInvertibleInOrder` | `bool` | `true` iff `I` is invertible over `O`. |

### <a name="type-icm_data"></a>`icm_data`

```sml
type icm_data = {
  order : order,
  overorders : order list,
  weakClasses : ideal list,
  classes : icm_entry list,
  size : int
}
```

Complete ideal class monoid `ICM(O)` decomposition.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-icm_data.order"></a>`order` | `order` | Base order `O`. |
| <a name="fld-icm_data.overorders"></a>`overorders` | `order list` | All overorders `O <= S <= O_A`. |
| <a name="fld-icm_data.weakclasses"></a>`weakClasses` | `ideal list` | All pairwise non-weakly-equivalent ideal representatives `WKICM(O)`. |
| <a name="fld-icm_data.classes"></a>`classes` | `icm_entry list` | All pairwise non-isomorphic fractional `O`\-ideal classes `ICM(O)`. |
| <a name="fld-icm_data.size"></a>`size` | `int` | Exact cardinality `\|ICM(O)\|`. |

## Algebra construction and inspection

### <a name="val-frompoly"></a>`fromPoly`

```sml
val fromPoly : IntPoly.t * int -> t
```

`fromPoly (poly, prec)` constructs `A = Q[x]/(poly) = prod K_i` for squarefree `poly in Z[x]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `deg poly < 1` or `poly` is not squarefree.

**Equivalents** Magma V2.30 H42 `EtaleAlgebra`.

### <a name="val-fromratpoly"></a>`fromRatPoly`

```sml
val fromRatPoly : RatPoly.t * int -> t
```

`fromRatPoly (poly, prec)` constructs `A = Q[x]/(poly)` for squarefree `poly in Q[x]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `deg poly < 1` or `poly` is not squarefree.

**Equivalents** Magma V2.30 H42 `EtaleAlgebra`.

### <a name="val-fromfields"></a>`fromFields`

```sml
val fromFields : Nf.t list -> t
```

`fromFields fields` constructs `A = prod_{i=1}^r K_i` from a non-empty list of number fields.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `fields` is empty.

**Equivalents** Magma V2.30 H42 `EtaleAlgebra`.

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : t -> int
```

`dimension a` returns `dim_Q(A) = sum [K_i : Q]`.

### <a name="val-numcomponents"></a>`numComponents`

```sml
val numComponents : t -> int
```

`numComponents a` returns the number of component number fields `r`.

### <a name="val-components"></a>`components`

```sml
val components : t -> Nf.t list
```

`components a` returns the component number fields `[K_1, ..., K_r]`.

**Equivalents** Magma V2.30 H42 `Components`.

### <a name="val-definingpolyopt"></a>`definingPolyOpt`

```sml
val definingPolyOpt : t -> IntPoly.t option
```

`definingPolyOpt a` returns `SOME poly` when `a` was constructed from a defining polynomial, else `NONE`.

### <a name="val-idempotents"></a>`idempotents`

```sml
val idempotents : t -> elt list
```

`idempotents a` returns the primitive orthogonal idempotents `[e_1, ..., e_r]` summing to `1_A`.

**Equivalents** Magma V2.30 H42 `OrthogonalIdempotents`.

### <a name="val-discriminant"></a>`discriminant`

```sml
val discriminant : t -> IntInf.int
```

`discriminant a` returns the discriminant `prod disc(O_{K_i})` of the maximal order `O_A`.

## Element construction, conversions, and arithmetic

### <a name="val-zero"></a>`zero`

```sml
val zero : t -> elt
```

`zero a` returns `0_A`.

### <a name="val-one"></a>`one`

```sml
val one : t -> elt
```

`one a` returns `1_A`.

### <a name="val-fromint"></a>`fromInt`

```sml
val fromInt : t * IntInf.int -> elt
```

`fromInt (a, n)` embeds integer `n` diagonally into `A`.

### <a name="val-fromrat"></a>`fromRat`

```sml
val fromRat : t * Rational.t -> elt
```

`fromRat (a, q)` embeds rational `q` diagonally into `A`.

### <a name="val-fromcomponents"></a>`fromComponents`

```sml
val fromComponents : t * Nf.elt list -> elt
```

`fromComponents (a, cs)` constructs an element from component [`Nf.elt`](../sig/NF.md#type-elt) values.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if component count or degrees do not match `a`.

### <a name="val-tocomponents"></a>`toComponents`

```sml
val toComponents : elt -> Nf.elt list
```

`toComponents x` extracts the component [`Nf.elt`](../sig/NF.md#type-elt) values of `x`.

### <a name="val-fromcoords"></a>`fromCoords`

```sml
val fromCoords : t * Rational.t vector -> elt
```

`fromCoords (a, coords)` constructs an element from flattened `O_A`\-basis rational coordinates of length `dimension a`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if coordinate length differs from `dimension a`.

### <a name="val-tocoords"></a>`toCoords`

```sml
val toCoords : elt -> Rational.t vector
```

`toCoords x` returns the flattened `O_A`\-basis rational coordinates of `x`.

### <a name="val-primitiveeltopt"></a>`primitiveEltOpt`

```sml
val primitiveEltOpt : t -> elt option
```

`primitiveEltOpt a` returns `SOME alpha` when `a` was built from a defining polynomial `f` (`alpha = x mod f`), else `NONE`.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : elt -> bool
```

`isZero x` returns `true` iff every component of `x` is zero.

### <a name="val-equal"></a>`equal`

```sml
val equal : elt * elt -> bool
```

`equal (x, y)` tests exact equality of two elements of `A`.

### <a name="val-add"></a>`add`

```sml
val add : t * elt * elt -> elt
```

`add (a, x, y)` computes `x + y` componentwise in `A`.

### <a name="val-sub"></a>`sub`

```sml
val sub : t * elt * elt -> elt
```

`sub (a, x, y)` computes `x - y` componentwise in `A`.

### <a name="val-neg"></a>`neg`

```sml
val neg : t * elt -> elt
```

`neg (a, x)` computes `-x` componentwise in `A`.

### <a name="val-scale"></a>`scale`

```sml
val scale : t * Rational.t * elt -> elt
```

`scale (a, q, x)` computes `q * x` for rational scalar `q`.

### <a name="val-mul"></a>`mul`

```sml
val mul : t * elt * elt -> elt
```

`mul (a, x, y)` computes `x * y` componentwise in `A`.

### <a name="val-isunit"></a>`isUnit`

```sml
val isUnit : elt -> bool
```

`isUnit x` returns `true` iff `x in A^*` (every component is nonzero).

### <a name="val-invopt"></a>`invOpt`

```sml
val invOpt : t * elt -> elt option
```

`invOpt (a, x)` returns `SOME (x^-1)` if `isUnit x`, else `NONE`.

### <a name="val-inv"></a>`inv`

```sml
val inv : t * elt -> elt
```

`inv (a, x)` computes `x^-1` in `A^*`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `x` is a zero-divisor.

### <a name="val-pow"></a>`pow`

```sml
val pow : t * elt * IntInf.int -> elt
```

`pow (a, x, e)` computes `x^e` for signed integer `e`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `e < 0` and `x` is not a unit.

### <a name="val-trace"></a>`trace`

```sml
val trace : t * elt -> Rational.t
```

`trace (a, x)` returns `Tr_{A/Q}(x) = sum_i Tr_{K_i/Q}(x_i)`.

### <a name="val-norm"></a>`norm`

```sml
val norm : t * elt -> Rational.t
```

`norm (a, x)` returns `N_{A/Q}(x) = prod_i N_{K_i/Q}(x_i)`.

### <a name="val-charpoly"></a>`charPoly`

```sml
val charPoly : t * elt -> RatPoly.t
```

`charPoly (a, x)` computes the characteristic polynomial of multiplication by `x` over `Q`.

### <a name="val-minpoly"></a>`minPoly`

```sml
val minPoly : t * elt -> RatPoly.t
```

`minPoly (a, x)` computes the monic minimal polynomial of `x` over `Q`.

### <a name="val-ringctx"></a>`ringCtx`

```sml
val ringCtx : t -> elt RingCtx.ring_ctx
```

`ringCtx a` exposes `A` as a first-class [`RingCtx.ring_ctx`](../../algebra/sig/RING_CTX.md#type-ring_ctx).

## Orders in \`A\`

### <a name="val-maximalorder"></a>`maximalOrder`

```sml
val maximalOrder : t -> order
```

`maximalOrder a` returns the unique maximal order `O_A = prod O_{K_i}` of `A`.

**Equivalents** Magma V2.30 H42 `MaximalOrder`.

### <a name="val-equationorder"></a>`equationOrder`

```sml
val equationOrder : t -> order
```

`equationOrder a` returns the equation order `Z[x]/(f) <= O_A` for polynomial-constructed `a`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `a` has no monic integral defining polynomial.

**Equivalents** Magma V2.30 H42 `EquationOrder`.

### <a name="val-orderfromgens"></a>`orderFromGens`

```sml
val orderFromGens : t * elt list -> order
```

`orderFromGens (a, gens)` builds the smallest Z-order in `A` containing `1_A` and integral `gens`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any element is non-integral or generated subring has rank `< dimension a`.

**Equivalents** Magma V2.30 H42 `Order`.

### <a name="val-orderfrombasis"></a>`orderFromBasis`

```sml
val orderFromBasis : t * RatMat.t -> order
```

`orderFromBasis (a, mat)` builds an order from an `n`\-by-`n` rational row basis in `O_A`\-coordinates.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `mat` is not a valid order basis.

### <a name="val-isorder"></a>`isOrder`

```sml
val isOrder : t * RatMat.t -> bool
```

`isOrder (a, mat)` returns `true` iff the Z-row span of `mat` is a full-rank unital subring of `A`.

### <a name="val-orderalg"></a>`orderAlg`

```sml
val orderAlg : order -> t
```

`orderAlg ord` returns the ambient etale algebra `A`.

### <a name="val-orderbasismat"></a>`orderBasisMat`

```sml
val orderBasisMat : order -> IntMat.t
```

`orderBasisMat ord` returns the canonical `n`\-by-`n` row-HNF matrix of `ord` inside `O_A = Z^n`.

### <a name="val-orderbasis"></a>`orderBasis`

```sml
val orderBasis : order -> elt vector
```

`orderBasis ord` returns the `Z`\-basis elements of `ord` in `A`.

### <a name="val-orderindex"></a>`orderIndex`

```sml
val orderIndex : order -> IntInf.int
```

`orderIndex ord` returns the finite index `[O_A : ord]`.

### <a name="val-orderdisc"></a>`orderDisc`

```sml
val orderDisc : order -> IntInf.int
```

`orderDisc ord` returns `disc(ord) = [O_A : ord]^2 * disc(O_A)`.

### <a name="val-orderequal"></a>`orderEqual`

```sml
val orderEqual : order * order -> bool
```

`orderEqual (o1, o2)` tests exact equality of two orders in `A`.

### <a name="val-ordersubset"></a>`orderSubset`

```sml
val orderSubset : order * order -> bool
```

`orderSubset (o1, o2)` tests whether `o1 <= o2`.

### <a name="val-ordercontains"></a>`orderContains`

```sml
val orderContains : order * elt -> bool
```

`orderContains (ord, x)` tests whether `x in ord`.

### <a name="val-conductor"></a>`conductor`

```sml
val conductor : order -> ideal
```

`conductor ord` computes the conductor ideal `(ord : O_A)` as an [`ideal`](#type-ideal).

**Equivalents** Magma V2.30 H42 `Conductor`.

### <a name="val-tracedual"></a>`traceDual`

```sml
val traceDual : order -> ideal
```

`traceDual ord` computes the trace-dual fractional ideal `ord^vee = {x in A : Tr(x * ord) <= Z}`.

**Equivalents** Magma V2.30 H42 `TraceDualIdeal`.

### <a name="val-isgorenstein"></a>`isGorenstein`

```sml
val isGorenstein : order -> bool
```

`isGorenstein ord` returns `true` iff `ord` is a Gorenstein order (`traceDual ord` is invertible over `ord`).

**Equivalents** Magma V2.30 H42 `IsGorenstein`.

### <a name="val-isbass"></a>`isBass`

```sml
val isBass : order -> bool
```

`isBass ord` returns `true` iff every overorder of `ord` is Gorenstein.

**Equivalents** Magma V2.30 H42 `IsBass`.

### <a name="val-overorders"></a>`overorders`

```sml
val overorders : order -> order list
```

`overorders ord` computes all overorders `S` satisfying `ord <= S <= O_A` via Hofmann-Sircana minimal overorders.

**Equivalents** Magma V2.30 H42 `OverOrders`.

## Fractional ideals, weak equivalence, Picard group, ICM, and isomorphism

### <a name="val-orderasideal"></a>`orderAsIdeal`

```sml
val orderAsIdeal : order -> ideal
```

`orderAsIdeal ord` views `ord` as the unit fractional `ord`\-ideal.

### <a name="val-idealfromgens"></a>`idealFromGens`

```sml
val idealFromGens : order * elt list -> ideal
```

`idealFromGens (ord, gens)` builds the fractional `ord`\-ideal `sum_i gens_i * ord`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if the span has rank `< dimension a`.

**Equivalents** Magma V2.30 H42 [`Ideal`](../str/Ideal.md).

### <a name="val-idealfrombasis"></a>`idealFromBasis`

```sml
val idealFromBasis : order * RatMat.t -> ideal
```

`idealFromBasis (ord, mat)` builds a fractional `ord`\-ideal from a full-rank rational row basis closed under `ord`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if invalid.

### <a name="val-idealtomatrix"></a>`idealToMatrix`

```sml
val idealToMatrix : ideal -> IntMat.t * IntInf.int
```

`idealToMatrix idl` returns `(rowHnf, den)` representing `(1/den) * rowHnf` in `O_A`\-basis coordinates.

### <a name="val-idealequal"></a>`idealEqual`

```sml
val idealEqual : ideal * ideal -> bool
```

`idealEqual (i1, i2)` tests exact lattice equality of two fractional ideals.

### <a name="val-idealsubset"></a>`idealSubset`

```sml
val idealSubset : ideal * ideal -> bool
```

`idealSubset (i1, i2)` tests whether `i1 <= i2`.

### <a name="val-idealcontains"></a>`idealContains`

```sml
val idealContains : ideal * elt -> bool
```

`idealContains (idl, x)` tests whether `x in idl`.

### <a name="val-idealadd"></a>`idealAdd`

```sml
val idealAdd : t * ideal * ideal -> ideal
```

`idealAdd (a, i1, i2)` computes `i1 + i2`.

### <a name="val-idealmul"></a>`idealMul`

```sml
val idealMul : t * ideal * ideal -> ideal
```

`idealMul (a, i1, i2)` computes `i1 * i2`.

### <a name="val-idealintersect"></a>`idealIntersect`

```sml
val idealIntersect : t * ideal * ideal -> ideal
```

`idealIntersect (a, i1, i2)` computes `i1 cap i2`.

### <a name="val-idealscale"></a>`idealScale`

```sml
val idealScale : t * elt * ideal -> ideal
```

`idealScale (a, x, idl)` computes `x * idl` for unit `x in A^*`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `x` is not a unit in `A`.

### <a name="val-idealindex"></a>`idealIndex`

```sml
val idealIndex : ideal * ideal -> Rational.t
```

`idealIndex (i1, i2)` returns the generalized rational index `[i1 : i2]`.

### <a name="val-colonideal"></a>`colonIdeal`

```sml
val colonIdeal : t * ideal * ideal -> ideal
```

`colonIdeal (a, i1, i2)` computes `(i1 : i2) = {x in A : x * i2 <= i1}`.

**Equivalents** Magma V2.30 H42 `ColonIdeal`.

### <a name="val-multiplicatorring"></a>`multiplicatorRing`

```sml
val multiplicatorRing : t * ideal -> order
```

`multiplicatorRing (a, idl)` computes the multiplicator ring `(idl : idl)` as an [`order`](#type-order).

**Equivalents** Magma V2.30 H42 `MultiplicatorRing`.

### <a name="val-isinvertible"></a>`isInvertible`

```sml
val isInvertible : order * ideal -> bool
```

`isInvertible (ord, idl)` returns `true` iff `idl` is an invertible fractional `ord`\-ideal (`idl * (ord : idl) = ord`).

**Equivalents** Magma V2.30 H42 `IsInvertible`.

### <a name="val-isweaklyequivalent"></a>`isWeaklyEquivalent`

```sml
val isWeaklyEquivalent : t * ideal * ideal -> bool
```

`isWeaklyEquivalent (a, i1, i2)` returns `true` iff `1_A in (i1 : i2) * (i2 : i1)`.

**Equivalents** Magma V2.30 H42 `IsWeakEquivalent`.

### <a name="val-weakequivalenceclasses"></a>`weakEquivalenceClasses`

```sml
val weakEquivalenceClasses : order -> ideal list
```

`weakEquivalenceClasses ord` computes all pairwise non-weakly-equivalent fractional `ord`\-ideal classes `WKICM(ord)`.

**Equivalents** Magma V2.30 H42 `WKICM`.

### <a name="val-picardgroup"></a>`picardGroup`

```sml
val picardGroup : order -> picard_data
```

`picardGroup ord` computes the Picard group `Pic(ord)` with exact invertible ideal representatives and principality test.

**Equivalents** Magma V2.30 H42 `PicardGroup`.

### <a name="val-idealclassmonoid"></a>`idealClassMonoid`

```sml
val idealClassMonoid : order -> icm_data
```

`idealClassMonoid ord` computes the full ideal class monoid `ICM(ord)` via Marseglia's overorder and Picard decomposition.

**Equivalents** Magma V2.30 H42 `ICM`.

### <a name="val-isisomorphicideal"></a>`isIsomorphicIdeal`

```sml
val isIsomorphicIdeal : order * ideal * ideal -> elt option
```

`isIsomorphicIdeal (ord, i1, i2)` returns `SOME alpha` with `alpha in A^*` and `alpha * i1 = i2`, or `NONE` if not isomorphic.

**Equivalents** Magma V2.30 H42 `IsIsomorphic`.

---

<sub>Generated by runedoc from lib/math/nf/etale\_alg\_sig.sml; do not edit.</sub>

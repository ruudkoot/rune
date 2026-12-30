# signature ASSOC_ALG_EXT

[Non-Commutative &amp; Finite-Dimensional Algebras](../README.md) &rsaquo; Mathematics &rsaquo; **ASSOC_ALG_EXT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 70 of 70 entries documented |
| Tests | not listed |
| Source | [lib/math/ncalg/assoc\_alg\_ext\_sig.sml](../../../../../lib/math/ncalg/assoc_alg_ext_sig.sml) |

## Synopsis

```sml
signature ASSOC_ALG_EXT
structure AssocAlgExt :> ASSOC_ALG_EXT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AssocAlgExt`](../str/AssocAlgExt.md) |  | [lib/math/ncalg/assoc\_alg\_ext.sml](../../../../../lib/math/ncalg/assoc_alg_ext.sml) |

Associative algebra extensions (`H90`) over arbitrary runtime fields
`'k RingCtx.field_ctx` and maximal orders over `Z`.

Extends Pillar 0's [`AssocAlg`](../str/AssocAlg.md) with arbitrary-field Jacobson radical (trace
radical in char 0 and Frobenius powers in char `p`), central and primitive
idempotents, Wedderburn-Malcev splitting, and Ivanyos-Ronyai / Friedrichs
Round-2 maximal `Z`\-orders and fractional/integral ideals.

**Equivalents** Magma V2.30 `H90` (`Associative Algebras`),
`AssociativeAlgebra`, `JacobsonRadical`, `Centre`,
`CentralIdempotents`, `WedderburnDecomposition`, `Order`, `MaximalOrder`,
[`pMaximalOrder`](#val-pmaximalorder), `Discriminant`, [`LeftIdeal`](#con-leftideal), [`RightIdeal`](#con-rightideal), [`TwoSidedIdeal`](#con-twosidedideal).

## Contents

[Types](#types) &middot;
[Construction and adapters](#construction-and-adapters) &middot;
[Element arithmetic and polynomials](#element-arithmetic-and-polynomials) &middot;
[Radical, center, idempotents, and Wedderburn-Malcev over arbitrary fields](#radical-center-idempotents-and-wedderburn-malcev-over-arbitrary-fields) &middot;
[Orders over Z (Ivanyos-Ronyai / Friedrichs Round-2)](#orders-over-z-ivanyos-ronyai--friedrichs-round-2)

## Interface

<pre>
signature ASSOC_ALG_EXT =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxalgdim">maxAlgDim</a> : int,
    <a href="#fld-budget.maxgbdegree">maxGbDegree</a> : int,
    <a href="#fld-budget.maxgbpolys">maxGbPolys</a> : int,
    <a href="#fld-budget.maxgboverlaps">maxGbOverlaps</a> : int,
    <a href="#fld-budget.maxresolutiondeg">maxResolutionDeg</a> : int,
    <a href="#fld-budget.maxclifforddim">maxCliffordDim</a> : int,
    <a href="#fld-budget.maxgrouporder">maxGroupOrder</a> : int
  }
  type 'k <a href="#type-t">t</a>
  type 'k <a href="#type-elt">elt</a> = 'k vector
  datatype <a href="#type-ideal_side">ideal_side</a> =
      <a href="#con-leftideal">LeftIdeal</a>
    | <a href="#con-rightideal">RightIdeal</a>
    | <a href="#con-twosidedideal">TwoSidedIdeal</a>
  type 'k <a href="#type-wedderburn_factor">wedderburn_factor</a> = {
    <a href="#fld-wedderburn_factor.algebra">algebra</a> : 'k t,
    <a href="#fld-wedderburn_factor.projection">projection</a> : ('k elt, 'k elt) MathMap.hom,
    <a href="#fld-wedderburn_factor.idempotent">idempotent</a> : 'k elt,
    <a href="#fld-wedderburn_factor.centerdim">centerDim</a> : int,
    <a href="#fld-wedderburn_factor.degree">degree</a> : int,
    <a href="#fld-wedderburn_factor.issplitmatrix">isSplitMatrix</a> : bool
  }
  type 'k <a href="#type-wedderburn_malcev">wedderburn_malcev</a> = {
    <a href="#fld-wedderburn_malcev.radical">radical</a> : 'k VecSpace.t,
    <a href="#fld-wedderburn_malcev.semisimplequotient">semisimpleQuotient</a> : 'k t,
    <a href="#fld-wedderburn_malcev.splittingbasisopt">splittingBasisOpt</a> : 'k MatCtx.mat option,
    <a href="#fld-wedderburn_malcev.factors">factors</a> : 'k wedderburn_factor list,
    <a href="#fld-wedderburn_malcev.isseparable">isSeparable</a> : bool
  }
  type <a href="#type-z_order">z_order</a>
  type <a href="#type-z_ideal">z_ideal</a>
  val <a href="#val-frombasisproducts">fromBasisProducts</a> : budget -&gt; 'k RingCtx.field_ctx * 'k vector vector vector -&gt; 'k t
  val <a href="#val-fromassocgen">fromAssocGen</a> : 'k AssocAlg.gen_alg -&gt; 'k t
  val <a href="#val-toassocgen">toAssocGen</a> : 'k t -&gt; 'k AssocAlg.gen_alg
  val <a href="#val-fromlegacyassoc">fromLegacyAssoc</a> : AssocAlg.t -&gt; Rational.t t
  val <a href="#val-tolegacyassocopt">toLegacyAssocOpt</a> : Rational.t t -&gt; AssocAlg.t option
  val <a href="#val-field">field</a> : 'k t -&gt; 'k RingCtx.field_ctx
  val <a href="#val-dim">dim</a> : 'k t -&gt; int
  val <a href="#val-zero">zero</a> : 'k t -&gt; 'k elt
  val <a href="#val-oneopt">oneOpt</a> : 'k t -&gt; 'k elt option
  val <a href="#val-hasunit">hasUnit</a> : 'k t -&gt; bool
  val <a href="#val-basiselt">basisElt</a> : 'k t * int -&gt; 'k elt
  val <a href="#val-add">add</a> : 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-sub">sub</a> : 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-neg">neg</a> : 'k t * 'k elt -&gt; 'k elt
  val <a href="#val-scale">scale</a> : 'k t * 'k * 'k elt -&gt; 'k elt
  val <a href="#val-mul">mul</a> : 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-pow">pow</a> : 'k t * 'k elt * IntInf.int -&gt; 'k elt
  val <a href="#val-invopt">invOpt</a> : 'k t * 'k elt -&gt; 'k elt option
  val <a href="#val-leftdivopt">leftDivOpt</a> : 'k t * 'k elt * 'k elt -&gt; 'k elt option
  val <a href="#val-rightdivopt">rightDivOpt</a> : 'k t * 'k elt * 'k elt -&gt; 'k elt option
  val <a href="#val-evalpoly">evalPoly</a> : 'k t * 'k PolyCtx.poly * 'k elt -&gt; 'k elt
  val <a href="#val-leftmulmatrix">leftMulMatrix</a> : 'k t * 'k elt -&gt; 'k MatCtx.mat
  val <a href="#val-rightmulmatrix">rightMulMatrix</a> : 'k t * 'k elt -&gt; 'k MatCtx.mat
  val <a href="#val-charpoly">charPoly</a> : 'k t * 'k elt -&gt; 'k PolyCtx.poly
  val <a href="#val-minpoly">minPoly</a> : 'k t * 'k elt -&gt; 'k PolyCtx.poly
  val <a href="#val-trace">trace</a> : 'k t * 'k elt -&gt; 'k
  val <a href="#val-norm">norm</a> : 'k t * 'k elt -&gt; 'k
  val <a href="#val-iscommutative">isCommutative</a> : 'k t -&gt; bool
  val <a href="#val-jacobsonradical">jacobsonRadical</a> : budget -&gt; 'k t -&gt; 'k VecSpace.t
  val <a href="#val-radicalseries">radicalSeries</a> : budget -&gt; 'k t -&gt; 'k VecSpace.t list
  val <a href="#val-issemisimple">isSemisimple</a> : budget -&gt; 'k t -&gt; bool
  val <a href="#val-issimple">isSimple</a> : budget -&gt; 'k t -&gt; bool
  val <a href="#val-center">center</a> : 'k t -&gt; {<a href="#fld-center.centeralg">centerAlg</a> : 'k t, <a href="#fld-center.basis">basis</a> : 'k MatCtx.mat, <a href="#fld-center.inclusion">inclusion</a> : ('k elt, 'k elt) MathMap.hom}
  val <a href="#val-centralprimitiveidempotents">centralPrimitiveIdempotents</a> :
      budget -&gt; ('k PolyCtx.poly -&gt; ('k PolyCtx.poly * int) list) -&gt; 'k t -&gt; 'k elt list
  val <a href="#val-centralprimitiveidempotentsfinite">centralPrimitiveIdempotentsFinite</a> : budget -&gt; 'k RingCtx.finite_field_ctx -&gt; 'k t -&gt; 'k elt list
  val <a href="#val-centralprimitiveidempotentsrat">centralPrimitiveIdempotentsRat</a> : budget -&gt; Rational.t t -&gt; Rational.t elt list
  val <a href="#val-wedderburnmalcev">wedderburnMalcev</a> :
      budget -&gt; ('k PolyCtx.poly -&gt; ('k PolyCtx.poly * int) list) -&gt; 'k t -&gt; 'k wedderburn_malcev
  val <a href="#val-wedderburnmalcevfinite">wedderburnMalcevFinite</a> : budget -&gt; 'k RingCtx.finite_field_ctx -&gt; 'k t -&gt; 'k wedderburn_malcev
  val <a href="#val-wedderburnmalcevrat">wedderburnMalcevRat</a> : budget -&gt; Rational.t t -&gt; Rational.t wedderburn_malcev
  val <a href="#val-subalgebra">subalgebra</a> : budget -&gt; 'k t * 'k elt list -&gt; {<a href="#fld-subalgebra.subalg">subalg</a> : 'k t, <a href="#fld-subalgebra.basis">basis</a> : 'k MatCtx.mat, <a href="#fld-subalgebra.inclusion">inclusion</a> : ('k elt, 'k elt) MathMap.hom}
  val <a href="#val-quotient">quotient</a> : 'k t * 'k MatCtx.mat -&gt; {<a href="#fld-quotient.quot">quot</a> : 'k t, <a href="#fld-quotient.projection">projection</a> : ('k elt, 'k elt) MathMap.hom}
  val <a href="#val-directsum">directSum</a> : 'k t * 'k t -&gt; 'k t
  val <a href="#val-tensorproduct">tensorProduct</a> : budget -&gt; 'k t * 'k t -&gt; 'k t
  val <a href="#val-opposite">opposite</a> : 'k t -&gt; 'k t
  val <a href="#val-algebractx">algebraCtx</a> : 'k t -&gt; ('k, 'k elt) RingCtx.algebra_ctx
  val <a href="#val-ringctx">ringCtx</a> : 'k t -&gt; 'k elt RingCtx.ring_ctx
  val <a href="#val-orderfrombasis">orderFromBasis</a> : Rational.t t * RatMat.t -&gt; z_order
  val <a href="#val-naturalorder">naturalOrder</a> : Rational.t t -&gt; z_order
  val <a href="#val-orderambient">orderAmbient</a> : z_order -&gt; Rational.t t
  val <a href="#val-orderbasis">orderBasis</a> : z_order -&gt; RatMat.t
  val <a href="#val-orderdiscriminant">orderDiscriminant</a> : z_order -&gt; IntInf.int
  val <a href="#val-pmaximalorder">pMaximalOrder</a> : budget -&gt; z_order * IntInf.int -&gt; z_order
  val <a href="#val-maximalorder">maximalOrder</a> : budget -&gt; z_order -&gt; z_order
  val <a href="#val-ismaximalorder">isMaximalOrder</a> : budget -&gt; z_order -&gt; bool
  val <a href="#val-orderideal">orderIdeal</a> : z_order * ideal_side * Rational.t vector list -&gt; z_ideal
  val <a href="#val-idealbasis">idealBasis</a> : z_ideal -&gt; RatMat.t
  val <a href="#val-idealnorm">idealNorm</a> : z_ideal -&gt; Rational.t
  val <a href="#val-idealmul">idealMul</a> : z_ideal * z_ideal -&gt; z_ideal
  val <a href="#val-idealadd">idealAdd</a> : z_ideal * z_ideal -&gt; z_ideal
  val <a href="#val-idealmeet">idealMeet</a> : z_ideal * z_ideal -&gt; z_ideal
  val <a href="#val-leftorder">leftOrder</a> : z_ideal -&gt; z_order
  val <a href="#val-rightorder">rightOrder</a> : z_ideal -&gt; z_order
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxAlgDim : int,
  maxGbDegree : int,
  maxGbPolys : int,
  maxGbOverlaps : int,
  maxResolutionDeg : int,
  maxCliffordDim : int,
  maxGroupOrder : int
}
```

Explicit algebra resource budget matching [`NCALG_BUDGET.t`](../sig/NCALG_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxalgdim"></a>`maxAlgDim` | `int` |  |
| <a name="fld-budget.maxgbdegree"></a>`maxGbDegree` | `int` |  |
| <a name="fld-budget.maxgbpolys"></a>`maxGbPolys` | `int` |  |
| <a name="fld-budget.maxgboverlaps"></a>`maxGbOverlaps` | `int` |  |
| <a name="fld-budget.maxresolutiondeg"></a>`maxResolutionDeg` | `int` |  |
| <a name="fld-budget.maxclifforddim"></a>`maxCliffordDim` | `int` |  |
| <a name="fld-budget.maxgrouporder"></a>`maxGroupOrder` | `int` |  |

### <a name="type-t"></a>`t`

```sml
type 'k t
```

Finite-dimensional associative algebra over arbitrary `'k RingCtx.field_ctx`.

### <a name="type-elt"></a>`elt`

```sml
type 'k elt = 'k vector
```

Element coordinate row vector of length [`dim`](#val-dim).

### <a name="type-ideal_side"></a>`ideal_side`

```sml
datatype ideal_side =
    LeftIdeal
  | RightIdeal
  | TwoSidedIdeal
```

Sidedness classification for ideals of an associative algebra or order.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-leftideal"></a>`LeftIdeal` |  | Closed under left multiplication. |
| <a name="con-rightideal"></a>`RightIdeal` |  | Closed under right multiplication. |
| <a name="con-twosidedideal"></a>`TwoSidedIdeal` |  | Closed under both left and right multiplication. |

### <a name="type-wedderburn_factor"></a>`wedderburn_factor`

```sml
type 'k wedderburn_factor = {
  algebra : 'k t,
  projection : ('k elt, 'k elt) MathMap.hom,
  idempotent : 'k elt,
  centerDim : int,
  degree : int,
  isSplitMatrix : bool
}
```

Simple Wedderburn component of `A / J(A)` with central idempotent and projection.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wedderburn_factor.algebra"></a>`algebra` | `'k t` | Simple factor algebra `A_i`. |
| <a name="fld-wedderburn_factor.projection"></a>`projection` | `('k elt, 'k elt) MathMap.hom` | Surjective algebra homomorphism `A -> A_i`. |
| <a name="fld-wedderburn_factor.idempotent"></a>`idempotent` | `'k elt` | Lifted central primitive idempotent `e_i` (mod `J(A)`). |
| <a name="fld-wedderburn_factor.centerdim"></a>`centerDim` | `int` | Dimension `[Z(A_i) : K]` of the factor center. |
| <a name="fld-wedderburn_factor.degree"></a>`degree` | `int` | Degree `n` where `dim_{Z(A_i)}(A_i) = n^2`. |
| <a name="fld-wedderburn_factor.issplitmatrix"></a>`isSplitMatrix` | `bool` | `true` iff `A_i` is isomorphic to `M_n(Z(A_i))`. |

### <a name="type-wedderburn_malcev"></a>`wedderburn_malcev`

```sml
type 'k wedderburn_malcev = {
  radical : 'k VecSpace.t,
  semisimpleQuotient : 'k t,
  splittingBasisOpt : 'k MatCtx.mat option,
  factors : 'k wedderburn_factor list,
  isSeparable : bool
}
```

Wedderburn-Malcev decomposition `A = S (+) J(A)` into semisimple subalgebra and radical.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wedderburn_malcev.radical"></a>`radical` | `'k VecSpace.t` | Jacobson radical `J(A)` as a subspace of `A`. |
| <a name="fld-wedderburn_malcev.semisimplequotient"></a>`semisimpleQuotient` | `'k t` | Semisimple quotient `A / J(A)`. |
| <a name="fld-wedderburn_malcev.splittingbasisopt"></a>`splittingBasisOpt` | `'k MatCtx.mat option` | Basis of a splitting subalgebra `S <= A` when separable. |
| <a name="fld-wedderburn_malcev.factors"></a>`factors` | `'k wedderburn_factor list` | Simple Wedderburn factors of `A / J(A)`. |
| <a name="fld-wedderburn_malcev.isseparable"></a>`isSeparable` | `bool` | `true` iff `A / J(A)` is separable over `K`. |

### <a name="type-z_order"></a>`z_order`

```sml
type z_order
```

Full-rank `Z`\-order inside a finite-dimensional rational associative algebra `A / Q`.

### <a name="type-z_ideal"></a>`z_ideal`

```sml
type z_ideal
```

Left, right, or two-sided full-rank lattice ideal of a [`z_order`](#type-z_order).

## Construction and adapters

### <a name="val-frombasisproducts"></a>`fromBasisProducts`

```sml
val fromBasisProducts : budget -> 'k RingCtx.field_ctx * 'k vector vector vector -> 'k t
```

`fromBasisProducts bdg (ctx, products)` validates associativity and builds an associative algebra over `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget` if non-associative or malformed.

**Equivalents** Magma V2.30 `AssociativeAlgebra`.

### <a name="val-fromassocgen"></a>`fromAssocGen`

```sml
val fromAssocGen : 'k AssocAlg.gen_alg -> 'k t
```

`fromAssocGen alg` lifts an [`AssocAlg.gen_alg`](../sig/ASSOC_ALG.md#type-gen_alg) into [`ASSOC_ALG_EXT.t`](#type-t).

### <a name="val-toassocgen"></a>`toAssocGen`

```sml
val toAssocGen : 'k t -> 'k AssocAlg.gen_alg
```

`toAssocGen alg` exports `alg` as an [`AssocAlg.gen_alg`](../sig/ASSOC_ALG.md#type-gen_alg).

### <a name="val-fromlegacyassoc"></a>`fromLegacyAssoc`

```sml
val fromLegacyAssoc : AssocAlg.t -> Rational.t t
```

`fromLegacyAssoc alg` lifts a Pillar 0 [`AssocAlg.t`](../sig/ASSOC_ALG.md#type-t) over `Q` into `Rational.t t`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `AssocAlg.char alg <> 0`.

### <a name="val-tolegacyassocopt"></a>`toLegacyAssocOpt`

```sml
val toLegacyAssocOpt : Rational.t t -> AssocAlg.t option
```

`toLegacyAssocOpt alg` converts a rational `Rational.t t` to Pillar 0 [`AssocAlg.t`](../sig/ASSOC_ALG.md#type-t) when unital.

### <a name="val-field"></a>`field`

```sml
val field : 'k t -> 'k RingCtx.field_ctx
```

`field alg` returns the underlying [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx).

### <a name="val-dim"></a>`dim`

```sml
val dim : 'k t -> int
```

`dim alg` returns the dimension `d` of `alg`.

### <a name="val-zero"></a>`zero`

```sml
val zero : 'k t -> 'k elt
```

`zero alg` returns the zero element of `alg`.

### <a name="val-oneopt"></a>`oneOpt`

```sml
val oneOpt : 'k t -> 'k elt option
```

`oneOpt alg` returns `SOME 1` if `alg` is unital, else `NONE`.

### <a name="val-hasunit"></a>`hasUnit`

```sml
val hasUnit : 'k t -> bool
```

`hasUnit alg` returns `true` iff `alg` is unital.

### <a name="val-basiselt"></a>`basisElt`

```sml
val basisElt : 'k t * int -> 'k elt
```

`basisElt (alg, i)` returns the `i`\-th basis element `e_i`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `i` is out of range.

## Element arithmetic and polynomials

### <a name="val-add"></a>`add`

```sml
val add : 'k t * 'k elt * 'k elt -> 'k elt
```

`add (alg, x, y)` computes `x + y`.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'k t * 'k elt * 'k elt -> 'k elt
```

`sub (alg, x, y)` computes `x - y`.

### <a name="val-neg"></a>`neg`

```sml
val neg : 'k t * 'k elt -> 'k elt
```

`neg (alg, x)` computes `-x`.

### <a name="val-scale"></a>`scale`

```sml
val scale : 'k t * 'k * 'k elt -> 'k elt
```

`scale (alg, c, x)` computes `c * x`.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'k t * 'k elt * 'k elt -> 'k elt
```

`mul (alg, x, y)` computes `x * y`.

### <a name="val-pow"></a>`pow`

```sml
val pow : 'k t * 'k elt * IntInf.int -> 'k elt
```

`pow (alg, x, n)` computes `x^n` for signed integer `n` (`n <= 0` requires unit).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x` is not invertible when `n < 0`.

### <a name="val-invopt"></a>`invOpt`

```sml
val invOpt : 'k t * 'k elt -> 'k elt option
```

`invOpt (alg, x)` returns `SOME (x^-1)` if `x` is invertible in unital `alg`, else `NONE`.

### <a name="val-leftdivopt"></a>`leftDivOpt`

```sml
val leftDivOpt : 'k t * 'k elt * 'k elt -> 'k elt option
```

`leftDivOpt (alg, x, y)` returns `SOME z` with `x * z = y`, or `NONE`.

### <a name="val-rightdivopt"></a>`rightDivOpt`

```sml
val rightDivOpt : 'k t * 'k elt * 'k elt -> 'k elt option
```

`rightDivOpt (alg, x, y)` returns `SOME z` with `z * y = x`, or `NONE`.

### <a name="val-evalpoly"></a>`evalPoly`

```sml
val evalPoly : 'k t * 'k PolyCtx.poly * 'k elt -> 'k elt
```

`evalPoly (alg, poly, x)` evaluates scalar polynomial `poly(x)` in `alg`.

### <a name="val-leftmulmatrix"></a>`leftMulMatrix`

```sml
val leftMulMatrix : 'k t * 'k elt -> 'k MatCtx.mat
```

`leftMulMatrix (alg, x)` returns `L_x` with `v * L_x = x * v`.

### <a name="val-rightmulmatrix"></a>`rightMulMatrix`

```sml
val rightMulMatrix : 'k t * 'k elt -> 'k MatCtx.mat
```

`rightMulMatrix (alg, x)` returns `R_x` with `v * R_x = v * x`.

### <a name="val-charpoly"></a>`charPoly`

```sml
val charPoly : 'k t * 'k elt -> 'k PolyCtx.poly
```

`charPoly (alg, x)` computes the regular characteristic polynomial `det(t*I - R_x)`.

### <a name="val-minpoly"></a>`minPoly`

```sml
val minPoly : 'k t * 'k elt -> 'k PolyCtx.poly
```

`minPoly (alg, x)` computes the monic minimal polynomial of `x` over `field alg`.

### <a name="val-trace"></a>`trace`

```sml
val trace : 'k t * 'k elt -> 'k
```

`trace (alg, x)` returns the regular trace `tr(R_x)`.

### <a name="val-norm"></a>`norm`

```sml
val norm : 'k t * 'k elt -> 'k
```

`norm (alg, x)` returns the regular norm `det(R_x)`.

## Radical, center, idempotents, and Wedderburn-Malcev over arbitrary fields

### <a name="val-iscommutative"></a>`isCommutative`

```sml
val isCommutative : 'k t -> bool
```

`isCommutative alg` tests commutativity of `alg`.

### <a name="val-jacobsonradical"></a>`jacobsonRadical`

```sml
val jacobsonRadical : budget -> 'k t -> 'k VecSpace.t
```

`jacobsonRadical bdg alg` computes `J(alg)` via Dickson trace radical (char `0`) or Cohen-Ivanyos-Wales Frobenius powers (char `p`).

**Equivalents** Magma V2.30 `JacobsonRadical`.

### <a name="val-radicalseries"></a>`radicalSeries`

```sml
val radicalSeries : budget -> 'k t -> 'k VecSpace.t list
```

`radicalSeries bdg alg` returns the descending radical powers `[J(A), J(A)^2, ..., 0]`.

### <a name="val-issemisimple"></a>`isSemisimple`

```sml
val isSemisimple : budget -> 'k t -> bool
```

`isSemisimple bdg alg` returns `true` iff `jacobsonRadical bdg alg` is zero.

**Equivalents** Magma V2.30 `IsSemisimple`.

### <a name="val-issimple"></a>`isSimple`

```sml
val isSimple : budget -> 'k t -> bool
```

`isSimple bdg alg` returns `true` iff `alg` is nonzero, semisimple, and has a single central primitive idempotent.

**Equivalents** Magma V2.30 `IsSimple`.

### <a name="val-center"></a>`center`

```sml
val center : 'k t -> {centerAlg : 'k t, basis : 'k MatCtx.mat, inclusion : ('k elt, 'k elt) MathMap.hom}
```

`center alg` computes `{centerAlg, basis, inclusion}` for the center `Z(alg)`.

**Equivalents** Magma V2.30 `Centre`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-center.centeralg"></a>`centerAlg` | `'k t` |  |
| <a name="fld-center.basis"></a>`basis` | `'k MatCtx.mat` |  |
| <a name="fld-center.inclusion"></a>`inclusion` | `('k elt, 'k elt) MathMap.hom` |  |

### <a name="val-centralprimitiveidempotents"></a>`centralPrimitiveIdempotents`

```sml
val centralPrimitiveIdempotents :
    budget -> ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list) -> 'k t -> 'k elt list
```

`centralPrimitiveIdempotents bdg factorPoly alg` computes orthogonal central primitive idempotents of `alg / J(alg)` lifted modulo `J(alg)`.

**Equivalents** Magma V2.30 `CentralIdempotents`.

### <a name="val-centralprimitiveidempotentsfinite"></a>`centralPrimitiveIdempotentsFinite`

```sml
val centralPrimitiveIdempotentsFinite : budget -> 'k RingCtx.finite_field_ctx -> 'k t -> 'k elt list
```

`centralPrimitiveIdempotentsFinite bdg ffCtx alg` computes central primitive idempotents over finite field `ffCtx`.

### <a name="val-centralprimitiveidempotentsrat"></a>`centralPrimitiveIdempotentsRat`

```sml
val centralPrimitiveIdempotentsRat : budget -> Rational.t t -> Rational.t elt list
```

`centralPrimitiveIdempotentsRat bdg alg` computes central primitive idempotents over `Q`.

### <a name="val-wedderburnmalcev"></a>`wedderburnMalcev`

```sml
val wedderburnMalcev :
    budget -> ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list) -> 'k t -> 'k wedderburn_malcev
```

`wedderburnMalcev bdg factorPoly alg` computes the Wedderburn-Malcev decomposition and separable splitting of `alg`.

**Equivalents** Magma V2.30 `WedderburnDecomposition`, `DirectSumDecomposition`.

### <a name="val-wedderburnmalcevfinite"></a>`wedderburnMalcevFinite`

```sml
val wedderburnMalcevFinite : budget -> 'k RingCtx.finite_field_ctx -> 'k t -> 'k wedderburn_malcev
```

`wedderburnMalcevFinite bdg ffCtx alg` computes the Wedderburn-Malcev decomposition over finite field `ffCtx`.

### <a name="val-wedderburnmalcevrat"></a>`wedderburnMalcevRat`

```sml
val wedderburnMalcevRat : budget -> Rational.t t -> Rational.t wedderburn_malcev
```

`wedderburnMalcevRat bdg alg` computes the Wedderburn-Malcev decomposition over `Q`.

### <a name="val-subalgebra"></a>`subalgebra`

```sml
val subalgebra : budget -> 'k t * 'k elt list -> {subalg : 'k t, basis : 'k MatCtx.mat, inclusion : ('k elt, 'k elt) MathMap.hom}
```

`subalgebra bdg (alg, gens)` constructs the associative subalgebra generated by `gens`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subalgebra.subalg"></a>`subalg` | `'k t` |  |
| <a name="fld-subalgebra.basis"></a>`basis` | `'k MatCtx.mat` |  |
| <a name="fld-subalgebra.inclusion"></a>`inclusion` | `('k elt, 'k elt) MathMap.hom` |  |

### <a name="val-quotient"></a>`quotient`

```sml
val quotient : 'k t * 'k MatCtx.mat -> {quot : 'k t, projection : ('k elt, 'k elt) MathMap.hom}
```

`quotient (alg, idealBasis)` constructs `alg / I` for a two-sided ideal with row basis `idealBasis`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `idealBasis` does not span a two-sided ideal.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quotient.quot"></a>`quot` | `'k t` |  |
| <a name="fld-quotient.projection"></a>`projection` | `('k elt, 'k elt) MathMap.hom` |  |

### <a name="val-directsum"></a>`directSum`

```sml
val directSum : 'k t * 'k t -> 'k t
```

`directSum (a1, a2)` constructs `a1 (+) a2`.

### <a name="val-tensorproduct"></a>`tensorProduct`

```sml
val tensorProduct : budget -> 'k t * 'k t -> 'k t
```

`tensorProduct bdg (a1, a2)` constructs `a1 (x) a2`.

### <a name="val-opposite"></a>`opposite`

```sml
val opposite : 'k t -> 'k t
```

`opposite alg` constructs the opposite associative algebra `alg^op`.

### <a name="val-algebractx"></a>`algebraCtx`

```sml
val algebraCtx : 'k t -> ('k, 'k elt) RingCtx.algebra_ctx
```

`algebraCtx alg` exposes `alg` as a [`RingCtx.algebra_ctx`](../../algebra/sig/RING_CTX.md#type-algebra_ctx).

### <a name="val-ringctx"></a>`ringCtx`

```sml
val ringCtx : 'k t -> 'k elt RingCtx.ring_ctx
```

`ringCtx alg` exposes unital `alg` as a [`RingCtx.ring_ctx`](../../algebra/sig/RING_CTX.md#type-ring_ctx).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `alg` is not unital.

## Orders over Z (Ivanyos-Ronyai / Friedrichs Round-2)

### <a name="val-orderfrombasis"></a>`orderFromBasis`

```sml
val orderFromBasis : Rational.t t * RatMat.t -> z_order
```

`orderFromBasis (alg, basisMat)` constructs a validated `Z`\-order in `alg` spanned over `Z` by rows of `basisMat`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Singular` if `basisMat` is not full rank or not closed under multiplication or missing `1`.

**Equivalents** Magma V2.30 `Order`.

### <a name="val-naturalorder"></a>`naturalOrder`

```sml
val naturalOrder : Rational.t t -> z_order
```

`naturalOrder alg` builds the `Z`\-order generated by the standard basis of `alg` when structure constants are integral.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if structure constants are non-integral or `1` is not in the lattice.

### <a name="val-orderambient"></a>`orderAmbient`

```sml
val orderAmbient : z_order -> Rational.t t
```

`orderAmbient ord` returns the ambient rational associative algebra `A / Q` of `ord`.

### <a name="val-orderbasis"></a>`orderBasis`

```sml
val orderBasis : z_order -> RatMat.t
```

`orderBasis ord` returns the `d`\-by-`d` rational basis matrix whose rows generate `ord` over `Z`.

### <a name="val-orderdiscriminant"></a>`orderDiscriminant`

```sml
val orderDiscriminant : z_order -> IntInf.int
```

`orderDiscriminant ord` returns the integer discriminant `det(tr(w_i * w_j))` of `ord`.

**Equivalents** Magma V2.30 `Discriminant`.

### <a name="val-pmaximalorder"></a>`pMaximalOrder`

```sml
val pMaximalOrder : budget -> z_order * IntInf.int -> z_order
```

`pMaximalOrder bdg (ord, p)` computes a `p`\-maximal overorder of `ord` via Ivanyos-Ronyai / Friedrichs Round-2.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime, or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if ambient algebra is not semisimple.

**Equivalents** Magma V2.30 [`pMaximalOrder`](#val-pmaximalorder).

### <a name="val-maximalorder"></a>`maximalOrder`

```sml
val maximalOrder : budget -> z_order -> z_order
```

`maximalOrder bdg ord` computes a global maximal `Z`\-order containing `ord` across all primes dividing its discriminant.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if the ambient algebra is not semisimple.

**Equivalents** Magma V2.30 `MaximalOrder`.

### <a name="val-ismaximalorder"></a>`isMaximalOrder`

```sml
val isMaximalOrder : budget -> z_order -> bool
```

`isMaximalOrder bdg ord` returns `true` iff `ord` is a maximal `Z`\-order in `orderAmbient ord`.

**Equivalents** Magma V2.30 `IsMaximal`.

### <a name="val-orderideal"></a>`orderIdeal`

```sml
val orderIdeal : z_order * ideal_side * Rational.t vector list -> z_ideal
```

`orderIdeal (ord, side, gens)` constructs the integral/fractional `ord`\-ideal generated by rational coordinate vectors `gens`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `gens` fails to span a full-rank lattice.

**Equivalents** Magma V2.30 `lideal`, `rideal`, `ideal`.

### <a name="val-idealbasis"></a>`idealBasis`

```sml
val idealBasis : z_ideal -> RatMat.t
```

`idealBasis id` returns the rational row-HNF basis matrix of lattice ideal `id` in ambient coordinates.

### <a name="val-idealnorm"></a>`idealNorm`

```sml
val idealNorm : z_ideal -> Rational.t
```

`idealNorm id` returns the rational index `[ord : id]` of ideal `id` relative to its defining order.

**Equivalents** Magma V2.30 `Norm`.

### <a name="val-idealmul"></a>`idealMul`

```sml
val idealMul : z_ideal * z_ideal -> z_ideal
```

`idealMul (i1, i2)` computes the lattice product ideal `i1 * i2`.

### <a name="val-idealadd"></a>`idealAdd`

```sml
val idealAdd : z_ideal * z_ideal -> z_ideal
```

`idealAdd (i1, i2)` computes the lattice sum `i1 + i2`.

### <a name="val-idealmeet"></a>`idealMeet`

```sml
val idealMeet : z_ideal * z_ideal -> z_ideal
```

`idealMeet (i1, i2)` computes the lattice intersection `i1 cap i2`.

### <a name="val-leftorder"></a>`leftOrder`

```sml
val leftOrder : z_ideal -> z_order
```

`leftOrder id` computes the left multiplicator order `{x in A : x * id <= id}`.

**Equivalents** Magma V2.30 `LeftOrder`.

### <a name="val-rightorder"></a>`rightOrder`

```sml
val rightOrder : z_ideal -> z_order
```

`rightOrder id` computes the right multiplicator order `{x in A : id * x <= id}`.

**Equivalents** Magma V2.30 `RightOrder`.

---

<sub>Generated by runedoc from lib/math/ncalg/assoc\_alg\_ext\_sig.sml; do not edit.</sub>

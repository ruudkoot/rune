# signature GEN_ALG

[Non-Commutative &amp; Finite-Dimensional Algebras](../README.md) &rsaquo; Mathematics &rsaquo; **GEN_ALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 63 of 63 entries documented |
| Tests | not listed |
| Source | [lib/math/ncalg/gen\_alg\_sig.sml](../../../../../lib/math/ncalg/gen_alg_sig.sml) |

## Synopsis

```sml
signature GEN_ALG
structure GenAlg :> GEN_ALG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GenAlg`](../str/GenAlg.md) |  | [lib/math/ncalg/gen\_alg.sml](../../../../../lib/math/ncalg/gen_alg.sml) |

General finite-dimensional algebras (`H88`) over arbitrary runtime fields
`'k RingCtx.field_ctx`, not required to be associative, commutative, or unital.

Supports ideals (left, right, and two-sided via row-vector spinning),
subalgebras, quotients with [`MathMap.hom`](../../algebra/sig/MATH_MAP.md#type-hom) projections, annihilators, center,
nuclei, centroid, derivations, direct sums, tensor products, and opposites.

**Equivalents** Magma V2.30 `H88` (`Algebras`), `Algebra`, [`sub`](#val-sub), [`ideal`](#val-ideal),
`lideal`, `rideal`, `quo`, `Centre`, `Centroid`, `DerivationAlgebra`,
`LeftNucleus`, `MidNucleus`, `RightNucleus`, `Annihilator`, `DirectSum`,
`TensorProduct`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Element arithmetic and regular representations](#element-arithmetic-and-regular-representations) &middot;
[Structural predicates](#structural-predicates) &middot;
[Subalgebras, ideals, quotients, and annihilators](#subalgebras-ideals-quotients-and-annihilators) &middot;
[Center, nuclei, centroid, derivations, and algebra products](#center-nuclei-centroid-derivations-and-algebra-products)

## Interface

<pre>
signature GEN_ALG =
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
  type 'k <a href="#type-ideal">ideal</a>
  type 'k <a href="#type-subalg_result">subalg_result</a> = {
    <a href="#fld-subalg_result.subalg">subalg</a> : 'k t,
    <a href="#fld-subalg_result.basis">basis</a> : 'k MatCtx.mat,
    <a href="#fld-subalg_result.inclusion">inclusion</a> : ('k elt, 'k elt) MathMap.hom
  }
  type 'k <a href="#type-quotient_result">quotient_result</a> = {
    <a href="#fld-quotient_result.quot">quot</a> : 'k t,
    <a href="#fld-quotient_result.projection">projection</a> : ('k elt, 'k elt) MathMap.hom,
    <a href="#fld-quotient_result.lift">lift</a> : 'k elt -&gt; 'k elt
  }
  val <a href="#val-frombasisproducts">fromBasisProducts</a> : budget -&gt; 'k RingCtx.field_ctx * 'k vector vector vector -&gt; 'k t
  val <a href="#val-fromstructureconstants">fromStructureConstants</a> : budget -&gt; 'k RingCtx.field_ctx * int * (int * int -&gt; 'k vector) -&gt; 'k t
  val <a href="#val-fromassocgen">fromAssocGen</a> : 'k AssocAlg.gen_alg -&gt; 'k t
  val <a href="#val-toassocgenopt">toAssocGenOpt</a> : 'k t -&gt; 'k AssocAlg.gen_alg option
  val <a href="#val-tomultilinear">toMultilinear</a> : 'k t -&gt; 'k Multilinear.tensor
  val <a href="#val-field">field</a> : 'k t -&gt; 'k RingCtx.field_ctx
  val <a href="#val-dim">dim</a> : 'k t -&gt; int
  val <a href="#val-basis">basis</a> : 'k t -&gt; 'k elt vector
  val <a href="#val-basisproducts">basisProducts</a> : 'k t -&gt; 'k vector vector vector
  val <a href="#val-zero">zero</a> : 'k t -&gt; 'k elt
  val <a href="#val-oneopt">oneOpt</a> : 'k t -&gt; 'k elt option
  val <a href="#val-hasunit">hasUnit</a> : 'k t -&gt; bool
  val <a href="#val-equal">equal</a> : 'k t * 'k elt * 'k elt -&gt; bool
  val <a href="#val-tostring">toString</a> : 'k t * 'k elt -&gt; string
  val <a href="#val-add">add</a> : 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-sub">sub</a> : 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-neg">neg</a> : 'k t * 'k elt -&gt; 'k elt
  val <a href="#val-scale">scale</a> : 'k t * 'k * 'k elt -&gt; 'k elt
  val <a href="#val-mul">mul</a> : 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-commutator">commutator</a> : 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-associator">associator</a> : 'k t * 'k elt * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-leftmulmatrix">leftMulMatrix</a> : 'k t * 'k elt -&gt; 'k MatCtx.mat
  val <a href="#val-rightmulmatrix">rightMulMatrix</a> : 'k t * 'k elt -&gt; 'k MatCtx.mat
  val <a href="#val-isunit">isUnit</a> : 'k t * 'k elt -&gt; bool
  val <a href="#val-invopt">invOpt</a> : 'k t * 'k elt -&gt; 'k elt option
  val <a href="#val-random">random</a> : Random.gen * (Random.gen -&gt; 'k * Random.gen) * 'k t -&gt; 'k elt * Random.gen
  val <a href="#val-isassociative">isAssociative</a> : 'k t -&gt; bool
  val <a href="#val-iscommutative">isCommutative</a> : 'k t -&gt; bool
  val <a href="#val-isalternative">isAlternative</a> : 'k t -&gt; bool
  val <a href="#val-islie">isLie</a> : 'k t -&gt; bool
  val <a href="#val-isjordan">isJordan</a> : 'k t -&gt; bool
  val <a href="#val-subalgebra">subalgebra</a> : budget -&gt; 'k t * 'k elt list -&gt; 'k subalg_result
  val <a href="#val-ideal">ideal</a> : budget -&gt; 'k t * ideal_side * 'k elt list -&gt; 'k ideal
  val <a href="#val-idealside">idealSide</a> : 'k ideal -&gt; ideal_side
  val <a href="#val-idealdim">idealDim</a> : 'k ideal -&gt; int
  val <a href="#val-idealbasis">idealBasis</a> : 'k ideal -&gt; 'k MatCtx.mat
  val <a href="#val-idealspace">idealSpace</a> : 'k ideal -&gt; 'k VecSpace.t
  val <a href="#val-idealmember">idealMember</a> : 'k ideal * 'k elt -&gt; bool
  val <a href="#val-idealsum">idealSum</a> : 'k ideal * 'k ideal -&gt; 'k ideal
  val <a href="#val-idealmeet">idealMeet</a> : 'k ideal * 'k ideal -&gt; 'k ideal
  val <a href="#val-idealproduct">idealProduct</a> : budget -&gt; 'k ideal * 'k ideal -&gt; 'k ideal
  val <a href="#val-quotient">quotient</a> : 'k t * 'k ideal -&gt; 'k quotient_result
  val <a href="#val-leftannihilator">leftAnnihilator</a> : 'k t * 'k VecSpace.t -&gt; 'k VecSpace.t
  val <a href="#val-rightannihilator">rightAnnihilator</a> : 'k t * 'k VecSpace.t -&gt; 'k VecSpace.t
  val <a href="#val-annihilator">annihilator</a> : 'k t * 'k VecSpace.t -&gt; 'k VecSpace.t
  val <a href="#val-center">center</a> : 'k t -&gt; 'k subalg_result
  val <a href="#val-leftnucleus">leftNucleus</a> : 'k t -&gt; 'k VecSpace.t
  val <a href="#val-midnucleus">midNucleus</a> : 'k t -&gt; 'k VecSpace.t
  val <a href="#val-rightnucleus">rightNucleus</a> : 'k t -&gt; 'k VecSpace.t
  val <a href="#val-nucleus">nucleus</a> : 'k t -&gt; 'k VecSpace.t
  val <a href="#val-centroid">centroid</a> : 'k t -&gt; 'k MatCtx.mat list
  val <a href="#val-derivations">derivations</a> : 'k t -&gt; 'k MatCtx.mat list
  val <a href="#val-directsum">directSum</a> : 'k t * 'k t -&gt; 'k t
  val <a href="#val-tensorproduct">tensorProduct</a> : budget -&gt; 'k t * 'k t -&gt; 'k t
  val <a href="#val-opposite">opposite</a> : 'k t -&gt; 'k t
  val <a href="#val-algebractx">algebraCtx</a> : 'k t -&gt; ('k, 'k elt) RingCtx.algebra_ctx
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

General finite-dimensional algebra over `'k RingCtx.field_ctx`.

### <a name="type-elt"></a>`elt`

```sml
type 'k elt = 'k vector
```

Algebra element represented as a coordinate row vector in the basis of [`t`](#type-t).

### <a name="type-ideal_side"></a>`ideal_side`

```sml
datatype ideal_side =
    LeftIdeal
  | RightIdeal
  | TwoSidedIdeal
```

Sidedness classification of an algebra ideal.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-leftideal"></a>`LeftIdeal` |  | Closed under left multiplication `A * I <= I`. |
| <a name="con-rightideal"></a>`RightIdeal` |  | Closed under right multiplication `I * A <= I`. |
| <a name="con-twosidedideal"></a>`TwoSidedIdeal` |  | Closed under both left and right multiplication. |

### <a name="type-ideal"></a>`ideal`

```sml
type 'k ideal
```

Ideal of a general algebra represented by its canonical RREF row basis.

### <a name="type-subalg_result"></a>`subalg_result`

```sml
type 'k subalg_result = {
  subalg : 'k t,
  basis : 'k MatCtx.mat,
  inclusion : ('k elt, 'k elt) MathMap.hom
}
```

Result of constructing a subalgebra with its canonical basis and inclusion map.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subalg_result.subalg"></a>`subalg` | `'k t` |  |
| <a name="fld-subalg_result.basis"></a>`basis` | `'k MatCtx.mat` |  |
| <a name="fld-subalg_result.inclusion"></a>`inclusion` | `('k elt, 'k elt) MathMap.hom` |  |

### <a name="type-quotient_result"></a>`quotient_result`

```sml
type 'k quotient_result = {
  quot : 'k t,
  projection : ('k elt, 'k elt) MathMap.hom,
  lift : 'k elt -> 'k elt
}
```

Result of constructing a quotient algebra `A / I` with projection and lift.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quotient_result.quot"></a>`quot` | `'k t` |  |
| <a name="fld-quotient_result.projection"></a>`projection` | `('k elt, 'k elt) MathMap.hom` |  |
| <a name="fld-quotient_result.lift"></a>`lift` | `'k elt -> 'k elt` |  |

## Construction and inspection

### <a name="val-frombasisproducts"></a>`fromBasisProducts`

```sml
val fromBasisProducts : budget -> 'k RingCtx.field_ctx * 'k vector vector vector -> 'k t
```

`fromBasisProducts bdg (ctx, products)` builds an algebra with `e_i * e_j = products[i][j]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget` on malformed tables.

**Equivalents** Magma V2.30 `Algebra`.

### <a name="val-fromstructureconstants"></a>`fromStructureConstants`

```sml
val fromStructureConstants : budget -> 'k RingCtx.field_ctx * int * (int * int -> 'k vector) -> 'k t
```

`fromStructureConstants bdg (ctx, dim, mulBasis)` builds an algebra where `e_i * e_j = mulBasis (i, j)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget` on invalid dimension or output length.

### <a name="val-fromassocgen"></a>`fromAssocGen`

```sml
val fromAssocGen : 'k AssocAlg.gen_alg -> 'k t
```

`fromAssocGen alg` views an [`AssocAlg.gen_alg`](../sig/ASSOC_ALG.md#type-gen_alg) as a general algebra.

### <a name="val-toassocgenopt"></a>`toAssocGenOpt`

```sml
val toAssocGenOpt : 'k t -> 'k AssocAlg.gen_alg option
```

`toAssocGenOpt alg` converts associative `alg` to an [`AssocAlg.gen_alg`](../sig/ASSOC_ALG.md#type-gen_alg), or returns `NONE` if non-associative.

### <a name="val-tomultilinear"></a>`toMultilinear`

```sml
val toMultilinear : 'k t -> 'k Multilinear.tensor
```

`toMultilinear alg` exposes the multiplication map `A x A -> A` as a valence-3 [`Multilinear.tensor`](../../linalg/sig/MULTILINEAR.md#type-tensor).

### <a name="val-field"></a>`field`

```sml
val field : 'k t -> 'k RingCtx.field_ctx
```

`field alg` returns the base [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx) of `alg`.

### <a name="val-dim"></a>`dim`

```sml
val dim : 'k t -> int
```

`dim alg` returns the vector-space dimension `d` of `alg`.

**Equivalents** Magma V2.30 `Dimension`.

### <a name="val-basis"></a>`basis`

```sml
val basis : 'k t -> 'k elt vector
```

`basis alg` returns the standard basis vectors `#[e_0, ..., e_{d-1}]` of `alg`.

### <a name="val-basisproducts"></a>`basisProducts`

```sml
val basisProducts : 'k t -> 'k vector vector vector
```

`basisProducts alg` returns the 3D table `products` with `products[i][j] = e_i * e_j`.

### <a name="val-zero"></a>`zero`

```sml
val zero : 'k t -> 'k elt
```

`zero alg` returns the zero element of `alg`.

### <a name="val-oneopt"></a>`oneOpt`

```sml
val oneOpt : 'k t -> 'k elt option
```

`oneOpt alg` returns `SOME 1` if `alg` has a two-sided multiplicative identity, else `NONE`.

### <a name="val-hasunit"></a>`hasUnit`

```sml
val hasUnit : 'k t -> bool
```

`hasUnit alg` returns `true` iff `alg` has a two-sided multiplicative identity.

**Equivalents** Magma V2.30 `IsUnitary`.

### <a name="val-equal"></a>`equal`

```sml
val equal : 'k t * 'k elt * 'k elt -> bool
```

`equal (alg, x, y)` tests element equality in `alg`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : 'k t * 'k elt -> string
```

`toString (alg, x)` formats element `x` in readable ASCII basis notation.

## Element arithmetic and regular representations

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

`scale (alg, c, x)` computes scalar multiple `c * x`.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'k t * 'k elt * 'k elt -> 'k elt
```

`mul (alg, x, y)` computes the bilinear product `x * y`.

### <a name="val-commutator"></a>`commutator`

```sml
val commutator : 'k t * 'k elt * 'k elt -> 'k elt
```

`commutator (alg, x, y)` computes `[x, y] = x * y - y * x`.

### <a name="val-associator"></a>`associator`

```sml
val associator : 'k t * 'k elt * 'k elt * 'k elt -> 'k elt
```

`associator (alg, x, y, z)` computes `(x * y) * z - x * (y * z)`.

### <a name="val-leftmulmatrix"></a>`leftMulMatrix`

```sml
val leftMulMatrix : 'k t * 'k elt -> 'k MatCtx.mat
```

`leftMulMatrix (alg, x)` returns the matrix `L_x` with row `j` equal to `x * e_j` (`v * L_x = x * v`).

**Equivalents** Magma V2.30 `RepresentationMatrix`.

### <a name="val-rightmulmatrix"></a>`rightMulMatrix`

```sml
val rightMulMatrix : 'k t * 'k elt -> 'k MatCtx.mat
```

`rightMulMatrix (alg, x)` returns the matrix `R_x` with row `i` equal to `e_i * x` (`v * R_x = v * x`).

**Equivalents** Magma V2.30 `RepresentationMatrix`.

### <a name="val-isunit"></a>`isUnit`

```sml
val isUnit : 'k t * 'k elt -> bool
```

`isUnit (alg, x)` returns `true` iff `alg` is unital and `x` has a two-sided inverse.

**Equivalents** Magma V2.30 `IsUnit`.

### <a name="val-invopt"></a>`invOpt`

```sml
val invOpt : 'k t * 'k elt -> 'k elt option
```

`invOpt (alg, x)` returns `SOME (x^-1)` if `alg` is unital and `x` is two-sided invertible, else `NONE`.

### <a name="val-random"></a>`random`

```sml
val random : Random.gen * (Random.gen -> 'k * Random.gen) * 'k t -> 'k elt * Random.gen
```

`random (rng, drawScalar, alg)` samples a random element of `alg` using scalar sampler `drawScalar`.

## Structural predicates

### <a name="val-isassociative"></a>`isAssociative`

```sml
val isAssociative : 'k t -> bool
```

`isAssociative alg` tests `(e_i * e_j) * e_k = e_i * (e_j * e_k)` for all basis triples.

**Equivalents** Magma V2.30 `IsAssociative`.

### <a name="val-iscommutative"></a>`isCommutative`

```sml
val isCommutative : 'k t -> bool
```

`isCommutative alg` tests `e_i * e_j = e_j * e_i` for all basis pairs.

**Equivalents** Magma V2.30 `IsCommutative`.

### <a name="val-isalternative"></a>`isAlternative`

```sml
val isAlternative : 'k t -> bool
```

`isAlternative alg` tests the left and right Moufang/alternative identities `(x*x)*y = x*(x*y)` and `(y*x)*x = y*(x*x)`.

### <a name="val-islie"></a>`isLie`

```sml
val isLie : 'k t -> bool
```

`isLie alg` tests skew-symmetry (`x * x = 0`) and the Jacobi identity on basis elements.

### <a name="val-isjordan"></a>`isJordan`

```sml
val isJordan : 'k t -> bool
```

`isJordan alg` tests commutativity and the Jordan identity `(x^2 * y) * x = x^2 * (y * x)`.

## Subalgebras, ideals, quotients, and annihilators

### <a name="val-subalgebra"></a>`subalgebra`

```sml
val subalgebra : budget -> 'k t * 'k elt list -> 'k subalg_result
```

`subalgebra bdg (alg, gens)` builds the smallest subalgebra of `alg` containing `gens`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if any generator has wrong length.

**Equivalents** Magma V2.30 [`sub`](#val-sub).

### <a name="val-ideal"></a>`ideal`

```sml
val ideal : budget -> 'k t * ideal_side * 'k elt list -> 'k ideal
```

`ideal bdg (alg, side, gens)` constructs the left, right, or two-sided ideal of `alg` generated by `gens`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if any generator has wrong length.

**Equivalents** Magma V2.30 [`ideal`](#val-ideal), `lideal`, `rideal`.

### <a name="val-idealside"></a>`idealSide`

```sml
val idealSide : 'k ideal -> ideal_side
```

`idealSide id` returns the sidedness ([`LeftIdeal`](#con-leftideal), [`RightIdeal`](#con-rightideal), or [`TwoSidedIdeal`](#con-twosidedideal)) of `id`.

### <a name="val-idealdim"></a>`idealDim`

```sml
val idealDim : 'k ideal -> int
```

`idealDim id` returns the vector-space dimension of `id`.

### <a name="val-idealbasis"></a>`idealBasis`

```sml
val idealBasis : 'k ideal -> 'k MatCtx.mat
```

`idealBasis id` returns the canonical RREF basis matrix of `id`.

### <a name="val-idealspace"></a>`idealSpace`

```sml
val idealSpace : 'k ideal -> 'k VecSpace.t
```

`idealSpace id` exposes `id` as a [`VecSpace.t`](../../linalg/sig/VEC_SPACE.md#type-t).

### <a name="val-idealmember"></a>`idealMember`

```sml
val idealMember : 'k ideal * 'k elt -> bool
```

`idealMember (id, x)` tests whether `x` belongs to `id`.

### <a name="val-idealsum"></a>`idealSum`

```sml
val idealSum : 'k ideal * 'k ideal -> 'k ideal
```

`idealSum (i1, i2)` returns the ideal sum `i1 + i2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if ideals belong to different algebras.

### <a name="val-idealmeet"></a>`idealMeet`

```sml
val idealMeet : 'k ideal * 'k ideal -> 'k ideal
```

`idealMeet (i1, i2)` returns the ideal intersection `i1 cap i2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if ideals belong to different algebras.

### <a name="val-idealproduct"></a>`idealProduct`

```sml
val idealProduct : budget -> 'k ideal * 'k ideal -> 'k ideal
```

`idealProduct bdg (i1, i2)` returns the product ideal `i1 * i2` spanned by `{a * b : a in i1, b in i2}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if ideals belong to different algebras.

### <a name="val-quotient"></a>`quotient`

```sml
val quotient : 'k t * 'k ideal -> 'k quotient_result
```

`quotient (alg, id)` constructs the quotient algebra `alg / id` for a two-sided ideal `id`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `id` is not a two-sided ideal of `alg`.

**Equivalents** Magma V2.30 `quo`.

### <a name="val-leftannihilator"></a>`leftAnnihilator`

```sml
val leftAnnihilator : 'k t * 'k VecSpace.t -> 'k VecSpace.t
```

`leftAnnihilator (alg, sub)` returns `{x in alg : x * sub = 0}`.

**Equivalents** Magma V2.30 `LeftAnnihilator`.

### <a name="val-rightannihilator"></a>`rightAnnihilator`

```sml
val rightAnnihilator : 'k t * 'k VecSpace.t -> 'k VecSpace.t
```

`rightAnnihilator (alg, sub)` returns `{x in alg : sub * x = 0}`.

**Equivalents** Magma V2.30 `RightAnnihilator`.

### <a name="val-annihilator"></a>`annihilator`

```sml
val annihilator : 'k t * 'k VecSpace.t -> 'k VecSpace.t
```

`annihilator (alg, sub)` returns the two-sided annihilator `{x in alg : x * sub = 0 and sub * x = 0}`.

**Equivalents** Magma V2.30 `Annihilator`.

## Center, nuclei, centroid, derivations, and algebra products

### <a name="val-center"></a>`center`

```sml
val center : 'k t -> 'k subalg_result
```

`center alg` computes the commutative and associative center `Z(alg)` of `alg`.

**Equivalents** Magma V2.30 `Centre`.

### <a name="val-leftnucleus"></a>`leftNucleus`

```sml
val leftNucleus : 'k t -> 'k VecSpace.t
```

`leftNucleus alg` returns `{x in alg : (x * y) * z = x * (y * z) for all y, z}`.

**Equivalents** Magma V2.30 `LeftNucleus`.

### <a name="val-midnucleus"></a>`midNucleus`

```sml
val midNucleus : 'k t -> 'k VecSpace.t
```

`midNucleus alg` returns `{y in alg : (x * y) * z = x * (y * z) for all x, z}`.

**Equivalents** Magma V2.30 `MidNucleus`.

### <a name="val-rightnucleus"></a>`rightNucleus`

```sml
val rightNucleus : 'k t -> 'k VecSpace.t
```

`rightNucleus alg` returns `{z in alg : (x * y) * z = x * (y * z) for all x, y}`.

**Equivalents** Magma V2.30 `RightNucleus`.

### <a name="val-nucleus"></a>`nucleus`

```sml
val nucleus : 'k t -> 'k VecSpace.t
```

`nucleus alg` returns the intersection of the left, middle, and right nuclei of `alg`.

**Equivalents** Magma V2.30 `Nucleus`.

### <a name="val-centroid"></a>`centroid`

```sml
val centroid : 'k t -> 'k MatCtx.mat list
```

`centroid alg` computes a basis of endomorphisms `C` with `(x * y) * C = (x * C) * y = x * (y * C)`.

**Equivalents** Magma V2.30 `Centroid`.

### <a name="val-derivations"></a>`derivations`

```sml
val derivations : 'k t -> 'k MatCtx.mat list
```

`derivations alg` computes a basis of derivations `D` satisfying `(x * y) * D = (x * D) * y + x * (y * D)`.

**Equivalents** Magma V2.30 `DerivationAlgebra`.

### <a name="val-directsum"></a>`directSum`

```sml
val directSum : 'k t * 'k t -> 'k t
```

`directSum (a1, a2)` builds the direct sum algebra `a1 (+) a2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if fields differ.

**Equivalents** Magma V2.30 `DirectSum`.

### <a name="val-tensorproduct"></a>`tensorProduct`

```sml
val tensorProduct : budget -> 'k t * 'k t -> 'k t
```

`tensorProduct bdg (a1, a2)` builds the tensor product algebra `a1 (x) a2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` or `Budget` if incompatible or oversized.

**Equivalents** Magma V2.30 `TensorProduct`.

### <a name="val-opposite"></a>`opposite`

```sml
val opposite : 'k t -> 'k t
```

`opposite alg` builds the opposite algebra `alg^op` with multiplication `x *_op y = y * x`.

### <a name="val-algebractx"></a>`algebraCtx`

```sml
val algebraCtx : 'k t -> ('k, 'k elt) RingCtx.algebra_ctx
```

`algebraCtx alg` exposes `alg` as a first-class [`RingCtx.algebra_ctx`](../../algebra/sig/RING_CTX.md#type-algebra_ctx).

---

<sub>Generated by runedoc from lib/math/ncalg/gen\_alg\_sig.sml; do not edit.</sub>

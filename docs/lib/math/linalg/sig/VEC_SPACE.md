# signature VEC_SPACE

[Linear Algebra](../README.md) &rsaquo; Mathematics &rsaquo; **VEC_SPACE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 38 of 38 entries documented |
| Tests | not listed |
| Source | [lib/math/linalg/vec\_space\_sig.sml](../../../../../lib/math/linalg/vec_space_sig.sml) |

## Synopsis

```sml
signature VEC_SPACE
structure VecSpace :> VEC_SPACE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`VecSpace`](../str/VecSpace.md) | Embedded and abstract row-vector spaces over arbitrary exact fields `'a RingCtx.field_ctx` (Magma V2.30 Chapter `H29`). | [lib/math/linalg/vec\_space.sml](../../../../../lib/math/linalg/vec_space.sml) |

Embedded and abstract row-vector spaces over arbitrary exact fields
`'a RingCtx.field_ctx` following Magma V2.30 Chapter `H29`.

Maintains canonical reduced row-echelon bases (with optional user basis
coordinates), subspace lattice operations ([`sum`](#val-sum), [`meet`](#val-meet), [`complement`](#val-complement)),
quotients with first-class [`MathMap.hom`](../../algebra/sig/MATH_MAP.md#type-hom) projections, direct sums, duals,
`Hom` spaces, and bilinear inner-product spaces with Gram matrices,
orthogonal complements, and orthogonal bases.

**Equivalents** Magma V2.30 `H29` (`VectorSpace`, `KSpace`,
`VectorSpaceWithBasis`, `Dimension`, `Degree`, `Basis`, `BasisMatrix`,
`Coordinates`, [`sub`](../../../rational/sig/RATIONAL.md#val-op-minus), [`meet`](#val-meet), `Complement`, `quo`, `DirectSum`, `Dual`,
`Hom`, `InnerProduct`, `GramMatrix`, `OrthogonalComplement`,
`OrthogonalizeGram`).

## Contents

[Types](#types) &middot;
[Construction](#construction) &middot;
[Inspection and element operations](#inspection-and-element-operations) &middot;
[Subspaces, sums, intersections, complements, quotients, direct sums, duals, and Hom](#subspaces-sums-intersections-complements-quotients-direct-sums-duals-and-hom) &middot;
[Inner-product space operations](#inner-product-space-operations)

## Interface

<pre>
signature VEC_SPACE =
sig
  type 'a <a href="#type-t">t</a>
  type 'a <a href="#type-hom_space">hom_space</a> = {
    <a href="#fld-hom_space.domain">domain</a> : 'a t,
    <a href="#fld-hom_space.codomain">codomain</a> : 'a t,
    <a href="#fld-hom_space.space">space</a> : 'a t,
    <a href="#fld-hom_space.tomatrix">toMatrix</a> : 'a vector -&gt; 'a MatCtx.mat,
    <a href="#fld-hom_space.frommatrix">fromMatrix</a> : 'a MatCtx.mat -&gt; 'a vector,
    <a href="#fld-hom_space.tohom">toHom</a> : 'a vector -&gt; ('a vector, 'a vector) MathMap.hom,
    <a href="#fld-hom_space.fromhom">fromHom</a> : ('a vector -&gt; 'a vector) -&gt; 'a vector
  }
  val <a href="#val-fullspace">fullSpace</a> : 'a RingCtx.field_ctx * int -&gt; 'a t
  val <a href="#val-abstractspace">abstractSpace</a> : 'a RingCtx.field_ctx * int -&gt; 'a t
  val <a href="#val-zerospace">zeroSpace</a> : 'a RingCtx.field_ctx * int -&gt; 'a t
  val <a href="#val-fromgenerators">fromGenerators</a> : 'a RingCtx.field_ctx * int * 'a vector list -&gt; 'a t
  val <a href="#val-withbasis">withBasis</a> : 'a RingCtx.field_ctx * int * 'a vector list -&gt; 'a t
  val <a href="#val-innerproductspace">innerProductSpace</a> : 'a RingCtx.field_ctx * 'a MatCtx.mat -&gt; 'a t
  val <a href="#val-withinnerproduct">withInnerProduct</a> : 'a t * 'a MatCtx.mat -&gt; 'a t
  val <a href="#val-field">field</a> : 'a t -&gt; 'a RingCtx.field_ctx
  val <a href="#val-dimension">dimension</a> : 'a t -&gt; int
  val <a href="#val-degree">degree</a> : 'a t -&gt; int
  val <a href="#val-isabstract">isAbstract</a> : 'a t -&gt; bool
  val <a href="#val-basis">basis</a> : 'a t -&gt; 'a vector vector
  val <a href="#val-basismatrix">basisMatrix</a> : 'a t -&gt; 'a MatCtx.mat
  val <a href="#val-echelonbasis">echelonBasis</a> : 'a t -&gt; 'a vector vector
  val <a href="#val-pivots">pivots</a> : 'a t -&gt; int vector
  val <a href="#val-zero">zero</a> : 'a t -&gt; 'a vector
  val <a href="#val-equal">equal</a> : 'a t * 'a t -&gt; bool
  val <a href="#val-issubspace">isSubspace</a> : 'a t * 'a t -&gt; bool
  val <a href="#val-member">member</a> : 'a t * 'a vector -&gt; bool
  val <a href="#val-coordinatesopt">coordinatesOpt</a> : 'a t * 'a vector -&gt; 'a vector option
  val <a href="#val-coordinates">coordinates</a> : 'a t * 'a vector -&gt; 'a vector
  val <a href="#val-fromcoordinates">fromCoordinates</a> : 'a t * 'a vector -&gt; 'a vector
  val <a href="#val-subspace">subspace</a> : 'a t * 'a vector list -&gt; 'a t
  val <a href="#val-sum">sum</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-meet">meet</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-complement">complement</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-quotient">quotient</a> : 'a t * 'a t -&gt; {
    <a href="#fld-quotient.quot">quot</a> : 'a t,
    <a href="#fld-quotient.projection">projection</a> : ('a vector, 'a vector) MathMap.hom,
    <a href="#fld-quotient.lift">lift</a> : 'a vector -&gt; 'a vector
  }
  val <a href="#val-directsum">directSum</a> : 'a t * 'a t -&gt; {
    <a href="#fld-directsum.space">space</a> : 'a t,
    <a href="#fld-directsum.inj1">inj1</a> : ('a vector, 'a vector) MathMap.hom,
    <a href="#fld-directsum.inj2">inj2</a> : ('a vector, 'a vector) MathMap.hom,
    <a href="#fld-directsum.proj1">proj1</a> : ('a vector, 'a vector) MathMap.hom,
    <a href="#fld-directsum.proj2">proj2</a> : ('a vector, 'a vector) MathMap.hom
  }
  val <a href="#val-directsumlist">directSumList</a> : 'a RingCtx.field_ctx -&gt; 'a t list -&gt; {
    <a href="#fld-directsumlist.space">space</a> : 'a t,
    <a href="#fld-directsumlist.embeddings">embeddings</a> : ('a vector, 'a vector) MathMap.hom list,
    <a href="#fld-directsumlist.projections">projections</a> : ('a vector, 'a vector) MathMap.hom list
  }
  val <a href="#val-dual">dual</a> : 'a t -&gt; {
    <a href="#fld-dual.dual">dual</a> : 'a t,
    <a href="#fld-dual.eval">eval</a> : 'a vector * 'a vector -&gt; 'a,
    <a href="#fld-dual.annihilator">annihilator</a> : 'a t -&gt; 'a t
  }
  val <a href="#val-homspace">homSpace</a> : 'a t * 'a t -&gt; 'a hom_space
  val <a href="#val-innerproduct">innerProduct</a> : 'a t * 'a vector * 'a vector -&gt; 'a
  val <a href="#val-ambientform">ambientForm</a> : 'a t -&gt; 'a MatCtx.mat
  val <a href="#val-grammatrix">gramMatrix</a> : 'a t -&gt; 'a MatCtx.mat
  val <a href="#val-orthogonalcomplement">orthogonalComplement</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-orthogonalbasis">orthogonalBasis</a> : 'a t -&gt; 'a vector vector option
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type 'a t
```

Embedded or abstract finite-dimensional row-vector space over `'a RingCtx.field_ctx`.

### <a name="type-hom_space"></a>`hom_space`

```sml
type 'a hom_space = {
  domain : 'a t,
  codomain : 'a t,
  space : 'a t,
  toMatrix : 'a vector -> 'a MatCtx.mat,
  fromMatrix : 'a MatCtx.mat -> 'a vector,
  toHom : 'a vector -> ('a vector, 'a vector) MathMap.hom,
  fromHom : ('a vector -> 'a vector) -> 'a vector
}
```

Space of `K`\-linear homomorphisms `Hom_K(U, W)` with matrix and [`MathMap.hom`](../../algebra/sig/MATH_MAP.md#type-hom) adapters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hom_space.domain"></a>`domain` | `'a t` | Domain vector space `U`. |
| <a name="fld-hom_space.codomain"></a>`codomain` | `'a t` | Codomain vector space `W`. |
| <a name="fld-hom_space.space"></a>`space` | `'a t` | Vector space `K^(dim U * dim W)` of flattened matrices. |
| <a name="fld-hom_space.tomatrix"></a>`toMatrix` | `'a vector -> 'a MatCtx.mat` | Unflattens a vector of `space` into a `(dim U) x (dim W)` matrix. |
| <a name="fld-hom_space.frommatrix"></a>`fromMatrix` | `'a MatCtx.mat -> 'a vector` | Flattens a `(dim U) x (dim W)` basis-coordinate matrix into `space`. |
| <a name="fld-hom_space.tohom"></a>`toHom` | `'a vector -> ('a vector, 'a vector) MathMap.hom` | Lifts a vector of `space` into a `MathMap.hom` from `U` to `W`. |
| <a name="fld-hom_space.fromhom"></a>`fromHom` | `('a vector -> 'a vector) -> 'a vector` | Extracts the coordinates in `space` of a `K`\-linear function `U -> W`. |

## Construction

### <a name="val-fullspace"></a>`fullSpace`

```sml
val fullSpace : 'a RingCtx.field_ctx * int -> 'a t
```

`fullSpace (ctx, n)` constructs the full embedded row-vector space `K^n` over field `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0` or `Budget` if oversized.

**Equivalents** Magma V2.30 `KSpace`, `VectorSpace`.

### <a name="val-abstractspace"></a>`abstractSpace`

```sml
val abstractSpace : 'a RingCtx.field_ctx * int -> 'a t
```

`abstractSpace (ctx, d)` constructs an abstract `d`\-dimensional vector space over field `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d < 0` or `Budget` if oversized.

**Equivalents** Magma V2.30 `VectorSpace`.

### <a name="val-zerospace"></a>`zeroSpace`

```sml
val zeroSpace : 'a RingCtx.field_ctx * int -> 'a t
```

`zeroSpace (ctx, n)` constructs the zero subspace of `K^n` over field `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

### <a name="val-fromgenerators"></a>`fromGenerators`

```sml
val fromGenerators : 'a RingCtx.field_ctx * int * 'a vector list -> 'a t
```

`fromGenerators (ctx, n, gens)` constructs the embedded subspace of `K^n` spanned by `gens` with canonical RREF basis.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if any generator length differs from `n`.

**Equivalents** Magma V2.30 [`sub`](../../../rational/sig/RATIONAL.md#val-op-minus), `RowSpace`.

### <a name="val-withbasis"></a>`withBasis`

```sml
val withBasis : 'a RingCtx.field_ctx * int * 'a vector list -> 'a t
```

`withBasis (ctx, n, basisRows)` builds a space in `K^n` keeping user-specified linearly independent `basisRows` for coordinates.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` on wrong length or `Singular` if `basisRows` are linearly dependent.

**Equivalents** Magma V2.30 `VectorSpaceWithBasis`.

### <a name="val-innerproductspace"></a>`innerProductSpace`

```sml
val innerProductSpace : 'a RingCtx.field_ctx * 'a MatCtx.mat -> 'a t
```

`innerProductSpace (ctx, gram)` creates `K^n` equipped with ambient `n`\-by-`n` bilinear inner-product matrix `gram`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `gram` is non-square.

**Equivalents** Magma V2.30 `VectorSpace(K, n, F)`.

### <a name="val-withinnerproduct"></a>`withInnerProduct`

```sml
val withInnerProduct : 'a t * 'a MatCtx.mat -> 'a t
```

`withInnerProduct (v, gram)` attaches ambient `degree v`\-by-`degree v` inner-product matrix `gram` to `v`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `gram` is not `degree v` square.

## Inspection and element operations

### <a name="val-field"></a>`field`

```sml
val field : 'a t -> 'a RingCtx.field_ctx
```

`field v` returns the underlying [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx) of `v`.

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : 'a t -> int
```

`dimension v` returns `dim_K(v)`.

**Equivalents** Magma V2.30 `Dimension`.

### <a name="val-degree"></a>`degree`

```sml
val degree : 'a t -> int
```

`degree v` returns the ambient row-vector length `n` of `v`.

**Equivalents** Magma V2.30 `Degree`.

### <a name="val-isabstract"></a>`isAbstract`

```sml
val isAbstract : 'a t -> bool
```

`isAbstract v` returns `true` iff `v` was constructed as an abstract space.

### <a name="val-basis"></a>`basis`

```sml
val basis : 'a t -> 'a vector vector
```

`basis v` returns the active basis vectors of `v` (canonical RREF unless constructed via [`withBasis`](#val-withbasis)).

**Equivalents** Magma V2.30 `Basis`.

### <a name="val-basismatrix"></a>`basisMatrix`

```sml
val basisMatrix : 'a t -> 'a MatCtx.mat
```

`basisMatrix v` returns the `(dimension v)`\-by-`(degree v)` matrix whose rows are `basis v`.

**Equivalents** Magma V2.30 `BasisMatrix`.

### <a name="val-echelonbasis"></a>`echelonBasis`

```sml
val echelonBasis : 'a t -> 'a vector vector
```

`echelonBasis v` returns the canonical reduced row-echelon basis of `v`.

**Equivalents** Magma V2.30 `EchelonForm`.

### <a name="val-pivots"></a>`pivots`

```sml
val pivots : 'a t -> int vector
```

`pivots v` returns the strictly increasing pivot column indices of `echelonBasis v`.

### <a name="val-zero"></a>`zero`

```sml
val zero : 'a t -> 'a vector
```

`zero v` returns the zero vector of length `degree v`.

### <a name="val-equal"></a>`equal`

```sml
val equal : 'a t * 'a t -> bool
```

`equal (u, w)` returns `true` iff `u` and `w` represent the same subspace in the same ambient degree.

### <a name="val-issubspace"></a>`isSubspace`

```sml
val isSubspace : 'a t * 'a t -> bool
```

`isSubspace (u, v)` returns `true` iff `u` is contained in `v`.

**Equivalents** Magma V2.30 `subset`.

### <a name="val-member"></a>`member`

```sml
val member : 'a t * 'a vector -> bool
```

`member (v, x)` tests whether row vector `x` belongs to `v`.

**Equivalents** Magma V2.30 `in`.

### <a name="val-coordinatesopt"></a>`coordinatesOpt`

```sml
val coordinatesOpt : 'a t * 'a vector -> 'a vector option
```

`coordinatesOpt (v, x)` returns `SOME c` with `x = sum c_i * b_i` in `basis v`, or `NONE` if `x` is not in `v`.

**Equivalents** Magma V2.30 `Coordinates`.

### <a name="val-coordinates"></a>`coordinates`

```sml
val coordinates : 'a t * 'a vector -> 'a vector
```

`coordinates (v, x)` returns the coordinate vector of `x` relative to `basis v`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x` is not in `v`.

**Equivalents** Magma V2.30 `Coordinates`.

### <a name="val-fromcoordinates"></a>`fromCoordinates`

```sml
val fromCoordinates : 'a t * 'a vector -> 'a vector
```

`fromCoordinates (v, c)` forms the linear combination `sum c_i * b_i` of `basis v`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length c <> dimension v`.

## Subspaces, sums, intersections, complements, quotients, direct sums, duals, and Hom

### <a name="val-subspace"></a>`subspace`

```sml
val subspace : 'a t * 'a vector list -> 'a t
```

`subspace (v, gens)` forms the subspace of `v` spanned by `gens` (inheriting any inner product of `v`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any generator does not belong to `v`.

**Equivalents** Magma V2.30 [`sub`](../../../rational/sig/RATIONAL.md#val-op-minus).

### <a name="val-sum"></a>`sum`

```sml
val sum : 'a t * 'a t -> 'a t
```

`sum (u, w)` computes the subspace sum `u + w` inside their common ambient space.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or `RingMismatch` if incompatible.

**Equivalents** Magma V2.30 `+` on subspaces.

### <a name="val-meet"></a>`meet`

```sml
val meet : 'a t * 'a t -> 'a t
```

`meet (u, w)` computes the exact subspace intersection `u cap w`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or `RingMismatch` if incompatible.

**Equivalents** Magma V2.30 [`meet`](#val-meet).

### <a name="val-complement"></a>`complement`

```sml
val complement : 'a t * 'a t -> 'a t
```

`complement (v, u)` computes a complementary subspace `c` of `u` inside `v` (`u + c = v`, `u cap c = 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `u` is not a subspace of `v`.

**Equivalents** Magma V2.30 `Complement`.

### <a name="val-quotient"></a>`quotient`

```sml
val quotient : 'a t * 'a t -> {
  quot : 'a t,
  projection : ('a vector, 'a vector) MathMap.hom,
  lift : 'a vector -> 'a vector
}
```

`quotient (v, u)` computes `v / u` with canonical [`MathMap.hom`](../../algebra/sig/MATH_MAP.md#type-hom) projection and right-inverse section `lift`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `u` is not a subspace of `v`.

**Equivalents** Magma V2.30 `quo`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quotient.quot"></a>`quot` | `'a t` |  |
| <a name="fld-quotient.projection"></a>`projection` | `('a vector, 'a vector) MathMap.hom` |  |
| <a name="fld-quotient.lift"></a>`lift` | `'a vector -> 'a vector` |  |

### <a name="val-directsum"></a>`directSum`

```sml
val directSum : 'a t * 'a t -> {
  space : 'a t,
  inj1 : ('a vector, 'a vector) MathMap.hom,
  inj2 : ('a vector, 'a vector) MathMap.hom,
  proj1 : ('a vector, 'a vector) MathMap.hom,
  proj2 : ('a vector, 'a vector) MathMap.hom
}
```

`directSum (u, w)` forms the external direct sum `u (+) w` with canonical embeddings and projections.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if fields differ.

**Equivalents** Magma V2.30 `DirectSum`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-directsum.space"></a>`space` | `'a t` |  |
| <a name="fld-directsum.inj1"></a>`inj1` | `('a vector, 'a vector) MathMap.hom` |  |
| <a name="fld-directsum.inj2"></a>`inj2` | `('a vector, 'a vector) MathMap.hom` |  |
| <a name="fld-directsum.proj1"></a>`proj1` | `('a vector, 'a vector) MathMap.hom` |  |
| <a name="fld-directsum.proj2"></a>`proj2` | `('a vector, 'a vector) MathMap.hom` |  |

### <a name="val-directsumlist"></a>`directSumList`

```sml
val directSumList : 'a RingCtx.field_ctx -> 'a t list -> {
  space : 'a t,
  embeddings : ('a vector, 'a vector) MathMap.hom list,
  projections : ('a vector, 'a vector) MathMap.hom list
}
```

`directSumList ctx vs` forms the external direct sum of `vs` over `ctx` with canonical embeddings and projections.

**Equivalents** Magma V2.30 `DirectSum`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-directsumlist.space"></a>`space` | `'a t` |  |
| <a name="fld-directsumlist.embeddings"></a>`embeddings` | `('a vector, 'a vector) MathMap.hom list` |  |
| <a name="fld-directsumlist.projections"></a>`projections` | `('a vector, 'a vector) MathMap.hom list` |  |

### <a name="val-dual"></a>`dual`

```sml
val dual : 'a t -> {
  dual : 'a t,
  eval : 'a vector * 'a vector -> 'a,
  annihilator : 'a t -> 'a t
}
```

`dual v` constructs the dual space `V* = Hom_K(V, K)` with covector evaluation and subspace annihilator.

**Equivalents** Magma V2.30 `Dual`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dual.dual"></a>`dual` | `'a t` |  |
| <a name="fld-dual.eval"></a>`eval` | `'a vector * 'a vector -> 'a` |  |
| <a name="fld-dual.annihilator"></a>`annihilator` | `'a t -> 'a t` |  |

### <a name="val-homspace"></a>`homSpace`

```sml
val homSpace : 'a t * 'a t -> 'a hom_space
```

`homSpace (u, w)` constructs the homomorphism space `Hom_K(u, w)` with matrix and [`MathMap.hom`](../../algebra/sig/MATH_MAP.md#type-hom) conversions.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if fields differ.

**Equivalents** Magma V2.30 `Hom`.

## Inner-product space operations

### <a name="val-innerproduct"></a>`innerProduct`

```sml
val innerProduct : 'a t * 'a vector * 'a vector -> 'a
```

`innerProduct (v, x, y)` evaluates the bilinear inner product `x * F * y^T` of `x, y` in `v`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if lengths differ from `degree v`.

**Equivalents** Magma V2.30 `InnerProduct`.

### <a name="val-ambientform"></a>`ambientForm`

```sml
val ambientForm : 'a t -> 'a MatCtx.mat
```

`ambientForm v` returns the ambient `degree v`\-by-`degree v` bilinear form matrix (`I_n` by default).

### <a name="val-grammatrix"></a>`gramMatrix`

```sml
val gramMatrix : 'a t -> 'a MatCtx.mat
```

`gramMatrix v` returns the `(dimension v)`\-by-`(dimension v)` Gram matrix `B * F * B^T` of `basis v`.

**Equivalents** Magma V2.30 `GramMatrix`.

### <a name="val-orthogonalcomplement"></a>`orthogonalComplement`

```sml
val orthogonalComplement : 'a t * 'a t -> 'a t
```

`orthogonalComplement (v, u)` computes `{x in v : innerProduct (v, x, y) = 0 for all y in u}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or `RingMismatch` if incompatible.

**Equivalents** Magma V2.30 `OrthogonalComplement`.

### <a name="val-orthogonalbasis"></a>`orthogonalBasis`

```sml
val orthogonalBasis : 'a t -> 'a vector vector option
```

`orthogonalBasis v` computes an orthogonal basis of `v` for symmetric bilinear forms, or `NONE` if none exists.

In characteristic `2`, a symmetric bilinear form admits an orthogonal basis iff it is zero or non-alternating.
In characteristic `<> 2`, every symmetric bilinear form admits an orthogonal basis.

**Equivalents** Magma V2.30 `OrthogonalizeGram`.

---

<sub>Generated by runedoc from lib/math/linalg/vec\_space\_sig.sml; do not edit.</sub>

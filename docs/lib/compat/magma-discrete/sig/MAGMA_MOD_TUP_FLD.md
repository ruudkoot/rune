# signature MAGMA_MOD_TUP_FLD

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_MOD_TUP_FLD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 36 of 36 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_space\_mod\_sig.sml](../../../../../lib/compat/magma/discrete/magma_space_mod_sig.sml) |

## Synopsis

```sml
signature MAGMA_MOD_TUP_FLD
structure MagmaModTupFld :> MAGMA_MOD_TUP_FLD where type 'a space = 'a VecSpace.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaModTupFld`](../str/MagmaModTupFld.md) | Magma V2.30 typed compatibility facades for Vector Spaces (`H29`), Polar Spaces (`H30`), Modules over Rings (`H59`\-`H60`), Chain Complexes (`H62`), and Multilinear Tensor Spaces (`H63`). | [lib/compat/magma/discrete/magma\_space\_mod.sml](../../../../../lib/compat/magma/discrete/magma_space_mod.sml) |

Magma V2.30 Vector Spaces compatibility facade (`H29`).

**Equivalents** Magma V2.30 `H29` ([`VectorSpace`](#val-vectorspace), [`KSpace`](#val-kspace),
[`VectorSpaceWithBasis`](#val-vectorspacewithbasis), [`Dimension`](#val-dimension), [`Degree`](#val-degree), [`Basis`](#val-basis), [`BasisMatrix`](#val-basismatrix),
[`Coordinates`](#val-coordinates), [`sub`](../../../rational/sig/RATIONAL.md#val-op-minus), `meet`, [`Complement`](#val-complement), `quo`, [`DirectSum`](#val-directsum), [`Dual`](#val-dual),
[`Hom`](#val-hom), [`InnerProduct`](#val-innerproduct), [`GramMatrix`](#val-grammatrix), [`OrthogonalComplement`](#val-orthogonalcomplement),
[`OrthogonalizeGram`](#val-orthogonalizegram)).

## Interface

<pre>
signature MAGMA_MOD_TUP_FLD =
sig
  type 'a <a href="#type-space">space</a>
  type 'a <a href="#type-hom_space">hom_space</a> = 'a VecSpace.hom_space
  val <a href="#val-vectorspace">VectorSpace</a> : 'a RingCtx.field_ctx * int -&gt; 'a space
  val <a href="#val-kspace">KSpace</a> : 'a RingCtx.field_ctx * int -&gt; 'a space
  val <a href="#val-abstractvectorspace">AbstractVectorSpace</a> : 'a RingCtx.field_ctx * int -&gt; 'a space
  val <a href="#val-zerospace">ZeroSpace</a> : 'a RingCtx.field_ctx * int -&gt; 'a space
  val <a href="#val-subspacefromgenerators">SubspaceFromGenerators</a> : 'a RingCtx.field_ctx * int * 'a vector list -&gt; 'a space
  val <a href="#val-vectorspacewithbasis">VectorSpaceWithBasis</a> : 'a RingCtx.field_ctx * int * 'a vector list -&gt; 'a space
  val <a href="#val-innerproductspace">InnerProductSpace</a> : 'a RingCtx.field_ctx * 'a MatCtx.mat -&gt; 'a space
  val <a href="#val-withinnerproduct">WithInnerProduct</a> : 'a space * 'a MatCtx.mat -&gt; 'a space
  val <a href="#val-basefield">BaseField</a> : 'a space -&gt; 'a RingCtx.field_ctx
  val <a href="#val-dimension">Dimension</a> : 'a space -&gt; int
  val <a href="#val-degree">Degree</a> : 'a space -&gt; int
  val <a href="#val-basis">Basis</a> : 'a space -&gt; 'a vector vector
  val <a href="#val-basismatrix">BasisMatrix</a> : 'a space -&gt; 'a MatCtx.mat
  val <a href="#val-echelonform">EchelonForm</a> : 'a space -&gt; 'a vector vector
  val <a href="#val-zero">Zero</a> : 'a space -&gt; 'a vector
  val <a href="#val-equal">Equal</a> : 'a space * 'a space -&gt; bool
  val <a href="#val-issubspace">IsSubspace</a> : 'a space * 'a space -&gt; bool
  val <a href="#val-member">Member</a> : 'a space * 'a vector -&gt; bool
  val <a href="#val-coordinates">Coordinates</a> : 'a space * 'a vector -&gt; 'a vector
  val <a href="#val-coordinatesopt">CoordinatesOpt</a> : 'a space * 'a vector -&gt; 'a vector option
  val <a href="#val-fromcoordinates">FromCoordinates</a> : 'a space * 'a vector -&gt; 'a vector
  val <a href="#val-subspace">Subspace</a> : 'a space * 'a vector list -&gt; 'a space
  val <a href="#val-sum">Sum</a> : 'a space * 'a space -&gt; 'a space
  val <a href="#val-meet">Meet</a> : 'a space * 'a space -&gt; 'a space
  val <a href="#val-complement">Complement</a> : 'a space * 'a space -&gt; 'a space
  val <a href="#val-quotient">Quotient</a> : 'a space * 'a space -&gt; {
    <a href="#fld-quotient.quot">quot</a> : 'a space,
    <a href="#fld-quotient.projection">projection</a> : ('a vector, 'a vector) MathMap.hom,
    <a href="#fld-quotient.lift">lift</a> : 'a vector -&gt; 'a vector
  }
  val <a href="#val-directsum">DirectSum</a> : 'a space * 'a space -&gt; {
    <a href="#fld-directsum.space">space</a> : 'a space,
    <a href="#fld-directsum.inj1">inj1</a> : ('a vector, 'a vector) MathMap.hom,
    <a href="#fld-directsum.inj2">inj2</a> : ('a vector, 'a vector) MathMap.hom,
    <a href="#fld-directsum.proj1">proj1</a> : ('a vector, 'a vector) MathMap.hom,
    <a href="#fld-directsum.proj2">proj2</a> : ('a vector, 'a vector) MathMap.hom
  }
  val <a href="#val-directsumlist">DirectSumList</a> : 'a RingCtx.field_ctx -&gt; 'a space list -&gt; {
    <a href="#fld-directsumlist.space">space</a> : 'a space,
    <a href="#fld-directsumlist.embeddings">embeddings</a> : ('a vector, 'a vector) MathMap.hom list,
    <a href="#fld-directsumlist.projections">projections</a> : ('a vector, 'a vector) MathMap.hom list
  }
  val <a href="#val-dual">Dual</a> : 'a space -&gt; {
    <a href="#fld-dual.dual">dual</a> : 'a space,
    <a href="#fld-dual.eval">eval</a> : 'a vector * 'a vector -&gt; 'a,
    <a href="#fld-dual.annihilator">annihilator</a> : 'a space -&gt; 'a space
  }
  val <a href="#val-hom">Hom</a> : 'a space * 'a space -&gt; 'a hom_space
  val <a href="#val-innerproduct">InnerProduct</a> : 'a space * 'a vector * 'a vector -&gt; 'a
  val <a href="#val-grammatrix">GramMatrix</a> : 'a space -&gt; 'a MatCtx.mat
  val <a href="#val-orthogonalcomplement">OrthogonalComplement</a> : 'a space * 'a space -&gt; 'a space
  val <a href="#val-orthogonalizegram">OrthogonalizeGram</a> : 'a space -&gt; 'a vector vector option
end
</pre>

### <a name="type-space"></a>`space`

```sml
type 'a space
```

Vector space handle (`'a VecSpace.t`, refined via `where type`).

### <a name="type-hom_space"></a>`hom_space`

```sml
type 'a hom_space = 'a VecSpace.hom_space
```

Homomorphism space descriptor (`'a VecSpace.hom_space`).

### <a name="val-vectorspace"></a>`VectorSpace`

```sml
val VectorSpace : 'a RingCtx.field_ctx * int -> 'a space
```

`VectorSpace (ctx, n)` constructs the full embedded row-vector space `K^n`.

### <a name="val-kspace"></a>`KSpace`

```sml
val KSpace : 'a RingCtx.field_ctx * int -> 'a space
```

`KSpace (ctx, n)` constructs the full embedded row-vector space `K^n` (alias for [`VectorSpace`](#val-vectorspace)).

### <a name="val-abstractvectorspace"></a>`AbstractVectorSpace`

```sml
val AbstractVectorSpace : 'a RingCtx.field_ctx * int -> 'a space
```

`AbstractVectorSpace (ctx, d)` constructs an abstract `d`\-dimensional vector space over `ctx`.

### <a name="val-zerospace"></a>`ZeroSpace`

```sml
val ZeroSpace : 'a RingCtx.field_ctx * int -> 'a space
```

`ZeroSpace (ctx, n)` constructs the zero subspace of `K^n`.

### <a name="val-subspacefromgenerators"></a>`SubspaceFromGenerators`

```sml
val SubspaceFromGenerators : 'a RingCtx.field_ctx * int * 'a vector list -> 'a space
```

`SubspaceFromGenerators (ctx, n, gens)` constructs the subspace of `K^n` spanned by `gens`.

### <a name="val-vectorspacewithbasis"></a>`VectorSpaceWithBasis`

```sml
val VectorSpaceWithBasis : 'a RingCtx.field_ctx * int * 'a vector list -> 'a space
```

`VectorSpaceWithBasis (ctx, n, basisRows)` constructs a space retaining user basis `basisRows`.

### <a name="val-innerproductspace"></a>`InnerProductSpace`

```sml
val InnerProductSpace : 'a RingCtx.field_ctx * 'a MatCtx.mat -> 'a space
```

`InnerProductSpace (ctx, gram)` creates `K^n` equipped with ambient bilinear form `gram`.

### <a name="val-withinnerproduct"></a>`WithInnerProduct`

```sml
val WithInnerProduct : 'a space * 'a MatCtx.mat -> 'a space
```

`WithInnerProduct (v, gram)` attaches ambient bilinear form `gram` to `v`.

### <a name="val-basefield"></a>`BaseField`

```sml
val BaseField : 'a space -> 'a RingCtx.field_ctx
```

`BaseField v` returns the underlying [`RingCtx.field_ctx`](../../../math/algebra/sig/RING_CTX.md#type-field_ctx) of `v`.

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : 'a space -> int
```

`Dimension v` returns `dim_K(v)`.

### <a name="val-degree"></a>`Degree`

```sml
val Degree : 'a space -> int
```

`Degree v` returns the ambient length `n` of `v`.

### <a name="val-basis"></a>`Basis`

```sml
val Basis : 'a space -> 'a vector vector
```

`Basis v` returns the active basis vectors of `v`.

### <a name="val-basismatrix"></a>`BasisMatrix`

```sml
val BasisMatrix : 'a space -> 'a MatCtx.mat
```

`BasisMatrix v` returns the row-basis matrix of `v`.

### <a name="val-echelonform"></a>`EchelonForm`

```sml
val EchelonForm : 'a space -> 'a vector vector
```

`EchelonForm v` returns the canonical RREF basis vectors of `v`.

### <a name="val-zero"></a>`Zero`

```sml
val Zero : 'a space -> 'a vector
```

`Zero v` returns the zero vector in `v`.

### <a name="val-equal"></a>`Equal`

```sml
val Equal : 'a space * 'a space -> bool
```

`Equal (u, w)` tests exact equality of subspaces `u` and `w`.

### <a name="val-issubspace"></a>`IsSubspace`

```sml
val IsSubspace : 'a space * 'a space -> bool
```

`IsSubspace (u, v)` returns `true` iff `u` is contained in `v`.

### <a name="val-member"></a>`Member`

```sml
val Member : 'a space * 'a vector -> bool
```

`Member (v, x)` tests whether `x` belongs to `v`.

### <a name="val-coordinates"></a>`Coordinates`

```sml
val Coordinates : 'a space * 'a vector -> 'a vector
```

`Coordinates (v, x)` returns coordinates of `x` in `Basis v`.

### <a name="val-coordinatesopt"></a>`CoordinatesOpt`

```sml
val CoordinatesOpt : 'a space * 'a vector -> 'a vector option
```

`CoordinatesOpt (v, x)` returns `SOME c` if `x` lies in `v`, else `NONE`.

### <a name="val-fromcoordinates"></a>`FromCoordinates`

```sml
val FromCoordinates : 'a space * 'a vector -> 'a vector
```

`FromCoordinates (v, c)` reconstructs `sum c_i * b_i` from coordinates `c`.

### <a name="val-subspace"></a>`Subspace`

```sml
val Subspace : 'a space * 'a vector list -> 'a space
```

`Subspace (v, gens)` forms the subspace of `v` spanned by `gens`.

### <a name="val-sum"></a>`Sum`

```sml
val Sum : 'a space * 'a space -> 'a space
```

`Sum (u, w)` computes the subspace sum `u + w`.

### <a name="val-meet"></a>`Meet`

```sml
val Meet : 'a space * 'a space -> 'a space
```

`Meet (u, w)` computes the exact subspace intersection `u cap w`.

### <a name="val-complement"></a>`Complement`

```sml
val Complement : 'a space * 'a space -> 'a space
```

`Complement (v, u)` computes a complementary subspace of `u` inside `v`.

### <a name="val-quotient"></a>`Quotient`

```sml
val Quotient : 'a space * 'a space -> {
  quot : 'a space,
  projection : ('a vector, 'a vector) MathMap.hom,
  lift : 'a vector -> 'a vector
}
```

`Quotient (v, u)` returns `v / u` with canonical projection and section lift.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quotient.quot"></a>`quot` | `'a space` |  |
| <a name="fld-quotient.projection"></a>`projection` | `('a vector, 'a vector) MathMap.hom` |  |
| <a name="fld-quotient.lift"></a>`lift` | `'a vector -> 'a vector` |  |

### <a name="val-directsum"></a>`DirectSum`

```sml
val DirectSum : 'a space * 'a space -> {
  space : 'a space,
  inj1 : ('a vector, 'a vector) MathMap.hom,
  inj2 : ('a vector, 'a vector) MathMap.hom,
  proj1 : ('a vector, 'a vector) MathMap.hom,
  proj2 : ('a vector, 'a vector) MathMap.hom
}
```

`DirectSum (u, w)` forms the external direct sum `u (+) w`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-directsum.space"></a>`space` | `'a space` |  |
| <a name="fld-directsum.inj1"></a>`inj1` | `('a vector, 'a vector) MathMap.hom` |  |
| <a name="fld-directsum.inj2"></a>`inj2` | `('a vector, 'a vector) MathMap.hom` |  |
| <a name="fld-directsum.proj1"></a>`proj1` | `('a vector, 'a vector) MathMap.hom` |  |
| <a name="fld-directsum.proj2"></a>`proj2` | `('a vector, 'a vector) MathMap.hom` |  |

### <a name="val-directsumlist"></a>`DirectSumList`

```sml
val DirectSumList : 'a RingCtx.field_ctx -> 'a space list -> {
  space : 'a space,
  embeddings : ('a vector, 'a vector) MathMap.hom list,
  projections : ('a vector, 'a vector) MathMap.hom list
}
```

`DirectSumList ctx vs` forms the external direct sum of `vs` over `ctx`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-directsumlist.space"></a>`space` | `'a space` |  |
| <a name="fld-directsumlist.embeddings"></a>`embeddings` | `('a vector, 'a vector) MathMap.hom list` |  |
| <a name="fld-directsumlist.projections"></a>`projections` | `('a vector, 'a vector) MathMap.hom list` |  |

### <a name="val-dual"></a>`Dual`

```sml
val Dual : 'a space -> {
  dual : 'a space,
  eval : 'a vector * 'a vector -> 'a,
  annihilator : 'a space -> 'a space
}
```

`Dual v` constructs the dual space `V*` with evaluation and annihilator maps.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dual.dual"></a>`dual` | `'a space` |  |
| <a name="fld-dual.eval"></a>`eval` | `'a vector * 'a vector -> 'a` |  |
| <a name="fld-dual.annihilator"></a>`annihilator` | `'a space -> 'a space` |  |

### <a name="val-hom"></a>`Hom`

```sml
val Hom : 'a space * 'a space -> 'a hom_space
```

`Hom (u, w)` constructs the homomorphism space `Hom_K(u, w)`.

### <a name="val-innerproduct"></a>`InnerProduct`

```sml
val InnerProduct : 'a space * 'a vector * 'a vector -> 'a
```

`InnerProduct (v, x, y)` evaluates the inner product of `x` and `y` in `v`.

### <a name="val-grammatrix"></a>`GramMatrix`

```sml
val GramMatrix : 'a space -> 'a MatCtx.mat
```

`GramMatrix v` returns the Gram matrix of `Basis v`.

### <a name="val-orthogonalcomplement"></a>`OrthogonalComplement`

```sml
val OrthogonalComplement : 'a space * 'a space -> 'a space
```

`OrthogonalComplement (v, u)` computes `{x in v : <x, u> = 0}`.

### <a name="val-orthogonalizegram"></a>`OrthogonalizeGram`

```sml
val OrthogonalizeGram : 'a space -> 'a vector vector option
```

`OrthogonalizeGram v` computes an orthogonal basis of symmetric bilinear space `v`, or `NONE`.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_space\_mod\_sig.sml; do not edit.</sub>

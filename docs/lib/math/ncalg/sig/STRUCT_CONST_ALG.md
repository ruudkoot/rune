# signature STRUCT_CONST_ALG

[Non-Commutative &amp; Finite-Dimensional Algebras](../README.md) &rsaquo; Mathematics &rsaquo; **STRUCT_CONST_ALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 47 of 47 entries documented |
| Tests | not listed |
| Source | [lib/math/ncalg/struct\_const\_alg\_sig.sml](../../../../../lib/math/ncalg/struct_const_alg_sig.sml) |

## Synopsis

```sml
signature STRUCT_CONST_ALG
structure StructConstAlg :> STRUCT_CONST_ALG where type 'k gen_alg = 'k GenAlg.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`StructConstAlg`](../str/StructConstAlg.md) |  | [lib/math/ncalg/struct\_const\_alg.sml](../../../../../lib/math/ncalg/struct_const_alg.sml) |

Structure-constant algebras (`H89`) over arbitrary runtime fields
`'k RingCtx.field_ctx` with dense or sparse multiplication tables.

Provides associativity, commutativity, Lie, Jordan, alternative, nilpotency,
and solvability checks, change of basis, Peirce decompositions with respect
to idempotents, direct-sum splitting, homomorphisms, and regular polynomials.

**Equivalents** Magma V2.30 `H89` (`Structure Constant Algebras`),
`Algebra<K, n | Q>`, `IsAssociative`, `IsCommutative`, `IsLie`, `IsJordan`,
`ChangeBasis`, `PeirceDecomposition`, `DirectSumDecomposition`, `hom`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Arithmetic and regular polynomials](#arithmetic-and-regular-polynomials) &middot;
[Structural checks](#structural-checks) &middot;
[Basis change, Peirce decomposition, direct-sum splitting, and homomorphisms](#basis-change-peirce-decomposition-direct-sum-splitting-and-homomorphisms)

## Interface

<pre>
signature STRUCT_CONST_ALG =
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
  type 'k <a href="#type-gen_alg">gen_alg</a>
  datatype <a href="#type-rep_kind">rep_kind</a> =
      <a href="#con-densetable">DenseTable</a>
    | <a href="#con-sparsetable">SparseTable</a>
  type 'k <a href="#type-sparse_entry">sparse_entry</a> = int * int * int * 'k
  type 'k <a href="#type-t">t</a>
  type 'k <a href="#type-elt">elt</a> = 'k vector
  type 'k <a href="#type-peirce_decomp">peirce_decomp</a> = {
    <a href="#fld-peirce_decomp.idempotent">idempotent</a> : 'k elt,
    <a href="#fld-peirce_decomp.a00">a00</a> : 'k VecSpace.t,
    <a href="#fld-peirce_decomp.a01">a01</a> : 'k VecSpace.t,
    <a href="#fld-peirce_decomp.a10">a10</a> : 'k VecSpace.t,
    <a href="#fld-peirce_decomp.a11">a11</a> : 'k VecSpace.t,
    <a href="#fld-peirce_decomp.iscomplete">isComplete</a> : bool
  }
  val <a href="#val-fromdense">fromDense</a> : budget -&gt; 'k RingCtx.field_ctx * 'k vector vector vector -&gt; 'k t
  val <a href="#val-fromsparse">fromSparse</a> : budget -&gt; 'k RingCtx.field_ctx * int * 'k sparse_entry list -&gt; 'k t
  val <a href="#val-fromtabulate">fromTabulate</a> : budget -&gt; 'k RingCtx.field_ctx * int * (int * int -&gt; 'k vector) -&gt; 'k t
  val <a href="#val-fromgenalg">fromGenAlg</a> : 'k gen_alg -&gt; 'k t
  val <a href="#val-togenalg">toGenAlg</a> : 'k t -&gt; 'k gen_alg
  val <a href="#val-field">field</a> : 'k t -&gt; 'k RingCtx.field_ctx
  val <a href="#val-dim">dim</a> : 'k t -&gt; int
  val <a href="#val-repkind">repKind</a> : 'k t -&gt; rep_kind
  val <a href="#val-todensetable">toDenseTable</a> : 'k t -&gt; 'k vector vector vector
  val <a href="#val-tosparseentries">toSparseEntries</a> : 'k t -&gt; 'k sparse_entry list
  val <a href="#val-zero">zero</a> : 'k t -&gt; 'k elt
  val <a href="#val-oneopt">oneOpt</a> : 'k t -&gt; 'k elt option
  val <a href="#val-basiselt">basisElt</a> : 'k t * int -&gt; 'k elt
  val <a href="#val-add">add</a> : 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-sub">sub</a> : 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-neg">neg</a> : 'k t * 'k elt -&gt; 'k elt
  val <a href="#val-scale">scale</a> : 'k t * 'k * 'k elt -&gt; 'k elt
  val <a href="#val-mul">mul</a> : 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-pow">pow</a> : 'k t * 'k elt * int -&gt; 'k elt
  val <a href="#val-leftmulmatrix">leftMulMatrix</a> : 'k t * 'k elt -&gt; 'k MatCtx.mat
  val <a href="#val-rightmulmatrix">rightMulMatrix</a> : 'k t * 'k elt -&gt; 'k MatCtx.mat
  val <a href="#val-traceform">traceForm</a> : 'k t -&gt; 'k MatCtx.mat
  val <a href="#val-charpoly">charPoly</a> : 'k t * 'k elt -&gt; 'k PolyCtx.poly
  val <a href="#val-minpoly">minPoly</a> : 'k t * 'k elt -&gt; 'k PolyCtx.poly
  val <a href="#val-isassociative">isAssociative</a> : 'k t -&gt; bool
  val <a href="#val-iscommutative">isCommutative</a> : 'k t -&gt; bool
  val <a href="#val-isanticommutative">isAnticommutative</a> : 'k t -&gt; bool
  val <a href="#val-islie">isLie</a> : 'k t -&gt; bool
  val <a href="#val-isjordan">isJordan</a> : 'k t -&gt; bool
  val <a href="#val-isalternative">isAlternative</a> : 'k t -&gt; bool
  val <a href="#val-isunital">isUnital</a> : 'k t -&gt; bool
  val <a href="#val-isnilpotent">isNilpotent</a> : 'k t -&gt; bool
  val <a href="#val-issolvable">isSolvable</a> : 'k t -&gt; bool
  val <a href="#val-changebasis">changeBasis</a> : 'k t * 'k MatCtx.mat -&gt; 'k t
  val <a href="#val-peircedecomposition">peirceDecomposition</a> : 'k t * 'k elt -&gt; 'k peirce_decomp
  val <a href="#val-directsum">directSum</a> : 'k t * 'k t -&gt; 'k t
  val <a href="#val-directsumdecomposition">directSumDecomposition</a> :
      ('k PolyCtx.poly -&gt; ('k PolyCtx.poly * int) list) -&gt; 'k t
      -&gt; {<a href="#fld-directsumdecomposition.summands">summands</a> : 'k t list, <a href="#fld-directsumdecomposition.basismatrices">basisMatrices</a> : 'k MatCtx.mat list}
  val <a href="#val-isalgebrahom">isAlgebraHom</a> : 'k t * 'k t * 'k MatCtx.mat -&gt; bool
  val <a href="#val-homfromimages">homFromImages</a> : 'k t * 'k t * 'k elt list -&gt; ('k elt, 'k elt) MathMap.hom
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

### <a name="type-gen_alg"></a>`gen_alg`

```sml
type 'k gen_alg
```

General algebra handle ([`GEN_ALG.t`](../sig/GEN_ALG.md#type-t), refined via `where type`).

### <a name="type-rep_kind"></a>`rep_kind`

```sml
datatype rep_kind =
    DenseTable
  | SparseTable
```

Storage representation for structure constants.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-densetable"></a>`DenseTable` |  | Full 3D table `c[i][j][k]` for `e_i * e_j = sum_k c[i][j][k] e_k`. |
| <a name="con-sparsetable"></a>`SparseTable` |  | Sparse non-zero structure constants `(i, j, k, c_{ij}^k)`. |

### <a name="type-sparse_entry"></a>`sparse_entry`

```sml
type 'k sparse_entry = int * int * int * 'k
```

Single nonzero structure constant `(i, j, k, c)` representing `c * e_k` in `e_i * e_j`.

### <a name="type-t"></a>`t`

```sml
type 'k t
```

Structure-constant algebra over `'k RingCtx.field_ctx`.

### <a name="type-elt"></a>`elt`

```sml
type 'k elt = 'k vector
```

Element coordinate row vector of length [`dim`](#val-dim).

### <a name="type-peirce_decomp"></a>`peirce_decomp`

```sml
type 'k peirce_decomp = {
  idempotent : 'k elt,
  a00 : 'k VecSpace.t,
  a01 : 'k VecSpace.t,
  a10 : 'k VecSpace.t,
  a11 : 'k VecSpace.t,
  isComplete : bool
}
```

Peirce decomposition `A = A_00 (+) A_01 (+) A_10 (+) A_11` relative to an idempotent `e`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-peirce_decomp.idempotent"></a>`idempotent` | `'k elt` | Validated idempotent `e * e = e`. |
| <a name="fld-peirce_decomp.a00"></a>`a00` | `'k VecSpace.t` | `{x : e * x = 0 and x * e = 0}`. |
| <a name="fld-peirce_decomp.a01"></a>`a01` | `'k VecSpace.t` | `{x : e * x = 0 and x * e = x}`. |
| <a name="fld-peirce_decomp.a10"></a>`a10` | `'k VecSpace.t` | `{x : e * x = x and x * e = 0}`. |
| <a name="fld-peirce_decomp.a11"></a>`a11` | `'k VecSpace.t` | `{x : e * x = x and x * e = x}`. |
| <a name="fld-peirce_decomp.iscomplete"></a>`isComplete` | `bool` | `true` iff `dim(a00) + dim(a01) + dim(a10) + dim(a11) = dim A`. |

## Construction and inspection

### <a name="val-fromdense"></a>`fromDense`

```sml
val fromDense : budget -> 'k RingCtx.field_ctx * 'k vector vector vector -> 'k t
```

`fromDense bdg (ctx, table)` builds a dense structure-constant algebra with `e_i * e_j = table[i][j]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget` on malformed tables.

**Equivalents** Magma V2.30 `Algebra`.

### <a name="val-fromsparse"></a>`fromSparse`

```sml
val fromSparse : budget -> 'k RingCtx.field_ctx * int * 'k sparse_entry list -> 'k t
```

`fromSparse bdg (ctx, dim, entries)` builds a sparse structure-constant algebra summing duplicate `(i, j, k)` entries.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` on out-of-range indices or oversized `dim`.

**Equivalents** Magma V2.30 `Algebra` (sparse representation).

### <a name="val-fromtabulate"></a>`fromTabulate`

```sml
val fromTabulate : budget -> 'k RingCtx.field_ctx * int * (int * int -> 'k vector) -> 'k t
```

`fromTabulate bdg (ctx, dim, mulBasis)` builds a structure-constant algebra with `e_i * e_j = mulBasis (i, j)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

### <a name="val-fromgenalg"></a>`fromGenAlg`

```sml
val fromGenAlg : 'k gen_alg -> 'k t
```

`fromGenAlg alg` converts a [`GEN_ALG.t`](../sig/GEN_ALG.md#type-t) into a structure-constant algebra.

### <a name="val-togenalg"></a>`toGenAlg`

```sml
val toGenAlg : 'k t -> 'k gen_alg
```

`toGenAlg alg` exposes `alg` as a [`GEN_ALG.t`](../sig/GEN_ALG.md#type-t).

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

### <a name="val-repkind"></a>`repKind`

```sml
val repKind : 'k t -> rep_kind
```

`repKind alg` returns [`DenseTable`](#con-densetable) or [`SparseTable`](#con-sparsetable).

### <a name="val-todensetable"></a>`toDenseTable`

```sml
val toDenseTable : 'k t -> 'k vector vector vector
```

`toDenseTable alg` materializes the full `d x d x d` multiplication table of `alg`.

### <a name="val-tosparseentries"></a>`toSparseEntries`

```sml
val toSparseEntries : 'k t -> 'k sparse_entry list
```

`toSparseEntries alg` returns all nonzero structure constants `(i, j, k, c)` in canonical sorted order.

### <a name="val-zero"></a>`zero`

```sml
val zero : 'k t -> 'k elt
```

`zero alg` returns the zero element of `alg`.

### <a name="val-oneopt"></a>`oneOpt`

```sml
val oneOpt : 'k t -> 'k elt option
```

`oneOpt alg` returns `SOME 1` if `alg` has a two-sided identity, else `NONE`.

### <a name="val-basiselt"></a>`basisElt`

```sml
val basisElt : 'k t * int -> 'k elt
```

`basisElt (alg, i)` returns the `i`\-th standard basis element `e_i` (`0 <= i < dim alg`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `i` is out of range.

## Arithmetic and regular polynomials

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
val pow : 'k t * 'k elt * int -> 'k elt
```

`pow (alg, x, n)` computes right-associated power `x^n` (`n >= 1`, or `n = 0` when unital).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0` or if `n = 0` in a non-unital algebra.

### <a name="val-leftmulmatrix"></a>`leftMulMatrix`

```sml
val leftMulMatrix : 'k t * 'k elt -> 'k MatCtx.mat
```

`leftMulMatrix (alg, x)` returns `L_x` satisfying `v * L_x = x * v`.

### <a name="val-rightmulmatrix"></a>`rightMulMatrix`

```sml
val rightMulMatrix : 'k t * 'k elt -> 'k MatCtx.mat
```

`rightMulMatrix (alg, x)` returns `R_x` satisfying `v * R_x = v * x`.

### <a name="val-traceform"></a>`traceForm`

```sml
val traceForm : 'k t -> 'k MatCtx.mat
```

`traceForm alg` returns the Gram matrix `T_{ij} = tr(R_{e_i} * R_{e_j})` of the right-regular trace form.

### <a name="val-charpoly"></a>`charPoly`

```sml
val charPoly : 'k t * 'k elt -> 'k PolyCtx.poly
```

`charPoly (alg, x)` returns the characteristic polynomial of `rightMulMatrix (alg, x)` over `field alg`.

**Equivalents** Magma V2.30 `CharacteristicPolynomial`.

### <a name="val-minpoly"></a>`minPoly`

```sml
val minPoly : 'k t * 'k elt -> 'k PolyCtx.poly
```

`minPoly (alg, x)` returns the minimal polynomial of `rightMulMatrix (alg, x)` over `field alg`.

**Equivalents** Magma V2.30 `MinimalPolynomial`.

## Structural checks

### <a name="val-isassociative"></a>`isAssociative`

```sml
val isAssociative : 'k t -> bool
```

`isAssociative alg` checks whether `alg` is associative.

**Equivalents** Magma V2.30 `IsAssociative`.

### <a name="val-iscommutative"></a>`isCommutative`

```sml
val isCommutative : 'k t -> bool
```

`isCommutative alg` checks whether `alg` is commutative.

**Equivalents** Magma V2.30 `IsCommutative`.

### <a name="val-isanticommutative"></a>`isAnticommutative`

```sml
val isAnticommutative : 'k t -> bool
```

`isAnticommutative alg` checks `e_i * e_i = 0` and `e_i * e_j + e_j * e_i = 0`.

### <a name="val-islie"></a>`isLie`

```sml
val isLie : 'k t -> bool
```

`isLie alg` checks anticommutativity and the Jacobi identity.

**Equivalents** Magma V2.30 `IsLie`.

### <a name="val-isjordan"></a>`isJordan`

```sml
val isJordan : 'k t -> bool
```

`isJordan alg` checks commutativity and the Jordan identity `(x^2 * y) * x = x^2 * (y * x)`.

**Equivalents** Magma V2.30 `IsJordan`.

### <a name="val-isalternative"></a>`isAlternative`

```sml
val isAlternative : 'k t -> bool
```

`isAlternative alg` checks both left and right alternative laws.

### <a name="val-isunital"></a>`isUnital`

```sml
val isUnital : 'k t -> bool
```

`isUnital alg` checks whether `alg` has a two-sided multiplicative unit.

### <a name="val-isnilpotent"></a>`isNilpotent`

```sml
val isNilpotent : 'k t -> bool
```

`isNilpotent alg` checks whether the descending power series `A^1 >= A^2 >= ...` reaches zero.

**Equivalents** Magma V2.30 `IsNilpotent`.

### <a name="val-issolvable"></a>`isSolvable`

```sml
val isSolvable : 'k t -> bool
```

`isSolvable alg` checks whether the derived power series `A^(0) >= A^(1) >= ...` reaches zero.

**Equivalents** Magma V2.30 `IsSolvable`.

## Basis change, Peirce decomposition, direct-sum splitting, and homomorphisms

### <a name="val-changebasis"></a>`changeBasis`

```sml
val changeBasis : 'k t * 'k MatCtx.mat -> 'k t
```

`changeBasis (alg, basisMat)` rewrites `alg` in the new basis given by rows of invertible `basisMat`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or `Singular` if `basisMat` is not square invertible.

**Equivalents** Magma V2.30 `ChangeBasis`.

### <a name="val-peircedecomposition"></a>`peirceDecomposition`

```sml
val peirceDecomposition : 'k t * 'k elt -> 'k peirce_decomp
```

`peirceDecomposition (alg, e)` computes the four Peirce subspaces of `alg` for idempotent `e`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `e * e <> e`.

**Equivalents** Magma V2.30 `PeirceDecomposition`.

### <a name="val-directsum"></a>`directSum`

```sml
val directSum : 'k t * 'k t -> 'k t
```

`directSum (a1, a2)` builds the direct sum `a1 (+) a2`.

### <a name="val-directsumdecomposition"></a>`directSumDecomposition`

```sml
val directSumDecomposition :
    ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list) -> 'k t
    -> {summands : 'k t list, basisMatrices : 'k MatCtx.mat list}
```

`directSumDecomposition factorPoly alg` decomposes `alg` into indecomposable direct-sum ideals via central idempotents.

**Equivalents** Magma V2.30 `DirectSumDecomposition`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-directsumdecomposition.summands"></a>`summands` | `'k t list` |  |
| <a name="fld-directsumdecomposition.basismatrices"></a>`basisMatrices` | `'k MatCtx.mat list` |  |

### <a name="val-isalgebrahom"></a>`isAlgebraHom`

```sml
val isAlgebraHom : 'k t * 'k t * 'k MatCtx.mat -> bool
```

`isAlgebraHom (src, dst, mat)` checks whether row-action matrix `mat` defines an algebra homomorphism `src -> dst`.

### <a name="val-homfromimages"></a>`homFromImages`

```sml
val homFromImages : 'k t * 'k t * 'k elt list -> ('k elt, 'k elt) MathMap.hom
```

`homFromImages (src, dst, images)` validates and builds a [`MathMap.hom`](../../algebra/sig/MATH_MAP.md#type-hom) sending basis `e_i` to `images[i]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `images` does not define a homomorphism.

**Equivalents** Magma V2.30 `hom`.

### <a name="val-algebractx"></a>`algebraCtx`

```sml
val algebraCtx : 'k t -> ('k, 'k elt) RingCtx.algebra_ctx
```

`algebraCtx alg` exposes `alg` as a first-class [`RingCtx.algebra_ctx`](../../algebra/sig/RING_CTX.md#type-algebra_ctx).

---

<sub>Generated by runedoc from lib/math/ncalg/struct\_const\_alg\_sig.sml; do not edit.</sub>

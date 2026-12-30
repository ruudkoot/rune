# signature MAGMA_LAT

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_LAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 68 of 68 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_lat\_quad\_sig.sml](../../../../../lib/compat/magma/discrete/magma_lat_quad_sig.sml) |

## Synopsis

```sml
signature MAGMA_LAT
structure MagmaLat :> MAGMA_LAT where type lat = LatticeExt.t and type isom_data = Lattice.isom_data
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaLat`](../str/MagmaLat.md) | Magma V2.30 typed compatibility facades for Lattices (`H31`), Lattices over Number Fields (`H32`), Lattices with Group Action (`H33`), Quadratic Forms (`H34`), and Binary Quadratic Forms (`H35`). | [lib/compat/magma/discrete/magma\_lat\_quad.sml](../../../../../lib/compat/magma/discrete/magma_lat_quad.sml) |

Magma V2.30 Lattices compatibility facade (`H31`).

**Equivalents** Magma V2.30 `H31` ([`StandardLattice`](#val-standardlattice), [`LatticeWithGram`](#val-latticewithgram),
[`Lattice`](#val-lattice), [`RootLattice`](#val-rootlattice), [`LeechLattice`](#val-leechlattice), [`CoxeterToddLattice`](#val-coxetertoddlattice),
[`BarnesWallLattice`](#val-barneswalllattice), [`LLL`](#val-lll), [`BKZ`](#val-bkz), [`Seysen`](#val-seysen), [`ShortestVectors`](#val-shortestvectors),
[`ShortVectors`](#val-shortvectors), [`ClosestVectors`](#val-closestvectors), [`ThetaSeries`](#val-thetaseries), [`SuccessiveMinima`](#val-successiveminima), [`Dual`](#val-dual),
[`VoronoiCell`](#val-voronoicell), [`Genus`](#val-genus), [`IsSameGenus`](#val-issamegenus), [`Mass`](#val-mass), [`Neighbours`](#val-neighbours),
[`GenusRepresentatives`](#val-genusrepresentatives), [`AutomorphismGroup`](#val-automorphismgroup), [`IsIsometric`](#val-isisometric)).

## Contents

[Construction and inspection](#construction-and-inspection) &middot;
[Reduction, vectors, theta series, and structural operations](#reduction-vectors-theta-series-and-structural-operations) &middot;
[Voronoi cell, genus, mass, Kneser neighbors, and automorphisms](#voronoi-cell-genus-mass-kneser-neighbors-and-automorphisms)

## Interface

<pre>
signature MAGMA_LAT =
sig
  type <a href="#type-lat">lat</a>
  type <a href="#type-isom_data">isom_data</a>
  type <a href="#type-root_type">root_type</a> = LatticeExt.root_type
  type <a href="#type-voronoi_cell">voronoi_cell</a> = LatticeExt.voronoi_cell
  type <a href="#type-local_jordan">local_jordan</a> = LatticeExt.local_jordan
  type <a href="#type-genus_symbol">genus_symbol</a> = LatticeExt.genus_symbol
  type <a href="#type-genus_opts">genus_opts</a> = LatticeExt.genus_opts
  type <a href="#type-minim_result">minim_result</a> = Lattice.minim_result
  type <a href="#type-cvp_result">cvp_result</a> = Lattice.cvp_result
  type <a href="#type-auto_group">auto_group</a> = Lattice.auto_group
  val <a href="#val-defaultgenusopts">DefaultGenusOpts</a> : genus_opts
  val <a href="#val-standardlattice">StandardLattice</a> : int -&gt; lat
  val <a href="#val-latticewithgram">LatticeWithGram</a> : IntMat.t -&gt; lat
  val <a href="#val-latticewithratgram">LatticeWithRatGram</a> : RatMat.t -&gt; lat
  val <a href="#val-lattice">Lattice</a> : RatMat.t -&gt; lat
  val <a href="#val-latticewithinner">LatticeWithInner</a> : RatMat.t * RatMat.t -&gt; lat
  val <a href="#val-rootlattice">RootLattice</a> : root_type -&gt; lat
  val <a href="#val-leechlattice">LeechLattice</a> : unit -&gt; lat
  val <a href="#val-coxetertoddlattice">CoxeterToddLattice</a> : unit -&gt; lat
  val <a href="#val-barneswalllattice">BarnesWallLattice</a> : unit -&gt; lat
  val <a href="#val-rank">Rank</a> : lat -&gt; int
  val <a href="#val-degree">Degree</a> : lat -&gt; int
  val <a href="#val-basismatrix">BasisMatrix</a> : lat -&gt; RatMat.t
  val <a href="#val-innerproductmatrix">InnerProductMatrix</a> : lat -&gt; RatMat.t
  val <a href="#val-grammatrix">GramMatrix</a> : lat -&gt; RatMat.t
  val <a href="#val-intgrammatrix">IntGramMatrix</a> : lat -&gt; IntMat.t
  val <a href="#val-determinant">Determinant</a> : lat -&gt; Rational.t
  val <a href="#val-isintegral">IsIntegral</a> : lat -&gt; bool
  val <a href="#val-iseven">IsEven</a> : lat -&gt; bool
  val <a href="#val-isunimodular">IsUnimodular</a> : lat -&gt; bool
  val <a href="#val-level">Level</a> : lat -&gt; IntInf.int
  val <a href="#val-scaledlattice">ScaledLattice</a> : Rational.t * lat -&gt; lat
  val <a href="#val-lll">LLL</a> : lat -&gt; lat
  val <a href="#val-lllbasis">LLLBasis</a> : {<a href="#fld-lllbasis.delta">delta</a> : Rational.t, <a href="#fld-lllbasis.removedeps">removeDeps</a> : bool} -&gt; IntMat.t -&gt; IntMat.t
  val <a href="#val-lllgram">LLLGram</a> : {<a href="#fld-lllgram.delta">delta</a> : Rational.t} -&gt; IntMat.t -&gt; IntMat.t
  val <a href="#val-bkz">BKZ</a> : {<a href="#fld-bkz.blocksize">blockSize</a> : int, <a href="#fld-bkz.delta">delta</a> : Rational.t} -&gt; IntMat.t -&gt; IntMat.t
  val <a href="#val-seysen">Seysen</a> : IntMat.t -&gt; IntMat.t
  val <a href="#val-linearrelation">LinearRelation</a> : int -&gt; {<a href="#fld-linearrelation.bitdrop">bitDrop</a> : int option} -&gt; ComplexBall.t vector -&gt; IntInf.int vector
  val <a href="#val-shortestvectors">ShortestVectors</a> : lat -&gt; minim_result
  val <a href="#val-shortvectors">ShortVectors</a> : lat * IntInf.int * int option -&gt; minim_result
  val <a href="#val-shortvectorsgram">ShortVectorsGram</a> : {<a href="#fld-shortvectorsgram.gram">gram</a> : IntMat.t, <a href="#fld-shortvectorsgram.boundopt">boundOpt</a> : IntInf.int option, <a href="#fld-shortvectorsgram.maxvecsopt">maxVecsOpt</a> : int option} -&gt; minim_result
  val <a href="#val-closestvectors">ClosestVectors</a> : int -&gt; {<a href="#fld-closestvectors.gram">gram</a> : IntMat.t, <a href="#fld-closestvectors.target">target</a> : RealBall.t vector, <a href="#fld-closestvectors.boundopt">boundOpt</a> : RealBall.t option, <a href="#fld-closestvectors.maxvecsopt">maxVecsOpt</a> : int option} -&gt; cvp_result
  val <a href="#val-thetaseries">ThetaSeries</a> : lat * int -&gt; IntInf.int vector
  val <a href="#val-thetaseriesgram">ThetaSeriesGram</a> : {<a href="#fld-thetaseriesgram.gram">gram</a> : IntMat.t, <a href="#fld-thetaseriesgram.prec">prec</a> : int} -&gt; IntInf.int vector
  val <a href="#val-successiveminima">SuccessiveMinima</a> : IntMat.t -&gt; (IntInf.int * IntInf.int vector) list
  val <a href="#val-sublattice">Sublattice</a> : lat * IntMat.t -&gt; lat
  val <a href="#val-evensublattice">EvenSublattice</a> : lat -&gt; lat
  val <a href="#val-dual">Dual</a> : lat -&gt; lat
  val <a href="#val-dualgram">DualGram</a> : IntMat.t -&gt; RatMat.t
  val <a href="#val-overlaylattice">OverlayLattice</a> : lat * Rational.t vector list -&gt; lat
  val <a href="#val-directsum">DirectSum</a> : lat * lat -&gt; lat
  val <a href="#val-directsumlist">DirectSumList</a> : lat list -&gt; lat
  val <a href="#val-tensorproduct">TensorProduct</a> : lat * lat -&gt; lat
  val <a href="#val-index">Index</a> : lat * lat -&gt; IntInf.int
  val <a href="#val-voronoicell">VoronoiCell</a> : lat -&gt; voronoi_cell
  val <a href="#val-jordandecomposition">JordanDecomposition</a> : lat * IntInf.int -&gt; local_jordan
  val <a href="#val-genus">Genus</a> : lat -&gt; genus_symbol
  val <a href="#val-issamegenus">IsSameGenus</a> : lat * lat -&gt; bool
  val <a href="#val-mass">Mass</a> : lat -&gt; Rational.t
  val <a href="#val-neighbours">Neighbours</a> : lat * IntInf.int -&gt; lat list
  val <a href="#val-genusrepresentatives">GenusRepresentatives</a> : genus_opts -&gt; lat -&gt; (lat list, lat list) MathError.decision
  val <a href="#val-automorphismgroup">AutomorphismGroup</a> : lat -&gt; auto_group
  val <a href="#val-automorphismgroupgram">AutomorphismGroupGram</a> : IntMat.t * IntMat.t list -&gt; auto_group
  val <a href="#val-isisometric">IsIsometric</a> : lat * lat -&gt; bool * IntMat.t option
  val <a href="#val-isominit">IsomInit</a> : IntMat.t * IntInf.int option -&gt; isom_data
  val <a href="#val-isisometricgram">IsIsometricGram</a> : isom_data * IntMat.t -&gt; IntMat.t option
  val <a href="#val-orbits">Orbits</a> : auto_group * IntInf.int vector list -&gt; IntInf.int vector list list
  val <a href="#val-perfectionrank">PerfectionRank</a> : IntMat.t -&gt; int
end
</pre>

### <a name="type-lat"></a>`lat`

```sml
type lat
```

Positive-definite rational lattice handle ([`LatticeExt.t`](../../../math/linalg/sig/LATTICE_EXT.md#type-t), refined via `where type`).

### <a name="type-isom_data"></a>`isom_data`

```sml
type isom_data
```

Precomputed lattice isometry fingerprint ([`Lattice.isom_data`](../../../math/linalg/sig/LATTICE.md#type-isom_data), refined via `where type`).

### <a name="type-root_type"></a>`root_type`

```sml
type root_type = LatticeExt.root_type
```

Root lattice family tag ([`LatticeExt.root_type`](../../../math/linalg/sig/LATTICE_EXT.md#type-root_type)).

### <a name="type-voronoi_cell"></a>`voronoi_cell`

```sml
type voronoi_cell = LatticeExt.voronoi_cell
```

Exact Voronoi cell descriptor ([`LatticeExt.voronoi_cell`](../../../math/linalg/sig/LATTICE_EXT.md#type-voronoi_cell)).

### <a name="type-local_jordan"></a>`local_jordan`

```sml
type local_jordan = LatticeExt.local_jordan
```

Local p-adic Jordan decomposition ([`LatticeExt.local_jordan`](../../../math/linalg/sig/LATTICE_EXT.md#type-local_jordan)).

### <a name="type-genus_symbol"></a>`genus_symbol`

```sml
type genus_symbol = LatticeExt.genus_symbol
```

Global Conway-Sloane genus symbol ([`LatticeExt.genus_symbol`](../../../math/linalg/sig/LATTICE_EXT.md#type-genus_symbol)).

### <a name="type-genus_opts"></a>`genus_opts`

```sml
type genus_opts = LatticeExt.genus_opts
```

Kneser neighbor genus-enumeration options ([`LatticeExt.genus_opts`](../../../math/linalg/sig/LATTICE_EXT.md#type-genus_opts)).

### <a name="type-minim_result"></a>`minim_result`

```sml
type minim_result = Lattice.minim_result
```

Short-vector enumeration result ([`Lattice.minim_result`](../../../math/linalg/sig/LATTICE.md#type-minim_result)).

### <a name="type-cvp_result"></a>`cvp_result`

```sml
type cvp_result = Lattice.cvp_result
```

Closest-vector enumeration result ([`Lattice.cvp_result`](../../../math/linalg/sig/LATTICE.md#type-cvp_result)).

### <a name="type-auto_group"></a>`auto_group`

```sml
type auto_group = Lattice.auto_group
```

Lattice automorphism group ([`Lattice.auto_group`](../../../math/linalg/sig/LATTICE.md#type-auto_group)).

### <a name="val-defaultgenusopts"></a>`DefaultGenusOpts`

```sml
val DefaultGenusOpts : genus_opts
```

Default Kneser genus-enumeration budget ([`LatticeExt.defaultGenusOpts`](../../../math/linalg/sig/LATTICE_EXT.md#val-defaultgenusopts)).

## Construction and inspection

### <a name="val-standardlattice"></a>`StandardLattice`

```sml
val StandardLattice : int -> lat
```

`StandardLattice n` constructs the standard Euclidean lattice `Z^n`.

### <a name="val-latticewithgram"></a>`LatticeWithGram`

```sml
val LatticeWithGram : IntMat.t -> lat
```

`LatticeWithGram gram` constructs a lattice from positive-definite integer Gram matrix `gram`.

### <a name="val-latticewithratgram"></a>`LatticeWithRatGram`

```sml
val LatticeWithRatGram : RatMat.t -> lat
```

`LatticeWithRatGram gram` constructs a lattice from positive-definite rational Gram matrix `gram`.

### <a name="val-lattice"></a>`Lattice`

```sml
val Lattice : RatMat.t -> lat
```

`Lattice basis` constructs a Euclidean lattice from full-rank rational row basis `basis`.

### <a name="val-latticewithinner"></a>`LatticeWithInner`

```sml
val LatticeWithInner : RatMat.t * RatMat.t -> lat
```

`LatticeWithInner (basis, inner)` constructs a lattice with row basis `basis` and inner product `inner`.

### <a name="val-rootlattice"></a>`RootLattice`

```sml
val RootLattice : root_type -> lat
```

`RootLattice rt` constructs the irreducible root lattice `A_n`, `D_n`, `E_6`, `E_7`, or `E_8`.

### <a name="val-leechlattice"></a>`LeechLattice`

```sml
val LeechLattice : unit -> lat
```

`LeechLattice ()` constructs the 24-dimensional even unimodular Leech lattice `Lambda_24`.

### <a name="val-coxetertoddlattice"></a>`CoxeterToddLattice`

```sml
val CoxeterToddLattice : unit -> lat
```

`CoxeterToddLattice ()` constructs the 12-dimensional Coxeter-Todd lattice `K_12`.

### <a name="val-barneswalllattice"></a>`BarnesWallLattice`

```sml
val BarnesWallLattice : unit -> lat
```

`BarnesWallLattice ()` constructs the 16-dimensional Barnes-Wall lattice `BW_16`.

### <a name="val-rank"></a>`Rank`

```sml
val Rank : lat -> int
```

`Rank l` returns the rank of `l`.

### <a name="val-degree"></a>`Degree`

```sml
val Degree : lat -> int
```

`Degree l` returns the ambient dimension of `l`.

### <a name="val-basismatrix"></a>`BasisMatrix`

```sml
val BasisMatrix : lat -> RatMat.t
```

`BasisMatrix l` returns the rational row-basis matrix of `l`.

### <a name="val-innerproductmatrix"></a>`InnerProductMatrix`

```sml
val InnerProductMatrix : lat -> RatMat.t
```

`InnerProductMatrix l` returns the ambient inner-product matrix of `l`.

### <a name="val-grammatrix"></a>`GramMatrix`

```sml
val GramMatrix : lat -> RatMat.t
```

`GramMatrix l` returns the rational Gram matrix `B * M * B^T` of `l`.

### <a name="val-intgrammatrix"></a>`IntGramMatrix`

```sml
val IntGramMatrix : lat -> IntMat.t
```

`IntGramMatrix l` returns the integer Gram matrix of integral lattice `l`.

### <a name="val-determinant"></a>`Determinant`

```sml
val Determinant : lat -> Rational.t
```

`Determinant l` returns `det(GramMatrix l)`.

### <a name="val-isintegral"></a>`IsIntegral`

```sml
val IsIntegral : lat -> bool
```

`IsIntegral l` tests whether `l` has integral Gram matrix.

### <a name="val-iseven"></a>`IsEven`

```sml
val IsEven : lat -> bool
```

`IsEven l` tests whether `l` is even integral.

### <a name="val-isunimodular"></a>`IsUnimodular`

```sml
val IsUnimodular : lat -> bool
```

`IsUnimodular l` tests whether `l` is integral with determinant `1`.

### <a name="val-level"></a>`Level`

```sml
val Level : lat -> IntInf.int
```

`Level l` returns the exact level `N` of integral lattice `l`.

### <a name="val-scaledlattice"></a>`ScaledLattice`

```sml
val ScaledLattice : Rational.t * lat -> lat
```

`ScaledLattice (c, l)` rescales the Gram matrix of `l` by positive rational `c`.

## Reduction, vectors, theta series, and structural operations

### <a name="val-lll"></a>`LLL`

```sml
val LLL : lat -> lat
```

`LLL l` returns an isometric LLL-reduced representation of lattice `l`.

### <a name="val-lllbasis"></a>`LLLBasis`

```sml
val LLLBasis : {delta : Rational.t, removeDeps : bool} -> IntMat.t -> IntMat.t
```

`LLLBasis opts basis` computes unimodular LLL transformation `T` for integer row basis `basis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lllbasis.delta"></a>`delta` | `Rational.t` |  |
| <a name="fld-lllbasis.removedeps"></a>`removeDeps` | `bool` |  |

### <a name="val-lllgram"></a>`LLLGram`

```sml
val LLLGram : {delta : Rational.t} -> IntMat.t -> IntMat.t
```

`LLLGram opts gram` computes unimodular LLL transformation `T` for PSD Gram matrix `gram`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lllgram.delta"></a>`delta` | `Rational.t` |  |

### <a name="val-bkz"></a>`BKZ`

```sml
val BKZ : {blockSize : int, delta : Rational.t} -> IntMat.t -> IntMat.t
```

`BKZ opts basis` computes unimodular BKZ transformation `T` for integer row basis `basis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bkz.blocksize"></a>`blockSize` | `int` |  |
| <a name="fld-bkz.delta"></a>`delta` | `Rational.t` |  |

### <a name="val-seysen"></a>`Seysen`

```sml
val Seysen : IntMat.t -> IntMat.t
```

`Seysen basis` computes unimodular Seysen transformation `T` for integer row basis `basis`.

### <a name="val-linearrelation"></a>`LinearRelation`

```sml
val LinearRelation : int -> {bitDrop : int option} -> ComplexBall.t vector -> IntInf.int vector
```

`LinearRelation prec opts xs` finds a small integer relation among complex balls `xs`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-linearrelation.bitdrop"></a>`bitDrop` | `int option` |  |

### <a name="val-shortestvectors"></a>`ShortestVectors`

```sml
val ShortestVectors : lat -> minim_result
```

`ShortestVectors l` enumerates nonzero minimal-norm vectors of integral lattice `l`.

### <a name="val-shortvectors"></a>`ShortVectors`

```sml
val ShortVectors : lat * IntInf.int * int option -> minim_result
```

`ShortVectors (l, bound, maxVecsOpt)` enumerates nonzero vectors of norm `<= bound` in integral `l`.

### <a name="val-shortvectorsgram"></a>`ShortVectorsGram`

```sml
val ShortVectorsGram : {gram : IntMat.t, boundOpt : IntInf.int option, maxVecsOpt : int option} -> minim_result
```

`ShortVectorsGram spec` runs Fincke-Pohst enumeration directly on an integer Gram matrix.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shortvectorsgram.gram"></a>`gram` | `IntMat.t` |  |
| <a name="fld-shortvectorsgram.boundopt"></a>`boundOpt` | `IntInf.int option` |  |
| <a name="fld-shortvectorsgram.maxvecsopt"></a>`maxVecsOpt` | `int option` |  |

### <a name="val-closestvectors"></a>`ClosestVectors`

```sml
val ClosestVectors : int -> {gram : IntMat.t, target : RealBall.t vector, boundOpt : RealBall.t option, maxVecsOpt : int option} -> cvp_result
```

`ClosestVectors prec spec` finds closest lattice vectors to `target` under integer Gram matrix `gram`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-closestvectors.gram"></a>`gram` | `IntMat.t` |  |
| <a name="fld-closestvectors.target"></a>`target` | `RealBall.t vector` |  |
| <a name="fld-closestvectors.boundopt"></a>`boundOpt` | `RealBall.t option` |  |
| <a name="fld-closestvectors.maxvecsopt"></a>`maxVecsOpt` | `int option` |  |

### <a name="val-thetaseries"></a>`ThetaSeries`

```sml
val ThetaSeries : lat * int -> IntInf.int vector
```

`ThetaSeries (l, prec)` computes theta series coefficients `[a_0, ..., a_prec]` of integral `l`.

### <a name="val-thetaseriesgram"></a>`ThetaSeriesGram`

```sml
val ThetaSeriesGram : {gram : IntMat.t, prec : int} -> IntInf.int vector
```

`ThetaSeriesGram spec` computes theta series coefficients directly from an integer Gram matrix.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-thetaseriesgram.gram"></a>`gram` | `IntMat.t` |  |
| <a name="fld-thetaseriesgram.prec"></a>`prec` | `int` |  |

### <a name="val-successiveminima"></a>`SuccessiveMinima`

```sml
val SuccessiveMinima : IntMat.t -> (IntInf.int * IntInf.int vector) list
```

`SuccessiveMinima gram` computes successive minima `[lambda_1, ..., lambda_n]` with achieving vectors.

### <a name="val-sublattice"></a>`Sublattice`

```sml
val Sublattice : lat * IntMat.t -> lat
```

`Sublattice (l, coords)` constructs the sublattice of `l` spanned by integer row coordinates `coords`.

### <a name="val-evensublattice"></a>`EvenSublattice`

```sml
val EvenSublattice : lat -> lat
```

`EvenSublattice l` returns the maximal even sublattice of integral lattice `l`.

### <a name="val-dual"></a>`Dual`

```sml
val Dual : lat -> lat
```

`Dual l` returns the dual lattice `L^*`.

### <a name="val-dualgram"></a>`DualGram`

```sml
val DualGram : IntMat.t -> RatMat.t
```

`DualGram gram` returns the rational inverse Gram matrix `gram^-1`.

### <a name="val-overlaylattice"></a>`OverlayLattice`

```sml
val OverlayLattice : lat * Rational.t vector list -> lat
```

`OverlayLattice (l, glueVecs)` constructs the overlattice `L + sum Z * g_i`.

### <a name="val-directsum"></a>`DirectSum`

```sml
val DirectSum : lat * lat -> lat
```

`DirectSum (l1, l2)` forms the orthogonal direct sum `l1 (+) l2`.

### <a name="val-directsumlist"></a>`DirectSumList`

```sml
val DirectSumList : lat list -> lat
```

`DirectSumList ls` forms the orthogonal direct sum of lattices `ls`.

### <a name="val-tensorproduct"></a>`TensorProduct`

```sml
val TensorProduct : lat * lat -> lat
```

`TensorProduct (l1, l2)` forms the Kronecker tensor product lattice `l1 (x) l2`.

### <a name="val-index"></a>`Index`

```sml
val Index : lat * lat -> IntInf.int
```

`Index (superL, subL)` returns the index `[superL : subL]`.

## Voronoi cell, genus, mass, Kneser neighbors, and automorphisms

### <a name="val-voronoicell"></a>`VoronoiCell`

```sml
val VoronoiCell : lat -> voronoi_cell
```

`VoronoiCell l` computes relevant vectors, Voronoi vertices, and squared covering radius of `l`.

### <a name="val-jordandecomposition"></a>`JordanDecomposition`

```sml
val JordanDecomposition : lat * IntInf.int -> local_jordan
```

`JordanDecomposition (l, p)` computes the `p`\-adic Jordan decomposition of integral `l`.

### <a name="val-genus"></a>`Genus`

```sml
val Genus : lat -> genus_symbol
```

`Genus l` computes the canonical Conway-Sloane global genus symbol of integral `l`.

### <a name="val-issamegenus"></a>`IsSameGenus`

```sml
val IsSameGenus : lat * lat -> bool
```

`IsSameGenus (l1, l2)` tests whether integral lattices `l1` and `l2` share a global genus.

### <a name="val-mass"></a>`Mass`

```sml
val Mass : lat -> Rational.t
```

`Mass l` computes the exact Smith-Minkowski-Siegel mass of integral lattice `l`.

### <a name="val-neighbours"></a>`Neighbours`

```sml
val Neighbours : lat * IntInf.int -> lat list
```

`Neighbours (l, p)` returns non-isometric Kneser `p`\-neighbors of integral lattice `l`.

### <a name="val-genusrepresentatives"></a>`GenusRepresentatives`

```sml
val GenusRepresentatives : genus_opts -> lat -> (lat list, lat list) MathError.decision
```

`GenusRepresentatives opts l` enumerates all isometry classes in `Genus l` certified by `Mass l`.

### <a name="val-automorphismgroup"></a>`AutomorphismGroup`

```sml
val AutomorphismGroup : lat -> auto_group
```

`AutomorphismGroup l` computes the finite automorphism group `Aut(l)` of integral lattice `l`.

### <a name="val-automorphismgroupgram"></a>`AutomorphismGroupGram`

```sml
val AutomorphismGroupGram : IntMat.t * IntMat.t list -> auto_group
```

`AutomorphismGroupGram (gram, extraGrams)` computes `Aut(gram)` preserving `extraGrams`.

### <a name="val-isisometric"></a>`IsIsometric`

```sml
val IsIsometric : lat * lat -> bool * IntMat.t option
```

`IsIsometric (l1, l2)` returns `(true, SOME T)` if integral `l1` and `l2` are isometric, else `(false, NONE)`.

### <a name="val-isominit"></a>`IsomInit`

```sml
val IsomInit : IntMat.t * IntInf.int option -> isom_data
```

`IsomInit (gram, maxNormOpt)` precomputes canonical fingerprints for Gram isometry testing.

### <a name="val-isisometricgram"></a>`IsIsometricGram`

```sml
val IsIsometricGram : isom_data * IntMat.t -> IntMat.t option
```

`IsIsometricGram (data, gram2)` tests isometry against precomputed `data`.

### <a name="val-orbits"></a>`Orbits`

```sml
val Orbits : auto_group * IntInf.int vector list -> IntInf.int vector list list
```

`Orbits (grp, vecs)` partitions row vectors `vecs` into orbits under `grp`.

### <a name="val-perfectionrank"></a>`PerfectionRank`

```sml
val PerfectionRank : IntMat.t -> int
```

`PerfectionRank gram` computes the perfection rank of positive-definite `gram`.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_lat\_quad\_sig.sml; do not edit.</sub>

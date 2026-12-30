# structure MagmaLat

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaLat**

|  |  |
| --- | --- |
| Signature | [`MAGMA_LAT`](../sig/MAGMA_LAT.md) |
| Status | required |
| Members | 68 |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_lat\_quad.sml](../../../../../lib/compat/magma/discrete/magma_lat_quad.sml) |

## Synopsis

```sml
structure MagmaLat :> MAGMA_LAT where type lat = LatticeExt.t and type isom_data = Lattice.isom_data
```

Magma V2.30 typed compatibility facades for Lattices (`H31`), Lattices over
Number Fields (`H32`), Lattices with Group Action (`H33`), Quadratic Forms
(`H34`), and Binary Quadratic Forms (`H35`).

## Members

What each means is on [`MAGMA_LAT`](../sig/MAGMA_LAT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`auto_group`](../sig/MAGMA_LAT.md#type-auto_group) | `{generators : IntMat.t list, order : IntInf.int}` |
| type | [`cvp_result`](../sig/MAGMA_LAT.md#type-cvp_result) | `{count : IntInf.int, maxDist : RealBall.t, vectors : IntInf.int vector list}` |
| type | [`genus_opts`](../sig/MAGMA_LAT.md#type-genus_opts) | `{maxPrime : IntInf.int, maxReps : int, maxSteps : int}` |
| type | [`genus_symbol`](../sig/MAGMA_LAT.md#type-genus_symbol) | `{discriminant : IntInf.int, inertia : int * int, isEven : bool, oddSymbols : local_jordan list, rank : int, twoAdicBlocks : {detMod8 : int option, dim : int, isTypeII : bool, oddity : int option, scale : int, sign : int} list, twoAdicTrains : {compartments : {endScale : int, oddity : int, startScale : int} list, endScale : int, signProd : int, startScale : int} list}` |
| type | [`isom_data`](../sig/MAGMA_LAT.md#type-isom_data) | `Lattice.isom_data` |
| type | [`lat`](../sig/MAGMA_LAT.md#type-lat) | `LatticeExt.t` |
| type | [`local_jordan`](../sig/MAGMA_LAT.md#type-local_jordan) | `{blocks : {detMod8 : int option, dim : int, isTypeII : bool, oddity : int option, scale : int, sign : int} list, prime : IntInf.int}` |
| type | [`minim_result`](../sig/MAGMA_LAT.md#type-minim_result) | `{count : IntInf.int, maxNorm : Rational.t, vectors : IntInf.int vector list}` |
| type | [`root_type`](../sig/MAGMA_LAT.md#type-root_type) | `LatticeExt.root_type` |
| type | [`voronoi_cell`](../sig/MAGMA_LAT.md#type-voronoi_cell) | `{coveringRadiusSq : Rational.t, relevantVectors : IntInf.int vector list, vertices : Rational.t vector list}` |
| val | [`AutomorphismGroup`](../sig/MAGMA_LAT.md#val-automorphismgroup) | `LatticeExt.t -> auto_group` |
| val | [`AutomorphismGroupGram`](../sig/MAGMA_LAT.md#val-automorphismgroupgram) | `IntMat.t * IntMat.t list -> auto_group` |
| val | [`BKZ`](../sig/MAGMA_LAT.md#val-bkz) | `{blockSize : int, delta : Rational.t} -> IntMat.t -> IntMat.t` |
| val | [`BarnesWallLattice`](../sig/MAGMA_LAT.md#val-barneswalllattice) | `unit -> LatticeExt.t` |
| val | [`BasisMatrix`](../sig/MAGMA_LAT.md#val-basismatrix) | `LatticeExt.t -> RatMat.t` |
| val | [`ClosestVectors`](../sig/MAGMA_LAT.md#val-closestvectors) | `int -> {boundOpt : RealBall.t option, gram : IntMat.t, maxVecsOpt : int option, target : RealBall.t vector} -> cvp_result` |
| val | [`CoxeterToddLattice`](../sig/MAGMA_LAT.md#val-coxetertoddlattice) | `unit -> LatticeExt.t` |
| val | [`DefaultGenusOpts`](../sig/MAGMA_LAT.md#val-defaultgenusopts) | `genus_opts` |
| val | [`Degree`](../sig/MAGMA_LAT.md#val-degree) | `LatticeExt.t -> int` |
| val | [`Determinant`](../sig/MAGMA_LAT.md#val-determinant) | `LatticeExt.t -> Rational.t` |
| val | [`DirectSum`](../sig/MAGMA_LAT.md#val-directsum) | `LatticeExt.t * LatticeExt.t -> LatticeExt.t` |
| val | [`DirectSumList`](../sig/MAGMA_LAT.md#val-directsumlist) | `LatticeExt.t list -> LatticeExt.t` |
| val | [`Dual`](../sig/MAGMA_LAT.md#val-dual) | `LatticeExt.t -> LatticeExt.t` |
| val | [`DualGram`](../sig/MAGMA_LAT.md#val-dualgram) | `IntMat.t -> RatMat.t` |
| val | [`EvenSublattice`](../sig/MAGMA_LAT.md#val-evensublattice) | `LatticeExt.t -> LatticeExt.t` |
| val | [`Genus`](../sig/MAGMA_LAT.md#val-genus) | `LatticeExt.t -> genus_symbol` |
| val | [`GenusRepresentatives`](../sig/MAGMA_LAT.md#val-genusrepresentatives) | `genus_opts -> LatticeExt.t -> (LatticeExt.t list, LatticeExt.t list) MathError.decision` |
| val | [`GramMatrix`](../sig/MAGMA_LAT.md#val-grammatrix) | `LatticeExt.t -> RatMat.t` |
| val | [`Index`](../sig/MAGMA_LAT.md#val-index) | `LatticeExt.t * LatticeExt.t -> IntInf.int` |
| val | [`InnerProductMatrix`](../sig/MAGMA_LAT.md#val-innerproductmatrix) | `LatticeExt.t -> RatMat.t` |
| val | [`IntGramMatrix`](../sig/MAGMA_LAT.md#val-intgrammatrix) | `LatticeExt.t -> IntMat.t` |
| val | [`IsEven`](../sig/MAGMA_LAT.md#val-iseven) | `LatticeExt.t -> bool` |
| val | [`IsIntegral`](../sig/MAGMA_LAT.md#val-isintegral) | `LatticeExt.t -> bool` |
| val | [`IsIsometric`](../sig/MAGMA_LAT.md#val-isisometric) | `LatticeExt.t * LatticeExt.t -> bool * IntMat.t option` |
| val | [`IsIsometricGram`](../sig/MAGMA_LAT.md#val-isisometricgram) | `Lattice.isom_data * IntMat.t -> IntMat.t option` |
| val | [`IsSameGenus`](../sig/MAGMA_LAT.md#val-issamegenus) | `LatticeExt.t * LatticeExt.t -> bool` |
| val | [`IsUnimodular`](../sig/MAGMA_LAT.md#val-isunimodular) | `LatticeExt.t -> bool` |
| val | [`IsomInit`](../sig/MAGMA_LAT.md#val-isominit) | `IntMat.t * IntInf.int option -> Lattice.isom_data` |
| val | [`JordanDecomposition`](../sig/MAGMA_LAT.md#val-jordandecomposition) | `LatticeExt.t * IntInf.int -> local_jordan` |
| val | [`LLL`](../sig/MAGMA_LAT.md#val-lll) | `LatticeExt.t -> LatticeExt.t` |
| val | [`LLLBasis`](../sig/MAGMA_LAT.md#val-lllbasis) | `{delta : Rational.t, removeDeps : bool} -> IntMat.t -> IntMat.t` |
| val | [`LLLGram`](../sig/MAGMA_LAT.md#val-lllgram) | `{delta : Rational.t} -> IntMat.t -> IntMat.t` |
| val | [`Lattice`](../sig/MAGMA_LAT.md#val-lattice) | `RatMat.t -> LatticeExt.t` |
| val | [`LatticeWithGram`](../sig/MAGMA_LAT.md#val-latticewithgram) | `IntMat.t -> LatticeExt.t` |
| val | [`LatticeWithInner`](../sig/MAGMA_LAT.md#val-latticewithinner) | `RatMat.t * RatMat.t -> LatticeExt.t` |
| val | [`LatticeWithRatGram`](../sig/MAGMA_LAT.md#val-latticewithratgram) | `RatMat.t -> LatticeExt.t` |
| val | [`LeechLattice`](../sig/MAGMA_LAT.md#val-leechlattice) | `unit -> LatticeExt.t` |
| val | [`Level`](../sig/MAGMA_LAT.md#val-level) | `LatticeExt.t -> IntInf.int` |
| val | [`LinearRelation`](../sig/MAGMA_LAT.md#val-linearrelation) | `int -> {bitDrop : int option} -> ComplexBall.t vector -> IntInf.int vector` |
| val | [`Mass`](../sig/MAGMA_LAT.md#val-mass) | `LatticeExt.t -> Rational.t` |
| val | [`Neighbours`](../sig/MAGMA_LAT.md#val-neighbours) | `LatticeExt.t * IntInf.int -> LatticeExt.t list` |
| val | [`Orbits`](../sig/MAGMA_LAT.md#val-orbits) | `auto_group * IntInf.int vector list -> IntInf.int vector list list` |
| val | [`OverlayLattice`](../sig/MAGMA_LAT.md#val-overlaylattice) | `LatticeExt.t * Rational.t vector list -> LatticeExt.t` |
| val | [`PerfectionRank`](../sig/MAGMA_LAT.md#val-perfectionrank) | `IntMat.t -> int` |
| val | [`Rank`](../sig/MAGMA_LAT.md#val-rank) | `LatticeExt.t -> int` |
| val | [`RootLattice`](../sig/MAGMA_LAT.md#val-rootlattice) | `LatticeExt.root_type -> LatticeExt.t` |
| val | [`ScaledLattice`](../sig/MAGMA_LAT.md#val-scaledlattice) | `Rational.t * LatticeExt.t -> LatticeExt.t` |
| val | [`Seysen`](../sig/MAGMA_LAT.md#val-seysen) | `IntMat.t -> IntMat.t` |
| val | [`ShortVectors`](../sig/MAGMA_LAT.md#val-shortvectors) | `LatticeExt.t * IntInf.int * int option -> minim_result` |
| val | [`ShortVectorsGram`](../sig/MAGMA_LAT.md#val-shortvectorsgram) | `{boundOpt : IntInf.int option, gram : IntMat.t, maxVecsOpt : int option} -> minim_result` |
| val | [`ShortestVectors`](../sig/MAGMA_LAT.md#val-shortestvectors) | `LatticeExt.t -> minim_result` |
| val | [`StandardLattice`](../sig/MAGMA_LAT.md#val-standardlattice) | `int -> LatticeExt.t` |
| val | [`Sublattice`](../sig/MAGMA_LAT.md#val-sublattice) | `LatticeExt.t * IntMat.t -> LatticeExt.t` |
| val | [`SuccessiveMinima`](../sig/MAGMA_LAT.md#val-successiveminima) | `IntMat.t -> (IntInf.int * IntInf.int vector) list` |
| val | [`TensorProduct`](../sig/MAGMA_LAT.md#val-tensorproduct) | `LatticeExt.t * LatticeExt.t -> LatticeExt.t` |
| val | [`ThetaSeries`](../sig/MAGMA_LAT.md#val-thetaseries) | `LatticeExt.t * int -> IntInf.int vector` |
| val | [`ThetaSeriesGram`](../sig/MAGMA_LAT.md#val-thetaseriesgram) | `{gram : IntMat.t, prec : int} -> IntInf.int vector` |
| val | [`VoronoiCell`](../sig/MAGMA_LAT.md#val-voronoicell) | `LatticeExt.t -> voronoi_cell` |

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_lat\_quad.sml; do not edit.</sub>

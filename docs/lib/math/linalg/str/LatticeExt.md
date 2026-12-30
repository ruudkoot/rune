# structure LatticeExt

[Linear Algebra](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **LatticeExt**

|  |  |
| --- | --- |
| Signature | [`LATTICE_EXT`](../sig/LATTICE_EXT.md) |
| Status | required |
| Members | 47 |
| Tests | not listed |
| Source | [lib/math/linalg/lattice\_ext.sml](../../../../../lib/math/linalg/lattice_ext.sml) |

## Synopsis

```sml
structure LatticeExt :> LATTICE_EXT
```

Extended lattice constructions (root lattices A\_n, D\_n, E\_6, E\_7, E\_8,
Leech Lambda\_24, Coxeter-Todd K\_12, Barnes-Wall BW\_16), sublattices,
duals, overlays, exact Voronoi cells, Conway-Sloane local Jordan
decompositions and genus symbols, exact Smith-Minkowski-Siegel mass
formula, and Kneser p-neighbor genus enumeration (Magma V2.30 H31).

## Members

What each means is on [`LATTICE_EXT`](../sig/LATTICE_EXT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`genus_opts`](../sig/LATTICE_EXT.md#type-genus_opts) | `{maxPrime : IntInf.int, maxReps : int, maxSteps : int}` |
| type | [`genus_symbol`](../sig/LATTICE_EXT.md#type-genus_symbol) | `{discriminant : IntInf.int, inertia : int * int, isEven : bool, oddSymbols : local_jordan list, rank : int, twoAdicBlocks : jordan_block list, twoAdicTrains : two_adic_train list}` |
| type | [`jordan_block`](../sig/LATTICE_EXT.md#type-jordan_block) | `{detMod8 : int option, dim : int, isTypeII : bool, oddity : int option, scale : int, sign : int}` |
| type | [`local_jordan`](../sig/LATTICE_EXT.md#type-local_jordan) | `{blocks : jordan_block list, prime : IntInf.int}` |
| datatype | [`root_type`](../sig/LATTICE_EXT.md#type-root_type) | `RootA` &#124; `RootD` &#124; `RootE6` &#124; `RootE7` &#124; `RootE8` |
| type | [`t`](../sig/LATTICE_EXT.md#type-t) | *a type of its own* |
| type | [`two_adic_compartment`](../sig/LATTICE_EXT.md#type-two_adic_compartment) | `{endScale : int, oddity : int, startScale : int}` |
| type | [`two_adic_train`](../sig/LATTICE_EXT.md#type-two_adic_train) | `{compartments : two_adic_compartment list, endScale : int, signProd : int, startScale : int}` |
| type | [`voronoi_cell`](../sig/LATTICE_EXT.md#type-voronoi_cell) | `{coveringRadiusSq : Rational.t, relevantVectors : IntInf.int vector list, vertices : Rational.t vector list}` |
| val | [`barnesWallBW16`](../sig/LATTICE_EXT.md#val-barneswallbw16) | `unit -> t` |
| val | [`basisMatrix`](../sig/LATTICE_EXT.md#val-basismatrix) | `t -> RatMat.t` |
| val | [`coxeterToddK12`](../sig/LATTICE_EXT.md#val-coxetertoddk12) | `unit -> t` |
| val | [`defaultGenusOpts`](../sig/LATTICE_EXT.md#val-defaultgenusopts) | `genus_opts` |
| val | [`degree`](../sig/LATTICE_EXT.md#val-degree) | `t -> int` |
| val | [`directSum`](../sig/LATTICE_EXT.md#val-directsum) | `t * t -> t` |
| val | [`directSumList`](../sig/LATTICE_EXT.md#val-directsumlist) | `t list -> t` |
| val | [`discriminant`](../sig/LATTICE_EXT.md#val-discriminant) | `t -> Rational.t` |
| val | [`dualLattice`](../sig/LATTICE_EXT.md#val-duallattice) | `t -> t` |
| val | [`evenSublattice`](../sig/LATTICE_EXT.md#val-evensublattice) | `t -> t` |
| val | [`fromBasis`](../sig/LATTICE_EXT.md#val-frombasis) | `RatMat.t -> t` |
| val | [`fromBasisWithInner`](../sig/LATTICE_EXT.md#val-frombasiswithinner) | `RatMat.t * RatMat.t -> t` |
| val | [`fromGram`](../sig/LATTICE_EXT.md#val-fromgram) | `IntMat.t -> t` |
| val | [`fromRatGram`](../sig/LATTICE_EXT.md#val-fromratgram) | `RatMat.t -> t` |
| val | [`genusRepresentatives`](../sig/LATTICE_EXT.md#val-genusrepresentatives) | `genus_opts -> t -> (t list, t list) MathError.decision` |
| val | [`genusSymbol`](../sig/LATTICE_EXT.md#val-genussymbol) | `t -> genus_symbol` |
| val | [`gramMatrix`](../sig/LATTICE_EXT.md#val-grammatrix) | `t -> RatMat.t` |
| val | [`index`](../sig/LATTICE_EXT.md#val-index) | `t * t -> IntInf.int` |
| val | [`innerProductMatrix`](../sig/LATTICE_EXT.md#val-innerproductmatrix) | `t -> RatMat.t` |
| val | [`intGramMatrix`](../sig/LATTICE_EXT.md#val-intgrammatrix) | `t -> IntMat.t` |
| val | [`isEven`](../sig/LATTICE_EXT.md#val-iseven) | `t -> bool` |
| val | [`isIntegral`](../sig/LATTICE_EXT.md#val-isintegral) | `t -> bool` |
| val | [`isSameGenus`](../sig/LATTICE_EXT.md#val-issamegenus) | `t * t -> bool` |
| val | [`isUnimodular`](../sig/LATTICE_EXT.md#val-isunimodular) | `t -> bool` |
| val | [`leechLattice`](../sig/LATTICE_EXT.md#val-leechlattice) | `unit -> t` |
| val | [`level`](../sig/LATTICE_EXT.md#val-level) | `t -> IntInf.int` |
| val | [`lllReduce`](../sig/LATTICE_EXT.md#val-lllreduce) | `t -> t` |
| val | [`localJordan`](../sig/LATTICE_EXT.md#val-localjordan) | `t * IntInf.int -> local_jordan` |
| val | [`mass`](../sig/LATTICE_EXT.md#val-mass) | `t -> Rational.t` |
| val | [`overlayLattice`](../sig/LATTICE_EXT.md#val-overlaylattice) | `t * Rational.t vector list -> t` |
| val | [`pNeighbours`](../sig/LATTICE_EXT.md#val-pneighbours) | `t * IntInf.int -> t list` |
| val | [`rank`](../sig/LATTICE_EXT.md#val-rank) | `t -> int` |
| val | [`rootLattice`](../sig/LATTICE_EXT.md#val-rootlattice) | `root_type -> t` |
| val | [`scale`](../sig/LATTICE_EXT.md#val-scale) | `Rational.t * t -> t` |
| val | [`standardLattice`](../sig/LATTICE_EXT.md#val-standardlattice) | `int -> t` |
| val | [`sublattice`](../sig/LATTICE_EXT.md#val-sublattice) | `t * IntMat.t -> t` |
| val | [`tensorProduct`](../sig/LATTICE_EXT.md#val-tensorproduct) | `t * t -> t` |
| val | [`voronoiCell`](../sig/LATTICE_EXT.md#val-voronoicell) | `t -> voronoi_cell` |

---

<sub>Generated by runedoc from lib/math/linalg/lattice\_ext.sml; do not edit.</sub>

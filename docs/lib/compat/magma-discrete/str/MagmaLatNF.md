# structure MagmaLatNF

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaLatNF**

|  |  |
| --- | --- |
| Signature | [`MAGMA_LAT_NF`](../sig/MAGMA_LAT_NF.md) |
| Status | required |
| Members | 42 |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_lat\_quad.sml](../../../../../lib/compat/magma/discrete/magma_lat_quad.sml) |

## Synopsis

```sml
structure MagmaLatNF :> MAGMA_LAT_NF where type lat = NfLattice.t
```

Magma V2.30 typed Lattices over Number Fields compatibility facade (`H32`).

## Members

What each means is on [`MAGMA_LAT_NF`](../sig/MAGMA_LAT_NF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`auto_group`](../sig/MAGMA_LAT_NF.md#type-auto_group) | `{generators : Nf.elt vector vector list, order : IntInf.int}` |
| type | [`form_kind`](../sig/MAGMA_LAT_NF.md#type-form_kind) | `NfLattice.form_kind` |
| type | [`genus_symbol`](../sig/MAGMA_LAT_NF.md#type-genus_symbol) | `{isDefinite : bool, kind : NfLattice.form_kind, localSymbols : local_jordan list, normIdeal : Ideal.t, rank : int, scaleIdeal : Ideal.t, volumeIdeal : Ideal.t}` |
| type | [`lat`](../sig/MAGMA_LAT_NF.md#type-lat) | `NfLattice.t` |
| type | [`local_jordan`](../sig/MAGMA_LAT_NF.md#type-local_jordan) | `{blocks : local_jordan_block list, prime : {antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int}, split : NfLattice.prime_split}` |
| type | [`local_jordan_block`](../sig/MAGMA_LAT_NF.md#type-local_jordan_block) | `{dim : int, isEven : bool, normVal : int, scale : int, sign : int, weightVal : int option}` |
| type | [`neighbor_opts`](../sig/MAGMA_LAT_NF.md#type-neighbor_opts) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxClasses : int, maxNeighbors : int}` |
| type | [`prime_split`](../sig/MAGMA_LAT_NF.md#type-prime_split) | `NfLattice.prime_split` |
| val | [`AutomorphismGroup`](../sig/MAGMA_LAT_NF.md#val-automorphismgroup) | `NfLattice.t -> auto_group` |
| val | [`AutomorphismOrder`](../sig/MAGMA_LAT_NF.md#val-automorphismorder) | `NfLattice.t -> IntInf.int` |
| val | [`BaseRing`](../sig/MAGMA_LAT_NF.md#val-basering) | `NfLattice.t -> Nf.t` |
| val | [`DefaultNeighborOpts`](../sig/MAGMA_LAT_NF.md#val-defaultneighboropts) | `neighbor_opts` |
| val | [`DirectSum`](../sig/MAGMA_LAT_NF.md#val-directsum) | `NfLattice.t * NfLattice.t -> NfLattice.t` |
| val | [`Dual`](../sig/MAGMA_LAT_NF.md#val-dual) | `NfLattice.t -> NfLattice.t` |
| val | [`FormKind`](../sig/MAGMA_LAT_NF.md#val-formkind) | `NfLattice.t -> NfLattice.form_kind` |
| val | [`FreeHermitianLattice`](../sig/MAGMA_LAT_NF.md#val-freehermitianlattice) | `Nf.t * (Nf.elt -> Nf.elt) * Nf.elt vector vector -> NfLattice.t` |
| val | [`FreeQuadraticLattice`](../sig/MAGMA_LAT_NF.md#val-freequadraticlattice) | `Nf.t * Nf.elt vector vector -> NfLattice.t` |
| val | [`Genus`](../sig/MAGMA_LAT_NF.md#val-genus) | `NfLattice.t -> genus_symbol` |
| val | [`GenusRepresentatives`](../sig/MAGMA_LAT_NF.md#val-genusrepresentatives) | `neighbor_opts -> NfLattice.t -> (NfLattice.t list, NfLattice.t list) MathError.decision` |
| val | [`GramMatrix`](../sig/MAGMA_LAT_NF.md#val-grammatrix) | `NfLattice.t -> Nf.elt vector vector` |
| val | [`HermitianLattice`](../sig/MAGMA_LAT_NF.md#val-hermitianlattice) | `{gram : Nf.elt vector vector, involution : Nf.elt -> Nf.elt, nf : Nf.t, pseudoBasis : (Ideal.t * Nf.elt vector) list option} -> NfLattice.t` |
| val | [`IsDefinite`](../sig/MAGMA_LAT_NF.md#val-isdefinite) | `NfLattice.t -> bool` |
| val | [`IsFree`](../sig/MAGMA_LAT_NF.md#val-isfree) | `NfLattice.t -> bool` |
| val | [`IsIntegral`](../sig/MAGMA_LAT_NF.md#val-isintegral) | `NfLattice.t -> bool` |
| val | [`IsIsometric`](../sig/MAGMA_LAT_NF.md#val-isisometric) | `NfLattice.t * NfLattice.t -> bool * Nf.elt vector vector option` |
| val | [`IsModular`](../sig/MAGMA_LAT_NF.md#val-ismodular) | `NfLattice.t -> bool` |
| val | [`IsSameGenus`](../sig/MAGMA_LAT_NF.md#val-issamegenus) | `NfLattice.t * NfLattice.t -> bool` |
| val | [`IsUnimodular`](../sig/MAGMA_LAT_NF.md#val-isunimodular) | `NfLattice.t -> bool` |
| val | [`JordanDecomposition`](../sig/MAGMA_LAT_NF.md#val-jordandecomposition) | `NfLattice.t * {antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} -> local_jordan_block list` |
| val | [`Mass`](../sig/MAGMA_LAT_NF.md#val-mass) | `NfLattice.t -> Rational.t` |
| val | [`Neighbours`](../sig/MAGMA_LAT_NF.md#val-neighbours) | `NfLattice.t * {antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} -> NfLattice.t list` |
| val | [`Norm`](../sig/MAGMA_LAT_NF.md#val-norm) | `NfLattice.t -> Ideal.t` |
| val | [`NumberFieldLattice`](../sig/MAGMA_LAT_NF.md#val-numberfieldlattice) | `{gram : Nf.elt vector vector, nf : Nf.t, pseudoBasis : (Ideal.t * Nf.elt vector) list option} -> NfLattice.t` |
| val | [`PseudoBasis`](../sig/MAGMA_LAT_NF.md#val-pseudobasis) | `NfLattice.t -> (Ideal.t * Nf.elt vector) list` |
| val | [`Rank`](../sig/MAGMA_LAT_NF.md#val-rank) | `NfLattice.t -> int` |
| val | [`Rescale`](../sig/MAGMA_LAT_NF.md#val-rescale) | `NfLattice.t * Nf.elt -> NfLattice.t` |
| val | [`Scale`](../sig/MAGMA_LAT_NF.md#val-scale) | `NfLattice.t -> Ideal.t` |
| val | [`ScaleByIdeal`](../sig/MAGMA_LAT_NF.md#val-scalebyideal) | `NfLattice.t * Ideal.t -> NfLattice.t` |
| val | [`ShortVectors`](../sig/MAGMA_LAT_NF.md#val-shortvectors) | `{bound : Rational.t, lattice : NfLattice.t, maxVecs : int option} -> (Nf.elt vector * Rational.t) list` |
| val | [`SteinitzClass`](../sig/MAGMA_LAT_NF.md#val-steinitzclass) | `NfLattice.t -> Ideal.t` |
| val | [`TraceLattice`](../sig/MAGMA_LAT_NF.md#val-tracelattice) | `NfLattice.t -> LatticeExt.t` |
| val | [`Volume`](../sig/MAGMA_LAT_NF.md#val-volume) | `NfLattice.t -> Ideal.t` |

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_lat\_quad.sml; do not edit.</sub>

# structure NfLattice

[Number Fields](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **NfLattice**

|  |  |
| --- | --- |
| Signature | [`NF_LATTICE`](../sig/NF_LATTICE.md) |
| Status | required |
| Members | 43 |
| Tests | not listed |
| Source | [lib/math/nf/nf\_lattice.sml](../../../../../lib/math/nf/nf_lattice.sml) |

## Synopsis

```sml
structure NfLattice :> NF_LATTICE
```

## Members

What each means is on [`NF_LATTICE`](../sig/NF_LATTICE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`auto_group`](../sig/NF_LATTICE.md#type-auto_group) | `{generators : Nf.elt vector vector list, order : IntInf.int}` |
| datatype | [`form_kind`](../sig/NF_LATTICE.md#type-form_kind) | `Quadratic` &#124; `Hermitian` |
| type | [`genus_symbol`](../sig/NF_LATTICE.md#type-genus_symbol) | `{isDefinite : bool, kind : form_kind, localSymbols : local_jordan list, normIdeal : Ideal.t, rank : int, scaleIdeal : Ideal.t, volumeIdeal : Ideal.t}` |
| type | [`local_jordan`](../sig/NF_LATTICE.md#type-local_jordan) | `{blocks : local_jordan_block list, prime : {antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int}, split : prime_split}` |
| type | [`local_jordan_block`](../sig/NF_LATTICE.md#type-local_jordan_block) | `{dim : int, isEven : bool, normVal : int, scale : int, sign : int, weightVal : int option}` |
| type | [`neighbor_opts`](../sig/NF_LATTICE.md#type-neighbor_opts) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxClasses : int, maxNeighbors : int}` |
| type | [`nf_lattice`](../sig/NF_LATTICE.md#type-nf_lattice) | `t` |
| datatype | [`prime_split`](../sig/NF_LATTICE.md#type-prime_split) | `QuadraticPrime` &#124; `Split` &#124; `Inert` &#124; `Ramified` |
| type | [`t`](../sig/NF_LATTICE.md#type-t) | *a type of its own* |
| val | [`automorphismGroup`](../sig/NF_LATTICE.md#val-automorphismgroup) | `t -> auto_group` |
| val | [`automorphismOrder`](../sig/NF_LATTICE.md#val-automorphismorder) | `t -> IntInf.int` |
| val | [`baseField`](../sig/NF_LATTICE.md#val-basefield) | `t -> Nf.t` |
| val | [`defaultNeighborOpts`](../sig/NF_LATTICE.md#val-defaultneighboropts) | `neighbor_opts` |
| val | [`directSum`](../sig/NF_LATTICE.md#val-directsum) | `t * t -> t` |
| val | [`dualLattice`](../sig/NF_LATTICE.md#val-duallattice) | `t -> t` |
| val | [`formKind`](../sig/NF_LATTICE.md#val-formkind) | `t -> form_kind` |
| val | [`freeHermitianLattice`](../sig/NF_LATTICE.md#val-freehermitianlattice) | `Nf.t * (Nf.elt -> Nf.elt) * Nf.elt vector vector -> t` |
| val | [`freeQuadraticLattice`](../sig/NF_LATTICE.md#val-freequadraticlattice) | `Nf.t * Nf.elt vector vector -> t` |
| val | [`genus`](../sig/NF_LATTICE.md#val-genus) | `t -> genus_symbol` |
| val | [`genusRepresentatives`](../sig/NF_LATTICE.md#val-genusrepresentatives) | `neighbor_opts -> t -> (t list, t list) MathError.decision` |
| val | [`gramMatrix`](../sig/NF_LATTICE.md#val-grammatrix) | `t -> Nf.elt vector vector` |
| val | [`hermitianLattice`](../sig/NF_LATTICE.md#val-hermitianlattice) | `{gram : Nf.elt vector vector, involution : Nf.elt -> Nf.elt, nf : Nf.t, pseudoBasis : (Ideal.t * Nf.elt vector) list option} -> t` |
| val | [`isDefinite`](../sig/NF_LATTICE.md#val-isdefinite) | `t -> bool` |
| val | [`isFree`](../sig/NF_LATTICE.md#val-isfree) | `t -> bool` |
| val | [`isIntegral`](../sig/NF_LATTICE.md#val-isintegral) | `t -> bool` |
| val | [`isIsometric`](../sig/NF_LATTICE.md#val-isisometric) | `t * t -> Nf.elt vector vector option` |
| val | [`isModular`](../sig/NF_LATTICE.md#val-ismodular) | `t -> bool` |
| val | [`isSameGenus`](../sig/NF_LATTICE.md#val-issamegenus) | `t * t -> bool` |
| val | [`isUnimodular`](../sig/NF_LATTICE.md#val-isunimodular) | `t -> bool` |
| val | [`localJordan`](../sig/NF_LATTICE.md#val-localjordan) | `t * {antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} -> local_jordan_block list` |
| val | [`mass`](../sig/NF_LATTICE.md#val-mass) | `t -> Rational.t` |
| val | [`normIdeal`](../sig/NF_LATTICE.md#val-normideal) | `t -> Ideal.t` |
| val | [`pNeighbours`](../sig/NF_LATTICE.md#val-pneighbours) | `t * {antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} -> t list` |
| val | [`pseudoBasis`](../sig/NF_LATTICE.md#val-pseudobasis) | `t -> (Ideal.t * Nf.elt vector) list` |
| val | [`quadraticLattice`](../sig/NF_LATTICE.md#val-quadraticlattice) | `{gram : Nf.elt vector vector, nf : Nf.t, pseudoBasis : (Ideal.t * Nf.elt vector) list option} -> t` |
| val | [`rank`](../sig/NF_LATTICE.md#val-rank) | `t -> int` |
| val | [`rescaleIdeal`](../sig/NF_LATTICE.md#val-rescaleideal) | `t * Ideal.t -> t` |
| val | [`scale`](../sig/NF_LATTICE.md#val-scale) | `t * Nf.elt -> t` |
| val | [`scaleIdeal`](../sig/NF_LATTICE.md#val-scaleideal) | `t -> Ideal.t` |
| val | [`shortVectors`](../sig/NF_LATTICE.md#val-shortvectors) | `{bound : Rational.t, lattice : t, maxVecs : int option} -> (Nf.elt vector * Rational.t) list` |
| val | [`steinitzClass`](../sig/NF_LATTICE.md#val-steinitzclass) | `t -> Ideal.t` |
| val | [`traceLattice`](../sig/NF_LATTICE.md#val-tracelattice) | `t -> LatticeExt.t` |
| val | [`volumeIdeal`](../sig/NF_LATTICE.md#val-volumeideal) | `t -> Ideal.t` |

---

<sub>Generated by runedoc from lib/math/nf/nf\_lattice.sml; do not edit.</sub>

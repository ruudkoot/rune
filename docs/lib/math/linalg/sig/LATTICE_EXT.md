# signature LATTICE_EXT

[Linear Algebra](../README.md) &rsaquo; Mathematics &rsaquo; **LATTICE_EXT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 47 of 47 entries documented |
| Tests | not listed |
| Source | [lib/math/linalg/lattice\_ext\_sig.sml](../../../../../lib/math/linalg/lattice_ext_sig.sml) |

## Synopsis

```sml
signature LATTICE_EXT
structure LatticeExt :> LATTICE_EXT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LatticeExt`](../str/LatticeExt.md) | Extended lattice constructions (root lattices A\_n, D\_n, E\_6, E\_7, E\_8, Leech Lambda\_24, Coxeter-Todd K\_12, Barnes-Wall BW\_16), sublattices, duals, overlays, exact Voronoi cells, Conway-Sloane local Jordan decompositions and genus symbols, exact Smith-Minkowski-Siegel mass formula, and Kneser p-neighbor genus enumeration (Magma V2.30 H31). | [lib/math/linalg/lattice\_ext.sml](../../../../../lib/math/linalg/lattice_ext.sml) |

Extended lattice constructions, sublattices, duals, overlays, Voronoi cells,
Conway-Sloane local Jordan decompositions and genus symbols, exact
Smith-Minkowski-Siegel mass formula, and Kneser `p`\-neighbor genus
enumeration following Magma V2.30 Chapter `H31`.

Follows Rune's global Magma/GAP row-basis convention: a lattice of rank `r`
in `Q^d` has full-rank `r`\-by-`d` basis matrix `B`, ambient symmetric
positive-definite inner product `M`, and Gram matrix `G = B * M * B^T`.

**Equivalents** Magma V2.30 `H31` (`StandardLattice`, `LatticeWithGram`,
`RootLattice`, `LeechLattice`, `CoxeterToddLattice`, `BarnesWallLattice`,
`Sublattice`, `EvenSublattice`, `Dual`, `DirectSum`, `TensorProduct`,
`Index`, `Determinant`, `IsIntegral`, `IsEven`, `IsUnimodular`, `Level`,
`VoronoiCell`, `JordanDecomposition`, `Genus`, `IsSameGenus`, `Mass`,
`Neighbours`, `GenusRepresentatives`).

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Standard, root, and exceptional lattices](#standard-root-and-exceptional-lattices) &middot;
[Sublattices, duals, overlays, direct sums, and tensor products](#sublattices-duals-overlays-direct-sums-and-tensor-products) &middot;
[Voronoi cell](#voronoi-cell) &middot;
[Conway-Sloane local Jordan decomposition, genus, and Smith-Minkowski-Siegel mass](#conway-sloane-local-jordan-decomposition-genus-and-smith-minkowski-siegel-mass) &middot;
[Kneser \`p\`-neighbor method and certified genus enumeration](#kneser-p-neighbor-method-and-certified-genus-enumeration)

## Interface

<pre>
signature LATTICE_EXT =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-root_type">root_type</a> =
      <a href="#con-roota">RootA</a> of int
    | <a href="#con-rootd">RootD</a> of int
    | <a href="#con-roote6">RootE6</a>
    | <a href="#con-roote7">RootE7</a>
    | <a href="#con-roote8">RootE8</a>
  type <a href="#type-voronoi_cell">voronoi_cell</a> = {
    <a href="#fld-voronoi_cell.relevantvectors">relevantVectors</a> : IntInf.int vector list,
    <a href="#fld-voronoi_cell.vertices">vertices</a> : Rational.t vector list,
    <a href="#fld-voronoi_cell.coveringradiussq">coveringRadiusSq</a> : Rational.t
  }
  type <a href="#type-jordan_block">jordan_block</a> = {
    <a href="#fld-jordan_block.scale">scale</a> : int,
    <a href="#fld-jordan_block.dim">dim</a> : int,
    <a href="#fld-jordan_block.sign">sign</a> : int,
    <a href="#fld-jordan_block.istypeii">isTypeII</a> : bool,
    <a href="#fld-jordan_block.detmod8">detMod8</a> : int option,
    <a href="#fld-jordan_block.oddity">oddity</a> : int option
  }
  type <a href="#type-local_jordan">local_jordan</a> = {
    <a href="#fld-local_jordan.prime">prime</a> : IntInf.int,
    <a href="#fld-local_jordan.blocks">blocks</a> : jordan_block list
  }
  type <a href="#type-two_adic_compartment">two_adic_compartment</a> = {
    <a href="#fld-two_adic_compartment.startscale">startScale</a> : int,
    <a href="#fld-two_adic_compartment.endscale">endScale</a> : int,
    <a href="#fld-two_adic_compartment.oddity">oddity</a> : int
  }
  type <a href="#type-two_adic_train">two_adic_train</a> = {
    <a href="#fld-two_adic_train.startscale">startScale</a> : int,
    <a href="#fld-two_adic_train.endscale">endScale</a> : int,
    <a href="#fld-two_adic_train.signprod">signProd</a> : int,
    <a href="#fld-two_adic_train.compartments">compartments</a> : two_adic_compartment list
  }
  type <a href="#type-genus_symbol">genus_symbol</a> = {
    <a href="#fld-genus_symbol.rank">rank</a> : int,
    <a href="#fld-genus_symbol.discriminant">discriminant</a> : IntInf.int,
    <a href="#fld-genus_symbol.inertia">inertia</a> : int * int,
    <a href="#fld-genus_symbol.iseven">isEven</a> : bool,
    <a href="#fld-genus_symbol.twoadicblocks">twoAdicBlocks</a> : jordan_block list,
    <a href="#fld-genus_symbol.twoadictrains">twoAdicTrains</a> : two_adic_train list,
    <a href="#fld-genus_symbol.oddsymbols">oddSymbols</a> : local_jordan list
  }
  type <a href="#type-genus_opts">genus_opts</a> = {
    <a href="#fld-genus_opts.maxreps">maxReps</a> : int,
    <a href="#fld-genus_opts.maxsteps">maxSteps</a> : int,
    <a href="#fld-genus_opts.maxprime">maxPrime</a> : IntInf.int
  }
  val <a href="#val-defaultgenusopts">defaultGenusOpts</a> : genus_opts
  val <a href="#val-fromgram">fromGram</a> : IntMat.t -&gt; t
  val <a href="#val-fromratgram">fromRatGram</a> : RatMat.t -&gt; t
  val <a href="#val-frombasis">fromBasis</a> : RatMat.t -&gt; t
  val <a href="#val-frombasiswithinner">fromBasisWithInner</a> : RatMat.t * RatMat.t -&gt; t
  val <a href="#val-rank">rank</a> : t -&gt; int
  val <a href="#val-degree">degree</a> : t -&gt; int
  val <a href="#val-basismatrix">basisMatrix</a> : t -&gt; RatMat.t
  val <a href="#val-innerproductmatrix">innerProductMatrix</a> : t -&gt; RatMat.t
  val <a href="#val-grammatrix">gramMatrix</a> : t -&gt; RatMat.t
  val <a href="#val-intgrammatrix">intGramMatrix</a> : t -&gt; IntMat.t
  val <a href="#val-discriminant">discriminant</a> : t -&gt; Rational.t
  val <a href="#val-isintegral">isIntegral</a> : t -&gt; bool
  val <a href="#val-iseven">isEven</a> : t -&gt; bool
  val <a href="#val-isunimodular">isUnimodular</a> : t -&gt; bool
  val <a href="#val-level">level</a> : t -&gt; IntInf.int
  val <a href="#val-scale">scale</a> : Rational.t * t -&gt; t
  val <a href="#val-lllreduce">lllReduce</a> : t -&gt; t
  val <a href="#val-standardlattice">standardLattice</a> : int -&gt; t
  val <a href="#val-rootlattice">rootLattice</a> : root_type -&gt; t
  val <a href="#val-leechlattice">leechLattice</a> : unit -&gt; t
  val <a href="#val-coxetertoddk12">coxeterToddK12</a> : unit -&gt; t
  val <a href="#val-barneswallbw16">barnesWallBW16</a> : unit -&gt; t
  val <a href="#val-sublattice">sublattice</a> : t * IntMat.t -&gt; t
  val <a href="#val-evensublattice">evenSublattice</a> : t -&gt; t
  val <a href="#val-duallattice">dualLattice</a> : t -&gt; t
  val <a href="#val-overlaylattice">overlayLattice</a> : t * Rational.t vector list -&gt; t
  val <a href="#val-directsum">directSum</a> : t * t -&gt; t
  val <a href="#val-directsumlist">directSumList</a> : t list -&gt; t
  val <a href="#val-tensorproduct">tensorProduct</a> : t * t -&gt; t
  val <a href="#val-index">index</a> : t * t -&gt; IntInf.int
  val <a href="#val-voronoicell">voronoiCell</a> : t -&gt; voronoi_cell
  val <a href="#val-localjordan">localJordan</a> : t * IntInf.int -&gt; local_jordan
  val <a href="#val-genussymbol">genusSymbol</a> : t -&gt; genus_symbol
  val <a href="#val-issamegenus">isSameGenus</a> : t * t -&gt; bool
  val <a href="#val-mass">mass</a> : t -&gt; Rational.t
  val <a href="#val-pneighbours">pNeighbours</a> : t * IntInf.int -&gt; t list
  val <a href="#val-genusrepresentatives">genusRepresentatives</a> : genus_opts -&gt; t -&gt; (t list, t list) MathError.decision
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Exact positive-definite rational lattice in row-basis convention (`G = B * M * B^T`).

### <a name="type-root_type"></a>`root_type`

```sml
datatype root_type =
    RootA of int
  | RootD of int
  | RootE6
  | RootE7
  | RootE8
```

Irreducible root lattice family tag (`A_n`, `D_n`, `E_6`, `E_7`, `E_8`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-roota"></a>`RootA` | `int` | Root lattice `A_n` (`n >= 1`, det `n + 1`). |
| <a name="con-rootd"></a>`RootD` | `int` | Root lattice `D_n` (`n >= 3`, det `4`). |
| <a name="con-roote6"></a>`RootE6` |  | Exceptional root lattice `E_6` (rank `6`, det `3`). |
| <a name="con-roote7"></a>`RootE7` |  | Exceptional root lattice `E_7` (rank `7`, det `2`). |
| <a name="con-roote8"></a>`RootE8` |  | Exceptional even unimodular lattice `E_8` (rank `8`, det `1`). |

### <a name="type-voronoi_cell"></a>`voronoi_cell`

```sml
type voronoi_cell = {
  relevantVectors : IntInf.int vector list,
  vertices : Rational.t vector list,
  coveringRadiusSq : Rational.t
}
```

Exact Voronoi cell of a lattice in lattice basis coordinates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-voronoi_cell.relevantvectors"></a>`relevantVectors` | `IntInf.int vector list` | Facet-defining relevant vectors `v` (`<x, v> <= <v, v>/2`). |
| <a name="fld-voronoi_cell.vertices"></a>`vertices` | `Rational.t vector list` | Exact rational Voronoi vertices in basis coordinates. |
| <a name="fld-voronoi_cell.coveringradiussq"></a>`coveringRadiusSq` | `Rational.t` | Exact squared covering radius `max \|\|u\|\|^2`. |

### <a name="type-jordan_block"></a>`jordan_block`

```sml
type jordan_block = {
  scale : int,
  dim : int,
  sign : int,
  isTypeII : bool,
  detMod8 : int option,
  oddity : int option
}
```

Single `p^scale`\-modular component of a `p`\-adic Jordan decomposition.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jordan_block.scale"></a>`scale` | `int` | `p`\-adic scale valuation `q` (`p^q * f_q`). |
| <a name="fld-jordan_block.dim"></a>`dim` | `int` | Rank `n_q >= 1` of the unimodular Jordan block `f_q`. |
| <a name="fld-jordan_block.sign"></a>`sign` | `int` | Conway-Sloane sign in `{~1, 1}` (`(det/p)` for odd `p`, `(2/det)` for `p = 2`). |
| <a name="fld-jordan_block.istypeii"></a>`isTypeII` | `bool` | `true` for even Type II `2`\-adic blocks, `false` otherwise. |
| <a name="fld-jordan_block.detmod8"></a>`detMod8` | `int option` | `SOME (det(f_q) mod 8)` in `{1, 3, 5, 7}` at `p = 2`, else `NONE`. |
| <a name="fld-jordan_block.oddity"></a>`oddity` | `int option` | `SOME (trace mod 8)` for Type I blocks at `p = 2`, else `NONE`. |

### <a name="type-local_jordan"></a>`local_jordan`

```sml
type local_jordan = {
  prime : IntInf.int,
  blocks : jordan_block list
}
```

Complete `p`\-adic Jordan decomposition of an integral lattice at prime `p`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-local_jordan.prime"></a>`prime` | `IntInf.int` | Local prime `p`. |
| <a name="fld-local_jordan.blocks"></a>`blocks` | `jordan_block list` | Jordan components sorted by strictly increasing [`scale`](#val-scale). |

### <a name="type-two_adic_compartment"></a>`two_adic_compartment`

```sml
type two_adic_compartment = {
  startScale : int,
  endScale : int,
  oddity : int
}
```

Canonical Type I compartment in a `2`\-adic Conway-Sloane genus symbol.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-two_adic_compartment.startscale"></a>`startScale` | `int` | Smallest scale in the compartment. |
| <a name="fld-two_adic_compartment.endscale"></a>`endScale` | `int` | Largest scale in the compartment. |
| <a name="fld-two_adic_compartment.oddity"></a>`oddity` | `int` | Canonical compartment oddity modulo `8`. |

### <a name="type-two_adic_train"></a>`two_adic_train`

```sml
type two_adic_train = {
  startScale : int,
  endScale : int,
  signProd : int,
  compartments : two_adic_compartment list
}
```

Canonical `2`\-adic train after Conway-Sloane sign-walking normalization.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-two_adic_train.startscale"></a>`startScale` | `int` | Leftmost occupied scale in the train. |
| <a name="fld-two_adic_train.endscale"></a>`endScale` | `int` | Rightmost occupied scale in the train. |
| <a name="fld-two_adic_train.signprod"></a>`signProd` | `int` | Invariant sign product in `{~1, 1}` across the train. |
| <a name="fld-two_adic_train.compartments"></a>`compartments` | `two_adic_compartment list` | Normalized Type I compartments inside the train. |

### <a name="type-genus_symbol"></a>`genus_symbol`

```sml
type genus_symbol = {
  rank : int,
  discriminant : IntInf.int,
  inertia : int * int,
  isEven : bool,
  twoAdicBlocks : jordan_block list,
  twoAdicTrains : two_adic_train list,
  oddSymbols : local_jordan list
}
```

Canonical global Conway-Sloane genus symbol of an integral positive-definite lattice.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-genus_symbol.rank"></a>`rank` | `int` | Lattice rank `n`. |
| <a name="fld-genus_symbol.discriminant"></a>`discriminant` | `IntInf.int` | Gram determinant `det(G)`. |
| <a name="fld-genus_symbol.inertia"></a>`inertia` | `int * int` | Sylvester inertia `(n, 0)`. |
| <a name="fld-genus_symbol.iseven"></a>`isEven` | `bool` | Whether the lattice is even integral. |
| <a name="fld-genus_symbol.twoadicblocks"></a>`twoAdicBlocks` | `jordan_block list` | Raw `2`\-adic Jordan decomposition blocks. |
| <a name="fld-genus_symbol.twoadictrains"></a>`twoAdicTrains` | `two_adic_train list` | Canonical sign-walked `2`\-adic train invariants. |
| <a name="fld-genus_symbol.oddsymbols"></a>`oddSymbols` | `local_jordan list` | Canonical `p`\-adic Jordan invariants at all odd `p \| det(G)`. |

### <a name="type-genus_opts"></a>`genus_opts`

```sml
type genus_opts = {
  maxReps : int,
  maxSteps : int,
  maxPrime : IntInf.int
}
```

Budget parameters capping Kneser `p`\-neighbor genus enumeration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-genus_opts.maxreps"></a>`maxReps` | `int` | Maximum distinct isometry classes to collect before stopping. |
| <a name="fld-genus_opts.maxsteps"></a>`maxSteps` | `int` | Maximum neighbor-construction steps across all primes. |
| <a name="fld-genus_opts.maxprime"></a>`maxPrime` | `IntInf.int` | Largest good prime `p` to try when exploring spinor genera. |

### <a name="val-defaultgenusopts"></a>`defaultGenusOpts`

```sml
val defaultGenusOpts : genus_opts
```

Default Kneser genus-enumeration budget (`maxReps = 128`, `maxSteps = 4096`, `maxPrime = 31`).

## Construction and inspection

### <a name="val-fromgram"></a>`fromGram`

```sml
val fromGram : IntMat.t -> t
```

`fromGram gram` constructs a lattice with basis `I_n` and positive-definite integer Gram matrix `gram`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `gram` is not symmetric positive definite, or `DimensionMismatch` if non-square.

**Equivalents** Magma V2.30 `LatticeWithGram`.

### <a name="val-fromratgram"></a>`fromRatGram`

```sml
val fromRatGram : RatMat.t -> t
```

`fromRatGram gram` constructs a rational lattice with basis `I_n` and positive-definite rational Gram matrix `gram`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `gram` is not symmetric positive definite, or `DimensionMismatch` if non-square.

**Equivalents** Magma V2.30 `LatticeWithGram`.

### <a name="val-frombasis"></a>`fromBasis`

```sml
val fromBasis : RatMat.t -> t
```

`fromBasis basis` constructs a Euclidean lattice in `Q^d` spanned by the linearly independent rows of `basis`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `basis` does not have full row rank.

**Equivalents** Magma V2.30 [`Lattice`](../str/Lattice.md).

### <a name="val-frombasiswithinner"></a>`fromBasisWithInner`

```sml
val fromBasisWithInner : RatMat.t * RatMat.t -> t
```

`fromBasisWithInner (basis, inner)` constructs a lattice with row basis `basis` and ambient positive-definite form `inner`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch`, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), or `Singular` on invalid dimensions, form, or rank.

**Equivalents** Magma V2.30 `Lattice(B, M)`.

### <a name="val-rank"></a>`rank`

```sml
val rank : t -> int
```

`rank l` returns the rank `r` of lattice `l`.

**Equivalents** Magma V2.30 `Rank`.

### <a name="val-degree"></a>`degree`

```sml
val degree : t -> int
```

`degree l` returns the ambient space dimension `d` of lattice `l`.

**Equivalents** Magma V2.30 `Degree`.

### <a name="val-basismatrix"></a>`basisMatrix`

```sml
val basisMatrix : t -> RatMat.t
```

`basisMatrix l` returns the `r`\-by-`d` rational row-basis matrix `B` of `l`.

**Equivalents** Magma V2.30 `BasisMatrix`.

### <a name="val-innerproductmatrix"></a>`innerProductMatrix`

```sml
val innerProductMatrix : t -> RatMat.t
```

`innerProductMatrix l` returns the ambient `d`\-by-`d` symmetric inner-product matrix `M` of `l`.

**Equivalents** Magma V2.30 `InnerProductMatrix`.

### <a name="val-grammatrix"></a>`gramMatrix`

```sml
val gramMatrix : t -> RatMat.t
```

`gramMatrix l` returns the exact rational `r`\-by-`r` Gram matrix `G = B * M * B^T` of `l`.

**Equivalents** Magma V2.30 `GramMatrix`.

### <a name="val-intgrammatrix"></a>`intGramMatrix`

```sml
val intGramMatrix : t -> IntMat.t
```

`intGramMatrix l` returns the exact integer Gram matrix of integral lattice `l`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `l` is not integral.

### <a name="val-discriminant"></a>`discriminant`

```sml
val discriminant : t -> Rational.t
```

`discriminant l` returns the exact Gram determinant `det(G)` of `l`.

**Equivalents** Magma V2.30 `Determinant`.

### <a name="val-isintegral"></a>`isIntegral`

```sml
val isIntegral : t -> bool
```

`isIntegral l` returns `true` iff every entry of `gramMatrix l` is an integer.

**Equivalents** Magma V2.30 `IsIntegral`.

### <a name="val-iseven"></a>`isEven`

```sml
val isEven : t -> bool
```

`isEven l` returns `true` iff `l` is integral and every diagonal entry of `gramMatrix l` is even.

**Equivalents** Magma V2.30 `IsEven`.

### <a name="val-isunimodular"></a>`isUnimodular`

```sml
val isUnimodular : t -> bool
```

`isUnimodular l` returns `true` iff `l` is integral with `discriminant l = 1`.

**Equivalents** Magma V2.30 `IsUnimodular`.

### <a name="val-level"></a>`level`

```sml
val level : t -> IntInf.int
```

`level l` returns the smallest positive integer `N` such that `N * G^(-1)` is even integral.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `l` is not integral or has rank `0`.

**Equivalents** Magma V2.30 `Level`.

### <a name="val-scale"></a>`scale`

```sml
val scale : Rational.t * t -> t
```

`scale (c, l)` rescales the inner product and Gram matrix of `l` by positive rational `c > 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c <= 0`.

**Equivalents** Magma V2.30 `ScaledLattice`.

### <a name="val-lllreduce"></a>`lllReduce`

```sml
val lllReduce : t -> t
```

`lllReduce l` returns an isometric basis representation of `l` with LLL-reduced Gram matrix.

**Equivalents** Magma V2.30 `LLL`.

## Standard, root, and exceptional lattices

### <a name="val-standardlattice"></a>`standardLattice`

```sml
val standardLattice : int -> t
```

`standardLattice n` returns the standard Euclidean integer lattice `Z^n` (`n >= 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** Magma V2.30 `StandardLattice`.

### <a name="val-rootlattice"></a>`rootLattice`

```sml
val rootLattice : root_type -> t
```

`rootLattice rt` constructs the exact irreducible root lattice `A_n`, `D_n`, `E_6`, `E_7`, or `E_8`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `RootA n` has `n < 1` or `RootD n` has `n < 3`.

**Equivalents** Magma V2.30 `Lattice("A", n)`, `Lattice("D", n)`, `Lattice("E", k)`.

### <a name="val-leechlattice"></a>`leechLattice`

```sml
val leechLattice : unit -> t
```

`leechLattice ()` constructs the exact 24-dimensional even unimodular Leech lattice `Lambda_24` (det `1`, min norm `4`).

Built algebraically from the extended binary Golay code `G_24` with zero roots.

**Equivalents** Magma V2.30 `Lattice("Lambda", 24)`.

### <a name="val-coxetertoddk12"></a>`coxeterToddK12`

```sml
val coxeterToddK12 : unit -> t
```

`coxeterToddK12 ()` constructs the exact 12-dimensional 3-modular Coxeter-Todd lattice `K_12` (det `729`, min norm `4`, kissing number `756`).

**Equivalents** Magma V2.30 `Lattice("Kappa", 12)`.

### <a name="val-barneswallbw16"></a>`barnesWallBW16`

```sml
val barnesWallBW16 : unit -> t
```

`barnesWallBW16 ()` constructs the exact 16-dimensional 2-modular Barnes-Wall lattice `BW_16` (det `256`, min norm `4`, kissing number `4320`).

**Equivalents** Magma V2.30 `Lattice("Lambda", 16)`.

## Sublattices, duals, overlays, direct sums, and tensor products

### <a name="val-sublattice"></a>`sublattice`

```sml
val sublattice : t * IntMat.t -> t
```

`sublattice (l, coords)` constructs the sublattice of `l` generated by rows of integer coordinate matrix `coords`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `IntMat.cols coords <> rank l`.

**Equivalents** Magma V2.30 [`sub`](../../../rational/sig/RATIONAL.md#val-op-minus).

### <a name="val-evensublattice"></a>`evenSublattice`

```sml
val evenSublattice : t -> t
```

`evenSublattice l` returns the maximal even sublattice `{v in l : <v, v> == 0 (mod 2)}` of integral lattice `l`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `l` is not integral.

**Equivalents** Magma V2.30 `EvenSublattice`.

### <a name="val-duallattice"></a>`dualLattice`

```sml
val dualLattice : t -> t
```

`dualLattice l` returns the dual lattice `L^* = {x in L (x) Q : <x, v> in Z for all v in L}` with Gram `G^(-1)`.

**Equivalents** Magma V2.30 `Dual`.

### <a name="val-overlaylattice"></a>`overlayLattice`

```sml
val overlayLattice : t * Rational.t vector list -> t
```

`overlayLattice (l, glueVecs)` constructs the overlattice `L + sum Z * g_i` from rational basis-coordinate vectors `glueVecs`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if any vector length differs from `rank l`.

**Equivalents** Magma V2.30 [`Lattice`](../str/Lattice.md) overlattice construction.

### <a name="val-directsum"></a>`directSum`

```sml
val directSum : t * t -> t
```

`directSum (l1, l2)` forms the orthogonal direct sum `l1 (+) l2`.

**Equivalents** Magma V2.30 `DirectSum`.

### <a name="val-directsumlist"></a>`directSumList`

```sml
val directSumList : t list -> t
```

`directSumList ls` forms the orthogonal direct sum of all lattices in `ls`.

**Equivalents** Magma V2.30 `DirectSum`.

### <a name="val-tensorproduct"></a>`tensorProduct`

```sml
val tensorProduct : t * t -> t
```

`tensorProduct (l1, l2)` forms the Kronecker tensor product lattice `l1 (x) l2`.

**Equivalents** Magma V2.30 `TensorProduct`.

### <a name="val-index"></a>`index`

```sml
val index : t * t -> IntInf.int
```

`index (superL, subL)` computes the positive integer index `[superL : subL]` when `subL <= superL` of equal rank.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if ambient inner products differ or `subL` is not a sublattice of `superL`, or `DimensionMismatch` if ranks differ.

**Equivalents** Magma V2.30 `Index`.

## Voronoi cell

### <a name="val-voronoicell"></a>`voronoiCell`

```sml
val voronoiCell : t -> voronoi_cell
```

`voronoiCell l` computes the exact relevant vectors, Voronoi vertices, and squared covering radius of `l`.

Enumerates shortest coset representatives across the `2^n - 1` nonzero cosets of `L / 2L` and computes vertices via exact double description.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `rank l = 0` or `Budget` if rank or vertex count exceeds budget.

**Equivalents** Magma V2.30 `VoronoiCell`, `VoronoiRelevantVectors`, `CoveringRadius`.

## Conway-Sloane local Jordan decomposition, genus, and Smith-Minkowski-Siegel mass

### <a name="val-localjordan"></a>`localJordan`

```sml
val localJordan : t * IntInf.int -> local_jordan
```

`localJordan (l, p)` computes the exact `p`\-adic Jordan decomposition of integral lattice `l` at prime `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `l` is not integral or `p` is not prime.

**Equivalents** Magma V2.30 `JordanDecomposition`.

### <a name="val-genussymbol"></a>`genusSymbol`

```sml
val genusSymbol : t -> genus_symbol
```

`genusSymbol l` computes the canonical Conway-Sloane global genus symbol of integral lattice `l`.

Normalizes `2`\-adic trains and compartments via Conway-Sloane sign-walking so two integral lattices share a genus iff their symbols agree.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `l` is not integral.

**Equivalents** Magma V2.30 `Genus`, `GenusSymbol`.

### <a name="val-issamegenus"></a>`isSameGenus`

```sml
val isSameGenus : t * t -> bool
```

`isSameGenus (l1, l2)` tests whether integral lattices `l1` and `l2` belong to the same global Conway-Sloane genus.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if either lattice is not integral.

**Equivalents** Magma V2.30 `IsSameGenus`.

### <a name="val-mass"></a>`mass`

```sml
val mass : t -> Rational.t
```

`mass l` computes the exact Smith-Minkowski-Siegel mass `sum_{[M] in gen(L)} 1 / |Aut(M)|` as an exact [`Rational.t`](../../../rational/sig/RATIONAL.md#type-t).

Uses Conway-Sloane's exact `p`\-mass formula with exact Bernoulli numbers and Dirichlet `L`\-values.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `rank l = 0` or `Budget` if Dirichlet conductor exceeds budget.

**Equivalents** Magma V2.30 `Mass`.

## Kneser \`p\`-neighbor method and certified genus enumeration

### <a name="val-pneighbours"></a>`pNeighbours`

```sml
val pNeighbours : t * IntInf.int -> t list
```

`pNeighbours (l, p)` returns all non-isometric Kneser `p`\-neighbor lattices of integral lattice `l` at good prime `p`.

Requires odd prime `p` not dividing `det(G)` (or `p = 2` for an even lattice with odd `det(G)`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid `l` or bad prime `p`, or `Budget` if projective space exceeds budget.

**Equivalents** Magma V2.30 `Neighbours`.

### <a name="val-genusrepresentatives"></a>`genusRepresentatives`

```sml
val genusRepresentatives : genus_opts -> t -> (t list, t list) MathError.decision
```

`genusRepresentatives opts l` enumerates all isometry classes in the genus of `l` via Kneser `p`\-neighbors certified by `mass l`.

Returns `MathError.Decided reps` once `sum_{M in reps} 1 / |Aut(M)| = mass l`, or [`MathError.Undetermined`](../../algebra/sig/MATH_ERROR.md#con-undetermined) if `opts` budget is reached first.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `l` is not integral or `rank l = 0`.

**Equivalents** Magma V2.30 `GenusRepresentatives`.

---

<sub>Generated by runedoc from lib/math/linalg/lattice\_ext\_sig.sml; do not edit.</sub>

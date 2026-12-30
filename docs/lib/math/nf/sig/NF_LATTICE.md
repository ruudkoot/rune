# signature NF_LATTICE

[Number Fields](../README.md) &rsaquo; Mathematics &rsaquo; **NF_LATTICE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 43 of 43 entries documented |
| Tests | not listed |
| Source | [lib/math/nf/nf\_lattice\_sig.sml](../../../../../lib/math/nf/nf_lattice_sig.sml) |

## Synopsis

```sml
signature NF_LATTICE
structure NfLattice :> NF_LATTICE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NfLattice`](../str/NfLattice.md) |  | [lib/math/nf/nf\_lattice.sml](../../../../../lib/math/nf/nf_lattice.sml) |

Quadratic and Hermitian lattices over maximal orders `O_K` of algebraic
number fields following Markus Kirschmer's algorithms and Magma V2.30
Chapter `H32`.

Uses Rune's global Magma/GAP row-vector convention: a full-rank `O_K`\-lattice
`L = sum_{i=0}^{n-1} a_i * v_i` inside a non-degenerate `n`\-dimensional
quadratic or Hermitian `K`\-space `(V, Phi)` is represented by a Dedekind
pseudobasis `[(a_0, v_0), ..., (a_{n-1}, v_{n-1})]` together with the
ambient Gram matrix `Phi` (`Phi = sigma(Phi)^T`, pairing
`Phi(u, v) = u * Phi * sigma(v)^T`). Provides exact ideal invariants
(Steinitz, volume, scale, norm, dual), real-ball definiteness certification,
exact `Z`\-trace lattices, Fincke-Pohst short vectors, `O_K`\-linear
automorphism groups and isometry testing via Plesken-Souvignier with
auxiliary endomorphism forms, local `pr`\-adic Jordan decompositions and
global genera, exact Kirschmer-Shimura-Siegel masses, and mass-certified
Kneser `pr`\-neighbor genus enumeration.

**Equivalents** Magma V2.30 `H32` (`NumberFieldLattice`, `QuadraticSpace`,
`HermitianSpace`, `PseudoBasis`, `GramMatrix`, `Volume`, `Scale`, `Norm`,
`Dual`, `IsDefinite`, `TraceLattice`, `ShortVectors`, `AutomorphismGroup`,
`IsIsometric`, `JordanDecomposition`, `Genus`, `IsSameGenus`, `Mass`,
`Neighbours`, `GenusRepresentatives`).

## Contents

[Types](#types) &middot;
[Construction and pseudobasis operations](#construction-and-pseudobasis-operations) &middot;
[Definiteness, trace lattice, short vectors, automorphisms, and isometry](#definiteness-trace-lattice-short-vectors-automorphisms-and-isometry) &middot;
[Local Jordan decompositions, genus, and exact mass](#local-jordan-decompositions-genus-and-exact-mass) &middot;
[Kneser \`pr\`-neighbors and mass-certified genus enumeration](#kneser-pr-neighbors-and-mass-certified-genus-enumeration)

## Interface

<pre>
signature NF_LATTICE =
sig
  datatype <a href="#type-form_kind">form_kind</a> =
      <a href="#con-quadratic">Quadratic</a>
    | <a href="#con-hermitian">Hermitian</a>
  datatype <a href="#type-prime_split">prime_split</a> =
      <a href="#con-quadraticprime">QuadraticPrime</a>
    | <a href="#con-split">Split</a>
    | <a href="#con-inert">Inert</a>
    | <a href="#con-ramified">Ramified</a>
  type <a href="#type-t">t</a>
  type <a href="#type-nf_lattice">nf_lattice</a> = t
  type <a href="#type-local_jordan_block">local_jordan_block</a> = {
    <a href="#fld-local_jordan_block.scale">scale</a> : int,
    <a href="#fld-local_jordan_block.dim">dim</a> : int,
    <a href="#fld-local_jordan_block.sign">sign</a> : int,
    <a href="#fld-local_jordan_block.normval">normVal</a> : int,
    <a href="#fld-local_jordan_block.weightval">weightVal</a> : int option,
    <a href="#fld-local_jordan_block.iseven">isEven</a> : bool
  }
  type <a href="#type-local_jordan">local_jordan</a> = {
    <a href="#fld-local_jordan.prime">prime</a> : Nf.prime_ideal,
    <a href="#fld-local_jordan.split">split</a> : prime_split,
    <a href="#fld-local_jordan.blocks">blocks</a> : local_jordan_block list
  }
  type <a href="#type-genus_symbol">genus_symbol</a> = {
    <a href="#fld-genus_symbol.kind">kind</a> : form_kind,
    <a href="#fld-genus_symbol.rank">rank</a> : int,
    <a href="#fld-genus_symbol.volumeideal">volumeIdeal</a> : Ideal.t,
    <a href="#fld-genus_symbol.scaleideal">scaleIdeal</a> : Ideal.t,
    <a href="#fld-genus_symbol.normideal">normIdeal</a> : Ideal.t,
    <a href="#fld-genus_symbol.isdefinite">isDefinite</a> : bool,
    <a href="#fld-genus_symbol.localsymbols">localSymbols</a> : local_jordan list
  }
  type <a href="#type-auto_group">auto_group</a> = {
    <a href="#fld-auto_group.order">order</a> : IntInf.int,
    <a href="#fld-auto_group.generators">generators</a> : Nf.elt vector vector list
  }
  type <a href="#type-neighbor_opts">neighbor_opts</a> = {
    <a href="#fld-neighbor_opts.maxclasses">maxClasses</a> : int,
    <a href="#fld-neighbor_opts.maxneighbors">maxNeighbors</a> : int,
    <a href="#fld-neighbor_opts.math">math</a> : MathBudget.t
  }
  val <a href="#val-defaultneighboropts">defaultNeighborOpts</a> : neighbor_opts
  val <a href="#val-quadraticlattice">quadraticLattice</a> : {
    <a href="#fld-quadraticlattice.nf">nf</a> : Nf.t,
    <a href="#fld-quadraticlattice.gram">gram</a> : Nf.elt vector vector,
    <a href="#fld-quadraticlattice.pseudobasis">pseudoBasis</a> : (Ideal.t * Nf.elt vector) list option
  } -&gt; t
  val <a href="#val-hermitianlattice">hermitianLattice</a> : {
    <a href="#fld-hermitianlattice.nf">nf</a> : Nf.t,
    <a href="#fld-hermitianlattice.involution">involution</a> : Nf.elt -&gt; Nf.elt,
    <a href="#fld-hermitianlattice.gram">gram</a> : Nf.elt vector vector,
    <a href="#fld-hermitianlattice.pseudobasis">pseudoBasis</a> : (Ideal.t * Nf.elt vector) list option
  } -&gt; t
  val <a href="#val-freequadraticlattice">freeQuadraticLattice</a> : Nf.t * Nf.elt vector vector -&gt; t
  val <a href="#val-freehermitianlattice">freeHermitianLattice</a> : Nf.t * (Nf.elt -&gt; Nf.elt) * Nf.elt vector vector -&gt; t
  val <a href="#val-rank">rank</a> : t -&gt; int
  val <a href="#val-basefield">baseField</a> : t -&gt; Nf.t
  val <a href="#val-formkind">formKind</a> : t -&gt; form_kind
  val <a href="#val-grammatrix">gramMatrix</a> : t -&gt; Nf.elt vector vector
  val <a href="#val-pseudobasis">pseudoBasis</a> : t -&gt; (Ideal.t * Nf.elt vector) list
  val <a href="#val-steinitzclass">steinitzClass</a> : t -&gt; Ideal.t
  val <a href="#val-isfree">isFree</a> : t -&gt; bool
  val <a href="#val-volumeideal">volumeIdeal</a> : t -&gt; Ideal.t
  val <a href="#val-scaleideal">scaleIdeal</a> : t -&gt; Ideal.t
  val <a href="#val-normideal">normIdeal</a> : t -&gt; Ideal.t
  val <a href="#val-isintegral">isIntegral</a> : t -&gt; bool
  val <a href="#val-ismodular">isModular</a> : t -&gt; bool
  val <a href="#val-isunimodular">isUnimodular</a> : t -&gt; bool
  val <a href="#val-duallattice">dualLattice</a> : t -&gt; t
  val <a href="#val-directsum">directSum</a> : t * t -&gt; t
  val <a href="#val-scale">scale</a> : t * Nf.elt -&gt; t
  val <a href="#val-rescaleideal">rescaleIdeal</a> : t * Ideal.t -&gt; t
  val <a href="#val-isdefinite">isDefinite</a> : t -&gt; bool
  val <a href="#val-tracelattice">traceLattice</a> : t -&gt; LatticeExt.t
  val <a href="#val-shortvectors">shortVectors</a> : {
    <a href="#fld-shortvectors.lattice">lattice</a> : t,
    <a href="#fld-shortvectors.bound">bound</a> : Rational.t,
    <a href="#fld-shortvectors.maxvecs">maxVecs</a> : int option
  } -&gt; (Nf.elt vector * Rational.t) list
  val <a href="#val-automorphismgroup">automorphismGroup</a> : t -&gt; auto_group
  val <a href="#val-automorphismorder">automorphismOrder</a> : t -&gt; IntInf.int
  val <a href="#val-isisometric">isIsometric</a> : t * t -&gt; Nf.elt vector vector option
  val <a href="#val-localjordan">localJordan</a> : t * Nf.prime_ideal -&gt; local_jordan_block list
  val <a href="#val-genus">genus</a> : t -&gt; genus_symbol
  val <a href="#val-issamegenus">isSameGenus</a> : t * t -&gt; bool
  val <a href="#val-mass">mass</a> : t -&gt; Rational.t
  val <a href="#val-pneighbours">pNeighbours</a> : t * Nf.prime_ideal -&gt; t list
  val <a href="#val-genusrepresentatives">genusRepresentatives</a> : neighbor_opts -&gt; t -&gt; (t list, t list) MathError.decision
end
</pre>

## Types

### <a name="type-form_kind"></a>`form_kind`

```sml
datatype form_kind =
    Quadratic
  | Hermitian
```

Ambient sesquilinear form kind: symmetric bilinear ([`Quadratic`](#con-quadratic)) or involution-Hermitian ([`Hermitian`](#con-hermitian)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-quadratic"></a>`Quadratic` |  | Symmetric bilinear form `Phi = Phi^T` over `K` (`sigma = id`). |
| <a name="con-hermitian"></a>`Hermitian` |  | Hermitian form `Phi = sigma(Phi)^T` with respect to an order-2 field involution `sigma`. |

### <a name="type-prime_split"></a>`prime_split`

```sml
datatype prime_split =
    QuadraticPrime
  | Split
  | Inert
  | Ramified
```

Local splitting behavior of a finite prime ideal `pr` in a Hermitian extension `E / F` (or [`QuadraticPrime`](#con-quadraticprime) for quadratic lattices).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-quadraticprime"></a>`QuadraticPrime` |  | Finite prime ideal of the base field of a quadratic lattice. |
| <a name="con-split"></a>`Split` |  | Prime ideal `pr` of `E` with `sigma(pr) <> pr` (split over `F`). |
| <a name="con-inert"></a>`Inert` |  | Prime ideal `pr` of `E` with `sigma(pr) = pr` and nontrivial residue Frobenius. |
| <a name="con-ramified"></a>`Ramified` |  | Prime ideal `pr` of `E` with `sigma(pr) = pr` and trivial residue action. |

### <a name="type-t"></a>`t`

```sml
type t
```

Full-rank `O_K`\-lattice inside a non-degenerate quadratic or Hermitian `K`\-space.

### <a name="type-nf_lattice"></a>`nf_lattice`

```sml
type nf_lattice = t
```

Alias for [`t`](#type-t) matching Magma's `LatNF` / [`nf_lattice`](#type-nf_lattice) terminology.

### <a name="type-local_jordan_block"></a>`local_jordan_block`

```sml
type local_jordan_block = {
  scale : int,
  dim : int,
  sign : int,
  normVal : int,
  weightVal : int option,
  isEven : bool
}
```

Single `pr^scale`\-modular component of a local `pr`\-adic Jordan decomposition.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-local_jordan_block.scale"></a>`scale` | `int` | Local `pr`\-adic scale valuation `s` (`pr^s`\-modular). |
| <a name="fld-local_jordan_block.dim"></a>`dim` | `int` | Rank `n_s >= 1` of this Jordan component. |
| <a name="fld-local_jordan_block.sign"></a>`sign` | `int` | Local determinant character in `{~1, 1}` (`1` where trivial or unramified). |
| <a name="fld-local_jordan_block.normval"></a>`normVal` | `int` | Local `pr`\-adic norm ideal valuation `v_pr(n(L_s))`. |
| <a name="fld-local_jordan_block.weightval"></a>`weightVal` | `int option` | `SOME v_pr(w(L_s))` for dyadic quadratic blocks, `NONE` otherwise. |
| <a name="fld-local_jordan_block.iseven"></a>`isEven` | `bool` | `true` for even / subnormal blocks (`n(L_s) subsetneq s(L_s)` at dyadic primes or odd-scale Hermitian). |

### <a name="type-local_jordan"></a>`local_jordan`

```sml
type local_jordan = {
  prime : Nf.prime_ideal,
  split : prime_split,
  blocks : local_jordan_block list
}
```

Complete local Jordan invariant descriptor at a single prime ideal `pr`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-local_jordan.prime"></a>`prime` | `Nf.prime_ideal` | Finite prime ideal `pr` of `O_K`. |
| <a name="fld-local_jordan.split"></a>`split` | `prime_split` | Splitting type of `pr`. |
| <a name="fld-local_jordan.blocks"></a>`blocks` | `local_jordan_block list` | Jordan blocks sorted by strictly increasing [`scale`](#val-scale). |

### <a name="type-genus_symbol"></a>`genus_symbol`

```sml
type genus_symbol = {
  kind : form_kind,
  rank : int,
  volumeIdeal : Ideal.t,
  scaleIdeal : Ideal.t,
  normIdeal : Ideal.t,
  isDefinite : bool,
  localSymbols : local_jordan list
}
```

Global genus descriptor collecting form invariants and local Jordan symbols at all bad and dyadic primes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-genus_symbol.kind"></a>`kind` | `form_kind` | Form kind ([`Quadratic`](#con-quadratic) or [`Hermitian`](#con-hermitian)). |
| <a name="fld-genus_symbol.rank"></a>`rank` | `int` | Lattice rank `n`. |
| <a name="fld-genus_symbol.volumeideal"></a>`volumeIdeal` | `Ideal.t` | Exact volume (discriminant) fractional ideal `v(L)`. |
| <a name="fld-genus_symbol.scaleideal"></a>`scaleIdeal` | `Ideal.t` | Exact scale fractional ideal `s(L)`. |
| <a name="fld-genus_symbol.normideal"></a>`normIdeal` | `Ideal.t` | Exact norm fractional ideal `n(L)`. |
| <a name="fld-genus_symbol.isdefinite"></a>`isDefinite` | `bool` | Whether the lattice is totally positive definite. |
| <a name="fld-genus_symbol.localsymbols"></a>`localSymbols` | `local_jordan list` | Local Jordan data at all primes dividing `2 * disc * v(L)`. |

### <a name="type-auto_group"></a>`auto_group`

```sml
type auto_group = {
  order : IntInf.int,
  generators : Nf.elt vector vector list
}
```

Finite `O_K`\-linear automorphism group `Aut_{O_K}(L)` acting on rows by right multiplication (`U * Phi * U^* = Phi`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-auto_group.order"></a>`order` | `IntInf.int` | Exact finite order `\|Aut_{O_K}(L)\|`. |
| <a name="fld-auto_group.generators"></a>`generators` | `Nf.elt vector vector list` | Generating `n`\-by-`n` matrices `U in GL_n(K)` preserving `L` and `Phi`. |

### <a name="type-neighbor_opts"></a>`neighbor_opts`

```sml
type neighbor_opts = {
  maxClasses : int,
  maxNeighbors : int,
  math : MathBudget.t
}
```

Explicit resource budget capping Kneser `pr`\-neighbor genus enumeration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-neighbor_opts.maxclasses"></a>`maxClasses` | `int` | Maximum distinct isometry classes to collect before returning `Undetermined`. |
| <a name="fld-neighbor_opts.maxneighbors"></a>`maxNeighbors` | `int` | Maximum candidate `pr`\-neighbors to construct across all primes. |
| <a name="fld-neighbor_opts.math"></a>`math` | `MathBudget.t` | Underlying arithmetic and iteration resource budget. |

### <a name="val-defaultneighboropts"></a>`defaultNeighborOpts`

```sml
val defaultNeighborOpts : neighbor_opts
```

Default Kneser genus-enumeration budget (`maxClasses = 64`, `maxNeighbors = 2048`, `math = MathBudget.default`).

## Construction and pseudobasis operations

### <a name="val-quadraticlattice"></a>`quadraticLattice`

```sml
val quadraticLattice : {
  nf : Nf.t,
  gram : Nf.elt vector vector,
  pseudoBasis : (Ideal.t * Nf.elt vector) list option
} -> t
```

`quadraticLattice {nf, gram, pseudoBasis}` constructs a quadratic `O_K`\-lattice over `nf`.

Defaults to the free lattice `O_K^n` when `pseudoBasis = NONE`; validates that `gram` is symmetric and non-degenerate.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` on non-square `gram` or mismatched vector lengths, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `gram` is asymmetric or a coefficient ideal is zero, or `Singular` if `gram` or `pseudoBasis` is degenerate.

**Equivalents** Magma V2.30 `NumberFieldLattice`, `QuadraticSpace`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quadraticlattice.nf"></a>`nf` | `Nf.t` |  |
| <a name="fld-quadraticlattice.gram"></a>`gram` | `Nf.elt vector vector` |  |
| <a name="fld-quadraticlattice.pseudobasis"></a>`pseudoBasis` | `(Ideal.t * Nf.elt vector) list option` |  |

### <a name="val-hermitianlattice"></a>`hermitianLattice`

```sml
val hermitianLattice : {
  nf : Nf.t,
  involution : Nf.elt -> Nf.elt,
  gram : Nf.elt vector vector,
  pseudoBasis : (Ideal.t * Nf.elt vector) list option
} -> t
```

`hermitianLattice {nf, involution, gram, pseudoBasis}` constructs a Hermitian `O_K`\-lattice over `nf`.

Validates that `involution` is a nontrivial order-2 automorphism of `O_K` and `gram = sigma(gram)^T` is non-degenerate; defaults to free `O_K^n` when `pseudoBasis = NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `involution` is not a nontrivial field involution or `gram` is not Hermitian, `DimensionMismatch` on ragged dimensions, or `Singular` if `gram` or `pseudoBasis` is degenerate.

**Equivalents** Magma V2.30 `NumberFieldLattice`, `HermitianSpace`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hermitianlattice.nf"></a>`nf` | `Nf.t` |  |
| <a name="fld-hermitianlattice.involution"></a>`involution` | `Nf.elt -> Nf.elt` |  |
| <a name="fld-hermitianlattice.gram"></a>`gram` | `Nf.elt vector vector` |  |
| <a name="fld-hermitianlattice.pseudobasis"></a>`pseudoBasis` | `(Ideal.t * Nf.elt vector) list option` |  |

### <a name="val-freequadraticlattice"></a>`freeQuadraticLattice`

```sml
val freeQuadraticLattice : Nf.t * Nf.elt vector vector -> t
```

`freeQuadraticLattice (nf, gram)` constructs the free quadratic lattice `O_K^n` with symmetric non-degenerate Gram matrix `gram`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Singular` on invalid `gram`.

**Equivalents** Magma V2.30 `NumberFieldLattice`.

### <a name="val-freehermitianlattice"></a>`freeHermitianLattice`

```sml
val freeHermitianLattice : Nf.t * (Nf.elt -> Nf.elt) * Nf.elt vector vector -> t
```

`freeHermitianLattice (nf, involution, gram)` constructs the free Hermitian lattice `O_K^n` with involution `involution` and Gram `gram`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Singular` on invalid `involution` or `gram`.

**Equivalents** Magma V2.30 `NumberFieldLattice`.

### <a name="val-rank"></a>`rank`

```sml
val rank : t -> int
```

`rank l` returns the `O_K`\-rank `n` of lattice `l`.

**Equivalents** Magma V2.30 `Rank`.

### <a name="val-basefield"></a>`baseField`

```sml
val baseField : t -> Nf.t
```

`baseField l` returns the underlying number field `K` of lattice `l`.

**Equivalents** Magma V2.30 `BaseRing`.

### <a name="val-formkind"></a>`formKind`

```sml
val formKind : t -> form_kind
```

`formKind l` returns [`Quadratic`](#con-quadratic) or [`Hermitian`](#con-hermitian).

### <a name="val-grammatrix"></a>`gramMatrix`

```sml
val gramMatrix : t -> Nf.elt vector vector
```

`gramMatrix l` returns the ambient `n`\-by-`n` Gram matrix `Phi` of lattice `l`.

**Equivalents** Magma V2.30 `InnerProductMatrix`, `GramMatrix`.

### <a name="val-pseudobasis"></a>`pseudoBasis`

```sml
val pseudoBasis : t -> (Ideal.t * Nf.elt vector) list
```

`pseudoBasis l` returns the Dedekind pseudobasis `[(a_0, v_0), ..., (a_{n-1}, v_{n-1})]` of lattice `l`.

**Equivalents** Magma V2.30 `PseudoBasis`.

### <a name="val-steinitzclass"></a>`steinitzClass`

```sml
val steinitzClass : t -> Ideal.t
```

`steinitzClass l` returns a fractional ideal representing the Steinitz class `prod a_i` of lattice `l`.

**Equivalents** Magma V2.30 `SteinitzClass`.

### <a name="val-isfree"></a>`isFree`

```sml
val isFree : t -> bool
```

`isFree l` returns `true` iff `l` is a free `O_K`\-module (equivalently `steinitzClass l` is principal or `rank l = 0`).

**Equivalents** Magma V2.30 `IsFree`.

### <a name="val-volumeideal"></a>`volumeIdeal`

```sml
val volumeIdeal : t -> Ideal.t
```

`volumeIdeal l` computes the exact volume (discriminant) fractional ideal `det(B * Phi * sigma(B)^T) * prod (a_i * sigma(a_i))` of `l`.

**Equivalents** Magma V2.30 `Volume`.

### <a name="val-scaleideal"></a>`scaleIdeal`

```sml
val scaleIdeal : t -> Ideal.t
```

`scaleIdeal l` computes the exact scale fractional ideal `s(l) = <Phi(x, y) : x, y in l>` of `l`.

**Equivalents** Magma V2.30 `Scale`.

### <a name="val-normideal"></a>`normIdeal`

```sml
val normIdeal : t -> Ideal.t
```

`normIdeal l` computes the exact norm fractional ideal `n(l) = <Phi(x, x) : x in l>` of `l`.

**Equivalents** Magma V2.30 `Norm`.

### <a name="val-isintegral"></a>`isIntegral`

```sml
val isIntegral : t -> bool
```

`isIntegral l` returns `true` iff `scaleIdeal l` is contained in `O_K`.

**Equivalents** Magma V2.30 `IsIntegral`.

### <a name="val-ismodular"></a>`isModular`

```sml
val isModular : t -> bool
```

`isModular l` returns `true` iff `l` is `s(l)`\-modular (`volumeIdeal l = scaleIdeal(l)^n` or `rank l = 0`).

**Equivalents** Magma V2.30 `IsModular`.

### <a name="val-isunimodular"></a>`isUnimodular`

```sml
val isUnimodular : t -> bool
```

`isUnimodular l` returns `true` iff `l` is integral with `volumeIdeal l = O_K`.

**Equivalents** Magma V2.30 `IsUnimodular`.

### <a name="val-duallattice"></a>`dualLattice`

```sml
val dualLattice : t -> t
```

`dualLattice l` computes the exact dual lattice `l^# = {x in V : Phi(x, l) <= O_K}`.

**Equivalents** Magma V2.30 `Dual`.

### <a name="val-directsum"></a>`directSum`

```sml
val directSum : t * t -> t
```

`directSum (l1, l2)` forms the orthogonal direct sum `l1 (+) l2` over a common base field and form kind.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if base fields, form kinds, or involutions differ.

**Equivalents** Magma V2.30 `DirectSum`.

### <a name="val-scale"></a>`scale`

```sml
val scale : t * Nf.elt -> t
```

`scale (l, alpha)` rescales the ambient Gram matrix `Phi |-> alpha * Phi` by nonzero `alpha` (fixed by `sigma` for Hermitian lattices).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `alpha = 0` or `sigma(alpha) <> alpha`.

**Equivalents** Magma V2.30 `Rescale`.

### <a name="val-rescaleideal"></a>`rescaleIdeal`

```sml
val rescaleIdeal : t * Ideal.t -> t
```

`rescaleIdeal (l, a)` replaces lattice `l` by `a * l` (multiplying every coefficient ideal by nonzero fractional ideal `a`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `a` is the zero ideal.

**Equivalents** Magma V2.30 `a * L`.

## Definiteness, trace lattice, short vectors, automorphisms, and isometry

### <a name="val-isdefinite"></a>`isDefinite`

```sml
val isDefinite : t -> bool
```

`isDefinite l` certifies via [`RealBall`](../../realinf/str/RealBall.md) Sylvester minors whether `l` is totally positive definite.

Requires totally real `K` for quadratic lattices or a CM field `E` with complex-conjugation involution for Hermitian lattices.

**Equivalents** Magma V2.30 `IsDefinite`.

### <a name="val-tracelattice"></a>`traceLattice`

```sml
val traceLattice : t -> LatticeExt.t
```

`traceLattice l` builds the exact rational `Z`\-lattice of rank `n * [K : Q]` with Gram matrix `Tr_{K/Q}(Phi(u_i, u_j))` on a `Z`\-basis of `l`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `l` is not totally positive definite.

**Equivalents** Magma V2.30 `TraceLattice`.

### <a name="val-shortvectors"></a>`shortVectors`

```sml
val shortVectors : {
  lattice : t,
  bound : Rational.t,
  maxVecs : int option
} -> (Nf.elt vector * Rational.t) list
```

`shortVectors {lattice, bound, maxVecs}` enumerates nonzero half-space vectors in `lattice` of trace norm `<= bound`.

Uses exact Fincke-Pohst enumeration on `traceLattice lattice`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lattice` is not definite or `bound < 0`.

**Equivalents** Magma V2.30 `ShortVectors`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shortvectors.lattice"></a>`lattice` | `t` |  |
| <a name="fld-shortvectors.bound"></a>`bound` | `Rational.t` |  |
| <a name="fld-shortvectors.maxvecs"></a>`maxVecs` | `int option` |  |

### <a name="val-automorphismgroup"></a>`automorphismGroup`

```sml
val automorphismGroup : t -> auto_group
```

`automorphismGroup l` computes the exact finite `O_K`\-linear automorphism group `Aut_{O_K}(l)`.

Uses [`Lattice.qfAuto`](../../linalg/sig/LATTICE.md#val-qfauto) on the trace lattice augmented with auxiliary `O_K`\-basis multiplication forms.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `l` is not totally positive definite.

**Equivalents** Magma V2.30 `AutomorphismGroup`.

### <a name="val-automorphismorder"></a>`automorphismOrder`

```sml
val automorphismOrder : t -> IntInf.int
```

`automorphismOrder l` returns the exact finite order `|Aut_{O_K}(l)|` of definite lattice `l`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `l` is not totally positive definite.

**Equivalents** Magma V2.30 `AutomorphismGroup` order.

### <a name="val-isisometric"></a>`isIsometric`

```sml
val isIsometric : t * t -> Nf.elt vector vector option
```

`isIsometric (l1, l2)` tests whether definite lattices `l1` and `l2` are `O_K`\-isometric.

Returns `SOME U` (`U in GL_n(K)` mapping `l1` onto `l2` on the right with `U * Phi_2 * sigma(U)^T = Phi_1`) or `NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if either lattice is not totally positive definite.

**Equivalents** Magma V2.30 `IsIsometric`.

## Local Jordan decompositions, genus, and exact mass

### <a name="val-localjordan"></a>`localJordan`

```sml
val localJordan : t * Nf.prime_ideal -> local_jordan_block list
```

`localJordan (l, pr)` computes the local `pr`\-adic Jordan decomposition of lattice `l` at prime ideal `pr`.

Includes dyadic scale, norm, and weight invariants for quadratic lattices and split/inert/ramified blocks for Hermitian lattices.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `pr` is invalid for `baseField l`.

**Equivalents** Magma V2.30 `JordanDecomposition`.

### <a name="val-genus"></a>`genus`

```sml
val genus : t -> genus_symbol
```

`genus l` computes the global genus descriptor of `l` across all bad and dyadic primes.

**Equivalents** Magma V2.30 `Genus`.

### <a name="val-issamegenus"></a>`isSameGenus`

```sml
val isSameGenus : t * t -> bool
```

`isSameGenus (l1, l2)` tests whether lattices `l1` and `l2` belong to the same global genus.

Checks form kind, base field, archimedean signature, and exact local isometry at every finite prime including dyadic primes.

**Equivalents** Magma V2.30 `IsSameGenus`.

### <a name="val-mass"></a>`mass`

```sml
val mass : t -> Rational.t
```

`mass l` computes the exact Kirschmer-Shimura-Siegel mass `sum_{[M] in gen(l)} 1 / |Aut_{O_K}(M)|`.

Supports definite quadratic lattices over totally real fields and definite Hermitian lattices over imaginary quadratic fields.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `l` is not definite or `rank l = 0`, `Unsupported` for unsupported base-field / L-value regimes, or `Budget` if an evaluation budget is exceeded.

**Equivalents** Magma V2.30 `Mass`.

## Kneser \`pr\`-neighbors and mass-certified genus enumeration

### <a name="val-pneighbours"></a>`pNeighbours`

```sml
val pNeighbours : t * Nf.prime_ideal -> t list
```

`pNeighbours (l, pr)` returns all distinct non-isometric Kneser `pr`\-neighbors of `l` at good prime `pr`.

Requires `pr` not dividing `2 * v(l)` for quadratic or inert Hermitian lattices, and `pr` not dividing `v(l)` for split Hermitian lattices.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `l` is not integral, `rank l < 2`, or `pr` is not a good neighbor prime, or `Budget` if the projective isotropic space exceeds [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 `Neighbours`.

### <a name="val-genusrepresentatives"></a>`genusRepresentatives`

```sml
val genusRepresentatives : neighbor_opts -> t -> (t list, t list) MathError.decision
```

`genusRepresentatives opts l` enumerates all isometry classes in `gen(l)` via Kneser `pr`\-neighbors certified by `mass l`.

Returns `MathError.Decided reps` once `sum 1 / |Aut(L_i)| = mass l`, or `MathError.Undetermined {reason, partial}` if `opts` budget is reached first.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `l` is not definite integral or `rank l = 0`.

**Equivalents** Magma V2.30 `GenusRepresentatives`.

---

<sub>Generated by runedoc from lib/math/nf/nf\_lattice\_sig.sml; do not edit.</sub>

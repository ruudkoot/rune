# signature MOD_RNG

[Linear Algebra](../README.md) &rsaquo; Mathematics &rsaquo; **MOD_RNG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 49 of 49 entries documented |
| Tests | not listed |
| Source | [lib/math/linalg/mod\_rng\_sig.sml](../../../../../lib/math/linalg/mod_rng_sig.sml) |

## Synopsis

```sml
signature MOD_RNG
structure ModRng :> MOD_RNG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ModRng`](../str/ModRng.md) | Free and finitely generated `R`\-modules over Euclidean domains `'a RingCtx.euclidean_ctx` (including `Z` and `K[x]`) and free modules over general unital rings `'a RingCtx.ring_ctx` (Magma V2.30 `H59`\-`H60`). | [lib/math/linalg/mod\_rng.sml](../../../../../lib/math/linalg/mod_rng.sml) |

Free and finitely generated `R`\-modules over Euclidean domains
`'a RingCtx.euclidean_ctx` (including `Z` via [`IntMat`](../str/IntMat.md) and `K[x]`) and free
modules over general rings `'a RingCtx.ring_ctx` (Magma V2.30 `H59`\-`H60`).

Represents finitely generated modules uniformly as `S / Q` (`Q <= S <= R^n`)
with canonical row-HNF generator and relation lattices, providing exact
membership, coordinates, sums, intersections ([`meet`](#val-meet)), quotients, ascending
invariant factors and elementary divisors via [`MatCtx.snfEuclidean`](../sig/MAT_CTX.md#val-snfeuclidean), torsion
submodules, `Hom` modules, kernels, images, and direct sums.

**Equivalents** Magma V2.30 `H59`\-`H60` (`RModule`, `RSpace`, [`sub`](../../../rational/sig/RATIONAL.md#val-op-minus), `quo`,
[`meet`](#val-meet), `Invariants`, `ElementaryDivisors`, `TorsionSubmodule`, `IsFree`,
`Rank`, `Hom`, `Kernel`, `Image`, `DirectSum`).

## Contents

[Types](#types) &middot;
[Construction over Euclidean domains and Z](#construction-over-euclidean-domains-and-z) &middot;
[Inspection, invariants, and element operations](#inspection-invariants-and-element-operations) &middot;
[Submodules, torsion, sums, meets, quotients, and direct sums](#submodules-torsion-sums-meets-quotients-and-direct-sums) &middot;
[Homomorphisms, kernels, images, and Hom\_R(M\_1, M\_2)](#homomorphisms-kernels-images-and-homrm1-m2) &middot;
[Free modules over general rings (\`RingCtx.ring\_ctx\`)](#free-modules-over-general-rings-ringctxringctx)

## Interface

<pre>
signature MOD_RNG =
sig
  type 'a <a href="#type-t">t</a>
  type 'a <a href="#type-mod_hom">mod_hom</a>
  type 'a <a href="#type-hom_module">hom_module</a> = {
    <a href="#fld-hom_module.domain">domain</a> : 'a t,
    <a href="#fld-hom_module.codomain">codomain</a> : 'a t,
    <a href="#fld-hom_module.module">module</a> : 'a t,
    <a href="#fld-hom_module.tohom">toHom</a> : 'a vector -&gt; 'a mod_hom,
    <a href="#fld-hom_module.basishoms">basisHoms</a> : 'a mod_hom list
  }
  type 'a <a href="#type-ring_mod">ring_mod</a>
  val <a href="#val-free">free</a> : 'a RingCtx.euclidean_ctx * int -&gt; 'a t
  val <a href="#val-freez">freeZ</a> : int -&gt; IntInf.int t
  val <a href="#val-fromgenerators">fromGenerators</a> : 'a RingCtx.euclidean_ctx * int * 'a vector list -&gt; 'a t
  val <a href="#val-fromintmat">fromIntMat</a> : IntMat.t -&gt; IntInf.int t
  val <a href="#val-fromrelations">fromRelations</a> : 'a RingCtx.euclidean_ctx * int * 'a vector list -&gt; 'a t
  val <a href="#val-fromintrelations">fromIntRelations</a> : int * IntMat.t -&gt; IntInf.int t
  val <a href="#val-euclideanctx">euclideanCtx</a> : 'a t -&gt; 'a RingCtx.euclidean_ctx
  val <a href="#val-degree">degree</a> : 'a t -&gt; int
  val <a href="#val-generatormatrix">generatorMatrix</a> : 'a t -&gt; 'a MatCtx.mat
  val <a href="#val-relationmatrix">relationMatrix</a> : 'a t -&gt; 'a MatCtx.mat
  val <a href="#val-invariantfactors">invariantFactors</a> : 'a t -&gt; 'a list
  val <a href="#val-elementarydivisorswith">elementaryDivisorsWith</a> : ('a -&gt; ('a * int) list) -&gt; 'a t -&gt; ('a * int) list
  val <a href="#val-elementarydivisorsz">elementaryDivisorsZ</a> : IntInf.int t -&gt; (IntInf.int * int) list
  val <a href="#val-freerank">freeRank</a> : 'a t -&gt; int
  val <a href="#val-isfree">isFree</a> : 'a t -&gt; bool
  val <a href="#val-iszero">isZero</a> : 'a t -&gt; bool
  val <a href="#val-toabeliangroup">toAbelianGroup</a> : IntInf.int t -&gt; AbelianGroup.t
  val <a href="#val-equal">equal</a> : 'a t * 'a t -&gt; bool
  val <a href="#val-zero">zero</a> : 'a t -&gt; 'a vector
  val <a href="#val-reduce">reduce</a> : 'a t * 'a vector -&gt; 'a vector
  val <a href="#val-equalelem">equalElem</a> : 'a t * 'a vector * 'a vector -&gt; bool
  val <a href="#val-member">member</a> : 'a t * 'a vector -&gt; bool
  val <a href="#val-coordinatesopt">coordinatesOpt</a> : 'a t * 'a vector -&gt; 'a vector option
  val <a href="#val-coordinates">coordinates</a> : 'a t * 'a vector -&gt; 'a vector
  val <a href="#val-tomodulectx">toModuleCtx</a> : 'a t -&gt; ('a, 'a vector) RingCtx.module_ctx
  val <a href="#val-submodule">submodule</a> : 'a t * 'a vector list -&gt; 'a t
  val <a href="#val-issubmodule">isSubmodule</a> : 'a t * 'a t -&gt; bool
  val <a href="#val-torsionsubmodule">torsionSubmodule</a> : 'a t -&gt; 'a t
  val <a href="#val-sum">sum</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-meet">meet</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-quotient">quotient</a> : 'a t * 'a t -&gt; {<a href="#fld-quotient.quot">quot</a> : 'a t, <a href="#fld-quotient.projection">projection</a> : 'a mod_hom}
  val <a href="#val-directsum">directSum</a> : 'a t * 'a t -&gt; {
    <a href="#fld-directsum.module">module</a> : 'a t,
    <a href="#fld-directsum.inj1">inj1</a> : 'a mod_hom,
    <a href="#fld-directsum.inj2">inj2</a> : 'a mod_hom,
    <a href="#fld-directsum.proj1">proj1</a> : 'a mod_hom,
    <a href="#fld-directsum.proj2">proj2</a> : 'a mod_hom
  }
  val <a href="#val-homfromimages">homFromImages</a> : 'a t * 'a t * 'a vector list -&gt; 'a mod_hom
  val <a href="#val-homfrommatrix">homFromMatrix</a> : 'a t * 'a t * 'a MatCtx.mat -&gt; 'a mod_hom
  val <a href="#val-applyhom">applyHom</a> : 'a mod_hom * 'a vector -&gt; 'a vector
  val <a href="#val-composehom">composeHom</a> : 'a mod_hom * 'a mod_hom -&gt; 'a mod_hom
  val <a href="#val-tomathhom">toMathHom</a> : 'a mod_hom -&gt; ('a vector, 'a vector) MathMap.hom
  val <a href="#val-kernel">kernel</a> : 'a mod_hom -&gt; 'a t
  val <a href="#val-image">image</a> : 'a mod_hom -&gt; 'a t
  val <a href="#val-homspace">homSpace</a> : 'a t * 'a t -&gt; 'a hom_module
  val <a href="#val-freeoverring">freeOverRing</a> : 'a RingCtx.ring_ctx * int -&gt; 'a ring_mod
  val <a href="#val-ringmodrank">ringModRank</a> : 'a ring_mod -&gt; int
  val <a href="#val-ringmodctx">ringModCtx</a> : 'a ring_mod -&gt; ('a, 'a vector) RingCtx.module_ctx
  val <a href="#val-ringdirectsum">ringDirectSum</a> : 'a ring_mod * 'a ring_mod -&gt; 'a ring_mod
  val <a href="#val-ringhomfrommatrix">ringHomFromMatrix</a> : 'a ring_mod * 'a ring_mod * 'a MatCtx.mat -&gt; ('a vector, 'a vector) MathMap.hom
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type 'a t
```

Finitely generated `R`\-module `S / Q` over an exact Euclidean domain `'a RingCtx.euclidean_ctx`.

### <a name="type-mod_hom"></a>`mod_hom`

```sml
type 'a mod_hom
```

`R`\-module homomorphism `M_1 -> M_2` over a Euclidean domain.

### <a name="type-hom_module"></a>`hom_module`

```sml
type 'a hom_module = {
  domain : 'a t,
  codomain : 'a t,
  module : 'a t,
  toHom : 'a vector -> 'a mod_hom,
  basisHoms : 'a mod_hom list
}
```

Homomorphism module `Hom_R(M_1, M_2)` with adapter back to explicit [`mod_hom`](#type-mod_hom) values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hom_module.domain"></a>`domain` | `'a t` | Domain module `M_1`. |
| <a name="fld-hom_module.codomain"></a>`codomain` | `'a t` | Codomain module `M_2`. |
| <a name="fld-hom_module.module"></a>`module` | `'a t` | Finitely generated `R`\-module `Hom_R(M_1, M_2)`. |
| <a name="fld-hom_module.tohom"></a>`toHom` | `'a vector -> 'a mod_hom` | Maps a coordinate vector in `module` to an explicit [`mod_hom`](#type-mod_hom). |
| <a name="fld-hom_module.basishoms"></a>`basisHoms` | `'a mod_hom list` | Canonical generating homomorphisms corresponding to generators of `module`. |

### <a name="type-ring_mod"></a>`ring_mod`

```sml
type 'a ring_mod
```

Free module `R^n` over a general unital ring `'a RingCtx.ring_ctx`.

## Construction over Euclidean domains and Z

### <a name="val-free"></a>`free`

```sml
val free : 'a RingCtx.euclidean_ctx * int -> 'a t
```

`free (ctx, n)` constructs the free `R`\-module `R^n` over Euclidean domain `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** Magma V2.30 `RModule`, `RSpace`.

### <a name="val-freez"></a>`freeZ`

```sml
val freeZ : int -> IntInf.int t
```

`freeZ n` constructs the free `Z`\-module `Z^n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

### <a name="val-fromgenerators"></a>`fromGenerators`

```sml
val fromGenerators : 'a RingCtx.euclidean_ctx * int * 'a vector list -> 'a t
```

`fromGenerators (ctx, n, gens)` constructs the submodule of `R^n` generated by `gens` in canonical row HNF.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if any generator length differs from `n`.

**Equivalents** Magma V2.30 [`sub`](../../../rational/sig/RATIONAL.md#val-op-minus).

### <a name="val-fromintmat"></a>`fromIntMat`

```sml
val fromIntMat : IntMat.t -> IntInf.int t
```

`fromIntMat m` constructs the `Z`\-submodule of `Z^(cols m)` generated by the rows of `m`.

### <a name="val-fromrelations"></a>`fromRelations`

```sml
val fromRelations : 'a RingCtx.euclidean_ctx * int * 'a vector list -> 'a t
```

`fromRelations (ctx, n, rels)` constructs the finitely presented module `R^n / <rels>`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if any relation length differs from `n`.

**Equivalents** Magma V2.30 `quo`.

### <a name="val-fromintrelations"></a>`fromIntRelations`

```sml
val fromIntRelations : int * IntMat.t -> IntInf.int t
```

`fromIntRelations (n, relMat)` constructs `Z^n / rowSpan(relMat)` from integer relation matrix `relMat`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `IntMat.cols relMat <> n`.

## Inspection, invariants, and element operations

### <a name="val-euclideanctx"></a>`euclideanCtx`

```sml
val euclideanCtx : 'a t -> 'a RingCtx.euclidean_ctx
```

`euclideanCtx m` returns the underlying [`RingCtx.euclidean_ctx`](../../algebra/sig/RING_CTX.md#type-euclidean_ctx) of `m`.

### <a name="val-degree"></a>`degree`

```sml
val degree : 'a t -> int
```

`degree m` returns the ambient rank `n` of `S <= R^n`.

### <a name="val-generatormatrix"></a>`generatorMatrix`

```sml
val generatorMatrix : 'a t -> 'a MatCtx.mat
```

`generatorMatrix m` returns the canonical row-HNF generator matrix of `S <= R^n`.

### <a name="val-relationmatrix"></a>`relationMatrix`

```sml
val relationMatrix : 'a t -> 'a MatCtx.mat
```

`relationMatrix m` returns the canonical row-HNF relation matrix of `Q <= S`.

### <a name="val-invariantfactors"></a>`invariantFactors`

```sml
val invariantFactors : 'a t -> 'a list
```

`invariantFactors m` returns the ascending non-unit invariant factors `[d_1, ..., d_k]` (`d_1 | ... | d_k`) via [`MatCtx.snfEuclidean`](../sig/MAT_CTX.md#val-snfeuclidean).

**Equivalents** Magma V2.30 `Invariants`, `ElementaryDivisors`.

### <a name="val-elementarydivisorswith"></a>`elementaryDivisorsWith`

```sml
val elementaryDivisorsWith : ('a -> ('a * int) list) -> 'a t -> ('a * int) list
```

`elementaryDivisorsWith factorFn m` factors each invariant factor into primary powers `(p, e)` using `factorFn`.

**Equivalents** Magma V2.30 `ElementaryDivisors`.

### <a name="val-elementarydivisorsz"></a>`elementaryDivisorsZ`

```sml
val elementaryDivisorsZ : IntInf.int t -> (IntInf.int * int) list
```

`elementaryDivisorsZ m` returns the sorted prime-power elementary divisors of `Z`\-module `m`.

### <a name="val-freerank"></a>`freeRank`

```sml
val freeRank : 'a t -> int
```

`freeRank m` returns the torsion-free rank of `m`.

**Equivalents** Magma V2.30 `Rank`.

### <a name="val-isfree"></a>`isFree`

```sml
val isFree : 'a t -> bool
```

`isFree m` returns `true` iff `m` has trivial torsion (`invariantFactors m = []`).

**Equivalents** Magma V2.30 `IsFree`.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : 'a t -> bool
```

`isZero m` returns `true` iff `freeRank m = 0` and `invariantFactors m = []`.

### <a name="val-toabeliangroup"></a>`toAbelianGroup`

```sml
val toAbelianGroup : IntInf.int t -> AbelianGroup.t
```

`toAbelianGroup m` converts a finitely generated `Z`\-module into its canonical [`AbelianGroup.t`](../../algebra/sig/ABELIAN_GROUP.md#type-t).

### <a name="val-equal"></a>`equal`

```sml
val equal : 'a t * 'a t -> bool
```

`equal (m1, m2)` tests whether `m1` and `m2` have the same ambient degree, generator lattice, and relation lattice.

### <a name="val-zero"></a>`zero`

```sml
val zero : 'a t -> 'a vector
```

`zero m` returns the zero element vector of length `degree m`.

### <a name="val-reduce"></a>`reduce`

```sml
val reduce : 'a t * 'a vector -> 'a vector
```

`reduce (m, v)` reduces `v` in `S` modulo the relation HNF `Q` to a canonical representative in `m`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `v` is not in `S`.

### <a name="val-equalelem"></a>`equalElem`

```sml
val equalElem : 'a t * 'a vector * 'a vector -> bool
```

`equalElem (m, u, v)` tests whether `u` and `v` represent the same coset in `m = S / Q`.

### <a name="val-member"></a>`member`

```sml
val member : 'a t * 'a vector -> bool
```

`member (m, v)` tests whether row vector `v` lies in the ambient submodule `S` of `m = S / Q`.

**Equivalents** Magma V2.30 `in`.

### <a name="val-coordinatesopt"></a>`coordinatesOpt`

```sml
val coordinatesOpt : 'a t * 'a vector -> 'a vector option
```

`coordinatesOpt (m, v)` returns canonical Smith-basis coordinates of `v` in `m`, or `NONE` if `v` is not in `S`.

**Equivalents** Magma V2.30 `Coordinates`.

### <a name="val-coordinates"></a>`coordinates`

```sml
val coordinates : 'a t * 'a vector -> 'a vector
```

`coordinates (m, v)` returns canonical Smith-basis coordinates of `v` in `m`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `v` is not in `S`.

**Equivalents** Magma V2.30 `Coordinates`.

### <a name="val-tomodulectx"></a>`toModuleCtx`

```sml
val toModuleCtx : 'a t -> ('a, 'a vector) RingCtx.module_ctx
```

`toModuleCtx m` exposes `m` as a first-class [`RingCtx.module_ctx`](../../algebra/sig/RING_CTX.md#type-module_ctx).

## Submodules, torsion, sums, meets, quotients, and direct sums

### <a name="val-submodule"></a>`submodule`

```sml
val submodule : 'a t * 'a vector list -> 'a t
```

`submodule (m, gens)` constructs the submodule of `m` generated by `gens`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any generator is not in `m`.

**Equivalents** Magma V2.30 [`sub`](../../../rational/sig/RATIONAL.md#val-op-minus).

### <a name="val-issubmodule"></a>`isSubmodule`

```sml
val isSubmodule : 'a t * 'a t -> bool
```

`isSubmodule (sub, m)` returns `true` iff `sub` is a submodule of `m` with the same relation lattice.

### <a name="val-torsionsubmodule"></a>`torsionSubmodule`

```sml
val torsionSubmodule : 'a t -> 'a t
```

`torsionSubmodule m` returns the exact torsion submodule `T(m) <= m`.

**Equivalents** Magma V2.30 `TorsionSubmodule`.

### <a name="val-sum"></a>`sum`

```sml
val sum : 'a t * 'a t -> 'a t
```

`sum (m1, m2)` computes the submodule sum `m1 + m2` inside a common ambient quotient.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if ambient quotients differ.

**Equivalents** Magma V2.30 `+` on submodules.

### <a name="val-meet"></a>`meet`

```sml
val meet : 'a t * 'a t -> 'a t
```

`meet (m1, m2)` computes the exact submodule intersection `m1 cap m2` via Euclidean row-HNF left kernel.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if ambient quotients differ.

**Equivalents** Magma V2.30 [`meet`](#val-meet).

### <a name="val-quotient"></a>`quotient`

```sml
val quotient : 'a t * 'a t -> {quot : 'a t, projection : 'a mod_hom}
```

`quotient (m, sub)` constructs `m / sub` together with the canonical projection [`mod_hom`](#type-mod_hom).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `sub` is not a submodule of `m`.

**Equivalents** Magma V2.30 `quo`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quotient.quot"></a>`quot` | `'a t` |  |
| <a name="fld-quotient.projection"></a>`projection` | `'a mod_hom` |  |

### <a name="val-directsum"></a>`directSum`

```sml
val directSum : 'a t * 'a t -> {
  module : 'a t,
  inj1 : 'a mod_hom,
  inj2 : 'a mod_hom,
  proj1 : 'a mod_hom,
  proj2 : 'a mod_hom
}
```

`directSum (m1, m2)` constructs the external direct sum `m1 (+) m2` with canonical inclusions and projections.

**Equivalents** Magma V2.30 `DirectSum`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-directsum.module"></a>`module` | `'a t` |  |
| <a name="fld-directsum.inj1"></a>`inj1` | `'a mod_hom` |  |
| <a name="fld-directsum.inj2"></a>`inj2` | `'a mod_hom` |  |
| <a name="fld-directsum.proj1"></a>`proj1` | `'a mod_hom` |  |
| <a name="fld-directsum.proj2"></a>`proj2` | `'a mod_hom` |  |

## Homomorphisms, kernels, images, and Hom\_R(M\_1, M\_2)

### <a name="val-homfromimages"></a>`homFromImages`

```sml
val homFromImages : 'a t * 'a t * 'a vector list -> 'a mod_hom
```

`homFromImages (src, dst, genImages)` validates and builds an `R`\-linear map sending each row of `generatorMatrix src` to `genImages`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any image lies outside `dst` or relations of `src` are not preserved.

**Equivalents** Magma V2.30 `hom`.

### <a name="val-homfrommatrix"></a>`homFromMatrix`

```sml
val homFromMatrix : 'a t * 'a t * 'a MatCtx.mat -> 'a mod_hom
```

`homFromMatrix (src, dst, mat)` builds a homomorphism acting by right multiplication `v |-> v * mat` on ambient vectors.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `mat` does not preserve `src` and its relations.

### <a name="val-applyhom"></a>`applyHom`

```sml
val applyHom : 'a mod_hom * 'a vector -> 'a vector
```

`applyHom (h, v)` applies module homomorphism `h` to element `v` of its domain.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `v` does not belong to the domain of `h`.

### <a name="val-composehom"></a>`composeHom`

```sml
val composeHom : 'a mod_hom * 'a mod_hom -> 'a mod_hom
```

`composeHom (h1, h2)` returns the diagrammatic composite `v |-> h2 (h1 v)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if codomain of `h1` differs from domain of `h2`.

### <a name="val-tomathhom"></a>`toMathHom`

```sml
val toMathHom : 'a mod_hom -> ('a vector, 'a vector) MathMap.hom
```

`toMathHom h` lifts [`mod_hom`](#type-mod_hom) `h` into a first-class [`MathMap.hom`](../../algebra/sig/MATH_MAP.md#type-hom).

### <a name="val-kernel"></a>`kernel`

```sml
val kernel : 'a mod_hom -> 'a t
```

`kernel h` computes the exact kernel submodule `ker(h) <= domain(h)`.

**Equivalents** Magma V2.30 `Kernel`.

### <a name="val-image"></a>`image`

```sml
val image : 'a mod_hom -> 'a t
```

`image h` computes the exact image submodule `im(h) <= codomain(h)`.

**Equivalents** Magma V2.30 `Image`.

### <a name="val-homspace"></a>`homSpace`

```sml
val homSpace : 'a t * 'a t -> 'a hom_module
```

`homSpace (m1, m2)` computes the complete `R`\-module `Hom_R(m1, m2)` via Smith decompositions.

**Equivalents** Magma V2.30 `Hom`.

## Free modules over general rings (\`RingCtx.ring\_ctx\`)

### <a name="val-freeoverring"></a>`freeOverRing`

```sml
val freeOverRing : 'a RingCtx.ring_ctx * int -> 'a ring_mod
```

`freeOverRing (ctx, n)` constructs the free module `R^n` over an arbitrary unital ring `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

### <a name="val-ringmodrank"></a>`ringModRank`

```sml
val ringModRank : 'a ring_mod -> int
```

`ringModRank m` returns the free rank `n` of `m`.

### <a name="val-ringmodctx"></a>`ringModCtx`

```sml
val ringModCtx : 'a ring_mod -> ('a, 'a vector) RingCtx.module_ctx
```

`ringModCtx m` exposes `m` as a first-class [`RingCtx.module_ctx`](../../algebra/sig/RING_CTX.md#type-module_ctx).

### <a name="val-ringdirectsum"></a>`ringDirectSum`

```sml
val ringDirectSum : 'a ring_mod * 'a ring_mod -> 'a ring_mod
```

`ringDirectSum (m1, m2)` returns the external direct sum `R^(n1 + n2)` over a common `ring_ctx`.

### <a name="val-ringhomfrommatrix"></a>`ringHomFromMatrix`

```sml
val ringHomFromMatrix : 'a ring_mod * 'a ring_mod * 'a MatCtx.mat -> ('a vector, 'a vector) MathMap.hom
```

`ringHomFromMatrix (src, dst, mat)` builds a [`MathMap.hom`](../../algebra/sig/MATH_MAP.md#type-hom) `v |-> v * mat` between free ring modules.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `mat` does not have shape `(rank src) x (rank dst)`.

---

<sub>Generated by runedoc from lib/math/linalg/mod\_rng\_sig.sml; do not edit.</sub>

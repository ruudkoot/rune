# signature MAGMA_MOD_RNG

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_MOD_RNG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 50 of 50 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_space\_mod\_sig.sml](../../../../../lib/compat/magma/discrete/magma_space_mod_sig.sml) |

## Synopsis

```sml
signature MAGMA_MOD_RNG
structure MagmaModRng :> MAGMA_MOD_RNG where type 'a module = 'a ModRng.t and type 'a mod_hom = 'a ModRng.mod_hom and type 'a ring_mod = 'a ModRng.ring_mod
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaModRng`](../str/MagmaModRng.md) | Magma V2.30 typed Modules over Rings compatibility facade (`H59`\-`H60`). | [lib/compat/magma/discrete/magma\_space\_mod.sml](../../../../../lib/compat/magma/discrete/magma_space_mod.sml) |

Magma V2.30 Modules over Rings compatibility facade (`H59`\-`H60`).

**Equivalents** Magma V2.30 `H59`\-`H60` ([`RModule`](#val-rmodule), [`RSpace`](#val-rspace), [`sub`](../../../rational/sig/RATIONAL.md#val-op-minus), `quo`,
`meet`, [`Invariants`](#val-invariants), [`ElementaryDivisors`](#val-elementarydivisors), [`TorsionSubmodule`](#val-torsionsubmodule), [`IsFree`](#val-isfree),
[`Rank`](#val-rank), [`Hom`](#val-hom), [`Kernel`](#val-kernel), [`Image`](#val-image), [`DirectSum`](#val-directsum)).

## Interface

<pre>
signature MAGMA_MOD_RNG =
sig
  type 'a <a href="#type-module">module</a>
  type 'a <a href="#type-mod_hom">mod_hom</a>
  type 'a <a href="#type-hom_module">hom_module</a> = 'a ModRng.hom_module
  type 'a <a href="#type-ring_mod">ring_mod</a>
  val <a href="#val-rmodule">RModule</a> : 'a RingCtx.euclidean_ctx * int -&gt; 'a module
  val <a href="#val-rspace">RSpace</a> : 'a RingCtx.euclidean_ctx * int -&gt; 'a module
  val <a href="#val-freezmodule">FreeZModule</a> : int -&gt; IntInf.int module
  val <a href="#val-submodulefromgenerators">SubmoduleFromGenerators</a> : 'a RingCtx.euclidean_ctx * int * 'a vector list -&gt; 'a module
  val <a href="#val-fromintmatrix">FromIntMatrix</a> : IntMat.t -&gt; IntInf.int module
  val <a href="#val-quotientfromrelations">QuotientFromRelations</a> : 'a RingCtx.euclidean_ctx * int * 'a vector list -&gt; 'a module
  val <a href="#val-fromintrelations">FromIntRelations</a> : int * IntMat.t -&gt; IntInf.int module
  val <a href="#val-basering">BaseRing</a> : 'a module -&gt; 'a RingCtx.euclidean_ctx
  val <a href="#val-degree">Degree</a> : 'a module -&gt; int
  val <a href="#val-generatormatrix">GeneratorMatrix</a> : 'a module -&gt; 'a MatCtx.mat
  val <a href="#val-relationmatrix">RelationMatrix</a> : 'a module -&gt; 'a MatCtx.mat
  val <a href="#val-invariants">Invariants</a> : 'a module -&gt; 'a list
  val <a href="#val-elementarydivisors">ElementaryDivisors</a> : ('a -&gt; ('a * int) list) -&gt; 'a module -&gt; ('a * int) list
  val <a href="#val-elementarydivisorsz">ElementaryDivisorsZ</a> : IntInf.int module -&gt; (IntInf.int * int) list
  val <a href="#val-rank">Rank</a> : 'a module -&gt; int
  val <a href="#val-isfree">IsFree</a> : 'a module -&gt; bool
  val <a href="#val-iszero">IsZero</a> : 'a module -&gt; bool
  val <a href="#val-toabeliangroup">ToAbelianGroup</a> : IntInf.int module -&gt; AbelianGroup.t
  val <a href="#val-equal">Equal</a> : 'a module * 'a module -&gt; bool
  val <a href="#val-zero">Zero</a> : 'a module -&gt; 'a vector
  val <a href="#val-reduce">Reduce</a> : 'a module * 'a vector -&gt; 'a vector
  val <a href="#val-equalelem">EqualElem</a> : 'a module * 'a vector * 'a vector -&gt; bool
  val <a href="#val-member">Member</a> : 'a module * 'a vector -&gt; bool
  val <a href="#val-coordinates">Coordinates</a> : 'a module * 'a vector -&gt; 'a vector
  val <a href="#val-coordinatesopt">CoordinatesOpt</a> : 'a module * 'a vector -&gt; 'a vector option
  val <a href="#val-modulecontext">ModuleContext</a> : 'a module -&gt; ('a, 'a vector) RingCtx.module_ctx
  val <a href="#val-submodule">Submodule</a> : 'a module * 'a vector list -&gt; 'a module
  val <a href="#val-issubmodule">IsSubmodule</a> : 'a module * 'a module -&gt; bool
  val <a href="#val-torsionsubmodule">TorsionSubmodule</a> : 'a module -&gt; 'a module
  val <a href="#val-sum">Sum</a> : 'a module * 'a module -&gt; 'a module
  val <a href="#val-meet">Meet</a> : 'a module * 'a module -&gt; 'a module
  val <a href="#val-quotient">Quotient</a> : 'a module * 'a module -&gt; {<a href="#fld-quotient.quot">quot</a> : 'a module, <a href="#fld-quotient.projection">projection</a> : 'a mod_hom}
  val <a href="#val-directsum">DirectSum</a> : 'a module * 'a module -&gt; {
    <a href="#fld-directsum.module">module</a> : 'a module,
    <a href="#fld-directsum.inj1">inj1</a> : 'a mod_hom,
    <a href="#fld-directsum.inj2">inj2</a> : 'a mod_hom,
    <a href="#fld-directsum.proj1">proj1</a> : 'a mod_hom,
    <a href="#fld-directsum.proj2">proj2</a> : 'a mod_hom
  }
  val <a href="#val-homfromimages">HomFromImages</a> : 'a module * 'a module * 'a vector list -&gt; 'a mod_hom
  val <a href="#val-homfrommatrix">HomFromMatrix</a> : 'a module * 'a module * 'a MatCtx.mat -&gt; 'a mod_hom
  val <a href="#val-applyhom">ApplyHom</a> : 'a mod_hom * 'a vector -&gt; 'a vector
  val <a href="#val-composehom">ComposeHom</a> : 'a mod_hom * 'a mod_hom -&gt; 'a mod_hom
  val <a href="#val-tomathhom">ToMathHom</a> : 'a mod_hom -&gt; ('a vector, 'a vector) MathMap.hom
  val <a href="#val-kernel">Kernel</a> : 'a mod_hom -&gt; 'a module
  val <a href="#val-image">Image</a> : 'a mod_hom -&gt; 'a module
  val <a href="#val-hom">Hom</a> : 'a module * 'a module -&gt; 'a hom_module
  val <a href="#val-freeringmodule">FreeRingModule</a> : 'a RingCtx.ring_ctx * int -&gt; 'a ring_mod
  val <a href="#val-ringmodulerank">RingModuleRank</a> : 'a ring_mod -&gt; int
  val <a href="#val-ringmodulecontext">RingModuleContext</a> : 'a ring_mod -&gt; ('a, 'a vector) RingCtx.module_ctx
  val <a href="#val-ringmoduledirectsum">RingModuleDirectSum</a> : 'a ring_mod * 'a ring_mod -&gt; 'a ring_mod
  val <a href="#val-ringmodulehom">RingModuleHom</a> : 'a ring_mod * 'a ring_mod * 'a MatCtx.mat -&gt; ('a vector, 'a vector) MathMap.hom
end
</pre>

### <a name="type-module"></a>`module`

```sml
type 'a module
```

Finitely generated `R`\-module over a Euclidean domain (`'a ModRng.t`, refined via `where type`).

### <a name="type-mod_hom"></a>`mod_hom`

```sml
type 'a mod_hom
```

Module homomorphism (`'a ModRng.mod_hom`, refined via `where type`).

### <a name="type-hom_module"></a>`hom_module`

```sml
type 'a hom_module = 'a ModRng.hom_module
```

Homomorphism module `Hom_R(M_1, M_2)` (`'a ModRng.hom_module`).

### <a name="type-ring_mod"></a>`ring_mod`

```sml
type 'a ring_mod
```

Free module over a general ring (`'a ModRng.ring_mod`, refined via `where type`).

### <a name="val-rmodule"></a>`RModule`

```sml
val RModule : 'a RingCtx.euclidean_ctx * int -> 'a module
```

`RModule (ctx, n)` constructs the free module `R^n` over Euclidean domain `ctx`.

### <a name="val-rspace"></a>`RSpace`

```sml
val RSpace : 'a RingCtx.euclidean_ctx * int -> 'a module
```

`RSpace (ctx, n)` constructs the free module `R^n` over Euclidean domain `ctx` (alias for [`RModule`](#val-rmodule)).

### <a name="val-freezmodule"></a>`FreeZModule`

```sml
val FreeZModule : int -> IntInf.int module
```

`FreeZModule n` constructs the free `Z`\-module `Z^n`.

### <a name="val-submodulefromgenerators"></a>`SubmoduleFromGenerators`

```sml
val SubmoduleFromGenerators : 'a RingCtx.euclidean_ctx * int * 'a vector list -> 'a module
```

`SubmoduleFromGenerators (ctx, n, gens)` builds the submodule of `R^n` generated by `gens`.

### <a name="val-fromintmatrix"></a>`FromIntMatrix`

```sml
val FromIntMatrix : IntMat.t -> IntInf.int module
```

`FromIntMatrix m` constructs the `Z`\-submodule generated by rows of `m`.

### <a name="val-quotientfromrelations"></a>`QuotientFromRelations`

```sml
val QuotientFromRelations : 'a RingCtx.euclidean_ctx * int * 'a vector list -> 'a module
```

`QuotientFromRelations (ctx, n, rels)` builds `R^n / <rels>`.

### <a name="val-fromintrelations"></a>`FromIntRelations`

```sml
val FromIntRelations : int * IntMat.t -> IntInf.int module
```

`FromIntRelations (n, relMat)` builds `Z^n / rowSpan(relMat)`.

### <a name="val-basering"></a>`BaseRing`

```sml
val BaseRing : 'a module -> 'a RingCtx.euclidean_ctx
```

`BaseRing m` returns the underlying [`RingCtx.euclidean_ctx`](../../../math/algebra/sig/RING_CTX.md#type-euclidean_ctx) of `m`.

### <a name="val-degree"></a>`Degree`

```sml
val Degree : 'a module -> int
```

`Degree m` returns the ambient rank `n` of `m`.

### <a name="val-generatormatrix"></a>`GeneratorMatrix`

```sml
val GeneratorMatrix : 'a module -> 'a MatCtx.mat
```

`GeneratorMatrix m` returns the canonical row-HNF generator matrix of `m`.

### <a name="val-relationmatrix"></a>`RelationMatrix`

```sml
val RelationMatrix : 'a module -> 'a MatCtx.mat
```

`RelationMatrix m` returns the canonical row-HNF relation matrix of `m`.

### <a name="val-invariants"></a>`Invariants`

```sml
val Invariants : 'a module -> 'a list
```

`Invariants m` returns the ascending non-unit invariant factors of `m`.

### <a name="val-elementarydivisors"></a>`ElementaryDivisors`

```sml
val ElementaryDivisors : ('a -> ('a * int) list) -> 'a module -> ('a * int) list
```

`ElementaryDivisors factorFn m` factors invariant factors into primary powers `(p, e)`.

### <a name="val-elementarydivisorsz"></a>`ElementaryDivisorsZ`

```sml
val ElementaryDivisorsZ : IntInf.int module -> (IntInf.int * int) list
```

`ElementaryDivisorsZ m` returns the prime-power elementary divisors of `Z`\-module `m`.

### <a name="val-rank"></a>`Rank`

```sml
val Rank : 'a module -> int
```

`Rank m` returns the torsion-free rank of `m`.

### <a name="val-isfree"></a>`IsFree`

```sml
val IsFree : 'a module -> bool
```

`IsFree m` returns `true` iff `m` is torsion-free.

### <a name="val-iszero"></a>`IsZero`

```sml
val IsZero : 'a module -> bool
```

`IsZero m` returns `true` iff `m` is the zero module.

### <a name="val-toabeliangroup"></a>`ToAbelianGroup`

```sml
val ToAbelianGroup : IntInf.int module -> AbelianGroup.t
```

`ToAbelianGroup m` converts a `Z`\-module to its canonical [`AbelianGroup.t`](../../../math/algebra/sig/ABELIAN_GROUP.md#type-t).

### <a name="val-equal"></a>`Equal`

```sml
val Equal : 'a module * 'a module -> bool
```

`Equal (m1, m2)` tests exact equality of modules `m1` and `m2`.

### <a name="val-zero"></a>`Zero`

```sml
val Zero : 'a module -> 'a vector
```

`Zero m` returns the zero element of `m`.

### <a name="val-reduce"></a>`Reduce`

```sml
val Reduce : 'a module * 'a vector -> 'a vector
```

`Reduce (m, v)` reduces `v` modulo the relation lattice of `m`.

### <a name="val-equalelem"></a>`EqualElem`

```sml
val EqualElem : 'a module * 'a vector * 'a vector -> bool
```

`EqualElem (m, u, v)` tests coset equality in `m`.

### <a name="val-member"></a>`Member`

```sml
val Member : 'a module * 'a vector -> bool
```

`Member (m, v)` tests whether `v` lies in `m`.

### <a name="val-coordinates"></a>`Coordinates`

```sml
val Coordinates : 'a module * 'a vector -> 'a vector
```

`Coordinates (m, v)` returns Smith-basis coordinates of `v` in `m`.

### <a name="val-coordinatesopt"></a>`CoordinatesOpt`

```sml
val CoordinatesOpt : 'a module * 'a vector -> 'a vector option
```

`CoordinatesOpt (m, v)` returns `SOME c` if `v` lies in `m`, else `NONE`.

### <a name="val-modulecontext"></a>`ModuleContext`

```sml
val ModuleContext : 'a module -> ('a, 'a vector) RingCtx.module_ctx
```

`ModuleContext m` exposes `m` as a [`RingCtx.module_ctx`](../../../math/algebra/sig/RING_CTX.md#type-module_ctx).

### <a name="val-submodule"></a>`Submodule`

```sml
val Submodule : 'a module * 'a vector list -> 'a module
```

`Submodule (m, gens)` constructs the submodule of `m` generated by `gens`.

### <a name="val-issubmodule"></a>`IsSubmodule`

```sml
val IsSubmodule : 'a module * 'a module -> bool
```

`IsSubmodule (sub, m)` returns `true` iff `sub <= m`.

### <a name="val-torsionsubmodule"></a>`TorsionSubmodule`

```sml
val TorsionSubmodule : 'a module -> 'a module
```

`TorsionSubmodule m` returns the torsion submodule `T(m) <= m`.

### <a name="val-sum"></a>`Sum`

```sml
val Sum : 'a module * 'a module -> 'a module
```

`Sum (m1, m2)` computes `m1 + m2`.

### <a name="val-meet"></a>`Meet`

```sml
val Meet : 'a module * 'a module -> 'a module
```

`Meet (m1, m2)` computes `m1 cap m2`.

### <a name="val-quotient"></a>`Quotient`

```sml
val Quotient : 'a module * 'a module -> {quot : 'a module, projection : 'a mod_hom}
```

`Quotient (m, sub)` constructs `m / sub` and its canonical projection.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quotient.quot"></a>`quot` | `'a module` |  |
| <a name="fld-quotient.projection"></a>`projection` | `'a mod_hom` |  |

### <a name="val-directsum"></a>`DirectSum`

```sml
val DirectSum : 'a module * 'a module -> {
  module : 'a module,
  inj1 : 'a mod_hom,
  inj2 : 'a mod_hom,
  proj1 : 'a mod_hom,
  proj2 : 'a mod_hom
}
```

`DirectSum (m1, m2)` forms the external direct sum `m1 (+) m2`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-directsum.module"></a>`module` | `'a module` |  |
| <a name="fld-directsum.inj1"></a>`inj1` | `'a mod_hom` |  |
| <a name="fld-directsum.inj2"></a>`inj2` | `'a mod_hom` |  |
| <a name="fld-directsum.proj1"></a>`proj1` | `'a mod_hom` |  |
| <a name="fld-directsum.proj2"></a>`proj2` | `'a mod_hom` |  |

### <a name="val-homfromimages"></a>`HomFromImages`

```sml
val HomFromImages : 'a module * 'a module * 'a vector list -> 'a mod_hom
```

`HomFromImages (src, dst, genImages)` builds an `R`\-module homomorphism from generator images.

### <a name="val-homfrommatrix"></a>`HomFromMatrix`

```sml
val HomFromMatrix : 'a module * 'a module * 'a MatCtx.mat -> 'a mod_hom
```

`HomFromMatrix (src, dst, mat)` builds an `R`\-module homomorphism acting by right multiplication.

### <a name="val-applyhom"></a>`ApplyHom`

```sml
val ApplyHom : 'a mod_hom * 'a vector -> 'a vector
```

`ApplyHom (h, v)` applies homomorphism `h` to `v`.

### <a name="val-composehom"></a>`ComposeHom`

```sml
val ComposeHom : 'a mod_hom * 'a mod_hom -> 'a mod_hom
```

`ComposeHom (h1, h2)` forms the diagrammatic composite `v |-> h2 (h1 v)`.

### <a name="val-tomathhom"></a>`ToMathHom`

```sml
val ToMathHom : 'a mod_hom -> ('a vector, 'a vector) MathMap.hom
```

`ToMathHom h` lifts [`mod_hom`](#type-mod_hom) `h` to a [`MathMap.hom`](../../../math/algebra/sig/MATH_MAP.md#type-hom).

### <a name="val-kernel"></a>`Kernel`

```sml
val Kernel : 'a mod_hom -> 'a module
```

`Kernel h` computes `ker(h)`.

### <a name="val-image"></a>`Image`

```sml
val Image : 'a mod_hom -> 'a module
```

`Image h` computes `im(h)`.

### <a name="val-hom"></a>`Hom`

```sml
val Hom : 'a module * 'a module -> 'a hom_module
```

`Hom (m1, m2)` computes `Hom_R(m1, m2)`.

### <a name="val-freeringmodule"></a>`FreeRingModule`

```sml
val FreeRingModule : 'a RingCtx.ring_ctx * int -> 'a ring_mod
```

`FreeRingModule (ctx, n)` constructs free module `R^n` over general ring `ctx`.

### <a name="val-ringmodulerank"></a>`RingModuleRank`

```sml
val RingModuleRank : 'a ring_mod -> int
```

`RingModuleRank m` returns the rank of free ring module `m`.

### <a name="val-ringmodulecontext"></a>`RingModuleContext`

```sml
val RingModuleContext : 'a ring_mod -> ('a, 'a vector) RingCtx.module_ctx
```

`RingModuleContext m` exposes `m` as a [`RingCtx.module_ctx`](../../../math/algebra/sig/RING_CTX.md#type-module_ctx).

### <a name="val-ringmoduledirectsum"></a>`RingModuleDirectSum`

```sml
val RingModuleDirectSum : 'a ring_mod * 'a ring_mod -> 'a ring_mod
```

`RingModuleDirectSum (m1, m2)` returns the direct sum of free ring modules `m1` and `m2`.

### <a name="val-ringmodulehom"></a>`RingModuleHom`

```sml
val RingModuleHom : 'a ring_mod * 'a ring_mod * 'a MatCtx.mat -> ('a vector, 'a vector) MathMap.hom
```

`RingModuleHom (src, dst, mat)` builds a [`MathMap.hom`](../../../math/algebra/sig/MATH_MAP.md#type-hom) `v |-> v * mat` between free ring modules.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_space\_mod\_sig.sml; do not edit.</sub>

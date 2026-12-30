# signature MAGMA_FLD_FUN_AB

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_FLD_FUN_AB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_fld\_fun\_sig.sml](../../../../../lib/compat/magma/fields/magma_fld_fun_sig.sml) |

## Synopsis

```sml
signature MAGMA_FLD_FUN_AB
structure MagmaFldFunAb :> MAGMA_FLD_FUN_AB where type 'a witt_ring = 'a WittRing.ring and type 'a witt_vec = 'a WittRing.vec and type 'a ore_ring = 'a DrinfeldMod.ore_ring and type 'a ore_poly = 'a DrinfeldMod.ore_poly and type ('k, 'a) drinfeld_mod = ('k, 'a) DrinfeldMod.module
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaFldFunAb`](../str/MagmaFldFunAb.md) | Magma V2.30 typed Global Function Field CFT, Witt Vectors, and Drinfeld Modules compatibility facade (`H47`). | [lib/compat/magma/fields/magma\_fld\_fun.sml](../../../../../lib/compat/magma/fields/magma_fld_fun.sml) |

Magma V2.30 Global Function Field Class Field Theory, Witt Vectors, and
Drinfeld Modules compatibility facade (`H47`).

**Equivalents** Magma V2.30 H47 [`RayResidueRing`](#val-rayresiduering), [`RayClassGroup`](#val-rayclassgroup),
[`AbelianExtension`](#val-abelianextension), [`Conductor`](#val-conductor), [`ArtinMap`](#val-artinmap), [`NormGroup`](#val-normgroup), [`KummerExtension`](#val-kummerextension),
[`ArtinSchreierExtension`](#val-artinschreierextension), [`WittRing`](#val-wittring), [`WittVector`](#val-wittvector), `Frobenius`,
`Verschiebung`, `TeichmullerLift`, [`OrePolynomialRing`](#val-orepolynomialring), [`CarlitzModule`](#val-carlitzmodule),
[`HayesModule`](#val-hayesmodule), `DrinfeldModule`, [`TorsionPolynomial`](#val-torsionpolynomial), [`jInvariant`](#val-jinvariant).

## Interface

<pre>
signature MAGMA_FLD_FUN_AB =
sig
  type 'a <a href="#type-ray_class_group">ray_class_group</a> = 'a FunCft.ray_class_group
  type 'a <a href="#type-abelian_ext">abelian_ext</a> = 'a FunCft.abelian_ext
  type 'a <a href="#type-witt_ring">witt_ring</a>
  type 'a <a href="#type-witt_vec">witt_vec</a>
  type 'a <a href="#type-ore_ring">ore_ring</a>
  type 'a <a href="#type-ore_poly">ore_poly</a>
  type ('k, 'a) <a href="#type-drinfeld_mod">drinfeld_mod</a>
  val <a href="#val-rayresiduering">RayResidueRing</a> : 'a AlgFunField.field * 'a Divisor.divisor -&gt; AbelianGroup.t
  val <a href="#val-rayclassgroup">RayClassGroup</a> : 'a AlgFunField.field * 'a Divisor.divisor -&gt; 'a ray_class_group
  val <a href="#val-abelianextension">AbelianExtension</a> : 'a ray_class_group * AbelianGroup.elt list -&gt; 'a abelian_ext
  val <a href="#val-conductor">Conductor</a> : 'a abelian_ext -&gt; 'a Divisor.divisor
  val <a href="#val-artinmap">ArtinMap</a> : 'a abelian_ext * 'a Divisor.divisor -&gt; AbelianGroup.elt
  val <a href="#val-normgroup">NormGroup</a> : 'a AlgFunField.tower_ext * 'a Divisor.divisor -&gt; {<a href="#fld-normgroup.rcg">rcg</a> : 'a ray_class_group, <a href="#fld-normgroup.normsubgroup">normSubgroup</a> : AbelianGroup.subgroup}
  val <a href="#val-kummerextension">KummerExtension</a> : 'a AlgFunField.field * int * 'a AlgFunField.elt * string -&gt; 'a AlgFunField.tower_ext
  val <a href="#val-artinschreierextension">ArtinSchreierExtension</a> : 'a AlgFunField.field * 'a AlgFunField.elt * string -&gt; 'a AlgFunField.tower_ext
  val <a href="#val-explicitfunctionfield">ExplicitFunctionField</a> : 'a abelian_ext * string -&gt; 'a AlgFunField.tower_ext
  val <a href="#val-wittring">WittRing</a> : FunFieldBudget.t * 'a RingCtx.ring_ctx * IntInf.int * int -&gt; 'a witt_ring
  val <a href="#val-wittvector">WittVector</a> : 'a witt_ring * 'a vector -&gt; 'a witt_vec
  val <a href="#val-wittadd">WittAdd</a> : 'a witt_ring * 'a witt_vec * 'a witt_vec -&gt; 'a witt_vec
  val <a href="#val-wittmul">WittMul</a> : 'a witt_ring * 'a witt_vec * 'a witt_vec -&gt; 'a witt_vec
  val <a href="#val-wittfrobenius">WittFrobenius</a> : 'a witt_ring * 'a witt_vec -&gt; 'a witt_vec
  val <a href="#val-wittverschiebung">WittVerschiebung</a> : 'a witt_ring * 'a witt_vec -&gt; 'a witt_vec
  val <a href="#val-wittteichmullerlift">WittTeichmullerLift</a> : 'a witt_ring * 'a -&gt; 'a witt_vec
  val <a href="#val-wittghostcomponents">WittGhostComponents</a> : 'a witt_ring * 'a witt_vec -&gt; 'a vector
  val <a href="#val-artinschreierwittextension">ArtinSchreierWittExtension</a> : 'a AlgFunField.field * 'a AlgFunField.elt witt_vec * string -&gt; 'a AlgFunField.tower_ext
  val <a href="#val-orepolynomialring">OrePolynomialRing</a> : 'a RingCtx.field_ctx * IntInf.int * string -&gt; 'a ore_ring
  val <a href="#val-carlitzmodule">CarlitzModule</a> : 'k RingCtx.finite_field_ctx * string -&gt; ('k, 'k RatFunc.rfrac) drinfeld_mod
  val <a href="#val-hayesmodule">HayesModule</a> : 'k AlgFunField.field * 'k -&gt; ('k, 'k AlgFunField.elt) drinfeld_mod
  val <a href="#val-drinfeldrank">DrinfeldRank</a> : ('k, 'a) drinfeld_mod -&gt; int
  val <a href="#val-torsionpolynomial">TorsionPolynomial</a> : FunFieldBudget.t * ('k, 'a) drinfeld_mod * 'k PolyCtx.poly -&gt; 'a PolyCtx.poly
  val <a href="#val-primitivetorsionpolynomial">PrimitiveTorsionPolynomial</a> : FunFieldBudget.t * ('k, 'a) drinfeld_mod * 'k PolyCtx.poly -&gt; 'a PolyCtx.poly
  val <a href="#val-carlitzrayclassfield">CarlitzRayClassField</a> :
      FunFieldBudget.t * 'a RingCtx.finite_field_ctx * 'a PolyCtx.poly * {<a href="#fld-carlitzrayclassfield.xname">xName</a> : string, <a href="#fld-carlitzrayclassfield.yname">yName</a> : string}
      -&gt; 'a AlgFunField.field
  val <a href="#val-jinvariant">jInvariant</a> : 'a RingCtx.field_ctx * ('k, 'a) drinfeld_mod -&gt; 'a
end
</pre>

### <a name="type-ray_class_group"></a>`ray_class_group`

```sml
type 'a ray_class_group = 'a FunCft.ray_class_group
```

Ray divisor class group ([`FunCft.ray_class_group`](../../../math/funfield/sig/FUN_CFT.md#type-ray_class_group)).

### <a name="type-abelian_ext"></a>`abelian_ext`

```sml
type 'a abelian_ext = 'a FunCft.abelian_ext
```

Abelian function field extension ([`FunCft.abelian_ext`](../../../math/funfield/sig/FUN_CFT.md#type-abelian_ext)).

### <a name="type-witt_ring"></a>`witt_ring`

```sml
type 'a witt_ring
```

Length-`n` `p`\-typical Witt ring ([`WittRing.ring`](../../../math/funfield/sig/WITT_RING.md#type-ring)).

### <a name="type-witt_vec"></a>`witt_vec`

```sml
type 'a witt_vec
```

Witt vector ([`WittRing.vec`](../../../math/funfield/sig/WITT_RING.md#type-vec)).

### <a name="type-ore_ring"></a>`ore_ring`

```sml
type 'a ore_ring
```

Twisted Ore polynomial ring ([`DrinfeldMod.ore_ring`](../../../math/funfield/sig/DRINFELD_MOD.md#type-ore_ring)).

### <a name="type-ore_poly"></a>`ore_poly`

```sml
type 'a ore_poly
```

Twisted Ore polynomial ([`DrinfeldMod.ore_poly`](../../../math/funfield/sig/DRINFELD_MOD.md#type-ore_poly)).

### <a name="type-drinfeld_mod"></a>`drinfeld_mod`

```sml
type ('k, 'a) drinfeld_mod
```

Drinfeld module ([`DrinfeldMod.module`](../../../math/funfield/sig/DRINFELD_MOD.md#type-module)).

### <a name="val-rayresiduering"></a>`RayResidueRing`

```sml
val RayResidueRing : 'a AlgFunField.field * 'a Divisor.divisor -> AbelianGroup.t
```

`RayResidueRing (f, m)` computes `(O_m / m)^*`.

### <a name="val-rayclassgroup"></a>`RayClassGroup`

```sml
val RayClassGroup : 'a AlgFunField.field * 'a Divisor.divisor -> 'a ray_class_group
```

`RayClassGroup (f, m)` computes `Cl_m(F)` modulo effective divisor `m`.

### <a name="val-abelianextension"></a>`AbelianExtension`

```sml
val AbelianExtension : 'a ray_class_group * AbelianGroup.elt list -> 'a abelian_ext
```

`AbelianExtension (rcg, subGens)` constructs class field `E / F` for `rcg / <subGens>`.

### <a name="val-conductor"></a>`Conductor`

```sml
val Conductor : 'a abelian_ext -> 'a Divisor.divisor
```

`Conductor ext` returns the minimal conductor divisor `f(E / F)`.

### <a name="val-artinmap"></a>`ArtinMap`

```sml
val ArtinMap : 'a abelian_ext * 'a Divisor.divisor -> AbelianGroup.elt
```

`ArtinMap (ext, d)` evaluates `(d, E / F)` in `Gal(E / F)`.

### <a name="val-normgroup"></a>`NormGroup`

```sml
val NormGroup : 'a AlgFunField.tower_ext * 'a Divisor.divisor -> {rcg : 'a ray_class_group, normSubgroup : AbelianGroup.subgroup}
```

`NormGroup (tower, m)` computes the norm subgroup of finite abelian tower `E / F`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-normgroup.rcg"></a>`rcg` | `'a ray_class_group` |  |
| <a name="fld-normgroup.normsubgroup"></a>`normSubgroup` | `AbelianGroup.subgroup` |  |

### <a name="val-kummerextension"></a>`KummerExtension`

```sml
val KummerExtension : 'a AlgFunField.field * int * 'a AlgFunField.elt * string -> 'a AlgFunField.tower_ext
```

`KummerExtension (f, n, a, genName)` constructs cyclic Kummer extension `F(a^(1/n))`.

### <a name="val-artinschreierextension"></a>`ArtinSchreierExtension`

```sml
val ArtinSchreierExtension : 'a AlgFunField.field * 'a AlgFunField.elt * string -> 'a AlgFunField.tower_ext
```

`ArtinSchreierExtension (f, a, genName)` constructs cyclic degree-`p` Artin-Schreier extension.

### <a name="val-explicitfunctionfield"></a>`ExplicitFunctionField`

```sml
val ExplicitFunctionField : 'a abelian_ext * string -> 'a AlgFunField.tower_ext
```

`ExplicitFunctionField (ext, genName)` realizes abelian class field `ext` explicitly.

### <a name="val-wittring"></a>`WittRing`

```sml
val WittRing : FunFieldBudget.t * 'a RingCtx.ring_ctx * IntInf.int * int -> 'a witt_ring
```

`WittRing (bdg, baseCtx, p, len)` constructs `W_len(R)` at prime `p`.

### <a name="val-wittvector"></a>`WittVector`

```sml
val WittVector : 'a witt_ring * 'a vector -> 'a witt_vec
```

`WittVector (w, cs)` constructs a Witt vector from length-`len` component vector `cs`.

### <a name="val-wittadd"></a>`WittAdd`

```sml
val WittAdd : 'a witt_ring * 'a witt_vec * 'a witt_vec -> 'a witt_vec
```

`WittAdd (w, a, b)` computes Witt vector sum `a + b`.

### <a name="val-wittmul"></a>`WittMul`

```sml
val WittMul : 'a witt_ring * 'a witt_vec * 'a witt_vec -> 'a witt_vec
```

`WittMul (w, a, b)` computes Witt vector product `a * b`.

### <a name="val-wittfrobenius"></a>`WittFrobenius`

```sml
val WittFrobenius : 'a witt_ring * 'a witt_vec -> 'a witt_vec
```

`WittFrobenius (w, a)` applies the Witt Frobenius `F`.

### <a name="val-wittverschiebung"></a>`WittVerschiebung`

```sml
val WittVerschiebung : 'a witt_ring * 'a witt_vec -> 'a witt_vec
```

`WittVerschiebung (w, a)` applies the Verschiebung shift `V`.

### <a name="val-wittteichmullerlift"></a>`WittTeichmullerLift`

```sml
val WittTeichmullerLift : 'a witt_ring * 'a -> 'a witt_vec
```

`WittTeichmullerLift (w, a)` returns `[a] = (a, 0, ..., 0)` in `W_n(R)`.

### <a name="val-wittghostcomponents"></a>`WittGhostComponents`

```sml
val WittGhostComponents : 'a witt_ring * 'a witt_vec -> 'a vector
```

`WittGhostComponents (w, v)` computes the ghost vector of `v`.

### <a name="val-artinschreierwittextension"></a>`ArtinSchreierWittExtension`

```sml
val ArtinSchreierWittExtension : 'a AlgFunField.field * 'a AlgFunField.elt witt_vec * string -> 'a AlgFunField.tower_ext
```

`ArtinSchreierWittExtension (f, a, genName)` builds the cyclic `p^n`\-extension defined by `F(y) - y = a`.

### <a name="val-orepolynomialring"></a>`OrePolynomialRing`

```sml
val OrePolynomialRing : 'a RingCtx.field_ctx * IntInf.int * string -> 'a ore_ring
```

`OrePolynomialRing (fctx, qPower, tauName)` constructs twisted ring `K{tau}`.

### <a name="val-carlitzmodule"></a>`CarlitzModule`

```sml
val CarlitzModule : 'k RingCtx.finite_field_ctx * string -> ('k, 'k RatFunc.rfrac) drinfeld_mod
```

`CarlitzModule (ffCtx, varName)` constructs the rank-1 Carlitz module over `F_q(T)`.

### <a name="val-hayesmodule"></a>`HayesModule`

```sml
val HayesModule : 'k AlgFunField.field * 'k -> ('k, 'k AlgFunField.elt) drinfeld_mod
```

`HayesModule (f, signNorm)` constructs a sign-normalized rank-1 Hayes-Drinfeld module.

### <a name="val-drinfeldrank"></a>`DrinfeldRank`

```sml
val DrinfeldRank : ('k, 'a) drinfeld_mod -> int
```

`DrinfeldRank m` returns the rank `r >= 1` of Drinfeld module `m`.

### <a name="val-torsionpolynomial"></a>`TorsionPolynomial`

```sml
val TorsionPolynomial : FunFieldBudget.t * ('k, 'a) drinfeld_mod * 'k PolyCtx.poly -> 'a PolyCtx.poly
```

`TorsionPolynomial (bdg, m, a)` computes the additive `a`\-torsion polynomial `Phi_a(X)`.

### <a name="val-primitivetorsionpolynomial"></a>`PrimitiveTorsionPolynomial`

```sml
val PrimitiveTorsionPolynomial : FunFieldBudget.t * ('k, 'a) drinfeld_mod * 'k PolyCtx.poly -> 'a PolyCtx.poly
```

`PrimitiveTorsionPolynomial (bdg, m, a)` computes the primitive `a`\-torsion polynomial.

### <a name="val-carlitzrayclassfield"></a>`CarlitzRayClassField`

```sml
val CarlitzRayClassField :
    FunFieldBudget.t * 'a RingCtx.finite_field_ctx * 'a PolyCtx.poly * {xName : string, yName : string}
    -> 'a AlgFunField.field
```

`CarlitzRayClassField (bdg, ffCtx, modPoly, names)` constructs `F_q(T)(Lambda[modPoly])`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-carlitzrayclassfield.xname"></a>`xName` | `string` |  |
| <a name="fld-carlitzrayclassfield.yname"></a>`yName` | `string` |  |

### <a name="val-jinvariant"></a>`jInvariant`

```sml
val jInvariant : 'a RingCtx.field_ctx * ('k, 'a) drinfeld_mod -> 'a
```

`jInvariant (fctx, m)` returns the `j`\-invariant of rank-2 Drinfeld module `m`.

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_fld\_fun\_sig.sml; do not edit.</sub>

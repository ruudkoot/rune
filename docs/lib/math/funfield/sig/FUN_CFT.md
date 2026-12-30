# signature FUN_CFT

[Function Fields](../README.md) &rsaquo; Mathematics &rsaquo; **FUN_CFT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/math/funfield/fun\_cft\_sig.sml](../../../../../lib/math/funfield/fun_cft_sig.sml) |

## Synopsis

```sml
signature FUN_CFT
structure FunCft :> FUN_CFT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FunCft`](../str/FunCft.md) |  | [lib/math/funfield/fun\_cft.sml](../../../../../lib/math/funfield/fun_cft.sml) |

Global function field class field theory: ray divisor class groups
`Cl_m(F)` modulo effective modulus `m`, norm groups, conductors, Artin
reciprocity, cyclic Kummer and Artin-Schreier extensions, and explicit
abelian extensions of global function fields.

**Equivalents** Magma V2.30 H47 `RayClassGroup`, `RayResidueRing`,
`AbelianExtension`, `Conductor`, `NormGroup`, `ArtinMap`, `KummerExtension`,
`ArtinSchreierExtension`, `DegreeOfExactConstantField`, `Genus`.

## Contents

[Types](#types) &middot;
[Ray class groups and reciprocity](#ray-class-groups-and-reciprocity) &middot;
[Explicit cyclic Kummer, Artin-Schreier, and abelian realizations](#explicit-cyclic-kummer-artin-schreier-and-abelian-realizations)

## Interface

<pre>
signature FUN_CFT =
sig
  type 'a <a href="#type-ray_class_group">ray_class_group</a> = {
    <a href="#fld-ray_class_group.field">field</a> : 'a AlgFunField.field,
    <a href="#fld-ray_class_group.modulus">modulus</a> : 'a Divisor.divisor,
    <a href="#fld-ray_class_group.group">group</a> : AbelianGroup.t,
    <a href="#fld-ray_class_group.finitepart">finitePart</a> : AbelianGroup.t,
    <a href="#fld-ray_class_group.fromdivisor">fromDivisor</a> : ('a Divisor.divisor, AbelianGroup.elt) MathMap.hom,
    <a href="#fld-ray_class_group.todivisor">toDivisor</a> : (AbelianGroup.elt, 'a Divisor.divisor) MathMap.hom
  }
  type 'a <a href="#type-abelian_ext">abelian_ext</a> = {
    <a href="#fld-abelian_ext.basefield">baseField</a> : 'a AlgFunField.field,
    <a href="#fld-abelian_ext.modulus">modulus</a> : 'a Divisor.divisor,
    <a href="#fld-abelian_ext.conductor">conductor</a> : 'a Divisor.divisor,
    <a href="#fld-abelian_ext.galoisgroup">galoisGroup</a> : AbelianGroup.t,
    <a href="#fld-abelian_ext.degree">degree</a> : int,
    <a href="#fld-abelian_ext.exactconstdeg">exactConstDeg</a> : int,
    <a href="#fld-abelian_ext.genus">genus</a> : int,
    <a href="#fld-abelian_ext.artinmap">artinMap</a> : ('a Divisor.divisor, AbelianGroup.elt) MathMap.hom
  }
  val <a href="#val-rayresiduering">rayResidueRing</a> : 'a AlgFunField.field * 'a Divisor.divisor -&gt; AbelianGroup.t
  val <a href="#val-rayclassgroup">rayClassGroup</a> : 'a AlgFunField.field * 'a Divisor.divisor -&gt; 'a ray_class_group
  val <a href="#val-abelianextension">abelianExtension</a> : 'a ray_class_group * AbelianGroup.elt list -&gt; 'a abelian_ext
  val <a href="#val-conductor">conductor</a> : 'a abelian_ext -&gt; 'a Divisor.divisor
  val <a href="#val-artinmap">artinMap</a> : 'a abelian_ext * 'a Divisor.divisor -&gt; AbelianGroup.elt
  val <a href="#val-normgroup">normGroup</a> : 'a AlgFunField.tower_ext * 'a Divisor.divisor -&gt; {<a href="#fld-normgroup.rcg">rcg</a> : 'a ray_class_group, <a href="#fld-normgroup.normsubgroup">normSubgroup</a> : AbelianGroup.subgroup}
  val <a href="#val-kummerextension">kummerExtension</a> : 'a AlgFunField.field * int * 'a AlgFunField.elt * string -&gt; 'a AlgFunField.tower_ext
  val <a href="#val-artinschreierextension">artinSchreierExtension</a> : 'a AlgFunField.field * 'a AlgFunField.elt * string -&gt; 'a AlgFunField.tower_ext
  val <a href="#val-explicitabelianfield">explicitAbelianField</a> : 'a abelian_ext * string -&gt; 'a AlgFunField.tower_ext
end
</pre>

## Types

### <a name="type-ray_class_group"></a>`ray_class_group`

```sml
type 'a ray_class_group = {
  field : 'a AlgFunField.field,
  modulus : 'a Divisor.divisor,
  group : AbelianGroup.t,
  finitePart : AbelianGroup.t,
  fromDivisor : ('a Divisor.divisor, AbelianGroup.elt) MathMap.hom,
  toDivisor : (AbelianGroup.elt, 'a Divisor.divisor) MathMap.hom
}
```

Ray divisor class group `Cl_m(F)` modulo effective modulus divisor `m`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ray_class_group.field"></a>`field` | `'a AlgFunField.field` | Parent global function field `F / F_q`. |
| <a name="fld-ray_class_group.modulus"></a>`modulus` | `'a Divisor.divisor` | Effective modulus divisor `m >= 0`. |
| <a name="fld-ray_class_group.group"></a>`group` | `AbelianGroup.t` | Abelian group `Z (+) Cl_m^0(F)` (or finite quotient). |
| <a name="fld-ray_class_group.finitepart"></a>`finitePart` | `AbelianGroup.t` | Degree-0 ray class group `Cl_m^0(F)`. |
| <a name="fld-ray_class_group.fromdivisor"></a>`fromDivisor` | `('a Divisor.divisor, AbelianGroup.elt) MathMap.hom` | Ray class map on divisors coprime to `m`. |
| <a name="fld-ray_class_group.todivisor"></a>`toDivisor` | `(AbelianGroup.elt, 'a Divisor.divisor) MathMap.hom` | Representative lift into `Div_m(F)`. |

### <a name="type-abelian_ext"></a>`abelian_ext`

```sml
type 'a abelian_ext = {
  baseField : 'a AlgFunField.field,
  modulus : 'a Divisor.divisor,
  conductor : 'a Divisor.divisor,
  galoisGroup : AbelianGroup.t,
  degree : int,
  exactConstDeg : int,
  genus : int,
  artinMap : ('a Divisor.divisor, AbelianGroup.elt) MathMap.hom
}
```

Abelian extension `E / F` described by a finite-index subgroup of `Cl_m(F)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-abelian_ext.basefield"></a>`baseField` | `'a AlgFunField.field` | Base global function field `F`. |
| <a name="fld-abelian_ext.modulus"></a>`modulus` | `'a Divisor.divisor` | Defining modulus `m`. |
| <a name="fld-abelian_ext.conductor"></a>`conductor` | `'a Divisor.divisor` | Exact minimal conductor `f(E / F) <= m`. |
| <a name="fld-abelian_ext.galoisgroup"></a>`galoisGroup` | `AbelianGroup.t` | Abelian Galois group `Gal(E / F) = Cl_m(F) / U`. |
| <a name="fld-abelian_ext.degree"></a>`degree` | `int` | Extension degree `[E : F]`. |
| <a name="fld-abelian_ext.exactconstdeg"></a>`exactConstDeg` | `int` | Constant field extension degree `[K_E : K_F]`. |
| <a name="fld-abelian_ext.genus"></a>`genus` | `int` | Exact genus `g(E)` via conductor-discriminant formula. |
| <a name="fld-abelian_ext.artinmap"></a>`artinMap` | `('a Divisor.divisor, AbelianGroup.elt) MathMap.hom` | Artin reciprocity map `Div_f(F) -> Gal(E / F)`. |

## Ray class groups and reciprocity

### <a name="val-rayresiduering"></a>`rayResidueRing`

```sml
val rayResidueRing : 'a AlgFunField.field * 'a Divisor.divisor -> AbelianGroup.t
```

`rayResidueRing (f, m)` computes the multiplicative unit group `(O_m / m)^*` for effective modulus divisor `m`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `Unsupported`, or `Budget` if `m` is not effective or `f` is not global.

**Equivalents** Magma V2.30 H47 `RayResidueRing`.

### <a name="val-rayclassgroup"></a>`rayClassGroup`

```sml
val rayClassGroup : 'a AlgFunField.field * 'a Divisor.divisor -> 'a ray_class_group
```

`rayClassGroup (f, m)` computes the ray divisor group `Cl_m(F)` and degree-0 ray class group `Cl_m^0(F)` modulo effective `m`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `Unsupported`, or `Budget` on invalid `m`, non-global `f`, or budget overflow.

**Equivalents** Magma V2.30 H47 `RayClassGroup`.

### <a name="val-abelianextension"></a>`abelianExtension`

```sml
val abelianExtension : 'a ray_class_group * AbelianGroup.elt list -> 'a abelian_ext
```

`abelianExtension (rcg, subgroupGens)` builds the class-field descriptor `E / F` corresponding to `rcg / <subgroupGens>`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if the quotient is infinite.

**Equivalents** Magma V2.30 H47 `AbelianExtension`.

### <a name="val-conductor"></a>`conductor`

```sml
val conductor : 'a abelian_ext -> 'a Divisor.divisor
```

`conductor ext` returns the exact minimal conductor divisor `f(E / F)` of `ext`.

**Equivalents** Magma V2.30 H47 `Conductor`.

### <a name="val-artinmap"></a>`artinMap`

```sml
val artinMap : 'a abelian_ext * 'a Divisor.divisor -> AbelianGroup.elt
```

`artinMap (ext, d)` evaluates the Artin reciprocity symbol `(d, E/F)` in `Gal(E/F)` for divisor `d` coprime to `conductor ext`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if support of `d` meets `conductor ext`.

### <a name="val-normgroup"></a>`normGroup`

```sml
val normGroup : 'a AlgFunField.tower_ext * 'a Divisor.divisor -> {rcg : 'a ray_class_group, normSubgroup : AbelianGroup.subgroup}
```

`normGroup (tower, m)` computes the norm subgroup `N_{E/F}(Cl_{m_E}(E))` inside `Cl_m(F)` for finite abelian tower `E / F`.

**Equivalents** Magma V2.30 H47 `NormGroup`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-normgroup.rcg"></a>`rcg` | `'a ray_class_group` |  |
| <a name="fld-normgroup.normsubgroup"></a>`normSubgroup` | `AbelianGroup.subgroup` |  |

## Explicit cyclic Kummer, Artin-Schreier, and abelian realizations

### <a name="val-kummerextension"></a>`kummerExtension`

```sml
val kummerExtension : 'a AlgFunField.field * int * 'a AlgFunField.elt * string -> 'a AlgFunField.tower_ext
```

`kummerExtension (f, n, a, genName)` constructs the cyclic Kummer extension `F(a^(1/n))` when `gcd(n, char F) = 1` and `F` contains `mu_n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `NotIrreducible`, or `Unsupported` on invalid `n` or `a`.

**Equivalents** Magma V2.30 H47 `KummerExtension`.

### <a name="val-artinschreierextension"></a>`artinSchreierExtension`

```sml
val artinSchreierExtension : 'a AlgFunField.field * 'a AlgFunField.elt * string -> 'a AlgFunField.tower_ext
```

`artinSchreierExtension (f, a, genName)` constructs the cyclic degree-`p` Artin-Schreier extension `F[z]/(z^p - z - a)` in char `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `NotIrreducible`, or `Unsupported` if `char F = 0` or `z^p - z - a` splits over `F`.

**Equivalents** Magma V2.30 H47 `ArtinSchreierExtension`.

### <a name="val-explicitabelianfield"></a>`explicitAbelianField`

```sml
val explicitAbelianField : 'a abelian_ext * string -> 'a AlgFunField.tower_ext
```

`explicitAbelianField (ext, genName)` computes an explicit defining tower `E / F` realizing class field `ext`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` or `Budget` if realization exceeds budget.

**Equivalents** Magma V2.30 H47 `FunctionField(A)`.

---

<sub>Generated by runedoc from lib/math/funfield/fun\_cft\_sig.sml; do not edit.</sub>

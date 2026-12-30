# signature MATH_MAP

[Core Algebra and Algebraic Domains](../README.md) &rsaquo; Mathematics &rsaquo; **MATH_MAP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/math/algebra/math\_map\_sig.sml](../../../../../lib/math/algebra/math_map_sig.sml) |

## Synopsis

```sml
signature MATH_MAP
structure MathMap :> MATH_MAP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MathMap`](../str/MathMap.md) |  | [lib/math/algebra/math\_map.sml](../../../../../lib/math/algebra/math_map.sml) |

First-class immutable mathematical maps, structure-preserving homomorphisms,
and bijective isomorphisms with optional preimage/section, kernel, and image
witnesses across all `lib/math/*` algebraic domains.

**Equivalents** Magma [`map`](#type-map), `pmap`, [`hom`](#type-hom), `Kernel`, `Image`, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain),
`Codomain`, `@@`; SageMath `Morphism`, `RingHomomorphism`,
`GroupHomomorphism`.

## Contents

[Types](#types) &middot;
[Construction](#construction) &middot;
[Evaluation, preimage, and composition](#evaluation-preimage-and-composition)

## Interface

<pre>
signature MATH_MAP =
sig
  datatype <a href="#type-hom_kind">hom_kind</a> =
      <a href="#con-generalmap">GeneralMap</a>
    | <a href="#con-grouphom">GroupHom</a>
    | <a href="#con-ringhom">RingHom</a>
    | <a href="#con-fieldhom">FieldHom</a>
    | <a href="#con-modulehom">ModuleHom</a>
    | <a href="#con-algebrahom">AlgebraHom</a>
    | <a href="#con-schememap">SchemeMap</a>
  type ('a, 'b) <a href="#type-map">map</a> = {
    <a href="#fld-map.domainname">domainName</a> : string,
    <a href="#fld-map.codomainname">codomainName</a> : string,
    <a href="#fld-map.applyopt">applyOpt</a> : 'a -&gt; 'b option,
    <a href="#fld-map.preimageopt">preimageOpt</a> : ('b -&gt; 'a option) option
  }
  type ('a, 'b) <a href="#type-hom">hom</a> = {
    <a href="#fld-hom.kind">kind</a> : hom_kind,
    <a href="#fld-hom.map">map</a> : ('a, 'b) map,
    <a href="#fld-hom.isinjectiveopt">isInjectiveOpt</a> : bool option,
    <a href="#fld-hom.issurjectiveopt">isSurjectiveOpt</a> : bool option,
    <a href="#fld-hom.kernelgensopt">kernelGensOpt</a> : 'a list option,
    <a href="#fld-hom.imagegensopt">imageGensOpt</a> : 'b list option
  }
  type ('a, 'b) <a href="#type-iso">iso</a> = {
    <a href="#fld-iso.forward">forward</a> : ('a, 'b) hom,
    <a href="#fld-iso.backward">backward</a> : ('b, 'a) hom
  }
  val <a href="#val-totalmap">totalMap</a> : {
    <a href="#fld-totalmap.domainname">domainName</a> : string,
    <a href="#fld-totalmap.codomainname">codomainName</a> : string,
    <a href="#fld-totalmap.apply">apply</a> : 'a -&gt; 'b,
    <a href="#fld-totalmap.preimageopt">preimageOpt</a> : ('b -&gt; 'a option) option
  } -&gt; ('a, 'b) map
  val <a href="#val-partialmap">partialMap</a> : {
    <a href="#fld-partialmap.domainname">domainName</a> : string,
    <a href="#fld-partialmap.codomainname">codomainName</a> : string,
    <a href="#fld-partialmap.applyopt">applyOpt</a> : 'a -&gt; 'b option,
    <a href="#fld-partialmap.preimageopt">preimageOpt</a> : ('b -&gt; 'a option) option
  } -&gt; ('a, 'b) map
  val <a href="#val-identitymap">identityMap</a> : string -&gt; ('a, 'a) map
  val <a href="#val-makehom">makeHom</a> : {
    <a href="#fld-makehom.kind">kind</a> : hom_kind,
    <a href="#fld-makehom.map">map</a> : ('a, 'b) map,
    <a href="#fld-makehom.isinjectiveopt">isInjectiveOpt</a> : bool option,
    <a href="#fld-makehom.issurjectiveopt">isSurjectiveOpt</a> : bool option,
    <a href="#fld-makehom.kernelgensopt">kernelGensOpt</a> : 'a list option,
    <a href="#fld-makehom.imagegensopt">imageGensOpt</a> : 'b list option
  } -&gt; ('a, 'b) hom
  val <a href="#val-identityhom">identityHom</a> : hom_kind * string -&gt; ('a, 'a) hom
  val <a href="#val-makeiso">makeIso</a> : ('a, 'b) hom * ('b, 'a) hom -&gt; ('a, 'b) iso
  val <a href="#val-apply">apply</a> : ('a, 'b) map * 'a -&gt; 'b
  val <a href="#val-applyhom">applyHom</a> : ('a, 'b) hom * 'a -&gt; 'b
  val <a href="#val-preimage">preimage</a> : ('a, 'b) map * 'b -&gt; 'a option
  val <a href="#val-preimagehom">preimageHom</a> : ('a, 'b) hom * 'b -&gt; 'a option
  val <a href="#val-composemap">composeMap</a> : ('a, 'b) map * ('b, 'c) map -&gt; ('a, 'c) map
  val <a href="#val-composehom">composeHom</a> : ('a, 'b) hom * ('b, 'c) hom -&gt; ('a, 'c) hom
  val <a href="#val-invertiso">invertIso</a> : ('a, 'b) iso -&gt; ('b, 'a) iso
  val <a href="#val-composeiso">composeIso</a> : ('a, 'b) iso * ('b, 'c) iso -&gt; ('a, 'c) iso
  val <a href="#val-verifyisoon">verifyIsoOn</a> : (('a * 'a -&gt; bool) * ('b * 'b -&gt; bool)) -&gt; ('a, 'b) iso * 'a list * 'b list -&gt; bool
end
</pre>

## Types

### <a name="type-hom_kind"></a>`hom_kind`

```sml
datatype hom_kind =
    GeneralMap
  | GroupHom
  | RingHom
  | FieldHom
  | ModuleHom
  | AlgebraHom
  | SchemeMap
```

Algebraic category preserved by a homomorphism.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-generalmap"></a>`GeneralMap` |  | Set-theoretic or partial map without algebraic structure. |
| <a name="con-grouphom"></a>`GroupHom` |  | Group homomorphism preserving product and identity. |
| <a name="con-ringhom"></a>`RingHom` |  | Unital ring homomorphism preserving `+`, `*`, `1`. |
| <a name="con-fieldhom"></a>`FieldHom` |  | Field embedding preserving field operations. |
| <a name="con-modulehom"></a>`ModuleHom` |  | `R`\-linear module homomorphism. |
| <a name="con-algebrahom"></a>`AlgebraHom` |  | `R`\-algebra homomorphism. |
| <a name="con-schememap"></a>`SchemeMap` |  | Morphism or rational map of algebraic schemes. |

### <a name="type-map"></a>`map`

```sml
type ('a, 'b) map = {
  domainName : string,
  codomainName : string,
  applyOpt : 'a -> 'b option,
  preimageOpt : ('b -> 'a option) option
}
```

General (possibly partial) mathematical map `D -> C` with optional preimage.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-map.domainname"></a>`domainName` | `string` |  |
| <a name="fld-map.codomainname"></a>`codomainName` | `string` |  |
| <a name="fld-map.applyopt"></a>`applyOpt` | `'a -> 'b option` |  |
| <a name="fld-map.preimageopt"></a>`preimageOpt` | `('b -> 'a option) option` |  |

### <a name="type-hom"></a>`hom`

```sml
type ('a, 'b) hom = {
  kind : hom_kind,
  map : ('a, 'b) map,
  isInjectiveOpt : bool option,
  isSurjectiveOpt : bool option,
  kernelGensOpt : 'a list option,
  imageGensOpt : 'b list option
}
```

First-class homomorphism carrying structural metadata and optional witnesses.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hom.kind"></a>`kind` | `hom_kind` |  |
| <a name="fld-hom.map"></a>`map` | `('a, 'b) map` |  |
| <a name="fld-hom.isinjectiveopt"></a>`isInjectiveOpt` | `bool option` |  |
| <a name="fld-hom.issurjectiveopt"></a>`isSurjectiveOpt` | `bool option` |  |
| <a name="fld-hom.kernelgensopt"></a>`kernelGensOpt` | `'a list option` |  |
| <a name="fld-hom.imagegensopt"></a>`imageGensOpt` | `'b list option` |  |

### <a name="type-iso"></a>`iso`

```sml
type ('a, 'b) iso = {
  forward : ('a, 'b) hom,
  backward : ('b, 'a) hom
}
```

First-class bijective isomorphism with explicit forward and backward homomorphisms.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-iso.forward"></a>`forward` | `('a, 'b) hom` |  |
| <a name="fld-iso.backward"></a>`backward` | `('b, 'a) hom` |  |

## Construction

### <a name="val-totalmap"></a>`totalMap`

```sml
val totalMap : {
  domainName : string,
  codomainName : string,
  apply : 'a -> 'b,
  preimageOpt : ('b -> 'a option) option
} -> ('a, 'b) map
```

`totalMap {domainName, codomainName, apply, preimageOpt}` builds a total mathematical map.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-totalmap.domainname"></a>`domainName` | `string` |  |
| <a name="fld-totalmap.codomainname"></a>`codomainName` | `string` |  |
| <a name="fld-totalmap.apply"></a>`apply` | `'a -> 'b` |  |
| <a name="fld-totalmap.preimageopt"></a>`preimageOpt` | `('b -> 'a option) option` |  |

### <a name="val-partialmap"></a>`partialMap`

```sml
val partialMap : {
  domainName : string,
  codomainName : string,
  applyOpt : 'a -> 'b option,
  preimageOpt : ('b -> 'a option) option
} -> ('a, 'b) map
```

`partialMap {domainName, codomainName, applyOpt, preimageOpt}` builds a partial mathematical map.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-partialmap.domainname"></a>`domainName` | `string` |  |
| <a name="fld-partialmap.codomainname"></a>`codomainName` | `string` |  |
| <a name="fld-partialmap.applyopt"></a>`applyOpt` | `'a -> 'b option` |  |
| <a name="fld-partialmap.preimageopt"></a>`preimageOpt` | `('b -> 'a option) option` |  |

### <a name="val-identitymap"></a>`identityMap`

```sml
val identityMap : string -> ('a, 'a) map
```

`identityMap name` returns the identity map on domain `name`.

### <a name="val-makehom"></a>`makeHom`

```sml
val makeHom : {
  kind : hom_kind,
  map : ('a, 'b) map,
  isInjectiveOpt : bool option,
  isSurjectiveOpt : bool option,
  kernelGensOpt : 'a list option,
  imageGensOpt : 'b list option
} -> ('a, 'b) hom
```

`makeHom {kind, map, isInjectiveOpt, isSurjectiveOpt, kernelGensOpt, imageGensOpt}` builds a homomorphism.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makehom.kind"></a>`kind` | `hom_kind` |  |
| <a name="fld-makehom.map"></a>`map` | `('a, 'b) map` |  |
| <a name="fld-makehom.isinjectiveopt"></a>`isInjectiveOpt` | `bool option` |  |
| <a name="fld-makehom.issurjectiveopt"></a>`isSurjectiveOpt` | `bool option` |  |
| <a name="fld-makehom.kernelgensopt"></a>`kernelGensOpt` | `'a list option` |  |
| <a name="fld-makehom.imagegensopt"></a>`imageGensOpt` | `'b list option` |  |

### <a name="val-identityhom"></a>`identityHom`

```sml
val identityHom : hom_kind * string -> ('a, 'a) hom
```

`identityHom (kind, name)` returns the identity homomorphism of category `kind` on `name`.

### <a name="val-makeiso"></a>`makeIso`

```sml
val makeIso : ('a, 'b) hom * ('b, 'a) hom -> ('a, 'b) iso
```

`makeIso (fwd, bwd)` constructs an isomorphism from mutually inverse homomorphisms `fwd` and `bwd`.

## Evaluation, preimage, and composition

### <a name="val-apply"></a>`apply`

```sml
val apply : ('a, 'b) map * 'a -> 'b
```

`apply (m, x)` evaluates `m` at `x`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x` is outside the domain of definition.

### <a name="val-applyhom"></a>`applyHom`

```sml
val applyHom : ('a, 'b) hom * 'a -> 'b
```

`applyHom (h, x)` evaluates homomorphism `h` at `x`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x` is outside the domain of definition.

### <a name="val-preimage"></a>`preimage`

```sml
val preimage : ('a, 'b) map * 'b -> 'a option
```

`preimage (m, y)` computes a preimage of `y` under `m` when a section/preimage oracle is present.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `Unsupported` if `m` carries no preimage function.

### <a name="val-preimagehom"></a>`preimageHom`

```sml
val preimageHom : ('a, 'b) hom * 'b -> 'a option
```

`preimageHom (h, y)` computes a preimage of `y` under homomorphism `h`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `Unsupported` if `h` carries no preimage function.

### <a name="val-composemap"></a>`composeMap`

```sml
val composeMap : ('a, 'b) map * ('b, 'c) map -> ('a, 'c) map
```

`composeMap (f, g)` returns the sequential composition `x |-> g (f x)` (diagrammatic right-action order matching Magma `f * g`).

**Equivalents** Magma `*` on maps.

### <a name="val-composehom"></a>`composeHom`

```sml
val composeHom : ('a, 'b) hom * ('b, 'c) hom -> ('a, 'c) hom
```

`composeHom (f, g)` returns the diagrammatic composite homomorphism `x |-> g (f x)`.

### <a name="val-invertiso"></a>`invertIso`

```sml
val invertIso : ('a, 'b) iso -> ('b, 'a) iso
```

`invertIso iso` swaps `forward` and `backward` of `iso`.

### <a name="val-composeiso"></a>`composeIso`

```sml
val composeIso : ('a, 'b) iso * ('b, 'c) iso -> ('a, 'c) iso
```

`composeIso (i1, i2)` composes isomorphisms `i1 : A -> B` and `i2 : B -> C`.

### <a name="val-verifyisoon"></a>`verifyIsoOn`

```sml
val verifyIsoOn : (('a * 'a -> bool) * ('b * 'b -> bool)) -> ('a, 'b) iso * 'a list * 'b list -> bool
```

`verifyIsoOn (eqA, eqB) (iso, sampleA, sampleB)` checks `bwd (fwd a) = a` and `fwd (bwd b) = b` on sample lists.

---

<sub>Generated by runedoc from lib/math/algebra/math\_map\_sig.sml; do not edit.</sub>

# signature PLANE_QUARTIC

[Algebraic, Modular, and Shimura Curves](../README.md) &rsaquo; Mathematics &rsaquo; **PLANE_QUARTIC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 28 of 28 entries documented |
| Tests | not listed |
| Source | [lib/math/curve/plane\_quartic\_sig.sml](../../../../../lib/math/curve/plane_quartic_sig.sml) |

## Synopsis

```sml
signature PLANE_QUARTIC
structure PlaneQuartic :> PLANE_QUARTIC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PlaneQuartic`](../str/PlaneQuartic.md) |  | [lib/math/curve/plane\_quartic.sml](../../../../../lib/math/curve/plane_quartic.sml) |

Smooth non-hyperelliptic genus-3 plane quartic curves `F(x, y, z) = 0` in `P^2`
with full Dixmier-Ohno invariants, reconstruction, 28 bitangents, projective
automorphism groups, and twists.

Computes exact Macaulay discriminants, all 13 Dixmier-Ohno invariants of
degrees `3` through `27` via Clebsch-Gordan differential pairings, weighted
projective equivalence, Lercier-Ritzenthaler reconstruction, bitangent
lines, `PGL_3` automorphisms as matrix and [`PermGroup.t`](../../group/sig/PERM_GROUP.md#type-t) representations,
and twists.

**Equivalents** Magma V2.30 H136 `DixmierOhnoInvariants`,
`DixmierOhnoInvariantsEqual`, `PlaneQuarticFromDixmierOhnoInvariants`,
`Bitangents`, `AutomorphismGroup`, `Twists`, `Discriminant`, `IsNonsingular`.

## Contents

[Types](#types) &middot;
[Construction, evaluation, and coordinate action](#construction-evaluation-and-coordinate-action) &middot;
[Smoothness, discriminant, and Dixmier-Ohno invariants](#smoothness-discriminant-and-dixmier-ohno-invariants) &middot;
[Bitangents, automorphisms, and twists](#bitangents-automorphisms-and-twists)

## Interface

<pre>
signature PLANE_QUARTIC =
sig
  type 'a <a href="#type-quartic">quartic</a> = 'a vector
  type 'a <a href="#type-line">line</a> = 'a * 'a * 'a
  type 'a <a href="#type-dixmier_ohno">dixmier_ohno</a> = {
    <a href="#fld-dixmier_ohno.i3">i3</a> : 'a,
    <a href="#fld-dixmier_ohno.i6">i6</a> : 'a,
    <a href="#fld-dixmier_ohno.i9">i9</a> : 'a,
    <a href="#fld-dixmier_ohno.j9">j9</a> : 'a,
    <a href="#fld-dixmier_ohno.i12">i12</a> : 'a,
    <a href="#fld-dixmier_ohno.j12">j12</a> : 'a,
    <a href="#fld-dixmier_ohno.i15">i15</a> : 'a,
    <a href="#fld-dixmier_ohno.j15">j15</a> : 'a,
    <a href="#fld-dixmier_ohno.i18">i18</a> : 'a,
    <a href="#fld-dixmier_ohno.j18">j18</a> : 'a,
    <a href="#fld-dixmier_ohno.i21">i21</a> : 'a,
    <a href="#fld-dixmier_ohno.j21">j21</a> : 'a,
    <a href="#fld-dixmier_ohno.i27">i27</a> : 'a
  }
  type 'a <a href="#type-auto_group">auto_group</a> = {
    <a href="#fld-auto_group.order">order</a> : int,
    <a href="#fld-auto_group.matrices">matrices</a> : 'a MatCtx.mat list,
    <a href="#fld-auto_group.generators">generators</a> : 'a MatCtx.mat list,
    <a href="#fld-auto_group.permgroup">permGroup</a> : PermGroup.t
  }
  val <a href="#val-fromcoeffs">fromCoeffs</a> : 'a vector -&gt; 'a quartic
  val <a href="#val-fromterms">fromTerms</a> : 'a RingCtx.field_ctx -&gt; ((int * int * int) * 'a) list -&gt; 'a quartic
  val <a href="#val-tompoly">toMPoly</a> : 'a RingCtx.field_ctx -&gt; 'a quartic -&gt; 'a MPoly.mpoly
  val <a href="#val-frommpoly">fromMPoly</a> : 'a RingCtx.field_ctx -&gt; 'a MPoly.mpoly -&gt; 'a quartic
  val <a href="#val-klein">klein</a> : 'a RingCtx.field_ctx -&gt; 'a quartic
  val <a href="#val-fermat">fermat</a> : 'a RingCtx.field_ctx -&gt; 'a quartic
  val <a href="#val-eval">eval</a> : 'a RingCtx.field_ctx -&gt; 'a quartic * ('a * 'a * 'a) -&gt; 'a
  val <a href="#val-transform">transform</a> : 'a RingCtx.field_ctx -&gt; 'a quartic * 'a MatCtx.mat -&gt; 'a quartic
  val <a href="#val-discriminant">discriminant</a> : 'a RingCtx.field_ctx -&gt; 'a quartic -&gt; 'a
  val <a href="#val-discriminantq">discriminantQ</a> : Rational.t quartic -&gt; Rational.t
  val <a href="#val-isnonsingular">isNonsingular</a> : 'a RingCtx.field_ctx -&gt; 'a quartic -&gt; bool
  val <a href="#val-dixmierohnoinvariants">dixmierOhnoInvariants</a> : 'a RingCtx.field_ctx -&gt; 'a quartic -&gt; 'a dixmier_ohno
  val <a href="#val-dixmierohnoinvariantsq">dixmierOhnoInvariantsQ</a> : Rational.t quartic -&gt; Rational.t dixmier_ohno
  val <a href="#val-dixmierohnotolist">dixmierOhnoToList</a> : 'a dixmier_ohno -&gt; 'a list
  val <a href="#val-isisomorphicgeometric">isIsomorphicGeometric</a> : 'a RingCtx.field_ctx -&gt; 'a dixmier_ohno * 'a dixmier_ohno -&gt; bool
  val <a href="#val-reconstructfromdixmierohnoq">reconstructFromDixmierOhnoQ</a> : Rational.t dixmier_ohno -&gt; Rational.t quartic option
  val <a href="#val-reconstructfromdixmierohnoff">reconstructFromDixmierOhnoFf</a> : FiniteField.field * FiniteField.elt dixmier_ohno -&gt; FiniteField.elt quartic option
  val <a href="#val-isbitangent">isBitangent</a> : 'a RingCtx.field_ctx -&gt; 'a quartic * 'a line -&gt; bool
  val <a href="#val-bitangentsff">bitangentsFf</a> : FiniteField.field * FiniteField.elt quartic -&gt; FiniteField.elt line list
  val <a href="#val-bitangentsq">bitangentsQ</a> : Rational.t quartic -&gt; Rational.t line list
  val <a href="#val-automorphismgroupff">automorphismGroupFf</a> : FiniteField.field * FiniteField.elt quartic -&gt; FiniteField.elt auto_group
  val <a href="#val-automorphismgroupq">automorphismGroupQ</a> : Rational.t quartic -&gt; Rational.t auto_group
  val <a href="#val-quadratictwist">quadraticTwist</a> : 'a RingCtx.field_ctx -&gt; 'a quartic * 'a MatCtx.mat * 'a -&gt; 'a quartic
  val <a href="#val-twistsff">twistsFf</a> : FiniteField.field * FiniteField.elt quartic -&gt; FiniteField.elt quartic list
end
</pre>

## Types

### <a name="type-quartic"></a>`quartic`

```sml
type 'a quartic = 'a vector
```

Ternary quartic `sum_{a+b+c=4} c_{a,b,c} * x^a * y^b * z^c` stored in canonical 15-monomial order.

Order of monomials `(a, b, c)`: `(4,0,0), (3,1,0), (3,0,1), (2,2,0), (2,1,1), (2,0,2), (1,3,0), (1,2,1), (1,1,2), (1,0,3), (0,4,0), (0,3,1), (0,2,2), (0,1,3), (0,0,4)`.

### <a name="type-line"></a>`line`

```sml
type 'a line = 'a * 'a * 'a
```

Projective line `u*x + v*y + w*z = 0` in the dual plane `(P^2)^*`.

### <a name="type-dixmier_ohno"></a>`dixmier_ohno`

```sml
type 'a dixmier_ohno = {
  i3 : 'a,
  i6 : 'a,
  i9 : 'a,
  j9 : 'a,
  i12 : 'a,
  j12 : 'a,
  i15 : 'a,
  j15 : 'a,
  i18 : 'a,
  j18 : 'a,
  i21 : 'a,
  j21 : 'a,
  i27 : 'a
}
```

Full 13-tuple of Dixmier-Ohno invariants of weights `3, 6, 9, 9, 12, 12, 15, 15, 18, 18, 21, 21, 27`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dixmier_ohno.i3"></a>`i3` | `'a` | Degree-3 invariant `I_3` (`GL_3` weight `4`). |
| <a name="fld-dixmier_ohno.i6"></a>`i6` | `'a` | Degree-6 Clebsch catalecticant invariant `I_6` (`GL_3` weight `8`). |
| <a name="fld-dixmier_ohno.i9"></a>`i9` | `'a` | Degree-9 primary invariant `I_9` (`GL_3` weight `12`). |
| <a name="fld-dixmier_ohno.j9"></a>`j9` | `'a` | Degree-9 secondary invariant `J_9` (`GL_3` weight `12`). |
| <a name="fld-dixmier_ohno.i12"></a>`i12` | `'a` | Degree-12 primary invariant `I_12` (`GL_3` weight `16`). |
| <a name="fld-dixmier_ohno.j12"></a>`j12` | `'a` | Degree-12 secondary invariant `J_12` (`GL_3` weight `16`). |
| <a name="fld-dixmier_ohno.i15"></a>`i15` | `'a` | Degree-15 primary invariant `I_15` (`GL_3` weight `20`). |
| <a name="fld-dixmier_ohno.j15"></a>`j15` | `'a` | Degree-15 secondary invariant `J_15` (`GL_3` weight `20`). |
| <a name="fld-dixmier_ohno.i18"></a>`i18` | `'a` | Degree-18 primary invariant `I_18` (`GL_3` weight `24`). |
| <a name="fld-dixmier_ohno.j18"></a>`j18` | `'a` | Degree-18 secondary invariant `J_18` (`GL_3` weight `24`). |
| <a name="fld-dixmier_ohno.i21"></a>`i21` | `'a` | Degree-21 secondary invariant `I_21` (`GL_3` weight `28`). |
| <a name="fld-dixmier_ohno.j21"></a>`j21` | `'a` | Degree-21 secondary invariant `J_21` (`GL_3` weight `28`). |
| <a name="fld-dixmier_ohno.i27"></a>`i27` | `'a` | Degree-27 discriminant invariant `I_27` (`GL_3` weight `36`). |

### <a name="type-auto_group"></a>`auto_group`

```sml
type 'a auto_group = {
  order : int,
  matrices : 'a MatCtx.mat list,
  generators : 'a MatCtx.mat list,
  permGroup : PermGroup.t
}
```

Projective automorphism group `Aut_K(C) <= PGL_3(K)` with matrix and permutation representations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-auto_group.order"></a>`order` | `int` | Exact order `\|Aut_K(C)\|` (`<= 168`). |
| <a name="fld-auto_group.matrices"></a>`matrices` | `'a MatCtx.mat list` | Complete list of canonicalized `3x3` matrices in `PGL_3(K)`. |
| <a name="fld-auto_group.generators"></a>`generators` | `'a MatCtx.mat list` | Generating set of `3x3` matrices. |
| <a name="fld-auto_group.permgroup"></a>`permGroup` | `PermGroup.t` | Faithful permutation representation as a verified `PermGroup.t`. |

## Construction, evaluation, and coordinate action

### <a name="val-fromcoeffs"></a>`fromCoeffs`

```sml
val fromCoeffs : 'a vector -> 'a quartic
```

`fromCoeffs cs` validates a length-15 coefficient vector in canonical monomial order.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length cs <> 15`.

### <a name="val-fromterms"></a>`fromTerms`

```sml
val fromTerms : 'a RingCtx.field_ctx -> ((int * int * int) * 'a) list -> 'a quartic
```

`fromTerms ctx terms` builds a ternary quartic from `((a, b, c), coeff)` pairs with `a + b + c = 4`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any exponent tuple is negative or does not sum to `4`.

### <a name="val-tompoly"></a>`toMPoly`

```sml
val toMPoly : 'a RingCtx.field_ctx -> 'a quartic -> 'a MPoly.mpoly
```

`toMPoly ctx q` converts ternary quartic `q` to a sparse 3-variable [`MPoly.mpoly`](../../poly/sig/MPOLY_CTX.md#type-mpoly) in `x, y, z`.

### <a name="val-frommpoly"></a>`fromMPoly`

```sml
val fromMPoly : 'a RingCtx.field_ctx -> 'a MPoly.mpoly -> 'a quartic
```

`fromMPoly ctx p` extracts a ternary quartic from homogeneous degree-4 [`MPoly.mpoly`](../../poly/sig/MPOLY_CTX.md#type-mpoly) `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is not homogeneous of degree `4` in `3` variables.

### <a name="val-klein"></a>`klein`

```sml
val klein : 'a RingCtx.field_ctx -> 'a quartic
```

`klein ctx` returns the Klein quartic `x^3*y + y^3*z + z^3*x` over `ctx`.

### <a name="val-fermat"></a>`fermat`

```sml
val fermat : 'a RingCtx.field_ctx -> 'a quartic
```

`fermat ctx` returns the Fermat quartic `x^4 + y^4 + z^4` over `ctx`.

### <a name="val-eval"></a>`eval`

```sml
val eval : 'a RingCtx.field_ctx -> 'a quartic * ('a * 'a * 'a) -> 'a
```

`eval ctx (q, (x, y, z))` evaluates `q(x, y, z)` over `ctx`.

### <a name="val-transform"></a>`transform`

```sml
val transform : 'a RingCtx.field_ctx -> 'a quartic * 'a MatCtx.mat -> 'a quartic
```

`transform ctx (q, g)` computes the pulled-back quartic `q^g(v) = q(g * v)` for `3x3` matrix `g`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `g` is not `3x3`.

## Smoothness, discriminant, and Dixmier-Ohno invariants

### <a name="val-discriminant"></a>`discriminant`

```sml
val discriminant : 'a RingCtx.field_ctx -> 'a quartic -> 'a
```

`discriminant ctx q` computes the exact degree-27 Macaulay discriminant `Res(q_x, q_y, q_z) / 4^7` of `q`.

**Equivalents** Magma V2.30 H136 `Discriminant`.

### <a name="val-discriminantq"></a>`discriminantQ`

```sml
val discriminantQ : Rational.t quartic -> Rational.t
```

`discriminantQ q` computes the exact rational discriminant of `q` via fraction-free [`IntMat.det`](../../linalg/sig/INT_MAT.md#val-det).

### <a name="val-isnonsingular"></a>`isNonsingular`

```sml
val isNonsingular : 'a RingCtx.field_ctx -> 'a quartic -> bool
```

`isNonsingular ctx q` returns `true` iff `q = 0` defines a smooth plane quartic curve.

**Equivalents** Magma V2.30 H136 `IsNonsingular`.

### <a name="val-dixmierohnoinvariants"></a>`dixmierOhnoInvariants`

```sml
val dixmierOhnoInvariants : 'a RingCtx.field_ctx -> 'a quartic -> 'a dixmier_ohno
```

`dixmierOhnoInvariants ctx q` computes all 13 Dixmier-Ohno invariants `(I3, ..., I27)` in characteristic not `2, 3, 5, 7`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` if `char(K)` is `2` or `3`.

**Equivalents** Magma V2.30 H136 `DixmierOhnoInvariants`.

### <a name="val-dixmierohnoinvariantsq"></a>`dixmierOhnoInvariantsQ`

```sml
val dixmierOhnoInvariantsQ : Rational.t quartic -> Rational.t dixmier_ohno
```

`dixmierOhnoInvariantsQ q` computes all 13 Dixmier-Ohno invariants over `Q` using fast [`discriminantQ`](#val-discriminantq).

### <a name="val-dixmierohnotolist"></a>`dixmierOhnoToList`

```sml
val dixmierOhnoToList : 'a dixmier_ohno -> 'a list
```

`dixmierOhnoToList inv` converts `inv` to its canonical 13-element list `[I3, I6, I9, J9, I12, J12, I15, J15, I18, J18, I21, J21, I27]`.

### <a name="val-isisomorphicgeometric"></a>`isIsomorphicGeometric`

```sml
val isIsomorphicGeometric : 'a RingCtx.field_ctx -> 'a dixmier_ohno * 'a dixmier_ohno -> bool
```

`isIsomorphicGeometric ctx (inv1, inv2)` tests weighted projective equality of Dixmier-Ohno invariant tuples in `P(3, 6, ..., 27)`.

**Equivalents** Magma V2.30 H136 `DixmierOhnoInvariantsEqual`.

### <a name="val-reconstructfromdixmierohnoq"></a>`reconstructFromDixmierOhnoQ`

```sml
val reconstructFromDixmierOhnoQ : Rational.t dixmier_ohno -> Rational.t quartic option
```

`reconstructFromDixmierOhnoQ inv` reconstructs a smooth plane quartic over `Q` realizing weighted invariants `inv`, or `NONE` if not realized over `Q`.

**Equivalents** Magma V2.30 H136 `PlaneQuarticFromDixmierOhnoInvariants`.

### <a name="val-reconstructfromdixmierohnoff"></a>`reconstructFromDixmierOhnoFf`

```sml
val reconstructFromDixmierOhnoFf : FiniteField.field * FiniteField.elt dixmier_ohno -> FiniteField.elt quartic option
```

`reconstructFromDixmierOhnoFf (ff, inv)` reconstructs a smooth plane quartic over `F_q` realizing weighted invariants `inv`, or `NONE`.

**Equivalents** Magma V2.30 H136 `PlaneQuarticFromDixmierOhnoInvariants`.

## Bitangents, automorphisms, and twists

### <a name="val-isbitangent"></a>`isBitangent`

```sml
val isBitangent : 'a RingCtx.field_ctx -> 'a quartic * 'a line -> bool
```

`isBitangent ctx (q, ln)` returns `true` iff line `ln` is a bitangent (or hyperflex tangent) of `q`.

### <a name="val-bitangentsff"></a>`bitangentsFf`

```sml
val bitangentsFf : FiniteField.field * FiniteField.elt quartic -> FiniteField.elt line list
```

`bitangentsFf (ff, q)` computes all `F_q`\-rational bitangent lines of smooth quartic `q` (`28` when split in odd char, up to `7` in char `2`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `q` is singular.

**Equivalents** Magma V2.30 H136 `Bitangents`.

### <a name="val-bitangentsq"></a>`bitangentsQ`

```sml
val bitangentsQ : Rational.t quartic -> Rational.t line list
```

`bitangentsQ q` computes all `Q`\-rational bitangent lines of smooth quartic `q`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `q` is singular.

**Equivalents** Magma V2.30 H136 `Bitangents`.

### <a name="val-automorphismgroupff"></a>`automorphismGroupFf`

```sml
val automorphismGroupFf : FiniteField.field * FiniteField.elt quartic -> FiniteField.elt auto_group
```

`automorphismGroupFf (ff, q)` computes `Aut_{F_q}(C) <= PGL_3(F_q)` as matrices and a verified [`PermGroup.t`](../../group/sig/PERM_GROUP.md#type-t).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `q` is singular.

**Equivalents** Magma V2.30 H136 `AutomorphismGroup`.

### <a name="val-automorphismgroupq"></a>`automorphismGroupQ`

```sml
val automorphismGroupQ : Rational.t quartic -> Rational.t auto_group
```

`automorphismGroupQ q` computes `Aut_Q(C) <= PGL_3(Q)` as matrices and a verified [`PermGroup.t`](../../group/sig/PERM_GROUP.md#type-t).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `q` is singular.

**Equivalents** Magma V2.30 H136 `AutomorphismGroup`.

### <a name="val-quadratictwist"></a>`quadraticTwist`

```sml
val quadraticTwist : 'a RingCtx.field_ctx -> 'a quartic * 'a MatCtx.mat * 'a -> 'a quartic
```

`quadraticTwist ctx (q, invol, d)` returns the quadratic twist of `q` by scalar `d` along order-2 automorphism `invol`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `invol` is not an order-2 symmetry of `q` or `d = 0`.

### <a name="val-twistsff"></a>`twistsFf`

```sml
val twistsFf : FiniteField.field * FiniteField.elt quartic -> FiniteField.elt quartic list
```

`twistsFf (ff, q)` enumerates `F_q`\-twists of smooth quartic `q` constructed from conjugacy classes of `Aut_{F_q}(C)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `q` is singular.

**Equivalents** Magma V2.30 H136 `Twists`.

---

<sub>Generated by runedoc from lib/math/curve/plane\_quartic\_sig.sml; do not edit.</sub>

# signature MAGMA_CRV_G3

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_CRV_G3**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 28 of 28 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_crv\_ell\_sig.sml](../../../../../lib/compat/magma/arith/magma_crv_ell_sig.sml) |

## Synopsis

```sml
signature MAGMA_CRV_G3
structure MagmaCrvG3 :> MAGMA_CRV_G3
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaCrvG3`](../str/MagmaCrvG3.md) | Magma V2.30 typed Plane Quartics compatibility facade (`H136`). | [lib/compat/magma/arith/magma\_crv\_ell.sml](../../../../../lib/compat/magma/arith/magma_crv_ell.sml) |

Magma V2.30 Plane Quartics (Genus 3 Curves) compatibility facade (`H136`).

**Equivalents** Magma V2.30 `H136` ([`DixmierOhnoInvariants`](#val-dixmierohnoinvariants),
[`DixmierOhnoInvariantsEqual`](#val-dixmierohnoinvariantsequal), `PlaneQuarticFromDixmierOhnoInvariants`,
`Bitangents`, `AutomorphismGroup`, `Twists`, [`Discriminant`](#val-discriminant), [`IsNonsingular`](#val-isnonsingular)).

## Interface

<pre>
signature MAGMA_CRV_G3 =
sig
  type 'a <a href="#type-quartic">quartic</a> = 'a PlaneQuartic.quartic
  type 'a <a href="#type-line">line</a> = 'a PlaneQuartic.line
  type 'a <a href="#type-dixmier_ohno">dixmier_ohno</a> = 'a PlaneQuartic.dixmier_ohno
  type 'a <a href="#type-auto_group">auto_group</a> = 'a PlaneQuartic.auto_group
  val <a href="#val-planequartic">PlaneQuartic</a> : 'a vector -&gt; 'a quartic
  val <a href="#val-planequarticfromterms">PlaneQuarticFromTerms</a> : 'a RingCtx.field_ctx -&gt; ((int * int * int) * 'a) list -&gt; 'a quartic
  val <a href="#val-tompoly">ToMPoly</a> : 'a RingCtx.field_ctx -&gt; 'a quartic -&gt; 'a MPoly.mpoly
  val <a href="#val-frommpoly">FromMPoly</a> : 'a RingCtx.field_ctx -&gt; 'a MPoly.mpoly -&gt; 'a quartic
  val <a href="#val-kleinquartic">KleinQuartic</a> : 'a RingCtx.field_ctx -&gt; 'a quartic
  val <a href="#val-fermatquartic">FermatQuartic</a> : 'a RingCtx.field_ctx -&gt; 'a quartic
  val <a href="#val-eval">Eval</a> : 'a RingCtx.field_ctx -&gt; 'a quartic * ('a * 'a * 'a) -&gt; 'a
  val <a href="#val-transform">Transform</a> : 'a RingCtx.field_ctx -&gt; 'a quartic * 'a MatCtx.mat -&gt; 'a quartic
  val <a href="#val-discriminant">Discriminant</a> : 'a RingCtx.field_ctx -&gt; 'a quartic -&gt; 'a
  val <a href="#val-discriminantq">DiscriminantQ</a> : Rational.t quartic -&gt; Rational.t
  val <a href="#val-isnonsingular">IsNonsingular</a> : 'a RingCtx.field_ctx -&gt; 'a quartic -&gt; bool
  val <a href="#val-dixmierohnoinvariants">DixmierOhnoInvariants</a> : 'a RingCtx.field_ctx -&gt; 'a quartic -&gt; 'a dixmier_ohno
  val <a href="#val-dixmierohnoinvariantsq">DixmierOhnoInvariantsQ</a> : Rational.t quartic -&gt; Rational.t dixmier_ohno
  val <a href="#val-dixmierohnotolist">DixmierOhnoToList</a> : 'a dixmier_ohno -&gt; 'a list
  val <a href="#val-dixmierohnoinvariantsequal">DixmierOhnoInvariantsEqual</a> : 'a RingCtx.field_ctx -&gt; 'a dixmier_ohno * 'a dixmier_ohno -&gt; bool
  val <a href="#val-planequarticfromdixmierohnoinvariantsq">PlaneQuarticFromDixmierOhnoInvariantsQ</a> : Rational.t dixmier_ohno -&gt; Rational.t quartic option
  val <a href="#val-planequarticfromdixmierohnoinvariantsff">PlaneQuarticFromDixmierOhnoInvariantsFF</a> : FiniteField.field * FiniteField.elt dixmier_ohno -&gt; FiniteField.elt quartic option
  val <a href="#val-isbitangent">IsBitangent</a> : 'a RingCtx.field_ctx -&gt; 'a quartic * 'a line -&gt; bool
  val <a href="#val-bitangentsff">BitangentsFF</a> : FiniteField.field * FiniteField.elt quartic -&gt; FiniteField.elt line list
  val <a href="#val-bitangentsq">BitangentsQ</a> : Rational.t quartic -&gt; Rational.t line list
  val <a href="#val-automorphismgroupff">AutomorphismGroupFF</a> : FiniteField.field * FiniteField.elt quartic -&gt; FiniteField.elt auto_group
  val <a href="#val-automorphismgroupq">AutomorphismGroupQ</a> : Rational.t quartic -&gt; Rational.t auto_group
  val <a href="#val-quadratictwist">QuadraticTwist</a> : 'a RingCtx.field_ctx -&gt; 'a quartic * 'a MatCtx.mat * 'a -&gt; 'a quartic
  val <a href="#val-twistsff">TwistsFF</a> : FiniteField.field * FiniteField.elt quartic -&gt; FiniteField.elt quartic list
end
</pre>

### <a name="type-quartic"></a>`quartic`

```sml
type 'a quartic = 'a PlaneQuartic.quartic
```

Ternary quartic in canonical 15-monomial order (`'a PlaneQuartic.quartic`).

### <a name="type-line"></a>`line`

```sml
type 'a line = 'a PlaneQuartic.line
```

Projective line `u*x + v*y + w*z = 0` (`'a PlaneQuartic.line`).

### <a name="type-dixmier_ohno"></a>`dixmier_ohno`

```sml
type 'a dixmier_ohno = 'a PlaneQuartic.dixmier_ohno
```

Full 13-tuple of Dixmier-Ohno invariants (`'a PlaneQuartic.dixmier_ohno`).

### <a name="type-auto_group"></a>`auto_group`

```sml
type 'a auto_group = 'a PlaneQuartic.auto_group
```

Projective automorphism group `Aut_K(C)` (`'a PlaneQuartic.auto_group`).

### <a name="val-planequartic"></a>`PlaneQuartic`

```sml
val PlaneQuartic : 'a vector -> 'a quartic
```

`PlaneQuartic cs` validates a length-15 coefficient vector in canonical monomial order.

### <a name="val-planequarticfromterms"></a>`PlaneQuarticFromTerms`

```sml
val PlaneQuarticFromTerms : 'a RingCtx.field_ctx -> ((int * int * int) * 'a) list -> 'a quartic
```

`PlaneQuarticFromTerms ctx terms` builds a ternary quartic from `((a, b, c), coeff)` terms.

### <a name="val-tompoly"></a>`ToMPoly`

```sml
val ToMPoly : 'a RingCtx.field_ctx -> 'a quartic -> 'a MPoly.mpoly
```

`ToMPoly ctx q` converts ternary quartic `q` to a sparse [`MPoly.mpoly`](../../../math/poly/sig/MPOLY_CTX.md#type-mpoly).

### <a name="val-frommpoly"></a>`FromMPoly`

```sml
val FromMPoly : 'a RingCtx.field_ctx -> 'a MPoly.mpoly -> 'a quartic
```

`FromMPoly ctx p` extracts a ternary quartic from homogeneous degree-4 [`MPoly.mpoly`](../../../math/poly/sig/MPOLY_CTX.md#type-mpoly).

### <a name="val-kleinquartic"></a>`KleinQuartic`

```sml
val KleinQuartic : 'a RingCtx.field_ctx -> 'a quartic
```

`KleinQuartic ctx` returns the Klein quartic `x^3*y + y^3*z + z^3*x`.

### <a name="val-fermatquartic"></a>`FermatQuartic`

```sml
val FermatQuartic : 'a RingCtx.field_ctx -> 'a quartic
```

`FermatQuartic ctx` returns the Fermat quartic `x^4 + y^4 + z^4`.

### <a name="val-eval"></a>`Eval`

```sml
val Eval : 'a RingCtx.field_ctx -> 'a quartic * ('a * 'a * 'a) -> 'a
```

`Eval ctx (q, pt)` evaluates `q(x, y, z)` over `ctx`.

### <a name="val-transform"></a>`Transform`

```sml
val Transform : 'a RingCtx.field_ctx -> 'a quartic * 'a MatCtx.mat -> 'a quartic
```

`Transform ctx (q, g)` pulls back quartic `q` by `3x3` matrix `g`.

### <a name="val-discriminant"></a>`Discriminant`

```sml
val Discriminant : 'a RingCtx.field_ctx -> 'a quartic -> 'a
```

`Discriminant ctx q` computes the exact degree-27 Macaulay discriminant of `q`.

### <a name="val-discriminantq"></a>`DiscriminantQ`

```sml
val DiscriminantQ : Rational.t quartic -> Rational.t
```

`DiscriminantQ q` computes the exact rational discriminant of `q`.

### <a name="val-isnonsingular"></a>`IsNonsingular`

```sml
val IsNonsingular : 'a RingCtx.field_ctx -> 'a quartic -> bool
```

`IsNonsingular ctx q` tests whether `q = 0` is a smooth plane quartic.

### <a name="val-dixmierohnoinvariants"></a>`DixmierOhnoInvariants`

```sml
val DixmierOhnoInvariants : 'a RingCtx.field_ctx -> 'a quartic -> 'a dixmier_ohno
```

`DixmierOhnoInvariants ctx q` computes all 13 Dixmier-Ohno invariants over `ctx`.

### <a name="val-dixmierohnoinvariantsq"></a>`DixmierOhnoInvariantsQ`

```sml
val DixmierOhnoInvariantsQ : Rational.t quartic -> Rational.t dixmier_ohno
```

`DixmierOhnoInvariantsQ q` computes all 13 Dixmier-Ohno invariants over `Q`.

### <a name="val-dixmierohnotolist"></a>`DixmierOhnoToList`

```sml
val DixmierOhnoToList : 'a dixmier_ohno -> 'a list
```

`DixmierOhnoToList inv` converts `inv` into its canonical 13-element list.

### <a name="val-dixmierohnoinvariantsequal"></a>`DixmierOhnoInvariantsEqual`

```sml
val DixmierOhnoInvariantsEqual : 'a RingCtx.field_ctx -> 'a dixmier_ohno * 'a dixmier_ohno -> bool
```

`DixmierOhnoInvariantsEqual ctx (inv1, inv2)` tests weighted projective equality of Dixmier-Ohno invariants.

### <a name="val-planequarticfromdixmierohnoinvariantsq"></a>`PlaneQuarticFromDixmierOhnoInvariantsQ`

```sml
val PlaneQuarticFromDixmierOhnoInvariantsQ : Rational.t dixmier_ohno -> Rational.t quartic option
```

`PlaneQuarticFromDixmierOhnoInvariantsQ inv` reconstructs a smooth plane quartic over `Q` from `inv`.

### <a name="val-planequarticfromdixmierohnoinvariantsff"></a>`PlaneQuarticFromDixmierOhnoInvariantsFF`

```sml
val PlaneQuarticFromDixmierOhnoInvariantsFF : FiniteField.field * FiniteField.elt dixmier_ohno -> FiniteField.elt quartic option
```

`PlaneQuarticFromDixmierOhnoInvariantsFF (ff, inv)` reconstructs a smooth plane quartic over `F_q` from `inv`.

### <a name="val-isbitangent"></a>`IsBitangent`

```sml
val IsBitangent : 'a RingCtx.field_ctx -> 'a quartic * 'a line -> bool
```

`IsBitangent ctx (q, ln)` tests whether projective line `ln` is a bitangent of `q`.

### <a name="val-bitangentsff"></a>`BitangentsFF`

```sml
val BitangentsFF : FiniteField.field * FiniteField.elt quartic -> FiniteField.elt line list
```

`BitangentsFF (ff, q)` computes all `F_q`\-rational bitangent lines of `q`.

### <a name="val-bitangentsq"></a>`BitangentsQ`

```sml
val BitangentsQ : Rational.t quartic -> Rational.t line list
```

`BitangentsQ q` computes all `Q`\-rational bitangent lines of `q`.

### <a name="val-automorphismgroupff"></a>`AutomorphismGroupFF`

```sml
val AutomorphismGroupFF : FiniteField.field * FiniteField.elt quartic -> FiniteField.elt auto_group
```

`AutomorphismGroupFF (ff, q)` computes `Aut_{F_q}(C) <= PGL_3(F_q)`.

### <a name="val-automorphismgroupq"></a>`AutomorphismGroupQ`

```sml
val AutomorphismGroupQ : Rational.t quartic -> Rational.t auto_group
```

`AutomorphismGroupQ q` computes `Aut_Q(C) <= PGL_3(Q)`.

### <a name="val-quadratictwist"></a>`QuadraticTwist`

```sml
val QuadraticTwist : 'a RingCtx.field_ctx -> 'a quartic * 'a MatCtx.mat * 'a -> 'a quartic
```

`QuadraticTwist ctx (q, invol, d)` twists `q` by `d` along involution `invol`.

### <a name="val-twistsff"></a>`TwistsFF`

```sml
val TwistsFF : FiniteField.field * FiniteField.elt quartic -> FiniteField.elt quartic list
```

`TwistsFF (ff, q)` enumerates `F_q`\-twists of smooth plane quartic `q`.

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_crv\_ell\_sig.sml; do not edit.</sub>

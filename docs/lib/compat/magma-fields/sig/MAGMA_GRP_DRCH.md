# signature MAGMA_GRP_DRCH

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRP_DRCH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 31 of 31 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_fld\_ab\_sig.sml](../../../../../lib/compat/magma/fields/magma_fld_ab_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRP_DRCH
structure MagmaGrpDrch :> MAGMA_GRP_DRCH where type drch_grp = ZnStar.group and type drch_elt = ZnStar.dchar and type gchar_grp = GChar.t and type gchar_elt = GChar.chi
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrpDrch`](../str/MagmaGrpDrch.md) | Magma V2.30 typed Dirichlet and Hecke Characters compatibility facade (`H43`). | [lib/compat/magma/fields/magma\_fld\_ab.sml](../../../../../lib/compat/magma/fields/magma_fld_ab.sml) |

Magma V2.30 Dirichlet and Hecke Characters compatibility facade (`H43`).

**Equivalents** Magma V2.30 H43 [`DirichletGroup`](#val-dirichletgroup), [`Elements`](#val-elements), [`Modulus`](#val-modulus),
[`Conductor`](#val-conductor), [`Order`](#val-order), [`IsPrimitive`](#val-isprimitive), [`IsOdd`](#val-isodd), [`Evaluate`](#val-evaluate), [`GaussSum`](#val-gausssum),
[`AssociatedPrimitiveCharacter`](#val-associatedprimitivecharacter), [`KroneckerCharacter`](#val-kroneckercharacter), [`HeckeCharacterGroup`](#val-heckecharactergroup),
`Grossencharacter`.

## Interface

<pre>
signature MAGMA_GRP_DRCH =
sig
  type <a href="#type-drch_grp">drch_grp</a>
  type <a href="#type-drch_elt">drch_elt</a>
  type <a href="#type-hecke_grp">hecke_grp</a> = NfExt.hecke_group
  type <a href="#type-hecke_elt">hecke_elt</a> = NfExt.hecke_char
  type <a href="#type-gchar_grp">gchar_grp</a>
  type <a href="#type-gchar_elt">gchar_elt</a>
  val <a href="#val-dirichletgroup">DirichletGroup</a> : IntInf.int -&gt; drch_grp
  val <a href="#val-modulus">Modulus</a> : drch_grp -&gt; IntInf.int
  val <a href="#val-elements">Elements</a> : drch_grp -&gt; drch_elt list
  val <a href="#val-conreycharacter">ConreyCharacter</a> : drch_grp * IntInf.int -&gt; drch_elt
  val <a href="#val-conductor">Conductor</a> : drch_grp * drch_elt -&gt; IntInf.int
  val <a href="#val-order">Order</a> : drch_grp * drch_elt -&gt; IntInf.int
  val <a href="#val-isprimitive">IsPrimitive</a> : drch_grp * drch_elt -&gt; bool
  val <a href="#val-isodd">IsOdd</a> : drch_grp * drch_elt -&gt; bool
  val <a href="#val-evaluate">Evaluate</a> : int -&gt; drch_grp * drch_elt * IntInf.int -&gt; ComplexBall.t
  val <a href="#val-evaluaterational">EvaluateRational</a> : drch_grp * drch_elt * IntInf.int -&gt; Rational.t option
  val <a href="#val-gausssum">GaussSum</a> : int -&gt; drch_grp * drch_elt -&gt; ComplexBall.t
  val <a href="#val-multiply">Multiply</a> : drch_grp * drch_elt * drch_elt -&gt; drch_elt
  val <a href="#val-conjugate">Conjugate</a> : drch_grp * drch_elt -&gt; drch_elt
  val <a href="#val-associatedprimitivecharacter">AssociatedPrimitiveCharacter</a> : drch_grp * drch_elt -&gt; drch_grp * drch_elt
  val <a href="#val-kroneckercharacter">KroneckerCharacter</a> : drch_grp * drch_elt -&gt; IntInf.int option
  val <a href="#val-heckecharactergroup">HeckeCharacterGroup</a> : Bnf.t * Ideal.modulus -&gt; hecke_grp
  val <a href="#val-heckeelements">HeckeElements</a> : hecke_grp -&gt; hecke_elt list
  val <a href="#val-heckeconductor">HeckeConductor</a> : hecke_grp * hecke_elt -&gt; Ideal.modulus
  val <a href="#val-heckeorder">HeckeOrder</a> : hecke_grp * hecke_elt -&gt; IntInf.int
  val <a href="#val-heckeevaluate">HeckeEvaluate</a> : int -&gt; hecke_grp * hecke_elt * Ideal.t -&gt; ComplexBall.t
  val <a href="#val-heckerootnumber">HeckeRootNumber</a> : int -&gt; hecke_grp * hecke_elt -&gt; ComplexBall.t
  val <a href="#val-grossencharactergroup">GrossencharacterGroup</a> : int -&gt; Bnf.t * Ideal.modulus -&gt; gchar_grp
  val <a href="#val-grossencharacteralgebraic">GrossencharacterAlgebraic</a> : gchar_grp * int vector * IntInf.int list -&gt; gchar_elt
  val <a href="#val-grossencharacterevaluate">GrossencharacterEvaluate</a> : int -&gt; gchar_grp * gchar_elt * Ideal.t -&gt; ComplexBall.t
  val <a href="#val-grossencharacterconductor">GrossencharacterConductor</a> : gchar_grp * gchar_elt -&gt; Ideal.t
end
</pre>

### <a name="type-drch_grp"></a>`drch_grp`

```sml
type drch_grp
```

Dirichlet character group modulo `N` ([`ZnStar.group`](../../../math/nt/sig/ZN_STAR.md#type-group)).

### <a name="type-drch_elt"></a>`drch_elt`

```sml
type drch_elt
```

Dirichlet character ([`ZnStar.dchar`](../../../math/nt/sig/ZN_STAR.md#type-dchar)).

### <a name="type-hecke_grp"></a>`hecke_grp`

```sml
type hecke_grp = NfExt.hecke_group
```

Finite-order Hecke character group ([`NfExt.hecke_group`](../../../math/nf/sig/NF_EXT.md#type-hecke_group)).

### <a name="type-hecke_elt"></a>`hecke_elt`

```sml
type hecke_elt = NfExt.hecke_char
```

Finite-order Hecke character ([`NfExt.hecke_char`](../../../math/nf/sig/NF_EXT.md#type-hecke_char)).

### <a name="type-gchar_grp"></a>`gchar_grp`

```sml
type gchar_grp
```

Grossencharacter group ([`GChar.t`](../../../math/nf/sig/GCHAR.md#type-t)).

### <a name="type-gchar_elt"></a>`gchar_elt`

```sml
type gchar_elt
```

Grossencharacter ([`GChar.chi`](../../../math/nf/sig/GCHAR.md#type-chi)).

### <a name="val-dirichletgroup"></a>`DirichletGroup`

```sml
val DirichletGroup : IntInf.int -> drch_grp
```

`DirichletGroup n` constructs the Dirichlet character group modulo `n >= 1`.

### <a name="val-modulus"></a>`Modulus`

```sml
val Modulus : drch_grp -> IntInf.int
```

`Modulus g` returns `N`.

### <a name="val-elements"></a>`Elements`

```sml
val Elements : drch_grp -> drch_elt list
```

`Elements g` lists all `phi(N)` Dirichlet characters in `g`.

### <a name="val-conreycharacter"></a>`ConreyCharacter`

```sml
val ConreyCharacter : drch_grp * IntInf.int -> drch_elt
```

`ConreyCharacter (g, m)` returns the Conrey character `chi_m` modulo `N`.

### <a name="val-conductor"></a>`Conductor`

```sml
val Conductor : drch_grp * drch_elt -> IntInf.int
```

`Conductor (g, chi)` returns the exact conductor `f | N` of `chi`.

### <a name="val-order"></a>`Order`

```sml
val Order : drch_grp * drch_elt -> IntInf.int
```

`Order (g, chi)` returns the multiplicative order of `chi`.

### <a name="val-isprimitive"></a>`IsPrimitive`

```sml
val IsPrimitive : drch_grp * drch_elt -> bool
```

`IsPrimitive (g, chi)` tests whether `Conductor (g, chi) = Modulus g`.

### <a name="val-isodd"></a>`IsOdd`

```sml
val IsOdd : drch_grp * drch_elt -> bool
```

`IsOdd (g, chi)` returns `true` iff `chi(~1) = ~1`.

### <a name="val-evaluate"></a>`Evaluate`

```sml
val Evaluate : int -> drch_grp * drch_elt * IntInf.int -> ComplexBall.t
```

`Evaluate prec (g, chi, a)` evaluates `chi(a)` at `prec` bits.

### <a name="val-evaluaterational"></a>`EvaluateRational`

```sml
val EvaluateRational : drch_grp * drch_elt * IntInf.int -> Rational.t option
```

`EvaluateRational (g, chi, a)` returns `SOME r` (`chi(a) = exp(2*pi*i*r)`) if coprime, else `NONE`.

### <a name="val-gausssum"></a>`GaussSum`

```sml
val GaussSum : int -> drch_grp * drch_elt -> ComplexBall.t
```

`GaussSum prec (g, chi)` computes the Gauss sum `tau_1(chi)` at `prec` bits.

### <a name="val-multiply"></a>`Multiply`

```sml
val Multiply : drch_grp * drch_elt * drch_elt -> drch_elt
```

`Multiply (g, c1, c2)` multiplies two Dirichlet characters modulo `N`.

### <a name="val-conjugate"></a>`Conjugate`

```sml
val Conjugate : drch_grp * drch_elt -> drch_elt
```

`Conjugate (g, c)` returns `c^-1`.

### <a name="val-associatedprimitivecharacter"></a>`AssociatedPrimitiveCharacter`

```sml
val AssociatedPrimitiveCharacter : drch_grp * drch_elt -> drch_grp * drch_elt
```

`AssociatedPrimitiveCharacter (g, chi)` returns `(g0, chi0)` modulo `Conductor (g, chi)`.

### <a name="val-kroneckercharacter"></a>`KroneckerCharacter`

```sml
val KroneckerCharacter : drch_grp * drch_elt -> IntInf.int option
```

`KroneckerCharacter (g, chi)` returns `SOME D` if `chi` is quadratic, else `NONE`.

### <a name="val-heckecharactergroup"></a>`HeckeCharacterGroup`

```sml
val HeckeCharacterGroup : Bnf.t * Ideal.modulus -> hecke_grp
```

`HeckeCharacterGroup (bnf, modl)` initializes the finite-order Hecke character group of `modl`.

### <a name="val-heckeelements"></a>`HeckeElements`

```sml
val HeckeElements : hecke_grp -> hecke_elt list
```

`HeckeElements hg` returns all finite-order Hecke characters in `hg`.

### <a name="val-heckeconductor"></a>`HeckeConductor`

```sml
val HeckeConductor : hecke_grp * hecke_elt -> Ideal.modulus
```

`HeckeConductor (hg, chi)` returns the exact conductor modulus of `chi`.

### <a name="val-heckeorder"></a>`HeckeOrder`

```sml
val HeckeOrder : hecke_grp * hecke_elt -> IntInf.int
```

`HeckeOrder (hg, chi)` returns the multiplicative order of `chi`.

### <a name="val-heckeevaluate"></a>`HeckeEvaluate`

```sml
val HeckeEvaluate : int -> hecke_grp * hecke_elt * Ideal.t -> ComplexBall.t
```

`HeckeEvaluate prec (hg, chi, idl)` evaluates `chi(idl)` at `prec` bits.

### <a name="val-heckerootnumber"></a>`HeckeRootNumber`

```sml
val HeckeRootNumber : int -> hecke_grp * hecke_elt -> ComplexBall.t
```

`HeckeRootNumber prec (hg, chi)` computes the Artin root number `W(chi)` at `prec` bits.

### <a name="val-grossencharactergroup"></a>`GrossencharacterGroup`

```sml
val GrossencharacterGroup : int -> Bnf.t * Ideal.modulus -> gchar_grp
```

`GrossencharacterGroup prec (bnf, modl)` initializes the Grossencharacter space of `modl`.

### <a name="val-grossencharacteralgebraic"></a>`GrossencharacterAlgebraic`

```sml
val GrossencharacterAlgebraic : gchar_grp * int vector * IntInf.int list -> gchar_elt
```

`GrossencharacterAlgebraic (gc, infType, finitePart)` builds an algebraic Grossencharacter.

### <a name="val-grossencharacterevaluate"></a>`GrossencharacterEvaluate`

```sml
val GrossencharacterEvaluate : int -> gchar_grp * gchar_elt * Ideal.t -> ComplexBall.t
```

`GrossencharacterEvaluate prec (gc, c, idl)` evaluates Grossencharacter `c` at `idl`.

### <a name="val-grossencharacterconductor"></a>`GrossencharacterConductor`

```sml
val GrossencharacterConductor : gchar_grp * gchar_elt -> Ideal.t
```

`GrossencharacterConductor (gc, c)` returns the minimal finite ideal conductor of `c`.

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_fld\_ab\_sig.sml; do not edit.</sub>

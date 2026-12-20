# signature BNR

[Number Fields](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **BNR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/math/nf/bnr\_sig.sml](../../../../../lib/math/nf/bnr_sig.sml) |

## Synopsis

```sml
signature BNR
structure Bnr :> BNR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Bnr`](../str/Bnr.md) |  | [lib/math/nf/bnr.sml](../../../../../lib/math/nf/bnr.sml) |

Ray class groups and computational Class Field Theory (`bnr`): conductors,
class numbers, discriminant enumeration, Kummer &amp; Stark class-field
construction, Hecke L-values `L(1, chi)`, root numbers, Stark units, and
Grunwald-Wang extensions.

**Equivalents** PARI/GP `bnrinit`, `bnrconductor`, `bnrconductorofchar`,
`bnrisconductor`, `bnrclassno`, `bnrclassnolist`, `bnrdisc`, `bnrdisclist`,
`bnrclassfield`, `bnrcompositum`, `bnrgaloisapply`, `bnrgaloismatrix`,
`bnrisgalois`, `bnrisprincipal`, `bnrmap`, `bnrchar`, `bnrL1`,
`bnrrootnumber`, `bnrstark`, `bnrstarkunit`, `nfgrunwaldwang`.

## Contents

[Types](#types) &middot;
[Ray class group construction and invariants](#ray-class-group-construction-and-invariants) &middot;
[Conductors, discriminants, Galois action, and characters](#conductors-discriminants-galois-action-and-characters) &middot;
[Class field construction, Hecke L-values, Stark units, and Grunwald-Wang](#class-field-construction-hecke-l-values-stark-units-and-grunwald-wang)

## Interface

<pre>
signature BNR =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-ray_char">ray_char</a> = AbelianGroup.char_elem
  val <a href="#val-init">init</a> : Bnf.t * Ideal.modulus * bool -&gt; t
  val <a href="#val-bnf">bnf</a> : t -&gt; Bnf.t
  val <a href="#val-modulus">modulus</a> : t -&gt; Ideal.modulus
  val <a href="#val-group">group</a> : t -&gt; AbelianGroup.t
  val <a href="#val-classno">classNo</a> : Bnf.t * Ideal.modulus * AbelianGroup.subgroup option -&gt; IntInf.int
  val <a href="#val-classnolist">classNoList</a> : Bnf.t * (Ideal.t * Ideal.bid) list vector -&gt; IntInf.int list vector
  val <a href="#val-isprincipal">isPrincipal</a> : t * Ideal.t -&gt; {<a href="#fld-isprincipal.coords">coords</a> : IntInf.int list, <a href="#fld-isprincipal.generator">generator</a> : Nf.elt option}
  val <a href="#val-conductor">conductor</a> : t * AbelianGroup.subgroup option -&gt; Ideal.modulus
  val <a href="#val-conductorofchar">conductorOfChar</a> : t * ray_char -&gt; Ideal.modulus
  val <a href="#val-isconductor">isConductor</a> : t * AbelianGroup.subgroup option -&gt; bool
  val <a href="#val-disc">disc</a> : t * AbelianGroup.subgroup option -&gt; {<a href="#fld-disc.degree">degree</a> : IntInf.int, <a href="#fld-disc.r1">r1</a> : int, <a href="#fld-disc.absdisc">absDisc</a> : IntInf.int}
  val <a href="#val-disclist">discList</a> : Bnf.t * int * bool vector option -&gt; {<a href="#fld-disclist.modulus">modulus</a> : Ideal.modulus, <a href="#fld-disclist.degree">degree</a> : IntInf.int, <a href="#fld-disclist.absdisc">absDisc</a> : IntInf.int} list
  val <a href="#val-charlist">charList</a> : t * AbelianGroup.subgroup * (Nf.elt * Rational.t) list option -&gt; ray_char list
  val <a href="#val-galoisapply">galoisApply</a> : t * RatPoly.t * Ideal.t -&gt; IntInf.int list
  val <a href="#val-galoismatrix">galoisMatrix</a> : t * RatPoly.t -&gt; IntMat.t
  val <a href="#val-isgalois">isGalois</a> : t * AbelianGroup.subgroup -&gt; bool
  val <a href="#val-map">map</a> : t * t -&gt; IntMat.t
  val <a href="#val-compositum">compositum</a> : t * AbelianGroup.subgroup * t * AbelianGroup.subgroup -&gt; t * AbelianGroup.subgroup
  val <a href="#val-classfield">classField</a> : t * AbelianGroup.subgroup option -&gt; Nf.elt PolyCtx.poly list
  val <a href="#val-l1">l1</a> : int -&gt; t * AbelianGroup.subgroup option -&gt; (ray_char * ComplexBall.t) list
  val <a href="#val-rootnumber">rootNumber</a> : int -&gt; t * ray_char -&gt; ComplexBall.t
  val <a href="#val-stark">stark</a> : int -&gt; t * AbelianGroup.subgroup option -&gt; IntPoly.t list
  val <a href="#val-starkunit">starkUnit</a> : int -&gt; t * AbelianGroup.subgroup option -&gt; RealBall.t list
  val <a href="#val-grunwaldwang">grunwaldWang</a> : {<a href="#fld-grunwaldwang.basenf">baseNf</a> : Nf.t, <a href="#fld-grunwaldwang.localexps">localExps</a> : (Nf.prime_ideal * int) list, <a href="#fld-grunwaldwang.degree">degree</a> : int} -&gt; Nf.elt PolyCtx.poly
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Ray class group structure `Cl_m(K)` for base [`Bnf.t`](../sig/BNF.md#type-t) and modulus `m`.

### <a name="type-ray_char"></a>`ray_char`

```sml
type ray_char = AbelianGroup.char_elem
```

Character on the ray class group `Cl_m(K)`.

## Ray class group construction and invariants

### <a name="val-init"></a>`init`

```sml
val init : Bnf.t * Ideal.modulus * bool -> t
```

`init (baseBnf, modl, computeGens)` computes the ray class group `Cl_modl(K)`.

**Equivalents** PARI/GP `bnrinit`.

### <a name="val-bnf"></a>`bnf`

```sml
val bnf : t -> Bnf.t
```

`bnf r` returns the underlying [`Bnf.t`](../sig/BNF.md#type-t).

### <a name="val-modulus"></a>`modulus`

```sml
val modulus : t -> Ideal.modulus
```

`modulus r` returns the defining modulus `(f, arch)`.

### <a name="val-group"></a>`group`

```sml
val group : t -> AbelianGroup.t
```

`group r` returns the finite abelian ray class group `Cl_m(K)`.

**Equivalents** PARI/GP `.clgp`, `.no`, `.cyc`, `.gen`.

### <a name="val-classno"></a>`classNo`

```sml
val classNo : Bnf.t * Ideal.modulus * AbelianGroup.subgroup option -> IntInf.int
```

`classNo (baseBnf, modl, subOpt)` computes `|Cl_modl(K) / sub|` efficiently without full generators.

**Equivalents** PARI/GP `bnrclassno`.

### <a name="val-classnolist"></a>`classNoList`

```sml
val classNoList : Bnf.t * (Ideal.t * Ideal.bid) list vector -> IntInf.int list vector
```

`classNoList (baseBnf, idealsWithBid)` computes ray class numbers for every modulus in `idealsWithBid`.

**Equivalents** PARI/GP `bnrclassnolist`.

### <a name="val-isprincipal"></a>`isPrincipal`

```sml
val isPrincipal : t * Ideal.t -> {coords : IntInf.int list, generator : Nf.elt option}
```

`isPrincipal (r, idl)` returns ray class coordinates and optional totally-positive congruent generator.

**Equivalents** PARI/GP `bnrisprincipal`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isprincipal.coords"></a>`coords` | `IntInf.int list` |  |
| <a name="fld-isprincipal.generator"></a>`generator` | `Nf.elt option` |  |

## Conductors, discriminants, Galois action, and characters

### <a name="val-conductor"></a>`conductor`

```sml
val conductor : t * AbelianGroup.subgroup option -> Ideal.modulus
```

`conductor (r, subOpt)` computes the exact conductor modulus of the class field corresponding to `subOpt`.

**Equivalents** PARI/GP `bnrconductor`.

### <a name="val-conductorofchar"></a>`conductorOfChar`

```sml
val conductorOfChar : t * ray_char -> Ideal.modulus
```

`conductorOfChar (r, chi)` computes the exact conductor of ray class character `chi`.

**Equivalents** PARI/GP `bnrconductorofchar`.

### <a name="val-isconductor"></a>`isConductor`

```sml
val isConductor : t * AbelianGroup.subgroup option -> bool
```

`isConductor (r, subOpt)` returns `true` iff `modulus r` equals the exact conductor of `subOpt`.

**Equivalents** PARI/GP `bnrisconductor`.

### <a name="val-disc"></a>`disc`

```sml
val disc : t * AbelianGroup.subgroup option -> {degree : IntInf.int, r1 : int, absDisc : IntInf.int}
```

`disc (r, subOpt)` returns `(degree, r1, absDisc)` of the class field corresponding to `subOpt`.

**Equivalents** PARI/GP `bnrdisc`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-disc.degree"></a>`degree` | `IntInf.int` |  |
| <a name="fld-disc.r1"></a>`r1` | `int` |  |
| <a name="fld-disc.absdisc"></a>`absDisc` | `IntInf.int` |  |

### <a name="val-disclist"></a>`discList`

```sml
val discList : Bnf.t * int * bool vector option -> {modulus : Ideal.modulus, degree : IntInf.int, absDisc : IntInf.int} list
```

`discList (baseBnf, bound, archMask)` enumerates conductors and discriminants of abelian extensions of `K` with `N(f) <= bound`.

**Equivalents** PARI/GP `bnrdisclist`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-disclist.modulus"></a>`modulus` | `Ideal.modulus` |  |
| <a name="fld-disclist.degree"></a>`degree` | `IntInf.int` |  |
| <a name="fld-disclist.absdisc"></a>`absDisc` | `IntInf.int` |  |

### <a name="val-charlist"></a>`charList`

```sml
val charList : t * AbelianGroup.subgroup * (Nf.elt * Rational.t) list option -> ray_char list
```

`charList (r, subgroup, valsOpt)` lists all ray class characters trivial on `subgroup` (matching `valsOpt` on extra generators).

**Equivalents** PARI/GP `bnrchar`.

### <a name="val-galoisapply"></a>`galoisApply`

```sml
val galoisApply : t * RatPoly.t * Ideal.t -> IntInf.int list
```

`galoisApply (r, auto, x)` applies a base-field automorphism `auto` to an ideal/ray element.

**Equivalents** PARI/GP `bnrgaloisapply`.

### <a name="val-galoismatrix"></a>`galoisMatrix`

```sml
val galoisMatrix : t * RatPoly.t -> IntMat.t
```

`galoisMatrix (r, auto)` returns the integer matrix of `auto` acting on `Cl_m(K)`.

**Equivalents** PARI/GP `bnrgaloismatrix`.

### <a name="val-isgalois"></a>`isGalois`

```sml
val isGalois : t * AbelianGroup.subgroup -> bool
```

`isGalois (r, subgroup)` tests whether the class field for `subgroup` is Galois over `Q`.

**Equivalents** PARI/GP `bnrisgalois`.

### <a name="val-map"></a>`map`

```sml
val map : t * t -> IntMat.t
```

`map (r1, r2)` computes the canonical projection homomorphism `Cl_{m1}(K) -> Cl_{m2}(K)` (`m2 | m1`).

**Equivalents** PARI/GP `bnrmap`.

### <a name="val-compositum"></a>`compositum`

```sml
val compositum : t * AbelianGroup.subgroup * t * AbelianGroup.subgroup -> t * AbelianGroup.subgroup
```

`compositum (r1, s1, r2, s2)` computes the subgroup of the LCM ray class group giving the compositum of two abelian extensions.

**Equivalents** PARI/GP `bnrcompositum`.

## Class field construction, Hecke L-values, Stark units, and Grunwald-Wang

### <a name="val-classfield"></a>`classField`

```sml
val classField : t * AbelianGroup.subgroup option -> Nf.elt PolyCtx.poly list
```

`classField (r, subOpt)` computes relative (or absolute) defining polynomials for the abelian class field of `subOpt` via Kummer + Stark.

**Equivalents** PARI/GP `bnrclassfield`.

### <a name="val-l1"></a>`l1`

```sml
val l1 : int -> t * AbelianGroup.subgroup option -> (ray_char * ComplexBall.t) list
```

`l1 prec (r, subOpt)` evaluates `L(1, chi)` for all non-trivial characters trivial on `subOpt` via [`LSeries`](../../realinf/str/LSeries.md).

**Equivalents** PARI/GP `bnrL1`.

### <a name="val-rootnumber"></a>`rootNumber`

```sml
val rootNumber : int -> t * ray_char -> ComplexBall.t
```

`rootNumber prec (r, chi)` computes the Artin root number `W(chi)` (`|W(chi)| = 1`) of ray class character `chi`.

**Equivalents** PARI/GP `bnrrootnumber`.

### <a name="val-stark"></a>`stark`

```sml
val stark : int -> t * AbelianGroup.subgroup option -> IntPoly.t list
```

`stark prec (r, subOpt)` computes defining polynomials of real abelian extensions of totally real `K` via Stark's conjecture.

**Equivalents** PARI/GP `bnrstark`.

### <a name="val-starkunit"></a>`starkUnit`

```sml
val starkUnit : int -> t * AbelianGroup.subgroup option -> RealBall.t list
```

`starkUnit prec (r, subOpt)` computes the numerical Stark unit(s) for totally real `K` and `subOpt`.

**Equivalents** PARI/GP `bnrstarkunit`.

### <a name="val-grunwaldwang"></a>`grunwaldWang`

```sml
val grunwaldWang : {baseNf : Nf.t, localExps : (Nf.prime_ideal * int) list, degree : int} -> Nf.elt PolyCtx.poly
```

`grunwaldWang {baseNf, localExps, degree}` constructs a cyclic extension of `baseNf` of given `degree` matching prescribed local degrees at finite primes.

**Equivalents** PARI/GP `nfgrunwaldwang`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-grunwaldwang.basenf"></a>`baseNf` | `Nf.t` |  |
| <a name="fld-grunwaldwang.localexps"></a>`localExps` | `(Nf.prime_ideal * int) list` |  |
| <a name="fld-grunwaldwang.degree"></a>`degree` | `int` |  |

---

<sub>Generated by runedoc from lib/math/nf/bnr\_sig.sml; do not edit.</sub>

# signature RNF

[Number Fields](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **RNF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 52 of 52 entries documented |
| Tests | not listed |
| Source | [lib/math/nf/rnf\_sig.sml](../../../../../lib/math/nf/rnf_sig.sml) |

## Synopsis

```sml
signature RNF
structure Rnf :> RNF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Rnf`](../str/Rnf.md) |  | [lib/math/nf/rnf.sml](../../../../../lib/math/nf/rnf.sml) |

Relative number field extensions `L / K` and Dedekind pseudo-matrices:
HNF/SNF over `O_K`, pseudo-bases, Steinitz classes, relative discriminants,
conductors, Kummer extensions, relative norm equations, and relative ideal
arithmetic.

**Equivalents** PARI/GP `nfhnf`, `nfhnfmod`, `nfsnf`, `nfdetint`, `rnfinit`,
`rnfequation`, `rnfbasis`, `rnfhnfbasis`, `rnfpseudobasis`, `rnfsteinitz`,
`rnfdisc`, `rnfdet`, `rnfdedekind`, `rnfconductor`, `rnfisabelian`,
`rnfisfree`, `rnfislocalcyclo`, `rnfkummer`, `rnfisnorminit`, `rnfisnorm`,
`rnfnormgroup`, `rnfeltabstorel`, `rnfeltreltoabs`, `rnfeltup`, `rnfeltdown`,
`rnfeltnorm`, `rnfelttrace`, `rnfalgtobasis`, `rnfbasistoalg`, `rnfcharpoly`,
`rnfidealabstorel`, `rnfidealreltoabs`, `rnfidealup`, `rnfidealdown`,
`rnfidealhnf`, `rnfidealmul`, `rnfidealfactor`, `rnfidealprimedec`,
`rnfidealnormabs`, `rnfidealnormrel`, `rnfidealtwoelt`, `rnfpolred`,
`rnfpolredabs`, `rnfpolredbest`, `rnflllgram`.

## Contents

[Types](#types) &middot;
[Dedekind pseudo-matrix HNF / SNF over \`O\_K\`](#dedekind-pseudo-matrix-hnf--snf-over-ok) &middot;
[Relative extension construction and invariants](#relative-extension-construction-and-invariants) &middot;
[Relative elements, ideals, and reduction](#relative-elements-ideals-and-reduction)

## Interface

<pre>
signature RNF =
sig
  type <a href="#type-t">t</a>
  eqtype <a href="#type-rel_elt">rel_elt</a>
  type <a href="#type-pseudo_mat">pseudo_mat</a> = {
    <a href="#fld-pseudo_mat.mat">mat</a> : Nf.elt vector vector,
    <a href="#fld-pseudo_mat.ideals">ideals</a> : Ideal.t vector
  }
  type <a href="#type-rel_ideal">rel_ideal</a> = pseudo_mat
  type <a href="#type-norm_ctx">norm_ctx</a>
  val <a href="#val-nfhnf">nfHnf</a> : Nf.t * pseudo_mat -&gt; pseudo_mat
  val <a href="#val-nfhnfmod">nfHnfMod</a> : Nf.t * pseudo_mat * Ideal.t -&gt; pseudo_mat
  val <a href="#val-nfsnf">nfSnf</a> : Nf.t * pseudo_mat -&gt; Ideal.t list
  val <a href="#val-nfdetint">nfDetInt</a> : Nf.t * pseudo_mat -&gt; Ideal.t
  val <a href="#val-init">init</a> : Nf.t * Nf.elt PolyCtx.poly -&gt; t
  val <a href="#val-basenf">baseNf</a> : t -&gt; Nf.t
  val <a href="#val-absnf">absNf</a> : t -&gt; Nf.t
  val <a href="#val-equation">equation</a> : Nf.t * Nf.elt PolyCtx.poly -&gt; {<a href="#fld-equation.abspoly">absPoly</a> : IntPoly.t, <a href="#fld-equation.baseroot">baseRoot</a> : RatPoly.t, <a href="#fld-equation.shift">shift</a> : int}
  val <a href="#val-pseudobasis">pseudoBasis</a> : t -&gt; pseudo_mat
  val <a href="#val-steinitz">steinitz</a> : Bnf.t * Nf.elt PolyCtx.poly -&gt; pseudo_mat * Ideal.t
  val <a href="#val-isfree">isFree</a> : Bnf.t * Nf.elt PolyCtx.poly -&gt; bool
  val <a href="#val-basis">basis</a> : Bnf.t * Nf.elt PolyCtx.poly -&gt; Nf.elt PolyCtx.poly vector option
  val <a href="#val-hnfbasis">hnfBasis</a> : Bnf.t * Nf.elt PolyCtx.poly -&gt; Nf.elt vector vector option
  val <a href="#val-disc">disc</a> : Nf.t * Nf.elt PolyCtx.poly -&gt; Ideal.t * Nf.elt
  val <a href="#val-det">det</a> : Nf.t * Nf.elt PolyCtx.poly -&gt; Ideal.t
  val <a href="#val-dedekind">dedekind</a> : Nf.t * Nf.elt PolyCtx.poly * Nf.prime_ideal -&gt; {<a href="#fld-dedekind.ismaximal">isMaximal</a> : bool, <a href="#fld-dedekind.factor">factor</a> : Nf.elt PolyCtx.poly, <a href="#fld-dedekind.valdisc">valDisc</a> : int}
  val <a href="#val-isabelian">isAbelian</a> : Nf.t * Nf.elt PolyCtx.poly -&gt; bool
  val <a href="#val-conductor">conductor</a> : Bnf.t * Nf.elt PolyCtx.poly -&gt; {<a href="#fld-conductor.modulus">modulus</a> : Ideal.modulus, <a href="#fld-conductor.normsubgroup">normSubgroup</a> : AbelianGroup.subgroup} option
  val <a href="#val-islocalcyclo">isLocalCyclo</a> : t -&gt; bool
  val <a href="#val-kummer">kummer</a> : Bnf.t * Ideal.modulus * AbelianGroup.subgroup -&gt; Nf.elt PolyCtx.poly
  val <a href="#val-normgroup">normGroup</a> : Bnf.t * Ideal.modulus * Nf.elt PolyCtx.poly -&gt; AbelianGroup.subgroup
  val <a href="#val-isnorminit">isNormInit</a> : Nf.t * Nf.elt PolyCtx.poly * bool -&gt; norm_ctx
  val <a href="#val-isnorm">isNorm</a> : norm_ctx * Nf.elt -&gt; rel_elt * Nf.elt
  val <a href="#val-eltabstorel">eltAbsToRel</a> : t * Nf.elt -&gt; rel_elt
  val <a href="#val-eltreltoabs">eltRelToAbs</a> : t * rel_elt -&gt; Nf.elt
  val <a href="#val-eltup">eltUp</a> : t * Nf.elt -&gt; rel_elt
  val <a href="#val-eltdown">eltDown</a> : t * rel_elt -&gt; Nf.elt option
  val <a href="#val-eltnorm">eltNorm</a> : t * rel_elt -&gt; Nf.elt
  val <a href="#val-elttrace">eltTrace</a> : t * rel_elt -&gt; Nf.elt
  val <a href="#val-algtobasis">algToBasis</a> : t * Nf.elt PolyCtx.poly -&gt; rel_elt
  val <a href="#val-basistoalg">basisToAlg</a> : t * rel_elt -&gt; Nf.elt PolyCtx.poly
  val <a href="#val-charpoly">charPoly</a> : Nf.t * Nf.elt PolyCtx.poly * Nf.elt PolyCtx.poly -&gt; Nf.elt PolyCtx.poly
  val <a href="#val-idealabstorel">idealAbsToRel</a> : t * Ideal.t -&gt; rel_ideal
  val <a href="#val-idealreltoabs">idealRelToAbs</a> : t * rel_ideal -&gt; Ideal.t
  val <a href="#val-idealup">idealUp</a> : t * Ideal.t -&gt; rel_ideal
  val <a href="#val-idealdown">idealDown</a> : t * rel_ideal -&gt; Ideal.t
  val <a href="#val-idealhnf">idealHnf</a> : t * rel_ideal -&gt; rel_ideal
  val <a href="#val-idealmul">idealMul</a> : t * rel_ideal * rel_ideal -&gt; rel_ideal
  val <a href="#val-idealprimedec">idealPrimeDec</a> : t * Nf.prime_ideal -&gt; (Nf.prime_ideal * int * int) list
  val <a href="#val-idealfactor">idealFactor</a> : t * rel_ideal -&gt; (Nf.prime_ideal * int) list
  val <a href="#val-idealnormabs">idealNormAbs</a> : t * rel_ideal -&gt; Rational.t
  val <a href="#val-idealnormrel">idealNormRel</a> : t * rel_ideal -&gt; Ideal.t
  val <a href="#val-idealtwoelt">idealTwoElt</a> : t * rel_ideal -&gt; rel_elt * rel_elt
  val <a href="#val-polred">polRed</a> : Nf.t * Nf.elt PolyCtx.poly -&gt; Nf.elt PolyCtx.poly list
  val <a href="#val-polredabs">polRedAbs</a> : Nf.t * Nf.elt PolyCtx.poly -&gt; Nf.elt PolyCtx.poly
  val <a href="#val-polredbest">polRedBest</a> : Nf.t * Nf.elt PolyCtx.poly -&gt; Nf.elt PolyCtx.poly
  val <a href="#val-lllgram">lllGram</a> : Nf.t * Nf.elt PolyCtx.poly * BallLinAlg.real_mat -&gt; pseudo_mat
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Relative extension `L = K[y]/(P(y))` over base number field `K`.

### <a name="type-rel_elt"></a>`rel_elt`

```sml
eqtype rel_elt
```

Element of `L` in relative `O_K`\-pseudo-basis or polynomial coordinates.

### <a name="type-pseudo_mat"></a>`pseudo_mat`

```sml
type pseudo_mat = {
  mat : Nf.elt vector vector,
  ideals : Ideal.t vector
}
```

Dedekind pseudo-matrix `(A, [I_1, ..., I_m])` over `O_K`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pseudo_mat.mat"></a>`mat` | `Nf.elt vector vector` |  |
| <a name="fld-pseudo_mat.ideals"></a>`ideals` | `Ideal.t vector` |  |

### <a name="type-rel_ideal"></a>`rel_ideal`

```sml
type rel_ideal = pseudo_mat
```

Relative fractional ideal of `O_L` as a pseudo-matrix over `O_K`.

### <a name="type-norm_ctx"></a>`norm_ctx`

```sml
type norm_ctx
```

Precomputed norm-equation context for `L / K` (`rnfisnorminit`).

## Dedekind pseudo-matrix HNF / SNF over \`O\_K\`

### <a name="val-nfhnf"></a>`nfHnf`

```sml
val nfHnf : Nf.t * pseudo_mat -> pseudo_mat
```

`nfHnf (k, pm)` computes the Hermite Normal Form of pseudo-matrix `pm` over `O_K`.

**Equivalents** PARI/GP `nfhnf`.

### <a name="val-nfhnfmod"></a>`nfHnfMod`

```sml
val nfHnfMod : Nf.t * pseudo_mat * Ideal.t -> pseudo_mat
```

`nfHnfMod (k, pm, detIdeal)` computes modular HNF of `pm` given a multiple `detIdeal` of its determinant ideal.

**Equivalents** PARI/GP `nfhnfmod`.

### <a name="val-nfsnf"></a>`nfSnf`

```sml
val nfSnf : Nf.t * pseudo_mat -> Ideal.t list
```

`nfSnf (k, pm)` computes the Smith Normal Form invariant ideals of `pm` over `O_K`.

**Equivalents** PARI/GP `nfsnf`.

### <a name="val-nfdetint"></a>`nfDetInt`

```sml
val nfDetInt : Nf.t * pseudo_mat -> Ideal.t
```

`nfDetInt (k, pm)` computes an integral ideal multiple of the determinant ideal of `pm`.

**Equivalents** PARI/GP `nfdetint`.

## Relative extension construction and invariants

### <a name="val-init"></a>`init`

```sml
val init : Nf.t * Nf.elt PolyCtx.poly -> t
```

`init (baseNf, relPoly)` initializes relative extension `L = K[y]/(relPoly)`.

**Equivalents** PARI/GP `rnfinit`.

### <a name="val-basenf"></a>`baseNf`

```sml
val baseNf : t -> Nf.t
```

`baseNf r` returns the base field `K`.

### <a name="val-absnf"></a>`absNf`

```sml
val absNf : t -> Nf.t
```

`absNf r` returns the absolute number field `L / Q`.

### <a name="val-equation"></a>`equation`

```sml
val equation : Nf.t * Nf.elt PolyCtx.poly -> {absPoly : IntPoly.t, baseRoot : RatPoly.t, shift : int}
```

`equation (baseNf, relPoly)` computes an absolute defining polynomial `P_abs(x) in Z[x]` for `L / Q` and the shift `k`.

**Equivalents** PARI/GP `rnfequation`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-equation.abspoly"></a>`absPoly` | `IntPoly.t` |  |
| <a name="fld-equation.baseroot"></a>`baseRoot` | `RatPoly.t` |  |
| <a name="fld-equation.shift"></a>`shift` | `int` |  |

### <a name="val-pseudobasis"></a>`pseudoBasis`

```sml
val pseudoBasis : t -> pseudo_mat
```

`pseudoBasis r` returns the pseudo-basis of `O_L` as a projective `O_K`\-module.

**Equivalents** PARI/GP `rnfpseudobasis`.

### <a name="val-steinitz"></a>`steinitz`

```sml
val steinitz : Bnf.t * Nf.elt PolyCtx.poly -> pseudo_mat * Ideal.t
```

`steinitz (baseBnf, relPoly)` returns the Steinitz class of `O_L` over `O_K` in `Cl(K)`.

**Equivalents** PARI/GP `rnfsteinitz`.

### <a name="val-isfree"></a>`isFree`

```sml
val isFree : Bnf.t * Nf.elt PolyCtx.poly -> bool
```

`isFree (baseBnf, relPoly)` returns `true` iff `O_L` is a free `O_K`\-module.

**Equivalents** PARI/GP `rnfisfree`.

### <a name="val-basis"></a>`basis`

```sml
val basis : Bnf.t * Nf.elt PolyCtx.poly -> Nf.elt PolyCtx.poly vector option
```

`basis (baseBnf, relPoly)` returns an explicit `O_K`\-basis of `O_L` when `O_L` is free over `O_K`.

**Equivalents** PARI/GP `rnfbasis`.

### <a name="val-hnfbasis"></a>`hnfBasis`

```sml
val hnfBasis : Bnf.t * Nf.elt PolyCtx.poly -> Nf.elt vector vector option
```

`hnfBasis (baseBnf, relPoly)` returns the HNF `O_K`\-basis of `O_L` when free, else `NONE`.

**Equivalents** PARI/GP `rnfhnfbasis`.

### <a name="val-disc"></a>`disc`

```sml
val disc : Nf.t * Nf.elt PolyCtx.poly -> Ideal.t * Nf.elt
```

`disc (baseNf, relPoly)` returns `(relDiscIdeal, relDiscElem)` of `L / K`.

**Equivalents** PARI/GP `rnfdisc`.

### <a name="val-det"></a>`det`

```sml
val det : Nf.t * Nf.elt PolyCtx.poly -> Ideal.t
```

`det (baseNf, relPoly)` returns the determinant ideal of the relative order `O_L` over `O_K`.

**Equivalents** PARI/GP `rnfdet`.

### <a name="val-dedekind"></a>`dedekind`

```sml
val dedekind : Nf.t * Nf.elt PolyCtx.poly * Nf.prime_ideal -> {isMaximal : bool, factor : Nf.elt PolyCtx.poly, valDisc : int}
```

`dedekind (baseNf, relPoly, pr)` applies the relative Dedekind criterion at prime ideal `pr` of `O_K`.

**Equivalents** PARI/GP `rnfdedekind`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dedekind.ismaximal"></a>`isMaximal` | `bool` |  |
| <a name="fld-dedekind.factor"></a>`factor` | `Nf.elt PolyCtx.poly` |  |
| <a name="fld-dedekind.valdisc"></a>`valDisc` | `int` |  |

### <a name="val-isabelian"></a>`isAbelian`

```sml
val isAbelian : Nf.t * Nf.elt PolyCtx.poly -> bool
```

`isAbelian (baseNf, relPoly)` tests whether `L / K` is an abelian Galois extension.

**Equivalents** PARI/GP `rnfisabelian`.

### <a name="val-conductor"></a>`conductor`

```sml
val conductor : Bnf.t * Nf.elt PolyCtx.poly -> {modulus : Ideal.modulus, normSubgroup : AbelianGroup.subgroup} option
```

`conductor (baseBnf, relPoly)` computes the Artin conductor, ray class group, and norm subgroup of abelian `L / K`.

**Equivalents** PARI/GP `rnfconductor`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conductor.modulus"></a>`modulus` | `Ideal.modulus` |  |
| <a name="fld-conductor.normsubgroup"></a>`normSubgroup` | `AbelianGroup.subgroup` |  |

### <a name="val-islocalcyclo"></a>`isLocalCyclo`

```sml
val isLocalCyclo : t -> bool
```

`isLocalCyclo r` tests whether `L / K` is locally cyclotomic everywhere.

**Equivalents** PARI/GP `rnfislocalcyclo`.

### <a name="val-kummer"></a>`kummer`

```sml
val kummer : Bnf.t * Ideal.modulus * AbelianGroup.subgroup -> Nf.elt PolyCtx.poly
```

`kummer (baseBnf, modl, normSubgroup)` constructs a Kummer defining polynomial for a prime-degree cyclic extension of `K`.

**Equivalents** PARI/GP `rnfkummer`.

### <a name="val-normgroup"></a>`normGroup`

```sml
val normGroup : Bnf.t * Ideal.modulus * Nf.elt PolyCtx.poly -> AbelianGroup.subgroup
```

`normGroup (baseBnf, modl, relPoly)` returns the HNF norm subgroup of `L / K` inside the ray class group modulo `modl`.

**Equivalents** PARI/GP `rnfnormgroup`.

### <a name="val-isnorminit"></a>`isNormInit`

```sml
val isNormInit : Nf.t * Nf.elt PolyCtx.poly * bool -> norm_ctx
```

`isNormInit (baseNf, relPoly, prove)` precomputes data to solve relative norm equations `N_{L/K}(y) = x`.

**Equivalents** PARI/GP `rnfisnorminit`.

### <a name="val-isnorm"></a>`isNorm`

```sml
val isNorm : norm_ctx * Nf.elt -> rel_elt * Nf.elt
```

`isNorm (ctx, x)` solves `N_{L/K}(y) = x` returning `(y, obstruction)`.

**Equivalents** PARI/GP `rnfisnorm`.

## Relative elements, ideals, and reduction

### <a name="val-eltabstorel"></a>`eltAbsToRel`

```sml
val eltAbsToRel : t * Nf.elt -> rel_elt
```

`eltAbsToRel (r, x)` converts absolute element `x in L` to relative representation over `K`.

**Equivalents** PARI/GP `rnfeltabstorel`.

### <a name="val-eltreltoabs"></a>`eltRelToAbs`

```sml
val eltRelToAbs : t * rel_elt -> Nf.elt
```

`eltRelToAbs (r, y)` converts relative element `y` to absolute representation in `absNf r`.

**Equivalents** PARI/GP `rnfeltreltoabs`.

### <a name="val-eltup"></a>`eltUp`

```sml
val eltUp : t * Nf.elt -> rel_elt
```

`eltUp (r, a)` lifts base element `a in K` into `L`.

**Equivalents** PARI/GP `rnfeltup`.

### <a name="val-eltdown"></a>`eltDown`

```sml
val eltDown : t * rel_elt -> Nf.elt option
```

`eltDown (r, y)` projects `y in L` down to `K`, or `NONE` if `y` is not in `K`.

**Equivalents** PARI/GP `rnfeltdown`.

### <a name="val-eltnorm"></a>`eltNorm`

```sml
val eltNorm : t * rel_elt -> Nf.elt
```

`eltNorm (r, y)` computes the relative norm `N_{L/K}(y) in K`.

**Equivalents** PARI/GP `rnfeltnorm`.

### <a name="val-elttrace"></a>`eltTrace`

```sml
val eltTrace : t * rel_elt -> Nf.elt
```

`eltTrace (r, y)` computes the relative trace `Tr_{L/K}(y) in K`.

**Equivalents** PARI/GP `rnfelttrace`.

### <a name="val-algtobasis"></a>`algToBasis`

```sml
val algToBasis : t * Nf.elt PolyCtx.poly -> rel_elt
```

`algToBasis (r, p)` converts relative polynomial `p(y)` to pseudo-basis coordinates.

**Equivalents** PARI/GP `rnfalgtobasis`.

### <a name="val-basistoalg"></a>`basisToAlg`

```sml
val basisToAlg : t * rel_elt -> Nf.elt PolyCtx.poly
```

`basisToAlg (r, y)` converts relative coordinates `y` to a polynomial in `K[y]`.

**Equivalents** PARI/GP `rnfbasistoalg`.

### <a name="val-charpoly"></a>`charPoly`

```sml
val charPoly : Nf.t * Nf.elt PolyCtx.poly * Nf.elt PolyCtx.poly -> Nf.elt PolyCtx.poly
```

`charPoly (baseNf, relPoly, elem)` computes the relative characteristic polynomial of `elem` over `K`.

**Equivalents** PARI/GP `rnfcharpoly`.

### <a name="val-idealabstorel"></a>`idealAbsToRel`

```sml
val idealAbsToRel : t * Ideal.t -> rel_ideal
```

`idealAbsToRel (r, idl)` converts an absolute ideal of `O_L` to a relative pseudo-matrix ideal.

**Equivalents** PARI/GP `rnfidealabstorel`.

### <a name="val-idealreltoabs"></a>`idealRelToAbs`

```sml
val idealRelToAbs : t * rel_ideal -> Ideal.t
```

`idealRelToAbs (r, ridl)` converts a relative ideal of `O_L` to an absolute HNF ideal.

**Equivalents** PARI/GP `rnfidealreltoabs`.

### <a name="val-idealup"></a>`idealUp`

```sml
val idealUp : t * Ideal.t -> rel_ideal
```

`idealUp (r, idl)` lifts an ideal of `O_K` to `idl * O_L`.

**Equivalents** PARI/GP `rnfidealup`.

### <a name="val-idealdown"></a>`idealDown`

```sml
val idealDown : t * rel_ideal -> Ideal.t
```

`idealDown (r, ridl)` computes `ridl cap O_K`.

**Equivalents** PARI/GP `rnfidealdown`.

### <a name="val-idealhnf"></a>`idealHnf`

```sml
val idealHnf : t * rel_ideal -> rel_ideal
```

`idealHnf (r, ridl)` normalizes a relative ideal into HNF over `O_K`.

**Equivalents** PARI/GP `rnfidealhnf`.

### <a name="val-idealmul"></a>`idealMul`

```sml
val idealMul : t * rel_ideal * rel_ideal -> rel_ideal
```

`idealMul (r, i1, i2)` multiplies two relative ideals of `O_L`.

**Equivalents** PARI/GP `rnfidealmul`.

### <a name="val-idealprimedec"></a>`idealPrimeDec`

```sml
val idealPrimeDec : t * Nf.prime_ideal -> (Nf.prime_ideal * int * int) list
```

`idealPrimeDec (r, pr)` factors `pr * O_L` into relative prime ideals.

**Equivalents** PARI/GP `rnfidealprimedec`.

### <a name="val-idealfactor"></a>`idealFactor`

```sml
val idealFactor : t * rel_ideal -> (Nf.prime_ideal * int) list
```

`idealFactor (r, ridl)` factors a relative ideal into prime ideals of `O_L`.

**Equivalents** PARI/GP `rnfidealfactor`.

### <a name="val-idealnormabs"></a>`idealNormAbs`

```sml
val idealNormAbs : t * rel_ideal -> Rational.t
```

`idealNormAbs (r, ridl)` computes the absolute rational norm `N_{L/Q}(ridl)`.

**Equivalents** PARI/GP `rnfidealnormabs`.

### <a name="val-idealnormrel"></a>`idealNormRel`

```sml
val idealNormRel : t * rel_ideal -> Ideal.t
```

`idealNormRel (r, ridl)` computes the relative norm ideal `N_{L/K}(ridl)` in `O_K`.

**Equivalents** PARI/GP `rnfidealnormrel`.

### <a name="val-idealtwoelt"></a>`idealTwoElt`

```sml
val idealTwoElt : t * rel_ideal -> rel_elt * rel_elt
```

`idealTwoElt (r, ridl)` returns a two-element relative representation of `ridl`.

**Equivalents** PARI/GP `rnfidealtwoelt`.

### <a name="val-polred"></a>`polRed`

```sml
val polRed : Nf.t * Nf.elt PolyCtx.poly -> Nf.elt PolyCtx.poly list
```

`polRed (baseNf, relPoly)` computes reduced relative defining polynomials for `L / K`.

**Equivalents** PARI/GP `rnfpolred`.

### <a name="val-polredabs"></a>`polRedAbs`

```sml
val polRedAbs : Nf.t * Nf.elt PolyCtx.poly -> Nf.elt PolyCtx.poly
```

`polRedAbs (baseNf, relPoly)` computes a canonical minimal relative defining polynomial for `L / K`.

**Equivalents** PARI/GP `rnfpolredabs`.

### <a name="val-polredbest"></a>`polRedBest`

```sml
val polRedBest : Nf.t * Nf.elt PolyCtx.poly -> Nf.elt PolyCtx.poly
```

`polRedBest (baseNf, relPoly)` computes a fast strongly reduced relative polynomial for `L / K`.

**Equivalents** PARI/GP `rnfpolredbest`.

### <a name="val-lllgram"></a>`lllGram`

```sml
val lllGram : Nf.t * Nf.elt PolyCtx.poly * BallLinAlg.real_mat -> pseudo_mat
```

`lllGram (baseNf, relPoly, gram)` performs relative LLL reduction on a Hermitian/Gram matrix over `K`.

**Equivalents** PARI/GP `rnflllgram`.

---

<sub>Generated by runedoc from lib/math/nf/rnf\_sig.sml; do not edit.</sub>

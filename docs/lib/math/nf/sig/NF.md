# signature NF

[Number Fields](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **NF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 75 of 75 entries documented |
| Tests | not listed |
| Source | [lib/math/nf/nf\_sig.sml](../../../../../lib/math/nf/nf_sig.sml) |

## Synopsis

```sml
signature NF
structure Nf :> NF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Nf`](../str/Nf.md) |  | [lib/math/nf/nf.sml](../../../../../lib/math/nf/nf.sml) |

Algebraic number fields `K = Q[x]/(T(x))`: maximal orders, discriminants,
`polred*` reduction, element arithmetic, [`modpr`](#type-modpr), factoring, and subfields.

Implements Round 2/4 maximal orders, certified Minkowski embeddings, local
Hilbert symbols, Trager polynomial factorization, composita, splitting
fields, Kluners-van Hoeij subfields, and Galois automorphisms.

**Equivalents** PARI/GP `nfinit`, `nfbasis`, `nfdisc`, `nfdiscfactors`,
`nfcertify`, `nfnewprec`, `polred`, `polredabs`, `polredbest`, `polredord`,
`poltschirnhaus`, `nfalgtobasis`, `nfbasistoalg`, `matalgtobasis`,
`matbasistoalg`, `nfelt*`, `nfmodpr*`, `nfkermodpr`, `nfsolvemodpr`,
`nffactor`, `factornf`, `nfroots`, `nffactormod`, `nfpolsturm`, `nfhilbert`,
`nfislocalpower`, `nfrootsof1`, `nfweilheight`, `nfisisom`, `nfisincl`,
`nfcompositum`, `polcompositum`, `nfsplitting`, `nfsubfields*`,
`nfgaloisconj`, `nfgaloisapply`, `modreverse`, `bestapprnf`, `conjvec`;
FLINT `nf.h`, `nf_elem.h`; SageMath `NumberField`.

## Contents

[Types](#types) &middot;
[Maximal orders, discriminants, initialization, and polynomial reduction](#maximal-orders-discriminants-initialization-and-polynomial-reduction) &middot;
[Element conversions, arithmetic, and residue fields](#element-conversions-arithmetic-and-residue-fields) &middot;
[Polynomials, local symbols, roots of unity, subfields, and morphisms](#polynomials-local-symbols-roots-of-unity-subfields-and-morphisms)

## Interface

<pre>
signature NF =
sig
  type <a href="#type-t">t</a>
  eqtype <a href="#type-elt">elt</a>
  type <a href="#type-prime_ideal">prime_ideal</a> = {
    <a href="#fld-prime_ideal.p">p</a> : IntInf.int,
    <a href="#fld-prime_ideal.gen">gen</a> : elt,
    <a href="#fld-prime_ideal.e">e</a> : int,
    <a href="#fld-prime_ideal.f">f</a> : int,
    <a href="#fld-prime_ideal.antiuniformizer">antiUniformizer</a> : elt
  }
  type <a href="#type-modpr">modpr</a>
  val <a href="#val-basis">basis</a> : {<a href="#fld-basis.poly">poly</a> : IntPoly.t, <a href="#fld-basis.maxprimeopt">maxPrimeOpt</a> : IntInf.int option} -&gt; RatPoly.t vector
  val <a href="#val-disc">disc</a> : {<a href="#fld-disc.poly">poly</a> : IntPoly.t, <a href="#fld-disc.maxprimeopt">maxPrimeOpt</a> : IntInf.int option} -&gt; IntInf.int
  val <a href="#val-discfactors">discFactors</a> : IntPoly.t -&gt; IntInf.int * FactorInt.factorization
  val <a href="#val-init">init</a> : {<a href="#fld-init.poly">poly</a> : IntPoly.t, <a href="#fld-init.prec">prec</a> : int, <a href="#fld-init.partialmaxorder">partialMaxOrder</a> : bool} -&gt; t
  val <a href="#val-certify">certify</a> : t -&gt; IntInf.int list
  val <a href="#val-newprec">newPrec</a> : t * int -&gt; t
  val <a href="#val-pol">pol</a> : t -&gt; IntPoly.t
  val <a href="#val-degree">degree</a> : t -&gt; int
  val <a href="#val-sign">sign</a> : t -&gt; int * int
  val <a href="#val-fielddisc">fieldDisc</a> : t -&gt; IntInf.int
  val <a href="#val-index">index</a> : t -&gt; IntInf.int
  val <a href="#val-zk">zk</a> : t -&gt; RatPoly.t vector
  val <a href="#val-roots">roots</a> : t -&gt; ComplexBall.t vector
  val <a href="#val-t2matrix">t2Matrix</a> : t -&gt; BallLinAlg.real_mat
  val <a href="#val-diff">diff</a> : t -&gt; IntMat.t
  val <a href="#val-codiff">codiff</a> : t -&gt; RatMat.t
  val <a href="#val-polred">polRed</a> : IntPoly.t -&gt; IntPoly.t list
  val <a href="#val-polredabs">polRedAbs</a> : IntPoly.t -&gt; IntPoly.t * RatPoly.t
  val <a href="#val-polredbest">polRedBest</a> : IntPoly.t -&gt; IntPoly.t * RatPoly.t
  val <a href="#val-polredord">polRedOrd</a> : IntPoly.t -&gt; IntPoly.t list
  val <a href="#val-poltschirnhaus">polTschirnhaus</a> : Random.gen * IntPoly.t -&gt; IntPoly.t * Random.gen
  val <a href="#val-algtobasis">algToBasis</a> : t * RatPoly.t -&gt; elt
  val <a href="#val-basistoalg">basisToAlg</a> : t * elt -&gt; RatPoly.t
  val <a href="#val-matalgtobasis">matAlgToBasis</a> : t * RatPoly.t vector vector -&gt; elt vector vector
  val <a href="#val-matbasistoalg">matBasisToAlg</a> : t * elt vector vector -&gt; RatPoly.t vector vector
  val <a href="#val-fromcoords">fromCoords</a> : Rational.t vector -&gt; elt
  val <a href="#val-tocoords">toCoords</a> : elt -&gt; Rational.t vector
  val <a href="#val-zero">zero</a> : t -&gt; elt
  val <a href="#val-one">one</a> : t -&gt; elt
  val <a href="#val-eltadd">eltAdd</a> : t * elt * elt -&gt; elt
  val <a href="#val-eltsub">eltSub</a> : t * elt * elt -&gt; elt
  val <a href="#val-eltmul">eltMul</a> : t * elt * elt -&gt; elt
  val <a href="#val-eltdiv">eltDiv</a> : t * elt * elt -&gt; elt
  val <a href="#val-eltpow">eltPow</a> : t * elt * IntInf.int -&gt; elt
  val <a href="#val-eltdivrem">eltDivRem</a> : t * elt * elt -&gt; elt * elt
  val <a href="#val-eltreduce">eltReduce</a> : t * elt * IntMat.t -&gt; elt
  val <a href="#val-eltnorm">eltNorm</a> : t * elt -&gt; Rational.t
  val <a href="#val-elttrace">eltTrace</a> : t * elt -&gt; Rational.t
  val <a href="#val-eltembed">eltEmbed</a> : int -&gt; t * elt -&gt; ComplexBall.t vector
  val <a href="#val-eltsign">eltSign</a> : t * elt -&gt; int vector
  val <a href="#val-eltval">eltVal</a> : t * elt * prime_ideal -&gt; int option
  val <a href="#val-eltissquare">eltIsSquare</a> : t * elt -&gt; elt option
  val <a href="#val-eltispower">eltIsPower</a> : t * elt * int -&gt; elt option
  val <a href="#val-modprinit">modPrInit</a> : t * prime_ideal -&gt; modpr
  val <a href="#val-modpr">modPr</a> : t * elt * modpr -&gt; FiniteField.elt
  val <a href="#val-modprlift">modPrLift</a> : t * FiniteField.elt * modpr -&gt; elt
  val <a href="#val-eltmulmodpr">eltMulModPr</a> : t * elt * elt * modpr -&gt; elt
  val <a href="#val-eltdivmodpr">eltDivModPr</a> : t * elt * elt * modpr -&gt; elt
  val <a href="#val-eltpowmodpr">eltPowModPr</a> : t * elt * IntInf.int * modpr -&gt; elt
  val <a href="#val-kermodpr">kerModPr</a> : t * elt vector vector * modpr -&gt; elt vector vector
  val <a href="#val-solvemodpr">solveModPr</a> : t * elt vector vector * elt vector * modpr -&gt; elt vector option
  val <a href="#val-factorpoly">factorPoly</a> : t * elt PolyCtx.poly -&gt; elt * (elt PolyCtx.poly * int) list
  val <a href="#val-factorpolymod">factorPolyMod</a> : t * elt PolyCtx.poly * prime_ideal -&gt; (elt PolyCtx.poly * int) list
  val <a href="#val-rootspoly">rootsPoly</a> : t * elt PolyCtx.poly -&gt; elt list
  val <a href="#val-polsturm">polSturm</a> : t * elt PolyCtx.poly * (Rational.t * Rational.t) option -&gt; int vector
  val <a href="#val-hilbert">hilbert</a> : t * elt * elt * prime_ideal option -&gt; int
  val <a href="#val-islocalpower">isLocalPower</a> : t * prime_ideal * elt * int -&gt; bool
  val <a href="#val-rootsof1">rootsOf1</a> : t -&gt; int * elt
  val <a href="#val-weilheight">weilHeight</a> : int -&gt; t * elt -&gt; RealBall.t
  val <a href="#val-isisom">isIsom</a> : t * t -&gt; RatPoly.t list
  val <a href="#val-isincl">isIncl</a> : t * t -&gt; RatPoly.t list
  val <a href="#val-compositum">compositum</a> : IntPoly.t * IntPoly.t -&gt; {<a href="#fld-compositum.poly">poly</a> : IntPoly.t, <a href="#fld-compositum.emb1">emb1</a> : RatPoly.t, <a href="#fld-compositum.emb2">emb2</a> : RatPoly.t, <a href="#fld-compositum.k">k</a> : int} list
  val <a href="#val-splittingfield">splittingField</a> : IntPoly.t * int option -&gt; IntPoly.t
  val <a href="#val-subfields">subfields</a> : t * int option -&gt; (IntPoly.t * RatPoly.t) list
  val <a href="#val-subfieldsmax">subfieldsMax</a> : t -&gt; (IntPoly.t * RatPoly.t) list
  val <a href="#val-subfieldscm">subfieldsCm</a> : t -&gt; (IntPoly.t * RatPoly.t) option
  val <a href="#val-galoisconj">galoisConj</a> : t -&gt; RatPoly.t list
  val <a href="#val-galoisapply">galoisApply</a> : t * RatPoly.t * elt -&gt; elt
  val <a href="#val-modreverse">modReverse</a> : RatPoly.t * RatPoly.t -&gt; RatPoly.t
  val <a href="#val-bestapprnf">bestApprNf</a> : int -&gt; t * ComplexBall.t * IntInf.int -&gt; elt
  val <a href="#val-fieldctx">fieldCtx</a> : t -&gt; elt RingCtx.field_ctx
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Precomputed number field structure `K = Q[x]/(T)` with maximal order `O_K`, signature `(r1, r2)`, roots, and embeddings.

### <a name="type-elt"></a>`elt`

```sml
eqtype elt
```

Algebraic element of `K` stored in the integral basis `Z_K` (length `n = deg T`).

### <a name="type-prime_ideal"></a>`prime_ideal`

```sml
type prime_ideal = {
  p : IntInf.int,
  gen : elt,
  e : int,
  f : int,
  antiUniformizer : elt
}
```

Prime ideal `pr` of `O_K` (lying above rational prime `p`, with ramification `e`, inertia `f`, two-element gens).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-prime_ideal.p"></a>`p` | `IntInf.int` |  |
| <a name="fld-prime_ideal.gen"></a>`gen` | `elt` |  |
| <a name="fld-prime_ideal.e"></a>`e` | `int` |  |
| <a name="fld-prime_ideal.f"></a>`f` | `int` |  |
| <a name="fld-prime_ideal.antiuniformizer"></a>`antiUniformizer` | `elt` |  |

### <a name="type-modpr"></a>`modpr`

```sml
type modpr
```

Precomputed residue field reduction context `O_K / pr` (`nfmodprinit`).

## Maximal orders, discriminants, initialization, and polynomial reduction

### <a name="val-basis"></a>`basis`

```sml
val basis : {poly : IntPoly.t, maxPrimeOpt : IntInf.int option} -> RatPoly.t vector
```

`basis {poly, maxPrimeOpt}` computes an integral basis of `O_K` via Round 2 / Round 4 (`NONE` \= full factorization).

**Equivalents** PARI/GP `nfbasis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-basis.poly"></a>`poly` | `IntPoly.t` |  |
| <a name="fld-basis.maxprimeopt"></a>`maxPrimeOpt` | `IntInf.int option` |  |

### <a name="val-disc"></a>`disc`

```sml
val disc : {poly : IntPoly.t, maxPrimeOpt : IntInf.int option} -> IntInf.int
```

`disc {poly, maxPrimeOpt}` computes the exact field discriminant `d_K` of `Q[x]/(poly)`.

**Equivalents** PARI/GP `nfdisc`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-disc.poly"></a>`poly` | `IntPoly.t` |  |
| <a name="fld-disc.maxprimeopt"></a>`maxPrimeOpt` | `IntInf.int option` |  |

### <a name="val-discfactors"></a>`discFactors`

```sml
val discFactors : IntPoly.t -> IntInf.int * FactorInt.factorization
```

`discFactors poly` returns `(d_K, factorization)` of the field discriminant.

**Equivalents** PARI/GP `nfdiscfactors`.

### <a name="val-init"></a>`init`

```sml
val init : {poly : IntPoly.t, prec : int, partialMaxOrder : bool} -> t
```

`init {poly, prec, partialMaxOrder}` initializes a full [`Nf.t`](#type-t) structure at `prec` bits of complex precision.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotIrreducible` if `poly` is reducible over `Q`.

**Equivalents** PARI/GP `nfinit`; FLINT `nf_init`; SageMath `NumberField`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-init.poly"></a>`poly` | `IntPoly.t` |  |
| <a name="fld-init.prec"></a>`prec` | `int` |  |
| <a name="fld-init.partialmaxorder"></a>`partialMaxOrder` | `bool` |  |

### <a name="val-certify"></a>`certify`

```sml
val certify : t -> IntInf.int list
```

`certify k` verifies that the cached maximal order of `k` is unconditionally maximal (returns empty list if certified, else composite factors to re-check).

**Equivalents** PARI/GP `nfcertify`.

### <a name="val-newprec"></a>`newPrec`

```sml
val newPrec : t * int -> t
```

`newPrec (k, prec)` recomputes complex embeddings, roots, and `T_2` matrix of `k` to `prec` bits.

**Equivalents** PARI/GP `nfnewprec`.

### <a name="val-pol"></a>`pol`

```sml
val pol : t -> IntPoly.t
```

`pol k` returns the defining monic irreducible polynomial `T(x) in Z[x]`.

**Equivalents** PARI/GP `.pol`.

### <a name="val-degree"></a>`degree`

```sml
val degree : t -> int
```

`degree k` returns `n = [K : Q]`.

### <a name="val-sign"></a>`sign`

```sml
val sign : t -> int * int
```

`sign k` returns `(r1, r2)` (real and pairs of complex embeddings).

**Equivalents** PARI/GP `.sign`, `.r1`, `.r2`.

### <a name="val-fielddisc"></a>`fieldDisc`

```sml
val fieldDisc : t -> IntInf.int
```

`fieldDisc k` returns the field discriminant `d_K`.

**Equivalents** PARI/GP `.disc`.

### <a name="val-index"></a>`index`

```sml
val index : t -> IntInf.int
```

`index k` returns the equation-order index `[O_K : Z[theta]]`.

**Equivalents** PARI/GP `.index`.

### <a name="val-zk"></a>`zk`

```sml
val zk : t -> RatPoly.t vector
```

`zk k` returns the integral basis `[w_1, ..., w_n]` as polynomials in `Q[x]`.

**Equivalents** PARI/GP `.zk`.

### <a name="val-roots"></a>`roots`

```sml
val roots : t -> ComplexBall.t vector
```

`roots k` returns the `r1` real roots followed by `r2` upper-half-plane complex roots of `T`.

**Equivalents** PARI/GP `.roots`.

### <a name="val-t2matrix"></a>`t2Matrix`

```sml
val t2Matrix : t -> BallLinAlg.real_mat
```

`t2Matrix k` returns the real positive-definite `T_2` Gram matrix of `O_K`.

**Equivalents** PARI/GP `.t2`.

### <a name="val-diff"></a>`diff`

```sml
val diff : t -> IntMat.t
```

`diff k` returns the different ideal `D_K` as a column HNF integer matrix.

**Equivalents** PARI/GP `.diff`.

### <a name="val-codiff"></a>`codiff`

```sml
val codiff : t -> RatMat.t
```

`codiff k` returns the codifferent ideal `D_K^(-1)` as a rational HNF matrix.

**Equivalents** PARI/GP `.codiff`.

### <a name="val-polred"></a>`polRed`

```sml
val polRed : IntPoly.t -> IntPoly.t list
```

`polRed poly` computes small defining polynomials for `Q[x]/(poly)` and its subfields via LLL on `T_2`.

**Equivalents** PARI/GP `polred`.

### <a name="val-polredabs"></a>`polRedAbs`

```sml
val polRedAbs : IntPoly.t -> IntPoly.t * RatPoly.t
```

`polRedAbs poly` computes the canonical minimal-`T_2` defining polynomial of `Q[x]/(poly)` and change-of-variable map.

**Equivalents** PARI/GP `polredabs`.

### <a name="val-polredbest"></a>`polRedBest`

```sml
val polRedBest : IntPoly.t -> IntPoly.t * RatPoly.t
```

`polRedBest poly` computes a strongly reduced (polynomial-time) defining polynomial and reverse map.

**Equivalents** PARI/GP `polredbest`.

### <a name="val-polredord"></a>`polRedOrd`

```sml
val polRedOrd : IntPoly.t -> IntPoly.t list
```

`polRedOrd poly` computes reduced defining polynomials for the equation order `Z[x]/(poly)`.

**Equivalents** PARI/GP `polredord`.

### <a name="val-poltschirnhaus"></a>`polTschirnhaus`

```sml
val polTschirnhaus : Random.gen * IntPoly.t -> IntPoly.t * Random.gen
```

`polTschirnhaus (rng, poly)` applies a random Tschirnhausen transformation to `poly`.

**Equivalents** PARI/GP `poltschirnhaus`.

## Element conversions, arithmetic, and residue fields

### <a name="val-algtobasis"></a>`algToBasis`

```sml
val algToBasis : t * RatPoly.t -> elt
```

`algToBasis (k, p)` converts algebraic expression `p(theta)` into `Z_K`\-basis coordinates.

**Equivalents** PARI/GP `nfalgtobasis`.

### <a name="val-basistoalg"></a>`basisToAlg`

```sml
val basisToAlg : t * elt -> RatPoly.t
```

`basisToAlg (k, x)` converts `Z_K`\-basis coordinates `x` back to [`RatPoly.t`](../../poly/sig/RAT_POLY.md#type-t) modulo `T`.

**Equivalents** PARI/GP `nfbasistoalg`.

### <a name="val-matalgtobasis"></a>`matAlgToBasis`

```sml
val matAlgToBasis : t * RatPoly.t vector vector -> elt vector vector
```

`matAlgToBasis (k, m)` applies [`algToBasis`](#val-algtobasis) entrywise to a matrix of [`RatPoly.t`](../../poly/sig/RAT_POLY.md#type-t).

**Equivalents** PARI/GP `matalgtobasis`.

### <a name="val-matbasistoalg"></a>`matBasisToAlg`

```sml
val matBasisToAlg : t * elt vector vector -> RatPoly.t vector vector
```

`matBasisToAlg (k, m)` applies [`basisToAlg`](#val-basistoalg) entrywise to a matrix of [`elt`](#type-elt).

**Equivalents** PARI/GP `matbasistoalg`.

### <a name="val-fromcoords"></a>`fromCoords`

```sml
val fromCoords : Rational.t vector -> elt
```

`fromCoords cs` builds an [`elt`](#type-elt) from `Z_K`\-basis rational coordinates.

### <a name="val-tocoords"></a>`toCoords`

```sml
val toCoords : elt -> Rational.t vector
```

`toCoords x` returns the `Z_K`\-basis rational coordinates of `x`.

### <a name="val-zero"></a>`zero`

```sml
val zero : t -> elt
```

`zero k` returns `0 in K`.

### <a name="val-one"></a>`one`

```sml
val one : t -> elt
```

`one k` returns `1 in K`.

### <a name="val-eltadd"></a>`eltAdd`

```sml
val eltAdd : t * elt * elt -> elt
```

`eltAdd (k, a, b)` returns `a + b` in `K`.

**Equivalents** PARI/GP `nfeltadd`.

### <a name="val-eltsub"></a>`eltSub`

```sml
val eltSub : t * elt * elt -> elt
```

`eltSub (k, a, b)` returns `a - b` in `K`.

### <a name="val-eltmul"></a>`eltMul`

```sml
val eltMul : t * elt * elt -> elt
```

`eltMul (k, a, b)` returns `a * b` in `K`.

**Equivalents** PARI/GP `nfeltmul`.

### <a name="val-eltdiv"></a>`eltDiv`

```sml
val eltDiv : t * elt * elt -> elt
```

`eltDiv (k, a, b)` returns `a / b` in `K`.

**Equivalents** PARI/GP `nfeltdiv`.

### <a name="val-eltpow"></a>`eltPow`

```sml
val eltPow : t * elt * IntInf.int -> elt
```

`eltPow (k, a, e)` returns `a^e` for signed integer `e`.

**Equivalents** PARI/GP `nfeltpow`.

### <a name="val-eltdivrem"></a>`eltDivRem`

```sml
val eltDivRem : t * elt * elt -> elt * elt
```

`eltDivRem (k, a, b)` returns `(q, r)` with `q in O_K`, `a = q * b + r` and small `r`.

**Equivalents** PARI/GP `nfeltdivrem`, `nfeltdiveuc`, `nfeltmod`.

### <a name="val-eltreduce"></a>`eltReduce`

```sml
val eltReduce : t * elt * IntMat.t -> elt
```

`eltReduce (k, a, idealHnf)` reduces `a` modulo integral ideal `idealHnf`.

**Equivalents** PARI/GP `nfeltreduce`.

### <a name="val-eltnorm"></a>`eltNorm`

```sml
val eltNorm : t * elt -> Rational.t
```

`eltNorm (k, a)` computes the absolute norm `N_{K/Q}(a)`.

**Equivalents** PARI/GP `nfeltnorm`.

### <a name="val-elttrace"></a>`eltTrace`

```sml
val eltTrace : t * elt -> Rational.t
```

`eltTrace (k, a)` computes the absolute trace `Tr_{K/Q}(a)`.

**Equivalents** PARI/GP `nfelttrace`.

### <a name="val-eltembed"></a>`eltEmbed`

```sml
val eltEmbed : int -> t * elt -> ComplexBall.t vector
```

`eltEmbed prec (k, a)` returns the `r1 + r2` archimedean embeddings of `a` (`conjVec`).

**Equivalents** PARI/GP `nfeltembed`, `conjvec`.

### <a name="val-eltsign"></a>`eltSign`

```sml
val eltSign : t * elt -> int vector
```

`eltSign (k, a)` returns the signs in `{~1, 0, 1}` of `a` at all `r1` real places of `k`.

**Equivalents** PARI/GP `nfeltsign`.

### <a name="val-eltval"></a>`eltVal`

```sml
val eltVal : t * elt * prime_ideal -> int option
```

`eltVal (k, a, pr)` returns the `pr`\-adic valuation `v_pr(a)` (`NONE` if `a = 0`).

**Equivalents** PARI/GP `nfeltval`.

### <a name="val-eltissquare"></a>`eltIsSquare`

```sml
val eltIsSquare : t * elt -> elt option
```

`eltIsSquare (k, a)` returns `SOME s` if `a = s^2` in `K`, or `NONE`.

**Equivalents** PARI/GP `nfeltissquare`.

### <a name="val-eltispower"></a>`eltIsPower`

```sml
val eltIsPower : t * elt * int -> elt option
```

`eltIsPower (k, a, n)` returns `SOME r` if `a = r^n` in `K`, or `NONE`.

**Equivalents** PARI/GP `nfeltispower`.

### <a name="val-modprinit"></a>`modPrInit`

```sml
val modPrInit : t * prime_ideal -> modpr
```

`modPrInit (k, pr)` initializes the residue field `O_K / pr`.

**Equivalents** PARI/GP `nfmodprinit`.

### <a name="val-modpr"></a>`modPr`

```sml
val modPr : t * elt * modpr -> FiniteField.elt
```

`modPr (k, a, mp)` reduces `pr`\-integral `a` into `O_K / pr`.

**Equivalents** PARI/GP `nfmodpr`, `nfeltreducemodpr`.

### <a name="val-modprlift"></a>`modPrLift`

```sml
val modPrLift : t * FiniteField.elt * modpr -> elt
```

`modPrLift (k, x, mp)` lifts an element of `O_K / pr` back to `O_K`.

**Equivalents** PARI/GP `nfmodprlift`.

### <a name="val-eltmulmodpr"></a>`eltMulModPr`

```sml
val eltMulModPr : t * elt * elt * modpr -> elt
```

`eltMulModPr (k, a, b, mp)` multiplies two elements modulo `pr`.

**Equivalents** PARI/GP `nfeltmulmodpr`.

### <a name="val-eltdivmodpr"></a>`eltDivModPr`

```sml
val eltDivModPr : t * elt * elt * modpr -> elt
```

`eltDivModPr (k, a, b, mp)` divides `a` by `b` modulo `pr`.

**Equivalents** PARI/GP `nfeltdivmodpr`.

### <a name="val-eltpowmodpr"></a>`eltPowModPr`

```sml
val eltPowModPr : t * elt * IntInf.int * modpr -> elt
```

`eltPowModPr (k, a, e, mp)` computes `a^e mod pr`.

**Equivalents** PARI/GP `nfeltpowmodpr`.

### <a name="val-kermodpr"></a>`kerModPr`

```sml
val kerModPr : t * elt vector vector * modpr -> elt vector vector
```

`kerModPr (k, mat, mp)` computes the kernel of `mat` over `O_K / pr`.

**Equivalents** PARI/GP `nfkermodpr`.

### <a name="val-solvemodpr"></a>`solveModPr`

```sml
val solveModPr : t * elt vector vector * elt vector * modpr -> elt vector option
```

`solveModPr (k, mat, rhs, mp)` solves `mat * x = rhs` over `O_K / pr`.

**Equivalents** PARI/GP `nfsolvemodpr`.

## Polynomials, local symbols, roots of unity, subfields, and morphisms

### <a name="val-factorpoly"></a>`factorPoly`

```sml
val factorPoly : t * elt PolyCtx.poly -> elt * (elt PolyCtx.poly * int) list
```

`factorPoly (k, poly)` factors `poly in K[y]` into irreducible factors over `K`.

**Equivalents** PARI/GP `nffactor`, `factornf`.

### <a name="val-factorpolymod"></a>`factorPolyMod`

```sml
val factorPolyMod : t * elt PolyCtx.poly * prime_ideal -> (elt PolyCtx.poly * int) list
```

`factorPolyMod (k, poly, pr)` factors `poly in O_K[y]` modulo prime ideal `pr`.

**Equivalents** PARI/GP `nffactormod`.

### <a name="val-rootspoly"></a>`rootsPoly`

```sml
val rootsPoly : t * elt PolyCtx.poly -> elt list
```

`rootsPoly (k, poly)` returns all roots of `poly` lying in `K`.

**Equivalents** PARI/GP `nfroots`.

### <a name="val-polsturm"></a>`polSturm`

```sml
val polSturm : t * elt PolyCtx.poly * (Rational.t * Rational.t) option -> int vector
```

`polSturm (k, poly, rangeOpt)` counts real roots of `poly in K[y]` at each real embedding of `K`.

**Equivalents** PARI/GP `nfpolsturm`.

### <a name="val-hilbert"></a>`hilbert`

```sml
val hilbert : t * elt * elt * prime_ideal option -> int
```

`hilbert (k, a, b, prOpt)` computes the local Hilbert symbol `(a, b)_pr` in `K` (or at real place `idx` when `NONE`).

**Equivalents** PARI/GP `nfhilbert`.

### <a name="val-islocalpower"></a>`isLocalPower`

```sml
val isLocalPower : t * prime_ideal * elt * int -> bool
```

`isLocalPower (k, pr, a, n)` tests whether `a` is an `n`\-th power in the completion `K_pr`.

**Equivalents** PARI/GP `nfislocalpower`.

### <a name="val-rootsof1"></a>`rootsOf1`

```sml
val rootsOf1 : t -> int * elt
```

`rootsOf1 k` computes the cyclic torsion subgroup of roots of unity in `K^*`: `(order, generator)`.

**Equivalents** PARI/GP `nfrootsof1`.

### <a name="val-weilheight"></a>`weilHeight`

```sml
val weilHeight : int -> t * elt -> RealBall.t
```

`weilHeight prec (k, a)` computes the absolute logarithmic Weil height `h(a)` of `a in K`.

**Equivalents** PARI/GP `nfweilheight`.

### <a name="val-isisom"></a>`isIsom`

```sml
val isIsom : t * t -> RatPoly.t list
```

`isIsom (k1, k2)` returns all field isomorphisms `K_1 -> K_2` (images of generator `theta_1` in `K_2`).

**Equivalents** PARI/GP `nfisisom`.

### <a name="val-isincl"></a>`isIncl`

```sml
val isIncl : t * t -> RatPoly.t list
```

`isIncl (k1, k2)` returns all field embeddings `K_1 -> K_2`.

**Equivalents** PARI/GP `nfisincl`.

### <a name="val-compositum"></a>`compositum`

```sml
val compositum : IntPoly.t * IntPoly.t -> {poly : IntPoly.t, emb1 : RatPoly.t, emb2 : RatPoly.t, k : int} list
```

`compositum (p1, p2)` computes all irreducible composita of `Q[x]/(p1)` and `Q[x]/(p2)` with embeddings.

**Equivalents** PARI/GP `nfcompositum`, `polcompositum`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compositum.poly"></a>`poly` | `IntPoly.t` |  |
| <a name="fld-compositum.emb1"></a>`emb1` | `RatPoly.t` |  |
| <a name="fld-compositum.emb2"></a>`emb2` | `RatPoly.t` |  |
| <a name="fld-compositum.k"></a>`k` | `int` |  |

### <a name="val-splittingfield"></a>`splittingField`

```sml
val splittingField : IntPoly.t * int option -> IntPoly.t
```

`splittingField (poly, degBoundOpt)` computes a defining polynomial of the splitting field of `poly` over `Q`.

**Equivalents** PARI/GP `nfsplitting`.

### <a name="val-subfields"></a>`subfields`

```sml
val subfields : t * int option -> (IntPoly.t * RatPoly.t) list
```

`subfields (k, degOpt)` returns all subfields `(definingPoly, embedding)` of `K` (of degree `d` when `SOME d`).

**Equivalents** PARI/GP `nfsubfields`.

### <a name="val-subfieldsmax"></a>`subfieldsMax`

```sml
val subfieldsMax : t -> (IntPoly.t * RatPoly.t) list
```

`subfieldsMax k` returns all maximal proper subfields of `K`.

**Equivalents** PARI/GP `nfsubfieldsmax`.

### <a name="val-subfieldscm"></a>`subfieldsCm`

```sml
val subfieldsCm : t -> (IntPoly.t * RatPoly.t) option
```

`subfieldsCm k` returns the maximal CM subfield of `K`, or `NONE` if none exists.

**Equivalents** PARI/GP `nfsubfieldscm`.

### <a name="val-galoisconj"></a>`galoisConj`

```sml
val galoisConj : t -> RatPoly.t list
```

`galoisConj k` returns all `Q`\-automorphisms of `K` as polynomials in `theta`.

**Equivalents** PARI/GP `nfgaloisconj`.

### <a name="val-galoisapply"></a>`galoisApply`

```sml
val galoisApply : t * RatPoly.t * elt -> elt
```

`galoisApply (k, auto, x)` applies automorphism `auto` to element `x in K`.

**Equivalents** PARI/GP `nfgaloisapply`.

### <a name="val-modreverse"></a>`modReverse`

```sml
val modReverse : RatPoly.t * RatPoly.t -> RatPoly.t
```

`modReverse (a, modulus)` computes the reverse polynomial `Q` such that `Q(a(x)) = x mod modulus`.

**Equivalents** PARI/GP `modreverse`.

### <a name="val-bestapprnf"></a>`bestApprNf`

```sml
val bestApprNf : int -> t * ComplexBall.t * IntInf.int -> elt
```

`bestApprNf prec (k, z, bound)` finds an algebraic number in `K` of bounded height closest to `z`.

**Equivalents** PARI/GP `bestapprnf`.

### <a name="val-fieldctx"></a>`fieldCtx`

```sml
val fieldCtx : t -> elt RingCtx.field_ctx
```

`fieldCtx k` exposes `K` as a first-class [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx).

---

<sub>Generated by runedoc from lib/math/nf/nf\_sig.sml; do not edit.</sub>

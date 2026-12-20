# signature IDEAL

[Number Fields](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **IDEAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 41 of 41 entries documented |
| Tests | not listed |
| Source | [lib/math/nf/ideal\_sig.sml](../../../../../lib/math/nf/ideal_sig.sml) |

## Synopsis

```sml
signature IDEAL
structure Ideal :> IDEAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Ideal`](../str/Ideal.md) |  | [lib/math/nf/ideal.sml](../../../../../lib/math/nf/ideal.sml) |

Fractional and integral ideals of `O_K`: HNF and two-element forms,
arithmetic, prime decomposition, CRT, `(O_K / I)^*`, Galois inertia, and
enumeration.

Supports ideal HNF/two-element representations, Dedekind-Kummer and
Buchmann-Lenstra prime decomposition (`idealprimedec`), ideal factorization,
Chinese remainder theorem, ray-modulus unit groups `(O_K / m)^*` (`idealstar`
/ `ideallog`), principal units, Frobenius and higher ramification groups, LLL
reduction, and bounded-norm enumeration.

**Equivalents** PARI/GP `idealhnf`, `idealtwoelt`, `idealfromgens`, `nfisideal`,
`idealadd`, `idealaddtoone`, `idealmul`, `idealdiv`, `idealinv`, `idealpow`,
`idealintersect`, `idealnorm`, `idealnumden`, `idealval`, `idealcoprime`,
`idealchinese`, `idealappr`, `idealprimedec`, `idealfactor`,
`idealfactorback`, `idealismaximal`, `idealispower`, `idealmin`, `idealred`,
`idealredmodpower`, `idealstar`, `ideallog`, `idealprincipalunits`,
`idealfrobenius`, `idealramgroups`, `ideallist`, `ideallistarch`,
`idealdown`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Arithmetic, factorization, and CRT](#arithmetic-factorization-and-crt) &middot;
[Reduction, ray-modulus units (\`idealstar\`), Galois inertia, and enumeration](#reduction-ray-modulus-units-idealstar-galois-inertia-and-enumeration)

## Interface

<pre>
signature IDEAL =
sig
  eqtype <a href="#type-t">t</a>
  type <a href="#type-bid">bid</a>
  type <a href="#type-modulus">modulus</a> = t * bool vector
  val <a href="#val-hnf">hnf</a> : Nf.t * Nf.elt list -&gt; t
  val <a href="#val-fromtwoelt">fromTwoElt</a> : Nf.t * Nf.elt * Nf.elt -&gt; t
  val <a href="#val-fromprime">fromPrime</a> : Nf.t * Nf.prime_ideal -&gt; t
  val <a href="#val-fromint">fromInt</a> : Nf.t * IntInf.int -&gt; t
  val <a href="#val-twoelt">twoElt</a> : Nf.t * t -&gt; Rational.t * Nf.elt
  val <a href="#val-isideal">isIdeal</a> : Nf.t * RatMat.t -&gt; bool
  val <a href="#val-tomatrix">toMatrix</a> : t -&gt; IntMat.t * IntInf.int
  val <a href="#val-numden">numDen</a> : Nf.t * t -&gt; t * t
  val <a href="#val-norm">norm</a> : Nf.t * t -&gt; Rational.t
  val <a href="#val-down">down</a> : Nf.t * t -&gt; Rational.t
  val <a href="#val-add">add</a> : Nf.t * t * t -&gt; t
  val <a href="#val-addtoone">addToOne</a> : Nf.t * t list -&gt; Nf.elt list
  val <a href="#val-mul">mul</a> : Nf.t * t * t -&gt; t
  val <a href="#val-inv">inv</a> : Nf.t * t -&gt; t
  val <a href="#val-divi">divI</a> : Nf.t * t * t -&gt; t
  val <a href="#val-pow">pow</a> : Nf.t * t * IntInf.int -&gt; t
  val <a href="#val-intersect">intersect</a> : Nf.t * t * t -&gt; t
  val <a href="#val-primedec">primeDec</a> : Nf.t * IntInf.int * int option -&gt; Nf.prime_ideal list
  val <a href="#val-factor">factor</a> : Nf.t * t -&gt; (Nf.prime_ideal * int) list
  val <a href="#val-factorback">factorBack</a> : Nf.t * (t * int) list -&gt; t
  val <a href="#val-valat">valAt</a> : Nf.t * t * Nf.prime_ideal -&gt; int
  val <a href="#val-ismaximal">isMaximal</a> : Nf.t * t -&gt; Nf.prime_ideal option
  val <a href="#val-ispower">isPower</a> : Nf.t * t * int -&gt; t option
  val <a href="#val-coprime">coprime</a> : Nf.t * t * t -&gt; Nf.elt
  val <a href="#val-chinese">chinese</a> : Nf.t * (Nf.prime_ideal * int * Nf.elt) list * int vector option -&gt; Nf.elt
  val <a href="#val-appr">appr</a> : Nf.t * t -&gt; Nf.elt
  val <a href="#val-min">min</a> : Nf.t * t * RealBall.t vector option -&gt; Nf.elt
  val <a href="#val-red">red</a> : Nf.t * t * RealBall.t vector option -&gt; t * Nf.elt
  val <a href="#val-redmodpower">redModPower</a> : Nf.t * t * int -&gt; Nf.elt
  val <a href="#val-star">star</a> : Nf.t * modulus -&gt; bid
  val <a href="#val-bidgroup">bidGroup</a> : bid -&gt; AbelianGroup.t
  val <a href="#val-bidgens">bidGens</a> : bid -&gt; Nf.elt list
  val <a href="#val-log">log</a> : Nf.t * Nf.elt * bid -&gt; IntInf.int list
  val <a href="#val-principalunits">principalUnits</a> : Nf.t * Nf.prime_ideal * int -&gt; AbelianGroup.t * Nf.elt list
  val <a href="#val-frobenius">frobenius</a> : Nf.t * RatPoly.t list * Nf.prime_ideal -&gt; Perm.t
  val <a href="#val-ramgroups">ramGroups</a> : Nf.t * RatPoly.t list * Nf.prime_ideal -&gt; Perm.t list list
  val <a href="#val-list">list</a> : Nf.t * int -&gt; t list vector
  val <a href="#val-listarch">listArch</a> : Nf.t * t list vector * bool vector -&gt; (t * bid) list vector
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
eqtype t
```

Fractional ideal represented in canonical scaled column HNF `(1/denom) * hnfMat` in `Z_K`\-basis.

### <a name="type-bid"></a>`bid`

```sml
type bid
```

Structure of `(O_K / mod)^*` including archimedean signature signs (`idealstar` / [`bid`](#type-bid)).

### <a name="type-modulus"></a>`modulus`

```sml
type modulus = t * bool vector
```

Modulus `(integralIdeal, realPlaces)` where `realPlaces` is a boolean mask of length `r1`.

## Construction and inspection

### <a name="val-hnf"></a>`hnf`

```sml
val hnf : Nf.t * Nf.elt list -> t
```

`hnf (k, gens)` computes the canonical HNF fractional ideal generated by `gens` in `K`.

**Equivalents** PARI/GP `idealhnf`, `idealfromgens`.

### <a name="val-fromtwoelt"></a>`fromTwoElt`

```sml
val fromTwoElt : Nf.t * Nf.elt * Nf.elt -> t
```

`fromTwoElt (k, a, b)` computes the HNF ideal `a * O_K + b * O_K`.

### <a name="val-fromprime"></a>`fromPrime`

```sml
val fromPrime : Nf.t * Nf.prime_ideal -> t
```

`fromPrime (k, pr)` converts prime ideal `pr` into HNF form.

### <a name="val-fromint"></a>`fromInt`

```sml
val fromInt : Nf.t * IntInf.int -> t
```

`fromInt (k, n)` returns the principal ideal `n * O_K`.

### <a name="val-twoelt"></a>`twoElt`

```sml
val twoElt : Nf.t * t -> Rational.t * Nf.elt
```

`twoElt (k, idl)` returns a two-element representation `(a, b)` of `idl` with `a in Q` and `b in K`.

**Equivalents** PARI/GP `idealtwoelt`.

### <a name="val-isideal"></a>`isIdeal`

```sml
val isIdeal : Nf.t * RatMat.t -> bool
```

`isIdeal (k, mat)` tests whether the column span of rational matrix `mat` is an `O_K`\-ideal.

**Equivalents** PARI/GP `nfisideal`.

### <a name="val-tomatrix"></a>`toMatrix`

```sml
val toMatrix : t -> IntMat.t * IntInf.int
```

`toMatrix idl` returns `(hnfIntMat, denom)` representing `(1/denom) * hnfIntMat`.

### <a name="val-numden"></a>`numDen`

```sml
val numDen : Nf.t * t -> t * t
```

`numDen (k, idl)` splits fractional ideal `idl = num / den` into coprime integral ideals.

**Equivalents** PARI/GP `idealnumden`.

### <a name="val-norm"></a>`norm`

```sml
val norm : Nf.t * t -> Rational.t
```

`norm (k, idl)` computes the exact absolute norm `N(idl) in Q_{>0}`.

**Equivalents** PARI/GP `idealnorm`.

### <a name="val-down"></a>`down`

```sml
val down : Nf.t * t -> Rational.t
```

`down (k, idl)` returns the positive rational generator of `idl cap Q`.

**Equivalents** PARI/GP `idealdown`.

## Arithmetic, factorization, and CRT

### <a name="val-add"></a>`add`

```sml
val add : Nf.t * t * t -> t
```

`add (k, i1, i2)` returns `i1 + i2`.

**Equivalents** PARI/GP `idealadd`.

### <a name="val-addtoone"></a>`addToOne`

```sml
val addToOne : Nf.t * t list -> Nf.elt list
```

`addToOne (k, ideals)` finds `[e_1, ..., e_m]` with `e_j in ideals_j` and `sum e_j = 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if the ideals are not jointly coprime.

**Equivalents** PARI/GP `idealaddtoone`.

### <a name="val-mul"></a>`mul`

```sml
val mul : Nf.t * t * t -> t
```

`mul (k, i1, i2)` returns `i1 * i2`.

**Equivalents** PARI/GP `idealmul`.

### <a name="val-inv"></a>`inv`

```sml
val inv : Nf.t * t -> t
```

`inv (k, idl)` returns `idl^(-1)`.

**Equivalents** PARI/GP `idealinv`.

### <a name="val-divi"></a>`divI`

```sml
val divI : Nf.t * t * t -> t
```

`divI (k, i1, i2)` returns `i1 * i2^(-1)`.

**Equivalents** PARI/GP `idealdiv`.

### <a name="val-pow"></a>`pow`

```sml
val pow : Nf.t * t * IntInf.int -> t
```

`pow (k, idl, n)` returns `idl^n` for any signed integer `n`.

**Equivalents** PARI/GP `idealpow`.

### <a name="val-intersect"></a>`intersect`

```sml
val intersect : Nf.t * t * t -> t
```

`intersect (k, i1, i2)` returns `i1 cap i2`.

**Equivalents** PARI/GP `idealintersect`.

### <a name="val-primedec"></a>`primeDec`

```sml
val primeDec : Nf.t * IntInf.int * int option -> Nf.prime_ideal list
```

`primeDec (k, p, maxRamOpt)` computes the Dedekind prime decomposition `p * O_K = prod pr_i^(e_i)`.

**Equivalents** PARI/GP `idealprimedec`.

### <a name="val-factor"></a>`factor`

```sml
val factor : Nf.t * t -> (Nf.prime_ideal * int) list
```

`factor (k, idl)` factors fractional ideal `idl` into prime ideals `[(pr_i, e_i)]`.

**Equivalents** PARI/GP `idealfactor`.

### <a name="val-factorback"></a>`factorBack`

```sml
val factorBack : Nf.t * (t * int) list -> t
```

`factorBack (k, pairs)` multiplies `prod idl_i^e_i`.

**Equivalents** PARI/GP `idealfactorback`.

### <a name="val-valat"></a>`valAt`

```sml
val valAt : Nf.t * t * Nf.prime_ideal -> int
```

`valAt (k, idl, pr)` returns `v_pr(idl)`.

**Equivalents** PARI/GP `idealval`.

### <a name="val-ismaximal"></a>`isMaximal`

```sml
val isMaximal : Nf.t * t -> Nf.prime_ideal option
```

`isMaximal (k, idl)` returns `SOME pr` if `idl` is a prime ideal of `O_K`, else `NONE`.

**Equivalents** PARI/GP `idealismaximal`.

### <a name="val-ispower"></a>`isPower`

```sml
val isPower : Nf.t * t * int -> t option
```

`isPower (k, idl, n)` returns `SOME rootIdl` if `idl = rootIdl^n`, else `NONE`.

**Equivalents** PARI/GP `idealispower`.

### <a name="val-coprime"></a>`coprime`

```sml
val coprime : Nf.t * t * t -> Nf.elt
```

`coprime (k, i1, i2)` returns `beta in K` such that `beta * i1` is an integral ideal coprime to `i2`.

**Equivalents** PARI/GP `idealcoprime`.

### <a name="val-chinese"></a>`chinese`

```sml
val chinese : Nf.t * (Nf.prime_ideal * int * Nf.elt) list * int vector option -> Nf.elt
```

`chinese (k, congruences, archSignsOpt)` solves simultaneous ideal/archimedean congruences `x = a_i (mod pr_i^e_i)`.

**Equivalents** PARI/GP `idealchinese`.

### <a name="val-appr"></a>`appr`

```sml
val appr : Nf.t * t -> Nf.elt
```

`appr (k, idl)` computes an element `x in K` with `v_pr(x) = v_pr(idl)` at all primes dividing `idl` and `>= 0` elsewhere.

**Equivalents** PARI/GP `idealappr`.

## Reduction, ray-modulus units (\`idealstar\`), Galois inertia, and enumeration

### <a name="val-min"></a>`min`

```sml
val min : Nf.t * t * RealBall.t vector option -> Nf.elt
```

`min (k, idl, weightsOpt)` computes a short nonzero element in `idl` via LLL.

**Equivalents** PARI/GP `idealmin`.

### <a name="val-red"></a>`red`

```sml
val red : Nf.t * t * RealBall.t vector option -> t * Nf.elt
```

`red (k, idl, weightsOpt)` computes an LLL-reduced equivalent ideal `(redIdl, factor)` with `redIdl = factor * idl`.

**Equivalents** PARI/GP `idealred`.

### <a name="val-redmodpower"></a>`redModPower`

```sml
val redModPower : Nf.t * t * int -> Nf.elt
```

`redModPower (k, idl, n)` reduces `idl` modulo `n`\-th powers of principal ideals.

**Equivalents** PARI/GP `idealredmodpower`.

### <a name="val-star"></a>`star`

```sml
val star : Nf.t * modulus -> bid
```

`star (k, modl)` computes the finite abelian group `bid = (O_K / modl)^*` with discrete-log tables.

**Equivalents** PARI/GP `idealstar`.

### <a name="val-bidgroup"></a>`bidGroup`

```sml
val bidGroup : bid -> AbelianGroup.t
```

`bidGroup b` returns the abstract abelian group structure of `b`.

**Equivalents** PARI/GP `.clgp`, `.cyc`, `.no`, `.zkst`.

### <a name="val-bidgens"></a>`bidGens`

```sml
val bidGens : bid -> Nf.elt list
```

`bidGens b` returns generators of `(O_K / modl)^*` in `O_K`.

### <a name="val-log"></a>`log`

```sml
val log : Nf.t * Nf.elt * bid -> IntInf.int list
```

`log (k, x, b)` computes the discrete logarithm of `x` in `b = (O_K / modl)^*`.

**Equivalents** PARI/GP `ideallog`.

### <a name="val-principalunits"></a>`principalUnits`

```sml
val principalUnits : Nf.t * Nf.prime_ideal * int -> AbelianGroup.t * Nf.elt list
```

`principalUnits (k, pr, e)` computes the group of 1-units `(1 + pr) / (1 + pr^e)`.

**Equivalents** PARI/GP `idealprincipalunits`.

### <a name="val-frobenius"></a>`frobenius`

```sml
val frobenius : Nf.t * RatPoly.t list * Nf.prime_ideal -> Perm.t
```

`frobenius (k, galAutos, pr)` computes the Frobenius automorphism at unramified prime `pr` in Galois `k`.

**Equivalents** PARI/GP `idealfrobenius`.

### <a name="val-ramgroups"></a>`ramGroups`

```sml
val ramGroups : Nf.t * RatPoly.t list * Nf.prime_ideal -> Perm.t list list
```

`ramGroups (k, galAutos, pr)` returns the chain of higher ramification groups `G_0 >= G_1 >= ...` at `pr`.

**Equivalents** PARI/GP `idealramgroups`.

### <a name="val-list"></a>`list`

```sml
val list : Nf.t * int -> t list vector
```

`list (k, bound)` lists all integral ideals of `O_K` of norm `<= bound` grouped by norm.

**Equivalents** PARI/GP `ideallist`.

### <a name="val-listarch"></a>`listArch`

```sml
val listArch : Nf.t * t list vector * bool vector -> (t * bid) list vector
```

`listArch (k, ideals, archMask)` pairs ideals with their [`bid`](#type-bid) structures for archimedean signature `archMask`.

**Equivalents** PARI/GP `ideallistarch`.

---

<sub>Generated by runedoc from lib/math/nf/ideal\_sig.sml; do not edit.</sub>

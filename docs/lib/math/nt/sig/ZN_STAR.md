# signature ZN_STAR

[Number Theory](../README.md) &rsaquo; Mathematics &rsaquo; **ZN_STAR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 34 of 34 entries documented |
| Tests | not listed |
| Source | [lib/math/nt/zn\_star\_sig.sml](../../../../../lib/math/nt/zn_star_sig.sml) |

## Synopsis

```sml
signature ZN_STAR
structure ZnStar :> ZN_STAR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ZnStar`](../str/ZnStar.md) |  | [lib/math/nt/zn\_star.sml](../../../../../lib/math/nt/zn_star.sml) |

Multiplicative groups `(Z/NZ)^*`, primitive roots, discrete logarithms,
Coppersmith small-root attack, and Conrey Dirichlet characters with Gauss
sums and conductor decomposition.

**Equivalents** PARI/GP `znstar`, `znprimroot`, `znorder`, `znlog`,
`zncoppersmith`, `znsubgroupgenerators`, `znchar`, `znconreychar`,
`znconreyexp`, `znconreylog`, `znconreyconductor`, `znchardecompose`,
`zncharconductor`, `zncharinduce`, `zncharisodd`, `znchartokronecker`,
`znchartoprimitive`, `znchargauss`; FLINT `dirichlet.h`; SageMath
`DirichletGroup`.

## Contents

[Types](#types) &middot;
[Structure of \`(Z/NZ)^\*\`](#structure-of-znz) &middot;
[Dirichlet characters and Conrey numbering](#dirichlet-characters-and-conrey-numbering)

## Interface

<pre>
signature ZN_STAR =
sig
  type <a href="#type-group">group</a>
  type <a href="#type-dchar">dchar</a>
  val <a href="#val-init">init</a> : IntInf.int -&gt; group
  val <a href="#val-modulus">modulus</a> : group -&gt; IntInf.int
  val <a href="#val-abeliangroup">abelianGroup</a> : group -&gt; AbelianGroup.t
  val <a href="#val-gens">gens</a> : group -&gt; IntInf.int list
  val <a href="#val-primroot">primRoot</a> : IntInf.int -&gt; IntInf.int option
  val <a href="#val-elemorder">elemOrder</a> : IntInf.int * IntInf.int * (IntInf.int * int) list option -&gt; IntInf.int
  val <a href="#val-dlog">dlog</a> : IntInf.int * IntInf.int * IntInf.int * (IntInf.int * int) list option -&gt; IntInf.int option
  val <a href="#val-subgroupgenerators">subgroupGenerators</a> : group * AbelianGroup.subgroup -&gt; IntInf.int list
  val <a href="#val-coppersmith">coppersmith</a> : {<a href="#fld-coppersmith.polycoeffs">polyCoeffs</a> : IntInf.int vector, <a href="#fld-coppersmith.modulus">modulus</a> : IntInf.int, <a href="#fld-coppersmith.xbound">xBound</a> : IntInf.int, <a href="#fld-coppersmith.betaopt">betaOpt</a> : Rational.t option} -&gt; IntInf.int list
  val <a href="#val-charfromvec">charFromVec</a> : group * IntInf.int list -&gt; dchar
  val <a href="#val-conreychar">conreyChar</a> : group * IntInf.int -&gt; dchar
  val <a href="#val-conreyexp">conreyExp</a> : group * dchar -&gt; IntInf.int
  val <a href="#val-conreylog">conreyLog</a> : group * IntInf.int -&gt; IntInf.int list
  val <a href="#val-conreyfromlog">conreyFromLog</a> : group * IntInf.int list -&gt; IntInf.int
  val <a href="#val-conreyconductor">conreyConductor</a> : group * IntInf.int -&gt; IntInf.int
  val <a href="#val-charconductor">charConductor</a> : group * dchar -&gt; IntInf.int
  val <a href="#val-chartoprimitive">charToPrimitive</a> : group * dchar -&gt; group * dchar
  val <a href="#val-charinduce">charInduce</a> : group * dchar * IntInf.int -&gt; group * dchar
  val <a href="#val-chardecompose">charDecompose</a> : group * dchar * IntInf.int -&gt; dchar * dchar
  val <a href="#val-charisodd">charIsOdd</a> : group * dchar -&gt; bool
  val <a href="#val-chartokronecker">charToKronecker</a> : group * dchar -&gt; IntInf.int option
  val <a href="#val-chareval">charEval</a> : int -&gt; group * dchar * IntInf.int -&gt; ComplexBall.t
  val <a href="#val-charevalrat">charEvalRat</a> : group * dchar * IntInf.int -&gt; Rational.t
  val <a href="#val-charexps">charExps</a> : group * dchar -&gt; IntInf.int list
  val <a href="#val-chargauss">charGauss</a> : int -&gt; group * dchar * IntInf.int -&gt; ComplexBall.t
  val <a href="#val-charmul">charMul</a> : group * dchar * dchar -&gt; dchar
  val <a href="#val-chardiv">charDiv</a> : group * dchar * dchar -&gt; dchar
  val <a href="#val-charconj">charConj</a> : group * dchar -&gt; dchar
  val <a href="#val-charpow">charPow</a> : group * dchar * IntInf.int -&gt; dchar
  val <a href="#val-charorder">charOrder</a> : group * dchar -&gt; IntInf.int
  val <a href="#val-charker">charKer</a> : group * dchar -&gt; AbelianGroup.subgroup
  val <a href="#val-chargalois">charGalois</a> : group * dchar -&gt; dchar list
end
</pre>

## Types

### <a name="type-group"></a>`group`

```sml
type group
```

Precomputed structure of `(Z/NZ)^*` (`G = {modulus, order, invariants, gens}`).

### <a name="type-dchar"></a>`dchar`

```sml
type dchar
```

Dirichlet character modulo `N` in canonical [`group`](#type-group) coordinates.

## Structure of \`(Z/NZ)^\*\`

### <a name="val-init"></a>`init`

```sml
val init : IntInf.int -> group
```

`init n` computes the abelian group structure of `(Z/nZ)^*` (`n >= 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1`.

**Equivalents** PARI/GP `znstar`; FLINT `dirichlet_group_init`.

### <a name="val-modulus"></a>`modulus`

```sml
val modulus : group -> IntInf.int
```

`modulus g` returns `N`.

### <a name="val-abeliangroup"></a>`abelianGroup`

```sml
val abelianGroup : group -> AbelianGroup.t
```

`abelianGroup g` returns the abstract finite abelian group invariants of `g`.

### <a name="val-gens"></a>`gens`

```sml
val gens : group -> IntInf.int list
```

`gens g` returns the canonical generators `[g_1, ..., g_r]` of `(Z/NZ)^*` as residues in `[0, N)`, aligned with ascending `AbelianGroup.invariants (abelianGroup g)`.

### <a name="val-primroot"></a>`primRoot`

```sml
val primRoot : IntInf.int -> IntInf.int option
```

`primRoot n` returns the smallest primitive root modulo `n`, or `NONE` if `(Z/nZ)^*` is not cyclic.

**Equivalents** PARI/GP `znprimroot`; FLINT `n_primitive_root_prime`; SymPy `primitive_root`.

### <a name="val-elemorder"></a>`elemOrder`

```sml
val elemOrder : IntInf.int * IntInf.int * (IntInf.int * int) list option -> IntInf.int
```

`elemOrder (a, n, orderOpt)` returns the multiplicative order of `a` in `(Z/nZ)^*`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `gcd (a, n) <> 1`.

**Equivalents** PARI/GP `znorder`; SymPy `n_order`.

### <a name="val-dlog"></a>`dlog`

```sml
val dlog : IntInf.int * IntInf.int * IntInf.int * (IntInf.int * int) list option -> IntInf.int option
```

`dlog (x, base, n, orderOpt)` solves `base^e = x (mod n)` for minimal `e >= 0`, or `NONE` if no solution exists.

**Equivalents** PARI/GP `znlog`; FLINT `dlog.h`; SymPy `discrete_log`.

### <a name="val-subgroupgenerators"></a>`subgroupGenerators`

```sml
val subgroupGenerators : group * AbelianGroup.subgroup -> IntInf.int list
```

`subgroupGenerators (g, hnfSubgroup)` returns residue generators of a subgroup of `(Z/NZ)^*`.

**Equivalents** PARI/GP `znsubgroupgenerators`.

### <a name="val-coppersmith"></a>`coppersmith`

```sml
val coppersmith : {polyCoeffs : IntInf.int vector, modulus : IntInf.int, xBound : IntInf.int, betaOpt : Rational.t option} -> IntInf.int list
```

`coppersmith {polyCoeffs, modulus, xBound, betaOpt}` finds small integer roots of `P(x) = 0 (mod b)` via Coppersmith's LLL method.

Returns all integer roots `|x| <= xBound` modulo divisors `b | modulus` satisfying `b >= modulus^beta`.

**Equivalents** PARI/GP `zncoppersmith`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coppersmith.polycoeffs"></a>`polyCoeffs` | `IntInf.int vector` |  |
| <a name="fld-coppersmith.modulus"></a>`modulus` | `IntInf.int` |  |
| <a name="fld-coppersmith.xbound"></a>`xBound` | `IntInf.int` |  |
| <a name="fld-coppersmith.betaopt"></a>`betaOpt` | `Rational.t option` |  |

## Dirichlet characters and Conrey numbering

### <a name="val-charfromvec"></a>`charFromVec`

```sml
val charFromVec : group * IntInf.int list -> dchar
```

`charFromVec (g, exps)` constructs a Dirichlet character from exponent coordinates relative to `gens g`.

**Equivalents** PARI/GP `znchar`.

### <a name="val-conreychar"></a>`conreyChar`

```sml
val conreyChar : group * IntInf.int -> dchar
```

`conreyChar (g, m)` converts Conrey label `m` (`gcd (m, N) = 1`) into a [`dchar`](#type-dchar).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `gcd (m, N) <> 1`.

**Equivalents** PARI/GP `znconreychar`; FLINT `dirichlet_char_index`.

### <a name="val-conreyexp"></a>`conreyExp`

```sml
val conreyExp : group * dchar -> IntInf.int
```

`conreyExp (g, chi)` converts `chi` back to its canonical Conrey integer label `m in [1, N]`.

**Equivalents** PARI/GP `znconreyexp`.

### <a name="val-conreylog"></a>`conreyLog`

```sml
val conreyLog : group * IntInf.int -> IntInf.int list
```

`conreyLog (g, m)` returns the discrete-log coordinate vector of `m` in `(Z/NZ)^*`.

**Equivalents** PARI/GP `znconreylog`.

### <a name="val-conreyfromlog"></a>`conreyFromLog`

```sml
val conreyFromLog : group * IntInf.int list -> IntInf.int
```

`conreyFromLog (g, logs)` reconstructs the Conrey integer `m in [1, N]` from primary Conrey coordinates `logs`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `logs` length does not match `g`.

**Equivalents** PARI/GP `znconreyexp`.

### <a name="val-conreyconductor"></a>`conreyConductor`

```sml
val conreyConductor : group * IntInf.int -> IntInf.int
```

`conreyConductor (g, m)` returns the exact conductor of Conrey character `m`.

**Equivalents** PARI/GP `znconreyconductor`.

### <a name="val-charconductor"></a>`charConductor`

```sml
val charConductor : group * dchar -> IntInf.int
```

`charConductor (g, chi)` returns the minimal conductor `f | N` of `chi`.

**Equivalents** PARI/GP `zncharconductor`; FLINT `dirichlet_conductor_char`.

### <a name="val-chartoprimitive"></a>`charToPrimitive`

```sml
val charToPrimitive : group * dchar -> group * dchar
```

`charToPrimitive (g, chi)` returns `(g0, chi0)` where `g0 = (Z/fZ)^*` and `chi0` is the primitive character inducing `chi`.

**Equivalents** PARI/GP `znchartoprimitive`.

### <a name="val-charinduce"></a>`charInduce`

```sml
val charInduce : group * dchar * IntInf.int -> group * dchar
```

`charInduce (g, chi, newMod)` induces `chi` to a multiple `newMod` of `modulus g`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `modulus g` does not divide `newMod`.

**Equivalents** PARI/GP `zncharinduce`.

### <a name="val-chardecompose"></a>`charDecompose`

```sml
val charDecompose : group * dchar * IntInf.int -> dchar * dchar
```

`charDecompose (g, chi, q)` splits `chi` into its `q`\-part and coprime part (`q | N`).

**Equivalents** PARI/GP `znchardecompose`.

### <a name="val-charisodd"></a>`charIsOdd`

```sml
val charIsOdd : group * dchar -> bool
```

`charIsOdd (g, chi)` returns `true` iff `chi(~1) = ~1`.

**Equivalents** PARI/GP `zncharisodd`; FLINT `dirichlet_parity_char`.

### <a name="val-chartokronecker"></a>`charToKronecker`

```sml
val charToKronecker : group * dchar -> IntInf.int option
```

`charToKronecker (g, chi)` returns `SOME D` (fundamental discriminant) if `chi` is quadratic (`order <= 2`), else `NONE`.

**Equivalents** PARI/GP `znchartokronecker`.

### <a name="val-chareval"></a>`charEval`

```sml
val charEval : int -> group * dchar * IntInf.int -> ComplexBall.t
```

`charEval prec (g, chi, x)` evaluates `chi(x)` as a [`ComplexBall.t`](../../realinf/sig/COMPLEX_BALL.md#type-t) (`0` when `gcd (x, N) > 1`).

**Equivalents** PARI/GP `chareval`; FLINT `acb_dirichlet_chi`.

### <a name="val-charevalrat"></a>`charEvalRat`

```sml
val charEvalRat : group * dchar * IntInf.int -> Rational.t
```

`charEvalRat (g, chi, x)` returns `r in Q cap [0, 1)` with `chi(x) = exp(2*pi*i*r)` for `gcd (x, N) = 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `gcd (x, N) <> 1`.

**Equivalents** PARI/GP `chareval`.

### <a name="val-charexps"></a>`charExps`

```sml
val charExps : group * dchar -> IntInf.int list
```

`charExps (g, chi)` returns the canonical exponent coordinates of `chi` relative to `gens g`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `chi` rank does not match `g`.

**Equivalents** PARI/GP `znchar`.

### <a name="val-chargauss"></a>`charGauss`

```sml
val charGauss : int -> group * dchar * IntInf.int -> ComplexBall.t
```

`charGauss prec (g, chi, a)` computes the Gauss sum `tau_a(chi) = sum_{x mod N} chi(x) exp(2*pi*i*a*x/N)`.

**Equivalents** PARI/GP `znchargauss`; FLINT `acb_dirichlet_gauss_sum`.

### <a name="val-charmul"></a>`charMul`

```sml
val charMul : group * dchar * dchar -> dchar
```

`charMul (g, c1, c2)` multiplies two Dirichlet characters modulo `N`.

### <a name="val-chardiv"></a>`charDiv`

```sml
val charDiv : group * dchar * dchar -> dchar
```

`charDiv (g, c1, c2)` computes `c1 * c2^-1`.

### <a name="val-charconj"></a>`charConj`

```sml
val charConj : group * dchar -> dchar
```

`charConj (g, c)` returns the conjugate character `c^-1`.

### <a name="val-charpow"></a>`charPow`

```sml
val charPow : group * dchar * IntInf.int -> dchar
```

`charPow (g, c, k)` raises `c` to signed power `k`.

### <a name="val-charorder"></a>`charOrder`

```sml
val charOrder : group * dchar -> IntInf.int
```

`charOrder (g, c)` returns the exact multiplicative order of `c`.

### <a name="val-charker"></a>`charKer`

```sml
val charKer : group * dchar -> AbelianGroup.subgroup
```

`charKer (g, c)` returns the HNF kernel subgroup `ker(c) <= (Z/NZ)^*`.

### <a name="val-chargalois"></a>`charGalois`

```sml
val charGalois : group * dchar -> dchar list
```

`charGalois (g, c)` returns the Galois orbit of `c`.

---

<sub>Generated by runedoc from lib/math/nt/zn\_star\_sig.sml; do not edit.</sub>

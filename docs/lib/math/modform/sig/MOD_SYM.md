# signature MOD_SYM

[Modular Forms and Modular Symbols](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **MOD_SYM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 42 of 42 entries documented |
| Tests | not listed |
| Source | [lib/math/modform/mod\_sym\_sig.sml](../../../../../lib/math/modform/mod_sym_sig.sml) |

## Synopsis

```sml
signature MOD_SYM
structure ModSym :> MOD_SYM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ModSym`](../str/ModSym.md) |  | [lib/math/modform/mod\_sym.sml](../../../../../lib/math/modform/mod_sym.sml) |

Modular symbols on `Gamma_0(N)` (Manin symbols, Farey symbols, Hecke and
Atkin-Lehner operators, eigenform splitting, q-expansions, elliptic Weil
curves) and Pollack-Stevens overconvergent p-adic modular symbols &amp; p-adic
L-functions (`mspadic*`, `ellpadicL`, `ellpadicbsd`, `ellpadiclambdamu`).

**Equivalents** PARI/GP `msinit`, `msdim`, `mscuspidal`, `mseisenstein`,
`msnew`, `mshecke`, `msatkinlehner`, `msstar`, `mssplit`, `mslattice`,
`msqexpansion`, `mspetersson`, `msfromell`, `msfromhecke`, `msfromcusp`,
`mseval`, `msissymbol`, `msgetlevel`, `msgetsign`, `msgetweight`,
`mscosets`, `msfarey`, `mspolygon`, `mspathgens`, `mspathlog`, `mstooms`,
`msomseval`, `mspadicinit`, `mspadicL`, `mspadicmoments`, `mspadicseries`,
`ellweilcurve`, `ellpadicL`, `ellpadiclambdamu`, `ellpadicbsd`; SageMath
`ModularSymbols`.

## Contents

[Types](#types) &middot;
[Initialization, spaces, and Farey geometry](#initialization-spaces-and-farey-geometry) &middot;
[Hecke operators, splitting, evaluation, and elliptic Weil curves](#hecke-operators-splitting-evaluation-and-elliptic-weil-curves) &middot;
[Pollack-Stevens overconvergent modular symbols and p-adic L-functions](#pollack-stevens-overconvergent-modular-symbols-and-p-adic-l-functions)

## Interface

<pre>
signature MOD_SYM =
sig
  type <a href="#type-space">space</a>
  type <a href="#type-subspace">subspace</a>
  type <a href="#type-sym">sym</a>
  type <a href="#type-oms">oms</a>
  type <a href="#type-padic_ctx">padic_ctx</a>
  type <a href="#type-padic_moments">padic_moments</a>
  type <a href="#type-farey_poly">farey_poly</a> = {
    <a href="#fld-farey_poly.cusps">cusps</a> : Rational.t option vector,
    <a href="#fld-farey_poly.pairing">pairing</a> : int vector,
    <a href="#fld-farey_poly.gens">gens</a> : Qfb.sl2 vector
  }
  val <a href="#val-init">init</a> : {<a href="#fld-init.level">level</a> : int, <a href="#fld-init.weight">weight</a> : int, <a href="#fld-init.sign">sign</a> : int} -&gt; space
  val <a href="#val-getlevel">getLevel</a> : space -&gt; int
  val <a href="#val-getweight">getWeight</a> : space -&gt; int
  val <a href="#val-getsign">getSign</a> : space -&gt; int
  val <a href="#val-dim">dim</a> : space -&gt; int
  val <a href="#val-cuspidal">cuspidal</a> : space -&gt; subspace
  val <a href="#val-eisenstein">eisenstein</a> : space -&gt; subspace
  val <a href="#val-newspace">newSpace</a> : space -&gt; subspace
  val <a href="#val-cosets">cosets</a> : space -&gt; Qfb.sl2 vector
  val <a href="#val-farey">farey</a> : int -&gt; farey_poly
  val <a href="#val-polygon">polygon</a> : int -&gt; farey_poly
  val <a href="#val-pathgens">pathGens</a> : space -&gt; Qfb.sl2 vector * IntMat.t
  val <a href="#val-pathlog">pathLog</a> : space * Qfb.sl2 -&gt; int list
  val <a href="#val-hecke">hecke</a> : space * int * subspace option -&gt; RatMat.t
  val <a href="#val-atkinlehner">atkinLehner</a> : space * int * subspace option -&gt; RatMat.t
  val <a href="#val-star">star</a> : space * subspace option -&gt; RatMat.t
  val <a href="#val-split">split</a> : space * subspace option * int option -&gt; subspace list
  val <a href="#val-lattice">lattice</a> : space * subspace -&gt; IntMat.t
  val <a href="#val-qexpansion">qExpansion</a> : space * subspace * int -&gt; RatPoly.t vector
  val <a href="#val-petersson">petersson</a> : space * sym * sym -&gt; Rational.t
  val <a href="#val-fromell">fromEll</a> : Ell.curve_q * int -&gt; space * sym
  val <a href="#val-fromhecke">fromHecke</a> : space * (int * IntPoly.t) list -&gt; subspace
  val <a href="#val-fromcusp">fromCusp</a> : space * Rational.t option -&gt; sym
  val <a href="#val-eval">eval</a> : space * sym * (Rational.t option * Rational.t option) option -&gt; RatPoly.t
  val <a href="#val-issymbol">isSymbol</a> : space * sym -&gt; bool
  val <a href="#val-ellweilcurve">ellWeilCurve</a> : Ell.curve_q -&gt; {<a href="#fld-ellweilcurve.strongweil">strongWeil</a> : Ell.curve_q, <a href="#fld-ellweilcurve.classcurves">classCurves</a> : Ell.curve_q list, <a href="#fld-ellweilcurve.periods">periods</a> : ComplexBall.t list}
  val <a href="#val-padicinit">padicInit</a> : space * IntInf.int * int * int option -&gt; padic_ctx
  val <a href="#val-tooms">toOms</a> : padic_ctx * sym -&gt; oms
  val <a href="#val-omseval">omsEval</a> : padic_ctx * oms * (Rational.t option * Rational.t option) -&gt; Padic.t vector
  val <a href="#val-padicmoments">padicMoments</a> : padic_ctx * sym * IntInf.int option -&gt; padic_moments
  val <a href="#val-padicseries">padicSeries</a> : padic_moments * int -&gt; Padic.t PowerSeries.ser
  val <a href="#val-padicl">padicL</a> : padic_moments * int option * int -&gt; Padic.t
  val <a href="#val-ellpadicl">ellPadicL</a> : Ell.curve_q * IntInf.int * int * int * IntInf.int option -&gt; Padic.t
  val <a href="#val-ellpadiclambdamu">ellPadicLambdaMu</a> : Ell.curve_q * IntInf.int * IntInf.int option -&gt; int * int
  val <a href="#val-ellpadicbsd">ellPadicBsd</a> : Ell.curve_q * IntInf.int * int * IntInf.int option -&gt; {<a href="#fld-ellpadicbsd.rank">rank</a> : int, <a href="#fld-ellpadicbsd.leadingterm">leadingTerm</a> : Padic.t}
end
</pre>

## Types

### <a name="type-space"></a>`space`

```sml
type space
```

Modular symbol space `M = Hom_{Gamma_0(N)}(Delta_0, V_{k-2})` with sign `0`, `+1`, or `~1`.

### <a name="type-subspace"></a>`subspace`

```sml
type subspace
```

Subspace represented by a rational basis matrix in [`space`](#type-space).

### <a name="type-sym"></a>`sym`

```sml
type sym
```

Modular symbol element in [`space`](#type-space).

### <a name="type-oms"></a>`oms`

```sml
type oms
```

Overconvergent p-adic modular symbol (`mstooms` / Pollack-Stevens).

### <a name="type-padic_ctx"></a>`padic_ctx`

```sml
type padic_ctx
```

Precomputed p-adic L-function context (`mspadicinit`).

### <a name="type-padic_moments"></a>`padic_moments`

```sml
type padic_moments
```

Precomputed p-adic moments (`mspadicmoments`).

### <a name="type-farey_poly"></a>`farey_poly`

```sml
type farey_poly = {
  cusps : Rational.t option vector,
  pairing : int vector,
  gens : Qfb.sl2 vector
}
```

Farey symbol / hyperbolic polygon of `Gamma_0(N)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-farey_poly.cusps"></a>`cusps` | `Rational.t option vector` |  |
| <a name="fld-farey_poly.pairing"></a>`pairing` | `int vector` |  |
| <a name="fld-farey_poly.gens"></a>`gens` | `Qfb.sl2 vector` |  |

## Initialization, spaces, and Farey geometry

### <a name="val-init"></a>`init`

```sml
val init : {level : int, weight : int, sign : int} -> space
```

`init {level, weight, sign}` constructs the modular symbols space of level `level`, weight `weight >= 2`, and sign in `{~1, 0, 1}`.

**Equivalents** PARI/GP `msinit`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-init.level"></a>`level` | `int` |  |
| <a name="fld-init.weight"></a>`weight` | `int` |  |
| <a name="fld-init.sign"></a>`sign` | `int` |  |

### <a name="val-getlevel"></a>`getLevel`

```sml
val getLevel : space -> int
```

`getLevel m` returns the level `N`.

**Equivalents** PARI/GP `msgetlevel`.

### <a name="val-getweight"></a>`getWeight`

```sml
val getWeight : space -> int
```

`getWeight m` returns the weight `k`.

**Equivalents** PARI/GP `msgetweight`.

### <a name="val-getsign"></a>`getSign`

```sml
val getSign : space -> int
```

`getSign m` returns the involution sign in `{~1, 0, 1}`.

**Equivalents** PARI/GP `msgetsign`.

### <a name="val-dim"></a>`dim`

```sml
val dim : space -> int
```

`dim m` returns the total dimension of `m`.

**Equivalents** PARI/GP `msdim`.

### <a name="val-cuspidal"></a>`cuspidal`

```sml
val cuspidal : space -> subspace
```

`cuspidal m` returns the cuspidal subspace `S` (and optionally Eisenstein complement).

**Equivalents** PARI/GP `mscuspidal`.

### <a name="val-eisenstein"></a>`eisenstein`

```sml
val eisenstein : space -> subspace
```

`eisenstein m` returns the Eisenstein subspace `E` of `m`.

**Equivalents** PARI/GP `mseisenstein`.

### <a name="val-newspace"></a>`newSpace`

```sml
val newSpace : space -> subspace
```

`newSpace m` returns the cuspidal new subspace `S^{new}` of `m`.

**Equivalents** PARI/GP `msnew`.

### <a name="val-cosets"></a>`cosets`

```sml
val cosets : space -> Qfb.sl2 vector
```

`cosets m` returns coset representatives of `Gamma_0(N)` in `SL_2(Z)`.

**Equivalents** PARI/GP `mscosets`.

### <a name="val-farey"></a>`farey`

```sml
val farey : int -> farey_poly
```

`farey level` computes the Kulkarni Farey symbol of `Gamma_0(level)`.

**Equivalents** PARI/GP `msfarey`.

### <a name="val-polygon"></a>`polygon`

```sml
val polygon : int -> farey_poly
```

`polygon level` computes the fundamental hyperbolic polygon of `Gamma_0(level)`.

**Equivalents** PARI/GP `mspolygon`.

### <a name="val-pathgens"></a>`pathGens`

```sml
val pathGens : space -> Qfb.sl2 vector * IntMat.t
```

`pathGens m` returns generators of `H_1(X_0(N), cusps; Z)` and their relations.

**Equivalents** PARI/GP `mspathgens`.

### <a name="val-pathlog"></a>`pathLog`

```sml
val pathLog : space * Qfb.sl2 -> int list
```

`pathLog (m, gamma)` expresses `gamma in Gamma_0(N)` as a word in `pathGens m`.

**Equivalents** PARI/GP `mspathlog`.

## Hecke operators, splitting, evaluation, and elliptic Weil curves

### <a name="val-hecke"></a>`hecke`

```sml
val hecke : space * int * subspace option -> RatMat.t
```

`hecke (m, p, subOpt)` computes the matrix of Hecke operator `T_p` on `m` (or `subOpt`).

**Equivalents** PARI/GP `mshecke`.

### <a name="val-atkinlehner"></a>`atkinLehner`

```sml
val atkinLehner : space * int * subspace option -> RatMat.t
```

`atkinLehner (m, q, subOpt)` computes the matrix of Atkin-Lehner involution `W_q`.

**Equivalents** PARI/GP `msatkinlehner`.

### <a name="val-star"></a>`star`

```sml
val star : space * subspace option -> RatMat.t
```

`star (m, subOpt)` computes the matrix of the complex-conjugation involution `*`.

**Equivalents** PARI/GP `msstar`.

### <a name="val-split"></a>`split`

```sml
val split : space * subspace option * int option -> subspace list
```

`split (m, subOpt, dimBoundOpt)` splits `m` into Hecke-irreducible eigenspaces.

**Equivalents** PARI/GP `mssplit`.

### <a name="val-lattice"></a>`lattice`

```sml
val lattice : space * subspace -> IntMat.t
```

`lattice (m, sub)` computes a canonical integral lattice basis of subspace `sub`.

**Equivalents** PARI/GP `mslattice`.

### <a name="val-qexpansion"></a>`qExpansion`

```sml
val qExpansion : space * subspace * int -> RatPoly.t vector
```

`qExpansion (m, sub, maxTerms)` extracts the normalized eigenform q-expansion `sum a_n q^n` from eigenspace `sub`.

**Equivalents** PARI/GP `msqexpansion`.

### <a name="val-petersson"></a>`petersson`

```sml
val petersson : space * sym * sym -> Rational.t
```

`petersson (m, s1, s2)` computes the algebraic intersection / Petersson pairing of modular symbols `s1, s2`.

**Equivalents** PARI/GP `mspetersson`.

### <a name="val-fromell"></a>`fromEll`

```sml
val fromEll : Ell.curve_q * int -> space * sym
```

`fromEll (e, sign)` constructs the modular symbol space and symbol attached to elliptic curve `e / Q`.

**Equivalents** PARI/GP `msfromell`.

### <a name="val-fromhecke"></a>`fromHecke`

```sml
val fromHecke : space * (int * IntPoly.t) list -> subspace
```

`fromHecke (m, constraints)` locates the eigenspace matching Hecke constraints `[(p_i, poly_i)]`.

**Equivalents** PARI/GP `msfromhecke`.

### <a name="val-fromcusp"></a>`fromCusp`

```sml
val fromCusp : space * Rational.t option -> sym
```

`fromCusp (m, cusp)` constructs the Eisenstein symbol associated with `cusp`.

**Equivalents** PARI/GP `msfromcusp`.

### <a name="val-eval"></a>`eval`

```sml
val eval : space * sym * (Rational.t option * Rational.t option) option -> RatPoly.t
```

`eval (m, s, pathOpt)` evaluates modular symbol `s` on unimodular path `[a, b]` (default `[0, oo]`).

**Equivalents** PARI/GP `mseval`.

### <a name="val-issymbol"></a>`isSymbol`

```sml
val isSymbol : space * sym -> bool
```

`isSymbol (m, s)` verifies that `s` satisfies all Manin modular-symbol relations.

**Equivalents** PARI/GP `msissymbol`.

### <a name="val-ellweilcurve"></a>`ellWeilCurve`

```sml
val ellWeilCurve : Ell.curve_q -> {strongWeil : Ell.curve_q, classCurves : Ell.curve_q list, periods : ComplexBall.t list}
```

`ellWeilCurve e` computes all curves in the isogeny class of `e / Q` together with the strong Weil curve via modular symbols.

**Equivalents** PARI/GP `ellweilcurve`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ellweilcurve.strongweil"></a>`strongWeil` | `Ell.curve_q` |  |
| <a name="fld-ellweilcurve.classcurves"></a>`classCurves` | `Ell.curve_q list` |  |
| <a name="fld-ellweilcurve.periods"></a>`periods` | `ComplexBall.t list` |  |

## Pollack-Stevens overconvergent modular symbols and p-adic L-functions

### <a name="val-padicinit"></a>`padicInit`

```sml
val padicInit : space * IntInf.int * int * int option -> padic_ctx
```

`padicInit (m, p, relPrec, slopeOpt)` initializes Pollack-Stevens p-adic modular symbols at prime `p` to `relPrec` digits.

**Equivalents** PARI/GP `mspadicinit`.

### <a name="val-tooms"></a>`toOms`

```sml
val toOms : padic_ctx * sym -> oms
```

`toOms (ctx, eigSym)` lifts classical eigensymbol `eigSym` to an overconvergent modular symbol [`oms`](#type-oms).

**Equivalents** PARI/GP `mstooms`.

### <a name="val-omseval"></a>`omsEval`

```sml
val omsEval : padic_ctx * oms * (Rational.t option * Rational.t option) -> Padic.t vector
```

`omsEval (ctx, phi, path)` evaluates overconvergent modular symbol `phi` on path `[a, b]`.

**Equivalents** PARI/GP `msomseval`.

### <a name="val-padicmoments"></a>`padicMoments`

```sml
val padicMoments : padic_ctx * sym * IntInf.int option -> padic_moments
```

`padicMoments (ctx, eigSym, twistDiscOpt)` precomputes p-adic distribution moments for `eigSym`.

**Equivalents** PARI/GP `mspadicmoments`.

### <a name="val-padicseries"></a>`padicSeries`

```sml
val padicSeries : padic_moments * int -> Padic.t PowerSeries.ser
```

`padicSeries (moments, derivOrder)` returns the Amice/Iwasawa power series `L_p(f, T)` in `Z_p[[T]]`.

**Equivalents** PARI/GP `mspadicseries`.

### <a name="val-padicl"></a>`padicL`

```sml
val padicL : padic_moments * int option * int -> Padic.t
```

`padicL (moments, charOpt, derivOrder)` evaluates `L_p^(derivOrder)(f, chi, s)` at character `charOpt`.

**Equivalents** PARI/GP `mspadicL`.

### <a name="val-ellpadicl"></a>`ellPadicL`

```sml
val ellPadicL : Ell.curve_q * IntInf.int * int * int * IntInf.int option -> Padic.t
```

`ellPadicL (e, p, relPrec, derivOrder, twistDiscOpt)` computes the p-adic L-function derivative `L_p^(derivOrder)(E, D, 1)` for `e / Q`.

**Equivalents** PARI/GP `ellpadicL`.

### <a name="val-ellpadiclambdamu"></a>`ellPadicLambdaMu`

```sml
val ellPadicLambdaMu : Ell.curve_q * IntInf.int * IntInf.int option -> int * int
```

`ellPadicLambdaMu (e, p, twistDiscOpt)` computes the Iwasawa invariants `(lambda, mu)` of `L_p(E, D, T)`.

**Equivalents** PARI/GP `ellpadiclambdamu`.

### <a name="val-ellpadicbsd"></a>`ellPadicBsd`

```sml
val ellPadicBsd : Ell.curve_q * IntInf.int * int * IntInf.int option -> {rank : int, leadingTerm : Padic.t}
```

`ellPadicBsd (e, p, relPrec, twistDiscOpt)` computes the Mazur-Tate-Teitelbaum p-adic BSD analytic rank and leading term.

**Equivalents** PARI/GP `ellpadicbsd`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ellpadicbsd.rank"></a>`rank` | `int` |  |
| <a name="fld-ellpadicbsd.leadingterm"></a>`leadingTerm` | `Padic.t` |  |

---

<sub>Generated by runedoc from lib/math/modform/mod\_sym\_sig.sml; do not edit.</sub>

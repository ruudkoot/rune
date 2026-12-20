# signature BNF

[Number Fields](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **BNF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/math/nf/bnf\_sig.sml](../../../../../lib/math/nf/bnf_sig.sml) |

## Synopsis

```sml
signature BNF
structure Bnf :> BNF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Bnf`](../str/Bnf.md) |  | [lib/math/nf/bnf.sml](../../../../../lib/math/nf/bnf.sml) |

Buchmann's subexponential class group and fundamental unit group engine
(`bnf`), unconditional GRH-free certification (`bnfcertify`), principal ideal
testing, S-units, norm equations, and Dedekind zeta Dirichlet coefficients.

**Equivalents** PARI/GP `bnfinit`, `bnfcertify`, `bnfisprincipal`, `bnfunits`,
`bnfisunit`, `bnfsunit`, `bnfissunit`, `bnfsignunit`, `bnfnarrow`,
`bnfisnorm`, `bnfisintnorm`, `bnfdecodemodule`, `bnflog`, `bnflogdegree`,
`bnflogef`, `dirzetak`; SageMath `NumberField.class_group`, `UnitGroup`.

## Contents

[Types](#types) &middot;
[Initialization and unconditional certification](#initialization-and-unconditional-certification) &middot;
[Principal ideals, unit tests, narrow class group, and norm equations](#principal-ideals-unit-tests-narrow-class-group-and-norm-equations)

## Interface

<pre>
signature BNF =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-sunit_data">sunit_data</a>
  val <a href="#val-init">init</a> : {<a href="#fld-init.poly">poly</a> : IntPoly.t, <a href="#fld-init.prec">prec</a> : int, <a href="#fld-init.tech">tech</a> : {c1 : real, c2 : real} option} -&gt; t
  val <a href="#val-certify">certify</a> : t -&gt; t
  val <a href="#val-status">status</a> : t -&gt; MathError.grh_status
  val <a href="#val-nf">nf</a> : t -&gt; Nf.t
  val <a href="#val-classgroup">classGroup</a> : t -&gt; {<a href="#fld-classgroup.group">group</a> : AbelianGroup.t, <a href="#fld-classgroup.gens">gens</a> : Ideal.t list}
  val <a href="#val-regulator">regulator</a> : t -&gt; RealBall.t
  val <a href="#val-torsionunit">torsionUnit</a> : t -&gt; int * Nf.elt
  val <a href="#val-fundunits">fundUnits</a> : t -&gt; Nf.elt list
  val <a href="#val-sunits">sUnits</a> : t * Nf.prime_ideal list -&gt; sunit_data
  val <a href="#val-isprincipal">isPrincipal</a> : t * Ideal.t -&gt; {<a href="#fld-isprincipal.classcoords">classCoords</a> : IntInf.int list, <a href="#fld-isprincipal.generator">generator</a> : Nf.elt option}
  val <a href="#val-isunit">isUnit</a> : t * Nf.elt -&gt; IntInf.int list option
  val <a href="#val-issunit">isSUnit</a> : t * sunit_data * Nf.elt -&gt; IntInf.int list option
  val <a href="#val-signunit">signUnit</a> : t -&gt; int vector vector
  val <a href="#val-narrow">narrow</a> : t -&gt; {<a href="#fld-narrow.group">group</a> : AbelianGroup.t, <a href="#fld-narrow.gens">gens</a> : Ideal.t list}
  val <a href="#val-isnorm">isNorm</a> : t * Rational.t * bool -&gt; {<a href="#fld-isnorm.solution">solution</a> : Nf.elt, <a href="#fld-isnorm.obstruction">obstruction</a> : IntInf.int}
  val <a href="#val-isintnorm">isIntNorm</a> : t * IntInf.int -&gt; Nf.elt list
  val <a href="#val-decodemodule">decodeModule</a> : Nf.t * IntInf.int -&gt; Ideal.modulus
  val <a href="#val-logclassgroup">logClassGroup</a> : t * IntInf.int -&gt; AbelianGroup.t
  val <a href="#val-logdegree">logDegree</a> : Nf.t * Nf.prime_ideal * IntInf.int -&gt; int
  val <a href="#val-logef">logEf</a> : Nf.t * Nf.prime_ideal * IntInf.int -&gt; int * int
  val <a href="#val-dirzetak">dirZetaK</a> : Nf.t * int -&gt; IntInf.int vector
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Class-group and unit-group data for a number field `K`, carrying explicit `grh_status`.

### <a name="type-sunit_data"></a>`sunit_data`

```sml
type sunit_data
```

Precomputed S-unit group data for a finite set of prime ideals `S`.

## Initialization and unconditional certification

### <a name="val-init"></a>`init`

```sml
val init : {poly : IntPoly.t, prec : int, tech : {c1 : real, c2 : real} option} -> t
```

`init {poly, prec, tech}` computes class group, regulator, and fundamental units of `Q[x]/(poly)` via Buchmann's algorithm (tagged `AssumedGRH` until certified).

**Equivalents** PARI/GP `bnfinit`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-init.poly"></a>`poly` | `IntPoly.t` |  |
| <a name="fld-init.prec"></a>`prec` | `int` |  |
| <a name="fld-init.tech"></a>`tech` | `{c1 : real, c2 : real} option` |  |

### <a name="val-certify"></a>`certify`

```sml
val certify : t -> t
```

`certify b` proves unconditionally (without GRH) that the class group and regulator of `b` are exact, returning an `Unconditional` [`Bnf.t`](#type-t).

**Equivalents** PARI/GP `bnfcertify`.

### <a name="val-status"></a>`status`

```sml
val status : t -> MathError.grh_status
```

`status b` returns `Unconditional` if certified free of GRH, else `AssumedGRH`.

### <a name="val-nf"></a>`nf`

```sml
val nf : t -> Nf.t
```

`nf b` extracts the underlying [`Nf.t`](../sig/NF.md#type-t).

**Equivalents** PARI/GP `.nf`.

### <a name="val-classgroup"></a>`classGroup`

```sml
val classGroup : t -> {group : AbelianGroup.t, gens : Ideal.t list}
```

`classGroup b` returns the finite abelian class group `Cl(K)` ([`order`](../../../basis/sig/GENERAL.md#type-order), `cyc`) and generator ideals.

**Equivalents** PARI/GP `.clgp`, `.no`, `.cyc`, `.gen`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-classgroup.group"></a>`group` | `AbelianGroup.t` |  |
| <a name="fld-classgroup.gens"></a>`gens` | `Ideal.t list` |  |

### <a name="val-regulator"></a>`regulator`

```sml
val regulator : t -> RealBall.t
```

`regulator b` returns the certified regulator `R_K` of `K`.

**Equivalents** PARI/GP `.reg`.

### <a name="val-torsionunit"></a>`torsionUnit`

```sml
val torsionUnit : t -> int * Nf.elt
```

`torsionUnit b` returns `(w, zeta)` where `w` is the number of roots of unity in `K`.

**Equivalents** PARI/GP `.tu`.

### <a name="val-fundunits"></a>`fundUnits`

```sml
val fundUnits : t -> Nf.elt list
```

`fundUnits b` returns the fundamental units `[u_1, ..., u_{r1+r2-1}]` (compact or expanded).

**Equivalents** PARI/GP `.fu`, `bnfunits`.

### <a name="val-sunits"></a>`sUnits`

```sml
val sUnits : t * Nf.prime_ideal list -> sunit_data
```

`sUnits (b, primes)` computes the `S`\-unit group for finite prime-ideal list `primes`.

**Equivalents** PARI/GP `bnfsunit`.

## Principal ideals, unit tests, narrow class group, and norm equations

### <a name="val-isprincipal"></a>`isPrincipal`

```sml
val isPrincipal : t * Ideal.t -> {classCoords : IntInf.int list, generator : Nf.elt option}
```

`isPrincipal (b, idl)` expresses ideal `idl` in `Cl(K)` coordinates and returns `SOME alpha` with `idl = alpha * O_K` when principal.

**Equivalents** PARI/GP `bnfisprincipal`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isprincipal.classcoords"></a>`classCoords` | `IntInf.int list` |  |
| <a name="fld-isprincipal.generator"></a>`generator` | `Nf.elt option` |  |

### <a name="val-isunit"></a>`isUnit`

```sml
val isUnit : t * Nf.elt -> IntInf.int list option
```

`isUnit (b, x)` expresses unit `x in O_K^*` in terms of `fundUnits b` and `torsionUnit b`, or `NONE` if `x` is not a unit.

**Equivalents** PARI/GP `bnfisunit`.

### <a name="val-issunit"></a>`isSUnit`

```sml
val isSUnit : t * sunit_data * Nf.elt -> IntInf.int list option
```

`isSUnit (b, su, x)` expresses `x` in terms of `S`\-units `su`, or `NONE` if `x` is not an `S`\-unit.

**Equivalents** PARI/GP `bnfissunit`.

### <a name="val-signunit"></a>`signUnit`

```sml
val signUnit : t -> int vector vector
```

`signUnit b` returns the `r1`\-by-`(r1+r2-1)` sign matrix of fundamental units at all real embeddings.

**Equivalents** PARI/GP `bnfsignunit`.

### <a name="val-narrow"></a>`narrow`

```sml
val narrow : t -> {group : AbelianGroup.t, gens : Ideal.t list}
```

`narrow b` returns the narrow class group `Cl^+(K)` and generator ideals.

**Equivalents** PARI/GP `bnfnarrow`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-narrow.group"></a>`group` | `AbelianGroup.t` |  |
| <a name="fld-narrow.gens"></a>`gens` | `Ideal.t list` |  |

### <a name="val-isnorm"></a>`isNorm`

```sml
val isNorm : t * Rational.t * bool -> {solution : Nf.elt, obstruction : IntInf.int}
```

`isNorm (b, x, prove)` solves `N_{K/Q}(alpha) = x` in `K` (returning `obstruction = 1` when `x` is a norm).

**Equivalents** PARI/GP `bnfisnorm`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isnorm.solution"></a>`solution` | `Nf.elt` |  |
| <a name="fld-isnorm.obstruction"></a>`obstruction` | `IntInf.int` |  |

### <a name="val-isintnorm"></a>`isIntNorm`

```sml
val isIntNorm : t * IntInf.int -> Nf.elt list
```

`isIntNorm (b, n)` returns all integral elements `alpha in O_K` (up to units) with `N_{K/Q}(alpha) = n`.

**Equivalents** PARI/GP `bnfisintnorm`.

### <a name="val-decodemodule"></a>`decodeModule`

```sml
val decodeModule : Nf.t * IntInf.int -> Ideal.modulus
```

`decodeModule (k, encoded)` decodes PARI's compact module/conductor representation.

**Equivalents** PARI/GP `bnfdecodemodule`.

### <a name="val-logclassgroup"></a>`logClassGroup`

```sml
val logClassGroup : t * IntInf.int -> AbelianGroup.t
```

`logClassGroup (b, l)` computes the `l`\-adic logarithmic class group `Cl_l~(K)` for prime `l`.

**Equivalents** PARI/GP `bnflog`.

### <a name="val-logdegree"></a>`logDegree`

```sml
val logDegree : Nf.t * Nf.prime_ideal * IntInf.int -> int
```

`logDegree (k, pr, l)` computes the logarithmic degree of `pr` for prime `l`.

**Equivalents** PARI/GP `bnflogdegree`.

### <a name="val-logef"></a>`logEf`

```sml
val logEf : Nf.t * Nf.prime_ideal * IntInf.int -> int * int
```

`logEf (k, pr, l)` computes the logarithmic ramification and inertia `(e~, f~)` at `pr`.

**Equivalents** PARI/GP `bnflogef`.

### <a name="val-dirzetak"></a>`dirZetaK`

```sml
val dirZetaK : Nf.t * int -> IntInf.int vector
```

`dirZetaK (k, maxN)` computes the first `maxN` Dirichlet coefficients of the Dedekind zeta function `zeta_K(s)`.

**Equivalents** PARI/GP `dirzetak`.

---

<sub>Generated by runedoc from lib/math/nf/bnf\_sig.sml; do not edit.</sub>

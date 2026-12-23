# signature QFB

[Number Theory](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **QFB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/math/nt/qfb\_sig.sml](../../../../../lib/math/nt/qfb_sig.sml) |

## Synopsis

```sml
signature QFB
structure Qfb :> QFB
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Qfb`](../str/Qfb.md) |  | [lib/math/nt/qfb.sml](../../../../../lib/math/nt/qfb.sml) |

Binary quadratic forms `a*x^2 + b*x*y + c*y^2` of positive or negative
discriminant: Gauss composition, Shanks NUCOMP/NUDUPL, reduction with
`SL_2(Z)` transforms, class numbers, Hurwitz class numbers, Cornacchia's
algorithm, and representation solving.

**Equivalents** PARI/GP [`Qfb`](../str/Qfb.md), `qfbcomp`, `qfbcompraw`, `qfbnucomp`,
`qfbnupow`, `qfbpow`, `qfbpowraw`, `qfbred`, `qfbredsl2`, `qfbprimeform`,
`qfbclassno`, `qfbhclassno`, `qfbcornacchia`, `qfbsolve`; FLINT `qfb.h`;
SageMath `BinaryQF`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Reduction and \`SL\_2(Z)\` equivalence](#reduction-and-sl2z-equivalence) &middot;
[Composition and exponentiation](#composition-and-exponentiation) &middot;
[Class numbers and Diophantine equations](#class-numbers-and-diophantine-equations)

## Interface

<pre>
signature QFB =
sig
  eqtype <a href="#type-t">t</a>
  type <a href="#type-sl2">sl2</a> = {<a href="#fld-sl2.u00">u00</a> : IntInf.int, <a href="#fld-sl2.u01">u01</a> : IntInf.int, <a href="#fld-sl2.u10">u10</a> : IntInf.int, <a href="#fld-sl2.u11">u11</a> : IntInf.int}
  val <a href="#val-make">make</a> : IntInf.int * IntInf.int * IntInf.int -&gt; t
  val <a href="#val-coeffs">coeffs</a> : t -&gt; IntInf.int * IntInf.int * IntInf.int
  val <a href="#val-disc">disc</a> : t -&gt; IntInf.int
  val <a href="#val-ispositivedefinite">isPositiveDefinite</a> : t -&gt; bool
  val <a href="#val-eval">eval</a> : t * IntInf.int * IntInf.int -&gt; IntInf.int
  val <a href="#val-red">red</a> : t -&gt; t
  val <a href="#val-redsl2">redSl2</a> : t -&gt; t * sl2
  val <a href="#val-comp">comp</a> : t * t -&gt; t
  val <a href="#val-compraw">compRaw</a> : t * t -&gt; t
  val <a href="#val-nucomp">nucomp</a> : t * t * IntInf.int -&gt; t
  val <a href="#val-pow">pow</a> : t * IntInf.int -&gt; t
  val <a href="#val-powraw">powRaw</a> : t * IntInf.int -&gt; t
  val <a href="#val-nupow">nupow</a> : t * IntInf.int * IntInf.int -&gt; t
  val <a href="#val-primeform">primeForm</a> : IntInf.int * IntInf.int -&gt; t option
  val <a href="#val-classno">classNo</a> : IntInf.int -&gt; IntInf.int
  val <a href="#val-hurwitzclassno">hurwitzClassNo</a> : IntInf.int -&gt; Rational.t
  val <a href="#val-cornacchia">cornacchia</a> : IntInf.int * IntInf.int -&gt; (IntInf.int * IntInf.int) option
  val <a href="#val-cornacchia4">cornacchia4</a> : IntInf.int * IntInf.int -&gt; (IntInf.int * IntInf.int) option
  val <a href="#val-solve">solve</a> : t * IntInf.int * bool -&gt; (IntInf.int * IntInf.int) list
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
eqtype t
```

Binary quadratic form `a*x^2 + b*x*y + c*y^2` of discriminant `D = b^2 - 4*a*c`.

### <a name="type-sl2"></a>`sl2`

```sml
type sl2 = {u00 : IntInf.int, u01 : IntInf.int, u10 : IntInf.int, u11 : IntInf.int}
```

Unimodular `2x2` integer matrix in `SL_2(Z)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sl2.u00"></a>`u00` | `IntInf.int` |  |
| <a name="fld-sl2.u01"></a>`u01` | `IntInf.int` |  |
| <a name="fld-sl2.u10"></a>`u10` | `IntInf.int` |  |
| <a name="fld-sl2.u11"></a>`u11` | `IntInf.int` |  |

## Construction and inspection

### <a name="val-make"></a>`make`

```sml
val make : IntInf.int * IntInf.int * IntInf.int -> t
```

`make (a, b, c)` constructs the binary quadratic form `a*x^2 + b*x*y + c*y^2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `b^2 - 4*a*c` is a perfect square or `0`.

**Equivalents** PARI/GP [`Qfb`](../str/Qfb.md); FLINT `qfb_t`; SageMath `BinaryQF`.

### <a name="val-coeffs"></a>`coeffs`

```sml
val coeffs : t -> IntInf.int * IntInf.int * IntInf.int
```

`coeffs q` returns `(a, b, c)`.

### <a name="val-disc"></a>`disc`

```sml
val disc : t -> IntInf.int
```

`disc q` returns `D = b^2 - 4*a*c`.

### <a name="val-ispositivedefinite"></a>`isPositiveDefinite`

```sml
val isPositiveDefinite : t -> bool
```

`isPositiveDefinite q` returns `true` iff `disc q < 0` and `a > 0`.

### <a name="val-eval"></a>`eval`

```sml
val eval : t * IntInf.int * IntInf.int -> IntInf.int
```

`eval (q, x, y)` evaluates `a*x^2 + b*x*y + c*y^2`.

## Reduction and \`SL\_2(Z)\` equivalence

### <a name="val-red"></a>`red`

```sml
val red : t -> t
```

`red q` reduces `q` to its canonical reduced form (or one cycle step for indefinite `D > 0`).

**Equivalents** PARI/GP `qfbred`; FLINT `qfb_reduce`.

### <a name="val-redsl2"></a>`redSl2`

```sml
val redSl2 : t -> t * sl2
```

`redSl2 q` reduces `q` and returns `(reducedForm, M)` where `M in SL_2(Z)` transforms `q` to `reducedForm`.

**Equivalents** PARI/GP `qfbredsl2`.

## Composition and exponentiation

### <a name="val-comp"></a>`comp`

```sml
val comp : t * t -> t
```

`comp (q1, q2)` computes the reduced Gauss composition of forms `q1` and `q2` of equal discriminant.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if discriminants differ.

**Equivalents** PARI/GP `qfbcomp`; FLINT `qfb_nucomp`.

### <a name="val-compraw"></a>`compRaw`

```sml
val compRaw : t * t -> t
```

`compRaw (q1, q2)` computes unreduced Dirichlet/Gauss composition of `q1` and `q2`.

**Equivalents** PARI/GP `qfbcompraw`.

### <a name="val-nucomp"></a>`nucomp`

```sml
val nucomp : t * t * IntInf.int -> t
```

`nucomp (q1, q2, l)` computes Shanks's NUCOMP composition with reduction bound `l = floor(|D/4|^(1/4))`.

**Equivalents** PARI/GP `qfbnucomp`; FLINT `qfb_nucomp`.

### <a name="val-pow"></a>`pow`

```sml
val pow : t * IntInf.int -> t
```

`pow (q, n)` computes the reduced `n`\-th power of `q` in the form class group (`n in Z`).

**Equivalents** PARI/GP `qfbpow`; FLINT `qfb_pow`.

### <a name="val-powraw"></a>`powRaw`

```sml
val powRaw : t * IntInf.int -> t
```

`powRaw (q, n)` computes the unreduced `n`\-th power of `q`.

**Equivalents** PARI/GP `qfbpowraw`.

### <a name="val-nupow"></a>`nupow`

```sml
val nupow : t * IntInf.int * IntInf.int -> t
```

`nupow (q, n, l)` computes the `n`\-th power of `q` via Shanks's NUDUPL/NUCOMP.

**Equivalents** PARI/GP `qfbnupow`.

### <a name="val-primeform"></a>`primeForm`

```sml
val primeForm : IntInf.int * IntInf.int -> t option
```

`primeForm (d, p)` constructs a primitive form of discriminant `d` with leading coefficient `p`, or `NONE` if `(d/p) = ~1`.

**Equivalents** PARI/GP `qfbprimeform`; FLINT `qfb_prime_form`.

## Class numbers and Diophantine equations

### <a name="val-classno"></a>`classNo`

```sml
val classNo : IntInf.int -> IntInf.int
```

`classNo d` computes the class number `h(d)` of discriminant `d` (Shanks baby-step giant-step for `d < 0`, regulator/cycles for `d > 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d` is not a valid non-square discriminant (`d mod 4 in {0, 1}`).

**Equivalents** PARI/GP `qfbclassno`.

### <a name="val-hurwitzclassno"></a>`hurwitzClassNo`

```sml
val hurwitzClassNo : IntInf.int -> Rational.t
```

`hurwitzClassNo n` computes the exact rational Hurwitz class number `H(n)` for `n >= 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** PARI/GP `qfbhclassno`.

### <a name="val-cornacchia"></a>`cornacchia`

```sml
val cornacchia : IntInf.int * IntInf.int -> (IntInf.int * IntInf.int) option
```

`cornacchia (d, n)` solves `x^2 + d*y^2 = n` (or `4*n` with [`cornacchia4`](#val-cornacchia4)) in positive coprime integers for `d > 0`.

**Equivalents** PARI/GP `qfbcornacchia`.

### <a name="val-cornacchia4"></a>`cornacchia4`

```sml
val cornacchia4 : IntInf.int * IntInf.int -> (IntInf.int * IntInf.int) option
```

`cornacchia4 (d, n)` solves `x^2 + d*y^2 = 4*n` in positive coprime integers (`d > 0`).

### <a name="val-solve"></a>`solve`

```sml
val solve : t * IntInf.int * bool -> (IntInf.int * IntInf.int) list
```

`solve (q, n, allFlag)` solves `q(x, y) = n` in integers (returning one solution or all primitive solutions up to units when `allFlag = true`).

**Equivalents** PARI/GP `qfbsolve`.

---

<sub>Generated by runedoc from lib/math/nt/qfb\_sig.sml; do not edit.</sub>

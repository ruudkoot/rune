# signature QFB

[Number Theory](../README.md) &rsaquo; Mathematics &rsaquo; **QFB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 34 of 34 entries documented |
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
`SL_2(Z)` transforms, class numbers, class groups, ambiguous forms, genus
characters, Hurwitz class numbers, Cornacchia's algorithm, prime
representation, Hilbert/Weber class polynomials, and representation solving.

**Equivalents** Magma V2.30 `H35` (`QuadraticForms`, `IsFundamentalDiscriminant`,
`Conductor`, `FundamentalDiscriminant`, `PrincipalForm`, `IsEquivalent`,
`ClassGroup`, `AmbiguousForms`, `GenusCharacters`, `HilbertClassPolynomial`,
`WeberClassPolynomial`); PARI/GP [`Qfb`](../str/Qfb.md), `qfbcomp`, `qfbcompraw`,
`qfbnucomp`, `qfbnupow`, `qfbpow`, `qfbpowraw`, `qfbred`, `qfbredsl2`,
`qfbprimeform`, `qfbclassno`, `qfbhclassno`, `qfbcornacchia`, `qfbsolve`,
`polclass`; FLINT `qfb.h`; SageMath `BinaryQF`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Reduction and \`SL\_2(Z)\` equivalence](#reduction-and-sl2z-equivalence) &middot;
[Composition and exponentiation](#composition-and-exponentiation) &middot;
[Class numbers and Diophantine equations](#class-numbers-and-diophantine-equations) &middot;
[Discriminants, equivalence, class groups, genus theory, and class polynomials (H35)](#discriminants-equivalence-class-groups-genus-theory-and-class-polynomials-h35)

## Interface

<pre>
signature QFB =
sig
  eqtype <a href="#type-t">t</a>
  type <a href="#type-sl2">sl2</a> = {<a href="#fld-sl2.u00">u00</a> : IntInf.int, <a href="#fld-sl2.u01">u01</a> : IntInf.int, <a href="#fld-sl2.u10">u10</a> : IntInf.int, <a href="#fld-sl2.u11">u11</a> : IntInf.int}
  type <a href="#type-class_group_result">class_group_result</a> = {
    <a href="#fld-class_group_result.group">group</a> : AbelianGroup.t,
    <a href="#fld-class_group_result.generators">generators</a> : t list
  }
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
  val <a href="#val-isfundamentaldiscriminant">isFundamentalDiscriminant</a> : IntInf.int -&gt; bool
  val <a href="#val-conductor">conductor</a> : IntInf.int -&gt; IntInf.int
  val <a href="#val-fundamentaldiscriminant">fundamentalDiscriminant</a> : IntInf.int -&gt; IntInf.int
  val <a href="#val-principalform">principalForm</a> : IntInf.int -&gt; t
  val <a href="#val-equivalenttransform">equivalentTransform</a> : t * t -&gt; sl2 option
  val <a href="#val-isequivalent">isEquivalent</a> : t * t -&gt; bool
  val <a href="#val-classgroup">classGroup</a> : IntInf.int -&gt; class_group_result
  val <a href="#val-ambiguousforms">ambiguousForms</a> : IntInf.int -&gt; t list
  val <a href="#val-genuscharacters">genusCharacters</a> : t -&gt; int list
  val <a href="#val-representprime">representPrime</a> : t * IntInf.int -&gt; (IntInf.int * IntInf.int) option
  val <a href="#val-hilbertclasspoly">hilbertClassPoly</a> : IntInf.int -&gt; IntInf.int vector
  val <a href="#val-weberclasspoly">weberClassPoly</a> : IntInf.int -&gt; IntInf.int vector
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

### <a name="type-class_group_result"></a>`class_group_result`

```sml
type class_group_result = {
  group : AbelianGroup.t,
  generators : t list
}
```

Canonical form class group structure paired with independent generator forms.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-class_group_result.group"></a>`group` | `AbelianGroup.t` | Finite abelian group in ascending invariant order `d_1 \| ... \| d_k`. |
| <a name="fld-class_group_result.generators"></a>`generators` | `t list` | Canonical reduced primitive generator forms of orders `d_1, ..., d_k`. |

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

## Discriminants, equivalence, class groups, genus theory, and class polynomials (H35)

### <a name="val-isfundamentaldiscriminant"></a>`isFundamentalDiscriminant`

```sml
val isFundamentalDiscriminant : IntInf.int -> bool
```

`isFundamentalDiscriminant d` returns `true` iff `d` is a non-square fundamental quadratic field discriminant (`d <> 1`).

**Equivalents** Magma V2.30 `H35` `IsFundamentalDiscriminant`; PARI/GP `isfundamental`.

### <a name="val-conductor"></a>`conductor`

```sml
val conductor : IntInf.int -> IntInf.int
```

`conductor d` returns the positive conductor `f` such that `d = d_0 * f^2` with `d_0` fundamental.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d` is not a valid non-square discriminant (`d mod 4 in {0, 1}`).

**Equivalents** Magma V2.30 `H35` `Conductor`.

### <a name="val-fundamentaldiscriminant"></a>`fundamentalDiscriminant`

```sml
val fundamentalDiscriminant : IntInf.int -> IntInf.int
```

`fundamentalDiscriminant n` returns the fundamental discriminant `d_0` of the quadratic field `Q(sqrt n)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n = 0` or `n` is a perfect square.

**Equivalents** Magma V2.30 `H35` `FundamentalDiscriminant`; PARI/GP `coredisc`.

### <a name="val-principalform"></a>`principalForm`

```sml
val principalForm : IntInf.int -> t
```

`principalForm d` returns the reduced principal binary quadratic form of discriminant `d`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d` is not a valid non-square discriminant (`d mod 4 in {0, 1}`).

**Equivalents** Magma V2.30 `H35` `PrincipalForm`.

### <a name="val-equivalenttransform"></a>`equivalentTransform`

```sml
val equivalentTransform : t * t -> sl2 option
```

`equivalentTransform (q1, q2)` returns `SOME M` in `SL_2(Z)` transforming `q1` to `q2`, or `NONE` if not properly equivalent.

Satisfies `eval (q2, x, y) = eval (q1, u00*x + u01*y, u10*x + u11*y)` and `u00*u11 - u01*u10 = 1`.

**Equivalents** Magma V2.30 `H35` `IsEquivalent`.

### <a name="val-isequivalent"></a>`isEquivalent`

```sml
val isEquivalent : t * t -> bool
```

`isEquivalent (q1, q2)` returns `true` iff `q1` and `q2` are properly `SL_2(Z)`\-equivalent.

**Equivalents** Magma V2.30 `H35` `IsEquivalent`.

### <a name="val-classgroup"></a>`classGroup`

```sml
val classGroup : IntInf.int -> class_group_result
```

`classGroup d` computes the narrow form class group `Cl^+(d)` as canonical ascending [`AbelianGroup.t`](../../algebra/sig/ABELIAN_GROUP.md#type-t) with generator forms.

For `d < 0` this is the full class group `Cl(d)`; for `d > 0` it is the narrow proper-equivalence form class group.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d` is invalid, or `Budget` if class order exceeds [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 `H35` `ClassGroup`; PARI/GP `quadclassunit`.

### <a name="val-ambiguousforms"></a>`ambiguousForms`

```sml
val ambiguousForms : IntInf.int -> t list
```

`ambiguousForms d` returns canonical reduced representatives of the `2`\-torsion subgroup `Cl^+(d)[2]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d` is not a valid non-square discriminant.

**Equivalents** Magma V2.30 `H35` `AmbiguousForms`.

### <a name="val-genuscharacters"></a>`genusCharacters`

```sml
val genusCharacters : t -> int list
```

`genusCharacters q` returns the tuple of assigned Kronecker genus character values in `{~1, 1}` for primitive form `q`.

Evaluates odd-prime characters `(n / p)` and applicable `2`\-adic characters `(-4 / n)`, `(8 / n)`, `(-8 / n)` on a represented integer coprime to `disc q`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `q` is not primitive (or negative definite).

**Equivalents** Magma V2.30 `H35` `GenusCharacters`.

### <a name="val-representprime"></a>`representPrime`

```sml
val representPrime : t * IntInf.int -> (IntInf.int * IntInf.int) option
```

`representPrime (q, p)` finds an integer solution `(x, y)` to `q(x, y) = p` for prime `p`, or `NONE` if none exists.

Uses Cornacchia's algorithm and `SL_2(Z)` equivalence against prime forms.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime.

**Equivalents** Magma V2.30 `H35` `Representations`; PARI/GP `qfbsolve`.

### <a name="val-hilbertclasspoly"></a>`hilbertClassPoly`

```sml
val hilbertClassPoly : IntInf.int -> IntInf.int vector
```

`hilbertClassPoly d` computes ascending monic integer coefficients `#[c_0, ..., c_h]` of the Hilbert class polynomial `H_d(x)` (`d < 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d >= 0` or `d` is not a valid discriminant, or `Precision` if certification fails.

**Equivalents** Magma V2.30 `H35` `HilbertClassPolynomial`; PARI/GP `polclass`.

### <a name="val-weberclasspoly"></a>`weberClassPoly`

```sml
val weberClassPoly : IntInf.int -> IntInf.int vector
```

`weberClassPoly d` computes ascending monic integer coefficients `#[c_0, ..., c_h]` of the Weber class polynomial `W_d(x)` (`d < 0`, `d == 1 mod 8`).

Uses Weber `f` when `3` does not divide `d` and Weber `f^3` when `3` divides `d`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d >= 0`, `d mod 8 <> 1`, or `d` is square, or `Precision` if certification fails.

**Equivalents** Magma V2.30 `H35` `WeberClassPolynomial`; PARI/GP `polclass(d, 1)`.

---

<sub>Generated by runedoc from lib/math/nt/qfb\_sig.sml; do not edit.</sub>

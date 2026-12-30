# signature MAGMA_QUAD_BIN

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_QUAD_BIN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_lat\_quad\_sig.sml](../../../../../lib/compat/magma/discrete/magma_lat_quad_sig.sml) |

## Synopsis

```sml
signature MAGMA_QUAD_BIN
structure MagmaQuadBin :> MAGMA_QUAD_BIN where type form = Qfb.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaQuadBin`](../str/MagmaQuadBin.md) | Magma V2.30 typed Binary Quadratic Forms compatibility facade (`H35`). | [lib/compat/magma/discrete/magma\_lat\_quad.sml](../../../../../lib/compat/magma/discrete/magma_lat_quad.sml) |

Magma V2.30 Binary Quadratic Forms compatibility facade (`H35`).

**Equivalents** Magma V2.30 `H35` ([`QuadraticForm`](#val-quadraticform), [`Discriminant`](#val-discriminant),
[`Reduction`](#val-reduction), [`Composition`](#val-composition), [`Power`](#val-power), [`PrimeForm`](#val-primeform), [`ClassNumber`](#val-classnumber),
[`IsFundamentalDiscriminant`](#val-isfundamentaldiscriminant), [`Conductor`](#val-conductor), [`FundamentalDiscriminant`](#val-fundamentaldiscriminant),
[`PrincipalForm`](#val-principalform), [`IsEquivalent`](#val-isequivalent), [`ClassGroup`](#val-classgroup), [`AmbiguousForms`](#val-ambiguousforms),
[`GenusCharacters`](#val-genuscharacters), [`HilbertClassPolynomial`](#val-hilbertclasspolynomial), [`WeberClassPolynomial`](#val-weberclasspolynomial)).

## Interface

<pre>
signature MAGMA_QUAD_BIN =
sig
  eqtype <a href="#type-form">form</a>
  type <a href="#type-sl2">sl2</a> = Qfb.sl2
  type <a href="#type-class_group_result">class_group_result</a> = Qfb.class_group_result
  val <a href="#val-quadraticform">QuadraticForm</a> : IntInf.int * IntInf.int * IntInf.int -&gt; form
  val <a href="#val-coefficients">Coefficients</a> : form -&gt; IntInf.int * IntInf.int * IntInf.int
  val <a href="#val-discriminant">Discriminant</a> : form -&gt; IntInf.int
  val <a href="#val-ispositivedefinite">IsPositiveDefinite</a> : form -&gt; bool
  val <a href="#val-eval">Eval</a> : form * IntInf.int * IntInf.int -&gt; IntInf.int
  val <a href="#val-reduction">Reduction</a> : form -&gt; form
  val <a href="#val-reductionsl2">ReductionSL2</a> : form -&gt; form * sl2
  val <a href="#val-composition">Composition</a> : form * form -&gt; form
  val <a href="#val-compositionraw">CompositionRaw</a> : form * form -&gt; form
  val <a href="#val-nucomp">Nucomp</a> : form * form * IntInf.int -&gt; form
  val <a href="#val-power">Power</a> : form * IntInf.int -&gt; form
  val <a href="#val-nupow">Nupow</a> : form * IntInf.int * IntInf.int -&gt; form
  val <a href="#val-primeform">PrimeForm</a> : IntInf.int * IntInf.int -&gt; form option
  val <a href="#val-classnumber">ClassNumber</a> : IntInf.int -&gt; IntInf.int
  val <a href="#val-hurwitzclassnumber">HurwitzClassNumber</a> : IntInf.int -&gt; Rational.t
  val <a href="#val-cornacchia">Cornacchia</a> : IntInf.int * IntInf.int -&gt; (IntInf.int * IntInf.int) option
  val <a href="#val-cornacchia4">Cornacchia4</a> : IntInf.int * IntInf.int -&gt; (IntInf.int * IntInf.int) option
  val <a href="#val-solve">Solve</a> : form * IntInf.int * bool -&gt; (IntInf.int * IntInf.int) list
  val <a href="#val-isfundamentaldiscriminant">IsFundamentalDiscriminant</a> : IntInf.int -&gt; bool
  val <a href="#val-conductor">Conductor</a> : IntInf.int -&gt; IntInf.int
  val <a href="#val-fundamentaldiscriminant">FundamentalDiscriminant</a> : IntInf.int -&gt; IntInf.int
  val <a href="#val-principalform">PrincipalForm</a> : IntInf.int -&gt; form
  val <a href="#val-isequivalent">IsEquivalent</a> : form * form -&gt; bool
  val <a href="#val-equivalenttransform">EquivalentTransform</a> : form * form -&gt; sl2 option
  val <a href="#val-classgroup">ClassGroup</a> : IntInf.int -&gt; class_group_result
  val <a href="#val-ambiguousforms">AmbiguousForms</a> : IntInf.int -&gt; form list
  val <a href="#val-genuscharacters">GenusCharacters</a> : form -&gt; int list
  val <a href="#val-representprime">RepresentPrime</a> : form * IntInf.int -&gt; (IntInf.int * IntInf.int) option
  val <a href="#val-hilbertclasspolynomial">HilbertClassPolynomial</a> : IntInf.int -&gt; IntInf.int vector
  val <a href="#val-weberclasspolynomial">WeberClassPolynomial</a> : IntInf.int -&gt; IntInf.int vector
end
</pre>

### <a name="type-form"></a>`form`

```sml
eqtype form
```

Binary quadratic form handle ([`Qfb.t`](../../../math/nt/sig/QFB.md#type-t), refined via `where type`).

### <a name="type-sl2"></a>`sl2`

```sml
type sl2 = Qfb.sl2
```

Unimodular `2x2` matrix in `SL_2(Z)` ([`Qfb.sl2`](../../../math/nt/sig/QFB.md#type-sl2)).

### <a name="type-class_group_result"></a>`class_group_result`

```sml
type class_group_result = Qfb.class_group_result
```

Form class group result ([`Qfb.class_group_result`](../../../math/nt/sig/QFB.md#type-class_group_result)).

### <a name="val-quadraticform"></a>`QuadraticForm`

```sml
val QuadraticForm : IntInf.int * IntInf.int * IntInf.int -> form
```

`QuadraticForm (a, b, c)` constructs `a*x^2 + b*x*y + c*y^2`.

### <a name="val-coefficients"></a>`Coefficients`

```sml
val Coefficients : form -> IntInf.int * IntInf.int * IntInf.int
```

`Coefficients q` returns `(a, b, c)`.

### <a name="val-discriminant"></a>`Discriminant`

```sml
val Discriminant : form -> IntInf.int
```

`Discriminant q` returns `D = b^2 - 4*a*c`.

### <a name="val-ispositivedefinite"></a>`IsPositiveDefinite`

```sml
val IsPositiveDefinite : form -> bool
```

`IsPositiveDefinite q` returns `true` iff `D < 0` and `a > 0`.

### <a name="val-eval"></a>`Eval`

```sml
val Eval : form * IntInf.int * IntInf.int -> IntInf.int
```

`Eval (q, x, y)` evaluates `a*x^2 + b*x*y + c*y^2`.

### <a name="val-reduction"></a>`Reduction`

```sml
val Reduction : form -> form
```

`Reduction q` reduces `q` to canonical reduced form.

### <a name="val-reductionsl2"></a>`ReductionSL2`

```sml
val ReductionSL2 : form -> form * sl2
```

`ReductionSL2 q` reduces `q` and returns the transforming matrix in `SL_2(Z)`.

### <a name="val-composition"></a>`Composition`

```sml
val Composition : form * form -> form
```

`Composition (q1, q2)` computes the reduced Gauss composition of `q1` and `q2`.

### <a name="val-compositionraw"></a>`CompositionRaw`

```sml
val CompositionRaw : form * form -> form
```

`CompositionRaw (q1, q2)` computes unreduced Gauss composition of `q1` and `q2`.

### <a name="val-nucomp"></a>`Nucomp`

```sml
val Nucomp : form * form * IntInf.int -> form
```

`Nucomp (q1, q2, l)` computes Shanks NUCOMP composition with bound `l`.

### <a name="val-power"></a>`Power`

```sml
val Power : form * IntInf.int -> form
```

`Power (q, n)` computes the reduced `n`\-th power of `q` in the class group.

### <a name="val-nupow"></a>`Nupow`

```sml
val Nupow : form * IntInf.int * IntInf.int -> form
```

`Nupow (q, n, l)` computes the `n`\-th power of `q` via NUDUPL/NUCOMP.

### <a name="val-primeform"></a>`PrimeForm`

```sml
val PrimeForm : IntInf.int * IntInf.int -> form option
```

`PrimeForm (d, p)` builds a primitive form of discriminant `d` with leading coefficient `p`, or `NONE`.

### <a name="val-classnumber"></a>`ClassNumber`

```sml
val ClassNumber : IntInf.int -> IntInf.int
```

`ClassNumber d` computes the class number `h(d)`.

### <a name="val-hurwitzclassnumber"></a>`HurwitzClassNumber`

```sml
val HurwitzClassNumber : IntInf.int -> Rational.t
```

`HurwitzClassNumber n` computes the exact rational Hurwitz class number `H(n)`.

### <a name="val-cornacchia"></a>`Cornacchia`

```sml
val Cornacchia : IntInf.int * IntInf.int -> (IntInf.int * IntInf.int) option
```

`Cornacchia (d, n)` solves `x^2 + d*y^2 = n` in positive coprime integers.

### <a name="val-cornacchia4"></a>`Cornacchia4`

```sml
val Cornacchia4 : IntInf.int * IntInf.int -> (IntInf.int * IntInf.int) option
```

`Cornacchia4 (d, n)` solves `x^2 + d*y^2 = 4*n` in positive coprime integers.

### <a name="val-solve"></a>`Solve`

```sml
val Solve : form * IntInf.int * bool -> (IntInf.int * IntInf.int) list
```

`Solve (q, n, allFlag)` solves `q(x, y) = n` in integers.

### <a name="val-isfundamentaldiscriminant"></a>`IsFundamentalDiscriminant`

```sml
val IsFundamentalDiscriminant : IntInf.int -> bool
```

`IsFundamentalDiscriminant d` tests whether `d` is a fundamental quadratic discriminant.

### <a name="val-conductor"></a>`Conductor`

```sml
val Conductor : IntInf.int -> IntInf.int
```

`Conductor d` returns the positive conductor `f` with `d = d_0 * f^2`.

### <a name="val-fundamentaldiscriminant"></a>`FundamentalDiscriminant`

```sml
val FundamentalDiscriminant : IntInf.int -> IntInf.int
```

`FundamentalDiscriminant n` returns the fundamental discriminant of `Q(sqrt n)`.

### <a name="val-principalform"></a>`PrincipalForm`

```sml
val PrincipalForm : IntInf.int -> form
```

`PrincipalForm d` returns the reduced principal form of discriminant `d`.

### <a name="val-isequivalent"></a>`IsEquivalent`

```sml
val IsEquivalent : form * form -> bool
```

`IsEquivalent (q1, q2)` tests proper `SL_2(Z)` equivalence of `q1` and `q2`.

### <a name="val-equivalenttransform"></a>`EquivalentTransform`

```sml
val EquivalentTransform : form * form -> sl2 option
```

`EquivalentTransform (q1, q2)` returns `SOME M` in `SL_2(Z)` sending `q1` to `q2`, or `NONE`.

### <a name="val-classgroup"></a>`ClassGroup`

```sml
val ClassGroup : IntInf.int -> class_group_result
```

`ClassGroup d` computes the narrow form class group `Cl^+(d)` with generator forms.

### <a name="val-ambiguousforms"></a>`AmbiguousForms`

```sml
val AmbiguousForms : IntInf.int -> form list
```

`AmbiguousForms d` returns reduced representatives of the `2`\-torsion subgroup `Cl^+(d)[2]`.

### <a name="val-genuscharacters"></a>`GenusCharacters`

```sml
val GenusCharacters : form -> int list
```

`GenusCharacters q` returns the assigned Kronecker genus character values of primitive `q`.

### <a name="val-representprime"></a>`RepresentPrime`

```sml
val RepresentPrime : form * IntInf.int -> (IntInf.int * IntInf.int) option
```

`RepresentPrime (q, p)` solves `q(x, y) = p` for prime `p`, or returns `NONE`.

### <a name="val-hilbertclasspolynomial"></a>`HilbertClassPolynomial`

```sml
val HilbertClassPolynomial : IntInf.int -> IntInf.int vector
```

`HilbertClassPolynomial d` computes ascending coefficients of `H_d(x)` (`d < 0`).

### <a name="val-weberclasspolynomial"></a>`WeberClassPolynomial`

```sml
val WeberClassPolynomial : IntInf.int -> IntInf.int vector
```

`WeberClassPolynomial d` computes ascending coefficients of `W_d(x)` (`d < 0`, `d == 1 mod 8`).

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_lat\_quad\_sig.sml; do not edit.</sub>

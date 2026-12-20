# signature COMPLEX_BALL

[Arbitrary-precision real and complex numbers](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **COMPLEX_BALL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 52 of 52 entries documented |
| Tests | not listed |
| Source | [lib/math/realinf/complex\_ball\_sig.sml](../../../../../lib/math/realinf/complex_ball_sig.sml) |

## Synopsis

```sml
signature COMPLEX_BALL
structure ComplexBall :> COMPLEX_BALL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ComplexBall`](../str/ComplexBall.md) |  | [lib/math/realinf/complex\_ball.sml](../../../../../lib/math/realinf/complex_ball.sml) |

Rigorous complex rectangular ball arithmetic `re + i * im`, modeled on
Fredrik Johansson's Arb (`acb_t`).

Every complex ball denotes the closed Cartesian rectangle
`{x + i*y : x in re, y in im}` and preserves strict mathematical containment.

## Contents

[Types](#types) &middot;
[Constants and constructors](#constants-and-constructors) &middot;
[Projections and predicates](#projections-and-predicates) &middot;
[Certified three-valued predicates](#certified-three-valued-predicates) &middot;
[Certified arithmetic](#certified-arithmetic) &middot;
[Formatting and adaptive refinement](#formatting-and-adaptive-refinement)

## Interface

<pre>
signature COMPLEX_BALL =
sig
  type <a href="#type-t">t</a>
  val <a href="#val-zero">zero</a> : t
  val <a href="#val-one">one</a> : t
  val <a href="#val-i">i</a> : t
  val <a href="#val-indeterminate">indeterminate</a> : t
  val <a href="#val-rect">rect</a> : RealBall.t * RealBall.t -&gt; t
  val <a href="#val-fromrealball">fromRealBall</a> : RealBall.t -&gt; t
  val <a href="#val-fromint">fromInt</a> : int -&gt; t
  val <a href="#val-fromintinf">fromIntInf</a> : IntInf.int -&gt; t
  val <a href="#val-fromrational">fromRational</a> : int -&gt; Rational.t -&gt; t
  val <a href="#val-fromrationalpair">fromRationalPair</a> : int -&gt; Rational.t * Rational.t -&gt; t
  val <a href="#val-fromstring">fromString</a> : int -&gt; string -&gt; t option
  val <a href="#val-re">re</a> : t -&gt; RealBall.t
  val <a href="#val-im">im</a> : t -&gt; RealBall.t
  val <a href="#val-conj">conj</a> : t -&gt; t
  val <a href="#val-neg">neg</a> : t -&gt; t
  val <a href="#val-isexact">isExact</a> : t -&gt; bool
  val <a href="#val-isfinite">isFinite</a> : t -&gt; bool
  val <a href="#val-isreal">isReal</a> : t -&gt; bool
  val <a href="#val-iszero">isZero</a> : t -&gt; bool
  val <a href="#val-containszero">containsZero</a> : t -&gt; bool
  val <a href="#val-contains">contains</a> : t * t -&gt; bool
  val <a href="#val-overlaps">overlaps</a> : t * t -&gt; bool
  val <a href="#val-relaccuracybits">relAccuracyBits</a> : t -&gt; int
  val <a href="#val-trim">trim</a> : t -&gt; t
  val <a href="#val-adderror">addError</a> : t * Mag.t -&gt; t
  val <a href="#val-adderror2exp">addError2Exp</a> : t * IntInf.int -&gt; t
  val <a href="#val-eq">eq</a> : t * t -&gt; RealBall.tri
  val <a href="#val-ne">ne</a> : t * t -&gt; RealBall.tri
  val <a href="#val-provablyne">provablyNe</a> : t * t -&gt; bool
  val <a href="#val-add">add</a> : int -&gt; t * t -&gt; t
  val <a href="#val-sub">sub</a> : int -&gt; t * t -&gt; t
  val <a href="#val-mul">mul</a> : int -&gt; t * t -&gt; t
  val <a href="#val-divide">divide</a> : int -&gt; t * t -&gt; t
  val <a href="#val-inv">inv</a> : int -&gt; t -&gt; t
  val <a href="#val-sqr">sqr</a> : int -&gt; t -&gt; t
  val <a href="#val-muli">mulI</a> : t -&gt; t
  val <a href="#val-divi">divI</a> : t -&gt; t
  val <a href="#val-scale">scale</a> : int -&gt; RealBall.t * t -&gt; t
  val <a href="#val-mul2exp">mul2Exp</a> : t * IntInf.int -&gt; t
  val <a href="#val-powint">powInt</a> : int -&gt; t * IntInf.int -&gt; t
  val <a href="#val-abs">abs</a> : int -&gt; t -&gt; RealBall.t
  val <a href="#val-abssq">absSq</a> : int -&gt; t -&gt; RealBall.t
  val <a href="#val-arg">arg</a> : int -&gt; t -&gt; RealBall.t
  val <a href="#val-sqrt">sqrt</a> : int -&gt; t -&gt; t
  val <a href="#val-rsqrt">rsqrt</a> : int -&gt; t -&gt; t
  val <a href="#val-union">union</a> : int -&gt; t * t -&gt; t
  val <a href="#val-intersect">intersect</a> : int -&gt; t * t -&gt; t option
  val <a href="#val-tostring">toString</a> : {<a href="#fld-tostring.digits">digits</a> : int, <a href="#fld-tostring.mode">mode</a> : RealBall.fmt_mode} -&gt; t -&gt; string
  val <a href="#val-toballstring">toBallString</a> : int * t -&gt; string
  val <a href="#val-pretty">pretty</a> : int * t -&gt; Compiler.pretty
  val <a href="#val-refine">refine</a> : {<a href="#fld-refine.initprec">initPrec</a> : int, <a href="#fld-refine.maxprec">maxPrec</a> : int} -&gt; (int -&gt; t) -&gt; (t -&gt; bool) -&gt; t option
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Certified complex rectangular enclosure `re + i * im`.

## Constants and constructors

### <a name="val-zero"></a>`zero`

```sml
val zero : t
```

Exact complex zero `0 + 0i`.

### <a name="val-one"></a>`one`

```sml
val one : t
```

Exact complex one `1 + 0i`.

### <a name="val-i"></a>`i`

```sml
val i : t
```

Exact imaginary unit `0 + 1i`.

### <a name="val-indeterminate"></a>`indeterminate`

```sml
val indeterminate : t
```

Indeterminate complex ball containing all complex values.

### <a name="val-rect"></a>`rect`

```sml
val rect : RealBall.t * RealBall.t -> t
```

`rect (re, im)` constructs the complex ball `re + i * im`.

**Example** `isZero (rect (RealBall.zero, RealBall.zero))`

### <a name="val-fromrealball"></a>`fromRealBall`

```sml
val fromRealBall : RealBall.t -> t
```

`fromRealBall x` embeds real ball `x` as `x + 0i`.

### <a name="val-fromint"></a>`fromInt`

```sml
val fromInt : int -> t
```

`fromInt n` constructs the exact complex integer `n + 0i`.

### <a name="val-fromintinf"></a>`fromIntInf`

```sml
val fromIntInf : IntInf.int -> t
```

`fromIntInf n` constructs the exact complex integer `n + 0i`.

### <a name="val-fromrational"></a>`fromRational`

```sml
val fromRational : int -> Rational.t -> t
```

`fromRational prec q` constructs a certified complex ball enclosing real rational `q`.

### <a name="val-fromrationalpair"></a>`fromRationalPair`

```sml
val fromRationalPair : int -> Rational.t * Rational.t -> t
```

`fromRationalPair prec (re, im)` constructs a certified complex ball enclosing `re + i * im`.

### <a name="val-fromstring"></a>`fromString`

```sml
val fromString : int -> string -> t option
```

`fromString prec s` parses `"a"`, `"bi"`, `"b*i"`, `"a + bi"`, or parenthesized/bracketed ball forms into a complex ball.

## Projections and predicates

### <a name="val-re"></a>`re`

```sml
val re : t -> RealBall.t
```

`re z` returns the real component ball of `z`.

### <a name="val-im"></a>`im`

```sml
val im : t -> RealBall.t
```

`im z` returns the imaginary component ball of `z`.

### <a name="val-conj"></a>`conj`

```sml
val conj : t -> t
```

`conj z` returns the exact complex conjugate `re z - i * im z`.

### <a name="val-neg"></a>`neg`

```sml
val neg : t -> t
```

`neg z` returns the exact additive inverse `-z`.

### <a name="val-isexact"></a>`isExact`

```sml
val isExact : t -> bool
```

`isExact z` returns `true` iff both `re z` and `im z` are exact.

### <a name="val-isfinite"></a>`isFinite`

```sml
val isFinite : t -> bool
```

`isFinite z` returns `true` iff both `re z` and `im z` are finite.

### <a name="val-isreal"></a>`isReal`

```sml
val isReal : t -> bool
```

`isReal z` returns `true` iff `im z` is exact zero.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : t -> bool
```

`isZero z` returns `true` iff both `re z` and `im z` are exact zero.

### <a name="val-containszero"></a>`containsZero`

```sml
val containsZero : t -> bool
```

`containsZero z` returns `true` iff `0` belongs to both `re z` and `im z`.

### <a name="val-contains"></a>`contains`

```sml
val contains : t * t -> bool
```

`contains (outer, inner)` returns `true` iff `inner` is a subset of `outer`.

### <a name="val-overlaps"></a>`overlaps`

```sml
val overlaps : t * t -> bool
```

`overlaps (z, w)` returns `true` iff `z` and `w` share at least one complex point.

### <a name="val-relaccuracybits"></a>`relAccuracyBits`

```sml
val relAccuracyBits : t -> int
```

`relAccuracyBits z` returns certified relative accuracy bits of `z` against `|z|`.

### <a name="val-trim"></a>`trim`

```sml
val trim : t -> t
```

`trim z` trims insignificant trailing midpoint bits of both components while preserving containment.

### <a name="val-adderror"></a>`addError`

```sml
val addError : t * Mag.t -> t
```

`addError (z, err)` widens both `re z` and `im z` radii upward by `err`.

### <a name="val-adderror2exp"></a>`addError2Exp`

```sml
val addError2Exp : t * IntInf.int -> t
```

`addError2Exp (z, e)` widens both `re z` and `im z` radii upward by `2^e`.

## Certified three-valued predicates

### <a name="val-eq"></a>`eq`

```sml
val eq : t * t -> RealBall.tri
```

`eq (z, w)` returns `SurelyTrue` iff both are exact and equal, `SurelyFalse` if disjoint, else `Unknown`.

### <a name="val-ne"></a>`ne`

```sml
val ne : t * t -> RealBall.tri
```

`ne (z, w)` returns `SurelyTrue` if disjoint, `SurelyFalse` if both exact and equal, else `Unknown`.

### <a name="val-provablyne"></a>`provablyNe`

```sml
val provablyNe : t * t -> bool
```

`provablyNe (z, w)` returns `true` iff `z` and `w` are provably distinct.

## Certified arithmetic

### <a name="val-add"></a>`add`

```sml
val add : int -> t * t -> t
```

`add prec (z, w)` computes a certified enclosure of `z + w` at `prec` bits.

### <a name="val-sub"></a>`sub`

```sml
val sub : int -> t * t -> t
```

`sub prec (z, w)` computes a certified enclosure of `z - w` at `prec` bits.

### <a name="val-mul"></a>`mul`

```sml
val mul : int -> t * t -> t
```

`mul prec (z, w)` computes a certified enclosure of `z * w` at `prec` bits.

### <a name="val-divide"></a>`divide`

```sml
val divide : int -> t * t -> t
```

`divide prec (z, w)` computes an overflow-safe certified enclosure of `z / w` ([`indeterminate`](#val-indeterminate) if `0 in w`).

### <a name="val-inv"></a>`inv`

```sml
val inv : int -> t -> t
```

`inv prec z` computes a certified enclosure of `1 / z` ([`indeterminate`](#val-indeterminate) if `0 in z`).

### <a name="val-sqr"></a>`sqr`

```sml
val sqr : int -> t -> t
```

`sqr prec z` computes a certified enclosure of `z^2`.

### <a name="val-muli"></a>`mulI`

```sml
val mulI : t -> t
```

`mulI z` returns the exact product `i * z = (-im z) + i * (re z)`.

### <a name="val-divi"></a>`divI`

```sml
val divI : t -> t
```

`divI z` returns the exact quotient `z / i = (im z) - i * (re z)`.

### <a name="val-scale"></a>`scale`

```sml
val scale : int -> RealBall.t * t -> t
```

`scale prec (s, z)` multiplies both components of `z` by real ball `s`.

### <a name="val-mul2exp"></a>`mul2Exp`

```sml
val mul2Exp : t * IntInf.int -> t
```

`mul2Exp (z, e)` scales both components of `z` exactly by `2^e`.

### <a name="val-powint"></a>`powInt`

```sml
val powInt : int -> t * IntInf.int -> t
```

`powInt prec (z, n)` computes a certified enclosure of `z^n` for any integer `n`.

### <a name="val-abs"></a>`abs`

```sml
val abs : int -> t -> RealBall.t
```

`abs prec z` computes an overflow-safe certified enclosure of `|z| = sqrt (re^2 + im^2)`.

### <a name="val-abssq"></a>`absSq`

```sml
val absSq : int -> t -> RealBall.t
```

`absSq prec z` computes a certified enclosure of `|z|^2 = re^2 + im^2`.

### <a name="val-arg"></a>`arg`

```sml
val arg : int -> t -> RealBall.t
```

`arg prec z` computes the principal argument in `(-pi, pi]`, widening across the cut `(-inf, 0]`.

### <a name="val-sqrt"></a>`sqrt`

```sml
val sqrt : int -> t -> t
```

`sqrt prec z` computes the principal complex square root (`Re >= 0`, cut on `(-inf, 0)`).

### <a name="val-rsqrt"></a>`rsqrt`

```sml
val rsqrt : int -> t -> t
```

`rsqrt prec z` computes the principal reciprocal square root `1 / sqrt z`.

### <a name="val-union"></a>`union`

```sml
val union : int -> t * t -> t
```

`union prec (z, w)` returns the tightest rectangular complex ball enclosing both `z` and `w`.

### <a name="val-intersect"></a>`intersect`

```sml
val intersect : int -> t * t -> t option
```

`intersect prec (z, w)` returns `SOME b` enclosing `z cap w` if they overlap, else `NONE`.

## Formatting and adaptive refinement

### <a name="val-tostring"></a>`toString`

```sml
val toString : {digits : int, mode : RealBall.fmt_mode} -> t -> string
```

`toString {digits, mode} z` formats `z` using `mode` with up to `digits` decimal digits per part.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tostring.digits"></a>`digits` | `int` |  |
| <a name="fld-tostring.mode"></a>`mode` | `RealBall.fmt_mode` |  |

### <a name="val-toballstring"></a>`toBallString`

```sml
val toBallString : int * t -> string
```

`toBallString (digits, z)` formats `z` in rectangular midpoint-radius notation.

### <a name="val-pretty"></a>`pretty`

```sml
val pretty : int * t -> Compiler.pretty
```

`pretty (digits, z)` builds a [`Compiler.pretty`](../../../basis/sig/COMPILER.md#type-pretty) document for REPL display of `z`.

### <a name="val-refine"></a>`refine`

```sml
val refine : {initPrec : int, maxPrec : int} -> (int -> t) -> (t -> bool) -> t option
```

`refine {initPrec, maxPrec} f ok` doubles precision from `initPrec` up to `maxPrec` until `ok (f p)` holds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-refine.initprec"></a>`initPrec` | `int` |  |
| <a name="fld-refine.maxprec"></a>`maxPrec` | `int` |  |

---

<sub>Generated by runedoc from lib/math/realinf/complex\_ball\_sig.sml; do not edit.</sub>

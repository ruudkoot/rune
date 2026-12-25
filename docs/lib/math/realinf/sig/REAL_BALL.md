# signature REAL_BALL

[Arbitrary-precision real and complex numbers](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **REAL_BALL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 81 of 81 entries documented |
| Tests | not listed |
| Source | [lib/math/realinf/real\_ball\_sig.sml](../../../../../lib/math/realinf/real_ball_sig.sml) |

## Synopsis

```sml
signature REAL_BALL
structure RealBall :> REAL_BALL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RealBall`](../str/RealBall.md) |  | [lib/math/realinf/real\_ball.sml](../../../../../lib/math/realinf/real_ball.sml) |

Rigorous real midpoint-radius ball arithmetic `[mid - rad, mid + rad]`,
modeled on Fredrik Johansson's Arb (`arb_t`).

Every operation propagates rounding and input uncertainties upward into
`rad : Mag.t` so the true mathematical value is guaranteed to lie inside the
returned ball.

**Equivalents** FLINT `arb_t`.

## Contents

[Types](#types) &middot;
[Constants and constructors](#constants-and-constructors) &middot;
[Inspection and containment](#inspection-and-containment) &middot;
[Certified three-valued comparisons](#certified-three-valued-comparisons) &middot;
[Certified arithmetic](#certified-arithmetic) &middot;
[Formatting and adaptive precision](#formatting-and-adaptive-precision)

## Interface

<pre>
signature REAL_BALL =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-tri">tri</a> =
      <a href="#con-surelytrue">SurelyTrue</a>
    | <a href="#con-surelyfalse">SurelyFalse</a>
    | <a href="#con-unknown">Unknown</a>
  datatype <a href="#type-fmt_mode">fmt_mode</a> =
      <a href="#con-fmtball">FmtBall</a>
    | <a href="#con-fmtmidpoint">FmtMidpoint</a>
    | <a href="#con-fmtinterval">FmtInterval</a>
  val <a href="#val-zero">zero</a> : t
  val <a href="#val-one">one</a> : t
  val <a href="#val-negone">negOne</a> : t
  val <a href="#val-posinf">posInf</a> : t
  val <a href="#val-neginf">negInf</a> : t
  val <a href="#val-indeterminate">indeterminate</a> : t
  val <a href="#val-fromint">fromInt</a> : int -&gt; t
  val <a href="#val-fromintinf">fromIntInf</a> : IntInf.int -&gt; t
  val <a href="#val-frombigfloat">fromBigFloat</a> : BigFloat.t -&gt; t
  val <a href="#val-fromrealexact">fromRealExact</a> : real -&gt; t
  val <a href="#val-frommidrad">fromMidRad</a> : BigFloat.t * Mag.t -&gt; t
  val <a href="#val-fromrational">fromRational</a> : int -&gt; Rational.t -&gt; t
  val <a href="#val-frominterval">fromInterval</a> : int -&gt; BigFloat.t * BigFloat.t -&gt; t
  val <a href="#val-fromstring">fromString</a> : int -&gt; string -&gt; t option
  val <a href="#val-mid">mid</a> : t -&gt; BigFloat.t
  val <a href="#val-rad">rad</a> : t -&gt; Mag.t
  val <a href="#val-lower">lower</a> : int -&gt; t -&gt; BigFloat.t
  val <a href="#val-upper">upper</a> : int -&gt; t -&gt; BigFloat.t
  val <a href="#val-isexact">isExact</a> : t -&gt; bool
  val <a href="#val-isfinite">isFinite</a> : t -&gt; bool
  val <a href="#val-iszero">isZero</a> : t -&gt; bool
  val <a href="#val-isnonzero">isNonzero</a> : t -&gt; bool
  val <a href="#val-ispositive">isPositive</a> : t -&gt; bool
  val <a href="#val-isnegative">isNegative</a> : t -&gt; bool
  val <a href="#val-isnonnegative">isNonNegative</a> : t -&gt; bool
  val <a href="#val-isnonpositive">isNonPositive</a> : t -&gt; bool
  val <a href="#val-containszero">containsZero</a> : t -&gt; bool
  val <a href="#val-containsint">containsInt</a> : t * IntInf.int -&gt; bool
  val <a href="#val-containsbigfloat">containsBigFloat</a> : t * BigFloat.t -&gt; bool
  val <a href="#val-contains">contains</a> : t * t -&gt; bool
  val <a href="#val-overlaps">overlaps</a> : t * t -&gt; bool
  val <a href="#val-relaccuracybits">relAccuracyBits</a> : t -&gt; int
  val <a href="#val-absaccuracybits">absAccuracyBits</a> : t -&gt; int option
  val <a href="#val-trim">trim</a> : t -&gt; t
  val <a href="#val-adderror">addError</a> : t * Mag.t -&gt; t
  val <a href="#val-adderror2exp">addError2Exp</a> : t * IntInf.int -&gt; t
  val <a href="#val-compare">compare</a> : t * t -&gt; order option
  val <a href="#val-lt">lt</a> : t * t -&gt; tri
  val <a href="#val-le">le</a> : t * t -&gt; tri
  val <a href="#val-gt">gt</a> : t * t -&gt; tri
  val <a href="#val-ge">ge</a> : t * t -&gt; tri
  val <a href="#val-eq">eq</a> : t * t -&gt; tri
  val <a href="#val-ne">ne</a> : t * t -&gt; tri
  val <a href="#val-provablylt">provablyLt</a> : t * t -&gt; bool
  val <a href="#val-provablyle">provablyLe</a> : t * t -&gt; bool
  val <a href="#val-provablygt">provablyGt</a> : t * t -&gt; bool
  val <a href="#val-provablyge">provablyGe</a> : t * t -&gt; bool
  val <a href="#val-provablyne">provablyNe</a> : t * t -&gt; bool
  val <a href="#val-neg">neg</a> : t -&gt; t
  val <a href="#val-abs">abs</a> : t -&gt; t
  val <a href="#val-mul2exp">mul2Exp</a> : t * IntInf.int -&gt; t
  val <a href="#val-add">add</a> : int -&gt; t * t -&gt; t
  val <a href="#val-sub">sub</a> : int -&gt; t * t -&gt; t
  val <a href="#val-mul">mul</a> : int -&gt; t * t -&gt; t
  val <a href="#val-divide">divide</a> : int -&gt; t * t -&gt; t
  val <a href="#val-inv">inv</a> : int -&gt; t -&gt; t
  val <a href="#val-sqr">sqr</a> : int -&gt; t -&gt; t
  val <a href="#val-sqrt">sqrt</a> : int -&gt; t -&gt; t
  val <a href="#val-rsqrt">rsqrt</a> : int -&gt; t -&gt; t
  val <a href="#val-cbrt">cbrt</a> : int -&gt; t -&gt; t
  val <a href="#val-rootn">rootN</a> : int -&gt; int * t -&gt; t
  val <a href="#val-powint">powInt</a> : int -&gt; t * IntInf.int -&gt; t
  val <a href="#val-hypot">hypot</a> : int -&gt; t * t -&gt; t
  val <a href="#val-fma">fma</a> : int -&gt; t * t * t -&gt; t
  val <a href="#val-min">min</a> : int -&gt; t * t -&gt; t
  val <a href="#val-max">max</a> : int -&gt; t * t -&gt; t
  val <a href="#val-union">union</a> : int -&gt; t * t -&gt; t
  val <a href="#val-intersect">intersect</a> : int -&gt; t * t -&gt; t option
  val <a href="#val-floor">floor</a> : t -&gt; IntInf.int option
  val <a href="#val-ceil">ceil</a> : t -&gt; IntInf.int option
  val <a href="#val-trunc">trunc</a> : t -&gt; IntInf.int option
  val <a href="#val-roundint">roundInt</a> : t -&gt; IntInf.int option
  val <a href="#val-toreal">toReal</a> : t -&gt; real
  val <a href="#val-tostring">toString</a> : {<a href="#fld-tostring.digits">digits</a> : int, <a href="#fld-tostring.mode">mode</a> : fmt_mode} -&gt; t -&gt; string
  val <a href="#val-toballstring">toBallString</a> : int * t -&gt; string
  val <a href="#val-tointervalstring">toIntervalString</a> : int * t -&gt; string
  val <a href="#val-pretty">pretty</a> : int * t -&gt; Compiler.pretty
  val <a href="#val-refine">refine</a> : {<a href="#fld-refine.initprec">initPrec</a> : int, <a href="#fld-refine.maxprec">maxPrec</a> : int} -&gt; (int -&gt; t) -&gt; (t -&gt; bool) -&gt; t option
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Certified real enclosure `[mid - rad, mid + rad]`.

### <a name="type-tri"></a>`tri`

```sml
datatype tri =
    SurelyTrue
  | SurelyFalse
  | Unknown
```

Honest three-valued truth value for ball predicates.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-surelytrue"></a>`SurelyTrue` |  | Holds for every real point in the input ball(s). |
| <a name="con-surelyfalse"></a>`SurelyFalse` |  | Fails for every real point in the input ball(s). |
| <a name="con-unknown"></a>`Unknown` |  | Overlapping balls or indeterminate values prevent a proof. |

### <a name="type-fmt_mode"></a>`fmt_mode`

```sml
datatype fmt_mode =
    FmtBall
  | FmtMidpoint
  | FmtInterval
```

Formatting style for [`RealBall.toString`](#val-tostring).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fmtball"></a>`FmtBall` |  | Midpoint-radius notation `[3.14159 +/- 4.2e-6]`. |
| <a name="con-fmtmidpoint"></a>`FmtMidpoint` |  | Certified decimal digits matching the ball accuracy. |
| <a name="con-fmtinterval"></a>`FmtInterval` |  | Lower-upper interval notation `[3.14158, 3.14160]`. |

## Constants and constructors

### <a name="val-zero"></a>`zero`

```sml
val zero : t
```

Exact ball `[0 +/- 0]`.

### <a name="val-one"></a>`one`

```sml
val one : t
```

Exact ball `[1 +/- 0]`.

### <a name="val-negone"></a>`negOne`

```sml
val negOne : t
```

Exact ball `[-1 +/- 0]`.

### <a name="val-posinf"></a>`posInf`

```sml
val posInf : t
```

Exact positive infinity `[+inf +/- 0]`.

### <a name="val-neginf"></a>`negInf`

```sml
val negInf : t
```

Exact negative infinity `[-inf +/- 0]`.

### <a name="val-indeterminate"></a>`indeterminate`

```sml
val indeterminate : t
```

Indeterminate ball `[NaN +/- inf]` containing all extended reals.

### <a name="val-fromint"></a>`fromInt`

```sml
val fromInt : int -> t
```

`fromInt n` constructs the exact ball `[n +/- 0]`.

**Example** `isExact (fromInt 7) andalso isPositive (fromInt 7)`

### <a name="val-fromintinf"></a>`fromIntInf`

```sml
val fromIntInf : IntInf.int -> t
```

`fromIntInf n` constructs the exact ball `[n +/- 0]`.

### <a name="val-frombigfloat"></a>`fromBigFloat`

```sml
val fromBigFloat : BigFloat.t -> t
```

`fromBigFloat x` constructs the exact ball `[x +/- 0]`.

### <a name="val-fromrealexact"></a>`fromRealExact`

```sml
val fromRealExact : real -> t
```

`fromRealExact x` converts IEEE-754 binary64 `x` losslessly to a ball ([`indeterminate`](#val-indeterminate) for `NaN`).

### <a name="val-frommidrad"></a>`fromMidRad`

```sml
val fromMidRad : BigFloat.t * Mag.t -> t
```

`fromMidRad (mid, rad)` constructs `[mid +/- rad]`, returning [`indeterminate`](#val-indeterminate) if `mid` is `NaN`.

### <a name="val-fromrational"></a>`fromRational`

```sml
val fromRational : int -> Rational.t -> t
```

`fromRational prec q` constructs a certified ball enclosing exact rational `q` at `prec` bits.

### <a name="val-frominterval"></a>`fromInterval`

```sml
val fromInterval : int -> BigFloat.t * BigFloat.t -> t
```

`fromInterval prec (lo, hi)` constructs the tightest ball at `prec` bits enclosing `[lo, hi]`.

### <a name="val-fromstring"></a>`fromString`

```sml
val fromString : int -> string -> t option
```

`fromString prec s` parses a decimal literal, `[m +/- r]`, or `(m +/- r)` / UTF-8 plus-minus ball into an enclosing ball.

## Inspection and containment

### <a name="val-mid"></a>`mid`

```sml
val mid : t -> BigFloat.t
```

`mid x` returns the midpoint of `x`.

### <a name="val-rad"></a>`rad`

```sml
val rad : t -> Mag.t
```

`rad x` returns the error radius of `x`.

### <a name="val-lower"></a>`lower`

```sml
val lower : int -> t -> BigFloat.t
```

`lower prec x` returns a [`BigFloat.t`](../sig/BIG_FLOAT.md#type-t) lower bound `<= mid x - rad x` rounded downward.

### <a name="val-upper"></a>`upper`

```sml
val upper : int -> t -> BigFloat.t
```

`upper prec x` returns a [`BigFloat.t`](../sig/BIG_FLOAT.md#type-t) upper bound `>= mid x + rad x` rounded upward.

### <a name="val-isexact"></a>`isExact`

```sml
val isExact : t -> bool
```

`isExact x` returns `true` iff `rad x` is zero and `mid x` is not `NaN`.

### <a name="val-isfinite"></a>`isFinite`

```sml
val isFinite : t -> bool
```

`isFinite x` returns `true` iff `mid x` and `rad x` are both finite.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : t -> bool
```

`isZero x` returns `true` iff `x` is the exact zero ball `[0 +/- 0]`.

### <a name="val-isnonzero"></a>`isNonzero`

```sml
val isNonzero : t -> bool
```

`isNonzero x` returns `true` iff `0` is strictly outside `x`.

### <a name="val-ispositive"></a>`isPositive`

```sml
val isPositive : t -> bool
```

`isPositive x` returns `true` iff every point of `x` is strictly positive.

### <a name="val-isnegative"></a>`isNegative`

```sml
val isNegative : t -> bool
```

`isNegative x` returns `true` iff every point of `x` is strictly negative.

### <a name="val-isnonnegative"></a>`isNonNegative`

```sml
val isNonNegative : t -> bool
```

`isNonNegative x` returns `true` iff every point of `x` is `>= 0`.

### <a name="val-isnonpositive"></a>`isNonPositive`

```sml
val isNonPositive : t -> bool
```

`isNonPositive x` returns `true` iff every point of `x` is `<= 0`.

### <a name="val-containszero"></a>`containsZero`

```sml
val containsZero : t -> bool
```

`containsZero x` returns `true` iff `0` belongs to `x`.

### <a name="val-containsint"></a>`containsInt`

```sml
val containsInt : t * IntInf.int -> bool
```

`containsInt (x, n)` returns `true` iff integer `n` belongs to `x`.

### <a name="val-containsbigfloat"></a>`containsBigFloat`

```sml
val containsBigFloat : t * BigFloat.t -> bool
```

`containsBigFloat (x, a)` returns `true` iff exact dyadic `a` belongs to `x`.

### <a name="val-contains"></a>`contains`

```sml
val contains : t * t -> bool
```

`contains (outer, inner)` returns `true` iff every point of `inner` belongs to `outer`.

### <a name="val-overlaps"></a>`overlaps`

```sml
val overlaps : t * t -> bool
```

`overlaps (x, y)` returns `true` iff `x` and `y` share at least one point.

### <a name="val-relaccuracybits"></a>`relAccuracyBits`

```sml
val relAccuracyBits : t -> int
```

`relAccuracyBits x` returns certified relative accuracy bits (`~maxInt` if `0` is contained, exact large if exact).

### <a name="val-absaccuracybits"></a>`absAccuracyBits`

```sml
val absAccuracyBits : t -> int option
```

`absAccuracyBits x` returns certified absolute accuracy `-ceil (log2 (rad x))` if `rad x > 0`.

### <a name="val-trim"></a>`trim`

```sml
val trim : t -> t
```

`trim x` strips trailing midpoint bits well below `rad x` while preserving strict containment.

### <a name="val-adderror"></a>`addError`

```sml
val addError : t * Mag.t -> t
```

`addError (x, err)` widens `rad x` upward by `err`.

### <a name="val-adderror2exp"></a>`addError2Exp`

```sml
val addError2Exp : t * IntInf.int -> t
```

`addError2Exp (x, e)` widens `rad x` upward by `2^e`.

## Certified three-valued comparisons

### <a name="val-compare"></a>`compare`

```sml
val compare : t * t -> order option
```

`compare (x, y)` returns `SOME ord` if every pair `(a, b) in x * y` has order [`ord`](../../../basis/sig/CHAR.md#val-ord), else `NONE`.

### <a name="val-lt"></a>`lt`

```sml
val lt : t * t -> tri
```

`lt (x, y)` returns [`SurelyTrue`](#con-surelytrue) if `x < y`, [`SurelyFalse`](#con-surelyfalse) if `x >= y`, else [`Unknown`](#con-unknown).

### <a name="val-le"></a>`le`

```sml
val le : t * t -> tri
```

`le (x, y)` returns [`SurelyTrue`](#con-surelytrue) if `x <= y`, [`SurelyFalse`](#con-surelyfalse) if `x > y`, else [`Unknown`](#con-unknown).

### <a name="val-gt"></a>`gt`

```sml
val gt : t * t -> tri
```

`gt (x, y)` returns [`SurelyTrue`](#con-surelytrue) if `x > y`, [`SurelyFalse`](#con-surelyfalse) if `x <= y`, else [`Unknown`](#con-unknown).

### <a name="val-ge"></a>`ge`

```sml
val ge : t * t -> tri
```

`ge (x, y)` returns [`SurelyTrue`](#con-surelytrue) if `x >= y`, [`SurelyFalse`](#con-surelyfalse) if `x < y`, else [`Unknown`](#con-unknown).

### <a name="val-eq"></a>`eq`

```sml
val eq : t * t -> tri
```

`eq (x, y)` returns [`SurelyTrue`](#con-surelytrue) iff both are exact and equal, [`SurelyFalse`](#con-surelyfalse) if disjoint, else [`Unknown`](#con-unknown).

### <a name="val-ne"></a>`ne`

```sml
val ne : t * t -> tri
```

`ne (x, y)` returns [`SurelyTrue`](#con-surelytrue) if disjoint, [`SurelyFalse`](#con-surelyfalse) if both exact and equal, else [`Unknown`](#con-unknown).

### <a name="val-provablylt"></a>`provablyLt`

```sml
val provablyLt : t * t -> bool
```

`provablyLt (x, y)` returns `true` iff `lt (x, y) = SurelyTrue`.

### <a name="val-provablyle"></a>`provablyLe`

```sml
val provablyLe : t * t -> bool
```

`provablyLe (x, y)` returns `true` iff `le (x, y) = SurelyTrue`.

### <a name="val-provablygt"></a>`provablyGt`

```sml
val provablyGt : t * t -> bool
```

`provablyGt (x, y)` returns `true` iff `gt (x, y) = SurelyTrue`.

### <a name="val-provablyge"></a>`provablyGe`

```sml
val provablyGe : t * t -> bool
```

`provablyGe (x, y)` returns `true` iff `ge (x, y) = SurelyTrue`.

### <a name="val-provablyne"></a>`provablyNe`

```sml
val provablyNe : t * t -> bool
```

`provablyNe (x, y)` returns `true` iff `ne (x, y) = SurelyTrue`.

## Certified arithmetic

### <a name="val-neg"></a>`neg`

```sml
val neg : t -> t
```

`neg x` returns the exact negated ball `[-mid +/- rad]`.

### <a name="val-abs"></a>`abs`

```sml
val abs : t -> t
```

`abs x` returns a tight ball enclosing `{|a| : a in x}`.

### <a name="val-mul2exp"></a>`mul2Exp`

```sml
val mul2Exp : t * IntInf.int -> t
```

`mul2Exp (x, e)` scales both midpoint and radius by `2^e`.

### <a name="val-add"></a>`add`

```sml
val add : int -> t * t -> t
```

`add prec (x, y)` computes a certified enclosure of `x + y` at `prec` bits.

### <a name="val-sub"></a>`sub`

```sml
val sub : int -> t * t -> t
```

`sub prec (x, y)` computes a certified enclosure of `x - y` at `prec` bits.

### <a name="val-mul"></a>`mul`

```sml
val mul : int -> t * t -> t
```

`mul prec (x, y)` computes a certified enclosure of `x * y` at `prec` bits.

### <a name="val-divide"></a>`divide`

```sml
val divide : int -> t * t -> t
```

`divide prec (x, y)` computes a certified enclosure of `x / y` ([`indeterminate`](#val-indeterminate) if `0 in y`).

### <a name="val-inv"></a>`inv`

```sml
val inv : int -> t -> t
```

`inv prec x` computes a certified enclosure of `1 / x` ([`indeterminate`](#val-indeterminate) if `0 in x`).

### <a name="val-sqr"></a>`sqr`

```sml
val sqr : int -> t -> t
```

`sqr prec x` computes a tight certified enclosure of `x^2` (always non-negative when finite).

### <a name="val-sqrt"></a>`sqrt`

```sml
val sqrt : int -> t -> t
```

`sqrt prec x` computes a certified enclosure of `sqrt x` ([`indeterminate`](#val-indeterminate) if `x` contains negatives).

### <a name="val-rsqrt"></a>`rsqrt`

```sml
val rsqrt : int -> t -> t
```

`rsqrt prec x` computes a certified enclosure of `1 / sqrt x`.

### <a name="val-cbrt"></a>`cbrt`

```sml
val cbrt : int -> t -> t
```

`cbrt prec x` computes a certified enclosure of the real cube root `x^(1/3)`.

### <a name="val-rootn"></a>`rootN`

```sml
val rootN : int -> int * t -> t
```

`rootN prec (n, x)` computes a certified enclosure of the real `n`\-th root (`n >= 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1`.

### <a name="val-powint"></a>`powInt`

```sml
val powInt : int -> t * IntInf.int -> t
```

`powInt prec (x, n)` computes a certified enclosure of `x^n` for any integer `n`.

### <a name="val-hypot"></a>`hypot`

```sml
val hypot : int -> t * t -> t
```

`hypot prec (x, y)` computes an overflow-safe certified enclosure of `sqrt (x^2 + y^2)`.

### <a name="val-fma"></a>`fma`

```sml
val fma : int -> t * t * t -> t
```

`fma prec (a, b, c)` computes a certified enclosure of `a * b + c`.

### <a name="val-min"></a>`min`

```sml
val min : int -> t * t -> t
```

`min prec (x, y)` computes a certified enclosure of `{min (a, b) : a in x, b in y}`.

### <a name="val-max"></a>`max`

```sml
val max : int -> t * t -> t
```

`max prec (x, y)` computes a certified enclosure of `{max (a, b) : a in x, b in y}`.

### <a name="val-union"></a>`union`

```sml
val union : int -> t * t -> t
```

`union prec (x, y)` returns the smallest ball at `prec` bits containing both `x` and `y`.

### <a name="val-intersect"></a>`intersect`

```sml
val intersect : int -> t * t -> t option
```

`intersect prec (x, y)` returns `SOME b` enclosing `x cap y` if they overlap, else `NONE`.

### <a name="val-floor"></a>`floor`

```sml
val floor : t -> IntInf.int option
```

`floor x` returns `SOME n` if every point of `x` has the same floor `n`, else `NONE`.

### <a name="val-ceil"></a>`ceil`

```sml
val ceil : t -> IntInf.int option
```

`ceil x` returns `SOME n` if every point of `x` has the same ceiling `n`, else `NONE`.

### <a name="val-trunc"></a>`trunc`

```sml
val trunc : t -> IntInf.int option
```

`trunc x` returns `SOME n` if every point of `x` truncates to `n`, else `NONE`.

### <a name="val-roundint"></a>`roundInt`

```sml
val roundInt : t -> IntInf.int option
```

`roundInt x` returns `SOME n` if every point of `x` rounds to integer `n` (ties to even), else `NONE`.

### <a name="val-toreal"></a>`toReal`

```sml
val toReal : t -> real
```

`toReal x` converts the midpoint of `x` to IEEE-754 binary64 (nearest-even).

## Formatting and adaptive precision

### <a name="val-tostring"></a>`toString`

```sml
val toString : {digits : int, mode : fmt_mode} -> t -> string
```

`toString {digits, mode} x` formats `x` using `mode` with up to `digits` decimal digits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tostring.digits"></a>`digits` | `int` |  |
| <a name="fld-tostring.mode"></a>`mode` | `fmt_mode` |  |

### <a name="val-toballstring"></a>`toBallString`

```sml
val toBallString : int * t -> string
```

`toBallString (digits, x)` formats `x` as `[mid +/- rad]` with `digits` midpoint digits.

### <a name="val-tointervalstring"></a>`toIntervalString`

```sml
val toIntervalString : int * t -> string
```

`toIntervalString (digits, x)` formats `x` as `[lo, hi]` rounded outward to `digits` digits.

### <a name="val-pretty"></a>`pretty`

```sml
val pretty : int * t -> Compiler.pretty
```

`pretty (digits, x)` builds a [`Compiler.pretty`](../../../basis/sig/COMPILER.md#type-pretty) document for REPL display of `x`.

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

<sub>Generated by runedoc from lib/math/realinf/real\_ball\_sig.sml; do not edit.</sub>

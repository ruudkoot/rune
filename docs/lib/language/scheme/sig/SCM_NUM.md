# signature SCM_NUM

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **SCM_NUM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 114 of 114 entries documented |
| Tests | not listed |
| Source | [lib/language/scheme/runtime/scm\_num\_sig.sml](../../../../../lib/language/scheme/runtime/scm_num_sig.sml) |

## Synopsis

```sml
signature SCM_NUM
structure ScmNum :> SCM_NUM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ScmNum`](../str/ScmNum.md) |  | [lib/language/scheme/runtime/scm\_num.sml](../../../../../lib/language/scheme/runtime/scm_num.sml) |

Full Scheme exact/inexact numeric tower, division operators, exact
rationalize, R6RS/C99 Annex G complex branch cuts with `-0.0` preservation,
shortest float formatting, numeric parsing, and fixnum/flonum/bitwise
primitives (docs/plans/language/scheme.md, M7).

## Contents

[Predicates](#predicates) &middot;
[Arithmetic and comparisons](#arithmetic-and-comparisons) &middot;
[Division, rounding, and exact-integer-sqrt](#division-rounding-and-exact-integer-sqrt) &middot;
[Exactness and complex parts](#exactness-and-complex-parts) &middot;
[Elementary functions and branch cuts](#elementary-functions-and-branch-cuts) &middot;
[Conversions to and from strings](#conversions-to-and-from-strings) &middot;
[R6RS Fixnum, Flonum, and Bitwise helpers](#r6rs-fixnum-flonum-and-bitwise-helpers)

## Interface

<pre>
signature SCM_NUM =
sig
  datatype 'a <a href="#type-num_res">num_res</a> =
      <a href="#con-numok">NumOk</a> of 'a
    | <a href="#con-numerr">NumErr</a> of string * string
  val <a href="#val-isnumber">isNumber</a> : ScmVal.scm_val -&gt; bool
  val <a href="#val-iscomplex">isComplex</a> : ScmVal.scm_val -&gt; bool
  val <a href="#val-isreal">isReal</a> : ScmVal.scm_val -&gt; bool
  val <a href="#val-isrational">isRational</a> : ScmVal.scm_val -&gt; bool
  val <a href="#val-isinteger">isInteger</a> : ScmVal.scm_val -&gt; bool
  val <a href="#val-isrealvalued">isRealValued</a> : ScmVal.scm_val -&gt; bool
  val <a href="#val-isrationalvalued">isRationalValued</a> : ScmVal.scm_val -&gt; bool
  val <a href="#val-isintegervalued">isIntegerValued</a> : ScmVal.scm_val -&gt; bool
  val <a href="#val-isexact">isExact</a> : ScmVal.scm_val -&gt; bool num_res
  val <a href="#val-isinexact">isInexact</a> : ScmVal.scm_val -&gt; bool num_res
  val <a href="#val-isexactinteger">isExactInteger</a> : ScmVal.scm_val -&gt; bool
  val <a href="#val-isfixnum">isFixnum</a> : ScmVal.scm_val -&gt; bool
  val <a href="#val-isfinite">isFinite</a> : ScmVal.scm_val -&gt; bool num_res
  val <a href="#val-isinfinite">isInfinite</a> : ScmVal.scm_val -&gt; bool num_res
  val <a href="#val-isnan">isNan</a> : ScmVal.scm_val -&gt; bool num_res
  val <a href="#val-iszero">isZero</a> : ScmVal.scm_val -&gt; bool num_res
  val <a href="#val-ispositive">isPositive</a> : ScmVal.scm_val -&gt; bool num_res
  val <a href="#val-isnegative">isNegative</a> : ScmVal.scm_val -&gt; bool num_res
  val <a href="#val-iseven">isEven</a> : ScmVal.scm_val -&gt; bool num_res
  val <a href="#val-isodd">isOdd</a> : ScmVal.scm_val -&gt; bool num_res
  val <a href="#val-add">add</a> : ScmVal.scm_val list -&gt; ScmVal.scm_val num_res
  val <a href="#val-sub">sub</a> : ScmVal.scm_val list -&gt; ScmVal.scm_val num_res
  val <a href="#val-mul">mul</a> : ScmVal.scm_val list -&gt; ScmVal.scm_val num_res
  val <a href="#val-div">div</a> : ScmVal.scm_val list -&gt; ScmVal.scm_val num_res
  val <a href="#val-abs">abs</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-square">square</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-min">min</a> : ScmVal.scm_val list -&gt; ScmVal.scm_val num_res
  val <a href="#val-max">max</a> : ScmVal.scm_val list -&gt; ScmVal.scm_val num_res
  val <a href="#val-gcd">gcd</a> : ScmVal.scm_val list -&gt; ScmVal.scm_val num_res
  val <a href="#val-lcm">lcm</a> : ScmVal.scm_val list -&gt; ScmVal.scm_val num_res
  val <a href="#val-expt">expt</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-numeq">numEq</a> : ScmVal.scm_val list -&gt; bool num_res
  val <a href="#val-numlt">numLt</a> : ScmVal.scm_val list -&gt; bool num_res
  val <a href="#val-numgt">numGt</a> : ScmVal.scm_val list -&gt; bool num_res
  val <a href="#val-numle">numLe</a> : ScmVal.scm_val list -&gt; bool num_res
  val <a href="#val-numge">numGe</a> : ScmVal.scm_val list -&gt; bool num_res
  val <a href="#val-comparereal">compareReal</a> : ScmVal.real_num * ScmVal.real_num -&gt; order option
  val <a href="#val-quotient">quotient</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-remainder">remainder</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-modulo">modulo</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-divandmod">divAndMod</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; (ScmVal.scm_val * ScmVal.scm_val) num_res
  val <a href="#val-div0andmod0">div0AndMod0</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; (ScmVal.scm_val * ScmVal.scm_val) num_res
  val <a href="#val-floordiv">floorDiv</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; (ScmVal.scm_val * ScmVal.scm_val) num_res
  val <a href="#val-truncatediv">truncateDiv</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; (ScmVal.scm_val * ScmVal.scm_val) num_res
  val <a href="#val-exactintegersqrt">exactIntegerSqrt</a> : ScmVal.scm_val -&gt; (ScmVal.scm_val * ScmVal.scm_val) num_res
  val <a href="#val-numerator">numerator</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-denominator">denominator</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-floor">floor</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-ceiling">ceiling</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-truncate">truncate</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-round">round</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-rationalize">rationalize</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-toexact">toExact</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-toinexact">toInexact</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-makerectangular">makeRectangular</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-makepolar">makePolar</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-realpart">realPart</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-imagpart">imagPart</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-magnitude">magnitude</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-angle">angle</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-exp">exp</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-log">log</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-logbase">logBase</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-sqrt">sqrt</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-sin">sin</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-cos">cos</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-tan">tan</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-asin">asin</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-acos">acos</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-atan1">atan1</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-atan2">atan2</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-formatfloat">formatFloat</a> : real -&gt; string
  val <a href="#val-numbertostring">numberToString</a> : ScmVal.scm_val * int -&gt; string num_res
  val <a href="#val-stringtonumber">stringToNumber</a> : string * int -&gt; ScmVal.scm_val option
  val <a href="#val-fxadd">fxAdd</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-fxsub">fxSub</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-fxmul">fxMul</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-fxdiv">fxDiv</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-fxmod">fxMod</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-fxdiv0">fxDiv0</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-fxmod0">fxMod0</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-fxnot">fxNot</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-fxand">fxAnd</a> : ScmVal.scm_val list -&gt; ScmVal.scm_val num_res
  val <a href="#val-fxior">fxIor</a> : ScmVal.scm_val list -&gt; ScmVal.scm_val num_res
  val <a href="#val-fxxor">fxXor</a> : ScmVal.scm_val list -&gt; ScmVal.scm_val num_res
  val <a href="#val-fxif">fxIf</a> : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-fxbitcount">fxBitCount</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-fxlength">fxLength</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-fxfirstbitset">fxFirstBitSet</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-fxbitsetp">fxBitSetP</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-fxcopybit">fxCopyBit</a> : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-fxbitfield">fxBitField</a> : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-fxcopybitfield">fxCopyBitField</a> : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-fxarithmeticshift">fxArithmeticShift</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-fxarithmeticshiftleft">fxArithmeticShiftLeft</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-fxarithmeticshiftright">fxArithmeticShiftRight</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-fxrotatebitfield">fxRotateBitField</a> : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-fxreversebitfield">fxReverseBitField</a> : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-bitwisenot">bitwiseNot</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-bitwiseand">bitwiseAnd</a> : ScmVal.scm_val list -&gt; ScmVal.scm_val num_res
  val <a href="#val-bitwiseior">bitwiseIor</a> : ScmVal.scm_val list -&gt; ScmVal.scm_val num_res
  val <a href="#val-bitwisexor">bitwiseXor</a> : ScmVal.scm_val list -&gt; ScmVal.scm_val num_res
  val <a href="#val-bitwiseif">bitwiseIf</a> : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-bitwisebitcount">bitwiseBitCount</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-bitwiselength">bitwiseLength</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-bitwisefirstbitset">bitwiseFirstBitSet</a> : ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-bitwisebitsetp">bitwiseBitSetP</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-bitwisecopybit">bitwiseCopyBit</a> : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-bitwisebitfield">bitwiseBitField</a> : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-bitwisecopybitfield">bitwiseCopyBitField</a> : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-bitwisearithmeticshift">bitwiseArithmeticShift</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-bitwiserotatebitfield">bitwiseRotateBitField</a> : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
  val <a href="#val-bitwisereversebitfield">bitwiseReverseBitField</a> : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val num_res
end
</pre>

### <a name="type-num_res"></a>`num_res`

```sml
datatype 'a num_res =
    NumOk of 'a
  | NumErr of string * string
```

Result of a numeric operation: either a computed value or `(errTag, message)`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-numok"></a>`NumOk` | `'a` |  |
| <a name="con-numerr"></a>`NumErr` | `string * string` |  |

## Predicates

### <a name="val-isnumber"></a>`isNumber`

```sml
val isNumber : ScmVal.scm_val -> bool
```

`isNumber v` tests whether `v` is a Scheme number.

### <a name="val-iscomplex"></a>`isComplex`

```sml
val isComplex : ScmVal.scm_val -> bool
```

`isComplex v` tests whether `v` satisfies Scheme `complex?`.

### <a name="val-isreal"></a>`isReal`

```sml
val isReal : ScmVal.scm_val -> bool
```

`isReal v` tests whether `v` satisfies Scheme `real?`.

### <a name="val-isrational"></a>`isRational`

```sml
val isRational : ScmVal.scm_val -> bool
```

`isRational v` tests whether `v` satisfies Scheme `rational?`.

### <a name="val-isinteger"></a>`isInteger`

```sml
val isInteger : ScmVal.scm_val -> bool
```

`isInteger v` tests whether `v` satisfies Scheme `integer?`.

### <a name="val-isrealvalued"></a>`isRealValued`

```sml
val isRealValued : ScmVal.scm_val -> bool
```

`isRealValued v` tests whether `v` satisfies R6RS `real-valued?`.

### <a name="val-isrationalvalued"></a>`isRationalValued`

```sml
val isRationalValued : ScmVal.scm_val -> bool
```

`isRationalValued v` tests whether `v` satisfies R6RS `rational-valued?`.

### <a name="val-isintegervalued"></a>`isIntegerValued`

```sml
val isIntegerValued : ScmVal.scm_val -> bool
```

`isIntegerValued v` tests whether `v` satisfies R6RS `integer-valued?`.

### <a name="val-isexact"></a>`isExact`

```sml
val isExact : ScmVal.scm_val -> bool num_res
```

`isExact v` tests whether number `v` is exact.

### <a name="val-isinexact"></a>`isInexact`

```sml
val isInexact : ScmVal.scm_val -> bool num_res
```

`isInexact v` tests whether number `v` is inexact.

### <a name="val-isexactinteger"></a>`isExactInteger`

```sml
val isExactInteger : ScmVal.scm_val -> bool
```

`isExactInteger v` tests whether `v` is an exact integer (`Fix` or `Big`).

### <a name="val-isfixnum"></a>`isFixnum`

```sml
val isFixnum : ScmVal.scm_val -> bool
```

`isFixnum v` tests whether `v` is a Scheme fixnum (`Fix`).

### <a name="val-isfinite"></a>`isFinite`

```sml
val isFinite : ScmVal.scm_val -> bool num_res
```

`isFinite v` tests whether real or complex number `v` has finite components.

### <a name="val-isinfinite"></a>`isInfinite`

```sml
val isInfinite : ScmVal.scm_val -> bool num_res
```

`isInfinite v` tests whether `v` has an infinite component.

### <a name="val-isnan"></a>`isNan`

```sml
val isNan : ScmVal.scm_val -> bool num_res
```

`isNan v` tests whether `v` has a NaN component.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : ScmVal.scm_val -> bool num_res
```

`isZero v` tests whether `v` is numerically equal to zero.

### <a name="val-ispositive"></a>`isPositive`

```sml
val isPositive : ScmVal.scm_val -> bool num_res
```

`isPositive v` tests whether real number `v` is strictly greater than zero.

### <a name="val-isnegative"></a>`isNegative`

```sml
val isNegative : ScmVal.scm_val -> bool num_res
```

`isNegative v` tests whether real number `v` is strictly less than zero.

### <a name="val-iseven"></a>`isEven`

```sml
val isEven : ScmVal.scm_val -> bool num_res
```

`isEven v` tests whether integer `v` is even.

### <a name="val-isodd"></a>`isOdd`

```sml
val isOdd : ScmVal.scm_val -> bool num_res
```

`isOdd v` tests whether integer `v` is odd.

## Arithmetic and comparisons

### <a name="val-add"></a>`add`

```sml
val add : ScmVal.scm_val list -> ScmVal.scm_val num_res
```

`add xs` returns the Scheme sum of `xs`.

### <a name="val-sub"></a>`sub`

```sml
val sub : ScmVal.scm_val list -> ScmVal.scm_val num_res
```

`sub xs` negates a singleton list or subtracts subsequent elements in `xs`.

### <a name="val-mul"></a>`mul`

```sml
val mul : ScmVal.scm_val list -> ScmVal.scm_val num_res
```

`mul xs` returns the Scheme product of `xs`.

### <a name="val-div"></a>`div`

```sml
val div : ScmVal.scm_val list -> ScmVal.scm_val num_res
```

`op div xs` computes the reciprocal of a singleton or divides elements of `xs`.

### <a name="val-abs"></a>`abs`

```sml
val abs : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`abs v` returns the absolute value of real number `v`.

### <a name="val-square"></a>`square`

```sml
val square : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`square v` returns `v * v`.

### <a name="val-min"></a>`min`

```sml
val min : ScmVal.scm_val list -> ScmVal.scm_val num_res
```

`min xs` returns the minimum of real numbers `xs` (inexact if any is inexact).

### <a name="val-max"></a>`max`

```sml
val max : ScmVal.scm_val list -> ScmVal.scm_val num_res
```

`max xs` returns the maximum of real numbers `xs` (inexact if any is inexact).

### <a name="val-gcd"></a>`gcd`

```sml
val gcd : ScmVal.scm_val list -> ScmVal.scm_val num_res
```

`gcd xs` returns the greatest common divisor of integers `xs`.

### <a name="val-lcm"></a>`lcm`

```sml
val lcm : ScmVal.scm_val list -> ScmVal.scm_val num_res
```

`lcm xs` returns the least common multiple of integers `xs`.

### <a name="val-expt"></a>`expt`

```sml
val expt : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`expt (b, e)` computes `b` raised to the power `e`.

### <a name="val-numeq"></a>`numEq`

```sml
val numEq : ScmVal.scm_val list -> bool num_res
```

`numEq xs` tests numeric equality across all elements of `xs`.

### <a name="val-numlt"></a>`numLt`

```sml
val numLt : ScmVal.scm_val list -> bool num_res
```

`numLt xs` tests strictly increasing order across real numbers `xs`.

### <a name="val-numgt"></a>`numGt`

```sml
val numGt : ScmVal.scm_val list -> bool num_res
```

`numGt xs` tests strictly decreasing order across real numbers `xs`.

### <a name="val-numle"></a>`numLe`

```sml
val numLe : ScmVal.scm_val list -> bool num_res
```

`numLe xs` tests non-decreasing order across real numbers `xs`.

### <a name="val-numge"></a>`numGe`

```sml
val numGe : ScmVal.scm_val list -> bool num_res
```

`numGe xs` tests non-increasing order across real numbers `xs`.

### <a name="val-comparereal"></a>`compareReal`

```sml
val compareReal : ScmVal.real_num * ScmVal.real_num -> order option
```

`compareReal (a, b)` orders two finite real parts or returns `NONE` on NaN.

## Division, rounding, and exact-integer-sqrt

### <a name="val-quotient"></a>`quotient`

```sml
val quotient : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`quotient (n, m)` computes truncating integer quotient `truncate(n / m)`.

### <a name="val-remainder"></a>`remainder`

```sml
val remainder : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`remainder (n, m)` computes truncating remainder matching [`quotient`](#val-quotient).

### <a name="val-modulo"></a>`modulo`

```sml
val modulo : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`modulo (n, m)` computes floor remainder matching the sign of `m`.

### <a name="val-divandmod"></a>`divAndMod`

```sml
val divAndMod : ScmVal.scm_val * ScmVal.scm_val -> (ScmVal.scm_val * ScmVal.scm_val) num_res
```

`divAndMod (x, y)` computes R6RS Euclidean `(div, mod)` with `0 <= mod < |y|`.

### <a name="val-div0andmod0"></a>`div0AndMod0`

```sml
val div0AndMod0 : ScmVal.scm_val * ScmVal.scm_val -> (ScmVal.scm_val * ScmVal.scm_val) num_res
```

`div0AndMod0 (x, y)` computes R6RS centered `(div0, mod0)`.

### <a name="val-floordiv"></a>`floorDiv`

```sml
val floorDiv : ScmVal.scm_val * ScmVal.scm_val -> (ScmVal.scm_val * ScmVal.scm_val) num_res
```

`floorDiv (n, m)` computes R7RS `(floor-quotient, floor-remainder)`.

### <a name="val-truncatediv"></a>`truncateDiv`

```sml
val truncateDiv : ScmVal.scm_val * ScmVal.scm_val -> (ScmVal.scm_val * ScmVal.scm_val) num_res
```

`truncateDiv (n, m)` computes R7RS `(truncate-quotient, truncate-remainder)`.

### <a name="val-exactintegersqrt"></a>`exactIntegerSqrt`

```sml
val exactIntegerSqrt : ScmVal.scm_val -> (ScmVal.scm_val * ScmVal.scm_val) num_res
```

`exactIntegerSqrt k` returns `(s, k - s * s)` for non-negative exact integer `k`.

### <a name="val-numerator"></a>`numerator`

```sml
val numerator : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`numerator x` returns the reduced numerator of rational `x`.

### <a name="val-denominator"></a>`denominator`

```sml
val denominator : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`denominator x` returns the reduced positive denominator of rational `x`.

### <a name="val-floor"></a>`floor`

```sml
val floor : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`floor x` rounds real `x` toward negative infinity.

### <a name="val-ceiling"></a>`ceiling`

```sml
val ceiling : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`ceiling x` rounds real `x` toward positive infinity.

### <a name="val-truncate"></a>`truncate`

```sml
val truncate : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`truncate x` rounds real `x` toward zero.

### <a name="val-round"></a>`round`

```sml
val round : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`round x` rounds real `x` to nearest integer, breaking ties to even.

### <a name="val-rationalize"></a>`rationalize`

```sml
val rationalize : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`rationalize (x, tol)` finds the simplest rational within `tol` of `x`.

## Exactness and complex parts

### <a name="val-toexact"></a>`toExact`

```sml
val toExact : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`toExact z` converts `z` to an exact number representation.

### <a name="val-toinexact"></a>`toInexact`

```sml
val toInexact : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`toInexact z` converts `z` to an inexact floating representation.

### <a name="val-makerectangular"></a>`makeRectangular`

```sml
val makeRectangular : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`makeRectangular (re, im)` constructs complex number `re + im*i`.

### <a name="val-makepolar"></a>`makePolar`

```sml
val makePolar : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`makePolar (r, theta)` constructs complex number `r * exp(i * theta)`.

### <a name="val-realpart"></a>`realPart`

```sml
val realPart : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`realPart z` extracts the real part of number `z`.

### <a name="val-imagpart"></a>`imagPart`

```sml
val imagPart : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`imagPart z` extracts the imaginary part of number `z`.

### <a name="val-magnitude"></a>`magnitude`

```sml
val magnitude : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`magnitude z` computes the Euclidean magnitude `|z|`.

### <a name="val-angle"></a>`angle`

```sml
val angle : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`angle z` computes the principal phase angle of `z` in `(-pi, pi]`.

## Elementary functions and branch cuts

### <a name="val-exp"></a>`exp`

```sml
val exp : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`exp z` computes the complex exponential `e^z`.

### <a name="val-log"></a>`log`

```sml
val log : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`log z` computes the principal complex natural logarithm of `z`.

### <a name="val-logbase"></a>`logBase`

```sml
val logBase : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`logBase (z, base)` computes `log z / log base`.

### <a name="val-sqrt"></a>`sqrt`

```sml
val sqrt : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`sqrt z` computes the principal square root of `z`.

### <a name="val-sin"></a>`sin`

```sml
val sin : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`sin z` computes the circular sine of `z`.

### <a name="val-cos"></a>`cos`

```sml
val cos : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`cos z` computes the circular cosine of `z`.

### <a name="val-tan"></a>`tan`

```sml
val tan : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`tan z` computes the circular tangent of `z`.

### <a name="val-asin"></a>`asin`

```sml
val asin : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`asin z` computes the principal inverse sine with R6RS/C99 branch cuts.

### <a name="val-acos"></a>`acos`

```sml
val acos : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`acos z` computes the principal inverse cosine with R6RS/C99 branch cuts.

### <a name="val-atan1"></a>`atan1`

```sml
val atan1 : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`atan1 z` computes the principal single-argument inverse tangent of `z`.

### <a name="val-atan2"></a>`atan2`

```sml
val atan2 : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`atan2 (y, x)` computes the two-argument real arctangent `atan(y / x)`.

## Conversions to and from strings

### <a name="val-formatfloat"></a>`formatFloat`

```sml
val formatFloat : real -> string
```

`formatFloat r` formats IEEE float `r` using shortest decimal representation.

### <a name="val-numbertostring"></a>`numberToString`

```sml
val numberToString : ScmVal.scm_val * int -> string num_res
```

`numberToString (z, radix)` formats `z` in base `radix` (2, 8, 10, or 16).

### <a name="val-stringtonumber"></a>`stringToNumber`

```sml
val stringToNumber : string * int -> ScmVal.scm_val option
```

`stringToNumber (s, radix)` parses Scheme numeric literal `s` in base `radix`.

## R6RS Fixnum, Flonum, and Bitwise helpers

### <a name="val-fxadd"></a>`fxAdd`

```sml
val fxAdd : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`fxAdd (a, b)` adds fixnums `a` and `b`, checking fixnum range.

### <a name="val-fxsub"></a>`fxSub`

```sml
val fxSub : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`fxSub (a, b)` subtracts fixnum `b` from `a`, checking fixnum range.

### <a name="val-fxmul"></a>`fxMul`

```sml
val fxMul : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`fxMul (a, b)` multiplies fixnums `a` and `b`, checking fixnum range.

### <a name="val-fxdiv"></a>`fxDiv`

```sml
val fxDiv : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`fxDiv (a, b)` computes fixnum Euclidean quotient of `a` by `b`.

### <a name="val-fxmod"></a>`fxMod`

```sml
val fxMod : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`fxMod (a, b)` computes fixnum Euclidean remainder matching [`fxDiv`](#val-fxdiv).

### <a name="val-fxdiv0"></a>`fxDiv0`

```sml
val fxDiv0 : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`fxDiv0 (a, b)` computes fixnum centered quotient `fxdiv0`.

### <a name="val-fxmod0"></a>`fxMod0`

```sml
val fxMod0 : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`fxMod0 (a, b)` computes fixnum centered remainder `fxmod0`.

### <a name="val-fxnot"></a>`fxNot`

```sml
val fxNot : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`fxNot v` computes bitwise two's-complement negation of fixnum `v`.

### <a name="val-fxand"></a>`fxAnd`

```sml
val fxAnd : ScmVal.scm_val list -> ScmVal.scm_val num_res
```

`fxAnd xs` computes bitwise AND of fixnums `xs`.

### <a name="val-fxior"></a>`fxIor`

```sml
val fxIor : ScmVal.scm_val list -> ScmVal.scm_val num_res
```

`fxIor xs` computes bitwise inclusive OR of fixnums `xs`.

### <a name="val-fxxor"></a>`fxXor`

```sml
val fxXor : ScmVal.scm_val list -> ScmVal.scm_val num_res
```

`fxXor xs` computes bitwise exclusive OR of fixnums `xs`.

### <a name="val-fxif"></a>`fxIf`

```sml
val fxIf : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`fxIf (a, b, c)` computes bitwise `(a & b) | ((~a) & c)` on fixnums.

### <a name="val-fxbitcount"></a>`fxBitCount`

```sml
val fxBitCount : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`fxBitCount v` counts 1 bits for `v >= 0` or `~v` count negated for `v < 0`.

### <a name="val-fxlength"></a>`fxLength`

```sml
val fxLength : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`fxLength v` returns the minimum two's-complement bit width of fixnum `v`.

### <a name="val-fxfirstbitset"></a>`fxFirstBitSet`

```sml
val fxFirstBitSet : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`fxFirstBitSet v` returns the lowest set bit index of `v`, or `-1` for `0`.

### <a name="val-fxbitsetp"></a>`fxBitSetP`

```sml
val fxBitSetP : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`fxBitSetP (a, b)` tests bit `b` of fixnum `a` (with sign extension).

### <a name="val-fxcopybit"></a>`fxCopyBit`

```sml
val fxCopyBit : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`fxCopyBit (a, b, c)` replaces bit `b` of fixnum `a` with bit `c`.

### <a name="val-fxbitfield"></a>`fxBitField`

```sml
val fxBitField : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`fxBitField (a, b, c)` extracts bit field `[b, c)` from fixnum `a`.

### <a name="val-fxcopybitfield"></a>`fxCopyBitField`

```sml
val fxCopyBitField : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`fxCopyBitField (a, s, e, from)` replaces bit field `[s, e)` in `a` from `from`.

### <a name="val-fxarithmeticshift"></a>`fxArithmeticShift`

```sml
val fxArithmeticShift : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`fxArithmeticShift (a, b)` shifts fixnum `a` left (`b >= 0`) or right (`b < 0`).

### <a name="val-fxarithmeticshiftleft"></a>`fxArithmeticShiftLeft`

```sml
val fxArithmeticShiftLeft : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`fxArithmeticShiftLeft (a, b)` shifts fixnum `a` left by `b` bits.

### <a name="val-fxarithmeticshiftright"></a>`fxArithmeticShiftRight`

```sml
val fxArithmeticShiftRight : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`fxArithmeticShiftRight (a, b)` arithmetically shifts fixnum `a` right by `b`.

### <a name="val-fxrotatebitfield"></a>`fxRotateBitField`

```sml
val fxRotateBitField : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`fxRotateBitField (a, s, e, c)` left-rotates field `[s, e)` of fixnum `a` by `c`.

### <a name="val-fxreversebitfield"></a>`fxReverseBitField`

```sml
val fxReverseBitField : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`fxReverseBitField (a, s, e)` reverses bit order in `[s, e)` of fixnum `a`.

### <a name="val-bitwisenot"></a>`bitwiseNot`

```sml
val bitwiseNot : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`bitwiseNot v` computes bitwise negation of exact integer `v`.

### <a name="val-bitwiseand"></a>`bitwiseAnd`

```sml
val bitwiseAnd : ScmVal.scm_val list -> ScmVal.scm_val num_res
```

`bitwiseAnd xs` computes bitwise AND over exact integers `xs`.

### <a name="val-bitwiseior"></a>`bitwiseIor`

```sml
val bitwiseIor : ScmVal.scm_val list -> ScmVal.scm_val num_res
```

`bitwiseIor xs` computes bitwise inclusive OR over exact integers `xs`.

### <a name="val-bitwisexor"></a>`bitwiseXor`

```sml
val bitwiseXor : ScmVal.scm_val list -> ScmVal.scm_val num_res
```

`bitwiseXor xs` computes bitwise exclusive OR over exact integers `xs`.

### <a name="val-bitwiseif"></a>`bitwiseIf`

```sml
val bitwiseIf : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`bitwiseIf (a, b, c)` computes bitwise `(a & b) | ((~a) & c)` on exact integers.

### <a name="val-bitwisebitcount"></a>`bitwiseBitCount`

```sml
val bitwiseBitCount : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`bitwiseBitCount v` counts 1 bits for `v >= 0` or `-(bit-count (~v) + 1)` for `v < 0`.

### <a name="val-bitwiselength"></a>`bitwiseLength`

```sml
val bitwiseLength : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`bitwiseLength v` returns the two's-complement bit length of exact integer `v`.

### <a name="val-bitwisefirstbitset"></a>`bitwiseFirstBitSet`

```sml
val bitwiseFirstBitSet : ScmVal.scm_val -> ScmVal.scm_val num_res
```

`bitwiseFirstBitSet v` returns the index of the lowest 1 bit of `v`, or `-1`.

### <a name="val-bitwisebitsetp"></a>`bitwiseBitSetP`

```sml
val bitwiseBitSetP : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`bitwiseBitSetP (a, b)` tests bit `b` of exact integer `a`.

### <a name="val-bitwisecopybit"></a>`bitwiseCopyBit`

```sml
val bitwiseCopyBit : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`bitwiseCopyBit (a, b, c)` replaces bit `b` of exact integer `a` with `c`.

### <a name="val-bitwisebitfield"></a>`bitwiseBitField`

```sml
val bitwiseBitField : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`bitwiseBitField (a, b, c)` extracts bit field `[b, c)` of exact integer `a`.

### <a name="val-bitwisecopybitfield"></a>`bitwiseCopyBitField`

```sml
val bitwiseCopyBitField : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`bitwiseCopyBitField (a, s, e, from)` replaces bit field `[s, e)` in `a` from `from`.

### <a name="val-bitwisearithmeticshift"></a>`bitwiseArithmeticShift`

```sml
val bitwiseArithmeticShift : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`bitwiseArithmeticShift (a, b)` arithmetically shifts exact integer `a` by `b`.

### <a name="val-bitwiserotatebitfield"></a>`bitwiseRotateBitField`

```sml
val bitwiseRotateBitField : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`bitwiseRotateBitField (a, s, e, c)` left-rotates field `[s, e)` of `a` by `c`.

### <a name="val-bitwisereversebitfield"></a>`bitwiseReverseBitField`

```sml
val bitwiseReverseBitField : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
```

`bitwiseReverseBitField (a, s, e)` reverses bit order in `[s, e)` of `a`.

---

<sub>Generated by runedoc from lib/language/scheme/runtime/scm\_num\_sig.sml; do not edit.</sub>

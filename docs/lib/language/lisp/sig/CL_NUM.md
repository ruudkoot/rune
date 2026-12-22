# signature CL_NUM

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **CL_NUM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 108 of 108 entries documented |
| Tests | not listed |
| Source | [lib/language/lisp/runtime/cl\_num\_sig.sml](../../../../../lib/language/lisp/runtime/cl_num_sig.sml) |

## Synopsis

```sml
signature CL_NUM
structure ClNum :> CL_NUM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ClNum`](../str/ClNum.md) | Full ANSI Common Lisp Chapter 12 numeric tower ([`CL_NUM`](CL_NUM.md)). | [lib/language/lisp/runtime/cl\_num.sml](../../../../../lib/language/lisp/runtime/cl_num.sml) |

Full ANSI Common Lisp Chapter 12 numeric tower: 63-bit fixnums with bignum
promotion, canonical ratios, 2-format IEEE floats (`SINGLE-FLOAT` binary32 and
`DOUBLE-FLOAT` binary64), [`Complex`](../../../math/float/str/Complex.md) with CLHS section 12.1.5.3 branch cuts, rounding,
bitwise/byte ops, float inspection, and [`random`](#val-random)
(docs/plans/language/lisp.md, D9, D20, M7).

## Contents

[Numeric predicates](#numeric-predicates) &middot;
[Arithmetic, contagion, and comparisons](#arithmetic-contagion-and-comparisons) &middot;
[Division, rounding, and exact rational/complex constructors](#division-rounding-and-exact-rationalcomplex-constructors) &middot;
[Transcendentals &amp; CLHS section 12.1.5.3 branch cuts](#transcendentals--clhs-section-12153-branch-cuts) &middot;
[Bitwise, byte-specifier, float-inspection, and random ops](#bitwise-byte-specifier-float-inspection-and-random-ops)

## Interface

<pre>
signature CL_NUM =
sig
  datatype <a href="#type-num_err">num_err</a> =
      <a href="#con-errtype">ErrType</a>
    | <a href="#con-errtypeof">ErrTypeOf</a> of ClVal.cl_val * string
    | <a href="#con-errdivzero">ErrDivZero</a>
    | <a href="#con-errdomain">ErrDomain</a>
    | <a href="#con-erroverflow">ErrOverflow</a>
    | <a href="#con-errprogram">ErrProgram</a>
  datatype 'a <a href="#type-num_res">num_res</a> =
      <a href="#con-numok">NumOk</a> of 'a
    | <a href="#con-numerr">NumErr</a> of num_err * string
  val <a href="#val-isnumber">isNumber</a> : ClVal.cl_val -&gt; bool
  val <a href="#val-isreal">isReal</a> : ClVal.cl_val -&gt; bool
  val <a href="#val-isrational">isRational</a> : ClVal.cl_val -&gt; bool
  val <a href="#val-isinteger">isInteger</a> : ClVal.cl_val -&gt; bool
  val <a href="#val-isfixnum">isFixnum</a> : ClVal.cl_val -&gt; bool
  val <a href="#val-isbignum">isBignum</a> : ClVal.cl_val -&gt; bool
  val <a href="#val-isratio">isRatio</a> : ClVal.cl_val -&gt; bool
  val <a href="#val-isfloat">isFloat</a> : ClVal.cl_val -&gt; bool
  val <a href="#val-issinglefloat">isSingleFloat</a> : ClVal.cl_val -&gt; bool
  val <a href="#val-isdoublefloat">isDoubleFloat</a> : ClVal.cl_val -&gt; bool
  val <a href="#val-iscomplex">isComplex</a> : ClVal.cl_val -&gt; bool
  val <a href="#val-zerop">zerop</a> : ClVal.cl_val -&gt; bool num_res
  val <a href="#val-plusp">plusp</a> : ClVal.cl_val -&gt; bool num_res
  val <a href="#val-minusp">minusp</a> : ClVal.cl_val -&gt; bool num_res
  val <a href="#val-evenp">evenp</a> : ClVal.cl_val -&gt; bool num_res
  val <a href="#val-oddp">oddp</a> : ClVal.cl_val -&gt; bool num_res
  val <a href="#val-add">add</a> : ClVal.cl_val list -&gt; ClVal.cl_val num_res
  val <a href="#val-sub">sub</a> : ClVal.cl_val list -&gt; ClVal.cl_val num_res
  val <a href="#val-mul">mul</a> : ClVal.cl_val list -&gt; ClVal.cl_val num_res
  val <a href="#val-divnums">divNums</a> : ClVal.cl_val list -&gt; ClVal.cl_val num_res
  val <a href="#val-abs">abs</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-signum">signum</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-conjugate">conjugate</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-phase">phase</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-cis">cis</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-min">min</a> : ClVal.cl_val list -&gt; ClVal.cl_val num_res
  val <a href="#val-max">max</a> : ClVal.cl_val list -&gt; ClVal.cl_val num_res
  val <a href="#val-numeq">numEq</a> : ClVal.cl_val list -&gt; bool num_res
  val <a href="#val-numneq">numNeq</a> : ClVal.cl_val list -&gt; bool num_res
  val <a href="#val-numlt">numLt</a> : ClVal.cl_val list -&gt; bool num_res
  val <a href="#val-numgt">numGt</a> : ClVal.cl_val list -&gt; bool num_res
  val <a href="#val-numle">numLe</a> : ClVal.cl_val list -&gt; bool num_res
  val <a href="#val-numge">numGe</a> : ClVal.cl_val list -&gt; bool num_res
  val <a href="#val-comparereal">compareReal</a> : ClVal.cl_real * ClVal.cl_real -&gt; order option
  val <a href="#val-floor">floor</a> : ClVal.cl_val * ClVal.cl_val -&gt; (ClVal.cl_val * ClVal.cl_val) num_res
  val <a href="#val-ceiling">ceiling</a> : ClVal.cl_val * ClVal.cl_val -&gt; (ClVal.cl_val * ClVal.cl_val) num_res
  val <a href="#val-truncate">truncate</a> : ClVal.cl_val * ClVal.cl_val -&gt; (ClVal.cl_val * ClVal.cl_val) num_res
  val <a href="#val-round">round</a> : ClVal.cl_val * ClVal.cl_val -&gt; (ClVal.cl_val * ClVal.cl_val) num_res
  val <a href="#val-ffloor">ffloor</a> : ClVal.cl_val * ClVal.cl_val -&gt; (ClVal.cl_val * ClVal.cl_val) num_res
  val <a href="#val-fceiling">fceiling</a> : ClVal.cl_val * ClVal.cl_val -&gt; (ClVal.cl_val * ClVal.cl_val) num_res
  val <a href="#val-ftruncate">ftruncate</a> : ClVal.cl_val * ClVal.cl_val -&gt; (ClVal.cl_val * ClVal.cl_val) num_res
  val <a href="#val-fround">fround</a> : ClVal.cl_val * ClVal.cl_val -&gt; (ClVal.cl_val * ClVal.cl_val) num_res
  val <a href="#val-modop">modOp</a> : ClVal.cl_val * ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-remop">remOp</a> : ClVal.cl_val * ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-gcd">gcd</a> : ClVal.cl_val list -&gt; ClVal.cl_val num_res
  val <a href="#val-lcm">lcm</a> : ClVal.cl_val list -&gt; ClVal.cl_val num_res
  val <a href="#val-isqrt">isqrt</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-numerator">numerator</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-denominator">denominator</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-rational">rational</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-rationalize">rationalize</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-realpart">realpart</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-imagpart">imagpart</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-complex">complex</a> : ClVal.cl_val * ClVal.cl_val option -&gt; ClVal.cl_val num_res
  val <a href="#val-floatconv">floatConv</a> : ClVal.cl_val * ClVal.cl_val option -&gt; ClVal.cl_val num_res
  val <a href="#val-exp">exp</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-expt">expt</a> : ClVal.cl_val * ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-ln">ln</a> : ClVal.cl_val * ClVal.cl_val option -&gt; ClVal.cl_val num_res
  val <a href="#val-sqrt">sqrt</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-sin">sin</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-cos">cos</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-tan">tan</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-asin">asin</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-acos">acos</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-atan1">atan1</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-atan2">atan2</a> : ClVal.cl_val * ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-sinh">sinh</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-cosh">cosh</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-tanh">tanh</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-asinh">asinh</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-acosh">acosh</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-atanh">atanh</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-boole">boole</a> : int * ClVal.cl_val * ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-ash">ash</a> : ClVal.cl_val * ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-logand">logand</a> : ClVal.cl_val list -&gt; ClVal.cl_val num_res
  val <a href="#val-logior">logior</a> : ClVal.cl_val list -&gt; ClVal.cl_val num_res
  val <a href="#val-logxor">logxor</a> : ClVal.cl_val list -&gt; ClVal.cl_val num_res
  val <a href="#val-logeqv">logeqv</a> : ClVal.cl_val list -&gt; ClVal.cl_val num_res
  val <a href="#val-lognand">lognand</a> : ClVal.cl_val * ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-lognor">lognor</a> : ClVal.cl_val * ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-logandc1">logandc1</a> : ClVal.cl_val * ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-logandc2">logandc2</a> : ClVal.cl_val * ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-logorc1">logorc1</a> : ClVal.cl_val * ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-logorc2">logorc2</a> : ClVal.cl_val * ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-lognot">lognot</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-logtest">logtest</a> : ClVal.cl_val * ClVal.cl_val -&gt; bool num_res
  val <a href="#val-logbitp">logbitp</a> : ClVal.cl_val * ClVal.cl_val -&gt; bool num_res
  val <a href="#val-logcount">logcount</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-integerlength">integerLength</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-ldb">ldb</a> : int * int * ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-ldbtest">ldbTest</a> : int * int * ClVal.cl_val -&gt; bool num_res
  val <a href="#val-maskfield">maskField</a> : int * int * ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-dpb">dpb</a> : ClVal.cl_val * int * int * ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-depositfield">depositField</a> : ClVal.cl_val * int * int * ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-decodefloat">decodeFloat</a> : ClVal.cl_val -&gt; (ClVal.cl_val * ClVal.cl_val * ClVal.cl_val) num_res
  val <a href="#val-integerdecodefloat">integerDecodeFloat</a> : ClVal.cl_val -&gt; (ClVal.cl_val * ClVal.cl_val * ClVal.cl_val) num_res
  val <a href="#val-scalefloat">scaleFloat</a> : ClVal.cl_val * ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-floatradix">floatRadix</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-floatsign">floatSign</a> : ClVal.cl_val * ClVal.cl_val option -&gt; ClVal.cl_val num_res
  val <a href="#val-floatdigits">floatDigits</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-floatprecision">floatPrecision</a> : ClVal.cl_val -&gt; ClVal.cl_val num_res
  val <a href="#val-defaultrandomstate">defaultRandomState</a> : ClVal.cl_val
  val <a href="#val-makerandomstate">makeRandomState</a> : ClVal.cl_val option -&gt; ClVal.cl_val num_res
  val <a href="#val-random">random</a> : ClVal.cl_val * ClVal.cl_val option -&gt; ClVal.cl_val num_res
  val <a href="#val-formatreal">formatReal</a> : bool * real -&gt; string
  val <a href="#val-floatshortestdigits">floatShortestDigits</a> : bool * real -&gt; string * int
end
</pre>

### <a name="type-num_err"></a>`num_err`

```sml
datatype num_err =
    ErrType
  | ErrTypeOf of ClVal.cl_val * string
  | ErrDivZero
  | ErrDomain
  | ErrOverflow
  | ErrProgram
```

Error classification for numeric operations.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-errtype"></a>`ErrType` |  | argument is not of the expected numeric subtype |
| <a name="con-errtypeof"></a>`ErrTypeOf` | `ClVal.cl_val * string` | offending datum and expected CL type specifier |
| <a name="con-errdivzero"></a>`ErrDivZero` |  | division by zero |
| <a name="con-errdomain"></a>`ErrDomain` |  | mathematical domain error |
| <a name="con-erroverflow"></a>`ErrOverflow` |  | floating-point or range overflow |
| <a name="con-errprogram"></a>`ErrProgram` |  | wrong argument count or invalid specifier |

### <a name="type-num_res"></a>`num_res`

```sml
datatype 'a num_res =
    NumOk of 'a
  | NumErr of num_err * string
```

Result of a fallible numeric operation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-numok"></a>`NumOk` | `'a` | successful result |
| <a name="con-numerr"></a>`NumErr` | `num_err * string` | error classification and diagnostic message |

## Numeric predicates

### <a name="val-isnumber"></a>`isNumber`

```sml
val isNumber : ClVal.cl_val -> bool
```

`isNumber v` returns `true` iff `v` is any Common Lisp number.

### <a name="val-isreal"></a>`isReal`

```sml
val isReal : ClVal.cl_val -> bool
```

`isReal v` returns `true` iff `v` is a non-complex Common Lisp real number.

### <a name="val-isrational"></a>`isRational`

```sml
val isRational : ClVal.cl_val -> bool
```

`isRational v` returns `true` iff `v` is an integer or ratio.

### <a name="val-isinteger"></a>`isInteger`

```sml
val isInteger : ClVal.cl_val -> bool
```

`isInteger v` returns `true` iff `v` is a `Fixnum` or `Bignum`.

### <a name="val-isfixnum"></a>`isFixnum`

```sml
val isFixnum : ClVal.cl_val -> bool
```

`isFixnum v` returns `true` iff `v` is a 63-bit immediate `Fixnum`.

### <a name="val-isbignum"></a>`isBignum`

```sml
val isBignum : ClVal.cl_val -> bool
```

`isBignum v` returns `true` iff `v` is a `Bignum`.

### <a name="val-isratio"></a>`isRatio`

```sml
val isRatio : ClVal.cl_val -> bool
```

`isRatio v` returns `true` iff `v` is a `Rat`.

### <a name="val-isfloat"></a>`isFloat`

```sml
val isFloat : ClVal.cl_val -> bool
```

`isFloat v` returns `true` iff `v` is `SFloat` or `DFloat`.

### <a name="val-issinglefloat"></a>`isSingleFloat`

```sml
val isSingleFloat : ClVal.cl_val -> bool
```

`isSingleFloat v` returns `true` iff `v` is `SFloat`.

### <a name="val-isdoublefloat"></a>`isDoubleFloat`

```sml
val isDoubleFloat : ClVal.cl_val -> bool
```

`isDoubleFloat v` returns `true` iff `v` is `DFloat`.

### <a name="val-iscomplex"></a>`isComplex`

```sml
val isComplex : ClVal.cl_val -> bool
```

`isComplex v` returns `true` iff `v` is [`Complex`](../../../math/float/str/Complex.md).

### <a name="val-zerop"></a>`zerop`

```sml
val zerop : ClVal.cl_val -> bool num_res
```

`zerop v` returns `true` iff number `v` is numerically zero.

### <a name="val-plusp"></a>`plusp`

```sml
val plusp : ClVal.cl_val -> bool num_res
```

`plusp v` returns `true` iff real number `v` is strictly positive.

### <a name="val-minusp"></a>`minusp`

```sml
val minusp : ClVal.cl_val -> bool num_res
```

`minusp v` returns `true` iff real number `v` is strictly negative.

### <a name="val-evenp"></a>`evenp`

```sml
val evenp : ClVal.cl_val -> bool num_res
```

`evenp v` returns `true` iff integer `v` is even.

### <a name="val-oddp"></a>`oddp`

```sml
val oddp : ClVal.cl_val -> bool num_res
```

`oddp v` returns `true` iff integer `v` is odd.

## Arithmetic, contagion, and comparisons

### <a name="val-add"></a>`add`

```sml
val add : ClVal.cl_val list -> ClVal.cl_val num_res
```

`add xs` returns the Common Lisp sum of `xs` (`0` for `[]`).

### <a name="val-sub"></a>`sub`

```sml
val sub : ClVal.cl_val list -> ClVal.cl_val num_res
```

`sub xs` negates a singleton or subtracts remaining elements in `xs`.

### <a name="val-mul"></a>`mul`

```sml
val mul : ClVal.cl_val list -> ClVal.cl_val num_res
```

`mul xs` returns the Common Lisp product of `xs` (`1` for `[]`).

### <a name="val-divnums"></a>`divNums`

```sml
val divNums : ClVal.cl_val list -> ClVal.cl_val num_res
```

`divNums xs` computes the reciprocal of a singleton or divides `xs` left-to-right.

### <a name="val-abs"></a>`abs`

```sml
val abs : ClVal.cl_val -> ClVal.cl_val num_res
```

`abs v` computes the magnitude `|v|` of any number `v`.

### <a name="val-signum"></a>`signum`

```sml
val signum : ClVal.cl_val -> ClVal.cl_val num_res
```

`signum v` returns `-1`/`0`/`1` (or unit vector for non-zero complex `v`).

### <a name="val-conjugate"></a>`conjugate`

```sml
val conjugate : ClVal.cl_val -> ClVal.cl_val num_res
```

`conjugate v` returns the complex conjugate of `v`.

### <a name="val-phase"></a>`phase`

```sml
val phase : ClVal.cl_val -> ClVal.cl_val num_res
```

`phase v` returns the principal phase angle of `v` in `(-pi, pi]`.

### <a name="val-cis"></a>`cis`

```sml
val cis : ClVal.cl_val -> ClVal.cl_val num_res
```

`cis radians` computes `cos(radians) + i * sin(radians)` for real `radians`.

### <a name="val-min"></a>`min`

```sml
val min : ClVal.cl_val list -> ClVal.cl_val num_res
```

`min xs` returns the minimum of non-empty real list `xs` with float contagion.

### <a name="val-max"></a>`max`

```sml
val max : ClVal.cl_val list -> ClVal.cl_val num_res
```

`max xs` returns the maximum of non-empty real list `xs` with float contagion.

### <a name="val-numeq"></a>`numEq`

```sml
val numEq : ClVal.cl_val list -> bool num_res
```

`numEq xs` tests ANSI `=` across numbers `xs`.

### <a name="val-numneq"></a>`numNeq`

```sml
val numNeq : ClVal.cl_val list -> bool num_res
```

`numNeq xs` tests ANSI `/=` (all pairwise unequal) across numbers `xs`.

### <a name="val-numlt"></a>`numLt`

```sml
val numLt : ClVal.cl_val list -> bool num_res
```

`numLt xs` tests strictly increasing `<` across real numbers `xs`.

### <a name="val-numgt"></a>`numGt`

```sml
val numGt : ClVal.cl_val list -> bool num_res
```

`numGt xs` tests strictly decreasing `>` across real numbers `xs`.

### <a name="val-numle"></a>`numLe`

```sml
val numLe : ClVal.cl_val list -> bool num_res
```

`numLe xs` tests non-decreasing `<=` across real numbers `xs`.

### <a name="val-numge"></a>`numGe`

```sml
val numGe : ClVal.cl_val list -> bool num_res
```

`numGe xs` tests non-increasing `>=` across real numbers `xs`.

### <a name="val-comparereal"></a>`compareReal`

```sml
val compareReal : ClVal.cl_real * ClVal.cl_real -> order option
```

`compareReal (a, b)` compares two real values, returning `NONE` if either is NaN.

## Division, rounding, and exact rational/complex constructors

### <a name="val-floor"></a>`floor`

```sml
val floor : ClVal.cl_val * ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val) num_res
```

`floor (n, d)` returns `(quotient, remainder)` rounding toward negative infinity.

### <a name="val-ceiling"></a>`ceiling`

```sml
val ceiling : ClVal.cl_val * ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val) num_res
```

`ceiling (n, d)` returns `(quotient, remainder)` rounding toward positive infinity.

### <a name="val-truncate"></a>`truncate`

```sml
val truncate : ClVal.cl_val * ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val) num_res
```

`truncate (n, d)` returns `(quotient, remainder)` rounding toward zero.

### <a name="val-round"></a>`round`

```sml
val round : ClVal.cl_val * ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val) num_res
```

`round (n, d)` returns `(quotient, remainder)` rounding to nearest integer, ties to even.

### <a name="val-ffloor"></a>`ffloor`

```sml
val ffloor : ClVal.cl_val * ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val) num_res
```

`ffloor (n, d)` returns float quotient and remainder rounding toward negative infinity.

### <a name="val-fceiling"></a>`fceiling`

```sml
val fceiling : ClVal.cl_val * ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val) num_res
```

`fceiling (n, d)` returns float quotient and remainder rounding toward positive infinity.

### <a name="val-ftruncate"></a>`ftruncate`

```sml
val ftruncate : ClVal.cl_val * ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val) num_res
```

`ftruncate (n, d)` returns float quotient and remainder rounding toward zero.

### <a name="val-fround"></a>`fround`

```sml
val fround : ClVal.cl_val * ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val) num_res
```

`fround (n, d)` returns float quotient and remainder rounding to nearest, ties to even.

### <a name="val-modop"></a>`modOp`

```sml
val modOp : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res
```

`modOp (n, d)` returns the floor remainder of `n / d`.

### <a name="val-remop"></a>`remOp`

```sml
val remOp : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res
```

`remOp (n, d)` returns the truncating remainder of `n / d`.

### <a name="val-gcd"></a>`gcd`

```sml
val gcd : ClVal.cl_val list -> ClVal.cl_val num_res
```

`gcd xs` returns the non-negative greatest common divisor of integers `xs`.

### <a name="val-lcm"></a>`lcm`

```sml
val lcm : ClVal.cl_val list -> ClVal.cl_val num_res
```

`lcm xs` returns the non-negative least common multiple of integers `xs`.

### <a name="val-isqrt"></a>`isqrt`

```sml
val isqrt : ClVal.cl_val -> ClVal.cl_val num_res
```

`isqrt n` returns the integer floor square root of non-negative integer `n`.

### <a name="val-numerator"></a>`numerator`

```sml
val numerator : ClVal.cl_val -> ClVal.cl_val num_res
```

`numerator q` returns the reduced numerator of rational `q`.

### <a name="val-denominator"></a>`denominator`

```sml
val denominator : ClVal.cl_val -> ClVal.cl_val num_res
```

`denominator q` returns the positive reduced denominator of rational `q`.

### <a name="val-rational"></a>`rational`

```sml
val rational : ClVal.cl_val -> ClVal.cl_val num_res
```

`rational x` converts real `x` to its exact rational representation.

### <a name="val-rationalize"></a>`rationalize`

```sml
val rationalize : ClVal.cl_val -> ClVal.cl_val num_res
```

`rationalize x` returns the simplest rational within float precision of `x`.

### <a name="val-realpart"></a>`realpart`

```sml
val realpart : ClVal.cl_val -> ClVal.cl_val num_res
```

`realpart z` returns the real part of number `z`.

### <a name="val-imagpart"></a>`imagpart`

```sml
val imagpart : ClVal.cl_val -> ClVal.cl_val num_res
```

`imagpart z` returns the imaginary part of number `z`.

### <a name="val-complex"></a>`complex`

```sml
val complex : ClVal.cl_val * ClVal.cl_val option -> ClVal.cl_val num_res
```

`complex (re, imOpt)` constructs a canonical complex or real number per CLHS.

### <a name="val-floatconv"></a>`floatConv`

```sml
val floatConv : ClVal.cl_val * ClVal.cl_val option -> ClVal.cl_val num_res
```

`floatConv (x, protoOpt)` converts real `x` to `SFloat` or the float format of `protoOpt`.

## Transcendentals &amp; CLHS section 12.1.5.3 branch cuts

### <a name="val-exp"></a>`exp`

```sml
val exp : ClVal.cl_val -> ClVal.cl_val num_res
```

`exp z` computes `e^z` preserving single/double float contagion.

### <a name="val-expt"></a>`expt`

```sml
val expt : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res
```

`expt (b, e)` computes `b^e` with exact rational/integer power preservation.

### <a name="val-ln"></a>`ln`

```sml
val ln : ClVal.cl_val * ClVal.cl_val option -> ClVal.cl_val num_res
```

`ln (z, baseOpt)` computes natural logarithm or logarithm in `baseOpt`.

### <a name="val-sqrt"></a>`sqrt`

```sml
val sqrt : ClVal.cl_val -> ClVal.cl_val num_res
```

`sqrt z` computes the principal square root of `z` per CLHS section 12.1.5.3.

### <a name="val-sin"></a>`sin`

```sml
val sin : ClVal.cl_val -> ClVal.cl_val num_res
```

`sin z` computes circular sine of `z`.

### <a name="val-cos"></a>`cos`

```sml
val cos : ClVal.cl_val -> ClVal.cl_val num_res
```

`cos z` computes circular cosine of `z`.

### <a name="val-tan"></a>`tan`

```sml
val tan : ClVal.cl_val -> ClVal.cl_val num_res
```

`tan z` computes circular tangent of `z`.

### <a name="val-asin"></a>`asin`

```sml
val asin : ClVal.cl_val -> ClVal.cl_val num_res
```

`asin z` computes principal inverse sine per CLHS section 12.1.5.3 branch cuts.

### <a name="val-acos"></a>`acos`

```sml
val acos : ClVal.cl_val -> ClVal.cl_val num_res
```

`acos z` computes principal inverse cosine per CLHS section 12.1.5.3 branch cuts.

### <a name="val-atan1"></a>`atan1`

```sml
val atan1 : ClVal.cl_val -> ClVal.cl_val num_res
```

`atan1 z` computes single-argument inverse tangent per CLHS section 12.1.5.3.

### <a name="val-atan2"></a>`atan2`

```sml
val atan2 : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res
```

`atan2 (y, x)` computes two-argument real arctangent `atan(y / x)`.

### <a name="val-sinh"></a>`sinh`

```sml
val sinh : ClVal.cl_val -> ClVal.cl_val num_res
```

`sinh z` computes hyperbolic sine of `z`.

### <a name="val-cosh"></a>`cosh`

```sml
val cosh : ClVal.cl_val -> ClVal.cl_val num_res
```

`cosh z` computes hyperbolic cosine of `z`.

### <a name="val-tanh"></a>`tanh`

```sml
val tanh : ClVal.cl_val -> ClVal.cl_val num_res
```

`tanh z` computes hyperbolic tangent of `z`.

### <a name="val-asinh"></a>`asinh`

```sml
val asinh : ClVal.cl_val -> ClVal.cl_val num_res
```

`asinh z` computes inverse hyperbolic sine per CLHS section 12.1.5.3 branch cuts.

### <a name="val-acosh"></a>`acosh`

```sml
val acosh : ClVal.cl_val -> ClVal.cl_val num_res
```

`acosh z` computes inverse hyperbolic cosine per CLHS section 12.1.5.3 branch cuts.

### <a name="val-atanh"></a>`atanh`

```sml
val atanh : ClVal.cl_val -> ClVal.cl_val num_res
```

`atanh z` computes inverse hyperbolic tangent per CLHS section 12.1.5.3 branch cuts.

## Bitwise, byte-specifier, float-inspection, and random ops

### <a name="val-boole"></a>`boole`

```sml
val boole : int * ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res
```

`boole (opCode, a, b)` evaluates one of the 16 CL `BOOLE-*` bitwise operations `0..15`.

### <a name="val-ash"></a>`ash`

```sml
val ash : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res
```

`ash (n, count)` shifts exact integer `n` left by `count` (or arithmetic right when negative).

### <a name="val-logand"></a>`logand`

```sml
val logand : ClVal.cl_val list -> ClVal.cl_val num_res
```

`logand xs` computes bitwise AND of integers `xs` (`-1` for `[]`).

### <a name="val-logior"></a>`logior`

```sml
val logior : ClVal.cl_val list -> ClVal.cl_val num_res
```

`logior xs` computes bitwise inclusive OR of integers `xs` (`0` for `[]`).

### <a name="val-logxor"></a>`logxor`

```sml
val logxor : ClVal.cl_val list -> ClVal.cl_val num_res
```

`logxor xs` computes bitwise exclusive OR of integers `xs` (`0` for `[]`).

### <a name="val-logeqv"></a>`logeqv`

```sml
val logeqv : ClVal.cl_val list -> ClVal.cl_val num_res
```

`logeqv xs` computes bitwise equivalence (XNOR) of integers `xs` (`-1` for `[]`).

### <a name="val-lognand"></a>`lognand`

```sml
val lognand : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res
```

`lognand (a, b)` computes bitwise `lognot (logand (a, b))`.

### <a name="val-lognor"></a>`lognor`

```sml
val lognor : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res
```

`lognor (a, b)` computes bitwise `lognot (logior (a, b))`.

### <a name="val-logandc1"></a>`logandc1`

```sml
val logandc1 : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res
```

`logandc1 (a, b)` computes bitwise `(lognot a) & b`.

### <a name="val-logandc2"></a>`logandc2`

```sml
val logandc2 : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res
```

`logandc2 (a, b)` computes bitwise `a & (lognot b)`.

### <a name="val-logorc1"></a>`logorc1`

```sml
val logorc1 : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res
```

`logorc1 (a, b)` computes bitwise `(lognot a) | b`.

### <a name="val-logorc2"></a>`logorc2`

```sml
val logorc2 : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res
```

`logorc2 (a, b)` computes bitwise `a | (lognot b)`.

### <a name="val-lognot"></a>`lognot`

```sml
val lognot : ClVal.cl_val -> ClVal.cl_val num_res
```

`lognot n` computes bitwise two's-complement negation of integer `n`.

### <a name="val-logtest"></a>`logtest`

```sml
val logtest : ClVal.cl_val * ClVal.cl_val -> bool num_res
```

`logtest (a, b)` returns `true` iff `logand (a, b) <> 0`.

### <a name="val-logbitp"></a>`logbitp`

```sml
val logbitp : ClVal.cl_val * ClVal.cl_val -> bool num_res
```

`logbitp (idx, n)` returns `true` iff bit `idx` of integer `n` is `1`.

### <a name="val-logcount"></a>`logcount`

```sml
val logcount : ClVal.cl_val -> ClVal.cl_val num_res
```

`logcount n` counts `1` bits for `n >= 0` or `0` bits for `n < 0`.

### <a name="val-integerlength"></a>`integerLength`

```sml
val integerLength : ClVal.cl_val -> ClVal.cl_val num_res
```

`integerLength n` returns the minimum bits needed to represent two's-complement `n`.

### <a name="val-ldb"></a>`ldb`

```sml
val ldb : int * int * ClVal.cl_val -> ClVal.cl_val num_res
```

`ldb (size, pos, n)` extracts unsigned byte of width `size` at bit `pos` from `n`.

### <a name="val-ldbtest"></a>`ldbTest`

```sml
val ldbTest : int * int * ClVal.cl_val -> bool num_res
```

`ldbTest (size, pos, n)` returns `true` iff any bit in byte `(size, pos)` of `n` is non-zero.

### <a name="val-maskfield"></a>`maskField`

```sml
val maskField : int * int * ClVal.cl_val -> ClVal.cl_val num_res
```

`maskField (size, pos, n)` extracts byte `(size, pos)` kept at its bit position `pos`.

### <a name="val-dpb"></a>`dpb`

```sml
val dpb : ClVal.cl_val * int * int * ClVal.cl_val -> ClVal.cl_val num_res
```

`dpb (newByte, size, pos, n)` deposits low `size` bits of `newByte` into `n` at `pos`.

### <a name="val-depositfield"></a>`depositField`

```sml
val depositField : ClVal.cl_val * int * int * ClVal.cl_val -> ClVal.cl_val num_res
```

`depositField (newByte, size, pos, n)` replaces bits `[pos, pos+size)` of `n` from `newByte`.

### <a name="val-decodefloat"></a>`decodeFloat`

```sml
val decodeFloat : ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val * ClVal.cl_val) num_res
```

`decodeFloat f` returns `(significand, exponent, sign)` preserving single/double float format.

### <a name="val-integerdecodefloat"></a>`integerDecodeFloat`

```sml
val integerDecodeFloat : ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val * ClVal.cl_val) num_res
```

`integerDecodeFloat f` returns `(mantissa, exponent, sign)` for float `f`.

### <a name="val-scalefloat"></a>`scaleFloat`

```sml
val scaleFloat : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res
```

`scaleFloat (f, k)` computes `f * 2^k` in `f`'s float format.

### <a name="val-floatradix"></a>`floatRadix`

```sml
val floatRadix : ClVal.cl_val -> ClVal.cl_val num_res
```

`floatRadix f` returns `2` for float `f`.

### <a name="val-floatsign"></a>`floatSign`

```sml
val floatSign : ClVal.cl_val * ClVal.cl_val option -> ClVal.cl_val num_res
```

`floatSign (f1, f2Opt)` returns a float of `f1`'s sign and `f2Opt`'s magnitude (or `1.0`).

### <a name="val-floatdigits"></a>`floatDigits`

```sml
val floatDigits : ClVal.cl_val -> ClVal.cl_val num_res
```

`floatDigits f` returns `24` for `SFloat` or `53` for `DFloat`.

### <a name="val-floatprecision"></a>`floatPrecision`

```sml
val floatPrecision : ClVal.cl_val -> ClVal.cl_val num_res
```

`floatPrecision f` returns `0` for `0.0` else `floatDigits f` (or subnormal precision).

### <a name="val-defaultrandomstate"></a>`defaultRandomState`

```sml
val defaultRandomState : ClVal.cl_val
```

[`defaultRandomState`](#val-defaultrandomstate) is the global default `*RANDOM-STATE*` cell.

### <a name="val-makerandomstate"></a>`makeRandomState`

```sml
val makeRandomState : ClVal.cl_val option -> ClVal.cl_val num_res
```

`makeRandomState argOpt` creates or copies a `RandomState` per CLHS `make-random-state`.

### <a name="val-random"></a>`random`

```sml
val random : ClVal.cl_val * ClVal.cl_val option -> ClVal.cl_val num_res
```

`random (limit, stateOpt)` draws a uniform random number in `[0, limit)`.

### <a name="val-formatreal"></a>`formatReal`

```sml
val formatReal : bool * real -> string
```

`formatReal (isSingle, r)` formats IEEE float `r` in readable CL notation.

### <a name="val-floatshortestdigits"></a>`floatShortestDigits`

```sml
val floatShortestDigits : bool * real -> string * int
```

`floatShortestDigits (isSingle, r)` computes the shortest round-trip
decimal digits and exponent `(digits, exp10)` for positive finite float `r`.

Uses Burger-Dybvig (1996) so that `0.<digits> * 10^exp10` rounds back to
`r` in IEEE binary32 (`isSingle = true`) or binary64 (`false`).

---

<sub>Generated by runedoc from lib/language/lisp/runtime/cl\_num\_sig.sml; do not edit.</sub>

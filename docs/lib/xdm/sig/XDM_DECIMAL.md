# signature XDM_DECIMAL

[XDM](../README.md) &rsaquo; XML and Web &rsaquo; **XDM_DECIMAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/xdm/xdm\_decimal\_sig.sml](../../../../lib/xdm/xdm_decimal_sig.sml) |

## Synopsis

```sml
signature XDM_DECIMAL
structure XdmDecimal :> XDM_DECIMAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`XdmDecimal`](../str/XdmDecimal.md) |  | [lib/xdm/xdm\_decimal.sml](../../../../lib/xdm/xdm_decimal.sml) |

Exact base-10 arithmetic for XML Schema 1.1 `xs:decimal` and XPath 3.1.

Values are represented exactly as `unscaled * 10^(-scale)` with
arbitrary-precision [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) significands and normalized `scale >= 0`
(trailing fractional zeros stripped, zero normalized to scale 0). All
addition, subtraction, multiplication, integer division, remainder,
comparison and rounding operations are exact with no binary floating-point
rounding drift.

## Interface

<pre>
signature XDM_DECIMAL =
sig
  type <a href="#type-decimal">decimal</a>
  exception <a href="#exn-decimaloverflow">DecimalOverflow</a>
  exception <a href="#exn-dividebyzero">DivideByZero</a>
  val <a href="#val-zero">zero</a> : decimal
  val <a href="#val-one">one</a> : decimal
  val <a href="#val-fromint">fromInt</a> : int -&gt; decimal
  val <a href="#val-fromintinf">fromIntInf</a> : IntInf.int -&gt; decimal
  val <a href="#val-fromstring">fromString</a> : string -&gt; decimal option
  val <a href="#val-tostring">toString</a> : decimal -&gt; string
  val <a href="#val-tointinftrunc">toIntInfTrunc</a> : decimal -&gt; IntInf.int
  val <a href="#val-toreal">toReal</a> : decimal -&gt; real
  val <a href="#val-toreal32">toReal32</a> : decimal -&gt; Real32.real
  val <a href="#val-fromreal">fromReal</a> : real -&gt; decimal option
  val <a href="#val-add">add</a> : decimal * decimal -&gt; decimal
  val <a href="#val-sub">sub</a> : decimal * decimal -&gt; decimal
  val <a href="#val-mul">mul</a> : decimal * decimal -&gt; decimal
  val <a href="#val-divwithprecision">divWithPrecision</a> : int -&gt; decimal * decimal -&gt; decimal
  val <a href="#val-idiv">idiv</a> : decimal * decimal -&gt; IntInf.int
  val <a href="#val-rem">rem</a> : decimal * decimal -&gt; decimal
  val <a href="#val-neg">neg</a> : decimal -&gt; decimal
  val <a href="#val-abs">abs</a> : decimal -&gt; decimal
  val <a href="#val-compare">compare</a> : decimal * decimal -&gt; order
  val <a href="#val-round">round</a> : decimal * int -&gt; decimal
  val <a href="#val-roundhalftoeven">roundHalfToEven</a> : decimal * int -&gt; decimal
  val <a href="#val-floor">floor</a> : decimal -&gt; IntInf.int
  val <a href="#val-ceiling">ceiling</a> : decimal -&gt; IntInf.int
end
</pre>

### <a name="type-decimal"></a>`decimal`

```sml
type decimal
```

An exact normalized base-10 decimal value (`unscaled * 10^(-scale)`).

### <a name="exn-decimaloverflow"></a>`DecimalOverflow`

```sml
exception DecimalOverflow
```

Raised when a decimal operation exceeds the supported scale bound.

### <a name="exn-dividebyzero"></a>`DivideByZero`

```sml
exception DivideByZero
```

Raised on division, integer division or remainder by zero.

### <a name="val-zero"></a>`zero`

```sml
val zero : decimal
```

The exact decimal value `0`.

**Example** `toString zero = "0"`

### <a name="val-one"></a>`one`

```sml
val one : decimal
```

The exact decimal value `1`.

**Example** `toString one = "1"`

### <a name="val-fromint"></a>`fromInt`

```sml
val fromInt : int -> decimal
```

`fromInt n` converts fixed-width integer `n` to an exact decimal.

**Example** `toString (fromInt ~42) = "-42"`

### <a name="val-fromintinf"></a>`fromIntInf`

```sml
val fromIntInf : IntInf.int -> decimal
```

`fromIntInf n` converts arbitrary-precision integer `n` to a decimal.

**Example** `toString (fromIntInf (IntInf.fromInt 12345)) = "12345"`

### <a name="val-fromstring"></a>`fromString`

```sml
val fromString : string -> decimal option
```

`fromString s` parses XSD lexical decimal `s`, returning `NONE` if invalid.

Leading and trailing XML whitespace is trimmed. Scientific notation
(`e`/`E`) and SML's `~` sign are rejected per XSD 1.1 `xs:decimal`.

**Example** `Option.map toString (fromString "  -00.500 ") = SOME "-0.5"`

### <a name="val-tostring"></a>`toString`

```sml
val toString : decimal -> string
```

`toString d` formats `d` in XPath 3.1 canonical lexical form.

No scientific notation is emitted, trailing fractional zeros are stripped,
integer-valued decimals omit `.0`, and zero always formats as `"0"`.

**Example** `Option.map toString (fromString "12.00") = SOME "12"`

### <a name="val-tointinftrunc"></a>`toIntInfTrunc`

```sml
val toIntInfTrunc : decimal -> IntInf.int
```

`toIntInfTrunc d` truncates `d` toward zero to an [`IntInf.int`](../../basis/sig/INTEGER.md#type-int).

**Example** `toIntInfTrunc (valOf (fromString "-2.9")) = IntInf.fromInt ~2`

### <a name="val-toreal"></a>`toReal`

```sml
val toReal : decimal -> real
```

`toReal d` converts `d` to the nearest IEEE 754 binary64 [`real`](../../basis/sig/REAL.md#val-fromint).

### <a name="val-toreal32"></a>`toReal32`

```sml
val toReal32 : decimal -> Real32.real
```

`toReal32 d` converts `d` directly to the nearest IEEE 754 binary32 float.

### <a name="val-fromreal"></a>`fromReal`

```sml
val fromReal : real -> decimal option
```

`fromReal r` converts finite binary64 `r` to a decimal, or `NONE` on NaN/Inf.

Uses the shortest decimal representation that rounds back to `r`.

**Example** `Option.map toString (fromReal 0.1) = SOME "0.1" andalso not (isSome (fromReal Real.posInf))`

### <a name="val-add"></a>`add`

```sml
val add : decimal * decimal -> decimal
```

`add (a, b)` is the exact sum `a + b`.

**Example** `toString (add (valOf (fromString "0.1"), valOf (fromString "0.2"))) = "0.3"`

### <a name="val-sub"></a>`sub`

```sml
val sub : decimal * decimal -> decimal
```

`sub (a, b)` is the exact difference `a - b`.

**Example** `toString (sub (valOf (fromString "1.0"), valOf (fromString "0.3"))) = "0.7"`

### <a name="val-mul"></a>`mul`

```sml
val mul : decimal * decimal -> decimal
```

`mul (a, b)` is the exact product `a * b`.

**Raises** [`DecimalOverflow`](#exn-decimaloverflow) if the resulting scale exceeds the scale limit.

**Example** `toString (mul (valOf (fromString "1.25"), valOf (fromString "0.4"))) = "0.5"`

### <a name="val-divwithprecision"></a>`divWithPrecision`

```sml
val divWithPrecision : int -> decimal * decimal -> decimal
```

`divWithPrecision prec (a, b)` divides `a` by `b` to `prec` decimal places.

Rounds ties to even (half-to-even) and strips trailing fractional zeros.

**Raises** [`DivideByZero`](#exn-dividebyzero) when `b` is zero.

**Raises** [`DecimalOverflow`](#exn-decimaloverflow) when `prec` exceeds the scale limit.

**Example** `toString (divWithPrecision 6 (one, fromInt 3)) = "0.333333"`

### <a name="val-idiv"></a>`idiv`

```sml
val idiv : decimal * decimal -> IntInf.int
```

`idiv (a, b)` is the integer quotient of `a / b` truncated toward zero.

**Raises** [`DivideByZero`](#exn-dividebyzero) when `b` is zero.

**Example** `idiv (valOf (fromString "-10.5"), fromInt 3) = IntInf.fromInt ~3`

### <a name="val-rem"></a>`rem`

```sml
val rem : decimal * decimal -> decimal
```

`rem (a, b)` is the exact remainder `a - (idiv (a, b)) * b`.

**Raises** [`DivideByZero`](#exn-dividebyzero) when `b` is zero.

**Example** `toString (rem (valOf (fromString "4.5"), valOf (fromString "1.2"))) = "0.9"`

### <a name="val-neg"></a>`neg`

```sml
val neg : decimal -> decimal
```

`neg d` is `-d`.

**Example** `toString (neg (valOf (fromString "3.5"))) = "-3.5"`

### <a name="val-abs"></a>`abs`

```sml
val abs : decimal -> decimal
```

`abs d` is the absolute value `|d|`.

**Example** `toString (abs (valOf (fromString "-3.5"))) = "3.5"`

### <a name="val-compare"></a>`compare`

```sml
val compare : decimal * decimal -> order
```

`compare (a, b)` orders `a` and `b` by exact mathematical value.

**Example** `compare (valOf (fromString "1.50"), valOf (fromString "1.5")) = EQUAL`

### <a name="val-round"></a>`round`

```sml
val round : decimal * int -> decimal
```

`round (d, prec)` rounds `d` to `prec` fractional digits using XPath rules.

Ties at half are rounded toward positive infinity (XPath `fn:round`).
Negative `prec` rounds to powers of ten to the left of the decimal point.

**Example** `toString (round (valOf (fromString "-2.5"), 0)) = "-2" andalso toString (round (valOf (fromString "2.5"), 0)) = "3"`

### <a name="val-roundhalftoeven"></a>`roundHalfToEven`

```sml
val roundHalfToEven : decimal * int -> decimal
```

`roundHalfToEven (d, prec)` rounds `d` to `prec` digits with ties to even.

Negative `prec` rounds to powers of ten to the left of the decimal point.

**Example** `toString (roundHalfToEven (valOf (fromString "2.5"), 0)) = "2" andalso toString (roundHalfToEven (valOf (fromString "3.5"), 0)) = "4"`

### <a name="val-floor"></a>`floor`

```sml
val floor : decimal -> IntInf.int
```

`floor d` is the largest integer less than or equal to `d`.

**Example** `floor (valOf (fromString "-2.1")) = IntInf.fromInt ~3`

### <a name="val-ceiling"></a>`ceiling`

```sml
val ceiling : decimal -> IntInf.int
```

`ceiling d` is the smallest integer greater than or equal to `d`.

**Example** `ceiling (valOf (fromString "-2.1")) = IntInf.fromInt ~2`

---

<sub>Generated by runedoc from lib/xdm/xdm\_decimal\_sig.sml; do not edit.</sub>

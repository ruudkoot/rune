# signature PUNYCODE

[Internationalized domain names](../README.md) &rsaquo; XML and Web &rsaquo; **PUNYCODE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/idna/punycode\_sig.sml](../../../../lib/idna/punycode_sig.sml) |

## Synopsis

```sml
signature PUNYCODE
structure Punycode :> PUNYCODE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Punycode`](../str/Punycode.md) |  | [lib/idna/punycode.sml](../../../../lib/idna/punycode.sml) |

RFC 3492 Punycode: Bootstring encoding of Unicode code points as ASCII
strings for Internationalized Domain Names (IDNA).

[`Punycode`](../str/Punycode.md) implements the exact Bootstring parameters and algorithms of
RFC 3492 sections 5 and 6 (`base = 36`, `tmin = 1`, `tmax = 26`,
`skew = 38`, `damp = 700`, `initial_bias = 72`, `initial_n = 128`,
delimiter `"-"`), without adding or stripping the `"xn--"` ACE prefix.
All internal accumulator arithmetic is checked against the 32-bit RFC 3492
overflow ceiling (`0x7FFFFFFF`), producing identical overflow behavior on
31-bit and 64-bit Standard ML implementations.

This module loads no Unicode tables and has zero runtime cost beyond
[`Utf8`](../../unicode/str/Utf8.md) scalar validation.

## Interface

<pre>
signature PUNYCODE =
sig
  datatype <a href="#type-error_kind">error_kind</a> =
      <a href="#con-invalidutf8">InvalidUtf8</a>
    | <a href="#con-nonscalarcodepoint">NonScalarCodePoint</a>
    | <a href="#con-invaliddigit">InvalidDigit</a>
    | <a href="#con-nonasciiinput">NonAsciiInput</a>
    | <a href="#con-truncatedcodepoint">TruncatedCodePoint</a>
    | <a href="#con-overflow">Overflow</a>
    | <a href="#con-outputlimitexceeded">OutputLimitExceeded</a>
  exception <a href="#exn-punycodeerror">PunycodeError</a> of error_kind * string
  val <a href="#val-defaultmaxoutput">defaultMaxOutput</a> : int
  val <a href="#val-errortostring">errorToString</a> : error_kind -&gt; string
  val <a href="#val-encode">encode</a> : string -&gt; string
  val <a href="#val-decode">decode</a> : string -&gt; string
  val <a href="#val-encodeopt">encodeOpt</a> : string -&gt; string option
  val <a href="#val-decodeopt">decodeOpt</a> : string -&gt; string option
  val <a href="#val-decodewithlimit">decodeWithLimit</a> : int -&gt; string -&gt; string
  val <a href="#val-encodecodes">encodeCodes</a> : int list -&gt; string
  val <a href="#val-decodecodes">decodeCodes</a> : string -&gt; int list
  val <a href="#val-decodecodeswithlimit">decodeCodesWithLimit</a> : int -&gt; string -&gt; int list
end
</pre>

### <a name="type-error_kind"></a>`error_kind`

```sml
datatype error_kind =
    InvalidUtf8
  | NonScalarCodePoint
  | InvalidDigit
  | NonAsciiInput
  | TruncatedCodePoint
  | Overflow
  | OutputLimitExceeded
```

Why Punycode encoding or decoding failed.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-invalidutf8"></a>`InvalidUtf8` |  | input string is not well-formed UTF-8 |
| <a name="con-nonscalarcodepoint"></a>`NonScalarCodePoint` |  | code point outside 0..0x10FFFF or surrogate |
| <a name="con-invaliddigit"></a>`InvalidDigit` |  | byte outside ASCII A-Z, a-z, 0-9 in extended part |
| <a name="con-nonasciiinput"></a>`NonAsciiInput` |  | byte \>= 0x80 in Punycode input |
| <a name="con-truncatedcodepoint"></a>`TruncatedCodePoint` |  | input ended mid variable-length integer |
| <a name="con-overflow"></a>`Overflow` |  | arithmetic overflow per RFC 3492 section 6.4 |
| <a name="con-outputlimitexceeded"></a>`OutputLimitExceeded` |  | decoded length exceeded configured cap |

### <a name="exn-punycodeerror"></a>`PunycodeError`

```sml
exception PunycodeError of error_kind * string
```

Raised by raising variants when Punycode encoding or decoding fails.

### <a name="val-defaultmaxoutput"></a>`defaultMaxOutput`

```sml
val defaultMaxOutput : int
```

Default maximum number of decoded code points permitted by [`decode`](#val-decode) and
[`decodeCodes`](#val-decodecodes) (`65536`), preventing quadratic amplification bombs.

### <a name="val-errortostring"></a>`errorToString`

```sml
val errorToString : error_kind -> string
```

`errorToString k` formats `k` as a concise lowercase diagnostic phrase.

**Example** `Punycode.errorToString Punycode.Overflow = "punycode integer overflow"`

### <a name="val-encode"></a>`encode`

```sml
val encode : string -> string
```

`encode s` encodes the UTF-8 Unicode label `s` into lowercase RFC 3492
Punycode (without the `"xn--"` prefix).

**Raises** [`PunycodeError`](#exn-punycodeerror) if `s` contains ill-formed UTF-8 or overflows.

**Example** `Punycode.encode "b\195\188cher" = "bcher-kva"`

**Example** `Punycode.encode "ma\195\177ana" = "maana-pta"`

### <a name="val-decode"></a>`decode`

```sml
val decode : string -> string
```

`decode s` decodes the ASCII RFC 3492 Punycode string `s` (without the
`"xn--"` prefix, case-insensitively per RFC 3492 section 5) into UTF-8.

**Raises** [`PunycodeError`](#exn-punycodeerror) if `s` is malformed, overflows, produces a
non-scalar code point, or exceeds [`defaultMaxOutput`](#val-defaultmaxoutput).

**Law** `Punycode.decode (Punycode.encode s) = s` when `Utf8.isValid s` (for every `s : string`)

**Example** `Punycode.decode "bcher-kva" = "b\195\188cher"`

**Example** `Punycode.decode "bcher-KVA" = "b\195\188cher"`

### <a name="val-encodeopt"></a>`encodeOpt`

```sml
val encodeOpt : string -> string option
```

`encodeOpt s` is `SOME (encode s)` or `NONE` on [`PunycodeError`](#exn-punycodeerror).

**Example** `Punycode.encodeOpt "\226\152\149" = SOME "53h"`

### <a name="val-decodeopt"></a>`decodeOpt`

```sml
val decodeOpt : string -> string option
```

`decodeOpt s` is `SOME (decode s)` or `NONE` on [`PunycodeError`](#exn-punycodeerror).

**Example** `Punycode.decodeOpt "53h" = SOME "\226\152\149" andalso Punycode.decodeOpt "0" = NONE`

### <a name="val-decodewithlimit"></a>`decodeWithLimit`

```sml
val decodeWithLimit : int -> string -> string
```

`decodeWithLimit maxCodes s` decodes `s` like [`decode`](#val-decode), failing with
[`OutputLimitExceeded`](#con-outputlimitexceeded) if the decoded scalar sequence would exceed
`maxCodes`.

**Raises** [`PunycodeError`](#exn-punycodeerror) on malformed input, overflow, or limit exceeded.

### <a name="val-encodecodes"></a>`encodeCodes`

```sml
val encodeCodes : int list -> string
```

`encodeCodes cs` encodes Unicode scalar values `cs` into lowercase
RFC 3492 Punycode.

**Raises** [`PunycodeError`](#exn-punycodeerror) if any element is not a scalar value or overflows.

**Example** `Punycode.encodeCodes [0x62, 0xFC, 0x63, 0x68, 0x65, 0x72] = "bcher-kva"`

### <a name="val-decodecodes"></a>`decodeCodes`

```sml
val decodeCodes : string -> int list
```

`decodeCodes s` decodes Punycode `s` into a list of Unicode scalar values.

**Raises** [`PunycodeError`](#exn-punycodeerror) on malformed input, overflow, or non-scalar output.

**Example** `Punycode.decodeCodes "bcher-kva" = [0x62, 0xFC, 0x63, 0x68, 0x65, 0x72]`

### <a name="val-decodecodeswithlimit"></a>`decodeCodesWithLimit`

```sml
val decodeCodesWithLimit : int -> string -> int list
```

`decodeCodesWithLimit maxCodes s` decodes Punycode `s` into at most
`maxCodes` Unicode scalar values.

**Raises** [`PunycodeError`](#exn-punycodeerror) on malformed input, overflow, non-scalar output,
or exceeding `maxCodes`.

---

<sub>Generated by runedoc from lib/idna/punycode\_sig.sml; do not edit.</sub>

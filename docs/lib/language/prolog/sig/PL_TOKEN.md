# signature PL_TOKEN

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Compiler and languages &rsaquo; **PL_TOKEN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 5 of 5 entries documented |
| Tests | not listed |
| Source | [lib/language/prolog/syntax/token\_sig.sml](../../../../../lib/language/prolog/syntax/token_sig.sml) |

## Synopsis

```sml
signature PL_TOKEN
structure PlToken :> PL_TOKEN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PlToken`](../str/PlToken.md) |  | [lib/language/prolog/syntax/token.sml](../../../../../lib/language/prolog/syntax/token.sml) |

Prolog lexical tokens (ISO/IEC 13211-1 Clause 6.4, WD TS 13211-4, and
SWI-7 feature-flagged literals).

Tokens preserve the ISO distinction between [`TokOpenCT`](#con-tokopenct) (left parenthesis
immediately following a functor without intervening layout) and [`TokOpen`](#con-tokopen)
(preceded by layout or at start of input), as well as [`TokOpenCurlyCT`](#con-tokopencurlyct)
versus [`TokOpenCurly`](#con-tokopencurly) for SWI-7 dicts, and whether an atom was written
single-quoted.

## Interface

<pre>
signature PL_TOKEN =
sig
  datatype <a href="#type-token">token</a> =
      <a href="#con-tokatom">TokAtom</a> of string * bool
    | <a href="#con-tokvar">TokVar</a> of string
    | <a href="#con-tokint">TokInt</a> of IntInf.int
    | <a href="#con-tokfloat">TokFloat</a> of real
    | <a href="#con-tokrat">TokRat</a> of IntInf.int * IntInf.int
    | <a href="#con-tokdoublequoted">TokDoubleQuoted</a> of string
    | <a href="#con-tokstring">TokString</a> of string
    | <a href="#con-tokbackquoted">TokBackQuoted</a> of string
    | <a href="#con-tokopenct">TokOpenCT</a>
    | <a href="#con-tokopen">TokOpen</a>
    | <a href="#con-tokclose">TokClose</a>
    | <a href="#con-tokopenlist">TokOpenList</a>
    | <a href="#con-tokcloselist">TokCloseList</a>
    | <a href="#con-tokopencurlyct">TokOpenCurlyCT</a>
    | <a href="#con-tokopencurly">TokOpenCurly</a>
    | <a href="#con-tokclosecurly">TokCloseCurly</a>
    | <a href="#con-tokcomma">TokComma</a>
    | <a href="#con-tokbar">TokBar</a>
    | <a href="#con-tokend">TokEnd</a>
    | <a href="#con-tokeof">TokEof</a>
  type <a href="#type-located">located</a> = {<a href="#fld-located.token">token</a> : token, <a href="#fld-located.span">span</a> : PlSource.span}
  val <a href="#val-equal">equal</a> : token * token -&gt; bool
  val <a href="#val-show">show</a> : token -&gt; string
  val <a href="#val-describe">describe</a> : token -&gt; string
end
</pre>

### <a name="type-token"></a>`token`

```sml
datatype token =
    TokAtom of string * bool
  | TokVar of string
  | TokInt of IntInf.int
  | TokFloat of real
  | TokRat of IntInf.int * IntInf.int
  | TokDoubleQuoted of string
  | TokString of string
  | TokBackQuoted of string
  | TokOpenCT
  | TokOpen
  | TokClose
  | TokOpenList
  | TokCloseList
  | TokOpenCurlyCT
  | TokOpenCurly
  | TokCloseCurly
  | TokComma
  | TokBar
  | TokEnd
  | TokEof
```

A lexical token of Prolog text.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tokatom"></a>`TokAtom` | `string * bool` | atom name and whether single-quoted |
| <a name="con-tokvar"></a>`TokVar` | `string` | variable name, `"_"` for anonymous |
| <a name="con-tokint"></a>`TokInt` | `IntInf.int` | non-negative integer literal |
| <a name="con-tokfloat"></a>`TokFloat` | `real` | non-negative IEEE-754 float literal |
| <a name="con-tokrat"></a>`TokRat` | `IntInf.int * IntInf.int` | SWI-7 rational literal `(num, den)` |
| <a name="con-tokdoublequoted"></a>`TokDoubleQuoted` | `string` | double-quoted literal UTF-8 text |
| <a name="con-tokstring"></a>`TokString` | `string` | SWI-7 atomic string literal |
| <a name="con-tokbackquoted"></a>`TokBackQuoted` | `string` | back-quoted literal UTF-8 text |
| <a name="con-tokopenct"></a>`TokOpenCT` |  | `(` with no preceding layout |
| <a name="con-tokopen"></a>`TokOpen` |  | `(` preceded by layout or input start |
| <a name="con-tokclose"></a>`TokClose` |  | `)` |
| <a name="con-tokopenlist"></a>`TokOpenList` |  | `[` |
| <a name="con-tokcloselist"></a>`TokCloseList` |  | `]` |
| <a name="con-tokopencurlyct"></a>`TokOpenCurlyCT` |  | `{` with no preceding layout |
| <a name="con-tokopencurly"></a>`TokOpenCurly` |  | `{` preceded by layout or input start |
| <a name="con-tokclosecurly"></a>`TokCloseCurly` |  | `}` |
| <a name="con-tokcomma"></a>`TokComma` |  | unquoted `,` |
| <a name="con-tokbar"></a>`TokBar` |  | unquoted `\|` |
| <a name="con-tokend"></a>`TokEnd` |  | full stop `.` followed by layout or EOF |
| <a name="con-tokeof"></a>`TokEof` |  | end of input |

### <a name="type-located"></a>`located`

```sml
type located = {token : token, span : PlSource.span}
```

A token paired with its source span.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-located.token"></a>`token` | `token` |  |
| <a name="fld-located.span"></a>`span` | `PlSource.span` |  |

### <a name="val-equal"></a>`equal`

```sml
val equal : token * token -> bool
```

`equal (a, b)` tests whether tokens `a` and `b` are equal, comparing
floating-point values by IEEE-754 value and sign bit.

### <a name="val-show"></a>`show`

```sml
val show : token -> string
```

`show tok` formats `tok` as a concise debugging string.

### <a name="val-describe"></a>`describe`

```sml
val describe : token -> string
```

`describe tok` names `tok` in a syntax error message.

---

<sub>Generated by runedoc from lib/language/prolog/syntax/token\_sig.sml; do not edit.</sub>

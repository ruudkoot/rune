# signature PL_LEXER

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Compiler and languages &rsaquo; **PL_LEXER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/language/prolog/syntax/lexer\_sig.sml](../../../../../lib/language/prolog/syntax/lexer_sig.sml) |

## Synopsis

```sml
signature PL_LEXER
structure PlLexer :> PL_LEXER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PlLexer`](../str/PlLexer.md) |  | [lib/language/prolog/syntax/lexer.sml](../../../../../lib/language/prolog/syntax/lexer.sml) |

UTF-8 and ISO/IEC WD TS 13211-4 lexical analyzer for ISO Prolog and
feature-flagged SWI-7 extensions.

Supports ISO/IEC 13211-1 Clause 6.4 lexical rules, `char_conversion` tables,
all ISO escape sequences plus WD TS 13211-4 `\uXXXX` and `\UXXXXXXXX`
Unicode escapes with surrogate rejection, `TokOpenCT` versus `TokOpen`
tracking, and opt-in SWI-7 strings, dicts, and rational literals.

## Interface

<pre>
signature PL_LEXER =
sig
  datatype <a href="#type-double_quotes">double_quotes</a> =
      <a href="#con-dqcodes">DQCodes</a>
    | <a href="#con-dqchars">DQChars</a>
    | <a href="#con-dqatom">DQAtom</a>
    | <a href="#con-dqswistring">DQSwiString</a>
  datatype <a href="#type-back_quotes">back_quotes</a> =
      <a href="#con-bqcodes">BQCodes</a>
    | <a href="#con-bqchars">BQChars</a>
    | <a href="#con-bqatom">BQAtom</a>
    | <a href="#con-bqstring">BQString</a>
  type <a href="#type-char_conv">char_conv</a>
  val <a href="#val-emptycharconv">emptyCharConv</a> : char_conv
  val <a href="#val-setcharconv">setCharConv</a> : char_conv * int * int -&gt; char_conv
  val <a href="#val-lookupcharconv">lookupCharConv</a> : char_conv * int -&gt; int
  val <a href="#val-allcharconv">allCharConv</a> : char_conv -&gt; (int * int) list
  type <a href="#type-config">config</a> = {
    <a href="#fld-config.doublequotes">doubleQuotes</a> : double_quotes,
    <a href="#fld-config.backquotes">backQuotes</a> : back_quotes,
    <a href="#fld-config.characterescapes">characterEscapes</a> : bool,
    <a href="#fld-config.charconversion">charConversion</a> : bool,
    <a href="#fld-config.charconvtable">charConvTable</a> : char_conv,
    <a href="#fld-config.rationals">rationals</a> : bool,
    <a href="#fld-config.swistrings">swiStrings</a> : bool,
    <a href="#fld-config.swidicts">swiDicts</a> : bool,
    <a href="#fld-config.unicodeidentifiers">unicodeIdentifiers</a> : bool
  }
  val <a href="#val-strictisoconfig">strictIsoConfig</a> : config
  val <a href="#val-swiconfig">swiConfig</a> : config
  type <a href="#type-state">state</a>
  val <a href="#val-init">init</a> : PlSource.text -&gt; state
  val <a href="#val-iseof">isEof</a> : state -&gt; bool
  val <a href="#val-nexttoken">nextToken</a> : config * state -&gt; PlToken.located * state
  val <a href="#val-tokenize">tokenize</a> : config * PlSource.text -&gt; PlToken.located list
  val <a href="#val-tokenizestring">tokenizeString</a> : config * string * string -&gt; PlToken.located list
end
</pre>

### <a name="type-double_quotes"></a>`double_quotes`

```sml
datatype double_quotes =
    DQCodes
  | DQChars
  | DQAtom
  | DQSwiString
```

How double-quoted literals `"..."` are interpreted (ISO [`double_quotes`](#type-double_quotes) flag).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dqcodes"></a>`DQCodes` |  | list of Unicode code points (ISO default) |
| <a name="con-dqchars"></a>`DQChars` |  | list of single-character atoms |
| <a name="con-dqatom"></a>`DQAtom` |  | single atom |
| <a name="con-dqswistring"></a>`DQSwiString` |  | SWI-7 atomic string, requires `swiStrings = true` |

### <a name="type-back_quotes"></a>`back_quotes`

```sml
datatype back_quotes =
    BQCodes
  | BQChars
  | BQAtom
  | BQString
```

How back-quoted literals are interpreted (ISO [`back_quotes`](#type-back_quotes) flag).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bqcodes"></a>`BQCodes` |  | list of Unicode code points |
| <a name="con-bqchars"></a>`BQChars` |  | list of single-character atoms |
| <a name="con-bqatom"></a>`BQAtom` |  | single atom |
| <a name="con-bqstring"></a>`BQString` |  | SWI-7 atomic string, requires `swiStrings = true` |

### <a name="type-char_conv"></a>`char_conv`

```sml
type char_conv
```

An immutable ISO `char_conversion/2` code-point mapping table.

### <a name="val-emptycharconv"></a>`emptyCharConv`

```sml
val emptyCharConv : char_conv
```

The empty character conversion table (identity mapping).

### <a name="val-setcharconv"></a>`setCharConv`

```sml
val setCharConv : char_conv * int * int -> char_conv
```

`setCharConv (tbl, fromCp, toCp)` maps code point `fromCp` to `toCp` in
`tbl`, removing the mapping when `fromCp = toCp`.

### <a name="val-lookupcharconv"></a>`lookupCharConv`

```sml
val lookupCharConv : char_conv * int -> int
```

`lookupCharConv (tbl, cp)` returns the converted code point for `cp`, or
`cp` itself when unmapped.

### <a name="val-allcharconv"></a>`allCharConv`

```sml
val allCharConv : char_conv -> (int * int) list
```

`allCharConv tbl` lists all active `(fromCp, toCp)` conversions in
ascending order of `fromCp`.

### <a name="type-config"></a>`config`

```sml
type config = {
  doubleQuotes : double_quotes,
  backQuotes : back_quotes,
  characterEscapes : bool,
  charConversion : bool,
  charConvTable : char_conv,
  rationals : bool,
  swiStrings : bool,
  swiDicts : bool,
  unicodeIdentifiers : bool
}
```

Lexer configuration controlling ISO flags and feature-flagged extensions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-config.doublequotes"></a>`doubleQuotes` | `double_quotes` |  |
| <a name="fld-config.backquotes"></a>`backQuotes` | `back_quotes` |  |
| <a name="fld-config.characterescapes"></a>`characterEscapes` | `bool` |  |
| <a name="fld-config.charconversion"></a>`charConversion` | `bool` |  |
| <a name="fld-config.charconvtable"></a>`charConvTable` | `char_conv` |  |
| <a name="fld-config.rationals"></a>`rationals` | `bool` |  |
| <a name="fld-config.swistrings"></a>`swiStrings` | `bool` |  |
| <a name="fld-config.swidicts"></a>`swiDicts` | `bool` |  |
| <a name="fld-config.unicodeidentifiers"></a>`unicodeIdentifiers` | `bool` |  |

### <a name="val-strictisoconfig"></a>`strictIsoConfig`

```sml
val strictIsoConfig : config
```

Strict ISO/IEC 13211-1..4 default configuration with all SWI extensions off.

### <a name="val-swiconfig"></a>`swiConfig`

```sml
val swiConfig : config
```

SWI-Prolog parity configuration with SWI-7 strings, dicts, rationals, and
Unicode identifiers enabled.

### <a name="type-state"></a>`state`

```sml
type state
```

An immutable cursor over a [`PlSource.text`](../sig/PL_SOURCE.md#val-text) buffer for incremental lexing.

### <a name="val-init"></a>`init`

```sml
val init : PlSource.text -> state
```

`init text` initializes a lexer cursor at the start of `text`, skipping
any leading UTF-8 byte order mark.

### <a name="val-iseof"></a>`isEof`

```sml
val isEof : state -> bool
```

`isEof st` is `true` when `st` has reached the end of its source buffer.

### <a name="val-nexttoken"></a>`nextToken`

```sml
val nextToken : config * state -> PlToken.located * state
```

`nextToken (cfg, st)` reads the next located token from `st` under `cfg`,
returning the token and the advanced cursor.

At end of input, returns `TokEof` with an unchanged end-of-file cursor.
When reading a full stop `TokEnd`, the terminating layout character or
comment after `.` is not consumed so subsequent configuration changes
apply cleanly to the next term.

**Raises** [`PlSource.SyntaxError`](../sig/PL_SOURCE.md#exn-syntaxerror) on any lexical or UTF-8 decoding error.

### <a name="val-tokenize"></a>`tokenize`

```sml
val tokenize : config * PlSource.text -> PlToken.located list
```

`tokenize (cfg, text)` lexes all tokens of `text` under `cfg`, ending with
`TokEof`.

**Raises** [`PlSource.SyntaxError`](../sig/PL_SOURCE.md#exn-syntaxerror) on any lexical or UTF-8 decoding error.

### <a name="val-tokenizestring"></a>`tokenizeString`

```sml
val tokenizeString : config * string * string -> PlToken.located list
```

`tokenizeString (cfg, file, src)` lexes `src` (named `file`) under `cfg`,
ending with `TokEof`.

**Raises** [`PlSource.SyntaxError`](../sig/PL_SOURCE.md#exn-syntaxerror) on any lexical or UTF-8 decoding error.

---

<sub>Generated by runedoc from lib/language/prolog/syntax/lexer\_sig.sml; do not edit.</sub>

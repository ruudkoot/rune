# signature MIXFIX

[Logic, universal algebra, term rewriting, unification, and Groebner bases](../README.md) &rsaquo; Logic and solvers &rsaquo; **MIXFIX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/logic/mixfix\_sig.sml](../../../../lib/logic/mixfix_sig.sml) |

## Synopsis

```sml
signature MIXFIX
structure Mixfix :> MIXFIX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Mixfix`](../str/Mixfix.md) |  | [lib/logic/mixfix.sml](../../../../lib/logic/mixfix.sml) |

General mixfix parser with precedence/associativity layers, ambiguity
detection, ASCII/Unicode aliases, and parenthesis-minimal Pretty.doc
printing for both first-order Term.t and higher-order HoTerm.t.

## Interface

<pre>
signature MIXFIX =
sig
  datatype <a href="#type-print_mode">print_mode</a> =
      <a href="#con-asciimode">AsciiMode</a>
    | <a href="#con-unicodemode">UnicodeMode</a>
  type <a href="#type-print_options">print_options</a> = {
    <a href="#fld-print_options.mode">mode</a> : print_mode,
    <a href="#fld-print_options.width">width</a> : int,
    <a href="#fld-print_options.showtypes">showTypes</a> : bool
  }
  type <a href="#type-span">span</a> = {<a href="#fld-span.line">line</a> : int, <a href="#fld-span.col">col</a> : int, <a href="#fld-span.endline">endLine</a> : int, <a href="#fld-span.endcol">endCol</a> : int}
  datatype <a href="#type-parse_error">parse_error</a> =
      <a href="#con-syntaxerror">SyntaxError</a> of {<a href="#fld-syntaxerror.span">span</a> : span, <a href="#fld-syntaxerror.message">message</a> : string}
    | <a href="#con-ambiguousparse">AmbiguousParse</a> of {<a href="#fld-ambiguousparse.span">span</a> : span, <a href="#fld-ambiguousparse.readings">readings</a> : string list}
    | <a href="#con-limitexceeded">LimitExceeded</a> of string
  datatype 'a <a href="#type-parse_result">parse_result</a> =
      <a href="#con-parsed">Parsed</a> of 'a
    | <a href="#con-parsefailed">ParseFailed</a> of parse_error
  type <a href="#type-parse_options">parse_options</a> = {
    <a href="#fld-parse_options.maxinputbytes">maxInputBytes</a> : int,
    <a href="#fld-parse_options.maxtokens">maxTokens</a> : int,
    <a href="#fld-parse_options.maxchartitems">maxChartItems</a> : int,
    <a href="#fld-parse_options.defaultsort">defaultSort</a> : Signature.sort_id option,
    <a href="#fld-parse_options.varenv">varEnv</a> : (string * Signature.sort_id) list
  }
  type <a href="#type-ho_parse_options">ho_parse_options</a> = {
    <a href="#fld-ho_parse_options.maxinputbytes">maxInputBytes</a> : int,
    <a href="#fld-ho_parse_options.maxtokens">maxTokens</a> : int,
    <a href="#fld-ho_parse_options.maxchartitems">maxChartItems</a> : int,
    <a href="#fld-ho_parse_options.defaultty">defaultTy</a> : HoTerm.ty option,
    <a href="#fld-ho_parse_options.freeenv">freeEnv</a> : (string * HoTerm.ty) list,
    <a href="#fld-ho_parse_options.metaenv">metaEnv</a> : (string * HoTerm.ty) list
  }
  val <a href="#val-defaultprintoptions">defaultPrintOptions</a> : print_options
  val <a href="#val-defaultparseoptions">defaultParseOptions</a> : parse_options
  val <a href="#val-defaulthoparseoptions">defaultHoParseOptions</a> : ho_parse_options
  val <a href="#val-formaterror">formatError</a> : parse_error -&gt; string
  val <a href="#val-parseterm">parseTerm</a> : parse_options -&gt; Signature.t * string -&gt; Term.t parse_result
  val <a href="#val-parsetermexn">parseTermExn</a> : parse_options -&gt; Signature.t * string -&gt; Term.t
  val <a href="#val-parseequation">parseEquation</a> : parse_options -&gt; Signature.t * string -&gt; Term.equation parse_result
  val <a href="#val-parsehoterm">parseHoTerm</a> : ho_parse_options -&gt; HoTerm.ho_sig * string -&gt; HoTerm.t parse_result
  val <a href="#val-parsehotermexn">parseHoTermExn</a> : ho_parse_options -&gt; HoTerm.ho_sig * string -&gt; HoTerm.t
  val <a href="#val-docterm">docTerm</a> : print_options -&gt; Signature.t * Term.t -&gt; unit Pretty.doc
  val <a href="#val-printterm">printTerm</a> : print_options -&gt; Signature.t * Term.t -&gt; string
  val <a href="#val-printequation">printEquation</a> : print_options -&gt; Signature.t * Term.equation -&gt; string
  val <a href="#val-dochoterm">docHoTerm</a> : print_options -&gt; HoTerm.ho_sig * HoTerm.t -&gt; unit Pretty.doc
  val <a href="#val-printhoterm">printHoTerm</a> : print_options -&gt; HoTerm.ho_sig * HoTerm.t -&gt; string
end
</pre>

### <a name="type-print_mode"></a>`print_mode`

```sml
datatype print_mode =
    AsciiMode
  | UnicodeMode
```

Output character mode for pretty-printing operators and binders.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-asciimode"></a>`AsciiMode` |  | Emit primary 7-bit ASCII operator tokens. |
| <a name="con-unicodemode"></a>`UnicodeMode` |  | Emit configured Unicode aliases where available. |

### <a name="type-print_options"></a>`print_options`

```sml
type print_options = {
  mode : print_mode,
  width : int,
  showTypes : bool
}
```

Printing layout options controlling line width and symbol notation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-print_options.mode"></a>`mode` | `print_mode` |  |
| <a name="fld-print_options.width"></a>`width` | `int` |  |
| <a name="fld-print_options.showtypes"></a>`showTypes` | `bool` |  |

### <a name="type-span"></a>`span`

```sml
type span = {line : int, col : int, endLine : int, endCol : int}
```

Source location span in 1-based line and column coordinates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-span.line"></a>`line` | `int` |  |
| <a name="fld-span.col"></a>`col` | `int` |  |
| <a name="fld-span.endline"></a>`endLine` | `int` |  |
| <a name="fld-span.endcol"></a>`endCol` | `int` |  |

### <a name="type-parse_error"></a>`parse_error`

```sml
datatype parse_error =
    SyntaxError of {span : span, message : string}
  | AmbiguousParse of {span : span, readings : string list}
  | LimitExceeded of string
```

Structured syntax or ambiguity diagnostic from mixfix parsing.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-syntaxerror"></a>`SyntaxError` | `{span : span, message : string}` | Lexical, unexpected token, or sort error. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-syntaxerror.span"></a>`span` | `span` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-syntaxerror.message"></a>`message` | `string` |  |
| <a name="con-ambiguousparse"></a>`AmbiguousParse` | `{span : span, readings : string list}` | Multiple distinct valid parses at equal precedence. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ambiguousparse.span"></a>`span` | `span` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ambiguousparse.readings"></a>`readings` | `string list` |  |
| <a name="con-limitexceeded"></a>`LimitExceeded` | `string` | Token, chart, or AST DoS cap hit. |

### <a name="type-parse_result"></a>`parse_result`

```sml
datatype 'a parse_result =
    Parsed of 'a
  | ParseFailed of parse_error
```

Result of mixfix parsing: either a typed AST value or a structured diagnostic.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-parsed"></a>`Parsed` | `'a` | Successful unambiguous parse. |
| <a name="con-parsefailed"></a>`ParseFailed` | `parse_error` | Lexical, syntax, ambiguity, sort, or DoS-cap error. |

### <a name="type-parse_options"></a>`parse_options`

```sml
type parse_options = {
  maxInputBytes : int,
  maxTokens : int,
  maxChartItems : int,
  defaultSort : Signature.sort_id option,
  varEnv : (string * Signature.sort_id) list
}
```

Parser resource limits and variable-typing policy.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parse_options.maxinputbytes"></a>`maxInputBytes` | `int` |  |
| <a name="fld-parse_options.maxtokens"></a>`maxTokens` | `int` |  |
| <a name="fld-parse_options.maxchartitems"></a>`maxChartItems` | `int` |  |
| <a name="fld-parse_options.defaultsort"></a>`defaultSort` | `Signature.sort_id option` |  |
| <a name="fld-parse_options.varenv"></a>`varEnv` | `(string * Signature.sort_id) list` |  |

### <a name="type-ho_parse_options"></a>`ho_parse_options`

```sml
type ho_parse_options = {
  maxInputBytes : int,
  maxTokens : int,
  maxChartItems : int,
  defaultTy : HoTerm.ty option,
  freeEnv : (string * HoTerm.ty) list,
  metaEnv : (string * HoTerm.ty) list
}
```

Higher-order parser options with typed free/metavariable environments.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ho_parse_options.maxinputbytes"></a>`maxInputBytes` | `int` |  |
| <a name="fld-ho_parse_options.maxtokens"></a>`maxTokens` | `int` |  |
| <a name="fld-ho_parse_options.maxchartitems"></a>`maxChartItems` | `int` |  |
| <a name="fld-ho_parse_options.defaultty"></a>`defaultTy` | `HoTerm.ty option` |  |
| <a name="fld-ho_parse_options.freeenv"></a>`freeEnv` | `(string * HoTerm.ty) list` |  |
| <a name="fld-ho_parse_options.metaenv"></a>`metaEnv` | `(string * HoTerm.ty) list` |  |

### <a name="val-defaultprintoptions"></a>`defaultPrintOptions`

```sml
val defaultPrintOptions : print_options
```

Default printing options ([`AsciiMode`](#con-asciimode), width `80`, `showTypes = false`).

### <a name="val-defaultparseoptions"></a>`defaultParseOptions`

```sml
val defaultParseOptions : parse_options
```

Default first-order parser options (`65536` bytes, `8192` tokens, `200000` chart items).

### <a name="val-defaulthoparseoptions"></a>`defaultHoParseOptions`

```sml
val defaultHoParseOptions : ho_parse_options
```

Default higher-order parser options (`65536` bytes, `8192` tokens, `200000` chart items).

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : parse_error -> string
```

`formatError err` renders a human-readable diagnostic string for `err`.

### <a name="val-parseterm"></a>`parseTerm`

```sml
val parseTerm : parse_options -> Signature.t * string -> Term.t parse_result
```

`parseTerm opts (sig0, input)` parses a first-order term under the mixfix grammar of `sig0`.

### <a name="val-parsetermexn"></a>`parseTermExn`

```sml
val parseTermExn : parse_options -> Signature.t * string -> Term.t
```

`parseTermExn opts (sig0, input)` parses a first-order term or raises [`Signature.LogicError`](../sig/SIGNATURE.md#exn-logicerror).

### <a name="val-parseequation"></a>`parseEquation`

```sml
val parseEquation : parse_options -> Signature.t * string -> Term.equation parse_result
```

`parseEquation opts (sig0, input)` parses `lhs = rhs` into a sorted [`Term.equation`](../sig/TERM.md#type-equation).

### <a name="val-parsehoterm"></a>`parseHoTerm`

```sml
val parseHoTerm : ho_parse_options -> HoTerm.ho_sig * string -> HoTerm.t parse_result
```

`parseHoTerm opts (hs, input)` parses a higher-order term with mixfix, juxtaposition, and binders.

### <a name="val-parsehotermexn"></a>`parseHoTermExn`

```sml
val parseHoTermExn : ho_parse_options -> HoTerm.ho_sig * string -> HoTerm.t
```

`parseHoTermExn opts (hs, input)` parses a higher-order term or raises [`Signature.LogicError`](../sig/SIGNATURE.md#exn-logicerror).

### <a name="val-docterm"></a>`docTerm`

```sml
val docTerm : print_options -> Signature.t * Term.t -> unit Pretty.doc
```

`docTerm opts (sig0, tm)` formats `tm` as a parenthesis-minimal `unit Pretty.doc`.

### <a name="val-printterm"></a>`printTerm`

```sml
val printTerm : print_options -> Signature.t * Term.t -> string
```

`printTerm opts (sig0, tm)` renders `docTerm opts (sig0, tm)` at `#width opts`.

**Example** `let val (s, i) = Signature.addSort (Signature.empty, "i") val v = Term.Var (Term.mkVar ("x", i)) in printTerm defaultPrintOptions (s, v) = "x" end`

### <a name="val-printequation"></a>`printEquation`

```sml
val printEquation : print_options -> Signature.t * Term.equation -> string
```

`printEquation opts (sig0, eq)` renders `lhs = rhs` using `opts`.

### <a name="val-dochoterm"></a>`docHoTerm`

```sml
val docHoTerm : print_options -> HoTerm.ho_sig * HoTerm.t -> unit Pretty.doc
```

`docHoTerm opts (hs, tm)` formats a higher-order term as a `unit Pretty.doc`.

### <a name="val-printhoterm"></a>`printHoTerm`

```sml
val printHoTerm : print_options -> HoTerm.ho_sig * HoTerm.t -> string
```

`printHoTerm opts (hs, tm)` renders `docHoTerm opts (hs, tm)` at `#width opts`.

---

<sub>Generated by runedoc from lib/logic/mixfix\_sig.sml; do not edit.</sub>

# signature DOT_ERROR

[DOT](../README.md) &rsaquo; Data formats &rsaquo; **DOT_ERROR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 6 of 6 entries documented |
| Tests | not listed |
| Source | [lib/dot/dot\_error\_sig.sml](../../../../lib/dot/dot_error_sig.sml) |

## Synopsis

```sml
signature DOT_ERROR
structure DotError :> DOT_ERROR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`DotError`](../str/DotError.md) | Structured error codes, spans, and exceptions for `lib/dot`. | [lib/dot/dot\_error.sml](../../../../lib/dot/dot_error.sml) |

Structured error codes, spans, and exceptions for `lib/dot`.

## Interface

<pre>
signature DOT_ERROR =
sig
  datatype <a href="#type-error_code">error_code</a> =
      <a href="#con-lexerror">LexError</a>
    | <a href="#con-parseerror">ParseError</a>
    | <a href="#con-htmlerror">HtmlError</a>
    | <a href="#con-attrerror">AttrError</a>
    | <a href="#con-xdoterror">XdotError</a>
    | <a href="#con-docerror">DocError</a>
    | <a href="#con-grapherror">GraphError</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
    | <a href="#con-invalidargument">InvalidArgument</a>
  exception <a href="#exn-doterror">DotError</a> of {
    <a href="#fld-doterror.code">code</a> : error_code,
    <a href="#fld-doterror.message">message</a> : string,
    <a href="#fld-doterror.span">span</a> : SourcePos.span option
  }
  val <a href="#val-codetostring">codeToString</a> : error_code -&gt; string
  val <a href="#val-format">format</a> : {<a href="#fld-format.code">code</a> : error_code, <a href="#fld-format.message">message</a> : string, <a href="#fld-format.span">span</a> : SourcePos.span option} -&gt; string
  val <a href="#val-fail">fail</a> : error_code * string -&gt; 'a
  val <a href="#val-failat">failAt</a> : error_code * string * SourcePos.span -&gt; 'a
end
</pre>

### <a name="type-error_code"></a>`error_code`

```sml
datatype error_code =
    LexError
  | ParseError
  | HtmlError
  | AttrError
  | XdotError
  | DocError
  | GraphError
  | LimitExceeded
  | InvalidArgument
```

Machine-readable classification for DOT lexing, parsing, attribute, and conversion errors.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lexerror"></a>`LexError` |  | Malformed token, unterminated string, or unbalanced HTML string. |
| <a name="con-parseerror"></a>`ParseError` |  | Unexpected token or grammar violation in DOT input. |
| <a name="con-htmlerror"></a>`HtmlError` |  | Malformed HTML-like label, mismatched tag, or unknown entity. |
| <a name="con-attrerror"></a>`AttrError` |  | Invalid or out-of-range Graphviz attribute value. |
| <a name="con-xdoterror"></a>`XdotError` |  | Malformed xdot drawing operation stream. |
| <a name="con-docerror"></a>`DocError` |  | Invalid CST edit target or document mismatch. |
| <a name="con-grapherror"></a>`GraphError` |  | Incompatible graph topology or conversion failure. |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  | Input exceeded configured [`DotLimits.limits`](../sig/DOT_LIMITS.md#type-limits) resource caps. |
| <a name="con-invalidargument"></a>`InvalidArgument` |  | Caller supplied negative limits or invalid configuration. |

### <a name="exn-doterror"></a>`DotError`

```sml
exception DotError of {
  code : error_code,
  message : string,
  span : SourcePos.span option
}
```

Raised on DOT lexing, parsing, attribute, xdot, CST, or limit errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-doterror.code"></a>`code` | `error_code` |  |
| <a name="fld-doterror.message"></a>`message` | `string` |  |
| <a name="fld-doterror.span"></a>`span` | `SourcePos.span option` |  |

### <a name="val-codetostring"></a>`codeToString`

```sml
val codeToString : error_code -> string
```

`codeToString c` formats `c` as its canonical constructor name.

**Example** `DotError.codeToString DotError.ParseError = "ParseError"`

### <a name="val-format"></a>`format`

```sml
val format : {code : error_code, message : string, span : SourcePos.span option} -> string
```

`format err` formats a [`DotError`](#exn-doterror) payload with optional source position.

**Example** `DotError.format {code = DotError.LexError, message = "bad", span = NONE} = "LexError: bad"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-format.code"></a>`code` | `error_code` |  |
| <a name="fld-format.message"></a>`message` | `string` |  |
| <a name="fld-format.span"></a>`span` | `SourcePos.span option` |  |

### <a name="val-fail"></a>`fail`

```sml
val fail : error_code * string -> 'a
```

`fail (c, msg)` raises `DotError {code = c, message = msg, span = NONE}`.

**Raises** [`DotError`](#exn-doterror) always.

### <a name="val-failat"></a>`failAt`

```sml
val failAt : error_code * string * SourcePos.span -> 'a
```

`failAt (c, msg, sp)` raises `DotError {code = c, message = msg, span = SOME sp}`.

**Raises** [`DotError`](#exn-doterror) always.

---

<sub>Generated by runedoc from lib/dot/dot\_error\_sig.sml; do not edit.</sub>

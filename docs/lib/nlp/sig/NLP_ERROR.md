# signature NLP_ERROR

[Natural Language Processing](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NLP_ERROR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/nlp/nlp\_error\_sig.sml](../../../../lib/nlp/nlp_error_sig.sml) |

## Synopsis

```sml
signature NLP_ERROR
structure NlpError :> NLP_ERROR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NlpError`](../str/NlpError.md) | Structured error categories and diagnostics for lib/nlp (docs/plans/lib/nlp.md, M3). | [lib/nlp/nlp\_error.sml](../../../../lib/nlp/nlp_error.sml) |

Structured error categories and diagnostics for `lib/nlp`.

## Interface

<pre>
signature NLP_ERROR =
sig
  datatype <a href="#type-category">category</a> =
      <a href="#con-syntax">Syntax</a>
    | <a href="#con-utf8">Utf8</a>
    | <a href="#con-format">Format</a>
    | <a href="#con-vocab">Vocab</a>
    | <a href="#con-regex">Regex</a>
    | <a href="#con-affix">Affix</a>
    | <a href="#con-model">Model</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
    | <a href="#con-convergence">Convergence</a>
    | <a href="#con-unsupported">Unsupported</a>
  type <a href="#type-info">info</a> = {
    <a href="#fld-info.category">category</a> : category,
    <a href="#fld-info.message">message</a> : string,
    <a href="#fld-info.pos">pos</a> : SourcePos.pos option
  }
  exception <a href="#exn-error">Error</a> of info
  val <a href="#val-categorytostring">categoryToString</a> : category -&gt; string
  val <a href="#val-format">format</a> : info -&gt; string
  val <a href="#val-exntostring">exnToString</a> : exn -&gt; string
  val <a href="#val-fail">fail</a> : category * string -&gt; 'a
  val <a href="#val-failat">failAt</a> : category * string * SourcePos.pos -&gt; 'a
end
</pre>

### <a name="type-category"></a>`category`

```sml
datatype category =
    Syntax
  | Utf8
  | Format
  | Vocab
  | Regex
  | Affix
  | Model
  | LimitExceeded
  | Convergence
  | Unsupported
```

Machine-readable classification of errors raised across `lib/nlp`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-syntax"></a>`Syntax` |  | Malformed syntax in grammar, S-expression, or rule input. |
| <a name="con-utf8"></a>`Utf8` |  | Invalid UTF-8 byte sequence or misaligned scalar offset. |
| <a name="con-format"></a>`Format` |  | Corrupted or unsupported binary or text file format. |
| <a name="con-vocab"></a>`Vocab` |  | Missing, duplicate, or out-of-range vocabulary token. |
| <a name="con-regex"></a>`Regex` |  | Invalid regular expression pattern or step limit exceeded. |
| <a name="con-affix"></a>`Affix` |  | Malformed Hunspell affix rule or dictionary entry. |
| <a name="con-model"></a>`Model` |  | Incompatible or invalid statistical or neural model payload. |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  | Input or intermediate allocation exceeded [`NlpLimits.t`](../sig/NLP_LIMITS.md#type-t). |
| <a name="con-convergence"></a>`Convergence` |  | Iterative solver or EM trainer failed to converge. |
| <a name="con-unsupported"></a>`Unsupported` |  | Requested feature, preset, or version is unsupported. |

### <a name="type-info"></a>`info`

```sml
type info = {
  category : category,
  message : string,
  pos : SourcePos.pos option
}
```

Diagnostic payload carried by [`Error`](#exn-error), including optional source location.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-info.category"></a>`category` | `category` |  |
| <a name="fld-info.message"></a>`message` | `string` |  |
| <a name="fld-info.pos"></a>`pos` | `SourcePos.pos option` |  |

### <a name="exn-error"></a>`Error`

```sml
exception Error of info
```

Raised on parsing, encoding, resource-limit, or model errors in `lib/nlp`.

### <a name="val-categorytostring"></a>`categoryToString`

```sml
val categoryToString : category -> string
```

`categoryToString c` returns the canonical constructor name of `c`.

**Example** `NlpError.categoryToString NlpError.LimitExceeded = "LimitExceeded"`

### <a name="val-format"></a>`format`

```sml
val format : info -> string
```

`format info` renders a diagnostic payload as a single-line human message.

**Example** `NlpError.format {category = NlpError.Syntax, message = "bad token", pos = NONE} = "Syntax: bad token"`

### <a name="val-exntostring"></a>`exnToString`

```sml
val exnToString : exn -> string
```

`exnToString ex` formats [`Error`](#exn-error) payloads via [`format`](#val-format) and other exceptions via [`General.exnMessage`](../../basis/sig/GENERAL.md#val-exnmessage).

**Example** `NlpError.exnToString (NlpError.Error {category = NlpError.Vocab, message = "missing", pos = NONE}) = "Vocab: missing"`

### <a name="val-fail"></a>`fail`

```sml
val fail : category * string -> 'a
```

`fail (cat, msg)` raises `Error {category = cat, message = msg, pos = NONE}`.

**Raises** [`NlpError.Error`](#exn-error) always.

### <a name="val-failat"></a>`failAt`

```sml
val failAt : category * string * SourcePos.pos -> 'a
```

`failAt (cat, msg, p)` raises `Error {category = cat, message = msg, pos = SOME p}`.

**Raises** [`NlpError.Error`](#exn-error) always.

## See also

[`NLP_LIMITS`](../sig/NLP_LIMITS.md), [`NLP_SPAN`](../sig/NLP_SPAN.md)

---

<sub>Generated by runedoc from lib/nlp/nlp\_error\_sig.sml; do not edit.</sub>

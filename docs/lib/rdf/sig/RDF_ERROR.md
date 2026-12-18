# signature RDF_ERROR

[Resource Description Framework](../README.md) &rsaquo; XML and Web &rsaquo; **RDF_ERROR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/rdf/rdf\_error\_sig.sml](../../../../lib/rdf/rdf_error_sig.sml) |

## Synopsis

```sml
signature RDF_ERROR
structure RdfError :> RDF_ERROR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RdfError`](../str/RdfError.md) | Structured errors for lib/rdf (docs/plans/lib/rdf.md, M2). | [lib/rdf/rdf\_error.sml](../../../../lib/rdf/rdf_error.sml) |

Structured error kinds, source positions, and exception helpers for `lib/rdf`.

## Interface

<pre>
signature RDF_ERROR =
sig
  type <a href="#type-pos">pos</a> = {
    <a href="#fld-pos.line">line</a> : int,
    <a href="#fld-pos.col">col</a> : int,
    <a href="#fld-pos.offset">offset</a> : int
  }
  datatype <a href="#type-kind">kind</a> =
      <a href="#con-syntaxerror">SyntaxError</a>
    | <a href="#con-irierror">IriError</a>
    | <a href="#con-langtagerror">LangTagError</a>
    | <a href="#con-datatypeerror">DatatypeError</a>
    | <a href="#con-xmlerror">XmlError</a>
    | <a href="#con-jsonlderror">JsonLdError</a>
    | <a href="#con-canonerror">CanonError</a>
    | <a href="#con-sparqlerror">SparqlError</a>
    | <a href="#con-shaclerror">ShaclError</a>
    | <a href="#con-reasonerror">ReasonError</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
    | <a href="#con-ioerror">IoError</a>
  type <a href="#type-error">error</a> = {
    <a href="#fld-error.kind">kind</a> : kind,
    <a href="#fld-error.code">code</a> : string,
    <a href="#fld-error.pos">pos</a> : pos option,
    <a href="#fld-error.message">message</a> : string
  }
  exception <a href="#exn-error">Error</a> of error
  val <a href="#val-fail">fail</a> : kind * string * string -&gt; 'a
  val <a href="#val-failat">failAt</a> : kind * string * pos option * string -&gt; 'a
  val <a href="#val-kindtostring">kindToString</a> : kind -&gt; string
  val <a href="#val-tostring">toString</a> : error -&gt; string
end
</pre>

### <a name="type-pos"></a>`pos`

```sml
type pos = {
  line : int,
  col : int,
  offset : int
}
```

Source position (1-based line and column, 0-based byte offset).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pos.line"></a>`line` | `int` |  |
| <a name="fld-pos.col"></a>`col` | `int` |  |
| <a name="fld-pos.offset"></a>`offset` | `int` |  |

### <a name="type-kind"></a>`kind`

```sml
datatype kind =
    SyntaxError
  | IriError
  | LangTagError
  | DatatypeError
  | XmlError
  | JsonLdError
  | CanonError
  | SparqlError
  | ShaclError
  | ReasonError
  | LimitExceeded
  | IoError
```

Category of an RDF processing error.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-syntaxerror"></a>`SyntaxError` |  |  |
| <a name="con-irierror"></a>`IriError` |  |  |
| <a name="con-langtagerror"></a>`LangTagError` |  |  |
| <a name="con-datatypeerror"></a>`DatatypeError` |  |  |
| <a name="con-xmlerror"></a>`XmlError` |  |  |
| <a name="con-jsonlderror"></a>`JsonLdError` |  |  |
| <a name="con-canonerror"></a>`CanonError` |  |  |
| <a name="con-sparqlerror"></a>`SparqlError` |  |  |
| <a name="con-shaclerror"></a>`ShaclError` |  |  |
| <a name="con-reasonerror"></a>`ReasonError` |  |  |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  |  |
| <a name="con-ioerror"></a>`IoError` |  |  |

### <a name="type-error"></a>`error`

```sml
type error = {
  kind : kind,
  code : string,
  pos : pos option,
  message : string
}
```

Detailed error record carried by [`Error`](#exn-error).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-error.kind"></a>`kind` | `kind` |  |
| <a name="fld-error.code"></a>`code` | `string` |  |
| <a name="fld-error.pos"></a>`pos` | `pos option` |  |
| <a name="fld-error.message"></a>`message` | `string` |  |

### <a name="exn-error"></a>`Error`

```sml
exception Error of error
```

Raised on any RDF parse, validation, canonicalization, query, or limit failure.

### <a name="val-fail"></a>`fail`

```sml
val fail : kind * string * string -> 'a
```

`fail (kind, code, msg)` raises [`Error`](#exn-error) with `pos = NONE`.

### <a name="val-failat"></a>`failAt`

```sml
val failAt : kind * string * pos option * string -> 'a
```

`failAt (kind, code, pos, msg)` raises [`Error`](#exn-error) with explicit source position `pos`.

### <a name="val-kindtostring"></a>`kindToString`

```sml
val kindToString : kind -> string
```

`kindToString k` returns a short lowercase name for error kind `k`.

**Example** `RdfError.kindToString RdfError.SyntaxError = "syntax-error"`

### <a name="val-tostring"></a>`toString`

```sml
val toString : error -> string
```

`toString e` formats `e` as a concise single-line diagnostic string.

**Example** `RdfError.toString {kind = RdfError.IriError, code = "RDF-IRI-001", pos = NONE, message = "bad iri"} = "[RDF-IRI-001] bad iri"`

## See also

[`RDF_LIMITS`](../sig/RDF_LIMITS.md), [`RDF_TERM`](../sig/RDF_TERM.md)

---

<sub>Generated by runedoc from lib/rdf/rdf\_error\_sig.sml; do not edit.</sub>

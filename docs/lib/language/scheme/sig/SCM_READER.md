# signature SCM_READER

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **SCM_READER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/language/scheme/syntax/scm\_reader\_sig.sml](../../../../../lib/language/scheme/syntax/scm_reader_sig.sml) |

## Synopsis

```sml
signature SCM_READER
structure ScmReader :> SCM_READER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ScmReader`](../str/ScmReader.md) |  | [lib/language/scheme/syntax/scm\_reader.sml](../../../../../lib/language/scheme/syntax/scm_reader.sml) |

Multi-standard Scheme datum reader (IEEE 1178-1990, R4RS, R5RS, R6RS,
R7RS-small) (docs/plans/language/scheme.md, M4).

Parses tokens from [`ScmLexer`](../str/ScmLexer.md) into spanned or unspanned [`ScmDatum`](../str/ScmDatum.md)
values, resolving R7RS `#n=`/`#n#` datum labels (rejecting duplicate,
forward, and self-referential labels), enforcing dialect rules for `[...]`,
`#u8(`/`#vu8(`, and `#;` datum comments, and converting decimal flonums
accurately via Clinger (1990) exact rational conversion.

## Contents

[Errors and streams](#errors-and-streams) &middot;
[Reading datums](#reading-datums) &middot;
[Numeric literal conversion and diagnostics](#numeric-literal-conversion-and-diagnostics)

## Interface

<pre>
signature SCM_READER =
sig
  exception <a href="#exn-readerror">ReadError</a> of ScmSource.span * string
  type <a href="#type-stream">stream</a>
  val <a href="#val-openstring">openString</a> : ScmDialect.config * string * string -&gt; stream
  val <a href="#val-openinstream">openInStream</a> : ScmDialect.config * string * TextIO.instream -&gt; stream
  val <a href="#val-readonespanned">readOneSpanned</a> : stream -&gt; ScmDatum.spanned option * stream
  val <a href="#val-readone">readOne</a> : stream -&gt; (ScmDatum.datum * ScmSource.span) option * stream
  val <a href="#val-readspanned">readSpanned</a> : ScmDialect.config * string * string -&gt; ScmDatum.spanned list
  val <a href="#val-readdatum">readDatum</a> : ScmDialect.config * string * string -&gt; (ScmDatum.datum * ScmSource.span) list
  val <a href="#val-parsenumber">parseNumber</a> : ScmDialect.std * string -&gt; ScmDatum.num_lit option
  val <a href="#val-formaterror">formatError</a> : ScmSource.span * string -&gt; string
end
</pre>

## Errors and streams

### <a name="exn-readerror"></a>`ReadError`

```sml
exception ReadError of ScmSource.span * string
```

Raised on any lexical or syntactic error while reading a datum.

### <a name="type-stream"></a>`stream`

```sml
type stream
```

Streaming reader state preserving `#!fold-case` across top-level datums.

### <a name="val-openstring"></a>`openString`

```sml
val openString : ScmDialect.config * string * string -> stream
```

`openString (cfg, file, src)` opens a streaming reader over UTF-8 string
`src` with source file name `file` and dialect configuration `cfg`.

### <a name="val-openinstream"></a>`openInStream`

```sml
val openInStream : ScmDialect.config * string * TextIO.instream -> stream
```

`openInStream (cfg, file, ins)` opens a streaming reader over `ins`.

## Reading datums

### <a name="val-readonespanned"></a>`readOneSpanned`

```sml
val readOneSpanned : stream -> ScmDatum.spanned option * stream
```

`readOneSpanned strm` reads the next top-level spanned datum, or `NONE` at
end of input, returning the advanced stream.

**Raises** [`ReadError`](#exn-readerror) on lexical, syntactic, or datum-label errors.

### <a name="val-readone"></a>`readOne`

```sml
val readOne : stream -> (ScmDatum.datum * ScmSource.span) option * stream
```

`readOne strm` reads the next top-level `(datum, span)` pair, or `NONE` at
end of input, returning the advanced stream.

**Raises** [`ReadError`](#exn-readerror) on lexical, syntactic, or datum-label errors.

### <a name="val-readspanned"></a>`readSpanned`

```sml
val readSpanned : ScmDialect.config * string * string -> ScmDatum.spanned list
```

`readSpanned (cfg, file, src)` reads all top-level spanned datums in `src`.

**Raises** [`ReadError`](#exn-readerror) on lexical, syntactic, or datum-label errors.

### <a name="val-readdatum"></a>`readDatum`

```sml
val readDatum : ScmDialect.config * string * string -> (ScmDatum.datum * ScmSource.span) list
```

`readDatum (cfg, file, src)` reads all top-level `(datum, span)` pairs in
`src`.

**Raises** [`ReadError`](#exn-readerror) on lexical, syntactic, or datum-label errors.

## Numeric literal conversion and diagnostics

### <a name="val-parsenumber"></a>`parseNumber`

```sml
val parseNumber : ScmDialect.std * string -> ScmDatum.num_lit option
```

`parseNumber (std, s)` parses Scheme numeric literal `s` under standard
`std`, returning `NONE` if malformed, non-finite with `#e`, or zero
denominator.

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : ScmSource.span * string -> string
```

`formatError (sp, msg)` formats a reader diagnostic as `FILE:LINE:COL: read error: MSG`.

---

<sub>Generated by runedoc from lib/language/scheme/syntax/scm\_reader\_sig.sml; do not edit.</sub>

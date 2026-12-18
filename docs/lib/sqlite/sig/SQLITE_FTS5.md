# signature SQLITE_FTS5

[SQLite 3 database engine](../README.md) &rsaquo; Databases &rsaquo; **SQLITE_FTS5**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/sqlite/sqlite\_fts5\_sig.sml](../../../../lib/sqlite/sqlite_fts5_sig.sml) |

## Synopsis

```sml
signature SQLITE_FTS5
structure SqliteFts5 :> SQLITE_FTS5
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SqliteFts5`](../str/SqliteFts5.md) | SQLite FTS5 Full-Text Search virtual table module with binary-compatible shadow tables (`%_data`, `%_idx`, `%_content`, `%_docsize`, `%_config`), built-in tokenizers, query parser, BM25 ranking, `highlight`, and `snippet`. | [lib/sqlite/sqlite\_fts5.sml](../../../../lib/sqlite/sqlite_fts5.sml) |

SQLite FTS5 Full-Text Search virtual table module with binary-compatible
shadow tables (`%_data`, `%_idx`, `%_content`, `%_docsize`, `%_config`),
built-in tokenizers, BM25 ranking, `highlight`, and `snippet`.

## Interface

<pre>
signature SQLITE_FTS5 =
sig
  type <a href="#type-token">token</a> =
    {<a href="#fld-token.text">text</a> : string,
     <a href="#fld-token.startbyte">startByte</a> : int,
     <a href="#fld-token.endbyte">endByte</a> : int,
     <a href="#fld-token.colocated">colocated</a> : bool}
  type <a href="#type-tokenizer">tokenizer</a> =
    {<a href="#fld-tokenizer.name">name</a> : string,
     <a href="#fld-tokenizer.tokenize">tokenize</a> : string -&gt; token list}
  val <a href="#val-unicode61tokenizer">unicode61Tokenizer</a> :
    {<a href="#fld-unicode61tokenizer.removediacritics">removeDiacritics</a> : int, <a href="#fld-unicode61tokenizer.tokenchars">tokenChars</a> : string, <a href="#fld-unicode61tokenizer.separators">separators</a> : string} -&gt; tokenizer
  val <a href="#val-asciitokenizer">asciiTokenizer</a> : {<a href="#fld-asciitokenizer.tokenchars">tokenChars</a> : string, <a href="#fld-asciitokenizer.separators">separators</a> : string} -&gt; tokenizer
  val <a href="#val-portertokenizer">porterTokenizer</a> : tokenizer -&gt; tokenizer
  val <a href="#val-trigramtokenizer">trigramTokenizer</a> : {<a href="#fld-trigramtokenizer.casesensitive">caseSensitive</a> : bool} -&gt; tokenizer
  val <a href="#val-moduleimpl">moduleImpl</a> : tokenizer list -&gt; SqliteVtab.module_impl
end
</pre>

### <a name="type-token"></a>`token`

```sml
type token =
  {text : string,
   startByte : int,
   endByte : int,
   colocated : bool}
```

A single token emitted by an FTS5 tokenizer with UTF-8 byte offsets.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-token.text"></a>`text` | `string` |  |
| <a name="fld-token.startbyte"></a>`startByte` | `int` |  |
| <a name="fld-token.endbyte"></a>`endByte` | `int` |  |
| <a name="fld-token.colocated"></a>`colocated` | `bool` |  |

### <a name="type-tokenizer"></a>`tokenizer`

```sml
type tokenizer =
  {name : string,
   tokenize : string -> token list}
```

Pluggable FTS5 tokenizer specification.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tokenizer.name"></a>`name` | `string` |  |
| <a name="fld-tokenizer.tokenize"></a>`tokenize` | `string -> token list` |  |

### <a name="val-unicode61tokenizer"></a>`unicode61Tokenizer`

```sml
val unicode61Tokenizer :
  {removeDiacritics : int, tokenChars : string, separators : string} -> tokenizer
```

`unicode61Tokenizer opts` builds the default SQLite FTS5 `unicode61`
tokenizer with configurable diacritic removal (`0`, `1`, or `2`), extra
`tokenChars`, and `separators`.

**Example** `#name (SqliteFts5.unicode61Tokenizer {removeDiacritics = 1, tokenChars = "", separators = ""}) = "unicode61"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-unicode61tokenizer.removediacritics"></a>`removeDiacritics` | `int` |  |
| <a name="fld-unicode61tokenizer.tokenchars"></a>`tokenChars` | `string` |  |
| <a name="fld-unicode61tokenizer.separators"></a>`separators` | `string` |  |

### <a name="val-asciitokenizer"></a>`asciiTokenizer`

```sml
val asciiTokenizer : {tokenChars : string, separators : string} -> tokenizer
```

`asciiTokenizer opts` builds the FTS5 ASCII-only case-folding tokenizer.

**Example** `#name (SqliteFts5.asciiTokenizer {tokenChars = "", separators = ""}) = "ascii"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asciitokenizer.tokenchars"></a>`tokenChars` | `string` |  |
| <a name="fld-asciitokenizer.separators"></a>`separators` | `string` |  |

### <a name="val-portertokenizer"></a>`porterTokenizer`

```sml
val porterTokenizer : tokenizer -> tokenizer
```

`porterTokenizer base` wraps `base` with the Porter English stemmer.

**Example** `#name (SqliteFts5.porterTokenizer (SqliteFts5.asciiTokenizer {tokenChars = "", separators = ""})) = "porter"`

### <a name="val-trigramtokenizer"></a>`trigramTokenizer`

```sml
val trigramTokenizer : {caseSensitive : bool} -> tokenizer
```

`trigramTokenizer {caseSensitive}` builds the FTS5 3-character substring
tokenizer supporting `LIKE` and [`GLOB`](../../collections/sig/GLOB.md) acceleration.

**Example** `#name (SqliteFts5.trigramTokenizer {caseSensitive = false}) = "trigram"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trigramtokenizer.casesensitive"></a>`caseSensitive` | `bool` |  |

### <a name="val-moduleimpl"></a>`moduleImpl`

```sml
val moduleImpl : tokenizer list -> SqliteVtab.module_impl
```

`moduleImpl extraTokenizers` constructs the `fts5` virtual table module
registered by default on every [`Sqlite.db`](../sig/SQLITE.md#type-db) connection.

---

<sub>Generated by runedoc from lib/sqlite/sqlite\_fts5\_sig.sml; do not edit.</sub>

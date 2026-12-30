# signature DOT_LEX

[DOT](../README.md) &rsaquo; Data formats &rsaquo; **DOT_LEX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 5 of 5 entries documented |
| Tests | not listed |
| Source | [lib/dot/dot\_lex\_sig.sml](../../../../lib/dot/dot_lex_sig.sml) |

## Synopsis

```sml
signature DOT_LEX
structure DotLex :> DOT_LEX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`DotLex`](../str/DotLex.md) | Lexer for the Graphviz DOT language. | [lib/dot/dot\_lex.sml](../../../../lib/dot/dot_lex.sml) |

Lexer for the Graphviz DOT language with spans and byte offsets.

Supports keywords, unquoted and UTF-8 identifiers, numerals, double-quoted
strings with line continuation and escapes, balanced HTML-like strings,
and C/C++/\# comments.

## Interface

<pre>
signature DOT_LEX =
sig
  datatype <a href="#type-token_kind">token_kind</a> =
      <a href="#con-kwstrict">KwStrict</a>
    | <a href="#con-kwgraph">KwGraph</a>
    | <a href="#con-kwdigraph">KwDigraph</a>
    | <a href="#con-kwnode">KwNode</a>
    | <a href="#con-kwedge">KwEdge</a>
    | <a href="#con-kwsubgraph">KwSubgraph</a>
    | <a href="#con-identtok">IdentTok</a> of string
    | <a href="#con-numeraltok">NumeralTok</a> of string
    | <a href="#con-quotedtok">QuotedTok</a> of string
    | <a href="#con-htmltok">HtmlTok</a> of string
    | <a href="#con-directedop">DirectedOp</a>
    | <a href="#con-undirectedop">UndirectedOp</a>
    | <a href="#con-lbrace">LBrace</a>
    | <a href="#con-rbrace">RBrace</a>
    | <a href="#con-lbracket">LBracket</a>
    | <a href="#con-rbracket">RBracket</a>
    | <a href="#con-colon">Colon</a>
    | <a href="#con-semi">Semi</a>
    | <a href="#con-comma">Comma</a>
    | <a href="#con-equal">Equal</a>
    | <a href="#con-plus">Plus</a>
    | <a href="#con-eof">Eof</a>
  type <a href="#type-token">token</a> = {
    <a href="#fld-token.kind">kind</a> : token_kind,
    <a href="#fld-token.span">span</a> : SourcePos.span,
    <a href="#fld-token.startbyte">startByte</a> : int,
    <a href="#fld-token.endbyte">endByte</a> : int
  }
  val <a href="#val-lex">lex</a> : string -&gt; token list
  val <a href="#val-lexwithlimits">lexWithLimits</a> : DotLimits.limits -&gt; string -&gt; token list
  val <a href="#val-tokentostring">tokenToString</a> : token_kind -&gt; string
end
</pre>

### <a name="type-token_kind"></a>`token_kind`

```sml
datatype token_kind =
    KwStrict
  | KwGraph
  | KwDigraph
  | KwNode
  | KwEdge
  | KwSubgraph
  | IdentTok of string
  | NumeralTok of string
  | QuotedTok of string
  | HtmlTok of string
  | DirectedOp
  | UndirectedOp
  | LBrace
  | RBrace
  | LBracket
  | RBracket
  | Colon
  | Semi
  | Comma
  | Equal
  | Plus
  | Eof
```

Lexical token categories of the Graphviz DOT grammar.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-kwstrict"></a>`KwStrict` |  |  |
| <a name="con-kwgraph"></a>`KwGraph` |  |  |
| <a name="con-kwdigraph"></a>`KwDigraph` |  |  |
| <a name="con-kwnode"></a>`KwNode` |  |  |
| <a name="con-kwedge"></a>`KwEdge` |  |  |
| <a name="con-kwsubgraph"></a>`KwSubgraph` |  |  |
| <a name="con-identtok"></a>`IdentTok` | `string` |  |
| <a name="con-numeraltok"></a>`NumeralTok` | `string` |  |
| <a name="con-quotedtok"></a>`QuotedTok` | `string` |  |
| <a name="con-htmltok"></a>`HtmlTok` | `string` |  |
| <a name="con-directedop"></a>`DirectedOp` |  |  |
| <a name="con-undirectedop"></a>`UndirectedOp` |  |  |
| <a name="con-lbrace"></a>`LBrace` |  |  |
| <a name="con-rbrace"></a>`RBrace` |  |  |
| <a name="con-lbracket"></a>`LBracket` |  |  |
| <a name="con-rbracket"></a>`RBracket` |  |  |
| <a name="con-colon"></a>`Colon` |  |  |
| <a name="con-semi"></a>`Semi` |  |  |
| <a name="con-comma"></a>`Comma` |  |  |
| <a name="con-equal"></a>`Equal` |  |  |
| <a name="con-plus"></a>`Plus` |  |  |
| <a name="con-eof"></a>`Eof` |  |  |

### <a name="type-token"></a>`token`

```sml
type token = {
  kind : token_kind,
  span : SourcePos.span,
  startByte : int,
  endByte : int
}
```

A lexed DOT token with source span and exact byte offsets `[startByte, endByte)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-token.kind"></a>`kind` | `token_kind` |  |
| <a name="fld-token.span"></a>`span` | `SourcePos.span` |  |
| <a name="fld-token.startbyte"></a>`startByte` | `int` |  |
| <a name="fld-token.endbyte"></a>`endByte` | `int` |  |

### <a name="val-lex"></a>`lex`

```sml
val lex : string -> token list
```

`lex src` tokenizes `src` under [`DotLimits.defaultLimits`](../sig/DOT_LIMITS.md#val-defaultlimits).

**Raises** [`DotError.DotError`](../sig/DOT_ERROR.md#exn-doterror) on lexical errors or exceeded limits.

**Example** `length (DotLex.lex "digraph G { }") = 5`

### <a name="val-lexwithlimits"></a>`lexWithLimits`

```sml
val lexWithLimits : DotLimits.limits -> string -> token list
```

`lexWithLimits lim src` tokenizes `src` while enforcing `lim`.

**Raises** [`DotError.DotError`](../sig/DOT_ERROR.md#exn-doterror) on lexical errors or exceeded limits.

### <a name="val-tokentostring"></a>`tokenToString`

```sml
val tokenToString : token_kind -> string
```

`tokenToString k` renders a human-readable description of token kind `k`.

**Example** `DotLex.tokenToString DotLex.DirectedOp = "->"`

---

<sub>Generated by runedoc from lib/dot/dot\_lex\_sig.sml; do not edit.</sub>

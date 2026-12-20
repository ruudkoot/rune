# signature SCM_LEXER

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **SCM_LEXER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/language/scheme/syntax/scm\_lexer\_sig.sml](../../../../../lib/language/scheme/syntax/scm_lexer_sig.sml) |

## Synopsis

```sml
signature SCM_LEXER
structure ScmLexer :> SCM_LEXER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ScmLexer`](../str/ScmLexer.md) |  | [lib/language/scheme/syntax/scm\_lexer.sml](../../../../../lib/language/scheme/syntax/scm_lexer.sml) |

Dialect-aware UTF-8 lexer for Scheme standards (IEEE 1178-1990,
R4RS, R5RS, R6RS, R7RS-small) (docs/plans/language/scheme.md, M4).

Produces spanned tokens across all five standards, handling `#!fold-case`
/ `#!no-fold-case` / `#!r6rs` directives, `;` and nested `#|...|#`
comments, `#;` datum comment markers, `|...|` escaped symbols, `\xHEX;`
scalar escapes, `[...]` R6RS brackets, `#u8(`/`#vu8(`, `#n=`/`#n#` datum
labels, and the full Scheme numeric token syntax.

## Contents

[Tokens and errors](#tokens-and-errors) &middot;
[Lexer state and operations](#lexer-state-and-operations)

## Interface

<pre>
signature SCM_LEXER =
sig
  datatype <a href="#type-token_kind">token_kind</a> =
      <a href="#con-toklparen">TokLParen</a>
    | <a href="#con-tokrparen">TokRParen</a>
    | <a href="#con-toklbrack">TokLBrack</a>
    | <a href="#con-tokrbrack">TokRBrack</a>
    | <a href="#con-tokvecopen">TokVecOpen</a>
    | <a href="#con-tokbytevecopen">TokBytevecOpen</a>
    | <a href="#con-tokdot">TokDot</a>
    | <a href="#con-tokquote">TokQuote</a>
    | <a href="#con-tokquasiquote">TokQuasiquote</a>
    | <a href="#con-tokunquote">TokUnquote</a>
    | <a href="#con-tokunquotesplicing">TokUnquoteSplicing</a>
    | <a href="#con-toksyntax">TokSyntax</a>
    | <a href="#con-tokquasisyntax">TokQuasisyntax</a>
    | <a href="#con-tokunsyntax">TokUnsyntax</a>
    | <a href="#con-tokunsyntaxsplicing">TokUnsyntaxSplicing</a>
    | <a href="#con-tokdatumcomment">TokDatumComment</a>
    | <a href="#con-tokbool">TokBool</a> of bool
    | <a href="#con-tokchar">TokChar</a> of int
    | <a href="#con-tokstring">TokString</a> of string
    | <a href="#con-tokident">TokIdent</a> of string
    | <a href="#con-toknumber">TokNumber</a> of string
    | <a href="#con-toklabeldef">TokLabelDef</a> of int
    | <a href="#con-toklabelref">TokLabelRef</a> of int
    | <a href="#con-tokeof">TokEof</a>
  type <a href="#type-token">token</a> = {<a href="#fld-token.kind">kind</a> : token_kind, <a href="#fld-token.span">span</a> : ScmSource.span}
  exception <a href="#exn-lexerror">LexError</a> of ScmSource.span * string
  type <a href="#type-state">state</a>
  val <a href="#val-init">init</a> : ScmDialect.config * string * string -&gt; state
  val <a href="#val-nexttoken">nextToken</a> : state -&gt; token * state
  val <a href="#val-tokenize">tokenize</a> : ScmDialect.config * string * string -&gt; token list
  val <a href="#val-isfoldcase">isFoldCase</a> : state -&gt; bool
  val <a href="#val-isdelimiter">isDelimiter</a> : ScmDialect.std * int -&gt; bool
  val <a href="#val-isvalidnumber">isValidNumber</a> : ScmDialect.std * string -&gt; bool
  val <a href="#val-isvalidbareident">isValidBareIdent</a> : ScmDialect.std * string -&gt; bool
  val <a href="#val-tokentostring">tokenToString</a> : token -&gt; string
end
</pre>

## Tokens and errors

### <a name="type-token_kind"></a>`token_kind`

```sml
datatype token_kind =
    TokLParen
  | TokRParen
  | TokLBrack
  | TokRBrack
  | TokVecOpen
  | TokBytevecOpen
  | TokDot
  | TokQuote
  | TokQuasiquote
  | TokUnquote
  | TokUnquoteSplicing
  | TokSyntax
  | TokQuasisyntax
  | TokUnsyntax
  | TokUnsyntaxSplicing
  | TokDatumComment
  | TokBool of bool
  | TokChar of int
  | TokString of string
  | TokIdent of string
  | TokNumber of string
  | TokLabelDef of int
  | TokLabelRef of int
  | TokEof
```

Classification of a Scheme lexical token.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-toklparen"></a>`TokLParen` |  |  |
| <a name="con-tokrparen"></a>`TokRParen` |  |  |
| <a name="con-toklbrack"></a>`TokLBrack` |  |  |
| <a name="con-tokrbrack"></a>`TokRBrack` |  |  |
| <a name="con-tokvecopen"></a>`TokVecOpen` |  |  |
| <a name="con-tokbytevecopen"></a>`TokBytevecOpen` |  |  |
| <a name="con-tokdot"></a>`TokDot` |  |  |
| <a name="con-tokquote"></a>`TokQuote` |  |  |
| <a name="con-tokquasiquote"></a>`TokQuasiquote` |  |  |
| <a name="con-tokunquote"></a>`TokUnquote` |  |  |
| <a name="con-tokunquotesplicing"></a>`TokUnquoteSplicing` |  |  |
| <a name="con-toksyntax"></a>`TokSyntax` |  |  |
| <a name="con-tokquasisyntax"></a>`TokQuasisyntax` |  |  |
| <a name="con-tokunsyntax"></a>`TokUnsyntax` |  |  |
| <a name="con-tokunsyntaxsplicing"></a>`TokUnsyntaxSplicing` |  |  |
| <a name="con-tokdatumcomment"></a>`TokDatumComment` |  |  |
| <a name="con-tokbool"></a>`TokBool` | `bool` |  |
| <a name="con-tokchar"></a>`TokChar` | `int` |  |
| <a name="con-tokstring"></a>`TokString` | `string` |  |
| <a name="con-tokident"></a>`TokIdent` | `string` |  |
| <a name="con-toknumber"></a>`TokNumber` | `string` |  |
| <a name="con-toklabeldef"></a>`TokLabelDef` | `int` |  |
| <a name="con-toklabelref"></a>`TokLabelRef` | `int` |  |
| <a name="con-tokeof"></a>`TokEof` |  |  |

### <a name="type-token"></a>`token`

```sml
type token = {kind : token_kind, span : ScmSource.span}
```

A token together with its source span.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-token.kind"></a>`kind` | `token_kind` |  |
| <a name="fld-token.span"></a>`span` | `ScmSource.span` |  |

### <a name="exn-lexerror"></a>`LexError`

```sml
exception LexError of ScmSource.span * string
```

Raised on any lexical error, carrying its source span and message.

## Lexer state and operations

### <a name="type-state"></a>`state`

```sml
type state
```

Immutable UTF-8 lexer cursor state, including active case-folding mode.

### <a name="val-init"></a>`init`

```sml
val init : ScmDialect.config * string * string -> state
```

`init (cfg, file, src)` initializes a lexer over UTF-8 source `src`
for file name `file` and dialect configuration `cfg`.

### <a name="val-nexttoken"></a>`nextToken`

```sml
val nextToken : state -> token * state
```

`nextToken st` returns `(tok, st')`, the next token and updated lexer state.

**Raises** [`LexError`](#exn-lexerror) on any invalid lexical construct or ill-formed UTF-8.

### <a name="val-tokenize"></a>`tokenize`

```sml
val tokenize : ScmDialect.config * string * string -> token list
```

`tokenize (cfg, file, src)` lexes the entire input `src` and returns all
non-EOF tokens in order.

**Raises** [`LexError`](#exn-lexerror) on any invalid lexical construct or ill-formed UTF-8.

### <a name="val-isfoldcase"></a>`isFoldCase`

```sml
val isFoldCase : state -> bool
```

`isFoldCase st` returns whether identifier case folding is currently
enabled in `st`.

### <a name="val-isdelimiter"></a>`isDelimiter`

```sml
val isDelimiter : ScmDialect.std * int -> bool
```

`isDelimiter (std, cp)` returns `true` iff Unicode scalar `cp` is a token
delimiter in standard `std`.

### <a name="val-isvalidnumber"></a>`isValidNumber`

```sml
val isValidNumber : ScmDialect.std * string -> bool
```

`isValidNumber (std, s)` returns `true` iff `s` is syntactically a valid
Scheme number literal in standard `std`.

### <a name="val-isvalidbareident"></a>`isValidBareIdent`

```sml
val isValidBareIdent : ScmDialect.std * string -> bool
```

`isValidBareIdent (std, s)` returns `true` iff `s` is a valid unquoted
Scheme identifier in standard `std`.

### <a name="val-tokentostring"></a>`tokenToString`

```sml
val tokenToString : token -> string
```

`tokenToString tok` formats `tok` for diagnostics and `--dump-tokens`.

---

<sub>Generated by runedoc from lib/language/scheme/syntax/scm\_lexer\_sig.sml; do not edit.</sub>

# signature CSS_SYNTAX

[CSS](../README.md) &rsaquo; Text and terminals &rsaquo; **CSS_SYNTAX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/css/css\_syntax\_sig.sml](../../../../lib/css/css_syntax_sig.sml) |

## Synopsis

```sml
signature CSS_SYNTAX
structure CssSyntax : CSS_SYNTAX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CssSyntax`](../str/CssSyntax.md) |  | [lib/css/css\_syntax.sml](../../../../lib/css/css_syntax.sml) |

CSS Syntax Level 3 tokenization, error-recovering parsing, and lossless,
minified, and pretty-printed serialization.

Follows W3C CSS Syntax Module Level 3 input stream preprocessing (section
3\.3), full tokenization with `\XXXXXX` hex escape decoding, component-value
tree construction, declaration-list error recovery, and `!important`
parsing. All numeric formatters emit ASCII `-` rather than SML `~`.

## Contents

[Tokens and spans](#tokens-and-spans) &middot;
[Component values, declarations, and rules](#component-values-declarations-and-rules) &middot;
[Tokenization and parsing](#tokenization-and-parsing) &middot;
[Serialization](#serialization)

## Interface

<pre>
signature CSS_SYNTAX =
sig
  type <a href="#type-span">span</a> = {<a href="#fld-span.startbyte">startByte</a> : int, <a href="#fld-span.endbyte">endByte</a> : int, <a href="#fld-span.line">line</a> : int, <a href="#fld-span.col">col</a> : int}
  datatype <a href="#type-token">token</a> =
      <a href="#con-ident">Ident</a> of string
    | <a href="#con-function">Function</a> of string
    | <a href="#con-atkeyword">AtKeyword</a> of string
    | <a href="#con-hash">Hash</a> of {<a href="#fld-hash.value">value</a> : string, <a href="#fld-hash.isid">isId</a> : bool}
    | <a href="#con-string">String</a> of string
    | <a href="#con-badstring">BadString</a> of string
    | <a href="#con-url">Url</a> of string
    | <a href="#con-badurl">BadUrl</a> of string
    | <a href="#con-delim">Delim</a> of char
    | <a href="#con-number">Number</a> of {<a href="#fld-number.value">value</a> : real, <a href="#fld-number.repr">repr</a> : string, <a href="#fld-number.isinteger">isInteger</a> : bool}
    | <a href="#con-percentage">Percentage</a> of {<a href="#fld-percentage.value">value</a> : real, <a href="#fld-percentage.repr">repr</a> : string}
    | <a href="#con-dimension">Dimension</a> of {<a href="#fld-dimension.value">value</a> : real, <a href="#fld-dimension.repr">repr</a> : string, <a href="#fld-dimension.isinteger">isInteger</a> : bool, <a href="#fld-dimension.unit">unit</a> : string}
    | <a href="#con-whitespace">Whitespace</a>
    | <a href="#con-cdo">Cdo</a>
    | <a href="#con-cdc">Cdc</a>
    | <a href="#con-colon">Colon</a>
    | <a href="#con-semicolon">Semicolon</a>
    | <a href="#con-comma">Comma</a>
    | <a href="#con-lbracket">LBracket</a> | <a href="#con-rbracket">RBracket</a>
    | <a href="#con-lparen">LParen</a> | <a href="#con-rparen">RParen</a>
    | <a href="#con-lbrace">LBrace</a> | <a href="#con-rbrace">RBrace</a>
  type <a href="#type-spanned_token">spanned_token</a> = {<a href="#fld-spanned_token.token">token</a> : token, <a href="#fld-spanned_token.span">span</a> : span}
  datatype <a href="#type-component_value">component_value</a> =
      <a href="#con-token">Token</a> of token
    | <a href="#con-curlyblock">CurlyBlock</a> of component_value list
    | <a href="#con-parenblock">ParenBlock</a> of component_value list
    | <a href="#con-bracketblock">BracketBlock</a> of component_value list
    | <a href="#con-functionblock">FunctionBlock</a> of {<a href="#fld-functionblock.name">name</a> : string, <a href="#fld-functionblock.args">args</a> : component_value list}
  type <a href="#type-declaration">declaration</a> = {
    <a href="#fld-declaration.name">name</a> : string,
    <a href="#fld-declaration.value">value</a> : component_value list,
    <a href="#fld-declaration.important">important</a> : bool
  }
  datatype <a href="#type-rule">rule</a> =
      <a href="#con-qualifiedrule">QualifiedRule</a> of {
        <a href="#fld-qualifiedrule.prelude">prelude</a> : component_value list,
        <a href="#fld-qualifiedrule.block">block</a> : component_value list
      }
    | <a href="#con-atrule">AtRule</a> of {
        <a href="#fld-atrule.name">name</a> : string,
        <a href="#fld-atrule.prelude">prelude</a> : component_value list,
        <a href="#fld-atrule.block">block</a> : component_value list option
      }
  datatype <a href="#type-decl_item">decl_item</a> =
      <a href="#con-decl">Decl</a> of declaration
    | <a href="#con-nestedatrule">NestedAtRule</a> of {
        <a href="#fld-nestedatrule.name">name</a> : string,
        <a href="#fld-nestedatrule.prelude">prelude</a> : component_value list,
        <a href="#fld-nestedatrule.block">block</a> : component_value list option
      }
  type <a href="#type-stylesheet">stylesheet</a> = rule list
  val <a href="#val-tokenize">tokenize</a> : string -&gt; spanned_token list
  val <a href="#val-parsecomponentvalues">parseComponentValues</a> : string -&gt; component_value list
  val <a href="#val-parsedeclarationlist">parseDeclarationList</a> : string -&gt; decl_item list
  val <a href="#val-parsedeclarations">parseDeclarations</a> : string -&gt; declaration list
  val <a href="#val-parsestylesheet">parseStylesheet</a> : string -&gt; stylesheet
  val <a href="#val-formatvalues">formatValues</a> : component_value list -&gt; string
  val <a href="#val-formatdeclarations">formatDeclarations</a> : declaration list -&gt; string
  val <a href="#val-formatstylesheet">formatStylesheet</a> : stylesheet -&gt; string
  val <a href="#val-minifystylesheet">minifyStylesheet</a> : stylesheet -&gt; string
  val <a href="#val-prettystylesheet">prettyStylesheet</a> : int -&gt; stylesheet -&gt; string
end
</pre>

## Tokens and spans

### <a name="type-span"></a>`span`

```sml
type span = {startByte : int, endByte : int, line : int, col : int}
```

Source location of a token: 0-based byte offsets in the original input and
1-based line and column numbers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-span.startbyte"></a>`startByte` | `int` |  |
| <a name="fld-span.endbyte"></a>`endByte` | `int` |  |
| <a name="fld-span.line"></a>`line` | `int` |  |
| <a name="fld-span.col"></a>`col` | `int` |  |

### <a name="type-token"></a>`token`

```sml
datatype token =
    Ident of string
  | Function of string
  | AtKeyword of string
  | Hash of {value : string, isId : bool}
  | String of string
  | BadString of string
  | Url of string
  | BadUrl of string
  | Delim of char
  | Number of {value : real, repr : string, isInteger : bool}
  | Percentage of {value : real, repr : string}
  | Dimension of {value : real, repr : string, isInteger : bool, unit : string}
  | Whitespace
  | Cdo
  | Cdc
  | Colon
  | Semicolon
  | Comma
  | LBracket | RBracket
  | LParen | RParen
  | LBrace | RBrace
```

Lexical tokens defined by CSS Syntax Module Level 3.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ident"></a>`Ident` | `string` |  |
| <a name="con-function"></a>`Function` | `string` |  |
| <a name="con-atkeyword"></a>`AtKeyword` | `string` |  |
| <a name="con-hash"></a>`Hash` | `{value : string, isId : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hash.value"></a>`value` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hash.isid"></a>`isId` | `bool` |  |
| <a name="con-string"></a>`String` | `string` |  |
| <a name="con-badstring"></a>`BadString` | `string` |  |
| <a name="con-url"></a>`Url` | `string` |  |
| <a name="con-badurl"></a>`BadUrl` | `string` |  |
| <a name="con-delim"></a>`Delim` | `char` |  |
| <a name="con-number"></a>`Number` | `{value : real, repr : string, isInteger : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-number.value"></a>`value` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-number.repr"></a>`repr` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-number.isinteger"></a>`isInteger` | `bool` |  |
| <a name="con-percentage"></a>`Percentage` | `{value : real, repr : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-percentage.value"></a>`value` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-percentage.repr"></a>`repr` | `string` |  |
| <a name="con-dimension"></a>`Dimension` | `{value : real, repr : string, isInteger : bool, unit : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dimension.value"></a>`value` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dimension.repr"></a>`repr` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dimension.isinteger"></a>`isInteger` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dimension.unit"></a>`unit` | `string` |  |
| <a name="con-whitespace"></a>`Whitespace` |  |  |
| <a name="con-cdo"></a>`Cdo` |  |  |
| <a name="con-cdc"></a>`Cdc` |  |  |
| <a name="con-colon"></a>`Colon` |  |  |
| <a name="con-semicolon"></a>`Semicolon` |  |  |
| <a name="con-comma"></a>`Comma` |  |  |
| <a name="con-lbracket"></a>`LBracket` |  |  |
| <a name="con-rbracket"></a>`RBracket` |  |  |
| <a name="con-lparen"></a>`LParen` |  |  |
| <a name="con-rparen"></a>`RParen` |  |  |
| <a name="con-lbrace"></a>`LBrace` |  |  |
| <a name="con-rbrace"></a>`RBrace` |  |  |

### <a name="type-spanned_token"></a>`spanned_token`

```sml
type spanned_token = {token : token, span : span}
```

A token paired with its source [`span`](#type-span).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spanned_token.token"></a>`token` | `token` |  |
| <a name="fld-spanned_token.span"></a>`span` | `span` |  |

## Component values, declarations, and rules

### <a name="type-component_value"></a>`component_value`

```sml
datatype component_value =
    Token of token
  | CurlyBlock of component_value list
  | ParenBlock of component_value list
  | BracketBlock of component_value list
  | FunctionBlock of {name : string, args : component_value list}
```

A preserved token or a balanced block or function call.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-token"></a>`Token` | `token` |  |
| <a name="con-curlyblock"></a>`CurlyBlock` | `component_value list` |  |
| <a name="con-parenblock"></a>`ParenBlock` | `component_value list` |  |
| <a name="con-bracketblock"></a>`BracketBlock` | `component_value list` |  |
| <a name="con-functionblock"></a>`FunctionBlock` | `{name : string, args : component_value list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-functionblock.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-functionblock.args"></a>`args` | `component_value list` |  |

### <a name="type-declaration"></a>`declaration`

```sml
type declaration = {
  name : string,
  value : component_value list,
  important : bool
}
```

A CSS property declaration (`name: value` with optional `!important`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-declaration.name"></a>`name` | `string` |  |
| <a name="fld-declaration.value"></a>`value` | `component_value list` |  |
| <a name="fld-declaration.important"></a>`important` | `bool` |  |

### <a name="type-rule"></a>`rule`

```sml
datatype rule =
    QualifiedRule of {
      prelude : component_value list,
      block : component_value list
    }
  | AtRule of {
      name : string,
      prelude : component_value list,
      block : component_value list option
    }
```

A top-level or nested CSS rule: either a qualified rule or an at-rule.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-qualifiedrule"></a>`QualifiedRule` | `{ prelude : component_value list, block : component_value list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-qualifiedrule.prelude"></a>`prelude` | `component_value list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-qualifiedrule.block"></a>`block` | `component_value list` |  |
| <a name="con-atrule"></a>`AtRule` | `{ name : string, prelude : component_value list, block : component_value list option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-atrule.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-atrule.prelude"></a>`prelude` | `component_value list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-atrule.block"></a>`block` | `component_value list option` |  |

### <a name="type-decl_item"></a>`decl_item`

```sml
datatype decl_item =
    Decl of declaration
  | NestedAtRule of {
      name : string,
      prelude : component_value list,
      block : component_value list option
    }
```

An item inside a declaration block: a property declaration or a nested
at-rule.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-decl"></a>`Decl` | `declaration` |  |
| <a name="con-nestedatrule"></a>`NestedAtRule` | `{ name : string, prelude : component_value list, block : component_value list option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nestedatrule.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nestedatrule.prelude"></a>`prelude` | `component_value list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nestedatrule.block"></a>`block` | `component_value list option` |  |

### <a name="type-stylesheet"></a>`stylesheet`

```sml
type stylesheet = rule list
```

A raw CSS stylesheet represented as a list of rules.

## Tokenization and parsing

### <a name="val-tokenize"></a>`tokenize`

```sml
val tokenize : string -> spanned_token list
```

`tokenize s` preprocesses `s` per CSS Syntax 3 section 3.3 and produces
its list of spanned tokens, omitting comments.

**Example** `List.length (tokenize "a { color: red; }") = 11`

### <a name="val-parsecomponentvalues"></a>`parseComponentValues`

```sml
val parseComponentValues : string -> component_value list
```

`parseComponentValues s` parses `s` into a balanced list of component
values.

**Example** `List.length (parseComponentValues "rgb(255, 0, 0)") = 1`

### <a name="val-parsedeclarationlist"></a>`parseDeclarationList`

```sml
val parseDeclarationList : string -> decl_item list
```

`parseDeclarationList s` parses `s` into declarations and nested at-rules
with CSS Syntax 3 error recovery.

Malformed declarations are skipped up to the next `;` or end of input
without discarding subsequent valid declarations.

**Example** `List.length (parseDeclarationList "fill: red; bad; stroke: blue") = 2`

### <a name="val-parsedeclarations"></a>`parseDeclarations`

```sml
val parseDeclarations : string -> declaration list
```

`parseDeclarations s` parses `s` as a declaration list and returns only
its valid property declarations.

**Example** `case parseDeclarations "fill: red ! important" of [d] => #name d = "fill" andalso #important d | _ => false`

### <a name="val-parsestylesheet"></a>`parseStylesheet`

```sml
val parseStylesheet : string -> stylesheet
```

`parseStylesheet s` parses `s` as a CSS Syntax 3 stylesheet, ignoring
top-level `<!--` and `-->` tokens and skipping incomplete qualified rules.

**Example** `List.length (parseStylesheet "rect { fill: red; } circle { r: 5px; }") = 2`

## Serialization

### <a name="val-formatvalues"></a>`formatValues`

```sml
val formatValues : component_value list -> string
```

`formatValues vals` formats a component-value list back to CSS text while
preserving token boundaries.

**Example** `formatValues (parseComponentValues "10px 20px") = "10px 20px"`

### <a name="val-formatdeclarations"></a>`formatDeclarations`

```sml
val formatDeclarations : declaration list -> string
```

`formatDeclarations decls` formats property declarations separated by
`"; "` with `!important` preserved.

**Example** `formatDeclarations (parseDeclarations "fill: red !important") = "fill: red !important"`

### <a name="val-formatstylesheet"></a>`formatStylesheet`

```sml
val formatStylesheet : stylesheet -> string
```

`formatStylesheet sheet` serializes `sheet` as readable CSS text.

**Example** `List.length (parseStylesheet (formatStylesheet (parseStylesheet "a { fill: red; }"))) = 1`

### <a name="val-minifystylesheet"></a>`minifyStylesheet`

```sml
val minifyStylesheet : stylesheet -> string
```

`minifyStylesheet sheet` serializes `sheet` into compact minified CSS
without comments or redundant whitespace.

**Example** `minifyStylesheet (parseStylesheet "a { fill: red; }") = "a{fill:red}"`

### <a name="val-prettystylesheet"></a>`prettyStylesheet`

```sml
val prettyStylesheet : int -> stylesheet -> string
```

`prettyStylesheet width sheet` pretty-prints `sheet` to target column
width `width` using [`Pretty`](../../pretty/str/Pretty.md).

**Example** `List.length (parseStylesheet (prettyStylesheet 80 (parseStylesheet "a{fill:red;stroke:blue}"))) = 1`

---

<sub>Generated by runedoc from lib/css/css\_syntax\_sig.sml; do not edit.</sub>

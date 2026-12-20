# signature SEXPR

[S-Expressions](../README.md) &rsaquo; Data formats &rsaquo; **SEXPR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/sexpr/sexpr\_sig.sml](../../../../lib/sexpr/sexpr_sig.sml) |

## Synopsis

```sml
signature SEXPR
structure Sexpr :> SEXPR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Sexpr`](../str/Sexpr.md) | Portable deterministic S-expression reader, writer, pretty-printer, and IR text codec primitives. | [lib/sexpr/sexpr.sml](../../../../lib/sexpr/sexpr.sml) |

Portable deterministic S-expression reader, writer, and IR text codec
primitives shared by `ClCoreText`, `ScmCoreText`, `WamText`, and `MidText`.

## Interface

<pre>
signature SEXPR =
sig
  datatype <a href="#type-t">t</a> =
      <a href="#con-atom">Atom</a> of string
    | <a href="#con-str">Str</a> of string
    | <a href="#con-list">List</a> of t list
  datatype <a href="#type-spanned">spanned</a> =
      <a href="#con-satom">SAtom</a> of SourcePos.span * string
    | <a href="#con-sstr">SStr</a> of SourcePos.span * string
    | <a href="#con-slist">SList</a> of SourcePos.span * spanned list
  type <a href="#type-config">config</a> = {
    <a href="#fld-config.linecomment">lineComment</a> : char option,
    <a href="#fld-config.blockcomment">blockComment</a> : (string * string) option,
    <a href="#fld-config.allowbrackets">allowBrackets</a> : bool,
    <a href="#fld-config.maxdepth">maxDepth</a> : int,
    <a href="#fld-config.maxnodes">maxNodes</a> : int,
    <a href="#fld-config.maxstringbytes">maxStringBytes</a> : int
  }
  exception <a href="#exn-parseerror">ParseError</a> of SourcePos.span * string
  val <a href="#val-defaultconfig">defaultConfig</a> : config
  val <a href="#val-parsewith">parseWith</a> : config -&gt; string -&gt; t
  val <a href="#val-parse">parse</a> : string -&gt; t
  val <a href="#val-parseallwith">parseAllWith</a> : config -&gt; string -&gt; t list
  val <a href="#val-parseall">parseAll</a> : string -&gt; t list
  val <a href="#val-parsespannedwith">parseSpannedWith</a> : config -&gt; string option -&gt; string -&gt; spanned
  val <a href="#val-stripspans">stripSpans</a> : spanned -&gt; t
  val <a href="#val-tostring">toString</a> : t -&gt; string
  val <a href="#val-topretty">toPretty</a> : t -&gt; unit Pretty.doc
  val <a href="#val-pushescapedstring">pushEscapedString</a> : CharBuf.t * string -&gt; unit
  val <a href="#val-pushint">pushInt</a> : CharBuf.t * int -&gt; unit
  val <a href="#val-pushintinf">pushIntInf</a> : CharBuf.t * IntInf.int -&gt; unit
  val <a href="#val-pushreal">pushReal</a> : CharBuf.t * real -&gt; unit
  val <a href="#val-decodereal">decodeReal</a> : string -&gt; real option
end
</pre>

### <a name="type-t"></a>`t`

```sml
datatype t =
    Atom of string
  | Str of string
  | List of t list
```

A parsed S-expression tree node.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-atom"></a>`Atom` | `string` |  |
| <a name="con-str"></a>`Str` | `string` |  |
| <a name="con-list"></a>`List` | `t list` |  |

### <a name="type-spanned"></a>`spanned`

```sml
datatype spanned =
    SAtom of SourcePos.span * string
  | SStr of SourcePos.span * string
  | SList of SourcePos.span * spanned list
```

A parsed S-expression paired with its source span.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-satom"></a>`SAtom` | `SourcePos.span * string` |  |
| <a name="con-sstr"></a>`SStr` | `SourcePos.span * string` |  |
| <a name="con-slist"></a>`SList` | `SourcePos.span * spanned list` |  |

### <a name="type-config"></a>`config`

```sml
type config = {
  lineComment : char option,
  blockComment : (string * string) option,
  allowBrackets : bool,
  maxDepth : int,
  maxNodes : int,
  maxStringBytes : int
}
```

Reader syntax dialect and resource-limit configuration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-config.linecomment"></a>`lineComment` | `char option` |  |
| <a name="fld-config.blockcomment"></a>`blockComment` | `(string * string) option` |  |
| <a name="fld-config.allowbrackets"></a>`allowBrackets` | `bool` |  |
| <a name="fld-config.maxdepth"></a>`maxDepth` | `int` |  |
| <a name="fld-config.maxnodes"></a>`maxNodes` | `int` |  |
| <a name="fld-config.maxstringbytes"></a>`maxStringBytes` | `int` |  |

### <a name="exn-parseerror"></a>`ParseError`

```sml
exception ParseError of SourcePos.span * string
```

Raised on malformed S-expression syntax or limit violations.

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : config
```

Default configuration: `;` line comments, no block comments, `(...)` only, bounded depth and node limits.

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : config -> string -> t
```

`parseWith cfg s` parses a single S-expression from `s` under `cfg`.

**Raises** [`ParseError`](#exn-parseerror) on syntax errors, trailing tokens, or exceeded limits.

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> t
```

`parse s` parses a single S-expression from `s` using [`defaultConfig`](#val-defaultconfig).

**Example** `Sexpr.parse "(a \"hi\")" = Sexpr.List [Sexpr.Atom "a", Sexpr.Str "hi"]`

### <a name="val-parseallwith"></a>`parseAllWith`

```sml
val parseAllWith : config -> string -> t list
```

`parseAllWith cfg s` parses zero or more top-level S-expressions from `s`.

**Raises** [`ParseError`](#exn-parseerror) on malformed input or exceeded limits.

### <a name="val-parseall"></a>`parseAll`

```sml
val parseAll : string -> t list
```

`parseAll s` parses zero or more top-level S-expressions using [`defaultConfig`](#val-defaultconfig).

### <a name="val-parsespannedwith"></a>`parseSpannedWith`

```sml
val parseSpannedWith : config -> string option -> string -> spanned
```

`parseSpannedWith cfg source s` parses one spanned S-expression from `s` tagged with `source`.

**Raises** [`ParseError`](#exn-parseerror) on syntax errors, trailing tokens, or exceeded limits.

### <a name="val-stripspans"></a>`stripSpans`

```sml
val stripSpans : spanned -> t
```

`stripSpans x` drops all spans from `x`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : t -> string
```

`toString x` formats `x` as a compact deterministic single-line S-expression.

**Example** `Sexpr.toString (Sexpr.List [Sexpr.Atom "add", Sexpr.Atom "1"]) = "(add 1)"`

### <a name="val-topretty"></a>`toPretty`

```sml
val toPretty : t -> unit Pretty.doc
```

`toPretty x` renders `x` as a `unit Pretty.doc` for line-wrapped display.

### <a name="val-pushescapedstring"></a>`pushEscapedString`

```sml
val pushEscapedString : CharBuf.t * string -> unit
```

`pushEscapedString (buf, s)` appends `s` as a double-quoted string with `\xHH;` control escapes to `buf`.

### <a name="val-pushint"></a>`pushInt`

```sml
val pushInt : CharBuf.t * int -> unit
```

`pushInt (buf, n)` appends signed integer `n` using ASCII `-` for negatives (safe on [`Int.minInt`](../../basis/sig/INTEGER.md#val-minint)).

### <a name="val-pushintinf"></a>`pushIntInf`

```sml
val pushIntInf : CharBuf.t * IntInf.int -> unit
```

`pushIntInf (buf, z)` appends signed arbitrary-precision integer `z` using ASCII `-`.

### <a name="val-pushreal"></a>`pushReal`

```sml
val pushReal : CharBuf.t * real -> unit
```

`pushReal (buf, r)` appends exact lossless IEEE-754 notation (`-0.0`, `+inf.0`, `-inf.0`, `+nan.0`, or exact decimal).

### <a name="val-decodereal"></a>`decodeReal`

```sml
val decodeReal : string -> real option
```

`decodeReal s` parses a lossless float token emitted by [`pushReal`](#val-pushreal) back into a [`real`](../../basis/sig/REAL.md#val-fromint).

---

<sub>Generated by runedoc from lib/sexpr/sexpr\_sig.sml; do not edit.</sub>

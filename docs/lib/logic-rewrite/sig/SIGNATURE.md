# signature SIGNATURE

[Term rewriting and completion core](../README.md) &rsaquo; Logic and solvers &rsaquo; **SIGNATURE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 37 of 37 entries documented |
| Tests | not listed |
| Source | [lib/logic/rewrite/signature\_sig.sml](../../../../lib/logic/rewrite/signature_sig.sml) |

## Synopsis

```sml
signature SIGNATURE
structure Signature :> SIGNATURE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Signature`](../str/Signature.md) |  | [lib/logic/rewrite/signature.sml](../../../../lib/logic/rewrite/signature.sml) |

Many-sorted first-order signatures with algebraic theory properties and
general mixfix operator syntax declarations.

## Interface

<pre>
signature SIGNATURE =
sig
  exception <a href="#exn-logicerror">LogicError</a> of string
  eqtype <a href="#type-sort_id">sort_id</a>
  eqtype <a href="#type-symbol_id">symbol_id</a>
  datatype <a href="#type-theory_prop">theory_prop</a> =
      <a href="#con-commutative">Commutative</a>
    | <a href="#con-associative">Associative</a>
    | <a href="#con-identity">Identity</a> of symbol_id
    | <a href="#con-idempotent">Idempotent</a>
  datatype <a href="#type-assoc">assoc</a> =
      <a href="#con-assocleft">AssocLeft</a>
    | <a href="#con-assocright">AssocRight</a>
    | <a href="#con-assocnone">AssocNone</a>
  datatype <a href="#type-mixfix_part">mixfix_part</a> =
      <a href="#con-hole">Hole</a>
    | <a href="#con-token">Token</a> of string
  type <a href="#type-syntax_spec">syntax_spec</a> = {
    <a href="#fld-syntax_spec.parts">parts</a> : mixfix_part list,
    <a href="#fld-syntax_spec.precedence">precedence</a> : int,
    <a href="#fld-syntax_spec.assoc">assoc</a> : assoc,
    <a href="#fld-syntax_spec.unicodetokens">unicodeTokens</a> : string list option
  }
  type <a href="#type-symbol_info">symbol_info</a> = {
    <a href="#fld-symbol_info.id">id</a> : symbol_id,
    <a href="#fld-symbol_info.name">name</a> : string,
    <a href="#fld-symbol_info.argsorts">argSorts</a> : sort_id list,
    <a href="#fld-symbol_info.resultsort">resultSort</a> : sort_id,
    <a href="#fld-symbol_info.props">props</a> : theory_prop list,
    <a href="#fld-symbol_info.syntax">syntax</a> : syntax_spec option
  }
  type <a href="#type-t">t</a>
  val <a href="#val-maxsorts">maxSorts</a> : int
  val <a href="#val-maxsymbols">maxSymbols</a> : int
  val <a href="#val-empty">empty</a> : t
  val <a href="#val-addsort">addSort</a> : t * string -&gt; t * sort_id
  val <a href="#val-findsort">findSort</a> : t * string -&gt; sort_id option
  val <a href="#val-requiresort">requireSort</a> : t * string -&gt; sort_id
  val <a href="#val-sortname">sortName</a> : t * sort_id -&gt; string
  val <a href="#val-sorts">sorts</a> : t -&gt; sort_id list
  val <a href="#val-comparesort">compareSort</a> : sort_id * sort_id -&gt; order
  val <a href="#val-addsymbol">addSymbol</a> : t * {
    <a href="#fld-addsymbol.name">name</a> : string,
    <a href="#fld-addsymbol.argsorts">argSorts</a> : sort_id list,
    <a href="#fld-addsymbol.resultsort">resultSort</a> : sort_id,
    <a href="#fld-addsymbol.props">props</a> : theory_prop list,
    <a href="#fld-addsymbol.syntax">syntax</a> : syntax_spec option
  } -&gt; t * symbol_id
  val <a href="#val-setsyntax">setSyntax</a> : t * symbol_id * syntax_spec -&gt; t
  val <a href="#val-findsymbol">findSymbol</a> : t * string -&gt; symbol_id option
  val <a href="#val-requiresymbol">requireSymbol</a> : t * string -&gt; symbol_id
  val <a href="#val-symbolinfo">symbolInfo</a> : t * symbol_id -&gt; symbol_info
  val <a href="#val-symbols">symbols</a> : t -&gt; symbol_id list
  val <a href="#val-arity">arity</a> : t * symbol_id -&gt; int
  val <a href="#val-iscommutative">isCommutative</a> : t * symbol_id -&gt; bool
  val <a href="#val-isassociative">isAssociative</a> : t * symbol_id -&gt; bool
  val <a href="#val-isac">isAc</a> : t * symbol_id -&gt; bool
  val <a href="#val-identityof">identityOf</a> : t * symbol_id -&gt; symbol_id option
  val <a href="#val-isidempotent">isIdempotent</a> : t * symbol_id -&gt; bool
  val <a href="#val-comparesymbol">compareSymbol</a> : symbol_id * symbol_id -&gt; order
  val <a href="#val-infixspec">infixSpec</a> : string * int * assoc -&gt; syntax_spec
  val <a href="#val-prefixspec">prefixSpec</a> : string * int -&gt; syntax_spec
  val <a href="#val-postfixspec">postfixSpec</a> : string * int -&gt; syntax_spec
  val <a href="#val-outfixspec">outfixSpec</a> : string * string -&gt; syntax_spec
  val <a href="#val-withunicode">withUnicode</a> : syntax_spec * string list -&gt; syntax_spec
  val <a href="#val-fingerprint">fingerprint</a> : t -&gt; string
end
</pre>

### <a name="exn-logicerror"></a>`LogicError`

```sml
exception LogicError of string
```

Unified domain, sort-check, parse, ambiguity, proof-check, and DoS-guard exception.

### <a name="type-sort_id"></a>`sort_id`

```sml
eqtype sort_id
```

Opaque sort identifier within a many-sorted first-order signature.

### <a name="type-symbol_id"></a>`symbol_id`

```sml
eqtype symbol_id
```

Opaque function or predicate symbol identifier within a signature.

### <a name="type-theory_prop"></a>`theory_prop`

```sml
datatype theory_prop =
    Commutative
  | Associative
  | Identity of symbol_id
  | Idempotent
```

Algebraic equational properties attached to a binary symbol for E-unification and rewriting.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-commutative"></a>`Commutative` |  | Binary symbol satisfies `f(x, y) = f(y, x)`. |
| <a name="con-associative"></a>`Associative` |  | Binary symbol satisfies `f(f(x, y), z) = f(x, f(y, z))`. |
| <a name="con-identity"></a>`Identity` | `symbol_id` | Nullary constant `e` satisfying `f(e, x) = x` and `f(x, e) = x`. |
| <a name="con-idempotent"></a>`Idempotent` |  | Binary symbol satisfies `f(x, x) = x`. |

### <a name="type-assoc"></a>`assoc`

```sml
datatype assoc =
    AssocLeft
  | AssocRight
  | AssocNone
```

Associativity discipline for infix mixfix operators at equal precedence.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-assocleft"></a>`AssocLeft` |  | Left-associative: `a + b + c` parses as `(a + b) + c`. |
| <a name="con-assocright"></a>`AssocRight` |  | Right-associative: `a -> b -> c` parses as `a -> (b -> c)`. |
| <a name="con-assocnone"></a>`AssocNone` |  | Non-associative: chained `a = b = c` requires explicit parentheses. |

### <a name="type-mixfix_part"></a>`mixfix_part`

```sml
datatype mixfix_part =
    Hole
  | Token of string
```

One token or argument slot in a general mixfix pattern (e.g. `if _ then _ else _`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-hole"></a>`Hole` |  | Argument position written `_` in the mixfix notation. |
| <a name="con-token"></a>`Token` | `string` | Fixed operator keyword or punctuation token (primary ASCII). |

### <a name="type-syntax_spec"></a>`syntax_spec`

```sml
type syntax_spec = {
  parts : mixfix_part list,
  precedence : int,
  assoc : assoc,
  unicodeTokens : string list option
}
```

Concrete syntax specification for a symbol (mixfix pattern, precedence, associativity, aliases).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-syntax_spec.parts"></a>`parts` | `mixfix_part list` |  |
| <a name="fld-syntax_spec.precedence"></a>`precedence` | `int` |  |
| <a name="fld-syntax_spec.assoc"></a>`assoc` | `assoc` |  |
| <a name="fld-syntax_spec.unicodetokens"></a>`unicodeTokens` | `string list option` |  |

### <a name="type-symbol_info"></a>`symbol_info`

```sml
type symbol_info = {
  id : symbol_id,
  name : string,
  argSorts : sort_id list,
  resultSort : sort_id,
  props : theory_prop list,
  syntax : syntax_spec option
}
```

Immutable declaration metadata for one first-order symbol.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-symbol_info.id"></a>`id` | `symbol_id` |  |
| <a name="fld-symbol_info.name"></a>`name` | `string` |  |
| <a name="fld-symbol_info.argsorts"></a>`argSorts` | `sort_id list` |  |
| <a name="fld-symbol_info.resultsort"></a>`resultSort` | `sort_id` |  |
| <a name="fld-symbol_info.props"></a>`props` | `theory_prop list` |  |
| <a name="fld-symbol_info.syntax"></a>`syntax` | `syntax_spec option` |  |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable many-sorted first-order signature.

### <a name="val-maxsorts"></a>`maxSorts`

```sml
val maxSorts : int
```

Maximum distinct sorts allowed in one signature (`4096`).

### <a name="val-maxsymbols"></a>`maxSymbols`

```sml
val maxSymbols : int
```

Maximum distinct symbols allowed in one signature (`16384`).

### <a name="val-empty"></a>`empty`

```sml
val empty : t
```

The empty many-sorted signature containing no sorts or symbols.

### <a name="val-addsort"></a>`addSort`

```sml
val addSort : t * string -> t * sort_id
```

`addSort (s, name)` adds a new sort `name` to `s` and returns `(s', id)`.

**Raises** [`LogicError`](#exn-logicerror) if `name` is empty, already declared, or exceeds [`maxSorts`](#val-maxsorts).

**Example** `let val (s, id) = addSort (empty, "i") in sortName (s, id) = "i" end`

### <a name="val-findsort"></a>`findSort`

```sml
val findSort : t * string -> sort_id option
```

`findSort (s, name)` returns `SOME id` if sort `name` is declared in `s`.

### <a name="val-requiresort"></a>`requireSort`

```sml
val requireSort : t * string -> sort_id
```

`requireSort (s, name)` returns the [`sort_id`](#type-sort_id) for `name` or raises [`LogicError`](#exn-logicerror).

### <a name="val-sortname"></a>`sortName`

```sml
val sortName : t * sort_id -> string
```

`sortName (s, id)` returns the declared name of `id`.

**Raises** [`LogicError`](#exn-logicerror) if `id` does not belong to `s`.

### <a name="val-sorts"></a>`sorts`

```sml
val sorts : t -> sort_id list
```

`sorts s` returns all declared sort identifiers in deterministic declaration order.

### <a name="val-comparesort"></a>`compareSort`

```sml
val compareSort : sort_id * sort_id -> order
```

`compareSort (a, b)` defines a deterministic total order on [`sort_id`](#type-sort_id).

### <a name="val-addsymbol"></a>`addSymbol`

```sml
val addSymbol : t * {
  name : string,
  argSorts : sort_id list,
  resultSort : sort_id,
  props : theory_prop list,
  syntax : syntax_spec option
} -> t * symbol_id
```

`addSymbol (s, spec)` declares a typed symbol with optional theory properties and mixfix syntax.

**Raises** [`LogicError`](#exn-logicerror) on duplicate name, unknown sort, arity/property mismatch, or invalid mixfix.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addsymbol.name"></a>`name` | `string` |  |
| <a name="fld-addsymbol.argsorts"></a>`argSorts` | `sort_id list` |  |
| <a name="fld-addsymbol.resultsort"></a>`resultSort` | `sort_id` |  |
| <a name="fld-addsymbol.props"></a>`props` | `theory_prop list` |  |
| <a name="fld-addsymbol.syntax"></a>`syntax` | `syntax_spec option` |  |

### <a name="val-setsyntax"></a>`setSyntax`

```sml
val setSyntax : t * symbol_id * syntax_spec -> t
```

`setSyntax (s, id, syn)` attaches or replaces the mixfix syntax specification of `id`.

**Raises** [`LogicError`](#exn-logicerror) if the hole count of `syn` does not match the arity of `id`.

### <a name="val-findsymbol"></a>`findSymbol`

```sml
val findSymbol : t * string -> symbol_id option
```

`findSymbol (s, name)` returns `SOME id` if symbol `name` is declared in `s`.

### <a name="val-requiresymbol"></a>`requireSymbol`

```sml
val requireSymbol : t * string -> symbol_id
```

`requireSymbol (s, name)` returns the [`symbol_id`](#type-symbol_id) for `name` or raises [`LogicError`](#exn-logicerror).

### <a name="val-symbolinfo"></a>`symbolInfo`

```sml
val symbolInfo : t * symbol_id -> symbol_info
```

`symbolInfo (s, id)` returns the full declaration record of `id`.

**Raises** [`LogicError`](#exn-logicerror) if `id` does not belong to `s`.

### <a name="val-symbols"></a>`symbols`

```sml
val symbols : t -> symbol_id list
```

`symbols s` returns all declared symbol identifiers in deterministic declaration order.

### <a name="val-arity"></a>`arity`

```sml
val arity : t * symbol_id -> int
```

`arity (s, id)` returns the number of arguments of `id`.

### <a name="val-iscommutative"></a>`isCommutative`

```sml
val isCommutative : t * symbol_id -> bool
```

`isCommutative (s, id)` reports whether `id` carries [`Commutative`](#con-commutative).

### <a name="val-isassociative"></a>`isAssociative`

```sml
val isAssociative : t * symbol_id -> bool
```

`isAssociative (s, id)` reports whether `id` carries [`Associative`](#con-associative).

### <a name="val-isac"></a>`isAc`

```sml
val isAc : t * symbol_id -> bool
```

`isAc (s, id)` reports whether `id` carries both [`Associative`](#con-associative) and [`Commutative`](#con-commutative).

### <a name="val-identityof"></a>`identityOf`

```sml
val identityOf : t * symbol_id -> symbol_id option
```

`identityOf (s, id)` returns `SOME e` if `id` carries `Identity e`.

### <a name="val-isidempotent"></a>`isIdempotent`

```sml
val isIdempotent : t * symbol_id -> bool
```

`isIdempotent (s, id)` reports whether `id` carries [`Idempotent`](#con-idempotent).

### <a name="val-comparesymbol"></a>`compareSymbol`

```sml
val compareSymbol : symbol_id * symbol_id -> order
```

`compareSymbol (a, b)` defines a deterministic total order on [`symbol_id`](#type-symbol_id).

### <a name="val-infixspec"></a>`infixSpec`

```sml
val infixSpec : string * int * assoc -> syntax_spec
```

`infixSpec (tok, prec, assoc)` builds a binary infix mixfix spec `_ tok _`.

**Example** `length (#parts (infixSpec ("+", 50, AssocLeft))) = 3`

### <a name="val-prefixspec"></a>`prefixSpec`

```sml
val prefixSpec : string * int -> syntax_spec
```

`prefixSpec (tok, prec)` builds a unary prefix mixfix spec `tok _`.

### <a name="val-postfixspec"></a>`postfixSpec`

```sml
val postfixSpec : string * int -> syntax_spec
```

`postfixSpec (tok, prec)` builds a unary postfix mixfix spec `_ tok`.

### <a name="val-outfixspec"></a>`outfixSpec`

```sml
val outfixSpec : string * string -> syntax_spec
```

`outfixSpec (openTok, closeTok)` builds a unary closed outfix spec `openTok _ closeTok`.

### <a name="val-withunicode"></a>`withUnicode`

```sml
val withUnicode : syntax_spec * string list -> syntax_spec
```

`withUnicode (spec, toks)` attaches Unicode token aliases matching each [`Token`](#con-token) in `spec`.

**Raises** [`LogicError`](#exn-logicerror) if `length toks` does not match the number of [`Token`](#con-token) parts in `spec`.

### <a name="val-fingerprint"></a>`fingerprint`

```sml
val fingerprint : t -> string
```

`fingerprint s` returns a deterministic SHA-256 hex digest of signature `s`.

---

<sub>Generated by runedoc from lib/logic/rewrite/signature\_sig.sml; do not edit.</sub>

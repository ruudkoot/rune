# signature CSS_SELECT

[CSS](../README.md) &rsaquo; Text and terminals &rsaquo; **CSS_SELECT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/css/css\_select\_sig.sml](../../../../lib/css/css_select_sig.sml) |

## Synopsis

```sml
signature CSS_SELECT
structure CssSelect : CSS_SELECT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CssSelect`](../str/CssSelect.md) |  | [lib/css/css\_select.sml](../../../../lib/css/css_select.sml) |

CSS Selectors Level 3 and Level 4 parsing, specificity calculation,
formatting, and DOM matching over [`XmlCursor.cursor`](../../xml/sig/XML_CURSOR.md#type-cursor).

Supports namespace prefixes, ID and class selectors, all seven attribute
operators with `i`/`s` case flags, `An+B` microsyntax, structural and
functional pseudo-classes (`:is`, `:where`, `:not`, `:has`, `:nth-child`
with `of S`, `:lang`), combinators (``, `>`, `+`, `~`), and exact Level 4
`(a, b, c)` specificity.

## Contents

[Specificity and selector AST](#specificity-and-selector-ast) &middot;
[Matching environment and errors](#matching-environment-and-errors) &middot;
[Parsing, formatting, and specificity](#parsing-formatting-and-specificity) &middot;
[Matching and querying over XML](#matching-and-querying-over-xml)

## Interface

<pre>
signature CSS_SELECT =
sig
  type <a href="#type-specificity">specificity</a> = {<a href="#fld-specificity.a">a</a> : int, <a href="#fld-specificity.b">b</a> : int, <a href="#fld-specificity.c">c</a> : int}
  datatype <a href="#type-ns_prefix">ns_prefix</a> = <a href="#con-anyns">AnyNs</a> | <a href="#con-nons">NoNs</a> | <a href="#con-defaultns">DefaultNs</a> | <a href="#con-prefixns">PrefixNs</a> of string
  datatype <a href="#type-attr_op">attr_op</a> =
      <a href="#con-attrexists">AttrExists</a>
    | <a href="#con-attreq">AttrEq</a> of string
    | <a href="#con-attrincludes">AttrIncludes</a> of string
    | <a href="#con-attrdashmatch">AttrDashMatch</a> of string
    | <a href="#con-attrprefix">AttrPrefix</a> of string
    | <a href="#con-attrsuffix">AttrSuffix</a> of string
    | <a href="#con-attrsubstr">AttrSubstr</a> of string
  datatype <a href="#type-attr_case">attr_case</a> = <a href="#con-casesensitive">CaseSensitive</a> | <a href="#con-caseinsensitive">CaseInsensitive</a>
  type <a href="#type-nth">nth</a> = {<a href="#fld-nth.a">a</a> : int, <a href="#fld-nth.b">b</a> : int}
  datatype <a href="#type-simple_selector">simple_selector</a> =
      <a href="#con-universal">Universal</a> of ns_prefix
    | <a href="#con-typesel">TypeSel</a> of ns_prefix * string
    | <a href="#con-idsel">IdSel</a> of string
    | <a href="#con-classsel">ClassSel</a> of string
    | <a href="#con-attrsel">AttrSel</a> of {<a href="#fld-attrsel.ns">ns</a> : ns_prefix, <a href="#fld-attrsel.name">name</a> : string, <a href="#fld-attrsel.op_">op_</a> : attr_op, <a href="#fld-attrsel.case_">case_</a> : attr_case}
    | <a href="#con-pseudoclass">PseudoClass</a> of pseudo_class
    | <a href="#con-pseudoelement">PseudoElement</a> of string
  and <a href="#type-pseudo_class">pseudo_class</a> =
      <a href="#con-pcroot">PcRoot</a> | <a href="#con-pcempty">PcEmpty</a>
    | <a href="#con-pcfirstchild">PcFirstChild</a> | <a href="#con-pclastchild">PcLastChild</a> | <a href="#con-pconlychild">PcOnlyChild</a>
    | <a href="#con-pcfirstoftype">PcFirstOfType</a> | <a href="#con-pclastoftype">PcLastOfType</a> | <a href="#con-pconlyoftype">PcOnlyOfType</a>
    | <a href="#con-pcnthchild">PcNthChild</a> of nth * complex_selector list option
    | <a href="#con-pcnthlastchild">PcNthLastChild</a> of nth * complex_selector list option
    | <a href="#con-pcnthoftype">PcNthOfType</a> of nth
    | <a href="#con-pcnthlastoftype">PcNthLastOfType</a> of nth
    | <a href="#con-pcis">PcIs</a> of complex_selector list
    | <a href="#con-pcwhere">PcWhere</a> of complex_selector list
    | <a href="#con-pcnot">PcNot</a> of complex_selector list
    | <a href="#con-pchas">PcHas</a> of (combinator option * complex_selector) list
    | <a href="#con-pclang">PcLang</a> of string list
    | <a href="#con-pchover">PcHover</a> | <a href="#con-pcactive">PcActive</a> | <a href="#con-pcfocus">PcFocus</a> | <a href="#con-pclink">PcLink</a> | <a href="#con-pcvisited">PcVisited</a> | <a href="#con-pctarget">PcTarget</a>
    | <a href="#con-pcunknown">PcUnknown</a> of string * CssSyntax.component_value list option
  and <a href="#type-combinator">combinator</a> = <a href="#con-descendant">Descendant</a> | <a href="#con-child">Child</a> | <a href="#con-nextsibling">NextSibling</a> | <a href="#con-subsequentsibling">SubsequentSibling</a>
  and <a href="#type-complex_selector">complex_selector</a> =
      <a href="#con-complex">Complex</a> of {
        <a href="#fld-complex.head">head</a> : simple_selector list,
        <a href="#fld-complex.tail">tail</a> : (combinator * simple_selector list) list
      }
  type <a href="#type-compound_selector">compound_selector</a> = simple_selector list
  type <a href="#type-selector_list">selector_list</a> = complex_selector list
  type <a href="#type-match_env">match_env</a> = {
    <a href="#fld-match_env.namespaces">namespaces</a> : (string option * string) list,
    <a href="#fld-match_env.targetid">targetId</a> : string option,
    <a href="#fld-match_env.activestates">activeStates</a> : string list
  }
  val <a href="#val-defaultmatchenv">defaultMatchEnv</a> : match_env
  exception <a href="#exn-selectorerror">SelectorError</a> of string
  val <a href="#val-parse">parse</a> : string -&gt; selector_list
  val <a href="#val-parsefromvalues">parseFromValues</a> : CssSyntax.component_value list -&gt; selector_list
  val <a href="#val-tostring">toString</a> : selector_list -&gt; string
  val <a href="#val-specificityof">specificityOf</a> : selector_list -&gt; specificity list
  val <a href="#val-comparespecificity">compareSpecificity</a> : specificity * specificity -&gt; order
  val <a href="#val-matches">matches</a> : match_env -&gt; selector_list * XmlCursor.cursor -&gt; bool
  val <a href="#val-queryall">queryAll</a> : match_env -&gt; selector_list * Xml.document -&gt; XmlCursor.cursor list
  val <a href="#val-queryfirst">queryFirst</a> : match_env -&gt; selector_list * Xml.document -&gt; XmlCursor.cursor option
end
</pre>

## Specificity and selector AST

### <a name="type-specificity"></a>`specificity`

```sml
type specificity = {a : int, b : int, c : int}
```

Level 4 selector specificity triple `(a, b, c)`: ID selectors (`a`),
class, attribute, and pseudo-class selectors (`b`), and type and
pseudo-element selectors (`c`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-specificity.a"></a>`a` | `int` |  |
| <a name="fld-specificity.b"></a>`b` | `int` |  |
| <a name="fld-specificity.c"></a>`c` | `int` |  |

### <a name="type-ns_prefix"></a>`ns_prefix`

```sml
datatype ns_prefix = AnyNs | NoNs | DefaultNs | PrefixNs of string
```

Namespace qualification on a type, universal, or attribute selector.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-anyns"></a>`AnyNs` |  |  |
| <a name="con-nons"></a>`NoNs` |  |  |
| <a name="con-defaultns"></a>`DefaultNs` |  |  |
| <a name="con-prefixns"></a>`PrefixNs` | `string` |  |

### <a name="type-attr_op"></a>`attr_op`

```sml
datatype attr_op =
    AttrExists
  | AttrEq of string
  | AttrIncludes of string
  | AttrDashMatch of string
  | AttrPrefix of string
  | AttrSuffix of string
  | AttrSubstr of string
```

Attribute value matching operator inside `[...]`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-attrexists"></a>`AttrExists` |  |  |
| <a name="con-attreq"></a>`AttrEq` | `string` |  |
| <a name="con-attrincludes"></a>`AttrIncludes` | `string` |  |
| <a name="con-attrdashmatch"></a>`AttrDashMatch` | `string` |  |
| <a name="con-attrprefix"></a>`AttrPrefix` | `string` |  |
| <a name="con-attrsuffix"></a>`AttrSuffix` | `string` |  |
| <a name="con-attrsubstr"></a>`AttrSubstr` | `string` |  |

### <a name="type-attr_case"></a>`attr_case`

```sml
datatype attr_case = CaseSensitive | CaseInsensitive
```

Case-sensitivity mode for attribute value matching (`s` vs `i`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-casesensitive"></a>`CaseSensitive` |  |  |
| <a name="con-caseinsensitive"></a>`CaseInsensitive` |  |  |

### <a name="type-nth"></a>`nth`

```sml
type nth = {a : int, b : int}
```

Parsed `An+B` index formula (`a * n + b` for non-negative integer `n`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nth.a"></a>`a` | `int` |  |
| <a name="fld-nth.b"></a>`b` | `int` |  |

### <a name="type-simple_selector"></a>`simple_selector`

```sml
datatype simple_selector =
    Universal of ns_prefix
  | TypeSel of ns_prefix * string
  | IdSel of string
  | ClassSel of string
  | AttrSel of {ns : ns_prefix, name : string, op_ : attr_op, case_ : attr_case}
  | PseudoClass of pseudo_class
  | PseudoElement of string
```

A single simple selector within a compound selector.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-universal"></a>`Universal` | `ns_prefix` |  |
| <a name="con-typesel"></a>`TypeSel` | `ns_prefix * string` |  |
| <a name="con-idsel"></a>`IdSel` | `string` |  |
| <a name="con-classsel"></a>`ClassSel` | `string` |  |
| <a name="con-attrsel"></a>`AttrSel` | `{ns : ns_prefix, name : string, op_ : attr_op, case_ : attr_case}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-attrsel.ns"></a>`ns` | `ns_prefix` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-attrsel.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-attrsel.op_"></a>`op_` | `attr_op` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-attrsel.case_"></a>`case_` | `attr_case` |  |
| <a name="con-pseudoclass"></a>`PseudoClass` | `pseudo_class` |  |
| <a name="con-pseudoelement"></a>`PseudoElement` | `string` |  |

### <a name="type-pseudo_class"></a>`pseudo_class`

```sml
datatype pseudo_class =
    PcRoot | PcEmpty
  | PcFirstChild | PcLastChild | PcOnlyChild
  | PcFirstOfType | PcLastOfType | PcOnlyOfType
  | PcNthChild of nth * complex_selector list option
  | PcNthLastChild of nth * complex_selector list option
  | PcNthOfType of nth
  | PcNthLastOfType of nth
  | PcIs of complex_selector list
  | PcWhere of complex_selector list
  | PcNot of complex_selector list
  | PcHas of (combinator option * complex_selector) list
  | PcLang of string list
  | PcHover | PcActive | PcFocus | PcLink | PcVisited | PcTarget
  | PcUnknown of string * CssSyntax.component_value list option
```

A Selectors Level 3 or Level 4 pseudo-class condition.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pcroot"></a>`PcRoot` |  |  |
| <a name="con-pcempty"></a>`PcEmpty` |  |  |
| <a name="con-pcfirstchild"></a>`PcFirstChild` |  |  |
| <a name="con-pclastchild"></a>`PcLastChild` |  |  |
| <a name="con-pconlychild"></a>`PcOnlyChild` |  |  |
| <a name="con-pcfirstoftype"></a>`PcFirstOfType` |  |  |
| <a name="con-pclastoftype"></a>`PcLastOfType` |  |  |
| <a name="con-pconlyoftype"></a>`PcOnlyOfType` |  |  |
| <a name="con-pcnthchild"></a>`PcNthChild` | `nth * complex_selector list option` |  |
| <a name="con-pcnthlastchild"></a>`PcNthLastChild` | `nth * complex_selector list option` |  |
| <a name="con-pcnthoftype"></a>`PcNthOfType` | `nth` |  |
| <a name="con-pcnthlastoftype"></a>`PcNthLastOfType` | `nth` |  |
| <a name="con-pcis"></a>`PcIs` | `complex_selector list` |  |
| <a name="con-pcwhere"></a>`PcWhere` | `complex_selector list` |  |
| <a name="con-pcnot"></a>`PcNot` | `complex_selector list` |  |
| <a name="con-pchas"></a>`PcHas` | `(combinator option * complex_selector) list` |  |
| <a name="con-pclang"></a>`PcLang` | `string list` |  |
| <a name="con-pchover"></a>`PcHover` |  |  |
| <a name="con-pcactive"></a>`PcActive` |  |  |
| <a name="con-pcfocus"></a>`PcFocus` |  |  |
| <a name="con-pclink"></a>`PcLink` |  |  |
| <a name="con-pcvisited"></a>`PcVisited` |  |  |
| <a name="con-pctarget"></a>`PcTarget` |  |  |
| <a name="con-pcunknown"></a>`PcUnknown` | `string * CssSyntax.component_value list option` |  |

### <a name="type-combinator"></a>`combinator`

```sml
datatype combinator = Descendant | Child | NextSibling | SubsequentSibling
```

Relationship combinator linking adjacent compound selectors.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-descendant"></a>`Descendant` |  |  |
| <a name="con-child"></a>`Child` |  |  |
| <a name="con-nextsibling"></a>`NextSibling` |  |  |
| <a name="con-subsequentsibling"></a>`SubsequentSibling` |  |  |

### <a name="type-complex_selector"></a>`complex_selector`

```sml
datatype complex_selector =
    Complex of {
      head : simple_selector list,
      tail : (combinator * simple_selector list) list
    }
```

A chain of compound selectors connected by combinators.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-complex"></a>`Complex` | `{ head : simple_selector list, tail : (combinator * simple_selector list) list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-complex.head"></a>`head` | `simple_selector list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-complex.tail"></a>`tail` | `(combinator * simple_selector list) list` |  |

### <a name="type-compound_selector"></a>`compound_selector`

```sml
type compound_selector = simple_selector list
```

A sequence of simple selectors matched against a single element.

### <a name="type-selector_list"></a>`selector_list`

```sml
type selector_list = complex_selector list
```

A comma-separated selector list matching when any branch matches.

## Matching environment and errors

### <a name="type-match_env"></a>`match_env`

```sml
type match_env = {
  namespaces : (string option * string) list,
  targetId : string option,
  activeStates : string list
}
```

External state for selector matching: namespaces, target ID, and active
states.

`namespaces` binds prefixes (`NONE` for the default namespace) to URIs,
`targetId` selects the element matching `:target`, and `activeStates`
enables dynamic pseudo-classes such as `"hover"` and `"focus"`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-match_env.namespaces"></a>`namespaces` | `(string option * string) list` |  |
| <a name="fld-match_env.targetid"></a>`targetId` | `string option` |  |
| <a name="fld-match_env.activestates"></a>`activeStates` | `string list` |  |

### <a name="val-defaultmatchenv"></a>`defaultMatchEnv`

```sml
val defaultMatchEnv : match_env
```

Empty matching environment with no namespace bindings, no target ID, and
no active dynamic states.

**Example** `List.null (#namespaces defaultMatchEnv)`

### <a name="exn-selectorerror"></a>`SelectorError`

```sml
exception SelectorError of string
```

Raised by [`parse`](#val-parse) and [`parseFromValues`](#val-parsefromvalues) on malformed selector syntax.

## Parsing, formatting, and specificity

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> selector_list
```

`parse s` parses CSS selector list `s`.

**Raises** [`SelectorError`](#exn-selectorerror) if `s` is empty or contains invalid selector syntax.

**Example** `toString (parse "svg > g.layer #box") = "svg > g.layer #box"`

### <a name="val-parsefromvalues"></a>`parseFromValues`

```sml
val parseFromValues : CssSyntax.component_value list -> selector_list
```

`parseFromValues vals` parses a CSS selector list from already-parsed
[`CssSyntax.component_value`](../sig/CSS_SYNTAX.md#type-component_value) tokens.

**Raises** [`SelectorError`](#exn-selectorerror) if `vals` is empty or invalid.

**Example** `List.length (parseFromValues (CssSyntax.parseComponentValues "a, b")) = 2`

### <a name="val-tostring"></a>`toString`

```sml
val toString : selector_list -> string
```

`toString sels` formats `sels` back to canonical CSS selector syntax.

**Example** `toString (parse "rect[fill^=\"#\" i]") = "rect[fill^=\"#\" i]"`

### <a name="val-specificityof"></a>`specificityOf`

```sml
val specificityOf : selector_list -> specificity list
```

`specificityOf sels` computes the Level 4 `(a, b, c)` specificity of each
complex selector in `sels`.

`:where(...)` contributes `(0, 0, 0)`, while `:is(...)`, `:not(...)`, and
`:has(...)` take the maximum specificity among their inner selectors.

**Example** `specificityOf (parse ":where(#a), :is(div, #b.c)") = [{a = 0, b = 0, c = 0}, {a = 1, b = 1, c = 0}]`

### <a name="val-comparespecificity"></a>`compareSpecificity`

```sml
val compareSpecificity : specificity * specificity -> order
```

`compareSpecificity (s1, s2)` compares `s1` and `s2` lexicographically on
`(a, b, c)`.

**Example** `compareSpecificity ({a = 1, b = 0, c = 0}, {a = 0, b = 9, c = 9}) = GREATER`

## Matching and querying over XML

### <a name="val-matches"></a>`matches`

```sml
val matches : match_env -> selector_list * XmlCursor.cursor -> bool
```

`matches env (sels, cursor)` is whether the element focused by `cursor`
matches at least one complex selector in `sels` under `env`.

**Example** `matches defaultMatchEnv (parse "g > rect.hi", hd (XmlCursor.childElements (XmlCursor.fromDocument (Xml.parse "<g><rect class=\"hi\"/></g>"))))`

### <a name="val-queryall"></a>`queryAll`

```sml
val queryAll : match_env -> selector_list * Xml.document -> XmlCursor.cursor list
```

`queryAll env (sels, doc)` returns cursors for every element in `doc`
matching `sels` under `env`, in preorder document order.

**Example** `List.length (queryAll defaultMatchEnv (parse "rect", Xml.parse "<svg><rect/><g><rect/></g></svg>")) = 2`

### <a name="val-queryfirst"></a>`queryFirst`

```sml
val queryFirst : match_env -> selector_list * Xml.document -> XmlCursor.cursor option
```

`queryFirst env (sels, doc)` returns the first element in `doc` (in
preorder document order) matching `sels`, or `NONE` if none match.

**Example** `Option.isSome (queryFirst defaultMatchEnv (parse "#x", Xml.parse "<svg><rect id=\"x\"/></svg>"))`

---

<sub>Generated by runedoc from lib/css/css\_select\_sig.sml; do not edit.</sub>

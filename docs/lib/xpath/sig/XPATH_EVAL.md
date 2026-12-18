# signature XPATH_EVAL

[XPath](../README.md) &rsaquo; XML and Web &rsaquo; **XPATH_EVAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/xpath/xpath\_eval\_sig.sml](../../../../lib/xpath/xpath_eval_sig.sml) |

## Synopsis

```sml
signature XPATH_EVAL
structure XPathEval :> XPATH_EVAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`XPathEval`](../str/XPathEval.md) |  | [lib/xpath/xpath\_eval.sml](../../../../lib/xpath/xpath_eval.sml) |

Shared XPath 3.1 typing, coercion, comparison, collation, axis and F&amp;O 3.1
built-in dispatch core reused by `lib/xsd`, `lib/xquery` and `lib/xslt`.

Exposes the exact XPath 3.1 sequence-type representation and matching,
atomization (`fn:data`), effective boolean value (`fn:boolean`), value and
general comparisons, `fn:deep-equal`, forward document-order deduplication,
built-in collations, all 13 XPath axes, `SequenceType` parsing, and direct
F&amp;O 3.1 built-in function invocation.

## Interface

<pre>
signature XPATH_EVAL =
sig
  datatype <a href="#type-occurrence">occurrence</a> =
      <a href="#con-occzero">OccZero</a>
    | <a href="#con-occone">OccOne</a>
    | <a href="#con-occopt">OccOpt</a>
    | <a href="#con-occstar">OccStar</a>
    | <a href="#con-occplus">OccPlus</a>
  datatype <a href="#type-kind_test">kind_test</a> =
      <a href="#con-anykind">AnyKind</a>
    | <a href="#con-textkind">TextKind</a>
    | <a href="#con-commentkind">CommentKind</a>
    | <a href="#con-namespacekind">NamespaceKind</a>
    | <a href="#con-pikind">PIKind</a> of string option
    | <a href="#con-documentkind">DocumentKind</a> of kind_test option
    | <a href="#con-elementkind">ElementKind</a> of {
        <a href="#fld-elementkind.name">name</a> : XmlName.qname option,
        <a href="#fld-elementkind.typename">typeName</a> : XmlName.qname option,
        <a href="#fld-elementkind.nillable">nillable</a> : bool
      }
    | <a href="#con-attributekind">AttributeKind</a> of {
        <a href="#fld-attributekind.name">name</a> : XmlName.qname option,
        <a href="#fld-attributekind.typename">typeName</a> : XmlName.qname option
      }
    | <a href="#con-schemaelementkind">SchemaElementKind</a> of XmlName.qname
    | <a href="#con-schemaattributekind">SchemaAttributeKind</a> of XmlName.qname
  datatype <a href="#type-item_type">item_type</a> =
      <a href="#con-itemany">ItemAny</a>
    | <a href="#con-itematomic">ItemAtomic</a> of XmlName.qname
    | <a href="#con-itemkind">ItemKind</a> of kind_test
    | <a href="#con-itemfunctionany">ItemFunctionAny</a>
    | <a href="#con-itemfunction">ItemFunction</a> of {
        <a href="#fld-itemfunction.params">params</a> : (item_type * occurrence) list,
        <a href="#fld-itemfunction.ret">ret</a> : item_type * occurrence
      }
    | <a href="#con-itemmapany">ItemMapAny</a>
    | <a href="#con-itemmap">ItemMap</a> of {
        <a href="#fld-itemmap.key">key</a> : XmlName.qname,
        <a href="#fld-itemmap.value">value</a> : item_type * occurrence
      }
    | <a href="#con-itemarrayany">ItemArrayAny</a>
    | <a href="#con-itemarray">ItemArray</a> of (item_type * occurrence)
  type <a href="#type-sequence_type">sequence_type</a> = item_type * occurrence
  val <a href="#val-matchitemtype">matchItemType</a> : item_type * Xdm.item -&gt; bool
  val <a href="#val-matchsequencetype">matchSequenceType</a> : sequence_type * Xdm.seq -&gt; bool
  val <a href="#val-coercesequencetype">coerceSequenceType</a> : sequence_type * Xdm.seq -&gt; Xdm.seq
  val <a href="#val-atomize">atomize</a> : Xdm.seq -&gt; XdmAtomic.atomic list
  val <a href="#val-ebv">ebv</a> : Xdm.seq -&gt; bool
  val <a href="#val-stringvalueofitem">stringValueOfItem</a> : Xdm.item -&gt; string
  val <a href="#val-valuecompare">valueCompare</a> : (string * string -&gt; order) -&gt; string * XdmAtomic.atomic * XdmAtomic.atomic -&gt; bool
  val <a href="#val-generalcompare">generalCompare</a> : (string * string -&gt; order) -&gt; string * Xdm.seq * Xdm.seq -&gt; bool
  val <a href="#val-deepequal">deepEqual</a> : (string * string -&gt; order) -&gt; Xdm.seq * Xdm.seq -&gt; bool
  val <a href="#val-sortdocumentorder">sortDocumentOrder</a> : Xdm.node list -&gt; Xdm.node list
  val <a href="#val-comparewithcollation">compareWithCollation</a> : string -&gt; string * string -&gt; order
  val <a href="#val-callbuiltin">callBuiltin</a> : {
    <a href="#fld-callbuiltin.name">name</a> : XmlName.qname,
    <a href="#fld-callbuiltin.args">args</a> : Xdm.seq list,
    <a href="#fld-callbuiltin.ctx">ctx</a> : XPath.dynamic_context
  } -&gt; Xdm.seq option
  val <a href="#val-lookupbuiltin">lookupBuiltin</a> : XmlName.qname * int -&gt; (XPath.dynamic_context * Xdm.seq list -&gt; Xdm.seq) option
  val <a href="#val-parsesequencetype">parseSequenceType</a> : (string -&gt; string option) * string -&gt; sequence_type
  val <a href="#val-evaluateaxis">evaluateAxis</a> : string * Xdm.node -&gt; Xdm.node list
  datatype <a href="#type-template_part">template_part</a> =
      <a href="#con-templatelit">TemplateLit</a> of string
    | <a href="#con-templateexpr">TemplateExpr</a> of string
  val <a href="#val-evalarith">evalArith</a> : XPath.dynamic_context -&gt; string * Xdm.seq * Xdm.seq -&gt; Xdm.seq
  val <a href="#val-evalunary">evalUnary</a> : string * Xdm.seq -&gt; Xdm.seq
  val <a href="#val-combinenodes">combineNodes</a> : string * Xdm.seq * Xdm.seq -&gt; Xdm.seq
  val <a href="#val-parsevaluetemplate">parseValueTemplate</a> : string -&gt; template_part list
  val <a href="#val-jsontoxdm">jsonToXdm</a> : Json.value -&gt; Xdm.seq
end
</pre>

### <a name="type-occurrence"></a>`occurrence`

```sml
datatype occurrence =
    OccZero
  | OccOne
  | OccOpt
  | OccStar
  | OccPlus
```

Cardinality indicator of an XPath 3.1 `SequenceType`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-occzero"></a>`OccZero` |  | `empty-sequence()` |
| <a name="con-occone"></a>`OccOne` |  | exactly one item |
| <a name="con-occopt"></a>`OccOpt` |  | `?`: zero or one item |
| <a name="con-occstar"></a>`OccStar` |  | `*`: zero or more items |
| <a name="con-occplus"></a>`OccPlus` |  | `+`: one or more items |

### <a name="type-kind_test"></a>`kind_test`

```sml
datatype kind_test =
    AnyKind
  | TextKind
  | CommentKind
  | NamespaceKind
  | PIKind of string option
  | DocumentKind of kind_test option
  | ElementKind of {
      name : XmlName.qname option,
      typeName : XmlName.qname option,
      nillable : bool
    }
  | AttributeKind of {
      name : XmlName.qname option,
      typeName : XmlName.qname option
    }
  | SchemaElementKind of XmlName.qname
  | SchemaAttributeKind of XmlName.qname
```

Node kind test matching XDM 3.1 nodes by kind, name, target or type.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-anykind"></a>`AnyKind` |  | `node()` |
| <a name="con-textkind"></a>`TextKind` |  | `text()` |
| <a name="con-commentkind"></a>`CommentKind` |  | `comment()` |
| <a name="con-namespacekind"></a>`NamespaceKind` |  | `namespace-node()` |
| <a name="con-pikind"></a>`PIKind` | `string option` | `processing-instruction(target?)` |
| <a name="con-documentkind"></a>`DocumentKind` | `kind_test option` | `document-node(element(...)?)` |
| <a name="con-elementkind"></a>`ElementKind` | `{ name : XmlName.qname option, typeName : XmlName.qname option, nillable : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-elementkind.name"></a>`name` | `XmlName.qname option` | optional expanded element name |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-elementkind.typename"></a>`typeName` | `XmlName.qname option` | optional XSD type annotation |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-elementkind.nillable"></a>`nillable` | `bool` | whether nilled elements match |
| <a name="con-attributekind"></a>`AttributeKind` | `{ name : XmlName.qname option, typeName : XmlName.qname option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-attributekind.name"></a>`name` | `XmlName.qname option` | optional expanded attribute name |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-attributekind.typename"></a>`typeName` | `XmlName.qname option` | optional XSD type annotation |
| <a name="con-schemaelementkind"></a>`SchemaElementKind` | `XmlName.qname` | `schema-element(name)` |
| <a name="con-schemaattributekind"></a>`SchemaAttributeKind` | `XmlName.qname` | `schema-attribute(name)` |

### <a name="type-item_type"></a>`item_type`

```sml
datatype item_type =
    ItemAny
  | ItemAtomic of XmlName.qname
  | ItemKind of kind_test
  | ItemFunctionAny
  | ItemFunction of {
      params : (item_type * occurrence) list,
      ret : item_type * occurrence
    }
  | ItemMapAny
  | ItemMap of {
      key : XmlName.qname,
      value : item_type * occurrence
    }
  | ItemArrayAny
  | ItemArray of (item_type * occurrence)
```

An XPath 3.1 `ItemType` matching individual XDM items.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-itemany"></a>`ItemAny` |  | `item()` |
| <a name="con-itematomic"></a>`ItemAtomic` | `XmlName.qname` | atomic or union type name |
| <a name="con-itemkind"></a>`ItemKind` | `kind_test` | node kind test |
| <a name="con-itemfunctionany"></a>`ItemFunctionAny` |  | wildcard function item type |
| <a name="con-itemfunction"></a>`ItemFunction` | `{ params : (item_type * occurrence) list, ret : item_type * occurrence }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-itemfunction.params"></a>`params` | `(item_type * occurrence) list` | parameter sequence types |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-itemfunction.ret"></a>`ret` | `item_type * occurrence` | return sequence type |
| <a name="con-itemmapany"></a>`ItemMapAny` |  | wildcard map item type |
| <a name="con-itemmap"></a>`ItemMap` | `{ key : XmlName.qname, value : item_type * occurrence }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-itemmap.key"></a>`key` | `XmlName.qname` | map key atomic type |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-itemmap.value"></a>`value` | `item_type * occurrence` | map value sequence type |
| <a name="con-itemarrayany"></a>`ItemArrayAny` |  | wildcard array item type |
| <a name="con-itemarray"></a>`ItemArray` | `item_type * occurrence` | `array(memberType)` |

### <a name="type-sequence_type"></a>`sequence_type`

```sml
type sequence_type = item_type * occurrence
```

An XPath 3.1 `SequenceType` pairing an [`item_type`](#type-item_type) with an [`occurrence`](#type-occurrence).

### <a name="val-matchitemtype"></a>`matchItemType`

```sml
val matchItemType : item_type * Xdm.item -> bool
```

`matchItemType (ty, item)` reports whether `item` is an instance of `ty`.

**Example** `matchItemType (ItemAtomic {uri = SOME XdmAtomic.xsNamespace, localName = "decimal", prefix = SOME "xs"}, Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Integer, "42")))`

### <a name="val-matchsequencetype"></a>`matchSequenceType`

```sml
val matchSequenceType : sequence_type * Xdm.seq -> bool
```

`matchSequenceType (st, seq)` reports whether `seq` matches `st`.

### <a name="val-coercesequencetype"></a>`coerceSequenceType`

```sml
val coerceSequenceType : sequence_type * Xdm.seq -> Xdm.seq
```

`coerceSequenceType (st, seq)` applies XPath 3.1 function conversion rules
(atomization, untypedAtomic casting, type promotion, function coercion) to `seq`.

**Raises** [`XPath.XPathError`](../sig/XPATH.md#exn-xpatherror) (`XPTY0004`, `FORG0001`) if `seq` cannot be coerced.

### <a name="val-atomize"></a>`atomize`

```sml
val atomize : Xdm.seq -> XdmAtomic.atomic list
```

`atomize seq` returns the XDM 3.1 atomized atomic list of `seq` (`fn:data`).

Flattens nested arrays and raises `FOTY0013` on maps or function items.

**Raises** [`XPath.XPathError`](../sig/XPATH.md#exn-xpatherror) (`FOTY0013`) if `seq` contains a map or function item.

### <a name="val-ebv"></a>`ebv`

```sml
val ebv : Xdm.seq -> bool
```

`ebv seq` computes the XPath 3.1 Effective Boolean Value of `seq` (`fn:boolean`).

**Raises** [`XPath.XPathError`](../sig/XPATH.md#exn-xpatherror) (`FORG0006`) if `seq` has no defined EBV.

**Example** `ebv (Xdm.singleton (Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.String, "hi")))) andalso not (ebv Xdm.empty)`

### <a name="val-stringvalueofitem"></a>`stringValueOfItem`

```sml
val stringValueOfItem : Xdm.item -> string
```

`stringValueOfItem item` returns the XPath 3.1 string value of `item`.

**Raises** [`XPath.XPathError`](../sig/XPATH.md#exn-xpatherror) (`FOTY0014`) on maps, arrays or function items.

### <a name="val-valuecompare"></a>`valueCompare`

```sml
val valueCompare : (string * string -> order) -> string * XdmAtomic.atomic * XdmAtomic.atomic -> bool
```

`valueCompare cmp (opName, a, b)` evaluates XPath value comparison
(`"eq"`, `"ne"`, `"lt"`, `"le"`, `"gt"`, `"ge"`) under collation `cmp`.

**Raises** [`XPath.XPathError`](../sig/XPATH.md#exn-xpatherror) (`XPTY0004`, `XPST0003`) on incompatible types or unknown operator.

### <a name="val-generalcompare"></a>`generalCompare`

```sml
val generalCompare : (string * string -> order) -> string * Xdm.seq * Xdm.seq -> bool
```

`generalCompare cmp (opName, s1, s2)` evaluates existential XPath general
comparison (`"="`, `"!="`, `"<"`, `"<="`, `">"`, `">="`) under collation `cmp`.

**Raises** [`XPath.XPathError`](../sig/XPATH.md#exn-xpatherror) (`XPTY0004`, `FORG0001`, `XPST0003`) on invalid casts or types.

### <a name="val-deepequal"></a>`deepEqual`

```sml
val deepEqual : (string * string -> order) -> Xdm.seq * Xdm.seq -> bool
```

`deepEqual cmp (s1, s2)` implements F&amp;O 3.1 `fn:deep-equal` under collation `cmp`.

**Raises** [`XPath.XPathError`](../sig/XPATH.md#exn-xpatherror) (`FOTY0015`) if either sequence contains a non-map/array function item.

### <a name="val-sortdocumentorder"></a>`sortDocumentOrder`

```sml
val sortDocumentOrder : Xdm.node list -> Xdm.node list
```

`sortDocumentOrder nodes` sorts `nodes` into strictly increasing forward
document order, eliminating duplicate node identities.

### <a name="val-comparewithcollation"></a>`compareWithCollation`

```sml
val compareWithCollation : string -> string * string -> order
```

`compareWithCollation uri` returns the string comparator for built-in
Codepoint, HTML ASCII case-insensitive, or UCA collation URI `uri`.

**Raises** [`XPath.XPathError`](../sig/XPATH.md#exn-xpatherror) (`FOCH0002`) if `uri` is unrecognized.

**Example** `compareWithCollation "http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive" ("AbC", "abc") = EQUAL`

### <a name="val-callbuiltin"></a>`callBuiltin`

```sml
val callBuiltin : {
  name : XmlName.qname,
  args : Xdm.seq list,
  ctx : XPath.dynamic_context
} -> Xdm.seq option
```

`callBuiltin {name, args, ctx}` invokes built-in F&amp;O 3.1 function `name`
with `args` under `ctx`, returning `NONE` if no built-in matches `(name, length args)`.

**Raises** [`XPath.XPathError`](../sig/XPATH.md#exn-xpatherror) on F&amp;O runtime or type errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-callbuiltin.name"></a>`name` | `XmlName.qname` |  |
| <a name="fld-callbuiltin.args"></a>`args` | `Xdm.seq list` |  |
| <a name="fld-callbuiltin.ctx"></a>`ctx` | `XPath.dynamic_context` |  |

### <a name="val-lookupbuiltin"></a>`lookupBuiltin`

```sml
val lookupBuiltin : XmlName.qname * int -> (XPath.dynamic_context * Xdm.seq list -> Xdm.seq) option
```

`lookupBuiltin (name, arity)` looks up built-in F&amp;O 3.1 function `name#arity`.

### <a name="val-parsesequencetype"></a>`parseSequenceType`

```sml
val parseSequenceType : (string -> string option) * string -> sequence_type
```

`parseSequenceType (resolveNs, src)` parses an XPath 3.1 `SequenceType`
string such as `"xs:integer*"` or `"element(item)*"` using prefix resolver `resolveNs`.

**Raises** [`XPath.XPathError`](../sig/XPATH.md#exn-xpatherror) (`XPST0003`, `XPST0081`) on syntax or prefix errors.

**Example** `#2 (parseSequenceType (fn _ => NONE, "xs:string+")) = OccPlus`

### <a name="val-evaluateaxis"></a>`evaluateAxis`

```sml
val evaluateAxis : string * Xdm.node -> Xdm.node list
```

`evaluateAxis (axisName, node)` returns all nodes along XPath axis `axisName`
from `node` in axis proximity order (reverse document order for reverse axes).

**Raises** [`XPath.XPathError`](../sig/XPATH.md#exn-xpatherror) (`XPST0003`) if `axisName` is not one of the 13 XPath axes.

### <a name="type-template_part"></a>`template_part`

```sml
datatype template_part =
    TemplateLit of string
  | TemplateExpr of string
```

A parsed piece of an Attribute Value Template (AVT) or Text Value Template (TVT).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-templatelit"></a>`TemplateLit` | `string` | literal text segment with `{{`/`}}` unescaped |
| <a name="con-templateexpr"></a>`TemplateExpr` | `string` | raw XPath expression source between `{` and `}` |

### <a name="val-evalarith"></a>`evalArith`

```sml
val evalArith : XPath.dynamic_context -> string * Xdm.seq * Xdm.seq -> Xdm.seq
```

`evalArith ctx (opName, s1, s2)` evaluates XPath 3.1 binary arithmetic on `s1` and `s2`.

Supports `"+"`, `"-"`, `"*"`, `"div"`, `"idiv"`, and `"mod"`, including
numeric promotion, `xs:untypedAtomic` casting, and date/time/duration
operations using the implicit timezone from `ctx`.

**Raises** [`XPath.XPathError`](../sig/XPATH.md#exn-xpatherror) (`FOAR0001`, `FOAR0002`, `XPTY0004`, `XPST0003`, `FORG0001`) on arithmetic, type or operator errors.

**Example** `stringValueOfItem (valOf (Xdm.head (evalArith XPath.defaultDynamic ("+", Xdm.singleton (Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Integer, "2"))), Xdm.singleton (Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Integer, "3"))))))) = "5"`

### <a name="val-evalunary"></a>`evalUnary`

```sml
val evalUnary : string * Xdm.seq -> Xdm.seq
```

`evalUnary (opName, s)` evaluates XPath 3.1 unary `"+"` or `"-"` on `s`.

**Raises** [`XPath.XPathError`](../sig/XPATH.md#exn-xpatherror) (`XPTY0004`, `XPST0003`, `FORG0001`) on non-numeric or invalid operands.

**Example** `stringValueOfItem (valOf (Xdm.head (evalUnary ("-", Xdm.singleton (Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Integer, "7"))))))) = "-7"`

### <a name="val-combinenodes"></a>`combineNodes`

```sml
val combineNodes : string * Xdm.seq * Xdm.seq -> Xdm.seq
```

`combineNodes (opName, s1, s2)` evaluates XPath 3.1 node-set combination
(`"union"` / `"|"`, `"intersect"`, or `"except"`) in forward document order.

**Raises** [`XPath.XPathError`](../sig/XPATH.md#exn-xpatherror) (`XPTY0004`, `XPST0003`) if operands contain non-nodes or `opName` is unknown.

### <a name="val-parsevaluetemplate"></a>`parseValueTemplate`

```sml
val parseValueTemplate : string -> template_part list
```

`parseValueTemplate s` parses an AVT or TVT string into alternating literal and expression parts.

Handles doubled `{{`/`}}` escapes, quoted strings, nested `(: ... :)`
XPath comments, and nested `{ ... }` braces.

**Raises** [`XPath.XPathError`](../sig/XPATH.md#exn-xpatherror) (`XPST0003`) on unclosed `{`, unmatched `}`, or unterminated string/comment.

**Example** `parseValueTemplate "a{1 + 2}{{b}}" = [TemplateLit "a", TemplateExpr "1 + 2", TemplateLit "{b}"]`

### <a name="val-jsontoxdm"></a>`jsonToXdm`

```sml
val jsonToXdm : Json.value -> Xdm.seq
```

`jsonToXdm v` converts a [`Json.value`](../../json/sig/JSON.md#type-value) into its XDM 3.1 sequence representation.

Maps [`Json.Null`](../../json/sig/JSON.md#con-null) to the empty sequence, numbers to `xs:double`, objects to
maps with `use-first` duplicate handling, and arrays to XDM arrays.

**Example** `Xdm.isEmpty (jsonToXdm Json.Null)`

---

<sub>Generated by runedoc from lib/xpath/xpath\_eval\_sig.sml; do not edit.</sub>

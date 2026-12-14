# structure CssSelect

[CSS](../README.md) &rsaquo; Text and terminals &rsaquo; [Structures](../structures.md) &rsaquo; **CssSelect**

|  |  |
| --- | --- |
| Signature | [`CSS_SELECT`](../sig/CSS_SELECT.md) |
| Status | required |
| Members | 22 |
| Tests | not listed |
| Source | [lib/css/css\_select.sml](../../../../lib/css/css_select.sml) |

## Synopsis

```sml
structure CssSelect : CSS_SELECT
```

## Members

What each means is on [`CSS_SELECT`](../sig/CSS_SELECT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`attr_case`](../sig/CSS_SELECT.md#type-attr_case) | `CaseSensitive` &#124; `CaseInsensitive` |
| datatype | [`attr_op`](../sig/CSS_SELECT.md#type-attr_op) | `AttrExists` &#124; `AttrEq` &#124; `AttrIncludes` &#124; `AttrDashMatch` &#124; `AttrPrefix` &#124; `AttrSuffix` &#124; `AttrSubstr` |
| datatype | [`combinator`](../sig/CSS_SELECT.md#type-combinator) | `Descendant` &#124; `Child` &#124; `NextSibling` &#124; `SubsequentSibling` |
| datatype | [`complex_selector`](../sig/CSS_SELECT.md#type-complex_selector) | `Complex` |
| type | [`compound_selector`](../sig/CSS_SELECT.md#type-compound_selector) | `simple_selector list` |
| type | [`match_env`](../sig/CSS_SELECT.md#type-match_env) | `{activeStates : string list, namespaces : (string option * string) list, targetId : string option}` |
| datatype | [`ns_prefix`](../sig/CSS_SELECT.md#type-ns_prefix) | `AnyNs` &#124; `NoNs` &#124; `DefaultNs` &#124; `PrefixNs` |
| type | [`nth`](../sig/CSS_SELECT.md#type-nth) | `{a : int, b : int}` |
| datatype | [`pseudo_class`](../sig/CSS_SELECT.md#type-pseudo_class) | `PcRoot` &#124; `PcEmpty` &#124; `PcFirstChild` &#124; `PcLastChild` &#124; `PcOnlyChild` &#124; `PcFirstOfType` &#124; `PcLastOfType` &#124; `PcOnlyOfType` &#124; `PcNthChild` &#124; `PcNthLastChild` &#124; `PcNthOfType` &#124; `PcNthLastOfType` &#124; `PcIs` &#124; `PcWhere` &#124; `PcNot` &#124; `PcHas` &#124; `PcLang` &#124; `PcHover` &#124; `PcActive` &#124; `PcFocus` &#124; `PcLink` &#124; `PcVisited` &#124; `PcTarget` &#124; `PcUnknown` |
| type | [`selector_list`](../sig/CSS_SELECT.md#type-selector_list) | `complex_selector list` |
| datatype | [`simple_selector`](../sig/CSS_SELECT.md#type-simple_selector) | `Universal` &#124; `TypeSel` &#124; `IdSel` &#124; `ClassSel` &#124; `AttrSel` &#124; `PseudoClass` &#124; `PseudoElement` |
| type | [`specificity`](../sig/CSS_SELECT.md#type-specificity) | `{a : int, b : int, c : int}` |
| exception | [`SelectorError`](../sig/CSS_SELECT.md#exn-selectorerror) | `of string` |
| val | [`compareSpecificity`](../sig/CSS_SELECT.md#val-comparespecificity) | `specificity * specificity -> order` |
| val | [`defaultMatchEnv`](../sig/CSS_SELECT.md#val-defaultmatchenv) | `match_env` |
| val | [`matches`](../sig/CSS_SELECT.md#val-matches) | `match_env -> selector_list * XmlCursor.cursor -> bool` |
| val | [`parse`](../sig/CSS_SELECT.md#val-parse) | `string -> selector_list` |
| val | [`parseFromValues`](../sig/CSS_SELECT.md#val-parsefromvalues) | `CssSyntax.component_value list -> selector_list` |
| val | [`queryAll`](../sig/CSS_SELECT.md#val-queryall) | `match_env -> selector_list * {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> XmlCursor.cursor list` |
| val | [`queryFirst`](../sig/CSS_SELECT.md#val-queryfirst) | `match_env -> selector_list * {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> XmlCursor.cursor option` |
| val | [`specificityOf`](../sig/CSS_SELECT.md#val-specificityof) | `selector_list -> specificity list` |
| val | [`toString`](../sig/CSS_SELECT.md#val-tostring) | `selector_list -> string` |

---

<sub>Generated by runedoc from lib/css/css\_select.sml; do not edit.</sub>

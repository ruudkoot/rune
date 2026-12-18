# structure XPath

[XPath](../README.md) &rsaquo; XML and Web &rsaquo; [Structures](../structures.md) &rsaquo; **XPath**

|  |  |
| --- | --- |
| Signature | [`XPATH`](../sig/XPATH.md) |
| Status | required |
| Members | 40 |
| Tests | not listed |
| Source | [lib/xpath/xpath.sml](../../../../lib/xpath/xpath.sml) |

## Synopsis

```sml
structure XPath : XPATH
```

## Members

What each means is on [`XPATH`](../sig/XPATH.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`compiled_expr`](../sig/XPATH.md#type-compiled_expr) | *a type of its own* |
| type | [`dynamic_context`](../sig/XPATH.md#type-dynamic_context) | *a type of its own* |
| type | [`limits`](../sig/XPATH.md#type-limits) | `{maxCallDepth : int option, maxRegexSteps : int option, maxSteps : int option}` |
| type | [`resource_resolver`](../sig/XPATH.md#type-resource_resolver) | `{loadCollection : Uri.t option -> Xdm.seq option, loadDoc : Uri.t -> Xdm.node option, loadText : Uri.t * Encoding.scheme option -> string option}` |
| type | [`static_context`](../sig/XPATH.md#type-static_context) | *a type of its own* |
| exception | [`XPathError`](../sig/XPATH.md#exn-xpatherror) | `of {code : {localName : string, prefix : string option, uri : string option}, message : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}} option}` |
| val | [`compile`](../sig/XPATH.md#val-compile) | `static_context -> string -> compiled_expr` |
| val | [`contextItemOf`](../sig/XPATH.md#val-contextitemof) | `dynamic_context -> Xdm.item option` |
| val | [`contextPositionOf`](../sig/XPATH.md#val-contextpositionof) | `dynamic_context -> int * int` |
| val | [`currentItemOf`](../sig/XPATH.md#val-currentitemof) | `dynamic_context -> Xdm.item option` |
| val | [`defaultDynamic`](../sig/XPATH.md#val-defaultdynamic) | `dynamic_context` |
| val | [`defaultStatic`](../sig/XPATH.md#val-defaultstatic) | `static_context` |
| val | [`errorQName`](../sig/XPATH.md#val-errorqname) | `string -> {localName : string, prefix : string option, uri : string option}` |
| val | [`eval`](../sig/XPATH.md#val-eval) | `Xdm.node -> string -> Xdm.seq` |
| val | [`evalBool`](../sig/XPATH.md#val-evalbool) | `Xdm.node -> string -> bool` |
| val | [`evalString`](../sig/XPATH.md#val-evalstring) | `Xdm.node -> string -> string` |
| val | [`evaluate`](../sig/XPATH.md#val-evaluate) | `dynamic_context -> compiled_expr -> Xdm.seq` |
| val | [`limitsOf`](../sig/XPATH.md#val-limitsof) | `dynamic_context -> limits` |
| val | [`resolverOf`](../sig/XPATH.md#val-resolverof) | `dynamic_context -> resource_resolver` |
| val | [`staticBaseUriOf`](../sig/XPATH.md#val-staticbaseuriof) | `dynamic_context -> Uri.t option` |
| val | [`variableOf`](../sig/XPATH.md#val-variableof) | `dynamic_context * {localName : string, prefix : string option, uri : string option} -> Xdm.seq option` |
| val | [`withBaseUri`](../sig/XPATH.md#val-withbaseuri) | `Uri.t -> static_context -> static_context` |
| val | [`withCollation`](../sig/XPATH.md#val-withcollation) | `string * (string * string -> order) -> dynamic_context -> dynamic_context` |
| val | [`withContextItem`](../sig/XPATH.md#val-withcontextitem) | `Xdm.item -> dynamic_context -> dynamic_context` |
| val | [`withContextPosition`](../sig/XPATH.md#val-withcontextposition) | `int * int -> dynamic_context -> dynamic_context` |
| val | [`withCurrentDateTime`](../sig/XPATH.md#val-withcurrentdatetime) | `{day : int option, hour : int option, minute : int option, month : int option, second : XdmDecimal.decimal option, tzMinutes : int option, year : IntInf.int option} -> dynamic_context -> dynamic_context` |
| val | [`withCurrentItem`](../sig/XPATH.md#val-withcurrentitem) | `Xdm.item -> dynamic_context -> dynamic_context` |
| val | [`withCustomFunction`](../sig/XPATH.md#val-withcustomfunction) | `{localName : string, prefix : string option, uri : string option} * int * (dynamic_context * Xdm.seq list -> Xdm.seq) -> dynamic_context -> dynamic_context` |
| val | [`withDefaultCollation`](../sig/XPATH.md#val-withdefaultcollation) | `string -> static_context -> static_context` |
| val | [`withDefaultElementNs`](../sig/XPATH.md#val-withdefaultelementns) | `string option -> static_context -> static_context` |
| val | [`withDefaultFunctionNs`](../sig/XPATH.md#val-withdefaultfunctionns) | `string -> static_context -> static_context` |
| val | [`withFullText`](../sig/XPATH.md#val-withfulltext) | `bool -> static_context -> static_context` |
| val | [`withLimits`](../sig/XPATH.md#val-withlimits) | `limits -> dynamic_context -> dynamic_context` |
| val | [`withNamespace`](../sig/XPATH.md#val-withnamespace) | `string * string -> static_context -> static_context` |
| val | [`withResolver`](../sig/XPATH.md#val-withresolver) | `resource_resolver -> dynamic_context -> dynamic_context` |
| val | [`withStaticBaseUri`](../sig/XPATH.md#val-withstaticbaseuri) | `Uri.t -> dynamic_context -> dynamic_context` |
| val | [`withStaticFunction`](../sig/XPATH.md#val-withstaticfunction) | `{localName : string, prefix : string option, uri : string option} * int * (dynamic_context * Xdm.seq list -> Xdm.seq) -> static_context -> static_context` |
| val | [`withTransformHook`](../sig/XPATH.md#val-withtransformhook) | `(Xdm.xdm_map -> Xdm.xdm_map) -> dynamic_context -> dynamic_context` |
| val | [`withTypeCheckHook`](../sig/XPATH.md#val-withtypecheckhook) | `({localName : string, prefix : string option, uri : string option} * {builtin : XdmAtomic.builtin_type, typeName : {localName : string, prefix : string option, uri : string option} option, value : XdmAtomic.primitive_val} -> bool) -> dynamic_context -> dynamic_context` |
| val | [`withVariable`](../sig/XPATH.md#val-withvariable) | `{localName : string, prefix : string option, uri : string option} * Xdm.seq -> dynamic_context -> dynamic_context` |

---

<sub>Generated by runedoc from lib/xpath/xpath.sml; do not edit.</sub>

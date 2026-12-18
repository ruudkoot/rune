# signature HTML_VALIDATE

[HTML](../README.md) &rsaquo; XML and Web &rsaquo; **HTML_VALIDATE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/html/html\_validate\_sig.sml](../../../../lib/html/html_validate_sig.sml) |

## Synopsis

```sml
signature HTML_VALIDATE
structure HtmlValidate :> HTML_VALIDATE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HtmlValidate`](../str/HtmlValidate.md) |  | [lib/html/html\_validate.sml](../../../../lib/html/html_validate.sml) |

Static HTML Living Standard conformance validator covering document structure,
content models, transparent models, forbidden descendants, attribute types,
duplicate IDs, obsolete features, and microsyntaxes.

## Interface

<pre>
signature HTML_VALIDATE =
sig
  datatype <a href="#type-severity">severity</a> =
      <a href="#con-error">Error</a>
    | <a href="#con-warning">Warning</a>
    | <a href="#con-info">Info</a>
  datatype <a href="#type-category">category</a> =
      <a href="#con-structure">Structure</a>
    | <a href="#con-contentmodel">ContentModel</a>
    | <a href="#con-attribute">Attribute</a>
    | <a href="#con-duplicateid">DuplicateId</a>
    | <a href="#con-obsolete">Obsolete</a>
    | <a href="#con-microsyntax">Microsyntax</a>
    | <a href="#con-quirksmode">QuirksMode</a>
  type <a href="#type-diagnostic">diagnostic</a> = {
    <a href="#fld-diagnostic.severity">severity</a> : severity,
    <a href="#fld-diagnostic.category">category</a> : category,
    <a href="#fld-diagnostic.code">code</a> : string,
    <a href="#fld-diagnostic.path">path</a> : string,
    <a href="#fld-diagnostic.element">element</a> : string option,
    <a href="#fld-diagnostic.message">message</a> : string
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.checkquirks">checkQuirks</a> : bool,
    <a href="#fld-options.checkcontentmodels">checkContentModels</a> : bool,
    <a href="#fld-options.checkattributes">checkAttributes</a> : bool,
    <a href="#fld-options.checkduplicateids">checkDuplicateIds</a> : bool,
    <a href="#fld-options.checkobsolete">checkObsolete</a> : bool,
    <a href="#fld-options.checkmicrosyntaxes">checkMicrosyntaxes</a> : bool,
    <a href="#fld-options.allowcustomelements">allowCustomElements</a> : bool
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-validate">validate</a> : Html.document -&gt; diagnostic list
  val <a href="#val-validatewith">validateWith</a> : options -&gt; Html.document -&gt; diagnostic list
  val <a href="#val-validateelement">validateElement</a> : options -&gt; Html.element -&gt; diagnostic list
  val <a href="#val-validatefragment">validateFragment</a> : options -&gt; {<a href="#fld-validatefragment.contexttag">contextTag</a> : string} -&gt; Html.node list -&gt; diagnostic list
  val <a href="#val-isvalid">isValid</a> : Html.document -&gt; bool
  val <a href="#val-formatdiagnostic">formatDiagnostic</a> : diagnostic -&gt; string
end
</pre>

### <a name="type-severity"></a>`severity`

```sml
datatype severity =
    Error
  | Warning
  | Info
```

Severity of a validation diagnostic.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-error"></a>`Error` |  |  |
| <a name="con-warning"></a>`Warning` |  |  |
| <a name="con-info"></a>`Info` |  |  |

### <a name="type-category"></a>`category`

```sml
datatype category =
    Structure
  | ContentModel
  | Attribute
  | DuplicateId
  | Obsolete
  | Microsyntax
  | QuirksMode
```

Category of a validation diagnostic.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-structure"></a>`Structure` |  |  |
| <a name="con-contentmodel"></a>`ContentModel` |  |  |
| <a name="con-attribute"></a>`Attribute` |  |  |
| <a name="con-duplicateid"></a>`DuplicateId` |  |  |
| <a name="con-obsolete"></a>`Obsolete` |  |  |
| <a name="con-microsyntax"></a>`Microsyntax` |  |  |
| <a name="con-quirksmode"></a>`QuirksMode` |  |  |

### <a name="type-diagnostic"></a>`diagnostic`

```sml
type diagnostic = {
  severity : severity,
  category : category,
  code : string,
  path : string,
  element : string option,
  message : string
}
```

A validation diagnostic reporting a conformance violation or warning.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diagnostic.severity"></a>`severity` | `severity` |  |
| <a name="fld-diagnostic.category"></a>`category` | `category` |  |
| <a name="fld-diagnostic.code"></a>`code` | `string` |  |
| <a name="fld-diagnostic.path"></a>`path` | `string` |  |
| <a name="fld-diagnostic.element"></a>`element` | `string option` |  |
| <a name="fld-diagnostic.message"></a>`message` | `string` |  |

### <a name="type-options"></a>`options`

```sml
type options = {
  checkQuirks : bool,
  checkContentModels : bool,
  checkAttributes : bool,
  checkDuplicateIds : bool,
  checkObsolete : bool,
  checkMicrosyntaxes : bool,
  allowCustomElements : bool
}
```

Configuration options controlling which conformance checks are enabled.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.checkquirks"></a>`checkQuirks` | `bool` |  |
| <a name="fld-options.checkcontentmodels"></a>`checkContentModels` | `bool` |  |
| <a name="fld-options.checkattributes"></a>`checkAttributes` | `bool` |  |
| <a name="fld-options.checkduplicateids"></a>`checkDuplicateIds` | `bool` |  |
| <a name="fld-options.checkobsolete"></a>`checkObsolete` | `bool` |  |
| <a name="fld-options.checkmicrosyntaxes"></a>`checkMicrosyntaxes` | `bool` |  |
| <a name="fld-options.allowcustomelements"></a>`allowCustomElements` | `bool` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default validation options with all conformance checks enabled.

**Example** `#checkQuirks HtmlValidate.defaultOptions andalso #checkContentModels HtmlValidate.defaultOptions`

### <a name="val-validate"></a>`validate`

```sml
val validate : Html.document -> diagnostic list
```

`validate doc` validates document `doc` against HTML Living Standard rules using [`defaultOptions`](#val-defaultoptions).

Content models follow the standard as of December 2026, customizable
select included: a `select` holds an optional leading `button`, then
[`option`](../../basis/sig/OPTION.md#type-option), `optgroup`, `hr`, `div`, `noscript`, `script` and `template`;
an `optgroup` an optional leading `legend`, then [`option`](../../basis/sig/OPTION.md#type-option), `div`,
`noscript`, `script` and `template`; an [`option`](../../basis/sig/OPTION.md#type-option) phrasing content or
`div`, or no elements when it has a `label`. A `selectedcontent` outside
the `button` child of a `select` is the error `misplaced-selectedcontent`;
its children are not checked, since the parser fills it with a clone of
the selected option.

**Example** `List.null (HtmlValidate.validate (Html.parse "<!DOCTYPE html><html><head><title>T</title></head><body><p>Hi</p></body></html>"))`

### <a name="val-validatewith"></a>`validateWith`

```sml
val validateWith : options -> Html.document -> diagnostic list
```

`validateWith options doc` validates document `doc` using the specified `options`.

**Example** `List.null (HtmlValidate.validateWith HtmlValidate.defaultOptions (Html.parse "<!DOCTYPE html><html><head><title>T</title></head><body><p>Hi</p></body></html>"))`

### <a name="val-validateelement"></a>`validateElement`

```sml
val validateElement : options -> Html.element -> diagnostic list
```

`validateElement options elem` validates element `elem` and its subtree using the given `options`.

**Example** `case Html.parseFragment HtmlConfig.default {contextNs = Html.HtmlNs, contextTag = "body"} "<p>Hi</p>" of [Html.Element e] => List.null (HtmlValidate.validateElement HtmlValidate.defaultOptions e) | _ => false`

### <a name="val-validatefragment"></a>`validateFragment`

```sml
val validateFragment : options -> {contextTag : string} -> Html.node list -> diagnostic list
```

`validateFragment options {contextTag} nodes` validates child `nodes` within context element `contextTag`.

**Example** `List.null (HtmlValidate.validateFragment HtmlValidate.defaultOptions {contextTag = "body"} (Html.parseFragment HtmlConfig.default {contextNs = Html.HtmlNs, contextTag = "body"} "<p>Hi</p>"))`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validatefragment.contexttag"></a>`contextTag` | `string` |  |

### <a name="val-isvalid"></a>`isValid`

```sml
val isValid : Html.document -> bool
```

`isValid doc` evaluates to `true` iff `validate doc` produces zero diagnostics with `severity = Error`.

**Example** `HtmlValidate.isValid (Html.parse "<!DOCTYPE html><html><head><title>T</title></head><body><p>Hi</p></body></html>")`

### <a name="val-formatdiagnostic"></a>`formatDiagnostic`

```sml
val formatDiagnostic : diagnostic -> string
```

`formatDiagnostic diag` formats `diag` as a human-readable diagnostic string.

**Example** `String.size (HtmlValidate.formatDiagnostic {severity = HtmlValidate.Error, category = HtmlValidate.Structure, code = "missing-title", path = "html > head", element = SOME "head", message = "missing title"}) > 0`

---

<sub>Generated by runedoc from lib/html/html\_validate\_sig.sml; do not edit.</sub>

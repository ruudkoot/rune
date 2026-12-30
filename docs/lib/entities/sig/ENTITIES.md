# signature ENTITIES

[Named character entities](../README.md) &rsaquo; Text and terminals &rsaquo; **ENTITIES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/entities/entities\_sig.sml](../../../../lib/entities/entities_sig.sml) |

## Synopsis

```sml
signature ENTITIES
structure Entities :> ENTITIES
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Entities`](../str/Entities.md) |  | [lib/entities/entities.sml](../../../../lib/entities/entities.sml) |

W3C XML Entity Definitions for Characters (Third Edition, 2023): lookup
of named character references across the HTML/MathML and ISO entity sets,
plus offline W3C Public/System catalog resolution for XML DTD external
subsets.

Several W3C character entities expand to two Unicode scalar values (for
example `bne` and `fjlig`), so replacement values are UTF-8 strings rather
than single code points. [`lookup`](#val-lookup) returns bare Unicode characters matching
HTML5 and CommonMark; [`setEntries`](#val-setentries) and [`lookupIn`](#val-lookupin) for XML DTD catalog
expansion preserve the leading space that W3C `.ent` files prepend to the
four combining-mark entities (`DotDot`, `DownBreve`, `TripleDot`, `tdot`)
for XML 1.1 full-normalization safety.

## Contents

[WHATWG HTML5 section 13.5 Character Reference Additions](#whatwg-html5-section-135-character-reference-additions)

## Interface

<pre>
signature ENTITIES =
sig
  val <a href="#val-version">version</a> : string
  datatype <a href="#type-set">set</a> =
      <a href="#con-htmlmathml">HtmlMathMl</a>
    | <a href="#con-w3call">W3cAll</a>
    | <a href="#con-xhtml1lat1">Xhtml1Lat1</a>
    | <a href="#con-xhtml1symbol">Xhtml1Symbol</a>
    | <a href="#con-xhtml1special">Xhtml1Special</a>
    | <a href="#con-isolat1">IsoLat1</a>
    | <a href="#con-isolat2">IsoLat2</a>
    | <a href="#con-isonum">IsoNum</a>
    | <a href="#con-isopub">IsoPub</a>
    | <a href="#con-isotech">IsoTech</a>
    | <a href="#con-isodia">IsoDia</a>
    | <a href="#con-isobox">IsoBox</a>
    | <a href="#con-isogrk1">IsoGrk1</a>
    | <a href="#con-isogrk2">IsoGrk2</a>
    | <a href="#con-isogrk3">IsoGrk3</a>
    | <a href="#con-isogrk4">IsoGrk4</a>
    | <a href="#con-isocyr1">IsoCyr1</a>
    | <a href="#con-isocyr2">IsoCyr2</a>
    | <a href="#con-isoamsa">IsoAmsA</a>
    | <a href="#con-isoamsb">IsoAmsB</a>
    | <a href="#con-isoamsc">IsoAmsC</a>
    | <a href="#con-isoamsn">IsoAmsN</a>
    | <a href="#con-isoamso">IsoAmsO</a>
    | <a href="#con-isoamsr">IsoAmsR</a>
    | <a href="#con-mmlextra">MmlExtra</a>
    | <a href="#con-mmlalias">MmlAlias</a>
  val <a href="#val-lookup">lookup</a> : string -&gt; string option
  val <a href="#val-lookupin">lookupIn</a> : set * string -&gt; string option
  val <a href="#val-entries">entries</a> : (string * string) vector
  val <a href="#val-setentries">setEntries</a> : set -&gt; (string * string) vector
  val <a href="#val-resolvecatalog">resolveCatalog</a> : {<a href="#fld-resolvecatalog.publicid">publicId</a> : string option, <a href="#fld-resolvecatalog.systemid">systemId</a> : string} -&gt; set option
  type <a href="#type-html_match">html_match</a> = {
    <a href="#fld-html_match.name">name</a> : string,
    <a href="#fld-html_match.value">value</a> : string,
    <a href="#fld-html_match.consumed">consumed</a> : int,
    <a href="#fld-html_match.terminated">terminated</a> : bool
  }
  val <a href="#val-lookuphtmllegacy">lookupHtmlLegacy</a> : string -&gt; string option
  val <a href="#val-htmllegacyentries">htmlLegacyEntries</a> : (string * string) vector
  val <a href="#val-matchhtmlprefix">matchHtmlPrefix</a> : string * int -&gt; html_match option
end
</pre>

### <a name="val-version"></a>`version`

```sml
val version : string
```

The pinned edition of W3C XML Entity Definitions for Characters.

**Example** `version = "3e-20230307"`

### <a name="type-set"></a>`set`

```sml
datatype set =
    HtmlMathMl
  | W3cAll
  | Xhtml1Lat1
  | Xhtml1Symbol
  | Xhtml1Special
  | IsoLat1
  | IsoLat2
  | IsoNum
  | IsoPub
  | IsoTech
  | IsoDia
  | IsoBox
  | IsoGrk1
  | IsoGrk2
  | IsoGrk3
  | IsoGrk4
  | IsoCyr1
  | IsoCyr2
  | IsoAmsA
  | IsoAmsB
  | IsoAmsC
  | IsoAmsN
  | IsoAmsO
  | IsoAmsR
  | MmlExtra
  | MmlAlias
```

Standard named entity sets defined by W3C `xml-entity-names` (3e).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-htmlmathml"></a>`HtmlMathMl` |  |  |
| <a name="con-w3call"></a>`W3cAll` |  |  |
| <a name="con-xhtml1lat1"></a>`Xhtml1Lat1` |  |  |
| <a name="con-xhtml1symbol"></a>`Xhtml1Symbol` |  |  |
| <a name="con-xhtml1special"></a>`Xhtml1Special` |  |  |
| <a name="con-isolat1"></a>`IsoLat1` |  |  |
| <a name="con-isolat2"></a>`IsoLat2` |  |  |
| <a name="con-isonum"></a>`IsoNum` |  |  |
| <a name="con-isopub"></a>`IsoPub` |  |  |
| <a name="con-isotech"></a>`IsoTech` |  |  |
| <a name="con-isodia"></a>`IsoDia` |  |  |
| <a name="con-isobox"></a>`IsoBox` |  |  |
| <a name="con-isogrk1"></a>`IsoGrk1` |  |  |
| <a name="con-isogrk2"></a>`IsoGrk2` |  |  |
| <a name="con-isogrk3"></a>`IsoGrk3` |  |  |
| <a name="con-isogrk4"></a>`IsoGrk4` |  |  |
| <a name="con-isocyr1"></a>`IsoCyr1` |  |  |
| <a name="con-isocyr2"></a>`IsoCyr2` |  |  |
| <a name="con-isoamsa"></a>`IsoAmsA` |  |  |
| <a name="con-isoamsb"></a>`IsoAmsB` |  |  |
| <a name="con-isoamsc"></a>`IsoAmsC` |  |  |
| <a name="con-isoamsn"></a>`IsoAmsN` |  |  |
| <a name="con-isoamso"></a>`IsoAmsO` |  |  |
| <a name="con-isoamsr"></a>`IsoAmsR` |  |  |
| <a name="con-mmlextra"></a>`MmlExtra` |  |  |
| <a name="con-mmlalias"></a>`MmlAlias` |  |  |

### <a name="val-lookup"></a>`lookup`

```sml
val lookup : string -> string option
```

`lookup name` is the UTF-8 character string of the HTML5 / MathML named
entity `name` (without `&` or `;`), or `NONE` if `name` is not in the
2,125-entry [`HtmlMathMl`](#con-htmlmathml) set.

**Example** `lookup "amp" = SOME "&" andalso lookup "copy" = SOME "\194\169" andalso lookup "notAnEntity" = NONE`

### <a name="val-lookupin"></a>`lookupIn`

```sml
val lookupIn : set * string -> string option
```

`lookupIn (s, name)` is the XML DTD replacement string of `name` in the
entity set `s`, or `NONE` if `s` does not define `name`.

**Example** `lookupIn (Xhtml1Lat1, "nbsp") = SOME "\194\160" andalso lookupIn (Xhtml1Lat1, "alpha") = NONE`

### <a name="val-entries"></a>`entries`

```sml
val entries : (string * string) vector
```

All 2,125 `(name, utf8Value)` pairs of the [`HtmlMathMl`](#con-htmlmathml) set, sorted by
`name`.

### <a name="val-setentries"></a>`setEntries`

```sml
val setEntries : set -> (string * string) vector
```

`setEntries s` is the sorted `(name, xmlReplacement)` vector for the
W3C entity set `s`.

**Example** `Vector.length (setEntries HtmlMathMl) = 2125`

### <a name="val-resolvecatalog"></a>`resolveCatalog`

```sml
val resolveCatalog : {publicId : string option, systemId : string} -> set option
```

`resolveCatalog {publicId, systemId}` matches standard W3C Public IDs or
System URIs to their offline entity set.

Recognises W3C and ISO 8879 / ISO 9573-13 Public IDs, and
`http://www.w3.org/2003/entities/2007/*.ent` (or `xhtml-*.ent`) System
URIs, returning `NONE` when unrecognised.

**Example** `resolveCatalog {publicId = SOME "-//W3C//ENTITIES Combined Set//EN//XML", systemId = ""} = SOME W3cAll`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resolvecatalog.publicid"></a>`publicId` | `string option` |  |
| <a name="fld-resolvecatalog.systemid"></a>`systemId` | `string` |  |

## WHATWG HTML5 section 13.5 Character Reference Additions

### <a name="type-html_match"></a>`html_match`

```sml
type html_match = {
  name : string,
  value : string,
  consumed : int,
  terminated : bool
}
```

Result of matching an HTML5 named character reference after `&`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-html_match.name"></a>`name` | `string` |  |
| <a name="fld-html_match.value"></a>`value` | `string` |  |
| <a name="fld-html_match.consumed"></a>`consumed` | `int` |  |
| <a name="fld-html_match.terminated"></a>`terminated` | `bool` |  |

### <a name="val-lookuphtmllegacy"></a>`lookupHtmlLegacy`

```sml
val lookupHtmlLegacy : string -> string option
```

`lookupHtmlLegacy name` is the UTF-8 string of legacy reference `name`.

Matches one of the 106 HTML5 legacy entries permitted without `;`,
or returns `NONE` if `name` requires a semicolon or is unknown.

**Example** `lookupHtmlLegacy "copy" = SOME "\194\169" andalso lookupHtmlLegacy "notin" = NONE`

### <a name="val-htmllegacyentries"></a>`htmlLegacyEntries`

```sml
val htmlLegacyEntries : (string * string) vector
```

All 106 legacy semicolon-less `(name, utf8Value)` pairs, sorted by `name`.

**Example** `Vector.length htmlLegacyEntries = 106`

### <a name="val-matchhtmlprefix"></a>`matchHtmlPrefix`

```sml
val matchHtmlPrefix : string * int -> html_match option
```

`matchHtmlPrefix (s, offset)` finds the longest HTML5 named reference.

Matches `s` starting at byte index `offset` (immediately after `&`),
checking all 2,231 WHATWG HTML section 13.5 entries (2,125 semicolon-terminated
and 106 legacy semicolon-less).

**Example** `case matchHtmlPrefix ("notit;rest", 0) of SOME m => #name m = "not" andalso not (#terminated m) andalso #consumed m = 3 | NONE => false`

---

<sub>Generated by runedoc from lib/entities/entities\_sig.sml; do not edit.</sub>

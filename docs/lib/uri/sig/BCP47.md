# signature BCP47

[URIs and IRIs](../README.md) &rsaquo; Protocols &rsaquo; **BCP47**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/uri/bcp47\_sig.sml](../../../../lib/uri/bcp47_sig.sml) |

## Synopsis

```sml
signature BCP47
structure Bcp47 :> BCP47
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Bcp47`](../str/Bcp47.md) | IETF BCP 47 (RFC 5646) language tag validation/canonicalization and RFC 4647 Basic &amp; Extended language-range filtering (docs/plans/lib/rdf.md, M1). | [lib/uri/bcp47.sml](../../../../lib/uri/bcp47.sml) |

IETF BCP 47 (RFC 5646) language tag validation, parsing, canonicalization,
and RFC 4647 Basic / Extended language-range filtering.

Shared by W3C RDF 1.1/1.2 (`rdf:langString`, `rdf:dirLangString`), SPARQL
`LANGMATCHES`, SHACL `sh:languageIn`, CSS Selectors `:lang(...)`, and
XSD `xs:language`.

## Interface

<pre>
signature BCP47 =
sig
  type <a href="#type-tag">tag</a> = {
    <a href="#fld-tag.raw">raw</a> : string,
    <a href="#fld-tag.language">language</a> : string,
    <a href="#fld-tag.extlangs">extlangs</a> : string list,
    <a href="#fld-tag.script">script</a> : string option,
    <a href="#fld-tag.region">region</a> : string option,
    <a href="#fld-tag.variants">variants</a> : string list,
    <a href="#fld-tag.extensions">extensions</a> : (char * string list) list,
    <a href="#fld-tag.privateuse">privateUse</a> : string list,
    <a href="#fld-tag.grandfathered">grandfathered</a> : bool
  }
  val <a href="#val-parse">parse</a> : string -&gt; tag option
  val <a href="#val-isvalid">isValid</a> : string -&gt; bool
  val <a href="#val-isxsdlanguage">isXsdLanguage</a> : string -&gt; bool
  val <a href="#val-canonicalize">canonicalize</a> : string -&gt; string option
  val <a href="#val-tolower">toLower</a> : string -&gt; string
  val <a href="#val-matchbasic">matchBasic</a> : {<a href="#fld-matchbasic.tag">tag</a> : string, <a href="#fld-matchbasic.range">range</a> : string} -&gt; bool
  val <a href="#val-matchextended">matchExtended</a> : {<a href="#fld-matchextended.tag">tag</a> : string, <a href="#fld-matchextended.range">range</a> : string} -&gt; bool
end
</pre>

### <a name="type-tag"></a>`tag`

```sml
type tag = {
  raw : string,
  language : string,
  extlangs : string list,
  script : string option,
  region : string option,
  variants : string list,
  extensions : (char * string list) list,
  privateUse : string list,
  grandfathered : bool
}
```

Structured components of a validated RFC 5646 language tag.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tag.raw"></a>`raw` | `string` |  |
| <a name="fld-tag.language"></a>`language` | `string` |  |
| <a name="fld-tag.extlangs"></a>`extlangs` | `string list` |  |
| <a name="fld-tag.script"></a>`script` | `string option` |  |
| <a name="fld-tag.region"></a>`region` | `string option` |  |
| <a name="fld-tag.variants"></a>`variants` | `string list` |  |
| <a name="fld-tag.extensions"></a>`extensions` | `(char * string list) list` |  |
| <a name="fld-tag.privateuse"></a>`privateUse` | `string list` |  |
| <a name="fld-tag.grandfathered"></a>`grandfathered` | `bool` |  |

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> tag option
```

`parse s` parses and validates `s` against the RFC 5646 section 2.1 ABNF.

**Example** `case Bcp47.parse "zh-Hans-CN" of SOME t => #script t = SOME "Hans" andalso #region t = SOME "CN" | NONE => false`

### <a name="val-isvalid"></a>`isValid`

```sml
val isValid : string -> bool
```

`isValid s` is `true` iff `s` is a well-formed RFC 5646 language tag.

**Example** `Bcp47.isValid "en-US" andalso Bcp47.isValid "x-default" andalso not (Bcp47.isValid "en-")`

### <a name="val-isxsdlanguage"></a>`isXsdLanguage`

```sml
val isXsdLanguage : string -> bool
```

`isXsdLanguage s` checks the W3C XSD 1.1 `xs:language` lexical space
(`[a-zA-Z]{1,8}(-[a-zA-Z0-9]{1,8})*`).

**Example** `Bcp47.isXsdLanguage "en-US" andalso not (Bcp47.isXsdLanguage "123")`

### <a name="val-canonicalize"></a>`canonicalize`

```sml
val canonicalize : string -> string option
```

`canonicalize s` formats a valid BCP 47 tag with RFC 5646 section 2.1.1
recommended casing (`ll-Ssss-RR`).

**Example** `Bcp47.canonicalize "ZH-hans-cn" = SOME "zh-Hans-CN"`

### <a name="val-tolower"></a>`toLower`

```sml
val toLower : string -> string
```

`toLower s` converts ASCII letters in language tag `s` to lowercase.

**Example** `Bcp47.toLower "en-GB" = "en-gb"`

### <a name="val-matchbasic"></a>`matchBasic`

```sml
val matchBasic : {tag : string, range : string} -> bool
```

`matchBasic {tag, range}` implements RFC 4647 section 3.3.1 Basic Filtering
(normative for SPARQL 1.1/1.2 `LANGMATCHES` and SHACL `sh:languageIn`).

**Example** `Bcp47.matchBasic {tag = "en-US", range = "en"} andalso Bcp47.matchBasic {tag = "fr", range = "*"} andalso not (Bcp47.matchBasic {tag = "en-US", range = "de"})`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-matchbasic.tag"></a>`tag` | `string` |  |
| <a name="fld-matchbasic.range"></a>`range` | `string` |  |

### <a name="val-matchextended"></a>`matchExtended`

```sml
val matchExtended : {tag : string, range : string} -> bool
```

`matchExtended {tag, range}` implements RFC 4647 section 3.3.2 Extended
Filtering (normative for CSS Selectors Level 4 `:lang(...)`).

**Example** `Bcp47.matchExtended {tag = "de-Latn-DE-1996", range = "de-*-DE"} andalso Bcp47.matchExtended {tag = "zh-Hant-TW", range = "*-Hant"}`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-matchextended.tag"></a>`tag` | `string` |  |
| <a name="fld-matchextended.range"></a>`range` | `string` |  |

## See also

[`URI`](../sig/URI.md)

---

<sub>Generated by runedoc from lib/uri/bcp47\_sig.sml; do not edit.</sub>

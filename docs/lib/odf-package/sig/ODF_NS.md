# signature ODF_NS

[OpenDocument Format Packaging](../README.md) &rsaquo; Data formats &rsaquo; **ODF_NS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 36 of 36 entries documented |
| Tests | not listed |
| Source | [lib/odf/package/odf\_ns\_sig.sml](../../../../lib/odf/package/odf_ns_sig.sml) |

## Synopsis

```sml
signature ODF_NS
structure OdfNs :> ODF_NS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OdfNs`](../str/OdfNs.md) | OASIS OpenDocument 1.0/1.1/1.2/1.3/1.4 namespace and media-type registry (docs/plans/lib/odf.md, M2). | [lib/odf/package/odf\_ns.sml](../../../../lib/odf/package/odf_ns.sml) |

OASIS OpenDocument 1.0/1.1/1.2/1.3/1.4 namespace, MIME media-type,
version, and foreign-extension (`loext:`, `calcext:`) registry.

## Contents

[Standard ODF XML Namespace URIs](#standard-odf-xml-namespace-uris)

## Interface

<pre>
signature ODF_NS =
sig
  datatype <a href="#type-odf_version">odf_version</a> = <a href="#con-v1_0">V1_0</a> | <a href="#con-v1_1">V1_1</a> | <a href="#con-v1_2">V1_2</a> | <a href="#con-v1_3">V1_3</a> | <a href="#con-v1_4">V1_4</a>
  datatype <a href="#type-doc_kind">doc_kind</a> =
      <a href="#con-text">Text</a>
    | <a href="#con-texttemplate">TextTemplate</a>
    | <a href="#con-textmaster">TextMaster</a>
    | <a href="#con-spreadsheet">Spreadsheet</a>
    | <a href="#con-spreadsheettemplate">SpreadsheetTemplate</a>
    | <a href="#con-presentation">Presentation</a>
    | <a href="#con-presentationtemplate">PresentationTemplate</a>
    | <a href="#con-graphics">Graphics</a>
    | <a href="#con-graphicstemplate">GraphicsTemplate</a>
    | <a href="#con-formula">Formula</a>
    | <a href="#con-chart">Chart</a>
    | <a href="#con-image">Image</a>
    | <a href="#con-database">Database</a>
    | <a href="#con-otherodf">OtherOdf</a> of string
  val <a href="#val-versiontostring">versionToString</a> : odf_version -&gt; string
  val <a href="#val-parseversion">parseVersion</a> : string -&gt; odf_version option
  val <a href="#val-mimetypeof">mimeTypeOf</a> : doc_kind -&gt; string
  val <a href="#val-kindfrommimetype">kindFromMimeType</a> : string -&gt; doc_kind
  val <a href="#val-istemplatekind">isTemplateKind</a> : doc_kind -&gt; bool
  val <a href="#val-bodyelementname">bodyElementName</a> : doc_kind -&gt; string
  val <a href="#val-nsoffice">nsOffice</a> : string
  val <a href="#val-nsstyle">nsStyle</a> : string
  val <a href="#val-nstext">nsText</a> : string
  val <a href="#val-nstable">nsTable</a> : string
  val <a href="#val-nsdraw">nsDraw</a> : string
  val <a href="#val-nsfo">nsFo</a> : string
  val <a href="#val-nsxlink">nsXlink</a> : string
  val <a href="#val-nsdc">nsDc</a> : string
  val <a href="#val-nsmeta">nsMeta</a> : string
  val <a href="#val-nsnumber">nsNumber</a> : string
  val <a href="#val-nssvg">nsSvg</a> : string
  val <a href="#val-nschart">nsChart</a> : string
  val <a href="#val-nsdr3d">nsDr3d</a> : string
  val <a href="#val-nsmath">nsMath</a> : string
  val <a href="#val-nsform">nsForm</a> : string
  val <a href="#val-nsscript">nsScript</a> : string
  val <a href="#val-nsconfig">nsConfig</a> : string
  val <a href="#val-nsanim">nsAnim</a> : string
  val <a href="#val-nssmil">nsSmil</a> : string
  val <a href="#val-nspresentation">nsPresentation</a> : string
  val <a href="#val-nsmanifest">nsManifest</a> : string
  val <a href="#val-nsdsig">nsDsig</a> : string
  val <a href="#val-nsof">nsOf</a> : string
  val <a href="#val-nsrdf">nsRdf</a> : string
  val <a href="#val-nspkg">nsPkg</a> : string
  val <a href="#val-nsodfrdf">nsOdfRdf</a> : string
  val <a href="#val-nsloext">nsLoext</a> : string
  val <a href="#val-nscalcext">nsCalcext</a> : string
end
</pre>

### <a name="type-odf_version"></a>`odf_version`

```sml
datatype odf_version = V1_0 | V1_1 | V1_2 | V1_3 | V1_4
```

OpenDocument specification version.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-v1_0"></a>`V1_0` |  |  |
| <a name="con-v1_1"></a>`V1_1` |  |  |
| <a name="con-v1_2"></a>`V1_2` |  |  |
| <a name="con-v1_3"></a>`V1_3` |  |  |
| <a name="con-v1_4"></a>`V1_4` |  |  |

### <a name="type-doc_kind"></a>`doc_kind`

```sml
datatype doc_kind =
    Text
  | TextTemplate
  | TextMaster
  | Spreadsheet
  | SpreadsheetTemplate
  | Presentation
  | PresentationTemplate
  | Graphics
  | GraphicsTemplate
  | Formula
  | Chart
  | Image
  | Database
  | OtherOdf of string
```

OpenDocument document class corresponding to its root `mimetype`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-text"></a>`Text` |  |  |
| <a name="con-texttemplate"></a>`TextTemplate` |  |  |
| <a name="con-textmaster"></a>`TextMaster` |  |  |
| <a name="con-spreadsheet"></a>`Spreadsheet` |  |  |
| <a name="con-spreadsheettemplate"></a>`SpreadsheetTemplate` |  |  |
| <a name="con-presentation"></a>`Presentation` |  |  |
| <a name="con-presentationtemplate"></a>`PresentationTemplate` |  |  |
| <a name="con-graphics"></a>`Graphics` |  |  |
| <a name="con-graphicstemplate"></a>`GraphicsTemplate` |  |  |
| <a name="con-formula"></a>`Formula` |  |  |
| <a name="con-chart"></a>`Chart` |  |  |
| <a name="con-image"></a>`Image` |  |  |
| <a name="con-database"></a>`Database` |  |  |
| <a name="con-otherodf"></a>`OtherOdf` | `string` |  |

### <a name="val-versiontostring"></a>`versionToString`

```sml
val versionToString : odf_version -> string
```

`versionToString v` formats `v` as `"1.0"`..`"1.4"`.

**Example** `versionToString V1_3 = "1.3"`

### <a name="val-parseversion"></a>`parseVersion`

```sml
val parseVersion : string -> odf_version option
```

`parseVersion s` parses an `office:version` or `manifest:version` string.

**Example** `parseVersion "1.4" = SOME V1_4`

### <a name="val-mimetypeof"></a>`mimeTypeOf`

```sml
val mimeTypeOf : doc_kind -> string
```

`mimeTypeOf k` returns the canonical OASIS ODF MIME media type for `k`.

**Example** `mimeTypeOf Text = "application/vnd.oasis.opendocument.text"`

### <a name="val-kindfrommimetype"></a>`kindFromMimeType`

```sml
val kindFromMimeType : string -> doc_kind
```

`kindFromMimeType s` maps an ODF MIME media type string to [`doc_kind`](#type-doc_kind).

**Example** `kindFromMimeType "application/vnd.oasis.opendocument.spreadsheet" = Spreadsheet`

### <a name="val-istemplatekind"></a>`isTemplateKind`

```sml
val isTemplateKind : doc_kind -> bool
```

`isTemplateKind k` is `true` for template media types (`.ott`/`.ots`/`.otp`/`.otg`).

### <a name="val-bodyelementname"></a>`bodyElementName`

```sml
val bodyElementName : doc_kind -> string
```

`bodyElementName k` returns the `<office:body>` child local name for `k` (`"text"`, `"spreadsheet"`, `"presentation"`, `"drawing"`, `"chart"`, `"image"`).

## Standard ODF XML Namespace URIs

### <a name="val-nsoffice"></a>`nsOffice`

```sml
val nsOffice : string
```

ODF `office:` namespace URI.

### <a name="val-nsstyle"></a>`nsStyle`

```sml
val nsStyle : string
```

ODF `style:` namespace URI.

### <a name="val-nstext"></a>`nsText`

```sml
val nsText : string
```

ODF `text:` namespace URI.

### <a name="val-nstable"></a>`nsTable`

```sml
val nsTable : string
```

ODF `table:` namespace URI.

### <a name="val-nsdraw"></a>`nsDraw`

```sml
val nsDraw : string
```

ODF `draw:` namespace URI.

### <a name="val-nsfo"></a>`nsFo`

```sml
val nsFo : string
```

ODF `fo:` (XSL-FO compatible) namespace URI.

### <a name="val-nsxlink"></a>`nsXlink`

```sml
val nsXlink : string
```

W3C XLink `xlink:` namespace URI.

### <a name="val-nsdc"></a>`nsDc`

```sml
val nsDc : string
```

Dublin Core `dc:` namespace URI.

### <a name="val-nsmeta"></a>`nsMeta`

```sml
val nsMeta : string
```

ODF `meta:` namespace URI.

### <a name="val-nsnumber"></a>`nsNumber`

```sml
val nsNumber : string
```

ODF `number:` data-style namespace URI.

### <a name="val-nssvg"></a>`nsSvg`

```sml
val nsSvg : string
```

ODF `svg:` (SVG-compatible) namespace URI.

### <a name="val-nschart"></a>`nsChart`

```sml
val nsChart : string
```

ODF `chart:` namespace URI.

### <a name="val-nsdr3d"></a>`nsDr3d`

```sml
val nsDr3d : string
```

ODF `dr3d:` 3D-scene namespace URI.

### <a name="val-nsmath"></a>`nsMath`

```sml
val nsMath : string
```

W3C MathML `math:` namespace URI.

### <a name="val-nsform"></a>`nsForm`

```sml
val nsForm : string
```

ODF `form:` namespace URI.

### <a name="val-nsscript"></a>`nsScript`

```sml
val nsScript : string
```

ODF `script:` namespace URI.

### <a name="val-nsconfig"></a>`nsConfig`

```sml
val nsConfig : string
```

ODF `config:` namespace URI.

### <a name="val-nsanim"></a>`nsAnim`

```sml
val nsAnim : string
```

ODF `anim:` animation namespace URI.

### <a name="val-nssmil"></a>`nsSmil`

```sml
val nsSmil : string
```

W3C SMIL `smil:` transition namespace URI.

### <a name="val-nspresentation"></a>`nsPresentation`

```sml
val nsPresentation : string
```

ODF `presentation:` namespace URI.

### <a name="val-nsmanifest"></a>`nsManifest`

```sml
val nsManifest : string
```

ODF `manifest:` package-manifest namespace URI.

### <a name="val-nsdsig"></a>`nsDsig`

```sml
val nsDsig : string
```

ODF `dsig:` document-signature namespace URI.

### <a name="val-nsof"></a>`nsOf`

```sml
val nsOf : string
```

ODF Part 4 OpenFormula `of:` namespace URI.

### <a name="val-nsrdf"></a>`nsRdf`

```sml
val nsRdf : string
```

W3C RDF `rdf:` namespace URI.

### <a name="val-nspkg"></a>`nsPkg`

```sml
val nsPkg : string
```

ODF package RDF `pkg:` namespace URI.

### <a name="val-nsodfrdf"></a>`nsOdfRdf`

```sml
val nsOdfRdf : string
```

ODF RDF vocabulary `odf:` namespace URI.

### <a name="val-nsloext"></a>`nsLoext`

```sml
val nsLoext : string
```

LibreOffice extension `loext:` namespace URI.

### <a name="val-nscalcext"></a>`nsCalcext`

```sml
val nsCalcext : string
```

LibreOffice Calc extension `calcext:` namespace URI.

---

<sub>Generated by runedoc from lib/odf/package/odf\_ns\_sig.sml; do not edit.</sub>

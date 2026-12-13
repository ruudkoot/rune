# signature OOXML_NS

[Office Open XML](../README.md) &rsaquo; Data formats &rsaquo; **OOXML_NS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/ooxml/ooxml\_ns\_sig.sml](../../../../lib/ooxml/ooxml_ns_sig.sml) |

## Synopsis

```sml
signature OOXML_NS
structure OoxmlNs :> OOXML_NS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OoxmlNs`](../str/OoxmlNs.md) | Unified ISO/IEC 29500-1 (Strict), ISO/IEC 29500-4 (Transitional), and Office 2010-365 namespace, relationship, and ST\_Xstring registry (docs/plans/lib/ooxml.md, M4). | [lib/ooxml/ooxml\_ns.sml](../../../../lib/ooxml/ooxml_ns.sml) |

Unified ISO/IEC 29500-1 (Strict), ISO/IEC 29500-4 (Transitional), and
Office 2010-365 namespace, relationship-type, content-type, and ST\_Xstring
(`_xHHHH_`) registry.

## Interface

<pre>
signature OOXML_NS =
sig
  datatype <a href="#type-conformance">conformance</a> = <a href="#con-transitional">Transitional</a> | <a href="#con-strict">Strict</a>
  datatype <a href="#type-ns_family">ns_family</a> =
      <a href="#con-nswml">NsWml</a>
    | <a href="#con-nssml">NsSml</a>
    | <a href="#con-nspml">NsPml</a>
    | <a href="#con-nsdml">NsDml</a>
    | <a href="#con-nsdmlchart">NsDmlChart</a>
    | <a href="#con-nsdmldiagram">NsDmlDiagram</a>
    | <a href="#con-nsdmlpic">NsDmlPic</a>
    | <a href="#con-nsdmlwp">NsDmlWp</a>
    | <a href="#con-nsdmlxdr">NsDmlXdr</a>
    | <a href="#con-nsdmllocked">NsDmlLocked</a>
    | <a href="#con-nsmath">NsMath</a>
    | <a href="#con-nsrel">NsRel</a>
    | <a href="#con-nspkgrel">NsPkgRel</a>
    | <a href="#con-nsmce">NsMce</a>
    | <a href="#con-nsextprops">NsExtProps</a>
    | <a href="#con-nscustomprops">NsCustomProps</a>
    | <a href="#con-nsvt">NsVt</a>
    | <a href="#con-nsvml">NsVml</a>
    | <a href="#con-nsoffice">NsOffice</a>
    | <a href="#con-nsvmlword">NsVmlWord</a>
    | <a href="#con-nsvmlexcel">NsVmlExcel</a>
    | <a href="#con-nsw14">NsW14</a> | <a href="#con-nsw15">NsW15</a> | <a href="#con-nsw16se">NsW16Se</a> | <a href="#con-nsw16cid">NsW16Cid</a>
    | <a href="#con-nsx14">NsX14</a> | <a href="#con-nsx15">NsX15</a> | <a href="#con-nsxr">NsXr</a> | <a href="#con-nsxltc">NsXltc</a> | <a href="#con-nsxlda">NsXlda</a>
    | <a href="#con-nsp14">NsP14</a> | <a href="#con-nsp15">NsP15</a> | <a href="#con-nsp159">NsP159</a>
    | <a href="#con-nsa14">NsA14</a> | <a href="#con-nsa16">NsA16</a> | <a href="#con-nsasvg">NsAsvg</a> | <a href="#con-nschartex">NsChartEx</a>
  datatype <a href="#type-rel_kind">rel_kind</a> =
      <a href="#con-relofficedocument">RelOfficeDocument</a>
    | <a href="#con-relcoreproperties">RelCoreProperties</a>
    | <a href="#con-relextendedproperties">RelExtendedProperties</a>
    | <a href="#con-relcustomproperties">RelCustomProperties</a>
    | <a href="#con-relthumbnail">RelThumbnail</a>
    | <a href="#con-relstyles">RelStyles</a>
    | <a href="#con-relnumbering">RelNumbering</a>
    | <a href="#con-relsettings">RelSettings</a>
    | <a href="#con-relwebsettings">RelWebSettings</a>
    | <a href="#con-relfonttable">RelFontTable</a>
    | <a href="#con-relfootnotes">RelFootnotes</a>
    | <a href="#con-relendnotes">RelEndnotes</a>
    | <a href="#con-relcomments">RelComments</a>
    | <a href="#con-relcommentsextended">RelCommentsExtended</a>
    | <a href="#con-relheader">RelHeader</a>
    | <a href="#con-relfooter">RelFooter</a>
    | <a href="#con-relhyperlink">RelHyperlink</a>
    | <a href="#con-relimage">RelImage</a>
    | <a href="#con-relchart">RelChart</a>
    | <a href="#con-relchartex">RelChartEx</a>
    | <a href="#con-reltheme">RelTheme</a>
    | <a href="#con-relworksheet">RelWorksheet</a>
    | <a href="#con-relchartsheet">RelChartsheet</a>
    | <a href="#con-relsharedstrings">RelSharedStrings</a>
    | <a href="#con-relcalcchain">RelCalcChain</a>
    | <a href="#con-reltable">RelTable</a>
    | <a href="#con-relpivottable">RelPivotTable</a>
    | <a href="#con-relpivotcachedef">RelPivotCacheDef</a>
    | <a href="#con-relpivotcacherecs">RelPivotCacheRecs</a>
    | <a href="#con-reldrawing">RelDrawing</a>
    | <a href="#con-relvmldrawing">RelVmlDrawing</a>
    | <a href="#con-relexternallink">RelExternalLink</a>
    | <a href="#con-relthreadedcomments">RelThreadedComments</a>
    | <a href="#con-relpersons">RelPersons</a>
    | <a href="#con-relmetadata">RelMetadata</a>
    | <a href="#con-relslide">RelSlide</a>
    | <a href="#con-relslidelayout">RelSlideLayout</a>
    | <a href="#con-relslidemaster">RelSlideMaster</a>
    | <a href="#con-relnotesslide">RelNotesSlide</a>
    | <a href="#con-relnotesmaster">RelNotesMaster</a>
    | <a href="#con-relhandoutmaster">RelHandoutMaster</a>
    | <a href="#con-relpresprops">RelPresProps</a>
    | <a href="#con-relviewprops">RelViewProps</a>
    | <a href="#con-reltablestyles">RelTableStyles</a>
    | <a href="#con-relcommentauthors">RelCommentAuthors</a>
    | <a href="#con-relvbaproject">RelVbaProject</a>
    | <a href="#con-relcustomxml">RelCustomXml</a>
    | <a href="#con-relpackage">RelPackage</a>
    | <a href="#con-reloleobject">RelOleObject</a>
    | <a href="#con-relaudio">RelAudio</a>
    | <a href="#con-relvideo">RelVideo</a>
    | <a href="#con-reldigitalsignatureorigin">RelDigitalSignatureOrigin</a>
    | <a href="#con-reldigitalsignature">RelDigitalSignature</a>
  val <a href="#val-nsuri">nsUri</a> : conformance * ns_family -&gt; string
  val <a href="#val-nsprefix">nsPrefix</a> : ns_family -&gt; string
  val <a href="#val-classifyns">classifyNs</a> : string -&gt; (ns_family * conformance option) option
  val <a href="#val-isfamily">isFamily</a> : ns_family -&gt; XmlName.qname -&gt; bool
  val <a href="#val-iselem">isElem</a> : ns_family * string -&gt; Xml.element -&gt; bool
  val <a href="#val-reluri">relUri</a> : conformance * rel_kind -&gt; string
  val <a href="#val-classifyrel">classifyRel</a> : string -&gt; (rel_kind * conformance option) option
  val <a href="#val-detectconformance">detectConformance</a> : Opc.package -&gt; conformance
  val <a href="#val-convertxmlconformance">convertXmlConformance</a> : conformance -&gt; Xml.document -&gt; Xml.document
  val <a href="#val-decodexstring">decodeXstring</a> : string -&gt; string
  val <a href="#val-encodexstring">encodeXstring</a> : string -&gt; string
end
</pre>

### <a name="type-conformance"></a>`conformance`

```sml
datatype conformance = Transitional | Strict
```

ISO/IEC 29500 conformance class ([`Transitional`](#con-transitional) \= Part 4, [`Strict`](#con-strict) \= Part 1).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-transitional"></a>`Transitional` |  |  |
| <a name="con-strict"></a>`Strict` |  |  |

### <a name="type-ns_family"></a>`ns_family`

```sml
datatype ns_family =
    NsWml
  | NsSml
  | NsPml
  | NsDml
  | NsDmlChart
  | NsDmlDiagram
  | NsDmlPic
  | NsDmlWp
  | NsDmlXdr
  | NsDmlLocked
  | NsMath
  | NsRel
  | NsPkgRel
  | NsMce
  | NsExtProps
  | NsCustomProps
  | NsVt
  | NsVml
  | NsOffice
  | NsVmlWord
  | NsVmlExcel
  | NsW14 | NsW15 | NsW16Se | NsW16Cid
  | NsX14 | NsX15 | NsXr | NsXltc | NsXlda
  | NsP14 | NsP15 | NsP159
  | NsA14 | NsA16 | NsAsvg | NsChartEx
```

Logical OOXML namespace families mapped cleanly across Strict, Transitional,
and Office 2010-365 extension URIs.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nswml"></a>`NsWml` |  | WordprocessingML main |
| <a name="con-nssml"></a>`NsSml` |  | SpreadsheetML main |
| <a name="con-nspml"></a>`NsPml` |  | PresentationML main |
| <a name="con-nsdml"></a>`NsDml` |  | DrawingML main |
| <a name="con-nsdmlchart"></a>`NsDmlChart` |  | DrawingML chart |
| <a name="con-nsdmldiagram"></a>`NsDmlDiagram` |  | DrawingML diagram/SmartArt |
| <a name="con-nsdmlpic"></a>`NsDmlPic` |  | DrawingML picture |
| <a name="con-nsdmlwp"></a>`NsDmlWp` |  | WordprocessingDrawing |
| <a name="con-nsdmlxdr"></a>`NsDmlXdr` |  | SpreadsheetDrawing |
| <a name="con-nsdmllocked"></a>`NsDmlLocked` |  | LockedCanvas |
| <a name="con-nsmath"></a>`NsMath` |  | OMML |
| <a name="con-nsrel"></a>`NsRel` |  | officeDocument/relationships `r:` |
| <a name="con-nspkgrel"></a>`NsPkgRel` |  | package/relationships |
| <a name="con-nsmce"></a>`NsMce` |  | markup-compatibility |
| <a name="con-nsextprops"></a>`NsExtProps` |  | extended-properties |
| <a name="con-nscustomprops"></a>`NsCustomProps` |  | custom-properties |
| <a name="con-nsvt"></a>`NsVt` |  | docPropsVTypes |
| <a name="con-nsvml"></a>`NsVml` |  | Part 4 VML `v:` |
| <a name="con-nsoffice"></a>`NsOffice` |  | Part 4 Office `o:` |
| <a name="con-nsvmlword"></a>`NsVmlWord` |  | Part 4 `w10:` |
| <a name="con-nsvmlexcel"></a>`NsVmlExcel` |  | Part 4 `x:` |
| <a name="con-nsw14"></a>`NsW14` |  |  |
| <a name="con-nsw15"></a>`NsW15` |  |  |
| <a name="con-nsw16se"></a>`NsW16Se` |  |  |
| <a name="con-nsw16cid"></a>`NsW16Cid` |  |  |
| <a name="con-nsx14"></a>`NsX14` |  |  |
| <a name="con-nsx15"></a>`NsX15` |  |  |
| <a name="con-nsxr"></a>`NsXr` |  |  |
| <a name="con-nsxltc"></a>`NsXltc` |  |  |
| <a name="con-nsxlda"></a>`NsXlda` |  |  |
| <a name="con-nsp14"></a>`NsP14` |  |  |
| <a name="con-nsp15"></a>`NsP15` |  |  |
| <a name="con-nsp159"></a>`NsP159` |  |  |
| <a name="con-nsa14"></a>`NsA14` |  |  |
| <a name="con-nsa16"></a>`NsA16` |  |  |
| <a name="con-nsasvg"></a>`NsAsvg` |  |  |
| <a name="con-nschartex"></a>`NsChartEx` |  |  |

### <a name="type-rel_kind"></a>`rel_kind`

```sml
datatype rel_kind =
    RelOfficeDocument
  | RelCoreProperties
  | RelExtendedProperties
  | RelCustomProperties
  | RelThumbnail
  | RelStyles
  | RelNumbering
  | RelSettings
  | RelWebSettings
  | RelFontTable
  | RelFootnotes
  | RelEndnotes
  | RelComments
  | RelCommentsExtended
  | RelHeader
  | RelFooter
  | RelHyperlink
  | RelImage
  | RelChart
  | RelChartEx
  | RelTheme
  | RelWorksheet
  | RelChartsheet
  | RelSharedStrings
  | RelCalcChain
  | RelTable
  | RelPivotTable
  | RelPivotCacheDef
  | RelPivotCacheRecs
  | RelDrawing
  | RelVmlDrawing
  | RelExternalLink
  | RelThreadedComments
  | RelPersons
  | RelMetadata
  | RelSlide
  | RelSlideLayout
  | RelSlideMaster
  | RelNotesSlide
  | RelNotesMaster
  | RelHandoutMaster
  | RelPresProps
  | RelViewProps
  | RelTableStyles
  | RelCommentAuthors
  | RelVbaProject
  | RelCustomXml
  | RelPackage
  | RelOleObject
  | RelAudio
  | RelVideo
  | RelDigitalSignatureOrigin
  | RelDigitalSignature
```

Logical OPC/OOXML relationship types mapped across Strict and Transitional URIs.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-relofficedocument"></a>`RelOfficeDocument` |  |  |
| <a name="con-relcoreproperties"></a>`RelCoreProperties` |  |  |
| <a name="con-relextendedproperties"></a>`RelExtendedProperties` |  |  |
| <a name="con-relcustomproperties"></a>`RelCustomProperties` |  |  |
| <a name="con-relthumbnail"></a>`RelThumbnail` |  |  |
| <a name="con-relstyles"></a>`RelStyles` |  |  |
| <a name="con-relnumbering"></a>`RelNumbering` |  |  |
| <a name="con-relsettings"></a>`RelSettings` |  |  |
| <a name="con-relwebsettings"></a>`RelWebSettings` |  |  |
| <a name="con-relfonttable"></a>`RelFontTable` |  |  |
| <a name="con-relfootnotes"></a>`RelFootnotes` |  |  |
| <a name="con-relendnotes"></a>`RelEndnotes` |  |  |
| <a name="con-relcomments"></a>`RelComments` |  |  |
| <a name="con-relcommentsextended"></a>`RelCommentsExtended` |  |  |
| <a name="con-relheader"></a>`RelHeader` |  |  |
| <a name="con-relfooter"></a>`RelFooter` |  |  |
| <a name="con-relhyperlink"></a>`RelHyperlink` |  |  |
| <a name="con-relimage"></a>`RelImage` |  |  |
| <a name="con-relchart"></a>`RelChart` |  |  |
| <a name="con-relchartex"></a>`RelChartEx` |  |  |
| <a name="con-reltheme"></a>`RelTheme` |  |  |
| <a name="con-relworksheet"></a>`RelWorksheet` |  |  |
| <a name="con-relchartsheet"></a>`RelChartsheet` |  |  |
| <a name="con-relsharedstrings"></a>`RelSharedStrings` |  |  |
| <a name="con-relcalcchain"></a>`RelCalcChain` |  |  |
| <a name="con-reltable"></a>`RelTable` |  |  |
| <a name="con-relpivottable"></a>`RelPivotTable` |  |  |
| <a name="con-relpivotcachedef"></a>`RelPivotCacheDef` |  |  |
| <a name="con-relpivotcacherecs"></a>`RelPivotCacheRecs` |  |  |
| <a name="con-reldrawing"></a>`RelDrawing` |  |  |
| <a name="con-relvmldrawing"></a>`RelVmlDrawing` |  |  |
| <a name="con-relexternallink"></a>`RelExternalLink` |  |  |
| <a name="con-relthreadedcomments"></a>`RelThreadedComments` |  |  |
| <a name="con-relpersons"></a>`RelPersons` |  |  |
| <a name="con-relmetadata"></a>`RelMetadata` |  |  |
| <a name="con-relslide"></a>`RelSlide` |  |  |
| <a name="con-relslidelayout"></a>`RelSlideLayout` |  |  |
| <a name="con-relslidemaster"></a>`RelSlideMaster` |  |  |
| <a name="con-relnotesslide"></a>`RelNotesSlide` |  |  |
| <a name="con-relnotesmaster"></a>`RelNotesMaster` |  |  |
| <a name="con-relhandoutmaster"></a>`RelHandoutMaster` |  |  |
| <a name="con-relpresprops"></a>`RelPresProps` |  |  |
| <a name="con-relviewprops"></a>`RelViewProps` |  |  |
| <a name="con-reltablestyles"></a>`RelTableStyles` |  |  |
| <a name="con-relcommentauthors"></a>`RelCommentAuthors` |  |  |
| <a name="con-relvbaproject"></a>`RelVbaProject` |  |  |
| <a name="con-relcustomxml"></a>`RelCustomXml` |  |  |
| <a name="con-relpackage"></a>`RelPackage` |  |  |
| <a name="con-reloleobject"></a>`RelOleObject` |  |  |
| <a name="con-relaudio"></a>`RelAudio` |  |  |
| <a name="con-relvideo"></a>`RelVideo` |  |  |
| <a name="con-reldigitalsignatureorigin"></a>`RelDigitalSignatureOrigin` |  |  |
| <a name="con-reldigitalsignature"></a>`RelDigitalSignature` |  |  |

### <a name="val-nsuri"></a>`nsUri`

```sml
val nsUri : conformance * ns_family -> string
```

`nsUri (conf, fam)` returns the canonical namespace URI for `fam` under `conf`.

**Example** `nsUri (Strict, NsWml) = "http://purl.oclc.org/ooxml/wordprocessingml/main"`

### <a name="val-nsprefix"></a>`nsPrefix`

```sml
val nsPrefix : ns_family -> string
```

`nsPrefix fam` returns the conventional Office XML prefix for `fam`.

### <a name="val-classifyns"></a>`classifyNs`

```sml
val classifyNs : string -> (ns_family * conformance option) option
```

`classifyNs uri` maps any Strict, Transitional, or Office extension URI to its family and optional conformance class.

### <a name="val-isfamily"></a>`isFamily`

```sml
val isFamily : ns_family -> XmlName.qname -> bool
```

`isFamily fam qn` is `true` iff expanded name `qn` belongs to logical namespace family `fam` (Strict or Transitional).

### <a name="val-iselem"></a>`isElem`

```sml
val isElem : ns_family * string -> Xml.element -> bool
```

`isElem (fam, localName) el` is `true` iff `el` matches logical namespace family `fam` and `localName`.

### <a name="val-reluri"></a>`relUri`

```sml
val relUri : conformance * rel_kind -> string
```

`relUri (conf, kind)` returns the canonical relationship Type URI for `kind` under `conf`.

### <a name="val-classifyrel"></a>`classifyRel`

```sml
val classifyRel : string -> (rel_kind * conformance option) option
```

`classifyRel uri` maps any Strict or Transitional relationship Type URI to its [`rel_kind`](#type-rel_kind).

### <a name="val-detectconformance"></a>`detectConformance`

```sml
val detectConformance : Opc.package -> conformance
```

`detectConformance pkg` inspects root relationships and main document XML to determine [`Strict`](#con-strict) vs [`Transitional`](#con-transitional).

### <a name="val-convertxmlconformance"></a>`convertXmlConformance`

```sml
val convertXmlConformance : conformance -> Xml.document -> Xml.document
```

`convertXmlConformance target doc` rewrites all Strict/Transitional namespace URIs in `doc` to `target`.

### <a name="val-decodexstring"></a>`decodeXstring`

```sml
val decodeXstring : string -> string
```

`decodeXstring s` decodes ECMA-376 section 22.9.2.19 `_xHHHH_` escapes in `s`.

**Example** `decodeXstring "a_x000D_b" = "a\rb"`

### <a name="val-encodexstring"></a>`encodeXstring`

```sml
val encodeXstring : string -> string
```

`encodeXstring s` encodes XML-invalid control characters and literal `_xHHHH_` patterns per ECMA-376 section 22.9.2.19.

**Example** `decodeXstring (encodeXstring "a_x0041_\001b") = "a_x0041_\001b"`

---

<sub>Generated by runedoc from lib/ooxml/ooxml\_ns\_sig.sml; do not edit.</sub>

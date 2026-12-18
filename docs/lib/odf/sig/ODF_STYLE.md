# signature ODF_STYLE

[OpenDocument Format](../README.md) &rsaquo; Data formats &rsaquo; **ODF_STYLE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/odf/odf\_style\_sig.sml](../../../../lib/odf/odf_style_sig.sml) |

## Synopsis

```sml
signature ODF_STYLE
structure OdfStyle :> ODF_STYLE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OdfStyle`](../str/OdfStyle.md) | ODF Part 3 sections 16-20 Style Registry and Inheritance Cascade (docs/plans/lib/odf.md, M4). | [lib/odf/odf\_style.sml](../../../../lib/odf/odf_style.sml) |

ODF Part 3 sections 16-20 Style Registry, Inheritance Cascade
(`default-style -> parent-style -> automatic-style`), Master Pages,
Page Layouts, List Styles, and Font Face Declarations.

## Interface

<pre>
signature ODF_STYLE =
sig
  datatype <a href="#type-style_family">style_family</a> =
      <a href="#con-famparagraph">FamParagraph</a> | <a href="#con-famtext">FamText</a> | <a href="#con-famsection">FamSection</a> | <a href="#con-famtable">FamTable</a> | <a href="#con-famtablecolumn">FamTableColumn</a>
    | <a href="#con-famtablerow">FamTableRow</a> | <a href="#con-famtablecell">FamTableCell</a> | <a href="#con-famgraphic">FamGraphic</a> | <a href="#con-fampresentation">FamPresentation</a>
    | <a href="#con-famdrawingpage">FamDrawingPage</a> | <a href="#con-famchart">FamChart</a> | <a href="#con-famruby">FamRuby</a> | <a href="#con-famother">FamOther</a> of string
  type <a href="#type-text_props">text_props</a> = {
    <a href="#fld-text_props.fontname">fontName</a> : string option,
    <a href="#fld-text_props.fontsizept">fontSizePt</a> : real option,
    <a href="#fld-text_props.bold">bold</a> : bool option,
    <a href="#fld-text_props.italic">italic</a> : bool option,
    <a href="#fld-text_props.underline">underline</a> : string option,
    <a href="#fld-text_props.strike">strike</a> : string option,
    <a href="#fld-text_props.color">color</a> : Color.t option,
    <a href="#fld-text_props.backgroundcolor">backgroundColor</a> : Color.t option,
    <a href="#fld-text_props.language">language</a> : string option,
    <a href="#fld-text_props.country">country</a> : string option
  }
  type <a href="#type-para_props">para_props</a> = {
    <a href="#fld-para_props.align">align</a> : string option,
    <a href="#fld-para_props.margintoppt">marginTopPt</a> : real option,
    <a href="#fld-para_props.marginbottompt">marginBottomPt</a> : real option,
    <a href="#fld-para_props.marginleftpt">marginLeftPt</a> : real option,
    <a href="#fld-para_props.marginrightpt">marginRightPt</a> : real option,
    <a href="#fld-para_props.textindentpt">textIndentPt</a> : real option,
    <a href="#fld-para_props.lineheight">lineHeight</a> : string option,
    <a href="#fld-para_props.breakbefore">breakBefore</a> : string option,
    <a href="#fld-para_props.keepwithnext">keepWithNext</a> : bool option,
    <a href="#fld-para_props.backgroundcolor">backgroundColor</a> : Color.t option
  }
  type <a href="#type-page_layout">page_layout</a> = {
    <a href="#fld-page_layout.name">name</a> : string,
    <a href="#fld-page_layout.widthmm">widthMm</a> : real,
    <a href="#fld-page_layout.heightmm">heightMm</a> : real,
    <a href="#fld-page_layout.landscape">landscape</a> : bool,
    <a href="#fld-page_layout.margintopmm">marginTopMm</a> : real,
    <a href="#fld-page_layout.marginbottommm">marginBottomMm</a> : real,
    <a href="#fld-page_layout.marginleftmm">marginLeftMm</a> : real,
    <a href="#fld-page_layout.marginrightmm">marginRightMm</a> : real
  }
  type <a href="#type-master_page">master_page</a> = {
    <a href="#fld-master_page.name">name</a> : string,
    <a href="#fld-master_page.pagelayoutname">pageLayoutName</a> : string option,
    <a href="#fld-master_page.nextstylename">nextStyleName</a> : string option,
    <a href="#fld-master_page.headerxml">headerXml</a> : Xml.element option,
    <a href="#fld-master_page.footerxml">footerXml</a> : Xml.element option
  }
  type <a href="#type-style_def">style_def</a> = {
    <a href="#fld-style_def.name">name</a> : string,
    <a href="#fld-style_def.displayname">displayName</a> : string option,
    <a href="#fld-style_def.family">family</a> : style_family,
    <a href="#fld-style_def.parentstylename">parentStyleName</a> : string option,
    <a href="#fld-style_def.datastylename">dataStyleName</a> : string option,
    <a href="#fld-style_def.masterpagename">masterPageName</a> : string option,
    <a href="#fld-style_def.isdefault">isDefault</a> : bool,
    <a href="#fld-style_def.isautomatic">isAutomatic</a> : bool,
    <a href="#fld-style_def.textprops">textProps</a> : text_props,
    <a href="#fld-style_def.paraprops">paraProps</a> : para_props,
    <a href="#fld-style_def.raw">raw</a> : Xml.element option
  }
  type <a href="#type-style_sheet">style_sheet</a>
  val <a href="#val-emptytextprops">emptyTextProps</a> : text_props
  val <a href="#val-emptyparaprops">emptyParaProps</a> : para_props
  val <a href="#val-emptystylesheet">emptyStyleSheet</a> : style_sheet
  val <a href="#val-parsestylesheet">parseStyleSheet</a> : {<a href="#fld-parsestylesheet.stylesxml">stylesXml</a> : Xml.document option, <a href="#fld-parsestylesheet.contentxml">contentXml</a> : Xml.document option} -&gt; style_sheet
  val <a href="#val-findstyle">findStyle</a> : style_sheet * style_family * string -&gt; style_def option
  val <a href="#val-resolvetextprops">resolveTextProps</a> : style_sheet * style_family * string option -&gt; text_props
  val <a href="#val-resolveparaprops">resolveParaProps</a> : style_sheet * string option -&gt; para_props
  val <a href="#val-pagelayouts">pageLayouts</a> : style_sheet -&gt; page_layout list
  val <a href="#val-masterpages">masterPages</a> : style_sheet -&gt; master_page list
  val <a href="#val-familytostring">familyToString</a> : style_family -&gt; string
end
</pre>

### <a name="type-style_family"></a>`style_family`

```sml
datatype style_family =
    FamParagraph | FamText | FamSection | FamTable | FamTableColumn
  | FamTableRow | FamTableCell | FamGraphic | FamPresentation
  | FamDrawingPage | FamChart | FamRuby | FamOther of string
```

ODF `style:family` categories.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-famparagraph"></a>`FamParagraph` |  |  |
| <a name="con-famtext"></a>`FamText` |  |  |
| <a name="con-famsection"></a>`FamSection` |  |  |
| <a name="con-famtable"></a>`FamTable` |  |  |
| <a name="con-famtablecolumn"></a>`FamTableColumn` |  |  |
| <a name="con-famtablerow"></a>`FamTableRow` |  |  |
| <a name="con-famtablecell"></a>`FamTableCell` |  |  |
| <a name="con-famgraphic"></a>`FamGraphic` |  |  |
| <a name="con-fampresentation"></a>`FamPresentation` |  |  |
| <a name="con-famdrawingpage"></a>`FamDrawingPage` |  |  |
| <a name="con-famchart"></a>`FamChart` |  |  |
| <a name="con-famruby"></a>`FamRuby` |  |  |
| <a name="con-famother"></a>`FamOther` | `string` |  |

### <a name="type-text_props"></a>`text_props`

```sml
type text_props = {
  fontName : string option,
  fontSizePt : real option,
  bold : bool option,
  italic : bool option,
  underline : string option,
  strike : string option,
  color : Color.t option,
  backgroundColor : Color.t option,
  language : string option,
  country : string option
}
```

Resolved text formatting properties (`<style:text-properties>`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-text_props.fontname"></a>`fontName` | `string option` |  |
| <a name="fld-text_props.fontsizept"></a>`fontSizePt` | `real option` |  |
| <a name="fld-text_props.bold"></a>`bold` | `bool option` |  |
| <a name="fld-text_props.italic"></a>`italic` | `bool option` |  |
| <a name="fld-text_props.underline"></a>`underline` | `string option` |  |
| <a name="fld-text_props.strike"></a>`strike` | `string option` |  |
| <a name="fld-text_props.color"></a>`color` | `Color.t option` |  |
| <a name="fld-text_props.backgroundcolor"></a>`backgroundColor` | `Color.t option` |  |
| <a name="fld-text_props.language"></a>`language` | `string option` |  |
| <a name="fld-text_props.country"></a>`country` | `string option` |  |

### <a name="type-para_props"></a>`para_props`

```sml
type para_props = {
  align : string option,
  marginTopPt : real option,
  marginBottomPt : real option,
  marginLeftPt : real option,
  marginRightPt : real option,
  textIndentPt : real option,
  lineHeight : string option,
  breakBefore : string option,
  keepWithNext : bool option,
  backgroundColor : Color.t option
}
```

Resolved paragraph formatting properties (`<style:paragraph-properties>`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-para_props.align"></a>`align` | `string option` |  |
| <a name="fld-para_props.margintoppt"></a>`marginTopPt` | `real option` |  |
| <a name="fld-para_props.marginbottompt"></a>`marginBottomPt` | `real option` |  |
| <a name="fld-para_props.marginleftpt"></a>`marginLeftPt` | `real option` |  |
| <a name="fld-para_props.marginrightpt"></a>`marginRightPt` | `real option` |  |
| <a name="fld-para_props.textindentpt"></a>`textIndentPt` | `real option` |  |
| <a name="fld-para_props.lineheight"></a>`lineHeight` | `string option` |  |
| <a name="fld-para_props.breakbefore"></a>`breakBefore` | `string option` |  |
| <a name="fld-para_props.keepwithnext"></a>`keepWithNext` | `bool option` |  |
| <a name="fld-para_props.backgroundcolor"></a>`backgroundColor` | `Color.t option` |  |

### <a name="type-page_layout"></a>`page_layout`

```sml
type page_layout = {
  name : string,
  widthMm : real,
  heightMm : real,
  landscape : bool,
  marginTopMm : real,
  marginBottomMm : real,
  marginLeftMm : real,
  marginRightMm : real
}
```

Parsed `<style:page-layout>` geometry in millimeters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-page_layout.name"></a>`name` | `string` |  |
| <a name="fld-page_layout.widthmm"></a>`widthMm` | `real` |  |
| <a name="fld-page_layout.heightmm"></a>`heightMm` | `real` |  |
| <a name="fld-page_layout.landscape"></a>`landscape` | `bool` |  |
| <a name="fld-page_layout.margintopmm"></a>`marginTopMm` | `real` |  |
| <a name="fld-page_layout.marginbottommm"></a>`marginBottomMm` | `real` |  |
| <a name="fld-page_layout.marginleftmm"></a>`marginLeftMm` | `real` |  |
| <a name="fld-page_layout.marginrightmm"></a>`marginRightMm` | `real` |  |

### <a name="type-master_page"></a>`master_page`

```sml
type master_page = {
  name : string,
  pageLayoutName : string option,
  nextStyleName : string option,
  headerXml : Xml.element option,
  footerXml : Xml.element option
}
```

Parsed `<style:master-page>` entry with optional header/footer XML.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-master_page.name"></a>`name` | `string` |  |
| <a name="fld-master_page.pagelayoutname"></a>`pageLayoutName` | `string option` |  |
| <a name="fld-master_page.nextstylename"></a>`nextStyleName` | `string option` |  |
| <a name="fld-master_page.headerxml"></a>`headerXml` | `Xml.element option` |  |
| <a name="fld-master_page.footerxml"></a>`footerXml` | `Xml.element option` |  |

### <a name="type-style_def"></a>`style_def`

```sml
type style_def = {
  name : string,
  displayName : string option,
  family : style_family,
  parentStyleName : string option,
  dataStyleName : string option,
  masterPageName : string option,
  isDefault : bool,
  isAutomatic : bool,
  textProps : text_props,
  paraProps : para_props,
  raw : Xml.element option
}
```

One named, automatic, or default `<style:style>` / `<style:default-style>` definition.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-style_def.name"></a>`name` | `string` |  |
| <a name="fld-style_def.displayname"></a>`displayName` | `string option` |  |
| <a name="fld-style_def.family"></a>`family` | `style_family` |  |
| <a name="fld-style_def.parentstylename"></a>`parentStyleName` | `string option` |  |
| <a name="fld-style_def.datastylename"></a>`dataStyleName` | `string option` |  |
| <a name="fld-style_def.masterpagename"></a>`masterPageName` | `string option` |  |
| <a name="fld-style_def.isdefault"></a>`isDefault` | `bool` |  |
| <a name="fld-style_def.isautomatic"></a>`isAutomatic` | `bool` |  |
| <a name="fld-style_def.textprops"></a>`textProps` | `text_props` |  |
| <a name="fld-style_def.paraprops"></a>`paraProps` | `para_props` |  |
| <a name="fld-style_def.raw"></a>`raw` | `Xml.element option` |  |

### <a name="type-style_sheet"></a>`style_sheet`

```sml
type style_sheet
```

Combined immutable stylesheet indexed across styles.xml and content.xml.

### <a name="val-emptytextprops"></a>`emptyTextProps`

```sml
val emptyTextProps : text_props
```

Empty text properties record.

### <a name="val-emptyparaprops"></a>`emptyParaProps`

```sml
val emptyParaProps : para_props
```

Empty paragraph properties record.

### <a name="val-emptystylesheet"></a>`emptyStyleSheet`

```sml
val emptyStyleSheet : style_sheet
```

Empty stylesheet with no styles, page layouts, or master pages.

**Example** `null (pageLayouts emptyStyleSheet) andalso null (masterPages emptyStyleSheet)`

### <a name="val-parsestylesheet"></a>`parseStyleSheet`

```sml
val parseStyleSheet : {stylesXml : Xml.document option, contentXml : Xml.document option} -> style_sheet
```

`parseStyleSheet {stylesXml, contentXml}` parses all styles, default styles,
page layouts, and master pages from styles.xml and content.xml.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parsestylesheet.stylesxml"></a>`stylesXml` | `Xml.document option` |  |
| <a name="fld-parsestylesheet.contentxml"></a>`contentXml` | `Xml.document option` |  |

### <a name="val-findstyle"></a>`findStyle`

```sml
val findStyle : style_sheet * style_family * string -> style_def option
```

`findStyle (sheet, fam, name)` looks up a named or automatic style in family `fam`.

### <a name="val-resolvetextprops"></a>`resolveTextProps`

```sml
val resolveTextProps : style_sheet * style_family * string option -> text_props
```

`resolveTextProps (sheet, fam, nameOpt)` resolves the full inheritance cascade
`default-style -> parent-style* -> style` for text properties.

### <a name="val-resolveparaprops"></a>`resolveParaProps`

```sml
val resolveParaProps : style_sheet * string option -> para_props
```

`resolveParaProps (sheet, nameOpt)` resolves the full inheritance cascade
for paragraph properties.

### <a name="val-pagelayouts"></a>`pageLayouts`

```sml
val pageLayouts : style_sheet -> page_layout list
```

`pageLayouts sheet` returns all parsed `<style:page-layout>` definitions.

### <a name="val-masterpages"></a>`masterPages`

```sml
val masterPages : style_sheet -> master_page list
```

`masterPages sheet` returns all parsed `<style:master-page>` definitions.

### <a name="val-familytostring"></a>`familyToString`

```sml
val familyToString : style_family -> string
```

`familyToString f` formats `f` as its ODF `style:family` attribute string.

**Example** `familyToString FamParagraph = "paragraph"`

---

<sub>Generated by runedoc from lib/odf/odf\_style\_sig.sml; do not edit.</sub>

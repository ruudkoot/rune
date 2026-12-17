# signature OOXML_COLOR

[Office Open XML](../README.md) &rsaquo; Data formats &rsaquo; **OOXML_COLOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/ooxml/ooxml\_color\_sig.sml](../../../../lib/ooxml/ooxml_color_sig.sml) |

## Synopsis

```sml
signature OOXML_COLOR
structure OoxmlColor :> OOXML_COLOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OoxmlColor`](../str/OoxmlColor.md) | DrawingML, WordprocessingML, and SpreadsheetML color model, 28 transforms, Themes, and lib/color bridge (docs/plans/lib/ooxml.md, M4). | [lib/ooxml/ooxml\_color.sml](../../../../lib/ooxml/ooxml_color.sml) |

DrawingML, WordprocessingML, and SpreadsheetML color model, all 28 DrawingML
color transforms, Theme color/font/format schemes, and `lib/color` bridge.

## Interface

<pre>
signature OOXML_COLOR =
sig
  datatype <a href="#type-scheme_slot">scheme_slot</a> =
      <a href="#con-dk1">Dk1</a> | <a href="#con-lt1">Lt1</a> | <a href="#con-dk2">Dk2</a> | <a href="#con-lt2">Lt2</a>
    | <a href="#con-accent1">Accent1</a> | <a href="#con-accent2">Accent2</a> | <a href="#con-accent3">Accent3</a> | <a href="#con-accent4">Accent4</a> | <a href="#con-accent5">Accent5</a> | <a href="#con-accent6">Accent6</a>
    | <a href="#con-hlink">Hlink</a> | <a href="#con-folhlink">FolHlink</a>
    | <a href="#con-bg1">Bg1</a> | <a href="#con-tx1">Tx1</a> | <a href="#con-bg2">Bg2</a> | <a href="#con-tx2">Tx2</a> | <a href="#con-phclr">PhClr</a>
  datatype <a href="#type-color_transform">color_transform</a> =
      <a href="#con-tint">Tint</a> of real | <a href="#con-shade">Shade</a> of real
    | <a href="#con-alpha">Alpha</a> of real | <a href="#con-alphamod">AlphaMod</a> of real | <a href="#con-alphaoff">AlphaOff</a> of real
    | <a href="#con-hue">Hue</a> of real | <a href="#con-huemod">HueMod</a> of real | <a href="#con-hueoff">HueOff</a> of real
    | <a href="#con-sat">Sat</a> of real | <a href="#con-satmod">SatMod</a> of real | <a href="#con-satoff">SatOff</a> of real
    | <a href="#con-lum">Lum</a> of real | <a href="#con-lummod">LumMod</a> of real | <a href="#con-lumoff">LumOff</a> of real
    | <a href="#con-red">Red</a> of real | <a href="#con-redmod">RedMod</a> of real | <a href="#con-redoff">RedOff</a> of real
    | <a href="#con-green">Green</a> of real | <a href="#con-greenmod">GreenMod</a> of real | <a href="#con-greenoff">GreenOff</a> of real
    | <a href="#con-blue">Blue</a> of real | <a href="#con-bluemod">BlueMod</a> of real | <a href="#con-blueoff">BlueOff</a> of real
    | <a href="#con-comp">Comp</a> | <a href="#con-inv">Inv</a> | <a href="#con-gray">Gray</a> | <a href="#con-gamma">Gamma</a> | <a href="#con-invgamma">InvGamma</a>
  datatype <a href="#type-color_spec">color_spec</a> =
      <a href="#con-srgb">Srgb</a> of string * color_transform list
    | <a href="#con-scrgb">Scrgb</a> of {<a href="#fld-scrgb.r">r</a> : real, <a href="#fld-scrgb.g">g</a> : real, <a href="#fld-scrgb.b">b</a> : real, <a href="#fld-scrgb.transforms">transforms</a> : color_transform list}
    | <a href="#con-hsl">Hsl</a> of {<a href="#fld-hsl.h">h</a> : real, <a href="#fld-hsl.s">s</a> : real, <a href="#fld-hsl.l">l</a> : real, <a href="#fld-hsl.transforms">transforms</a> : color_transform list}
    | <a href="#con-preset">Preset</a> of string * color_transform list
    | <a href="#con-system">System</a> of {<a href="#fld-system.name">name</a> : string, <a href="#fld-system.lastclr">lastClr</a> : string option, <a href="#fld-system.transforms">transforms</a> : color_transform list}
    | <a href="#con-scheme">Scheme</a> of scheme_slot * color_transform list
    | <a href="#con-excelindexed">ExcelIndexed</a> of int * real option
  type <a href="#type-font_collection">font_collection</a> = {
    <a href="#fld-font_collection.latin">latin</a> : string,
    <a href="#fld-font_collection.eastasia">eastAsia</a> : string,
    <a href="#fld-font_collection.complexscript">complexScript</a> : string,
    <a href="#fld-font_collection.scripts">scripts</a> : (string * string) list
  }
  type <a href="#type-theme">theme</a> = {
    <a href="#fld-theme.name">name</a> : string,
    <a href="#fld-theme.clrschemename">clrSchemeName</a> : string,
    <a href="#fld-theme.colors">colors</a> : (scheme_slot * color_spec) list,
    <a href="#fld-theme.fontschemename">fontSchemeName</a> : string,
    <a href="#fld-theme.majorfont">majorFont</a> : font_collection,
    <a href="#fld-theme.minorfont">minorFont</a> : font_collection,
    <a href="#fld-theme.raw">raw</a> : Xml.document option
  }
  type <a href="#type-color_map">color_map</a> = (scheme_slot * scheme_slot) list
  val <a href="#val-defaultofficetheme">defaultOfficeTheme</a> : theme
  val <a href="#val-parsetheme">parseTheme</a> : Xml.document -&gt; theme
  val <a href="#val-writetheme">writeTheme</a> : OoxmlNs.conformance -&gt; theme -&gt; Xml.document
  val <a href="#val-parsecolorelement">parseColorElement</a> : Xml.element -&gt; color_spec option
  val <a href="#val-writecolorelement">writeColorElement</a> : OoxmlNs.conformance -&gt; color_spec -&gt; Xml.element
  val <a href="#val-resolve">resolve</a> : {<a href="#fld-resolve.theme">theme</a> : theme option, <a href="#fld-resolve.colormap">colorMap</a> : color_map, <a href="#fld-resolve.phclr">phClr</a> : Color.t option} -&gt; color_spec -&gt; Color.t
  val <a href="#val-presetcolor">presetColor</a> : string -&gt; Color.t option
  val <a href="#val-excelindexedcolor">excelIndexedColor</a> : int -&gt; Color.t option
end
</pre>

### <a name="type-scheme_slot"></a>`scheme_slot`

```sml
datatype scheme_slot =
    Dk1 | Lt1 | Dk2 | Lt2
  | Accent1 | Accent2 | Accent3 | Accent4 | Accent5 | Accent6
  | Hlink | FolHlink
  | Bg1 | Tx1 | Bg2 | Tx2 | PhClr
```

DrawingML Theme color scheme slots (`ST_SchemeColorVal`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dk1"></a>`Dk1` |  |  |
| <a name="con-lt1"></a>`Lt1` |  |  |
| <a name="con-dk2"></a>`Dk2` |  |  |
| <a name="con-lt2"></a>`Lt2` |  |  |
| <a name="con-accent1"></a>`Accent1` |  |  |
| <a name="con-accent2"></a>`Accent2` |  |  |
| <a name="con-accent3"></a>`Accent3` |  |  |
| <a name="con-accent4"></a>`Accent4` |  |  |
| <a name="con-accent5"></a>`Accent5` |  |  |
| <a name="con-accent6"></a>`Accent6` |  |  |
| <a name="con-hlink"></a>`Hlink` |  |  |
| <a name="con-folhlink"></a>`FolHlink` |  |  |
| <a name="con-bg1"></a>`Bg1` |  |  |
| <a name="con-tx1"></a>`Tx1` |  |  |
| <a name="con-bg2"></a>`Bg2` |  |  |
| <a name="con-tx2"></a>`Tx2` |  |  |
| <a name="con-phclr"></a>`PhClr` |  |  |

### <a name="type-color_transform"></a>`color_transform`

```sml
datatype color_transform =
    Tint of real | Shade of real
  | Alpha of real | AlphaMod of real | AlphaOff of real
  | Hue of real | HueMod of real | HueOff of real
  | Sat of real | SatMod of real | SatOff of real
  | Lum of real | LumMod of real | LumOff of real
  | Red of real | RedMod of real | RedOff of real
  | Green of real | GreenMod of real | GreenOff of real
  | Blue of real | BlueMod of real | BlueOff of real
  | Comp | Inv | Gray | Gamma | InvGamma
```

All 28 ECMA-376 section 20.1.2.3 DrawingML color transform modifiers.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tint"></a>`Tint` | `real` |  |
| <a name="con-shade"></a>`Shade` | `real` |  |
| <a name="con-alpha"></a>`Alpha` | `real` |  |
| <a name="con-alphamod"></a>`AlphaMod` | `real` |  |
| <a name="con-alphaoff"></a>`AlphaOff` | `real` |  |
| <a name="con-hue"></a>`Hue` | `real` |  |
| <a name="con-huemod"></a>`HueMod` | `real` |  |
| <a name="con-hueoff"></a>`HueOff` | `real` |  |
| <a name="con-sat"></a>`Sat` | `real` |  |
| <a name="con-satmod"></a>`SatMod` | `real` |  |
| <a name="con-satoff"></a>`SatOff` | `real` |  |
| <a name="con-lum"></a>`Lum` | `real` |  |
| <a name="con-lummod"></a>`LumMod` | `real` |  |
| <a name="con-lumoff"></a>`LumOff` | `real` |  |
| <a name="con-red"></a>`Red` | `real` |  |
| <a name="con-redmod"></a>`RedMod` | `real` |  |
| <a name="con-redoff"></a>`RedOff` | `real` |  |
| <a name="con-green"></a>`Green` | `real` |  |
| <a name="con-greenmod"></a>`GreenMod` | `real` |  |
| <a name="con-greenoff"></a>`GreenOff` | `real` |  |
| <a name="con-blue"></a>`Blue` | `real` |  |
| <a name="con-bluemod"></a>`BlueMod` | `real` |  |
| <a name="con-blueoff"></a>`BlueOff` | `real` |  |
| <a name="con-comp"></a>`Comp` |  |  |
| <a name="con-inv"></a>`Inv` |  |  |
| <a name="con-gray"></a>`Gray` |  |  |
| <a name="con-gamma"></a>`Gamma` |  |  |
| <a name="con-invgamma"></a>`InvGamma` |  |  |

### <a name="type-color_spec"></a>`color_spec`

```sml
datatype color_spec =
    Srgb of string * color_transform list
  | Scrgb of {r : real, g : real, b : real, transforms : color_transform list}
  | Hsl of {h : real, s : real, l : real, transforms : color_transform list}
  | Preset of string * color_transform list
  | System of {name : string, lastClr : string option, transforms : color_transform list}
  | Scheme of scheme_slot * color_transform list
  | ExcelIndexed of int * real option
```

Unified OOXML color specification.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-srgb"></a>`Srgb` | `string * color_transform list` |  |
| <a name="con-scrgb"></a>`Scrgb` | `{r : real, g : real, b : real, transforms : color_transform list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scrgb.r"></a>`r` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scrgb.g"></a>`g` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scrgb.b"></a>`b` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scrgb.transforms"></a>`transforms` | `color_transform list` |  |
| <a name="con-hsl"></a>`Hsl` | `{h : real, s : real, l : real, transforms : color_transform list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hsl.h"></a>`h` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hsl.s"></a>`s` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hsl.l"></a>`l` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hsl.transforms"></a>`transforms` | `color_transform list` |  |
| <a name="con-preset"></a>`Preset` | `string * color_transform list` |  |
| <a name="con-system"></a>`System` | `{name : string, lastClr : string option, transforms : color_transform list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-system.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-system.lastclr"></a>`lastClr` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-system.transforms"></a>`transforms` | `color_transform list` |  |
| <a name="con-scheme"></a>`Scheme` | `scheme_slot * color_transform list` |  |
| <a name="con-excelindexed"></a>`ExcelIndexed` | `int * real option` |  |

### <a name="type-font_collection"></a>`font_collection`

```sml
type font_collection = {
  latin : string,
  eastAsia : string,
  complexScript : string,
  scripts : (string * string) list
}
```

Major or minor font collection inside `theme/theme1.xml`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-font_collection.latin"></a>`latin` | `string` |  |
| <a name="fld-font_collection.eastasia"></a>`eastAsia` | `string` |  |
| <a name="fld-font_collection.complexscript"></a>`complexScript` | `string` |  |
| <a name="fld-font_collection.scripts"></a>`scripts` | `(string * string) list` |  |

### <a name="type-theme"></a>`theme`

```sml
type theme = {
  name : string,
  clrSchemeName : string,
  colors : (scheme_slot * color_spec) list,
  fontSchemeName : string,
  majorFont : font_collection,
  minorFont : font_collection,
  raw : Xml.document option
}
```

Parsed DrawingML Theme (`a:theme`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-theme.name"></a>`name` | `string` |  |
| <a name="fld-theme.clrschemename"></a>`clrSchemeName` | `string` |  |
| <a name="fld-theme.colors"></a>`colors` | `(scheme_slot * color_spec) list` |  |
| <a name="fld-theme.fontschemename"></a>`fontSchemeName` | `string` |  |
| <a name="fld-theme.majorfont"></a>`majorFont` | `font_collection` |  |
| <a name="fld-theme.minorfont"></a>`minorFont` | `font_collection` |  |
| <a name="fld-theme.raw"></a>`raw` | `Xml.document option` |  |

### <a name="type-color_map"></a>`color_map`

```sml
type color_map = (scheme_slot * scheme_slot) list
```

Color map remapping logical `bg1`/`tx1`/`bg2`/`tx2` slots onto theme slots.

### <a name="val-defaultofficetheme"></a>`defaultOfficeTheme`

```sml
val defaultOfficeTheme : theme
```

Standard Office theme (`Office` palette + `Calibri`/`Calibri Light`).

### <a name="val-parsetheme"></a>`parseTheme`

```sml
val parseTheme : Xml.document -> theme
```

`parseTheme doc` parses `a:theme` (`theme/theme1.xml`).

### <a name="val-writetheme"></a>`writeTheme`

```sml
val writeTheme : OoxmlNs.conformance -> theme -> Xml.document
```

`writeTheme conf th` serializes `th` into a schema-valid `a:theme` XML document.

### <a name="val-parsecolorelement"></a>`parseColorElement`

```sml
val parseColorElement : Xml.element -> color_spec option
```

`parseColorElement el` parses any DrawingML color element (`a:srgbClr`, `a:schemeClr`, `a:prstClr`, etc.).

### <a name="val-writecolorelement"></a>`writeColorElement`

```sml
val writeColorElement : OoxmlNs.conformance -> color_spec -> Xml.element
```

`writeColorElement conf spec` serializes `spec` into a DrawingML color element.

### <a name="val-resolve"></a>`resolve`

```sml
val resolve : {theme : theme option, colorMap : color_map, phClr : Color.t option} -> color_spec -> Color.t
```

`resolve ctx spec` evaluates theme lookup, color mapping, Excel tinting,
and all 28 DrawingML transforms directly into `lib/color` [`Color.t`](../../color/sig/COLOR.md#type-t).

**Example** `Color.toHex6 (resolve {theme = NONE, colorMap = [], phClr = NONE} (Srgb ("4472C4", []))) = "#4472c4"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resolve.theme"></a>`theme` | `theme option` |  |
| <a name="fld-resolve.colormap"></a>`colorMap` | `color_map` |  |
| <a name="fld-resolve.phclr"></a>`phClr` | `Color.t option` |  |

### <a name="val-presetcolor"></a>`presetColor`

```sml
val presetColor : string -> Color.t option
```

`presetColor name` resolves any of the 140 DrawingML `ST_PresetColorVal` names to [`Color.t`](../../color/sig/COLOR.md#type-t).

### <a name="val-excelindexedcolor"></a>`excelIndexedColor`

```sml
val excelIndexedColor : int -> Color.t option
```

`excelIndexedColor idx` resolves legacy 64-entry Excel indexed color palette (`0..63`) to [`Color.t`](../../color/sig/COLOR.md#type-t).

---

<sub>Generated by runedoc from lib/ooxml/ooxml\_color\_sig.sml; do not edit.</sub>

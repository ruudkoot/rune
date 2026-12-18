# signature OOXML_PPTX

[Office Open XML](../README.md) &rsaquo; Data formats &rsaquo; **OOXML_PPTX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 42 of 42 entries documented |
| Tests | not listed |
| Source | [lib/ooxml/ooxml\_pptx\_sig.sml](../../../../lib/ooxml/ooxml_pptx_sig.sml) |

## Synopsis

```sml
signature OOXML_PPTX
structure OoxmlPptx :> OOXML_PPTX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OoxmlPptx`](../str/OoxmlPptx.md) | ISO/IEC 29500-1 section 19 &amp; Part 4 PresentationML (.pptx/.pptm/.potx/.ppsx) reader with 3-tier Master -\> Layout -\> Slide inheritance, creator, and lossless surgical updater (docs/plans/lib/ooxml.md, M9). | [lib/ooxml/ooxml\_pptx.sml](../../../../lib/ooxml/ooxml_pptx.sml) |

ISO/IEC 29500-1 section 19 &amp; Part 4 PresentationML (`.pptx`, `.pptm`,
`.potx`, `.potm`, `.ppsx`, `.ppsm`) reader with 3-tier Master -\> Layout -\>
Slide placeholder inheritance, creator, and lossless surgical updater.

## Contents

[Opening &amp; Inspection](#opening--inspection) &middot;
[From-Scratch Creation &amp; Lossless Surgical Editor](#from-scratch-creation--lossless-surgical-editor)

## Interface

<pre>
signature OOXML_PPTX =
sig
  type <a href="#type-presentation">presentation</a>
  type <a href="#type-editor">editor</a>
  type <a href="#type-placeholder_ref">placeholder_ref</a> = {
    <a href="#fld-placeholder_ref.phtype">phType</a> : string option,
    <a href="#fld-placeholder_ref.idx">idx</a> : int option
  }
  type <a href="#type-slide_shape">slide_shape</a> = {
    <a href="#fld-slide_shape.placeholder">placeholder</a> : placeholder_ref option,
    <a href="#fld-slide_shape.node">node</a> : OoxmlDrawing.shape_node
  }
  type <a href="#type-slide_transition">slide_transition</a> = {
    <a href="#fld-slide_transition.kind">kind</a> : string,
    <a href="#fld-slide_transition.speed">speed</a> : string option,
    <a href="#fld-slide_transition.advanceonclick">advanceOnClick</a> : bool,
    <a href="#fld-slide_transition.advanceafterms">advanceAfterMs</a> : int option,
    <a href="#fld-slide_transition.raw">raw</a> : Xml.element
  }
  type <a href="#type-slide_comment">slide_comment</a> = {
    <a href="#fld-slide_comment.authorid">authorId</a> : int,
    <a href="#fld-slide_comment.authorname">authorName</a> : string option,
    <a href="#fld-slide_comment.text">text</a> : string,
    <a href="#fld-slide_comment.date">date</a> : DateTime.instant option
  }
  type <a href="#type-slide_layout">slide_layout</a> = {
    <a href="#fld-slide_layout.partname">partName</a> : OpcUri.part_name,
    <a href="#fld-slide_layout.name">name</a> : string,
    <a href="#fld-slide_layout.layouttype">layoutType</a> : string option,
    <a href="#fld-slide_layout.shapes">shapes</a> : slide_shape list
  }
  type <a href="#type-slide_master">slide_master</a> = {
    <a href="#fld-slide_master.partname">partName</a> : OpcUri.part_name,
    <a href="#fld-slide_master.theme">theme</a> : OoxmlColor.theme option,
    <a href="#fld-slide_master.colormap">colorMap</a> : OoxmlColor.color_map,
    <a href="#fld-slide_master.layouts">layouts</a> : slide_layout list,
    <a href="#fld-slide_master.shapes">shapes</a> : slide_shape list
  }
  type <a href="#type-slide">slide</a> = {
    <a href="#fld-slide.index">index</a> : int,
    <a href="#fld-slide.slideid">slideId</a> : int,
    <a href="#fld-slide.partname">partName</a> : OpcUri.part_name,
    <a href="#fld-slide.layoutpart">layoutPart</a> : OpcUri.part_name option,
    <a href="#fld-slide.hidden">hidden</a> : bool,
    <a href="#fld-slide.shapes">shapes</a> : slide_shape list,
    <a href="#fld-slide.notestext">notesText</a> : string option,
    <a href="#fld-slide.comments">comments</a> : slide_comment list,
    <a href="#fld-slide.transition">transition</a> : slide_transition option,
    <a href="#fld-slide.hasanimations">hasAnimations</a> : bool
  }
  val <a href="#val-size16x9">size16x9</a> : {<a href="#fld-size16x9.width">width</a> : OoxmlUnit.emu, <a href="#fld-size16x9.height">height</a> : OoxmlUnit.emu}
  val <a href="#val-size4x3">size4x3</a> : {<a href="#fld-size4x3.width">width</a> : OoxmlUnit.emu, <a href="#fld-size4x3.height">height</a> : OoxmlUnit.emu}
  val <a href="#val-frompackage">fromPackage</a> : Opc.package -&gt; presentation
  val <a href="#val-openbytes">openBytes</a> : Word8Vector.vector -&gt; presentation
  val <a href="#val-openfile">openFile</a> : string -&gt; presentation
  val <a href="#val-close">close</a> : presentation -&gt; unit
  val <a href="#val-packageof">packageOf</a> : presentation -&gt; Opc.package
  val <a href="#val-conformanceof">conformanceOf</a> : presentation -&gt; OoxmlNs.conformance
  val <a href="#val-slidesize">slideSize</a> : presentation -&gt; {<a href="#fld-slidesize.cx">cx</a> : OoxmlUnit.emu, <a href="#fld-slidesize.cy">cy</a> : OoxmlUnit.emu}
  val <a href="#val-hasmacros">hasMacros</a> : presentation -&gt; bool
  val <a href="#val-masters">masters</a> : presentation -&gt; slide_master list
  val <a href="#val-slides">slides</a> : presentation -&gt; slide list
  val <a href="#val-resolveshapexfrm">resolveShapeXfrm</a> : presentation * slide * slide_shape -&gt; OoxmlDrawing.xfrm option
  val <a href="#val-extracttext">extractText</a> : presentation -&gt; string
  val <a href="#val-topretty">toPretty</a> : presentation -&gt; unit Pretty.doc
  val <a href="#val-createeditor">createEditor</a> : {<a href="#fld-createeditor.conformance">conformance</a> : OoxmlNs.conformance, <a href="#fld-createeditor.width">width</a> : OoxmlUnit.emu, <a href="#fld-createeditor.height">height</a> : OoxmlUnit.emu} -&gt; editor
  val <a href="#val-editpresentation">editPresentation</a> : presentation -&gt; editor
  val <a href="#val-editbytes">editBytes</a> : Word8Vector.vector -&gt; editor
  val <a href="#val-editfile">editFile</a> : string -&gt; editor
  val <a href="#val-closeeditor">closeEditor</a> : editor -&gt; unit
  val <a href="#val-opceditorof">opcEditorOf</a> : editor -&gt; Opc.editor
  val <a href="#val-addblankslide">addBlankSlide</a> : editor -&gt; int
  val <a href="#val-addtitleandbodyslide">addTitleAndBodySlide</a> : editor -&gt; {<a href="#fld-addtitleandbodyslide.title">title</a> : string, <a href="#fld-addtitleandbodyslide.body">body</a> : string list} -&gt; int
  val <a href="#val-cloneslide">cloneSlide</a> : editor -&gt; int -&gt; int
  val <a href="#val-removeslide">removeSlide</a> : editor -&gt; int -&gt; bool
  val <a href="#val-reorderslides">reorderSlides</a> : editor -&gt; int list -&gt; unit
  val <a href="#val-setslidenotes">setSlideNotes</a> : editor -&gt; {<a href="#fld-setslidenotes.slideindex">slideIndex</a> : int, <a href="#fld-setslidenotes.notes">notes</a> : string} -&gt; unit
  val <a href="#val-replacetext">replaceText</a> : editor -&gt; {<a href="#fld-replacetext.find">find</a> : string, <a href="#fld-replacetext.replace">replace</a> : string} -&gt; int
  val <a href="#val-replaceslideplaceholder">replaceSlidePlaceholder</a> : editor -&gt; {<a href="#fld-replaceslideplaceholder.slideindex">slideIndex</a> : int, <a href="#fld-replaceslideplaceholder.phtype">phType</a> : string, <a href="#fld-replaceslideplaceholder.text">text</a> : string} -&gt; bool
  val <a href="#val-addslideimage">addSlideImage</a> : editor -&gt; {<a href="#fld-addslideimage.slideindex">slideIndex</a> : int, <a href="#fld-addslideimage.bytes">bytes</a> : Word8Vector.vector, <a href="#fld-addslideimage.name">name</a> : string, <a href="#fld-addslideimage.xfrm">xfrm</a> : OoxmlDrawing.xfrm} -&gt; unit
  val <a href="#val-committobytes">commitToBytes</a> : Opc.write_options -&gt; editor -&gt; Word8Vector.vector
  val <a href="#val-committofile">commitToFile</a> : Opc.write_options -&gt; editor -&gt; string -&gt; unit
  val <a href="#val-commitatomic">commitAtomic</a> : Opc.write_options -&gt; editor -&gt; string -&gt; unit
end
</pre>

### <a name="type-presentation"></a>`presentation`

```sml
type presentation
```

An open PresentationML deck.

### <a name="type-editor"></a>`editor`

```sml
type editor
```

Mutable lossless surgical presentation editor.

### <a name="type-placeholder_ref"></a>`placeholder_ref`

```sml
type placeholder_ref = {
  phType : string option,
  idx : int option
}
```

Placeholder binding (`p:ph`) matching across Slide -\> Layout -\> Master.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-placeholder_ref.phtype"></a>`phType` | `string option` |  |
| <a name="fld-placeholder_ref.idx"></a>`idx` | `int option` |  |

### <a name="type-slide_shape"></a>`slide_shape`

```sml
type slide_shape = {
  placeholder : placeholder_ref option,
  node : OoxmlDrawing.shape_node
}
```

One shape on a slide, layout, or master with optional placeholder binding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-slide_shape.placeholder"></a>`placeholder` | `placeholder_ref option` |  |
| <a name="fld-slide_shape.node"></a>`node` | `OoxmlDrawing.shape_node` |  |

### <a name="type-slide_transition"></a>`slide_transition`

```sml
type slide_transition = {
  kind : string,
  speed : string option,
  advanceOnClick : bool,
  advanceAfterMs : int option,
  raw : Xml.element
}
```

Slide transition (`p:transition`, including Office 365 `p159:morph`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-slide_transition.kind"></a>`kind` | `string` |  |
| <a name="fld-slide_transition.speed"></a>`speed` | `string option` |  |
| <a name="fld-slide_transition.advanceonclick"></a>`advanceOnClick` | `bool` |  |
| <a name="fld-slide_transition.advanceafterms"></a>`advanceAfterMs` | `int option` |  |
| <a name="fld-slide_transition.raw"></a>`raw` | `Xml.element` |  |

### <a name="type-slide_comment"></a>`slide_comment`

```sml
type slide_comment = {
  authorId : int,
  authorName : string option,
  text : string,
  date : DateTime.instant option
}
```

Slide comment (`ppt/comments/commentN.xml`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-slide_comment.authorid"></a>`authorId` | `int` |  |
| <a name="fld-slide_comment.authorname"></a>`authorName` | `string option` |  |
| <a name="fld-slide_comment.text"></a>`text` | `string` |  |
| <a name="fld-slide_comment.date"></a>`date` | `DateTime.instant option` |  |

### <a name="type-slide_layout"></a>`slide_layout`

```sml
type slide_layout = {
  partName : OpcUri.part_name,
  name : string,
  layoutType : string option,
  shapes : slide_shape list
}
```

Slide Layout (`ppt/slideLayouts/slideLayoutN.xml`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-slide_layout.partname"></a>`partName` | `OpcUri.part_name` |  |
| <a name="fld-slide_layout.name"></a>`name` | `string` |  |
| <a name="fld-slide_layout.layouttype"></a>`layoutType` | `string option` |  |
| <a name="fld-slide_layout.shapes"></a>`shapes` | `slide_shape list` |  |

### <a name="type-slide_master"></a>`slide_master`

```sml
type slide_master = {
  partName : OpcUri.part_name,
  theme : OoxmlColor.theme option,
  colorMap : OoxmlColor.color_map,
  layouts : slide_layout list,
  shapes : slide_shape list
}
```

Slide Master (`ppt/slideMasters/slideMasterN.xml`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-slide_master.partname"></a>`partName` | `OpcUri.part_name` |  |
| <a name="fld-slide_master.theme"></a>`theme` | `OoxmlColor.theme option` |  |
| <a name="fld-slide_master.colormap"></a>`colorMap` | `OoxmlColor.color_map` |  |
| <a name="fld-slide_master.layouts"></a>`layouts` | `slide_layout list` |  |
| <a name="fld-slide_master.shapes"></a>`shapes` | `slide_shape list` |  |

### <a name="type-slide"></a>`slide`

```sml
type slide = {
  index : int,
  slideId : int,
  partName : OpcUri.part_name,
  layoutPart : OpcUri.part_name option,
  hidden : bool,
  shapes : slide_shape list,
  notesText : string option,
  comments : slide_comment list,
  transition : slide_transition option,
  hasAnimations : bool
}
```

One presentation slide (`ppt/slides/slideN.xml`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-slide.index"></a>`index` | `int` |  |
| <a name="fld-slide.slideid"></a>`slideId` | `int` |  |
| <a name="fld-slide.partname"></a>`partName` | `OpcUri.part_name` |  |
| <a name="fld-slide.layoutpart"></a>`layoutPart` | `OpcUri.part_name option` |  |
| <a name="fld-slide.hidden"></a>`hidden` | `bool` |  |
| <a name="fld-slide.shapes"></a>`shapes` | `slide_shape list` |  |
| <a name="fld-slide.notestext"></a>`notesText` | `string option` |  |
| <a name="fld-slide.comments"></a>`comments` | `slide_comment list` |  |
| <a name="fld-slide.transition"></a>`transition` | `slide_transition option` |  |
| <a name="fld-slide.hasanimations"></a>`hasAnimations` | `bool` |  |

### <a name="val-size16x9"></a>`size16x9`

```sml
val size16x9 : {width : OoxmlUnit.emu, height : OoxmlUnit.emu}
```

Standard widescreen 16:9 slide size (`12192000 x 6858000 EMU` \= `13.333 x 7.5 in`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-size16x9.width"></a>`width` | `OoxmlUnit.emu` |  |
| <a name="fld-size16x9.height"></a>`height` | `OoxmlUnit.emu` |  |

### <a name="val-size4x3"></a>`size4x3`

```sml
val size4x3 : {width : OoxmlUnit.emu, height : OoxmlUnit.emu}
```

Standard 4:3 slide size (`9144000 x 6858000 EMU` \= `10 x 7.5 in`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-size4x3.width"></a>`width` | `OoxmlUnit.emu` |  |
| <a name="fld-size4x3.height"></a>`height` | `OoxmlUnit.emu` |  |

## Opening &amp; Inspection

### <a name="val-frompackage"></a>`fromPackage`

```sml
val fromPackage : Opc.package -> presentation
```

`fromPackage pkg` wraps an open OPC package as a PresentationML deck.

### <a name="val-openbytes"></a>`openBytes`

```sml
val openBytes : Word8Vector.vector -> presentation
```

`openBytes data` opens a `.pptx`/`.pptm` deck from raw ZIP bytes.

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : string -> presentation
```

`openFile path` opens a `.pptx`/`.pptm` deck from disk.

### <a name="val-close"></a>`close`

```sml
val close : presentation -> unit
```

`close pres` closes any owned underlying package handle.

### <a name="val-packageof"></a>`packageOf`

```sml
val packageOf : presentation -> Opc.package
```

`packageOf pres` returns the underlying [`Opc.package`](../../opc/sig/OPC.md#type-package).

### <a name="val-conformanceof"></a>`conformanceOf`

```sml
val conformanceOf : presentation -> OoxmlNs.conformance
```

`conformanceOf pres` returns whether `pres` is `Strict` or `Transitional`.

### <a name="val-slidesize"></a>`slideSize`

```sml
val slideSize : presentation -> {cx : OoxmlUnit.emu, cy : OoxmlUnit.emu}
```

`slideSize pres` returns the deck slide dimensions in EMU.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-slidesize.cx"></a>`cx` | `OoxmlUnit.emu` |  |
| <a name="fld-slidesize.cy"></a>`cy` | `OoxmlUnit.emu` |  |

### <a name="val-hasmacros"></a>`hasMacros`

```sml
val hasMacros : presentation -> bool
```

`hasMacros pres` is `true` iff a VBA macro project part is linked.

### <a name="val-masters"></a>`masters`

```sml
val masters : presentation -> slide_master list
```

`masters pres` returns all slide masters with their themes, color maps, and layouts.

### <a name="val-slides"></a>`slides`

```sml
val slides : presentation -> slide list
```

`slides pres` returns all slides in presentation `sldIdLst` order.

### <a name="val-resolveshapexfrm"></a>`resolveShapeXfrm`

```sml
val resolveShapeXfrm : presentation * slide * slide_shape -> OoxmlDrawing.xfrm option
```

`resolveShapeXfrm (pres, sld, sh)` resolves effective shape geometry via Slide -\> Layout -\> Master inheritance.

### <a name="val-extracttext"></a>`extractText`

```sml
val extractText : presentation -> string
```

`extractText pres` extracts readable plain text across all slides in presentation order.

### <a name="val-topretty"></a>`toPretty`

```sml
val toPretty : presentation -> unit Pretty.doc
```

`toPretty pres` renders a readable slide-deck overview as a `unit Pretty.doc`.

## From-Scratch Creation &amp; Lossless Surgical Editor

### <a name="val-createeditor"></a>`createEditor`

```sml
val createEditor : {conformance : OoxmlNs.conformance, width : OoxmlUnit.emu, height : OoxmlUnit.emu} -> editor
```

`createEditor spec` creates a fresh schema-valid PresentationML deck editor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createeditor.conformance"></a>`conformance` | `OoxmlNs.conformance` |  |
| <a name="fld-createeditor.width"></a>`width` | `OoxmlUnit.emu` |  |
| <a name="fld-createeditor.height"></a>`height` | `OoxmlUnit.emu` |  |

### <a name="val-editpresentation"></a>`editPresentation`

```sml
val editPresentation : presentation -> editor
```

`editPresentation pres` opens a lossless surgical edit session over `pres`.

### <a name="val-editbytes"></a>`editBytes`

```sml
val editBytes : Word8Vector.vector -> editor
```

`editBytes data` opens a lossless surgical edit session from raw `.pptx` bytes.

### <a name="val-editfile"></a>`editFile`

```sml
val editFile : string -> editor
```

`editFile path` opens a lossless surgical edit session over an on-disk `.pptx` file.

### <a name="val-closeeditor"></a>`closeEditor`

```sml
val closeEditor : editor -> unit
```

`closeEditor ed` releases any owned package handle.

### <a name="val-opceditorof"></a>`opcEditorOf`

```sml
val opcEditorOf : editor -> Opc.editor
```

`opcEditorOf ed` returns the underlying [`Opc.editor`](../../opc/sig/OPC.md#type-editor).

### <a name="val-addblankslide"></a>`addBlankSlide`

```sml
val addBlankSlide : editor -> int
```

`addBlankSlide ed` appends a blank slide and returns its 0-based index.

### <a name="val-addtitleandbodyslide"></a>`addTitleAndBodySlide`

```sml
val addTitleAndBodySlide : editor -> {title : string, body : string list} -> int
```

`addTitleAndBodySlide ed {title, body}` appends a title-and-content slide and returns its 0-based index.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addtitleandbodyslide.title"></a>`title` | `string` |  |
| <a name="fld-addtitleandbodyslide.body"></a>`body` | `string list` |  |

### <a name="val-cloneslide"></a>`cloneSlide`

```sml
val cloneSlide : editor -> int -> int
```

`cloneSlide ed idx` clones slide `idx` with a fresh unique `sldId` and returns the new slide index.

### <a name="val-removeslide"></a>`removeSlide`

```sml
val removeSlide : editor -> int -> bool
```

`removeSlide ed idx` deletes slide `idx`, returning whether it existed.

### <a name="val-reorderslides"></a>`reorderSlides`

```sml
val reorderSlides : editor -> int list -> unit
```

`reorderSlides ed perm` reorders slides according to 0-based index permutation `perm`.

### <a name="val-setslidenotes"></a>`setSlideNotes`

```sml
val setSlideNotes : editor -> {slideIndex : int, notes : string} -> unit
```

`setSlideNotes ed {slideIndex, notes}` creates or replaces the notes slide for `slideIndex`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setslidenotes.slideindex"></a>`slideIndex` | `int` |  |
| <a name="fld-setslidenotes.notes"></a>`notes` | `string` |  |

### <a name="val-replacetext"></a>`replaceText`

```sml
val replaceText : editor -> {find : string, replace : string} -> int
```

`replaceText ed {find, replace}` replaces all occurrences of `find` across slides, returning the replacement count.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-replacetext.find"></a>`find` | `string` |  |
| <a name="fld-replacetext.replace"></a>`replace` | `string` |  |

### <a name="val-replaceslideplaceholder"></a>`replaceSlidePlaceholder`

```sml
val replaceSlidePlaceholder : editor -> {slideIndex : int, phType : string, text : string} -> bool
```

`replaceSlidePlaceholder ed {slideIndex, phType, text}` replaces the text of placeholder `phType` on `slideIndex`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-replaceslideplaceholder.slideindex"></a>`slideIndex` | `int` |  |
| <a name="fld-replaceslideplaceholder.phtype"></a>`phType` | `string` |  |
| <a name="fld-replaceslideplaceholder.text"></a>`text` | `string` |  |

### <a name="val-addslideimage"></a>`addSlideImage`

```sml
val addSlideImage : editor -> {slideIndex : int, bytes : Word8Vector.vector, name : string, xfrm : OoxmlDrawing.xfrm} -> unit
```

`addSlideImage ed spec` embeds PNG/JPEG/TIFF bytes into `ppt/media/` and places a picture shape on `slideIndex`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addslideimage.slideindex"></a>`slideIndex` | `int` |  |
| <a name="fld-addslideimage.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| <a name="fld-addslideimage.name"></a>`name` | `string` |  |
| <a name="fld-addslideimage.xfrm"></a>`xfrm` | `OoxmlDrawing.xfrm` |  |

### <a name="val-committobytes"></a>`commitToBytes`

```sml
val commitToBytes : Opc.write_options -> editor -> Word8Vector.vector
```

`commitToBytes opts ed` writes the updated `.pptx` package to a byte vector.

### <a name="val-committofile"></a>`commitToFile`

```sml
val commitToFile : Opc.write_options -> editor -> string -> unit
```

`commitToFile opts ed path` writes the updated `.pptx` package to `path`.

### <a name="val-commitatomic"></a>`commitAtomic`

```sml
val commitAtomic : Opc.write_options -> editor -> string -> unit
```

`commitAtomic opts ed path` atomically replaces `path` with the updated `.pptx` package.

---

<sub>Generated by runedoc from lib/ooxml/ooxml\_pptx\_sig.sml; do not edit.</sub>

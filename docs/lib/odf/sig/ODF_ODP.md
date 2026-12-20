# signature ODF_ODP

[OpenDocument Format](../README.md) &rsaquo; Data formats &rsaquo; **ODF_ODP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/odf/odf\_odp\_sig.sml](../../../../lib/odf/odf_odp_sig.sml) |

## Synopsis

```sml
signature ODF_ODP
structure OdfOdp :> ODF_ODP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OdfOdp`](../str/OdfOdp.md) | OASIS ODF Part 3 Presentations (.odp/.otp/.fodp) and Drawings (.odg/.otg/.fodg) reader, creator, and lossless surgical editor (docs/plans/lib/odf.md, M9). | [lib/odf/odf\_odp.sml](../../../../lib/odf/odf_odp.sml) |

OASIS ODF Part 3 Presentations (`.odp`, `.otp`, `.fodp`) and Drawings
(`.odg`, `.otg`, `.fodg`): `<draw:page>` reader, Master Pages, vector shapes
via [`OdfDraw`](../str/OdfDraw.md)/`lib/svg`, speaker notes, SMIL transitions, RELAX-NG-valid
creation, and lossless surgical editor.

## Contents

[Reading &amp; Inspection](#reading--inspection) &middot;
[Creation &amp; Lossless Surgical Editor](#creation--lossless-surgical-editor)

## Interface

<pre>
signature ODF_ODP =
sig
  type <a href="#type-deck">deck</a>
  type <a href="#type-editor">editor</a>
  type <a href="#type-page">page</a> = {
    <a href="#fld-page.index">index</a> : int,
    <a href="#fld-page.name">name</a> : string,
    <a href="#fld-page.masterpagename">masterPageName</a> : string option,
    <a href="#fld-page.layoutname">layoutName</a> : string option,
    <a href="#fld-page.shapes">shapes</a> : OdfDraw.shape list,
    <a href="#fld-page.notes">notes</a> : string option,
    <a href="#fld-page.transition">transition</a> : string option
  }
  val <a href="#val-frompackage">fromPackage</a> : OdfPackage.package -&gt; deck
  val <a href="#val-openbytes">openBytes</a> : Word8Vector.vector -&gt; deck
  val <a href="#val-openfile">openFile</a> : string -&gt; deck
  val <a href="#val-close">close</a> : deck -&gt; unit
  val <a href="#val-packageof">packageOf</a> : deck -&gt; OdfPackage.package
  val <a href="#val-isdrawing">isDrawing</a> : deck -&gt; bool
  val <a href="#val-stylesheet">styleSheet</a> : deck -&gt; OdfStyle.style_sheet
  val <a href="#val-pages">pages</a> : deck -&gt; page list
  val <a href="#val-pagecount">pageCount</a> : deck -&gt; int
  val <a href="#val-extracttext">extractText</a> : deck -&gt; string
  val <a href="#val-topretty">toPretty</a> : deck -&gt; unit Pretty.doc
  val <a href="#val-createpresentationeditor">createPresentationEditor</a> : {<a href="#fld-createpresentationeditor.version">version</a> : OdfNs.odf_version} -&gt; editor
  val <a href="#val-createdrawingeditor">createDrawingEditor</a> : {<a href="#fld-createdrawingeditor.version">version</a> : OdfNs.odf_version} -&gt; editor
  val <a href="#val-editdeck">editDeck</a> : deck -&gt; editor
  val <a href="#val-editbytes">editBytes</a> : Word8Vector.vector -&gt; editor
  val <a href="#val-editfile">editFile</a> : string -&gt; editor
  val <a href="#val-closeeditor">closeEditor</a> : editor -&gt; unit
  val <a href="#val-packageeditor">packageEditor</a> : editor -&gt; OdfPackage.editor
  val <a href="#val-addblankpage">addBlankPage</a> : editor -&gt; string -&gt; int
  val <a href="#val-addtitleandbodyslide">addTitleAndBodySlide</a> : editor -&gt; {<a href="#fld-addtitleandbodyslide.name">name</a> : string, <a href="#fld-addtitleandbodyslide.title">title</a> : string, <a href="#fld-addtitleandbodyslide.bullets">bullets</a> : string list, <a href="#fld-addtitleandbodyslide.notes">notes</a> : string option} -&gt; int
  val <a href="#val-clonepage">clonePage</a> : editor -&gt; {<a href="#fld-clonepage.pageidx">pageIdx</a> : int, <a href="#fld-clonepage.newname">newName</a> : string} -&gt; int
  val <a href="#val-removepage">removePage</a> : editor -&gt; int -&gt; bool
  val <a href="#val-reorderpages">reorderPages</a> : editor -&gt; int list -&gt; unit
  val <a href="#val-setslidenotes">setSlideNotes</a> : editor -&gt; {<a href="#fld-setslidenotes.pageidx">pageIdx</a> : int, <a href="#fld-setslidenotes.notes">notes</a> : string} -&gt; bool
  val <a href="#val-replacetext">replaceText</a> : editor -&gt; {<a href="#fld-replacetext.find">find</a> : string, <a href="#fld-replacetext.replace">replace</a> : string} -&gt; int
  val <a href="#val-addrectshape">addRectShape</a> : editor -&gt; {<a href="#fld-addrectshape.pageidx">pageIdx</a> : int, <a href="#fld-addrectshape.name">name</a> : string, <a href="#fld-addrectshape.box">box</a> : OdfDraw.box_mm, <a href="#fld-addrectshape.text">text</a> : string option} -&gt; bool
  val <a href="#val-addpathshape">addPathShape</a> : editor -&gt; {<a href="#fld-addpathshape.pageidx">pageIdx</a> : int, <a href="#fld-addpathshape.name">name</a> : string, <a href="#fld-addpathshape.box">box</a> : OdfDraw.box_mm, <a href="#fld-addpathshape.viewbox">viewBox</a> : string, <a href="#fld-addpathshape.svgd">svgD</a> : string} -&gt; bool
  val <a href="#val-addimage">addImage</a> : editor -&gt; {<a href="#fld-addimage.pageidx">pageIdx</a> : int, <a href="#fld-addimage.box">box</a> : OdfDraw.box_mm, <a href="#fld-addimage.bytes">bytes</a> : Word8Vector.vector} -&gt; string option
  val <a href="#val-committobytes">commitToBytes</a> : OdfPackage.write_options -&gt; editor -&gt; Word8Vector.vector
  val <a href="#val-committofile">commitToFile</a> : OdfPackage.write_options -&gt; editor -&gt; string -&gt; unit
  val <a href="#val-commitatomic">commitAtomic</a> : OdfPackage.write_options -&gt; editor -&gt; string -&gt; unit
  val <a href="#val-committoflatxml">commitToFlatXml</a> : editor -&gt; Xml.document
end
</pre>

### <a name="type-deck"></a>`deck`

```sml
type deck
```

An opened ODF presentation or drawing document.

### <a name="type-editor"></a>`editor`

```sml
type editor
```

A mutable surgical lossless edit session over an `.odp` or `.odg` document.

### <a name="type-page"></a>`page`

```sml
type page = {
  index : int,
  name : string,
  masterPageName : string option,
  layoutName : string option,
  shapes : OdfDraw.shape list,
  notes : string option,
  transition : string option
}
```

One parsed `<draw:page>` slide or drawing page.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-page.index"></a>`index` | `int` |  |
| <a name="fld-page.name"></a>`name` | `string` |  |
| <a name="fld-page.masterpagename"></a>`masterPageName` | `string option` |  |
| <a name="fld-page.layoutname"></a>`layoutName` | `string option` |  |
| <a name="fld-page.shapes"></a>`shapes` | `OdfDraw.shape list` |  |
| <a name="fld-page.notes"></a>`notes` | `string option` |  |
| <a name="fld-page.transition"></a>`transition` | `string option` |  |

## Reading &amp; Inspection

### <a name="val-frompackage"></a>`fromPackage`

```sml
val fromPackage : OdfPackage.package -> deck
```

`fromPackage pkg` wraps an opened [`OdfPackage.package`](../../odf-package/sig/ODF_PACKAGE.md#type-package) as a presentation/drawing deck.

### <a name="val-openbytes"></a>`openBytes`

```sml
val openBytes : Word8Vector.vector -> deck
```

`openBytes bv` opens an `.odp`/`.odg`/`.fodp`/`.fodg` deck from `bv`.

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : string -> deck
```

`openFile path` opens an `.odp`/`.odg`/`.fodp`/`.fodg` deck from `path`.

### <a name="val-close"></a>`close`

```sml
val close : deck -> unit
```

`close d` closes the underlying package.

### <a name="val-packageof"></a>`packageOf`

```sml
val packageOf : deck -> OdfPackage.package
```

`packageOf d` returns the underlying [`OdfPackage.package`](../../odf-package/sig/ODF_PACKAGE.md#type-package).

### <a name="val-isdrawing"></a>`isDrawing`

```sml
val isDrawing : deck -> bool
```

`isDrawing d` is `true` for `.odg`/`.fodg` graphics documents and `false` for `.odp`/`.fodp` presentations.

### <a name="val-stylesheet"></a>`styleSheet`

```sml
val styleSheet : deck -> OdfStyle.style_sheet
```

`styleSheet d` returns the combined [`OdfStyle.style_sheet`](../sig/ODF_STYLE.md#type-style_sheet).

### <a name="val-pages"></a>`pages`

```sml
val pages : deck -> page list
```

`pages d` returns all `<draw:page>` slides or drawing pages in order.

### <a name="val-pagecount"></a>`pageCount`

```sml
val pageCount : deck -> int
```

`pageCount d` returns the number of pages/slides.

### <a name="val-extracttext"></a>`extractText`

```sml
val extractText : deck -> string
```

`extractText d` extracts plain text across all pages/slides and speaker notes.

### <a name="val-topretty"></a>`toPretty`

```sml
val toPretty : deck -> unit Pretty.doc
```

`toPretty d` renders a readable deck summary as a `unit Pretty.doc`.

## Creation &amp; Lossless Surgical Editor

### <a name="val-createpresentationeditor"></a>`createPresentationEditor`

```sml
val createPresentationEditor : {version : OdfNs.odf_version} -> editor
```

`createPresentationEditor {version}` creates a new RELAX-NG-valid `.odp` presentation editor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createpresentationeditor.version"></a>`version` | `OdfNs.odf_version` |  |

### <a name="val-createdrawingeditor"></a>`createDrawingEditor`

```sml
val createDrawingEditor : {version : OdfNs.odf_version} -> editor
```

`createDrawingEditor {version}` creates a new RELAX-NG-valid `.odg` drawing editor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createdrawingeditor.version"></a>`version` | `OdfNs.odf_version` |  |

### <a name="val-editdeck"></a>`editDeck`

```sml
val editDeck : deck -> editor
```

`editDeck d` opens a lossless surgical editor over `d`.

### <a name="val-editbytes"></a>`editBytes`

```sml
val editBytes : Word8Vector.vector -> editor
```

`editBytes bv` opens a surgical editor over raw `.odp`/`.odg` bytes `bv`.

### <a name="val-editfile"></a>`editFile`

```sml
val editFile : string -> editor
```

`editFile path` opens a surgical editor over `.odp`/`.odg` file `path`.

### <a name="val-closeeditor"></a>`closeEditor`

```sml
val closeEditor : editor -> unit
```

`closeEditor ed` closes the editor.

### <a name="val-packageeditor"></a>`packageEditor`

```sml
val packageEditor : editor -> OdfPackage.editor
```

`packageEditor ed` returns the underlying [`OdfPackage.editor`](../../odf-package/sig/ODF_PACKAGE.md#type-editor).

### <a name="val-addblankpage"></a>`addBlankPage`

```sml
val addBlankPage : editor -> string -> int
```

`addBlankPage ed name` appends an empty `<draw:page>` and returns its 0-based index.

### <a name="val-addtitleandbodyslide"></a>`addTitleAndBodySlide`

```sml
val addTitleAndBodySlide : editor -> {name : string, title : string, bullets : string list, notes : string option} -> int
```

`addTitleAndBodySlide ed {name, title, bullets, notes}` appends a title+body presentation slide and returns its 0-based index.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addtitleandbodyslide.name"></a>`name` | `string` |  |
| <a name="fld-addtitleandbodyslide.title"></a>`title` | `string` |  |
| <a name="fld-addtitleandbodyslide.bullets"></a>`bullets` | `string list` |  |
| <a name="fld-addtitleandbodyslide.notes"></a>`notes` | `string option` |  |

### <a name="val-clonepage"></a>`clonePage`

```sml
val clonePage : editor -> {pageIdx : int, newName : string} -> int
```

`clonePage ed {pageIdx, newName}` clones 0-based page `pageIdx` and appends it as `newName`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clonepage.pageidx"></a>`pageIdx` | `int` |  |
| <a name="fld-clonepage.newname"></a>`newName` | `string` |  |

### <a name="val-removepage"></a>`removePage`

```sml
val removePage : editor -> int -> bool
```

`removePage ed pageIdx` removes 0-based page `pageIdx`.

### <a name="val-reorderpages"></a>`reorderPages`

```sml
val reorderPages : editor -> int list -> unit
```

`reorderPages ed newOrder` reorders pages by 0-based index permutation `newOrder`.

### <a name="val-setslidenotes"></a>`setSlideNotes`

```sml
val setSlideNotes : editor -> {pageIdx : int, notes : string} -> bool
```

`setSlideNotes ed {pageIdx, notes}` sets speaker notes on 0-based slide `pageIdx`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setslidenotes.pageidx"></a>`pageIdx` | `int` |  |
| <a name="fld-setslidenotes.notes"></a>`notes` | `string` |  |

### <a name="val-replacetext"></a>`replaceText`

```sml
val replaceText : editor -> {find : string, replace : string} -> int
```

`replaceText ed {find, replace}` replaces all occurrences of `find` with `replace` across all pages.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-replacetext.find"></a>`find` | `string` |  |
| <a name="fld-replacetext.replace"></a>`replace` | `string` |  |

### <a name="val-addrectshape"></a>`addRectShape`

```sml
val addRectShape : editor -> {pageIdx : int, name : string, box : OdfDraw.box_mm, text : string option} -> bool
```

`addRectShape ed {pageIdx, name, box, text}` appends a `<draw:rect>` shape onto `pageIdx`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addrectshape.pageidx"></a>`pageIdx` | `int` |  |
| <a name="fld-addrectshape.name"></a>`name` | `string` |  |
| <a name="fld-addrectshape.box"></a>`box` | `OdfDraw.box_mm` |  |
| <a name="fld-addrectshape.text"></a>`text` | `string option` |  |

### <a name="val-addpathshape"></a>`addPathShape`

```sml
val addPathShape : editor -> {pageIdx : int, name : string, box : OdfDraw.box_mm, viewBox : string, svgD : string} -> bool
```

`addPathShape ed {pageIdx, name, box, viewBox, svgD}` appends a `<draw:path>` with `svg:d` onto `pageIdx`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addpathshape.pageidx"></a>`pageIdx` | `int` |  |
| <a name="fld-addpathshape.name"></a>`name` | `string` |  |
| <a name="fld-addpathshape.box"></a>`box` | `OdfDraw.box_mm` |  |
| <a name="fld-addpathshape.viewbox"></a>`viewBox` | `string` |  |
| <a name="fld-addpathshape.svgd"></a>`svgD` | `string` |  |

### <a name="val-addimage"></a>`addImage`

```sml
val addImage : editor -> {pageIdx : int, box : OdfDraw.box_mm, bytes : Word8Vector.vector} -> string option
```

`addImage ed {pageIdx, box, bytes}` embeds PNG/JPEG/TIFF bytes under `Pictures/` and appends a `<draw:frame>` onto `pageIdx`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addimage.pageidx"></a>`pageIdx` | `int` |  |
| <a name="fld-addimage.box"></a>`box` | `OdfDraw.box_mm` |  |
| <a name="fld-addimage.bytes"></a>`bytes` | `Word8Vector.vector` |  |

### <a name="val-committobytes"></a>`commitToBytes`

```sml
val commitToBytes : OdfPackage.write_options -> editor -> Word8Vector.vector
```

`commitToBytes opts ed` commits `ed` to `.odp`/`.odg` ZIP bytes.

### <a name="val-committofile"></a>`commitToFile`

```sml
val commitToFile : OdfPackage.write_options -> editor -> string -> unit
```

`commitToFile opts ed path` writes `ed` to `path`.

### <a name="val-commitatomic"></a>`commitAtomic`

```sml
val commitAtomic : OdfPackage.write_options -> editor -> string -> unit
```

`commitAtomic opts ed path` atomically replaces `path`.

### <a name="val-committoflatxml"></a>`commitToFlatXml`

```sml
val commitToFlatXml : editor -> Xml.document
```

`commitToFlatXml ed` serializes `ed` as Flat XML `.fodp`/`.fodg`.

---

<sub>Generated by runedoc from lib/odf/odf\_odp\_sig.sml; do not edit.</sub>

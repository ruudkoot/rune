# signature PDF_PAGE

[PDF 1.7 and PDF 2.0](../README.md) &rsaquo; Graphics &rsaquo; **PDF_PAGE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/pdf/pdf\_page\_sig.sml](../../../../lib/pdf/pdf_page_sig.sml) |

## Synopsis

```sml
signature PDF_PAGE
structure PdfPage : PDF_PAGE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PdfPage`](../str/PdfPage.md) |  | [lib/pdf/pdf\_page.sml](../../../../lib/pdf/pdf_page.sml) |

Typed PDF page geometry, resources, annotations, and content-stream access.

Provides standard ISO/US page boxes ([`a4`](#val-a4), [`a3`](#val-a3), [`letter`](#val-letter), [`legal`](#val-legal)),
immutable page geometry and rotation modifiers, parsed and raw content-stream
access, and typed link annotations ([`LinkUri`](#con-linkuri), [`LinkPage`](#con-linkpage), and [`RawAnnot`](#con-rawannot)).

## Contents

[Types](#types) &middot;
[Standard page boxes](#standard-page-boxes) &middot;
[Geometry, content streams, and annotations](#geometry-content-streams-and-annotations)

## Interface

<pre>
signature PDF_PAGE =
sig
  type <a href="#type-box">box</a> = {<a href="#fld-box.llx">llx</a> : real, <a href="#fld-box.lly">lly</a> : real, <a href="#fld-box.urx">urx</a> : real, <a href="#fld-box.ury">ury</a> : real}
  datatype <a href="#type-annotation">annotation</a> =
      <a href="#con-linkuri">LinkUri</a> of {<a href="#fld-linkuri.rect">rect</a> : box, <a href="#fld-linkuri.uri">uri</a> : string}
    | <a href="#con-linkpage">LinkPage</a> of {<a href="#fld-linkpage.rect">rect</a> : box, <a href="#fld-linkpage.targetpage">targetPage</a> : int, <a href="#fld-linkpage.targety">targetY</a> : real option}
    | <a href="#con-rawannot">RawAnnot</a> of PdfCos.obj_ref
  type <a href="#type-page">page</a>
  val <a href="#val-a4">a4</a> : box
  val <a href="#val-a3">a3</a> : box
  val <a href="#val-letter">letter</a> : box
  val <a href="#val-legal">legal</a> : box
  val <a href="#val-mediabox">mediaBox</a> : page -&gt; box
  val <a href="#val-cropbox">cropBox</a> : page -&gt; box option
  val <a href="#val-rotation">rotation</a> : page -&gt; int
  val <a href="#val-withmediabox">withMediaBox</a> : box -&gt; page -&gt; page
  val <a href="#val-withcropbox">withCropBox</a> : box option -&gt; page -&gt; page
  val <a href="#val-withrotation">withRotation</a> : int -&gt; page -&gt; page
  val <a href="#val-contentbytes">contentBytes</a> : page -&gt; Word8Vector.vector
  val <a href="#val-parsecontents">parseContents</a> : page -&gt; PdfContent.op_code list
  val <a href="#val-withcontents">withContents</a> : PdfContent.op_code list -&gt; page -&gt; page
  val <a href="#val-appendops">appendOps</a> : PdfContent.op_code list -&gt; page -&gt; page
  val <a href="#val-annotations">annotations</a> : page -&gt; annotation list
  val <a href="#val-withannotations">withAnnotations</a> : annotation list -&gt; page -&gt; page
  val <a href="#val-pageref">pageRef</a> : page -&gt; PdfCos.obj_ref
end
</pre>

## Types

### <a name="type-box"></a>`box`

```sml
type box = {llx : real, lly : real, urx : real, ury : real}
```

Axis-aligned PDF rectangle `[llx lly urx ury]` in default user-space points (`1/72` inch).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-box.llx"></a>`llx` | `real` |  |
| <a name="fld-box.lly"></a>`lly` | `real` |  |
| <a name="fld-box.urx"></a>`urx` | `real` |  |
| <a name="fld-box.ury"></a>`ury` | `real` |  |

### <a name="type-annotation"></a>`annotation`

```sml
datatype annotation =
    LinkUri of {rect : box, uri : string}
  | LinkPage of {rect : box, targetPage : int, targetY : real option}
  | RawAnnot of PdfCos.obj_ref
```

A PDF page annotation, representing URI links, internal page links, or preserved raw COS annotations.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-linkuri"></a>`LinkUri` | `{rect : box, uri : string}` | External hyperlink annotation pointing to a URI string. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-linkuri.rect"></a>`rect` | `box` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-linkuri.uri"></a>`uri` | `string` |  |
| <a name="con-linkpage"></a>`LinkPage` | `{rect : box, targetPage : int, targetY : real option}` | Internal document link to 0-based `targetPage` and optional Y coordinate. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-linkpage.rect"></a>`rect` | `box` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-linkpage.targetpage"></a>`targetPage` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-linkpage.targety"></a>`targetY` | `real option` |  |
| <a name="con-rawannot"></a>`RawAnnot` | `PdfCos.obj_ref` | Preserved indirect COS annotation dictionary reference. |

### <a name="type-page"></a>`page`

```sml
type page
```

An immutable view of a single PDF page and its pending updates.

## Standard page boxes

### <a name="val-a4"></a>`a4`

```sml
val a4 : box
```

ISO 216 A4 portrait page box (`595.28 x 841.89` pt).

**Example** `Real.== (#urx a4, 595.28) andalso Real.== (#ury a4, 841.89)`

### <a name="val-a3"></a>`a3`

```sml
val a3 : box
```

ISO 216 A3 portrait page box (`841.89 x 1190.55` pt).

**Example** `Real.== (#urx a3, 841.89) andalso Real.== (#ury a3, 1190.55)`

### <a name="val-letter"></a>`letter`

```sml
val letter : box
```

US Letter portrait page box (`612 x 792` pt).

**Example** `Real.== (#urx letter, 612.0) andalso Real.== (#ury letter, 792.0)`

### <a name="val-legal"></a>`legal`

```sml
val legal : box
```

US Legal portrait page box (`612 x 1008` pt).

**Example** `Real.== (#urx legal, 612.0) andalso Real.== (#ury legal, 1008.0)`

## Geometry, content streams, and annotations

### <a name="val-mediabox"></a>`mediaBox`

```sml
val mediaBox : page -> box
```

`mediaBox p` returns the `/MediaBox` of page `p`.

### <a name="val-cropbox"></a>`cropBox`

```sml
val cropBox : page -> box option
```

`cropBox p` returns the `/CropBox` of page `p`, or `NONE` if unspecified.

### <a name="val-rotation"></a>`rotation`

```sml
val rotation : page -> int
```

`rotation p` returns the clockwise page rotation in degrees (`0`, `90`, `180`, or `270`).

### <a name="val-withmediabox"></a>`withMediaBox`

```sml
val withMediaBox : box -> page -> page
```

`withMediaBox b p` returns a page copy with `/MediaBox` set to `b`.

### <a name="val-withcropbox"></a>`withCropBox`

```sml
val withCropBox : box option -> page -> page
```

`withCropBox cb p` returns a page copy with `/CropBox` set to `cb`.

### <a name="val-withrotation"></a>`withRotation`

```sml
val withRotation : int -> page -> page
```

`withRotation deg p` returns a page copy with `/Rotate` set to `deg` normalized modulo 360.

### <a name="val-contentbytes"></a>`contentBytes`

```sml
val contentBytes : page -> Word8Vector.vector
```

`contentBytes p` returns the decoded graphics content-stream bytes of page `p`.

### <a name="val-parsecontents"></a>`parseContents`

```sml
val parseContents : page -> PdfContent.op_code list
```

`parseContents p` parses the content stream of page `p` into a [`PdfContent.op_code`](../sig/PDF_CONTENT.md#type-op_code) list.

**Raises** [`PdfCos.PdfError`](../sig/PDF_COS.md#exn-pdferror) if the page content stream contains malformed syntax.

### <a name="val-withcontents"></a>`withContents`

```sml
val withContents : PdfContent.op_code list -> page -> page
```

`withContents ops p` replaces the content stream of page `p` with serialized `ops`.

### <a name="val-appendops"></a>`appendOps`

```sml
val appendOps : PdfContent.op_code list -> page -> page
```

`appendOps ops p` appends serialized `ops` to the existing content stream of page `p`.

### <a name="val-annotations"></a>`annotations`

```sml
val annotations : page -> annotation list
```

`annotations p` returns the list of annotations attached to page `p`.

### <a name="val-withannotations"></a>`withAnnotations`

```sml
val withAnnotations : annotation list -> page -> page
```

`withAnnotations anns p` replaces the annotation list of page `p` with `anns`.

### <a name="val-pageref"></a>`pageRef`

```sml
val pageRef : page -> PdfCos.obj_ref
```

`pageRef p` returns the indirect COS object reference of page `p` in its document store.

---

<sub>Generated by runedoc from lib/pdf/pdf\_page\_sig.sml; do not edit.</sub>

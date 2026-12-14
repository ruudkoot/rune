# signature PDF_EDIT

[PDF 1.7 and PDF 2.0](../README.md) &rsaquo; Graphics &rsaquo; **PDF_EDIT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/pdf/pdf\_edit\_sig.sml](../../../../lib/pdf/pdf_edit_sig.sml) |

## Synopsis

```sml
signature PDF_EDIT
structure PdfEdit :> PDF_EDIT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PdfEdit`](../str/PdfEdit.md) |  | [lib/pdf/pdf\_edit.sml](../../../../lib/pdf/pdf_edit.sml) |

PDF structural modification: merging, splitting, reordering, Form XObject
imposition/stamping, and unreachable-object garbage collection.

All structural edits preserve indirect resource sharing cleanly across
remapped COS object stores without reference collisions, wrap stamped page
content in balanced graphics-state `q ... Q` frames, and support mark-and-sweep
garbage collection of unreachable indirect objects.

## Contents

[Types](#types) &middot;
[Document merging, splitting, reordering, and rotation](#document-merging-splitting-reordering-and-rotation) &middot;
[Form XObject imposition, stamping, and garbage collection](#form-xobject-imposition-stamping-and-garbage-collection)

## Interface

<pre>
signature PDF_EDIT =
sig
  datatype <a href="#type-layer">layer</a> =
      <a href="#con-underlay">Underlay</a>
    | <a href="#con-overlay">Overlay</a>
  val <a href="#val-merge">merge</a> : Pdf.document list -&gt; Pdf.document
  val <a href="#val-extractpages">extractPages</a> : Pdf.document * int list -&gt; Pdf.document
  val <a href="#val-reorderpages">reorderPages</a> : Pdf.document * int list -&gt; Pdf.document
  val <a href="#val-rotatepages">rotatePages</a> : Pdf.document * int list * int -&gt; Pdf.document
  val <a href="#val-pagetoformxobject">pageToFormXObject</a> : Pdf.document * Pdf.document * int -&gt; Pdf.document * PdfCos.obj_ref
  val <a href="#val-stamppage">stampPage</a> : {
    <a href="#fld-stamppage.doc">doc</a> : Pdf.document,
    <a href="#fld-stamppage.pageindex">pageIndex</a> : int,
    <a href="#fld-stamppage.layer">layer</a> : layer,
    <a href="#fld-stamppage.ops">ops</a> : PdfContent.op_code list
  } -&gt; Pdf.document
  val <a href="#val-stampformxobject">stampFormXObject</a> : {
    <a href="#fld-stampformxobject.doc">doc</a> : Pdf.document,
    <a href="#fld-stampformxobject.pageindex">pageIndex</a> : int,
    <a href="#fld-stampformxobject.layer">layer</a> : layer,
    <a href="#fld-stampformxobject.formref">formRef</a> : PdfCos.obj_ref,
    <a href="#fld-stampformxobject.transform">transform</a> : Geom2d.matrix
  } -&gt; Pdf.document
  val <a href="#val-gcunreachable">gcUnreachable</a> : Pdf.document -&gt; Pdf.document
end
</pre>

## Types

### <a name="type-layer"></a>`layer`

```sml
datatype layer =
    Underlay
  | Overlay
```

Z-order placement for content-stream and Form XObject page stamping.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-underlay"></a>`Underlay` |  | Paint stamped content beneath existing page content. |
| <a name="con-overlay"></a>`Overlay` |  | Paint stamped content on top of existing page content. |

## Document merging, splitting, reordering, and rotation

### <a name="val-merge"></a>`merge`

```sml
val merge : Pdf.document list -> Pdf.document
```

`merge docs` merges all pages of `docs` in order into a fresh document with collision-free remapped COS objects.

**Example** `let val (a, _) = Pdf.addBlankPage (Pdf.empty (), PdfPage.a4) val (b, _) = Pdf.addBlankPage (Pdf.empty (), PdfPage.letter) in Pdf.pageCount (merge [a, b]) = 2 end`

### <a name="val-extractpages"></a>`extractPages`

```sml
val extractPages : Pdf.document * int list -> Pdf.document
```

`extractPages (doc, indices)` builds a new document containing the 0-based pages listed in `indices`.

**Raises** [`PdfCos.PdfError`](../sig/PDF_COS.md#exn-pdferror) with [`PdfCos.MissingObject`](../sig/PDF_COS.md#con-missingobject) if any index is out of bounds.

**Example** `let val (d1, _) = Pdf.addBlankPage (Pdf.empty (), PdfPage.a4) val (d2, _) = Pdf.addBlankPage (d1, PdfPage.letter) in Pdf.pageCount (extractPages (d2, [1])) = 1 end`

### <a name="val-reorderpages"></a>`reorderPages`

```sml
val reorderPages : Pdf.document * int list -> Pdf.document
```

`reorderPages (doc, order)` permutes the pages of `doc` according to the 0-based permutation `order`.

**Raises** [`PdfCos.PdfError`](../sig/PDF_COS.md#exn-pdferror) with [`PdfCos.MissingObject`](../sig/PDF_COS.md#con-missingobject) on out-of-range indices
or [`PdfCos.SyntaxError`](../sig/PDF_COS.md#con-syntaxerror) if `order` is not a permutation of `0 .. pageCount doc - 1`.

### <a name="val-rotatepages"></a>`rotatePages`

```sml
val rotatePages : Pdf.document * int list * int -> Pdf.document
```

`rotatePages (doc, indices, deltaDeg)` adds `deltaDeg` degrees clockwise to each page in `indices`, normalized modulo 360.

**Raises** [`PdfCos.PdfError`](../sig/PDF_COS.md#exn-pdferror) with [`PdfCos.MissingObject`](../sig/PDF_COS.md#con-missingobject) if any index is out of bounds.

**Example** `let val (d, i) = Pdf.addBlankPage (Pdf.empty (), PdfPage.a4) val d2 = rotatePages (d, [i], 90) in PdfPage.rotation (Pdf.getPage (d2, i)) = 90 end`

## Form XObject imposition, stamping, and garbage collection

### <a name="val-pagetoformxobject"></a>`pageToFormXObject`

```sml
val pageToFormXObject : Pdf.document * Pdf.document * int -> Pdf.document * PdfCos.obj_ref
```

`pageToFormXObject (targetDoc, sourceDoc, pageIndex)` imports page `pageIndex` of `sourceDoc` into `targetDoc` as a `/Subtype /Form` XObject.

Deep-copies the source page's effective resources and content stream into
`targetDoc`, returning the updated document and the Form XObject reference.

**Raises** [`PdfCos.PdfError`](../sig/PDF_COS.md#exn-pdferror) with [`PdfCos.MissingObject`](../sig/PDF_COS.md#con-missingobject) if `pageIndex` is out of bounds.

### <a name="val-stamppage"></a>`stampPage`

```sml
val stampPage : {
  doc : Pdf.document,
  pageIndex : int,
  layer : layer,
  ops : PdfContent.op_code list
} -> Pdf.document
```

`stampPage {doc, pageIndex, layer, ops}` stamps graphics operators `ops` under or over page `pageIndex`.

Wraps existing page content and stamped operators in balanced `q ... Q`
graphics-state saves so neither leaks graphics state to the other.

**Raises** [`PdfCos.PdfError`](../sig/PDF_COS.md#exn-pdferror) with [`PdfCos.MissingObject`](../sig/PDF_COS.md#con-missingobject) if `pageIndex` is out of bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stamppage.doc"></a>`doc` | `Pdf.document` |  |
| <a name="fld-stamppage.pageindex"></a>`pageIndex` | `int` |  |
| <a name="fld-stamppage.layer"></a>`layer` | `layer` |  |
| <a name="fld-stamppage.ops"></a>`ops` | `PdfContent.op_code list` |  |

### <a name="val-stampformxobject"></a>`stampFormXObject`

```sml
val stampFormXObject : {
  doc : Pdf.document,
  pageIndex : int,
  layer : layer,
  formRef : PdfCos.obj_ref,
  transform : Geom2d.matrix
} -> Pdf.document
```

`stampFormXObject {doc, pageIndex, layer, formRef, transform}` paints Form XObject `formRef` onto page `pageIndex` under `transform`.

Registers a unique `/FmN` XObject resource on the target page and stamps
`q <transform> cm /FmN Do Q` in the requested `layer`.

**Raises** [`PdfCos.PdfError`](../sig/PDF_COS.md#exn-pdferror) with [`PdfCos.MissingObject`](../sig/PDF_COS.md#con-missingobject) if `pageIndex` is out of bounds or `formRef` is absent.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stampformxobject.doc"></a>`doc` | `Pdf.document` |  |
| <a name="fld-stampformxobject.pageindex"></a>`pageIndex` | `int` |  |
| <a name="fld-stampformxobject.layer"></a>`layer` | `layer` |  |
| <a name="fld-stampformxobject.formref"></a>`formRef` | `PdfCos.obj_ref` |  |
| <a name="fld-stampformxobject.transform"></a>`transform` | `Geom2d.matrix` |  |

### <a name="val-gcunreachable"></a>`gcUnreachable`

```sml
val gcUnreachable : Pdf.document -> Pdf.document
```

`gcUnreachable doc` removes all indirect COS objects not reachable from the catalog or trailer `/Info` of `doc`.

---

<sub>Generated by runedoc from lib/pdf/pdf\_edit\_sig.sml; do not edit.</sub>

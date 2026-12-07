# signature PDF_CONTENT

[PDF 1.7 and PDF 2.0](../README.md) &rsaquo; Graphics &rsaquo; **PDF_CONTENT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/pdf/pdf\_content\_sig.sml](../../../../lib/pdf/pdf_content_sig.sml) |

## Synopsis

```sml
signature PDF_CONTENT
structure PdfContent :> PDF_CONTENT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PdfContent`](../str/PdfContent.md) |  | [lib/pdf/pdf\_content.sml](../../../../lib/pdf/pdf_content.sml) |

Bidirectional PDF page and Form XObject graphics content-stream AST.

Parses and serializes ISO 32000-2 sections 8-9 graphics state, path,
clipping, color, shading, XObject, inline image (`BI`/`ID`/`EI`), text, and
Marked Content operators, with [`Geom2d`](../../geom2d/str/Geom2d.md) curve/arc lowering and [`Color`](../../color/str/Color.md) helpers.

## Contents

[Types](#types) &middot;
[Parsing, serialization, and builders](#parsing-serialization-and-builders)

## Interface

<pre>
signature PDF_CONTENT =
sig
  datatype <a href="#type-tj_item">tj_item</a> =
      <a href="#con-tjtext">TjText</a> of Word8Vector.vector
    | <a href="#con-tjadjust">TjAdjust</a> of real
  datatype <a href="#type-op_code">op_code</a> =
      <a href="#con-save">Save</a>
    | <a href="#con-restore">Restore</a>
    | <a href="#con-concatmatrix">ConcatMatrix</a> of Geom2d.matrix
    | <a href="#con-setlinewidth">SetLineWidth</a> of real
    | <a href="#con-setlinecap">SetLineCap</a> of int
    | <a href="#con-setlinejoin">SetLineJoin</a> of int
    | <a href="#con-setmiterlimit">SetMiterLimit</a> of real
    | <a href="#con-setdash">SetDash</a> of real list * real
    | <a href="#con-setrenderingintent">SetRenderingIntent</a> of string
    | <a href="#con-setflatness">SetFlatness</a> of real
    | <a href="#con-setextgstate">SetExtGState</a> of string
    | <a href="#con-moveto">MoveTo</a> of real * real
    | <a href="#con-lineto">LineTo</a> of real * real
    | <a href="#con-curveto">CurveTo</a> of real * real * real * real * real * real
    | <a href="#con-curvetov">CurveToV</a> of real * real * real * real
    | <a href="#con-curvetoy">CurveToY</a> of real * real * real * real
    | <a href="#con-rect">Rect</a> of real * real * real * real
    | <a href="#con-closepath">ClosePath</a>
    | <a href="#con-stroke">Stroke</a>
    | <a href="#con-closestroke">CloseStroke</a>
    | <a href="#con-fill">Fill</a>
    | <a href="#con-fillevenodd">FillEvenOdd</a>
    | <a href="#con-fillstroke">FillStroke</a>
    | <a href="#con-fillstrokeevenodd">FillStrokeEvenOdd</a>
    | <a href="#con-closefillstroke">CloseFillStroke</a>
    | <a href="#con-closefillstrokeevenodd">CloseFillStrokeEvenOdd</a>
    | <a href="#con-endpath">EndPath</a>
    | <a href="#con-clip">Clip</a>
    | <a href="#con-clipevenodd">ClipEvenOdd</a>
    | <a href="#con-setfillgray">SetFillGray</a> of real
    | <a href="#con-setstrokegray">SetStrokeGray</a> of real
    | <a href="#con-setfillrgb">SetFillRgb</a> of real * real * real
    | <a href="#con-setstrokergb">SetStrokeRgb</a> of real * real * real
    | <a href="#con-setfillcmyk">SetFillCmyk</a> of real * real * real * real
    | <a href="#con-setstrokecmyk">SetStrokeCmyk</a> of real * real * real * real
    | <a href="#con-setfillcolorspace">SetFillColorSpace</a> of string
    | <a href="#con-setstrokecolorspace">SetStrokeColorSpace</a> of string
    | <a href="#con-setfillcolorn">SetFillColorN</a> of real list * string option
    | <a href="#con-setstrokecolorn">SetStrokeColorN</a> of real list * string option
    | <a href="#con-paintshading">PaintShading</a> of string
    | <a href="#con-paintxobject">PaintXObject</a> of string
    | <a href="#con-inlineimage">InlineImage</a> of {<a href="#fld-inlineimage.dict">dict</a> : (string * PdfCos.obj) list, <a href="#fld-inlineimage.data">data</a> : Word8Vector.vector}
    | <a href="#con-begintext">BeginText</a>
    | <a href="#con-endtext">EndText</a>
    | <a href="#con-setcharspacing">SetCharSpacing</a> of real
    | <a href="#con-setwordspacing">SetWordSpacing</a> of real
    | <a href="#con-sethorizscale">SetHorizScale</a> of real
    | <a href="#con-setleading">SetLeading</a> of real
    | <a href="#con-setfont">SetFont</a> of string * real
    | <a href="#con-settextrendermode">SetTextRenderMode</a> of int
    | <a href="#con-settextrise">SetTextRise</a> of real
    | <a href="#con-movetext">MoveText</a> of real * real
    | <a href="#con-movetextsetleading">MoveTextSetLeading</a> of real * real
    | <a href="#con-settextmatrix">SetTextMatrix</a> of Geom2d.matrix
    | <a href="#con-nextline">NextLine</a>
    | <a href="#con-showtext">ShowText</a> of Word8Vector.vector
    | <a href="#con-nextlineshowtext">NextLineShowText</a> of Word8Vector.vector
    | <a href="#con-nextlinespacingshowtext">NextLineSpacingShowText</a> of real * real * Word8Vector.vector
    | <a href="#con-showtextadjusted">ShowTextAdjusted</a> of tj_item list
    | <a href="#con-beginmarked">BeginMarked</a> of string
    | <a href="#con-beginmarkedprops">BeginMarkedProps</a> of string * PdfCos.obj
    | <a href="#con-endmarked">EndMarked</a>
    | <a href="#con-rawop">RawOp</a> of string * PdfCos.obj list
  val <a href="#val-parse">parse</a> : Word8Vector.vector -&gt; op_code list
  val <a href="#val-serialize">serialize</a> : op_code list -&gt; Word8Vector.vector
  val <a href="#val-fromgeom2dsegments">fromGeom2dSegments</a> : Geom2d.segment list -&gt; op_code list
  val <a href="#val-setfillcolor">setFillColor</a> : Color.t -&gt; op_code
  val <a href="#val-setstrokecolor">setStrokeColor</a> : Color.t -&gt; op_code
end
</pre>

## Types

### <a name="type-tj_item"></a>`tj_item`

```sml
datatype tj_item =
    TjText of Word8Vector.vector
  | TjAdjust of real
```

Element of a `TJ` ([`ShowTextAdjusted`](#con-showtextadjusted)) array: encoded text bytes or kerning adjustment.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tjtext"></a>`TjText` | `Word8Vector.vector` | Encoded glyph or character bytes to show. |
| <a name="con-tjadjust"></a>`TjAdjust` | `real` | Horizontal displacement in thousandths of a text space unit. |

### <a name="type-op_code"></a>`op_code`

```sml
datatype op_code =
    Save
  | Restore
  | ConcatMatrix of Geom2d.matrix
  | SetLineWidth of real
  | SetLineCap of int
  | SetLineJoin of int
  | SetMiterLimit of real
  | SetDash of real list * real
  | SetRenderingIntent of string
  | SetFlatness of real
  | SetExtGState of string
  | MoveTo of real * real
  | LineTo of real * real
  | CurveTo of real * real * real * real * real * real
  | CurveToV of real * real * real * real
  | CurveToY of real * real * real * real
  | Rect of real * real * real * real
  | ClosePath
  | Stroke
  | CloseStroke
  | Fill
  | FillEvenOdd
  | FillStroke
  | FillStrokeEvenOdd
  | CloseFillStroke
  | CloseFillStrokeEvenOdd
  | EndPath
  | Clip
  | ClipEvenOdd
  | SetFillGray of real
  | SetStrokeGray of real
  | SetFillRgb of real * real * real
  | SetStrokeRgb of real * real * real
  | SetFillCmyk of real * real * real * real
  | SetStrokeCmyk of real * real * real * real
  | SetFillColorSpace of string
  | SetStrokeColorSpace of string
  | SetFillColorN of real list * string option
  | SetStrokeColorN of real list * string option
  | PaintShading of string
  | PaintXObject of string
  | InlineImage of {dict : (string * PdfCos.obj) list, data : Word8Vector.vector}
  | BeginText
  | EndText
  | SetCharSpacing of real
  | SetWordSpacing of real
  | SetHorizScale of real
  | SetLeading of real
  | SetFont of string * real
  | SetTextRenderMode of int
  | SetTextRise of real
  | MoveText of real * real
  | MoveTextSetLeading of real * real
  | SetTextMatrix of Geom2d.matrix
  | NextLine
  | ShowText of Word8Vector.vector
  | NextLineShowText of Word8Vector.vector
  | NextLineSpacingShowText of real * real * Word8Vector.vector
  | ShowTextAdjusted of tj_item list
  | BeginMarked of string
  | BeginMarkedProps of string * PdfCos.obj
  | EndMarked
  | RawOp of string * PdfCos.obj list
```

A PDF page or Form XObject graphics content-stream operator with typed operands.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-save"></a>`Save` |  | `q`: push current graphics state onto the stack. |
| <a name="con-restore"></a>`Restore` |  | `Q`: pop graphics state from the stack. |
| <a name="con-concatmatrix"></a>`ConcatMatrix` | `Geom2d.matrix` | `cm`: concatenate affine matrix onto the CTM. |
| <a name="con-setlinewidth"></a>`SetLineWidth` | `real` | `w`: set stroke line width in user space units. |
| <a name="con-setlinecap"></a>`SetLineCap` | `int` | `J`: set line cap style (`0` butt, `1` round, `2` square). |
| <a name="con-setlinejoin"></a>`SetLineJoin` | `int` | `j`: set line join style (`0` miter, `1` round, `2` bevel). |
| <a name="con-setmiterlimit"></a>`SetMiterLimit` | `real` | `M`: set stroke miter limit ratio. |
| <a name="con-setdash"></a>`SetDash` | `real list * real` | `d`: set line dash pattern `(dashArray, dashPhase)`. |
| <a name="con-setrenderingintent"></a>`SetRenderingIntent` | `string` | `ri`: set color rendering intent name. |
| <a name="con-setflatness"></a>`SetFlatness` | `real` | `i`: set flatness tolerance in output device pixels. |
| <a name="con-setextgstate"></a>`SetExtGState` | `string` | `gs`: apply named graphics state parameter dictionary. |
| <a name="con-moveto"></a>`MoveTo` | `real * real` | `m`: begin new subpath at `(x, y)`. |
| <a name="con-lineto"></a>`LineTo` | `real * real` | `l`: append straight line segment to `(x, y)`. |
| <a name="con-curveto"></a>`CurveTo` | `real * real * real * real * real * real` | `c`: append cubic Bezier `(x1, y1, x2, y2, x3, y3)`. |
| <a name="con-curvetov"></a>`CurveToV` | `real * real * real * real` | `v`: append cubic Bezier with initial control point at current point. |
| <a name="con-curvetoy"></a>`CurveToY` | `real * real * real * real` | `y`: append cubic Bezier with final control point at `(x3, y3)`. |
| <a name="con-rect"></a>`Rect` | `real * real * real * real` | `re`: append closed rectangle `(x, y, width, height)`. |
| <a name="con-closepath"></a>`ClosePath` |  | `h`: close current subpath with a straight line to its start. |
| <a name="con-stroke"></a>`Stroke` |  | `S`: stroke the current path. |
| <a name="con-closestroke"></a>`CloseStroke` |  | `s`: close and stroke the current path. |
| <a name="con-fill"></a>`Fill` |  | `f` (or `F`): fill the current path using the nonzero winding rule. |
| <a name="con-fillevenodd"></a>`FillEvenOdd` |  | `f*`: fill the current path using the even-odd rule. |
| <a name="con-fillstroke"></a>`FillStroke` |  | `B`: fill (nonzero winding) and then stroke the current path. |
| <a name="con-fillstrokeevenodd"></a>`FillStrokeEvenOdd` |  | `B*`: fill (even-odd) and then stroke the current path. |
| <a name="con-closefillstroke"></a>`CloseFillStroke` |  | `b`: close, fill (nonzero winding), and stroke the current path. |
| <a name="con-closefillstrokeevenodd"></a>`CloseFillStrokeEvenOdd` |  | `b*`: close, fill (even-odd), and stroke the current path. |
| <a name="con-endpath"></a>`EndPath` |  | `n`: end the current path without filling or stroking. |
| <a name="con-clip"></a>`Clip` |  | `W`: intersect current clipping path using nonzero winding rule. |
| <a name="con-clipevenodd"></a>`ClipEvenOdd` |  | `W*`: intersect current clipping path using even-odd rule. |
| <a name="con-setfillgray"></a>`SetFillGray` | `real` | `g`: set nonstroking color space to DeviceGray and gray level. |
| <a name="con-setstrokegray"></a>`SetStrokeGray` | `real` | `G`: set stroking color space to DeviceGray and gray level. |
| <a name="con-setfillrgb"></a>`SetFillRgb` | `real * real * real` | `rg`: set nonstroking DeviceRGB color `(r, g, b)`. |
| <a name="con-setstrokergb"></a>`SetStrokeRgb` | `real * real * real` | `RG`: set stroking DeviceRGB color `(r, g, b)`. |
| <a name="con-setfillcmyk"></a>`SetFillCmyk` | `real * real * real * real` | `k`: set nonstroking DeviceCMYK color `(c, m, y, k)`. |
| <a name="con-setstrokecmyk"></a>`SetStrokeCmyk` | `real * real * real * real` | `K`: set stroking DeviceCMYK color `(c, m, y, k)`. |
| <a name="con-setfillcolorspace"></a>`SetFillColorSpace` | `string` | `cs`: set nonstroking color space by name. |
| <a name="con-setstrokecolorspace"></a>`SetStrokeColorSpace` | `string` | `CS`: set stroking color space by name. |
| <a name="con-setfillcolorn"></a>`SetFillColorN` | `real list * string option` | `scn` (or `sc`): set nonstroking color components and optional pattern name. |
| <a name="con-setstrokecolorn"></a>`SetStrokeColorN` | `real list * string option` | `SCN` (or `SC`): set stroking color components and optional pattern name. |
| <a name="con-paintshading"></a>`PaintShading` | `string` | `sh`: paint shape and color shading defined by named shading dictionary. |
| <a name="con-paintxobject"></a>`PaintXObject` | `string` | `Do`: paint named Image or Form XObject. |
| <a name="con-inlineimage"></a>`InlineImage` | `{dict : (string * PdfCos.obj) list, data : Word8Vector.vector}` | `BI .. ID .. EI`: inline image dictionary and raw image bytes. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-inlineimage.dict"></a>`dict` | `(string * PdfCos.obj) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-inlineimage.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="con-begintext"></a>`BeginText` |  | `BT`: begin a text object, initializing text matrices to identity. |
| <a name="con-endtext"></a>`EndText` |  | `ET`: end the current text object. |
| <a name="con-setcharspacing"></a>`SetCharSpacing` | `real` | `Tc`: set character spacing in unscaled text space units. |
| <a name="con-setwordspacing"></a>`SetWordSpacing` | `real` | `Tw`: set word spacing in unscaled text space units. |
| <a name="con-sethorizscale"></a>`SetHorizScale` | `real` | `Tz`: set horizontal text scaling percentage. |
| <a name="con-setleading"></a>`SetLeading` | `real` | `TL`: set text leading in unscaled text space units. |
| <a name="con-setfont"></a>`SetFont` | `string * real` | `Tf`: set text font resource name and font size. |
| <a name="con-settextrendermode"></a>`SetTextRenderMode` | `int` | `Tr`: set text rendering mode (`0..7`). |
| <a name="con-settextrise"></a>`SetTextRise` | `real` | `Ts`: set text rise offset from baseline. |
| <a name="con-movetext"></a>`MoveText` | `real * real` | `Td`: move to start of next line offset by `(tx, ty)`. |
| <a name="con-movetextsetleading"></a>`MoveTextSetLeading` | `real * real` | `TD`: move to `(tx, ty)` and set leading to `-ty`. |
| <a name="con-settextmatrix"></a>`SetTextMatrix` | `Geom2d.matrix` | `Tm`: set text matrix and text line matrix. |
| <a name="con-nextline"></a>`NextLine` |  | `T*`: move to start of next line using current leading. |
| <a name="con-showtext"></a>`ShowText` | `Word8Vector.vector` | `Tj`: show a text string. |
| <a name="con-nextlineshowtext"></a>`NextLineShowText` | `Word8Vector.vector` | `'`: move to next line and show a text string. |
| <a name="con-nextlinespacingshowtext"></a>`NextLineSpacingShowText` | `real * real * Word8Vector.vector` | `"`: set word/char spacing, move to next line, and show text. |
| <a name="con-showtextadjusted"></a>`ShowTextAdjusted` | `tj_item list` | `TJ`: show one or more text strings with kerning adjustments. |
| <a name="con-beginmarked"></a>`BeginMarked` | `string` | `BMC`: begin a marked-content sequence with tag name. |
| <a name="con-beginmarkedprops"></a>`BeginMarkedProps` | `string * PdfCos.obj` | `BDC`: begin a marked-content sequence with tag and properties dict or name. |
| <a name="con-endmarked"></a>`EndMarked` |  | `EMC`: end the current marked-content sequence. |
| <a name="con-rawop"></a>`RawOp` | `string * PdfCos.obj list` | Unrecognized or extension operator with its raw COS operands. |

## Parsing, serialization, and builders

### <a name="val-parse"></a>`parse`

```sml
val parse : Word8Vector.vector -> op_code list
```

`parse data` parses a PDF graphics content stream into a list of [`op_code`](#type-op_code) values.

Handles all standard graphics, path, color, text, inline image (`BI`/`ID`/`EI`),
and Marked Content operators, preserving unrecognized operators as [`RawOp`](#con-rawop).

**Raises** [`PdfCos.PdfError`](../sig/PDF_COS.md#exn-pdferror) with [`PdfCos.SyntaxError`](../sig/PDF_COS.md#con-syntaxerror), [`PdfCos.TruncatedData`](../sig/PDF_COS.md#con-truncateddata),
or [`PdfCos.LimitExceeded`](../sig/PDF_COS.md#con-limitexceeded) on malformed content streams.

**Example** `case parse (serialize [Save, MoveTo (1.0, 2.0), LineTo (3.0, 4.0), Stroke, Restore]) of [Save, MoveTo _, LineTo _, Stroke, Restore] => true | _ => false`

### <a name="val-serialize"></a>`serialize`

```sml
val serialize : op_code list -> Word8Vector.vector
```

`serialize ops` serializes `ops` into canonical ASCII-safe PDF content-stream bytes.

Formats all numbers via [`PdfCos.formatReal`](../sig/PDF_COS.md#val-formatreal) (no scientific notation, ASCII `-`).

**Raises** [`PdfCos.PdfError`](../sig/PDF_COS.md#exn-pdferror) with [`PdfCos.SyntaxError`](../sig/PDF_COS.md#con-syntaxerror) on non-finite real operands.

**Example** `Byte.bytesToString (serialize [BeginText, SetFont ("F1", 12.0), ShowText (Byte.stringToBytes "Hi"), EndText]) = "BT\n/F1 12 Tf\n(Hi) Tj\nET"`

### <a name="val-fromgeom2dsegments"></a>`fromGeom2dSegments`

```sml
val fromGeom2dSegments : Geom2d.segment list -> op_code list
```

`fromGeom2dSegments segs` converts [`Geom2d`](../../geom2d/str/Geom2d.md) path segments into PDF path operators.

Chains contiguous segments without redundant [`MoveTo`](#con-moveto) operators, elevates
quadratic Bezier segments (`SegQuad`) to cubics, and approximates elliptical
arc segments (`SegArc`) as cubic Bezier chains.

**Example** `case fromGeom2dSegments [Geom2d.SegLine (Geom2d.pt (0.0, 0.0), Geom2d.pt (10.0, 0.0)), Geom2d.SegLine (Geom2d.pt (10.0, 0.0), Geom2d.pt (10.0, 5.0))] of [MoveTo _, LineTo _, LineTo _] => true | _ => false`

### <a name="val-setfillcolor"></a>`setFillColor`

```sml
val setFillColor : Color.t -> op_code
```

`setFillColor c` builds a [`SetFillRgb`](#con-setfillrgb) operator from `Color.toSrgb c` clamped to `[0, 1]`.

**Example** `case setFillColor Color.white of SetFillRgb (r, g, b) => Real.== (r, 1.0) andalso Real.== (g, 1.0) andalso Real.== (b, 1.0) | _ => false`

### <a name="val-setstrokecolor"></a>`setStrokeColor`

```sml
val setStrokeColor : Color.t -> op_code
```

`setStrokeColor c` builds a [`SetStrokeRgb`](#con-setstrokergb) operator from `Color.toSrgb c` clamped to `[0, 1]`.

---

<sub>Generated by runedoc from lib/pdf/pdf\_content\_sig.sml; do not edit.</sub>
